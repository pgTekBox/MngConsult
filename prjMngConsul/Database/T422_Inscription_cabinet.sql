-- =============================================================================
-- T422 : inscription gratuite d'un cabinet comptable (page d'accueil)
--   s1043RegisterCabinet : crée le cabinet (T331), son premier membre
--   administrateur (T015User inactif + jeton d'activation de 24 h, T332) et le
--   rôle « Administrateur » (s1007). Aucune compagnie, aucun abonnement ; le
--   cabinet n'est PAS publié dans l'annuaire des cabinets certifiés (T319).
--   Mêmes colonnes de retour que s0220RegisterUser.
--   Errorcode : 0 = OK, 1 = courriel déjà utilisé, 10000 = échec.
-- =============================================================================
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO
CREATE OR ALTER PROCEDURE dbo.s1043RegisterCabinet
    @Email        NVARCHAR(200),
    @PasswordHash NVARCHAR(500),
    @FirstName    NVARCHAR(100) = NULL,
    @LastName     NVARCHAR(100) = NULL,
    @CabinetNom   NVARCHAR(150)
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @NewUserId INT = 0, @Token UNIQUEIDENTIFIER = NULL, @Uid UNIQUEIDENTIFIER, @CabinetId INT;

    IF EXISTS (SELECT 1 FROM dbo.T015User WHERE Email = @Email AND IsDeleted = 0)
    BEGIN
        SELECT 0 AS NewUserId, CAST(NULL AS UNIQUEIDENTIFIER) AS NewCompanyGUID,
               CAST(NULL AS UNIQUEIDENTIFIER) AS ActivationToken, 1 AS Errorcode;
        RETURN;
    END

    BEGIN TRY
        BEGIN TRANSACTION;

        INSERT INTO dbo.T331Cabinet (Nom, Responsable, Courriel)
        VALUES (LTRIM(RTRIM(@CabinetNom)),
                LEFT(NULLIF(LTRIM(RTRIM(ISNULL(@FirstName, N'') + N' ' + ISNULL(@LastName, N''))), N''), 150),
                @Email);
        SET @CabinetId = SCOPE_IDENTITY();

        -- Comme un membre invité (s0923) : pas de compagnie maison (GUID vide).
        SET @Token = NEWID();
        SET @Uid = NEWID();
        INSERT INTO dbo.T015User
            (CompanyGUID, UserGUID, Email, PasswordHash, FirstName, LastName,
             IsAdmin, IsAccountant, IsActive, IsEmailVerified,
             ActivationToken, ActivationExpires, CreatedBy)
        VALUES
            ('00000000-0000-0000-0000-000000000000', @Uid, @Email, @PasswordHash, @FirstName, @LastName,
             0, 1, 0, 0, @Token, DATEADD(HOUR, 24, GETDATE()), N'cabinet-inscription');
        SET @NewUserId = SCOPE_IDENTITY();

        INSERT INTO dbo.T332CabinetMembre (CabinetId, UserGUID, Role)
        VALUES (@CabinetId, @Uid, 'admin');

        EXEC dbo.s1007ProvisionRolesCabinet @CabinetId = @CabinetId;

        COMMIT TRANSACTION;

        SELECT @NewUserId AS NewUserId, CAST(NULL AS UNIQUEIDENTIFIER) AS NewCompanyGUID,
               @Token AS ActivationToken, 0 AS Errorcode;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        SELECT 0 AS NewUserId, CAST(NULL AS UNIQUEIDENTIFIER) AS NewCompanyGUID,
               CAST(NULL AS UNIQUEIDENTIFIER) AS ActivationToken,
               CASE WHEN ERROR_NUMBER() IN (2601, 2627) THEN 1 ELSE 10000 END AS Errorcode,
               ERROR_MESSAGE() AS ErrorMessage;
    END CATCH
END
GO
