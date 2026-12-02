-- =============================================================================
-- T445 : bénéfices non répartis et remise de taxes
--   s0088GetBeneficesNonRepartis : le bénéfice de l'exercice se calculait sur les
--   classes 6 à 9 du plan modèle (Id figés) ; chaque compagnie a ses propres
--   classes, le bénéfice valait donc 0. Il se calcule maintenant par code de
--   classe (REV ; CDV, CHG-EXP, IMP-EXT) dans le plan de la compagnie.
--   sp_PayerDeclarationTaxe (bouton « Marquer comme remis » du rapport de taxes) :
--   débitait 3100 « Apports du propriétaire », créditait 1200 « Stock » et le
--   compte épargne 1020, cherchait 3105 et 1205 qui n'existent pas, et prenait
--   la période ouverte de n'importe quelle compagnie. Elle solde maintenant 2200,
--   2210, 1450 et 1460 contre la banque 1010, dans la période de la compagnie.
--   Aucune remise n'avait encore été faite (T070 : 94 brouillons, aucune écriture).
-- =============================================================================
SET QUOTED_IDENTIFIER ON;
GO
CREATE OR ALTER PROCEDURE [dbo].[s0088GetBeneficesNonRepartis]
    @CompanyGUID    UNIQUEIDENTIFIER,
    @DateDebut      DATETIME,
    @DateFin        DATETIME
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @BNR_Ouverture      DECIMAL(18,2) = 0
    DECLARE @BeneficeNet        DECIMAL(18,2) = 0
    DECLARE @Dividendes         DECIMAL(18,2) = 0
    DECLARE @Retraits           DECIMAL(18,2) = 0
    DECLARE @CorrectionExAnt    DECIMAL(18,2) = 0
    DECLARE @AjustementAutre    DECIMAL(18,2) = 0
    DECLARE @BNR_SoldeReel      DECIMAL(18,2) = 0

    -- ─────────────────────────────────────────
    -- 1. BNR au début de l'exercice
    --    Solde cumulatif du compte 3300 (CP-BNR) AVANT @DateDebut
    -- ─────────────────────────────────────────
    SELECT @BNR_Ouverture = ISNULL(SUM(
        mv.[MontantCredit] - mv.[MontantDebit]
    ), 0)
    FROM [dbo].[T121PlanComptable] c
    INNER JOIN [dbo].[T120PlanComptable_Classe] sc ON c.[ClasseId] = sc.[Id]
    INNER JOIN (
        SELECT gl.[PlanComptableId], gl.[MontantDebit], gl.[MontantCredit]
        FROM [dbo].[T136LignesEcriture] gl
        INNER JOIN [dbo].[T135Ecritures] e ON e.[Id] = gl.[EcrituresId]
        WHERE e.[CompanyGUID] = @CompanyGUID
          AND e.[DateEcriture] < @DateDebut
          AND e.[Statut] = 'VALIDEE'
    ) mv ON mv.[PlanComptableId] = c.[Id]
    WHERE sc.[Code] = 'CP-BNR'
      AND c.[Actif] = 1

    -- ─────────────────────────────────────────
    -- 2. Bénéfice net de l'exercice
    --    Revenus - Charges pour la période @DateDebut à @DateFin
    -- ─────────────────────────────────────────
    DECLARE @Revenus DECIMAL(18,2) = 0
    DECLARE @Charges DECIMAL(18,2) = 0

    -- Revenus (classe REV de la compagnie ; T445 : avant, l'Id 6 du plan modèle)
    SELECT @Revenus = ISNULL(SUM(
        mv.[MontantCredit] - mv.[MontantDebit]
    ), 0)
    FROM [dbo].[T121PlanComptable] c
    INNER JOIN (
        SELECT gl.[PlanComptableId], gl.[MontantDebit], gl.[MontantCredit]
        FROM [dbo].[T136LignesEcriture] gl
        INNER JOIN [dbo].[T135Ecritures] e ON e.[Id] = gl.[EcrituresId]
        WHERE e.[CompanyGUID] = @CompanyGUID
          AND e.[DateEcriture] >= @DateDebut
          AND e.[DateEcriture] <= @DateFin
          AND e.[Statut] = 'VALIDEE'
    ) mv ON mv.[PlanComptableId] = c.[Id]
    WHERE c.[CompanyGUID] = @CompanyGUID
      AND c.[ClasseParentId] IN (SELECT k.[Id] FROM [dbo].[T120PlanComptable_Classe] k
                                  WHERE k.[CompanyGUID] = @CompanyGUID AND k.[Code] = 'REV')
      AND c.[Actif] = 1

    -- Charges (classes CDV, CHG-EXP, IMP-EXT de la compagnie ; T445)
    SELECT @Charges = ISNULL(SUM(
        mv.[MontantDebit] - mv.[MontantCredit]
    ), 0)
    FROM [dbo].[T121PlanComptable] c
    INNER JOIN (
        SELECT gl.[PlanComptableId], gl.[MontantDebit], gl.[MontantCredit]
        FROM [dbo].[T136LignesEcriture] gl
        INNER JOIN [dbo].[T135Ecritures] e ON e.[Id] = gl.[EcrituresId]
        WHERE e.[CompanyGUID] = @CompanyGUID
          AND e.[DateEcriture] >= @DateDebut
          AND e.[DateEcriture] <= @DateFin
          AND e.[Statut] = 'VALIDEE'
    ) mv ON mv.[PlanComptableId] = c.[Id]
    WHERE c.[CompanyGUID] = @CompanyGUID
      AND c.[ClasseParentId] IN (SELECT k.[Id] FROM [dbo].[T120PlanComptable_Classe] k
                                  WHERE k.[CompanyGUID] = @CompanyGUID AND k.[Code] IN ('CDV', 'CHG-EXP', 'IMP-EXT'))
      AND c.[Actif] = 1

    SET @BeneficeNet = @Revenus - @Charges

    -- ─────────────────────────────────────────
    -- 3. Dividendes déclarés durant l'exercice
    --    Compte 3210 (Dividendes déclarés)
    --    Sens D = dividendes versés (débit augmente)
    -- ─────────────────────────────────────────
    SELECT @Dividendes = ISNULL(SUM(
        mv.[MontantDebit] - mv.[MontantCredit]
    ), 0)
    FROM [dbo].[T121PlanComptable] c
    INNER JOIN (
        SELECT gl.[PlanComptableId], gl.[MontantDebit], gl.[MontantCredit]
        FROM [dbo].[T136LignesEcriture] gl
        INNER JOIN [dbo].[T135Ecritures] e ON e.[Id] = gl.[EcrituresId]
        WHERE e.[CompanyGUID] = @CompanyGUID
          AND e.[DateEcriture] >= @DateDebut
          AND e.[DateEcriture] <= @DateFin
          AND e.[Statut] = 'VALIDEE'
    ) mv ON mv.[PlanComptableId] = c.[Id]
    WHERE c.[Compte] = '3210'
      AND c.[Actif] = 1

    -- ─────────────────────────────────────────
    -- 4. Retraits du propriétaire durant l'exercice
    --    Compte 3200 (Retraits du propriétaire)
    -- ─────────────────────────────────────────
    SELECT @Retraits = ISNULL(SUM(
        mv.[MontantDebit] - mv.[MontantCredit]
    ), 0)
    FROM [dbo].[T121PlanComptable] c
    INNER JOIN (
        SELECT gl.[PlanComptableId], gl.[MontantDebit], gl.[MontantCredit]
        FROM [dbo].[T136LignesEcriture] gl
        INNER JOIN [dbo].[T135Ecritures] e ON e.[Id] = gl.[EcrituresId]
        WHERE e.[CompanyGUID] = @CompanyGUID
          AND e.[DateEcriture] >= @DateDebut
          AND e.[DateEcriture] <= @DateFin
          AND e.[Statut] = 'VALIDEE'
    ) mv ON mv.[PlanComptableId] = c.[Id]
    WHERE c.[Compte] = '3200'
      AND c.[Actif] = 1

    -- ─────────────────────────────────────────
    -- 5. Corrections d'exercice antérieur
    --    Écritures directement dans le compte BNR (3300)
    --    durant la période, qui ne sont pas le virement
    --    de clôture automatique
    -- ─────────────────────────────────────────
    SELECT @CorrectionExAnt = ISNULL(SUM(
        mv.[MontantCredit] - mv.[MontantDebit]
    ), 0)
    FROM [dbo].[T121PlanComptable] c
    INNER JOIN (
        SELECT gl.[PlanComptableId], gl.[MontantDebit], gl.[MontantCredit]
        FROM [dbo].[T136LignesEcriture] gl
        INNER JOIN [dbo].[T135Ecritures] e ON e.[Id] = gl.[EcrituresId]
        WHERE e.[CompanyGUID] = @CompanyGUID
          AND e.[DateEcriture] >= @DateDebut
          AND e.[DateEcriture] <= @DateFin
          AND e.[Statut] = 'VALIDEE'
          AND ISNULL(e.[NumeroPiece], '') NOT LIKE 'CLOTURE-%'
          AND ISNULL(e.[NumeroPiece], '') NOT LIKE 'OUV-%'
    ) mv ON mv.[PlanComptableId] = c.[Id]
    WHERE c.[Compte] = '3300'
      AND c.[Actif] = 1

    SET @AjustementAutre = 0

    -- ─────────────────────────────────────────
    -- 6. Solde réel du compte BNR à la fin (vérification)
    --    Cumulatif jusqu'à @DateFin
    -- ─────────────────────────────────────────
    SELECT @BNR_SoldeReel = ISNULL(SUM(
        mv.[MontantCredit] - mv.[MontantDebit]
    ), 0)
    FROM [dbo].[T121PlanComptable] c
    INNER JOIN [dbo].[T120PlanComptable_Classe] sc ON c.[ClasseId] = sc.[Id]
    INNER JOIN (
        SELECT gl.[PlanComptableId], gl.[MontantDebit], gl.[MontantCredit]
        FROM [dbo].[T136LignesEcriture] gl
        INNER JOIN [dbo].[T135Ecritures] e ON e.[Id] = gl.[EcrituresId]
        WHERE e.[CompanyGUID] = @CompanyGUID
          AND e.[DateEcriture] <= @DateFin
          AND e.[Statut] = 'VALIDEE'
    ) mv ON mv.[PlanComptableId] = c.[Id]
    WHERE sc.[Code] = 'CP-BNR'
      AND c.[Actif] = 1

    -- ─────────────────────────────────────────
    -- Retourne une seule ligne avec tous les montants
    -- ─────────────────────────────────────────
    SELECT
        @BNR_Ouverture          AS BNR_Ouverture,
        @BeneficeNet            AS BeneficeNet,
        @Dividendes             AS Dividendes,
        @Retraits               AS Retraits,
        @CorrectionExAnt        AS CorrectionExerciceAnterieur,
        @AjustementAutre        AS AjustementAutre,
        @BNR_SoldeReel          AS BNR_SoldeReel

END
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
        SELECT @PeriodeId = p.[id]
        FROM [dbo].[T112Periodes]  p
        JOIN [dbo].[T111Exercices] ex ON ex.[id] = p.[exercice_id]
        WHERE p.[mois]    = MONTH(@DatePaiement)
          AND ex.[annee]  = YEAR(@DatePaiement)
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
