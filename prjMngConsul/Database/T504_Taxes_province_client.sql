-- =============================================================================
-- T504 : taxes des factures selon la province du CLIENT (lieu de fourniture)
--   * TPS / TVH : suit la province du client (Québec → TPS 5 %, Ontario → TVH 13 %…)
--   * TVQ / TVP / TVD : seulement si le client est dans la province de la compagnie
--     (la compagnie n'est inscrite qu'à la taxe provinciale de sa propre province)
--   * client hors Canada : exportation détaxée (0 %)
--   * adresse sans province connue, ou pas de client : province de la compagnie
--   f1126RegimeTaxeProvince (régime d'une province donnée), f1125RegimeTaxe (compagnie,
--   réécrite sur f1126), f1127RegimeTaxeTiers (document d un client), s1128GetRegimeTaxeTiers, f1129ProvinceTiers.
--   Ventes (types 1 et 3), soumissions, brouillons d'agenda, PDF, comptabilisation.
--   Les achats gardent la province de la compagnie.
-- =============================================================================
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

CREATE OR ALTER FUNCTION dbo.f1126RegimeTaxeProvince (@CompanyGUID UNIQUEIDENTIFIER, @Code VARCHAR(4), @Date DATE)
RETURNS TABLE
AS
RETURN
    WITH S AS (
        SELECT CASE WHEN UPPER(LTRIM(RTRIM(ISNULL(@Code, '')))) IN ('QC','ON','AB','BC','MB','NB','NL','NT','NS','NU','PE','SK','YT')
                    THEN UPPER(LTRIM(RTRIM(@Code))) ELSE 'QC' END AS Code
    ), E AS (
        SELECT s.Code,
               CASE s.Code WHEN 'QC' THEN 2 WHEN 'ON' THEN 3 WHEN 'AB' THEN 4 WHEN 'BC' THEN 5 WHEN 'MB' THEN 6
                           WHEN 'NB' THEN 7 WHEN 'NL' THEN 8 WHEN 'NT' THEN 9 WHEN 'NS' THEN 10 WHEN 'NU' THEN 11
                           WHEN 'PE' THEN 12 WHEN 'SK' THEN 13 WHEN 'YT' THEN 14 END AS StateId,
               CASE WHEN s.Code IN ('ON','NB','NS','NL','PE') THEN 'TVH'
                    WHEN s.Code IN ('BC','SK','MB') THEN 'PST'
                    WHEN s.Code IN ('AB','NT','NU','YT') THEN 'TPS'
                    ELSE 'QC' END AS Regime
          FROM S s
    )
    SELECT e.Code AS Province, e.StateId, e.Regime,
           CAST(ISNULL(t.TPS_Rate, 0) AS DECIMAL(18,6)) AS TauxT1,
           CAST(CASE WHEN e.Regime IN ('QC','PST') THEN ISNULL(t.TVQ_Rate, 0) ELSE 0 END AS DECIMAL(18,6)) AS TauxT2,
           CAST(CASE WHEN e.Regime = 'TVH' THEN 'TVH' ELSE 'TPS' END AS VARCHAR(10)) AS NomT1,
           CAST(CASE e.Code WHEN 'QC' THEN 'TVQ' WHEN 'BC' THEN 'TVP' WHEN 'SK' THEN 'TVP' WHEN 'MB' THEN 'TVD' ELSE '' END AS VARCHAR(10)) AS NomT2,
           CAST(CASE WHEN e.Regime = 'QC' THEN 'RQ' ELSE 'ARC' END AS VARCHAR(10)) AS Organisme1,
           CAST(CASE WHEN e.Regime = 'QC' THEN 'RQ' WHEN e.Regime = 'PST' THEN e.Code ELSE '' END AS VARCHAR(10)) AS Organisme2
      FROM E e
      OUTER APPLY (SELECT TOP 1 r.TPS_Rate, r.TVQ_Rate
                     FROM dbo.T069TaxeRate r
                    WHERE r.StateId = e.StateId
                      AND r.CompanyGUID IN (@CompanyGUID, CAST('00000000-0000-0000-0000-000000000001' AS UNIQUEIDENTIFIER))
                      AND r.DateValide <= ISNULL(@Date, CAST(GETDATE() AS DATE))
                    ORDER BY CASE WHEN r.CompanyGUID = @CompanyGUID THEN 0 ELSE 1 END, r.DateValide DESC) t;
GO

-- Régime de la compagnie (sa province) : inchangé pour les appelants (rapport de taxe, achats)
CREATE OR ALTER FUNCTION dbo.f1125RegimeTaxe (@CompanyGUID UNIQUEIDENTIFIER, @Date DATE)
RETURNS TABLE
AS
RETURN
    SELECT r.Province, r.StateId, r.Regime, r.TauxT1, r.TauxT2, r.NomT1, r.NomT2, r.Organisme1, r.Organisme2
      FROM dbo.f1126RegimeTaxeProvince(@CompanyGUID, ISNULL(NULLIF(dbo.fParamS(@CompanyGUID, 'PROVINCE'), ''), 'QC'), @Date) r;
GO

-- Province du client (adresse avec province d abord, facturation d abord) : code QC/ON/…, EX hors Canada, NULL inconnue
CREATE OR ALTER FUNCTION dbo.f1129ProvinceTiers (@CompanyGUID UNIQUEIDENTIFIER, @PartyGUID UNIQUEIDENTIFIER)
RETURNS TABLE
AS
RETURN
    SELECT TOP 1
           CAST(CASE pa.StateId WHEN 2 THEN 'QC' WHEN 3 THEN 'ON' WHEN 4 THEN 'AB' WHEN 5 THEN 'BC' WHEN 6 THEN 'MB'
                              WHEN 7 THEN 'NB' WHEN 8 THEN 'NL' WHEN 9 THEN 'NT' WHEN 10 THEN 'NS' WHEN 11 THEN 'NU'
                              WHEN 12 THEN 'PE' WHEN 13 THEN 'SK' WHEN 14 THEN 'YT'
                ELSE CASE WHEN ISNULL(pa.StateId, 1) > 1 AND ISNULL(st.CountryId, 1) <> 1 THEN 'EX'
                          WHEN ISNULL(pa.StateId, 1) <= 1 AND pa.CountryId = 2 THEN 'EX' END END AS VARCHAR(4)) AS Code
      FROM dbo.T050Party p
      JOIN dbo.T054PartyAddress pa ON pa.PartyId = p.Id
      LEFT JOIN dbo.T053State st ON st.Id = pa.StateId
     WHERE @PartyGUID IS NOT NULL AND p.PartyGUID = @PartyGUID AND p.CompanyGUID = @CompanyGUID
     ORDER BY CASE WHEN ISNULL(pa.StateId, 1) > 1 THEN 0 ELSE 1 END,
              CASE WHEN pa.AddressTypeId = 1 THEN 0 ELSE 1 END, pa.Id;
GO

