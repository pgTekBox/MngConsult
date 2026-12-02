-- =============================================================================
-- T446 : la reprise laisse en brouillon les documents datés après la fin de
--   l'exercice. Chez Gazon Charbonneau, deux factures clients de 2027 (1202,
--   1203) ne pouvaient pas être comptabilisées et bloquaient la carte 4
--   « Factures clients et fournisseurs » de l'Importation 2.
-- =============================================================================
SET QUOTED_IDENTIFIER ON;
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

    IF @Compter = 1
    BEGIN
        SELECT 0 AS NbComptabilises, 0 AS NbEchecs, (SELECT COUNT(*) FROM @docs) AS NbRestants,
               @apres AS NbApresFin, @Fin AS FinExercice;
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
           (SELECT COUNT(*) FROM @Refus) AS NbRestants,
           @apres AS NbApresFin, @Fin AS FinExercice;
END
GO
