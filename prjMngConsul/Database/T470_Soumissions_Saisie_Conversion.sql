-- T470 — Revenus › Soumissions : saisie, statut et conversion en facture
--   T468Soumission  + Note, ModifiedAt
--   T469SoumissionLigne + ProductId, Taxable (lignes importées : produit retrouvé par son nom,
--                         taxable si la soumission portait des taxes)
--   s1092  (mise à jour) : produit et taxable à la recopie des soumissions importées
--   s1095GetSoumission            : en-tête, lignes et prochain numéro, bornés à la compagnie
--   s1096SaveSoumission           : crée ou modifie (lignes en JSON), totaux recalculés ici
--   s1097ChangerStatutSoumission  : Ouverte / Acceptée / Refusée / Annulée
--   s1098ConvertirSoumission      : crée la facture brouillon (s0040) et la relie
-- Taxes : mêmes taux et même arrondi par ligne que sp_RecalculerTotauxDocument.
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF COL_LENGTH('dbo.T468Soumission', 'Note') IS NULL
    ALTER TABLE dbo.T468Soumission ADD Note NVARCHAR(MAX) NULL, ModifiedAt DATETIME NULL;
GO
IF COL_LENGTH('dbo.T469SoumissionLigne', 'ProductId') IS NULL
    ALTER TABLE dbo.T469SoumissionLigne ADD ProductId INT NULL,
        Taxable BIT NOT NULL CONSTRAINT DF_T469_Taxable DEFAULT 1;
GO

