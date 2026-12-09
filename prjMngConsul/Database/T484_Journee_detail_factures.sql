-- =============================================================================
-- T484 : Ma journée — le détail de chaque facture en retard
--   s0956GetJourneeTaches rend aussi, pour une tâche FACT_RETARD / FACT_FOURN_RETARD :
--     FacNumero   numéro de la facture (ou son Id si elle n'en a pas) ;
--     FacTiers    client (factures clients) ou fournisseur ;
--     FacDate     date de facturation (T060.DocumentDate) ;
--     FacEcheance date d'échéance (T060.DueDate) ;
--     FacMontant  reste à recevoir (vwCustomersInvoices.ResteAPayer) ou à payer
--                 (Total - décaissements non annulés).
--   L'écran « Encaissements à recevoir » se déplie par client, puis par facture.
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
        fac.FacMontant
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
                 ELSE ISNULL(d.Total, 0) - ISNULL(pc.Paye, 0) END              AS FacMontant
        FROM dbo.T060Document d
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
    ORDER BY ISNULL(t.Echeance, '9999-12-31'), t.Id;
END
GO
