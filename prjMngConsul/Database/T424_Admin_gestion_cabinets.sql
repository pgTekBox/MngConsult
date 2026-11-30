-- =============================================================================
-- T424 : console Sec60Admin, page « Gestion des cabinets » (wbfCabinetsPortail)
-- Les cabinets du portail comptable (T331Cabinet), à distinguer de l'annuaire des
-- cabinets certifiés (T319, page wbfCabinets).
--   s1044GetCabinetsPortail   : liste (recherche, filtre)
--   s1045GetCabinetPortail    : fiche, membres, clients (3 jeux)
--   s1046SaveCabinetPortail   : modifie la fiche, le statut et la publication
--                               (@ErrorCode : 0 OK, 5 introuvable, 7 nom vide)
--   s1047CreateCabinetPortail : crée le cabinet et invite son administrateur
--                               (@ErrorCode : 0 OK, 1 courriel pris, 7 nom vide)
--   s1048ResendCabinetInvite  : nouveau jeton (7 jours) d'un membre en attente
--                               (@ErrorCode : 0 OK, 5 introuvable ou déjà actif)
-- Aucune suppression : un cabinet se désactive.
-- =============================================================================
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE dbo.s1044GetCabinetsPortail
    @Search NVARCHAR(200) = NULL,
    @Filtre NVARCHAR(20)  = N'tous'   -- tous, actifs, inactifs, attente, publies
AS
BEGIN
    SET NOCOUNT ON;
    SET @Search = NULLIF(LTRIM(RTRIM(@Search)), N'');

    SELECT c.Id, c.Nom, c.Responsable, c.Courriel, c.Telephone, c.Ville, c.Province, c.IsActive, c.CreatedUtc,
           CAST(CASE WHEN f.IsActive = 1 AND c.FichePublique = 1 THEN 1 ELSE 0 END AS bit) AS Publie,
           ISNULL(mb.Actifs, 0) AS NbActifs, ISNULL(mb.Attente, 0) AS NbAttente, mb.Derniere AS DerniereConnexion,
           (SELECT COUNT(*) FROM dbo.T010Company k
             WHERE k.ComptableGUID IN (SELECT m.UserGUID FROM dbo.T332CabinetMembre m WHERE m.CabinetId = c.Id AND m.IsActive = 1)) AS NbClients
    FROM dbo.T331Cabinet c
    LEFT JOIN dbo.T319CabinetCertifie f ON f.Id = c.CabinetCertifieId
    OUTER APPLY (SELECT SUM(CASE WHEN u.IsActive = 1 THEN 1 ELSE 0 END) AS Actifs,
                        SUM(CASE WHEN u.IsActive = 0 AND u.ActivatedOn IS NULL THEN 1 ELSE 0 END) AS Attente,
                        MAX(u.LastLoginOn) AS Derniere
                 FROM dbo.T332CabinetMembre m
                 JOIN dbo.T015User u ON u.UserGUID = m.UserGUID AND u.IsDeleted = 0
                 WHERE m.CabinetId = c.Id AND m.IsActive = 1) mb
    WHERE (@Search IS NULL
           OR c.Nom LIKE N'%' + @Search + N'%' OR c.Responsable LIKE N'%' + @Search + N'%'
           OR c.Courriel LIKE N'%' + @Search + N'%' OR c.Ville LIKE N'%' + @Search + N'%'
           OR EXISTS (SELECT 1 FROM dbo.T332CabinetMembre m JOIN dbo.T015User u ON u.UserGUID = m.UserGUID AND u.IsDeleted = 0
                      WHERE m.CabinetId = c.Id AND m.IsActive = 1 AND u.Email LIKE N'%' + @Search + N'%'))
      AND (@Filtre NOT IN (N'actifs', N'inactifs', N'attente', N'publies')
           OR (@Filtre = N'actifs'   AND c.IsActive = 1)
           OR (@Filtre = N'inactifs' AND c.IsActive = 0)
           OR (@Filtre = N'attente'  AND ISNULL(mb.Attente, 0) > 0)
           OR (@Filtre = N'publies'  AND f.IsActive = 1 AND c.FichePublique = 1))
    ORDER BY c.Nom, c.Id;
END
GO

CREATE OR ALTER PROCEDURE dbo.s1045GetCabinetPortail
    @Id INT
