-- =============================================================================
-- T575 — Ma journée du cabinet, boîte « Encaissements à recevoir » : montant reçu
--        et liste des encaissements reçus d'une facture.
--
--   s1183 : rend aussi FacTotal (total de la facture) et FacRecu (déjà reçu ou
--           déjà payé : règlements non annulés imputés à la facture).
--   s1196 : les encaissements (ou décaissements) imputés à une facture d'un
--           dossier du cabinet du membre ; lecture seule.
-- =============================================================================
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- s1183 : FacTotal et FacRecu.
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
                      Echeance date, Tiers nvarchar(300), Total decimal(18,2), Recu decimal(18,2), PRIMARY KEY (Source, DocumentId));

    -- Factures clients ouvertes (mêmes règles que s1109, sans la condition « en retard »)
    INSERT INTO @f
    SELECT N'FACT_RETARD', v.Id, v.CompanyGUID, ISNULL(v.ResteAPayer, 0),
           CAST(COALESCE(v.DueDate, v.DocumentDate) AS date), v.NameRaw, ISNULL(v.Total, 0), ISNULL(v.DejaRecu, 0)
    FROM dbo.fCabinetDossiers(@uid) f
    JOIN dbo.vwCustomersInvoices v ON v.CompanyGUID = f.CompanyGUID
    WHERE v.ComptabilisationStatus = 'COMPTABILISE'
      AND ISNULL(v.ResteAPayer, 0) > 0.005
      AND v.StatutPaiement <> 'PAYEE'
      AND CAST(COALESCE(v.DueDate, v.DocumentDate) AS date) <= @fin;

    -- Factures fournisseurs ouvertes (types 2 et 5, décaissements non annulés)
    INSERT INTO @f
    SELECT N'FACT_FOURN_RETARD', d.Id, d.CompanyGUID, ISNULL(d.Total, 0) - ISNULL(pc.Paye, 0),
           CAST(COALESCE(d.DueDate, d.DocumentDate) AS date), d.Name, ISNULL(d.Total, 0), ISNULL(pc.Paye, 0)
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
        x.Total                                          AS FacTotal,
        x.Recu                                           AS FacRecu,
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

-- s1196 : les encaissements reçus pour une facture d'un dossier du cabinet du membre
-- (règlements non annulés imputés à la facture), du plus récent au plus ancien.
CREATE OR ALTER PROCEDURE dbo.s1196ListFactureEncaissements
    @UserId      varchar(200),
    @CompanyGUID uniqueidentifier,
    @DocumentId  int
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
    IF NOT EXISTS (SELECT 1 FROM dbo.fCabinetDossiers(@uid) f WHERE f.CompanyGUID = @CompanyGUID) RETURN;

    SELECT rg.Id, rg.DateReglement, rg.TypeReglement, rg.Reference, rg.Sens,
           rd.MontantImpute, rg.Montant AS MontantReglement, rg.Statut
    FROM dbo.T060Document d
    JOIN dbo.T141ReglementDocument rd ON rd.DocumentId = d.Id
    JOIN dbo.T140Reglement rg ON rg.Id = rd.ReglementId AND rg.CompanyGUID = d.CompanyGUID
    WHERE d.Id = @DocumentId AND d.CompanyGUID = @CompanyGUID
      AND rg.Statut <> 'ANNULE'
      AND rg.Sens = CASE WHEN d.DocumentTypeId IN (2, 5) THEN 'DECAISSEMENT' ELSE 'ENCAISSEMENT' END
    ORDER BY rg.DateReglement DESC, rg.Id DESC;
END
GO
