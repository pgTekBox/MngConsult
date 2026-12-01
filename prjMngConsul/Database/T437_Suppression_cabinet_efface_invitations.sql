-- =============================================================================
-- T437 : console Sec60Admin — supprimer un cabinet efface aussi ses invitations de clients
-- (toutes, acceptées ou non ; avant, celles en attente étaient seulement annulées).
-- =============================================================================
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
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
    -- Toutes ses invitations de clients sont effacées ; les liens envoyés ne marchent plus.
    DELETE FROM dbo.T345InvitationClient WHERE CabinetId = @Id;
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
