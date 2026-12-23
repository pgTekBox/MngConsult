-- =============================================================================
-- T565 — Ma journée du cabinet : encaissements et décaissements (nouvelle maquette)
--
-- Les boîtes « Encaissements à recevoir » et « Décaissements à payer » montrent
-- désormais toutes les factures ouvertes des dossiers du cabinet dont l'échéance
-- tombe dans les 12 prochains mois (plus toutes celles en retard), et non plus
-- seulement les factures en retard. L'écran filtre ensuite l'horizon (1, 3, 6 ou
-- 12 mois, ou en retard seulement) et regroupe par client, responsable ou
-- responsabilité.
--
-- s1183ListJourneeFactures : même forme de lignes que s0956 (colonnes Fac*,
-- dernière relance, réponse Stripe) + Responsabilite = paramètre « Qui fait
-- quoi » du dossier : QFQ:ALL-S-03 (encaissement) pour les factures clients,
-- QFQ:ALL-S-11 (payer les fournisseurs) pour les factures fournisseurs
-- (moi = Client, cabinet = Cabinet, moi+cabinet = Partagé ; défaut Client).
-- Id = la tâche T339 ouverte de la facture (factures en retard), sinon 0.
-- Lecture seule.
-- =============================================================================
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

CREATE OR ALTER PROCEDURE dbo.s1183ListJourneeFactures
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
    DECLARE @fin date = DATEADD(MONTH, 12, @auj);

    DECLARE @f TABLE (Source nvarchar(30), DocumentId int, CompanyGUID uniqueidentifier, Montant decimal(18,2),
                      Echeance date, Tiers nvarchar(300), PRIMARY KEY (Source, DocumentId));

    -- Factures clients ouvertes (mêmes règles que s1109, sans la condition « en retard »)
    INSERT INTO @f
    SELECT N'FACT_RETARD', v.Id, v.CompanyGUID, ISNULL(v.ResteAPayer, 0),
           CAST(COALESCE(v.DueDate, v.DocumentDate) AS date), v.NameRaw
    FROM dbo.fCabinetDossiers(@uid) f
    JOIN dbo.vwCustomersInvoices v ON v.CompanyGUID = f.CompanyGUID
    WHERE v.ComptabilisationStatus = 'COMPTABILISE'
      AND ISNULL(v.ResteAPayer, 0) > 0.005
      AND v.StatutPaiement <> 'PAYEE'
      AND CAST(COALESCE(v.DueDate, v.DocumentDate) AS date) <= @fin;

    -- Factures fournisseurs ouvertes (types 2 et 5, décaissements non annulés)
    INSERT INTO @f
    SELECT N'FACT_FOURN_RETARD', d.Id, d.CompanyGUID, ISNULL(d.Total, 0) - ISNULL(pc.Paye, 0),
           CAST(COALESCE(d.DueDate, d.DocumentDate) AS date), d.Name
    FROM dbo.fCabinetDossiers(@uid) f
    JOIN dbo.T060Document d ON d.CompanyGUID = f.CompanyGUID
    OUTER APPLY (SELECT SUM(rd.MontantImpute) AS Paye
                 FROM dbo.T141ReglementDocument rd
                 JOIN dbo.T140Reglement rg ON rg.Id = rd.ReglementId
                 WHERE rd.DocumentId = d.Id AND rg.Statut <> 'ANNULE' AND rg.Sens = 'DECAISSEMENT') pc
    WHERE d.DocumentTypeId IN (2, 5)
      AND d.ComptabilisationStatus = 'COMPTABILISE'
      AND ISNULL(d.Total, 0) - ISNULL(pc.Paye, 0) > 0.005
      AND CAST(COALESCE(d.DueDate, d.DocumentDate) AS date) <= @fin;

    SELECT
        ISNULL(t.Id, 0)                                  AS Id,
        CASE WHEN x.Source = N'FACT_RETARD' THEN N'Encaissement à recevoir' ELSE N'Décaissement à payer' END AS Titre,
        CONVERT(nvarchar(400), N'')                      AS Description,
        CONVERT(varchar(40), x.CompanyGUID)              AS CompanyGUID,
        dbo.fCompanyName(x.CompanyGUID)                  AS DossierNom,
        CONVERT(varchar(40), cd.AssignedUserGUID)        AS AssignedUserGUID,
        LTRIM(RTRIM(ISNULL(au.FirstName, N'') + N' ' + ISNULL(au.LastName, N''))) AS AssignedNom,
        DATEDIFF(DAY, @auj, x.Echeance)                  AS Jours,
        N'afaire'                                        AS Statut,
        x.Source,
        x.DocumentId,
        ISNULL(NULLIF(d.DocumentNumber, N''), CONVERT(nvarchar(20), d.Id)) AS FacNumero,
        COALESCE(NULLIF(x.Tiers, N''), d.Name, N'')      AS FacTiers,
        CAST(d.DocumentDate AS date)                     AS FacDate,
        x.Echeance                                       AS FacEcheance,
        x.Montant                                        AS FacMontant,
        COALESCE(NULLIF(LTRIM(RTRIM(d.Email)), N''), adr.Email, N'') AS FacCourriel,
        COALESCE(adr.Attention, NULLIF(LTRIM(RTRIM(ISNULL(p.FirstName, N'') + N' ' + ISNULL(p.LastName, N''))), N''), N'') AS FacContact,
        COALESCE(NULLIF(LTRIM(RTRIM(d.Phone)), N''), NULLIF(LTRIM(RTRIM(p.Mobile)), N''), adr.Phone, NULLIF(LTRIM(RTRIM(p.AltPhone)), N''), N'') AS FacTel,
        rel.EnvoyeLe                                     AS DernierRelance,
        rel.Canal                                        AS DernierRelanceCanal,
        stp.Reponse                                      AS FacStripe,
        stp.ReponduLe                                    AS FacStripeLe,
        stp.Envoye                                       AS FacStripeDemande,
        ISNULL(NULLIF(LTRIM(RTRIM(qv.sVal)), N''), N'moi') AS Responsabilite
    FROM @f x
    JOIN dbo.T060Document d ON d.Id = x.DocumentId AND d.CompanyGUID = x.CompanyGUID
    LEFT JOIN dbo.T050Party p ON p.PartyGUID = d.PartyGUID
    OUTER APPLY (SELECT TOP 1 NULLIF(LTRIM(RTRIM(a.Email)), N'') AS Email, NULLIF(LTRIM(RTRIM(a.Phone)), N'') AS Phone,
                        NULLIF(LTRIM(RTRIM(a.Attention)), N'') AS Attention
                 FROM dbo.T054PartyAddress a
                 WHERE a.PartyId = p.Id
                   AND (NULLIF(LTRIM(RTRIM(a.Email)), N'') IS NOT NULL OR NULLIF(LTRIM(RTRIM(a.Phone)), N'') IS NOT NULL)
                 ORDER BY a.Id) adr
    LEFT JOIN dbo.T334CabinetDossier cd ON cd.CompanyGUID = x.CompanyGUID AND cd.CabinetId = @cabId
    LEFT JOIN dbo.T015User au ON au.UserGUID = cd.AssignedUserGUID
    OUTER APPLY (SELECT TOP 1 tt.Id FROM dbo.T339DossierTache tt
                 WHERE tt.CabinetId = @cabId AND tt.Source = x.Source AND tt.DocumentId = x.DocumentId
                   AND tt.CompanyGUID = x.CompanyGUID AND tt.Statut <> 'fait'
                 ORDER BY tt.Id DESC) t
    OUTER APPLY (SELECT TOP 1 r.EnvoyeLe, r.Canal FROM dbo.T206RappelFacture r
                 WHERE r.DocumentId = x.DocumentId AND r.CompanyGUID = x.CompanyGUID
                 ORDER BY r.EnvoyeLe DESC) rel
    OUTER APPLY (SELECT TOP 1 cf.Reponse, cf.ReponduLe, 1 AS Envoye FROM dbo.T490CourrielFournisseur cf
                 WHERE x.Source = N'FACT_FOURN_RETARD' AND cf.DocumentId = x.DocumentId AND cf.CompanyGUID = x.CompanyGUID
                 ORDER BY CASE WHEN cf.Reponse IS NULL THEN 1 ELSE 0 END, ISNULL(cf.ReponduLe, cf.EnvoyeLe) DESC) stp
    OUTER APPLY (SELECT TOP 1 v.sVal
                 FROM dbo.T100ParamComptable c
                 JOIN dbo.T101ParamValues v ON v.T100Id = c.Id AND v.CompanyGUID = c.CompanyGUID
                 WHERE c.CompanyGUID = x.CompanyGUID
                   AND c.ShortName = CASE WHEN x.Source = N'FACT_RETARD' THEN 'QFQ:ALL-S-03' ELSE 'QFQ:ALL-S-11' END) qv
    ORDER BY x.Echeance, x.DocumentId;
END
GO
