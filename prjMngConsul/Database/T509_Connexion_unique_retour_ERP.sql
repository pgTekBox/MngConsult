-- =============================================================================
-- T509 : connexion unique dans l'autre sens, 60secPaie → 60Sec (l'ERP).
--   La session de l'ERP vit en mémoire (20 min d'inactivité, perdue à chaque
--   republication) : en revenant de la paie, 60Sec redemandait la connexion.
--   « Retour à 60Sec » passe maintenant par VersErp.aspx de la paie, qui crée un
--   jeton à usage unique (60 s, empreinte SHA-256 seulement) ; wbfDepuisPaie.aspx
--   de l'ERP le consomme et ouvre la session comme wbfLogin.
--
--   T507PaieJeton.Destination : 'PAIE' (ERP → paie, T507) ou 'ERP' (paie → ERP)
--   s1132ConsommerJetonPaie    : ne consomme plus que les jetons 'PAIE'
--   s1133CreerJetonErp         : paie, crée un jeton 'ERP' pour un compte actif
--   s1134ConsommerJetonErp     : ERP, consomme un jeton 'ERP' et rend le compte
-- =============================================================================
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

IF COL_LENGTH('dbo.T507PaieJeton', 'Destination') IS NULL
    ALTER TABLE dbo.T507PaieJeton
        ADD Destination VARCHAR(4) NOT NULL CONSTRAINT DF_T507PaieJeton_Destination DEFAULT 'PAIE';
GO

CREATE OR ALTER PROCEDURE dbo.s1132ConsommerJetonPaie
    @JetonHash VARBINARY(32)
AS
BEGIN
    SET NOCOUNT ON;
    UPDATE dbo.T507PaieJeton
       SET UtiliseLe = SYSUTCDATETIME()
    OUTPUT inserted.Email, inserted.CompanyGUID, inserted.Lang
     WHERE JetonHash = @JetonHash
       AND Destination = 'PAIE'
       AND UtiliseLe IS NULL
       AND ExpireLe > SYSUTCDATETIME();
END
GO

-- -----------------------------------------------------------------------------
-- 60secPaie : crée un jeton vers l'ERP. Rend Cree = 1 si créé, 0 sinon.
-- -----------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE dbo.s1133CreerJetonErp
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

    INSERT INTO dbo.T507PaieJeton (JetonHash, Email, CompanyGUID, Lang, ExpireLe, Destination)
    VALUES (@JetonHash, LOWER(LTRIM(RTRIM(@Email))), @CompanyGUID, @Lang,
            DATEADD(SECOND, @Secondes, SYSUTCDATETIME()), 'ERP');
    SELECT CAST(1 AS BIT) AS Cree;
END
GO

-- -----------------------------------------------------------------------------
-- ERP : consomme un jeton 'ERP' (une fois, avant expiration) et rend le compte
-- actif correspondant : UserId, Email, CompanyGUID (compagnie maison), IsAccountant,
-- EstMembreCabinet, Lang. Aucune ligne si le jeton ou le compte n'est pas valide.
-- -----------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE dbo.s1134ConsommerJetonErp
    @JetonHash VARBINARY(32)
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @j TABLE (Email NVARCHAR(200), Lang VARCHAR(2));

    UPDATE dbo.T507PaieJeton
       SET UtiliseLe = SYSUTCDATETIME()
    OUTPUT inserted.Email, inserted.Lang INTO @j
     WHERE JetonHash = @JetonHash
       AND Destination = 'ERP'
       AND UtiliseLe IS NULL
       AND ExpireLe > SYSUTCDATETIME();

    SELECT u.Id AS UserId,
           u.Email,
           u.CompanyGUID,
           CAST(ISNULL(u.IsAccountant, 0) AS BIT) AS IsAccountant,
           CAST(CASE WHEN EXISTS (SELECT 1 FROM dbo.T332CabinetMembre m
                                  JOIN dbo.T331Cabinet cab ON cab.Id = m.CabinetId AND cab.IsActive = 1
                                  WHERE m.UserGUID = u.UserGUID AND m.IsActive = 1)
                     THEN 1 ELSE 0 END AS BIT) AS EstMembreCabinet,
           j.Lang
      FROM @j j
      JOIN dbo.T015User u ON u.Email = j.Email
     WHERE ISNULL(u.IsDeleted, 0) = 0
       AND ISNULL(u.IsActive, 1) = 1;
END
GO
