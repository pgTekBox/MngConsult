-- =============================================================================
-- T578 : étape 4, les documents hors de l'exercice ne sont pas comptabilisés
--
-- Demande du 2026-12-31 : comptabiliser automatiquement les données de l'étape 4,
-- sauf celles hors de l'exercice. Un document daté avant le début de l'exercice
-- ouvert dans 60secondes (T111), même après le début de la reprise (T407), n'a
-- aucune période : s1072 ne le comptabilise plus et le compte à part
-- (NbHorsExercice, DebutOuvert) ; s1163 ne le liste plus parmi les retenus.
-- =============================================================================
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- -----------------------------------------------------------------------------
-- s1072 : comptabilise les documents créés par la reprise
--   Jeux rendus : un par document comptabilisé (sp_ComptabiliserDocument),
--   puis les refus (DocumentId, Numero, Motif), puis le bilan
--   (NbComptabilises, NbEchecs, NbRestants, NbApresFin, FinExercice).
--   @Compter = 1 : le bilan seul, sans rien comptabiliser.
--   T446 : un document daté après la fin de l'exercice de la reprise reste en
--   brouillon — il n'appartient pas à cet exercice. Il n'est ni comptabilisé,
--   ni compté comme refus ou reste (NbApresFin à part) : il ne bloque pas
--   l'étape des factures. Fin = veille du premier anniversaire du début
--   d'exercice mémorisé (T407) ; à défaut, la fin de l'exercice ouvert (T111)
--   qui contient aujourd'hui ; à défaut, aucune limite.
-- -----------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE dbo.s1072ComptabiliserDocumentsImport
    @CompanyGUID UNIQUEIDENTIFIER,
    @UserId      INT = NULL,
    @Compter     BIT = 0
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @Fin DATE =
        (SELECT DATEADD(DAY, -1, DATEADD(YEAR, 1, CAST(x.[DebutExercice] AS DATE)))
           FROM dbo.T407DebutExerciceImport x WHERE x.[CompanyGUID] = @CompanyGUID);
    IF @Fin IS NULL
        SELECT TOP 1 @Fin = CAST(e.[date_fin] AS DATE)
          FROM dbo.T111Exercices e
         WHERE e.[CompanyGUID] = @CompanyGUID AND e.[statut] = 'OUVERT'
           AND CAST(GETDATE() AS DATE) BETWEEN e.[date_debut] AND e.[date_fin];

    -- T536 : début de la reprise. Ce qui le précède est déjà dans les soldes d'ouverture.
    DECLARE @Debut DATE = (SELECT CAST(x.[DebutExercice] AS DATE) FROM dbo.T407DebutExerciceImport x WHERE x.[CompanyGUID] = @CompanyGUID);

    -- T578 : le début de l'exercice ouvert dans 60secondes (T111). Ce qui tombe
    -- entre le début de la reprise et lui est hors de l'exercice : aucune période
    -- ne le reçoit, il n'est pas comptabilisé (NbHorsExercice, à part).
    DECLARE @Ouvert DATE = (SELECT MIN(CAST(e.[date_debut] AS DATE)) FROM dbo.T111Exercices e
                             WHERE e.[CompanyGUID] = @CompanyGUID AND e.[statut] = 'OUVERT');
    IF @Ouvert IS NOT NULL AND @Ouvert <= ISNULL(@Debut, '19000101') SET @Ouvert = NULL;

    DECLARE @docs TABLE (Id INT PRIMARY KEY, DateDoc DATE, Numero NVARCHAR(200));
    INSERT INTO @docs (Id, DateDoc, Numero)
    SELECT t.[Id], MAX(CAST(t.[DocumentDate] AS DATE)), MAX(t.[DocumentNumber])
      FROM staging.DocumentImport di
      JOIN dbo.T060Document t ON t.[Id] = di.[DocumentId] AND t.[CompanyGUID] = @CompanyGUID
     WHERE di.[CompanyGUID] = @CompanyGUID
       AND ISNULL(t.[ComptabilisationStatus], '') <> 'COMPTABILISE'
       AND t.[DocumentTypeId] IN (1, 2, 3, 4, 5, 6)
     GROUP BY t.[Id];

    -- Après la fin de l'exercice : laissés en brouillon (T446).
    DECLARE @apres INT = 0;
    IF @Fin IS NOT NULL
    BEGIN
        DELETE FROM @docs WHERE DateDoc > @Fin;
        SET @apres = @@ROWCOUNT;
    END

    DECLARE @avant INT = 0;
    IF @Debut IS NOT NULL
    BEGIN
        -- L'ancienne raison de refus ne vaut plus pour ces pièces.
        IF @Compter = 0
            UPDATE di SET di.[Anomalie] = NULL
              FROM staging.DocumentImport di JOIN @docs d ON d.Id = di.[DocumentId]
             WHERE di.[CompanyGUID] = @CompanyGUID AND d.DateDoc < @Debut AND di.[Anomalie] LIKE N'Comptabilisation : %';
        DELETE FROM @docs WHERE DateDoc < @Debut;
        SET @avant = @@ROWCOUNT;
    END

    DECLARE @hors INT = 0;
    IF @Ouvert IS NOT NULL
    BEGIN
        IF @Compter = 0
            UPDATE di SET di.[Anomalie] = NULL
              FROM staging.DocumentImport di JOIN @docs d ON d.Id = di.[DocumentId]
             WHERE di.[CompanyGUID] = @CompanyGUID AND d.DateDoc < @Ouvert AND di.[Anomalie] LIKE N'Comptabilisation : %';
        DELETE FROM @docs WHERE DateDoc < @Ouvert;
        SET @hors = @@ROWCOUNT;
    END

    IF @Compter = 1
    BEGIN
        SELECT 0 AS NbComptabilises, 0 AS NbEchecs, (SELECT COUNT(*) FROM @docs) AS NbRestants,
               @apres AS NbApresFin, @Fin AS FinExercice,
               @avant AS NbAvantDebut, @Debut AS DebutExercice,
               @hors AS NbHorsExercice, @Ouvert AS DebutOuvert;
        RETURN;
    END

    EXEC dbo.s0855ResoudreDocumentsImport @CompanyGUID = @CompanyGUID;   -- T536 : les décisions du jour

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
    SELECT d.Id, d.Numero,
           CASE WHEN c.[Nom] IS NULL THEN N'Une ligne n''a pas de compte : décidez le compte de la source au plan comptable, puis recommencez.'
                WHEN c.[Ignore] = 1 THEN N'Le compte « ' + c.[Nom] + N' » est ignoré au plan comptable : liez-le ou créez-le, puis recommencez.'
                ELSE N'Le compte « ' + c.[Nom] + N' » n''a pas de compte décidé au plan comptable : décidez-le, puis recommencez.' END
      FROM @docs d
     OUTER APPLY (SELECT TOP 1 NULLIF(LTRIM(RTRIM(sl.[CompteNom])), '') AS [Nom],
                         CASE WHEN EXISTS (SELECT 1 FROM staging.ImportPlanComptable p
                                             JOIN staging.CorrespondanceCompte cc ON cc.[CompanyGUID] = p.[CompanyGUID] AND cc.[SystemeSource] = p.[SystemeSource]
                                                                                 AND cc.[CleSource] = p.[CleSource]
                                            WHERE p.[Id] = sl.[CompteImportId] AND cc.[Action] = 'IGNORER') THEN 1 ELSE 0 END AS [Ignore]
                    FROM staging.DocumentImport di
                    JOIN staging.DocumentImportLigne sl ON sl.[EnteteId] = di.[Id]
                   WHERE di.[DocumentId] = d.Id AND di.[CompanyGUID] = @CompanyGUID
                     AND ISNULL(sl.[CompteCible], '') = '' AND ISNULL(sl.[Montant], 0) <> 0
                   ORDER BY sl.[LigneNo]) c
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
           (SELECT COUNT(*) FROM @Refus) AS NbRestants,
           @apres AS NbApresFin, @Fin AS FinExercice,
               @avant AS NbAvantDebut, @Debut AS DebutExercice,
               @hors AS NbHorsExercice, @Ouvert AS DebutOuvert;
