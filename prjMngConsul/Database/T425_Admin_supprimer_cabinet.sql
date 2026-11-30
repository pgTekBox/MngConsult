-- =============================================================================
-- T425 : console Sec60Admin, suppression d'un cabinet (Gestion des cabinets)
--   T331Cabinet.IsDeleted / DeletedUtc : suppression logique, rien n'est effacé.
--   s1049DeleteCabinetPortail : supprime un cabinet SANS client. Ses membres perdent
--     leur accès ; le compte d'un membre qui n'a ni compagnie ni autre cabinet est
--     supprimé aussi (IsDeleted), son courriel redevient libre ; la fiche
--     d'annuaire liée est masquée.
--     @ErrorCode : 0 OK, 5 introuvable, 8 le cabinet a encore des clients
--   s1044, s1045, s1046, s1048 (T424) : ignorent les cabinets supprimés.
-- =============================================================================
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF COL_LENGTH('dbo.T331Cabinet', 'IsDeleted') IS NULL
    ALTER TABLE dbo.T331Cabinet ADD
        IsDeleted  BIT NOT NULL CONSTRAINT DF_T331Cabinet_IsDeleted DEFAULT (0),
        DeletedUtc DATETIME2(0) NULL;
GO

CREATE OR ALTER PROCEDURE dbo.s1049DeleteCabinetPortail
    @Id        INT,
    @ErrorCode INT OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    SET @ErrorCode = 0;

    BEGIN TRANSACTION;
    -- verrou : deux suppressions en même temps
    IF NOT EXISTS (SELECT 1 FROM dbo.T331Cabinet WITH (UPDLOCK, HOLDLOCK) WHERE Id = @Id AND IsDeleted = 0)
    BEGIN
        SET @ErrorCode = 5;
        COMMIT TRANSACTION;
        RETURN;
    END
    -- tout membre, même retiré : un client ne doit pas rester sans comptable
    IF EXISTS (SELECT 1 FROM dbo.T010Company k
               WHERE k.ComptableGUID IN (SELECT UserGUID FROM dbo.T332CabinetMembre WHERE CabinetId = @Id))
    BEGIN
        SET @ErrorCode = 8;
        COMMIT TRANSACTION;
        RETURN;
    END

    DECLARE @membres TABLE (UserGUID UNIQUEIDENTIFIER PRIMARY KEY);
    INSERT INTO @membres SELECT DISTINCT UserGUID FROM dbo.T332CabinetMembre WHERE CabinetId = @Id;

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
    WHERE c.IsDeleted = 0
      AND (@Search IS NULL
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
    FROM dbo.T331Cabinet WHERE Id = @Id AND IsDeleted = 0;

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
    IF NOT EXISTS (SELECT 1 FROM dbo.T331Cabinet WHERE Id = @Id AND IsDeleted = 0) BEGIN SET @ErrorCode = 5; RETURN; END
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
    JOIN dbo.T331Cabinet c ON c.Id = m.CabinetId AND c.IsDeleted = 0
    JOIN dbo.T015User u ON u.UserGUID = m.UserGUID AND u.IsDeleted = 0
    -- jamais activé : un compte désactivé volontairement ne reçoit pas de jeton
    WHERE m.Id = @MembreId AND m.CabinetId = @CabinetId AND m.IsActive = 1
      AND u.IsActive = 0 AND u.ActivatedOn IS NULL;
    IF @uid IS NULL BEGIN SET @ErrorCode = 5; SET @Email = NULL; RETURN; END

    SET @Token = NEWID();
    UPDATE dbo.T015User SET ActivationToken = @Token, ActivationExpires = DATEADD(DAY, 7, GETDATE()) WHERE Id = @uid;
END
GO