-- Les lignes déjà recopiées : produit retrouvé par son nom dans la compagnie, taxable si la
-- soumission portait des taxes (QBO ne donne qu'un code de taxe par ligne).
UPDATE l SET
    Taxable = CASE WHEN s.TotalTaxes <> 0 THEN 1 ELSE 0 END,
    ProductId = (SELECT TOP 1 p.Id FROM dbo.T075Products p
                 WHERE p.CompanyGUID = s.CompanyGUID AND p.Name = l.ProduitNom ORDER BY p.Id)
FROM dbo.T469SoumissionLigne l
JOIN dbo.T468Soumission s ON s.Id = l.SoumissionId
WHERE l.ProductId IS NULL;
GO

CREATE OR ALTER PROCEDURE dbo.s1092VerserSoumissionsImport
    @CompanyGUID UNIQUEIDENTIFIER
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @src TABLE (StagingId INT, ExterneId NVARCHAR(100), PartyGUID UNIQUEIDENTIFIER, FactureId INT);

    INSERT @src (StagingId, ExterneId)
    SELECT x.Id, x.ExterneId
    FROM (SELECT s.Id, s.ExterneId,
                 ROW_NUMBER() OVER (PARTITION BY s.ExterneId ORDER BY s.Id DESC) AS rn
          FROM staging.PieceCommercialeImport s
          WHERE s.CompanyGUID = @CompanyGUID AND s.Genre = 'Soumission'
            AND s.ExterneId IS NOT NULL AND ISNULL(s.Statut, '') <> 'Error') x
    WHERE x.rn = 1;

    UPDATE r SET PartyGUID = COALESCE(s.PartyGUID,
        (SELECT TOP 1 t.PartyGUID
         FROM staging.PartyImport p
         JOIN staging.ImportFiles f ON f.Id = p.ImportFileId
         JOIN dbo.T050Party t ON t.Id = p.MigratedToPartyId
         WHERE f.CompanyGUID = @CompanyGUID AND p.TypeImport = 'Client' AND p.Status <> 'Error'
           AND p.SourceId = s.TiersExterneId AND t.CompanyGUID = @CompanyGUID
         ORDER BY p.Id DESC))
    FROM @src r JOIN staging.PieceCommercialeImport s ON s.Id = r.StagingId;

    UPDATE r SET FactureId =
        (SELECT TOP 1 d.DocumentId
         FROM staging.DocumentImport d
         JOIN dbo.T060Document doc ON doc.Id = d.DocumentId AND doc.CompanyGUID = @CompanyGUID
         WHERE d.CompanyGUID = @CompanyGUID AND d.DocumentTypeId = 1
           AND d.ExterneId = (SELECT TOP 1 JSON_VALUE(cd.Json, '$.invoice_id')
                              FROM staging.ConnecteurDonnee cd
                              WHERE cd.CompanyGUID = @CompanyGUID AND cd.Ressource = 'quotes'
                                AND cd.ExterneId = r.ExterneId
                              ORDER BY cd.RunId DESC)
         ORDER BY d.Id DESC)
    FROM @src r;

    DECLARE @nouv TABLE (Id INT, StagingId INT, AvecTaxes BIT);

    MERGE dbo.T468Soumission AS t
    USING (SELECT r.*, s.Numero, s.DatePiece, s.DateExpiration, s.TiersNom, s.Devise,
                  s.SousTotal, s.TotalTaxes, s.Total, s.StatutSource
           FROM @src r JOIN staging.PieceCommercialeImport s ON s.Id = r.StagingId) AS v
    ON t.CompanyGUID = @CompanyGUID AND t.SourceSysteme = 'QBO' AND t.SourceExterneId = v.ExterneId
    WHEN NOT MATCHED THEN
        INSERT (CompanyGUID, PartyGUID, TiersNom, Numero, DateSoumission, DateExpiration, Statut,
                SousTotal, TotalTaxes, Total, Devise, FactureDocumentId, SourceSysteme, SourceExterneId, StatutSource)
        VALUES (@CompanyGUID, v.PartyGUID, v.TiersNom, v.Numero, v.DatePiece, v.DateExpiration,
                CASE WHEN v.FactureId IS NOT NULL THEN 'FACTUREE'
                     WHEN v.StatutSource = 'rejected' THEN 'REFUSEE'
                     WHEN v.StatutSource = 'accepted' THEN 'ACCEPTEE'
                     WHEN v.StatutSource IN ('void', 'closed') THEN 'ANNULEE'
                     ELSE 'OUVERTE' END,
                ISNULL(v.SousTotal, 0), ISNULL(v.TotalTaxes, 0), ISNULL(v.Total, 0), v.Devise,
                v.FactureId, 'QBO', v.ExterneId, v.StatutSource)
    OUTPUT inserted.Id, v.StagingId, CASE WHEN ISNULL(v.TotalTaxes, 0) <> 0 THEN 1 ELSE 0 END
        INTO @nouv (Id, StagingId, AvecTaxes);

    INSERT dbo.T469SoumissionLigne (SoumissionId, LigneNo, Description, ProduitNom, Quantite, PrixUnitaire, Montant, TaxeCode, ProductId, Taxable)
    SELECT n.Id, l.LigneNo, l.Description, l.ProduitNom, l.Quantite, l.PrixUnitaire, ISNULL(l.Montant, 0), l.TaxeCode,
           (SELECT TOP 1 p.Id FROM dbo.T075Products p
            WHERE p.CompanyGUID = @CompanyGUID AND p.Name = l.ProduitNom ORDER BY p.Id),
           n.AvecTaxes
    FROM @nouv n JOIN staging.PieceCommercialeImportLigne l ON l.EnteteId = n.StagingId;

    UPDATE t SET FactureDocumentId = r.FactureId, Statut = 'FACTUREE'
    FROM dbo.T468Soumission t
    JOIN @src r ON t.CompanyGUID = @CompanyGUID AND t.SourceSysteme = 'QBO' AND t.SourceExterneId = r.ExterneId
    WHERE t.FactureDocumentId IS NULL AND r.FactureId IS NOT NULL;

    SELECT COUNT(*) AS NbVersees FROM @nouv;
END
GO

CREATE OR ALTER PROCEDURE dbo.s1095GetSoumission
    @CompanyGUID  UNIQUEIDENTIFIER,
    @SoumissionId INT
AS
BEGIN
    SET NOCOUNT ON;
    -- 1) L'en-tête (aucune ligne si la soumission n'est pas à la compagnie)
    SELECT s.Id, s.PartyGUID, s.TiersNom, s.Numero, s.DateSoumission, s.DateExpiration,
           s.Statut, s.SousTotal, s.TotalTaxes, s.Total, s.Note, s.SourceSysteme,
           s.FactureDocumentId, d.DocumentNumber AS FactureNumero,
           COALESCE(NULLIF(p.DisplayName, ''), p.Name, s.TiersNom) AS Client
    FROM dbo.T468Soumission s
    LEFT JOIN dbo.T050Party p ON p.PartyGUID = s.PartyGUID AND p.CompanyGUID = @CompanyGUID
    LEFT JOIN dbo.T060Document d ON d.Id = s.FactureDocumentId AND d.CompanyGUID = @CompanyGUID
    WHERE s.Id = @SoumissionId AND s.CompanyGUID = @CompanyGUID AND s.isDeleted = 0;

    -- 2) Les lignes
    SELECT l.Id, l.LigneNo, l.ProductId, l.ProduitNom, l.Description, l.Quantite, l.PrixUnitaire, l.Montant, l.Taxable
    FROM dbo.T469SoumissionLigne l
    JOIN dbo.T468Soumission s ON s.Id = l.SoumissionId
    WHERE s.Id = @SoumissionId AND s.CompanyGUID = @CompanyGUID AND s.isDeleted = 0
    ORDER BY l.LigneNo;

    -- 3) Le prochain numéro proposé : le plus grand numéro entier de la compagnie + 1
    SELECT ISNULL(MAX(TRY_CAST(Numero AS BIGINT)), 1000) + 1 AS ProchainNumero,
           ISNULL(dbo.fGetTX('TPS', 2), 0) AS TauxTPS, ISNULL(dbo.fGetTX('TVQ', 2), 0) AS TauxTVQ
    FROM dbo.T468Soumission WHERE CompanyGUID = @CompanyGUID;
