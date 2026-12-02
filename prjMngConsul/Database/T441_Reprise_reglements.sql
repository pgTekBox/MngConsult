-- =============================================================================
-- T441 — Reprise des règlements (encaissements et paiements fournisseurs)
--
-- Demande du 2026-12-02 (Gazon Charbonneau) : la balance reste loin de QuickBooks
-- parce que les factures comptabilisées par la reprise restent dues — 162
-- encaissements (828 317,63 $) et 7 paiements fournisseurs attendent en
-- préparation (staging.PaiementImport + PaiementImportAffectation).
--
-- s1074ReprendreReglementsImport @CompanyGUID, @UserId, @Compter
--   Un paiement de la source = UN règlement T140 (Sens ENCAISSEMENT/DECAISSEMENT),
--   ses imputations T141 sur les factures de la reprise déjà comptabilisées, et
--   UNE écriture VALIDÉE au journal BANQUE :
--     encaissement : compte de dépôt (débit, total) / 1100 clients (crédit, par facture)
--     paiement     : 2000 fournisseurs (débit, par facture) / compte payeur (crédit, total)
--   (1100 et 2000 : les comptes de sp_ComptabiliserDocument. sp_PayerFactureFournisseur
--   débite 2100 et ne solderait pas les fournisseurs : il n'est pas utilisé ici.)
--   Le compte de dépôt est celui de la source (account.id → ledger-accounts →
--   compte décidé au plan, f1028). L'argent reçu se répartit sur les factures dans
--   l'ordre de la source, sans dépasser le reste dû ; une note de crédit appliquée
--   dans le même paiement réduit donc l'argent, pas la facture (elle est déjà
--   comptabilisée de son côté). Ce qui reste (acompte, non imputé) va au compte du
--   tiers sans facture. Facture soldée → StatusId 3 (Paid).
--   Idempotent : T140Reglement.SourceExterneId (+ SourceSysteme) — un paiement déjà
--   repris ne l'est pas deux fois, même après une nouvelle extraction.
--   Un paiement à 0 $ (QuickBooks en crée pour lier un crédit à une facture) est ignoré.
--   Refus → staging.PaiementImport.Anomalie « Règlement : … ».
--   Jeux rendus : refus (PaiementId, Reference, Motif), puis bilan
--   (NbCrees, NbDejaRepris, NbIgnores, NbEchecs, NbRestants).
--
-- s1027RecommencerReprise : retire aussi les règlements de la reprise.
-- =============================================================================
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF COL_LENGTH('dbo.T140Reglement', 'SourceExterneId') IS NULL
    ALTER TABLE dbo.T140Reglement ADD [SourceExterneId] NVARCHAR(100) NULL, [SourceSysteme] VARCHAR(20) NULL;
GO

