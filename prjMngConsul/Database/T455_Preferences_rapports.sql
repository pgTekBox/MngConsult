-- =============================================================================
-- T455 : préférences des rapports, par usager et par compagnie.
--   Première utilisation : les périodes ajoutées à l'état des résultats
--   (wbfEtatResultats, « + Ajouter une période ») — à son retour, l'usager
--   retrouve ses colonnes.
--
--   T455RapportPreference   (UserId, CompanyGUID, Rapport) → Valeur
--   s1087GetPreferenceRapport   @UserId, @CompanyGUID, @Rapport → Valeur
--   s1088SavePreferenceRapport  @UserId, @CompanyGUID, @Rapport, @Valeur
--        (valeur vide = préférence retirée)
-- =============================================================================
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

IF OBJECT_ID('dbo.T455RapportPreference') IS NULL
BEGIN
    CREATE TABLE dbo.T455RapportPreference (
        [UserId]      INT              NOT NULL,
        [CompanyGUID] UNIQUEIDENTIFIER NOT NULL,
        [Rapport]     VARCHAR(40)      NOT NULL,
        [Valeur]      NVARCHAR(2000)   NOT NULL,
        [ModifieLe]   DATETIME         NOT NULL CONSTRAINT DF_T455_ModifieLe DEFAULT (GETDATE()),
        CONSTRAINT PK_T455RapportPreference PRIMARY KEY ([UserId], [CompanyGUID], [Rapport])
    );
END
GO

CREATE OR ALTER PROCEDURE dbo.s1087GetPreferenceRapport
    @UserId      INT,
    @CompanyGUID UNIQUEIDENTIFIER,
    @Rapport     VARCHAR(40)
AS
BEGIN
    SET NOCOUNT ON;
    SELECT [Valeur] FROM dbo.T455RapportPreference
     WHERE [UserId] = @UserId AND [CompanyGUID] = @CompanyGUID AND [Rapport] = @Rapport;
END
GO

CREATE OR ALTER PROCEDURE dbo.s1088SavePreferenceRapport
    @UserId      INT,
    @CompanyGUID UNIQUEIDENTIFIER,
    @Rapport     VARCHAR(40),
    @Valeur      NVARCHAR(2000)
AS
BEGIN
    SET NOCOUNT ON;
    IF @Valeur IS NULL OR LTRIM(RTRIM(@Valeur)) = ''
    BEGIN
        DELETE FROM dbo.T455RapportPreference
         WHERE [UserId] = @UserId AND [CompanyGUID] = @CompanyGUID AND [Rapport] = @Rapport;
        RETURN;
    END
    UPDATE dbo.T455RapportPreference SET [Valeur] = @Valeur, [ModifieLe] = GETDATE()
     WHERE [UserId] = @UserId AND [CompanyGUID] = @CompanyGUID AND [Rapport] = @Rapport;
    IF @@ROWCOUNT = 0
        INSERT INTO dbo.T455RapportPreference ([UserId], [CompanyGUID], [Rapport], [Valeur])
        VALUES (@UserId, @CompanyGUID, @Rapport, @Valeur);
END
GO
