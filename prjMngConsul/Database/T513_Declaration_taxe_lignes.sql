-- =============================================================================
-- T513 — Rapport de taxe : la déclaration ligne par ligne (préparer la remise)
--
-- s1136GetVentesPeriodeTaxe rend le total des ventes et autres revenus d'une
-- période (ligne 101 des déclarations TPS/TVH de l'ARC et FPZ-500 de Revenu
-- Québec) : crédits moins débits des comptes de la classe « Revenus » (Code REV
-- du plan de la compagnie), sur les écritures validées de la période — même
-- filtre que sp_GenererRapportTaxe pour les taxes.
-- =============================================================================
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

CREATE OR ALTER PROCEDURE [dbo].[s1136GetVentesPeriodeTaxe]
    @CompanyGUID UNIQUEIDENTIFIER,
    @Debut       DATE,
    @Fin         DATE
AS
BEGIN
    SET NOCOUNT ON;

    SELECT CAST(ISNULL(SUM(ISNULL(l.[MontantCredit], 0) - ISNULL(l.[MontantDebit], 0)), 0) AS DECIMAL(15, 2)) AS Ventes
      FROM [dbo].[T136LignesEcriture] l
      INNER JOIN [dbo].[T135Ecritures] e ON e.[Id] = l.[EcrituresId]
      INNER JOIN [dbo].[T121PlanComptable] c ON c.[Id] = l.[PlanComptableId]
      INNER JOIN [dbo].[T120PlanComptable_Classe] p ON p.[Id] = c.[ClasseParentId]
     WHERE e.[CompanyGUID] = @CompanyGUID
       AND c.[CompanyGUID] = @CompanyGUID
       AND p.[Code] = 'REV'
       AND e.[Statut] = 'VALIDEE'
       AND e.[DateEcriture] >= @Debut
       AND e.[DateEcriture] <= @Fin;
END
GO
