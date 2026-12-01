-- =============================================================================
-- T430 : invitation d'un client — courriel pour accepter, aussi pour un client qui a déjà
-- un compte, et courriel de confirmation au client (suite de T428)
--   T345InvitationClient.ExistantUserId : le compte invité, s'il existait déjà
--   s1057 : invite aussi l'administrateur d'une compagnie sans comptable
--           (@ErrorCode 1 = ne peut pas être invité, 5 = déjà votre client)
--   s1059 : + ExistantUserId, Entreprise
--   s1062 : ne relie que les nouveaux comptes
--   s1063 : + le compte du client et les coordonnées du cabinet (courriel au client)
--   s1064AccepterInvitation : le client qui a déjà un compte accepte ; PaiementOk = son
--           abonnement est payé (ou en essai), il peut être associé tout de suite (s1063)
-- =============================================================================
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF COL_LENGTH('dbo.T345InvitationClient', 'ExistantUserId') IS NULL
    ALTER TABLE dbo.T345InvitationClient ADD ExistantUserId INT NULL;
GO

CREATE OR ALTER PROCEDURE dbo.s1057CreerInvitationClient
    @UserId    VARCHAR(200),
    @Email     NVARCHAR(200),
    @Langue    VARCHAR(5),
    @NewId     INT OUTPUT,
    @ErrorCode INT OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    SET @NewId = 0; SET @ErrorCode = 0;
    SET @Email = LOWER(LTRIM(RTRIM(@Email)));

    DECLARE @par INT, @cabId INT, @role NVARCHAR(20);
    SELECT TOP 1 @par = u.Id, @cabId = m.CabinetId, @role = m.Role
    FROM dbo.T015User u
    JOIN dbo.T332CabinetMembre m ON m.UserGUID = u.UserGUID AND m.IsActive = 1
    JOIN dbo.T331Cabinet c       ON c.Id = m.CabinetId AND c.IsActive = 1 AND c.IsDeleted = 0
    WHERE u.Email = @UserId AND u.IsDeleted = 0
    ORDER BY m.Id;
    IF @cabId IS NULL OR @role NOT IN ('admin', 'solo') BEGIN SET @ErrorCode = 2; RETURN; END
    -- Le courriel a déjà un compte : on peut l'inviter si c'est l'administrateur d'une
    -- compagnie sans comptable (il n'aura qu'à accepter).
    DECLARE @existant INT = NULL, @comptable UNIQUEIDENTIFIER;
    IF EXISTS (SELECT 1 FROM dbo.T015User WHERE Email = @Email AND IsDeleted = 0)
    BEGIN
        SELECT TOP 1 @existant = u.Id, @comptable = k.ComptableGUID
        FROM dbo.T015User u JOIN dbo.T010Company k ON k.CompanyGUID = u.CompanyGUID
        WHERE u.Email = @Email AND u.IsDeleted = 0 AND u.IsAdmin = 1 AND ISNULL(u.isAccountant, 0) = 0
        ORDER BY u.Id;
        IF @existant IS NULL OR (SELECT COUNT(*) FROM dbo.T015User WHERE Email = @Email AND IsDeleted = 0) > 1
            BEGIN SET @ErrorCode = 1; RETURN; END
        IF @comptable IN (SELECT UserGUID FROM dbo.T332CabinetMembre WHERE CabinetId = @cabId AND IsActive = 1)
            BEGIN SET @ErrorCode = 5; RETURN; END
        IF @comptable IS NOT NULL BEGIN SET @ErrorCode = 1; RETURN; END
    END

    BEGIN TRANSACTION;
    IF EXISTS (SELECT 1 FROM dbo.T345InvitationClient WITH (UPDLOCK, HOLDLOCK)
               WHERE CabinetId = @cabId AND Email = @Email AND Statut IN ('envoyee', 'inscrite'))
        SET @ErrorCode = 4;
    ELSE IF (SELECT COUNT(*) FROM dbo.T345InvitationClient
             WHERE CabinetId = @cabId AND CreatedUtc > DATEADD(DAY, -1, SYSUTCDATETIME())) >= 100
        SET @ErrorCode = 3;
    ELSE
    BEGIN
        INSERT INTO dbo.T345InvitationClient (CabinetId, ParUserId, Email, Langue, ExistantUserId, ExpireUtc)
        VALUES (@cabId, @par, @Email, CASE WHEN @Langue IN ('en', 'es') THEN @Langue ELSE 'fr' END, @existant, DATEADD(DAY, 30, SYSUTCDATETIME()));
        SET @NewId = SCOPE_IDENTITY();
    END
    COMMIT TRANSACTION;