-- Régime d'un document de vente : province du client (adresse de facturation d'abord).
-- @PartyGUID NULL → régime de la compagnie (mêmes valeurs que f1125).
CREATE OR ALTER FUNCTION dbo.f1127RegimeTaxeTiers (@CompanyGUID UNIQUEIDENTIFIER, @PartyGUID UNIQUEIDENTIFIER, @Date DATE)
RETURNS TABLE
AS
RETURN
    WITH L AS (
        SELECT Code FROM dbo.f1129ProvinceTiers(@CompanyGUID, @PartyGUID)
    ), C AS (
        SELECT * FROM dbo.f1125RegimeTaxe(@CompanyGUID, @Date)
    ), X AS (
        SELECT c.Province AS ProvinceCie, c.Organisme1 AS OrgCie, l.Code AS CodeClient
          FROM C c LEFT JOIN L l ON 1 = 1
    )
    SELECT CAST(CASE WHEN x.CodeClient = 'EX' THEN 'EX' ELSE t.Province END AS VARCHAR(4)) AS Province,
           t.StateId,
           CAST(CASE WHEN x.CodeClient = 'EX' THEN 'EXP'
                     WHEN t.Province = x.ProvinceCie THEN t.Regime
                     WHEN t.Regime = 'TVH' THEN 'TVH' ELSE 'TPS' END AS VARCHAR(4)) AS Regime,
           CAST(CASE WHEN x.CodeClient = 'EX' THEN 0 ELSE t.TauxT1 END AS DECIMAL(18,6)) AS TauxT1,
           CAST(CASE WHEN x.CodeClient = 'EX' OR t.Province <> x.ProvinceCie THEN 0 ELSE t.TauxT2 END AS DECIMAL(18,6)) AS TauxT2,
           t.NomT1,
           CAST(CASE WHEN x.CodeClient = 'EX' OR t.Province <> x.ProvinceCie THEN '' ELSE t.NomT2 END AS VARCHAR(10)) AS NomT2,
           x.OrgCie AS Organisme1,
           CAST(CASE WHEN x.CodeClient = 'EX' OR t.Province <> x.ProvinceCie THEN '' ELSE t.Organisme2 END AS VARCHAR(10)) AS Organisme2,
           x.ProvinceCie,
           CAST(CASE WHEN x.CodeClient IS NULL OR x.CodeClient = x.ProvinceCie THEN 0 ELSE 1 END AS BIT) AS HorsProvince
      FROM X x
     CROSS APPLY dbo.f1126RegimeTaxeProvince(@CompanyGUID, CASE WHEN x.CodeClient IS NULL OR x.CodeClient = 'EX' THEN x.ProvinceCie ELSE x.CodeClient END, @Date) t;
GO

CREATE OR ALTER PROCEDURE dbo.s1128GetRegimeTaxeTiers
    @CompanyGUID UNIQUEIDENTIFIER,
    @PartyGUID   UNIQUEIDENTIFIER = NULL,
    @Date        DATE = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SELECT * FROM dbo.f1127RegimeTaxeTiers(@CompanyGUID, @PartyGUID, ISNULL(@Date, CAST(GETDATE() AS DATE)));
END
GO

/*
    exec sp_RecalculerTotauxDocument 92
    select [SubTotal],[TPS] ,[TVQ]   from [dbo].[T060Document] where id = 92
	SELECT *   FROM  [T061DocumentLine]  where documentid = 92
*/
CREATE OR ALTER PROCEDURE [dbo].[sp_RecalculerTotauxDocument]
    @DocumentId INT
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE
        @SousTotal DECIMAL(15,2) = 0,
        @SousTotalTaxable DECIMAL(15,2) = 0,
        @TPS DECIMAL(15,2) = 0,
        @TVQ DECIMAL(15,2) = 0,
        @Total DECIMAL(15,2) = 0,
        @StateId INT = 2,
        @TauxTPS DECIMAL(18,6),
        @TauxTVQ DECIMAL(18,6);

    -- T503 : taux selon la province de la compagnie du document, à la date du document
    DECLARE @Cie UNIQUEIDENTIFIER, @DateDoc DATE, @PartyVente UNIQUEIDENTIFIER;
    -- T504 : vente (facture, avoir client) → province du client
    SELECT @Cie = [CompanyGUID], @DateDoc = CAST(ISNULL([DocumentDate], GETDATE()) AS DATE),
           @PartyVente = CASE WHEN [DocumentTypeId] IN (1, 3) THEN [PartyGUID] END
      FROM dbo.T060Document WHERE [Id] = @DocumentId;
    SELECT @TauxTPS = TauxT1, @TauxTVQ = TauxT2, @StateId = StateId FROM dbo.f1127RegimeTaxeTiers(@Cie, @PartyVente, @DateDoc);
    SET @TauxTPS = ISNULL(@TauxTPS, 0);
    SET @TauxTVQ = ISNULL(@TauxTVQ, 0);

    -- Met à jour les taxes ligne par ligne
    UPDATE l
    SET
        l.TPS =
            CASE 
                WHEN s.TaxStatus = 'TAXABLE' THEN ROUND(ISNULL(l.Amount, 0) * @TauxTPS, 2)
                ELSE 0
            END,
        l.TVQ =
            CASE 
                WHEN s.TaxStatus = 'TAXABLE' THEN ROUND(ISNULL(l.Amount, 0) * @TauxTVQ, 2)
                ELSE 0
            END,
        l.Total =
            ISNULL(l.Amount, 0)
            + CASE 
                WHEN s.TaxStatus = 'TAXABLE' THEN ROUND(ISNULL(l.Amount, 0) * @TauxTPS, 2)
                ELSE 0
              END
            + CASE 
                WHEN s.TaxStatus = 'TAXABLE' THEN ROUND(ISNULL(l.Amount, 0) * @TauxTVQ, 2)
                ELSE 0
              END
    FROM dbo.T061DocumentLine l
    -- T467 : taxable selon le CODE du statut (T068 est copiée par compagnie :
    -- l'Id 1 n'est le statut Taxable que de la compagnie modèle).
    LEFT JOIN dbo.T068TaxeStatus s ON s.Id = l.TaxeStatus
    WHERE l.DocumentId = @DocumentId;

    -- Recalcule à partir des lignes
    SELECT
        @SousTotal = ISNULL(SUM(ISNULL(l.Amount, 0)), 0),
        @SousTotalTaxable = ISNULL(SUM(CASE WHEN s.TaxStatus = 'TAXABLE' THEN ISNULL(l.Amount, 0) ELSE 0 END), 0),
        @TPS = ISNULL(SUM(ISNULL(l.TPS, 0)), 0),
        @TVQ = ISNULL(SUM(ISNULL(l.TVQ, 0)), 0)
    FROM dbo.T061DocumentLine l
    -- T467 : taxable selon le CODE du statut (T068 est copiée par compagnie :
    -- l'Id 1 n'est le statut Taxable que de la compagnie modèle).
    LEFT JOIN dbo.T068TaxeStatus s ON s.Id = l.TaxeStatus
    WHERE l.DocumentId = @DocumentId;

    SET @Total = @SousTotal + @TPS + @TVQ;

    UPDATE dbo.T060Document
    SET
        SubTotal = @SousTotal,
        TPS = @TPS,
        TVQ = @TVQ,
        Total = @Total
    WHERE Id = @DocumentId;

    --SELECT
    --    @SousTotal AS SubTotal,
    --    @SousTotalTaxable AS SousTotalTaxable,
    --    @SousTotal - @SousTotalTaxable AS SousTotalNonTaxable,
    --    @TPS AS TPS,
    --    @TVQ AS TVQ,
    --    @Total AS Total;
END;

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

    DECLARE @tps DECIMAL(18,6) = ISNULL((SELECT TauxT1 FROM dbo.f1127RegimeTaxeTiers(@CompanyGUID, @PartyGUID, CAST(GETDATE() AS DATE))), 0),
            @tvq DECIMAL(18,6) = ISNULL((SELECT TauxT2 FROM dbo.f1127RegimeTaxeTiers(@CompanyGUID, @PartyGUID, CAST(GETDATE() AS DATE))), 0);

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

    INSERT dbo.T469SoumissionLigne (SoumissionId, LigneNo, ProductId, ProduitNom, Description, Quantite, PrixUnitaire, Montant, Taxable)
    SELECT @SoumissionId, No, ProductId, ProduitNom, Description, Quantite, PrixUnitaire, Montant, Taxable FROM @l;
    COMMIT;

    SELECT @SoumissionId AS SoumissionId;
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