CREATE OR ALTER PROCEDURE dbo.s1074ReprendreReglementsImport
    @CompanyGUID UNIQUEIDENTIFIER,
    @UserId      INT = NULL,
    @Compter     BIT = 0
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @c UNIQUEIDENTIFIER = @CompanyGUID;
    DECLARE @Systeme VARCHAR(20) = 'QBO';

    -- Le compte de chaque identifiant de compte de la source : le plan lu
    -- (ledger-accounts, dernière extraction) puis le compte décidé au plan.
    DECLARE @run INT = (SELECT MAX(RunId) FROM staging.ConnecteurDonnee WHERE CompanyGUID = @c AND Ressource = 'ledger-accounts');
    DECLARE @comptes TABLE (ExterneId NVARCHAR(100) PRIMARY KEY, Nom NVARCHAR(400), Compte VARCHAR(20));
    INSERT INTO @comptes (ExterneId, Nom)
    SELECT x.id, MAX(x.nom)
      FROM (SELECT JSON_VALUE(cd.[Json], '$.id') AS id, JSON_VALUE(cd.[Json], '$.name') AS nom
              FROM staging.ConnecteurDonnee cd
             WHERE cd.CompanyGUID = @c AND cd.Ressource = 'ledger-accounts' AND cd.RunId = @run) x
     WHERE x.id IS NOT NULL
     GROUP BY x.id;
    UPDATE k SET k.Compte = f.Compte
      FROM @comptes k
     CROSS APPLY (SELECT TOP 1 x.[Compte] FROM dbo.f1028CompteDecide(@c) x
                   WHERE x.[Compte] IS NOT NULL
                     AND UPPER(LTRIM(RTRIM(k.Nom))) IN (x.[CleSource], x.[NomCle], x.[NomCompletCle])
                   ORDER BY x.[ImportId] DESC) f;

    -- Les paiements à reprendre
    DECLARE @p TABLE (Id INT PRIMARY KEY, Sens VARCHAR(20), ExterneId NVARCHAR(100), Montant DECIMAL(18,2),
                      Deja BIT, Ignore BIT);
    INSERT INTO @p (Id, Sens, ExterneId, Montant, Deja, Ignore)
    SELECT p.Id, CASE p.Sens WHEN 'Encaissement' THEN 'ENCAISSEMENT' ELSE 'DECAISSEMENT' END,
           NULLIF(p.ExterneId, ''), ISNULL(p.Montant, 0),
           CASE WHEN EXISTS (SELECT 1 FROM dbo.T140Reglement r
                              WHERE r.CompanyGUID = @c AND r.SourceSysteme = @Systeme AND r.SourceExterneId = p.ExterneId
                                AND r.Sens = CASE p.Sens WHEN 'Encaissement' THEN 'ENCAISSEMENT' ELSE 'DECAISSEMENT' END
                                AND r.Statut <> 'ANNULE') THEN 1 ELSE 0 END,
           CASE WHEN ISNULL(p.Montant, 0) <= 0 THEN 1 ELSE 0 END
      FROM staging.PaiementImport p
     WHERE p.CompanyGUID = @c AND p.Sens IN ('Encaissement', 'Decaissement') AND p.Statut = 'OK';

    IF @Compter = 1
    BEGIN
        SELECT 0 AS NbCrees, (SELECT COUNT(*) FROM @p WHERE Deja = 1) AS NbDejaRepris,
               (SELECT COUNT(*) FROM @p WHERE Ignore = 1 AND Deja = 0) AS NbIgnores, 0 AS NbEchecs,
               (SELECT COUNT(*) FROM @p WHERE Deja = 0 AND Ignore = 0) AS NbRestants;
        RETURN;
    END

    DECLARE @Refus TABLE (PaiementId INT, Reference NVARCHAR(200), Motif NVARCHAR(1000));
    DECLARE @ok INT = 0;
    DECLARE @Clients INT = (SELECT TOP 1 Id FROM dbo.T121PlanComptable WHERE CompanyGUID = @c AND Compte = '1100' AND Actif = 1 ORDER BY Id);
    DECLARE @Fourn   INT = (SELECT TOP 1 Id FROM dbo.T121PlanComptable WHERE CompanyGUID = @c AND Compte = '2000' AND Actif = 1 ORDER BY Id);
    DECLARE @Journal INT = (SELECT TOP 1 Id FROM dbo.T130Journaux WHERE [Type] = 'BANQUE' AND Actif = 1
                              AND (CompanyGUID = @c OR CompanyGUID IS NULL)
                            ORDER BY CASE WHEN CompanyGUID = @c THEN 0 ELSE 1 END);

    DECLARE @id INT, @sens VARCHAR(20), @ext NVARCHAR(100), @montant DECIMAL(18,2);
    DECLARE cur CURSOR LOCAL FAST_FORWARD FOR
        SELECT x.Id, x.Sens, x.ExterneId, x.Montant
          FROM @p x JOIN staging.PaiementImport p ON p.Id = x.Id
         WHERE x.Deja = 0 AND x.Ignore = 0
         ORDER BY p.DatePaiement, x.Id;
    OPEN cur;
    FETCH NEXT FROM cur INTO @id, @sens, @ext, @montant;
    WHILE @@FETCH_STATUS = 0
    BEGIN
        DECLARE @ref NVARCHAR(200) = NULL, @date DATE = NULL, @partyGuid UNIQUEIDENTIFIER = NULL, @mode NVARCHAR(100) = NULL,
                @compteExt NVARCHAR(100) = NULL;
        SELECT @ref = p.Reference, @date = p.DatePaiement, @partyGuid = p.PartyGUID, @mode = p.ModePaiementNom,
               @compteExt = NULLIF(p.CompteExterneId, '')
          FROM staging.PaiementImport p WHERE p.Id = @id;
        BEGIN TRY
            IF @ext IS NULL THROW 51100, N'Paiement sans identifiant de la source : impossible de garantir qu''il ne sera pas repris deux fois.', 1;
            IF @date IS NULL THROW 51101, N'Paiement sans date.', 1;
            IF @Journal IS NULL THROW 51102, N'Aucun journal BANQUE actif.', 1;
            DECLARE @tiersCompte INT = CASE @sens WHEN 'ENCAISSEMENT' THEN @Clients ELSE @Fourn END;
            IF @tiersCompte IS NULL THROW 51103, N'Compte 1100 (clients) ou 2000 (fournisseurs) absent du plan.', 1;

            DECLARE @banque VARCHAR(20) = (SELECT Compte FROM @comptes WHERE ExterneId = @compteExt);
            DECLARE @banqueId INT = (SELECT TOP 1 Id FROM dbo.T121PlanComptable WHERE CompanyGUID = @c AND Compte = @banque AND Actif = 1 ORDER BY Id);
            IF @banqueId IS NULL
            BEGIN
                DECLARE @m1 NVARCHAR(400) = CASE WHEN @compteExt IS NULL THEN N'La source ne dit pas dans quel compte l''argent est entré ou sorti.'
                    ELSE N'Le compte « ' + ISNULL((SELECT Nom FROM @comptes WHERE ExterneId = @compteExt), @compteExt) + N' » n''a pas de compte décidé au plan comptable.' END;
                THROW 51104, @m1, 1;
            END

            DECLARE @periode INT = (SELECT TOP 1 pe.id FROM dbo.T112Periodes pe JOIN dbo.T111Exercices ex ON ex.id = pe.exercice_id
                                     WHERE pe.CompanyGUID = @c AND pe.mois = MONTH(@date) AND ex.annee = YEAR(@date)
                                       AND pe.statut = 'OUVERTE' AND ex.statut = 'OUVERT');
            IF @periode IS NULL
            BEGIN
                DECLARE @m2 NVARCHAR(200) = N'Aucune période ouverte au ' + CONVERT(NVARCHAR(10), @date, 23) + N'.';
                THROW 51105, @m2, 1;
            END

            -- Les factures visées, dans l'ordre de la source, et leur reste dû
            DECLARE @a TABLE (Ordre INT, DocumentId INT, Numero NVARCHAR(200), PartyId INT, Alloc DECIMAL(18,2), Reste DECIMAL(18,2), Imp DECIMAL(18,2));
            DELETE FROM @a;
            INSERT INTO @a (Ordre, DocumentId, Numero, PartyId, Alloc, Reste, Imp)
            SELECT ROW_NUMBER() OVER (ORDER BY a.Rang, a.Id), t.Id, t.DocumentNumber, pt.Id, a.Montant,
                   CAST(t.Total AS DECIMAL(18,2)) - ISNULL((SELECT SUM(rd.MontantImpute) FROM dbo.T141ReglementDocument rd
                                                              JOIN dbo.T140Reglement r ON r.Id = rd.ReglementId
                                                             WHERE rd.DocumentId = t.Id AND r.Statut <> 'ANNULE'), 0),
                   0
              FROM staging.PaiementImportAffectation a
             CROSS APPLY (SELECT TOP 1 di.DocumentId FROM staging.DocumentImport di
                           WHERE di.CompanyGUID = @c AND di.ExterneId = a.DocumentExterneId AND di.DocumentId IS NOT NULL
                             AND di.DocumentTypeId = CASE @sens WHEN 'ENCAISSEMENT' THEN 1 ELSE 2 END
                           ORDER BY di.Id DESC) d
              JOIN dbo.T060Document t ON t.Id = d.DocumentId AND t.CompanyGUID = @c AND t.ComptabilisationStatus = 'COMPTABILISE'
              LEFT JOIN dbo.T050Party pt ON pt.PartyGUID = t.PartyGUID
             WHERE a.PaiementId = @id
               AND a.DocumentType = CASE @sens WHEN 'ENCAISSEMENT' THEN 'invoice' ELSE 'bill' END
               AND ISNULL(a.Montant, 0) > 0;

            -- Une facture visée mais pas encore comptabilisée : on attend (la reprendre plus tard la soldera).
            IF EXISTS (SELECT 1 FROM staging.PaiementImportAffectation a
                        WHERE a.PaiementId = @id AND ISNULL(a.Montant, 0) > 0
                          AND a.DocumentType = CASE @sens WHEN 'ENCAISSEMENT' THEN 'invoice' ELSE 'bill' END
                          AND NOT EXISTS (SELECT 1 FROM staging.DocumentImport di
                                            JOIN dbo.T060Document t ON t.Id = di.DocumentId AND t.ComptabilisationStatus = 'COMPTABILISE'
                                           WHERE di.CompanyGUID = @c AND di.ExterneId = a.DocumentExterneId
                                             AND di.DocumentTypeId = CASE @sens WHEN 'ENCAISSEMENT' THEN 1 ELSE 2 END))
                THROW 51106, N'Une facture visée par ce paiement n''est pas encore comptabilisée.', 1;

            -- L'argent se répartit dans l'ordre, sans dépasser l'imputation ni le reste dû.
            DECLARE @resteArgent DECIMAL(18,2) = @montant, @o INT = 1, @n INT = (SELECT COUNT(*) FROM @a);
            WHILE @o <= @n
            BEGIN
                UPDATE @a SET Imp = CASE WHEN @resteArgent <= 0 THEN 0
                                         ELSE (SELECT MIN(v) FROM (VALUES (Alloc), (CASE WHEN Reste > 0 THEN Reste ELSE 0 END), (@resteArgent)) z(v)) END
                 WHERE Ordre = @o;
                SET @resteArgent -= ISNULL((SELECT Imp FROM @a WHERE Ordre = @o), 0);
                SET @o += 1;
            END

            DECLARE @partyId INT = (SELECT Id FROM dbo.T050Party WHERE PartyGUID = @partyGuid);
            IF @partyId IS NULL SET @partyId = (SELECT TOP 1 PartyId FROM @a WHERE PartyId IS NOT NULL ORDER BY Ordre);
            DECLARE @type VARCHAR(20) = CASE
                WHEN @mode LIKE N'%check%' OR @mode LIKE N'%chèque%' OR @mode LIKE N'%cheque%' THEN 'CHEQUE'
                WHEN @mode LIKE N'%card%' OR @mode LIKE N'%carte%' OR @mode LIKE N'%visa%' OR @mode LIKE N'%master%' THEN 'CARTE'
                WHEN @mode LIKE N'%cash%' OR @mode LIKE N'%espèce%' OR @mode LIKE N'%espece%' THEN 'ESPECES'
                ELSE 'VIREMENT' END;
            DECLARE @piece VARCHAR(50) = LEFT(ISNULL(NULLIF(@ref, ''), CASE @sens WHEN 'ENCAISSEMENT' THEN 'ENC-' ELSE 'PAI-' END + @ext), 50);
            DECLARE @numeros NVARCHAR(200) = LEFT(ISNULL((SELECT STRING_AGG(Numero, ', ') FROM @a WHERE Imp > 0), N''), 150);
            DECLARE @lib VARCHAR(250) = LEFT(CASE @sens WHEN 'ENCAISSEMENT' THEN 'Encaissement' ELSE 'Paiement' END
                                          + CASE WHEN @numeros <> '' THEN ' - ' + @numeros ELSE '' END + ' (reprise)', 250);

            BEGIN TRANSACTION;
            DECLARE @regl INT, @ecr INT;
            INSERT INTO dbo.T140Reglement (ReglementGUID, CompanyGUID, PartyId, DateReglement, Montant, Reference, TypeReglement, Sens,
                                           CompteBanque, Statut, Created, CreatedBy, SourceExterneId, SourceSysteme)
            VALUES (NEWID(), @c, @partyId, @date, @montant, LEFT(@ref, 200), @type, @sens, @banque, 'EN_ATTENTE', GETDATE(), @UserId, @ext, @Systeme);
            SET @regl = SCOPE_IDENTITY();

            INSERT INTO dbo.T141ReglementDocument (ReglementId, DocumentId, MontantImpute, Created)
            SELECT @regl, DocumentId, Imp, GETDATE() FROM @a WHERE Imp > 0;

            INSERT INTO dbo.T135Ecritures (EcrituresGUID, CompanyGUID, JournauxId, PeriodeId, PartyId, DateEcriture, NumeroPiece, Libelle,
                                           Statut, SourceType, SourceId, Created, CreatedBy)
            VALUES (NEWID(), @c, @Journal, @periode, @partyId, @date, @piece, @lib, 'BROUILLON', 'REGLEMENT',
                    (SELECT TOP 1 DocumentId FROM @a WHERE Imp > 0 ORDER BY Ordre), GETDATE(), @UserId);
            SET @ecr = SCOPE_IDENTITY();

            -- La banque, pour le total
            INSERT INTO dbo.T136LignesEcriture (LignesEcritureGUID, EcrituresId, PlanComptableId, PartyId, Libelle, MontantDebit, MontantCredit, Ordre, Created, CreatedBy)
            VALUES (NEWID(), @ecr, @banqueId, NULL, @lib,
                    CASE @sens WHEN 'ENCAISSEMENT' THEN @montant ELSE 0 END,
                    CASE @sens WHEN 'ENCAISSEMENT' THEN 0 ELSE @montant END, 1, GETDATE(), @UserId);
            -- Le tiers, facture par facture
            INSERT INTO dbo.T136LignesEcriture (LignesEcritureGUID, EcrituresId, PlanComptableId, PartyId, Libelle, MontantDebit, MontantCredit, Ordre, Created, CreatedBy)
            SELECT NEWID(), @ecr, @tiersCompte, ISNULL(PartyId, @partyId),
                   LEFT(CASE @sens WHEN 'ENCAISSEMENT' THEN 'Encaissement - ' ELSE 'Paiement - ' END + ISNULL(Numero, ''), 250),
                   CASE @sens WHEN 'ENCAISSEMENT' THEN 0 ELSE Imp END,
                   CASE @sens WHEN 'ENCAISSEMENT' THEN Imp ELSE 0 END, 1 + Ordre, GETDATE(), @UserId
              FROM @a WHERE Imp > 0;
            -- Ce qui n'est imputé à aucune facture : au compte du tiers
            IF @resteArgent > 0.004
                INSERT INTO dbo.T136LignesEcriture (LignesEcritureGUID, EcrituresId, PlanComptableId, PartyId, Libelle, MontantDebit, MontantCredit, Ordre, Created, CreatedBy)
                VALUES (NEWID(), @ecr, @tiersCompte, @partyId,
                        CASE @sens WHEN 'ENCAISSEMENT' THEN 'Encaissement non imputé (reprise)' ELSE 'Paiement non imputé (reprise)' END,
                        CASE @sens WHEN 'ENCAISSEMENT' THEN 0 ELSE @resteArgent END,
                        CASE @sens WHEN 'ENCAISSEMENT' THEN @resteArgent ELSE 0 END, 1000, GETDATE(), @UserId);

            UPDATE dbo.T135Ecritures SET Statut = 'VALIDEE', ValidatedAt = GETDATE(), ValidatedBy = @UserId WHERE Id = @ecr;

            INSERT INTO dbo.T137DocumentEcriture (DocumentEcritureGUID, CompanyGUID, DocumentId, EcrituresId, TypeEcriture, Created, CreatedBy)
            SELECT NEWID(), @c, DocumentId, @ecr, 'REGLEMENT', GETDATE(), @UserId FROM @a WHERE Imp > 0;

            UPDATE dbo.T140Reglement SET Statut = 'COMPTABILISE', EcrituresId = @ecr WHERE Id = @regl;

            -- Facture soldée : payée
            UPDATE t SET t.StatusId = 3
              FROM dbo.T060Document t JOIN @a a ON a.DocumentId = t.Id
             WHERE a.Imp > 0 AND t.StatusId = 2 AND a.Reste - a.Imp <= 0.01;

            UPDATE staging.PaiementImport SET Anomalie = NULL WHERE Id = @id;
            COMMIT TRANSACTION;
            SET @ok += 1;
        END TRY
        BEGIN CATCH
            IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
            INSERT INTO @Refus VALUES (@id, @ref, ERROR_MESSAGE());
            UPDATE staging.PaiementImport SET Anomalie = LEFT(N'Règlement : ' + ERROR_MESSAGE(), 1000) WHERE Id = @id;
        END CATCH
        FETCH NEXT FROM cur INTO @id, @sens, @ext, @montant;
    END
    CLOSE cur;
    DEALLOCATE cur;

    SELECT TOP 50 PaiementId, Reference, Motif FROM @Refus ORDER BY PaiementId;
    SELECT @ok AS NbCrees,
           (SELECT COUNT(*) FROM @p WHERE Deja = 1) AS NbDejaRepris,
           (SELECT COUNT(*) FROM @p WHERE Ignore = 1 AND Deja = 0) AS NbIgnores,
           (SELECT COUNT(*) FROM @Refus) AS NbEchecs,
           (SELECT COUNT(*) FROM @Refus) AS NbRestants;
END
GO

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
