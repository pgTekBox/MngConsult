-- =============================================================================
-- T567 — Ma journée du cabinet : « Activités entre le comptable et son client »
--
-- La 3e boîte (ex-« Activités sous le contrôle du cabinet comptable ») devient un
-- tableau (maquette) : client, activité, échéance, statut, responsabilité,
-- responsable, Agir ; regroupé par responsabilité (à faire par le cabinet / par
-- le client / terminées), client, responsable, type ou aucun. Les échanges avec
-- le client rattachés à l'activité s'affichent sous elle.
--
-- T339DossierTache : + Responsabilite ('cabinet' / 'client'), + Attente
--   (reviser = À réviser ; pieces = Pièces attendues ; signature = Signature
--   attendue ; procuration = Procurations ; client = En attente du client),
--   + HorsForfait (travail hors forfait).
-- T341Echange : + TacheId (activité de l'échange), + Couleur du message
--   (rouge / jaune / bleu / noir, comme les messages internes).
-- s0953AddEchangeClient : la réponse du client est rattachée à l'activité du
--   dernier message du cabinet dans ce dossier (si elle n'est pas terminée).
-- s1187ListJourneeActivites : activités du périmètre (hors factures), ouvertes
--   ou terminées depuis 30 jours + leurs échanges (lecture).
-- s1188SaveJourneeActivite : créer une activité (« + Activité »).
-- s1189AddActiviteEchange : écrire au client au sujet d'une activité.
-- s1190SetActiviteEtat : changer statut d'attente / responsabilité.
-- =============================================================================
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

IF COL_LENGTH('dbo.T339DossierTache', 'Responsabilite') IS NULL
    ALTER TABLE dbo.T339DossierTache ADD Responsabilite varchar(10) NULL;
IF COL_LENGTH('dbo.T339DossierTache', 'Attente') IS NULL
    ALTER TABLE dbo.T339DossierTache ADD Attente varchar(20) NULL;
IF COL_LENGTH('dbo.T339DossierTache', 'HorsForfait') IS NULL
    ALTER TABLE dbo.T339DossierTache ADD HorsForfait bit NOT NULL CONSTRAINT DF_T339_HorsForfait DEFAULT 0;
IF COL_LENGTH('dbo.T341Echange', 'TacheId') IS NULL
    ALTER TABLE dbo.T341Echange ADD TacheId int NULL;
IF COL_LENGTH('dbo.T341Echange', 'Couleur') IS NULL
    ALTER TABLE dbo.T341Echange ADD Couleur varchar(10) NULL;
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'IX_T341_Tache' AND object_id = OBJECT_ID('dbo.T341Echange'))
    CREATE INDEX IX_T341_Tache ON dbo.T341Echange (TacheId);
GO

-- ── Réponse du client : rattachée à l'activité du dernier message du cabinet ──
CREATE OR ALTER PROCEDURE dbo.s0953AddEchangeClient
    @CompanyGUID uniqueidentifier,
    @UserId      int,
    @Texte       nvarchar(2000),
    @ErrorCode   int OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET @ErrorCode = 0;

    -- Le cabinet du dossier (via ComptableGUID d'un membre).
    DECLARE @cabId int, @ug uniqueidentifier;
    SELECT @ug = UserGUID FROM dbo.T015User WHERE Id = @UserId;
    SELECT TOP 1 @cabId = m.CabinetId
    FROM dbo.T010Company c
    JOIN dbo.T332CabinetMembre m ON m.UserGUID = c.ComptableGUID AND m.IsActive = 1
    JOIN dbo.T331Cabinet cab ON cab.Id = m.CabinetId AND cab.IsActive = 1
    WHERE c.CompanyGUID = @CompanyGUID;
    IF @cabId IS NULL BEGIN SET @ErrorCode = 6; RETURN; END   -- pas de cabinet rattaché

    -- (T567) Activité du dernier message du cabinet, si elle est encore ouverte
    DECLARE @tache int;
    SELECT TOP 1 @tache = e.TacheId
    FROM dbo.T341Echange e
    WHERE e.CompanyGUID = @CompanyGUID AND e.CabinetId = @cabId AND e.Expediteur = 'cabinet'
    ORDER BY e.Utc DESC, e.Id DESC;
    IF @tache IS NOT NULL AND NOT EXISTS (SELECT 1 FROM dbo.T339DossierTache WHERE Id = @tache AND Statut <> 'fait')
        SET @tache = NULL;

    INSERT INTO dbo.T341Echange (CabinetId, CompanyGUID, Expediteur, UserGUID, Texte, LuCabinet, LuClient, TacheId)
    VALUES (@cabId, @CompanyGUID, 'client', @ug, @Texte, 0, 1, @tache);
END
GO

-- ── Lecture : 1) activités, 2) leurs échanges, 3) dossiers (pour « + Activité ») ──
CREATE OR ALTER PROCEDURE dbo.s1187ListJourneeActivites
    @UserId varchar(200)
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @uid uniqueidentifier;
    SELECT TOP 1 @uid = u.UserGUID
    FROM dbo.T015User u
    JOIN dbo.T332CabinetMembre m ON m.UserGUID = u.UserGUID AND m.IsActive = 1
    WHERE u.email = @UserId AND u.IsDeleted = 0
    ORDER BY m.Id;

    DECLARE @a TABLE (Id int PRIMARY KEY);
    INSERT INTO @a (Id)
    SELECT t.Id
    FROM dbo.T339DossierTache t
    JOIN dbo.fCabinetDossiers(@uid) f ON f.CompanyGUID = t.CompanyGUID
    WHERE ISNULL(t.Source, N'') NOT IN (N'FACT_RETARD', N'FACT_FOURN_RETARD')
      AND (t.Statut <> 'fait' OR t.DoneUtc >= DATEADD(day, -30, SYSUTCDATETIME()));

    SELECT t.Id, t.Titre, t.Description,
           CONVERT(varchar(40), t.CompanyGUID) AS CompanyGUID,
           dbo.fCompanyName(t.CompanyGUID) AS DossierNom,
           CONVERT(varchar(40), t.AssignedUserGUID) AS AssignedUserGUID,
           LTRIM(RTRIM(ISNULL(au.FirstName, N'') + N' ' + ISNULL(au.LastName, N''))) AS AssignedNom,
           t.Echeance,
           DATEDIFF(DAY, CAST(GETDATE() AS date), t.Echeance) AS Jours,
           t.Statut, t.Source, t.DocumentId, t.DoneUtc,
           ISNULL(t.Responsabilite, CASE WHEN t.Attente IN ('pieces','signature','procuration','client') THEN 'client' ELSE 'cabinet' END) AS Responsabilite,
           t.Attente, t.HorsForfait,
           cl.ClientNom
    FROM dbo.T339DossierTache t
    JOIN @a x ON x.Id = t.Id
    LEFT JOIN dbo.T015User au ON au.UserGUID = t.AssignedUserGUID
    OUTER APPLY (SELECT TOP 1 LTRIM(RTRIM(ISNULL(u.FirstName, N'') + N' ' + ISNULL(u.LastName, N''))) AS ClientNom
                 FROM dbo.T015User u
                 WHERE u.CompanyGUID = t.CompanyGUID AND u.IsAdmin = 1 AND u.IsDeleted = 0
                 ORDER BY u.IsActive DESC, u.Id) cl
    ORDER BY ISNULL(t.Echeance, '9999-12-31'), t.Id;

    SELECT e.Id, e.TacheId, e.Utc, e.Expediteur, e.Texte, e.Couleur,
           LTRIM(RTRIM(ISNULL(u.FirstName, N'') + N' ' + ISNULL(u.LastName, N''))) AS ParNom
    FROM dbo.T341Echange e
    JOIN @a x ON x.Id = e.TacheId
    LEFT JOIN dbo.T015User u ON u.UserGUID = e.UserGUID
    ORDER BY e.Utc, e.Id;

    SELECT CONVERT(varchar(40), f.CompanyGUID) AS CompanyGUID, dbo.fCompanyName(f.CompanyGUID) AS Nom
    FROM dbo.fCabinetDossiers(@uid) f
    ORDER BY dbo.fCompanyName(f.CompanyGUID);
