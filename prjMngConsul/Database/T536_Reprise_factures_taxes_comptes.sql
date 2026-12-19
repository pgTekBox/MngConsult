-- =============================================================================
-- T536 : la reprise des factures restait bloquée (étape 4 de l'importation).
--   s0794 : dépenses « taxes incluses » ramenées au montant hors taxes ; codes sans taux
--           (repas et représentation) et taxes saisies à la main : le total de la source fait foi.
--   s0855 : un compte nommé avec son numéro (« 5789 Frais de représentation ») est reconnu ;
--           une pièce créée mais non comptabilisée suit aussi la décision du plan.
--   s1072 : une pièce d'avant le début de l'exercice est déjà dans les soldes d'ouverture :
--           ni comptabilisée, ni comptée comme refus (NbAvantDebut) ; le refus nomme le compte.
--   s1074 / s1075 : même règle pour les paiements et les opérations ; le paiement d'une
--           facture d'avant l'exercice va au compte du tiers, que l'ouverture porte déjà.
--   s1075 : comptes nommés avec leur numéro.
-- =============================================================================
SET ANSI_NULLS ON;
GO
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [dbo].[s0794RepartirTaxesImport]
    @CompanyGUID UNIQUEIDENTIFIER
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    IF @CompanyGUID IS NULL
        THROW 50373, 'Aucune compagnie : impossible de répartir les taxes.', 1;

    BEGIN TRANSACTION;

    -- ── a) Ligne par ligne, quand la source donne le montant ────────────────
    UPDATE l
       SET l.[TPS] = ROUND(l.[TaxeMontant] * t.[TauxTPS] / (t.[TauxTPS] + t.[TauxTVQ]), 2),
           l.[TVQ] = l.[TaxeMontant]
                     - ROUND(l.[TaxeMontant] * t.[TauxTPS] / (t.[TauxTPS] + t.[TauxTVQ]), 2)
      FROM staging.DocumentImportLigne l
      JOIN staging.DocumentImport d ON d.[Id] = l.[EnteteId]
      JOIN staging.TaxeImport t
        ON t.[CompanyGUID] = d.[CompanyGUID]
       AND (t.[Code] = l.[TaxeCode] OR t.[ExterneId] = l.[TaxeCode])
     WHERE d.[CompanyGUID] = @CompanyGUID
       AND d.[DocumentId] IS NULL
       AND l.[TaxeMontant] IS NOT NULL
       AND t.[TauxTPS] + t.[TauxTVQ] > 0;

    DECLARE @NbLignes INT = @@ROWCOUNT;

    -- ── a2) Ligne par ligne, d'après le code de la ligne (T288) ─────────────
    -- QuickBooks ne donne pas le montant de taxe de chaque ligne, mais son
    -- code. Quand ce code est connu des taux rapatriés, la ligne se calcule
    -- toute seule : montant × taux. C'est ce qui distingue, dans une même
    -- facture, une ligne à TPS seule d'une ligne à TPS + TVQ, ou d'une ligne
    -- exonérée (taux 0 → 0 et 0). L'entête recevra la somme à l'étape c.
    UPDATE l
       SET l.[TPS] = ROUND(ISNULL(l.[Montant], 0) * t.[TauxTPS] / 100.0, 2),
           l.[TVQ] = ROUND(ISNULL(l.[Montant], 0) * t.[TauxTVQ] / 100.0, 2)
      FROM staging.DocumentImportLigne l
      JOIN staging.DocumentImport d ON d.[Id] = l.[EnteteId]
      JOIN staging.TaxeImport t
        ON t.[CompanyGUID] = d.[CompanyGUID]
       AND (t.[Code] = l.[TaxeCode] OR t.[ExterneId] = l.[TaxeCode])
     WHERE d.[CompanyGUID] = @CompanyGUID
       AND d.[DocumentId] IS NULL
       AND l.[TaxeMontant] IS NULL
       AND l.[TPS] IS NULL AND l.[TVQ] IS NULL
       AND NULLIF(l.[TaxeCode], '') IS NOT NULL
       AND t.[TauxTPS] IS NOT NULL AND t.[TauxTVQ] IS NOT NULL
       -- T536 : un code sans taux ne vaut pas 0 % quand la pièce porte des taxes
       AND NOT (t.[Statut] = 'A_VERIFIER' AND t.[TauxTPS] + t.[TauxTVQ] = 0 AND ISNULL(d.[TotalTaxes], 0) <> 0);

    DECLARE @NbLignesParCode INT = @@ROWCOUNT;

    -- ── a3) Lignes taxes incluses, codes sans taux, taxes saisies à la main (T536) ──
    -- QuickBooks donne les dépenses « taxes incluses » : la somme des lignes est le
    -- TOTAL, pas le sous-total. Et certains codes (repas et représentation) n'ont
    -- aucun taux. Quand l'entête de la source est cohérente (sous-total + taxes =
    -- total), son total de taxes fait foi : on le répartit sur les lignes, et une
    -- ligne taxes incluses est ramenée à son montant hors taxes.
    DECLARE @D TABLE ([Id] INT PRIMARY KEY, [Taxes] DECIMAL(18,2), [TTC] BIT, [K] DECIMAL(18,6), [U] DECIMAL(18,2), [PartU] DECIMAL(18,9), [Ok] BIT);
    DECLARE @L TABLE ([Id] INT PRIMARY KEY, [EnteteId] INT, [M] DECIMAL(18,2), [Connu] BIT, [T1] DECIMAL(18,6), [T2] DECIMAL(18,6),
                      [Brut] DECIMAL(18,6), [Part] DECIMAL(18,9), [Taxe] DECIMAL(18,2));

    INSERT INTO @D ([Id], [Taxes], [TTC], [Ok])
    SELECT d.[Id], d.[TotalTaxes],
           CASE WHEN ABS(s.[M] - d.[Total]) <= 0.01 AND ABS(s.[M] - d.[SousTotal]) > 0.01 THEN 1 ELSE 0 END, 0
      FROM staging.DocumentImport d
     CROSS APPLY (SELECT SUM(ISNULL(l.[Montant], 0)) AS [M], COUNT(l.[TaxeMontant]) AS [NbTaxe],
                         COUNT(NULLIF(l.[TaxeCode], '')) AS [NbCode],
                         SUM(ISNULL(l.[TPS], 0) + ISNULL(l.[TVQ], 0)) AS [Tx], COUNT(*) AS [Nb]
                    FROM staging.DocumentImportLigne l WHERE l.[EnteteId] = d.[Id]) s
     WHERE d.[CompanyGUID] = @CompanyGUID AND d.[DocumentId] IS NULL
       AND ISNULL(d.[TotalTaxes], 0) <> 0
       AND ABS(d.[SousTotal] + d.[TotalTaxes] - d.[Total]) <= 0.01
       AND s.[NbTaxe] = 0 AND s.[NbCode] > 0
       AND (   (ABS(s.[M] - d.[Total]) <= 0.01 AND ABS(s.[M] - d.[SousTotal]) > 0.01)
            OR (ABS(s.[M] - d.[SousTotal]) <= 0.01 AND ABS(s.[Tx] - d.[TotalTaxes]) > 0.05 + 0.01 * s.[Nb]));

    INSERT INTO @L ([Id], [EnteteId], [M], [Connu], [T1], [T2])
    SELECT l.[Id], l.[EnteteId], ISNULL(l.[Montant], 0),
           CASE WHEN NULLIF(l.[TaxeCode], '') IS NULL THEN 1
                WHEN t.[Id] IS NULL THEN 0
                WHEN t.[Statut] = 'A_VERIFIER' AND ISNULL(t.[TauxTPS], 0) + ISNULL(t.[TauxTVQ], 0) + ISNULL(t.[TauxAutre], 0) = 0 THEN 0
                WHEN ISNULL(t.[TauxAutre], 0) <> 0 THEN NULL          -- taxe d'une autre province : on n'y touche pas
                ELSE 1 END,
           ISNULL(t.[TauxTPS], 0) / 100.0, ISNULL(t.[TauxTVQ], 0) / 100.0
      FROM staging.DocumentImportLigne l
      JOIN @D d ON d.[Id] = l.[EnteteId]
     OUTER APPLY (SELECT TOP 1 x.* FROM staging.TaxeImport x
                   WHERE x.[CompanyGUID] = @CompanyGUID AND NULLIF(l.[TaxeCode], '') IS NOT NULL
                     AND (x.[Code] = l.[TaxeCode] OR x.[ExterneId] = l.[TaxeCode])
                   ORDER BY x.[Id] DESC) t;

    UPDATE l SET [Brut] = CASE WHEN l.[Connu] = 1 AND d.[TTC] = 1 THEN l.[M] * (l.[T1] + l.[T2]) / (1 + l.[T1] + l.[T2])
                               WHEN l.[Connu] = 1 THEN l.[M] * (l.[T1] + l.[T2]) ELSE 0 END,
                 [Part] = CASE WHEN l.[T1] + l.[T2] > 0 THEN l.[T1] / (l.[T1] + l.[T2]) ELSE 0 END
      FROM @L l JOIN @D d ON d.[Id] = l.[EnteteId];
    UPDATE d SET [K] = s.[K], [U] = s.[U]
      FROM @D d CROSS APPLY (SELECT SUM(l.[Brut]) AS [K], SUM(CASE WHEN l.[Connu] = 0 THEN l.[M] ELSE 0 END) AS [U]
                               FROM @L l WHERE l.[EnteteId] = d.[Id]) s;

    -- Codes sans taux : le reste des taxes dit lequel (5 %, 9,975 %, 13 % ou 14,975 %).
    UPDATE d SET [PartU] = r.[Part], [Ok] = 1
      FROM @D d
     CROSS APPLY (SELECT d.[Taxes] - d.[K] AS [R]) x
     CROSS APPLY (SELECT TOP 1 v.[Part], ABS(x.[R] - v.[Taux] * CASE WHEN d.[TTC] = 1 THEN d.[U] - x.[R] ELSE d.[U] END) AS [Ecart]
                    FROM (VALUES (0.05, 1.0), (0.09975, 0.0), (0.13, 1.0), (0.14975, 5.0 / 14.975)) v([Taux], [Part])
                   ORDER BY 2) r
     WHERE d.[U] <> 0 AND ABS(x.[R]) > 0.02 AND r.[Ecart] <= 0.03 + 0.02 * ABS(x.[R]);
    UPDATE l SET [Brut] = (d.[Taxes] - d.[K]) * l.[M] / d.[U], [Part] = d.[PartU]
      FROM @L l JOIN @D d ON d.[Id] = l.[EnteteId]
     WHERE l.[Connu] = 0 AND d.[Ok] = 1;
    -- Que des codes connus : leurs taxes sont ramenées au total de la source.
    UPDATE d SET [Ok] = 1 FROM @D d WHERE d.[Ok] = 0 AND d.[K] <> 0 AND (d.[U] = 0 OR ABS(d.[Taxes] - d.[K]) <= 0.02);
    UPDATE l SET [Brut] = l.[Brut] * d.[Taxes] / d.[K]
      FROM @L l JOIN @D d ON d.[Id] = l.[EnteteId]
     WHERE d.[Ok] = 1 AND d.[PartU] IS NULL;
    UPDATE d SET [Ok] = 0 FROM @D d WHERE EXISTS (SELECT 1 FROM @L l WHERE l.[EnteteId] = d.[Id] AND l.[Connu] IS NULL);

    -- Au cent, le résidu d'arrondi sur la plus grosse ligne taxée.
    UPDATE @L SET [Taxe] = ROUND([Brut], 2);
    UPDATE l SET [Taxe] = l.[Taxe] + r.[Reste]
      FROM @L l
      JOIN @D d ON d.[Id] = l.[EnteteId] AND d.[Ok] = 1
     CROSS APPLY (SELECT d.[Taxes] - SUM(x.[Taxe]) AS [Reste] FROM @L x WHERE x.[EnteteId] = d.[Id]) r
     WHERE r.[Reste] <> 0
       AND l.[Id] = (SELECT TOP 1 x.[Id] FROM @L x WHERE x.[EnteteId] = d.[Id] AND x.[Brut] <> 0 ORDER BY ABS(x.[Brut]) DESC, x.[Id]);
    UPDATE s
       SET s.[TPS] = ROUND(l.[Taxe] * l.[Part], 2),
           s.[TVQ] = l.[Taxe] - ROUND(l.[Taxe] * l.[Part], 2),
           s.[Montant] = CASE WHEN d.[TTC] = 1 THEN l.[M] - l.[Taxe] ELSE s.[Montant] END
      FROM staging.DocumentImportLigne s
      JOIN @L l ON l.[Id] = s.[Id]
      JOIN @D d ON d.[Id] = l.[EnteteId]
     WHERE d.[Ok] = 1;

    -- ── b) Le document entier, quand un seul code le couvre ─────────────────
    -- On ne tente ce raccourci que si aucune ligne n'a été coupée : mélanger
    -- les deux méthodes sur un même document ferait un total faux.
    ;WITH UnSeulCode AS (
        SELECT d.[Id],
               MIN(NULLIF(l.[TaxeCode], '')) AS [Code],
               COUNT(DISTINCT NULLIF(l.[TaxeCode], '')) AS [NbCodes],
               SUM(CASE WHEN l.[TPS] IS NOT NULL OR l.[TVQ] IS NOT NULL THEN 1 ELSE 0 END) AS [DejaCoupe]
          FROM staging.DocumentImport d
          JOIN staging.DocumentImportLigne l ON l.[EnteteId] = d.[Id]
         WHERE d.[CompanyGUID] = @CompanyGUID
           AND d.[DocumentId] IS NULL
         GROUP BY d.[Id]
    )
    UPDATE d
       SET d.[TPS] = ROUND(d.[TotalTaxes] * t.[TauxTPS] / (t.[TauxTPS] + t.[TauxTVQ]), 2),
           d.[TVQ] = d.[TotalTaxes]
                     - ROUND(d.[TotalTaxes] * t.[TauxTPS] / (t.[TauxTPS] + t.[TauxTVQ]), 2)
      FROM staging.DocumentImport d
      JOIN UnSeulCode u ON u.[Id] = d.[Id]
      JOIN staging.TaxeImport t
        ON t.[CompanyGUID] = @CompanyGUID
       AND (t.[Code] = u.[Code] OR t.[ExterneId] = u.[Code])
     WHERE u.[NbCodes] = 1
       AND u.[DejaCoupe] = 0
       AND d.[TotalTaxes] IS NOT NULL
       AND d.[TotalTaxes] <> 0
       AND t.[TauxTPS] + t.[TauxTVQ] > 0;

    DECLARE @NbParTotal INT = @@ROWCOUNT;

    -- ── c) L'entête reçoit la somme de ses lignes ───────────────────────────
    UPDATE d
       SET d.[TPS] = s.[TPS],
           d.[TVQ] = s.[TVQ]
      FROM staging.DocumentImport d
     CROSS APPLY (
        SELECT SUM(l.[TPS]) AS [TPS], SUM(l.[TVQ]) AS [TVQ], COUNT(l.[TPS]) AS [Nb]
          FROM staging.DocumentImportLigne l WHERE l.[EnteteId] = d.[Id]
     ) AS s
     WHERE d.[CompanyGUID] = @CompanyGUID
       AND d.[DocumentId] IS NULL
       AND s.[Nb] > 0;

    -- ── d) Le cent qui manque ───────────────────────────────────────────────
    -- Couper ligne par ligne laisse une poussière d'arrondi : au plus un demi-
    -- cent par ligne et par taxe. Quand la source donne le total des taxes et
    -- que l'écart tient dans cette poussière, on le pose sur la TVQ plutôt que
    -- de laisser le document refusé pour si peu.
    UPDATE d
       SET d.[TVQ] = d.[TVQ] + (d.[TotalTaxes] - (d.[TPS] + d.[TVQ]))
      FROM staging.DocumentImport d
     WHERE d.[CompanyGUID] = @CompanyGUID
       AND d.[DocumentId] IS NULL
       AND d.[TotalTaxes] IS NOT NULL
       AND d.[TPS] IS NOT NULL AND d.[TVQ] IS NOT NULL
       AND ABS(d.[TotalTaxes] - (d.[TPS] + d.[TVQ])) > 0
       AND ABS(d.[TotalTaxes] - (d.[TPS] + d.[TVQ]))
           <= 0.05 + 0.01 * (SELECT COUNT(*) FROM staging.DocumentImportLigne l WHERE l.[EnteteId] = d.[Id]);
    -- ── d2) La source fait foi quand elle est cohérente (T409) ─────────────
    UPDATE d
       SET d.[TPS] = ROUND(d.[TotalTaxes] * d.[TPS] / (d.[TPS] + d.[TVQ]), 2),
           d.[TVQ] = d.[TotalTaxes] - ROUND(d.[TotalTaxes] * d.[TPS] / (d.[TPS] + d.[TVQ]), 2)
      FROM staging.DocumentImport d
     WHERE d.[CompanyGUID] = @CompanyGUID
       AND d.[DocumentId] IS NULL
       AND d.[TotalTaxes] IS NOT NULL AND d.[TotalTaxes] > 0
       AND d.[SousTotal] IS NOT NULL AND d.[Total] IS NOT NULL
       AND d.[TPS] IS NOT NULL AND d.[TVQ] IS NOT NULL AND d.[TPS] + d.[TVQ] > 0
       AND ABS(d.[SousTotal] + d.[TotalTaxes] - d.[Total]) <= 0.01
       AND ABS(d.[SousTotal] + d.[TPS] + d.[TVQ] - d.[Total]) > 0.01
       AND ABS(d.[TotalTaxes] - (d.[TPS] + d.[TVQ])) <= 0.02 * d.[TotalTaxes];

    -- ── e) Les taux du Québec, quand la source n'a rien dit (T287) ──────────
    -- Un document toujours sans TPS ni TVQ, dont taxes / base colle à un taux
    -- du Québec (à 0,15 point près), est coupé d'office. La base est le
    -- sous-total, ou à défaut total − taxes. La tolérance est serrée exprès :
    -- un document d'une autre province, ou partiellement taxable, n'y entre pas
    -- et reste à répartir à la main.
    UPDATE d
       SET d.[TPS] = CASE WHEN r.[Ratio] BETWEEN 0.14825 AND 0.15125 THEN ROUND(d.[TotalTaxes] * 5.0 / 14.975, 2)
                          WHEN r.[Ratio] BETWEEN 0.04850 AND 0.05150 THEN d.[TotalTaxes]
                          ELSE 0 END,
           d.[TVQ] = CASE WHEN r.[Ratio] BETWEEN 0.14825 AND 0.15125 THEN d.[TotalTaxes] - ROUND(d.[TotalTaxes] * 5.0 / 14.975, 2)
                          WHEN r.[Ratio] BETWEEN 0.04850 AND 0.05150 THEN 0
                          ELSE d.[TotalTaxes] END
      FROM staging.DocumentImport d
     CROSS APPLY (SELECT d.[TotalTaxes] / NULLIF(COALESCE(d.[SousTotal], d.[Total] - d.[TotalTaxes]), 0) AS [Ratio]) r
     WHERE d.[CompanyGUID] = @CompanyGUID
       AND d.[DocumentId] IS NULL
       AND d.[TPS] IS NULL AND d.[TVQ] IS NULL
       AND d.[TotalTaxes] IS NOT NULL AND d.[TotalTaxes] > 0
       AND (r.[Ratio] BETWEEN 0.14825 AND 0.15125
            OR r.[Ratio] BETWEEN 0.04850 AND 0.05150
            OR r.[Ratio] BETWEEN 0.09825 AND 0.10125);

    DECLARE @NbParDefaut INT = @@ROWCOUNT;

    -- ── e2) Les lignes suivent l'entête coupée d'office (T289) ──────────────
    -- Quand l'entête vient d'être coupée aux taux du Québec (ou l'était déjà
    -- par le total de la source) et qu'aucune ligne ne porte encore ses taxes,
    -- chaque ligne reçoit montant × le taux que l'entête révèle : TPS si
    -- TPS / sous-total ≈ 5 %, TVQ si TVQ / sous-total ≈ 9,975 %, 0 sinon.
    -- Seulement si toutes les lignes portent le même code (ou aucun) : avec
    -- des codes différents on ne saurait pas laquelle est exonérée.
    UPDATE l
       SET l.[TPS] = CASE WHEN e.[TauxTPS] BETWEEN 0.0485 AND 0.0515 THEN ROUND(ISNULL(l.[Montant], 0) * 0.05, 2) ELSE 0 END,
           l.[TVQ] = CASE WHEN e.[TauxTVQ] BETWEEN 0.0983 AND 0.1013 THEN ROUND(ISNULL(l.[Montant], 0) * 0.09975, 2) ELSE 0 END
      FROM staging.DocumentImportLigne l
      JOIN staging.DocumentImport d ON d.[Id] = l.[EnteteId]
     CROSS APPLY (SELECT d.[TPS] / NULLIF(d.[SousTotal], 0) AS [TauxTPS],
                         d.[TVQ] / NULLIF(d.[SousTotal], 0) AS [TauxTVQ]) e
     WHERE d.[CompanyGUID] = @CompanyGUID
       AND d.[DocumentId] IS NULL
       AND d.[TPS] IS NOT NULL AND d.[TVQ] IS NOT NULL
       AND d.[TPS] + d.[TVQ] > 0
       AND d.[SousTotal] > 0
       AND (e.[TauxTPS] BETWEEN 0.0485 AND 0.0515 OR e.[TauxTPS] = 0)
       AND (e.[TauxTVQ] BETWEEN 0.0983 AND 0.1013 OR e.[TauxTVQ] = 0)
       AND NOT EXISTS (SELECT 1 FROM staging.DocumentImportLigne x
                        WHERE x.[EnteteId] = d.[Id] AND (x.[TPS] IS NOT NULL OR x.[TVQ] IS NOT NULL))
       AND (SELECT COUNT(DISTINCT ISNULL(x.[TaxeCode], '')) FROM staging.DocumentImportLigne x
             WHERE x.[EnteteId] = d.[Id] AND ISNULL(x.[Montant], 0) <> 0) <= 1
       AND ISNULL(l.[Montant], 0) <> 0;

    DECLARE @NbLignesParDefaut INT = @@ROWCOUNT;

    -- ── f) Le sous-total, déduit du total et des taxes ──────────────────────
    -- Voir l'entête du script : la source ne le donne pas, et sans lui aucune
    -- pièce ne boucle. Deux cas sûrs, et rien d'autre.
    UPDATE d
       SET d.[SousTotal] = d.[Total] - (ISNULL(d.[TPS], 0) + ISNULL(d.[TVQ], 0))
      FROM staging.DocumentImport d
     WHERE d.[CompanyGUID] = @CompanyGUID
       AND d.[DocumentId] IS NULL
       AND d.[SousTotal] IS NULL
       AND d.[Total] IS NOT NULL
       AND (
            -- 1) Aucune taxe, et les lignes le prouvent en totalisant la pièce.
            (   ISNULL(d.[TotalTaxes], 0) = 0
            AND d.[TPS] IS NULL AND d.[TVQ] IS NULL
            AND EXISTS (SELECT 1
                          FROM staging.DocumentImportLigne l
                         WHERE l.[EnteteId] = d.[Id]
                        HAVING ABS(SUM(ISNULL(l.[Montant], 0)) - d.[Total]) <= 0.01))
            -- 2) La répartition est faite et concorde avec la source.
         OR (   d.[TPS] IS NOT NULL AND d.[TVQ] IS NOT NULL
            AND ABS(ISNULL(d.[TotalTaxes], d.[TPS] + d.[TVQ]) - (d.[TPS] + d.[TVQ])) <= 0.01)
       );

    DECLARE @NbSousTotaux INT = @@ROWCOUNT;

    COMMIT TRANSACTION;

    SELECT @NbLignes AS [NbLignesCoupees],
           @NbLignesParCode AS [NbLignesParCode],
           @NbParTotal AS [NbDocumentsParTotal],
           @NbSousTotaux AS [NbSousTotaux],
           @NbParDefaut AS [NbParDefaut],
           @NbLignesParDefaut AS [NbLignesParDefaut],
           (SELECT COUNT(*) FROM staging.DocumentImport d
             WHERE d.[CompanyGUID] = @CompanyGUID AND d.[DocumentId] IS NULL
               AND d.[TotalTaxes] IS NOT NULL AND d.[TotalTaxes] <> 0
               AND (d.[TPS] IS NULL OR d.[TVQ] IS NULL)) AS [NbSansRepartition],
           (SELECT COUNT(*) FROM staging.DocumentImport d
             WHERE d.[CompanyGUID] = @CompanyGUID AND d.[DocumentId] IS NULL
               AND d.[Total] IS NOT NULL
               AND ABS(ISNULL(d.[SousTotal], 0) + ISNULL(d.[TPS], 0)
                       + ISNULL(d.[TVQ], 0) - d.[Total]) > 0.01) AS [NbDesequilibres];
