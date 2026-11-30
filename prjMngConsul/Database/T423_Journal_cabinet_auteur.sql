-- =============================================================================
-- T423_Journal_cabinet_auteur.sql — Portail comptable
-- s0961GetCabinetJournal (T347) : ParNom est vide seulement si l'entrée n'a pas
-- d'auteur (écrite par 60). Un membre sans nom est désigné par son courriel : il
-- n'est plus pris pour 60. Lecture seule. Idempotent (CREATE OR ALTER).
-- =============================================================================
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO

CREATE OR ALTER PROCEDURE dbo.s0961GetCabinetJournal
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

    SELECT TOP 200
        j.Id,
        j.Utc,
        j.[Type],
        j.Texte,
        CONVERT(varchar(40), j.CompanyGUID) AS CompanyGUID,
        dbo.fCompanyName(j.CompanyGUID)     AS DossierNom,
        CASE WHEN j.UserGUID IS NULL THEN N''
             ELSE COALESCE(NULLIF(LTRIM(RTRIM(ISNULL(u2.FirstName, N'') + N' ' + ISNULL(u2.LastName, N''))), N''),
                           NULLIF(CONVERT(nvarchar(200), u2.email), N''), N'?')
        END AS ParNom
    FROM dbo.T340DossierJournal j
    JOIN dbo.fCabinetDossiers(@uid) f ON f.CompanyGUID = j.CompanyGUID
    LEFT JOIN dbo.T015User u2 ON u2.UserGUID = j.UserGUID
    ORDER BY j.Utc DESC, j.Id DESC;
END
GO
