-- =============================================================================
-- T540 : taxes de la reprise jamais négatives par arrondi ; numéro de compte
--        collé au nom dans les balances QuickBooks ; balance d'ouverture avancée.
--   s0794 : le cent d'arrondi va sur la TPS quand la pièce n'a pas de TVQ ;
--           taxes incluses reconnues aussi sur les très petits montants.
--   s0768, s1073 : « 1520 Inventaire » donne Compte = 1520.
--   s1164 : balance d'ouverture avancée à la veille de la date de début.
-- =============================================================================
SET ANSI_NULLS ON;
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
           -- T540 : taxes incluses dès que la somme colle au total plutôt qu'au sous-total (0,09 $ = 0,08 + 0,01)
           CASE WHEN ABS(s.[M] - d.[Total]) <= 0.01 AND ABS(s.[M] - d.[SousTotal]) > ABS(s.[M] - d.[Total]) THEN 1 ELSE 0 END, 0
      FROM staging.DocumentImport d
     CROSS APPLY (SELECT SUM(ISNULL(l.[Montant], 0)) AS [M], COUNT(l.[TaxeMontant]) AS [NbTaxe],
                         COUNT(NULLIF(l.[TaxeCode], '')) AS [NbCode],
                         SUM(ISNULL(l.[TPS], 0) + ISNULL(l.[TVQ], 0)) AS [Tx], COUNT(*) AS [Nb]
                    FROM staging.DocumentImportLigne l WHERE l.[EnteteId] = d.[Id]) s
     WHERE d.[CompanyGUID] = @CompanyGUID AND d.[DocumentId] IS NULL
       AND ISNULL(d.[TotalTaxes], 0) <> 0
       AND ABS(d.[SousTotal] + d.[TotalTaxes] - d.[Total]) <= 0.01
       AND s.[NbTaxe] = 0 AND s.[NbCode] > 0
       AND (   (ABS(s.[M] - d.[Total]) <= 0.01 AND ABS(s.[M] - d.[SousTotal]) > ABS(s.[M] - d.[Total]))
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
    -- T540 : sur la TPS quand la pièce n'a pas de TVQ (ou si la TVQ changerait de signe).
    UPDATE d
       SET d.[TPS] = d.[TPS] + CASE WHEN s.[SurTPS] = 1 THEN r.[Reste] ELSE 0 END,
           d.[TVQ] = d.[TVQ] + CASE WHEN s.[SurTPS] = 1 THEN 0 ELSE r.[Reste] END
      FROM staging.DocumentImport d
     CROSS APPLY (SELECT d.[TotalTaxes] - (d.[TPS] + d.[TVQ]) AS [Reste]) r
     CROSS APPLY (SELECT CASE WHEN d.[TPS] <> 0 AND (d.[TVQ] = 0 OR (d.[TVQ] + r.[Reste]) * d.[TVQ] < 0) THEN 1 ELSE 0 END AS [SurTPS]) s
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
-- 3) s0768ImporterBalanceVerification
--
--    @Lignes     : [{ "Compte": "1000" | null, "Description": "Chequing",
--                     "Debit": 21095.57, "Credit": 0 }]
--    @Vider      : 1 pour remplacer la balance deja importee -- celle de la
--                  compagnie, et d'aucune autre.
--    @NomFichier : le fichier d'origine, pour le dire en revenant.
--    @Source     : FICHIER (lecture ordinaire) ou IA.
-- -----------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE [dbo].[s0768ImporterBalanceVerification]
    @CompanyGUID UNIQUEIDENTIFIER,
    @Lignes      NVARCHAR(MAX),
    @Vider       BIT = 0,
    @NomFichier  NVARCHAR(260) = NULL,
    @Source      VARCHAR(10) = 'FICHIER'
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    BEGIN TRANSACTION;

    IF @Vider = 1
        DELETE FROM staging.BalanceVerification
         WHERE [CompanyGUID] = @CompanyGUID;

    -- L'ordre du tableau JSON est celui du fichier : on le respecte, pour
    -- que la balance se relise telle qu'elle a ete lue.
    INSERT INTO staging.BalanceVerification
        ([CompanyGUID], [Compte], [Description], [Debit], [Credit], [NomFichier], [Source])
    SELECT @CompanyGUID,
           NULLIF(LEFT(LTRIM(RTRIM(ISNULL(j.Compte, ''))), 20), ''),
           NULLIF(LEFT(LTRIM(RTRIM(ISNULL(j.Description, ''))), 200), ''),
           ISNULL(j.Debit, 0),
           ISNULL(j.Credit, 0),
           @NomFichier,
           @Source
      FROM OPENJSON(@Lignes) r
     CROSS APPLY OPENJSON(r.[value])
           WITH (
              Compte      NVARCHAR(50)  '$.Compte',
              Description NVARCHAR(400) '$.Description',
              Debit       DECIMAL(18,2) '$.Debit',
              Credit      DECIMAL(18,2) '$.Credit'
           ) j
     ORDER BY CAST(r.[key] AS INT);

    DECLARE @n INT = @@ROWCOUNT;

    -- T540 : QuickBooks colle le numéro au nom (« 1520 Inventaire ») ; on le met dans [Compte],
    -- sinon la ligne ne retrouve pas son compte dans le plan importé.
    UPDATE b SET b.[Compte] = LEFT(x.D, CHARINDEX(' ', x.D + ' ') - 1)
      FROM staging.BalanceVerification b
     CROSS APPLY (SELECT LTRIM(ISNULL(b.[Description], '')) AS D) x
     WHERE b.[CompanyGUID] = @CompanyGUID AND b.[Compte] IS NULL
       AND CHARINDEX(' ', x.D + ' ') BETWEEN 4 AND 11
       AND LEFT(x.D, CHARINDEX(' ', x.D + ' ') - 1) NOT LIKE '%[^0-9]%';

    COMMIT TRANSACTION;

    SELECT @n AS Inserees;