END
GO

-- ── « + Activité » : créer une activité dans un dossier du périmètre ─────────
-- @ErrorCode : 0 ok, 3 titre vide, 6 hors périmètre
CREATE OR ALTER PROCEDURE dbo.s1188SaveJourneeActivite
    @UserId           varchar(200),
    @CompanyGUID      uniqueidentifier,
    @Titre            nvarchar(200),
    @Description      nvarchar(max) = NULL,
    @AssignedUserGUID uniqueidentifier = NULL,
    @Echeance         date = NULL,
    @Responsabilite   varchar(10) = 'cabinet',
    @Attente          varchar(20) = NULL,
    @HorsForfait      bit = 0,
    @NewId            int OUTPUT,
    @ErrorCode        int OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET @ErrorCode = 0; SET @NewId = 0;
    SET @Titre = LTRIM(RTRIM(ISNULL(@Titre, N'')));
    IF @Titre = N'' BEGIN SET @ErrorCode = 3; RETURN; END
    IF @Responsabilite NOT IN ('cabinet','client') SET @Responsabilite = 'cabinet';
    IF @Attente NOT IN ('reviser','pieces','signature','procuration','client') SET @Attente = NULL;

    -- Responsable au cabinet : un membre actif du même cabinet, sinon celui qui crée
    DECLARE @uid uniqueidentifier, @cabId int;
    SELECT TOP 1 @uid = u.UserGUID, @cabId = m.CabinetId FROM dbo.T015User u
    JOIN dbo.T332CabinetMembre m ON m.UserGUID = u.UserGUID AND m.IsActive = 1
    WHERE u.email = @UserId AND u.IsDeleted = 0 ORDER BY m.Id;
    IF @AssignedUserGUID IS NOT NULL AND NOT EXISTS (SELECT 1 FROM dbo.T332CabinetMembre WHERE CabinetId = @cabId AND IsActive = 1 AND UserGUID = @AssignedUserGUID)
        SET @AssignedUserGUID = NULL;
    SET @AssignedUserGUID = ISNULL(@AssignedUserGUID, @uid);

    DECLARE @id int, @err int;
    EXEC dbo.s0943SaveTache @UserId = @UserId, @Id = 0, @CompanyGUID = @CompanyGUID, @Titre = @Titre,
         @Description = @Description, @AssignedUserGUID = @AssignedUserGUID, @Echeance = @Echeance,
         @Statut = 'afaire', @NewId = @id OUTPUT, @ErrorCode = @err OUTPUT;
    IF @err <> 0 BEGIN SET @ErrorCode = @err; RETURN; END

    UPDATE dbo.T339DossierTache
    SET Responsabilite = @Responsabilite, Attente = @Attente, HorsForfait = ISNULL(@HorsForfait, 0)
    WHERE Id = @id;
    SET @NewId = @id;