END
GO
-- -----------------------------------------------------------------------------
-- s0855 : le corps de T404, à une condition près. Le « lien mort » ne remet
-- plus à vide le tiers d'une pièce qui n'en a aucun dans la source : ce tiers
-- est le fournisseur divers posé par s1032, pas un lien de préparation.
-- -----------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE [dbo].[s0855ResoudreDocumentsImport]
    @CompanyGUID UNIQUEIDENTIFIER
AS
BEGIN
    SET NOCOUNT ON;

    -- ── 1) Les liens morts ──────────────────────────────────────────────────
    UPDATE d
       SET d.[PartyImportId] = NULL
      FROM staging.DocumentImport d
     WHERE d.[CompanyGUID] = @CompanyGUID AND d.[DocumentId] IS NULL
       AND d.[PartyImportId] IS NOT NULL
       AND NOT EXISTS (SELECT 1 FROM staging.PartyImport p WHERE p.[Id] = d.[PartyImportId]);

    UPDATE d
       SET d.[PartyGUID] = NULL
      FROM staging.DocumentImport d
     WHERE d.[CompanyGUID] = @CompanyGUID AND d.[DocumentId] IS NULL
       AND d.[PartyImportId] IS NULL AND d.[PartyGUID] IS NOT NULL
       AND (NULLIF(LTRIM(RTRIM(ISNULL(d.[TiersExterneId], ''))), '') IS NOT NULL
            OR NULLIF(LTRIM(RTRIM(ISNULL(d.[TiersNom], ''))), '') IS NOT NULL);

    UPDATE l
       SET l.[ProductImportId] = NULL, l.[ProductId] = NULL
      FROM staging.DocumentImportLigne l
      JOIN staging.DocumentImport d ON d.[Id] = l.[EnteteId]
     WHERE d.[CompanyGUID] = @CompanyGUID AND d.[DocumentId] IS NULL
       AND l.[ProductImportId] IS NOT NULL
       AND NOT EXISTS (SELECT 1 FROM staging.ProductImport p WHERE p.[Id] = l.[ProductImportId]);

    UPDATE l
       SET l.[CompteImportId] = NULL, l.[CompteCible] = NULL
      FROM staging.DocumentImportLigne l
      JOIN staging.DocumentImport d ON d.[Id] = l.[EnteteId]
     WHERE d.[CompanyGUID] = @CompanyGUID AND d.[DocumentId] IS NULL
       AND l.[CompteImportId] IS NOT NULL
       AND NOT EXISTS (SELECT 1 FROM staging.ImportPlanComptable p WHERE p.[Id] = l.[CompteImportId]);

    -- ── 2) Le tiers, dans la préparation d'aujourd'hui ──────────────────────
    UPDATE d
       SET d.[PartyImportId] = x.[Id]
      FROM staging.DocumentImport d
     CROSS APPLY (SELECT TOP 1 p.[Id]
                    FROM staging.PartyImport p
                    JOIN staging.ImportFiles f ON f.[Id] = p.[ImportFileId]
                   WHERE f.[CompanyGUID] = @CompanyGUID
                     AND p.[TypeImport] = CASE WHEN d.[DocumentTypeId] IN (2, 4, 6) THEN 'Fournisseur' ELSE 'Client' END
                     AND p.[Status] <> 'Error'
                     AND p.[SourceId] = d.[TiersExterneId]
                   ORDER BY p.[Id] DESC) x
     WHERE d.[CompanyGUID] = @CompanyGUID AND d.[DocumentId] IS NULL
       AND d.[PartyImportId] IS NULL AND NULLIF(d.[TiersExterneId], '') IS NOT NULL;

    UPDATE d
       SET d.[PartyImportId] = x.[Id]
      FROM staging.DocumentImport d
     CROSS APPLY (SELECT TOP 1 p.[Id]
                    FROM staging.PartyImport p
                    JOIN staging.ImportFiles f ON f.[Id] = p.[ImportFileId]
                   WHERE f.[CompanyGUID] = @CompanyGUID
                     AND p.[TypeImport] = CASE WHEN d.[DocumentTypeId] IN (2, 4, 6) THEN 'Fournisseur' ELSE 'Client' END
                     AND p.[Status] <> 'Error'
                     AND (UPPER(LTRIM(RTRIM(p.[Name]))) = UPPER(LTRIM(RTRIM(d.[TiersNom])))
                          OR UPPER(LTRIM(RTRIM(ISNULL(p.[DisplayName], '')))) = UPPER(LTRIM(RTRIM(d.[TiersNom]))))
                   ORDER BY p.[Id] DESC) x
     WHERE d.[CompanyGUID] = @CompanyGUID AND d.[DocumentId] IS NULL
       AND d.[PartyImportId] IS NULL AND NULLIF(LTRIM(RTRIM(d.[TiersNom])), '') IS NOT NULL;

    -- T415 : le bénéficiaire d'une dépense (ou d'une facture fournisseur) peut
    -- être un CLIENT dans QuickBooks. Faute de fournisseur, on prend le client
    -- qui a le même identifiant source ET le même nom — jamais l'un sans l'autre.
    UPDATE d
       SET d.[PartyImportId] = x.[Id]
      FROM staging.DocumentImport d
     CROSS APPLY (SELECT TOP 1 p.[Id]
                    FROM staging.PartyImport p
                    JOIN staging.ImportFiles f ON f.[Id] = p.[ImportFileId]
                   WHERE f.[CompanyGUID] = @CompanyGUID
                     AND p.[TypeImport] = 'Client'
                     AND p.[Status] <> 'Error'
                     AND p.[SourceId] = d.[TiersExterneId]
                     AND (UPPER(LTRIM(RTRIM(p.[Name]))) = UPPER(LTRIM(RTRIM(d.[TiersNom])))
                          OR UPPER(LTRIM(RTRIM(ISNULL(p.[DisplayName], '')))) = UPPER(LTRIM(RTRIM(d.[TiersNom]))))
                   ORDER BY p.[Id] DESC) x
     WHERE d.[CompanyGUID] = @CompanyGUID AND d.[DocumentId] IS NULL
       AND d.[DocumentTypeId] IN (2, 4, 6)
       AND d.[PartyImportId] IS NULL
       AND NULLIF(d.[TiersExterneId], '') IS NOT NULL
       AND NULLIF(LTRIM(RTRIM(d.[TiersNom])), '') IS NOT NULL;

    UPDATE d
       SET d.[PartyGUID] = t.[PartyGUID]
      FROM staging.DocumentImport d
      JOIN staging.PartyImport p ON p.[Id] = d.[PartyImportId]
      JOIN dbo.T050Party t ON t.[Id] = p.[MigratedToPartyId] AND ISNULL(t.[isDeleted], 0) = 0
     WHERE d.[CompanyGUID] = @CompanyGUID AND d.[PartyGUID] IS NULL AND d.[DocumentId] IS NULL;

    -- ── 3) Les produits ─────────────────────────────────────────────────────
    UPDATE l
       SET l.[ProductImportId] = x.[Id]
      FROM staging.DocumentImportLigne l
      JOIN staging.DocumentImport d ON d.[Id] = l.[EnteteId]
     CROSS APPLY (SELECT TOP 1 p.[Id]
                    FROM staging.ProductImport p
                    JOIN staging.ImportFiles f ON f.[Id] = p.[ImportFileId]
                   WHERE f.[CompanyGUID] = @CompanyGUID AND p.[Status] <> 'Error'
                     AND p.[SourceId] = l.[ProduitExterneId]
                   ORDER BY p.[Id] DESC) x
     WHERE d.[CompanyGUID] = @CompanyGUID AND d.[DocumentId] IS NULL
       AND l.[ProductImportId] IS NULL AND NULLIF(l.[ProduitExterneId], '') IS NOT NULL;

    UPDATE l
       SET l.[ProductImportId] = x.[Id]
      FROM staging.DocumentImportLigne l
      JOIN staging.DocumentImport d ON d.[Id] = l.[EnteteId]
     CROSS APPLY (SELECT TOP 1 p.[Id]
                    FROM staging.ProductImport p
                    JOIN staging.ImportFiles f ON f.[Id] = p.[ImportFileId]
                   WHERE f.[CompanyGUID] = @CompanyGUID AND p.[Status] <> 'Error'
                     AND UPPER(LTRIM(RTRIM(p.[Name]))) = UPPER(LTRIM(RTRIM(l.[ProduitNom])))
                   ORDER BY p.[Id] DESC) x
     WHERE d.[CompanyGUID] = @CompanyGUID AND d.[DocumentId] IS NULL
       AND l.[ProductImportId] IS NULL AND NULLIF(LTRIM(RTRIM(l.[ProduitNom])), '') IS NOT NULL;

    UPDATE l
       SET l.[ProductId] = p.[MigratedToProductId]
      FROM staging.DocumentImportLigne l
      JOIN staging.DocumentImport d ON d.[Id] = l.[EnteteId]
      JOIN staging.ProductImport p ON p.[Id] = l.[ProductImportId]
     WHERE d.[CompanyGUID] = @CompanyGUID AND d.[DocumentId] IS NULL
       AND l.[ProductId] IS NULL AND p.[MigratedToProductId] IS NOT NULL;

    -- ── 4) Les comptes, dans le plan comptable importé ──────────────────────
    -- Par le numéro source quand il y en a un, sinon par la clé de nom — la
    -- même qui sert à l'écran du plan comptable (CleSource, TypeCle = NOM).
    UPDATE l
       SET l.[CompteImportId] = x.[Id]
      FROM staging.DocumentImportLigne l
      JOIN staging.DocumentImport d ON d.[Id] = l.[EnteteId]
     CROSS APPLY (SELECT TOP 1 p.[Id]
                    FROM staging.ImportPlanComptable p
                   WHERE p.[CompanyGUID] = @CompanyGUID
                     AND ((NULLIF(l.[CompteSource], '') IS NOT NULL AND p.[CompteSource] = l.[CompteSource])
                          OR (NULLIF(l.[CompteNom], '') IS NOT NULL
                              AND (p.[CleSource] = UPPER(LTRIM(RTRIM(l.[CompteNom])))
                                   OR UPPER(LTRIM(RTRIM(ISNULL(p.[NomSource], '')))) = UPPER(LTRIM(RTRIM(l.[CompteNom])))
                                   -- T536 : « 5789 Frais de représentation » = numéro + nom
                                   OR (NULLIF(p.[CompteSource], '') IS NOT NULL
                                       AND UPPER(LTRIM(RTRIM(l.[CompteNom]))) IN (UPPER(p.[CompteSource] + N' ' + LTRIM(RTRIM(ISNULL(p.[NomSource], '')))),
                                                                                  UPPER(p.[CompteSource] + N' ' + LTRIM(RTRIM(ISNULL(p.[NomComplet], ''))))))))
                         )
                   ORDER BY p.[Id] DESC) x
     WHERE d.[CompanyGUID] = @CompanyGUID
       AND (d.[DocumentId] IS NULL OR EXISTS (SELECT 1 FROM dbo.T060Document t WHERE t.[Id] = d.[DocumentId] AND ISNULL(t.[ComptabilisationStatus], '') <> 'COMPTABILISE'))   -- T536
       AND l.[CompteImportId] IS NULL;

    -- Le compte d'ici (T404) : celui que l'écran du plan comptable a DÉCIDÉ
    -- (f1028 : Lier, Créer, Ignorer ; sinon la proposition). Recalculé à chaque
    -- passage tant que la facture n'est pas créée, pour suivre une décision changée.
    UPDATE l
       SET l.[CompteCible] = m.[Compte]
      FROM staging.DocumentImportLigne l
      JOIN staging.DocumentImport d ON d.[Id] = l.[EnteteId]
      JOIN dbo.f1028CompteDecide(@CompanyGUID) m ON m.[ImportId] = l.[CompteImportId]
     WHERE d.[CompanyGUID] = @CompanyGUID
       AND (d.[DocumentId] IS NULL OR EXISTS (SELECT 1 FROM dbo.T060Document t WHERE t.[Id] = d.[DocumentId] AND ISNULL(t.[ComptabilisationStatus], '') <> 'COMPTABILISE'));   -- T536

    -- Une ligne sans compte à elle mais avec un produit : le compte du produit
    -- dans QuickBooks, tel que décidé au plan — revenus pour un document
    -- client, dépenses pour un document fournisseur.
    UPDATE l
       SET l.[CompteCible] = m.[Compte]
      FROM staging.DocumentImportLigne l
      JOIN staging.DocumentImport d ON d.[Id] = l.[EnteteId]
      JOIN staging.ProductImport pr ON pr.[Id] = l.[ProductImportId]
     CROSS APPLY (SELECT TOP 1 x.[Compte] FROM dbo.f1028CompteDecide(@CompanyGUID) x
                   WHERE x.[Compte] IS NOT NULL
                     AND UPPER(LTRIM(RTRIM(CASE WHEN d.[DocumentTypeId] IN (2, 4, 6) THEN pr.[ExpenseAccountName] ELSE pr.[IncomeAccountName] END)))
                         IN (x.[CleSource], x.[NomCle], x.[NomCompletCle])
                   ORDER BY x.[ImportId] DESC) m
     WHERE d.[CompanyGUID] = @CompanyGUID AND d.[DocumentId] IS NULL
       AND l.[CompteImportId] IS NULL;
