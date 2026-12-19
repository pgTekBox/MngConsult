-- =============================================================================
-- T534 : reprise des règlements (s1074) et des opérations (s1075) : la période se trouve
--   par les DATES de l'exercice, plus par l'année civile. Avec un exercice qui commence en
--   février, les opérations de février à décembre tombaient en « Aucune période ouverte ».
-- =============================================================================
SET ANSI_NULLS ON;
GO
SET QUOTED_IDENTIFIER ON;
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
                                     WHERE pe.CompanyGUID = @c AND pe.mois = MONTH(@date) AND CAST(@date AS DATE) BETWEEN CAST(ex.date_debut AS DATE) AND CAST(ex.date_fin AS DATE)   -- T534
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
                                     WHERE pe.CompanyGUID = @c AND pe.mois = MONTH(@date) AND CAST(@date AS DATE) BETWEEN CAST(ex.date_debut AS DATE) AND CAST(ex.date_fin AS DATE)   -- T534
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
