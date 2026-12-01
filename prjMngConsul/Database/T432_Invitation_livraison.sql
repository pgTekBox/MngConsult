-- =============================================================================
-- T432 : invitation d'un client — joindre la personne, et montrer une livraison refusée
-- Un compte peut avoir un courriel @60sec.ca sans boîte (« 5.1.1 No such user here ») :
-- l'invitation était déposée, jamais livrée, et la page disait « envoyée ».
--   s1067GetCourrielJoignable : le courriel lui-même s'il est joignable ; sinon, pour un
--     compte existant, son courriel de récupération, puis la boîte @60sec.ca de SA
--     compagnie (écran Courriel). '' si aucun.
--   T345InvitationClient.MailId, EnvoyeA ; s1068SetInvitationMail
--   s1058 : + EnvoyeA, Livraison ('ok', 'echec', '' = en cours ou inconnu)
-- =============================================================================
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF COL_LENGTH('dbo.T345InvitationClient', 'MailId') IS NULL
    ALTER TABLE dbo.T345InvitationClient ADD MailId INT NULL, EnvoyeA NVARCHAR(200) NULL;
GO

CREATE OR ALTER FUNCTION dbo.fCourrielJoignable(@Email NVARCHAR(200))
RETURNS BIT
AS
BEGIN
    SET @Email = LTRIM(RTRIM(ISNULL(@Email, N'')));
    IF @Email NOT LIKE N'%_@_%._%' RETURN 0;
    IF @Email NOT LIKE N'%@60sec.ca' RETURN 1;   -- ailleurs : on ne peut pas savoir
    IF EXISTS (SELECT 1 FROM MailService.dbo.SmtpLocalRecipient WHERE LTRIM(RTRIM(Email)) = @Email AND IsActive = 1) RETURN 1;
    RETURN 0;
END
GO

CREATE OR ALTER PROCEDURE dbo.s1067GetCourrielJoignable
    @Email  NVARCHAR(200),
    @UserId INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SELECT TOP 1 x.Courriel
    FROM (SELECT 1 AS Ordre, @Email AS Courriel
          UNION ALL SELECT 2, CAST(u.RecoveryEmail AS NVARCHAR(200)) FROM dbo.T015User u WHERE u.Id = @UserId AND u.IsDeleted = 0 AND u.Email = @Email
          UNION ALL SELECT 3, CAST(k.Sec60Email AS NVARCHAR(200)) FROM dbo.T015User u JOIN dbo.T010Company k ON k.CompanyGUID = u.CompanyGUID
                    WHERE u.Id = @UserId AND u.IsDeleted = 0 AND u.Email = @Email AND u.IsAdmin = 1) x
    WHERE dbo.fCourrielJoignable(x.Courriel) = 1
    ORDER BY x.Ordre;
END
GO

CREATE OR ALTER PROCEDURE dbo.s1068SetInvitationMail
    @Id      INT,
    @MailId  INT,
    @EnvoyeA NVARCHAR(200)
AS
BEGIN
    SET NOCOUNT ON;
    UPDATE dbo.T345InvitationClient SET MailId = @MailId, EnvoyeA = @EnvoyeA WHERE Id = @Id;
END
GO

CREATE OR ALTER PROCEDURE dbo.s1058ListInvitationsClient
    @UserId VARCHAR(200)