END
GO

-- -----------------------------------------------------------------------------
-- s1072 : comptabilise les documents créés par la reprise
--   Jeux rendus : un par document comptabilisé (sp_ComptabiliserDocument),
--   puis les refus (DocumentId, Numero, Motif), puis le bilan
--   (NbComptabilises, NbEchecs, NbRestants, NbApresFin, FinExercice).
--   @Compter = 1 : le bilan seul, sans rien comptabiliser.
--   T446 : un document daté après la fin de l'exercice de la reprise reste en
--   brouillon — il n'appartient pas à cet exercice. Il n'est ni comptabilisé,
--   ni compté comme refus ou reste (NbApresFin à part) : il ne bloque pas
--   l'étape des factures. Fin = veille du premier anniversaire du début
--   d'exercice mémorisé (T407) ; à défaut, la fin de l'exercice ouvert (T111)
--   qui contient aujourd'hui ; à défaut, aucune limite.
-- -----------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE dbo.s1072ComptabiliserDocumentsImport
    @CompanyGUID UNIQUEIDENTIFIER,
    @UserId      INT = NULL,
    @Compter     BIT = 0
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @Fin DATE =
        (SELECT DATEADD(DAY, -1, DATEADD(YEAR, 1, CAST(x.[DebutExercice] AS DATE)))
           FROM dbo.T407DebutExerciceImport x WHERE x.[CompanyGUID] = @CompanyGUID);
    IF @Fin IS NULL
        SELECT TOP 1 @Fin = CAST(e.[date_fin] AS DATE)
          FROM dbo.T111Exercices e
         WHERE e.[CompanyGUID] = @CompanyGUID AND e.[statut] = 'OUVERT'
           AND CAST(GETDATE() AS DATE) BETWEEN e.[date_debut] AND e.[date_fin];

    -- T536 : début de la reprise. Ce qui le précède est déjà dans les soldes d'ouverture.
    DECLARE @Debut DATE = (SELECT CAST(x.[DebutExercice] AS DATE) FROM dbo.T407DebutExerciceImport x WHERE x.[CompanyGUID] = @CompanyGUID);

    DECLARE @docs TABLE (Id INT PRIMARY KEY, DateDoc DATE, Numero NVARCHAR(200));
    INSERT INTO @docs (Id, DateDoc, Numero)
    SELECT t.[Id], MAX(CAST(t.[DocumentDate] AS DATE)), MAX(t.[DocumentNumber])
      FROM staging.DocumentImport di
      JOIN dbo.T060Document t ON t.[Id] = di.[DocumentId] AND t.[CompanyGUID] = @CompanyGUID
     WHERE di.[CompanyGUID] = @CompanyGUID
       AND ISNULL(t.[ComptabilisationStatus], '') <> 'COMPTABILISE'
       AND t.[DocumentTypeId] IN (1, 2, 3, 4, 5, 6)
     GROUP BY t.[Id];

    -- Après la fin de l'exercice : laissés en brouillon (T446).
    DECLARE @apres INT = 0;
    IF @Fin IS NOT NULL
    BEGIN
        DELETE FROM @docs WHERE DateDoc > @Fin;
        SET @apres = @@ROWCOUNT;
    END

    DECLARE @avant INT = 0;
    IF @Debut IS NOT NULL
    BEGIN
        -- L'ancienne raison de refus ne vaut plus pour ces pièces.
        IF @Compter = 0
            UPDATE di SET di.[Anomalie] = NULL
              FROM staging.DocumentImport di JOIN @docs d ON d.Id = di.[DocumentId]
             WHERE di.[CompanyGUID] = @CompanyGUID AND d.DateDoc < @Debut AND di.[Anomalie] LIKE N'Comptabilisation : %';
        DELETE FROM @docs WHERE DateDoc < @Debut;
        SET @avant = @@ROWCOUNT;
    END

    IF @Compter = 1
    BEGIN
        SELECT 0 AS NbComptabilises, 0 AS NbEchecs, (SELECT COUNT(*) FROM @docs) AS NbRestants,
               @apres AS NbApresFin, @Fin AS FinExercice,
               @avant AS NbAvantDebut, @Debut AS DebutExercice;
        RETURN;
    END

    EXEC dbo.s0855ResoudreDocumentsImport @CompanyGUID = @CompanyGUID;   -- T536 : les décisions du jour

    -- Le compte décidé en préparation, quand la ligne créée n'en a pas reçu.
    UPDATE l
       SET l.[CompteComptable] = sl.[CompteCible]
      FROM dbo.T061DocumentLine l
      JOIN @docs d ON d.Id = l.[DocumentId]
      JOIN staging.DocumentImport di ON di.[DocumentId] = d.Id AND di.[CompanyGUID] = @CompanyGUID
      JOIN staging.DocumentImportLigne sl ON sl.[EnteteId] = di.[Id] AND sl.[LigneNo] = l.[Ordre]
     WHERE ISNULL(l.[CompteComptable], '') = ''
       AND ISNULL(sl.[CompteCible], '') <> '';

    -- Une ligne de texte seul (0 $) ne fait aucune écriture, mais
    -- sp_ComptabiliserDocument exige un compte sur chaque ligne : elle prend
    -- celui d'une autre ligne du même document.
    UPDATE l
       SET l.[CompteComptable] = a.[CompteComptable]
      FROM dbo.T061DocumentLine l
      JOIN @docs d ON d.Id = l.[DocumentId]
     CROSS APPLY (SELECT TOP 1 x.[CompteComptable] FROM dbo.T061DocumentLine x
                   WHERE x.[DocumentId] = l.[DocumentId] AND ISNULL(x.[CompteComptable], '') <> ''
                   ORDER BY x.[Ordre]) a
     WHERE ISNULL(l.[CompteComptable], '') = '' AND ISNULL(l.[Amount], 0) = 0 AND l.[ProductId] IS NULL;

    DECLARE @Refus TABLE (DocumentId INT, Numero NVARCHAR(200), Motif NVARCHAR(1000));

    -- Une ligne qui porte un montant sans compte ni produit irait sur un compte
    -- par défaut sans rapport : le document attend son compte.
    INSERT INTO @Refus (DocumentId, Numero, Motif)
    SELECT d.Id, d.Numero,
           CASE WHEN c.[Nom] IS NULL THEN N'Une ligne n''a pas de compte : décidez le compte de la source au plan comptable, puis recommencez.'
                WHEN c.[Ignore] = 1 THEN N'Le compte « ' + c.[Nom] + N' » est ignoré au plan comptable : liez-le ou créez-le, puis recommencez.'
                ELSE N'Le compte « ' + c.[Nom] + N' » n''a pas de compte décidé au plan comptable : décidez-le, puis recommencez.' END
      FROM @docs d
     OUTER APPLY (SELECT TOP 1 NULLIF(LTRIM(RTRIM(sl.[CompteNom])), '') AS [Nom],
                         CASE WHEN EXISTS (SELECT 1 FROM staging.ImportPlanComptable p
                                             JOIN staging.CorrespondanceCompte cc ON cc.[CompanyGUID] = p.[CompanyGUID] AND cc.[SystemeSource] = p.[SystemeSource]
                                                                                 AND cc.[CleSource] = p.[CleSource]
                                            WHERE p.[Id] = sl.[CompteImportId] AND cc.[Action] = 'IGNORER') THEN 1 ELSE 0 END AS [Ignore]
                    FROM staging.DocumentImport di
                    JOIN staging.DocumentImportLigne sl ON sl.[EnteteId] = di.[Id]
                   WHERE di.[DocumentId] = d.Id AND di.[CompanyGUID] = @CompanyGUID
                     AND ISNULL(sl.[CompteCible], '') = '' AND ISNULL(sl.[Montant], 0) <> 0
                   ORDER BY sl.[LigneNo]) c
     WHERE EXISTS (SELECT 1 FROM dbo.T061DocumentLine l
                    WHERE l.[DocumentId] = d.Id AND ISNULL(l.[Amount], 0) <> 0
                      AND ISNULL(l.[CompteComptable], '') = '' AND l.[ProductId] IS NULL);

    DECLARE @ok INT = 0, @id INT, @num NVARCHAR(200);
    DECLARE cur CURSOR LOCAL FAST_FORWARD FOR
        SELECT d.Id, d.Numero FROM @docs d
         WHERE NOT EXISTS (SELECT 1 FROM @Refus r WHERE r.DocumentId = d.Id)
         ORDER BY d.DateDoc, d.Id;
    OPEN cur;
    FETCH NEXT FROM cur INTO @id, @num;
    WHILE @@FETCH_STATUS = 0
    BEGIN
        BEGIN TRY
            EXEC dbo.sp_ComptabiliserDocument @DocumentId = @id, @UserId = @UserId;
            -- Déjà COMPTABILISE : trg_T060_Comptabiliser n'y retouche pas.
            UPDATE dbo.T060Document SET [StatusId] = 2 WHERE [Id] = @id AND [StatusId] = 1;
            SET @ok += 1;
        END TRY
        BEGIN CATCH
            IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
            INSERT INTO @Refus (DocumentId, Numero, Motif) VALUES (@id, @num, ERROR_MESSAGE());
        END CATCH
        FETCH NEXT FROM cur INTO @id, @num;
    END
    CLOSE cur;
    DEALLOCATE cur;

    -- La raison reste sur la pièce en préparation ; une pièce passée l'efface.
    UPDATE di
       SET di.[Anomalie] = CASE WHEN r.DocumentId IS NULL THEN NULL
                                ELSE LEFT(N'Comptabilisation : ' + r.Motif, 1000) END
      FROM staging.DocumentImport di
      JOIN @docs d ON d.Id = di.[DocumentId]
      LEFT JOIN @Refus r ON r.DocumentId = d.Id
     WHERE di.[CompanyGUID] = @CompanyGUID;

    SELECT TOP 50 DocumentId, Numero, Motif FROM @Refus ORDER BY DocumentId;
    SELECT @ok AS NbComptabilises,
           (SELECT COUNT(*) FROM @Refus) AS NbEchecs,
           (SELECT COUNT(*) FROM @Refus) AS NbRestants,
           @apres AS NbApresFin, @Fin AS FinExercice,
               @avant AS NbAvantDebut, @Debut AS DebutExercice;
