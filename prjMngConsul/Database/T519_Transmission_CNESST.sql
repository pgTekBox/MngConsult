-- =============================================================================
-- T519 : Déclaration des salaires CNESST — transmission en SIMULATION (comme les
--        taxes et les DAS, T514) + bouton « Réinitialiser (test) » (wbfCNESST).
--   * s1137TransmettreGouv accepte Type 'CNESST' / Organisme 'CNESST' ;
--     clé : DSA:{année} ; numéros SIM-CNESST-aaaammjj-nnnnnn / SIM-PAI-… ;
--   * paramètre global TRANSMISSION_COURRIEL_CNESST (défaut das@60sec.ca) ;
--   * la réinitialisation passe par s1142AnnulerTransmissionGouv (T518).
-- =============================================================================
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

IF NOT EXISTS (SELECT 1 FROM [dbo].[T0000Parameters] WHERE [ParamName] = 'TRANSMISSION_COURRIEL_CNESST')
    INSERT INTO [dbo].[T0000Parameters] ([ParamName], [Value], [Created]) VALUES ('TRANSMISSION_COURRIEL_CNESST', 'das@60sec.ca', GETDATE());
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
    IF @Type NOT IN ('TAXE', 'DAS', 'CNESST') OR @Organisme NOT IN ('RQ', 'ARC', 'CNESST')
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
