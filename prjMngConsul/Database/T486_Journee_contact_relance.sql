-- =============================================================================
-- T486 : Ma journée — courriel, responsable chez le client et dernière relance
--   s0956GetJourneeTaches rend aussi, pour une tâche FACT_RETARD / FACT_FOURN_RETARD :
--     FacCourriel  courriel de la facture, sinon celui de la fiche du tiers (1re adresse) ;
--     FacContact   responsable chez le tiers (Attention de l adresse, sinon prénom + nom) ;
--     FacTel       téléphone (facture, cellulaire, adresse, autre) ;
--     DernierRelance / DernierRelanceCanal : le dernier rappel inscrit (T206RappelFacture).
-- =============================================================================
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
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
        t.DocumentId,
        fac.FacNumero,
        fac.FacTiers,
        fac.FacDate,
        fac.FacEcheance,
        fac.FacMontant,
        fac.FacCourriel,
        fac.FacContact,
        fac.FacTel,
        rel.EnvoyeLe AS DernierRelance,
        rel.Canal    AS DernierRelanceCanal
    FROM dbo.T339DossierTache t
    JOIN dbo.fCabinetDossiers(@uid) f ON f.CompanyGUID = t.CompanyGUID
    LEFT JOIN dbo.T015User au ON au.UserGUID = t.AssignedUserGUID
    OUTER APPLY (
        SELECT
            ISNULL(NULLIF(d.DocumentNumber, N''), CONVERT(nvarchar(20), d.Id)) AS FacNumero,
            COALESCE(NULLIF(v.NameRaw, N''), d.Name, N'')                      AS FacTiers,
            CAST(d.DocumentDate AS date)                                       AS FacDate,
            CAST(d.DueDate AS date)                                            AS FacEcheance,
            CASE WHEN t.Source = N'FACT_RETARD' THEN ISNULL(v.ResteAPayer, 0)
                 ELSE ISNULL(d.Total, 0) - ISNULL(pc.Paye, 0) END              AS FacMontant,
            COALESCE(NULLIF(LTRIM(RTRIM(d.Email)), N''), adr.Email, N'')                       AS FacCourriel,
            COALESCE(adr.Attention, NULLIF(LTRIM(RTRIM(ISNULL(p.FirstName, N'') + N' ' + ISNULL(p.LastName, N''))), N''), N'') AS FacContact,
            COALESCE(NULLIF(LTRIM(RTRIM(d.Phone)), N''), NULLIF(LTRIM(RTRIM(p.Mobile)), N''), adr.Phone, NULLIF(LTRIM(RTRIM(p.AltPhone)), N''), N'') AS FacTel
        FROM dbo.T060Document d
        LEFT JOIN dbo.T050Party p ON p.PartyGUID = d.PartyGUID
        OUTER APPLY (SELECT TOP 1 NULLIF(LTRIM(RTRIM(a.Email)), N'') AS Email, NULLIF(LTRIM(RTRIM(a.Phone)), N'') AS Phone,
                            NULLIF(LTRIM(RTRIM(a.Attention)), N'') AS Attention
                     FROM dbo.T054PartyAddress a
                     WHERE a.PartyId = p.Id
                       AND (NULLIF(LTRIM(RTRIM(a.Email)), N'') IS NOT NULL OR NULLIF(LTRIM(RTRIM(a.Phone)), N'') IS NOT NULL)
                     ORDER BY a.Id) adr
        LEFT JOIN dbo.vwCustomersInvoices v ON t.Source = N'FACT_RETARD' AND v.Id = d.Id
        OUTER APPLY (SELECT SUM(rd.MontantImpute) AS Paye
                     FROM dbo.T141ReglementDocument rd
                     JOIN dbo.T140Reglement rg ON rg.Id = rd.ReglementId
                     WHERE t.Source = N'FACT_FOURN_RETARD' AND rd.DocumentId = d.Id
                       AND rg.Statut <> 'ANNULE' AND rg.Sens = 'DECAISSEMENT') pc
        WHERE d.Id = t.DocumentId
          AND d.CompanyGUID = t.CompanyGUID
          AND t.Source IN (N'FACT_RETARD', N'FACT_FOURN_RETARD')
    ) fac
    OUTER APPLY (SELECT TOP 1 r.EnvoyeLe, r.Canal FROM dbo.T206RappelFacture r
                 WHERE r.DocumentId = t.DocumentId AND r.CompanyGUID = t.CompanyGUID
                 ORDER BY r.EnvoyeLe DESC) rel
    ORDER BY ISNULL(t.Echeance, '9999-12-31'), t.Id;
END
GO
