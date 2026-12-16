-- =============================================================================
-- T517 : remise à zéro d'un rapport de taxes, pour les tests (petit bouton
--        « Réinitialiser (test) » de la fenêtre du rapport, wbfRapportTaxe).
--   s1141ReinitialiserRapportTaxe :
--     - la transmission au gouvernement (T514, Cle RT:{RapportId}) passe à
--       Statut 'ANNULEE' : elle reste dans le journal de l'admin, et le
--       rapport peut être transmis de nouveau (nouveaux numéros) ;
--     - si le rapport est remis ou produit, s1117AnnulerRemiseTaxe extourne
--       l'écriture de remise et le remet en brouillon (mêmes refus : relevé
--       bancaire relié, période clôturée).
-- =============================================================================
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

CREATE OR ALTER PROCEDURE dbo.s1141ReinitialiserRapportTaxe
    @CompanyGUID UNIQUEIDENTIFIER,
    @RapportId   INT,
    @UserId      INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @Statut VARCHAR(20);
    SELECT @Statut = Statut FROM dbo.T070RapportTaxe WHERE Id = @RapportId AND CompanyGUID = @CompanyGUID;
    IF @Statut IS NULL THROW 51110, 'Rapport de taxes introuvable.', 1;

    DECLARE @Cle NVARCHAR(60) = N'RT:' + CAST(@RapportId AS NVARCHAR(20));
    DECLARE @Annulees INT = 0;

    BEGIN TRANSACTION;
        IF @Statut IN ('PAYE', 'FINALISE')
        BEGIN
            DECLARE @r TABLE (RapportId INT, EcritureId INT, StatutAvant VARCHAR(20));
            INSERT @r EXEC dbo.s1117AnnulerRemiseTaxe @CompanyGUID = @CompanyGUID, @RapportId = @RapportId, @UserId = @UserId;
        END

        UPDATE dbo.T514TransmissionGouv SET Statut = 'ANNULEE'
         WHERE CompanyGUID = @CompanyGUID AND [Type] = 'TAXE' AND Cle = @Cle AND Statut = 'TRANSMISE';
        SET @Annulees = @@ROWCOUNT;
    COMMIT TRANSACTION;

    SELECT @RapportId AS RapportId, @Statut AS StatutAvant, @Annulees AS TransmissionsAnnulees;
END
GO
