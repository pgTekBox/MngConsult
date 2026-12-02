-- =============================================================================
-- T439 — Reprise QuickBooks : la balance de l'ERP se remplit
--
-- Demande du 2026-12-02 (Gazon Charbonneau, balance à zéro après l'extraction) :
--   « ne place pas les documents en brouillon, il faut les comptabiliser.
--     Ajoute la lecture des soldes d'ouverture aussi dans l'assistant. »
--
-- 1. staging.BalanceOuverture + s1073ChargerBalanceOuverture : la balance de
--    QuickBooks à la VEILLE de la date de début (fin de l'exercice précédent),
--    lue en plus de la balance de contrôle (début de l'exercice → aujourd'hui).
-- 2. s1025SoldesOuverture : tire l'écriture d'ouverture de cette balance quand
--    elle existe (sinon, comme avant, de staging.BalanceVerification). Quand la
--    date de début est le premier jour d'un exercice, les comptes de résultat
--    (TypeBilan R/C) de l'exercice précédent sont reportés aux bénéfices non
--    répartis (paramètre BNR, 3300 à défaut). Rend aussi SourceBalance et
--    ResultatReporte.
-- 3. s1072ComptabiliserDocumentsImport : comptabilise (sp_ComptabiliserDocument,
--    écriture VALIDÉE) les documents créés par la reprise, puis StatusId = 2.
--    Un document qui échoue garde son brouillon et sa raison dans
--    staging.DocumentImport.Anomalie. Une ligne avec un montant mais sans compte
--    ni produit est refusée (sinon sp_ResoudreCompteDocumentLine la poserait sur
--    un compte par défaut sans rapport). @Compter = 1 : le nombre seulement.
-- 4. s0781 : un doublon dans la même extraction se juge sur l'identifiant de la
--    source (ExterneId), le numéro seulement à défaut — QuickBooks numérote les
--    dépenses avec leur libellé (« Business direct withd. … »), qui se répète.
-- 5. s1027RecommencerReprise : les écritures des documents de la reprise sont
--    validées d'office désormais ; elles se retirent comme l'ouverture (sauf
--    extournées ou liées à un règlement).
-- 6. s0790ViderStaging : vide aussi staging.BalanceOuverture.
-- 7. sp_ComptabiliserDocument : description de ligne tronquée à 250 caractères
--    (libellé de T136LignesEcriture) ; s1072 donne aux lignes de texte seul (0 $)
--    le compte d'une autre ligne du document.
-- =============================================================================
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID('staging.BalanceOuverture') IS NULL
BEGIN
    CREATE TABLE staging.BalanceOuverture (
        [Id]          INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_staging_BalanceOuverture PRIMARY KEY,
        [CompanyGUID] UNIQUEIDENTIFIER NOT NULL,
        [Compte]      VARCHAR(20)      NULL,
        [Description] NVARCHAR(400)    NULL,
        [Debit]       DECIMAL(18,2)    NOT NULL CONSTRAINT DF_staging_BalanceOuverture_Debit DEFAULT (0),
        [Credit]      DECIMAL(18,2)    NOT NULL CONSTRAINT DF_staging_BalanceOuverture_Credit DEFAULT (0),
        [Debut]       DATE             NULL,
        [DateArret]   DATE             NULL,
        [NomFichier]  NVARCHAR(260)    NULL,
        [Source]      VARCHAR(10)      NULL,
        [Created]     DATETIME         NOT NULL CONSTRAINT DF_staging_BalanceOuverture_Created DEFAULT (GETDATE())
    );
    CREATE INDEX IX_staging_BalanceOuverture_Company ON staging.BalanceOuverture ([CompanyGUID]);
END
GO

-- -----------------------------------------------------------------------------
-- s1073 : une balance d'ouverture à la fois par compagnie, la nouvelle remplace.
--   @Lignes : [{"Compte":"","Description":"Banque","Debit":12.5,"Credit":0}, …]
-- -----------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE dbo.s1073ChargerBalanceOuverture
    @CompanyGUID UNIQUEIDENTIFIER,
    @Lignes      NVARCHAR(MAX),
    @Debut       DATE = NULL,
    @DateArret   DATE = NULL,
    @NomFichier  NVARCHAR(260) = NULL,
    @Source      VARCHAR(10) = 'APIDECK'
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    IF @CompanyGUID IS NULL
        THROW 51090, N'Aucune compagnie : impossible de déposer la balance d''ouverture.', 1;

    BEGIN TRANSACTION;
    DELETE FROM staging.BalanceOuverture WHERE [CompanyGUID] = @CompanyGUID;

    INSERT INTO staging.BalanceOuverture ([CompanyGUID], [Compte], [Description], [Debit], [Credit], [Debut], [DateArret], [NomFichier], [Source])
    SELECT @CompanyGUID,
           NULLIF(LTRIM(RTRIM(LEFT(ISNULL(j.[Compte], ''), 20))), ''),
           LEFT(j.[Description], 400),
           ISNULL(TRY_CONVERT(DECIMAL(18,2), NULLIF(j.[Debit], '')), 0),
           ISNULL(TRY_CONVERT(DECIMAL(18,2), NULLIF(j.[Credit], '')), 0),
           @Debut, @DateArret, @NomFichier, @Source
      FROM OPENJSON(ISNULL(@Lignes, '[]'))
           WITH ([Compte]      NVARCHAR(100) '$.Compte',
                 [Description] NVARCHAR(400) '$.Description',
                 [Debit]       NVARCHAR(50)  '$.Debit',
                 [Credit]      NVARCHAR(50)  '$.Credit') j
     WHERE NULLIF(LTRIM(RTRIM(ISNULL(j.[Description], ''))), '') IS NOT NULL
        OR NULLIF(LTRIM(RTRIM(ISNULL(j.[Compte], ''))), '') IS NOT NULL;
    COMMIT TRANSACTION;

    SELECT COUNT(*) AS NbLignes, ISNULL(SUM([Debit]), 0) AS TotalDebit, ISNULL(SUM([Credit]), 0) AS TotalCredit
      FROM staging.BalanceOuverture WHERE [CompanyGUID] = @CompanyGUID;
END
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

    IF @ExId IS NOT NULL
    BEGIN
        INSERT INTO @Resultat VALUES ('EXISTE',
            N'L''écriture d''ouverture ' + @Piece + N' existe déjà (' + LOWER(@ExStatut) + N'). Pour la refaire, utilisez « Recommencer l''assistant ».',
            @ExId, @Piece, @ExStatut, @NbLignes, @NbBloquees, @TD, @TC);
        GOTO Fin;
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

    IF @Creer = 0
    BEGIN
        INSERT INTO @Resultat VALUES ('PRET',
            CAST(@NbLignes AS NVARCHAR(10)) + N' comptes, ' + FORMAT(@TD, 'N2', 'fr-CA') + N' $ au débit et au crédit, au ' + CONVERT(NVARCHAR(10), @DateBascule, 23) + N'.' + @PhraseReport,
            NULL, NULL, NULL, @NbLignes, 0, @TD, @TC);
        GOTO Fin;
    END

    -- ── Création, validée au Journal général ───────────────────────────────
    EXEC dbo.sp_SaveEcriture
         @EcritureId = 0, @CompanyGUID = @CompanyGUID, @JournauxId = @Journal, @PeriodeId = @Periode,
         @DateEcriture = @DateBascule, @NumeroPiece = @Piece,
         @Libelle = 'Soldes d''ouverture - reprise de la balance de vérification',
         @ToValider = 1, @UserId = @UserId, @Lignes = @Lignes;

    SELECT TOP 1 @ExId = [Id], @ExStatut = [Statut]
      FROM dbo.T135Ecritures
     WHERE [CompanyGUID] = @CompanyGUID AND [NumeroPiece] = @Piece
     ORDER BY [Id] DESC;

    IF @ExId IS NULL
        THROW 51060, N'L''écriture d''ouverture n''a pas été enregistrée.', 1;

    INSERT INTO @Resultat VALUES ('CREE',
        N'Écriture d''ouverture ' + @Piece + N' créée et validée au journal OD : ' + CAST(@NbLignes AS NVARCHAR(10)) +
        N' comptes, ' + FORMAT(@TD, 'N2', 'fr-CA') + N' $. Les soldes d''ouverture sont au grand livre.' + @PhraseReport,
        @ExId, @Piece, @ExStatut, @NbLignes, 0, @TD, @TC);

Fin:
    SELECT Compte, Nom, Montant, Motif FROM @Bloque ORDER BY ABS(Montant) DESC;
    SELECT Statut, Message, EcritureId, NumeroPiece, EcritureStatut, NbLignes, NbBloquees, TotalDebit, TotalCredit,
           @SourceBal AS SourceBalance, CASE WHEN @Cloture = 1 THEN -@Reporte ELSE 0 END AS ResultatReporte
      FROM @Resultat;
END
GO

-- -----------------------------------------------------------------------------
-- s1072 : comptabilise les documents créés par la reprise
--   Jeux rendus : un par document comptabilisé (sp_ComptabiliserDocument),
--   puis les refus (DocumentId, Numero, Motif), puis le bilan
--   (NbComptabilises, NbEchecs, NbRestants). @Compter = 1 : le bilan seul,
--   sans rien comptabiliser.
-- -----------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE dbo.s1072ComptabiliserDocumentsImport
    @CompanyGUID UNIQUEIDENTIFIER,
    @UserId      INT = NULL,
    @Compter     BIT = 0
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @docs TABLE (Id INT PRIMARY KEY, DateDoc DATE, Numero NVARCHAR(200));
    INSERT INTO @docs (Id, DateDoc, Numero)
    SELECT t.[Id], MAX(CAST(t.[DocumentDate] AS DATE)), MAX(t.[DocumentNumber])
      FROM staging.DocumentImport di
      JOIN dbo.T060Document t ON t.[Id] = di.[DocumentId] AND t.[CompanyGUID] = @CompanyGUID
     WHERE di.[CompanyGUID] = @CompanyGUID
       AND ISNULL(t.[ComptabilisationStatus], '') <> 'COMPTABILISE'
       AND t.[DocumentTypeId] IN (1, 2, 3, 4, 5, 6)
     GROUP BY t.[Id];

    IF @Compter = 1
    BEGIN
        SELECT 0 AS NbComptabilises, 0 AS NbEchecs, (SELECT COUNT(*) FROM @docs) AS NbRestants;
        RETURN;
    END

    -- Le compte décidé en préparation, quand la ligne créée n'en a pas reçu.
    UPDATE l
       SET l.[CompteComptable] = sl.[CompteCible]
      FROM dbo.T061DocumentLine l
      JOIN @docs d ON d.Id = l.[DocumentId]
      JOIN staging.DocumentImport di ON di.[DocumentId] = d.Id AND di.[CompanyGUID] = @CompanyGUID
      JOIN staging.DocumentImportLigne sl ON sl.[EnteteId] = di.[Id] AND sl.[LigneNo] = l.[Ordre]
     WHERE ISNULL(l.[CompteComptable], '') = ''
       AND ISNULL(sl.[CompteCible], '') <> '';

    -- Une ligne de texte seul (0 $) ne fait aucune écriture, mais
    -- sp_ComptabiliserDocument exige un compte sur chaque ligne : elle prend
    -- celui d'une autre ligne du même document.
    UPDATE l
       SET l.[CompteComptable] = a.[CompteComptable]
      FROM dbo.T061DocumentLine l
      JOIN @docs d ON d.Id = l.[DocumentId]
     CROSS APPLY (SELECT TOP 1 x.[CompteComptable] FROM dbo.T061DocumentLine x
                   WHERE x.[DocumentId] = l.[DocumentId] AND ISNULL(x.[CompteComptable], '') <> ''
                   ORDER BY x.[Ordre]) a
     WHERE ISNULL(l.[CompteComptable], '') = '' AND ISNULL(l.[Amount], 0) = 0 AND l.[ProductId] IS NULL;

    DECLARE @Refus TABLE (DocumentId INT, Numero NVARCHAR(200), Motif NVARCHAR(1000));

    -- Une ligne qui porte un montant sans compte ni produit irait sur un compte
    -- par défaut sans rapport : le document attend son compte.
    INSERT INTO @Refus (DocumentId, Numero, Motif)
    SELECT d.Id, d.Numero, N'Une ligne n''a pas de compte : décidez le compte de la source au plan comptable, puis recommencez.'
      FROM @docs d
     WHERE EXISTS (SELECT 1 FROM dbo.T061DocumentLine l
                    WHERE l.[DocumentId] = d.Id AND ISNULL(l.[Amount], 0) <> 0
                      AND ISNULL(l.[CompteComptable], '') = '' AND l.[ProductId] IS NULL);

    DECLARE @ok INT = 0, @id INT, @num NVARCHAR(200);
    DECLARE cur CURSOR LOCAL FAST_FORWARD FOR
        SELECT d.Id, d.Numero FROM @docs d
         WHERE NOT EXISTS (SELECT 1 FROM @Refus r WHERE r.DocumentId = d.Id)
         ORDER BY d.DateDoc, d.Id;
    OPEN cur;
    FETCH NEXT FROM cur INTO @id, @num;
    WHILE @@FETCH_STATUS = 0
    BEGIN
        BEGIN TRY
            EXEC dbo.sp_ComptabiliserDocument @DocumentId = @id, @UserId = @UserId;
            -- Déjà COMPTABILISE : trg_T060_Comptabiliser n'y retouche pas.
            UPDATE dbo.T060Document SET [StatusId] = 2 WHERE [Id] = @id AND [StatusId] = 1;
            SET @ok += 1;
        END TRY
        BEGIN CATCH
            IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
            INSERT INTO @Refus (DocumentId, Numero, Motif) VALUES (@id, @num, ERROR_MESSAGE());
        END CATCH
        FETCH NEXT FROM cur INTO @id, @num;
    END
    CLOSE cur;
    DEALLOCATE cur;

    -- La raison reste sur la pièce en préparation ; une pièce passée l'efface.
    UPDATE di
       SET di.[Anomalie] = CASE WHEN r.DocumentId IS NULL THEN NULL
                                ELSE LEFT(N'Comptabilisation : ' + r.Motif, 1000) END
      FROM staging.DocumentImport di
      JOIN @docs d ON d.Id = di.[DocumentId]
      LEFT JOIN @Refus r ON r.DocumentId = d.Id
     WHERE di.[CompanyGUID] = @CompanyGUID;

    SELECT TOP 50 DocumentId, Numero, Motif FROM @Refus ORDER BY DocumentId;
    SELECT @ok AS NbComptabilises,
           (SELECT COUNT(*) FROM @Refus) AS NbEchecs,
           (SELECT COUNT(*) FROM @Refus) AS NbRestants;
END
GO

-- s0781 (T439) : le doublon se juge sur l'identifiant de la source, le numéro à défaut.
-- -----------------------------------------------------------------------------
-- 2) s0781ChargerDocumentsImport — dépose, lie le tiers, puis résout tout
-- -----------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE [dbo].[s0781ChargerDocumentsImport]
    @RunId          INT,
    @CompanyGUID    UNIQUEIDENTIFIER,
    @DocumentTypeId INT,
    @Documents      NVARCHAR(MAX),
    @ImportFileId   INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    IF @CompanyGUID IS NULL
        THROW 50364, 'Aucune compagnie : impossible de déposer des documents.', 1;

    IF @ImportFileId IS NOT NULL
       AND NOT EXISTS (SELECT 1 FROM staging.ImportFiles
                        WHERE [Id] = @ImportFileId
                          AND ([CompanyGUID] IS NULL OR [CompanyGUID] = @CompanyGUID))
        THROW 50368, 'Le fichier d''importation n''appartient pas à cette compagnie.', 1;

    DECLARE @TypeTiers VARCHAR(20) =
        CASE WHEN @DocumentTypeId IN (2, 4, 6) THEN 'Fournisseur' ELSE 'Client' END;

    BEGIN TRANSACTION;

    DELETE FROM staging.DocumentImport
     WHERE [CompanyGUID] = @CompanyGUID
       AND [DocumentTypeId] = @DocumentTypeId
       AND (([RunId] IS NULL AND @RunId IS NULL) OR [RunId] = @RunId);

    DECLARE @Entetes TABLE ([Id] INT, [Rang] INT);

    INSERT INTO staging.DocumentImport
        ([RunId], [ImportFileId], [CompanyGUID], [DocumentTypeId], [Rang], [ExterneId], [Numero],
         [DateDocument], [DateEcheance], [TiersExterneId], [TiersNom],
         [Devise], [SousTotal], [TotalTaxes], [Total], [Solde], [StatutSource])
    OUTPUT INSERTED.[Id], INSERTED.[Rang] INTO @Entetes
    SELECT @RunId, @ImportFileId, @CompanyGUID, @DocumentTypeId,
           j.[Rang], LEFT(j.[ExterneId], 100), LEFT(j.[Numero], 60),
           TRY_CONVERT(DATE, NULLIF(j.[DateDocument], '')),
           TRY_CONVERT(DATE, NULLIF(j.[DateEcheance], '')),
           LEFT(j.[TiersExterneId], 100), j.[TiersNom],
           LEFT(j.[Devise], 10),
           TRY_CONVERT(DECIMAL(18,2), j.[SousTotal]),
           TRY_CONVERT(DECIMAL(18,2), j.[TotalTaxes]),
           TRY_CONVERT(DECIMAL(18,2), j.[Total]),
           TRY_CONVERT(DECIMAL(18,2), j.[Solde]),
           LEFT(j.[StatutSource], 50)
      FROM OPENJSON(@Documents)
           WITH ([Rang]           INT            '$.rang',
                 [ExterneId]      NVARCHAR(200)  '$.externe_id',
                 [Numero]         NVARCHAR(100)  '$.numero',
                 [DateDocument]   NVARCHAR(40)   '$.date',
                 [DateEcheance]   NVARCHAR(40)   '$.echeance',
                 [TiersExterneId] NVARCHAR(200)  '$.tiers_id',
                 [TiersNom]       NVARCHAR(500)  '$.tiers',
                 [Devise]         NVARCHAR(20)   '$.devise',
                 [SousTotal]      NVARCHAR(40)   '$.sous_total',
                 [TotalTaxes]     NVARCHAR(40)   '$.taxes',
                 [Total]          NVARCHAR(40)   '$.total',
                 [Solde]          NVARCHAR(40)   '$.solde',
                 [StatutSource]   NVARCHAR(100)  '$.statut') AS j;

    INSERT INTO staging.DocumentImportLigne
        ([EnteteId], [LigneNo], [Description], [ProduitExterneId], [ProduitNom],
         [Quantite], [PrixUnitaire], [Montant], [TaxeCode], [TaxeMontant], [CompteSource], [CompteNom])
    SELECT e.[Id], l.[LigneNo], l.[Description],
           LEFT(l.[ProduitExterneId], 100), l.[ProduitNom],
           TRY_CONVERT(DECIMAL(18,4), l.[Quantite]),
           TRY_CONVERT(DECIMAL(18,4), l.[PrixUnitaire]),
           TRY_CONVERT(DECIMAL(18,2), l.[Montant]),
           LEFT(l.[TaxeCode], 50), TRY_CONVERT(DECIMAL(18,2), l.[TaxeMontant]),
           LEFT(l.[CompteSource], 100), l.[CompteNom]
      FROM OPENJSON(@Documents)
           WITH ([Rang]   INT            '$.rang',
                 [Lignes] NVARCHAR(MAX)  '$.lignes' AS JSON) AS d
     CROSS APPLY OPENJSON(d.[Lignes])
           WITH ([LigneNo]          INT            '$.no',
                 [Description]      NVARCHAR(1000) '$.description',
                 [ProduitExterneId] NVARCHAR(200)  '$.produit_id',
                 [ProduitNom]       NVARCHAR(500)  '$.produit',
                 [Quantite]         NVARCHAR(40)   '$.qte',
                 [PrixUnitaire]     NVARCHAR(40)   '$.prix',
                 [Montant]          NVARCHAR(40)   '$.montant',
                 [TaxeCode]         NVARCHAR(100)  '$.taxe',
                 [TaxeMontant]      NVARCHAR(40)   '$.taxe_montant',
                 [CompteSource]     NVARCHAR(200)  '$.compte',
                 [CompteNom]        NVARCHAR(400)  '$.compte_nom') AS l
     INNER JOIN @Entetes e ON e.[Rang] = d.[Rang];

    UPDATE d
       SET [NbLignes] = x.[Nb]
      FROM staging.DocumentImport d
     CROSS APPLY (SELECT COUNT(*) AS [Nb] FROM staging.DocumentImportLigne l
                   WHERE l.[EnteteId] = d.[Id]) x
     WHERE d.[Id] IN (SELECT [Id] FROM @Entetes);

    -- Le tiers, dans la préparation : par identifiant source, puis par nom.
    UPDATE d
       SET d.[PartyImportId] = x.[Id]
      FROM staging.DocumentImport d
     CROSS APPLY (SELECT TOP 1 p.[Id]
                    FROM staging.PartyImport p
                    JOIN staging.ImportFiles f ON f.[Id] = p.[ImportFileId]
                   WHERE f.[CompanyGUID] = @CompanyGUID
                     AND p.[TypeImport] = @TypeTiers
                     AND p.[SourceId] = d.[TiersExterneId]
                     AND p.[Status] <> 'Error'
                   ORDER BY p.[Id] DESC) x
     WHERE d.[Id] IN (SELECT [Id] FROM @Entetes)
       AND NULLIF(d.[TiersExterneId], '') IS NOT NULL;

    UPDATE d
       SET d.[PartyImportId] = x.[Id]
      FROM staging.DocumentImport d
     CROSS APPLY (SELECT TOP 1 p.[Id]
                    FROM staging.PartyImport p
                    JOIN staging.ImportFiles f ON f.[Id] = p.[ImportFileId]
                   WHERE f.[CompanyGUID] = @CompanyGUID
                     AND p.[TypeImport] = @TypeTiers
                     AND p.[Status] <> 'Error'
                     AND (UPPER(LTRIM(RTRIM(p.[Name]))) = UPPER(LTRIM(RTRIM(d.[TiersNom])))
                          OR UPPER(LTRIM(RTRIM(ISNULL(p.[DisplayName], '')))) = UPPER(LTRIM(RTRIM(d.[TiersNom]))))
                   ORDER BY p.[Id] DESC) x
     WHERE d.[Id] IN (SELECT [Id] FROM @Entetes)
       AND d.[PartyImportId] IS NULL
       AND NULLIF(LTRIM(RTRIM(d.[TiersNom])), '') IS NOT NULL;

    -- Les verdicts.
    UPDATE staging.DocumentImport
       SET [Statut]   = 'INVALIDE',
           [Anomalie] = N'Ni numéro ni identifiant source : rien ne permet d''identifier ce document.'
     WHERE [Id] IN (SELECT [Id] FROM @Entetes)
       AND ISNULL([Numero], '') = ''
       AND ISNULL([ExterneId], '') = '';

    ;WITH doublons AS (
        SELECT [Id], ROW_NUMBER() OVER (PARTITION BY ISNULL(NULLIF([ExterneId], ''), [Numero]) ORDER BY [Rang]) AS rn
          FROM staging.DocumentImport
         WHERE [Id] IN (SELECT [Id] FROM @Entetes)
           AND [Statut] = 'OK'
           AND (ISNULL([ExterneId], '') <> '' OR ISNULL([Numero], '') <> '')
    )
    UPDATE d
       SET d.[Statut]   = 'DOUBLON_FICHIER',
           d.[Anomalie] = N'Ce document apparaît plus haut dans la même extraction.'
      FROM staging.DocumentImport d
     INNER JOIN doublons x ON x.[Id] = d.[Id]
     WHERE x.rn > 1;

    UPDATE d
       SET d.[Statut]     = 'EXISTE',
           d.[Anomalie]   = N'Déjà en comptabilité : document ' + CAST(t.[Id] AS NVARCHAR(20)) + N'.',
           d.[DocumentId] = t.[Id]
      FROM staging.DocumentImport d
     INNER JOIN dbo.T060Document t
             ON t.[CompanyGUID] = d.[CompanyGUID]
            AND t.[DocumentTypeId] = d.[DocumentTypeId]
            AND t.[DocumentNumber] = d.[Numero]
     WHERE d.[Id] IN (SELECT [Id] FROM @Entetes)
       AND d.[Statut] = 'OK';

    COMMIT TRANSACTION;

    EXEC dbo.s0855ResoudreDocumentsImport @CompanyGUID = @CompanyGUID;

    SELECT COUNT(*) AS [NbDocuments],
           SUM(CASE WHEN [Statut] = 'OK' THEN 1 ELSE 0 END) AS [NbNouveaux],
           SUM(CASE WHEN [Statut] = 'EXISTE' THEN 1 ELSE 0 END) AS [NbExistants],
           SUM(CASE WHEN [Statut] IN ('INVALIDE', 'DOUBLON_FICHIER') THEN 1 ELSE 0 END) AS [NbAnomalies],
           SUM(CASE WHEN [PartyImportId] IS NULL THEN 1 ELSE 0 END) AS [NbSansTiers]
      FROM staging.DocumentImport
     WHERE [Id] IN (SELECT [Id] FROM @Entetes);
END
GO

-- s1027 (T439) : retire aussi les écritures validées des documents de la reprise.
CREATE OR ALTER PROCEDURE [dbo].[s1027RecommencerReprise]
    @CompanyGUID  UNIQUEIDENTIFIER,
    @Confirmation VARCHAR(20)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    IF @Confirmation IS NULL OR @Confirmation <> 'RECOMMENCER'
        THROW 51080, N'Recommencement non confirmé.', 1;
    IF @CompanyGUID IS NULL OR @CompanyGUID = '00000000-0000-0000-0000-000000000001'
        THROW 51081, N'Compagnie invalide.', 1;

    DECLARE @c UNIQUEIDENTIFIER = @CompanyGUID;
    DECLARE @n TABLE (Quoi NVARCHAR(80), Nb INT);
    DECLARE @Systeme VARCHAR(20) =
        (SELECT TOP 1 [SystemeSource] FROM staging.ImportPlanComptable WHERE [CompanyGUID] = @c);

    BEGIN TRANSACTION;

    -- ── 1. Écritures de la reprise ──────────────────────────────────────────
    -- Les factures créées depuis la préparation, et les écritures qui y mènent.
    DECLARE @docsImport TABLE (Id INT PRIMARY KEY);
    INSERT INTO @docsImport
    SELECT DISTINCT d.[Id]
      FROM staging.DocumentImport di
      JOIN dbo.T060Document d ON d.[Id] = di.[DocumentId] AND d.[CompanyGUID] = @c
     WHERE di.[CompanyGUID] = @c;

    -- Écritures candidates : celles des factures importées + l'ouverture.
    DECLARE @ecrCand TABLE (Id INT PRIMARY KEY);
    INSERT INTO @ecrCand
    SELECT de.[EcrituresId] FROM dbo.T137DocumentEcriture de JOIN @docsImport d ON d.Id = de.[DocumentId]
    UNION
    SELECT e.[Id] FROM dbo.T135Ecritures e WHERE e.[CompanyGUID] = @c AND e.[NumeroPiece] = 'OUV-REPRISE';

    -- Gardées : validées, ou liées à un règlement.
    DECLARE @ecr TABLE (Id INT PRIMARY KEY);
    INSERT INTO @ecr
    SELECT x.Id FROM @ecrCand x JOIN dbo.T135Ecritures e ON e.[Id] = x.Id
     -- T439 : les documents de la reprise sont comptabilisés d'office (écriture
     -- validée) ; comme l'ouverture OUV-REPRISE, leurs écritures se retirent.
     WHERE ISNULL(e.[Statut], '') <> 'EXTOURNEE'
       AND NOT EXISTS (SELECT 1 FROM dbo.T140Reglement r WHERE r.[EcrituresId] = x.Id);
    INSERT INTO @n SELECT N'Écritures validées gardées', COUNT(*) FROM @ecrCand WHERE Id NOT IN (SELECT Id FROM @ecr);

    -- Une facture dont une écriture est gardée reste aussi.
    DECLARE @docs TABLE (Id INT PRIMARY KEY);
    INSERT INTO @docs
    SELECT d.Id FROM @docsImport d
     WHERE NOT EXISTS (SELECT 1 FROM dbo.T137DocumentEcriture de
                        WHERE de.[DocumentId] = d.Id AND de.[EcrituresId] NOT IN (SELECT Id FROM @ecr))
       AND NOT EXISTS (SELECT 1 FROM dbo.T141ReglementDocument rd WHERE rd.[DocumentId] = d.Id);
    INSERT INTO @n SELECT N'Factures gardées (validées ou réglées)', COUNT(*) FROM @docsImport WHERE Id NOT IN (SELECT Id FROM @docs);

    -- ── 2. Factures ─────────────────────────────────────────────────────────
    DELETE x FROM dbo.T071_T061DocumentLine_T070RapportTaxe x
     WHERE x.[T061DocumentLine_id] IN (SELECT l.[Id] FROM dbo.T061DocumentLine l JOIN @docs d ON d.Id = l.[DocumentId]);
    DELETE l FROM dbo.T061DocumentLine l JOIN @docs d ON d.Id = l.[DocumentId];
    DELETE a FROM dbo.T062DocumentAddress a JOIN @docs d ON d.Id = a.[DocumentId];
    DELETE FROM dbo.T208ReleveLien WHERE [EcrituresId] IN (SELECT Id FROM @ecr);
    DELETE de FROM dbo.T137DocumentEcriture de
     WHERE de.[DocumentId] IN (SELECT Id FROM @docs) OR de.[EcrituresId] IN (SELECT Id FROM @ecr);
    DELETE FROM dbo.T060Document WHERE [Id] IN (SELECT Id FROM @docs);
    INSERT INTO @n VALUES (N'Factures créées par la reprise', @@ROWCOUNT);

    UPDATE dbo.T135Ecritures SET [EcritureOrigId] = NULL WHERE [EcritureOrigId] IN (SELECT Id FROM @ecr);
    DELETE l FROM dbo.T136LignesEcriture l JOIN @ecr e ON e.Id = l.[EcrituresId];
    DELETE FROM dbo.T135Ecritures WHERE [Id] IN (SELECT Id FROM @ecr);
    INSERT INTO @n VALUES (N'Écritures (ouverture, factures)', @@ROWCOUNT);

    -- ── 3. Clients et fournisseurs créés par la reprise ─────────────────────
    DECLARE @tiersCand TABLE (Id INT PRIMARY KEY, PartyGUID UNIQUEIDENTIFIER);
    INSERT INTO @tiersCand
    SELECT DISTINCT p.[Id], p.[PartyGUID]
      FROM staging.PartyImport pi
      JOIN staging.ImportFiles f ON f.[Id] = pi.[ImportFileId] AND f.[CompanyGUID] = @c
      JOIN dbo.T050Party p ON p.[Id] = pi.[MigratedToPartyId] AND p.[CompanyGUID] = @c;

    DECLARE @tiers TABLE (Id INT PRIMARY KEY, PartyGUID UNIQUEIDENTIFIER);
    INSERT INTO @tiers
    SELECT t.Id, t.PartyGUID FROM @tiersCand t
     WHERE NOT EXISTS (SELECT 1 FROM dbo.T060Document d WHERE d.[PartyGUID] = t.PartyGUID)
       AND NOT EXISTS (SELECT 1 FROM dbo.T140Reglement r WHERE r.[PartyId] = t.Id)
       AND NOT EXISTS (SELECT 1 FROM dbo.T135Ecritures e WHERE e.[PartyId] = t.Id)
       AND NOT EXISTS (SELECT 1 FROM dbo.T136LignesEcriture l WHERE l.[PartyId] = t.Id)
       AND NOT EXISTS (SELECT 1 FROM dbo.Appointments a WHERE a.[CompanyGUID] = @c AND a.[CustomerId] = t.Id)
       AND NOT EXISTS (SELECT 1 FROM dbo.T050Party enf WHERE enf.[ParentPartyId] = t.Id
                          AND enf.[Id] NOT IN (SELECT Id FROM @tiersCand));
    INSERT INTO @n SELECT N'Tiers gardés (utilisés depuis)', COUNT(*) FROM @tiersCand WHERE Id NOT IN (SELECT Id FROM @tiers);

    UPDATE r SET r.[PartyId] = NULL, r.[PartyGUID] = NULL
      FROM dbo.T0001Receipt r
     WHERE r.[PartyId] IN (SELECT Id FROM @tiers) OR r.[PartyGUID] IN (SELECT PartyGUID FROM @tiers);
    DELETE FROM dbo.T145AutoPayAttempt WHERE [PartyId] IN (SELECT Id FROM @tiers);
    DELETE FROM dbo.T144AuthorizationAutoPay
     WHERE [PartyId] IN (SELECT Id FROM @tiers) OR [PartyGUID] IN (SELECT PartyGUID FROM @tiers);
    UPDATE dbo.T050Party SET [ParentPartyId] = NULL WHERE [ParentPartyId] IN (SELECT Id FROM @tiers);
    DELETE FROM dbo.T054PartyAddress WHERE [PartyId] IN (SELECT Id FROM @tiers);
    DELETE FROM dbo.T057PartyDocument WHERE [PartyId] IN (SELECT Id FROM @tiers);
    DELETE FROM dbo.T050Party WHERE [Id] IN (SELECT Id FROM @tiers);
    INSERT INTO @n VALUES (N'Clients et fournisseurs créés par la reprise', @@ROWCOUNT);

    -- ── 4. Produits créés par la reprise ────────────────────────────────────
    DECLARE @prodCand TABLE (Id INT PRIMARY KEY);
    INSERT INTO @prodCand
    SELECT DISTINCT p.[Id]
      FROM staging.ProductImport pr
      JOIN staging.ImportFiles f ON f.[Id] = pr.[ImportFileId] AND f.[CompanyGUID] = @c
      JOIN dbo.T075Products p ON p.[Id] = pr.[MigratedToProductId] AND p.[CompanyGUID] = @c;

    DECLARE @prod TABLE (Id INT PRIMARY KEY);
    INSERT INTO @prod
    SELECT x.Id FROM @prodCand x
     WHERE NOT EXISTS (SELECT 1 FROM dbo.T061DocumentLine l WHERE l.[ProductId] = x.Id);
    INSERT INTO @n SELECT N'Produits gardés (sur une facture)', COUNT(*) FROM @prodCand WHERE Id NOT IN (SELECT Id FROM @prod);

    DELETE FROM dbo.T331ServiceLieu WHERE [ProductId] IN (SELECT Id FROM @prod);
    DELETE FROM dbo.T075Products WHERE [Id] IN (SELECT Id FROM @prod);
    INSERT INTO @n VALUES (N'Produits créés par la reprise', @@ROWCOUNT);

    -- ── 5. Comptes créés au plan par « Créer » ──────────────────────────────
    DECLARE @cptCand TABLE (Id INT PRIMARY KEY, Compte VARCHAR(50));
    INSERT INTO @cptCand
    SELECT DISTINCT pc.[Id], pc.[Compte]
      FROM staging.CorrespondanceCompte cc
      JOIN staging.ImportPlanComptable p
        ON p.[CompanyGUID] = @c AND p.[CleSource] = cc.[CleSource] AND p.[AppliqueLe] IS NOT NULL
      JOIN dbo.T121PlanComptable pc ON pc.[Id] = cc.[PlanComptableId] AND pc.[CompanyGUID] = @c
     WHERE cc.[CompanyGUID] = @c AND cc.[Action] = 'CREER'
       AND ISNULL(pc.[Systeme], 0) = 0;

    DECLARE @cpt TABLE (Id INT PRIMARY KEY);
    INSERT INTO @cpt
    SELECT x.Id FROM @cptCand x
     WHERE NOT EXISTS (SELECT 1 FROM dbo.T136LignesEcriture l WHERE l.[PlanComptableId] = x.Id)
       AND NOT EXISTS (SELECT 1 FROM dbo.T139TemplateLignes t WHERE t.[PlanComptableId] = x.Id)
       AND NOT EXISTS (SELECT 1 FROM dbo.T061DocumentLine l JOIN dbo.T060Document d ON d.[Id] = l.[DocumentId]
                        WHERE d.[CompanyGUID] = @c AND l.[CompteComptable] = x.Compte)
       AND NOT EXISTS (SELECT 1 FROM dbo.T075Products pr WHERE pr.[CompanyGUID] = @c
                          AND x.Compte IN (pr.[CompteVente], pr.[CompteAchat], pr.[Account]));
    INSERT INTO @n SELECT N'Comptes créés gardés (utilisés depuis)', COUNT(*) FROM @cptCand WHERE Id NOT IN (SELECT Id FROM @cpt);

    -- La préparation qui pointe vers ces comptes n'y pointe plus.
    UPDATE staging.ImportPlanComptable
       SET [PlanComptableId] = NULL,
           [Statut] = CASE WHEN [Statut] = 'EXISTE' THEN 'OK' ELSE [Statut] END
     WHERE [CompanyGUID] = @c AND [PlanComptableId] IN (SELECT Id FROM @cpt);
    UPDATE staging.ImportPlanComptable SET [ProposeIAId] = NULL
     WHERE [CompanyGUID] = @c AND [ProposeIAId] IN (SELECT Id FROM @cpt);

    -- ── 6. Décisions de correspondance : toutes remises à décider ──────────
    DELETE FROM staging.CorrespondanceCompte WHERE [CompanyGUID] = @c;
    INSERT INTO @n VALUES (N'Décisions de correspondance remises à décider', @@ROWCOUNT);

    DELETE FROM dbo.T121PlanComptable WHERE [Id] IN (SELECT Id FROM @cpt);
    INSERT INTO @n VALUES (N'Comptes créés au plan par la reprise', @@ROWCOUNT);

    UPDATE staging.ImportPlanComptable
       SET [AppliqueLe] = NULL, [AppliquePar] = NULL
     WHERE [CompanyGUID] = @c AND [AppliqueLe] IS NOT NULL;

    -- ── 7. La préparation redevient « à faire » (rien n'y est effacé) ──────
    UPDATE pi
       SET pi.[Status] = 'Pending', pi.[MigratedToPartyId] = NULL, pi.[MigratedDate] = NULL, pi.[ErrorMessage] = NULL
      FROM staging.PartyImport pi
      JOIN staging.ImportFiles f ON f.[Id] = pi.[ImportFileId] AND f.[CompanyGUID] = @c
     WHERE pi.[Status] <> 'Pending'
       AND NOT EXISTS (SELECT 1 FROM dbo.T050Party p WHERE p.[Id] = pi.[MigratedToPartyId]);

    UPDATE pr
       SET pr.[Status] = 'Pending', pr.[MigratedToProductId] = NULL, pr.[MigratedDate] = NULL, pr.[ErrorMessage] = NULL
      FROM staging.ProductImport pr
      JOIN staging.ImportFiles f ON f.[Id] = pr.[ImportFileId] AND f.[CompanyGUID] = @c
     WHERE pr.[Status] <> 'Pending'
       AND NOT EXISTS (SELECT 1 FROM dbo.T075Products p WHERE p.[Id] = pr.[MigratedToProductId]);

    UPDATE di
       SET di.[DocumentId] = NULL, di.[MigratedDate] = NULL,
           di.[Statut] = CASE WHEN di.[Statut] IN ('EXISTE', 'MIGRE') THEN 'OK' ELSE di.[Statut] END,  -- MIGRE : la facture créée a été retirée
           di.[PartyGUID] = CASE WHEN EXISTS (SELECT 1 FROM dbo.T050Party p WHERE p.[PartyGUID] = di.[PartyGUID]) THEN di.[PartyGUID] ELSE NULL END
      FROM staging.DocumentImport di
     WHERE di.[CompanyGUID] = @c
       AND (di.[DocumentId] IS NULL OR NOT EXISTS (SELECT 1 FROM dbo.T060Document d WHERE d.[Id] = di.[DocumentId]));

    UPDATE l SET l.[ProductId] = NULL
      FROM staging.DocumentImportLigne l
      JOIN staging.DocumentImport di ON di.[Id] = l.[EnteteId] AND di.[CompanyGUID] = @c
     WHERE l.[ProductId] IS NOT NULL
       AND NOT EXISTS (SELECT 1 FROM dbo.T075Products p WHERE p.[Id] = l.[ProductId]);

    UPDATE staging.PaiementImport SET [PartyGUID] = NULL
     WHERE [CompanyGUID] = @c AND [PartyGUID] IS NOT NULL
       AND NOT EXISTS (SELECT 1 FROM dbo.T050Party p WHERE p.[PartyGUID] = staging.PaiementImport.[PartyGUID]);
    UPDATE staging.PieceCommercialeImport SET [PartyGUID] = NULL
     WHERE [CompanyGUID] = @c AND [PartyGUID] IS NOT NULL
       AND NOT EXISTS (SELECT 1 FROM dbo.T050Party p WHERE p.[PartyGUID] = staging.PieceCommercialeImport.[PartyGUID]);
    UPDATE staging.BalanceAgeeImport SET [PartyGUID] = NULL
     WHERE [CompanyGUID] = @c AND [PartyGUID] IS NOT NULL
       AND NOT EXISTS (SELECT 1 FROM dbo.T050Party p WHERE p.[PartyGUID] = staging.BalanceAgeeImport.[PartyGUID]);

    COMMIT TRANSACTION;

    SELECT Quoi, Nb FROM @n;
END
GO

-- s0790 (T439) : vide aussi staging.BalanceOuverture.
CREATE OR ALTER PROCEDURE [dbo].[s0790ViderStaging]
    @CompanyGUID UNIQUEIDENTIFIER
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    IF @CompanyGUID IS NULL
        THROW 50370, 'Aucune compagnie : refus de vider la préparation.', 1;

    DECLARE @Compte TABLE ([Ordre] INT, [Table] VARCHAR(60), [Lignes] INT);

    BEGIN TRANSACTION;

    DELETE cc FROM staging.CorrespondanceCompte cc WHERE cc.[CompanyGUID] = @CompanyGUID;
    INSERT INTO @Compte VALUES (1, 'CorrespondanceCompte', @@ROWCOUNT);

    DELETE pc FROM staging.ImportPlanComptable pc WHERE pc.[CompanyGUID] = @CompanyGUID;
    INSERT INTO @Compte VALUES (2, 'ImportPlanComptable', @@ROWCOUNT);

    DELETE dl
      FROM staging.DocumentImportLigne dl
      JOIN staging.DocumentImport di ON di.[Id] = dl.[EnteteId]
     WHERE di.[CompanyGUID] = @CompanyGUID;
    INSERT INTO @Compte VALUES (4, 'DocumentImportLigne', @@ROWCOUNT);

    DELETE di FROM staging.DocumentImport di WHERE di.[CompanyGUID] = @CompanyGUID;
    INSERT INTO @Compte VALUES (5, 'DocumentImport', @@ROWCOUNT);

    DELETE si FROM staging.SocieteImport si WHERE si.[CompanyGUID] = @CompanyGUID;
    INSERT INTO @Compte VALUES (6, 'SocieteImport', @@ROWCOUNT);

    DELETE ti FROM staging.TaxeImport ti WHERE ti.[CompanyGUID] = @CompanyGUID;
    INSERT INTO @Compte VALUES (7, 'TaxeImport', @@ROWCOUNT);

    DELETE x FROM staging.ModePaiementImport x WHERE x.[CompanyGUID] = @CompanyGUID;
    INSERT INTO @Compte VALUES (8, 'ModePaiementImport', @@ROWCOUNT);

    DELETE x FROM staging.CategorieSuiviImport x WHERE x.[CompanyGUID] = @CompanyGUID;
    INSERT INTO @Compte VALUES (9, 'CategorieSuiviImport', @@ROWCOUNT);

    DELETE x FROM staging.DepartementImport x WHERE x.[CompanyGUID] = @CompanyGUID;
    INSERT INTO @Compte VALUES (10, 'DepartementImport', @@ROWCOUNT);

    DELETE x FROM staging.EmplacementImport x WHERE x.[CompanyGUID] = @CompanyGUID;
    INSERT INTO @Compte VALUES (11, 'EmplacementImport', @@ROWCOUNT);

    DELETE l
      FROM staging.PieceCommercialeImportLigne l
      JOIN staging.PieceCommercialeImport e ON e.[Id] = l.[EnteteId]
     WHERE e.[CompanyGUID] = @CompanyGUID;
    INSERT INTO @Compte VALUES (12, 'PieceCommercialeImportLigne', @@ROWCOUNT);

    DELETE x FROM staging.PieceCommercialeImport x WHERE x.[CompanyGUID] = @CompanyGUID;
    INSERT INTO @Compte VALUES (13, 'PieceCommercialeImport', @@ROWCOUNT);

    DELETE a
      FROM staging.PaiementImportAffectation a
      JOIN staging.PaiementImport p ON p.[Id] = a.[PaiementId]
     WHERE p.[CompanyGUID] = @CompanyGUID;
    INSERT INTO @Compte VALUES (14, 'PaiementImportAffectation', @@ROWCOUNT);

    DELETE x FROM staging.PaiementImport x WHERE x.[CompanyGUID] = @CompanyGUID;
    INSERT INTO @Compte VALUES (15, 'PaiementImport', @@ROWCOUNT);

    DELETE l
      FROM staging.EcritureImportLigne l
      JOIN staging.EcritureImport e ON e.[Id] = l.[EnteteId]
     WHERE e.[CompanyGUID] = @CompanyGUID;
    INSERT INTO @Compte VALUES (16, 'EcritureImportLigne', @@ROWCOUNT);

    DELETE x FROM staging.EcritureImport x WHERE x.[CompanyGUID] = @CompanyGUID;
    INSERT INTO @Compte VALUES (17, 'EcritureImport', @@ROWCOUNT);

    DELETE l
      FROM staging.RapportImportLigne l
      JOIN staging.RapportImport r ON r.[Id] = l.[RapportId]
     WHERE r.[CompanyGUID] = @CompanyGUID;
    INSERT INTO @Compte VALUES (18, 'RapportImportLigne', @@ROWCOUNT);

    DELETE x FROM staging.RapportImport x WHERE x.[CompanyGUID] = @CompanyGUID;
    INSERT INTO @Compte VALUES (19, 'RapportImport', @@ROWCOUNT);

    DELETE x FROM staging.BalanceAgeeImport x WHERE x.[CompanyGUID] = @CompanyGUID;
    INSERT INTO @Compte VALUES (20, 'BalanceAgeeImport', @@ROWCOUNT);

    DELETE x FROM staging.PieceJointeImport x WHERE x.[CompanyGUID] = @CompanyGUID;
    INSERT INTO @Compte VALUES (21, 'PieceJointeImport', @@ROWCOUNT);

    DELETE x FROM staging.ConditionPaiementImport x WHERE x.[CompanyGUID] = @CompanyGUID;
    INSERT INTO @Compte VALUES (22, 'ConditionPaiementImport', @@ROWCOUNT);

    DELETE pi
      FROM staging.PartyImport pi
      JOIN staging.ImportFiles f ON f.[Id] = pi.[ImportFileId]
     WHERE f.[CompanyGUID] = @CompanyGUID;
    INSERT INTO @Compte VALUES (23, 'PartyImport', @@ROWCOUNT);

    DELETE pr
      FROM staging.ProductImport pr
      JOIN staging.ImportFiles f ON f.[Id] = pr.[ImportFileId]
     WHERE f.[CompanyGUID] = @CompanyGUID;
    INSERT INTO @Compte VALUES (24, 'ProductImport', @@ROWCOUNT);

    DELETE cd FROM staging.ConnecteurDonnee cd WHERE cd.[CompanyGUID] = @CompanyGUID;
    INSERT INTO @Compte VALUES (25, 'ConnecteurDonnee', @@ROWCOUNT);

    DELETE cr FROM staging.ConnecteurRun cr WHERE cr.[CompanyGUID] = @CompanyGUID;
    INSERT INTO @Compte VALUES (26, 'ConnecteurRun', @@ROWCOUNT);

    DELETE bv FROM staging.BalanceVerification bv WHERE bv.[CompanyGUID] = @CompanyGUID;
    INSERT INTO @Compte VALUES (27, 'BalanceVerification', @@ROWCOUNT);

    DELETE bo FROM staging.BalanceOuverture bo WHERE bo.[CompanyGUID] = @CompanyGUID;
    INSERT INTO @Compte VALUES (27, 'BalanceOuverture', @@ROWCOUNT);

    DELETE f FROM staging.ImportFiles f WHERE f.[CompanyGUID] = @CompanyGUID;
    INSERT INTO @Compte VALUES (28, 'ImportFiles', @@ROWCOUNT);

    COMMIT TRANSACTION;

    SELECT [Table], [Lignes] FROM @Compte WHERE [Lignes] > 0 ORDER BY [Ordre];
    SELECT SUM([Lignes]) AS [Total] FROM @Compte;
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
        SELECT @PeriodeId = p.[id]
        FROM [dbo].[T112Periodes]  p
        JOIN [dbo].[T111Exercices] ex ON ex.[id] = p.[exercice_id]
        WHERE p.[mois]    = MONTH(@DocumentDate)
          AND ex.[annee]  = YEAR(@DocumentDate)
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
            @PartyId,@DocumentDate,@DocumentNumber,
            CASE @TypeOperation
                WHEN 'VENTE'        THEN 'Facture client — '
                WHEN 'ACHAT'        THEN 'Facture fournisseur — '
                WHEN 'AVOIR_CLIENT' THEN 'Avoir client — '
                WHEN 'AVOIR_FOURN'  THEN 'Avoir fournisseur — '
                WHEN 'DEPENSE'      THEN 'Dépense — '
            END + ISNULL(@DocumentNumber,''),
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
