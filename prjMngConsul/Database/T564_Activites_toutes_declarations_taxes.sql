-- T564 : toutes les déclarations de taxes à produire deviennent des activités.
--  - s0973 : une activité ACT_TAXES par période terminée dont le rapport n'est ni finalisé
--    ni payé (avant : seulement la plus ancienne). Clé de la ligne T204 : DocumentId =
--    -aaaammjj du début de période (négatif : jamais un document T060). Une compagnie
--    inscrite produit chaque période, même à zéro, depuis sa création ou depuis son
--    premier rapport de taxes s'il est plus ancien (24 mois au plus).
--  - s1109 : le cabinet reçoit une tâche « Déclaration de taxes à produire » (Source TAXES,
--    DocumentId = -aaaammjj du début de période, comme l'activité) pour chacune, fermée
--    quand l'activité disparaît ; la clé des tâches inclut donc la compagnie.
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
CREATE OR ALTER PROCEDURE [dbo].[s0973SyncActivitesAFaire]
    @CompanyGUID UNIQUEIDENTIFIER = NULL     -- NULL = toutes les compagnies
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @Maintenant DATETIME = GETDATE();
    DECLARE @Auj        DATE     = CAST(@Maintenant AS DATE);
    DECLARE @Horizon    DATE     = DATEADD(DAY, 7, @Auj);

    -- Les types d'activité et leur calendrier (clé étrangère obligatoire)
    DECLARE @Types TABLE (JobCode VARCHAR(50) PRIMARY KEY, JobDefinitionId INT, JobScheduleId INT);
    INSERT INTO @Types (JobCode, JobDefinitionId, JobScheduleId)
    SELECT RTRIM(d.[JobCode]), d.[Id],
           (SELECT TOP 1 s.[Id] FROM dbo.T201JobSchedule s WHERE s.[JobDefinitionId] = d.[Id] ORDER BY s.[Id])
    FROM dbo.T200JobDefinition d
    WHERE RTRIM(d.[JobCode]) IN ('ACT_FACT_CLIENT', 'ACT_FACT_FOURN', 'ACT_BROUILLON', 'ACT_BANQUE', 'ACT_ESSAI', 'ACT_CONCILIATION', 'ACT_TAXES', 'ACT_DAS');

    IF (SELECT COUNT(*) FROM @Types WHERE JobScheduleId IS NOT NULL) < 8
        THROW 51010, 'Types d''activité ACT_* ou leurs calendriers manquants (scripts T362, T372, T375, T377).', 1;

    -- Ce qui est à faire maintenant
    DECLARE @Act TABLE (
        JobCode        VARCHAR(50),
        CompanyGUID    UNIQUEIDENTIFIER,
        DocumentId     INT NULL,
        DueDate        DATETIME NULL,
        Beneficiaire   VARCHAR(200) NULL,
        Montant        NUMERIC(18, 2) NULL,
        DejaRecu       NUMERIC(18, 2) NULL,
        StatutPaiement VARCHAR(200) NULL
    );

    -- Factures clients comptabilisées, non soldées, en retard ou dues dans 7 jours
    INSERT INTO @Act
    SELECT 'ACT_FACT_CLIENT', v.[CompanyGUID], v.[Id], v.[DueDate],
           LEFT(ISNULL(v.[NameRaw], ''), 200), v.[ResteAPayer], v.[DejaRecu], v.[StatutPaiement]
    FROM dbo.vwCustomersInvoices v
    WHERE (@CompanyGUID IS NULL OR v.[CompanyGUID] = @CompanyGUID)
      AND v.[ComptabilisationStatus] = 'COMPTABILISE'
      AND ISNULL(v.[ResteAPayer], 0) > 0.005
      AND ISNULL(v.[StatutPaiement], '') <> 'PAYEE'
      AND (v.[StatutPaiement] = 'EN_RETARD'
           OR (v.[DueDate] IS NOT NULL AND CAST(v.[DueDate] AS DATE) <= @Horizon));

    -- Factures clients en brouillon
    INSERT INTO @Act
    SELECT 'ACT_BROUILLON', v.[CompanyGUID], v.[Id], v.[DocumentDate],
           LEFT(ISNULL(v.[NameRaw], ''), 200), v.[Total], NULL, NULL
    FROM dbo.vwCustomersInvoices v
    WHERE (@CompanyGUID IS NULL OR v.[CompanyGUID] = @CompanyGUID)
      AND ISNULL(v.[ComptabilisationStatus], '') <> 'COMPTABILISE';

    -- Factures fournisseurs comptabilisées, non soldées, en retard ou dues dans 7 jours
    -- (même calcul du solde que s0023GetSuppliersInvoices)
    ;WITH Paye AS (
        SELECT rd.[DocumentId], SUM(rd.[MontantImpute]) AS DejaPaye
        FROM dbo.T141ReglementDocument rd
        INNER JOIN dbo.T140Reglement r ON r.[Id] = rd.[ReglementId]
        WHERE r.[Statut] <> 'ANNULE' AND r.[Sens] = 'DECAISSEMENT'
        GROUP BY rd.[DocumentId]
    )
    INSERT INTO @Act
    SELECT 'ACT_FACT_FOURN', d.[CompanyGUID], d.[Id], d.[DueDate],
           LEFT(ISNULL(d.[Name], ''), 200),
           CAST(ISNULL(d.[Total], 0) - ISNULL(p.DejaPaye, 0) AS NUMERIC(18, 2)),
           ISNULL(p.DejaPaye, 0),
           CASE WHEN ISNULL(p.DejaPaye, 0) > 0.005 THEN 'PARTIELLE' ELSE 'OUVERTE' END
    FROM dbo.T060Document d
    INNER JOIN dbo.T066DocumentStatus st ON st.[Id] = d.[StatusId]
    LEFT JOIN Paye p ON p.[DocumentId] = d.[Id]
    WHERE (@CompanyGUID IS NULL OR d.[CompanyGUID] = @CompanyGUID)
      AND d.[DocumentTypeId] IN (2, 5)
      AND d.[ComptabilisationStatus] = 'COMPTABILISE'
      AND ISNULL(d.[Total], 0) - ISNULL(p.DejaPaye, 0) > 0.005
      AND d.[DueDate] IS NOT NULL
      AND CAST(d.[DueDate] AS DATE) <= @Horizon;

    -- Compagnies sans compte bancaire actif
    INSERT INTO @Act (JobCode, CompanyGUID)
    SELECT 'ACT_BANQUE', c.[CompanyGUID]
    FROM dbo.T010Company c
    WHERE (@CompanyGUID IS NULL OR c.[CompanyGUID] = @CompanyGUID)
      AND NOT EXISTS (SELECT 1 FROM dbo.T143PlaidAccount a
                      WHERE a.[CompanyGUID] = c.[CompanyGUID] AND a.[Active] = 1);

    -- Essai gratuit qui se termine dans 30 jours ou moins (même lecture que s0687)
    INSERT INTO @Act (JobCode, CompanyGUID, DueDate, Beneficiaire)
    SELECT 'ACT_ESSAI', s.[CompanyGUID], s.[TrialEndOn], LEFT(ISNULL(CONVERT(VARCHAR(200), s.[PlanName]), ''), 200)
    FROM (
        SELECT [CompanyGUID], [TrialEndOn], [PlanName], [IsTrial],
               ROW_NUMBER() OVER (PARTITION BY [CompanyGUID] ORDER BY [CreatedOn] DESC) AS rn
        FROM dbo.T020Subscription
        WHERE [Status] = 'active' AND [IsDeleted] = 0
          AND (@CompanyGUID IS NULL OR [CompanyGUID] = @CompanyGUID)
    ) s
    WHERE s.rn = 1
      AND s.[IsTrial] = 1
      AND s.[TrialEndOn] IS NOT NULL
      AND DATEDIFF(DAY, @Auj, CAST(s.[TrialEndOn] AS DATE)) BETWEEN 0 AND 30;

    -- Conciliation bancaire du mois terminé (T368) : le premier compte actif avec un
    -- relevé ; la période suit la dernière conciliation clôturée, sinon le mois précédent.
    ;WITH Comptes AS (
        SELECT a.[CompanyGUID], a.[AccountId],
               ROW_NUMBER() OVER (PARTITION BY a.[CompanyGUID] ORDER BY a.[Id]) AS rn
        FROM dbo.T143PlaidAccount a
        WHERE a.[Active] = 1
          AND (@CompanyGUID IS NULL OR a.[CompanyGUID] = @CompanyGUID)
          AND EXISTS (SELECT 1 FROM dbo.T142ReleveBancaire x
                      WHERE x.[CompanyGUID] = a.[CompanyGUID] AND x.[CompteBanque] = a.[AccountId])
    ), Periodes AS (
        SELECT c.[CompanyGUID], c.[AccountId],
               CASE WHEN v.Verrou IS NULL THEN DATEADD(DAY, 1, EOMONTH(@Auj, -2))
                    ELSE DATEADD(DAY, 1, v.Verrou) END AS Debut
        FROM Comptes c
        CROSS APPLY (SELECT dbo.fConciliationVerrou(c.[CompanyGUID], c.[AccountId]) AS Verrou) v
        WHERE c.rn = 1
    )
    INSERT INTO @Act (JobCode, CompanyGUID, DueDate, Beneficiaire, Montant)
    SELECT 'ACT_CONCILIATION', p.[CompanyGUID],
           DATEADD(DAY, 10, CAST(EOMONTH(p.Debut) AS DATETIME)),
           CONVERT(VARCHAR(10), p.Debut, 23) + '_' + CONVERT(VARCHAR(10), EOMONTH(p.Debut), 23),
           (SELECT COUNT(*) FROM dbo.T142ReleveBancaire x
            WHERE x.[CompanyGUID] = p.[CompanyGUID] AND x.[CompteBanque] = p.[AccountId]
              AND x.[DateMouvement] BETWEEN p.Debut AND EOMONTH(p.Debut)
              AND x.[Statut] NOT IN ('Ignoré', 'Ignore')
              AND ABS(x.[Montant]) - dbo.fReleveRelie(x.[Id]) > 0.005)
    FROM Periodes p
    WHERE EOMONTH(p.Debut) <= EOMONTH(@Auj, -1);

    -- Déclaration de taxes à produire (T375) : la plus ancienne période terminée
    -- (24 derniers mois, périodes de l'exercice selon TAX_FREQ) qui a des écritures de
    -- taxes et dont le rapport n'est ni finalisé ni remis. Échéance = date limite.
    ;WITH Mois AS (
        SELECT DISTINCT e.[CompanyGUID], DATEFROMPARTS(YEAR(e.[DateEcriture]), MONTH(e.[DateEcriture]), 1) AS Mois
        FROM dbo.T135Ecritures e
        INNER JOIN dbo.T136LignesEcriture l ON l.[EcrituresId] = e.[Id]
        INNER JOIN dbo.T121PlanComptable c ON c.[Id] = l.[PlanComptableId]
        WHERE e.[Statut] = 'VALIDEE'
          AND (@CompanyGUID IS NULL OR e.[CompanyGUID] = @CompanyGUID)
          AND c.[Compte] IN ('2200', '2210', '1450', '1460')
          AND e.[DateEcriture] >= DATEADD(MONTH, -24, @Auj) AND e.[DateEcriture] < @Auj
        -- (T563) Une compagnie inscrite (numéro TPS ou TVQ dans ses paramètres) produit
        -- chaque période, même sans aucune taxe (déclaration à zéro) : chaque mois depuis
        -- sa création, au plus 24 mois en arrière.
        UNION
        SELECT c.[CompanyGUID], DATEFROMPARTS(YEAR(x.Mois), MONTH(x.Mois), 1)
        FROM dbo.T010Company c
        CROSS APPLY (SELECT TOP (25) DATEADD(MONTH, -(ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) - 1), @Auj) AS Mois
                     FROM sys.all_objects) x
        WHERE c.[CompanyGUID] IS NOT NULL
          AND (@CompanyGUID IS NULL OR c.[CompanyGUID] = @CompanyGUID)
          AND (LEN(LTRIM(RTRIM(ISNULL(dbo.fParamS(c.[CompanyGUID], 'GST_NO'), '')))) > 0
               OR LEN(LTRIM(RTRIM(ISNULL(dbo.fParamS(c.[CompanyGUID], 'QST_NO'), '')))) > 0)
          -- (T564) depuis la création, ou depuis le premier rapport de taxes s'il est plus ancien
          AND x.Mois >= (SELECT MIN(v.D) FROM (VALUES
                             (DATEFROMPARTS(YEAR(ISNULL(c.[Created], @Auj)), MONTH(ISNULL(c.[Created], @Auj)), 1)),
                             ((SELECT CAST(MIN(rt.[DebutPeriode]) AS DATE) FROM dbo.T070RapportTaxe rt WHERE rt.[CompanyGUID] = c.[CompanyGUID]))
                         ) v(D))
          AND x.Mois >= DATEADD(MONTH, -24, @Auj)
    ), Periodes AS (
        SELECT DISTINCT m.[CompanyGUID], p.[DebutPeriode], p.[FinPeriode], p.[DateLimite]
        FROM Mois m
        CROSS APPLY dbo.fPeriodeTaxe(m.[CompanyGUID], m.Mois) p
        WHERE p.[FinPeriode] < @Auj
    ), AFaire AS (
        SELECT p.*, r.[Id] AS RapportId,
               ISNULL(r.[TPS_Nette], 0) + ISNULL(r.[CTI_Ajustement], 0) + ISNULL(r.[TVQ_Nette], 0) + ISNULL(r.[RTI_Ajustement], 0) AS Total,
               ROW_NUMBER() OVER (PARTITION BY p.[CompanyGUID] ORDER BY p.[DebutPeriode]) AS rn
        FROM Periodes p
        LEFT JOIN dbo.T070RapportTaxe r
               ON r.[CompanyGUID] = p.[CompanyGUID] AND r.[DebutPeriode] = p.[DebutPeriode] AND r.[FinPeriode] = p.[FinPeriode]
        WHERE ISNULL(r.[Statut], 'BROUILLON') NOT IN ('FINALISE', 'PAYE')
    )
    -- (T564) toutes les périodes à produire, une ligne chacune (DocumentId = -aaaammjj)
    INSERT INTO @Act (JobCode, CompanyGUID, DocumentId, DueDate, Beneficiaire, Montant)
    SELECT 'ACT_TAXES', a.[CompanyGUID], -CONVERT(INT, CONVERT(CHAR(8), a.[DebutPeriode], 112)), CAST(a.[DateLimite] AS DATETIME),
           CONVERT(VARCHAR(10), a.[DebutPeriode], 23) + '_' + CONVERT(VARCHAR(10), a.[FinPeriode], 23),
           CASE WHEN a.RapportId IS NULL THEN NULL ELSE a.Total END
    FROM AFaire a;

    -- Remise des retenues à la source (T377) : compagnies avec employés actifs ; la plus
    -- ancienne période terminée non remise (T209) dont la date limite date de moins de
    -- 20 jours. Périodes selon SAL_REMISE_FREQ (fPeriodeDAS). Échéance = date limite.
    ;WITH Jours AS (
        SELECT TOP (100) DATEADD(DAY, -ROW_NUMBER() OVER (ORDER BY (SELECT NULL)), @Auj) AS Jour
        FROM sys.all_objects
    ), Employeurs AS (
        SELECT DISTINCT e.[CompanyGUID]
        FROM dbo.T300Employees e
        WHERE e.[CompanyGUID] IS NOT NULL AND ISNULL(e.[Active], 0) = 1
          AND (@CompanyGUID IS NULL OR e.[CompanyGUID] = @CompanyGUID)
    ), PeriodesDAS AS (
        SELECT DISTINCT c.[CompanyGUID], p.[DebutPeriode], p.[FinPeriode], p.[DateLimite]
        FROM Employeurs c
        CROSS JOIN Jours j
        CROSS APPLY dbo.fPeriodeDAS(c.[CompanyGUID], j.Jour) p
        WHERE p.[FinPeriode] < @Auj
          AND p.[DateLimite] >= DATEADD(DAY, -20, @Auj)
    ), DASAFaire AS (
        SELECT p.*, ROW_NUMBER() OVER (PARTITION BY p.[CompanyGUID] ORDER BY p.[DebutPeriode]) AS rn
        FROM PeriodesDAS p
        WHERE NOT EXISTS (SELECT 1 FROM dbo.T209RemiseDAS r
                          WHERE r.[CompanyGUID] = p.[CompanyGUID] AND r.[DebutPeriode] = p.[DebutPeriode] AND r.[FinPeriode] = p.[FinPeriode])
    )
    INSERT INTO @Act (JobCode, CompanyGUID, DueDate, Beneficiaire)
    SELECT 'ACT_DAS', d.[CompanyGUID], CAST(d.[DateLimite] AS DATETIME),
           CONVERT(VARCHAR(10), d.[DebutPeriode], 23) + '_' + CONVERT(VARCHAR(10), d.[FinPeriode], 23)
    FROM DASAFaire d
    WHERE d.rn = 1;

    -- Inscription : une ligne par (type, compagnie, document). Une activité qui
    -- revient (facture de nouveau en retard…) reprend sa ligne et repasse PLANIFIE.
    DECLARE @Bilan TABLE (Action NVARCHAR(10));

    BEGIN TRANSACTION;

    ;WITH tgt AS (
        SELECT p.*
        FROM dbo.T204JobPlanned p
        WHERE p.[JobDefinitionId] IN (SELECT JobDefinitionId FROM @Types)
          AND (@CompanyGUID IS NULL OR p.[CompanyGUID] = @CompanyGUID)
    ),
    src AS (
        SELECT t.JobDefinitionId, t.JobScheduleId, a.*
        FROM @Act a
        INNER JOIN @Types t ON t.JobCode = a.JobCode
    )
    MERGE tgt AS target
    USING src
       ON target.[JobDefinitionId] = src.JobDefinitionId
      AND target.[CompanyGUID]     = src.CompanyGUID
      AND ISNULL(target.[DocumentId], 0) = ISNULL(src.DocumentId, 0)
    WHEN NOT MATCHED BY TARGET THEN
        INSERT ([JobDefinitionId], [JobScheduleId], [DateExecutionPrevue], [DueDate],
                [ScheduleActif], [SchedulePause], [JobActif], [Statut], [GenereLe],
                [CompanyGUID], [Beneficiaire], [DejaRecu], [Montant], [DocumentId], [StatutPaiement])
        VALUES (src.JobDefinitionId, src.JobScheduleId, ISNULL(src.DueDate, @Maintenant), src.DueDate,
                0, 0, 0, 'PLANIFIE', @Maintenant,
                src.CompanyGUID, src.Beneficiaire, src.DejaRecu, src.Montant, src.DocumentId, src.StatutPaiement)
    WHEN MATCHED THEN
        UPDATE SET
            target.[DateExecutionPrevue] = ISNULL(src.DueDate, target.[DateExecutionPrevue]),
            target.[DueDate]             = src.DueDate,
            target.[Beneficiaire]        = src.Beneficiaire,
            target.[DejaRecu]            = src.DejaRecu,
            target.[Montant]             = src.Montant,
            target.[StatutPaiement]      = src.StatutPaiement,
            target.[JobActif]            = 0,
            target.[ScheduleActif]       = 0,
            target.[Statut]              = 'PLANIFIE',
            target.[GenereLe]            = @Maintenant
    WHEN NOT MATCHED BY SOURCE AND target.[Statut] = 'PLANIFIE' THEN
        UPDATE SET
            target.[Statut] = 'ANNULE',
            target.[Notes]  = LEFT(ISNULL(target.[Notes] + ' | ', '') + 'Réglée le ' + CONVERT(VARCHAR(19), @Maintenant, 120), 500)
    OUTPUT $action INTO @Bilan;

    COMMIT TRANSACTION;

    SELECT
        SUM(CASE WHEN Action = 'INSERT' THEN 1 ELSE 0 END) AS Inscrites,
        SUM(CASE WHEN Action = 'UPDATE' THEN 1 ELSE 0 END) AS MisesAJourOuReglees,
        (SELECT COUNT(*) FROM @Act)                        AS AFaire
    FROM @Bilan;
END
GO

CREATE OR ALTER PROCEDURE dbo.s1109SyncTachesFacturesRetard
    @UserId varchar(200)
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @uid uniqueidentifier, @cabId int;
    SELECT TOP 1 @uid = u.UserGUID, @cabId = m.CabinetId
    FROM dbo.T015User u
    JOIN dbo.T332CabinetMembre m ON m.UserGUID = u.UserGUID AND m.IsActive = 1
    WHERE u.email = @UserId AND u.IsDeleted = 0
    ORDER BY m.Id;
    IF @uid IS NULL RETURN;

    DECLARE @auj date = CAST(GETDATE() AS date);
    DECLARE @r TABLE (Source nvarchar(30), DocumentId int, CompanyGUID uniqueidentifier, Titre nvarchar(200),
                      Description nvarchar(400), Echeance date, Assigne uniqueidentifier,
                      PRIMARY KEY (Source, DocumentId, CompanyGUID));
    -- (T564) Déclarations de taxes à produire : les activités ACT_TAXES (s0973) des dossiers
    DECLARE @actTaxes int = (SELECT TOP 1 Id FROM dbo.T200JobDefinition WHERE RTRIM(JobCode) = 'ACT_TAXES');

    -- Factures clients en retard
    INSERT INTO @r
    SELECT N'FACT_RETARD', v.Id, v.CompanyGUID, N'Facture client en retard',
           CONCAT(N'Facture ', ISNULL(v.DocumentNumber, CONVERT(nvarchar(20), v.Id)), N' · ', ISNULL(v.NameRaw, N''), N' · ',
                  FORMAT(v.ResteAPayer, 'N2', 'fr-CA'), N' $ à recevoir · échue le ', FORMAT(CAST(v.DueDate AS date), 'd MMMM yyyy', 'fr-CA')),
           CAST(v.DueDate AS date), cd.AssignedUserGUID
    FROM dbo.fCabinetDossiers(@uid) f
    JOIN dbo.vwCustomersInvoices v ON v.CompanyGUID = f.CompanyGUID
    LEFT JOIN dbo.T334CabinetDossier cd ON cd.CompanyGUID = f.CompanyGUID AND cd.CabinetId = @cabId
    WHERE v.ComptabilisationStatus = 'COMPTABILISE'
      AND ISNULL(v.ResteAPayer, 0) > 0.005
      AND v.StatutPaiement <> 'PAYEE'
      AND (CAST(v.DueDate AS date) < @auj OR v.StatutPaiement = 'EN_RETARD');

    -- Factures fournisseurs en retard (mêmes règles que s0023 : types 2 et 5, décaissements non annulés)
    INSERT INTO @r
    SELECT N'FACT_FOURN_RETARD', d.Id, d.CompanyGUID, N'Facture fournisseur en retard',
           CONCAT(N'Facture ', ISNULL(NULLIF(d.DocumentNumber, N''), CONVERT(nvarchar(20), d.Id)), N' · ', ISNULL(d.Name, N''), N' · ',
                  FORMAT(ISNULL(d.Total, 0) - ISNULL(pc.Paye, 0), 'N2', 'fr-CA'), N' $ à payer · échue le ', FORMAT(CAST(d.DueDate AS date), 'd MMMM yyyy', 'fr-CA')),
           CAST(d.DueDate AS date), cd.AssignedUserGUID
    FROM dbo.fCabinetDossiers(@uid) f
    JOIN dbo.T060Document d ON d.CompanyGUID = f.CompanyGUID
    LEFT JOIN dbo.T334CabinetDossier cd ON cd.CompanyGUID = f.CompanyGUID AND cd.CabinetId = @cabId
    OUTER APPLY (SELECT SUM(rd.MontantImpute) AS Paye
                 FROM dbo.T141ReglementDocument rd
                 JOIN dbo.T140Reglement rg ON rg.Id = rd.ReglementId
                 WHERE rd.DocumentId = d.Id AND rg.Statut <> 'ANNULE' AND rg.Sens = 'DECAISSEMENT') pc
    WHERE d.DocumentTypeId IN (2, 5)
      AND d.ComptabilisationStatus = 'COMPTABILISE'
      AND CAST(d.DueDate AS date) < @auj
      AND ISNULL(d.Total, 0) - ISNULL(pc.Paye, 0) > 0.005;

    -- (T564) Déclarations de taxes à produire (une par période, même à zéro)
    INSERT INTO @r
    SELECT N'TAXES', p.DocumentId, p.CompanyGUID, N'Déclaration de taxes à produire',
           CONCAT(N'Période du ', FORMAT(x.Du, 'd MMMM yyyy', 'fr-CA'), N' au ', FORMAT(x.Au, 'd MMMM yyyy', 'fr-CA'), N' · ',
                  CASE WHEN p.Montant IS NULL THEN N'rapport à calculer'
                       WHEN p.Montant > 0.005 THEN CONCAT(FORMAT(p.Montant, 'N2', 'fr-CA'), N' $ à remettre')
                       WHEN p.Montant < -0.005 THEN CONCAT(N'remboursement de ', FORMAT(-p.Montant, 'N2', 'fr-CA'), N' $')
                       ELSE N'déclaration à zéro' END,
                  N' · à produire avant le ', FORMAT(CAST(p.DueDate AS date), 'd MMMM yyyy', 'fr-CA')),
           CAST(p.DueDate AS date), cd.AssignedUserGUID
    FROM dbo.fCabinetDossiers(@uid) f
    JOIN dbo.T204JobPlanned p ON p.CompanyGUID = f.CompanyGUID AND p.JobDefinitionId = @actTaxes AND p.Statut = 'PLANIFIE'
    CROSS APPLY (SELECT TRY_CONVERT(date, LEFT(p.Beneficiaire, 10)) AS Du, TRY_CONVERT(date, SUBSTRING(p.Beneficiaire, 12, 10)) AS Au) x
    LEFT JOIN dbo.T334CabinetDossier cd ON cd.CompanyGUID = f.CompanyGUID AND cd.CabinetId = @cabId
    WHERE x.Du IS NOT NULL AND x.Au IS NOT NULL AND p.DocumentId < 0;

    BEGIN TRAN;
    -- 0) Les anciennes tâches par dossier (T482) cèdent la place
    UPDATE dbo.T339DossierTache SET Statut = N'fait', DoneUtc = SYSUTCDATETIME()
     WHERE CabinetId = @cabId AND Source = 'FACT_RETARD' AND DocumentId IS NULL AND Statut <> 'fait';

    -- 1) Mise à jour des tâches ouvertes (montant restant) et (T489) de leur responsable :
    --    une tâche automatique de facture en retard suit l'employé à qui le dossier est attribué
    --    aujourd'hui (sinon elle resterait chez l'ancien responsable, invisible pour le nouveau).
    UPDATE t SET Description = r.Description, Echeance = r.Echeance,
                 AssignedUserGUID = ISNULL(r.Assigne, t.AssignedUserGUID)
    FROM dbo.T339DossierTache t
    JOIN @r r ON r.Source = t.Source AND r.DocumentId = t.DocumentId AND r.CompanyGUID = t.CompanyGUID
    WHERE t.CabinetId = @cabId AND t.Statut <> 'fait'
      AND (ISNULL(t.Description, N'') <> r.Description OR ISNULL(t.Echeance, '19000101') <> r.Echeance
           OR (r.Assigne IS NOT NULL AND ISNULL(t.AssignedUserGUID, '00000000-0000-0000-0000-000000000000') <> r.Assigne));

    -- 2) Création : ni tâche ouverte, ni tâche faite depuis moins de 7 jours pour cette facture
    INSERT INTO dbo.T339DossierTache (CabinetId, CompanyGUID, Titre, Description, AssignedUserGUID, Echeance, Statut, CreatedUtc, CreatedBy, Source, DocumentId)
    SELECT @cabId, r.CompanyGUID, r.Titre, r.Description, r.Assigne, r.Echeance, N'afaire', SYSUTCDATETIME(), NULL, r.Source, r.DocumentId
    FROM @r r
    WHERE NOT EXISTS (SELECT 1 FROM dbo.T339DossierTache t
                      WHERE t.CabinetId = @cabId AND t.Source = r.Source AND t.DocumentId = r.DocumentId AND t.CompanyGUID = r.CompanyGUID
                        AND (t.Statut <> 'fait' OR t.DoneUtc > DATEADD(DAY, -7, SYSUTCDATETIME())));

    -- 3) Fermeture : facture payée, plus échue, ou dossier sorti du périmètre de ce membre
    UPDATE t SET Statut = N'fait', DoneUtc = SYSUTCDATETIME()
    FROM dbo.T339DossierTache t
    JOIN dbo.fCabinetDossiers(@uid) f ON f.CompanyGUID = t.CompanyGUID
    WHERE t.CabinetId = @cabId AND t.Source IN ('FACT_RETARD', 'FACT_FOURN_RETARD', 'TAXES') AND t.DocumentId IS NOT NULL
      AND t.Statut <> 'fait'
      AND NOT EXISTS (SELECT 1 FROM @r r WHERE r.Source = t.Source AND r.DocumentId = t.DocumentId AND r.CompanyGUID = t.CompanyGUID);
    COMMIT;
END
GO