AS
BEGIN
    SET NOCOUNT ON;
    SELECT i.Id, i.Email, i.Statut, i.EnvoyeUtc, i.AssocieUtc, i.EnvoyeA,
           CAST(CASE WHEN i.ExpireUtc < SYSUTCDATETIME() THEN 1 ELSE 0 END AS BIT) AS Expiree,
           CASE WHEN i.ClientUserId IS NULL THEN NULL ELSE dbo.fCompanyName(cl.CompanyGUID) END AS Entreprise,
           CASE WHEN s.SendWithSuccess = 1 THEN 'ok' WHEN s.LastError IS NOT NULL AND s.LastError <> '' THEN 'echec'
                WHEN i.Statut = 'envoyee' AND i.MailId IS NULL AND dbo.fCourrielJoignable(i.Email) = 0 THEN 'echec'
                ELSE '' END AS Livraison
    FROM dbo.T015User p
    JOIN dbo.T332CabinetMembre m      ON m.UserGUID = p.UserGUID AND m.IsActive = 1 AND m.Role IN ('admin', 'solo')
    JOIN dbo.T331Cabinet cab          ON cab.Id = m.CabinetId AND cab.IsActive = 1 AND cab.IsDeleted = 0
    JOIN dbo.T345InvitationClient i   ON i.CabinetId = m.CabinetId AND i.Statut <> 'annulee'
    LEFT JOIN dbo.T015User cl         ON cl.Id = i.ClientUserId
    OUTER APPLY (SELECT TOP 1 r.SendWithSuccess, CAST(r.LastError AS NVARCHAR(400)) AS LastError
                 FROM MailService.dbo.T404MailRecipientStatus r WHERE r.MailId = i.MailId ORDER BY r.Id DESC) s
    WHERE p.Email = @UserId AND p.IsDeleted = 0
    ORDER BY CASE i.Statut WHEN 'inscrite' THEN 0 WHEN 'envoyee' THEN 1 ELSE 2 END, i.Id DESC;
END
GO

-- s1063 (T430) : + ClientUserId, pour écrire au client à une adresse joignable
CREATE OR ALTER PROCEDURE dbo.s1063AssocierInvitation
    @ClientUserId INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    DECLARE @id INT, @cabId INT, @par INT, @cg UNIQUEIDENTIFIER, @comptable UNIQUEIDENTIFIER;

    BEGIN TRANSACTION;
    SELECT TOP 1 @id = i.Id, @cabId = i.CabinetId, @par = i.ParUserId, @cg = u.CompanyGUID
    FROM dbo.T345InvitationClient i WITH (UPDLOCK, HOLDLOCK)
    JOIN dbo.T331Cabinet cab ON cab.Id = i.CabinetId AND cab.IsActive = 1 AND cab.IsDeleted = 0
    JOIN dbo.T015User u      ON u.Id = i.ClientUserId AND u.IsDeleted = 0
    WHERE i.ClientUserId = @ClientUserId AND i.Statut = 'inscrite'
    ORDER BY i.Id DESC;

    -- celui qui a invité, sinon (parti depuis) un administrateur du cabinet
    SELECT TOP 1 @comptable = u.UserGUID
    FROM dbo.T332CabinetMembre m JOIN dbo.T015User u ON u.UserGUID = m.UserGUID AND u.IsDeleted = 0
    WHERE m.CabinetId = @cabId AND m.IsActive = 1 AND m.Role IN ('admin', 'solo')
    ORDER BY CASE WHEN u.Id = @par THEN 0 ELSE 1 END, m.Id;

    -- jamais à la place d'un comptable que la compagnie a déjà
    UPDATE dbo.T010Company SET ComptableGUID = @comptable
    WHERE CompanyGUID = @cg AND @comptable IS NOT NULL AND ComptableGUID IS NULL;

    IF @@ROWCOUNT = 1
    BEGIN
        IF NOT EXISTS (SELECT 1 FROM dbo.T334CabinetDossier WHERE CabinetId = @cabId AND CompanyGUID = @cg)
            INSERT INTO dbo.T334CabinetDossier (CabinetId, CompanyGUID, EstNouveau) VALUES (@cabId, @cg, 1);
        UPDATE dbo.T345InvitationClient SET Statut = 'associee', AssocieUtc = SYSUTCDATETIME() WHERE Id = @id;
        COMMIT TRANSACTION;

        SELECT i.Langue, i.Email AS ClientEmail, dbo.fCompanyName(@cg) AS Entreprise, cab.Nom AS CabinetNom,
               u.Email AS ParEmail, u.FirstName AS ParPrenom,
               cl.Email AS ClientCompte, i.ClientUserId, cl.FirstName AS ClientPrenom, i.ExistantUserId,
               cab.Courriel AS CabinetCourriel, cab.Telephone AS CabinetTelephone
        FROM dbo.T345InvitationClient i
        JOIN dbo.T331Cabinet cab ON cab.Id = i.CabinetId
        JOIN dbo.T015User u      ON u.UserGUID = @comptable AND u.IsDeleted = 0
        JOIN dbo.T015User cl     ON cl.Id = i.ClientUserId
        WHERE i.Id = @id;
        RETURN;
    END
    COMMIT TRANSACTION;
END
GO
