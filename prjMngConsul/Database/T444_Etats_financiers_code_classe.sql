-- =============================================================================
-- T444 : code de la classe parente dans l'état des résultats et le bilan
--   Les pages wbfEtatResultats et wbfBilan choisissaient leurs sections par les
--   Id de classe du plan modèle (1 à 9). Chaque compagnie a ses propres classes
--   (Gazon : 2006 à 2014) ; depuis T443, qui borne les rapports au plan de la
--   compagnie, les sections étaient vides. Les procs rendent maintenant
--   ClasseParentCode (ACT-CT, REV, …), identique dans toutes les compagnies.
-- =============================================================================
SET QUOTED_IDENTIFIER ON;
GO
CREATE OR ALTER PROCEDURE [dbo].[s0085GetEtatResultats]
    @CompanyGUID    UNIQUEIDENTIFIER,
    @DateDebut      DATETIME,
    @DateFin        DATETIME
AS
BEGIN
    SET NOCOUNT ON;

    SELECT
        c.[Id],
        c.[Compte]          AS [Numero],
        c.[Nom],
        c.[Description],
        c.[TypeBilan],
        c.[Sens],
        c.[ClasseId],
        c.[ClasseParentId],
        c.[Ordre],
        sc.[Description]    AS SousClasseDescription,
        sc.[Code]           AS SousClasseCode,
        sc.[Ordre]          AS ClasseOrdre,
        p.[Description]     AS ClasseDescription,
        p.[Code]            AS ClasseParentCode,   -- T444 : la section, pareille dans toutes les compagnies
        -- Calcul du solde :
        -- Revenus (Sens = C) : Credit - Debit = solde positif
        -- Charges (Sens = D) : Debit - Credit = solde positif
        CASE
            WHEN c.[Sens] = 'C' THEN
                ISNULL(SUM(gl.[MontantCredit]), 0) - ISNULL(SUM(gl.[MontantDebit]), 0)
            ELSE
                ISNULL(SUM(gl.[MontantDebit]), 0) - ISNULL(SUM(gl.[MontantCredit]), 0)
        END AS Solde
    FROM [dbo].[T121PlanComptable] c
    INNER JOIN [dbo].[T120PlanComptable_Classe] sc ON c.[ClasseId] = sc.[Id]
    INNER JOIN [dbo].[T120PlanComptable_Classe] p  ON c.[ClasseParentId] = p.[Id]
    -- T443 : les lignes validées de cette compagnie et de la période, filtrées
    -- AVANT la jointure (avant, le LEFT JOIN sur T135 laissait passer les lignes
    -- de toutes les compagnies, brouillons et dates comprises).
    LEFT JOIN (
        SELECT gl0.[PlanComptableId], gl0.[MontantDebit], gl0.[MontantCredit]
          FROM [dbo].[T136LignesEcriture] gl0
          INNER JOIN [dbo].[T135Ecritures] e ON e.[Id] = gl0.[EcrituresId]
         WHERE e.[CompanyGUID] = @CompanyGUID
           AND e.[DateEcriture] >= @DateDebut
           AND e.[DateEcriture] <= @DateFin
           AND e.[Statut] = 'VALIDEE'
    ) gl ON gl.[PlanComptableId] = c.[Id]
    WHERE p.[GroupeEtatFinancier] = 'RESULTAT'
      AND c.[Actif] = 1
      AND c.[CompanyGUID] = @CompanyGUID   -- T443 : le plan de cette compagnie seulement
    GROUP BY
        c.[Id], c.[Compte], c.[Nom], c.[Description],
        c.[TypeBilan], c.[Sens], c.[ClasseId], c.[ClasseParentId], c.[Ordre],
        sc.[Description], sc.[Code], sc.[Ordre],
        p.[Description], p.[Code]
    ORDER BY c.[Ordre]
END



    -- ══════════════════════════════════════════════════════════════
    -- VERSION B : Sans table d'écritures (pour tester la mise en page)
    -- Retourne tous les comptes de résultats avec solde = 0
    -- ══════════════════════════════════════════════════════════════
	/*
    SELECT
        c.[Id],
        c.Compte [Numero],
        c.[Nom],
        c.[Description],
        c.[TypeBilan],
        c.[Sens],
        c.[ClasseId],
        c.[ClasseParentId],
        c.[Ordre],
        sc.[Description]    AS SousClasseDescription,
        sc.[Code]           AS SousClasseCode,
        sc.[Ordre]          AS ClasseOrdre,
        p.[Description]     AS ClasseDescription,
        p.[Code]            AS ClasseParentCode,   -- T444 : la section, pareille dans toutes les compagnies
        CAST(0 AS DECIMAL(18,2)) AS Solde
    FROM [dbo].[T121PlanComptable] c
    INNER JOIN [dbo].[T120PlanComptable_Classe] sc ON c.[ClasseId] = sc.[Id]
    INNER JOIN [dbo].[T120PlanComptable_Classe] p  ON c.[ClasseParentId] = p.[Id]
    WHERE p.[GroupeEtatFinancier] = 'RESULTAT'
      AND c.[Actif] = 1
    ORDER BY c.[Ordre]
	
END
*/
GO

