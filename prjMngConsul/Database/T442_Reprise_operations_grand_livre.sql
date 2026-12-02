-- =============================================================================
-- T442 — Reprise des autres opérations du grand livre de la source
--
-- Demande du 2026-12-02 (Gazon Charbonneau) : après les factures (T439/T440) et
-- les paiements (T441), la balance reste loin de QuickBooks sur les banques, les
-- avances, la main-d'œuvre, les taxes : il manque les opérations que la reprise
-- ne lisait pas — dépôts, écritures de journal, paiements de cartes de crédit,
-- paiements de taxes, virements. Elles sont toutes dans le grand livre détaillé
-- (staging.ConnecteurDonnee, ressource « general-ledger »), compte par compte.
--
-- s1075ReprendreOperationsImport @CompanyGUID, @UserId, @Compter
--   1. Dépenses déjà comptabilisées : sp_ComptabiliserDocument les paie toutes par
--      1010. Le compte payeur réel est celui de la source (expenses.account.id →
--      ledger-accounts → compte décidé, f1028) : la ligne 1010 y est reportée. Un
--      remboursement de carte (expenses.type = refund) avait été repris comme une
--      dépense : ses débits et crédits sont inversés. L'écriture est alors marquée
--      (SourceSysteme 'QBO', SourceExterneId 'expense:<id>') pour ne pas être
--      corrigée deux fois.
--   2. Opérations du grand livre des types que rien d'autre ne reprend (dépôt,
--      écriture de journal, virement, paiement de carte de crédit, paiement de la
--      taxe de vente, chèque de paie — libellés français et anglais de QuickBooks) :
--      une opération = les lignes de même type, date et numéro ; UNE écriture
--      VALIDÉE (journal OD pour une écriture de journal, PAIE pour la paie,
--      BANQUE sinon), une ligne par ligne du grand livre, au compte décidé pour son
--      nom. Refusée si un compte n'a pas de correspondance, si elle ne balance
--      pas ou si sa période n'est pas ouverte.
--   Idempotent : T135Ecritures.SourceSysteme 'QBO-GL' + SourceExterneId
--   (type|date|numéro). Jeux rendus : refus (Operation, Motif), puis bilan
--   (NbDepensesCorrigees, NbCrees, NbDejaReprises, NbEchecs, NbRestants).
--
-- s1027RecommencerReprise : retire aussi ces opérations.
-- =============================================================================
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF COL_LENGTH('dbo.T135Ecritures', 'SourceExterneId') IS NULL
    ALTER TABLE dbo.T135Ecritures ADD [SourceExterneId] NVARCHAR(100) NULL, [SourceSysteme] VARCHAR(20) NULL;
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

-- s1027 (T442) : retire aussi les opérations du grand livre de la reprise.
-- s1027 (T441) : retire d'abord les règlements de la reprise.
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

    -- ── 0. Règlements de la reprise (T441) ──────────────────────────────────
    -- Les paiements de la source repris par s1074 (SourceExterneId) : leur
    -- écriture, leurs imputations ; les factures qu'ils soldaient redeviennent dues.
    DECLARE @reglReprise TABLE (Id INT PRIMARY KEY, EcrituresId INT);
    INSERT INTO @reglReprise SELECT [Id], [EcrituresId] FROM dbo.T140Reglement
     WHERE [CompanyGUID] = @c AND [SourceExterneId] IS NOT NULL;
    UPDATE t SET t.[StatusId] = 2
      FROM dbo.T060Document t
     WHERE t.[CompanyGUID] = @c AND t.[StatusId] = 3
       AND t.[Id] IN (SELECT rd.[DocumentId] FROM dbo.T141ReglementDocument rd JOIN @reglReprise r ON r.Id = rd.[ReglementId]);
    UPDATE dbo.T142ReleveBancaire SET [ReglementId] = NULL WHERE [ReglementId] IN (SELECT Id FROM @reglReprise);
    DELETE FROM dbo.T208ReleveLien WHERE [EcrituresId] IN (SELECT EcrituresId FROM @reglReprise);
    DELETE FROM dbo.T137DocumentEcriture WHERE [EcrituresId] IN (SELECT EcrituresId FROM @reglReprise);
    DELETE FROM dbo.T141ReglementDocument WHERE [ReglementId] IN (SELECT Id FROM @reglReprise);
    DELETE FROM dbo.T140Reglement WHERE [Id] IN (SELECT Id FROM @reglReprise);
    UPDATE dbo.T135Ecritures SET [EcritureOrigId] = NULL WHERE [EcritureOrigId] IN (SELECT EcrituresId FROM @reglReprise);
    DELETE FROM dbo.T136LignesEcriture WHERE [EcrituresId] IN (SELECT EcrituresId FROM @reglReprise);
    DELETE FROM dbo.T135Ecritures WHERE [Id] IN (SELECT EcrituresId FROM @reglReprise);
    INSERT INTO @n VALUES (N'Règlements de la reprise', (SELECT COUNT(*) FROM @reglReprise));

    -- ── 0b. Opérations du grand livre de la reprise (T442) ───────────────────
    DECLARE @opReprise TABLE (Id INT PRIMARY KEY);
    INSERT INTO @opReprise SELECT [Id] FROM dbo.T135Ecritures WHERE [CompanyGUID] = @c AND [SourceSysteme] = 'QBO-GL';
    DELETE FROM dbo.T208ReleveLien WHERE [EcrituresId] IN (SELECT Id FROM @opReprise);
    UPDATE dbo.T135Ecritures SET [EcritureOrigId] = NULL WHERE [EcritureOrigId] IN (SELECT Id FROM @opReprise);
    DELETE FROM dbo.T136LignesEcriture WHERE [EcrituresId] IN (SELECT Id FROM @opReprise);
    DELETE FROM dbo.T135Ecritures WHERE [Id] IN (SELECT Id FROM @opReprise);
    INSERT INTO @n VALUES (N'Opérations du grand livre de la reprise', (SELECT COUNT(*) FROM @opReprise));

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

