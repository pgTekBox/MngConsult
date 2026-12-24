-- =============================================================================
-- T566 — Portail comptable : messages internes entre les employés du cabinet
--
-- Boîte « Messages internes » de Ma journée (maquette) : un employé écrit à un
-- autre membre du cabinet, avec une couleur qui dit le retour attendu :
--   rouge = retour urgent à faire, jaune = retour à faire (moins urgent),
--   bleu = retour non urgent, noir = tout est réglé (aucun retour attendu).
-- Le destinataire répond par un « retour » (même fil, ParentId = le message
-- d'origine), lui aussi coloré. Un fil peut être « classé » (retiré de la liste).
--
-- Réservé aux membres actifs du cabinet. Qui voit quoi :
--   administrateur (rôle admin ou solo) : tous les messages du cabinet ;
--   superviseur : ses messages + ceux des membres qu'il supervise
--                 (T332CabinetMembre.SuperviseurUserGUID = lui) ;
--   employé : seulement ses messages (envoyés ou reçus).
-- Seules les deux personnes d'un fil peuvent y répondre ; elles, l'administrateur
-- ou le superviseur qui le voit peuvent le classer.
--
-- T347CabinetMessage + s1184ListMessagesInternes (lecture),
-- s1185SaveMessageInterne (envoi / retour), s1186ClasserMessageInterne.
-- =============================================================================
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

IF OBJECT_ID('dbo.T347CabinetMessage') IS NULL
BEGIN
    CREATE TABLE dbo.T347CabinetMessage (
        Id            int IDENTITY(1,1) NOT NULL CONSTRAINT PK_T347CabinetMessage PRIMARY KEY,
        CabinetId     int              NOT NULL,
        ParentId      int              NULL,      -- NULL = message d'origine ; sinon le fil (message d'origine)
        DeUserGUID    uniqueidentifier NOT NULL,
        AUserGUID     uniqueidentifier NOT NULL,
        Texte         nvarchar(2000)   NOT NULL,
        Couleur       varchar(10)      NOT NULL,  -- rouge / jaune / bleu / noir
        CreatedUtc    datetime2(0)     NOT NULL CONSTRAINT DF_T347_Created DEFAULT SYSUTCDATETIME(),
        ClasseUtc     datetime2(0)     NULL,      -- fil classé (sur le message d'origine)
        ClasseParGUID uniqueidentifier NULL,
        CONSTRAINT CK_T347_Couleur CHECK (Couleur IN ('rouge','jaune','bleu','noir'))
    );
    CREATE INDEX IX_T347_Cabinet ON dbo.T347CabinetMessage (CabinetId, CreatedUtc);
    CREATE INDEX IX_T347_Parent ON dbo.T347CabinetMessage (ParentId);
END
GO

-- ── Lecture : 1) contexte, 2) membres du cabinet, 3) messages visibles ──────
CREATE OR ALTER PROCEDURE dbo.s1184ListMessagesInternes
    @UserId varchar(200)
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @uid uniqueidentifier, @cabId int, @role nvarchar(20);
    SELECT TOP 1 @uid = u.UserGUID, @cabId = m.CabinetId, @role = m.Role
    FROM dbo.T015User u
    JOIN dbo.T332CabinetMembre m ON m.UserGUID = u.UserGUID AND m.IsActive = 1
    JOIN dbo.T331Cabinet cab ON cab.Id = m.CabinetId AND cab.IsActive = 1
    WHERE u.email = @UserId AND u.IsDeleted = 0
    ORDER BY m.Id;

    DECLARE @admin bit = CASE WHEN @role IN ('admin', 'solo') THEN 1 ELSE 0 END;

    -- Personnes dont je vois les messages : moi + les membres que je supervise
    DECLARE @vus TABLE (UserGUID uniqueidentifier PRIMARY KEY);
    IF @uid IS NOT NULL
    BEGIN
        INSERT INTO @vus VALUES (@uid);
        INSERT INTO @vus (UserGUID)
        SELECT DISTINCT t.UserGUID FROM dbo.T332CabinetMembre t
        WHERE t.CabinetId = @cabId AND t.IsActive = 1 AND t.SuperviseurUserGUID = @uid AND t.UserGUID <> @uid;
    END

    SELECT @uid AS MeGUID, @cabId AS CabinetId, ISNULL(@role, '') AS Role, @admin AS EstAdmin,
           CAST(CASE WHEN (SELECT COUNT(*) FROM @vus) > 1 THEN 1 ELSE 0 END AS bit) AS EstSuperviseur;

    SELECT m.UserGUID,
           LTRIM(RTRIM(ISNULL(u.FirstName, '') + ' ' + ISNULL(u.LastName, ''))) AS Nom,
           u.Email
    FROM dbo.T332CabinetMembre m
    JOIN dbo.T015User u ON u.UserGUID = m.UserGUID AND u.IsDeleted = 0
    WHERE m.CabinetId = @cabId AND m.IsActive = 1
    ORDER BY u.FirstName, u.LastName, u.Email;

    -- Fils visibles (message d'origine), actifs dans les 12 derniers mois
    DECLARE @fils TABLE (Id int PRIMARY KEY);
    INSERT INTO @fils (Id)
    SELECT r.Id
    FROM dbo.T347CabinetMessage r
    WHERE r.CabinetId = @cabId AND r.ParentId IS NULL
      AND (@admin = 1
           OR r.DeUserGUID IN (SELECT UserGUID FROM @vus)
           OR r.AUserGUID  IN (SELECT UserGUID FROM @vus))
      AND (SELECT MAX(x.CreatedUtc) FROM dbo.T347CabinetMessage x WHERE x.Id = r.Id OR x.ParentId = r.Id)
          >= DATEADD(day, -366, SYSUTCDATETIME());

    SELECT m.Id, m.ParentId, m.DeUserGUID, m.AUserGUID, m.Texte, m.Couleur, m.CreatedUtc,
           r.ClasseUtc,
           LTRIM(RTRIM(ISNULL(de.FirstName, '') + ' ' + ISNULL(de.LastName, ''))) AS DeNom,
           LTRIM(RTRIM(ISNULL(a.FirstName, '') + ' ' + ISNULL(a.LastName, '')))   AS ANom
    FROM dbo.T347CabinetMessage m
    JOIN dbo.T347CabinetMessage r ON r.Id = ISNULL(m.ParentId, m.Id)
    LEFT JOIN dbo.T015User de ON de.UserGUID = m.DeUserGUID
    LEFT JOIN dbo.T015User a  ON a.UserGUID  = m.AUserGUID
    WHERE ISNULL(m.ParentId, m.Id) IN (SELECT Id FROM @fils)
    ORDER BY m.CreatedUtc DESC, m.Id DESC;
END
GO

-- ── Envoi d'un message (ParentId NULL) ou d'un retour dans un fil ───────────
-- @ErrorCode : 0 ok, 1 pas membre, 2 destinataire invalide, 3 texte vide,
--              4 couleur invalide, 5 fil introuvable, 6 pas une personne du fil
CREATE OR ALTER PROCEDURE dbo.s1185SaveMessageInterne
    @UserId     varchar(200),
    @AUserGUID  uniqueidentifier = NULL,
    @Texte      nvarchar(2000),
    @Couleur    varchar(10),
    @ParentId   int = NULL,
    @Id         int OUTPUT,
    @ErrorCode  int OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET @Id = 0; SET @ErrorCode = 0;
    DECLARE @uid uniqueidentifier, @cabId int;
    SELECT TOP 1 @uid = u.UserGUID, @cabId = m.CabinetId
    FROM dbo.T015User u
    JOIN dbo.T332CabinetMembre m ON m.UserGUID = u.UserGUID AND m.IsActive = 1
    JOIN dbo.T331Cabinet cab ON cab.Id = m.CabinetId AND cab.IsActive = 1
    WHERE u.email = @UserId AND u.IsDeleted = 0
    ORDER BY m.Id;
    IF @uid IS NULL BEGIN SET @ErrorCode = 1; RETURN; END

    SET @Texte = LTRIM(RTRIM(ISNULL(@Texte, N'')));
    IF @Texte = N'' BEGIN SET @ErrorCode = 3; RETURN; END
    IF ISNULL(@Couleur, '') NOT IN ('rouge','jaune','bleu','noir') BEGIN SET @ErrorCode = 4; RETURN; END

    IF @ParentId IS NOT NULL
    BEGIN
        DECLARE @de uniqueidentifier, @a uniqueidentifier, @rootId int;
        SELECT @rootId = ISNULL(ParentId, Id) FROM dbo.T347CabinetMessage WHERE Id = @ParentId AND CabinetId = @cabId;
        SELECT @de = DeUserGUID, @a = AUserGUID FROM dbo.T347CabinetMessage WHERE Id = @rootId AND CabinetId = @cabId;
        IF @rootId IS NULL OR @de IS NULL BEGIN SET @ErrorCode = 5; RETURN; END
        IF @uid <> @de AND @uid <> @a BEGIN SET @ErrorCode = 6; RETURN; END
        SET @AUserGUID = CASE WHEN @uid = @de THEN @a ELSE @de END;
        SET @ParentId = @rootId;
    END
    ELSE IF @AUserGUID IS NULL OR @AUserGUID = @uid
         OR NOT EXISTS (SELECT 1 FROM dbo.T332CabinetMembre WHERE CabinetId = @cabId AND IsActive = 1 AND UserGUID = @AUserGUID)
    BEGIN
        SET @ErrorCode = 2; RETURN;
    END

    INSERT INTO dbo.T347CabinetMessage (CabinetId, ParentId, DeUserGUID, AUserGUID, Texte, Couleur)
    VALUES (@cabId, @ParentId, @uid, @AUserGUID, @Texte, @Couleur);
    SET @Id = SCOPE_IDENTITY();

    -- Un retour dans un fil classé le ramène dans la liste
    IF @ParentId IS NOT NULL
        UPDATE dbo.T347CabinetMessage SET ClasseUtc = NULL, ClasseParGUID = NULL WHERE Id = @ParentId;
END
GO

-- ── Classer (ou remettre dans la liste) un fil ──────────────────────────────
-- @ErrorCode : 0 ok, 1 pas membre, 5 fil introuvable, 6 non autorisé
CREATE OR ALTER PROCEDURE dbo.s1186ClasserMessageInterne
    @UserId    varchar(200),
    @Id        int,
    @Classer   bit = 1,
    @ErrorCode int OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET @ErrorCode = 0;
    DECLARE @uid uniqueidentifier, @cabId int, @role nvarchar(20);
    SELECT TOP 1 @uid = u.UserGUID, @cabId = m.CabinetId, @role = m.Role
    FROM dbo.T015User u
    JOIN dbo.T332CabinetMembre m ON m.UserGUID = u.UserGUID AND m.IsActive = 1
    JOIN dbo.T331Cabinet cab ON cab.Id = m.CabinetId AND cab.IsActive = 1
    WHERE u.email = @UserId AND u.IsDeleted = 0
    ORDER BY m.Id;
    IF @uid IS NULL BEGIN SET @ErrorCode = 1; RETURN; END

    DECLARE @rootId int, @de uniqueidentifier, @a uniqueidentifier;
    SELECT @rootId = ISNULL(ParentId, Id) FROM dbo.T347CabinetMessage WHERE Id = @Id AND CabinetId = @cabId;
    SELECT @de = DeUserGUID, @a = AUserGUID FROM dbo.T347CabinetMessage WHERE Id = @rootId;
    IF @rootId IS NULL OR @de IS NULL BEGIN SET @ErrorCode = 5; RETURN; END

    IF NOT (@role IN ('admin', 'solo') OR @uid IN (@de, @a)
            OR EXISTS (SELECT 1 FROM dbo.T332CabinetMembre t
                       WHERE t.CabinetId = @cabId AND t.IsActive = 1 AND t.SuperviseurUserGUID = @uid
                         AND t.UserGUID IN (@de, @a)))
    BEGIN
        SET @ErrorCode = 6; RETURN;
    END

    UPDATE dbo.T347CabinetMessage
    SET ClasseUtc = CASE WHEN @Classer = 1 THEN SYSUTCDATETIME() ELSE NULL END,
        ClasseParGUID = CASE WHEN @Classer = 1 THEN @uid ELSE NULL END
    WHERE Id = @rootId;
END
GO
