-- =============================================================================
-- T443 : états financiers bornés au plan comptable de la compagnie
--   Le plan est copié par compagnie (T121.CompanyGUID). La balance de
--   vérification (s0089) et le bilan (s0086) listaient le plan de TOUTES les
--   compagnies : chaque compte apparaissait une fois par compagnie (13 fois).
--   L'état des résultats (s0085) additionnait en plus les lignes de toutes les
--   compagnies, brouillons et hors période compris (filtre posé dans un
--   LEFT JOIN). Les trois lisent maintenant le plan de la compagnie seulement,
--   et s0085 filtre les lignes avant la jointure, comme s0086 et s0089.
-- =============================================================================
SET QUOTED_IDENTIFIER ON;
GO
CREATE OR ALTER PROCEDURE [dbo].[s0089GetBalanceVerification]
    @CompanyGUID    UNIQUEIDENTIFIER,
    @DateBV         DATETIME
AS
BEGIN
    SET NOCOUNT ON;

    ;WITH SoldesNets AS (
        SELECT
            c.[Id],
            c.[Compte]          AS [Numero],
            c.[Nom],
            c.[TypeBilan],
            c.[Sens],
            c.[ClasseId],
            c.[ClasseParentId],
            c.[Ordre],
            sc.[Description]    AS SousClasseDescription,
            p.[Description]     AS ClasseDescription,
            p.[Ordre]           AS ClasseParentOrdre,
            -- Solde net : positif = dans le sens normal du compte
            CASE WHEN c.[Sens] = 'D'
                 THEN ISNULL(SUM(mv.[MontantDebit]), 0) - ISNULL(SUM(mv.[MontantCredit]), 0)
                 ELSE ISNULL(SUM(mv.[MontantCredit]), 0) - ISNULL(SUM(mv.[MontantDebit]), 0)
            END AS SoldeNet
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
              AND e.[DateEcriture] <= @DateBV
              AND e.[Statut] = 'VALIDEE'
        ) mv ON mv.[PlanComptableId] = c.[Id]
        WHERE c.[Actif] = 1
          AND c.[CompanyGUID] = @CompanyGUID   -- T443 : le plan de cette compagnie seulement
        GROUP BY
            c.[Id], c.[Compte], c.[Nom], c.[TypeBilan], c.[Sens],
            c.[ClasseId], c.[ClasseParentId], c.[Ordre],
            sc.[Description], p.[Description], p.[Ordre]
    )
    SELECT
        [Id],
        [Numero],
        [Nom],
        [TypeBilan],
        [Sens],
        [ClasseId],
        [ClasseParentId],
        [Ordre],
        [SousClasseDescription],
        [ClasseDescription],
        [ClasseParentOrdre],
        -- Solde positif et compte débiteur → colonne Débit
        -- Solde positif et compte créditeur → colonne Crédit
        -- Solde négatif → colonne opposée (solde inversé)
        CASE
            WHEN [Sens] = 'D' AND [SoldeNet] >= 0 THEN [SoldeNet]
            WHEN [Sens] = 'C' AND [SoldeNet] <  0 THEN ABS([SoldeNet])
            ELSE 0
        END AS SoldeDebit,
        CASE
            WHEN [Sens] = 'C' AND [SoldeNet] >= 0 THEN [SoldeNet]
            WHEN [Sens] = 'D' AND [SoldeNet] <  0 THEN ABS([SoldeNet])
            ELSE 0
        END AS SoldeCredit
    FROM SoldesNets
    ORDER BY [Ordre]

END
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
        p.[Description]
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
        p.[Description]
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