END
GO

-- ── Écrire au client au sujet d'une activité (échange rattaché) ──────────────
-- @ClientEmail : courriel de l'admin du client, pour la notification.
-- @ErrorCode : 0 ok, 3 texte vide, 6 hors périmètre
CREATE OR ALTER PROCEDURE dbo.s1189AddActiviteEchange
    @UserId      varchar(200),
    @TacheId     int,
    @Texte       nvarchar(2000),
    @Couleur     varchar(10) = NULL,
    @ClientEmail nvarchar(200) OUTPUT,
    @ErrorCode   int OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET @ErrorCode = 0; SET @ClientEmail = NULL;
    SET @Texte = LTRIM(RTRIM(ISNULL(@Texte, N'')));
    IF @Texte = N'' BEGIN SET @ErrorCode = 3; RETURN; END
    IF @Couleur NOT IN ('rouge','jaune','bleu','noir') SET @Couleur = NULL;

    DECLARE @uid uniqueidentifier, @cabId int, @cg uniqueidentifier, @titre nvarchar(200);
    SELECT TOP 1 @uid = u.UserGUID, @cabId = m.CabinetId FROM dbo.T015User u
    JOIN dbo.T332CabinetMembre m ON m.UserGUID = u.UserGUID AND m.IsActive = 1
    WHERE u.email = @UserId AND u.IsDeleted = 0 ORDER BY m.Id;
    SELECT @cg = CompanyGUID, @titre = Titre FROM dbo.T339DossierTache WHERE Id = @TacheId;
    IF @uid IS NULL OR @cg IS NULL OR NOT EXISTS (SELECT 1 FROM dbo.fCabinetDossiers(@uid) WHERE CompanyGUID = @cg)
    BEGIN SET @ErrorCode = 6; RETURN; END

    INSERT INTO dbo.T341Echange (CabinetId, CompanyGUID, Expediteur, UserGUID, Texte, LuCabinet, LuClient, TacheId, Couleur)
    VALUES (@cabId, @cg, 'cabinet', @uid, @Texte, 1, 0, @TacheId, @Couleur);

    DECLARE @jtxt nvarchar(500) = N'Message envoyé au client (« ' + @titre + N' »).';
    EXEC dbo.s0946AddJournal @cabId, @cg, @uid, 'echange', @jtxt;

    SELECT TOP 1 @ClientEmail = Email FROM dbo.T015User
    WHERE CompanyGUID = @cg AND IsAdmin = 1 AND IsActive = 1 AND IsDeleted = 0 ORDER BY Id;
