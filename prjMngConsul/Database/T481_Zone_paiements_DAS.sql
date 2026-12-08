-- =============================================================================
-- T481 : zone « Paiements DAS » dans les accès d'un dossier confié (T336/T393)
--   La remise des retenues à la source sort de la zone « Employés » :
--     - s1015SetActionsDossier connaît l'action « das » ;
--     - s1108DasRegleeDossier : vrai si « das » a été réglée pour l'utilisateur dans
--       le dossier ; sinon l'application lui donne le niveau d'« employes » (comme avant).
--   Aucune donnée existante n'est modifiée.
-- =============================================================================
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO

CREATE OR ALTER PROCEDURE dbo.s1015SetActionsDossier
    @UserId      varchar(200),
    @MembreId    int,
    @CompanyGUID uniqueidentifier,
    @Actions     nvarchar(1000),
    @ErrorCode   int OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET @ErrorCode = 0;
    DECLARE @cabId int, @role nvarchar(20);
    SELECT TOP 1 @cabId = m.CabinetId, @role = m.Role
    FROM dbo.T015User u
    JOIN dbo.T332CabinetMembre m ON m.UserGUID = u.UserGUID AND m.IsActive = 1
    WHERE u.email = @UserId AND u.IsDeleted = 0
    ORDER BY m.Id;
    IF @cabId IS NULL OR @role NOT IN ('admin', 'solo') BEGIN SET @ErrorCode = 2; RETURN; END

    DECLARE @membre uniqueidentifier = (SELECT UserGUID FROM dbo.T332CabinetMembre
                                        WHERE Id = @MembreId AND CabinetId = @cabId AND IsActive = 1);
    IF @membre IS NULL BEGIN SET @ErrorCode = 5; RETURN; END
    IF @CompanyGUID IS NULL OR NOT EXISTS (SELECT 1 FROM dbo.fCabinetDossiers((SELECT TOP 1 u.UserGUID FROM dbo.T015User u WHERE u.email = @UserId AND u.IsDeleted = 0)) f
                                            WHERE f.CompanyGUID = @CompanyGUID)
    BEGIN SET @ErrorCode = 5; RETURN; END

    DECLARE @connues TABLE (Action nvarchar(30) PRIMARY KEY);
    INSERT INTO @connues VALUES ('revenus'), ('paiements'), ('processeurs'), ('rapports'), ('comptabilite'),
                                ('taxes'), ('agenda'), ('employes'), ('das'), ('produits'), ('parametres');

    -- « action:niveau » ; une action absente ou un niveau inconnu = aucun accès
    DECLARE @voulues TABLE (Action nvarchar(30) PRIMARY KEY, Niveau nvarchar(20));
    IF LTRIM(RTRIM(ISNULL(@Actions, ''))) = '*'
        INSERT INTO @voulues SELECT Action, 'complet' FROM @connues;
    ELSE
    BEGIN
        INSERT INTO @voulues (Action, Niveau)
        SELECT c.Action, ISNULL(n.Code, 'aucun')
        FROM @connues c
        OUTER APPLY (SELECT TOP 1 LOWER(LTRIM(RTRIM(SUBSTRING(s.value, CHARINDEX(':', s.value) + 1, 50)))) AS Niv
                     FROM STRING_SPLIT(ISNULL(@Actions, ''), ',') s
                     WHERE CHARINDEX(':', s.value) > 0
                       AND LOWER(LTRIM(RTRIM(LEFT(s.value, CHARINDEX(':', s.value) - 1)))) = c.Action) v
        LEFT JOIN dbo.T338NiveauAcces n ON n.Code = v.Niv;
    END

    BEGIN TRAN;
    DELETE FROM dbo.T336DossierAction WHERE CabinetId = @cabId AND CompanyGUID = @CompanyGUID AND UserGUID = @membre;
    -- Tout « complet » = aucune restriction (aucune ligne)
    IF EXISTS (SELECT 1 FROM @voulues WHERE Niveau <> 'complet')
        INSERT INTO dbo.T336DossierAction (CabinetId, CompanyGUID, UserGUID, Action, Niveau)
        SELECT @cabId, @CompanyGUID, @membre, Action, Niveau FROM @voulues;
    COMMIT;
END
GO

-- Vrai si la zone « das » a une ligne enregistrée pour l'utilisateur dans le dossier.
CREATE OR ALTER PROCEDURE dbo.s1108DasRegleeDossier
    @UserId      varchar(200),
    @CompanyGUID uniqueidentifier
AS
BEGIN
    SET NOCOUNT ON;
    SELECT CAST(CASE WHEN EXISTS (
        SELECT 1 FROM dbo.T336DossierAction a
        JOIN dbo.T015User u ON u.UserGUID = a.UserGUID AND u.email = @UserId AND u.IsDeleted = 0
        WHERE a.CompanyGUID = @CompanyGUID AND a.Action = 'das') THEN 1 ELSE 0 END AS bit) AS Reglee;
END
GO
