-- T468 — Revenus › Soumissions
-- Les soumissions (devis) d'une compagnie : T468Soumission (en-tête) et T469SoumissionLigne.
-- Une soumission n'est pas comptable : elle ne passe pas au grand livre.
-- Les soumissions importées de QuickBooks Online (staging.PieceCommercialeImport, Genre
-- 'Soumission', versées par l'import Apideck) y sont recopiées par s1092, idempotent par
-- (CompanyGUID, SourceSysteme, SourceExterneId).
--   s1092VerserSoumissionsImport : recopie les soumissions importées non encore versées,
--                                  et relie celles devenues factures.
--   s1093GetSoumissions          : la liste (recherche + statut), bornée à la compagnie.
--   s1094GetSoumissionLignes     : les lignes d'une soumission de la compagnie.
-- Statuts : OUVERTE, ACCEPTEE, REFUSEE, ANNULEE, FACTUREE (EXPIREE se calcule à la lecture :
-- ouverte et date d'expiration passée).
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID('dbo.T468Soumission') IS NULL
BEGIN
    CREATE TABLE dbo.T468Soumission (
        Id                INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_T468Soumission PRIMARY KEY,
        SoumissionGUID    UNIQUEIDENTIFIER NOT NULL CONSTRAINT DF_T468_GUID DEFAULT NEWID(),
        CompanyGUID       UNIQUEIDENTIFIER NOT NULL,
        PartyGUID         UNIQUEIDENTIFIER NULL,
        TiersNom          NVARCHAR(250) NULL,
        Numero            NVARCHAR(50) NULL,
        DateSoumission    DATE NULL,
        DateExpiration    DATE NULL,
        Statut            VARCHAR(20) NOT NULL CONSTRAINT DF_T468_Statut DEFAULT 'OUVERTE',
        SousTotal         DECIMAL(18,2) NOT NULL CONSTRAINT DF_T468_SousTotal DEFAULT 0,
        TotalTaxes        DECIMAL(18,2) NOT NULL CONSTRAINT DF_T468_Taxes DEFAULT 0,
        Total             DECIMAL(18,2) NOT NULL CONSTRAINT DF_T468_Total DEFAULT 0,
        Devise            VARCHAR(3) NULL,
        FactureDocumentId INT NULL,          -- T060Document.Id de la facture tirée de la soumission
        SourceSysteme     VARCHAR(20) NULL,  -- 'QBO' pour une soumission importée
        SourceExterneId   NVARCHAR(100) NULL,
        StatutSource      VARCHAR(30) NULL,  -- le statut d'origine (draft, rejected, void…)
        Created           DATETIME NOT NULL CONSTRAINT DF_T468_Created DEFAULT GETDATE(),
        isDeleted         BIT NOT NULL CONSTRAINT DF_T468_isDeleted DEFAULT 0
    );
    CREATE INDEX IX_T468_Company ON dbo.T468Soumission (CompanyGUID, isDeleted, DateSoumission);
    CREATE UNIQUE INDEX UX_T468_Source ON dbo.T468Soumission (CompanyGUID, SourceSysteme, SourceExterneId)
        WHERE SourceExterneId IS NOT NULL;
END
GO

IF OBJECT_ID('dbo.T469SoumissionLigne') IS NULL
BEGIN
    CREATE TABLE dbo.T469SoumissionLigne (
        Id            INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_T469SoumissionLigne PRIMARY KEY,
        SoumissionId  INT NOT NULL CONSTRAINT FK_T469_T468 REFERENCES dbo.T468Soumission (Id),
        LigneNo       INT NOT NULL,
        Description   NVARCHAR(MAX) NULL,
        ProduitNom    NVARCHAR(250) NULL,
        Quantite      DECIMAL(18,4) NULL,
        PrixUnitaire  DECIMAL(18,4) NULL,
        Montant       DECIMAL(18,2) NOT NULL CONSTRAINT DF_T469_Montant DEFAULT 0,
        TaxeCode      NVARCHAR(50) NULL,
        Created       DATETIME NOT NULL CONSTRAINT DF_T469_Created DEFAULT GETDATE()
    );
    CREATE INDEX IX_T469_Soumission ON dbo.T469SoumissionLigne (SoumissionId, LigneNo);
END
GO

CREATE OR ALTER PROCEDURE dbo.s1092VerserSoumissionsImport
    @CompanyGUID UNIQUEIDENTIFIER
AS
BEGIN
    SET NOCOUNT ON;
    -- La dernière version importée de chaque soumission, avec son client et sa facture.
    DECLARE @src TABLE (StagingId INT, ExterneId NVARCHAR(100), PartyGUID UNIQUEIDENTIFIER, FactureId INT);

    INSERT @src (StagingId, ExterneId)
    SELECT x.Id, x.ExterneId
    FROM (SELECT s.Id, s.ExterneId,
                 ROW_NUMBER() OVER (PARTITION BY s.ExterneId ORDER BY s.Id DESC) AS rn
          FROM staging.PieceCommercialeImport s
          WHERE s.CompanyGUID = @CompanyGUID AND s.Genre = 'Soumission'
            AND s.ExterneId IS NOT NULL AND ISNULL(s.Statut, '') <> 'Error') x
    WHERE x.rn = 1;

    -- Le client : celui de la pièce s'il est connu, sinon le client importé de même identifiant source.
    UPDATE r SET PartyGUID = COALESCE(s.PartyGUID,
        (SELECT TOP 1 t.PartyGUID
         FROM staging.PartyImport p
         JOIN staging.ImportFiles f ON f.Id = p.ImportFileId
         JOIN dbo.T050Party t ON t.Id = p.MigratedToPartyId
         WHERE f.CompanyGUID = @CompanyGUID AND p.TypeImport = 'Client' AND p.Status <> 'Error'
           AND p.SourceId = s.TiersExterneId AND t.CompanyGUID = @CompanyGUID
         ORDER BY p.Id DESC))
    FROM @src r JOIN staging.PieceCommercialeImport s ON s.Id = r.StagingId;

    -- La facture tirée de la soumission (invoice_id du JSON source → facture importée).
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

    DECLARE @nouv TABLE (Id INT, StagingId INT);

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
    OUTPUT inserted.Id, v.StagingId INTO @nouv (Id, StagingId);

    INSERT dbo.T469SoumissionLigne (SoumissionId, LigneNo, Description, ProduitNom, Quantite, PrixUnitaire, Montant, TaxeCode)
    SELECT n.Id, l.LigneNo, l.Description, l.ProduitNom, l.Quantite, l.PrixUnitaire, ISNULL(l.Montant, 0), l.TaxeCode
    FROM @nouv n JOIN staging.PieceCommercialeImportLigne l ON l.EnteteId = n.StagingId;

    -- Une soumission déjà versée dont la facture est arrivée depuis : la relier.
    UPDATE t SET FactureDocumentId = r.FactureId, Statut = 'FACTUREE'
    FROM dbo.T468Soumission t
    JOIN @src r ON t.CompanyGUID = @CompanyGUID AND t.SourceSysteme = 'QBO' AND t.SourceExterneId = r.ExterneId
    WHERE t.FactureDocumentId IS NULL AND r.FactureId IS NOT NULL;

    SELECT COUNT(*) AS NbVersees FROM @nouv;
END
GO

CREATE OR ALTER PROCEDURE dbo.s1093GetSoumissions
    @CompanyGUID UNIQUEIDENTIFIER,
    @Search      NVARCHAR(200) = '',
    @Statut      VARCHAR(20) = ''   -- '' = toutes ; OUVERTE, EXPIREE, ACCEPTEE, REFUSEE, ANNULEE, FACTUREE
AS
BEGIN
    SET NOCOUNT ON;
    SET @Search = LTRIM(RTRIM(ISNULL(@Search, '')));
    SELECT q.*
    FROM (
        SELECT s.Id, s.SoumissionGUID, s.Numero, s.DateSoumission, s.DateExpiration,
               CASE WHEN s.Statut = 'OUVERTE' AND s.DateExpiration < CAST(GETDATE() AS DATE)
                    THEN 'EXPIREE' ELSE s.Statut END AS Statut,
               s.SousTotal, s.TotalTaxes, s.Total, s.Devise, s.SourceSysteme, s.PartyGUID,
               COALESCE(NULLIF(p.DisplayName, ''), p.Name, s.TiersNom) AS Client,
               s.FactureDocumentId, d.DocumentNumber AS FactureNumero,
               (SELECT COUNT(*) FROM dbo.T469SoumissionLigne l WHERE l.SoumissionId = s.Id) AS NbLignes,
               (SELECT TOP 1 LEFT(ISNULL(NULLIF(l.ProduitNom, ''), l.Description), 120)
                FROM dbo.T469SoumissionLigne l WHERE l.SoumissionId = s.Id ORDER BY l.LigneNo) AS Resume
        FROM dbo.T468Soumission s
        LEFT JOIN dbo.T050Party p ON p.PartyGUID = s.PartyGUID AND p.CompanyGUID = @CompanyGUID
        LEFT JOIN dbo.T060Document d ON d.Id = s.FactureDocumentId AND d.CompanyGUID = @CompanyGUID
        WHERE s.CompanyGUID = @CompanyGUID AND s.isDeleted = 0
    ) q
    WHERE (@Statut = '' OR q.Statut = @Statut)
      AND (@Search = ''
           OR q.Numero LIKE '%' + @Search + '%'
           OR q.Client LIKE '%' + @Search + '%'
           OR q.FactureNumero LIKE '%' + @Search + '%'
           OR EXISTS (SELECT 1 FROM dbo.T469SoumissionLigne l
                      WHERE l.SoumissionId = q.Id
                        AND (l.Description LIKE '%' + @Search + '%' OR l.ProduitNom LIKE '%' + @Search + '%')))
    ORDER BY q.DateSoumission DESC, q.Id DESC;
END
GO

CREATE OR ALTER PROCEDURE dbo.s1094GetSoumissionLignes
    @CompanyGUID  UNIQUEIDENTIFIER,
    @SoumissionId INT = NULL   -- NULL = les lignes de toutes les soumissions de la compagnie
AS
BEGIN
    SET NOCOUNT ON;
    SELECT l.Id, l.SoumissionId, l.LigneNo, l.Description, l.ProduitNom, l.Quantite, l.PrixUnitaire, l.Montant, l.TaxeCode
    FROM dbo.T469SoumissionLigne l
    JOIN dbo.T468Soumission s ON s.Id = l.SoumissionId
    WHERE (@SoumissionId IS NULL OR s.Id = @SoumissionId) AND s.CompanyGUID = @CompanyGUID AND s.isDeleted = 0
    ORDER BY l.SoumissionId, l.LigneNo;
END
GO
