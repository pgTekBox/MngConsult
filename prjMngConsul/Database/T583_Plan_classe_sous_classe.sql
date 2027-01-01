-- T583 : s0759GetPlanCompagnie rend aussi la classe et la sous-classe de chaque compte
--        (fenetre « Lier automatiquement » de AssocierCompte, colonne « Sera lie a »).
SET QUOTED_IDENTIFIER ON;
GO
CREATE OR ALTER PROCEDURE [dbo].[s0759GetPlanCompagnie]
    @CompanyGUID UNIQUEIDENTIFIER
AS
BEGIN
    SET NOCOUNT ON;

    SELECT p.[Id], p.[Compte], p.[Nom], p.[TypeBilan], p.[Sens], p.[ClasseId], p.[ClasseParentId],
           ISNULL(NULLIF(cp.[DescriptionFr], ''), cp.[Description]) AS [ClasseNom],
           ISNULL(NULLIF(cs.[DescriptionFr], ''), cs.[Description]) AS [SousClasseNom]
      FROM dbo.T121PlanComptable p
      LEFT JOIN dbo.T120PlanComptable_Classe cs ON cs.[Id] = p.[ClasseId]
      LEFT JOIN dbo.T120PlanComptable_Classe cp ON cp.[Id] = p.[ClasseParentId]
     WHERE p.[CompanyGUID] = @CompanyGUID
       AND ISNULL(p.[Actif], 1) = 1
     ORDER BY p.[Compte];
END
GO