AS
BEGIN
    SET NOCOUNT ON;
    SELECT Id, Nom, Responsable, Ville, Province, Courriel, Telephone, SiteWeb, [Description],
           IsActive, AccepteNouveauxClients, FichePublique, CreatedUtc
    FROM dbo.T331Cabinet WHERE Id = @Id;

    SELECT m.Id AS MembreId, u.Email, LTRIM(RTRIM(ISNULL(u.FirstName, N'') + N' ' + ISNULL(u.LastName, N''))) AS Nom,
           m.Role, r.Nom AS RoleNom, u.IsActive, u.LastLoginOn, u.ActivationExpires, u.ActivatedOn
    FROM dbo.T332CabinetMembre m
    JOIN dbo.T015User u ON u.UserGUID = m.UserGUID AND u.IsDeleted = 0
    LEFT JOIN dbo.T335CabinetRole r ON r.Id = m.RoleId
    WHERE m.CabinetId = @Id AND m.IsActive = 1
    ORDER BY CASE WHEN m.Role IN ('admin', 'solo') THEN 0 ELSE 1 END, u.Email;

    SELECT k.CompanyGUID, dbo.fCompanyName(k.CompanyGUID) AS Nom,
           LTRIM(RTRIM(ISNULL(a.FirstName, N'') + N' ' + ISNULL(a.LastName, N''))) AS Responsable
    FROM dbo.T010Company k
    OUTER APPLY (SELECT TOP 1 d.AssignedUserGUID FROM dbo.T334CabinetDossier d
                 WHERE d.CabinetId = @Id AND d.CompanyGUID = k.CompanyGUID ORDER BY d.Id) d
    LEFT JOIN dbo.T015User a ON a.UserGUID = d.AssignedUserGUID AND a.IsDeleted = 0
    WHERE k.ComptableGUID IN (SELECT m.UserGUID FROM dbo.T332CabinetMembre m WHERE m.CabinetId = @Id AND m.IsActive = 1)
    ORDER BY Nom;
END
GO

CREATE OR ALTER PROCEDURE dbo.s1046SaveCabinetPortail
    @Id                     INT,
    @Nom                    NVARCHAR(150),
    @Responsable            NVARCHAR(150) = NULL,
    @Description            NVARCHAR(500) = NULL,
    @Ville                  NVARCHAR(100) = NULL,
    @Province               NVARCHAR(50)  = NULL,
    @Courriel               NVARCHAR(200) = NULL,
    @Telephone              NVARCHAR(40)  = NULL,
    @SiteWeb                NVARCHAR(250) = NULL,
    @AccepteNouveauxClients BIT,
    @FichePublique          BIT,
    @IsActive               BIT,
    @ErrorCode              INT OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    SET @ErrorCode = 0;
    SET @Nom = LTRIM(RTRIM(ISNULL(@Nom, N'')));
    IF @Nom = N'' BEGIN SET @ErrorCode = 7; RETURN; END

    DECLARE @certId INT, @langues NVARCHAR(50), @specs NVARCHAR(200);
    IF NOT EXISTS (SELECT 1 FROM dbo.T331Cabinet WHERE Id = @Id) BEGIN SET @ErrorCode = 5; RETURN; END
    SELECT @certId = CabinetCertifieId, @langues = Langues, @specs = Specialites FROM dbo.T331Cabinet WHERE Id = @Id;

    BEGIN TRANSACTION;
    UPDATE dbo.T331Cabinet
    SET Nom = @Nom, Responsable = @Responsable, [Description] = @Description, Ville = @Ville, Province = @Province,
        Courriel = @Courriel, Telephone = @Telephone, SiteWeb = @SiteWeb,
        AccepteNouveauxClients = @AccepteNouveauxClients, FichePublique = @FichePublique, IsActive = @IsActive
    WHERE Id = @Id;

    -- Annuaire (T319), comme s0936 ; un cabinet inactif n'y paraît jamais.
    IF @FichePublique = 1 AND @IsActive = 1
    BEGIN
        IF @certId IS NULL
        BEGIN
            INSERT INTO dbo.T319CabinetCertifie
                (Nom, Responsable, Ville, Province, Courriel, Telephone, SiteWeb, Langues, Specialites, [Description], IsActive)
            VALUES (@Nom, @Responsable, @Ville, ISNULL(NULLIF(@Province, N''), N'QC'), @Courriel, @Telephone, @SiteWeb,
                    ISNULL(NULLIF(@langues, N''), N'FR'), @specs, @Description, 1);
            SET @certId = SCOPE_IDENTITY();
            UPDATE dbo.T331Cabinet SET CabinetCertifieId = @certId WHERE Id = @Id;
        END
        ELSE
            UPDATE dbo.T319CabinetCertifie
            SET Nom = @Nom, Responsable = @Responsable, Ville = @Ville, Province = ISNULL(NULLIF(@Province, N''), N'QC'),
                Courriel = @Courriel, Telephone = @Telephone, SiteWeb = @SiteWeb, [Description] = @Description, IsActive = 1
            WHERE Id = @certId;
    END
    ELSE IF @certId IS NOT NULL
        UPDATE dbo.T319CabinetCertifie SET IsActive = 0 WHERE Id = @certId;
    COMMIT TRANSACTION;
