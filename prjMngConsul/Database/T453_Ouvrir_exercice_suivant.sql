-- =============================================================================
-- T453 : comptabiliser dans l'exercice suivant sans attendre la fermeture.
--   Jusqu'ici l'exercice suivant n'était créé qu'à la fermeture d'année
--   (sp_FermerExerciceFiscal) : une facture, un paiement ou une opération
--   bancaire daté après la fin de l'exercice restait impossible à comptabiliser
--   (« Période comptable clôturée ou inexistante ») tant que l'année n'était pas
--   fermée.
--
--   s1085OuvrirExerciceSuivant @CompanyGUID, @Date
--     Si aucun exercice de la compagnie ne contient @Date et que @Date tombe
--     dans l'année qui suit immédiatement le dernier exercice, crée cet exercice
--     (OUVERT) et ses 12 périodes (OUVERTE). Les deux exercices restent ouverts
--     en parallèle jusqu'à la fermeture du premier ; sp_FermerExerciceFiscal
--     réutilise l'exercice suivant s'il existe déjà (même année). Rien au-delà
--     d'un an : une date erronée (2207) ne crée pas d'exercice.
--
--   Les six procédures qui comptabilisent l'appellent avant de chercher la
--   période, et cherchent désormais la période par plage de dates de
--   l'exercice (date_debut..date_fin) et par compagnie, plutôt que par
--   « annee = YEAR(date) » : la plupart des exercices ne suivent pas l'année
--   civile (ex. 2025-07-15 → 2026-07-14), et deux procédures ne filtraient pas
--   la compagnie.
--     sp_ComptabiliserDocument, sp_EncaisserFactureClient,
--     sp_PayerFactureFournisseur, sp_ReglerFactureFournisseur,
--     sp_PayerDeclarationTaxe, s0989InscrireReleveEcriture
-- =============================================================================
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

CREATE OR ALTER PROCEDURE dbo.s1085OuvrirExerciceSuivant
    @CompanyGUID UNIQUEIDENTIFIER,
    @Date        DATE
AS
BEGIN
    SET NOCOUNT ON;
    IF @CompanyGUID IS NULL OR @Date IS NULL RETURN;

    IF EXISTS (SELECT 1 FROM dbo.T111Exercices WITH (UPDLOCK, HOLDLOCK)
                WHERE [CompanyGUID] = @CompanyGUID AND @Date BETWEEN [date_debut] AND [date_fin])
        RETURN;

    DECLARE @Annee INT, @Fin DATE;
    SELECT TOP 1 @Annee = [annee], @Fin = [date_fin]
      FROM dbo.T111Exercices WITH (UPDLOCK, HOLDLOCK)
     WHERE [CompanyGUID] = @CompanyGUID
     ORDER BY [date_fin] DESC;

    -- Seulement l'exercice qui suit immédiatement le dernier.
    IF @Fin IS NULL OR @Date <= @Fin OR @Date > DATEADD(YEAR, 1, @Fin) RETURN;
    IF EXISTS (SELECT 1 FROM dbo.T111Exercices WHERE [CompanyGUID] = @CompanyGUID AND [annee] = @Annee + 1) RETURN;

    DECLARE @Debut DATE = DATEADD(DAY, 1, @Fin), @NouvFin DATE = DATEADD(YEAR, 1, @Fin), @Id INT;
    INSERT INTO dbo.T111Exercices ([annee], [date_debut], [date_fin], [statut], [CompanyGUID], [created_at])
    VALUES (@Annee + 1, @Debut, @NouvFin, 'OUVERT', @CompanyGUID, GETDATE());
    SET @Id = SCOPE_IDENTITY();

    -- 12 périodes, du mois de début au mois de fin (libellé « Mois AAAA »).
    DECLARE @i INT = 0, @d DATE;
    WHILE @i < 12
    BEGIN
        SET @d = DATEADD(MONTH, @i, DATEFROMPARTS(YEAR(@Debut), MONTH(@Debut), 1));
        INSERT INTO dbo.T112Periodes ([exercice_id], [mois], [statut], [Libelle], [CompanyGUID])
        VALUES (@Id, MONTH(@d), 'OUVERTE',
                CHOOSE(MONTH(@d), 'Janvier', 'Février', 'Mars', 'Avril', 'Mai', 'Juin', 'Juillet',
                       'Août', 'Septembre', 'Octobre', 'Novembre', 'Décembre') + ' ' + CAST(YEAR(@d) AS VARCHAR(4)),
                @CompanyGUID);
        SET @i += 1;
    END