END
GO

CREATE OR ALTER PROCEDURE dbo.s1059GetInvitationClient
    @Jeton UNIQUEIDENTIFIER = NULL,
    @Id    INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SELECT i.Id, i.Jeton, i.Email, i.Langue, i.ExpireUtc, i.ExistantUserId,
           CASE WHEN i.ExistantUserId IS NULL THEN NULL ELSE dbo.fCompanyName(ex.CompanyGUID) END AS Entreprise,
           LTRIM(RTRIM(ISNULL(p.FirstName, N'') + N' ' + ISNULL(p.LastName, N''))) AS ParNom,
           cab.Nom AS CabinetNom, cab.Responsable, cab.Courriel AS CabinetCourriel,
           cab.Telephone AS CabinetTelephone, cab.SiteWeb AS CabinetSite, cab.Ville AS CabinetVille, cab.Province AS CabinetProvince
    FROM dbo.T345InvitationClient i
    JOIN dbo.T331Cabinet cab ON cab.Id = i.CabinetId AND cab.IsActive = 1 AND cab.IsDeleted = 0
    JOIN dbo.T015User p      ON p.Id = i.ParUserId
    LEFT JOIN dbo.T015User ex ON ex.Id = i.ExistantUserId AND ex.IsDeleted = 0
    WHERE (i.Jeton = @Jeton OR i.Id = @Id)
      AND i.Statut = 'envoyee' AND i.ExpireUtc > SYSUTCDATETIME();
END
GO

CREATE OR ALTER PROCEDURE dbo.s1062LierInvitation
    @NewUserId INT,
    @Jeton     UNIQUEIDENTIFIER = NULL
AS
BEGIN
    SET NOCOUNT ON;
    UPDATE dbo.T345InvitationClient SET Statut = 'inscrite', ClientUserId = @NewUserId
    WHERE Id = (SELECT TOP 1 i.Id
                FROM dbo.T345InvitationClient i
                JOIN dbo.T331Cabinet cab ON cab.Id = i.CabinetId AND cab.IsActive = 1 AND cab.IsDeleted = 0
                JOIN dbo.T015User u      ON u.Id = @NewUserId
                WHERE i.Statut = 'envoyee' AND i.ExistantUserId IS NULL AND i.ExpireUtc > SYSUTCDATETIME()
                  AND (i.Jeton = @Jeton OR i.Email = u.Email)
                ORDER BY CASE WHEN i.Jeton = @Jeton THEN 0 ELSE 1 END, i.Id DESC)
      AND Statut = 'envoyee';
END
GO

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
               cl.Email AS ClientCompte, cl.FirstName AS ClientPrenom, i.ExistantUserId,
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

    SELECT i.ClientUserId, cab.Nom AS CabinetNom,
           CAST(CASE WHEN EXISTS (SELECT 1 FROM dbo.T020Subscription s
                                  WHERE s.CompanyGUID = u.CompanyGUID AND s.Status IN ('active', 'trialing', 'trial') AND ISNULL(s.IsDeleted, 0) = 0)
                     THEN 1 ELSE 0 END AS BIT) AS PaiementOk
    FROM dbo.T345InvitationClient i
    JOIN dbo.T331Cabinet cab ON cab.Id = i.CabinetId
    JOIN dbo.T015User u      ON u.Id = i.ClientUserId
    WHERE i.Jeton = @Jeton;
END
GO