-- 2) Proc : créer (ou rafraîchir) la facture brouillon liée au RDV
CREATE OR ALTER PROCEDURE dbo.s0970CreateDraftInvoiceFromAppointment
    @AppointmentId INT,
    @CompanyGUID   UNIQUEIDENTIFIER,
    @NewId         INT = 0 OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET @NewId = 0;

    -- Le RDV : client (optionnel) + service (type) + date
    DECLARE @CustomerId INT, @ProductId INT, @StartDt DATETIME;
    SELECT @CustomerId = a.CustomerId,
           @ProductId  = a.AppointmentTypeId,
           @StartDt    = a.StartDateTime
    FROM dbo.Appointments a
    WHERE a.Id = @AppointmentId AND a.CompanyGUID = @CompanyGUID AND a.IsDeleted = 0;

    -- Le SERVICE est le déclencheur : sans service, pas de facture.
    IF @ProductId IS NULL RETURN;

    -- Le client (facultatif) : repris s'il est présent sur le RDV.
    DECLARE @PartyGUID UNIQUEIDENTIFIER = NULL, @PartyName NVARCHAR(200) = NULL, @PartyDisplay NVARCHAR(200) = NULL;
    IF @CustomerId IS NOT NULL
        SELECT @PartyGUID    = p.PartyGUID,
               @PartyName    = p.Name,
               @PartyDisplay = ISNULL(p.DisplayName, p.Name)
        FROM dbo.T050Party p WHERE p.Id = @CustomerId;

    -- Le service (produit)
    DECLARE @ProdName NVARCHAR(400), @Prix DECIMAL(18,4), @TaxeStatusId INT, @Compte NVARCHAR(50);
    SELECT @ProdName     = pr.Name,
           @Prix         = ISNULL(pr.Prix, 0),
           @TaxeStatusId = ISNULL(pr.TaxeStatusId, 1),
           @Compte       = ISNULL(pr.CompteVente, '4000')
    FROM dbo.T075Products pr WHERE pr.Id = @ProductId;
    IF @ProdName IS NULL RETURN;

    -- Montants (TaxeStatusId = 1 => taxable : TPS 5 %, TVQ 9,975 %)
    DECLARE @Qty DECIMAL(18,4) = 1,
            @UnitPrice DECIMAL(18,4) = @Prix,
            @Amount DECIMAL(18,4);
    SET @Amount = @Qty * @UnitPrice;
    -- T467 : taxable selon le code du statut, pas l'Id 1 (statuts copiés par compagnie).
    DECLARE @Taxable BIT = CASE WHEN EXISTS (SELECT 1 FROM dbo.T068TaxeStatus s WHERE s.Id = @TaxeStatusId AND s.TaxStatus = 'TAXABLE') THEN 1 ELSE 0 END;
    -- T503 : taux selon la province de la compagnie
    DECLARE @T1 DECIMAL(18,6) = 0, @T2 DECIMAL(18,6) = 0;
    SELECT @T1 = TauxT1, @T2 = TauxT2 FROM dbo.f1127RegimeTaxeTiers(@CompanyGUID, @PartyGUID, CAST(ISNULL(@StartDt, GETDATE()) AS DATE));
    DECLARE @TPS DECIMAL(18,4) = CASE WHEN @Taxable = 1 THEN ROUND(@Amount * @T1, 2) ELSE 0 END;
    DECLARE @TVQ DECIMAL(18,4) = CASE WHEN @Taxable = 1 THEN ROUND(@Amount * @T2, 2) ELSE 0 END;
    DECLARE @Total DECIMAL(18,4) = @Amount + @TPS + @TVQ;

    -- Une facture est-elle déjà liée à ce RDV ?
    DECLARE @DocId INT = NULL, @Comptab VARCHAR(20) = NULL;
    SELECT TOP 1 @DocId = Id, @Comptab = ComptabilisationStatus
    FROM dbo.T060Document
    WHERE AppointmentId = @AppointmentId AND DocumentTypeId = 1
    ORDER BY Id;

    -- Déjà comptabilisée : ne rien toucher.
    IF @DocId IS NOT NULL AND @Comptab = 'COMPTABILISE'
    BEGIN
        SET @NewId = @DocId;
        RETURN;
    END

    IF @DocId IS NULL
    BEGIN
        -- Nouvelle facture brouillon
        INSERT dbo.T060Document
            (CompanyGUID, PartyGUID, DocumentTypeId, StatusId, SourceId,
             ComptabilisationStatus, DocumentDate, DueDate, DocumentNumber,
             SubTotal, TPS, TVQ, Total, Name, DisplayName, AppointmentId)
        VALUES
            (@CompanyGUID, @PartyGUID, 1, 1, 2,
             'NON_COMPTABILISE', NULL, NULL, '',
             @Amount, @TPS, @TVQ, @Total, ISNULL(@PartyName, ''), ISNULL(@PartyDisplay, ''), @AppointmentId);
        SET @DocId = CONVERT(INT, SCOPE_IDENTITY());
        UPDATE dbo.T060Document
        SET DocumentNumber = 'BROUILLON-' + CONVERT(varchar(12), @DocId)
        WHERE Id = @DocId;
    END
    ELSE
    BEGIN
        -- Brouillon existant : on rafraîchit l'en-tête et on remplace la ligne.
        UPDATE dbo.T060Document
        SET PartyGUID = @PartyGUID, Name = ISNULL(@PartyName, ''), DisplayName = ISNULL(@PartyDisplay, ''),
            SubTotal = @Amount, TPS = @TPS, TVQ = @TVQ, Total = @Total
        WHERE Id = @DocId;
        DELETE dbo.T061DocumentLine WHERE DocumentId = @DocId;
    END

    -- La ligne de service
    INSERT dbo.T061DocumentLine
        (DocumentId, ProductId, Description, Qty, UnitPrice, Amount,
         TaxeStatus, TPS, TVQ, IncludeInRepport_TPS_TVQ, CompteComptable, Ordre, Total)
    VALUES
        (@DocId, @ProductId, @ProdName, @Qty, @UnitPrice, @Amount,
         @TaxeStatusId, @TPS, @TVQ, 1, @Compte, 1, @Total);

    SET @NewId = @DocId;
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
        l.[Description], l.Qty, l.UnitPrice, l.Amount
    FROM dbo.T061DocumentLine l
    LEFT JOIN dbo.T075Products p ON p.Id = l.ProductId
    WHERE l.DocumentId = @InvoiceId
    ORDER BY l.Ordre, l.Id;
END;

GO

-- sp_ComptabiliserDocument (T439) : une description de ligne plus longue que 250
-- caractères (le libellé de T136LignesEcriture) faisait échouer toute la pièce.
-- ============================================================
-- sp_ComptabiliserDocument — Version v5
-- Adapté au nouveau plan comptable (numéros corrigés)
--
-- TABLE INCHANGÉE : T121PlanComptable, colonne [Compte]
-- SEULS les numéros de comptes sont mis à jour :
--
--   Ancien → Nouveau   Description
--   1020   → 1010      Banque - Compte chèques
--   1100   → 1100      Comptes clients (INCHANGÉ)
--   1200   → 1450      TPS à recevoir
--   1205   → 1460      TVQ à recevoir
--   3010   → 2000      Comptes fournisseurs
--   3100   → 2200      TPS à payer
--   3105   → 2210      TVQ à payer
--   6020   → 4000      Ventes de produits (fallback revenus)
--   7010   → 5000      Achats de marchandises (fallback charges)
-- ============================================================
--    sp_ComptabiliserDocument 92
CREATE OR ALTER PROCEDURE [dbo].[sp_ComptabiliserDocument]
    @DocumentId   INT,
    @UserId       INT = 1
