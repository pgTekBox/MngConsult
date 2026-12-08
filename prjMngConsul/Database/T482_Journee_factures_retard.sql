-- =============================================================================
-- T482 : factures clients en retard dans « Ma journée » (portail comptable)
--   Ma journée liste les tâches des dossiers (T339). Une tâche « Factures clients
--   en retard » est tenue à jour pour chaque dossier du périmètre qui a des
--   factures clients comptabilisées, non payées et échues :
--     - T339DossierTache.Source : origine d'une tâche créée par l'application
--       ('FACT_RETARD'), NULL pour une tâche saisie à la main ;
--     - s1109SyncTachesFacturesRetard @UserId (appelée à l'ouverture de Ma journée) :
--         * crée la tâche (responsable = celui du dossier, échéance = la plus vieille
--           date d'échéance) ou met à jour son nombre / montant / échéance ;
--         * la ferme (« fait ») quand le dossier n'a plus de facture en retard ;
--         * marquée « fait » par le comptable (relances faites), elle ne revient
--           que 7 jours plus tard si des factures sont encore en retard.
-- =============================================================================
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO

IF COL_LENGTH('dbo.T339DossierTache', 'Source') IS NULL
    ALTER TABLE dbo.T339DossierTache ADD Source NVARCHAR(30) NULL;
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

    -- Les retards par dossier du périmètre
    DECLARE @r TABLE (CompanyGUID uniqueidentifier PRIMARY KEY, Nb int, Montant decimal(18, 2), PlusVieille date, Assigne uniqueidentifier);
    INSERT INTO @r (CompanyGUID, Nb, Montant, PlusVieille, Assigne)
    SELECT f.CompanyGUID, COUNT(*), SUM(v.ResteAPayer), MIN(CAST(v.DueDate AS date)), MAX(CONVERT(varchar(36), cd.AssignedUserGUID))
    FROM dbo.fCabinetDossiers(@uid) f
    JOIN dbo.vwCustomersInvoices v ON v.CompanyGUID = f.CompanyGUID
    LEFT JOIN dbo.T334CabinetDossier cd ON cd.CompanyGUID = f.CompanyGUID AND cd.CabinetId = @cabId
    WHERE v.ComptabilisationStatus = 'COMPTABILISE'
      AND ISNULL(v.ResteAPayer, 0) > 0.005
      AND v.StatutPaiement <> 'PAYEE'
      AND (CAST(v.DueDate AS date) < @auj OR v.StatutPaiement = 'EN_RETARD')
    GROUP BY f.CompanyGUID;

    -- 1) Mise à jour des tâches ouvertes
    UPDATE t
       SET Description = CONCAT(r.Nb, N' facture(s) client en retard, ',
                                FORMAT(r.Montant, 'N2', 'fr-CA'), N' $ à recevoir. La plus ancienne était due le ',
                                FORMAT(r.PlusVieille, 'd MMMM yyyy', 'fr-CA'), N'. Relancez les clients (Revenus › Factures clients).'),
           Echeance = r.PlusVieille
    FROM dbo.T339DossierTache t
    JOIN @r r ON r.CompanyGUID = t.CompanyGUID
    WHERE t.CabinetId = @cabId AND t.Source = 'FACT_RETARD' AND t.Statut <> 'fait';

    -- 2) Création (pas de tâche ouverte, ni fermée par le comptable depuis moins de 7 jours)
    INSERT INTO dbo.T339DossierTache (CabinetId, CompanyGUID, Titre, Description, AssignedUserGUID, Echeance, Statut, CreatedUtc, CreatedBy, Source)
    SELECT @cabId, r.CompanyGUID, N'Factures clients en retard',
           CONCAT(r.Nb, N' facture(s) client en retard, ', FORMAT(r.Montant, 'N2', 'fr-CA'), N' $ à recevoir. La plus ancienne était due le ',
                  FORMAT(r.PlusVieille, 'd MMMM yyyy', 'fr-CA'), N'. Relancez les clients (Revenus › Factures clients).'),
           TRY_CONVERT(uniqueidentifier, r.Assigne), r.PlusVieille, N'afaire', SYSUTCDATETIME(), NULL, N'FACT_RETARD'
    FROM @r r
    WHERE NOT EXISTS (SELECT 1 FROM dbo.T339DossierTache t
                      WHERE t.CabinetId = @cabId AND t.CompanyGUID = r.CompanyGUID AND t.Source = 'FACT_RETARD'
                        AND (t.Statut <> 'fait' OR t.DoneUtc > DATEADD(DAY, -7, SYSUTCDATETIME())));

    -- 3) Fermeture : plus aucune facture en retard dans le dossier
    UPDATE t
       SET Statut = N'fait', DoneUtc = SYSUTCDATETIME()
    FROM dbo.T339DossierTache t
    JOIN dbo.fCabinetDossiers(@uid) f ON f.CompanyGUID = t.CompanyGUID
    WHERE t.CabinetId = @cabId AND t.Source = 'FACT_RETARD' AND t.Statut <> 'fait'
      AND NOT EXISTS (SELECT 1 FROM @r r WHERE r.CompanyGUID = t.CompanyGUID);
END
GO
