-- ═════════════════════════════════════════════════════════════════════
-- T464 (2026-12-05) — Liste « TX » des lignes de facture : chaque statut
-- de taxe paraissait une fois par compagnie (T068TaxeStatus est copiée par
-- compagnie, 13 × 3 lignes). s0092GetTaxeSatus reçoit @CompanyGUID et
-- @Courant (le statut de la ligne) : elle rend les 3 statuts de la compagnie
-- et marque Choisi celui qui a le même code que @Courant (beaucoup de lignes
-- pointent sur les statuts de la compagnie modèle, Id 1-3).
-- Sans @CompanyGUID : comportement d'avant (toutes les lignes).
-- ═════════════════════════════════════════════════════════════════════
SET QUOTED_IDENTIFIER ON;
GO
CREATE OR ALTER PROCEDURE [dbo].[s0092GetTaxeSatus]
    @CompanyGUID UNIQUEIDENTIFIER = NULL,
    @Courant     INT = NULL
AS
BEGIN
    SET NOCOUNT ON;

    IF @CompanyGUID IS NULL
    BEGIN
        SELECT [Id], [TaxStatus], [ShortName], [Name], CAST(0 AS BIT) AS Choisi
          FROM [dbo].[T068TaxeStatus];
        RETURN;
    END

    -- Une compagnie sans statuts à elle prend ceux de la compagnie modèle.
    DECLARE @cie UNIQUEIDENTIFIER = @CompanyGUID;
    IF NOT EXISTS (SELECT 1 FROM [dbo].[T068TaxeStatus] WHERE [CompanyGUID] = @cie)
        SELECT TOP (1) @cie = [CompanyGUID] FROM [dbo].[T068TaxeStatus] ORDER BY [Id];

    DECLARE @Code VARCHAR(30) = (SELECT [TaxStatus] FROM [dbo].[T068TaxeStatus] WHERE [Id] = @Courant);

    SELECT [Id], [TaxStatus], [ShortName], [Name],
           CAST(CASE WHEN [TaxStatus] = @Code THEN 1 ELSE 0 END AS BIT) AS Choisi
      FROM [dbo].[T068TaxeStatus]
     WHERE [CompanyGUID] = @cie
     ORDER BY [Id];
END
GO