END
GO
-- -----------------------------------------------------------------------------
-- s1073 : une balance d'ouverture à la fois par compagnie, la nouvelle remplace.
--   @Lignes : [{"Compte":"","Description":"Banque","Debit":12.5,"Credit":0}, …]
-- -----------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE dbo.s1073ChargerBalanceOuverture
    @CompanyGUID UNIQUEIDENTIFIER,
    @Lignes      NVARCHAR(MAX),
    @Debut       DATE = NULL,
    @DateArret   DATE = NULL,
    @NomFichier  NVARCHAR(260) = NULL,
    @Source      VARCHAR(10) = 'APIDECK'
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    IF @CompanyGUID IS NULL
        THROW 51090, N'Aucune compagnie : impossible de déposer la balance d''ouverture.', 1;

    BEGIN TRANSACTION;
    DELETE FROM staging.BalanceOuverture WHERE [CompanyGUID] = @CompanyGUID;

    INSERT INTO staging.BalanceOuverture ([CompanyGUID], [Compte], [Description], [Debit], [Credit], [Debut], [DateArret], [NomFichier], [Source])
    SELECT @CompanyGUID,
           NULLIF(LTRIM(RTRIM(LEFT(ISNULL(j.[Compte], ''), 20))), ''),
           LEFT(j.[Description], 400),
           ISNULL(TRY_CONVERT(DECIMAL(18,2), NULLIF(j.[Debit], '')), 0),
           ISNULL(TRY_CONVERT(DECIMAL(18,2), NULLIF(j.[Credit], '')), 0),
           @Debut, @DateArret, @NomFichier, @Source
      FROM OPENJSON(ISNULL(@Lignes, '[]'))
           WITH ([Compte]      NVARCHAR(100) '$.Compte',
                 [Description] NVARCHAR(400) '$.Description',
                 [Debit]       NVARCHAR(50)  '$.Debit',
                 [Credit]      NVARCHAR(50)  '$.Credit') j
     WHERE NULLIF(LTRIM(RTRIM(ISNULL(j.[Description], ''))), '') IS NOT NULL
        OR NULLIF(LTRIM(RTRIM(ISNULL(j.[Compte], ''))), '') IS NOT NULL;

    -- T540 : QuickBooks colle le numéro au nom (« 1520 Inventaire ») ; on le met dans [Compte],
    -- sinon la ligne ne retrouve pas son compte dans le plan importé.
    UPDATE b SET b.[Compte] = LEFT(x.D, CHARINDEX(' ', x.D + ' ') - 1)
      FROM staging.BalanceOuverture b
     CROSS APPLY (SELECT LTRIM(ISNULL(b.[Description], '')) AS D) x
     WHERE b.[CompanyGUID] = @CompanyGUID AND b.[Compte] IS NULL
       AND CHARINDEX(' ', x.D + ' ') BETWEEN 4 AND 11
       AND LEFT(x.D, CHARINDEX(' ', x.D + ' ') - 1) NOT LIKE '%[^0-9]%';
    COMMIT TRANSACTION;

    SELECT COUNT(*) AS NbLignes, ISNULL(SUM([Debit]), 0) AS TotalDebit, ISNULL(SUM([Credit]), 0) AS TotalCredit
      FROM staging.BalanceOuverture WHERE [CompanyGUID] = @CompanyGUID;
