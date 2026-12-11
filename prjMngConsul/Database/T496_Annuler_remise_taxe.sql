-- =============================================================================
-- T496 : annuler la remise (ou la production) d'un rapport de taxes, depuis la
--        liste de wbfRapportTaxe.
--   s1117AnnulerRemiseTaxe : rapport PAYE ou FINALISE → BROUILLON.
--     - l'écriture de remise (T070.EcritureId, créée par sp_PayerDeclarationTaxe)
--       sort des livres : Statut = 'EXTOURNEE' (comme s0992AnnulerReglement) ;
--     - refusé si l'écriture est reliée au relevé bancaire (T208) ou si sa
--       période comptable est clôturée.
-- =============================================================================
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

CREATE OR ALTER PROCEDURE dbo.s1117AnnulerRemiseTaxe
    @CompanyGUID UNIQUEIDENTIFIER,
    @RapportId   INT,
    @UserId      INT = NULL
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @Statut VARCHAR(20), @EcritureId INT;
    SELECT @Statut = Statut, @EcritureId = EcritureId
    FROM dbo.T070RapportTaxe WHERE Id = @RapportId AND CompanyGUID = @CompanyGUID;

    IF @Statut IS NULL THROW 51110, 'Rapport de taxes introuvable.', 1;
    IF @Statut NOT IN ('PAYE', 'FINALISE') THROW 51111, 'Ce rapport n''est ni remis ni produit : rien à annuler.', 1;
    IF @EcritureId IS NOT NULL AND EXISTS (SELECT 1 FROM dbo.T208ReleveLien WHERE EcrituresId = @EcritureId)
        THROW 51112, 'La remise est reliée au relevé bancaire : déliez-la d''abord.', 1;
    IF @EcritureId IS NOT NULL AND EXISTS (
        SELECT 1 FROM dbo.T135Ecritures e
        JOIN dbo.T112Periodes p ON p.id = e.PeriodeId
        JOIN dbo.T111Exercices ex ON ex.id = p.exercice_id
        WHERE e.Id = @EcritureId AND (p.statut <> 'OUVERTE' OR ex.statut <> 'OUVERT'))
        THROW 51113, 'La période comptable de la remise est clôturée.', 1;

    BEGIN TRANSACTION;
    BEGIN TRY
        IF @EcritureId IS NOT NULL
        BEGIN
            UPDATE dbo.T136LignesEcriture SET LettreCode = NULL, LettreDate = NULL
            WHERE EcrituresId = @EcritureId AND LettreCode IS NOT NULL;
            UPDATE dbo.T135Ecritures SET Statut = 'EXTOURNEE'
            WHERE Id = @EcritureId AND CompanyGUID = @CompanyGUID;
        END

        UPDATE dbo.T070RapportTaxe
           SET Statut = 'BROUILLON', PayerLe = NULL, EcritureId = NULL, Reference = NULL
         WHERE Id = @RapportId AND CompanyGUID = @CompanyGUID;

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH

    SELECT @RapportId AS RapportId, @EcritureId AS EcritureId, @Statut AS StatutAvant;
END
GO
