-- =============================================================================
-- T518 : bouton « Réinitialiser (test) » des Remises DAS (wbfRemisesDAS).
--   s1142AnnulerTransmissionGouv : la transmission (simulation) d'une clé passe
--   à Statut 'ANNULEE' ; elle reste au journal de l'admin et la période peut
--   être transmise de nouveau (nouveaux numéros). La remise elle-même, s'il y
--   en a une, est annulée avant par s1121AnnulerRemiseDas (page).
-- =============================================================================
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

CREATE OR ALTER PROCEDURE dbo.s1142AnnulerTransmissionGouv
    @CompanyGUID UNIQUEIDENTIFIER,
    @Type        VARCHAR(10),
    @Cle         NVARCHAR(60),
    @UserId      INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    UPDATE dbo.T514TransmissionGouv SET Statut = 'ANNULEE'
     WHERE CompanyGUID = @CompanyGUID AND [Type] = @Type AND Cle = @Cle AND Statut = 'TRANSMISE';
    SELECT @@ROWCOUNT AS TransmissionsAnnulees;
END
GO
