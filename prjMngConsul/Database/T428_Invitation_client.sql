-- =============================================================================
-- T428 : Portail comptable, « Inviter un client » (wbfCabInviterClient)
-- Le cabinet invite par courriel ; le client s'inscrit et paie lui-même son abonnement.
-- Au paiement (Stripe Checkout terminé, essai compris), sa compagnie devient un dossier
-- du cabinet.
--   T345InvitationClient : Statut 'envoyee', 'inscrite' (pas encore payé), 'associee',
--                          'annulee'
--   s1057CreerInvitationClient  (@ErrorCode : 0 OK, 1 courriel déjà inscrit, 2 non
--                                autorisé, 3 limite du jour, 4 déjà invité)
--   s1058ListInvitationsClient  : celles du cabinet de l'appelant (admin/solo)
--   s1059GetInvitationClient    : par jeton (page publique), si encore valable
--   s1060RenvoyerInvitation     : nouveau délai de 30 jours, au plus une fois par 5 minutes
--                                (@ErrorCode : 0, 2, 5 introuvable, 6 trop tôt)
--   s1061AnnulerInvitation      : seulement si le client n'est pas inscrit
--   s1062LierInvitation         : à l'inscription, par le jeton, sinon par le courriel
--   s1063AssocierInvitation     : au paiement ; idempotent (une ligne, une seule fois)
-- =============================================================================
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID('dbo.T345InvitationClient', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.T345InvitationClient (
        Id           INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_T345InvitationClient PRIMARY KEY,
        CabinetId    INT               NOT NULL,
        ParUserId    INT               NOT NULL,
        Jeton        UNIQUEIDENTIFIER  NOT NULL CONSTRAINT DF_T345_Jeton DEFAULT (NEWID()),
        Email        NVARCHAR(200)     NOT NULL,
        Langue       VARCHAR(5)        NOT NULL,
        Statut       VARCHAR(10)       NOT NULL CONSTRAINT DF_T345_Statut DEFAULT ('envoyee'),
        ClientUserId INT               NULL,
        CreatedUtc   DATETIME2(0)      NOT NULL CONSTRAINT DF_T345_Cree DEFAULT (SYSUTCDATETIME()),
        EnvoyeUtc    DATETIME2(0)      NOT NULL CONSTRAINT DF_T345_Envoye DEFAULT (SYSUTCDATETIME()),
        ExpireUtc    DATETIME2(0)      NOT NULL,
        AssocieUtc   DATETIME2(0)      NULL
    );
    CREATE UNIQUE INDEX UX_T345_Jeton ON dbo.T345InvitationClient (Jeton);
    CREATE INDEX IX_T345_Cabinet ON dbo.T345InvitationClient (CabinetId);
    CREATE INDEX IX_T345_Client ON dbo.T345InvitationClient (ClientUserId);
END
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
    IF EXISTS (SELECT 1 FROM dbo.T015User WHERE Email = @Email AND IsDeleted = 0) BEGIN SET @ErrorCode = 1; RETURN; END

    BEGIN TRANSACTION;
    IF EXISTS (SELECT 1 FROM dbo.T345InvitationClient WITH (UPDLOCK, HOLDLOCK)
               WHERE CabinetId = @cabId AND Email = @Email AND Statut IN ('envoyee', 'inscrite'))
        SET @ErrorCode = 4;
    ELSE IF (SELECT COUNT(*) FROM dbo.T345InvitationClient
             WHERE CabinetId = @cabId AND CreatedUtc > DATEADD(DAY, -1, SYSUTCDATETIME())) >= 100
        SET @ErrorCode = 3;
    ELSE
    BEGIN
        INSERT INTO dbo.T345InvitationClient (CabinetId, ParUserId, Email, Langue, ExpireUtc)
        VALUES (@cabId, @par, @Email, CASE WHEN @Langue IN ('en', 'es') THEN @Langue ELSE 'fr' END, DATEADD(DAY, 30, SYSUTCDATETIME()));
        SET @NewId = SCOPE_IDENTITY();
    END
    COMMIT TRANSACTION;
END
GO

CREATE OR ALTER PROCEDURE dbo.s1058ListInvitationsClient
    @UserId VARCHAR(200)
AS
BEGIN
    SET NOCOUNT ON;
    SELECT i.Id, i.Email, i.Statut, i.EnvoyeUtc, i.AssocieUtc,
           CAST(CASE WHEN i.ExpireUtc < SYSUTCDATETIME() THEN 1 ELSE 0 END AS BIT) AS Expiree,
           CASE WHEN i.ClientUserId IS NULL THEN NULL ELSE dbo.fCompanyName(cl.CompanyGUID) END AS Entreprise
    FROM dbo.T015User p
    JOIN dbo.T332CabinetMembre m      ON m.UserGUID = p.UserGUID AND m.IsActive = 1 AND m.Role IN ('admin', 'solo')
    JOIN dbo.T331Cabinet cab          ON cab.Id = m.CabinetId AND cab.IsActive = 1 AND cab.IsDeleted = 0
    JOIN dbo.T345InvitationClient i   ON i.CabinetId = m.CabinetId AND i.Statut <> 'annulee'
    LEFT JOIN dbo.T015User cl         ON cl.Id = i.ClientUserId
    WHERE p.Email = @UserId AND p.IsDeleted = 0
    ORDER BY CASE i.Statut WHEN 'inscrite' THEN 0 WHEN 'envoyee' THEN 1 ELSE 2 END, i.Id DESC;
END
GO

-- Par jeton : page publique et inscription. @Id : composition du courriel (interne).
CREATE OR ALTER PROCEDURE dbo.s1059GetInvitationClient
    @Jeton UNIQUEIDENTIFIER = NULL,
    @Id    INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SELECT i.Id, i.Jeton, i.Email, i.Langue, i.ExpireUtc,
           LTRIM(RTRIM(ISNULL(p.FirstName, N'') + N' ' + ISNULL(p.LastName, N''))) AS ParNom,
           cab.Nom AS CabinetNom, cab.Responsable, cab.Courriel AS CabinetCourriel,
           cab.Telephone AS CabinetTelephone, cab.SiteWeb AS CabinetSite, cab.Ville AS CabinetVille, cab.Province AS CabinetProvince
    FROM dbo.T345InvitationClient i
    JOIN dbo.T331Cabinet cab ON cab.Id = i.CabinetId AND cab.IsActive = 1 AND cab.IsDeleted = 0
    JOIN dbo.T015User p      ON p.Id = i.ParUserId
    WHERE (i.Jeton = @Jeton OR i.Id = @Id)
      AND i.Statut = 'envoyee' AND i.ExpireUtc > SYSUTCDATETIME();
END
GO

CREATE OR ALTER PROCEDURE dbo.s1060RenvoyerInvitation
    @UserId    VARCHAR(200),
    @Id        INT,
    @ErrorCode INT OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET @ErrorCode = 0;
    DECLARE @envoye DATETIME2(0);
    SELECT @envoye = i.EnvoyeUtc
    FROM dbo.T015User p
    JOIN dbo.T332CabinetMembre m    ON m.UserGUID = p.UserGUID AND m.IsActive = 1 AND m.Role IN ('admin', 'solo')
    JOIN dbo.T331Cabinet cab        ON cab.Id = m.CabinetId AND cab.IsActive = 1 AND cab.IsDeleted = 0
    JOIN dbo.T345InvitationClient i ON i.CabinetId = m.CabinetId AND i.Id = @Id AND i.Statut = 'envoyee'
    WHERE p.Email = @UserId AND p.IsDeleted = 0;
    IF @envoye IS NULL BEGIN SET @ErrorCode = 5; RETURN; END
    IF @envoye > DATEADD(MINUTE, -5, SYSUTCDATETIME()) BEGIN SET @ErrorCode = 6; RETURN; END
    UPDATE dbo.T345InvitationClient SET EnvoyeUtc = SYSUTCDATETIME(), ExpireUtc = DATEADD(DAY, 30, SYSUTCDATETIME()) WHERE Id = @Id;
END
GO

CREATE OR ALTER PROCEDURE dbo.s1061AnnulerInvitation
    @UserId VARCHAR(200),
    @Id     INT
AS
BEGIN
    SET NOCOUNT ON;
    UPDATE i SET Statut = 'annulee'
    FROM dbo.T345InvitationClient i
    JOIN dbo.T332CabinetMembre m ON m.CabinetId = i.CabinetId AND m.IsActive = 1 AND m.Role IN ('admin', 'solo')
    JOIN dbo.T015User p          ON p.UserGUID = m.UserGUID AND p.IsDeleted = 0 AND p.Email = @UserId
    WHERE i.Id = @Id AND i.Statut = 'envoyee';
END
GO

-- Le courriel du client est vérifié avant le paiement : le rapprochement par courriel ne
-- profite donc qu'à la personne invitée.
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
                WHERE i.Statut = 'envoyee' AND i.ExpireUtc > SYSUTCDATETIME()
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
               u.Email AS ParEmail, u.FirstName AS ParPrenom
        FROM dbo.T345InvitationClient i
        JOIN dbo.T331Cabinet cab ON cab.Id = i.CabinetId
        JOIN dbo.T015User u      ON u.UserGUID = @comptable AND u.IsDeleted = 0
        WHERE i.Id = @id;
        RETURN;
    END
    COMMIT TRANSACTION;
END
GO
