/* =====================================================================
   T555 : code de taxe par ligne de soumission (suite de T553/T554)

   - T469SoumissionLigne : TaxeCodeId, TPS, TVQ (taxes de la ligne).
   - s1096SaveSoumission : JSON de ligne « c » = code de taxe ; une ligne
     avec code est taxée aux taux datés de ses composantes à la date de la
     soumission ; Taxable suit le genre du code. Sans code : l'ancien calcul.
   - s1095GetSoumission : rend TaxeCodeId.
   - s1098ConvertirSoumission : la facture garde le code de chaque ligne.
   - s1102GetSoumissionForPdf : TPS et TVQ des lignes (TPSLignes, TVQLignes).
   - s1178GetCodesTaxeFacture : @SoumissionId (codes déjà posés, même inactifs).
   - s1180AssignerCodesTaxeSoumissions : soumissions reprises de QuickBooks →
     code de taxe d'après le code source de la ligne (T469.TaxeCode).
   ===================================================================== */
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

IF COL_LENGTH('dbo.T469SoumissionLigne', 'TaxeCodeId') IS NULL
    ALTER TABLE dbo.T469SoumissionLigne ADD [TaxeCodeId] INT NULL, [TPS] DECIMAL(18,2) NULL, [TVQ] DECIMAL(18,2) NULL;
GO

CREATE OR ALTER PROCEDURE dbo.s1178GetCodesTaxeFacture
    @CompanyGUID  UNIQUEIDENTIFIER,
    @PartyGUID    UNIQUEIDENTIFIER = NULL,
    @Date         DATE = NULL,
    @Vente        BIT = 1,
    @DocumentId   INT = NULL,
    @SoumissionId INT = NULL   -- T555
AS
BEGIN
    SET NOCOUNT ON;
    SELECT f.[Id], f.[Nom], f.[Genre], f.T1, f.T2, f.NbTaux, f.Statut, f.Defaut,
           s.[Id] AS TaxeStatusId
      FROM dbo.f1178CodesTaxeDoc(@CompanyGUID, CASE WHEN @Vente = 1 THEN @PartyGUID END, @Date, @Vente) f
      OUTER APPLY (SELECT TOP 1 x.[Id] FROM dbo.T068TaxeStatus x
                    WHERE x.[TaxStatus] = f.Statut
                    ORDER BY CASE WHEN x.[CompanyGUID] = @CompanyGUID THEN 0 ELSE 1 END, x.[Id]) s
     WHERE (f.[Actif] = 1 AND f.UsageOk = 1)
        OR f.[Id] IN (SELECT l.[TaxeCodeId] FROM dbo.T061DocumentLine l WHERE l.[DocumentId] = @DocumentId)
        OR f.[Id] IN (SELECT l.[TaxeCodeId] FROM dbo.T469SoumissionLigne l WHERE l.[SoumissionId] = @SoumissionId)
     ORDER BY f.[Nom];
END
GO

CREATE OR ALTER PROCEDURE dbo.s1180AssignerCodesTaxeSoumissions
    @CompanyGUID UNIQUEIDENTIFIER