END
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

        IF @@ROWCOUNT = 0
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
                    'TPS 5% — '+ISNULL(@DocumentNumber,''),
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
                    'TVQ 9,975% — '+ISNULL(@DocumentNumber,''),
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
                    'TPS récupérable 5% — '+ISNULL(@DocumentNumber,''),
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
                VALUES (NEWID(),@EcrituresId,@CompteQST_AId,
                    'TVQ récupérable 9,975% — '+ISNULL(@DocumentNumber,''),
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

-- ============================================================
-- ENCAISSEMENT CLIENT — Les deux scénarios
-- MngConsul — SQL Server 2016+
--
-- Scénario A : Encaissement direct lié à une facture client
-- Scénario B : Import relevé bancaire + rapprochement
--
-- Tables réutilisées (déjà créées côté fournisseur) :
--   T140Reglement, T141ReglementDocument, T142ReleveBancaire
-- ============================================================


-- ============================================================
-- SCÉNARIO A — Encaissement direct
-- ============================================================

CREATE OR ALTER PROCEDURE [dbo].[sp_EncaisserFactureClient]
    @DocumentId         INT,              -- T060Document à encaisser
	  @CompanyGUID uniqueidentifier,
    @MontantEncaisse    DECIMAL(15,2),    -- montant reçu (peut être partiel)
    @DateEncaissement   DATE,
    @TypeReglement      VARCHAR(20) = 'VIREMENT',
    @CompteBanque       VARCHAR(20) = '1020',
    @Reference          VARCHAR(200) = NULL,
    @UserId             INT = 1
AS
BEGIN
    SET NOCOUNT ON;
    BEGIN TRANSACTION;
    BEGIN TRY

        DECLARE
            --@CompanyGUID        UNIQUEIDENTIFIER,
            @PartyId            INT,
            @PartyGUID          UNIQUEIDENTIFIER,
            @DocumentNumber     VARCHAR(200),
            @TotalDocument      DECIMAL(15,2),
            @DejaEncaisse       DECIMAL(15,2),
            @ResteAEncaisser    DECIMAL(15,2),
            @JournauxId         INT,
            @PeriodeId          INT,
            @EcrituresId        INT,
            @ReglementId        INT,
            @CompteClientId     INT,
            @CompteBanqueId     INT,
            @LettreCode         VARCHAR(10);

        -- ── 1. Récupère la facture client ──────────────────────
        SELECT
            --@CompanyGUID    = d.[CompanyGUID],
            @PartyGUID      = d.[PartyGUID],
            @DocumentNumber = d.[DocumentNumber],
            @TotalDocument  = CAST(d.[Total] AS DECIMAL(15,2)),
            @PartyId        = p.[Id]
        FROM [dbo].[T060Document] d
        LEFT JOIN [dbo].[T050Party] p ON p.[PartyGUID] = d.[PartyGUID]
        WHERE d.[Id] = @DocumentId
		  AND d.CompanyGUID =@CompanyGUID  
          AND d.[DocumentTypeId] = 1;  -- Facture client uniquement

        IF @@ROWCOUNT = 0
            THROW 50001, 'Facture client introuvable dans T060Document.', 1;

        IF NOT EXISTS (
            SELECT 1 FROM [dbo].[T137DocumentEcriture]
            WHERE [DocumentId]  = @DocumentId
			  and CompanyGUID = @CompanyGUID 
              AND [TypeEcriture] = 'COMPTABILISATION'
        )
            THROW 50002, 'Facture non comptabilisée. Exécuter sp_ComptabiliserDocument d abord.', 1;

        -- Calcule le déjà encaissé via T141ReglementDocument
        SELECT @DejaEncaisse = ISNULL(SUM(rd.[MontantImpute]), 0)
        FROM [dbo].[T141ReglementDocument] rd
        JOIN [dbo].[T140Reglement]         r  ON r.[Id] = rd.[ReglementId]
        WHERE rd.[DocumentId] = @DocumentId
          AND r.[Statut]      <> 'ANNULE'
		  and r.CompanyGUID =  @CompanyGUID 
          AND r.[Sens]        = 'ENCAISSEMENT';

        SET @ResteAEncaisser = @TotalDocument - @DejaEncaisse;

        IF @MontantEncaisse <= 0
            THROW 50003, 'Le montant encaissé doit être supérieur à 0.', 1;

        IF @MontantEncaisse > @ResteAEncaisser + 0.01
            THROW 50004, 'Montant supérieur au reste à encaisser.', 1;

        -- ── 2. Journal BANQUE ──────────────────────────────────
        SELECT TOP 1 @JournauxId = [Id]
        FROM [dbo].[T130Journaux]
        WHERE [Type]  = 'BANQUE' AND [Actif] = 1
          AND ([CompanyGUID] = @CompanyGUID OR [CompanyGUID] IS NULL)
        ORDER BY CASE WHEN [CompanyGUID] = @CompanyGUID THEN 0 ELSE 1 END;

        IF @JournauxId IS NULL
            THROW 50005, 'Journal BANQUE introuvable dans T130Journaux.', 1;

        -- ── 3. Période ouverte ─────────────────────────────────
        EXEC dbo.s1085OuvrirExerciceSuivant @CompanyGUID, @DateEncaissement;   -- T453
        SELECT @PeriodeId = p.[id]
        FROM [dbo].[T112Periodes]  p
        JOIN [dbo].[T111Exercices] ex ON ex.[id] = p.[exercice_id]
        WHERE p.[mois]    = MONTH(@DateEncaissement)
          AND CAST(@DateEncaissement AS DATE) BETWEEN ex.[date_debut] AND ex.[date_fin]   -- T453
          AND ex.[CompanyGUID] = @CompanyGUID
          AND p.[statut]  = 'OUVERTE'
          AND ex.[statut] = 'OUVERT'
		  AND p.CompanyGUID =  @CompanyGUID 

        IF @PeriodeId IS NULL
            THROW 50006, 'Période comptable clôturée ou inexistante.', 1;

        -- ── 4. Comptes ─────────────────────────────────────────
        SELECT @CompteClientId = [Id] FROM [dbo].[T121PlanComptable]
        WHERE [Compte] = '1100' AND [Actif] = 1
          AND ([CompanyGUID] = @CompanyGUID OR [CompanyGUID] IS NULL)
        ORDER BY CASE WHEN [CompanyGUID] = @CompanyGUID THEN 0 ELSE 1 END
        OFFSET 0 ROWS FETCH NEXT 1 ROWS ONLY;

        SELECT @CompteBanqueId = [Id] FROM [dbo].[T121PlanComptable]
        WHERE [Compte] = @CompteBanque AND [Actif] = 1
          AND ([CompanyGUID] = @CompanyGUID OR [CompanyGUID] IS NULL)
        ORDER BY CASE WHEN [CompanyGUID] = @CompanyGUID THEN 0 ELSE 1 END
        OFFSET 0 ROWS FETCH NEXT 1 ROWS ONLY;

        IF @CompteClientId IS NULL THROW 50007, 'Compte 1100 introuvable.', 1;
        IF @CompteBanqueId IS NULL THROW 50008, 'Compte banque introuvable.', 1;

        -- ── 5. Génère le code de lettrage ──────────────────────
        DECLARE @MaxLettre INT;
        SELECT @MaxLettre = COUNT(DISTINCT [LettreCode])
        FROM [dbo].[T136LignesEcriture]
        WHERE [PartyId] = @PartyId AND [LettreCode] IS NOT NULL;

        SET @LettreCode = CHAR(65 + (@MaxLettre % 26)) +
            CASE WHEN @MaxLettre >= 26
                 THEN CAST(@MaxLettre / 26 AS VARCHAR)
                 ELSE '' END;

        -- ── 6. Enregistre dans T140Reglement ───────────────────
        INSERT INTO [dbo].[T140Reglement] (
            [ReglementGUID],[CompanyGUID],[PartyId],
            [DateReglement],[Montant],[Reference],
            [TypeReglement],[Sens],[CompteBanque],
            [Statut],[Created],[CreatedBy]
        )
        VALUES (
            NEWID(),@CompanyGUID,@PartyId,
            @DateEncaissement,@MontantEncaisse,@Reference,
            @TypeReglement,'ENCAISSEMENT',@CompteBanque,
            'EN_ATTENTE',GETDATE(),@UserId
        );
        SET @ReglementId = SCOPE_IDENTITY();

        -- ── 7. Imputation sur la facture ───────────────────────
        INSERT INTO [dbo].[T141ReglementDocument]
            ([ReglementId],[DocumentId],[MontantImpute],[LettreCode],[Created])
        VALUES
            (@ReglementId,@DocumentId,@MontantEncaisse,@LettreCode,GETDATE());

        -- ── 8. Écriture comptable dans T135Ecritures ───────────
        INSERT INTO [dbo].[T135Ecritures] (
            [EcrituresGUID],[CompanyGUID],[JournauxId],[PeriodeId],
            [PartyId],[DateEcriture],[NumeroPiece],[Libelle],
            [Statut],[SourceType],[SourceId],[Created],[CreatedBy]
        )
        VALUES (
            NEWID(),@CompanyGUID,@JournauxId,@PeriodeId,
            @PartyId,@DateEncaissement,
            ISNULL(@Reference,'ENC-'+ISNULL(@DocumentNumber,'')),
            'Encaissement — '+ISNULL(@DocumentNumber,'')+
                CASE WHEN @Reference IS NOT NULL
                     THEN ' ('+@Reference+')' ELSE '' END,
            'BROUILLON','REGLEMENT',@DocumentId,GETDATE(),@UserId
        );
        SET @EcrituresId = SCOPE_IDENTITY();

        -- ── 9. Lignes de l'écriture ────────────────────────────
        --
        -- Encaissement client = MIROIR du paiement fournisseur
        --
        -- 1020 Banque         → DÉBIT  (argent qui entre)
        -- 1100 Comptes clients → CRÉDIT (on solde la créance)

        -- 1020 Banque → DÉBIT (argent reçu)
        INSERT INTO [dbo].[T136LignesEcriture] (
            [LignesEcritureGUID],[EcrituresId],[PlanComptableId],
            [Libelle],[MontantDebit],[MontantCredit],
            [Ordre],[Created],[CreatedBy]
        )
        VALUES (
            NEWID(),@EcrituresId,@CompteBanqueId,
            ISNULL(@Reference,'Encaissement client'),
            @MontantEncaisse,0,
            1,GETDATE(),@UserId
        );

        -- 1100 Clients → CRÉDIT (solde la créance)
        INSERT INTO [dbo].[T136LignesEcriture] (
            [LignesEcritureGUID],[EcrituresId],[PlanComptableId],
            [PartyId],[Libelle],[MontantDebit],[MontantCredit],
            [Ordre],[LettreCode],[LettreDate],[Created],[CreatedBy]
        )
        VALUES (
            NEWID(),@EcrituresId,@CompteClientId,
            @PartyId,
            'Encaissement — '+ISNULL(@DocumentNumber,''),
            0,@MontantEncaisse,
            2,@LettreCode,GETDATE(),GETDATE(),@UserId
        );

        -- ── 10. Valide l'écriture ──────────────────────────────
        UPDATE [dbo].[T135Ecritures]
        SET [Statut]='VALIDEE',[ValidatedAt]=GETDATE(),[ValidatedBy]=@UserId
        WHERE [Id] = @EcrituresId and [CompanyGUID]=@CompanyGUID;

        -- ── 11. Lettre la ligne 1100 de la facture originale ───
        DECLARE @EcritureFactureId INT;
        SELECT @EcritureFactureId = e.[Id]
        FROM [dbo].[T137DocumentEcriture] de
        JOIN [dbo].[T135Ecritures]        e  ON e.[Id] = de.[EcrituresId]
        WHERE de.[DocumentId]   = @DocumentId
		  and de.[CompanyGUID]=@CompanyGUID 
          AND de.[TypeEcriture] = 'COMPTABILISATION';

        UPDATE [dbo].[T136LignesEcriture]
        SET [LettreCode] = @LettreCode,
            [LettreDate] = GETDATE()
        WHERE [EcrituresId]     = @EcritureFactureId
          AND [PlanComptableId] = @CompteClientId
          AND [LettreCode]      IS NULL;

        -- ── 12. Lien T137DocumentEcriture ──────────────────────
        INSERT INTO [dbo].[T137DocumentEcriture] (
            [DocumentEcritureGUID],[CompanyGUID],[DocumentId],
            [EcrituresId],[TypeEcriture],[Created],[CreatedBy]
        )
        VALUES (
            NEWID(),@CompanyGUID,@DocumentId,
            @EcrituresId,'REGLEMENT',GETDATE(),@UserId
        );

        -- ── 13. Met à jour T140Reglement ───────────────────────
        UPDATE [dbo].[T140Reglement]
        SET [Statut]='COMPTABILISE',[EcrituresId]=@EcrituresId
        WHERE [Id] = @ReglementId and [CompanyGUID]=@CompanyGUID;

        COMMIT TRANSACTION;

        SELECT
            @ReglementId                            AS ReglementId,
            @EcrituresId                            AS EcrituresId,
            @MontantEncaisse                        AS MontantEncaisse,
            @ResteAEncaisser - @MontantEncaisse     AS ResteAEncaisser,
            @LettreCode                             AS LettreCode,
            CASE
                WHEN ABS(@MontantEncaisse - @ResteAEncaisser) < 0.01
                THEN 'SOLDÉ TOTAL'
                ELSE 'ENCAISSEMENT PARTIEL'
            END                                     AS StatutEncaissement;

    END TRY
    BEGIN CATCH
        ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END;
GO

CREATE OR ALTER PROCEDURE [dbo].[sp_PayerFactureFournisseur]
    @DocumentId         INT,
	@CompanyGUID        uniqueidentifier,
    @MontantPaye        DECIMAL(15,2),
    @DatePaiement       DATE,
    @TypeReglement      VARCHAR(20)  = 'VIREMENT',
    @CompteBanque       VARCHAR(20)  = '1020',
    @Reference          VARCHAR(200) = NULL,
    @UserId             INT          = 1
AS
BEGIN
    SET NOCOUNT ON;
    BEGIN TRANSACTION;
    BEGIN TRY

        DECLARE
           
            @PartyId             INT,
            @PartyGUID           UNIQUEIDENTIFIER,
            @DocumentNumber      VARCHAR(200),
            @TotalDocument       DECIMAL(15,2),
            @DejaPaye            DECIMAL(15,2),
            @ResteAPayer         DECIMAL(15,2),
            @JournauxId          INT,
            @PeriodeId           INT,
            @EcrituresId         INT,
            @ReglementId         INT,
            @CompteFournisseurId INT,
            @CompteBanqueId      INT,
            @LettreCode          VARCHAR(10);

        -- 1. Récupère la facture fournisseur (DocumentTypeId = 2)
        SELECT
           
            @PartyGUID      = d.[PartyGUID],
            @DocumentNumber = d.[DocumentNumber],
            @TotalDocument  = CAST(d.[Total] AS DECIMAL(15,2)),
            @PartyId        = p.[Id]
        FROM [dbo].[T060Document] d
        LEFT JOIN [dbo].[T050Party] p ON p.[PartyGUID] = d.[PartyGUID]
        WHERE d.[Id] = @DocumentId
          AND d.[DocumentTypeId] in (2,5);

        IF @@ROWCOUNT = 0
            THROW 50001, 'Facture fournisseur introuvable dans T060Document.', 1;

        IF NOT EXISTS (
            SELECT 1 FROM [dbo].[T137DocumentEcriture]
            WHERE [DocumentId]  = @DocumentId
			  and [CompanyGUID] = @CompanyGUID
              AND [TypeEcriture] = 'COMPTABILISATION'
        )
            THROW 50002, 'Facture non comptabilisée. Exécuter sp_ComptabiliserDocument d abord.', 1;

        SELECT @DejaPaye = ISNULL(SUM(rd.[MontantImpute]), 0)
        FROM [dbo].[T141ReglementDocument] rd
        JOIN [dbo].[T140Reglement]         r  ON r.[Id] = rd.[ReglementId]
        WHERE rd.[DocumentId] = @DocumentId
          AND r.[Statut]      <> 'ANNULE'
		  and r.[CompanyGUID] = @CompanyGUID
          AND r.[Sens]        = 'DECAISSEMENT';

        SET @ResteAPayer = @TotalDocument - @DejaPaye;

        IF @MontantPaye <= 0
            THROW 50003, 'Le montant payé doit être supérieur à 0.', 1;

        IF @MontantPaye > @ResteAPayer + 0.01
            THROW 50004, 'Montant supérieur au reste à payer.', 1;

        -- 2. Journal BANQUE
        SELECT TOP 1 @JournauxId = [Id]
        FROM [dbo].[T130Journaux]
        WHERE [Type]  = 'BANQUE' AND [Actif] = 1
          AND ([CompanyGUID] = @CompanyGUID OR [CompanyGUID] IS NULL)
        ORDER BY CASE WHEN [CompanyGUID] = @CompanyGUID THEN 0 ELSE 1 END;

        IF @JournauxId IS NULL
            THROW 50005, 'Journal BANQUE introuvable dans T130Journaux.', 1;

        -- 3. Période ouverte
        EXEC dbo.s1085OuvrirExerciceSuivant @CompanyGUID, @DatePaiement;   -- T453
        SELECT @PeriodeId = p.[id]
        FROM [dbo].[T112Periodes]  p
        JOIN [dbo].[T111Exercices] ex ON ex.[id] = p.[exercice_id]
        WHERE p.[mois]    = MONTH(@DatePaiement)
		 and p.[CompanyGUID] = @CompanyGUID
          AND CAST(@DatePaiement AS DATE) BETWEEN ex.[date_debut] AND ex.[date_fin]   -- T453
          AND ex.[CompanyGUID] = @CompanyGUID
          AND p.[statut]  = 'OUVERTE'
          AND ex.[statut] = 'OUVERT';

        IF @PeriodeId IS NULL
            THROW 50006, 'Période comptable clôturée ou inexistante.', 1;

        -- 4. Comptes (2100 Fournisseurs au lieu de 1100 Clients)
        SELECT @CompteFournisseurId = [Id] FROM [dbo].[T121PlanComptable]
        WHERE [Compte] = '2100' AND [Actif] = 1
          AND ([CompanyGUID] = @CompanyGUID OR [CompanyGUID] IS NULL)
        ORDER BY CASE WHEN [CompanyGUID] = @CompanyGUID THEN 0 ELSE 1 END
        OFFSET 0 ROWS FETCH NEXT 1 ROWS ONLY;

        SELECT @CompteBanqueId = [Id] FROM [dbo].[T121PlanComptable]
        WHERE [Compte] = @CompteBanque AND [Actif] = 1
          AND ([CompanyGUID] = @CompanyGUID OR [CompanyGUID] IS NULL)
        ORDER BY CASE WHEN [CompanyGUID] = @CompanyGUID THEN 0 ELSE 1 END
        OFFSET 0 ROWS FETCH NEXT 1 ROWS ONLY;

        IF @CompteFournisseurId IS NULL THROW 50007, 'Compte 2100 introuvable.', 1;
        IF @CompteBanqueId      IS NULL THROW 50008, 'Compte banque introuvable.', 1;

        -- 5. Génère le code de lettrage
        DECLARE @MaxLettre INT;
        SELECT @MaxLettre = COUNT(DISTINCT [LettreCode])
        FROM [dbo].[T136LignesEcriture]
        WHERE [PartyId] = @PartyId AND [LettreCode] IS NOT NULL;

        SET @LettreCode = CHAR(65 + (@MaxLettre % 26)) +
            CASE WHEN @MaxLettre >= 26
                 THEN CAST(@MaxLettre / 26 AS VARCHAR)
                 ELSE '' END;

        -- 6. T140Reglement (Sens = DECAISSEMENT)
        INSERT INTO [dbo].[T140Reglement] (
            [ReglementGUID],[CompanyGUID],[PartyId],
            [DateReglement],[Montant],[Reference],
            [TypeReglement],[Sens],[CompteBanque],
            [Statut],[Created],[CreatedBy]
        )
        VALUES (
            NEWID(),@CompanyGUID,@PartyId,
            @DatePaiement,@MontantPaye,@Reference,
            @TypeReglement,'DECAISSEMENT',@CompteBanque,
            'EN_ATTENTE',GETDATE(),@UserId
        );
        SET @ReglementId = SCOPE_IDENTITY();

        -- 7. Imputation
        INSERT INTO [dbo].[T141ReglementDocument]
            ([ReglementId],[DocumentId],[MontantImpute],[LettreCode],[Created])
        VALUES
            (@ReglementId,@DocumentId,@MontantPaye,@LettreCode,GETDATE());

        -- 8. T135Ecritures (préfixe PMT-, libellé Paiement)
        INSERT INTO [dbo].[T135Ecritures] (
            [EcrituresGUID],[CompanyGUID],[JournauxId],[PeriodeId],
            [PartyId],[DateEcriture],[NumeroPiece],[Libelle],
            [Statut],[SourceType],[SourceId],[Created],[CreatedBy]
        )
        VALUES (
            NEWID(),@CompanyGUID,@JournauxId,@PeriodeId,
            @PartyId,@DatePaiement,
            ISNULL(@Reference,'PMT-'+ISNULL(@DocumentNumber,'')),
            'Paiement — '+ISNULL(@DocumentNumber,'')+
                CASE WHEN @Reference IS NOT NULL
                     THEN ' ('+@Reference+')' ELSE '' END,
            'BROUILLON','REGLEMENT',@DocumentId,GETDATE(),@UserId
        );
        SET @EcrituresId = SCOPE_IDENTITY();

        -- 9. Lignes — sens comptable INVERSÉ vs encaissement
        --   2100 Fournisseurs → DÉBIT (solde la dette)
        --   1020 Banque       → CRÉDIT (argent sorti)

        -- 2100 Fournisseurs → DÉBIT (avec PartyId + LettreCode)
        INSERT INTO [dbo].[T136LignesEcriture] (
            [LignesEcritureGUID],[EcrituresId],[PlanComptableId],
            [PartyId],[Libelle],[MontantDebit],[MontantCredit],
            [Ordre],[LettreCode],[LettreDate],[Created],[CreatedBy]
        )
        VALUES (
            NEWID(),@EcrituresId,@CompteFournisseurId,
            @PartyId,
            'Paiement — '+ISNULL(@DocumentNumber,''),
            @MontantPaye,0,
            1,@LettreCode,GETDATE(),GETDATE(),@UserId
        );

        -- 1020 Banque → CRÉDIT (sans PartyId)
        INSERT INTO [dbo].[T136LignesEcriture] (
            [LignesEcritureGUID],[EcrituresId],[PlanComptableId],
            [Libelle],[MontantDebit],[MontantCredit],
            [Ordre],[Created],[CreatedBy]
        )
        VALUES (
            NEWID(),@EcrituresId,@CompteBanqueId,
            ISNULL(@Reference,'Paiement fournisseur'),
            0,@MontantPaye,
            2,GETDATE(),@UserId
        );

        -- 10. Valide l'écriture
        UPDATE [dbo].[T135Ecritures]
        SET [Statut]='VALIDEE',[ValidatedAt]=GETDATE(),[ValidatedBy]=@UserId
        WHERE [Id] = @EcrituresId 	  and [CompanyGUID] = @CompanyGUID

        -- 11. Lettre la ligne 2100 de la facture originale
        DECLARE @EcritureFactureId INT;
        SELECT @EcritureFactureId = e.[Id]
        FROM [dbo].[T137DocumentEcriture] de
        JOIN [dbo].[T135Ecritures]        e  ON e.[Id] = de.[EcrituresId]
        WHERE de.[DocumentId]   = @DocumentId
          AND de.[TypeEcriture] = 'COMPTABILISATION'
		   and de.[CompanyGUID] = @CompanyGUID

        UPDATE [dbo].[T136LignesEcriture]
        SET [LettreCode] = @LettreCode,
            [LettreDate] = GETDATE()
        WHERE [EcrituresId]     = @EcritureFactureId
          AND [PlanComptableId] = @CompteFournisseurId
          AND [LettreCode]      IS NULL;

        -- 12. Lien T137DocumentEcriture
        INSERT INTO [dbo].[T137DocumentEcriture] (
            [DocumentEcritureGUID],[CompanyGUID],[DocumentId],
            [EcrituresId],[TypeEcriture],[Created],[CreatedBy]
        )
        VALUES (
            NEWID(),@CompanyGUID,@DocumentId,
            @EcrituresId,'REGLEMENT',GETDATE(),@UserId
        );

        -- 13. Met à jour T140Reglement
        UPDATE [dbo].[T140Reglement]
        SET [Statut]='COMPTABILISE',[EcrituresId]=@EcrituresId 
        WHERE [Id] = @ReglementId 	  and [CompanyGUID] = @CompanyGUID

        COMMIT TRANSACTION;

        SELECT
            @ReglementId                       AS ReglementId,
            @EcrituresId                       AS EcrituresId,
            @MontantPaye                       AS MontantPaye,
            @ResteAPayer - @MontantPaye        AS ResteAPayer,
            @LettreCode                        AS LettreCode,
            CASE
                WHEN ABS(@MontantPaye - @ResteAPayer) < 0.01
                THEN 'SOLDÉ TOTAL'
                ELSE 'PAIEMENT PARTIEL'
            END                                AS StatutPaiement;

    END TRY
    BEGIN CATCH
        ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END;
GO

-- ============================================================
-- SCÉNARIO A — Règlement direct lié à une facture
-- ============================================================

CREATE OR ALTER PROCEDURE [dbo].[sp_ReglerFactureFournisseur]
    @DocumentId     INT,              -- T060Document à régler
    @MontantRegle   DECIMAL(15,2),    -- montant payé (peut être partiel)
    @DateReglement  DATE,
    @TypeReglement  VARCHAR(20) = 'VIREMENT',
    @CompteBanque   VARCHAR(20) = '1020',
    @Reference      VARCHAR(200) = NULL,
    @UserId         INT = 1
AS
BEGIN
    SET NOCOUNT ON;
    BEGIN TRANSACTION;
    BEGIN TRY

        DECLARE
            @CompanyGUID        UNIQUEIDENTIFIER,
            @PartyId            INT,
            @PartyGUID          UNIQUEIDENTIFIER,
            @DocumentNumber     VARCHAR(200),
            @TotalDocument      DECIMAL(15,2),
            @DejaRegle          DECIMAL(15,2),
            @ResteARegler       DECIMAL(15,2),
            @JournauxId         INT,
            @PeriodeId          INT,
            @EcrituresId        INT,
            @ReglementId        INT,
            @CompteFournId      INT,
            @CompteBanqueId     INT,
            @LettreCode         VARCHAR(10);

        -- ── 1. Récupère la facture ─────────────────────────────
        SELECT
            @CompanyGUID    = d.[CompanyGUID],
            @PartyGUID      = d.[PartyGUID],
            @DocumentNumber = d.[DocumentNumber],
            @TotalDocument  = CAST(d.[Total] AS DECIMAL(15,2)),
            @PartyId        = p.[Id]
        FROM [dbo].[T060Document] d
        LEFT JOIN [dbo].[T050Party] p ON p.[PartyGUID] = d.[PartyGUID]
        WHERE d.[Id] = @DocumentId
          AND d.[DocumentTypeId] IN (2, 5);  -- Facture fourn. ou Reçu OCR

        IF @@ROWCOUNT = 0
            THROW 50001, 'Facture fournisseur introuvable.', 1;

        IF NOT EXISTS (
            SELECT 1 FROM [dbo].[T137DocumentEcriture]
            WHERE [DocumentId] = @DocumentId
              AND [TypeEcriture] = 'COMPTABILISATION'
        )
            THROW 50002, 'Facture non comptabilisée. Exécuter sp_ComptabiliserDocument d abord.', 1;

        -- Calcule le déjà réglé via T141ReglementDocument
        SELECT @DejaRegle = ISNULL(SUM(rd.[MontantImpute]), 0)
        FROM [dbo].[T141ReglementDocument] rd
        JOIN [dbo].[T140Reglement]         r  ON r.[Id] = rd.[ReglementId]
        WHERE rd.[DocumentId] = @DocumentId
          AND r.[Statut] <> 'ANNULE';

        SET @ResteARegler = @TotalDocument - @DejaRegle;

        IF @MontantRegle <= 0
            THROW 50003, 'Montant doit être supérieur à 0.', 1;

        IF @MontantRegle > @ResteARegler + 0.01  -- tolérance arrondi
            THROW 50004, 'Montant supérieur au reste à régler.', 1;

        -- ── 2. Journal BANQUE ──────────────────────────────────
        SELECT TOP 1 @JournauxId = [Id]
        FROM [dbo].[T130Journaux]
        WHERE [Type] = 'BANQUE' AND [Actif] = 1
          AND ([CompanyGUID] = @CompanyGUID OR [CompanyGUID] IS NULL)
        ORDER BY CASE WHEN [CompanyGUID] = @CompanyGUID THEN 0 ELSE 1 END;

        IF @JournauxId IS NULL
            THROW 50005, 'Journal BANQUE introuvable dans T130Journaux.', 1;

        -- ── 3. Période ouverte ─────────────────────────────────
        EXEC dbo.s1085OuvrirExerciceSuivant @CompanyGUID, @DateReglement;   -- T453
        SELECT @PeriodeId = p.[id]
        FROM [dbo].[T112Periodes]  p
        JOIN [dbo].[T111Exercices] ex ON ex.[id] = p.[exercice_id]
        WHERE p.[mois]    = MONTH(@DateReglement)
          AND CAST(@DateReglement AS DATE) BETWEEN ex.[date_debut] AND ex.[date_fin]   -- T453
          AND ex.[CompanyGUID] = @CompanyGUID
          AND p.[statut]  = 'OUVERTE'
          AND ex.[statut] = 'OUVERT';

        IF @PeriodeId IS NULL
            THROW 50006, 'Période comptable clôturée ou inexistante.', 1;

        -- ── 4. Comptes ─────────────────────────────────────────
        SELECT @CompteFournId = [Id] FROM [dbo].[T121PlanComptable]
        WHERE [Compte] = '3010' AND [Actif] = 1
          AND ([CompanyGUID] = @CompanyGUID OR [CompanyGUID] IS NULL)
        ORDER BY CASE WHEN [CompanyGUID] = @CompanyGUID THEN 0 ELSE 1 END
        OFFSET 0 ROWS FETCH NEXT 1 ROWS ONLY;

        SELECT @CompteBanqueId = [Id] FROM [dbo].[T121PlanComptable]
        WHERE [Compte] = @CompteBanque AND [Actif] = 1
          AND ([CompanyGUID] = @CompanyGUID OR [CompanyGUID] IS NULL)
        ORDER BY CASE WHEN [CompanyGUID] = @CompanyGUID THEN 0 ELSE 1 END
        OFFSET 0 ROWS FETCH NEXT 1 ROWS ONLY;

        IF @CompteFournId IS NULL  THROW 50007, 'Compte 3010 introuvable.', 1;
        IF @CompteBanqueId IS NULL THROW 50008, 'Compte banque introuvable.', 1;

        -- ── 5. Génère le code de lettrage ──────────────────────
        DECLARE @MaxLettre INT;
        SELECT @MaxLettre = COUNT(DISTINCT [LettreCode])
        FROM [dbo].[T136LignesEcriture]
        WHERE [PartyId] = @PartyId AND [LettreCode] IS NOT NULL;

        SET @LettreCode = CHAR(65 + (@MaxLettre % 26)) +
            CASE WHEN @MaxLettre >= 26
                 THEN CAST(@MaxLettre / 26 AS VARCHAR)
                 ELSE '' END;

        -- ── 6. Enregistre le règlement dans T140Reglement ──────
        INSERT INTO [dbo].[T140Reglement] (
            [ReglementGUID],[CompanyGUID],[PartyId],
            [DateReglement],[Montant],[Reference],
            [TypeReglement],[Sens],[CompteBanque],
            [Statut],[Created],[CreatedBy]
        )
        VALUES (
            NEWID(),@CompanyGUID,@PartyId,
            @DateReglement,@MontantRegle,@Reference,
            @TypeReglement,'PAIEMENT',@CompteBanque,
            'EN_ATTENTE',GETDATE(),@UserId
        );
        SET @ReglementId = SCOPE_IDENTITY();

        -- ── 7. Imputation sur la facture (T141ReglementDocument) ─
        INSERT INTO [dbo].[T141ReglementDocument]
            ([ReglementId],[DocumentId],[MontantImpute],[LettreCode],[Created])
        VALUES
            (@ReglementId,@DocumentId,@MontantRegle,@LettreCode,GETDATE());

        -- ── 8. Écriture comptable dans T135Ecritures ───────────
        INSERT INTO [dbo].[T135Ecritures] (
            [EcrituresGUID],[CompanyGUID],[JournauxId],[PeriodeId],
            [PartyId],[DateEcriture],[NumeroPiece],[Libelle],
            [Statut],[SourceType],[SourceId],[Created],[CreatedBy]
        )
        VALUES (
            NEWID(),@CompanyGUID,@JournauxId,@PeriodeId,
            @PartyId,@DateReglement,
            ISNULL(@Reference,'REG-'+ISNULL(@DocumentNumber,'')),
            'Paiement — '+ISNULL(@DocumentNumber,'')+
                CASE WHEN @Reference IS NOT NULL THEN ' ('+@Reference+')' ELSE '' END,
            'BROUILLON','REGLEMENT',@DocumentId,GETDATE(),@UserId
        );
        SET @EcrituresId = SCOPE_IDENTITY();

        -- ── 9. Lignes de l'écriture ────────────────────────────
        -- 3010 Fournisseurs → DÉBIT (réduit la dette)
        INSERT INTO [dbo].[T136LignesEcriture] (
            [LignesEcritureGUID],[EcrituresId],[PlanComptableId],
            [PartyId],[Libelle],[MontantDebit],[MontantCredit],
            [Ordre],[LettreCode],[LettreDate],[Created],[CreatedBy]
        )
        VALUES (
            NEWID(),@EcrituresId,@CompteFournId,
            @PartyId,'Paiement — '+ISNULL(@DocumentNumber,''),
            @MontantRegle,0,
            1,@LettreCode,GETDATE(),GETDATE(),@UserId
        );

        -- 1020 Banque → CRÉDIT (argent qui sort)
        INSERT INTO [dbo].[T136LignesEcriture] (
            [LignesEcritureGUID],[EcrituresId],[PlanComptableId],
            [Libelle],[MontantDebit],[MontantCredit],
            [Ordre],[Created],[CreatedBy]
        )
        VALUES (
            NEWID(),@EcrituresId,@CompteBanqueId,
            ISNULL(@Reference,'Paiement fournisseur'),
            0,@MontantRegle,
            2,GETDATE(),@UserId
        );

        -- ── 10. Valide l'écriture ──────────────────────────────
        UPDATE [dbo].[T135Ecritures]
        SET [Statut]='VALIDEE',[ValidatedAt]=GETDATE(),[ValidatedBy]=@UserId
        WHERE [Id] = @EcrituresId;

        -- ── 11. Lettre la ligne 3010 de la facture originale ───
        DECLARE @EcritureFactureId INT;
        SELECT @EcritureFactureId = e.[Id]
        FROM [dbo].[T137DocumentEcriture] de
        JOIN [dbo].[T135Ecritures]        e ON e.[Id] = de.[EcrituresId]
        WHERE de.[DocumentId] = @DocumentId
          AND de.[TypeEcriture] = 'COMPTABILISATION';

        UPDATE [dbo].[T136LignesEcriture]
        SET [LettreCode] = @LettreCode,
            [LettreDate] = GETDATE()
        WHERE [EcrituresId]     = @EcritureFactureId
          AND [PlanComptableId] = @CompteFournId
          AND [LettreCode]      IS NULL;

        -- ── 12. Lien T137DocumentEcriture ──────────────────────
        INSERT INTO [dbo].[T137DocumentEcriture] (
            [DocumentEcritureGUID],[CompanyGUID],[DocumentId],
            [EcrituresId],[TypeEcriture],[Created],[CreatedBy]
        )
        VALUES (
            NEWID(),@CompanyGUID,@DocumentId,
            @EcrituresId,'REGLEMENT',GETDATE(),@UserId
        );

        -- ── 13. Met à jour T140Reglement ───────────────────────
        UPDATE [dbo].[T140Reglement]
        SET [Statut]='COMPTABILISE',[EcrituresId]=@EcrituresId
        WHERE [Id] = @ReglementId;

        COMMIT TRANSACTION;

        SELECT
            @ReglementId                        AS ReglementId,
            @EcrituresId                        AS EcrituresId,
            @MontantRegle                       AS MontantRegle,
            @ResteARegler - @MontantRegle       AS ResteARegler,
            @LettreCode                         AS LettreCode,
            CASE WHEN ABS(@MontantRegle - @ResteARegler) < 0.01
                 THEN 'SOLDE TOTAL'
                 ELSE 'RÈGLEMENT PARTIEL'
            END                                 AS StatutReglement;

    END TRY
    BEGIN CATCH
        ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END;
GO

CREATE OR ALTER PROCEDURE [dbo].[sp_PayerDeclarationTaxe]
    @RapportId          INT,
    @DatePaiement       DATE,
    @Reference          VARCHAR(200) = NULL,
    @UserId             INT = 1
AS
BEGIN
    SET NOCOUNT ON;
    BEGIN TRANSACTION;
    BEGIN TRY

        DECLARE
            @CompanyGUID    UNIQUEIDENTIFIER,
            @TPS_Percue     DECIMAL(15,2),
            @TVQ_Percue     DECIMAL(15,2),
            @TPS_Nette      DECIMAL(15,2),
            @TVQ_Nette      DECIMAL(15,2),
            @CTI_Ajust      DECIMAL(15,2),
            @RTI_Ajust      DECIMAL(15,2),
            @JournauxId     INT,
            @PeriodeId      INT,
            @EcrituresId    INT,
            @CompteTPS_VId  INT,
            @CompteQST_VId  INT,
            @CompteTPS_AId  INT,
            @CompteQST_AId  INT,
            @CompteBankId   INT,
            @PayerLe        DATE;

        SELECT
            @CompanyGUID = [CompanyGUID],
            @TPS_Nette   = [TPS_Nette] + ISNULL([CTI_Ajustement], 0),
            @TVQ_Nette   = [TVQ_Nette] + ISNULL([RTI_Ajustement], 0),
            @TPS_Percue  = ISNULL([TPS_Percue], 0),
            @TVQ_Percue  = ISNULL([TVQ_Percue], 0),
            @PayerLe     = [PayerLe]
        FROM [dbo].[T070RapportTaxe]
        WHERE [Id] = @RapportId;

        IF @@ROWCOUNT = 0
            THROW 50001, 'Rapport de taxe introuvable.', 1;

        IF @TPS_Nette + @TVQ_Nette <= 0
            THROW 50002, 'Rien à remettre — solde nul ou créditeur.', 1;

        -- Journal OD pour la remise de taxes
        SELECT TOP 1 @JournauxId = [Id]
        FROM [dbo].[T130Journaux]
        WHERE [Type] = 'OD' AND [Actif] = 1
          AND ([CompanyGUID] = @CompanyGUID OR [CompanyGUID] IS NULL)
        ORDER BY CASE WHEN [CompanyGUID] = @CompanyGUID THEN 0 ELSE 1 END;

        -- Période
        EXEC dbo.s1085OuvrirExerciceSuivant @CompanyGUID, @DatePaiement;   -- T453
        SELECT @PeriodeId = p.[id]
        FROM [dbo].[T112Periodes]  p
        JOIN [dbo].[T111Exercices] ex ON ex.[id] = p.[exercice_id]
        WHERE p.[mois]    = MONTH(@DatePaiement)
          AND CAST(@DatePaiement AS DATE) BETWEEN ex.[date_debut] AND ex.[date_fin]   -- T453
          AND ex.[CompanyGUID] = @CompanyGUID
          AND p.[statut]  = 'OUVERTE'
          AND ex.[statut] = 'OUVERT'
          AND ex.[CompanyGUID] = @CompanyGUID;   -- T445 : la période de CETTE compagnie

        IF @PeriodeId IS NULL
            THROW 50003, 'Période clôturée ou inexistante.', 1;

        -- Comptes
        SELECT @CompteTPS_VId = [Id] FROM [dbo].[T121PlanComptable]
        WHERE [Compte] = '2200' AND [Actif] = 1
          AND ([CompanyGUID] = @CompanyGUID OR [CompanyGUID] IS NULL)
        ORDER BY CASE WHEN [CompanyGUID] = @CompanyGUID THEN 0 ELSE 1 END
        OFFSET 0 ROWS FETCH NEXT 1 ROWS ONLY;

        SELECT @CompteQST_VId = [Id] FROM [dbo].[T121PlanComptable]
        WHERE [Compte] = '2210' AND [Actif] = 1
          AND ([CompanyGUID] = @CompanyGUID OR [CompanyGUID] IS NULL)
        ORDER BY CASE WHEN [CompanyGUID] = @CompanyGUID THEN 0 ELSE 1 END
        OFFSET 0 ROWS FETCH NEXT 1 ROWS ONLY;

        SELECT @CompteTPS_AId = [Id] FROM [dbo].[T121PlanComptable]
        WHERE [Compte] = '1450' AND [Actif] = 1
          AND ([CompanyGUID] = @CompanyGUID OR [CompanyGUID] IS NULL)
        ORDER BY CASE WHEN [CompanyGUID] = @CompanyGUID THEN 0 ELSE 1 END
        OFFSET 0 ROWS FETCH NEXT 1 ROWS ONLY;

        SELECT @CompteQST_AId = [Id] FROM [dbo].[T121PlanComptable]
        WHERE [Compte] = '1460' AND [Actif] = 1
          AND ([CompanyGUID] = @CompanyGUID OR [CompanyGUID] IS NULL)
        ORDER BY CASE WHEN [CompanyGUID] = @CompanyGUID THEN 0 ELSE 1 END
        OFFSET 0 ROWS FETCH NEXT 1 ROWS ONLY;

        SELECT @CompteBankId = [Id] FROM [dbo].[T121PlanComptable]
        WHERE [Compte] = '1010' AND [Actif] = 1
          AND ([CompanyGUID] = @CompanyGUID OR [CompanyGUID] IS NULL)
        ORDER BY CASE WHEN [CompanyGUID] = @CompanyGUID THEN 0 ELSE 1 END
        OFFSET 0 ROWS FETCH NEXT 1 ROWS ONLY;

        -- ── Écriture de remise ─────────────────────────────────
        --
        -- Solde les comptes de taxes et débite la banque
        --
        --  T445 : les comptes du plan (avant : 3100 « Apports du propriétaire »,
        --  1200 « Stock », 3105 et 1205 inexistants, 1020 compte épargne).
        --  2200 TPS à payer          D   TPS perçue de la période
        --  2210 TVQ à payer          D   TVQ perçue de la période
        --  1450 TPS à recevoir       C   perçue − nette (CTI, ajustement compris)
        --  1460 TVQ à recevoir       C   perçue − nette (RTI, ajustement compris)
        --  1010 Banque               C   TPS nette + TVQ nette remises
        --  Un montant négatif passe dans la colonne opposée.

        IF @CompteTPS_VId IS NULL OR @CompteQST_VId IS NULL OR @CompteTPS_AId IS NULL
           OR @CompteQST_AId IS NULL OR @CompteBankId IS NULL
            THROW 50004, 'Comptes de taxes (2200, 2210, 1450, 1460) ou de banque (1010) absents du plan comptable.', 1;
        IF @JournauxId IS NULL
            THROW 50005, 'Aucun journal OD actif pour cette compagnie.', 1;

        INSERT INTO [dbo].[T135Ecritures] (
            [EcrituresGUID],[CompanyGUID],[JournauxId],[PeriodeId],
            [DateEcriture],[NumeroPiece],[Libelle],
            [Statut],[SourceType],[Created],[CreatedBy]
        )
        VALUES (
            NEWID(),@CompanyGUID,@JournauxId,@PeriodeId,
            @DatePaiement,
            ISNULL(@Reference,'TAXE-'+CAST(@RapportId AS VARCHAR)),
            'Remise TPS/TVQ — Revenu Québec',
            'BROUILLON','MANUEL',GETDATE(),@UserId
        );
        SET @EcrituresId = SCOPE_IDENTITY();

        -- Montant signé : positif = débit, négatif = crédit.
        DECLARE @Lignes TABLE (Ordre INT, PlanId INT, Libelle NVARCHAR(200), Montant DECIMAL(15,2));
        INSERT INTO @Lignes VALUES
            (1, @CompteTPS_VId, N'TPS perçue — remise',  @TPS_Percue),
            (2, @CompteQST_VId, N'TVQ perçue — remise',  @TVQ_Percue),
            (3, @CompteTPS_AId, N'TPS payée (CTI)',      -(@TPS_Percue - @TPS_Nette)),
            (4, @CompteQST_AId, N'TVQ payée (RTI)',      -(@TVQ_Percue - @TVQ_Nette)),
            (5, @CompteBankId,  N'Remise Revenu Québec — ' + ISNULL(@Reference, ''), -(@TPS_Nette + @TVQ_Nette));

        INSERT INTO [dbo].[T136LignesEcriture]
            ([LignesEcritureGUID],[EcrituresId],[PlanComptableId],
             [Libelle],[MontantDebit],[MontantCredit],[Ordre],[Created],[CreatedBy])
        SELECT NEWID(), @EcrituresId, PlanId, Libelle,
               CASE WHEN Montant > 0 THEN Montant ELSE 0 END,
               CASE WHEN Montant < 0 THEN -Montant ELSE 0 END,
               Ordre, GETDATE(), @UserId
          FROM @Lignes
         WHERE Montant <> 0;

        -- Valide l'écriture
        UPDATE [dbo].[T135Ecritures]
        SET [Statut]='VALIDEE',[ValidatedAt]=GETDATE(),[ValidatedBy]=@UserId
        WHERE [Id] = @EcrituresId;

        -- Marque la déclaration comme payée
        UPDATE [dbo].[T070RapportTaxe]
        SET [PayerLe] = @DatePaiement
        WHERE [Id] = @RapportId;

        COMMIT TRANSACTION;

        SELECT
            @EcrituresId                AS EcrituresId,
            @TPS_Nette                  AS TPS_Remise,
            @TVQ_Nette                  AS TVQ_Remise,
            @TPS_Nette + @TVQ_Nette     AS TotalRemis;

    END TRY
    BEGIN CATCH
        ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END;
GO

-- ── Inscrire aux livres ce qui ne correspond à aucune facture ──────────────
CREATE OR ALTER PROCEDURE dbo.s0989InscrireReleveEcriture
    @CompanyGUID UNIQUEIDENTIFIER,
    @ReleveId    INT,
    @CompteId    INT,                     -- T121PlanComptable.Id (la contrepartie)
    @Montant     DECIMAL(15, 2) = NULL,   -- NULL = tout le reste à relier
    @Libelle     VARCHAR(250) = NULL,
    @UserId      INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    EXEC dbo.s0987VerifierVerrouReleve @CompanyGUID, @ReleveId;

    DECLARE @Ligne DECIMAL(15, 2), @Date DATE, @Desc VARCHAR(500), @Statut VARCHAR(120);
    SELECT @Ligne = Montant, @Date = DateMouvement, @Desc = Description, @Statut = Statut
    FROM dbo.T142ReleveBancaire WHERE Id = @ReleveId AND CompanyGUID = @CompanyGUID;
    IF @Ligne IS NULL THROW 51030, 'Ligne du relevé introuvable.', 1;

    DECLARE @Reste DECIMAL(15, 2) = ABS(@Ligne) - dbo.fReleveRelie(@ReleveId);
    IF @Reste <= 0.005 THROW 51070, 'Cette ligne est déjà entièrement reliée.', 1;
    IF @Montant IS NULL OR @Montant <= 0 SET @Montant = @Reste;
    IF @Montant > @Reste + 0.005
    BEGIN
        DECLARE @MsgM NVARCHAR(300) = N'Le montant dépasse le reste à relier (' + CONVERT(NVARCHAR(30), @Reste) + N' $).';
        THROW 51071, @MsgM, 1;
    END

    DECLARE @GLId INT = (SELECT TOP 1 c.Id FROM dbo.T121PlanComptable c
                         WHERE c.CompanyGUID = @CompanyGUID AND c.Actif = 1 AND c.compte LIKE '101%' ORDER BY c.compte);
    IF @GLId IS NULL THROW 51038, 'Aucun compte de banque (101x) dans le plan comptable.', 1;
    IF NOT EXISTS (SELECT 1 FROM dbo.T121PlanComptable WHERE Id = @CompteId AND CompanyGUID = @CompanyGUID AND Actif = 1)
        THROW 51072, 'Compte de contrepartie introuvable.', 1;
    IF @CompteId = @GLId THROW 51073, 'La contrepartie ne peut pas être le compte de banque lui-même.', 1;

    DECLARE @Journal INT = (SELECT TOP 1 Id FROM dbo.T130Journaux
                            WHERE Type = 'BANQUE' AND Actif = 1 AND (CompanyGUID = @CompanyGUID OR CompanyGUID IS NULL)
                            ORDER BY CASE WHEN CompanyGUID = @CompanyGUID THEN 0 ELSE 1 END);
    IF @Journal IS NULL THROW 50005, 'Journal BANQUE introuvable dans T130Journaux.', 1;

    EXEC dbo.s1085OuvrirExerciceSuivant @CompanyGUID, @Date;   -- T453
    DECLARE @Periode INT = (SELECT p.id FROM dbo.T112Periodes p JOIN dbo.T111Exercices ex ON ex.id = p.exercice_id
                            WHERE p.CompanyGUID = @CompanyGUID AND CAST(@Date AS DATE) BETWEEN ex.date_debut AND ex.date_fin AND ex.CompanyGUID = @CompanyGUID AND p.mois = MONTH(@Date)
                              AND p.statut = 'OUVERTE' AND ex.statut = 'OUVERT');
    IF @Periode IS NULL THROW 50006, 'Période comptable clôturée ou inexistante.', 1;

    IF @Libelle IS NULL OR LTRIM(RTRIM(@Libelle)) = '' SET @Libelle = LEFT(ISNULL(@Desc, 'Relevé bancaire'), 250);

    -- Une pièce unique par inscription : REL-<ligne>-<n>
    DECLARE @Piece VARCHAR(50) = 'REL-' + CAST(@ReleveId AS VARCHAR(20)) + '-' +
        CAST((SELECT COUNT(*) + 1 FROM dbo.T208ReleveLien WHERE ReleveId = @ReleveId AND EcrituresId IS NOT NULL) AS VARCHAR(10));
    WHILE EXISTS (SELECT 1 FROM dbo.T135Ecritures WHERE CompanyGUID = @CompanyGUID AND NumeroPiece = @Piece)
        SET @Piece = @Piece + 'b';

    -- Entrée d'argent (montant négatif au relevé) : banque au débit ; sortie : au crédit
    DECLARE @Lignes dbo.TVP_LigneEcriture;
    IF @Ligne < 0
        INSERT INTO @Lignes (Id, PlanComptableId, PartyId, Libelle, MontantDebit, MontantCredit, Ordre, Dirty, Deleted)
        VALUES (0, @GLId, NULL, LEFT(@Libelle, 250), @Montant, 0, 1, 1, 0),
               (0, @CompteId, NULL, LEFT(@Libelle, 250), 0, @Montant, 2, 1, 0);
    ELSE
        INSERT INTO @Lignes (Id, PlanComptableId, PartyId, Libelle, MontantDebit, MontantCredit, Ordre, Dirty, Deleted)
        VALUES (0, @CompteId, NULL, LEFT(@Libelle, 250), @Montant, 0, 1, 1, 0),
               (0, @GLId, NULL, LEFT(@Libelle, 250), 0, @Montant, 2, 1, 0);

    EXEC dbo.sp_SaveEcriture
         @EcritureId = 0, @CompanyGUID = @CompanyGUID, @JournauxId = @Journal, @PeriodeId = @Periode,
         @DateEcriture = @Date, @NumeroPiece = @Piece, @Libelle = @Libelle,
         @ToValider = 1, @UserId = @UserId, @Lignes = @Lignes;

    DECLARE @EcrituresId INT = (SELECT TOP 1 Id FROM dbo.T135Ecritures
                                WHERE CompanyGUID = @CompanyGUID AND NumeroPiece = @Piece ORDER BY Id DESC);
    IF @EcrituresId IS NULL THROW 51074, 'L''écriture n''a pas été créée.', 1;

    INSERT INTO dbo.T208ReleveLien (CompanyGUID, ReleveId, EcrituresId, Montant, CreatedBy)
    VALUES (@CompanyGUID, @ReleveId, @EcrituresId, @Montant, @UserId);

    EXEC dbo.s0991MajStatutReleve @CompanyGUID, @ReleveId;

    SELECT @EcrituresId AS EcrituresId, @Piece AS NumeroPiece, @Montant AS Montant,
           ABS(@Ligne) - dbo.fReleveRelie(@ReleveId) AS Reste;
END
GO