END
GO

CREATE OR ALTER PROCEDURE dbo.s1096SaveSoumission
    @CompanyGUID    UNIQUEIDENTIFIER,
    @SoumissionId   INT,               -- 0 = nouvelle
    @PartyGUID      UNIQUEIDENTIFIER,
    @Numero         NVARCHAR(50),
    @DateSoumission DATE,
    @DateExpiration DATE,
    @Note           NVARCHAR(MAX),
    @Lignes         NVARCHAR(MAX)      -- [{"p":12,"n":"Produit","d":"Texte","q":1,"u":100,"t":1}, …]
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    IF @PartyGUID IS NULL OR NOT EXISTS (SELECT 1 FROM dbo.T050Party WHERE PartyGUID = @PartyGUID AND CompanyGUID = @CompanyGUID)
    BEGIN RAISERROR('Choisissez un client de la compagnie.', 16, 1); RETURN; END

    IF ISNULL(@SoumissionId, 0) > 0
    BEGIN
        DECLARE @st VARCHAR(20) = (SELECT Statut FROM dbo.T468Soumission
                                   WHERE Id = @SoumissionId AND CompanyGUID = @CompanyGUID AND isDeleted = 0);
        IF @st IS NULL BEGIN RAISERROR('Soumission introuvable pour cette compagnie.', 16, 1); RETURN; END
        IF @st IN ('FACTUREE', 'ANNULEE') BEGIN RAISERROR('Cette soumission est facturée ou annulée : elle ne se modifie plus.', 16, 1); RETURN; END
    END

    DECLARE @tps DECIMAL(18,6) = ISNULL(dbo.fGetTX('TPS', 2), 0),
            @tvq DECIMAL(18,6) = ISNULL(dbo.fGetTX('TVQ', 2), 0);

    DECLARE @l TABLE (No INT IDENTITY(1,1), ProductId INT, ProduitNom NVARCHAR(250), Description NVARCHAR(MAX),
                      Quantite DECIMAL(18,4), PrixUnitaire DECIMAL(18,4), Montant DECIMAL(18,2), Taxable BIT);
    INSERT @l (ProductId, ProduitNom, Description, Quantite, PrixUnitaire, Montant, Taxable)
    SELECT pr.Id, COALESCE(pr.Name, NULLIF(LTRIM(RTRIM(j.n)), '')), NULLIF(LTRIM(RTRIM(j.d)), ''),
           ISNULL(j.q, 0), ISNULL(j.u, 0), ROUND(ISNULL(j.q, 0) * ISNULL(j.u, 0), 2), ISNULL(j.t, 1)
    FROM OPENJSON(ISNULL(@Lignes, '[]'))
         WITH (o INT '$.o', p INT '$.p', n NVARCHAR(250) '$.n', d NVARCHAR(MAX) '$.d',
               q DECIMAL(18,4) '$.q', u DECIMAL(18,4) '$.u', t BIT '$.t') j
    -- le produit doit être à la compagnie ; sinon la ligne reste sans produit
    LEFT JOIN dbo.T075Products pr ON pr.Id = j.p AND pr.CompanyGUID = @CompanyGUID
    WHERE NULLIF(LTRIM(RTRIM(ISNULL(j.d, ''))), '') IS NOT NULL OR pr.Id IS NOT NULL OR ISNULL(j.u, 0) <> 0
    ORDER BY j.o;

    IF NOT EXISTS (SELECT 1 FROM @l)
    BEGIN RAISERROR('Ajoutez au moins une ligne.', 16, 1); RETURN; END

    DECLARE @sous DECIMAL(18,2) = (SELECT SUM(Montant) FROM @l),
            @tax  DECIMAL(18,2) = (SELECT SUM(CASE WHEN Taxable = 1 THEN ROUND(Montant * @tps, 2) + ROUND(Montant * @tvq, 2) ELSE 0 END) FROM @l);

    SET @Numero = NULLIF(LTRIM(RTRIM(@Numero)), '');
    IF @Numero IS NULL
        SELECT @Numero = CAST(ISNULL(MAX(TRY_CAST(Numero AS BIGINT)), 1000) + 1 AS NVARCHAR(50))
        FROM dbo.T468Soumission WHERE CompanyGUID = @CompanyGUID;

    BEGIN TRAN;
    IF ISNULL(@SoumissionId, 0) = 0
    BEGIN
        INSERT dbo.T468Soumission (CompanyGUID, PartyGUID, TiersNom, Numero, DateSoumission, DateExpiration, Statut,
                                   SousTotal, TotalTaxes, Total, Devise, Note, ModifiedAt)
        SELECT @CompanyGUID, @PartyGUID, COALESCE(NULLIF(p.DisplayName, ''), p.Name), @Numero,
               ISNULL(@DateSoumission, CAST(GETDATE() AS DATE)), @DateExpiration, 'OUVERTE',
               @sous, @tax, @sous + @tax, 'CAD', @Note, GETDATE()
        FROM dbo.T050Party p WHERE p.PartyGUID = @PartyGUID AND p.CompanyGUID = @CompanyGUID;
        SET @SoumissionId = SCOPE_IDENTITY();
    END
    ELSE
    BEGIN
        UPDATE s SET PartyGUID = @PartyGUID, TiersNom = COALESCE(NULLIF(p.DisplayName, ''), p.Name),
                     Numero = @Numero, DateSoumission = ISNULL(@DateSoumission, s.DateSoumission),
                     DateExpiration = @DateExpiration, Note = @Note,
                     SousTotal = @sous, TotalTaxes = @tax, Total = @sous + @tax, ModifiedAt = GETDATE()
        FROM dbo.T468Soumission s
        JOIN dbo.T050Party p ON p.PartyGUID = @PartyGUID AND p.CompanyGUID = @CompanyGUID
        WHERE s.Id = @SoumissionId AND s.CompanyGUID = @CompanyGUID;
        DELETE dbo.T469SoumissionLigne WHERE SoumissionId = @SoumissionId;
    END

    INSERT dbo.T469SoumissionLigne (SoumissionId, LigneNo, ProductId, ProduitNom, Description, Quantite, PrixUnitaire, Montant, Taxable)
    SELECT @SoumissionId, No, ProductId, ProduitNom, Description, Quantite, PrixUnitaire, Montant, Taxable FROM @l;
    COMMIT;

    SELECT @SoumissionId AS SoumissionId;