AS
BEGIN
    SET NOCOUNT ON;
    UPDATE l
       SET l.[TaxeCodeId] = k.[Id]
      FROM dbo.T469SoumissionLigne l
      JOIN dbo.T468Soumission s ON s.[Id] = l.[SoumissionId] AND s.[CompanyGUID] = @CompanyGUID
      JOIN dbo.T553TaxeCode k ON k.[CompanyGUID] = @CompanyGUID AND k.[Origine] = 'QBO' AND k.[SourceId] = l.[TaxeCode]
     WHERE l.[TaxeCodeId] IS NULL AND ISNULL(l.[TaxeCode], '') <> '';
    SELECT @@ROWCOUNT AS NbLignes;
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
    @Lignes         NVARCHAR(MAX)      -- [{"p":12,"n":"Produit","d":"Texte","q":1,"u":100,"t":1,"c":30}   -- T555 : c = code de taxe, …]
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

    DECLARE @tps DECIMAL(18,6) = ISNULL((SELECT TauxT1 FROM dbo.f1127RegimeTaxeTiers(@CompanyGUID, @PartyGUID, CAST(GETDATE() AS DATE))), 0),
            @tvq DECIMAL(18,6) = ISNULL((SELECT TauxT2 FROM dbo.f1127RegimeTaxeTiers(@CompanyGUID, @PartyGUID, CAST(GETDATE() AS DATE))), 0);

    DECLARE @l TABLE (No INT IDENTITY(1,1), ProductId INT, ProduitNom NVARCHAR(250), Description NVARCHAR(MAX),
                      Quantite DECIMAL(18,4), PrixUnitaire DECIMAL(18,4), Montant DECIMAL(18,2), Taxable BIT, TaxeCodeId INT, TPS DECIMAL(18,2), TVQ DECIMAL(18,2));
    INSERT @l (ProductId, ProduitNom, Description, Quantite, PrixUnitaire, Montant, Taxable, TaxeCodeId)
    SELECT pr.Id, COALESCE(pr.Name, NULLIF(LTRIM(RTRIM(j.n)), '')), NULLIF(LTRIM(RTRIM(j.d)), ''),
           ISNULL(j.q, 0), ISNULL(j.u, 0), ROUND(ISNULL(j.q, 0) * ISNULL(j.u, 0), 2), ISNULL(j.t, 1), k.[Id]
    FROM OPENJSON(ISNULL(@Lignes, '[]'))
         WITH (o INT '$.o', p INT '$.p', n NVARCHAR(250) '$.n', d NVARCHAR(MAX) '$.d',
               q DECIMAL(18,4) '$.q', u DECIMAL(18,4) '$.u', t BIT '$.t', c INT '$.c') j
    -- le produit doit être à la compagnie ; sinon la ligne reste sans produit
    LEFT JOIN dbo.T075Products pr ON pr.Id = j.p AND pr.CompanyGUID = @CompanyGUID
    LEFT JOIN dbo.T553TaxeCode k ON k.[Id] = j.c AND k.[CompanyGUID] = @CompanyGUID   -- T555
    WHERE NULLIF(LTRIM(RTRIM(ISNULL(j.d, ''))), '') IS NOT NULL OR pr.Id IS NOT NULL OR ISNULL(j.u, 0) <> 0
    ORDER BY j.o;

    IF NOT EXISTS (SELECT 1 FROM @l)
    BEGIN RAISERROR('Ajoutez au moins une ligne.', 16, 1); RETURN; END

    -- T555 : taxes par ligne ; avec un code, les taux datés de ses composantes à la date de la soumission
    DECLARE @dSoum DATE = ISNULL(@DateSoumission, CAST(GETDATE() AS DATE));
    UPDATE x SET
        x.TPS = CASE WHEN x.TaxeCodeId IS NOT NULL THEN ROUND(x.Montant * ISNULL(c.P1, 0) / 100, 2) WHEN x.Taxable = 1 THEN ROUND(x.Montant * @tps, 2) ELSE 0 END,
        x.TVQ = CASE WHEN x.TaxeCodeId IS NOT NULL THEN ROUND(x.Montant * ISNULL(c.P2, 0) / 100, 2) WHEN x.Taxable = 1 THEN ROUND(x.Montant * @tvq, 2) ELSE 0 END,
        x.Taxable = CASE WHEN x.TaxeCodeId IS NOT NULL THEN CASE WHEN k.[Genre] = 'TAXABLE' THEN 1 ELSE 0 END ELSE x.Taxable END
      FROM @l x
      LEFT JOIN dbo.T553TaxeCode k ON k.[Id] = x.TaxeCodeId
     OUTER APPLY (SELECT SUM(CASE WHEN f.[TypeTaxe] IN ('TPS', 'TVH') THEN ISNULL(f.[Taux], 0) ELSE 0 END) AS P1,
                         SUM(CASE WHEN f.[TypeTaxe] IN ('TPS', 'TVH') THEN 0 ELSE ISNULL(f.[Taux], 0) END) AS P2
                    FROM dbo.f1176TauxTaxeCode(@CompanyGUID, x.TaxeCodeId, @dSoum) f WHERE x.TaxeCodeId IS NOT NULL) c;

    DECLARE @sous DECIMAL(18,2) = (SELECT SUM(Montant) FROM @l),
            @tax  DECIMAL(18,2) = (SELECT SUM(TPS + TVQ) FROM @l);

    SET @Numero = NULLIF(LTRIM(RTRIM(@Numero)), '');
    -- (T476) sans numéro saisi : le suivant selon la numérotation des paramètres
    IF @Numero IS NULL
        EXEC dbo.s1104GenerateSoumissionNumber @CompanyGUID, @DateSoumission, @Numero OUTPUT;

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

    INSERT dbo.T469SoumissionLigne (SoumissionId, LigneNo, ProductId, ProduitNom, Description, Quantite, PrixUnitaire, Montant, Taxable, TaxeCodeId, TPS, TVQ)
    SELECT @SoumissionId, No, ProductId, ProduitNom, Description, Quantite, PrixUnitaire, Montant, Taxable, TaxeCodeId, TPS, TVQ FROM @l;
    COMMIT;

    SELECT @SoumissionId AS SoumissionId;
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
           COALESCE(NULLIF(p.DisplayName, ''), p.Name, s.TiersNom) AS Client,
           s.Courriel, s.EnvoyeeLe, ISNULL(LTRIM(RTRIM(a.Email)), '') AS ClientCourriel
    FROM dbo.T468Soumission s
    LEFT JOIN dbo.T050Party p ON p.PartyGUID = s.PartyGUID AND p.CompanyGUID = @CompanyGUID
    LEFT JOIN dbo.T060Document d ON d.Id = s.FactureDocumentId AND d.CompanyGUID = @CompanyGUID
    OUTER APPLY (SELECT TOP 1 pa.Email FROM dbo.T054PartyAddress pa
                 WHERE pa.PartyId = p.Id AND ISNULL(LTRIM(RTRIM(pa.Email)), '') <> ''
                 ORDER BY CASE WHEN pa.AddressTypeId = 1 THEN 0 ELSE 1 END, pa.Id) a
    WHERE s.Id = @SoumissionId AND s.CompanyGUID = @CompanyGUID AND s.isDeleted = 0;

    -- 2) Les lignes
    SELECT l.Id, l.LigneNo, l.ProductId, l.ProduitNom, l.Description, l.Quantite, l.PrixUnitaire, l.Montant, l.Taxable, l.[TaxeCodeId]   -- T555
    FROM dbo.T469SoumissionLigne l
    JOIN dbo.T468Soumission s ON s.Id = l.SoumissionId
    WHERE s.Id = @SoumissionId AND s.CompanyGUID = @CompanyGUID AND s.isDeleted = 0
    ORDER BY l.LigneNo;

    -- 3) Le prochain numéro proposé : le plus grand numéro entier de la compagnie + 1
    -- (T476) aperçu selon la numérotation des paramètres ; le numéro est réservé à l enregistrement (s1096)
    SELECT dbo.f1103FormaterNumeroSoumission(@CompanyGUID, dbo.f1105RangSuivantSoumission(@CompanyGUID, CAST(GETDATE() AS DATE)), CAST(GETDATE() AS DATE)) AS ProchainNumero,
           ISNULL((SELECT TauxT1 FROM dbo.f1125RegimeTaxe(@CompanyGUID, CAST(GETDATE() AS DATE))), 0) AS TauxTPS, ISNULL((SELECT TauxT2 FROM dbo.f1125RegimeTaxe(@CompanyGUID, CAST(GETDATE() AS DATE))), 0) AS TauxTVQ,
           (SELECT NomT1 FROM dbo.f1125RegimeTaxe(@CompanyGUID, CAST(GETDATE() AS DATE))) AS NomT1, (SELECT NomT2 FROM dbo.f1125RegimeTaxe(@CompanyGUID, CAST(GETDATE() AS DATE))) AS NomT2, (SELECT Regime FROM dbo.f1125RegimeTaxe(@CompanyGUID, CAST(GETDATE() AS DATE))) AS RegimeTaxe;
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

    -- T555 : le code de taxe de chaque ligne suit sur la facture
    DECLARE @codes dbo.TVP_LigneTaxeCode;
    INSERT @codes (LigneId, TaxeCodeId)
    SELECT -l.LigneNo, l.TaxeCodeId FROM dbo.T469SoumissionLigne l
     WHERE l.SoumissionId = @SoumissionId AND l.TaxeCodeId IS NOT NULL;

    IF NOT EXISTS (SELECT 1 FROM @items) BEGIN RAISERROR('La soumission n''a aucune ligne.', 16, 1); RETURN; END

    DECLARE @r TABLE (InvoiceId INT);
    BEGIN TRAN;
    INSERT @r EXEC dbo.s0040SaveInvoiceItems @InvoiceId = 0, @toPost = 0, @PartyGUID = @party,
        @DueDate = NULL, @IssueDate = NULL, @DocumentType = 'CLIENT', @CompanyGUID = @CompanyGUID, @Items = @items, @Codes = @codes;
    SELECT @fact = InvoiceId FROM @r;
    IF @fact IS NULL BEGIN ROLLBACK; RAISERROR('La facture n''a pas pu être créée.', 16, 1); RETURN; END
    UPDATE dbo.T468Soumission SET FactureDocumentId = @fact, Statut = 'FACTUREE', ModifiedAt = GETDATE()
    WHERE Id = @SoumissionId AND CompanyGUID = @CompanyGUID;
    COMMIT;

    SELECT d.Id AS FactureId, d.DocumentNumber AS FactureNumero
    FROM dbo.T060Document d WHERE d.Id = @fact;
