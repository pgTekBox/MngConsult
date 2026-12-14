-- =============================================================================
-- T507 : connexion unique ERP → 60secPaie.
--   Le lien « Paie (60secPaie) » du portail comptable passe par wbfPaie.aspx :
--   l'ERP crée un jeton aléatoire à usage unique (60 s), n'en garde que
--   l'empreinte SHA-256, et redirige vers {URL_PAIE}Sso.aspx?t=<jeton>.
--   60secPaie consomme le jeton (une seule fois, avant expiration) et ouvre
--   la session du même courriel, sans redemander le mot de passe.
--
--   T507PaieJeton            : jetons (empreinte, courriel, compagnie, langue)
--   s1131CreerJetonPaie      : ERP, crée le jeton d'un compte actif
--   s1132ConsommerJetonPaie  : 60secPaie, consomme le jeton (atomique)
-- =============================================================================
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

IF OBJECT_ID('dbo.T507PaieJeton', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.T507PaieJeton (
        Id          INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_T507PaieJeton PRIMARY KEY,
        JetonHash   VARBINARY(32)     NOT NULL,
        Email       NVARCHAR(200)     NOT NULL,
        CompanyGUID UNIQUEIDENTIFIER  NULL,      -- compagnie à ouvrir dans la paie (revérifiée par la paie)
        Lang        VARCHAR(2)        NULL,
        CreeLe      DATETIME2(0)      NOT NULL CONSTRAINT DF_T507PaieJeton_CreeLe DEFAULT SYSUTCDATETIME(),
        ExpireLe    DATETIME2(0)      NOT NULL,
        UtiliseLe   DATETIME2(0)      NULL
    );
    CREATE UNIQUE INDEX UX_T507PaieJeton_Hash ON dbo.T507PaieJeton (JetonHash);
END
GO

-- -----------------------------------------------------------------------------
-- ERP : crée un jeton pour un compte actif et non supprimé. Rend 1 si créé, 0 sinon.
-- Purge au passage les jetons de plus d'un jour.
-- -----------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE dbo.s1131CreerJetonPaie
    @JetonHash   VARBINARY(32),
    @Email       NVARCHAR(200),
    @CompanyGUID UNIQUEIDENTIFIER = NULL,
    @Lang        VARCHAR(2) = NULL,
    @Secondes    INT = 60
AS
BEGIN
    SET NOCOUNT ON;
    DELETE FROM dbo.T507PaieJeton WHERE CreeLe < DATEADD(DAY, -1, SYSUTCDATETIME());

    IF NOT EXISTS (SELECT 1 FROM dbo.T015User
                   WHERE Email = @Email AND ISNULL(IsDeleted, 0) = 0 AND ISNULL(IsActive, 1) = 1)
    BEGIN
        SELECT CAST(0 AS BIT) AS Cree;
        RETURN;
    END

    INSERT INTO dbo.T507PaieJeton (JetonHash, Email, CompanyGUID, Lang, ExpireLe)
    VALUES (@JetonHash, LOWER(LTRIM(RTRIM(@Email))), @CompanyGUID, @Lang,
            DATEADD(SECOND, @Secondes, SYSUTCDATETIME()));
    SELECT CAST(1 AS BIT) AS Cree;
END
GO

-- -----------------------------------------------------------------------------
-- 60secPaie : consomme un jeton valide (non utilisé, non expiré) en une seule
-- instruction. Rend Email, CompanyGUID, Lang, ou aucune ligne.
-- -----------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE dbo.s1132ConsommerJetonPaie
    @JetonHash VARBINARY(32)
AS
BEGIN
    SET NOCOUNT ON;
    UPDATE dbo.T507PaieJeton
       SET UtiliseLe = SYSUTCDATETIME()
    OUTPUT inserted.Email, inserted.CompanyGUID, inserted.Lang
     WHERE JetonHash = @JetonHash
       AND UtiliseLe IS NULL
       AND ExpireLe > SYSUTCDATETIME();
END
GO
