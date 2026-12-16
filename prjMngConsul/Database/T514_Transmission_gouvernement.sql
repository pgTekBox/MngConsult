-- =============================================================================
-- T514 — Transmission des remises au gouvernement (SIMULATION)
--
-- En attendant les autorisations de Revenu Québec et de l'ARC, la « transmission »
-- d'une déclaration de taxes (rapport T070) ou d'une remise DAS (paie) part par
-- courriel (paramètres globaux TRANSMISSION_COURRIEL_TAXE / _DAS) au lieu de l'API.
-- Comme le fera l'API, chaque transmission reçoit un numéro de confirmation et un
-- code de paiement — ici générés, préfixés SIM- pour qu'on ne les confonde jamais
-- avec de vrais numéros.
--
--   T514TransmissionGouv        : le journal (une transmission active par pièce)
--   s1137TransmettreGouv        : enregistre (ou rend celle qui existe déjà)
--   s1138ListTransmissionsGouv  : les transmissions actives d'une compagnie
--   s1139LierCourrielTransmission : garde l'Id du courriel envoyé
-- =============================================================================
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

IF OBJECT_ID('dbo.T514TransmissionGouv') IS NULL
BEGIN
    CREATE TABLE [dbo].[T514TransmissionGouv] (
        [Id]                 INT IDENTITY(1,1) NOT NULL CONSTRAINT [PK_T514TransmissionGouv] PRIMARY KEY,
        [CompanyGUID]        UNIQUEIDENTIFIER NOT NULL,
        [Type]               VARCHAR(10)   NOT NULL,          -- TAXE | DAS
        [Organisme]          VARCHAR(10)   NOT NULL,          -- RQ | ARC
        [Cle]                NVARCHAR(60)  NOT NULL,          -- TAXE : RT:{RapportId} ; DAS : {F|Q}:{aaaa-mm-jj}
        [Debut]              DATE          NULL,
        [Fin]                DATE          NULL,
        [Montant]            DECIMAL(15,2) NOT NULL,
        [NumeroConfirmation] VARCHAR(40)   NOT NULL,
        [CodePaiement]       VARCHAR(40)   NOT NULL,
        [Simulation]         BIT           NOT NULL CONSTRAINT [DF_T514_Simulation] DEFAULT (1),
        [Destinataire]       NVARCHAR(200) NULL,
        [Contenu]            NVARCHAR(MAX) NULL,              -- le corps JSON « transmis »
        [MailId]             INT           NULL,
        [Statut]             VARCHAR(12)   NOT NULL CONSTRAINT [DF_T514_Statut] DEFAULT ('TRANSMISE'),
        [TransmisLe]         DATETIME2(0)  NOT NULL CONSTRAINT [DF_T514_TransmisLe] DEFAULT (SYSDATETIME()),
        [TransmisPar]        INT           NULL,
        [TransmisParNom]     NVARCHAR(200) NULL
    );
    CREATE INDEX [IX_T514_Cie_Cle] ON [dbo].[T514TransmissionGouv] ([CompanyGUID], [Type], [Cle], [Statut]);
END
GO