END
GO

CREATE OR ALTER PROCEDURE dbo.s1097ChangerStatutSoumission
    @CompanyGUID  UNIQUEIDENTIFIER,
    @SoumissionId INT,
    @Statut       VARCHAR(20)   -- OUVERTE, ACCEPTEE, REFUSEE, ANNULEE
AS
BEGIN
    SET NOCOUNT ON;
    IF @Statut NOT IN ('OUVERTE', 'ACCEPTEE', 'REFUSEE', 'ANNULEE')
    BEGIN RAISERROR('Statut inconnu.', 16, 1); RETURN; END
    DECLARE @st VARCHAR(20) = (SELECT Statut FROM dbo.T468Soumission
                               WHERE Id = @SoumissionId AND CompanyGUID = @CompanyGUID AND isDeleted = 0);
    IF @st IS NULL BEGIN RAISERROR('Soumission introuvable pour cette compagnie.', 16, 1); RETURN; END
    IF @st = 'FACTUREE' BEGIN RAISERROR('Cette soumission est déjà facturée.', 16, 1); RETURN; END
    -- Une soumission annulée peut seulement être rouverte.
    IF @st = 'ANNULEE' AND @Statut <> 'OUVERTE' BEGIN RAISERROR('Rouvrez d''abord la soumission annulée.', 16, 1); RETURN; END

    UPDATE dbo.T468Soumission SET Statut = @Statut, ModifiedAt = GETDATE()
    WHERE Id = @SoumissionId AND CompanyGUID = @CompanyGUID;
    SELECT @Statut AS Statut;
