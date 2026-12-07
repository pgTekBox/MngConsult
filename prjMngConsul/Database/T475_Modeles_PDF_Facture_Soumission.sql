-- =============================================================================
-- T475 : 5 modèles de PDF au choix pour les factures clients et les soumissions
--   Paramètres (catégorie PDF, onglet « Facture » de wbfSetting) :
--     INV_MODELE   (STRING, menu)  Modèle des factures clients   défaut MODERNE
--     SOUM_MODELE  (STRING, menu)  Modèle des soumissions        défaut MODERNE
--   Valeurs : MODERNE, CLASSIQUE, MINIMAL, BANDEAU, COMPACT (InvoicePdfBuilder).
--
--   T060Document.PdfModele : le modèle avec lequel le PDF stocké a été produit.
--   s0255 / s0696 rendent PdfData = NULL quand ce modèle n'est plus celui choisi :
--   tous les appelants régénèrent alors le PDF (ils le font déjà quand il manque).
--   s0116 enregistre le modèle utilisé ; s0115 rend le modèle choisi (colonne Modele).
--   s1102GetSoumissionForPdf : la soumission, l'émetteur, le client et les lignes.
-- =============================================================================
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO

IF COL_LENGTH('dbo.T060Document', 'PdfModele') IS NULL
    ALTER TABLE dbo.T060Document ADD PdfModele VARCHAR(20) NULL;
GO

DECLARE @Model UNIQUEIDENTIFIER = '00000000-0000-0000-0000-000000000001';

INSERT INTO dbo.T100ParamComptable (ShortName, Name, ParamType, Categorie, Ordre, CompanyGUID)
SELECT v.ShortName, v.Name, v.ParamType, v.Categorie, v.Ordre, @Model
FROM (VALUES
    ('INV_MODELE',  N'Modèle des factures clients', 'STRING', 'PDF', 405),
    ('SOUM_MODELE', N'Modèle des soumissions',      'STRING', 'PDF', 406)
) v(ShortName, Name, ParamType, Categorie, Ordre)
WHERE NOT EXISTS (SELECT 1 FROM dbo.T100ParamComptable p
                  WHERE p.CompanyGUID = @Model AND p.ShortName = v.ShortName);

INSERT INTO dbo.T101ParamValues (T100Id, CompanyGUID, sVal)
SELECT t.Id, @Model, 'MODERNE'
FROM dbo.T100ParamComptable t
WHERE t.CompanyGUID = @Model AND t.ShortName IN ('INV_MODELE', 'SOUM_MODELE')
  AND NOT EXISTS (SELECT 1 FROM dbo.T101ParamValues x WHERE x.T100Id = t.Id AND x.CompanyGUID = @Model);
GO

;WITH src (ShortName, NameFr, NameEn, NameEs) AS (
    SELECT * FROM (VALUES
        ('INV_MODELE',  N'Modèle des factures clients', N'Customer invoice template', N'Plantilla de facturas de clientes'),
        ('SOUM_MODELE', N'Modèle des soumissions',      N'Quote template',            N'Plantilla de presupuestos')
    ) v(ShortName, NameFr, NameEn, NameEs)
)
MERGE dbo.T102ParamI18n AS t
USING src AS s ON t.ShortName = s.ShortName
WHEN MATCHED THEN UPDATE SET NameFr = s.NameFr, NameEn = s.NameEn, NameEs = s.NameEs
WHEN NOT MATCHED THEN INSERT (ShortName, NameFr, NameEn, NameEs) VALUES (s.ShortName, s.NameFr, s.NameEn, s.NameEs);
GO