CREATE OR ALTER PROCEDURE [dbo].[s0086GetBilan]
    @CompanyGUID    UNIQUEIDENTIFIER,
    @DateBilan      DATETIME
AS
BEGIN
    SET NOCOUNT ON;

    -- ══════════════════════════════════════════════════════════════
    -- RESULTSET 1 : Comptes du bilan avec soldes cumulatifs
    --
    -- IMPORTANT : Le filtre CompanyGUID/Statut/Date doit être
    -- appliqué AVANT la jointure avec les comptes, sinon les
    -- lignes d'autres compagnies ou en brouillon sont incluses.
    -- On utilise une sous-requête pour les lignes filtrées.
    -- ══════════════════════════════════════════════════════════════

    SELECT
        c.[Id],
        c.[Compte]          AS [Numero],
        c.[Nom],
        c.[Description],
        c.[TypeBilan],
        c.[Sens],
        c.[ClasseId],
        c.[ClasseParentId],
        c.[Ordre],
        sc.[Description]    AS SousClasseDescription,
        sc.[Code]           AS SousClasseCode,
        sc.[Ordre]          AS ClasseOrdre,
        p.[Description]     AS ClasseDescription,
        p.[Code]            AS ClasseParentCode,   -- T444 : la section, pareille dans toutes les compagnies
        CASE
            WHEN c.[Sens] = 'D' THEN
                ISNULL(SUM(mv.[MontantDebit]), 0) - ISNULL(SUM(mv.[MontantCredit]), 0)
            ELSE
                ISNULL(SUM(mv.[MontantCredit]), 0) - ISNULL(SUM(mv.[MontantDebit]), 0)
        END AS Solde
    FROM [dbo].[T121PlanComptable] c
    INNER JOIN [dbo].[T120PlanComptable_Classe] sc ON c.[ClasseId] = sc.[Id]
    INNER JOIN [dbo].[T120PlanComptable_Classe] p  ON c.[ClasseParentId] = p.[Id]
    LEFT JOIN (
        -- Sous-requête : seulement les lignes validées de cette compagnie
        SELECT
            gl.[PlanComptableId],
            gl.[MontantDebit],
            gl.[MontantCredit]
        FROM [dbo].[T136LignesEcriture] gl
        INNER JOIN [dbo].[T135Ecritures] e ON e.[Id] = gl.[EcrituresId]
        WHERE e.[CompanyGUID] = @CompanyGUID
          AND e.[DateEcriture] <= @DateBilan
          AND e.[Statut] = 'VALIDEE'
    ) mv ON mv.[PlanComptableId] = c.[Id]
    WHERE p.[GroupeEtatFinancier] = 'BILAN'
      AND c.[Actif] = 1
      AND c.[CompanyGUID] = @CompanyGUID   -- T443 : le plan de cette compagnie seulement
    GROUP BY
        c.[Id], c.[Compte], c.[Nom], c.[Description],
        c.[TypeBilan], c.[Sens], c.[ClasseId], c.[ClasseParentId], c.[Ordre],
        sc.[Description], sc.[Code], sc.[Ordre],
        p.[Description], p.[Code]
    ORDER BY c.[Ordre]


    -- ══════════════════════════════════════════════════════════════
    -- RESULTSET 2 : Bénéfice net cumulatif
    -- Même approche : sous-requête pour filtrer d'abord
    -- ══════════════════════════════════════════════════════════════

    SELECT
        ISNULL(SUM(
            CASE
                WHEN c.[Sens] = 'C' THEN
                    mv.[MontantCredit] - mv.[MontantDebit]
                ELSE
                    -(mv.[MontantDebit] - mv.[MontantCredit])
            END
        ), 0) AS BeneficeNet
    FROM [dbo].[T121PlanComptable] c
    INNER JOIN [dbo].[T120PlanComptable_Classe] p ON p.[Id] = c.[ClasseParentId]
    INNER JOIN (
        SELECT
            gl.[PlanComptableId],
            gl.[MontantDebit],
            gl.[MontantCredit]
        FROM [dbo].[T136LignesEcriture] gl
        INNER JOIN [dbo].[T135Ecritures] e ON e.[Id] = gl.[EcrituresId]
        WHERE e.[CompanyGUID] = @CompanyGUID
          AND e.[DateEcriture] <= @DateBilan
          AND e.[Statut] = 'VALIDEE'
    ) mv ON mv.[PlanComptableId] = c.[Id]
    WHERE p.[GroupeEtatFinancier] = 'RESULTAT'
      AND c.[Actif] = 1
      AND c.[CompanyGUID] = @CompanyGUID   -- T443

END
GO
