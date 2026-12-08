-- =============================================================================
-- T480 : retirer un employé du cabinet (Portail comptable › Membres)
--   s1107RetirerCabinetMembre : réservé à l'administrateur (admin/solo) du cabinet.
--     - le membre quitte le cabinet (T332CabinetMembre.IsActive = 0 : l'historique,
--       journal et échanges signés de son nom, est conservé) ;
--     - ses dossiers (T334) et ses tâches non terminées (T339) redeviennent non assignés ;
--     - il n'est plus le superviseur de personne ;
--     - son compte est désactivé s'il n'est membre d'aucun autre cabinet et n'a
--       pas de compagnie à lui (compte créé par l'invitation du cabinet).
--   ErrorCode : 0=OK, 2=non autorisé, 3=dernier administrateur, 4=soi-même, 5=introuvable.
-- =============================================================================
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO

CREATE OR ALTER PROCEDURE dbo.s1107RetirerCabinetMembre
    @UserId    varchar(200),
    @MembreId  int,
    @ErrorCode int OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET @ErrorCode = 0;

    DECLARE @uid uniqueidentifier, @cabId int, @callerRole nvarchar(20);
    SELECT TOP 1 @uid = u.UserGUID, @cabId = m.CabinetId, @callerRole = m.Role
    FROM dbo.T015User u
    JOIN dbo.T332CabinetMembre m ON m.UserGUID = u.UserGUID AND m.IsActive = 1
    WHERE u.email = @UserId AND u.IsDeleted = 0
    ORDER BY m.Id;

    IF @cabId IS NULL OR @callerRole NOT IN ('admin', 'solo') BEGIN SET @ErrorCode = 2; SELECT 0 AS Dossiers, 0 AS Taches; RETURN; END

    DECLARE @tUser uniqueidentifier, @tRole nvarchar(20), @tCab int;
    SELECT @tUser = UserGUID, @tRole = Role, @tCab = CabinetId
    FROM dbo.T332CabinetMembre WHERE Id = @MembreId AND IsActive = 1;

    IF @tUser IS NULL OR @tCab <> @cabId BEGIN SET @ErrorCode = 5; SELECT 0 AS Dossiers, 0 AS Taches; RETURN; END
    IF @tUser = @uid BEGIN SET @ErrorCode = 4; SELECT 0 AS Dossiers, 0 AS Taches; RETURN; END

    IF @tRole IN ('admin', 'solo')
    BEGIN
        DECLARE @nbAdmin int;
        SELECT @nbAdmin = COUNT(*)
        FROM dbo.T332CabinetMembre m2
        JOIN dbo.T015User u2 ON u2.UserGUID = m2.UserGUID AND u2.IsDeleted = 0 AND u2.IsActive = 1
        WHERE m2.CabinetId = @cabId AND m2.IsActive = 1 AND m2.Role IN ('admin', 'solo');
        IF @nbAdmin <= 1 BEGIN SET @ErrorCode = 3; SELECT 0 AS Dossiers, 0 AS Taches; RETURN; END
    END

    DECLARE @nbDossiers int, @nbTaches int;
    BEGIN TRAN;
        UPDATE dbo.T334CabinetDossier SET AssignedUserGUID = NULL
         WHERE CabinetId = @cabId AND AssignedUserGUID = @tUser;
        SET @nbDossiers = @@ROWCOUNT;

        UPDATE dbo.T339DossierTache SET AssignedUserGUID = NULL
         WHERE CabinetId = @cabId AND AssignedUserGUID = @tUser AND Statut <> 'fait';
        SET @nbTaches = @@ROWCOUNT;

        UPDATE dbo.T332CabinetMembre SET SuperviseurUserGUID = NULL
         WHERE CabinetId = @cabId AND SuperviseurUserGUID = @tUser;

        UPDATE dbo.T332CabinetMembre SET IsActive = 0 WHERE Id = @MembreId;

        IF NOT EXISTS (SELECT 1 FROM dbo.T332CabinetMembre WHERE UserGUID = @tUser AND IsActive = 1)
           AND EXISTS (SELECT 1 FROM dbo.T015User WHERE UserGUID = @tUser
                       AND (CompanyGUID IS NULL OR CompanyGUID = '00000000-0000-0000-0000-000000000000'))
            UPDATE dbo.T015User SET IsActive = 0 WHERE UserGUID = @tUser;
    COMMIT;

    SELECT @nbDossiers AS Dossiers, @nbTaches AS Taches;
END
GO
