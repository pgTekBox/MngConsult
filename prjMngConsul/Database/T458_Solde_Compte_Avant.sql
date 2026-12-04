-- ═════════════════════════════════════════════════════════════════════
-- T458 (2026-12-04) — Détail d'un montant du bilan : le solde reporté.
-- s1091GetSoldeCompteAvant : les débits et crédits validés d'un compte datés
-- AVANT @Date (même filtre que s0086 : compagnie, statut VALIDEE). La fenêtre
-- wbfDetailCompte (o=1) l'ajoute aux lignes de la période (s1090) pour
-- reconstruire le solde cumulatif affiché au bilan.
-- ═════════════════════════════════════════════════════════════════════
SET QUOTED_IDENTIFIER ON;
GO
CREATE OR ALTER PROCEDURE [dbo].[s1091GetSoldeCompteAvant]
    @CompanyGUID     UNIQUEIDENTIFIER,
    @PlanComptableId INT,
    @Date            DATE
AS
BEGIN
    SET NOCOUNT ON;
    SELECT ISNULL(SUM(l.[MontantDebit]), 0)  AS TotalDebit,
           ISNULL(SUM(l.[MontantCredit]), 0) AS TotalCredit,
           COUNT(*)                          AS NbLignes
      FROM [dbo].[T136LignesEcriture] l
      INNER JOIN [dbo].[T135Ecritures] e ON e.[Id] = l.[EcrituresId]
      INNER JOIN [dbo].[T121PlanComptable] c ON c.[Id] = l.[PlanComptableId]
     WHERE l.[PlanComptableId] = @PlanComptableId
       AND c.[CompanyGUID] = @CompanyGUID
       AND e.[CompanyGUID] = @CompanyGUID
       AND e.[DateEcriture] < @Date
       AND e.[Statut] = 'VALIDEE';
END
GO