END
GO
-- -----------------------------------------------------------------------------
-- s1164 : avancer la balance d'ouverture en préparation à la veille de @Debut,
-- sans relire la source : balance gardée + opérations du grand livre importé
-- entre les deux dates. Pour une date de début changée après l'extraction.
-- -----------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE [dbo].[s1164AvancerBalanceOuverture]
    @CompanyGUID UNIQUEIDENTIFIER,
    @Debut       DATE
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @Arret DATE, @Du DATE, @Fin DATE = DATEADD(DAY, -1, @Debut);
    SELECT @Arret = MAX([DateArret]), @Du = MIN([Debut]) FROM staging.BalanceOuverture WHERE [CompanyGUID] = @CompanyGUID;
    IF @Arret IS NULL
        THROW 51640, N'Aucune balance d''ouverture en préparation.', 1;
    IF @Arret > @Fin
        THROW 51641, N'La balance d''ouverture en préparation est arrêtée après la date demandée : il faut relire la source.', 1;

    IF @Arret < @Fin
    BEGIN
        IF NOT EXISTS (SELECT 1 FROM staging.GrandLivreImport WHERE [CompanyGUID] = @CompanyGUID
                        GROUP BY [CompanyGUID]
                       HAVING MIN([PeriodeDebut]) <= DATEADD(DAY, 1, @Arret) AND MAX([PeriodeFin]) >= @Fin)
            THROW 51642, N'Le grand livre en préparation ne couvre pas la période à ajouter.', 1;

        DECLARE @s TABLE (Cle NVARCHAR(400), Nom NVARCHAR(400), Net DECIMAL(18,2), Rang INT);
        INSERT INTO @s
        SELECT UPPER(LTRIM(RTRIM([Description]))), [Description], [Debit] - [Credit], 0
          FROM staging.BalanceOuverture WHERE [CompanyGUID] = @CompanyGUID
        UNION ALL
        SELECT UPPER(LTRIM(RTRIM([CompteNom]))), [CompteNom], ISNULL([Debit], 0) - ISNULL([Credit], 0), 1
          FROM staging.GrandLivreImport
         WHERE [CompanyGUID] = @CompanyGUID AND [DateOperation] > @Arret AND [DateOperation] <= @Fin;

        DECLARE @j NVARCHAR(MAX) = (
            SELECT MIN(Nom) AS [Description],
                   CASE WHEN SUM(Net) > 0 THEN SUM(Net) ELSE 0 END AS [Debit],
                   CASE WHEN SUM(Net) < 0 THEN -SUM(Net) ELSE 0 END AS [Credit]
              FROM @s GROUP BY Cle ORDER BY Cle FOR JSON PATH);
        IF ABS((SELECT SUM(Net) FROM @s)) > 0.005
            THROW 51643, N'La balance avancée ne s''équilibre pas : rien n''est changé.', 1;

        DECLARE @nomF NVARCHAR(260) = N'QuickBooks — balance d''ouverture (Apideck + grand livre) — '
            + CONVERT(NCHAR(10), ISNULL(@Du, @Arret), 23) + N' au ' + CONVERT(NCHAR(10), @Fin, 23);
        EXEC dbo.s1073ChargerBalanceOuverture @CompanyGUID = @CompanyGUID, @Lignes = @j, @Debut = @Du,
             @DateArret = @Fin, @NomFichier = @nomF, @Source = 'APIDECK';
    END
END
GO