END
GO

CREATE OR ALTER PROCEDURE dbo.s1098ConvertirSoumission
    @CompanyGUID  UNIQUEIDENTIFIER,
    @SoumissionId INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @st VARCHAR(20), @party UNIQUEIDENTIFIER, @fact INT;
    SELECT @st = Statut, @party = PartyGUID, @fact = FactureDocumentId
    FROM dbo.T468Soumission WHERE Id = @SoumissionId AND CompanyGUID = @CompanyGUID AND isDeleted = 0;
    IF @st IS NULL BEGIN RAISERROR('Soumission introuvable pour cette compagnie.', 16, 1); RETURN; END
    IF @fact IS NOT NULL OR @st = 'FACTUREE' BEGIN RAISERROR('Cette soumission est déjà facturée.', 16, 1); RETURN; END
    IF @st IN ('ANNULEE', 'REFUSEE') BEGIN RAISERROR('Une soumission refusée ou annulée ne se facture pas : rouvrez-la d''abord.', 16, 1); RETURN; END
    IF @party IS NULL OR NOT EXISTS (SELECT 1 FROM dbo.T050Party WHERE PartyGUID = @party AND CompanyGUID = @CompanyGUID)
    BEGIN RAISERROR('La soumission n''a pas de client de la compagnie : choisissez-en un d''abord.', 16, 1); RETURN; END

    -- Les statuts de taxe de la compagnie (copie de T068 ; celle du modèle à défaut).
    DECLARE @cie UNIQUEIDENTIFIER = @CompanyGUID;
    IF NOT EXISTS (SELECT 1 FROM dbo.T068TaxeStatus WHERE CompanyGUID = @cie)
        SELECT TOP (1) @cie = CompanyGUID FROM dbo.T068TaxeStatus ORDER BY Id;
    DECLARE @txTaxable INT = (SELECT TOP 1 Id FROM dbo.T068TaxeStatus WHERE CompanyGUID = @cie AND TaxStatus = 'TAXABLE' ORDER BY Id),
            @txExempt  INT = (SELECT TOP 1 Id FROM dbo.T068TaxeStatus WHERE CompanyGUID = @cie AND TaxStatus = 'EXEMPT' ORDER BY Id);
    DECLARE @compteDefaut VARCHAR(20) = dbo.fGetAccount(@CompanyGUID, 'VP');

    DECLARE @items dbo.TVP_InvoiceItem_v6;
    INSERT @items (Id, ProductId, ProductName, AccountId, AccountName, Description, Qty, UnitPrice, Amount, Dirty, Deleted, Ordre, TaxeStatus)
    SELECT -l.LigneNo, ISNULL(pr.Id, 0), LEFT(ISNULL(l.ProduitNom, ''), 250),
           TRY_CAST(COALESCE(c.Compte, pr.Account, @compteDefaut) AS INT), LEFT(ISNULL(c.Nom, ''), 250),
           LEFT(COALESCE(NULLIF(l.Description, ''), l.ProduitNom, ''), 1000),
           ISNULL(l.Quantite, 1), ISNULL(l.PrixUnitaire, l.Montant), l.Montant, 1, 0, l.LigneNo,
           CASE WHEN l.Taxable = 1 THEN @txTaxable ELSE @txExempt END
    FROM dbo.T469SoumissionLigne l
    LEFT JOIN dbo.T075Products pr ON pr.Id = l.ProductId AND pr.CompanyGUID = @CompanyGUID
    LEFT JOIN dbo.T121PlanComptable c ON c.Compte = COALESCE(pr.Account, @compteDefaut) AND c.CompanyGUID = @CompanyGUID
    WHERE l.SoumissionId = @SoumissionId;

    IF NOT EXISTS (SELECT 1 FROM @items) BEGIN RAISERROR('La soumission n''a aucune ligne.', 16, 1); RETURN; END

    DECLARE @r TABLE (InvoiceId INT);
    BEGIN TRAN;
    INSERT @r EXEC dbo.s0040SaveInvoiceItems @InvoiceId = 0, @toPost = 0, @PartyGUID = @party,
        @DueDate = NULL, @IssueDate = NULL, @DocumentType = 'CLIENT', @CompanyGUID = @CompanyGUID, @Items = @items;
    SELECT @fact = InvoiceId FROM @r;
    IF @fact IS NULL BEGIN ROLLBACK; RAISERROR('La facture n''a pas pu être créée.', 16, 1); RETURN; END
    UPDATE dbo.T468Soumission SET FactureDocumentId = @fact, Statut = 'FACTUREE', ModifiedAt = GETDATE()
    WHERE Id = @SoumissionId AND CompanyGUID = @CompanyGUID;
    COMMIT;

    SELECT d.Id AS FactureId, d.DocumentNumber AS FactureNumero
    FROM dbo.T060Document d WHERE d.Id = @fact;
