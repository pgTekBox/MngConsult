-- =============================================================================
-- T530 : rapport de taxes en remboursement — le numéro de confirmation de la
--        déclaration produite dans Mon dossier, saisi ou corrigé après coup.
--   s1159SetReferenceRapportTaxe : met à jour la référence (numéro de confirmation)
--     d'une déclaration produite (FINALISE). À la production, s0994 la reçoit déjà.
--   (T534) aussi d'un rapport à payer pas encore remis (BROUILLON) : le numéro de la
--     déclaration transmise dans Mon dossier, repris ensuite comme référence de la remise.
-- =============================================================================
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

CREATE OR ALTER PROCEDURE dbo.s1159SetReferenceRapportTaxe
    @CompanyGUID UNIQUEIDENTIFIER,
    @RapportId   INT,
    @Reference   VARCHAR(100) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Statut VARCHAR(20);
    SELECT @Statut = [Statut] FROM dbo.T070RapportTaxe WHERE [Id] = @RapportId AND [CompanyGUID] = @CompanyGUID;
    IF @Statut IS NULL THROW 51159, 'Rapport de taxes introuvable.', 1;
    IF @Statut NOT IN ('BROUILLON', 'FINALISE') THROW 51160, 'Ce rapport est déjà remis : son numéro de confirmation ne se modifie plus ici.', 1;
    UPDATE dbo.T070RapportTaxe SET [Reference] = NULLIF(LTRIM(RTRIM(ISNULL(@Reference, ''))), '')
     WHERE [Id] = @RapportId AND [CompanyGUID] = @CompanyGUID;
END
GO
