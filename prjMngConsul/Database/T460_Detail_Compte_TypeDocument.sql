-- ═════════════════════════════════════════════════════════════════════
-- T460 (2026-12-05) — s1090 rend aussi le type du document d origine (T060Document.DocumentTypeId) : une dépense importée (type 6) n est pas une facture fournisseur.
-- s1090GetDetailCompte : les lignes d'écriture validées d'un compte, pour une
-- période, qui forment le solde affiché dans le rapport (même filtre que s0085 :
-- compagnie, dates de l'écriture, statut VALIDEE).
--   Jeu 1 : le compte (numéro, nom, sens) — vide si le compte n'est pas à la compagnie.
--   Jeu 2 : les lignes, par date.
-- ═════════════════════════════════════════════════════════════════════
SET QUOTED_IDENTIFIER ON;
GO
CREATE OR ALTER PROCEDURE [dbo].[s1090GetDetailCompte]
    @CompanyGUID     UNIQUEIDENTIFIER,
    @PlanComptableId INT,
    @DateDebut       DATE,
    @DateFin         DATE
AS
BEGIN
    SET NOCOUNT ON;

    SELECT c.[Id], c.[Compte] AS [Numero], c.[Nom], c.[Sens],
           sc.[Description] AS SousClasseDescription, p.[Code] AS ClasseParentCode
      FROM [dbo].[T121PlanComptable] c
      INNER JOIN [dbo].[T120PlanComptable_Classe] sc ON sc.[Id] = c.[ClasseId]
      INNER JOIN [dbo].[T120PlanComptable_Classe] p  ON p.[Id] = c.[ClasseParentId]
     WHERE c.[Id] = @PlanComptableId
       AND c.[CompanyGUID] = @CompanyGUID;

    SELECT e.[Id] AS EcritureId, e.[DateEcriture], e.[NumeroPiece], e.[SourceType], e.[SourceId], d.[DocumentTypeId],
           j.[Code] AS JournalCode,
           ISNULL(NULLIF(LTRIM(RTRIM(l.[Libelle])), ''), e.[Libelle]) AS Libelle,
           ISNULL(l.[MontantDebit], 0)  AS MontantDebit,
           ISNULL(l.[MontantCredit], 0) AS MontantCredit
      FROM [dbo].[T136LignesEcriture] l
      INNER JOIN [dbo].[T135Ecritures] e ON e.[Id] = l.[EcrituresId]
      INNER JOIN [dbo].[T121PlanComptable] c ON c.[Id] = l.[PlanComptableId]
      LEFT  JOIN [dbo].[T130Journaux] j ON j.[Id] = e.[JournauxId]
      LEFT  JOIN [dbo].[T060Document] d ON d.[Id] = e.[SourceId] AND d.[CompanyGUID] = @CompanyGUID
                                       AND e.[SourceType] IN ('FACTURE_CLIENT', 'FACTURE_FOURN')
     WHERE l.[PlanComptableId] = @PlanComptableId
       AND c.[CompanyGUID] = @CompanyGUID
       AND e.[CompanyGUID] = @CompanyGUID
       AND e.[DateEcriture] >= @DateDebut
       AND e.[DateEcriture] <= @DateFin
       AND e.[Statut] = 'VALIDEE'
     ORDER BY e.[DateEcriture], e.[Id], l.[Ordre], l.[Id];
END
GO
