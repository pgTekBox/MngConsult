-- =============================================================================
-- T483 : Ma journée — une tâche par facture en retard, clients ET fournisseurs
--   Remplace la tâche par dossier de T482 :
--     - T339DossierTache.DocumentId : la facture (T060) d'une tâche créée par l'application ;
--     - s1109SyncTachesFacturesRetard :
--         * 'FACT_RETARD'       « Facture client en retard » : facture client comptabilisée,
--                                non payée, échue (vwCustomersInvoices) ;
--         * 'FACT_FOURN_RETARD' « Facture fournisseur en retard » : facture fournisseur
--                                (types 2, 5) comptabilisée, reste à payer, échue ;
--         * description : numéro · tiers · montant · date d'échéance ; échéance = DueDate ;
--           responsable = celui du dossier ;
--         * mise à jour du montant ; fermeture quand la facture est payée ou n'est plus due ;
--         * « fait » par le comptable : la tâche revient 7 jours plus tard si la facture
--           est toujours en retard ;
--         * les anciennes tâches par dossier (DocumentId NULL) ouvertes sont fermées.
--     - s0956GetJourneeTaches rend aussi Source et DocumentId.
-- =============================================================================
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO

IF COL_LENGTH('dbo.T339DossierTache', 'DocumentId') IS NULL
    ALTER TABLE dbo.T339DossierTache ADD DocumentId INT NULL;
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
                      PRIMARY KEY (Source, DocumentId));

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

    BEGIN TRAN;
    -- 0) Les anciennes tâches par dossier (T482) cèdent la place
    UPDATE dbo.T339DossierTache SET Statut = N'fait', DoneUtc = SYSUTCDATETIME()
     WHERE CabinetId = @cabId AND Source = 'FACT_RETARD' AND DocumentId IS NULL AND Statut <> 'fait';

    -- 1) Mise à jour des tâches ouvertes (montant restant)
    UPDATE t SET Description = r.Description, Echeance = r.Echeance
    FROM dbo.T339DossierTache t
    JOIN @r r ON r.Source = t.Source AND r.DocumentId = t.DocumentId
    WHERE t.CabinetId = @cabId AND t.Statut <> 'fait'
      AND (ISNULL(t.Description, N'') <> r.Description OR ISNULL(t.Echeance, '19000101') <> r.Echeance);

    -- 2) Création : ni tâche ouverte, ni tâche faite depuis moins de 7 jours pour cette facture
    INSERT INTO dbo.T339DossierTache (CabinetId, CompanyGUID, Titre, Description, AssignedUserGUID, Echeance, Statut, CreatedUtc, CreatedBy, Source, DocumentId)
    SELECT @cabId, r.CompanyGUID, r.Titre, r.Description, r.Assigne, r.Echeance, N'afaire', SYSUTCDATETIME(), NULL, r.Source, r.DocumentId
    FROM @r r
    WHERE NOT EXISTS (SELECT 1 FROM dbo.T339DossierTache t
                      WHERE t.CabinetId = @cabId AND t.Source = r.Source AND t.DocumentId = r.DocumentId
                        AND (t.Statut <> 'fait' OR t.DoneUtc > DATEADD(DAY, -7, SYSUTCDATETIME())));

    -- 3) Fermeture : facture payée, plus échue, ou dossier sorti du périmètre de ce membre
    UPDATE t SET Statut = N'fait', DoneUtc = SYSUTCDATETIME()
    FROM dbo.T339DossierTache t
    JOIN dbo.fCabinetDossiers(@uid) f ON f.CompanyGUID = t.CompanyGUID
    WHERE t.CabinetId = @cabId AND t.Source IN ('FACT_RETARD', 'FACT_FOURN_RETARD') AND t.DocumentId IS NOT NULL
      AND t.Statut <> 'fait'
      AND NOT EXISTS (SELECT 1 FROM @r r WHERE r.Source = t.Source AND r.DocumentId = t.DocumentId);
    COMMIT;
END
GO

CREATE OR ALTER PROCEDURE dbo.s0956GetJourneeTaches
    @UserId varchar(200)
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @uid uniqueidentifier;
    SELECT TOP 1 @uid = u.UserGUID
    FROM dbo.T015User u
    JOIN dbo.T332CabinetMembre m ON m.UserGUID = u.UserGUID AND m.IsActive = 1
    WHERE u.email = @UserId AND u.IsDeleted = 0
    ORDER BY m.Id;
    IF @uid IS NULL RETURN;

    SELECT
        t.Id,
        t.Titre,
        t.Description,
        CONVERT(varchar(40), t.CompanyGUID)       AS CompanyGUID,
        dbo.fCompanyName(t.CompanyGUID)            AS DossierNom,
        CONVERT(varchar(40), t.AssignedUserGUID)  AS AssignedUserGUID,
        LTRIM(RTRIM(ISNULL(au.FirstName, N'') + N' ' + ISNULL(au.LastName, N''))) AS AssignedNom,
        DATEDIFF(DAY, CAST(GETDATE() AS date), t.Echeance) AS Jours,
        t.Statut,
        t.Source,
        t.DocumentId
    FROM dbo.T339DossierTache t
    JOIN dbo.fCabinetDossiers(@uid) f ON f.CompanyGUID = t.CompanyGUID
    LEFT JOIN dbo.T015User au ON au.UserGUID = t.AssignedUserGUID
    ORDER BY ISNULL(t.Echeance, '9999-12-31'), t.Id;
END
GO
