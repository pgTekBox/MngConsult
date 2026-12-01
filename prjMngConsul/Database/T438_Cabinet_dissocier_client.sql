-- =============================================================================
-- T438 : portail comptable, « Tous les dossiers » — le cabinet se dissocie d'un client
--   s1071CabinetDissocierClient : administrateur (ou solo) du cabinet seulement, et seulement
--   pour une compagnie dont le comptable est un membre actif de SON cabinet. La compagnie et
--   ses données restent. Trace en T346. Retourne de quoi avertir le client.
--   @ErrorCode : 0 OK, 2 non autorisé, 5 n'est pas (ou plus) un client du cabinet.
-- =============================================================================
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE dbo.s1071CabinetDissocierClient
    @UserId      VARCHAR(200),
    @CompanyGUID UNIQUEIDENTIFIER,
    @ErrorCode   INT OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    SET @ErrorCode = 0;

    DECLARE @cabId INT, @role NVARCHAR(20), @nom NVARCHAR(400), @comptable UNIQUEIDENTIFIER;
    SELECT TOP 1 @cabId = m.CabinetId, @role = m.Role, @nom = c.Nom
    FROM dbo.T015User u
    JOIN dbo.T332CabinetMembre m ON m.UserGUID = u.UserGUID AND m.IsActive = 1
    JOIN dbo.T331Cabinet c       ON c.Id = m.CabinetId AND c.IsActive = 1 AND c.IsDeleted = 0
    WHERE u.Email = @UserId AND u.IsDeleted = 0 AND u.IsActive = 1
    ORDER BY m.Id;
    IF @cabId IS NULL OR @role NOT IN ('admin', 'solo') BEGIN SET @ErrorCode = 2; RETURN; END

    BEGIN TRANSACTION;
    SELECT @comptable = k.ComptableGUID FROM dbo.T010Company k WITH (UPDLOCK, HOLDLOCK) WHERE k.CompanyGUID = @CompanyGUID;
    IF @comptable IS NULL OR NOT EXISTS (SELECT 1 FROM dbo.T332CabinetMembre WHERE CabinetId = @cabId AND UserGUID = @comptable AND IsActive = 1)
    BEGIN SET @ErrorCode = 5; COMMIT TRANSACTION; RETURN; END

    INSERT INTO dbo.T346CabinetClientRetire (CabinetId, CompanyGUID, ComptableGUID) VALUES (@cabId, @CompanyGUID, @comptable);
    UPDATE dbo.T010Company SET ComptableGUID = NULL WHERE CompanyGUID = @CompanyGUID;

    -- un employé voit un dossier par son affectation, sans égard au comptable (fCabinetDossiers)
    UPDATE dbo.T334CabinetDossier SET AssignedUserGUID = NULL, EquipeId = NULL WHERE CompanyGUID = @CompanyGUID;

    -- le cabinet choisi dans « Mon cabinet » ; la répartition « qui fait quoi » reste
    UPDATE dbo.T323MonCabinet SET Etat = JSON_MODIFY(Etat, '$.cabinet', NULL)
    WHERE CompanyGUID = @CompanyGUID AND ISJSON(Etat) = 1;
    COMMIT TRANSACTION;

    SELECT TOP 1 u.Email AS ClientEmail, u.FirstName AS ClientPrenom, dbo.fCompanyName(@CompanyGUID) AS Entreprise, @nom AS CabinetNom
    FROM dbo.T015User u
    WHERE u.CompanyGUID = @CompanyGUID AND u.IsDeleted = 0 AND u.IsActive = 1 AND u.IsAdmin = 1 AND ISNULL(u.isAccountant, 0) = 0
    ORDER BY u.Id;
END
GO
