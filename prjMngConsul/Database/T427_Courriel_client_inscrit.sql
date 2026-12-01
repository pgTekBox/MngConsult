-- =============================================================================
-- T427 : courriel de validation du client inscrit par son cabinet (suite de T426)
--   s1056GetInscriptionCourriel : tout ce que le courriel explique (client, personne
--     et cabinet qui ont créé le compte, forfait dans la langue, validité du lien)
--   s0925GetMembreByInviteToken : + Entreprise et CabinetInscripteur, quand le jeton est
--     celui d'un client inscrit par un cabinet (la page d'invitation le dit)
-- =============================================================================
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE dbo.s1056GetInscriptionCourriel
    @Id INT
AS
BEGIN
    SET NOCOUNT ON;
    SELECT i.Id, i.Langue, i.PlanCode, i.CreatedUtc,
           c.Email, c.FirstName, c.LastName, c.ActivationExpires,
           dbo.fCompanyName(i.CompanyGUID) AS Entreprise,
           LTRIM(RTRIM(ISNULL(p.FirstName, N'') + N' ' + ISNULL(p.LastName, N''))) AS ParNom,
           cab.Nom AS CabinetNom, cab.Responsable, cab.Courriel AS CabinetCourriel,
           cab.Telephone AS CabinetTelephone, cab.SiteWeb AS CabinetSite, cab.Ville AS CabinetVille, cab.Province AS CabinetProvince
    FROM dbo.T344InscriptionClient i
    JOIN dbo.T015User c      ON c.Id = i.ClientUserId
    JOIN dbo.T015User p      ON p.Id = i.PayeurUserId
    JOIN dbo.T331Cabinet cab ON cab.Id = i.CabinetId
    WHERE i.Id = @Id;
END
GO

CREATE OR ALTER PROCEDURE dbo.s0925GetMembreByInviteToken
    @Token uniqueidentifier
AS
BEGIN
    SET NOCOUNT ON;
    SELECT u.Email, u.FirstName, u.LastName, cab.Nom AS CabinetNom,
           ins.Entreprise, ins.CabinetInscripteur
    FROM dbo.T015User u
    LEFT JOIN dbo.T332CabinetMembre m ON m.UserGUID = u.UserGUID AND m.IsActive = 1
    LEFT JOIN dbo.T331Cabinet cab     ON cab.Id = m.CabinetId
    OUTER APPLY (SELECT TOP 1 dbo.fCompanyName(i.CompanyGUID) AS Entreprise, k.Nom AS CabinetInscripteur
                 FROM dbo.T344InscriptionClient i JOIN dbo.T331Cabinet k ON k.Id = i.CabinetId
                 WHERE i.ClientUserId = u.Id ORDER BY i.Id DESC) ins
    WHERE u.ActivationToken = @Token
      AND u.IsDeleted = 0
      AND u.IsActive = 0
      AND u.ActivationExpires > GETDATE();
END
GO
