-- =============================================================================
-- T448 : ce que l'import ne touche pas, pour l'aide « Conservé » de la fenêtre
--   « L'import remplace toute la comptabilité » (Importation 2). Lecture seule.
--   1er jeu : les exercices (dates, statut) ;
--   2e jeu  : les journaux (code, libellé, type) et le nombre d'écritures
--             qu'ils contiennent aujourd'hui (elles seront effacées) ;
--   3e jeu  : les paramètres de courriel et de PDF, numérotation comprise ;
--   4e jeu  : le compteur des numéros de facture (T062, non remis à zéro).
-- =============================================================================
SET QUOTED_IDENTIFIER ON;
GO
CREATE OR ALTER PROCEDURE dbo.s1077GetConserveImport
    @CompanyGUID UNIQUEIDENTIFIER
AS
BEGIN
    SET NOCOUNT ON;

    SELECT e.[annee] AS Annee, e.[date_debut] AS Debut, e.[date_fin] AS Fin, e.[statut] AS Statut
      FROM dbo.T111Exercices e
     WHERE e.[CompanyGUID] = @CompanyGUID
     ORDER BY e.[date_debut];

    SELECT j.[Code], j.[Libelle], j.[Type], j.[Actif],
           (SELECT COUNT(*) FROM dbo.T135Ecritures x
             WHERE x.[CompanyGUID] = @CompanyGUID AND x.[JournauxId] = j.[Id]) AS NbEcritures
      FROM dbo.T130Journaux j
     WHERE j.[CompanyGUID] = @CompanyGUID
     ORDER BY j.[Id];

    SELECT p.[ShortName], p.[Name], p.[Categorie], v.[sVal], v.[iVal]
      FROM dbo.T100ParamComptable p
      LEFT JOIN dbo.T101ParamValues v ON v.[T100Id] = p.[Id] AND v.[CompanyGUID] = p.[CompanyGUID]
     WHERE p.[CompanyGUID] = @CompanyGUID AND p.[Categorie] IN (N'EMAIL', N'PDF')
     ORDER BY p.[Categorie], p.[Ordre];

    SELECT c.[Annee], c.[DernierNumero]
      FROM dbo.T062DocumentNumberCounter c
     WHERE c.[CompanyGUID] = @CompanyGUID AND c.[DocumentTypeId] = 1;
END
GO