END
GO

-- Les clients de la compagnie pour la fiche de soumission (valeur = PartyGUID).
CREATE OR ALTER PROCEDURE dbo.s1099GetClientsSoumission
    @CompanyGUID UNIQUEIDENTIFIER
AS
BEGIN
    SET NOCOUNT ON;
    SELECT p.PartyGUID, COALESCE(NULLIF(LTRIM(RTRIM(p.DisplayName)), ''), p.Name) AS Nom
    FROM dbo.T050Party p
    WHERE p.CompanyGUID = @CompanyGUID AND p.[Type] IN (1, 3) AND ISNULL(p.isDeleted, 0) = 0
    ORDER BY Nom;
END
GO

-- Les produits vendables de la compagnie, avec « taxable » jugé par le CODE du statut de taxe (T467).
CREATE OR ALTER PROCEDURE dbo.s1100GetProduitsSoumission
    @CompanyGUID UNIQUEIDENTIFIER
AS
BEGIN
    SET NOCOUNT ON;
    SELECT p.Id, p.Name, p.Description, ISNULL(p.Prix, 0) AS Prix,
           CAST(CASE WHEN t.TaxStatus = 'TAXABLE' OR (t.TaxStatus IS NULL AND ISNULL(p.NoTaxe, 0) = 0) THEN 1 ELSE 0 END AS BIT) AS Taxable
    FROM dbo.T075Products p
    LEFT JOIN dbo.T068TaxeStatus t ON t.Id = p.TaxeStatusId
    WHERE p.CompanyGUID = @CompanyGUID AND ISNULL(p.Actif, 1) = 1 AND ISNULL(p.Vendable, 1) = 1
    ORDER BY p.Name;
END
GO