END
GO

CREATE OR ALTER PROCEDURE dbo.s1074ReprendreReglementsImport
    @CompanyGUID UNIQUEIDENTIFIER,
    @UserId      INT = NULL,
    @Compter     BIT = 0
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @c UNIQUEIDENTIFIER = @CompanyGUID;
    DECLARE @Systeme VARCHAR(20) = 'QBO';

    -- Le compte de chaque identifiant de compte de la source : le plan lu
    -- (ledger-accounts, dernière extraction) puis le compte décidé au plan.
    DECLARE @run INT = (SELECT MAX(RunId) FROM staging.ConnecteurDonnee WHERE CompanyGUID = @c AND Ressource = 'ledger-accounts');
    DECLARE @comptes TABLE (ExterneId NVARCHAR(100) PRIMARY KEY, Nom NVARCHAR(400), Compte VARCHAR(20));
    INSERT INTO @comptes (ExterneId, Nom)
    SELECT x.id, MAX(x.nom)
      FROM (SELECT JSON_VALUE(cd.[Json], '$.id') AS id, JSON_VALUE(cd.[Json], '$.name') AS nom
              FROM staging.ConnecteurDonnee cd
             WHERE cd.CompanyGUID = @c AND cd.Ressource = 'ledger-accounts' AND cd.RunId = @run) x
     WHERE x.id IS NOT NULL
     GROUP BY x.id;
    UPDATE k SET k.Compte = f.Compte
      FROM @comptes k
     CROSS APPLY (SELECT TOP 1 x.[Compte] FROM dbo.f1028CompteDecide(@c) x
                   WHERE x.[Compte] IS NOT NULL
                     AND UPPER(LTRIM(RTRIM(k.Nom))) IN (x.[CleSource], x.[NomCle], x.[NomCompletCle])
                   ORDER BY x.[ImportId] DESC) f;

    -- T536 : un paiement d'avant l'exercice est déjà dans les soldes d'ouverture.
    DECLARE @Debut DATE = (SELECT CAST(x.[DebutExercice] AS DATE) FROM dbo.T407DebutExerciceImport x WHERE x.[CompanyGUID] = @c);

    -- Les paiements à reprendre
    DECLARE @p TABLE (Id INT PRIMARY KEY, Sens VARCHAR(20), ExterneId NVARCHAR(100), Montant DECIMAL(18,2),
                      Deja BIT, Ignore BIT);
    INSERT INTO @p (Id, Sens, ExterneId, Montant, Deja, Ignore)
    SELECT p.Id, CASE p.Sens WHEN 'Encaissement' THEN 'ENCAISSEMENT' ELSE 'DECAISSEMENT' END,
           NULLIF(p.ExterneId, ''), ISNULL(p.Montant, 0),
           CASE WHEN EXISTS (SELECT 1 FROM dbo.T140Reglement r
                              WHERE r.CompanyGUID = @c AND r.SourceSysteme = @Systeme AND r.SourceExterneId = p.ExterneId
                                AND r.Sens = CASE p.Sens WHEN 'Encaissement' THEN 'ENCAISSEMENT' ELSE 'DECAISSEMENT' END
                                AND r.Statut <> 'ANNULE') THEN 1 ELSE 0 END,
           CASE WHEN ISNULL(p.Montant, 0) <= 0 OR p.DatePaiement < @Debut THEN 1 ELSE 0 END
      FROM staging.PaiementImport p
     WHERE p.CompanyGUID = @c AND p.Sens IN ('Encaissement', 'Decaissement') AND p.Statut = 'OK';

    IF @Compter = 1
    BEGIN
        SELECT 0 AS NbCrees, (SELECT COUNT(*) FROM @p WHERE Deja = 1) AS NbDejaRepris,
               (SELECT COUNT(*) FROM @p WHERE Ignore = 1 AND Deja = 0) AS NbIgnores, 0 AS NbEchecs,
               (SELECT COUNT(*) FROM @p WHERE Deja = 0 AND Ignore = 0) AS NbRestants;
        RETURN;
    END

    UPDATE p SET p.Anomalie = NULL
      FROM staging.PaiementImport p JOIN @p x ON x.Id = p.Id
     WHERE x.Ignore = 1 AND p.Anomalie LIKE N'Règlement : %';

    DECLARE @Refus TABLE (PaiementId INT, Reference NVARCHAR(200), Motif NVARCHAR(1000));
    DECLARE @ok INT = 0;
    DECLARE @Clients INT = (SELECT TOP 1 Id FROM dbo.T121PlanComptable WHERE CompanyGUID = @c AND Compte = '1100' AND Actif = 1 ORDER BY Id);
    DECLARE @Fourn   INT = (SELECT TOP 1 Id FROM dbo.T121PlanComptable WHERE CompanyGUID = @c AND Compte = '2000' AND Actif = 1 ORDER BY Id);
    DECLARE @Journal INT = (SELECT TOP 1 Id FROM dbo.T130Journaux WHERE [Type] = 'BANQUE' AND Actif = 1
                              AND (CompanyGUID = @c OR CompanyGUID IS NULL)
                            ORDER BY CASE WHEN CompanyGUID = @c THEN 0 ELSE 1 END);

    DECLARE @id INT, @sens VARCHAR(20), @ext NVARCHAR(100), @montant DECIMAL(18,2);
    DECLARE cur CURSOR LOCAL FAST_FORWARD FOR
        SELECT x.Id, x.Sens, x.ExterneId, x.Montant
          FROM @p x JOIN staging.PaiementImport p ON p.Id = x.Id
         WHERE x.Deja = 0 AND x.Ignore = 0
         ORDER BY p.DatePaiement, x.Id;
    OPEN cur;
    FETCH NEXT FROM cur INTO @id, @sens, @ext, @montant;
    WHILE @@FETCH_STATUS = 0
    BEGIN
        DECLARE @ref NVARCHAR(200) = NULL, @date DATE = NULL, @partyGuid UNIQUEIDENTIFIER = NULL, @mode NVARCHAR(100) = NULL,
                @compteExt NVARCHAR(100) = NULL;
        SELECT @ref = p.Reference, @date = p.DatePaiement, @partyGuid = p.PartyGUID, @mode = p.ModePaiementNom,
               @compteExt = NULLIF(p.CompteExterneId, '')
          FROM staging.PaiementImport p WHERE p.Id = @id;
        BEGIN TRY
            IF @ext IS NULL THROW 51100, N'Paiement sans identifiant de la source : impossible de garantir qu''il ne sera pas repris deux fois.', 1;
            IF @date IS NULL THROW 51101, N'Paiement sans date.', 1;
            IF @Journal IS NULL THROW 51102, N'Aucun journal BANQUE actif.', 1;
            DECLARE @tiersCompte INT = CASE @sens WHEN 'ENCAISSEMENT' THEN @Clients ELSE @Fourn END;
            IF @tiersCompte IS NULL THROW 51103, N'Compte 1100 (clients) ou 2000 (fournisseurs) absent du plan.', 1;

            DECLARE @banque VARCHAR(20) = (SELECT Compte FROM @comptes WHERE ExterneId = @compteExt);
            DECLARE @banqueId INT = (SELECT TOP 1 Id FROM dbo.T121PlanComptable WHERE CompanyGUID = @c AND Compte = @banque AND Actif = 1 ORDER BY Id);
            IF @banqueId IS NULL
            BEGIN
                DECLARE @m1 NVARCHAR(400) = CASE WHEN @compteExt IS NULL THEN N'La source ne dit pas dans quel compte l''argent est entré ou sorti.'
                    ELSE N'Le compte « ' + ISNULL((SELECT Nom FROM @comptes WHERE ExterneId = @compteExt), @compteExt) + N' » n''a pas de compte décidé au plan comptable.' END;
                THROW 51104, @m1, 1;
            END

            DECLARE @periode INT = (SELECT TOP 1 pe.id FROM dbo.T112Periodes pe JOIN dbo.T111Exercices ex ON ex.id = pe.exercice_id
                                     WHERE pe.CompanyGUID = @c AND pe.mois = MONTH(@date) AND CAST(@date AS DATE) BETWEEN CAST(ex.date_debut AS DATE) AND CAST(ex.date_fin AS DATE)   -- T534
                                       AND pe.statut = 'OUVERTE' AND ex.statut = 'OUVERT');
            IF @periode IS NULL
            BEGIN
                DECLARE @m2 NVARCHAR(200) = N'Aucune période ouverte au ' + CONVERT(NVARCHAR(10), @date, 23) + N'.';
                THROW 51105, @m2, 1;
            END

            -- Les factures visées, dans l'ordre de la source, et leur reste dû
            DECLARE @a TABLE (Ordre INT, DocumentId INT, Numero NVARCHAR(200), PartyId INT, Alloc DECIMAL(18,2), Reste DECIMAL(18,2), Imp DECIMAL(18,2));
            DELETE FROM @a;
            INSERT INTO @a (Ordre, DocumentId, Numero, PartyId, Alloc, Reste, Imp)
            SELECT ROW_NUMBER() OVER (ORDER BY a.Rang, a.Id), t.Id, t.DocumentNumber, pt.Id, a.Montant,
                   CAST(t.Total AS DECIMAL(18,2)) - ISNULL((SELECT SUM(rd.MontantImpute) FROM dbo.T141ReglementDocument rd
                                                              JOIN dbo.T140Reglement r ON r.Id = rd.ReglementId
                                                             WHERE rd.DocumentId = t.Id AND r.Statut <> 'ANNULE'), 0),
                   0
              FROM staging.PaiementImportAffectation a
             CROSS APPLY (SELECT TOP 1 di.DocumentId FROM staging.DocumentImport di
                           WHERE di.CompanyGUID = @c AND di.ExterneId = a.DocumentExterneId AND di.DocumentId IS NOT NULL
                             AND di.DocumentTypeId = CASE @sens WHEN 'ENCAISSEMENT' THEN 1 ELSE 2 END
                           ORDER BY di.Id DESC) d
              JOIN dbo.T060Document t ON t.Id = d.DocumentId AND t.CompanyGUID = @c AND t.ComptabilisationStatus = 'COMPTABILISE'
              LEFT JOIN dbo.T050Party pt ON pt.PartyGUID = t.PartyGUID
             WHERE a.PaiementId = @id
               AND a.DocumentType = CASE @sens WHEN 'ENCAISSEMENT' THEN 'invoice' ELSE 'bill' END
               AND ISNULL(a.Montant, 0) > 0;

            -- Une facture visée mais pas encore comptabilisée : on attend (la reprendre plus tard la soldera).
            IF EXISTS (SELECT 1 FROM staging.PaiementImportAffectation a
                        WHERE a.PaiementId = @id AND ISNULL(a.Montant, 0) > 0
                          AND a.DocumentType = CASE @sens WHEN 'ENCAISSEMENT' THEN 'invoice' ELSE 'bill' END
                          AND NOT EXISTS (SELECT 1 FROM staging.DocumentImport di
                                            JOIN dbo.T060Document t ON t.Id = di.DocumentId AND t.ComptabilisationStatus = 'COMPTABILISE'
                                           WHERE di.CompanyGUID = @c AND di.ExterneId = a.DocumentExterneId
                                             AND di.DocumentTypeId = CASE @sens WHEN 'ENCAISSEMENT' THEN 1 ELSE 2 END)
                          -- T536 : une facture d'avant l'exercice ne se comptabilise pas ; son solde est à
                          -- l'ouverture, au compte du tiers, où va alors la part non imputée du paiement.
                          AND NOT EXISTS (SELECT 1 FROM staging.DocumentImport di
                                           WHERE di.CompanyGUID = @c AND di.ExterneId = a.DocumentExterneId AND di.DateDocument < @Debut
                                             AND di.DocumentTypeId = CASE @sens WHEN 'ENCAISSEMENT' THEN 1 ELSE 2 END))
                THROW 51106, N'Une facture visée par ce paiement n''est pas encore comptabilisée.', 1;

            -- L'argent se répartit dans l'ordre, sans dépasser l'imputation ni le reste dû.
            DECLARE @resteArgent DECIMAL(18,2) = @montant, @o INT = 1, @n INT = (SELECT COUNT(*) FROM @a);
            WHILE @o <= @n
            BEGIN
                UPDATE @a SET Imp = CASE WHEN @resteArgent <= 0 THEN 0
                                         ELSE (SELECT MIN(v) FROM (VALUES (Alloc), (CASE WHEN Reste > 0 THEN Reste ELSE 0 END), (@resteArgent)) z(v)) END
                 WHERE Ordre = @o;
                SET @resteArgent -= ISNULL((SELECT Imp FROM @a WHERE Ordre = @o), 0);
                SET @o += 1;
            END

            DECLARE @partyId INT = (SELECT Id FROM dbo.T050Party WHERE PartyGUID = @partyGuid);
            IF @partyId IS NULL SET @partyId = (SELECT TOP 1 PartyId FROM @a WHERE PartyId IS NOT NULL ORDER BY Ordre);
            DECLARE @type VARCHAR(20) = CASE
                WHEN @mode LIKE N'%check%' OR @mode LIKE N'%chèque%' OR @mode LIKE N'%cheque%' THEN 'CHEQUE'
                WHEN @mode LIKE N'%card%' OR @mode LIKE N'%carte%' OR @mode LIKE N'%visa%' OR @mode LIKE N'%master%' THEN 'CARTE'
                WHEN @mode LIKE N'%cash%' OR @mode LIKE N'%espèce%' OR @mode LIKE N'%espece%' THEN 'ESPECES'
                ELSE 'VIREMENT' END;
            DECLARE @piece VARCHAR(50) = LEFT(ISNULL(NULLIF(@ref, ''), CASE @sens WHEN 'ENCAISSEMENT' THEN 'ENC-' ELSE 'PAI-' END + @ext), 50);
            DECLARE @numeros NVARCHAR(200) = LEFT(ISNULL((SELECT STRING_AGG(Numero, ', ') FROM @a WHERE Imp > 0), N''), 150);
            DECLARE @lib VARCHAR(250) = LEFT(CASE @sens WHEN 'ENCAISSEMENT' THEN 'Encaissement' ELSE 'Paiement' END
                                          + CASE WHEN @numeros <> '' THEN ' - ' + @numeros ELSE '' END + ' (reprise)', 250);

            BEGIN TRANSACTION;
            DECLARE @regl INT, @ecr INT;
            INSERT INTO dbo.T140Reglement (ReglementGUID, CompanyGUID, PartyId, DateReglement, Montant, Reference, TypeReglement, Sens,
                                           CompteBanque, Statut, Created, CreatedBy, SourceExterneId, SourceSysteme)
            VALUES (NEWID(), @c, @partyId, @date, @montant, LEFT(@ref, 200), @type, @sens, @banque, 'EN_ATTENTE', GETDATE(), @UserId, @ext, @Systeme);
            SET @regl = SCOPE_IDENTITY();

            INSERT INTO dbo.T141ReglementDocument (ReglementId, DocumentId, MontantImpute, Created)
            SELECT @regl, DocumentId, Imp, GETDATE() FROM @a WHERE Imp > 0;

            INSERT INTO dbo.T135Ecritures (EcrituresGUID, CompanyGUID, JournauxId, PeriodeId, PartyId, DateEcriture, NumeroPiece, Libelle,
                                           Statut, SourceType, SourceId, Created, CreatedBy)
            VALUES (NEWID(), @c, @Journal, @periode, @partyId, @date, @piece, @lib, 'BROUILLON', 'REGLEMENT',
                    (SELECT TOP 1 DocumentId FROM @a WHERE Imp > 0 ORDER BY Ordre), GETDATE(), @UserId);
            SET @ecr = SCOPE_IDENTITY();

            -- La banque, pour le total
            INSERT INTO dbo.T136LignesEcriture (LignesEcritureGUID, EcrituresId, PlanComptableId, PartyId, Libelle, MontantDebit, MontantCredit, Ordre, Created, CreatedBy)
            VALUES (NEWID(), @ecr, @banqueId, NULL, @lib,
                    CASE @sens WHEN 'ENCAISSEMENT' THEN @montant ELSE 0 END,
                    CASE @sens WHEN 'ENCAISSEMENT' THEN 0 ELSE @montant END, 1, GETDATE(), @UserId);
            -- Le tiers, facture par facture
            INSERT INTO dbo.T136LignesEcriture (LignesEcritureGUID, EcrituresId, PlanComptableId, PartyId, Libelle, MontantDebit, MontantCredit, Ordre, Created, CreatedBy)
            SELECT NEWID(), @ecr, @tiersCompte, ISNULL(PartyId, @partyId),
                   LEFT(CASE @sens WHEN 'ENCAISSEMENT' THEN 'Encaissement - ' ELSE 'Paiement - ' END + ISNULL(Numero, ''), 250),
                   CASE @sens WHEN 'ENCAISSEMENT' THEN 0 ELSE Imp END,
                   CASE @sens WHEN 'ENCAISSEMENT' THEN Imp ELSE 0 END, 1 + Ordre, GETDATE(), @UserId
              FROM @a WHERE Imp > 0;
            -- Ce qui n'est imputé à aucune facture : au compte du tiers
            IF @resteArgent > 0.004
                INSERT INTO dbo.T136LignesEcriture (LignesEcritureGUID, EcrituresId, PlanComptableId, PartyId, Libelle, MontantDebit, MontantCredit, Ordre, Created, CreatedBy)
                VALUES (NEWID(), @ecr, @tiersCompte, @partyId,
                        CASE @sens WHEN 'ENCAISSEMENT' THEN 'Encaissement non imputé (reprise)' ELSE 'Paiement non imputé (reprise)' END,
                        CASE @sens WHEN 'ENCAISSEMENT' THEN 0 ELSE @resteArgent END,
                        CASE @sens WHEN 'ENCAISSEMENT' THEN @resteArgent ELSE 0 END, 1000, GETDATE(), @UserId);

            UPDATE dbo.T135Ecritures SET Statut = 'VALIDEE', ValidatedAt = GETDATE(), ValidatedBy = @UserId WHERE Id = @ecr;

            INSERT INTO dbo.T137DocumentEcriture (DocumentEcritureGUID, CompanyGUID, DocumentId, EcrituresId, TypeEcriture, Created, CreatedBy)
            SELECT NEWID(), @c, DocumentId, @ecr, 'REGLEMENT', GETDATE(), @UserId FROM @a WHERE Imp > 0;

            UPDATE dbo.T140Reglement SET Statut = 'COMPTABILISE', EcrituresId = @ecr WHERE Id = @regl;

            -- Facture soldée : payée
            UPDATE t SET t.StatusId = 3
              FROM dbo.T060Document t JOIN @a a ON a.DocumentId = t.Id
             WHERE a.Imp > 0 AND t.StatusId = 2 AND a.Reste - a.Imp <= 0.01;

            UPDATE staging.PaiementImport SET Anomalie = NULL WHERE Id = @id;
            COMMIT TRANSACTION;
            SET @ok += 1;
        END TRY
        BEGIN CATCH
            IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
            INSERT INTO @Refus VALUES (@id, @ref, ERROR_MESSAGE());
            UPDATE staging.PaiementImport SET Anomalie = LEFT(N'Règlement : ' + ERROR_MESSAGE(), 1000) WHERE Id = @id;
        END CATCH
        FETCH NEXT FROM cur INTO @id, @sens, @ext, @montant;
    END
    CLOSE cur;
    DEALLOCATE cur;

    SELECT TOP 50 PaiementId, Reference, Motif FROM @Refus ORDER BY PaiementId;
    SELECT @ok AS NbCrees,
           (SELECT COUNT(*) FROM @p WHERE Deja = 1) AS NbDejaRepris,
           (SELECT COUNT(*) FROM @p WHERE Ignore = 1 AND Deja = 0) AS NbIgnores,
           (SELECT COUNT(*) FROM @Refus) AS NbEchecs,
           (SELECT COUNT(*) FROM @Refus) AS NbRestants;