AS
BEGIN
    SET NOCOUNT ON;
    BEGIN TRANSACTION;
    BEGIN TRY

        -- ── Variables en-tête ──────────────────────────────────
        DECLARE
            @CompanyGUID        UNIQUEIDENTIFIER,
            @PartyId            INT,
            @DocumentTypeId     INT,
            @DocumentDate       DATE,
            @DocumentNumber     VARCHAR(200),
            @DejaCompta         VARCHAR(20),
            @TypeOperation      VARCHAR(20),
            @JournalType        VARCHAR(20),
            @TypeEcriture       VARCHAR(20),
            @JournauxId         INT,
            @PeriodeId          INT,
            @EcrituresId        INT;

        -- ── Montants globaux depuis T060Document (Option A) ────
        DECLARE
            @SubTotal           DECIMAL(15,2),
            @TPS_Doc            DECIMAL(15,2),
            @TVQ_Doc            DECIMAL(15,2),
            @TotalTTC           DECIMAL(15,2),
            @TotalTTCAbs        DECIMAL(15,2);

        -- ── Variables par ligne ────────────────────────────────
        DECLARE
            @LineId             INT,
            @Description        VARCHAR(1000),
            @Amount             DECIMAL(15,4),
            @AmountAbs          DECIMAL(15,4),
            @TaxeStatus         INT,
            @CompteNumero       VARCHAR(20),
            @CompteHtId         INT,
            @EstNegatif         BIT,
            @SensInverse        BIT,
            @DebitHT            DECIMAL(15,2),
            @CreditHT           DECIMAL(15,2),
            @Ordre              INT;

        -- ── Variables comptes ──────────────────────────────────
        DECLARE
            @CompteClientId     INT,
            @CompteFournId      INT,
            @CompteTPS_VId      INT,
            @CompteQST_VId      INT,
            @CompteTPS_AId      INT,
            @CompteQST_AId      INT,
            @CompteRevenuId     INT,
            @CompteChargeId     INT,
            @CompteBankId       INT,
            @CompteTiersId      INT,
            @SensTiers          BIT;

        -- ----------------------------------------------------
        -- 1. Récupère l'en-tête + montants de T060Document
        -- ----------------------------------------------------
        SELECT
            @CompanyGUID    = d.[CompanyGUID],
            @DocumentTypeId = d.[DocumentTypeId],
            @DocumentDate   = CAST(d.[DocumentDate] AS DATE),
            @DocumentNumber = d.[DocumentNumber],
            @DejaCompta     = d.[ComptabilisationStatus],
            @SubTotal       = CAST(ISNULL(d.[SubTotal], 0) AS DECIMAL(15,2)),
            @TPS_Doc        = CAST(ISNULL(d.[TPS],      0) AS DECIMAL(15,2)),
            @TVQ_Doc        = CAST(ISNULL(d.[TVQ],      0) AS DECIMAL(15,2)),
            @TotalTTC       = CAST(ISNULL(d.[Total],    0) AS DECIMAL(15,2)),
            @PartyId        = p.[Id]
        FROM [dbo].[T060Document] d
        LEFT JOIN [dbo].[T050Party] p ON p.[PartyGUID] = d.[PartyGUID]
        WHERE d.[Id] = @DocumentId;
        DECLARE @nDoc INT = @@ROWCOUNT;  -- T504 : avant le SELECT du régime


        -- T503 : régime de taxes de la province de la compagnie (libellés, TVP non récupérable)
        DECLARE @RegTaxe VARCHAR(4) = 'QC', @NomT1 VARCHAR(10) = 'TPS', @NomT2 VARCHAR(10) = 'TVQ',
                @TxT1 VARCHAR(12) = '5', @TxT2 VARCHAR(12) = '9,975', @CompteMaxHt INT = NULL, @MaxHt DECIMAL(15,2) = 0;
        SELECT @RegTaxe = Regime, @NomT1 = NomT1, @NomT2 = NomT2,
               @TxT1 = REPLACE(FORMAT(TauxT1 * 100, '0.###'), '.', ','), @TxT2 = REPLACE(FORMAT(TauxT2 * 100, '0.###'), '.', ',')
          FROM dbo.f1127RegimeTaxeTiers(@CompanyGUID, CASE WHEN @DocumentTypeId IN (1, 3) THEN (SELECT [PartyGUID] FROM [dbo].[T060Document] WHERE [Id] = @DocumentId) END, ISNULL(@DocumentDate, CAST(GETDATE() AS DATE)));

        IF @nDoc = 0
            THROW 50001, 'Document introuvable dans T060Document.', 1;

        IF @DejaCompta = 'COMPTABILISE'
            THROW 50002, 'Ce document est déjà comptabilisé.', 1;

        IF @PartyId IS NULL
            THROW 50003, 'Tiers introuvable dans T050Party.', 1;

        IF NOT EXISTS (
            SELECT 1 FROM [dbo].[T061DocumentLine]
            WHERE [DocumentId] = @DocumentId
        )
            THROW 50004, 'Aucune ligne dans T061DocumentLine.', 1;

        IF ABS(@TotalTTC) = 0
            THROW 50005, 'Total TTC = 0 dans T060Document.', 1;

        IF ABS(@SubTotal + @TPS_Doc + @TVQ_Doc - @TotalTTC) > 0.02
            THROW 50006, 'Incohérence montants. Exécuter sp_RecalculerTotauxDocument.', 1;
        -- ----------------------------------------------------
        -- 1bis. Numéro officiel (factures clients) généré ICI, à la
        --       comptabilisation seulement. Remplace le numéro provisoire
        --       (BROUILLON-xxx ou Id) une seule fois, avant l'écriture au journal.
        -- ----------------------------------------------------
        DECLARE @DraftPrefix VARCHAR(20) =
            NULLIF(LTRIM(RTRIM(ISNULL(dbo.fParamS(@CompanyGUID, 'INV_DRAFT_PREFIX'), ''))), '');
        IF @DraftPrefix IS NULL SET @DraftPrefix = 'BRO';

        -- ----------------------------------------------------
        -- 1ter. Dates attribuees ICI, a la transformation en facture :
        --       un brouillon n'a ni date de facture ni date d'echeance.
        --         DocumentDate : aujourd'hui, si vide
        --         DueDate      : DocumentDate + delai du tiers
        --                        (T050Party.PaymentTermDays, 0 par defaut), si vide
        --       Une date deja saisie n'est jamais ecrasee.
        -- ----------------------------------------------------
        IF @DocumentDate IS NULL
        BEGIN
            SET @DocumentDate = CAST(GETDATE() AS DATE);
            UPDATE dbo.T060Document SET DocumentDate = @DocumentDate WHERE Id = @DocumentId;
        END

        IF EXISTS (SELECT 1 FROM dbo.T060Document WHERE Id = @DocumentId AND DueDate IS NULL)
        BEGIN
            DECLARE @TermDays INT = ISNULL((
                SELECT TOP 1 p.PaymentTermDays
                FROM dbo.T050Party p
                JOIN dbo.T060Document d ON d.PartyGUID = p.PartyGUID
                WHERE d.Id = @DocumentId), 0);
            IF @TermDays < 0 SET @TermDays = 0;

            UPDATE dbo.T060Document
               SET DueDate = DATEADD(DAY, @TermDays, CAST(@DocumentDate AS DATE))
             WHERE Id = @DocumentId;
        END

        IF @DocumentTypeId = 1
           AND (@DocumentNumber IS NULL
                OR @DocumentNumber LIKE 'BROUILLON-%'                                  -- ancien prefixe, documents deja en base
                OR LEFT(@DocumentNumber, LEN(@DraftPrefix) + 1) = @DraftPrefix + '-'   -- prefixe configure (LEFT : pas de joker LIKE)
                OR @DocumentNumber = CAST(@DocumentId AS VARCHAR(20)))
        BEGIN
            EXEC dbo.s0695GenerateInvoiceNumber
                 @CompanyGUID    = @CompanyGUID,
                 @DocumentTypeId = @DocumentTypeId,
                 @RefDate        = @DocumentDate,
                 @Number         = @DocumentNumber OUTPUT;

            UPDATE dbo.T060Document
               SET DocumentNumber = @DocumentNumber
             WHERE Id = @DocumentId;
        END

        -- ----------------------------------------------------
        -- 2. TypeOperation selon T065DocumentType
        -- ----------------------------------------------------
        SELECT
            @TypeOperation = CASE @DocumentTypeId
                WHEN 1 THEN 'VENTE'
                WHEN 2 THEN 'ACHAT'
                WHEN 3 THEN 'AVOIR_CLIENT'
                WHEN 4 THEN 'AVOIR_FOURN'
                WHEN 5 THEN 'ACHAT'
                WHEN 6 THEN 'DEPENSE'
                WHEN 9 THEN 'MANUEL'
                ELSE NULL
            END,
            @JournalType = CASE @DocumentTypeId
                WHEN 1 THEN 'VENTE'
                WHEN 2 THEN 'ACHAT'
                WHEN 3 THEN 'VENTE'
                WHEN 4 THEN 'ACHAT'
                WHEN 5 THEN 'ACHAT'
                WHEN 6 THEN 'BANQUE'
                WHEN 9 THEN 'OD'
                ELSE NULL
            END,
            @TypeEcriture = CASE @DocumentTypeId
                WHEN 3 THEN 'AVOIR'
                WHEN 4 THEN 'AVOIR'
                ELSE        'COMPTABILISATION'
            END;

        IF @TypeOperation IS NULL
            THROW 50007, 'DocumentTypeId non reconnu dans T065DocumentType.', 1;

        IF @TypeOperation = 'MANUEL'
            THROW 50008, 'Type Autre (Id=9) : saisie manuelle requise.', 1;

        -- ----------------------------------------------------
        -- 3. Journal dans T130Journaux
        -- ----------------------------------------------------
        SELECT TOP 1 @JournauxId = [Id]
        FROM [dbo].[T130Journaux]
        WHERE [Type]  = @JournalType AND [Actif] = 1
          AND ([CompanyGUID] = @CompanyGUID OR [CompanyGUID] IS NULL)
        ORDER BY CASE WHEN [CompanyGUID] = @CompanyGUID THEN 0 ELSE 1 END;

        IF @JournauxId IS NULL
            THROW 50009, 'Journal introuvable dans T130Journaux.', 1;

        -- ----------------------------------------------------
        -- 4. Période ouverte
        -- ----------------------------------------------------
        EXEC dbo.s1085OuvrirExerciceSuivant @CompanyGUID, @DocumentDate;   -- T453
        SELECT @PeriodeId = p.[id]
        FROM [dbo].[T112Periodes]  p
        JOIN [dbo].[T111Exercices] ex ON ex.[id] = p.[exercice_id]
        WHERE p.[mois]    = MONTH(@DocumentDate)
          AND CAST(@DocumentDate AS DATE) BETWEEN ex.[date_debut] AND ex.[date_fin]   -- T453
          AND ex.[CompanyGUID] = @CompanyGUID
          AND p.[statut]  = 'OUVERTE'
          AND ex.[statut] = 'OUVERT';

        IF @PeriodeId IS NULL
            THROW 50010, 'Période comptable clôturée ou inexistante.', 1;

        -- ----------------------------------------------------
        -- 4b. Résout les comptes de toutes les lignes
        -- ----------------------------------------------------
        EXEC [dbo].[sp_ResoudreComptesDocument]
            @DocumentId = @DocumentId;

        -- ----------------------------------------------------
        -- 4c. Vérifie qu aucune ligne n a de compte manquant
        -- ----------------------------------------------------
        IF EXISTS (
            SELECT 1
            FROM [dbo].[T061DocumentLine]
            WHERE [DocumentId]      = @DocumentId
              AND [CompteComptable]  IS NULL
        )
            THROW 50011,
                'Certaines lignes n ont pas de compte comptable résolu. Vérifier les produits et catégories.',
                1;

        -- ----------------------------------------------------
        -- 5. Comptes fixes dans T121PlanComptable
        --    *** NUMÉROS MIS À JOUR ***
        -- ----------------------------------------------------

        -- 1100 Comptes clients (inchangé)
        SELECT @CompteClientId = [Id] FROM [dbo].[T121PlanComptable]
        WHERE [Compte] = '1100' AND [Actif] = 1
          AND ([CompanyGUID] = @CompanyGUID OR [CompanyGUID] IS NULL)
        ORDER BY CASE WHEN [CompanyGUID] = @CompanyGUID THEN 0 ELSE 1 END
        OFFSET 0 ROWS FETCH NEXT 1 ROWS ONLY;

        -- 2000 Comptes fournisseurs (était 3010)
        SELECT @CompteFournId = [Id] FROM [dbo].[T121PlanComptable]
        WHERE [Compte] = '2000' AND [Actif] = 1
          AND ([CompanyGUID] = @CompanyGUID OR [CompanyGUID] IS NULL)
        ORDER BY CASE WHEN [CompanyGUID] = @CompanyGUID THEN 0 ELSE 1 END
        OFFSET 0 ROWS FETCH NEXT 1 ROWS ONLY;

        -- 2200 TPS à payer (était 3100)[Id]
        SELECT @CompteTPS_VId = [Id] FROM [dbo].[T121PlanComptable]
        WHERE [Compte] = '2200' AND [Actif] = 1
          AND ([CompanyGUID] = @CompanyGUID OR [CompanyGUID] IS NULL)
        ORDER BY CASE WHEN [CompanyGUID] = @CompanyGUID THEN 0 ELSE 1 END
        OFFSET 0 ROWS FETCH NEXT 1 ROWS ONLY;

        -- 2210 TVQ à payer (était 3105)
        SELECT @CompteQST_VId = [Id] FROM [dbo].[T121PlanComptable]
        WHERE [Compte] = '2210' AND [Actif] = 1
          AND ([CompanyGUID] = @CompanyGUID OR [CompanyGUID] IS NULL)
        ORDER BY CASE WHEN [CompanyGUID] = @CompanyGUID THEN 0 ELSE 1 END
        OFFSET 0 ROWS FETCH NEXT 1 ROWS ONLY;

        -- 1450 TPS à recevoir (était 1200)
        SELECT @CompteTPS_AId = [Id] FROM [dbo].[T121PlanComptable]
        WHERE [Compte] = '1450' AND [Actif] = 1
          AND ([CompanyGUID] = @CompanyGUID OR [CompanyGUID] IS NULL)
        ORDER BY CASE WHEN [CompanyGUID] = @CompanyGUID THEN 0 ELSE 1 END
        OFFSET 0 ROWS FETCH NEXT 1 ROWS ONLY;

        -- 1460 TVQ à recevoir (était 1205)
        SELECT @CompteQST_AId = [Id] FROM [dbo].[T121PlanComptable]
        WHERE [Compte] = '1460' AND [Actif] = 1
          AND ([CompanyGUID] = @CompanyGUID OR [CompanyGUID] IS NULL)
        ORDER BY CASE WHEN [CompanyGUID] = @CompanyGUID THEN 0 ELSE 1 END
        OFFSET 0 ROWS FETCH NEXT 1 ROWS ONLY;

        -- 4000 Ventes de produits — fallback revenus (était 6020)
        SELECT @CompteRevenuId = [Id] FROM [dbo].[T121PlanComptable]
        WHERE [Compte] = '4000' AND [Actif] = 1
          AND ([CompanyGUID] = @CompanyGUID OR [CompanyGUID] IS NULL)
        ORDER BY CASE WHEN [CompanyGUID] = @CompanyGUID THEN 0 ELSE 1 END
        OFFSET 0 ROWS FETCH NEXT 1 ROWS ONLY;

        -- 5000 Achats de marchandises — fallback charges (était 7010)
        SELECT @CompteChargeId = [Id] FROM [dbo].[T121PlanComptable]
        WHERE [Compte] = '5000' AND [Actif] = 1
          AND ([CompanyGUID] = @CompanyGUID OR [CompanyGUID] IS NULL)
        ORDER BY CASE WHEN [CompanyGUID] = @CompanyGUID THEN 0 ELSE 1 END
        OFFSET 0 ROWS FETCH NEXT 1 ROWS ONLY;

        -- 1010 Banque - Compte chèques (était 1020)
        SELECT @CompteBankId = [Id] FROM [dbo].[T121PlanComptable]
        WHERE [Compte] = '1010' AND [Actif] = 1
          AND ([CompanyGUID] = @CompanyGUID OR [CompanyGUID] IS NULL)
        ORDER BY CASE WHEN [CompanyGUID] = @CompanyGUID THEN 0 ELSE 1 END
        OFFSET 0 ROWS FETCH NEXT 1 ROWS ONLY;
		-- --------------------------------------------------
		--    sp_ComptabiliserDocument 92
		--select @CompanyGUID,@JournauxId,@PeriodeId,
  --          @PartyId,@DocumentDate,@DocumentNumber,
  --          CASE @TypeOperation
  --              WHEN 'VENTE'        THEN 'Facture client — '
  --              WHEN 'ACHAT'        THEN 'Facture fournisseur — '
  --              WHEN 'AVOIR_CLIENT' THEN 'Avoir client — '
  --              WHEN 'AVOIR_FOURN'  THEN 'Avoir fournisseur — '
  --              WHEN 'DEPENSE'      THEN 'Dépense — '
  --          END + ISNULL(@DocumentNumber,''),
  --          'BROUILLON',
  --          CASE WHEN @TypeOperation IN ('VENTE','AVOIR_CLIENT')
  --               THEN 'FACTURE_CLIENT'
  --               ELSE 'FACTURE_FOURN'
  --          END,
  --          @DocumentId,GETDATE(),@UserId
		--	rollback 
		--return 
        -- ----------------------------------------------------
        -- 6. Crée l'en-tête dans T135Ecritures
        -- ----------------------------------------------------
        INSERT INTO [dbo].[T135Ecritures] (
            [EcrituresGUID],[CompanyGUID],[JournauxId],[PeriodeId],
            [PartyId],[DateEcriture],[NumeroPiece],[Libelle],
            [Statut],[SourceType],[SourceId],[Created],[CreatedBy]
        )
        VALUES (
            NEWID(),@CompanyGUID,@JournauxId,@PeriodeId,
            @PartyId,@DocumentDate,LEFT(@DocumentNumber, 50),   -- T440 : NumeroPiece = 50
            LEFT(CASE @TypeOperation
                WHEN 'VENTE'        THEN 'Facture client — '
                WHEN 'ACHAT'        THEN 'Facture fournisseur — '
                WHEN 'AVOIR_CLIENT' THEN 'Avoir client — '
                WHEN 'AVOIR_FOURN'  THEN 'Avoir fournisseur — '
                WHEN 'DEPENSE'      THEN 'Dépense — '
            END + ISNULL(@DocumentNumber,''), 250),   -- T440 : Libelle = 250
            'BROUILLON',
            CASE WHEN @TypeOperation IN ('VENTE','AVOIR_CLIENT')
                 THEN 'FACTURE_CLIENT'
                 ELSE 'FACTURE_FOURN'
            END,
            @DocumentId,GETDATE(),@UserId
        );
        SET @EcrituresId = SCOPE_IDENTITY();
        SET @Ordre = 1;
		
        -- ----------------------------------------------------
        -- 7. Ligne tiers — ordre 0, ABS(TotalTTC)
        -- ----------------------------------------------------
        SET @TotalTTCAbs = ABS(@TotalTTC);

        SET @CompteTiersId = CASE
            WHEN @TypeOperation IN ('VENTE','AVOIR_CLIENT') THEN @CompteClientId
            WHEN @TypeOperation IN ('ACHAT','AVOIR_FOURN')  THEN @CompteFournId
            WHEN @TypeOperation = 'DEPENSE'                 THEN @CompteBankId
        END;

        SET @SensTiers = CASE
            WHEN @TypeOperation = 'VENTE'        AND @TotalTTC >= 0 THEN 0
            WHEN @TypeOperation = 'VENTE'        AND @TotalTTC <  0 THEN 1
            WHEN @TypeOperation = 'AVOIR_CLIENT' AND @TotalTTC >= 0 THEN 1
            WHEN @TypeOperation = 'AVOIR_CLIENT' AND @TotalTTC <  0 THEN 0
            WHEN @TypeOperation = 'ACHAT'        AND @TotalTTC >= 0 THEN 1
            WHEN @TypeOperation = 'ACHAT'        AND @TotalTTC <  0 THEN 0
            WHEN @TypeOperation = 'AVOIR_FOURN'  AND @TotalTTC >= 0 THEN 0
            WHEN @TypeOperation = 'AVOIR_FOURN'  AND @TotalTTC <  0 THEN 1
            WHEN @TypeOperation = 'DEPENSE'                          THEN 1
            ELSE 0
        END;

        INSERT INTO [dbo].[T136LignesEcriture] (
            [LignesEcritureGUID],[EcrituresId],[PlanComptableId],
            [PartyId],[Libelle],[MontantDebit],[MontantCredit],
            [Ordre],[Created],[CreatedBy]
        )
        VALUES (
            NEWID(),@EcrituresId,@CompteTiersId,@PartyId,
            CASE @TypeOperation
                WHEN 'VENTE'        THEN 'Créance — '
                WHEN 'AVOIR_CLIENT' THEN 'Avoir — '
                WHEN 'ACHAT'        THEN 'Dette — '
                WHEN 'AVOIR_FOURN'  THEN 'Avoir fourn. — '
                WHEN 'DEPENSE'      THEN 'Dépense — '
            END + ISNULL(@DocumentNumber,''),
            CASE @SensTiers WHEN 0 THEN @TotalTTCAbs ELSE 0 END,
            CASE @SensTiers WHEN 1 THEN @TotalTTCAbs ELSE 0 END,
            0,GETDATE(),@UserId
        );

        -- ----------------------------------------------------
        -- 8. Lignes HT — curseur sur T061DocumentLine
        --    *** FALLBACK NUMÉROS MIS À JOUR ***
        -- ----------------------------------------------------
        DECLARE cur_lines CURSOR FOR
            SELECT
                l.[Id],
                LEFT(l.[Description], 250),   -- T439 : T136LignesEcriture.Libelle = 250
                CAST(ISNULL(l.[Amount], 0) AS DECIMAL(15,4)),
                l.[TaxeStatus],
                ISNULL(
                    l.[CompteComptable],
                    CASE @TypeOperation
                        WHEN 'VENTE'        THEN '4000'   -- était 6020
                        WHEN 'AVOIR_CLIENT' THEN '4000'   -- était 6020
                        ELSE '5000'                        -- était 7010
                    END
                ) AS CompteNumero
            FROM [dbo].[T061DocumentLine] l
            WHERE l.[DocumentId] = @DocumentId
            ORDER BY l.[Id];

        OPEN cur_lines;
        FETCH NEXT FROM cur_lines INTO
            @LineId,@Description,@Amount,@TaxeStatus,@CompteNumero;

        WHILE @@FETCH_STATUS = 0
        BEGIN
            SET @AmountAbs  = ABS(@Amount);
            SET @EstNegatif = CASE WHEN @Amount < 0 THEN 1 ELSE 0 END;

            IF @AmountAbs > 0
            BEGIN
                SELECT @CompteHtId = [Id]
                FROM [dbo].[T121PlanComptable]
                WHERE [Compte] = @CompteNumero AND [Actif] = 1
                  AND ([CompanyGUID] = @CompanyGUID OR [CompanyGUID] IS NULL)
                ORDER BY CASE WHEN [CompanyGUID] = @CompanyGUID THEN 0 ELSE 1 END
                OFFSET 0 ROWS FETCH NEXT 1 ROWS ONLY;

                IF @CompteHtId IS NULL
                    SET @CompteHtId = CASE
                        WHEN @TypeOperation IN ('VENTE','AVOIR_CLIENT')
                        THEN @CompteRevenuId
                        ELSE @CompteChargeId
                    END;

                -- T503 : compte de la ligne la plus forte (reçoit la TVP non récupérable)
                IF @AmountAbs > @MaxHt SELECT @MaxHt = @AmountAbs, @CompteMaxHt = @CompteHtId;

                SET @SensInverse = CASE
                    WHEN @TypeOperation = 'VENTE'
                     AND @EstNegatif = 0 THEN 0
                    WHEN @TypeOperation = 'VENTE'
                     AND @EstNegatif = 1 THEN 1
                    WHEN @TypeOperation = 'AVOIR_CLIENT'
                     AND @EstNegatif = 0 THEN 1
                    WHEN @TypeOperation = 'AVOIR_CLIENT'
                     AND @EstNegatif = 1 THEN 0
                    WHEN @TypeOperation IN ('ACHAT','DEPENSE')
                     AND @EstNegatif = 0 THEN 0
                    WHEN @TypeOperation IN ('ACHAT','DEPENSE')
                     AND @EstNegatif = 1 THEN 1
                    WHEN @TypeOperation = 'AVOIR_FOURN'
                     AND @EstNegatif = 0 THEN 1
                    WHEN @TypeOperation = 'AVOIR_FOURN'
                     AND @EstNegatif = 1 THEN 0
                    ELSE 0
                END;

                IF @TypeOperation IN ('VENTE','AVOIR_CLIENT')
                BEGIN
                    SET @DebitHT  = CASE @SensInverse WHEN 1 THEN @AmountAbs ELSE 0 END;
                    SET @CreditHT = CASE @SensInverse WHEN 0 THEN @AmountAbs ELSE 0 END;
                END
                ELSE
                BEGIN
                    SET @DebitHT  = CASE @SensInverse WHEN 0 THEN @AmountAbs ELSE 0 END;
                    SET @CreditHT = CASE @SensInverse WHEN 1 THEN @AmountAbs ELSE 0 END;
                END;

                INSERT INTO [dbo].[T136LignesEcriture] (
                    [LignesEcritureGUID],[EcrituresId],[PlanComptableId],
                    [Libelle],[MontantDebit],[MontantCredit],
                    [Ordre],[Created],[CreatedBy]
                )
                VALUES (
                    NEWID(),@EcrituresId,@CompteHtId,
                    ISNULL(@Description,
                        CASE @EstNegatif
                            WHEN 1 THEN 'Rabais/Escompte'
                            ELSE CASE @TypeOperation
                                WHEN 'VENTE'        THEN 'Vente'
                                WHEN 'AVOIR_CLIENT' THEN 'Avoir'
                                ELSE 'Achat'
                            END
                        END),
                    @DebitHT,@CreditHT,
                    @Ordre,GETDATE(),@UserId
                );
                SET @Ordre = @Ordre + 1;
            END

            FETCH NEXT FROM cur_lines INTO
                @LineId,@Description,@Amount,@TaxeStatus,@CompteNumero;
        END

        CLOSE cur_lines;
        DEALLOCATE cur_lines;

        -- ----------------------------------------------------
        -- 9. Taxes globales Option A
        --    Comptes identiques à section 5 (déjà corrigés)
        -- ----------------------------------------------------
        IF @TypeOperation IN ('VENTE','AVOIR_CLIENT')
        BEGIN
            IF @TPS_Doc <> 0
            BEGIN
                SET @SensInverse = CASE
                    WHEN @TypeOperation = 'VENTE'        AND @TPS_Doc >= 0 THEN 0
                    WHEN @TypeOperation = 'VENTE'        AND @TPS_Doc <  0 THEN 1
                    WHEN @TypeOperation = 'AVOIR_CLIENT' AND @TPS_Doc >= 0 THEN 1
                    WHEN @TypeOperation = 'AVOIR_CLIENT' AND @TPS_Doc <  0 THEN 0
                END;
                INSERT INTO [dbo].[T136LignesEcriture] (
                    [LignesEcritureGUID],[EcrituresId],[PlanComptableId],
                    [Libelle],[MontantDebit],[MontantCredit],[Ordre],[Created],[CreatedBy])
                VALUES (NEWID(),@EcrituresId,@CompteTPS_VId,
                    @NomT1 + ' ' + @TxT1 + '% — '+ISNULL(@DocumentNumber,''),
                    CASE @SensInverse WHEN 1 THEN ABS(@TPS_Doc) ELSE 0 END,
                    CASE @SensInverse WHEN 0 THEN ABS(@TPS_Doc) ELSE 0 END,
                    @Ordre,GETDATE(),@UserId);
                SET @Ordre = @Ordre + 1;
            END

            IF @TVQ_Doc <> 0
            BEGIN
                SET @SensInverse = CASE
                    WHEN @TypeOperation = 'VENTE'        AND @TVQ_Doc >= 0 THEN 0
                    WHEN @TypeOperation = 'VENTE'        AND @TVQ_Doc <  0 THEN 1
                    WHEN @TypeOperation = 'AVOIR_CLIENT' AND @TVQ_Doc >= 0 THEN 1
                    WHEN @TypeOperation = 'AVOIR_CLIENT' AND @TVQ_Doc <  0 THEN 0
                END;
                INSERT INTO [dbo].[T136LignesEcriture] (
                    [LignesEcritureGUID],[EcrituresId],[PlanComptableId],
                    [Libelle],[MontantDebit],[MontantCredit],[Ordre],[Created],[CreatedBy])
                VALUES (NEWID(),@EcrituresId,@CompteQST_VId,
                    @NomT2 + ' ' + @TxT2 + '% — '+ISNULL(@DocumentNumber,''),
                    CASE @SensInverse WHEN 1 THEN ABS(@TVQ_Doc) ELSE 0 END,
                    CASE @SensInverse WHEN 0 THEN ABS(@TVQ_Doc) ELSE 0 END,
                    @Ordre,GETDATE(),@UserId);
                SET @Ordre = @Ordre + 1;
            END
        END

        IF @TypeOperation IN ('ACHAT','AVOIR_FOURN','DEPENSE')
        BEGIN
            IF @TPS_Doc <> 0
            BEGIN
                SET @SensInverse = CASE
                    WHEN @TypeOperation IN ('ACHAT','DEPENSE') AND @TPS_Doc >= 0 THEN 0
                    WHEN @TypeOperation IN ('ACHAT','DEPENSE') AND @TPS_Doc <  0 THEN 1
                    WHEN @TypeOperation = 'AVOIR_FOURN'        AND @TPS_Doc >= 0 THEN 1
                    WHEN @TypeOperation = 'AVOIR_FOURN'        AND @TPS_Doc <  0 THEN 0
                END;
                INSERT INTO [dbo].[T136LignesEcriture] (
                    [LignesEcritureGUID],[EcrituresId],[PlanComptableId],
                    [Libelle],[MontantDebit],[MontantCredit],[Ordre],[Created],[CreatedBy])
                VALUES (NEWID(),@EcrituresId,@CompteTPS_AId,
                    @NomT1 + ' récupérable ' + @TxT1 + '% — '+ISNULL(@DocumentNumber,''),
                    CASE @SensInverse WHEN 0 THEN ABS(@TPS_Doc) ELSE 0 END,
                    CASE @SensInverse WHEN 1 THEN ABS(@TPS_Doc) ELSE 0 END,
                    @Ordre,GETDATE(),@UserId);
                SET @Ordre = @Ordre + 1;
            END

            IF @TVQ_Doc <> 0
            BEGIN
                SET @SensInverse = CASE
                    WHEN @TypeOperation IN ('ACHAT','DEPENSE') AND @TVQ_Doc >= 0 THEN 0
                    WHEN @TypeOperation IN ('ACHAT','DEPENSE') AND @TVQ_Doc <  0 THEN 1
                    WHEN @TypeOperation = 'AVOIR_FOURN'        AND @TVQ_Doc >= 0 THEN 1
                    WHEN @TypeOperation = 'AVOIR_FOURN'        AND @TVQ_Doc <  0 THEN 0
                END;
                INSERT INTO [dbo].[T136LignesEcriture] (
                    [LignesEcritureGUID],[EcrituresId],[PlanComptableId],
                    [Libelle],[MontantDebit],[MontantCredit],[Ordre],[Created],[CreatedBy])
                VALUES (NEWID(),@EcrituresId,CASE WHEN @RegTaxe = 'PST' THEN ISNULL(@CompteMaxHt, @CompteChargeId) ELSE @CompteQST_AId END,
                    @NomT2 + CASE WHEN @RegTaxe = 'PST' THEN ' non récupérable ' ELSE ' récupérable ' END + @TxT2 + '% — '+ISNULL(@DocumentNumber,''),
                    CASE @SensInverse WHEN 0 THEN ABS(@TVQ_Doc) ELSE 0 END,
                    CASE @SensInverse WHEN 1 THEN ABS(@TVQ_Doc) ELSE 0 END,
                    @Ordre,GETDATE(),@UserId);
                SET @Ordre = @Ordre + 1;
            END
        END


		-- --------------------------------------------------
		--    sp_ComptabiliserDocument 92
		--select * from T135Ecritures
		--select * from T136LignesEcriture
		--rollback
		--return
        -- ----------------------------------------------------
        -- 10. Valide l'écriture
        -- ----------------------------------------------------
        UPDATE [dbo].[T135Ecritures]
        SET [Statut]='VALIDEE',[ValidatedAt]=GETDATE(),[ValidatedBy]=@UserId
        WHERE [Id] = @EcrituresId;

        -- ----------------------------------------------------
        -- 11. Lien T137DocumentEcriture
        -- ----------------------------------------------------
        INSERT INTO [dbo].[T137DocumentEcriture] (
            [DocumentEcritureGUID],[CompanyGUID],[DocumentId],
            [EcrituresId],[TypeEcriture],[Created],[CreatedBy]
        )
        VALUES (
            NEWID(),@CompanyGUID,@DocumentId,
            @EcrituresId,@TypeEcriture,GETDATE(),@UserId
        );

        -- ----------------------------------------------------
        -- 12. Marque T060Document comme comptabilisé
        -- ----------------------------------------------------
        UPDATE [dbo].[T060Document]
        SET [ComptabilisationStatus]='COMPTABILISE',
            [ComptabiliseeAt]=GETDATE()
        WHERE [Id] = @DocumentId;

        COMMIT TRANSACTION;
        SELECT @EcrituresId AS EcrituresId, @TypeOperation AS TypeOperation;

    END TRY
    BEGIN CATCH
        IF CURSOR_STATUS('global','cur_lines') >= 0
        BEGIN
            CLOSE cur_lines;
            DEALLOCATE cur_lines;
        END
        ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END;

