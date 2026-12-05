-- ═════════════════════════════════════════════════════════════════════
-- T467 (2026-12-05) — « Taxable » selon le code du statut de taxe, plus l'Id 1.
-- T068TaxeStatus est copiée par compagnie (Id 1 = Taxable de la compagnie
-- modèle seulement). Depuis T464, la liste TX des fiches rend les statuts de
-- la compagnie (ex. 40) : sp_RecalculerTotauxDocument aurait mis TPS/TVQ à 0
-- à l'enregistrement. Même règle corrigée dans s0970 (facture depuis un RDV).
-- ═════════════════════════════════════════════════════════════════════
SET QUOTED_IDENTIFIER ON;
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

    SET @TauxTPS = ISNULL([dbo].[fGetTX]('TPS', @StateId), 0);
    SET @TauxTVQ = ISNULL([dbo].[fGetTX]('TVQ', @StateId), 0);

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
    DECLARE @TPS DECIMAL(18,4) = CASE WHEN @Taxable = 1 THEN ROUND(@Amount * 0.05, 2) ELSE 0 END;
    DECLARE @TVQ DECIMAL(18,4) = CASE WHEN @Taxable = 1 THEN ROUND(@Amount * 0.09975, 2) ELSE 0 END;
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
