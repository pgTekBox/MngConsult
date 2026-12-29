-- =============================================================================
-- T568 — Ma journée : boîte « Activités de 60 » (remplace « Échéances des 30
-- prochains jours »). Les activités de 60 sont les entrées du journal des dossiers
-- (T340DossierJournal) sans auteur (UserGUID NULL), dans le périmètre du membre
-- (fCabinetDossiers), des 12 derniers mois. Type = famille de l'activité
-- (depenses, relances, paiements, banque, paie, taxes, livres…).
-- Responsable = le membre qui suit le dossier (T334CabinetDossier), sinon le
-- comptable de la compagnie.
-- =============================================================================
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

CREATE OR ALTER PROCEDURE dbo.s1191ListJournee60
    @UserId varchar(200)
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @uid uniqueidentifier, @cab int;
    SELECT TOP 1 @uid = u.UserGUID, @cab = m.CabinetId
    FROM dbo.T015User u
    JOIN dbo.T332CabinetMembre m ON m.UserGUID = u.UserGUID AND m.IsActive = 1
    WHERE u.email = @UserId AND u.IsDeleted = 0
    ORDER BY m.Id;
    IF @uid IS NULL RETURN;

    SELECT TOP 500
        j.Id,
        j.Utc,
        LOWER(LTRIM(RTRIM(ISNULL(j.[Type], N'')))) AS [Type],
        j.Texte,
        dbo.fCompanyName(j.CompanyGUID) AS ClientNom,
        COALESCE(NULLIF(LTRIM(RTRIM(ISNULL(ua.FirstName, N'') + N' ' + ISNULL(ua.LastName, N''))), N''),
                 NULLIF(LTRIM(RTRIM(ISNULL(uc.FirstName, N'') + N' ' + ISNULL(uc.LastName, N''))), N''), N'') AS RespNom
    FROM dbo.T340DossierJournal j
    JOIN dbo.fCabinetDossiers(@uid) f ON f.CompanyGUID = j.CompanyGUID
    OUTER APPLY (SELECT TOP 1 x.AssignedUserGUID FROM dbo.T334CabinetDossier x
                 WHERE x.CabinetId = @cab AND x.CompanyGUID = j.CompanyGUID ORDER BY x.Id) d
    LEFT JOIN dbo.T015User ua ON ua.UserGUID = d.AssignedUserGUID
    LEFT JOIN dbo.T010Company c ON c.CompanyGUID = j.CompanyGUID
    LEFT JOIN dbo.T015User uc ON uc.UserGUID = c.ComptableGUID
    WHERE j.UserGUID IS NULL
      AND j.Utc >= DATEADD(month, -12, SYSUTCDATETIME())
    ORDER BY j.Utc DESC, j.Id DESC;
END
GO