END
GO

-- ── Statut d'attente et responsabilité d'une activité ────────────────────────
-- @Attente '' = aucune (À faire). @ErrorCode : 0 ok, 6 hors périmètre
CREATE OR ALTER PROCEDURE dbo.s1190SetActiviteEtat
    @UserId         varchar(200),
    @Id             int,
    @Attente        varchar(20),
    @Responsabilite varchar(10),
    @ErrorCode      int OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET @ErrorCode = 0;
    IF @Attente NOT IN ('reviser','pieces','signature','procuration','client') SET @Attente = NULL;
    IF @Responsabilite NOT IN ('cabinet','client') SET @Responsabilite = NULL;

    DECLARE @uid uniqueidentifier, @cabId int, @cg uniqueidentifier, @titre nvarchar(200);
    SELECT TOP 1 @uid = u.UserGUID, @cabId = m.CabinetId FROM dbo.T015User u
    JOIN dbo.T332CabinetMembre m ON m.UserGUID = u.UserGUID AND m.IsActive = 1
    WHERE u.email = @UserId AND u.IsDeleted = 0 ORDER BY m.Id;
    SELECT @cg = CompanyGUID, @titre = Titre FROM dbo.T339DossierTache WHERE Id = @Id;
    IF @uid IS NULL OR @cg IS NULL OR NOT EXISTS (SELECT 1 FROM dbo.fCabinetDossiers(@uid) WHERE CompanyGUID = @cg)
    BEGIN SET @ErrorCode = 6; RETURN; END

    UPDATE dbo.T339DossierTache
    SET Attente = @Attente, Responsabilite = ISNULL(@Responsabilite, Responsabilite)
    WHERE Id = @Id;

    DECLARE @jtxt nvarchar(500) = N'« ' + @titre + N' » : statut ' + ISNULL(@Attente, N'à faire')
                                + ISNULL(N', responsabilité ' + @Responsabilite, N'');
    EXEC dbo.s0946AddJournal @cabId, @cg, @uid, 'statut', @jtxt;
END
GO
