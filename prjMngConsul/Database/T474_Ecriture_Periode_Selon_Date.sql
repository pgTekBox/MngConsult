-- T474 — Journaux : plus de champ « Période » à la saisie (comme QuickBooks Online)
--   sp_SaveEcriture déduit la période de la date de l'écriture (mois de la date, exercice
--   ouvert qui la contient, période ouverte) ; @PeriodeId devient facultatif et ignoré
--   quand @CompanyGUID est fourni. Une date sans période ouverte est refusée.
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO


CREATE OR ALTER PROCEDURE [dbo].[sp_SaveEcriture]
    @EcritureId    INT,
    @CompanyGUID   UNIQUEIDENTIFIER  = NULL,
    @JournauxId    INT,
    @PeriodeId     INT               = NULL,   -- T474 : ignoré quand la compagnie est connue (déduit de la date)
    @PartyId       INT               = NULL,
    @DateEcriture  DATE,
    @NumeroPiece   VARCHAR(50)       = NULL,
    @Libelle       VARCHAR(250),
    @ToValider     BIT               = 0,
    @UserId        INT               = NULL,
    @Lignes        [dbo].[TVP_LigneEcriture] READONLY
AS
BEGIN
    SET NOCOUNT ON;

    -- ========================================================================
    -- 1. VALIDATIONS PRÉLIMINAIRES
    -- ========================================================================

    -- Libellé obligatoire (NOT NULL en BD)
    IF @Libelle IS NULL OR LTRIM(RTRIM(@Libelle)) = ''
    BEGIN
        RAISERROR('Le libellé de l''écriture est obligatoire.', 16, 1);
        RETURN;
    END

    -- Journal et Période doivent exister
    IF NOT EXISTS (SELECT 1 FROM [dbo].[T130Journaux] WHERE [Id] = @JournauxId)
    BEGIN
        RAISERROR('Journal invalide.', 16, 1);
        RETURN;
    END

    -- T474 : sans compagnie (ancien appel), la période fournie doit au moins exister.
    IF @CompanyGUID IS NULL AND NOT EXISTS (SELECT 1 FROM [dbo].[T112Periodes] WHERE [id] = @PeriodeId)
    BEGIN
        RAISERROR('Période invalide.', 16, 1);
        RETURN;
    END

    -- Au moins 2 lignes actives
    DECLARE @NbLignesActives INT;
    SELECT @NbLignesActives = COUNT(*)
    FROM @Lignes
    WHERE ISNULL(Deleted, 0) = 0;

    IF @NbLignesActives < 2
    BEGIN
        RAISERROR('Une écriture doit comporter au moins 2 lignes.', 16, 1);
        RETURN;
    END

    -- Aucune ligne avec compte manquant
    IF EXISTS (
        SELECT 1 FROM @Lignes
        WHERE ISNULL(Deleted, 0) = 0
          AND (PlanComptableId IS NULL OR PlanComptableId <= 0)
    )
    BEGIN
        RAISERROR('Toutes les lignes doivent avoir un compte sélectionné.', 16, 1);
        RETURN;
    END

    -- Aucune ligne avec D et C en même temps (chk_T136_UnSeulCote)
    IF EXISTS (
        SELECT 1 FROM @Lignes
        WHERE ISNULL(Deleted, 0) = 0
          AND (
                (ISNULL(MontantDebit, 0)  > 0 AND ISNULL(MontantCredit, 0) > 0)
             OR (ISNULL(MontantDebit, 0) <= 0 AND ISNULL(MontantCredit, 0) <= 0)
          )
    )
    BEGIN
        RAISERROR('Chaque ligne doit avoir UN SEUL côté renseigné (Débit OU Crédit, jamais les deux ni aucun).', 16, 1);
        RETURN;
    END

    -- Équilibre D = C
    DECLARE @TotDebit  DECIMAL(15, 2) = 0;
    DECLARE @TotCredit DECIMAL(15, 2) = 0;

    SELECT
        @TotDebit  = SUM(ISNULL(MontantDebit,  0)),
        @TotCredit = SUM(ISNULL(MontantCredit, 0))
    FROM @Lignes
    WHERE ISNULL(Deleted, 0) = 0;

    IF ABS(ISNULL(@TotDebit, 0) - ISNULL(@TotCredit, 0)) > 0.005
    BEGIN
        DECLARE @msg VARCHAR(250) =
            'Écriture non équilibrée. Débit = ' + CAST(@TotDebit AS VARCHAR(50))
            + ' / Crédit = ' + CAST(@TotCredit AS VARCHAR(50));
        RAISERROR(@msg, 16, 1);
        RETURN;
    END

    IF @TotDebit <= 0
    BEGIN
        RAISERROR('Le total de l''écriture doit être supérieur à 0.', 16, 1);
        RETURN;
    END

    -- Pour les écritures existantes : refus si déjà VALIDEE ou EXTOURNEE
    IF @EcritureId > 0
    BEGIN
        IF EXISTS (
            SELECT 1 FROM [dbo].[T135Ecritures]
            WHERE [Id] = @EcritureId
              AND [Statut] IN ('VALIDEE', 'EXTOURNEE')
        )
        BEGIN
            RAISERROR('Cette écriture ne peut plus être modifiée (validée ou extournée). Faites une extourne.', 16, 1);
            RETURN;
        END
    END

    -- ========================================================================
    -- 1b. T474 — LA PÉRIODE EST DÉDUITE DE LA DATE, comme pour les pièces
    --     automatiques (sp_ComptabiliserDocument) : le mois de la date, dans
    --     l'exercice ouvert qui la contient ; l'exercice suivant s'ouvre au besoin.
    -- ========================================================================
    IF @CompanyGUID IS NOT NULL
    BEGIN
        IF @DateEcriture IS NULL
        BEGIN
            RAISERROR('La date de l''écriture est obligatoire.', 16, 1);
            RETURN;
        END
        EXEC dbo.s1085OuvrirExerciceSuivant @CompanyGUID, @DateEcriture;
        SET @PeriodeId = NULL;
        SELECT @PeriodeId = p.[id]
          FROM [dbo].[T112Periodes]  p
          JOIN [dbo].[T111Exercices] ex ON ex.[id] = p.[exercice_id]
         WHERE p.[mois] = MONTH(@DateEcriture)
           AND @DateEcriture BETWEEN ex.[date_debut] AND ex.[date_fin]
           AND ex.[CompanyGUID] = @CompanyGUID
           AND p.[statut]  = 'OUVERTE'
           AND ex.[statut] = 'OUVERT';
        IF @PeriodeId IS NULL
        BEGIN
            DECLARE @DateTxt VARCHAR(10) = CONVERT(VARCHAR(10), @DateEcriture, 23);
            RAISERROR('Aucune période comptable ouverte pour le %s : l''exercice de cette date est fermé ou n''existe pas encore.', 16, 1, @DateTxt);
            RETURN;
        END
    END

    -- ========================================================================
    -- 2. CALCUL DU STATUT FINAL ET DES CHAMPS DE VALIDATION
    -- ========================================================================
    DECLARE @Statut       VARCHAR(15) = CASE WHEN @ToValider = 1 THEN 'VALIDEE' ELSE 'BROUILLON' END;
    DECLARE @ValidatedAt  DATETIME    = CASE WHEN @ToValider = 1 THEN GETDATE() ELSE NULL END;
    DECLARE @ValidatedBy  INT         = CASE WHEN @ToValider = 1 THEN @UserId  ELSE NULL END;

    -- ========================================================================
    -- 3. GÉNÉRATION AUTOMATIQUE DU NUMERO DE PIÈCE
    --    Format : <CodeJournal>-<AAAAMM>-<seq sur 4 chiffres>
    --    Exemple : GEN-202604-0042
    -- ========================================================================
    IF @NumeroPiece IS NULL OR LTRIM(RTRIM(@NumeroPiece)) = ''
    BEGIN
        DECLARE @JCode      VARCHAR(20);
        DECLARE @YearMonth  VARCHAR(6);
        DECLARE @Prefix     VARCHAR(40);
        DECLARE @NextSeq    INT;

        SELECT @JCode = [Code] FROM [dbo].[T130Journaux] WHERE [Id] = @JournauxId;
        SET @YearMonth = CONVERT(VARCHAR(6), @DateEcriture, 112);  -- AAAAMM
        SET @Prefix    = @JCode + '-' + @YearMonth + '-';

        -- Trouver le dernier numéro pour ce préfixe
        ;WITH Existants AS (
            SELECT
                TRY_CAST(SUBSTRING([NumeroPiece], LEN(@Prefix) + 1, 10) AS INT) AS Seq
            FROM [dbo].[T135Ecritures]
            WHERE [JournauxId]  = @JournauxId
              AND [NumeroPiece] LIKE @Prefix + '%'
              AND (@CompanyGUID IS NULL OR [CompanyGUID] = @CompanyGUID)
        )
        SELECT @NextSeq = ISNULL(MAX(Seq), 0) + 1
        FROM Existants
        WHERE Seq IS NOT NULL;

        SET @NumeroPiece = @Prefix + RIGHT('0000' + CAST(@NextSeq AS VARCHAR(10)), 4);
    END

    -- ========================================================================
    -- 4. EXÉCUTION DANS UNE TRANSACTION
    -- ========================================================================
    BEGIN TRY
        BEGIN TRANSACTION;

        ----------------------------------------------------------------------
        -- 4.1 EN-TÊTE : INSERT ou UPDATE
        ----------------------------------------------------------------------
        IF @EcritureId = 0
        BEGIN
            INSERT INTO [dbo].[T135Ecritures]
                ([CompanyGUID], [JournauxId], [PeriodeId], [PartyId],
                 [DateEcriture], [NumeroPiece], [Libelle], [Statut],
                 [SourceType], [Created], [CreatedBy],
                 [ValidatedAt], [ValidatedBy])
            VALUES
                (@CompanyGUID, @JournauxId, @PeriodeId, @PartyId,
                 @DateEcriture, @NumeroPiece, @Libelle, @Statut,
                 'MANUEL', GETDATE(), @UserId,
                 @ValidatedAt, @ValidatedBy);

            SET @EcritureId = SCOPE_IDENTITY();
        END
        ELSE
        BEGIN
            UPDATE [dbo].[T135Ecritures]
               SET [JournauxId]   = @JournauxId,
                   [PeriodeId]    = @PeriodeId,
                   [PartyId]      = @PartyId,
                   [DateEcriture] = @DateEcriture,
                   [NumeroPiece]  = @NumeroPiece,
                   [Libelle]      = @Libelle,
                   [Statut]       = @Statut,
                   [ValidatedAt]  = @ValidatedAt,
                   [ValidatedBy]  = @ValidatedBy
             WHERE [Id] = @EcritureId;
        END

        ----------------------------------------------------------------------
        -- 4.2 LIGNES SUPPRIMÉES (Deleted = 1 ET Id existe en BD)
        ----------------------------------------------------------------------
        DELETE FROM [dbo].[T136LignesEcriture]
        WHERE [EcrituresId] = @EcritureId
          AND [Id] IN (
              SELECT Id FROM @Lignes
              WHERE ISNULL(Deleted, 0) = 1
                AND ISNULL(Id, 0) > 0
          );

        ----------------------------------------------------------------------
        -- 4.3 LIGNES NOUVELLES (Id <= 0 ET non supprimées)
        --     L'Id négatif est une convention applicative pour distinguer
        --     les lignes ajoutées en mémoire des lignes existant en BD.
        ----------------------------------------------------------------------
        INSERT INTO [dbo].[T136LignesEcriture]
            ([EcrituresId], [PlanComptableId], [PartyId], [Libelle],
             [MontantDebit], [MontantCredit], [Ordre],
             [Created], [CreatedBy])
        SELECT
            @EcritureId,
            l.PlanComptableId,
            l.PartyId,
            l.Libelle,
            ISNULL(l.MontantDebit,  0),
            ISNULL(l.MontantCredit, 0),
            ISNULL(l.Ordre, 1),
            GETDATE(),
            @UserId
        FROM @Lignes l
        WHERE ISNULL(l.Deleted, 0) = 0
          AND ISNULL(l.Id, 0)      <= 0;

        ----------------------------------------------------------------------
        -- 4.4 LIGNES MODIFIÉES (Id > 0, Dirty = 1, non supprimées)
        ----------------------------------------------------------------------
        UPDATE dst
           SET [PlanComptableId] = src.PlanComptableId,
               [PartyId]         = src.PartyId,
               [Libelle]         = src.Libelle,
               [MontantDebit]    = ISNULL(src.MontantDebit,  0),
               [MontantCredit]   = ISNULL(src.MontantCredit, 0),
               [Ordre]           = ISNULL(src.Ordre, 1)
        FROM [dbo].[T136LignesEcriture] dst
        INNER JOIN @Lignes src
            ON src.Id = dst.[Id]
        WHERE dst.[EcrituresId]      = @EcritureId
          AND ISNULL(src.Deleted, 0) = 0
          AND ISNULL(src.Dirty,   0) = 1
          AND ISNULL(src.Id,      0) > 0;

        ----------------------------------------------------------------------
        -- 4.5 RE-VALIDATION POST-INSERT/UPDATE
        --     Vérifie que les lignes effectivement persistées en BD balancent
        --     bien (sécurité supplémentaire au cas où le TVP aurait été modifié)
        ----------------------------------------------------------------------
        DECLARE @TotDebitBD  DECIMAL(15, 2) = 0;
        DECLARE @TotCreditBD DECIMAL(15, 2) = 0;

        SELECT
            @TotDebitBD  = SUM(ISNULL([MontantDebit],  0)),
            @TotCreditBD = SUM(ISNULL([MontantCredit], 0))
        FROM [dbo].[T136LignesEcriture]
        WHERE [EcrituresId] = @EcritureId;

        IF ABS(ISNULL(@TotDebitBD, 0) - ISNULL(@TotCreditBD, 0)) > 0.005
        BEGIN
            DECLARE @msgBD VARCHAR(250) =
                'Écriture déséquilibrée après sauvegarde. Débit BD = '
                + CAST(@TotDebitBD AS VARCHAR(50))
                + ' / Crédit BD = ' + CAST(@TotCreditBD AS VARCHAR(50));
            RAISERROR(@msgBD, 16, 1);
            IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
            RETURN;
        END

        COMMIT TRANSACTION;

        -- Result set : Id de l'écriture (utile pour récupérer celui d'une création)
        SELECT @EcritureId AS EcritureId, @NumeroPiece AS NumeroPiece;

    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH

END;

GO
