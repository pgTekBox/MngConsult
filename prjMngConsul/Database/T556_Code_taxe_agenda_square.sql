/* =====================================================================
   T556 : codes de taxe pour l'agenda et Square (suite de T553-T555)

   - s0970CreateDraftInvoiceFromAppointment : la ligne du brouillon prend
     le code proposé pour le statut du service (province du client) et ses
     taux datés à la date du rendez-vous. Sans codes : l'ancien calcul.
   - s0671UpsertInvoiceFromSquare : les montants de Square restent ceux de
     la pièce ; chaque ligne reçoit le code de taxe qui correspond aux taxes
     reçues (taux effectifs TPS/TVQ), sinon le code proposé ; les lignes sans
     taxe reçoivent le code proposé pour Exonéré.
   ===================================================================== */
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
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

    -- T556 : avec des codes de taxe, le code proposé pour le statut du service
    -- (province du client) et ses taux en vigueur à la date du rendez-vous.
    DECLARE @DateRdv DATE = CAST(ISNULL(@StartDt, GETDATE()) AS DATE);
    DECLARE @CodeTaxe INT = (SELECT TOP 1 f.[Id] FROM dbo.f1178CodesTaxeDoc(@CompanyGUID, @PartyGUID, @DateRdv, 1) f
                               WHERE f.Defaut = 1
                                 AND f.Statut = ISNULL((SELECT s.TaxStatus FROM dbo.T068TaxeStatus s WHERE s.Id = @TaxeStatusId), 'TAXABLE'));
    IF @CodeTaxe IS NOT NULL
    BEGIN
        SELECT @TPS = ROUND(@Amount * ISNULL(SUM(CASE WHEN f.[TypeTaxe] IN ('TPS', 'TVH') THEN ISNULL(f.[Taux], 0) ELSE 0 END), 0) / 100, 2),
               @TVQ = ROUND(@Amount * ISNULL(SUM(CASE WHEN f.[TypeTaxe] IN ('TPS', 'TVH') THEN 0 ELSE ISNULL(f.[Taux], 0) END), 0) / 100, 2)
          FROM dbo.f1176TauxTaxeCode(@CompanyGUID, @CodeTaxe, @DateRdv) f;
        SET @Total = @Amount + @TPS + @TVQ;
    END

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
         TaxeStatus, TPS, TVQ, IncludeInRepport_TPS_TVQ, CompteComptable, Ordre, Total, TaxeCodeId)
    VALUES
        (@DocId, @ProductId, @ProdName, @Qty, @UnitPrice, @Amount,
         @TaxeStatusId, @TPS, @TVQ, 1, @Compte, 1, @Total, @CodeTaxe);

    SET @NewId = @DocId;
END

