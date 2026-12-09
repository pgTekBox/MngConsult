-- =============================================================================
-- T489 : les tâches automatiques de factures en retard (FACT_RETARD / FACT_FOURN_RETARD)
--        suivent le responsable ACTUEL du dossier (T334CabinetDossier.AssignedUserGUID).
--        Avant : attribuées à la création seulement ; après une réattribution du dossier,
--        elles restaient chez l'ancien employé et le nouveau ne les voyait pas dans Ma journée.
-- s1109SyncTachesFacturesRetard : l'étape 1 met aussi à jour AssignedUserGUID.
-- =============================================================================
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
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

    -- 1) Mise à jour des tâches ouvertes (montant restant) et (T489) de leur responsable :
    --    une tâche automatique de facture en retard suit l'employé à qui le dossier est attribué
    --    aujourd'hui (sinon elle resterait chez l'ancien responsable, invisible pour le nouveau).
    UPDATE t SET Description = r.Description, Echeance = r.Echeance,
                 AssignedUserGUID = ISNULL(r.Assigne, t.AssignedUserGUID)
    FROM dbo.T339DossierTache t
    JOIN @r r ON r.Source = t.Source AND r.DocumentId = t.DocumentId
    WHERE t.CabinetId = @cabId AND t.Statut <> 'fait'
      AND (ISNULL(t.Description, N'') <> r.Description OR ISNULL(t.Echeance, '19000101') <> r.Echeance
           OR (r.Assigne IS NOT NULL AND ISNULL(t.AssignedUserGUID, '00000000-0000-0000-0000-000000000000') <> r.Assigne));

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
