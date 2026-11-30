-- =============================================================================
-- T426 : Portail comptable, « Inscrire un client » (wbfCabInscrireClient)
-- Le cabinet crée la compagnie de son client, choisit le forfait et paie
-- l'abonnement (Stripe Checkout). Le client ne devient un dossier du cabinet, et ne
-- reçoit son invitation, qu'une fois le paiement confirmé par Stripe.
--   T344InscriptionClient        : Statut 'attente' (à payer) ou 'payee'
--   s1050CreerInscriptionClient  : compagnie + utilisateur (s0220), inscription en attente
--                                  (@ErrorCode : 0 OK, 1 courriel pris, 2 non autorisé, 7 champs)
--   s1051GetInscriptionClient    : une inscription du cabinet de l'appelant (admin/solo)
--   s1052ListInscriptionsClient  : toutes celles du cabinet
--   s1053ConfirmerInscriptionClient : après paiement ; idempotent (Change = 1 une seule
--                                  fois) ; pose le comptable, le dossier et le jeton (7 jours)
--   s1055SetPayeurInscription : le payeur est celui qui ouvre le paiement
--   s1054RenvoyerInvitationClient : nouveau jeton (@ErrorCode : 0 OK, 2, 5)
-- =============================================================================
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID('dbo.T344InscriptionClient', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.T344InscriptionClient (
        Id            INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_T344InscriptionClient PRIMARY KEY,
        CabinetId     INT               NOT NULL,
        PayeurUserId  INT               NOT NULL,   -- membre du cabinet qui paie
        ClientUserId  INT               NOT NULL,   -- administrateur de la compagnie créée
        CompanyGUID   UNIQUEIDENTIFIER  NOT NULL,
        PlanCode      VARCHAR(50)       NOT NULL,
        Langue        VARCHAR(5)        NOT NULL,
        Statut        VARCHAR(10)       NOT NULL CONSTRAINT DF_T344InscriptionClient_Statut DEFAULT ('attente'),
        CreatedUtc    DATETIME2(0)      NOT NULL CONSTRAINT DF_T344InscriptionClient_Cree DEFAULT (SYSUTCDATETIME()),
        PaidUtc       DATETIME2(0)      NULL
    );
    CREATE INDEX IX_T344InscriptionClient_Cabinet ON dbo.T344InscriptionClient (CabinetId);
END
GO

CREATE OR ALTER PROCEDURE dbo.s1050CreerInscriptionClient
    @UserId          VARCHAR(200),
    @Entreprise      NVARCHAR(100),
    @FirstName       NVARCHAR(100) = NULL,
    @LastName        NVARCHAR(100) = NULL,
    @Email           NVARCHAR(200),
    @PlanCode        VARCHAR(50),
    @PlaceholderHash NVARCHAR(500),
    @Langue          VARCHAR(5),
    @NewId           INT OUTPUT,
    @ErrorCode       INT OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET @NewId = 0; SET @ErrorCode = 0;
    SET @Entreprise = LTRIM(RTRIM(ISNULL(@Entreprise, N'')));

    DECLARE @payeur INT, @cabId INT, @role NVARCHAR(20);
    SELECT TOP 1 @payeur = u.Id, @cabId = m.CabinetId, @role = m.Role
    FROM dbo.T015User u
    JOIN dbo.T332CabinetMembre m ON m.UserGUID = u.UserGUID AND m.IsActive = 1
    JOIN dbo.T331Cabinet c       ON c.Id = m.CabinetId AND c.IsActive = 1 AND c.IsDeleted = 0
    WHERE u.Email = @UserId AND u.IsDeleted = 0
    ORDER BY m.Id;

    IF @cabId IS NULL OR @role NOT IN ('admin', 'solo') BEGIN SET @ErrorCode = 2; RETURN; END
    IF @Entreprise = N'' OR NOT EXISTS (SELECT 1 FROM dbo.T021Plan WHERE Code = @PlanCode AND BillingCycle = 'monthly' AND IsActive = 1 AND IsDeleted = 0)
        BEGIN SET @ErrorCode = 7; RETURN; END
    IF EXISTS (SELECT 1 FROM dbo.T015User WHERE Email = @Email AND IsDeleted = 0) BEGIN SET @ErrorCode = 1; RETURN; END

    BEGIN TRY
        BEGIN TRANSACTION;
        DECLARE @r TABLE (NewUserId INT, NewCompanyGUID UNIQUEIDENTIFIER, ActivationToken UNIQUEIDENTIFIER, Errorcode INT);
        INSERT INTO @r
        EXEC dbo.s0220RegisterUser @Email = @Email, @PasswordHash = @PlaceholderHash, @FirstName = @FirstName,
             @LastName = @LastName, @CompanyName = @Entreprise, @Abonnement = @PlanCode;

        DECLARE @client INT, @cg UNIQUEIDENTIFIER;
        SELECT @client = NewUserId, @cg = NewCompanyGUID FROM @r WHERE Errorcode = 0;
        IF @client IS NULL OR @cg IS NULL THROW 50000, N'Inscription refusée.', 1;

        -- pas de jeton avant le paiement : personne ne doit pouvoir activer le compte
        UPDATE dbo.T015User SET ActivationToken = NULL, ActivationExpires = NULL, CreatedBy = N'cabinet-client' WHERE Id = @client;

        INSERT INTO dbo.T344InscriptionClient (CabinetId, PayeurUserId, ClientUserId, CompanyGUID, PlanCode, Langue)
        VALUES (@cabId, @payeur, @client, @cg, @PlanCode, CASE WHEN @Langue IN ('en', 'es') THEN @Langue ELSE 'fr' END);
        SET @NewId = SCOPE_IDENTITY();
        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        SET @NewId = 0;
        SET @ErrorCode = CASE WHEN ERROR_NUMBER() IN (2601, 2627) THEN 1 ELSE 10000 END;
    END CATCH
END
GO

CREATE OR ALTER PROCEDURE dbo.s1051GetInscriptionClient
    @UserId VARCHAR(200),
    @Id     INT
AS
BEGIN
    SET NOCOUNT ON;
    SELECT i.Id, i.ClientUserId, i.CompanyGUID, i.PlanCode, i.Statut, p.Id AS PayeurId, p.StripeCustomerId,
           c.Email AS ClientEmail, dbo.fCompanyName(i.CompanyGUID) AS Entreprise
    FROM dbo.T015User p
    JOIN dbo.T332CabinetMembre m       ON m.UserGUID = p.UserGUID AND m.IsActive = 1 AND m.Role IN ('admin', 'solo')
    JOIN dbo.T331Cabinet cab           ON cab.Id = m.CabinetId AND cab.IsActive = 1 AND cab.IsDeleted = 0
    JOIN dbo.T344InscriptionClient i   ON i.CabinetId = m.CabinetId AND i.Id = @Id
    JOIN dbo.T015User c                ON c.Id = i.ClientUserId AND c.IsDeleted = 0
    WHERE p.Email = @UserId AND p.IsDeleted = 0;
END
GO

CREATE OR ALTER PROCEDURE dbo.s1052ListInscriptionsClient
    @UserId VARCHAR(200)
AS
BEGIN
    SET NOCOUNT ON;
    SELECT i.Id, dbo.fCompanyName(i.CompanyGUID) AS Entreprise, c.Email, i.PlanCode, i.Statut, i.CreatedUtc,
           c.IsActive AS ClientActif
    FROM dbo.T015User p
    JOIN dbo.T332CabinetMembre m       ON m.UserGUID = p.UserGUID AND m.IsActive = 1 AND m.Role IN ('admin', 'solo')
    JOIN dbo.T331Cabinet cab           ON cab.Id = m.CabinetId AND cab.IsActive = 1 AND cab.IsDeleted = 0
    JOIN dbo.T344InscriptionClient i   ON i.CabinetId = m.CabinetId
    JOIN dbo.T015User c                ON c.Id = i.ClientUserId AND c.IsDeleted = 0
    WHERE p.Email = @UserId AND p.IsDeleted = 0
    ORDER BY CASE WHEN i.Statut = 'attente' THEN 0 ELSE 1 END, i.Id DESC;
END
GO

CREATE OR ALTER PROCEDURE dbo.s1053ConfirmerInscriptionClient
    @Id           INT,
    @PayeurUserId INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    DECLARE @change BIT = 0, @token UNIQUEIDENTIFIER = NULL;

    BEGIN TRANSACTION;
    -- celui qui a payé (metadata Stripe), même si un collègue a rouvert le paiement depuis
    UPDATE dbo.T344InscriptionClient SET Statut = 'payee', PaidUtc = SYSUTCDATETIME(), PayeurUserId = @PayeurUserId
    WHERE Id = @Id AND Statut = 'attente';

    IF @@ROWCOUNT = 1
    BEGIN
        SET @change = 1; SET @token = NEWID();
        DECLARE @cabId INT, @client INT, @cg UNIQUEIDENTIFIER;
        SELECT @cabId = CabinetId, @client = ClientUserId, @cg = CompanyGUID FROM dbo.T344InscriptionClient WHERE Id = @Id;

        UPDATE k SET ComptableGUID = p.UserGUID
        FROM dbo.T010Company k JOIN dbo.T015User p ON p.Id = @PayeurUserId
        WHERE k.CompanyGUID = @cg;

        IF NOT EXISTS (SELECT 1 FROM dbo.T334CabinetDossier WHERE CabinetId = @cabId AND CompanyGUID = @cg)
            INSERT INTO dbo.T334CabinetDossier (CabinetId, CompanyGUID, EstNouveau) VALUES (@cabId, @cg, 1);

        -- la ligne « à payer » a fait son temps : sinon un paiement refusé plus tard
        -- renverrait le CLIENT vers la page de paiement à sa connexion (s0313)
        UPDATE dbo.T020Subscription SET IsDeleted = 1, ModifiedOn = GETDATE(), ModifiedBy = N'cabinet-client'
        WHERE CompanyGUID = @cg AND Status = 'Paiement';

        UPDATE dbo.T015User SET ActivationToken = @token, ActivationExpires = DATEADD(DAY, 7, GETDATE())
        WHERE Id = @client AND IsDeleted = 0 AND IsActive = 0;
    END
    COMMIT TRANSACTION;

    SELECT @change AS Change, @token AS Token, i.Langue, i.Statut, c.Email, c.FirstName,
           dbo.fCompanyName(i.CompanyGUID) AS Entreprise, cab.Nom AS CabinetNom
    FROM dbo.T344InscriptionClient i
    JOIN dbo.T015User c      ON c.Id = i.ClientUserId
    JOIN dbo.T331Cabinet cab ON cab.Id = i.CabinetId
    WHERE i.Id = @Id AND i.PayeurUserId = @PayeurUserId;
END
GO

CREATE OR ALTER PROCEDURE dbo.s1054RenvoyerInvitationClient
    @UserId VARCHAR(200),
    @Id     INT
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @client INT, @token UNIQUEIDENTIFIER = NEWID();
    SELECT @client = c.Id
    FROM dbo.T015User p
    JOIN dbo.T332CabinetMembre m       ON m.UserGUID = p.UserGUID AND m.IsActive = 1 AND m.Role IN ('admin', 'solo')
    JOIN dbo.T331Cabinet cab           ON cab.Id = m.CabinetId AND cab.IsActive = 1 AND cab.IsDeleted = 0
    JOIN dbo.T344InscriptionClient i   ON i.CabinetId = m.CabinetId AND i.Id = @Id AND i.Statut = 'payee'
    JOIN dbo.T015User c                ON c.Id = i.ClientUserId AND c.IsDeleted = 0 AND c.IsActive = 0 AND c.ActivatedOn IS NULL
    WHERE p.Email = @UserId AND p.IsDeleted = 0;
    IF @client IS NULL RETURN;   -- rien à renvoyer : aucune ligne

    UPDATE dbo.T015User SET ActivationToken = @token, ActivationExpires = DATEADD(DAY, 7, GETDATE()) WHERE Id = @client;

    SELECT CAST(1 AS BIT) AS Change, @token AS Token, i.Langue, i.Statut, c.Email, c.FirstName,
           dbo.fCompanyName(i.CompanyGUID) AS Entreprise, cab.Nom AS CabinetNom
    FROM dbo.T344InscriptionClient i
    JOIN dbo.T015User c      ON c.Id = i.ClientUserId
    JOIN dbo.T331Cabinet cab ON cab.Id = i.CabinetId
    WHERE i.Id = @Id;
END
GO

-- Le payeur est celui qui ouvre le paiement : un administrateur peut terminer celui d'un
-- collègue du même cabinet (l'appelant a déjà passé s1051, et le cabinet est revérifié ici).
CREATE OR ALTER PROCEDURE dbo.s1055SetPayeurInscription
    @Id           INT,
    @PayeurUserId INT
AS
BEGIN
    SET NOCOUNT ON;
    UPDATE i SET PayeurUserId = @PayeurUserId
    FROM dbo.T344InscriptionClient i
    JOIN dbo.T015User u          ON u.Id = @PayeurUserId AND u.IsDeleted = 0
    JOIN dbo.T332CabinetMembre m ON m.UserGUID = u.UserGUID AND m.CabinetId = i.CabinetId AND m.IsActive = 1 AND m.Role IN ('admin', 'solo')
    WHERE i.Id = @Id AND i.Statut = 'attente';
END
GO