END

GO


CREATE OR ALTER PROCEDURE dbo.s1163GetFacturesRetenues
    @CompanyGUID UNIQUEIDENTIFIER,
    @Tous        BIT = 0   -- T541 : 1 = chaque document retenu (liste de l'étape 4), 0 = un exemple par cause
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @Debut DATE, @Fin DATE;
    SELECT @Debut = CAST(x.[DebutExercice] AS DATE),
           @Fin   = DATEADD(DAY, -1, DATEADD(YEAR, 1, CAST(x.[DebutExercice] AS DATE)))
      FROM dbo.T407DebutExerciceImport x WHERE x.[CompanyGUID] = @CompanyGUID;
    IF @Fin IS NULL
        SELECT TOP 1 @Fin = CAST(e.[date_fin] AS DATE)
          FROM dbo.T111Exercices e
         WHERE e.[CompanyGUID] = @CompanyGUID AND e.[statut] = 'OUVERT'
           AND CAST(GETDATE() AS DATE) BETWEEN e.[date_debut] AND e.[date_fin];

    DECLARE @Ouvert DATE = (SELECT MIN(CAST(e.[date_debut] AS DATE)) FROM dbo.T111Exercices e
                             WHERE e.[CompanyGUID] = @CompanyGUID AND e.[statut] = 'OUVERT');
    -- T578 : avant l'exercice ouvert, hors de l'exercice : pas retenu, pas comptabilisé.
    IF @Ouvert IS NOT NULL AND (@Debut IS NULL OR @Ouvert > @Debut) SET @Debut = @Ouvert;

    WITH d AS (
        SELECT t.[Id], di.[Id] AS EnteteId, t.[DocumentTypeId], t.[DocumentNumber] AS Numero,
               CAST(t.[DocumentDate] AS DATE) AS Jour, NULLIF(LTRIM(RTRIM(di.[TiersNom])), '') AS TiersNom, di.[Total],
               NULLIF(REPLACE(ISNULL(di.[Anomalie], ''), N'Comptabilisation : ', ''), '') AS Motif,
               ROW_NUMBER() OVER (PARTITION BY t.[Id] ORDER BY di.[Id] DESC) AS rn
          FROM staging.DocumentImport di
          JOIN dbo.T060Document t ON t.[Id] = di.[DocumentId] AND t.[CompanyGUID] = @CompanyGUID
         WHERE di.[CompanyGUID] = @CompanyGUID
           AND ISNULL(t.[ComptabilisationStatus], '') <> 'COMPTABILISE'
           AND t.[DocumentTypeId] IN (1, 2, 3, 4, 5, 6)
           AND (@Fin IS NULL OR CAST(t.[DocumentDate] AS DATE) <= @Fin)
           AND (@Debut IS NULL OR CAST(t.[DocumentDate] AS DATE) >= @Debut)
    ), q AS (
        SELECT d.*, k.Nom AS CompteNom, k.Montant AS MontantLigne,
               CASE WHEN k.Bloque = 1 THEN CASE WHEN k.Nom IS NULL THEN 'SANS_COMPTE' WHEN k.Ignore = 1 THEN 'IGNORE' ELSE 'COMPTE' END
                    WHEN pe.Ok IS NULL THEN 'PERIODE'
                    -- un refus pour un compte ou une période, réglé depuis
                    WHEN d.Motif IS NULL OR d.Motif LIKE N'%compte%plan comptable%' OR d.Motif LIKE N'Période comptable%' THEN 'PRETE'
                    ELSE 'AUTRE' END AS Cause
          FROM d
         OUTER APPLY (SELECT TOP 1 1 AS Bloque, l.[Amount] AS Montant, NULLIF(LTRIM(RTRIM(sl.[CompteNom])), '') AS Nom,
                             CASE WHEN EXISTS (SELECT 1 FROM staging.ImportPlanComptable p
                                                 JOIN staging.CorrespondanceCompte cc ON cc.[CompanyGUID] = p.[CompanyGUID] AND cc.[SystemeSource] = p.[SystemeSource]
                                                                                     AND cc.[CleSource] = p.[CleSource]
                                                WHERE p.[Id] = sl.[CompteImportId] AND cc.[Action] = 'IGNORER') THEN 1 ELSE 0 END AS Ignore
                        FROM dbo.T061DocumentLine l
                        LEFT JOIN staging.DocumentImportLigne sl ON sl.[EnteteId] = d.EnteteId AND sl.[LigneNo] = l.[Ordre]
                       WHERE l.[DocumentId] = d.[Id] AND ISNULL(l.[Amount], 0) <> 0 AND l.[ProductId] IS NULL
                         AND ISNULL(l.[CompteComptable], '') = '' AND ISNULL(sl.[CompteCible], '') = ''
                       ORDER BY l.[Ordre]) k
         OUTER APPLY (SELECT TOP 1 1 AS Ok
                        FROM dbo.T112Periodes p JOIN dbo.T111Exercices e ON e.[id] = p.[exercice_id]
                       WHERE e.[CompanyGUID] = @CompanyGUID AND p.[mois] = MONTH(d.Jour)
                         AND d.Jour BETWEEN e.[date_debut] AND e.[date_fin]
                         AND p.[statut] = 'OUVERTE' AND e.[statut] = 'OUVERT') pe
         WHERE d.rn = 1
    ), c AS (
        SELECT q.*, CASE q.Cause WHEN 'AUTRE' THEN q.Motif WHEN 'PERIODE' THEN CONVERT(NCHAR(10), @Ouvert, 23)
                                 WHEN 'PRETE' THEN NULL ELSE q.CompteNom END AS Detail
          FROM q
    ), n AS (
        SELECT c.*, COUNT(*) OVER (PARTITION BY c.Cause, c.Detail) AS Nb,
               -- l'exemple le plus parlant : avec un tiers, puis le plus gros montant
               ROW_NUMBER() OVER (PARTITION BY c.Cause, c.Detail
                                  ORDER BY CASE WHEN c.TiersNom IS NULL THEN 1 ELSE 0 END, ABS(ISNULL(c.[Total], 0)) DESC, c.[Id]) AS rang
          FROM c
    )
    SELECT n.Cause, n.Detail, n.Nb, n.[Id] AS DocumentId, n.[DocumentTypeId], n.Numero, n.Jour, n.TiersNom, n.[Total], n.MontantLigne
      FROM n WHERE n.rang = 1 OR @Tous = 1   -- T541 : @Tous = 1, chaque document retenu
     ORDER BY CASE WHEN @Tous = 0 THEN CASE n.Cause WHEN 'PRETE' THEN 1 ELSE 0 END END,
              CASE WHEN @Tous = 0 THEN -n.Nb END,
              n.Jour, n.[DocumentTypeId], n.Numero, n.[Id];
END

GO