GO

-- Les clients de la compagnie pour la fiche de soumission (valeur = PartyGUID) + leur courriel.
-- T504 : + les taxes selon la province du client (TPS/TVH de sa province ; 2e taxe seulement
-- dans la province de la compagnie ; 0 hors Canada)
CREATE OR ALTER PROCEDURE dbo.s1099GetClientsSoumission
    @CompanyGUID UNIQUEIDENTIFIER
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Auj DATE = CAST(GETDATE() AS DATE), @ProvCie VARCHAR(4) = 'QC';
    SELECT @ProvCie = Province FROM dbo.f1125RegimeTaxe(@CompanyGUID, @Auj);

    DECLARE @R TABLE (Code VARCHAR(4) PRIMARY KEY, Province VARCHAR(4), TauxT1 DECIMAL(18,6), TauxT2 DECIMAL(18,6), NomT1 VARCHAR(10), NomT2 VARCHAR(10));
    INSERT @R (Code, Province, TauxT1, TauxT2, NomT1, NomT2)
    SELECT v.Code, t.Province, t.TauxT1, t.TauxT2, t.NomT1, t.NomT2
      FROM (VALUES ('QC'),('ON'),('AB'),('BC'),('MB'),('NB'),('NL'),('NT'),('NS'),('NU'),('PE'),('SK'),('YT')) v(Code)
     CROSS APPLY dbo.f1126RegimeTaxeProvince(@CompanyGUID, v.Code, @Auj) t;

    SELECT p.PartyGUID, COALESCE(NULLIF(LTRIM(RTRIM(p.DisplayName)), ''), p.Name) AS Nom,
           ISNULL(LTRIM(RTRIM(a.Email)), '') AS Email,
           CAST(CASE WHEN k.Code = 'EX' THEN 0 ELSE r.TauxT1 END AS DECIMAL(18,6)) AS TauxT1,
           CAST(CASE WHEN k.Code = 'EX' OR r.Province <> @ProvCie THEN 0 ELSE r.TauxT2 END AS DECIMAL(18,6)) AS TauxT2,
           r.NomT1,
           CAST(CASE WHEN k.Code = 'EX' OR r.Province <> @ProvCie THEN '' ELSE r.NomT2 END AS VARCHAR(10)) AS NomT2,
           CAST(CASE WHEN k.Code = 'EX' THEN 'EX' ELSE r.Province END AS VARCHAR(4)) AS Province
    FROM dbo.T050Party p
    OUTER APPLY (SELECT TOP 1 pa.Email FROM dbo.T054PartyAddress pa
                 WHERE pa.PartyId = p.Id AND ISNULL(LTRIM(RTRIM(pa.Email)), '') <> ''
                 ORDER BY CASE WHEN pa.AddressTypeId = 1 THEN 0 ELSE 1 END, pa.Id) a
    OUTER APPLY dbo.f1129ProvinceTiers(@CompanyGUID, p.PartyGUID) k
    JOIN @R r ON r.Code = CASE WHEN k.Code IS NULL OR k.Code = 'EX' THEN @ProvCie ELSE k.Code END
    WHERE p.CompanyGUID = @CompanyGUID AND p.[Type] IN (1, 3) AND ISNULL(p.isDeleted, 0) = 0
    ORDER BY Nom;
END
GO