-- Le modèle choisi par la compagnie (MODERNE si rien n'est choisi).
CREATE OR ALTER FUNCTION dbo.f1102ModelePdf(@CompanyGUID UNIQUEIDENTIFIER, @ShortName VARCHAR(50))
RETURNS VARCHAR(20)
AS
BEGIN
    RETURN ISNULL(NULLIF(LTRIM(RTRIM(dbo.fParamS(@CompanyGUID, @ShortName))), ''), 'MODERNE');
END
GO

CREATE OR ALTER PROCEDURE [dbo].[s0116SaveInvoicePdf]
    @InvoiceId  INT,
    @PdfData    VARBINARY(MAX),
    @FileName   VARCHAR(255),
    @Modele     VARCHAR(20) = NULL
AS
BEGIN
    SET NOCOUNT ON;

    UPDATE dbo.T060Document
    SET PdfData         = @PdfData,
        PdfFileName     = @FileName,
        PdfGeneratedOn  = GETDATE(),
        PdfContentType  = 'application/pdf',
        PdfModele       = @Modele
    WHERE Id = @InvoiceId;
END
GO

-- PdfData = NULL si le PDF stocké a été produit avec un autre modèle que celui choisi.
CREATE OR ALTER PROCEDURE [dbo].[s0255GetInvoice] @imageGUID UNIQUEIDENTIFIER
AS
BEGIN
    SET NOCOUNT ON;
    SELECT d.[Id], d.[Created],
           CASE WHEN ISNULL(d.PdfModele, 'MODERNE') = dbo.f1102ModelePdf(d.CompanyGUID, 'INV_MODELE')
                THEN d.[PdfData] END AS PdfData,
           d.[PdfFileName], d.PdfContentType
    FROM [dbo].[T060Document] d
    WHERE d.[DocumentGUID] = @imageGUID;
END
GO

CREATE OR ALTER PROCEDURE dbo.s0696GetInvoiceForEmail
    @InvoiceId INT
AS
BEGIN
    SET NOCOUNT ON;

    SELECT
        d.Id,
        d.DocumentNumber,
        d.DocumentGUID,
        d.CompanyGUID,
        d.Email,
        d.Total,
        (d.Total - ISNULL((SELECT SUM(rd.MontantImpute)
                           FROM dbo.T141ReglementDocument rd
                           WHERE rd.documentid = d.Id), 0)) AS ResteAPayer,
        CASE WHEN ISNULL(d.PdfModele, 'MODERNE') = dbo.f1102ModelePdf(d.CompanyGUID, 'INV_MODELE')
             THEN d.PdfData END AS PdfData,
        d.PdfContentType,
        d.PdfFileName,
        dbo.fCompanyName(d.CompanyGUID) AS CompanyName
    FROM dbo.T060Document d
    WHERE d.Id = @InvoiceId;
END
GO

CREATE OR ALTER PROCEDURE [dbo].[s0115GetInvoiceForPdf]
    @InvoiceId INT
AS
BEGIN
    SET NOCOUNT ON;

    SELECT
        d.Id, d.DocumentNumber, d.DocumentDate, d.DueDate,
        d.Name, d.DisplayName, d.Address1, d.Address2, d.City, d.State,
        d.Country, d.PostalCode, d.Phone, d.Email,
        d.SubTotal, d.TPS, d.TVQ, d.Total, d.ComptabilisationStatus,
        (d.Total - ISNULL((SELECT SUM([MontantImpute]) FROM [T141ReglementDocument] WHERE documentid = d.Id), 0)) AS ResteAPayer,
        d.CompanyGUID,
        dbo.fCompanyName(d.CompanyGUID)               AS CoName,
        dbo.fParamS(d.CompanyGUID, 'TRADE_NAME')      AS CoTradeName,
        dbo.fParamS(d.CompanyGUID, 'ADDR1')           AS CoAddr1,
        dbo.fParamS(d.CompanyGUID, 'ADDR2')           AS CoAddr2,
        dbo.fParamS(d.CompanyGUID, 'CITY')            AS CoCity,
        dbo.fParamS(d.CompanyGUID, 'PROVINCE')        AS CoProvince,
        dbo.fParamS(d.CompanyGUID, 'POSTAL')          AS CoPostal,
        dbo.fParamS(d.CompanyGUID, 'COUNTRY')         AS CoCountry,
        dbo.fParamS(d.CompanyGUID, 'PHONE')           AS CoPhone,
        dbo.fParamS(d.CompanyGUID, 'MAIL_FROM_EMAIL') AS CoEmail,
        dbo.fParamS(d.CompanyGUID, 'GST_NO')          AS CoGstNo,
        dbo.fParamS(d.CompanyGUID, 'QST_NO')          AS CoQstNo,
        dbo.fParamS(d.CompanyGUID, 'HST_NO')          AS CoHstNo,
        dbo.fParamS(d.CompanyGUID, 'PDF_PAYMENT_TERMS') AS CoPaymentTerms,
        dbo.fParamS(d.CompanyGUID, 'PDF_NOTES')       AS CoNotes,
        (SELECT TOP 1 c.Logo FROM dbo.T010Company c WHERE c.CompanyGUID = d.CompanyGUID) AS CoLogo,
        dbo.f1102ModelePdf(d.CompanyGUID, 'INV_MODELE') AS Modele
    FROM dbo.T060Document d
    WHERE d.Id = @InvoiceId;

    SELECT
        l.Id, l.Ordre, ISNULL(p.Name, '') AS ProductName,
        l.[Description], l.Qty, l.UnitPrice, l.Amount
    FROM dbo.T061DocumentLine l
    LEFT JOIN dbo.T075Products p ON p.Id = l.ProductId
    WHERE l.DocumentId = @InvoiceId
    ORDER BY l.Ordre, l.Id;
END;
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
           ISNULL(dbo.fGetTX('TPS', 2), 0) AS TauxTPS,
           ISNULL(dbo.fGetTX('TVQ', 2), 0) AS TauxTVQ,
           (SELECT ISNULL(SUM(l.Montant), 0) FROM dbo.T469SoumissionLigne l
             WHERE l.SoumissionId = s.Id AND ISNULL(l.Taxable, 0) = 1) AS BaseTaxable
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
