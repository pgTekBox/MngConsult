-- =============================================================================
-- T451 : contrôle de la reprise (ImportationDonnees.aspx, étape 7) — l'usager
--        approuve le contrôle comme fait.
--
--   T451ControleRepriseApprobation   une ligne par compagnie : qui a approuvé,
--        quand, et combien de contrôles restaient à regarder à ce moment.
--   s1081SaveApprobationControle     approuve (remplace l'approbation existante)
--   s1082GetApprobationControle      l'approbation, avec le nom de l'usager
--   s1083AnnulerApprobationControle  retire l'approbation ; appelée aussi à
--        chaque nouvel import, à « Recommencer » et à la réinitialisation, pour
--        qu'un nouveau contrôle soit approuvé à nouveau.
-- =============================================================================
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

IF OBJECT_ID('dbo.T451ControleRepriseApprobation') IS NULL
BEGIN
    CREATE TABLE dbo.T451ControleRepriseApprobation (
        [CompanyGUID]  UNIQUEIDENTIFIER NOT NULL CONSTRAINT PK_T451ControleRepriseApprobation PRIMARY KEY,
        [ApprouvePar]  INT              NOT NULL,
        [ApprouveLe]   DATETIME         NOT NULL CONSTRAINT DF_T451_ApprouveLe DEFAULT (GETDATE()),
        [NbARegarder]  INT              NOT NULL CONSTRAINT DF_T451_NbARegarder DEFAULT (0),
        [Resume]       NVARCHAR(400)    NULL
    );
END
GO

CREATE OR ALTER PROCEDURE [dbo].[s1082GetApprobationControle]
    @CompanyGUID UNIQUEIDENTIFIER
AS
BEGIN
    SET NOCOUNT ON;
    SELECT a.[ApprouveLe], a.[NbARegarder], a.[Resume], a.[ApprouvePar],
           ISNULL(NULLIF(LTRIM(RTRIM(ISNULL(u.[FirstName], '') + ' ' + ISNULL(u.[LastName], ''))), ''), u.[Email]) AS ApprouveParNom
      FROM dbo.T451ControleRepriseApprobation a
      LEFT JOIN dbo.T015User u ON u.[Id] = a.[ApprouvePar]
     WHERE a.[CompanyGUID] = @CompanyGUID;
END
GO

CREATE OR ALTER PROCEDURE [dbo].[s1081SaveApprobationControle]
    @CompanyGUID UNIQUEIDENTIFIER,
    @UserId      INT,
    @NbARegarder INT,
    @Resume      NVARCHAR(400) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    UPDATE dbo.T451ControleRepriseApprobation
       SET [ApprouvePar] = @UserId, [ApprouveLe] = GETDATE(), [NbARegarder] = @NbARegarder, [Resume] = @Resume
     WHERE [CompanyGUID] = @CompanyGUID;
    IF @@ROWCOUNT = 0
        INSERT INTO dbo.T451ControleRepriseApprobation ([CompanyGUID], [ApprouvePar], [ApprouveLe], [NbARegarder], [Resume])
        VALUES (@CompanyGUID, @UserId, GETDATE(), @NbARegarder, @Resume);
    EXEC dbo.s1082GetApprobationControle @CompanyGUID;
END
GO

CREATE OR ALTER PROCEDURE [dbo].[s1083AnnulerApprobationControle]
    @CompanyGUID UNIQUEIDENTIFIER
AS
BEGIN
    SET NOCOUNT ON;
    DELETE FROM dbo.T451ControleRepriseApprobation WHERE [CompanyGUID] = @CompanyGUID;
END
GO