END
GO

CREATE OR ALTER PROCEDURE dbo.s1075ReprendreOperationsImport
    @CompanyGUID UNIQUEIDENTIFIER,
    @UserId      INT = NULL,
    @Compter     BIT = 0
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @c UNIQUEIDENTIFIER = @CompanyGUID;
    DECLARE @Systeme VARCHAR(20) = 'QBO-GL';

    -- Le compte décidé de chaque compte de la source, par nom
    DECLARE @run INT = (SELECT MAX(RunId) FROM staging.ConnecteurDonnee WHERE CompanyGUID = @c AND Ressource = 'ledger-accounts');
    DECLARE @comptes TABLE (ExterneId NVARCHAR(100) PRIMARY KEY, Nom NVARCHAR(400), PlanId INT);
    INSERT INTO @comptes (ExterneId, Nom)
    SELECT x.id, MAX(x.nom)
      FROM (SELECT JSON_VALUE(cd.[Json], '$.id') AS id, JSON_VALUE(cd.[Json], '$.name') AS nom
              FROM staging.ConnecteurDonnee cd
             WHERE cd.CompanyGUID = @c AND cd.Ressource = 'ledger-accounts' AND cd.RunId = @run) x
     WHERE x.id IS NOT NULL
     GROUP BY x.id;

    DECLARE @decide TABLE (Cle NVARCHAR(400) PRIMARY KEY, PlanId INT);
    ;WITH f AS (
        SELECT x.[Compte], x.[ImportId], v.Cle
          FROM dbo.f1028CompteDecide(@c) x
         CROSS APPLY (VALUES (x.[CleSource]), (x.[NomCle]), (x.[NomCompletCle]),
                             -- T536 : « 5789 Frais de représentation » = numéro + nom
                             (NULLIF(UPPER(x.[CompteSource]), '') + N' ' + x.[NomCle]), (NULLIF(UPPER(x.[CompteSource]), '') + N' ' + x.[NomCompletCle])) v(Cle)
         WHERE x.[Compte] IS NOT NULL AND v.Cle IS NOT NULL),
    r AS (SELECT Cle, [Compte], ROW_NUMBER() OVER (PARTITION BY Cle ORDER BY [ImportId] DESC) AS rn FROM f)
    INSERT INTO @decide (Cle, PlanId)
    SELECT r.Cle, (SELECT TOP 1 p.Id FROM dbo.T121PlanComptable p WHERE p.CompanyGUID = @c AND p.Compte = r.[Compte] AND p.Actif = 1 ORDER BY p.Id)
      FROM r WHERE r.rn = 1;

    UPDATE k SET k.PlanId = d.PlanId FROM @comptes k JOIN @decide d ON d.Cle = UPPER(LTRIM(RTRIM(k.Nom)));

    -- ── 1. Dépenses : compte payeur de la source, remboursements inversés ──────
    DECLARE @dep TABLE (EcrituresId INT PRIMARY KEY, ExterneId NVARCHAR(100), Remb BIT, BanqueId INT);
    INSERT INTO @dep (EcrituresId, ExterneId, Remb, BanqueId)
    SELECT e.Id, MAX(d.ExterneId),
           MAX(CASE WHEN JSON_VALUE(cd.[Json], '$.type') = 'refund' THEN 1 ELSE 0 END),
           MAX(k.PlanId)
      FROM staging.DocumentImport d
      JOIN staging.ConnecteurDonnee cd ON cd.RunId = d.RunId AND cd.Ressource = 'expenses' AND cd.ExterneId = d.ExterneId
      JOIN dbo.T137DocumentEcriture de ON de.DocumentId = d.DocumentId
      JOIN dbo.T135Ecritures e ON e.Id = de.EcrituresId
      LEFT JOIN @comptes k ON k.ExterneId = JSON_VALUE(cd.[Json], '$.account.id')
     WHERE d.CompanyGUID = @c AND d.DocumentTypeId = 6 AND d.DocumentId IS NOT NULL
       AND e.CompanyGUID = @c AND e.Statut = 'VALIDEE' AND ISNULL(e.SourceType, '') <> 'REGLEMENT'
       AND e.SourceSysteme IS NULL
     GROUP BY e.Id;

    -- ── 2. Opérations du grand livre ─────────────────────────────────────────
    DECLARE @types TABLE (Nom NVARCHAR(100) PRIMARY KEY, Journal VARCHAR(20));
    INSERT INTO @types VALUES
        (N'Écriture de journal', 'OD'), (N'Journal Entry', 'OD'),
        (N'Dépôt', 'BANQUE'), (N'Deposit', 'BANQUE'),
        (N'Virement', 'BANQUE'), (N'Transfer', 'BANQUE'),
        (N'Paiement par carte de crédit', 'BANQUE'), (N'Credit Card Payment', 'BANQUE'),
        (N'Paiement de la taxe de vente', 'BANQUE'), (N'Sales Tax Payment', 'BANQUE'),
        (N'Chèque de paie', 'PAIE'), (N'Paycheck', 'PAIE');

    DECLARE @runGl INT = (SELECT MAX(RunId) FROM staging.ConnecteurDonnee WHERE CompanyGUID = @c AND Ressource = 'general-ledger');
    DECLARE @gl TABLE (Rid INT IDENTITY PRIMARY KEY, Cle NVARCHAR(100), TypeOp NVARCHAR(100), DateOp DATE, Numero NVARCHAR(200),
                       Compte NVARCHAR(400), PlanId INT, Libelle NVARCHAR(1000), Montant DECIMAL(18,2), Ordre INT);
    INSERT INTO @gl (Cle, TypeOp, DateOp, Numero, Compte, PlanId, Libelle, Montant, Ordre)
    SELECT LEFT(j.[type] + N'|' + j.[date] + N'|' + ISNULL(j.numero, N''), 100), j.[type], TRY_CAST(j.[date] AS DATE), NULLIF(j.numero, N''),
           j.compte, dc.PlanId,
           COALESCE(NULLIF(j.memo, N''), NULLIF(j.tiers, N''), j.[type] + ISNULL(N' ' + NULLIF(j.numero, N''), N'')),
           ISNULL(TRY_CAST(NULLIF(j.debit, N'') AS DECIMAL(18,2)), 0) - ISNULL(TRY_CAST(NULLIF(j.credit, N'') AS DECIMAL(18,2)), 0),
           ISNULL(j.compte_ordre, 0) * 100000 + ISNULL(j.ligne_ordre, 0)
      FROM staging.ConnecteurDonnee cd
     CROSS APPLY OPENJSON(cd.[Json]) WITH ([type] NVARCHAR(100) '$.type', [date] NVARCHAR(30) '$.date', numero NVARCHAR(200) '$.numero',
                                          compte NVARCHAR(400) '$.compte', memo NVARCHAR(1000) '$.memo', tiers NVARCHAR(400) '$.tiers',
                                          debit NVARCHAR(40) '$.debit', credit NVARCHAR(40) '$.credit',
                                          compte_ordre INT '$.compte_ordre', ligne_ordre INT '$.ligne_ordre') j
      LEFT JOIN @decide dc ON dc.Cle = UPPER(LTRIM(RTRIM(j.compte)))
     WHERE cd.CompanyGUID = @c AND cd.Ressource = 'general-ledger' AND cd.RunId = @runGl
       AND j.[type] IN (SELECT Nom FROM @types);
    DELETE FROM @gl WHERE Montant = 0;

    DECLARE @g TABLE (Cle NVARCHAR(100) PRIMARY KEY, TypeOp NVARCHAR(100), DateOp DATE, Numero NVARCHAR(200), Journal VARCHAR(20), Deja BIT);
    INSERT INTO @g (Cle, TypeOp, DateOp, Numero, Journal, Deja)
    SELECT x.Cle, MAX(x.TypeOp), MAX(x.DateOp), MAX(x.Numero), MAX(t.Journal),
           CASE WHEN EXISTS (SELECT 1 FROM dbo.T135Ecritures e WHERE e.CompanyGUID = @c AND e.SourceSysteme = @Systeme
                                AND e.SourceExterneId = x.Cle AND ISNULL(e.Statut, '') <> 'EXTOURNEE') THEN 1 ELSE 0 END
      FROM @gl x JOIN @types t ON t.Nom = x.TypeOp
     GROUP BY x.Cle;
    -- T536 : avant l'exercice, l'opération est déjà dans les soldes d'ouverture.
    DELETE FROM @g WHERE Deja = 0 AND DateOp < (SELECT CAST(y.[DebutExercice] AS DATE) FROM dbo.T407DebutExerciceImport y WHERE y.[CompanyGUID] = @c);

    IF @Compter = 1
    BEGIN
        SELECT (SELECT COUNT(*) FROM @dep WHERE BanqueId IS NOT NULL) AS NbDepensesACorriger,
               0 AS NbCrees, (SELECT COUNT(*) FROM @g WHERE Deja = 1) AS NbDejaReprises, 0 AS NbEchecs,
               (SELECT COUNT(*) FROM @g WHERE Deja = 0) AS NbRestants;
        RETURN;
    END

    -- 1. Les dépenses, en une fois
    DECLARE @nbDep INT = 0;
    BEGIN TRY
        BEGIN TRANSACTION;
        UPDATE l SET l.PlanComptableId = x.BanqueId
          FROM dbo.T136LignesEcriture l
          JOIN @dep x ON x.EcrituresId = l.EcrituresId
          JOIN dbo.T121PlanComptable p ON p.Id = l.PlanComptableId
         WHERE x.BanqueId IS NOT NULL AND p.Compte = '1010';
        UPDATE l SET l.MontantDebit = l.MontantCredit, l.MontantCredit = l.MontantDebit
          FROM dbo.T136LignesEcriture l
          JOIN @dep x ON x.EcrituresId = l.EcrituresId
         WHERE x.BanqueId IS NOT NULL AND x.Remb = 1;
        -- T465 : le document d'un remboursement passe aussi en négatif (l'écriture
        -- vient d'être inversée) ; une seule fois (Total > 0).
        UPDATE l SET l.Amount = -ABS(l.Amount), l.UnitPrice = -ABS(l.UnitPrice),
                     l.TPS = -ABS(l.TPS), l.TVQ = -ABS(l.TVQ), l.Total = -ABS(l.Total)
          FROM dbo.T061DocumentLine l
          JOIN dbo.T060Document t ON t.Id = l.DocumentId
          JOIN dbo.T137DocumentEcriture de ON de.DocumentId = t.Id
          JOIN @dep x ON x.EcrituresId = de.EcrituresId
         WHERE x.BanqueId IS NOT NULL AND x.Remb = 1 AND t.Total > 0;
        UPDATE t SET t.SubTotal = -ABS(t.SubTotal), t.TPS = -ABS(t.TPS), t.TVQ = -ABS(t.TVQ), t.Total = -ABS(t.Total)
          FROM dbo.T060Document t
          JOIN dbo.T137DocumentEcriture de ON de.DocumentId = t.Id
          JOIN @dep x ON x.EcrituresId = de.EcrituresId
         WHERE x.BanqueId IS NOT NULL AND x.Remb = 1 AND t.Total > 0;
        UPDATE e SET e.SourceSysteme = 'QBO', e.SourceExterneId = LEFT(N'expense:' + ISNULL(x.ExterneId, N''), 100)
          FROM dbo.T135Ecritures e JOIN @dep x ON x.EcrituresId = e.Id
         WHERE x.BanqueId IS NOT NULL;
        SET @nbDep = @@ROWCOUNT;
        COMMIT;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK;
        SET @nbDep = 0;
    END CATCH

    -- 2. Les opérations, une transaction chacune
    DECLARE @Refus TABLE (Operation NVARCHAR(300), Motif NVARCHAR(1000));
    DECLARE @ok INT = 0;
    DECLARE @cle NVARCHAR(100), @type NVARCHAR(100), @date DATE, @num NVARCHAR(200), @jt VARCHAR(20);
    DECLARE cur CURSOR LOCAL FAST_FORWARD FOR
        SELECT Cle, TypeOp, DateOp, Numero, Journal FROM @g WHERE Deja = 0 ORDER BY DateOp, Cle;
    OPEN cur;
    FETCH NEXT FROM cur INTO @cle, @type, @date, @num, @jt;
    WHILE @@FETCH_STATUS = 0
    BEGIN
        DECLARE @nomOp NVARCHAR(300) = @type + ISNULL(N' ' + @num, N'') + N' du ' + ISNULL(CONVERT(NVARCHAR(10), @date, 23), N'?');
        BEGIN TRY
            IF @date IS NULL THROW 51200, N'Opération sans date.', 1;
            DECLARE @journal INT = (SELECT TOP 1 Id FROM dbo.T130Journaux WHERE [Type] = @jt AND Actif = 1
                                      AND (CompanyGUID = @c OR CompanyGUID IS NULL)
                                    ORDER BY CASE WHEN CompanyGUID = @c THEN 0 ELSE 1 END);
            IF @journal IS NULL
            BEGIN
                DECLARE @m0 NVARCHAR(200) = N'Aucun journal ' + @jt + N' actif.';
                THROW 51201, @m0, 1;
            END
            DECLARE @manque NVARCHAR(400) = (SELECT TOP 1 Compte FROM @gl WHERE Cle = @cle AND PlanId IS NULL);
            IF @manque IS NOT NULL
            BEGIN
                DECLARE @m1 NVARCHAR(600) = N'Le compte « ' + @manque + N' » n''a pas de compte décidé au plan comptable.';
                THROW 51202, @m1, 1;
            END
            IF (SELECT SUM(Montant) FROM @gl WHERE Cle = @cle) <> 0 THROW 51203, N'L''opération ne balance pas dans le grand livre de la source.', 1;
            DECLARE @periode INT = (SELECT TOP 1 pe.id FROM dbo.T112Periodes pe JOIN dbo.T111Exercices ex ON ex.id = pe.exercice_id
                                     WHERE pe.CompanyGUID = @c AND pe.mois = MONTH(@date) AND CAST(@date AS DATE) BETWEEN CAST(ex.date_debut AS DATE) AND CAST(ex.date_fin AS DATE)   -- T534
                                       AND pe.statut = 'OUVERTE' AND ex.statut = 'OUVERT');
            IF @periode IS NULL
            BEGIN
                DECLARE @m2 NVARCHAR(200) = N'Aucune période ouverte au ' + CONVERT(NVARCHAR(10), @date, 23) + N'.';
                THROW 51204, @m2, 1;
            END

            BEGIN TRANSACTION;
            DECLARE @lib NVARCHAR(250) = LEFT(@type + ISNULL(N' ' + @num, N'') + ISNULL(N' — ' + (SELECT TOP 1 Libelle FROM @gl WHERE Cle = @cle ORDER BY Ordre), N''), 250);
            INSERT INTO dbo.T135Ecritures (EcrituresGUID, CompanyGUID, JournauxId, PeriodeId, PartyId, DateEcriture, NumeroPiece, Libelle,
                                           Statut, SourceType, SourceId, Created, CreatedBy, SourceSysteme, SourceExterneId)
            VALUES (NEWID(), @c, @journal, @periode, NULL, @date,
                    LEFT(ISNULL(@num, N'QBO-' + CONVERT(NVARCHAR(8), @date, 112)), 50), @lib,
                    'BROUILLON', 'MANUEL', NULL, GETDATE(), @UserId, @Systeme, @cle);
            DECLARE @ecr INT = SCOPE_IDENTITY();
            INSERT INTO dbo.T136LignesEcriture (LignesEcritureGUID, EcrituresId, PlanComptableId, PartyId, Libelle, MontantDebit, MontantCredit, Ordre, Created, CreatedBy)
            SELECT NEWID(), @ecr, x.PlanId, NULL, LEFT(x.Libelle, 250),
                   CASE WHEN x.Montant > 0 THEN x.Montant ELSE 0 END,
                   CASE WHEN x.Montant < 0 THEN -x.Montant ELSE 0 END,
                   ROW_NUMBER() OVER (ORDER BY x.Ordre, x.Rid), GETDATE(), @UserId
              FROM @gl x WHERE x.Cle = @cle;
            UPDATE dbo.T135Ecritures SET Statut = 'VALIDEE', ValidatedAt = GETDATE(), ValidatedBy = @UserId WHERE Id = @ecr;
            COMMIT;
            SET @ok += 1;
        END TRY
        BEGIN CATCH
            IF @@TRANCOUNT > 0 ROLLBACK;
            INSERT INTO @Refus VALUES (@nomOp, ERROR_MESSAGE());
        END CATCH
        FETCH NEXT FROM cur INTO @cle, @type, @date, @num, @jt;
    END
    CLOSE cur; DEALLOCATE cur;

    SELECT Operation, Motif FROM @Refus;
    SELECT @nbDep AS NbDepensesCorrigees, @ok AS NbCrees, (SELECT COUNT(*) FROM @g WHERE Deja = 1) AS NbDejaReprises,
           (SELECT COUNT(*) FROM @Refus) AS NbEchecs,
           (SELECT COUNT(*) FROM @g WHERE Deja = 0) - @ok AS NbRestants;
END
GO
