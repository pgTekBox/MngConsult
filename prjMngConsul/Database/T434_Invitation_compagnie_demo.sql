-- =============================================================================
-- T434 : invitation acceptée par une compagnie de démonstration (suite de T430)
-- Une compagnie de démo n'a jamais d'abonnement : son acceptation restait « paiement à
-- faire » et elle n'était jamais associée au cabinet.
--   fAbonnementOk(compagnie)        : abonnement payé ou à l'essai, ou compagnie de démo
--   s1064AccepterInvitation         : PaiementOk = fAbonnementOk
--   s1070GetInvitationAcceptee      : l'invitation acceptée d'une compagnie sans comptable
--     (CabinetNom, ClientUserId, PaiementOk), pour « Mon cabinet comptable »
-- =============================================================================
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION dbo.fAbonnementOk (@CompanyGUID UNIQUEIDENTIFIER)
RETURNS BIT
AS
BEGIN
    RETURN CASE WHEN EXISTS (SELECT 1 FROM dbo.T020Subscription s
                             WHERE s.CompanyGUID = @CompanyGUID AND s.Status IN ('active', 'trialing', 'trial') AND ISNULL(s.IsDeleted, 0) = 0)
                  OR EXISTS (SELECT 1 FROM dbo.fnDemoCompanies() d WHERE d.CompanyGUID = @CompanyGUID)
                THEN 1 ELSE 0 END;
END
GO

CREATE OR ALTER PROCEDURE dbo.s1064AccepterInvitation
    @Jeton UNIQUEIDENTIFIER
AS
BEGIN
    SET NOCOUNT ON;
    UPDATE i SET Statut = 'inscrite', ClientUserId = i.ExistantUserId
    FROM dbo.T345InvitationClient i
    JOIN dbo.T331Cabinet cab ON cab.Id = i.CabinetId AND cab.IsActive = 1 AND cab.IsDeleted = 0
    JOIN dbo.T015User u      ON u.Id = i.ExistantUserId AND u.IsDeleted = 0 AND u.IsAdmin = 1
    JOIN dbo.T010Company k   ON k.CompanyGUID = u.CompanyGUID AND k.ComptableGUID IS NULL
    WHERE i.Jeton = @Jeton AND i.Statut = 'envoyee' AND i.ExpireUtc > SYSUTCDATETIME();
    IF @@ROWCOUNT = 0 RETURN;   -- plus valable : aucune ligne

    SELECT i.ClientUserId, cab.Nom AS CabinetNom, dbo.fAbonnementOk(u.CompanyGUID) AS PaiementOk
    FROM dbo.T345InvitationClient i
    JOIN dbo.T331Cabinet cab ON cab.Id = i.CabinetId
    JOIN dbo.T015User u      ON u.Id = i.ClientUserId
    WHERE i.Jeton = @Jeton;
END
GO

CREATE OR ALTER PROCEDURE dbo.s1070GetInvitationAcceptee
    @CompanyGUID UNIQUEIDENTIFIER
AS
BEGIN
    SET NOCOUNT ON;
    SELECT TOP 1 i.ClientUserId, cab.Nom AS CabinetNom, dbo.fAbonnementOk(k.CompanyGUID) AS PaiementOk
    FROM dbo.T010Company k
    JOIN dbo.T015User u             ON u.CompanyGUID = k.CompanyGUID AND u.IsDeleted = 0
    JOIN dbo.T345InvitationClient i ON i.ClientUserId = u.Id AND i.Statut = 'inscrite'
    JOIN dbo.T331Cabinet cab        ON cab.Id = i.CabinetId AND cab.IsActive = 1 AND cab.IsDeleted = 0
    WHERE k.CompanyGUID = @CompanyGUID AND k.ComptableGUID IS NULL
    ORDER BY i.Id DESC;
END
GO
