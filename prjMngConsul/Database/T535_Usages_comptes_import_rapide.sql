-- =============================================================================
-- T535 : décider d'un compte à l'import — plus rapide.
--   fComptesSourceUtilises relisait grand livre, paiements et rapprochements pour CHAQUE
--   compte (3 s par appel, jusqu'à trois appels par clic). Les mentions sont maintenant
--   comptées une seule fois. Mêmes résultats, mêmes colonnes.
--   T101ParamValues n'avait que sa clé : index (CompanyGUID, T100Id), lu à chaque page.
-- =============================================================================
SET ANSI_NULLS ON;
GO
SET QUOTED_IDENTIFIER ON;
GO
CREATE OR ALTER FUNCTION [dbo].[fComptesSourceUtilises] (@CompanyGUID UNIQUEIDENTIFIER)
RETURNS TABLE
AS
RETURN
    WITH noms AS (
        -- Chaque mention d'un compte PAR SON NOM dans les données importées,
        -- regroupée par nom normalisé et par famille.
        SELECT x.k, x.src, COUNT(*) AS n
          FROM (
            SELECT UPPER(LTRIM(RTRIM(l.[CompteNom]))) AS k, 'ECRITURE' AS src
              FROM staging.EcritureImportLigne l
              JOIN staging.EcritureImport e ON e.[Id] = l.[EnteteId]
             WHERE e.[CompanyGUID] = @CompanyGUID AND NULLIF(LTRIM(RTRIM(l.[CompteNom])), '') IS NOT NULL
            UNION ALL
            SELECT UPPER(LTRIM(RTRIM(g.[CompteNom]))), 'GRANDLIVRE'
              FROM staging.GrandLivreImport g
             WHERE g.[CompanyGUID] = @CompanyGUID AND NULLIF(LTRIM(RTRIM(g.[CompteNom])), '') IS NOT NULL
            UNION ALL
            SELECT UPPER(LTRIM(RTRIM(b.[Description]))), 'BALANCE'
              FROM staging.BalanceVerification b
             WHERE b.[CompanyGUID] = @CompanyGUID
               AND (ISNULL(b.[Debit], 0) <> 0 OR ISNULL(b.[Credit], 0) <> 0)
               AND NULLIF(LTRIM(RTRIM(b.[Description])), '') IS NOT NULL
            UNION ALL
            SELECT UPPER(LTRIM(RTRIM(pa.[CompteNom]))), 'AUTRE'
              FROM staging.PaiementImport pa
             WHERE pa.[CompanyGUID] = @CompanyGUID AND NULLIF(LTRIM(RTRIM(pa.[CompteNom])), '') IS NOT NULL
            UNION ALL
            SELECT UPPER(LTRIM(RTRIM(v.[Nom]))), 'AUTRE'
              FROM staging.MouvementBancaireImport m
             CROSS APPLY (VALUES (m.[CompteVersNom]), (m.[CompteDepuisNom])) AS v([Nom])
             WHERE m.[CompanyGUID] = @CompanyGUID AND NULLIF(LTRIM(RTRIM(v.[Nom])), '') IS NOT NULL
            UNION ALL
            SELECT UPPER(LTRIM(RTRIM(ml.[CompteNom]))), 'AUTRE'
              FROM staging.MouvementBancaireLigneImport ml
             WHERE ml.[CompanyGUID] = @CompanyGUID AND NULLIF(LTRIM(RTRIM(ml.[CompteNom])), '') IS NOT NULL
            UNION ALL
            SELECT UPPER(LTRIM(RTRIM(rd.[CompteNom]))), 'AUTRE'
              FROM staging.RemiseDasImport rd
             WHERE rd.[CompanyGUID] = @CompanyGUID AND NULLIF(LTRIM(RTRIM(rd.[CompteNom])), '') IS NOT NULL
            UNION ALL
            SELECT UPPER(LTRIM(RTRIM(rp.[CompteNom]))), 'AUTRE'
              FROM staging.RapprochementImport rp
             WHERE rp.[CompanyGUID] = @CompanyGUID AND NULLIF(LTRIM(RTRIM(rp.[CompteNom])), '') IS NOT NULL
            UNION ALL
            SELECT UPPER(LTRIM(RTRIM(bl.[CompteNom]))), 'AUTRE'
              FROM staging.BudgetLigneImport bl
             WHERE bl.[CompanyGUID] = @CompanyGUID AND NULLIF(LTRIM(RTRIM(bl.[CompteNom])), '') IS NOT NULL
            UNION ALL
            SELECT UPPER(LTRIM(RTRIM(v.[Nom]))), 'AUTRE'
              FROM staging.InventaireImport inv
             CROSS APPLY (VALUES (inv.[CompteActifNom]), (inv.[CompteRevenuNom]), (inv.[CompteCoutNom])) AS v([Nom])
             WHERE inv.[CompanyGUID] = @CompanyGUID AND NULLIF(LTRIM(RTRIM(v.[Nom])), '') IS NOT NULL
          ) x
         GROUP BY x.k, x.src
    ), nums AS (
        -- Les mentions PAR NUMÉRO.
        SELECT x.k, x.src, COUNT(*) AS n
          FROM (
            SELECT LTRIM(RTRIM(l.[CompteNumero])) AS k, 'ECRITURE' AS src
              FROM staging.EcritureImportLigne l
              JOIN staging.EcritureImport e ON e.[Id] = l.[EnteteId]
             WHERE e.[CompanyGUID] = @CompanyGUID AND NULLIF(LTRIM(RTRIM(l.[CompteNumero])), '') IS NOT NULL
            UNION ALL
            SELECT LTRIM(RTRIM(b.[Compte])), 'BALANCE'
              FROM staging.BalanceVerification b
             WHERE b.[CompanyGUID] = @CompanyGUID
               AND (ISNULL(b.[Debit], 0) <> 0 OR ISNULL(b.[Credit], 0) <> 0)
               AND NULLIF(LTRIM(RTRIM(b.[Compte])), '') IS NOT NULL
            UNION ALL
            SELECT LTRIM(RTRIM(pl.[CompteGL])), 'AUTRE'
              FROM staging.PaieLigneImport pl
             WHERE pl.[CompanyGUID] = @CompanyGUID AND NULLIF(LTRIM(RTRIM(pl.[CompteGL])), '') IS NOT NULL
          ) x
         GROUP BY x.k, x.src
    ), clesNom AS (
        -- (T535) Les noms sous lesquels chaque compte peut être cité, une fois chacun (UNION dédoublonne).
        SELECT p.[Id], v.k
          FROM staging.ImportPlanComptable p
         CROSS APPLY (SELECT UPPER(LTRIM(RTRIM(p.[Nom]))) UNION SELECT UPPER(LTRIM(RTRIM(p.[NomSource]))) UNION SELECT UPPER(LTRIM(RTRIM(p.[NomComplet])))) v(k)
         WHERE p.[CompanyGUID] = @CompanyGUID AND p.[CleSource] IS NOT NULL AND v.k IS NOT NULL
    ), clesNum AS (
        SELECT p.[Id], v.k
          FROM staging.ImportPlanComptable p
         CROSS APPLY (SELECT NULLIF(LTRIM(RTRIM(p.[Compte])), '') UNION SELECT NULLIF(LTRIM(RTRIM(p.[CompteSource])), '')) v(k)
         WHERE p.[CompanyGUID] = @CompanyGUID AND p.[CleSource] IS NOT NULL AND v.k IS NOT NULL
    ), usages AS (
        -- (T535) Les mentions sont comptées UNE fois pour toute la compagnie, puis rapprochées des
        -- comptes par hachage ; avant, tout était relu pour chaque compte (3 s par appel).
        SELECT z.[Id],
               SUM(CASE WHEN z.src = 'ECRITURE'   THEN z.n ELSE 0 END) AS NbEcritures,
               SUM(CASE WHEN z.src = 'GRANDLIVRE' THEN z.n ELSE 0 END) AS NbGrandLivre,
               SUM(CASE WHEN z.src = 'BALANCE'    THEN z.n ELSE 0 END) AS NbBalance,
               SUM(CASE WHEN z.src = 'AUTRE'      THEN z.n ELSE 0 END) AS NbAutres
          FROM (SELECT c.[Id], nm.src, nm.n FROM clesNom c INNER HASH JOIN noms nm ON nm.k = c.k
                UNION ALL
                SELECT c.[Id], nu.src, nu.n FROM clesNum c INNER HASH JOIN nums nu ON nu.k = c.k) z
         GROUP BY z.[Id]
    )
    SELECT p.[CleSource],
           (SELECT COUNT(*)
              FROM staging.DocumentImportLigne l
              JOIN staging.DocumentImport d ON d.[Id] = l.[EnteteId]
             WHERE d.[CompanyGUID] = @CompanyGUID
               AND d.[DocumentId] IS NULL
               AND l.[CompteImportId] = p.[Id]) AS NbLignesFactures,
           (SELECT COUNT(*)
              FROM staging.ProductImport pi
              JOIN staging.ImportFiles f ON f.[Id] = pi.[ImportFileId]
             WHERE f.[CompanyGUID] = @CompanyGUID
               AND pi.[Status] <> 'Error'
               AND pi.[MigratedToProductId] IS NULL
               AND (   (ISNULL(p.[Nom], N'') <> N''
                        AND p.[Nom] IN (pi.[IncomeAccountName], pi.[ExpenseAccountName], pi.[AssetAccountName]))
                    OR (ISNULL(p.[Compte], '') <> ''
                        AND p.[Compte] IN (pi.[IncomeAccountCode], pi.[ExpenseAccountCode], pi.[AssetAccountCode])))) AS NbProduits,
           ISNULL(u.NbEcritures, 0)  AS NbEcritures,
           ISNULL(u.NbGrandLivre, 0) AS NbGrandLivre,
           ISNULL(u.NbBalance, 0)    AS NbBalance,
           ISNULL(u.NbAutres, 0)     AS NbAutres
      FROM staging.ImportPlanComptable p
      LEFT JOIN usages u ON u.[Id] = p.[Id]
     WHERE p.[CompanyGUID] = @CompanyGUID
       AND p.[CleSource] IS NOT NULL;
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE [name] = 'IX_T101_Company_Param' AND [object_id] = OBJECT_ID('dbo.T101ParamValues'))
    CREATE NONCLUSTERED INDEX [IX_T101_Company_Param] ON dbo.T101ParamValues ([CompanyGUID], [T100Id]) INCLUDE ([sVal], [iVal], [dVal], [fVal]);
GO