END

GO

-- La soumission à imprimer, bornée à la compagnie : en-tête (émetteur, client, totaux,
-- modèle choisi), lignes, taux de taxes.
CREATE OR ALTER PROCEDURE dbo.s1102GetSoumissionForPdf
    @CompanyGUID  UNIQUEIDENTIFIER,
    @SoumissionId INT
AS
BEGIN
    SET NOCOUNT ON;

    SELECT s.Id, s.Numero, s.DateSoumission, s.DateExpiration, s.Statut,
           s.SousTotal, s.TotalTaxes, s.Total, s.Note,
           COALESCE(NULLIF(p.DisplayName, ''), p.Name, s.TiersNom) AS Client,
           a.Address1, a.Address2, a.City, a.PostalCode, a.Phone, a.Email,
           dbo.fCompanyName(s.CompanyGUID)               AS CoName,
           dbo.fParamS(s.CompanyGUID, 'TRADE_NAME')      AS CoTradeName,
           dbo.fParamS(s.CompanyGUID, 'ADDR1')           AS CoAddr1,
           dbo.fParamS(s.CompanyGUID, 'ADDR2')           AS CoAddr2,
           dbo.fParamS(s.CompanyGUID, 'CITY')            AS CoCity,
           dbo.fParamS(s.CompanyGUID, 'PROVINCE')        AS CoProvince,
           dbo.fParamS(s.CompanyGUID, 'POSTAL')          AS CoPostal,
           dbo.fParamS(s.CompanyGUID, 'PHONE')           AS CoPhone,
           dbo.fParamS(s.CompanyGUID, 'MAIL_FROM_EMAIL') AS CoEmail,
           dbo.fParamS(s.CompanyGUID, 'GST_NO')          AS CoGstNo,
           dbo.fParamS(s.CompanyGUID, 'QST_NO')          AS CoQstNo,
           dbo.fParamS(s.CompanyGUID, 'HST_NO')          AS CoHstNo,
           dbo.fParamS(s.CompanyGUID, 'PDF_NOTES')       AS CoNotes,
           (SELECT TOP 1 c.Logo FROM dbo.T010Company c WHERE c.CompanyGUID = s.CompanyGUID) AS CoLogo,
           dbo.f1102ModelePdf(s.CompanyGUID, 'SOUM_MODELE') AS Modele,
           ISNULL((SELECT TauxT1 FROM dbo.f1127RegimeTaxeTiers(@CompanyGUID, s.PartyGUID, CAST(GETDATE() AS DATE))), 0) AS TauxTPS,
           ISNULL((SELECT TauxT2 FROM dbo.f1127RegimeTaxeTiers(@CompanyGUID, s.PartyGUID, CAST(GETDATE() AS DATE))), 0) AS TauxTVQ,
           (SELECT NomT1 FROM dbo.f1127RegimeTaxeTiers(@CompanyGUID, s.PartyGUID, CAST(GETDATE() AS DATE))) AS NomT1, (SELECT NomT2 FROM dbo.f1127RegimeTaxeTiers(@CompanyGUID, s.PartyGUID, CAST(GETDATE() AS DATE))) AS NomT2, (SELECT Regime FROM dbo.f1127RegimeTaxeTiers(@CompanyGUID, s.PartyGUID, CAST(GETDATE() AS DATE))) AS RegimeTaxe,
           (SELECT ISNULL(SUM(l.Montant), 0) FROM dbo.T469SoumissionLigne l
             WHERE l.SoumissionId = s.Id AND ISNULL(l.Taxable, 0) = 1) AS BaseTaxable,
           -- T555 : les taxes des lignes (NULL si une ligne date d avant T555)
           (SELECT CASE WHEN COUNT(*) = COUNT(l.TPS) THEN SUM(l.TPS) END FROM dbo.T469SoumissionLigne l WHERE l.SoumissionId = s.Id) AS TPSLignes,
           (SELECT CASE WHEN COUNT(*) = COUNT(l.TVQ) THEN SUM(l.TVQ) END FROM dbo.T469SoumissionLigne l WHERE l.SoumissionId = s.Id) AS TVQLignes
    FROM dbo.T468Soumission s
    LEFT JOIN dbo.T050Party p ON p.PartyGUID = s.PartyGUID AND p.CompanyGUID = s.CompanyGUID
    OUTER APPLY (SELECT TOP 1 pa.Address1, pa.Address2, pa.City, pa.PostalCode, pa.Phone, pa.Email
                 FROM dbo.T054PartyAddress pa
                 WHERE pa.PartyId = p.Id
                 ORDER BY CASE WHEN pa.AddressTypeId = 1 THEN 0 ELSE 1 END, pa.Id) a
    WHERE s.Id = @SoumissionId AND s.CompanyGUID = @CompanyGUID AND s.isDeleted = 0;

    SELECT l.LigneNo, ISNULL(l.ProduitNom, '') AS ProduitNom, l.Description, l.Quantite, l.PrixUnitaire, l.Montant
    FROM dbo.T469SoumissionLigne l
    JOIN dbo.T468Soumission s ON s.Id = l.SoumissionId
    WHERE s.Id = @SoumissionId AND s.CompanyGUID = @CompanyGUID AND s.isDeleted = 0
    ORDER BY l.LigneNo;
END

GO
