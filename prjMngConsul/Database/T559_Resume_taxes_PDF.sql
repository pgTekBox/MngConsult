/* =====================================================================
   T559 : résumé des taxes par code dans les PDF (facture, soumission)
   - s0115GetInvoiceForPdf et s1102GetSoumissionForPdf : TPS et TVQ de
     chaque ligne (LigneTPS, LigneTVQ) en plus du code (T558).
   ===================================================================== */
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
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
        (SELECT NomT1 FROM dbo.f1127RegimeTaxeTiers(d.CompanyGUID, CASE WHEN d.DocumentTypeId IN (1, 3) THEN d.PartyGUID END, CAST(d.DocumentDate AS DATE))) AS NomT1,
        (SELECT NomT2 FROM dbo.f1127RegimeTaxeTiers(d.CompanyGUID, CASE WHEN d.DocumentTypeId IN (1, 3) THEN d.PartyGUID END, CAST(d.DocumentDate AS DATE))) AS NomT2,
        (SELECT Regime FROM dbo.f1127RegimeTaxeTiers(d.CompanyGUID, CASE WHEN d.DocumentTypeId IN (1, 3) THEN d.PartyGUID END, CAST(d.DocumentDate AS DATE))) AS RegimeTaxe,
        (SELECT TauxT1 FROM dbo.f1127RegimeTaxeTiers(d.CompanyGUID, CASE WHEN d.DocumentTypeId IN (1, 3) THEN d.PartyGUID END, CAST(d.DocumentDate AS DATE))) AS TauxT1,
        (SELECT TauxT2 FROM dbo.f1127RegimeTaxeTiers(d.CompanyGUID, CASE WHEN d.DocumentTypeId IN (1, 3) THEN d.PartyGUID END, CAST(d.DocumentDate AS DATE))) AS TauxT2,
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
        l.[Description], l.Qty, l.UnitPrice, l.Amount,
        ISNULL(k.[Nom], '') AS TaxeCode,   -- T558
        ISNULL(l.[TPS], 0) AS LigneTPS, ISNULL(l.[TVQ], 0) AS LigneTVQ   -- T559
    FROM dbo.T061DocumentLine l
    LEFT JOIN dbo.T075Products p ON p.Id = l.ProductId
    LEFT JOIN dbo.T553TaxeCode k ON k.[Id] = l.[TaxeCodeId]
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

    SELECT l.LigneNo, ISNULL(l.ProduitNom, '') AS ProduitNom, l.Description, l.Quantite, l.PrixUnitaire, l.Montant,
           ISNULL(k.[Nom], '') AS TaxeCode,   -- T558
        ISNULL(l.[TPS], 0) AS LigneTPS, ISNULL(l.[TVQ], 0) AS LigneTVQ   -- T559
    FROM dbo.T469SoumissionLigne l
    LEFT JOIN dbo.T553TaxeCode k ON k.[Id] = l.[TaxeCodeId]
    JOIN dbo.T468Soumission s ON s.Id = l.SoumissionId
    WHERE s.Id = @SoumissionId AND s.CompanyGUID = @CompanyGUID AND s.isDeleted = 0
    ORDER BY l.LigneNo;
END

GO