-- -----------------------------------------------------------------------------
-- s1076RouvrirFauxDoublonsImport @CompanyGUID
--   Avant T439, s0781 jugeait un doublon sur le numéro : QuickBooks numérote les
--   dépenses avec leur libellé bancaire, et 220 dépenses distinctes de Gazon
--   Charbonneau (363 861,58 $, dont la main-d'œuvre) étaient écartées comme
--   « doublons ». Rouvre (Statut OK) les pièces DOUBLON_FICHIER dont l'identifiant
--   de la source n'apparaît dans aucune autre pièce de la même extraction.
--   Appelée par l'assistant avant de créer les documents prêts.
-- -----------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE dbo.s1076RouvrirFauxDoublonsImport
    @CompanyGUID UNIQUEIDENTIFIER
AS
BEGIN
    SET NOCOUNT ON;
    UPDATE d
       SET d.[Statut] = 'OK', d.[Anomalie] = NULL
      FROM staging.DocumentImport d
     WHERE d.[CompanyGUID] = @CompanyGUID
       AND d.[Statut] = 'DOUBLON_FICHIER'
       AND d.[DocumentId] IS NULL
       AND ISNULL(d.[ExterneId], '') <> ''
       AND NOT EXISTS (SELECT 1 FROM staging.DocumentImport y
                        WHERE y.[CompanyGUID] = d.[CompanyGUID] AND y.[RunId] = d.[RunId]
                          AND y.[DocumentTypeId] = d.[DocumentTypeId] AND y.[ExterneId] = d.[ExterneId]
                          AND y.[Id] <> d.[Id]);
    SELECT @@ROWCOUNT AS NbRouverts;
END
GO

-- s0781 (T442) : « déjà en comptabilité » se juge d'abord sur l'identifiant de la source.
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
     -- T442 : le document créé depuis le même identifiant de la source d'abord ;
     -- sinon le même numéro, sauf si ce document vient d'une AUTRE pièce de la
     -- source (QuickBooks numérote les dépenses avec leur libellé bancaire : deux
     -- dépenses distinctes partagent souvent le même « numéro »).
     CROSS APPLY (SELECT TOP 1 t0.[Id]
                    FROM dbo.T060Document t0
                   WHERE t0.[CompanyGUID] = d.[CompanyGUID]
                     AND t0.[DocumentTypeId] = d.[DocumentTypeId]
                     AND (   (ISNULL(d.[ExterneId], '') <> ''
                              AND EXISTS (SELECT 1 FROM staging.DocumentImport p
                                           WHERE p.[CompanyGUID] = d.[CompanyGUID] AND p.[DocumentTypeId] = d.[DocumentTypeId]
                                             AND p.[DocumentId] = t0.[Id] AND p.[ExterneId] = d.[ExterneId] AND p.[Id] <> d.[Id]))
                          OR (t0.[DocumentNumber] = d.[Numero]
                              AND NOT EXISTS (SELECT 1 FROM staging.DocumentImport p
                                               WHERE p.[CompanyGUID] = d.[CompanyGUID] AND p.[DocumentTypeId] = d.[DocumentTypeId]
                                                 AND p.[DocumentId] = t0.[Id] AND ISNULL(p.[ExterneId], '') <> ''
                                                 AND p.[ExterneId] <> ISNULL(d.[ExterneId], ''))))
                   ORDER BY CASE WHEN t0.[DocumentNumber] = d.[Numero] THEN 1 ELSE 0 END, t0.[Id]) t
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
