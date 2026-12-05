-- ═════════════════════════════════════════════════════════════════════
-- T465 (2026-12-05) — Reprise de données : trois défauts des documents importés.
-- s0785CreerDocumentsDepuisImport :
--   * prix unitaire absent chez la source → déduit du montant (la fiche
--     recalculait Qté × 0 : lignes, sous-total et total affichés à 0) ;
--   * une ligne qui porte de la TPS/TVQ est Taxable, même si le code de taxe
--     de la source dit Exempt ou Détaxé.
-- s1075ReprendreOperationsImport : un remboursement (type « refund ») voyait
--   son écriture inversée, mais son document restait en positif ; il passe
--   en négatif (une seule fois).
-- La correction des données déjà importées est dans T466.
-- ═════════════════════════════════════════════════════════════════════
SET QUOTED_IDENTIFIER ON;
GO
CREATE OR ALTER PROCEDURE [dbo].[s0785CreerDocumentsDepuisImport]
    @CompanyGUID UNIQUEIDENTIFIER,
    @Ids         NVARCHAR(MAX),
    @UserId      INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    EXEC dbo.s0855ResoudreDocumentsImport @CompanyGUID = @CompanyGUID;

    DECLARE @Aptes TABLE ([Id] INT PRIMARY KEY);
    INSERT INTO @Aptes ([Id])
    SELECT d.[Id]
      FROM staging.DocumentImport d
     INNER JOIN (SELECT TRY_CONVERT(INT, LTRIM(RTRIM([value]))) AS [Id]
                   FROM STRING_SPLIT(@Ids, ',')) x ON x.[Id] = d.[Id]
     WHERE d.[CompanyGUID] = @CompanyGUID
       AND d.[DocumentId] IS NULL
       AND d.[Statut] = 'OK'
       AND d.[PartyGUID] IS NOT NULL
       AND (d.[Total] IS NULL
            OR ABS(ISNULL(d.[SousTotal], ISNULL(d.[Total], 0))
                   + ISNULL(d.[TPS], 0) + ISNULL(d.[TVQ], 0)
                   - d.[Total]) <= 0.01);

    DECLARE @TaxableId INT =
        (SELECT TOP 1 [Id] FROM dbo.T068TaxeStatus
          WHERE [CompanyGUID] = @CompanyGUID AND [TaxStatus] = 'TAXABLE' ORDER BY [Id]);
    DECLARE @ExemptId INT =
        (SELECT TOP 1 [Id] FROM dbo.T068TaxeStatus
          WHERE [CompanyGUID] = @CompanyGUID AND [TaxStatus] = 'EXEMPT' ORDER BY [Id]);
    -- Détaxé (taux 0 %, mais dans le champ de la taxe) : le code de la source
    -- le dit par son nom — « Détaxé », « Zero-rated » (T288). À défaut, Exempt.
    DECLARE @ZeroId INT = ISNULL(
        (SELECT TOP 1 [Id] FROM dbo.T068TaxeStatus
          WHERE [CompanyGUID] = @CompanyGUID AND [TaxStatus] = 'ZERO_RATED' ORDER BY [Id]), @ExemptId);

    BEGIN TRANSACTION;

    DECLARE @Crees TABLE ([EnteteId] INT, [DocumentId] INT);

    MERGE dbo.T060Document AS cible
    USING (
        SELECT d.[Id] AS [EnteteId], d.[CompanyGUID], d.[PartyGUID], d.[DocumentTypeId],
               d.[DateDocument], d.[DateEcheance], d.[Numero],
               ISNULL(d.[SousTotal], ISNULL(d.[Total], 0)) AS [SousTotal],
               ISNULL(d.[TPS], 0) AS [TPS],
               ISNULL(d.[TVQ], 0) AS [TVQ],
               ISNULL(d.[Total], 0) AS [Total],
               p.[Name], p.[DisplayName]
          FROM staging.DocumentImport d
         INNER JOIN @Aptes a ON a.[Id] = d.[Id]
          LEFT JOIN dbo.T050Party p ON p.[PartyGUID] = d.[PartyGUID]
    ) AS src ON 1 = 0
    WHEN NOT MATCHED THEN
        INSERT ([DocumentGUID], [CompanyGUID], [PartyGUID], [DocumentTypeId], [StatusId],
                [DocumentDate], [DueDate], [DocumentNumber],
                [SubTotal], [TPS], [TVQ], [Total],
                [Name], [DisplayName], [ComptabilisationStatus], [Created])
        VALUES (NEWID(), src.[CompanyGUID], src.[PartyGUID], src.[DocumentTypeId], 1,
                ISNULL(src.[DateDocument], GETDATE()), src.[DateEcheance], src.[Numero],
                src.[SousTotal], src.[TPS], src.[TVQ], src.[Total],
                src.[Name], src.[DisplayName], 'NON_COMPTABILISE', GETDATE())
    OUTPUT src.[EnteteId], INSERTED.[Id] INTO @Crees;

    INSERT INTO dbo.T061DocumentLine
        ([Created], [DocumentId], [ProductId], [Description], [Qty], [UnitPrice],
         [Amount], [TaxeStatus], [TPS], [TVQ], [CompteComptable], [Ordre], [Total])
    SELECT GETDATE(), c.[DocumentId], l.[ProductId], l.[Description],
           ISNULL(l.[Quantite], 1),
           -- T465 : sans prix unitaire chez la source, on le déduit du montant (sinon la
           -- fiche recalcule Qté × 0 et affiche une ligne, un sous-total et un total à 0).
           CASE WHEN ISNULL(l.[PrixUnitaire], 0) = 0 AND ISNULL(l.[Montant], 0) <> 0
                THEN CAST(l.[Montant] / NULLIF(ISNULL(l.[Quantite], 1), 0) AS DECIMAL(18,4))
                ELSE ISNULL(l.[PrixUnitaire], 0) END,
           ISNULL(l.[Montant], 0),
           -- Le statut de taxe de la ligne, d'après son code chez la source :
           -- taux > 0 → Taxable ; taux 0 nommé Détaxé / Zero-rated → Détaxé ;
           -- taux 0 autrement → Exempt ; sans code → Exempt (T288).
           -- T465 : une ligne qui porte de la TPS ou de la TVQ est taxable, quel que soit le code.
           CASE WHEN ISNULL(l.[TPS], 0) <> 0 OR ISNULL(l.[TVQ], 0) <> 0 THEN @TaxableId
                WHEN ISNULL(l.[TaxeCode], '') = '' THEN @ExemptId
                WHEN tx.[Id] IS NULL THEN @TaxableId
                WHEN ISNULL(tx.[TauxTPS], 0) + ISNULL(tx.[TauxTVQ], 0) + ISNULL(tx.[TauxAutre], 0) > 0 THEN @TaxableId
                WHEN tx.[Nom] LIKE N'%détax%' OR tx.[Nom] LIKE N'%detax%' OR tx.[Nom] LIKE N'%zero%' OR tx.[Code] LIKE N'%zero%' THEN @ZeroId
                ELSE @ExemptId END,
           ISNULL(l.[TPS], 0), ISNULL(l.[TVQ], 0),
           l.[CompteCible],
           l.[LigneNo],
           ISNULL(l.[Montant], 0)
      FROM staging.DocumentImportLigne l
     INNER JOIN @Crees c ON c.[EnteteId] = l.[EnteteId]
     OUTER APPLY (SELECT TOP 1 t.[Id], t.[Code], t.[Nom], t.[TauxTPS], t.[TauxTVQ], t.[TauxAutre]
                    FROM staging.TaxeImport t
                   WHERE t.[CompanyGUID] = @CompanyGUID
                     AND (t.[Code] = l.[TaxeCode] OR t.[ExterneId] = l.[TaxeCode])
                   ORDER BY t.[Id] DESC) tx
     ORDER BY l.[EnteteId], l.[LigneNo];

    UPDATE d
       SET d.[DocumentId]   = c.[DocumentId],
           d.[MigratedDate] = GETDATE(),
           d.[Statut]       = 'MIGRE',
           d.[Anomalie]     = NULL
      FROM staging.DocumentImport d
     INNER JOIN @Crees c ON c.[EnteteId] = d.[Id];

    COMMIT TRANSACTION;

    SELECT (SELECT COUNT(*) FROM @Crees) AS [NbCrees],
           (SELECT COUNT(*) FROM staging.DocumentImport d
             INNER JOIN (SELECT TRY_CONVERT(INT, LTRIM(RTRIM([value]))) AS [Id]
                           FROM STRING_SPLIT(@Ids, ',')) x ON x.[Id] = d.[Id]
             WHERE d.[CompanyGUID] = @CompanyGUID
               AND d.[DocumentId] IS NULL
               AND d.[PartyGUID] IS NULL) AS [NbSansTiers],
           (SELECT COUNT(*) FROM staging.DocumentImport d
             INNER JOIN (SELECT TRY_CONVERT(INT, LTRIM(RTRIM([value]))) AS [Id]
                           FROM STRING_SPLIT(@Ids, ',')) x ON x.[Id] = d.[Id]
             WHERE d.[CompanyGUID] = @CompanyGUID
               AND d.[DocumentId] IS NULL
               AND d.[PartyGUID] IS NOT NULL
               AND d.[Statut] <> 'OK') AS [NbEcartes],
           (SELECT COUNT(*) FROM staging.DocumentImport d
             INNER JOIN (SELECT TRY_CONVERT(INT, LTRIM(RTRIM([value]))) AS [Id]
                           FROM STRING_SPLIT(@Ids, ',')) x ON x.[Id] = d.[Id]
             WHERE d.[CompanyGUID] = @CompanyGUID
               AND d.[DocumentId] IS NULL
               AND d.[Statut] = 'OK'
               AND d.[PartyGUID] IS NOT NULL
               AND d.[Total] IS NOT NULL
               AND ABS(ISNULL(d.[SousTotal], ISNULL(d.[Total], 0))
                       + ISNULL(d.[TPS], 0) + ISNULL(d.[TVQ], 0)
                       - d.[Total]) > 0.01) AS [NbDesequilibres];