-- Les adresses de la simulation (paramètres globaux, modifiables dans l'admin)
IF NOT EXISTS (SELECT 1 FROM [dbo].[T0000Parameters] WHERE [ParamName] = 'TRANSMISSION_COURRIEL_TAXE')
    INSERT INTO [dbo].[T0000Parameters] ([ParamName], [Value], [Created]) VALUES ('TRANSMISSION_COURRIEL_TAXE', 'taxe@60sec.ca', GETDATE());
IF NOT EXISTS (SELECT 1 FROM [dbo].[T0000Parameters] WHERE [ParamName] = 'TRANSMISSION_COURRIEL_DAS')
    INSERT INTO [dbo].[T0000Parameters] ([ParamName], [Value], [Created]) VALUES ('TRANSMISSION_COURRIEL_DAS', 'das@60sec.ca', GETDATE());
GO

CREATE OR ALTER PROCEDURE [dbo].[s1137TransmettreGouv]
    @CompanyGUID  UNIQUEIDENTIFIER,
    @Type         VARCHAR(10),
    @Organisme    VARCHAR(10),
    @Cle          NVARCHAR(60),
    @Debut        DATE = NULL,
    @Fin          DATE = NULL,
    @Montant      DECIMAL(15,2),
    @Destinataire NVARCHAR(200) = NULL,
    @Contenu      NVARCHAR(MAX) = NULL,
    @UserId       INT = NULL,
    @Utilisateur  NVARCHAR(200) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    IF @Type NOT IN ('TAXE', 'DAS') OR @Organisme NOT IN ('RQ', 'ARC')
    BEGIN
        RAISERROR('Transmission : type ou organisme inconnu.', 16, 1);
        RETURN;
    END

    -- Déjà transmise : on rend la transmission existante (jamais deux fois la même pièce).
    DECLARE @Id INT = (SELECT TOP 1 [Id] FROM [dbo].[T514TransmissionGouv]
                        WHERE [CompanyGUID] = @CompanyGUID AND [Type] = @Type AND [Cle] = @Cle AND [Statut] = 'TRANSMISE'
                        ORDER BY [Id] DESC);
    DECLARE @Existait BIT = 1;

    IF @Id IS NULL
    BEGIN
        SET @Existait = 0;
        -- Numéros de la simulation : SIM-{organisme}-{aaaammjj}-{6 chiffres} ; code de paiement SIM-PAI-{4}-{4}-{4}
        DECLARE @a BIGINT = ABS(CAST(CRYPT_GEN_RANDOM(6) AS BIGINT));
        DECLARE @b BIGINT = ABS(CAST(CRYPT_GEN_RANDOM(6) AS BIGINT));
        DECLARE @Conf VARCHAR(40) = 'SIM-' + @Organisme + '-' + CONVERT(CHAR(8), GETDATE(), 112) + '-' + RIGHT('000000' + CAST(@a % 1000000 AS VARCHAR(6)), 6);
        DECLARE @n VARCHAR(12) = RIGHT('000000000000' + CAST(@b % 1000000000000 AS VARCHAR(12)), 12);
        DECLARE @Code VARCHAR(40) = 'SIM-PAI-' + SUBSTRING(@n, 1, 4) + '-' + SUBSTRING(@n, 5, 4) + '-' + SUBSTRING(@n, 9, 4);

        INSERT INTO [dbo].[T514TransmissionGouv]
            ([CompanyGUID], [Type], [Organisme], [Cle], [Debut], [Fin], [Montant], [NumeroConfirmation], [CodePaiement],
             [Simulation], [Destinataire], [Contenu], [TransmisPar], [TransmisParNom])
        VALUES (@CompanyGUID, @Type, @Organisme, @Cle, @Debut, @Fin, @Montant, @Conf, @Code,
                1, @Destinataire, @Contenu, @UserId, @Utilisateur);
        SET @Id = SCOPE_IDENTITY();
    END

    SELECT t.[Id], t.[Type], t.[Organisme], t.[Cle], t.[Debut], t.[Fin], t.[Montant], t.[NumeroConfirmation], t.[CodePaiement],
           t.[Simulation], t.[Destinataire], t.[TransmisLe], t.[TransmisParNom], @Existait AS Existait
      FROM [dbo].[T514TransmissionGouv] t
     WHERE t.[Id] = @Id;
END
GO

CREATE OR ALTER PROCEDURE [dbo].[s1138ListTransmissionsGouv]
    @CompanyGUID UNIQUEIDENTIFIER,
    @Type        VARCHAR(10),
    @Cle         NVARCHAR(60) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SELECT t.[Id], t.[Type], t.[Organisme], t.[Cle], t.[Debut], t.[Fin], t.[Montant], t.[NumeroConfirmation], t.[CodePaiement],
           t.[Simulation], t.[Destinataire], t.[TransmisLe], t.[TransmisParNom], t.[MailId]
      FROM [dbo].[T514TransmissionGouv] t
     WHERE t.[CompanyGUID] = @CompanyGUID
       AND t.[Type] = @Type
       AND t.[Statut] = 'TRANSMISE'
       AND (@Cle IS NULL OR t.[Cle] = @Cle)
     ORDER BY t.[TransmisLe] DESC, t.[Id] DESC;
END
GO

CREATE OR ALTER PROCEDURE [dbo].[s1139LierCourrielTransmission]
    @CompanyGUID UNIQUEIDENTIFIER,
    @Id          INT,
    @MailId      INT
AS
BEGIN
    SET NOCOUNT ON;
    UPDATE [dbo].[T514TransmissionGouv] SET [MailId] = @MailId
     WHERE [Id] = @Id AND [CompanyGUID] = @CompanyGUID;
END
GO