GO
CREATE OR ALTER PROCEDURE dbo.s0671UpsertInvoiceFromSquare
    @CompanyGUID          UNIQUEIDENTIFIER,
    @SquareInvoiceId      VARCHAR(100)  = NULL,
    @SquareInvoiceVersion BIGINT        = NULL,
    @SquareOrderId        VARCHAR(100)  = NULL,
    @SquarePaymentId      VARCHAR(100)  = NULL,
    @SquareCustomerId     VARCHAR(100)  = NULL,
    @InvoiceNumber        VARCHAR(200)  = NULL,
    @SquareStatus         VARCHAR(40)   = NULL,   -- statut Square (invoice ou payment)
    @IssueDate            DATETIME      = NULL,
    @DueDate              DATETIME      = NULL,
    @SubTotalCents        BIGINT        = NULL,
    @TpsCents             BIGINT        = NULL,
    @TvqCents             BIGINT        = NULL,
    @TotalCents           BIGINT        = NULL,
    @RecipientName        NVARCHAR(500) = NULL,
    @RecipientEmail       NVARCHAR(150) = NULL,
    @RecipientPhone       NVARCHAR(50)  = NULL,
    @RecipientAddress1    NVARCHAR(500) = NULL,
    @RecipientAddress2    NVARCHAR(500) = NULL,
    @RecipientCity        NVARCHAR(50)  = NULL,
    @RecipientState       NVARCHAR(50)  = NULL,
    @RecipientPostalCode  NVARCHAR(50)  = NULL,
    @Lines                dbo.TVP_SquareInvoiceLine READONLY,
    @DocumentId           INT          = NULL OUTPUT,
    @Action               VARCHAR(20)  = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @DefaultCo UNIQUEIDENTIFIER = '00000000-0000-0000-0000-000000000001';

    -- 1. Mapping du statut Square -> StatusId (T066DocumentStatus)
    DECLARE @StatusId INT = 2;  -- Posted par defaut
    IF    @SquareStatus = 'DRAFT'                                                            SET @StatusId = 1;
    ELSE IF @SquareStatus IN ('UNPAID','SCHEDULED','PARTIALLY_PAID','PAYMENT_PENDING')        SET @StatusId = 2;
    ELSE IF @SquareStatus IN ('PAID','REFUNDED','PARTIALLY_REFUNDED','COMPLETED','APPROVED')  SET @StatusId = 3;
    ELSE IF @SquareStatus IN ('CANCELED','FAILED')                                            SET @StatusId = 4;

    -- 2. Resolution du client local
    DECLARE @PartyGUID UNIQUEIDENTIFIER = NULL;
    IF @SquareCustomerId IS NOT NULL
        SELECT TOP 1 @PartyGUID = PartyGUID
        FROM dbo.T050Party
        WHERE SquareCustomerId = @SquareCustomerId AND CompanyGUID = @CompanyGUID
        ORDER BY Id;

    -- 3. TaxeStatus de la compagnie (repli sur la compagnie par defaut)
    DECLARE @TaxableId INT, @ExemptId INT;
    SELECT TOP 1 @TaxableId = Id FROM dbo.T068TaxeStatus WHERE CompanyGUID = @CompanyGUID AND TaxStatus = 'TAXABLE' ORDER BY Id;
    IF @TaxableId IS NULL SELECT TOP 1 @TaxableId = Id FROM dbo.T068TaxeStatus WHERE CompanyGUID = @DefaultCo AND TaxStatus = 'TAXABLE' ORDER BY Id;
    SELECT TOP 1 @ExemptId  = Id FROM dbo.T068TaxeStatus WHERE CompanyGUID = @CompanyGUID AND TaxStatus = 'EXEMPT'  ORDER BY Id;
    IF @ExemptId  IS NULL SELECT TOP 1 @ExemptId  = Id FROM dbo.T068TaxeStatus WHERE CompanyGUID = @DefaultCo AND TaxStatus = 'EXEMPT'  ORDER BY Id;

    -- 4. Montants autoritatifs Square
    DECLARE @SubTotal NUMERIC(18,2) = CASE WHEN @SubTotalCents IS NULL THEN NULL ELSE @SubTotalCents / 100.0 END;
    DECLARE @TPS      NUMERIC(18,2) = CASE WHEN @TpsCents      IS NULL THEN NULL ELSE @TpsCents      / 100.0 END;
    DECLARE @TVQ      NUMERIC(18,2) = CASE WHEN @TvqCents      IS NULL THEN NULL ELSE @TvqCents      / 100.0 END;
    DECLARE @Total    NUMERIC(18,2) = CASE WHEN @TotalCents    IS NULL THEN NULL ELSE @TotalCents    / 100.0 END;

    -- 5. Rapprochement du document existant (order d'abord, puis invoice)
    SET @DocumentId = NULL;
    IF @SquareOrderId IS NOT NULL
        SELECT TOP 1 @DocumentId = Id FROM dbo.T060Document
        WHERE SquareOrderId = @SquareOrderId AND CompanyGUID = @CompanyGUID ORDER BY Id;
    IF @DocumentId IS NULL AND @SquareInvoiceId IS NOT NULL
        SELECT TOP 1 @DocumentId = Id FROM dbo.T060Document
        WHERE SquareInvoiceId = @SquareInvoiceId AND CompanyGUID = @CompanyGUID ORDER BY Id;
    -- repli paiement : vente comptoir sans order ni facture (idempotence par paiement)
    IF @DocumentId IS NULL AND @SquarePaymentId IS NOT NULL
        SELECT TOP 1 @DocumentId = Id FROM dbo.T060Document
        WHERE SquarePaymentId = @SquarePaymentId AND CompanyGUID = @CompanyGUID ORDER BY Id;

    IF @DocumentId IS NULL
    BEGIN
        INSERT INTO dbo.T060Document
            (CompanyGUID, PartyGUID, DocumentTypeId, StatusId, SourceId,
             DocumentDate, DueDate, DocumentNumber, ComptabilisationStatus,
             Name, DisplayName, Address1, Address2, City, State, PostalCode, Phone, Email,
             SubTotal, TPS, TVQ, Total,
             SquareInvoiceId, SquareInvoiceVersion, SquareOrderId, SquarePaymentId,
             SquareSyncStatus, SquareSyncDate)
        VALUES
            (@CompanyGUID, @PartyGUID, 1, @StatusId, 4,
             ISNULL(@IssueDate, GETDATE()), @DueDate, NULL, 'NON_COMPTABILISE',
             @RecipientName, @RecipientName, @RecipientAddress1, @RecipientAddress2,
             @RecipientCity, @RecipientState, @RecipientPostalCode, @RecipientPhone, @RecipientEmail,
             @SubTotal, @TPS, @TVQ, @Total,
             @SquareInvoiceId, @SquareInvoiceVersion, @SquareOrderId, @SquarePaymentId,
             'IMPORT', GETDATE());

        SET @DocumentId = SCOPE_IDENTITY();

        UPDATE dbo.T060Document
        SET DocumentNumber = COALESCE(NULLIF(LTRIM(RTRIM(@InvoiceNumber)), ''), 'SQ-' + CAST(@DocumentId AS VARCHAR(20)))
        WHERE Id = @DocumentId;

        SET @Action = 'created';
    END
    ELSE
    BEGIN
        UPDATE dbo.T060Document
        SET PartyGUID             = COALESCE(@PartyGUID, PartyGUID),
            StatusId              = @StatusId,
            DocumentDate          = COALESCE(@IssueDate, DocumentDate),
            DueDate               = COALESCE(@DueDate, DueDate),
            DocumentNumber        = COALESCE(NULLIF(LTRIM(RTRIM(@InvoiceNumber)), ''), DocumentNumber),
            Name                  = COALESCE(@RecipientName, Name),
            DisplayName           = COALESCE(@RecipientName, DisplayName),
            Address1              = COALESCE(@RecipientAddress1, Address1),
            Address2              = COALESCE(@RecipientAddress2, Address2),
            City                  = COALESCE(@RecipientCity, City),
            State                 = COALESCE(@RecipientState, State),
            PostalCode            = COALESCE(@RecipientPostalCode, PostalCode),
            Phone                 = COALESCE(@RecipientPhone, Phone),
            Email                 = COALESCE(@RecipientEmail, Email),
            SubTotal              = COALESCE(@SubTotal, SubTotal),
            TPS                   = COALESCE(@TPS, TPS),
            TVQ                   = COALESCE(@TVQ, TVQ),
            Total                 = COALESCE(@Total, Total),
            SquareInvoiceId       = COALESCE(@SquareInvoiceId, SquareInvoiceId),
            SquareInvoiceVersion  = COALESCE(@SquareInvoiceVersion, SquareInvoiceVersion),
            SquareOrderId         = COALESCE(@SquareOrderId, SquareOrderId),
            SquarePaymentId       = COALESCE(@SquarePaymentId, SquarePaymentId),
            SquareSyncStatus      = 'IMPORT',
            SquareSyncDate        = GETDATE()
        WHERE Id = @DocumentId AND CompanyGUID = @CompanyGUID;

        SET @Action = 'updated';
    END

    -- 6. Remplacement des lignes (uniquement si des lignes sont fournies)
    IF EXISTS (SELECT 1 FROM @Lines)
    BEGIN
        DELETE FROM dbo.T061DocumentLine WHERE DocumentId = @DocumentId;

        INSERT INTO dbo.T061DocumentLine
            (DocumentId, ProductId, Description, Qty, UnitPrice, Amount, TaxeStatus, Ordre)
        SELECT
            @DocumentId,
            p.Id,                                   -- produit local relie via SquareItemId (NULL si introuvable)
            L.Description,
            ISNULL(L.Qty, 1),
            ISNULL(L.UnitPrice, 0),
            ISNULL(L.Amount, 0),
            CASE WHEN ISNULL(L.HasTax, 0) = 1 THEN @TaxableId ELSE @ExemptId END,
            ISNULL(L.Ordre, 0)
        FROM @Lines L
        LEFT JOIN dbo.T075Products p
               ON p.CompanyGUID = @CompanyGUID
              AND L.SquareItemId IS NOT NULL
              AND (p.SquareVariationId = L.SquareItemId OR p.SquareItemId = L.SquareItemId);

        -- T556 : le code de taxe de chaque ligne. Les montants de Square restent ceux de
        -- la pièce ; le code taxable est celui dont les taux correspondent aux taxes reçues.
        IF EXISTS (SELECT 1 FROM dbo.T553TaxeCode WHERE CompanyGUID = @CompanyGUID)
        BEGIN
            DECLARE @dDoc DATE = CAST(ISNULL(@IssueDate, GETDATE()) AS DATE);
            DECLARE @BaseTx DECIMAL(18,2) = (SELECT SUM(ISNULL(Amount, 0)) FROM @Lines WHERE ISNULL(HasTax, 0) = 1);
            DECLARE @R1 DECIMAL(9,4) = CASE WHEN @BaseTx > 0 AND @TPS IS NOT NULL THEN @TPS * 100 / @BaseTx END,
                    @R2 DECIMAL(9,4) = CASE WHEN @BaseTx > 0 AND @TVQ IS NOT NULL THEN @TVQ * 100 / @BaseTx END;
            DECLARE @Codes TABLE (Id INT, Statut VARCHAR(20), T1 DECIMAL(9,4), T2 DECIMAL(9,4), Ok BIT, Defaut BIT);
            INSERT @Codes SELECT f.[Id], f.Statut, f.T1, f.T2,
                                 CASE WHEN f.[Actif] = 1 AND f.UsageOk = 1 AND f.NbTaux > 0 THEN 1 ELSE 0 END, f.Defaut
                            FROM dbo.f1178CodesTaxeDoc(@CompanyGUID, @PartyGUID, @dDoc, 1) f;
            DECLARE @CodeTx INT = (SELECT TOP 1 cx.Id FROM @Codes cx
                                    WHERE Statut = 'TAXABLE' AND Ok = 1 AND @R1 IS NOT NULL AND @R2 IS NOT NULL
                                      AND ABS(T1 - @R1) < 0.5 AND ABS(T2 - @R2) < 0.5
                                    ORDER BY ABS(T1 - @R1) + ABS(T2 - @R2), Defaut DESC,
                               CASE WHEN EXISTS (SELECT 1 FROM dbo.T553TaxeComposante pc WHERE pc.[TaxeCodeId] = cx.Id AND pc.[PartRecuperable] < 100) THEN 1 ELSE 0 END, cx.Id);
            IF @CodeTx IS NULL SET @CodeTx = (SELECT TOP 1 Id FROM @Codes WHERE Statut = 'TAXABLE' AND Defaut = 1);
            DECLARE @CodeEx INT = (SELECT TOP 1 Id FROM @Codes WHERE Statut = 'EXEMPT' AND Defaut = 1);
            UPDATE l SET l.TaxeCodeId = CASE WHEN l.TaxeStatus = @TaxableId THEN @CodeTx ELSE @CodeEx END
              FROM dbo.T061DocumentLine l WHERE l.DocumentId = @DocumentId;
        END
    END

    SELECT @DocumentId AS DocumentId, @Action AS Action;
END

GO