END

GO

CREATE OR ALTER PROCEDURE dbo.s1075ReprendreOperationsImport
    @CompanyGUID UNIQUEIDENTIFIER,
    @UserId      INT = NULL,
    @Compter     BIT = 0
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @c UNIQUEIDENTIFIER = @CompanyGUID;
    DECLARE @Systeme VARCHAR(20) = 'QBO-GL';

    -- Le compte décidé de chaque compte de la source, par nom
    DECLARE @run INT = (SELECT MAX(RunId) FROM staging.ConnecteurDonnee WHERE CompanyGUID = @c AND Ressource = 'ledger-accounts');
    DECLARE @comptes TABLE (ExterneId NVARCHAR(100) PRIMARY KEY, Nom NVARCHAR(400), PlanId INT);
    INSERT INTO @comptes (ExterneId, Nom)
    SELECT x.id, MAX(x.nom)
      FROM (SELECT JSON_VALUE(cd.[Json], '$.id') AS id, JSON_VALUE(cd.[Json], '$.name') AS nom
              FROM staging.ConnecteurDonnee cd
             WHERE cd.CompanyGUID = @c AND cd.Ressource = 'ledger-accounts' AND cd.RunId = @run) x
     WHERE x.id IS NOT NULL
     GROUP BY x.id;

    DECLARE @decide TABLE (Cle NVARCHAR(400) PRIMARY KEY, PlanId INT);
    ;WITH f AS (
        SELECT x.[Compte], x.[ImportId], v.Cle
          FROM dbo.f1028CompteDecide(@c) x
         CROSS APPLY (VALUES (x.[CleSource]), (x.[NomCle]), (x.[NomCompletCle])) v(Cle)
         WHERE x.[Compte] IS NOT NULL AND v.Cle IS NOT NULL),
    r AS (SELECT Cle, [Compte], ROW_NUMBER() OVER (PARTITION BY Cle ORDER BY [ImportId] DESC) AS rn FROM f)
    INSERT INTO @decide (Cle, PlanId)
    SELECT r.Cle, (SELECT TOP 1 p.Id FROM dbo.T121PlanComptable p WHERE p.CompanyGUID = @c AND p.Compte = r.[Compte] AND p.Actif = 1 ORDER BY p.Id)
      FROM r WHERE r.rn = 1;

    UPDATE k SET k.PlanId = d.PlanId FROM @comptes k JOIN @decide d ON d.Cle = UPPER(LTRIM(RTRIM(k.Nom)));

    -- ── 1. Dépenses : compte payeur de la source, remboursements inversés ──────
    DECLARE @dep TABLE (EcrituresId INT PRIMARY KEY, ExterneId NVARCHAR(100), Remb BIT, BanqueId INT);
    INSERT INTO @dep (EcrituresId, ExterneId, Remb, BanqueId)
    SELECT e.Id, MAX(d.ExterneId),
           MAX(CASE WHEN JSON_VALUE(cd.[Json], '$.type') = 'refund' THEN 1 ELSE 0 END),
           MAX(k.PlanId)
      FROM staging.DocumentImport d
      JOIN staging.ConnecteurDonnee cd ON cd.RunId = d.RunId AND cd.Ressource = 'expenses' AND cd.ExterneId = d.ExterneId
      JOIN dbo.T137DocumentEcriture de ON de.DocumentId = d.DocumentId
      JOIN dbo.T135Ecritures e ON e.Id = de.EcrituresId
      LEFT JOIN @comptes k ON k.ExterneId = JSON_VALUE(cd.[Json], '$.account.id')
     WHERE d.CompanyGUID = @c AND d.DocumentTypeId = 6 AND d.DocumentId IS NOT NULL
       AND e.CompanyGUID = @c AND e.Statut = 'VALIDEE' AND ISNULL(e.SourceType, '') <> 'REGLEMENT'
       AND e.SourceSysteme IS NULL
     GROUP BY e.Id;

    -- ── 2. Opérations du grand livre ─────────────────────────────────────────
    DECLARE @types TABLE (Nom NVARCHAR(100) PRIMARY KEY, Journal VARCHAR(20));
    INSERT INTO @types VALUES
        (N'Écriture de journal', 'OD'), (N'Journal Entry', 'OD'),
        (N'Dépôt', 'BANQUE'), (N'Deposit', 'BANQUE'),
        (N'Virement', 'BANQUE'), (N'Transfer', 'BANQUE'),
        (N'Paiement par carte de crédit', 'BANQUE'), (N'Credit Card Payment', 'BANQUE'),
        (N'Paiement de la taxe de vente', 'BANQUE'), (N'Sales Tax Payment', 'BANQUE'),
        (N'Chèque de paie', 'PAIE'), (N'Paycheck', 'PAIE');

    DECLARE @runGl INT = (SELECT MAX(RunId) FROM staging.ConnecteurDonnee WHERE CompanyGUID = @c AND Ressource = 'general-ledger');
    DECLARE @gl TABLE (Rid INT IDENTITY PRIMARY KEY, Cle NVARCHAR(100), TypeOp NVARCHAR(100), DateOp DATE, Numero NVARCHAR(200),
                       Compte NVARCHAR(400), PlanId INT, Libelle NVARCHAR(1000), Montant DECIMAL(18,2), Ordre INT);
    INSERT INTO @gl (Cle, TypeOp, DateOp, Numero, Compte, PlanId, Libelle, Montant, Ordre)
    SELECT LEFT(j.[type] + N'|' + j.[date] + N'|' + ISNULL(j.numero, N''), 100), j.[type], TRY_CAST(j.[date] AS DATE), NULLIF(j.numero, N''),
           j.compte, dc.PlanId,
           COALESCE(NULLIF(j.memo, N''), NULLIF(j.tiers, N''), j.[type] + ISNULL(N' ' + NULLIF(j.numero, N''), N'')),
           ISNULL(TRY_CAST(NULLIF(j.debit, N'') AS DECIMAL(18,2)), 0) - ISNULL(TRY_CAST(NULLIF(j.credit, N'') AS DECIMAL(18,2)), 0),
           ISNULL(j.compte_ordre, 0) * 100000 + ISNULL(j.ligne_ordre, 0)
      FROM staging.ConnecteurDonnee cd
     CROSS APPLY OPENJSON(cd.[Json]) WITH ([type] NVARCHAR(100) '$.type', [date] NVARCHAR(30) '$.date', numero NVARCHAR(200) '$.numero',
                                          compte NVARCHAR(400) '$.compte', memo NVARCHAR(1000) '$.memo', tiers NVARCHAR(400) '$.tiers',
                                          debit NVARCHAR(40) '$.debit', credit NVARCHAR(40) '$.credit',
                                          compte_ordre INT '$.compte_ordre', ligne_ordre INT '$.ligne_ordre') j
      LEFT JOIN @decide dc ON dc.Cle = UPPER(LTRIM(RTRIM(j.compte)))
     WHERE cd.CompanyGUID = @c AND cd.Ressource = 'general-ledger' AND cd.RunId = @runGl
       AND j.[type] IN (SELECT Nom FROM @types);
    DELETE FROM @gl WHERE Montant = 0;

    DECLARE @g TABLE (Cle NVARCHAR(100) PRIMARY KEY, TypeOp NVARCHAR(100), DateOp DATE, Numero NVARCHAR(200), Journal VARCHAR(20), Deja BIT);
    INSERT INTO @g (Cle, TypeOp, DateOp, Numero, Journal, Deja)
    SELECT x.Cle, MAX(x.TypeOp), MAX(x.DateOp), MAX(x.Numero), MAX(t.Journal),
           CASE WHEN EXISTS (SELECT 1 FROM dbo.T135Ecritures e WHERE e.CompanyGUID = @c AND e.SourceSysteme = @Systeme
                                AND e.SourceExterneId = x.Cle AND ISNULL(e.Statut, '') <> 'EXTOURNEE') THEN 1 ELSE 0 END
      FROM @gl x JOIN @types t ON t.Nom = x.TypeOp
     GROUP BY x.Cle;

    IF @Compter = 1
    BEGIN
        SELECT (SELECT COUNT(*) FROM @dep WHERE BanqueId IS NOT NULL) AS NbDepensesACorriger,
               0 AS NbCrees, (SELECT COUNT(*) FROM @g WHERE Deja = 1) AS NbDejaReprises, 0 AS NbEchecs,
               (SELECT COUNT(*) FROM @g WHERE Deja = 0) AS NbRestants;
        RETURN;
    END

    -- 1. Les dépenses, en une fois
    DECLARE @nbDep INT = 0;
    BEGIN TRY
        BEGIN TRANSACTION;
        UPDATE l SET l.PlanComptableId = x.BanqueId
          FROM dbo.T136LignesEcriture l
          JOIN @dep x ON x.EcrituresId = l.EcrituresId
          JOIN dbo.T121PlanComptable p ON p.Id = l.PlanComptableId
         WHERE x.BanqueId IS NOT NULL AND p.Compte = '1010';
        UPDATE l SET l.MontantDebit = l.MontantCredit, l.MontantCredit = l.MontantDebit
          FROM dbo.T136LignesEcriture l
          JOIN @dep x ON x.EcrituresId = l.EcrituresId
         WHERE x.BanqueId IS NOT NULL AND x.Remb = 1;
        -- T465 : le document d'un remboursement passe aussi en négatif (l'écriture
        -- vient d'être inversée) ; une seule fois (Total > 0).
        UPDATE l SET l.Amount = -ABS(l.Amount), l.UnitPrice = -ABS(l.UnitPrice),
                     l.TPS = -ABS(l.TPS), l.TVQ = -ABS(l.TVQ), l.Total = -ABS(l.Total)
          FROM dbo.T061DocumentLine l
          JOIN dbo.T060Document t ON t.Id = l.DocumentId
          JOIN dbo.T137DocumentEcriture de ON de.DocumentId = t.Id
          JOIN @dep x ON x.EcrituresId = de.EcrituresId
         WHERE x.BanqueId IS NOT NULL AND x.Remb = 1 AND t.Total > 0;
        UPDATE t SET t.SubTotal = -ABS(t.SubTotal), t.TPS = -ABS(t.TPS), t.TVQ = -ABS(t.TVQ), t.Total = -ABS(t.Total)
          FROM dbo.T060Document t
          JOIN dbo.T137DocumentEcriture de ON de.DocumentId = t.Id
          JOIN @dep x ON x.EcrituresId = de.EcrituresId
         WHERE x.BanqueId IS NOT NULL AND x.Remb = 1 AND t.Total > 0;
        UPDATE e SET e.SourceSysteme = 'QBO', e.SourceExterneId = LEFT(N'expense:' + ISNULL(x.ExterneId, N''), 100)
          FROM dbo.T135Ecritures e JOIN @dep x ON x.EcrituresId = e.Id
         WHERE x.BanqueId IS NOT NULL;
        SET @nbDep = @@ROWCOUNT;
        COMMIT;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK;
        SET @nbDep = 0;
    END CATCH

    -- 2. Les opérations, une transaction chacune
    DECLARE @Refus TABLE (Operation NVARCHAR(300), Motif NVARCHAR(1000));
    DECLARE @ok INT = 0;
    DECLARE @cle NVARCHAR(100), @type NVARCHAR(100), @date DATE, @num NVARCHAR(200), @jt VARCHAR(20);
    DECLARE cur CURSOR LOCAL FAST_FORWARD FOR
        SELECT Cle, TypeOp, DateOp, Numero, Journal FROM @g WHERE Deja = 0 ORDER BY DateOp, Cle;
    OPEN cur;
    FETCH NEXT FROM cur INTO @cle, @type, @date, @num, @jt;
    WHILE @@FETCH_STATUS = 0
    BEGIN
        DECLARE @nomOp NVARCHAR(300) = @type + ISNULL(N' ' + @num, N'') + N' du ' + ISNULL(CONVERT(NVARCHAR(10), @date, 23), N'?');
        BEGIN TRY
            IF @date IS NULL THROW 51200, N'Opération sans date.', 1;
            DECLARE @journal INT = (SELECT TOP 1 Id FROM dbo.T130Journaux WHERE [Type] = @jt AND Actif = 1
                                      AND (CompanyGUID = @c OR CompanyGUID IS NULL)
                                    ORDER BY CASE WHEN CompanyGUID = @c THEN 0 ELSE 1 END);
            IF @journal IS NULL
            BEGIN
                DECLARE @m0 NVARCHAR(200) = N'Aucun journal ' + @jt + N' actif.';
                THROW 51201, @m0, 1;
            END
            DECLARE @manque NVARCHAR(400) = (SELECT TOP 1 Compte FROM @gl WHERE Cle = @cle AND PlanId IS NULL);
            IF @manque IS NOT NULL
            BEGIN
                DECLARE @m1 NVARCHAR(600) = N'Le compte « ' + @manque + N' » n''a pas de compte décidé au plan comptable.';
                THROW 51202, @m1, 1;
            END
            IF (SELECT SUM(Montant) FROM @gl WHERE Cle = @cle) <> 0 THROW 51203, N'L''opération ne balance pas dans le grand livre de la source.', 1;
            DECLARE @periode INT = (SELECT TOP 1 pe.id FROM dbo.T112Periodes pe JOIN dbo.T111Exercices ex ON ex.id = pe.exercice_id
                                     WHERE pe.CompanyGUID = @c AND pe.mois = MONTH(@date) AND ex.annee = YEAR(@date)
                                       AND pe.statut = 'OUVERTE' AND ex.statut = 'OUVERT');
            IF @periode IS NULL
            BEGIN
                DECLARE @m2 NVARCHAR(200) = N'Aucune période ouverte au ' + CONVERT(NVARCHAR(10), @date, 23) + N'.';
                THROW 51204, @m2, 1;
            END

            BEGIN TRANSACTION;
            DECLARE @lib NVARCHAR(250) = LEFT(@type + ISNULL(N' ' + @num, N'') + ISNULL(N' — ' + (SELECT TOP 1 Libelle FROM @gl WHERE Cle = @cle ORDER BY Ordre), N''), 250);
            INSERT INTO dbo.T135Ecritures (EcrituresGUID, CompanyGUID, JournauxId, PeriodeId, PartyId, DateEcriture, NumeroPiece, Libelle,
                                           Statut, SourceType, SourceId, Created, CreatedBy, SourceSysteme, SourceExterneId)
            VALUES (NEWID(), @c, @journal, @periode, NULL, @date,
                    LEFT(ISNULL(@num, N'QBO-' + CONVERT(NVARCHAR(8), @date, 112)), 50), @lib,
                    'BROUILLON', 'MANUEL', NULL, GETDATE(), @UserId, @Systeme, @cle);
            DECLARE @ecr INT = SCOPE_IDENTITY();
            INSERT INTO dbo.T136LignesEcriture (LignesEcritureGUID, EcrituresId, PlanComptableId, PartyId, Libelle, MontantDebit, MontantCredit, Ordre, Created, CreatedBy)
            SELECT NEWID(), @ecr, x.PlanId, NULL, LEFT(x.Libelle, 250),
                   CASE WHEN x.Montant > 0 THEN x.Montant ELSE 0 END,
                   CASE WHEN x.Montant < 0 THEN -x.Montant ELSE 0 END,
                   ROW_NUMBER() OVER (ORDER BY x.Ordre, x.Rid), GETDATE(), @UserId
              FROM @gl x WHERE x.Cle = @cle;
            UPDATE dbo.T135Ecritures SET Statut = 'VALIDEE', ValidatedAt = GETDATE(), ValidatedBy = @UserId WHERE Id = @ecr;
            COMMIT;
            SET @ok += 1;
        END TRY
        BEGIN CATCH
            IF @@TRANCOUNT > 0 ROLLBACK;
            INSERT INTO @Refus VALUES (@nomOp, ERROR_MESSAGE());
        END CATCH
        FETCH NEXT FROM cur INTO @cle, @type, @date, @num, @jt;
    END
    CLOSE cur; DEALLOCATE cur;

    SELECT Operation, Motif FROM @Refus;
    SELECT @nbDep AS NbDepensesCorrigees, @ok AS NbCrees, (SELECT COUNT(*) FROM @g WHERE Deja = 1) AS NbDejaReprises,
           (SELECT COUNT(*) FROM @Refus) AS NbEchecs,
           (SELECT COUNT(*) FROM @g WHERE Deja = 0) - @ok AS NbRestants;
END

GO