END
GO

CREATE OR ALTER PROCEDURE dbo.s1047CreateCabinetPortail
    @Nom             NVARCHAR(150),
    @Email           NVARCHAR(200),
    @FirstName       NVARCHAR(100) = NULL,
    @LastName        NVARCHAR(100) = NULL,
    @PlaceholderHash NVARCHAR(500),
    @NewId           INT OUTPUT,
    @Token           UNIQUEIDENTIFIER OUTPUT,
    @ErrorCode       INT OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET @ErrorCode = 0; SET @NewId = 0; SET @Token = NULL;
    SET @Nom = LTRIM(RTRIM(ISNULL(@Nom, N'')));
    IF @Nom = N'' BEGIN SET @ErrorCode = 7; RETURN; END
    IF EXISTS (SELECT 1 FROM dbo.T015User WHERE Email = @Email AND IsDeleted = 0) BEGIN SET @ErrorCode = 1; RETURN; END

    DECLARE @uid UNIQUEIDENTIFIER = NEWID();
    BEGIN TRY
        BEGIN TRANSACTION;
        INSERT INTO dbo.T331Cabinet (Nom, Responsable, Courriel)
        VALUES (@Nom, LEFT(NULLIF(LTRIM(RTRIM(ISNULL(@FirstName, N'') + N' ' + ISNULL(@LastName, N''))), N''), 150), @Email);
        SET @NewId = SCOPE_IDENTITY();

        SET @Token = NEWID();
        INSERT INTO dbo.T015User
            (CompanyGUID, UserGUID, Email, PasswordHash, FirstName, LastName,
             IsAdmin, IsAccountant, IsActive, IsEmailVerified, ActivationToken, ActivationExpires, CreatedBy)
        VALUES
            ('00000000-0000-0000-0000-000000000000', @uid, @Email, @PlaceholderHash, @FirstName, @LastName,
             0, 1, 0, 0, @Token, DATEADD(DAY, 7, GETDATE()), N'cabinet-console');

        INSERT INTO dbo.T332CabinetMembre (CabinetId, UserGUID, Role) VALUES (@NewId, @uid, 'admin');
        EXEC dbo.s1007ProvisionRolesCabinet @CabinetId = @NewId;
        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        SET @ErrorCode = CASE WHEN ERROR_NUMBER() IN (2601, 2627) THEN 1 ELSE 10000 + ERROR_NUMBER() END;
        SET @NewId = 0; SET @Token = NULL;
    END CATCH
END
GO

CREATE OR ALTER PROCEDURE dbo.s1048ResendCabinetInvite
    @CabinetId INT,
    @MembreId  INT,
    @Token     UNIQUEIDENTIFIER OUTPUT,
    @Email     NVARCHAR(200) OUTPUT,
    @ErrorCode INT OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET @ErrorCode = 0; SET @Token = NULL; SET @Email = NULL;
    DECLARE @uid INT;
    SELECT @uid = u.Id, @Email = u.Email
    FROM dbo.T332CabinetMembre m
    JOIN dbo.T015User u ON u.UserGUID = m.UserGUID AND u.IsDeleted = 0
    -- jamais activé : un compte désactivé volontairement ne reçoit pas de jeton
    WHERE m.Id = @MembreId AND m.CabinetId = @CabinetId AND m.IsActive = 1
      AND u.IsActive = 0 AND u.ActivatedOn IS NULL;
    IF @uid IS NULL BEGIN SET @ErrorCode = 5; SET @Email = NULL; RETURN; END

    SET @Token = NEWID();
    UPDATE dbo.T015User SET ActivationToken = @Token, ActivationExpires = DATEADD(DAY, 7, GETDATE()) WHERE Id = @uid;
END
GO
