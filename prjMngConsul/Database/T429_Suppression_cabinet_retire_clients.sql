-- =============================================================================
-- T429 : supprimer un cabinet retire ses clients (console, Gestion des cabinets)
--   T346CabinetClientRetire   : trace (cabinet, compagnie, comptable d'avant, date)
--   s1049DeleteCabinetPortail : ne refuse plus un cabinet qui a des clients : ils en sont
--     retirés (ComptableGUID vidé ; compagnie, données et abonnement inchangés). Les
--     invitations sont annulées et les demandes en attente refusées. @NbClients = retirés.
--   s1053ConfirmerInscriptionClient : un paiement terminé après la suppression du cabinet
--     active le client, sans le rattacher au cabinet supprimé.
-- =============================================================================
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID('dbo.T346CabinetClientRetire', 'U') IS NULL
    CREATE TABLE dbo.T346CabinetClientRetire (
        Id            INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_T346CabinetClientRetire PRIMARY KEY,
        CabinetId     INT               NOT NULL,
        CompanyGUID   UNIQUEIDENTIFIER  NOT NULL,
        ComptableGUID UNIQUEIDENTIFIER  NOT NULL,
        RetireUtc     DATETIME2(0)      NOT NULL CONSTRAINT DF_T346_Retire DEFAULT (SYSUTCDATETIME())
    );
GO

CREATE OR ALTER PROCEDURE dbo.s1049DeleteCabinetPortail
    @Id        INT,
    @ErrorCode INT OUTPUT,
    @NbClients INT = 0 OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    SET @ErrorCode = 0; SET @NbClients = 0;

    BEGIN TRANSACTION;
    -- verrou : deux suppressions en même temps
    IF NOT EXISTS (SELECT 1 FROM dbo.T331Cabinet WITH (UPDLOCK, HOLDLOCK) WHERE Id = @Id AND IsDeleted = 0)
    BEGIN
        SET @ErrorCode = 5;
        COMMIT TRANSACTION;
        RETURN;
    END
    DECLARE @membres TABLE (UserGUID UNIQUEIDENTIFIER PRIMARY KEY);
    INSERT INTO @membres SELECT DISTINCT UserGUID FROM dbo.T332CabinetMembre WHERE CabinetId = @Id;

    -- Les clients sont retirés du cabinet : la compagnie, ses données et son abonnement
    -- restent. Trace gardée (T346). Un comptable encore membre actif d'un autre cabinet
    -- garde ses clients.
    DECLARE @partants TABLE (UserGUID UNIQUEIDENTIFIER PRIMARY KEY);
    INSERT INTO @partants
    SELECT x.UserGUID FROM @membres x
    WHERE NOT EXISTS (SELECT 1 FROM dbo.T332CabinetMembre m JOIN dbo.T331Cabinet c ON c.Id = m.CabinetId AND c.IsDeleted = 0
                      WHERE m.UserGUID = x.UserGUID AND m.CabinetId <> @Id AND m.IsActive = 1);

    INSERT INTO dbo.T346CabinetClientRetire (CabinetId, CompanyGUID, ComptableGUID)
    SELECT @Id, k.CompanyGUID, k.ComptableGUID
    FROM dbo.T010Company k JOIN @partants x ON x.UserGUID = k.ComptableGUID;

    UPDATE k SET ComptableGUID = NULL
    FROM dbo.T010Company k JOIN @partants x ON x.UserGUID = k.ComptableGUID;
    SET @NbClients = @@ROWCOUNT;

    -- Ce qui attendait une réponse ou une inscription ne mène plus à ce cabinet.
    UPDATE dbo.T345InvitationClient SET Statut = 'annulee' WHERE CabinetId = @Id AND Statut IN ('envoyee', 'inscrite');
    UPDATE q SET Statut = 'Refusee', TraiteeLe = SYSUTCDATETIME()
    FROM dbo.T337DemandeCabinet q JOIN dbo.T331Cabinet c ON c.CabinetCertifieId = q.CabinetCertifieId
    WHERE c.Id = @Id AND q.Statut = 'EnAttente';

    UPDATE dbo.T331Cabinet
    SET IsDeleted = 1, DeletedUtc = SYSUTCDATETIME(), IsActive = 0, FichePublique = 0, AccepteNouveauxClients = 0
    WHERE Id = @Id;

    UPDATE dbo.T332CabinetMembre SET IsActive = 0 WHERE CabinetId = @Id;

    UPDATE f SET IsActive = 0
    FROM dbo.T319CabinetCertifie f
    JOIN dbo.T331Cabinet c ON c.CabinetCertifieId = f.Id
    WHERE c.Id = @Id;

    UPDATE u
    SET IsDeleted = 1, IsActive = 0, ActivationToken = NULL, ActivationExpires = NULL, ModifiedOn = GETDATE()
    FROM dbo.T015User u
    JOIN @membres x ON x.UserGUID = u.UserGUID
    WHERE u.IsDeleted = 0
      AND u.CompanyGUID = '00000000-0000-0000-0000-000000000000'
      AND NOT EXISTS (SELECT 1 FROM dbo.T332CabinetMembre m
                      WHERE m.UserGUID = u.UserGUID AND m.CabinetId <> @Id AND m.IsActive = 1);
    COMMIT TRANSACTION;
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
        JOIN dbo.T331Cabinet cb ON cb.Id = @cabId AND cb.IsDeleted = 0
        WHERE k.CompanyGUID = @cg;

        IF @@ROWCOUNT = 1 AND NOT EXISTS (SELECT 1 FROM dbo.T334CabinetDossier WHERE CabinetId = @cabId AND CompanyGUID = @cg)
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
