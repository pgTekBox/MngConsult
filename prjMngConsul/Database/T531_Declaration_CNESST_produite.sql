-- =============================================================================
-- T531 : CNESST — la Déclaration des salaires produite dans Mon espace CNESST,
--        avec son numéro de confirmation.
--   T531CnesstDeclaration : une ligne par compagnie et année (PRODUITE).
--   s1160MarquerDeclarationCnesst : marque produite (ou met à jour le numéro).
--   s1161GetDeclarationCnesst : la déclaration de l'année, ou rien.
--   s1162AnnulerDeclarationCnesst : retire la marque « produite ».
-- =============================================================================
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

IF OBJECT_ID('dbo.T531CnesstDeclaration') IS NULL
BEGIN
    CREATE TABLE dbo.T531CnesstDeclaration (
        Id                 INT IDENTITY(1, 1) NOT NULL CONSTRAINT PK_T531CnesstDeclaration PRIMARY KEY,
        CompanyGUID        UNIQUEIDENTIFIER NOT NULL,
        Annee              INT NOT NULL,
        NumeroConfirmation NVARCHAR(100) NULL,
        ProduiteLe         DATE NOT NULL,
        Created            DATETIME NOT NULL CONSTRAINT DF_T531_Created DEFAULT (GETDATE()),
        CreatedBy          INT NULL,
        Modified           DATETIME NULL,
        ModifiedBy         INT NULL
    );
    CREATE UNIQUE INDEX UX_T531_CompanyAnnee ON dbo.T531CnesstDeclaration (CompanyGUID, Annee);
END
GO

CREATE OR ALTER PROCEDURE dbo.s1160MarquerDeclarationCnesst
    @CompanyGUID        UNIQUEIDENTIFIER,
    @Annee              INT,
    @NumeroConfirmation NVARCHAR(100) = NULL,
    @UserId             INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    IF @Annee < 2000 OR @Annee >= YEAR(GETDATE()) THROW 51161, 'L''année n''est pas terminée : la Déclaration des salaires se produit à partir du 1er janvier suivant.', 1;
    DECLARE @No NVARCHAR(100) = NULLIF(LTRIM(RTRIM(ISNULL(@NumeroConfirmation, N''))), N'');
    IF EXISTS (SELECT 1 FROM dbo.T531CnesstDeclaration WHERE CompanyGUID = @CompanyGUID AND Annee = @Annee)
        UPDATE dbo.T531CnesstDeclaration SET NumeroConfirmation = @No, Modified = GETDATE(), ModifiedBy = @UserId
         WHERE CompanyGUID = @CompanyGUID AND Annee = @Annee;
    ELSE
        INSERT INTO dbo.T531CnesstDeclaration (CompanyGUID, Annee, NumeroConfirmation, ProduiteLe, CreatedBy)
        VALUES (@CompanyGUID, @Annee, @No, CAST(GETDATE() AS DATE), @UserId);
END
GO

CREATE OR ALTER PROCEDURE dbo.s1161GetDeclarationCnesst
    @CompanyGUID UNIQUEIDENTIFIER,
    @Annee       INT
AS
BEGIN
    SET NOCOUNT ON;
    SELECT Id, Annee, NumeroConfirmation, ProduiteLe
      FROM dbo.T531CnesstDeclaration
     WHERE CompanyGUID = @CompanyGUID AND Annee = @Annee;
END
GO

CREATE OR ALTER PROCEDURE dbo.s1162AnnulerDeclarationCnesst
    @CompanyGUID UNIQUEIDENTIFIER,
    @Annee       INT
AS
BEGIN
    SET NOCOUNT ON;
    DELETE FROM dbo.T531CnesstDeclaration WHERE CompanyGUID = @CompanyGUID AND Annee = @Annee;
END
GO
