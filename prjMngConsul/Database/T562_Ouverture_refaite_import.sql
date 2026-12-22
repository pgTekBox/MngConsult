-- -----------------------------------------------------------------------------
-- T562 : un nouvel import refait l'ouverture OUV-REPRISE quand elle ne concorde
-- plus avec la balance d'ouverture de la source (date ou solde d'un compte).
-- Nouveaux statuts de s1025 : A_REFAIRE (vérification), REFAITE (création),
-- DIFFERE (ne concorde plus, mais un règlement, une extourne, un relevé, un
-- document, un lettrage ou une période fermée empêche de la refaire).
-- Le message EXISTE ne renvoie plus à « Recommencer l'assistant » (retiré).
-- -----------------------------------------------------------------------------
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- -----------------------------------------------------------------------------
-- s1025 : l'écriture d'ouverture (T401), tirée de la balance d'ouverture
-- -----------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE [dbo].[s1025SoldesOuverture]
    @CompanyGUID UNIQUEIDENTIFIER,
    @DateBascule DATE = NULL,
    @UserId      INT  = NULL,
    @Creer       BIT  = 0
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @Piece VARCHAR(50) = 'OUV-REPRISE';
    DECLARE @Resultat TABLE (
        Statut VARCHAR(10), Message NVARCHAR(600), EcritureId INT, NumeroPiece VARCHAR(50),
        EcritureStatut VARCHAR(15), NbLignes INT, NbBloquees INT, TotalDebit DECIMAL(18,2), TotalCredit DECIMAL(18,2));
    DECLARE @Bloque TABLE (Compte VARCHAR(20), Nom NVARCHAR(400), Montant DECIMAL(18,2), Motif NVARCHAR(300));

    -- ── Déjà passée ? ────────────────────────────────────────────────────────
    DECLARE @ExId INT, @ExStatut VARCHAR(15);
    SELECT TOP 1 @ExId = e.[Id], @ExStatut = e.[Statut]
      FROM dbo.T135Ecritures e
     WHERE e.[CompanyGUID] = @CompanyGUID AND e.[NumeroPiece] = @Piece AND e.[Statut] <> 'EXTOURNEE'
     ORDER BY e.[Id] DESC;

    -- ── Le plan en préparation et la balance ────────────────────────────────
    DECLARE @Systeme VARCHAR(20);
    SELECT TOP 1 @Systeme = p.[SystemeSource]
      FROM staging.ImportPlanComptable p
     WHERE p.[CompanyGUID] = @CompanyGUID
     ORDER BY p.[Id] DESC;

    DECLARE @plan TABLE (CleSource NVARCHAR(400), Compte VARCHAR(20), NomCle NVARCHAR(400));
    INSERT INTO @plan
    SELECT p.[CleSource], p.[Compte], UPPER(LTRIM(RTRIM(ISNULL(p.[Nom], ''))))
      FROM staging.ImportPlanComptable p
     WHERE p.[CompanyGUID] = @CompanyGUID AND p.[Statut] IN ('OK', 'EXISTE');

    -- La balance d'ouverture lue à la veille de la date de début (T439) ; à
    -- défaut, la balance de vérification déposée par l'écran ou un fichier.
    DECLARE @SourceBal VARCHAR(10) =
        CASE WHEN EXISTS (SELECT 1 FROM staging.BalanceOuverture WHERE [CompanyGUID] = @CompanyGUID)
             THEN 'OUVERTURE' ELSE 'BALANCE' END;

    DECLARE @bal TABLE (Id INT, Compte VARCHAR(20), Nom NVARCHAR(400), NomCle NVARCHAR(400), Net DECIMAL(18,2),
                        CleSource NVARCHAR(400), PlanComptableId INT, Action VARCHAR(10));
    IF @SourceBal = 'OUVERTURE'
        INSERT INTO @bal (Id, Compte, Nom, NomCle, Net)
        SELECT b.[Id], b.[Compte], b.[Description], UPPER(LTRIM(RTRIM(ISNULL(b.[Description], '')))),
               ISNULL(b.[Debit], 0) - ISNULL(b.[Credit], 0)
          FROM staging.BalanceOuverture b
         WHERE b.[CompanyGUID] = @CompanyGUID;
    ELSE
        INSERT INTO @bal (Id, Compte, Nom, NomCle, Net)
        SELECT b.[Id], b.[Compte], b.[Description], UPPER(LTRIM(RTRIM(ISNULL(b.[Description], '')))),
               ISNULL(b.[Debit], 0) - ISNULL(b.[Credit], 0)
          FROM staging.BalanceVerification b
         WHERE b.[CompanyGUID] = @CompanyGUID;

    IF NOT EXISTS (SELECT 1 FROM @bal)
    BEGIN
        INSERT INTO @Resultat VALUES ('VIDE', N'Aucune balance de vérification en préparation.', @ExId, CASE WHEN @ExId IS NULL THEN NULL ELSE @Piece END, @ExStatut, 0, 0, 0, 0);
        GOTO Fin;
    END

    -- Même rapprochement que s0771 : numéro d'abord, sinon nom.
    UPDATE b SET b.CleSource = m.CleSource
      FROM @bal b
     OUTER APPLY (SELECT TOP 1 pl.CleSource FROM @plan pl
                   WHERE (b.Compte IS NOT NULL AND pl.Compte IS NOT NULL AND pl.Compte = b.Compte)
                      OR (b.NomCle <> '' AND pl.NomCle = b.NomCle)
                   ORDER BY CASE WHEN b.Compte IS NOT NULL AND pl.Compte = b.Compte THEN 0 ELSE 1 END) m;

    UPDATE b SET b.PlanComptableId = c.[PlanComptableId], b.Action = c.[Action]
      FROM @bal b
      JOIN staging.CorrespondanceCompte c
        ON c.[CompanyGUID] = @CompanyGUID AND c.[SystemeSource] = @Systeme AND c.[CleSource] = b.CleSource;

    -- ── Ce qui empêche l'écriture (seulement les lignes qui portent un solde) ─
    INSERT INTO @Bloque (Compte, Nom, Montant, Motif)
    SELECT b.Compte, b.Nom, b.Net,
           CASE WHEN b.CleSource IS NULL       THEN N'Absent du plan comptable importé.'
                WHEN b.Action IS NULL          THEN N'Compte à décider : associez-le à un compte de 60secondes.'
                WHEN b.Action = 'IGNORER'      THEN N'Marqué « Ignorer », mais porte un solde.'
                WHEN b.Action = 'CREER'        THEN N'Marqué « Créer », mais pas encore créé au plan.'
                ELSE N'Compte de 60secondes introuvable.' END
      FROM @bal b
     WHERE b.Net <> 0
       AND (b.PlanComptableId IS NULL
            OR NOT EXISTS (SELECT 1 FROM dbo.T121PlanComptable pc
                            WHERE pc.[Id] = b.PlanComptableId AND pc.[CompanyGUID] = @CompanyGUID));

    -- ── Report du résultat : la date de début ouvre un exercice ─────────────
    -- La balance arrêtée à la fin de l'exercice précédent porte encore ses
    -- revenus et ses dépenses : l'exercice qui commence ne les hérite pas, ils
    -- vont aux bénéfices non répartis. En cours d'exercice, ils restent.
    DECLARE @Cloture BIT = 0, @BnrId INT = NULL, @BnrCompte VARCHAR(20) = NULL;
    IF @DateBascule IS NOT NULL AND EXISTS (
        SELECT 1 FROM dbo.T111Exercices ex
         WHERE ex.[CompanyGUID] = @CompanyGUID AND CAST(ex.[date_debut] AS DATE) = @DateBascule)
        SET @Cloture = 1;
    IF @Cloture = 1
    BEGIN
        SET @BnrCompte = ISNULL(NULLIF(LTRIM(RTRIM(ISNULL(dbo.fParamS(@CompanyGUID, 'BNR'), ''))), ''), '3300');
        SELECT TOP 1 @BnrId = pc.[Id] FROM dbo.T121PlanComptable pc
         WHERE pc.[CompanyGUID] = @CompanyGUID AND pc.[Compte] = @BnrCompte AND pc.[Actif] = 1
         ORDER BY pc.[Id];
    END

    DECLARE @Reporte DECIMAL(18,2) = 0;
    IF @Cloture = 1
        SELECT @Reporte = ISNULL(SUM(b.Net), 0)
          FROM @bal b
          JOIN dbo.T121PlanComptable pc ON pc.[Id] = b.PlanComptableId AND pc.[CompanyGUID] = @CompanyGUID
         WHERE pc.[TypeBilan] IN ('R', 'C');

    -- ── Les lignes de l'écriture : un solde net par compte de 60secondes ────
    DECLARE @Lignes dbo.TVP_LigneEcriture;
    ;WITH x AS (
        SELECT CASE WHEN @Cloture = 1 AND pc.[TypeBilan] IN ('R', 'C') THEN @BnrId ELSE b.PlanComptableId END AS Pid,
               b.Net
          FROM @bal b
          JOIN dbo.T121PlanComptable pc ON pc.[Id] = b.PlanComptableId AND pc.[CompanyGUID] = @CompanyGUID
    ), y AS (
        SELECT Pid, SUM(Net) AS Net FROM x WHERE Pid IS NOT NULL GROUP BY Pid
    )
    INSERT INTO @Lignes (Id, PlanComptableId, PartyId, Libelle, MontantDebit, MontantCredit, Ordre, Dirty, Deleted)
    SELECT 0, y.Pid, NULL,
           CASE WHEN @Cloture = 1 AND y.Pid = @BnrId THEN 'Solde d''ouverture - reprise (avec le résultat de l''exercice précédent)'
                ELSE 'Solde d''ouverture - reprise' END,
           CASE WHEN y.Net > 0 THEN y.Net ELSE 0 END,
           CASE WHEN y.Net < 0 THEN -y.Net ELSE 0 END,
           ROW_NUMBER() OVER (ORDER BY pc.[Compte]), 1, 0
      FROM y
      JOIN dbo.T121PlanComptable pc ON pc.[Id] = y.Pid AND pc.[CompanyGUID] = @CompanyGUID
     WHERE y.Net <> 0;

    DECLARE @NbLignes INT = (SELECT COUNT(*) FROM @Lignes);
    DECLARE @NbBloquees INT = (SELECT COUNT(*) FROM @Bloque);
    DECLARE @TD DECIMAL(18,2) = (SELECT ISNULL(SUM(MontantDebit), 0) FROM @Lignes);
    DECLARE @TC DECIMAL(18,2) = (SELECT ISNULL(SUM(MontantCredit), 0) FROM @Lignes);
    DECLARE @PhraseReport NVARCHAR(200) =
        CASE WHEN @Cloture = 1 AND @Reporte <> 0
             THEN N' Le résultat de l''exercice précédent (' + FORMAT(-@Reporte, 'N2', 'fr-CA') + N' $) passe aux bénéfices non répartis.'
             ELSE N'' END;

    -- T562 : l'ouverture déjà passée concorde-t-elle encore avec la balance
    -- d'ouverture de la source (même date, même solde net par compte) ? Sinon,
    -- elle est refaite (A_REFAIRE, puis REFAITE à la création), sauf si quelque
    -- chose s'y rattache (DIFFERE : à corriger par une écriture d'ajustement).
    DECLARE @AncienId INT = NULL, @Raison NVARCHAR(300) = NULL;
    IF @ExId IS NOT NULL
    BEGIN
        DECLARE @ExDate DATE = (SELECT CAST([DateEcriture] AS DATE) FROM dbo.T135Ecritures WHERE [Id] = @ExId);
        IF NOT ((@DateBascule IS NOT NULL AND @ExDate <> @DateBascule)
                OR EXISTS (SELECT z.Pid FROM (
                               SELECT l.[PlanComptableId] AS Pid, ISNULL(l.[MontantDebit], 0) - ISNULL(l.[MontantCredit], 0) AS Net
                                 FROM dbo.T136LignesEcriture l WHERE l.[EcrituresId] = @ExId
                               UNION ALL
                               SELECT n.[PlanComptableId], -(ISNULL(n.[MontantDebit], 0) - ISNULL(n.[MontantCredit], 0)) FROM @Lignes n) z
                            GROUP BY z.Pid HAVING ABS(SUM(z.Net)) >= 0.005))
        BEGIN
            INSERT INTO @Resultat VALUES ('EXISTE',
                N'L''écriture d''ouverture ' + @Piece + N' existe déjà (' + LOWER(@ExStatut) + N') et concorde avec la balance d''ouverture.',
                @ExId, @Piece, @ExStatut, @NbLignes, @NbBloquees, @TD, @TC);
            GOTO Fin;
        END

        SET @Raison = CASE
            WHEN EXISTS (SELECT 1 FROM dbo.T140Reglement r WHERE r.[EcrituresId] = @ExId) THEN N'un règlement y est lié'
            WHEN EXISTS (SELECT 1 FROM dbo.T135Ecritures x WHERE x.[EcritureOrigId] = @ExId) THEN N'une autre écriture y est liée (extourne)'
            WHEN EXISTS (SELECT 1 FROM dbo.T208ReleveLien r WHERE r.[EcrituresId] = @ExId) THEN N'elle est rapprochée à un relevé bancaire'
            WHEN EXISTS (SELECT 1 FROM dbo.T137DocumentEcriture d WHERE d.[EcrituresId] = @ExId) THEN N'un document y est lié'
            WHEN EXISTS (SELECT 1 FROM dbo.T136LignesEcriture l WHERE l.[EcrituresId] = @ExId AND l.[LettreCode] IS NOT NULL) THEN N'une de ses lignes est lettrée'
            WHEN NOT EXISTS (SELECT 1 FROM dbo.T135Ecritures e
                               JOIN dbo.T112Periodes p ON p.[id] = e.[PeriodeId]
                               JOIN dbo.T111Exercices ex ON ex.[id] = p.[exercice_id]
                              WHERE e.[Id] = @ExId AND p.[statut] = 'OUVERTE' AND ex.[statut] = 'OUVERT') THEN N'sa période est fermée'
            ELSE NULL END;
        IF @Raison IS NOT NULL
        BEGIN
            INSERT INTO @Resultat VALUES ('DIFFERE',
                N'L''écriture d''ouverture ' + @Piece + N' ne concorde plus avec la balance d''ouverture de la source, mais elle ne peut pas être refaite d''elle-même : '
                + @Raison + N'. Corrigez l''écart par une écriture d''ajustement au journal OD.',
                @ExId, @Piece, @ExStatut, @NbLignes, @NbBloquees, @TD, @TC);
            GOTO Fin;
        END
        SET @AncienId = @ExId;
    END

    IF @NbBloquees > 0
    BEGIN
        INSERT INTO @Resultat VALUES ('BLOQUE',
            CAST(@NbBloquees AS NVARCHAR(10)) + N' ligne(s) de la balance n''ont pas encore de compte dans 60secondes.',
            NULL, NULL, NULL, @NbLignes, @NbBloquees, @TD, @TC);
        GOTO Fin;
    END

    IF @Cloture = 1 AND @BnrId IS NULL AND @Reporte <> 0
    BEGIN
        INSERT INTO @Resultat VALUES ('BLOQUE',
            N'Le compte des bénéfices non répartis (' + @BnrCompte + N') est absent du plan : il reçoit le résultat de l''exercice précédent.',
            NULL, NULL, NULL, @NbLignes, 0, @TD, @TC);
        GOTO Fin;
    END

    IF ABS(@TD - @TC) > 0.005 OR @TD = 0
    BEGIN
        INSERT INTO @Resultat VALUES ('BLOQUE',
            N'La balance ne s''équilibre pas : débit ' + FORMAT(@TD, 'N2', 'fr-CA') + N' $, crédit ' + FORMAT(@TC, 'N2', 'fr-CA') + N' $.',
            NULL, NULL, NULL, @NbLignes, 0, @TD, @TC);
        GOTO Fin;
    END

    IF @DateBascule IS NULL
    BEGIN
        INSERT INTO @Resultat VALUES ('BLOQUE', N'Indiquez la date de début de la comptabilité (étape 2) : l''écriture d''ouverture est datée de ce jour-là.',
            NULL, NULL, NULL, @NbLignes, 0, @TD, @TC);
        GOTO Fin;
    END

    -- ── Journal OD et période ouverte de la date de bascule ────────────────
    DECLARE @Journal INT = (SELECT TOP 1 [Id] FROM dbo.T130Journaux
                             WHERE [CompanyGUID] = @CompanyGUID AND [Type] = 'OD' AND [Actif] = 1 ORDER BY [Id]);
    DECLARE @Periode INT = (SELECT TOP 1 p.[id] FROM dbo.T112Periodes p
                              JOIN dbo.T111Exercices ex ON ex.[id] = p.[exercice_id]
                             WHERE p.[CompanyGUID] = @CompanyGUID
                               AND @DateBascule BETWEEN ex.[date_debut] AND ex.[date_fin]
                               AND p.[mois] = MONTH(@DateBascule)
                               AND p.[statut] = 'OUVERTE' AND ex.[statut] = 'OUVERT');

    IF @Journal IS NULL
    BEGIN
        INSERT INTO @Resultat VALUES ('BLOQUE', N'Aucun journal des opérations diverses (OD) actif.', NULL, NULL, NULL, @NbLignes, 0, @TD, @TC);
        GOTO Fin;
    END
    IF @Periode IS NULL
    BEGIN
        INSERT INTO @Resultat VALUES ('BLOQUE',
            N'Aucune période ouverte au ' + CONVERT(NVARCHAR(10), @DateBascule, 23) + N' : ouvrez l''exercice qui contient la date de début de la comptabilité.',
            NULL, NULL, NULL, @NbLignes, 0, @TD, @TC);
        GOTO Fin;
    END

    IF @Creer = 0 AND @AncienId IS NOT NULL
    BEGIN
        INSERT INTO @Resultat VALUES ('A_REFAIRE',
            N'L''écriture d''ouverture ' + @Piece + N' ne concorde plus avec la balance d''ouverture de la source : elle sera refaite (' +
            CAST(@NbLignes AS NVARCHAR(10)) + N' comptes, ' + FORMAT(@TD, 'N2', 'fr-CA') + N' $, au ' + CONVERT(NVARCHAR(10), @DateBascule, 23) + N').' + @PhraseReport,
            @AncienId, @Piece, @ExStatut, @NbLignes, 0, @TD, @TC);
        GOTO Fin;
    END
    IF @Creer = 0
    BEGIN
        INSERT INTO @Resultat VALUES ('PRET',
            CAST(@NbLignes AS NVARCHAR(10)) + N' comptes, ' + FORMAT(@TD, 'N2', 'fr-CA') + N' $ au débit et au crédit, au ' + CONVERT(NVARCHAR(10), @DateBascule, 23) + N'.' + @PhraseReport,
            NULL, NULL, NULL, @NbLignes, 0, @TD, @TC);
        GOTO Fin;
    END

    -- ── Création, validée au Journal général ───────────────────────────────
    BEGIN TRY
        BEGIN TRANSACTION;
        -- T562 : l'ancienne ouverture qui ne concorde plus est retirée, puis refaite.
        IF @AncienId IS NOT NULL
        BEGIN
            DELETE FROM dbo.T136LignesEcriture WHERE [EcrituresId] = @AncienId;
            DELETE FROM dbo.T135Ecritures WHERE [Id] = @AncienId AND [CompanyGUID] = @CompanyGUID;
        END
        EXEC dbo.sp_SaveEcriture
             @EcritureId = 0, @CompanyGUID = @CompanyGUID, @JournauxId = @Journal, @PeriodeId = @Periode,
             @DateEcriture = @DateBascule, @NumeroPiece = @Piece,
             @Libelle = 'Soldes d''ouverture - reprise de la balance de vérification',
             @ToValider = 1, @UserId = @UserId, @Lignes = @Lignes;
        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;

    SET @ExId = NULL;
    SELECT TOP 1 @ExId = [Id], @ExStatut = [Statut]
      FROM dbo.T135Ecritures
     WHERE [CompanyGUID] = @CompanyGUID AND [NumeroPiece] = @Piece
     ORDER BY [Id] DESC;

    IF @ExId IS NULL
        THROW 51060, N'L''écriture d''ouverture n''a pas été enregistrée.', 1;

    INSERT INTO @Resultat VALUES (CASE WHEN @AncienId IS NULL THEN 'CREE' ELSE 'REFAITE' END,
        N'Écriture d''ouverture ' + @Piece + CASE WHEN @AncienId IS NULL THEN N' créée' ELSE N' refaite (elle ne concordait plus avec la balance d''ouverture)' END + N' et validée au journal OD : ' + CAST(@NbLignes AS NVARCHAR(10)) +
        N' comptes, ' + FORMAT(@TD, 'N2', 'fr-CA') + N' $. Les soldes d''ouverture sont au grand livre.' + @PhraseReport,
        @ExId, @Piece, @ExStatut, @NbLignes, 0, @TD, @TC);

Fin:
    SELECT Compte, Nom, Montant, Motif FROM @Bloque ORDER BY ABS(Montant) DESC;
    SELECT Statut, Message, EcritureId, NumeroPiece, EcritureStatut, NbLignes, NbBloquees, TotalDebit, TotalCredit,
           @SourceBal AS SourceBalance, CASE WHEN @Cloture = 1 THEN -@Reporte ELSE 0 END AS ResultatReporte
      FROM @Resultat;
END
GO
