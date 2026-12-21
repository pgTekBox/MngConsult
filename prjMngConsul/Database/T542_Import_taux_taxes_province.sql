-- T542 : l'import ne fausse plus les taux de taxes.
--   s1036AppliquerParametresSource ne prend plus le plus haut taux de QuickBooks (13 % de
--   « TVH ON » pour une compagnie du Québec) : seulement les taux de la province de la
--   compagnie, écrits sur la ligne de T069 de cette province seulement.
--   Réparation des données : voir T542b (données, appliquée à part).
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
CREATE OR ALTER PROCEDURE [dbo].[s1036AppliquerParametresSource]
    @CompanyGUID UNIQUEIDENTIFIER,
    @Frequence   VARCHAR(20) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @Change TABLE (Parametre VARCHAR(50), Avant NVARCHAR(200), Apres NVARCHAR(200));

    -- ── Ce que dit la source ────────────────────────────────────────────────
    -- (T542) Les taux de la PROVINCE DE LA COMPAGNIE seulement. Avant : le plus haut taux de
    -- tous les codes de QuickBooks (13 % du code « TVH ON » pour une compagnie du Québec),
    -- copié sur toutes les provinces de T069.
    DECLARE @Prov VARCHAR(4) = ISNULL(NULLIF(dbo.fParamS(@CompanyGUID, 'PROVINCE'), ''), 'QC');
    DECLARE @StateId INT, @Regime VARCHAR(10);
    SELECT @Prov = r.[Province], @StateId = r.[StateId], @Regime = r.[Regime]
      FROM dbo.f1126RegimeTaxeProvince(@CompanyGUID, @Prov, NULL) r;

    DECLARE @Codes TABLE (Nom NVARCHAR(200), TPS DECIMAL(9,4), TVQ DECIMAL(9,4));
    INSERT INTO @Codes
    SELECT ISNULL(t.[Nom], N'') + N' ' + ISNULL(t.[Code], N''), t.[TauxTPS], t.[TauxTVQ]
      FROM staging.TaxeImport t
     WHERE t.[CompanyGUID] = @CompanyGUID AND t.[Statut] = 'RECONNUE';

    DECLARE @TPS DECIMAL(9,4), @TVQ DECIMAL(9,4);
    IF @Regime = 'TVH'
        -- Taxe harmonisée : le code de la province d'abord, sinon le seul taux harmonisé (> 5 %).
        SELECT @TPS = COALESCE(
            (SELECT MAX(c.TPS) FROM @Codes c WHERE c.TPS > 5 AND c.Nom LIKE N'%' + @Prov + N'%'),
            (SELECT CASE WHEN COUNT(DISTINCT c.TPS) = 1 THEN MAX(c.TPS) END FROM @Codes c WHERE c.TPS > 5));
    ELSE
        -- TPS fédérale : jamais un code TVH/HST.
        SELECT @TPS = MAX(c.TPS) FROM @Codes c
         WHERE c.TPS > 0 AND c.TPS <= 5 AND c.Nom NOT LIKE N'%TVH%' AND c.Nom NOT LIKE N'%HST%';

    IF @Regime = 'QC'
        SELECT @TVQ = MAX(c.TVQ) FROM @Codes c
         WHERE c.TVQ > 0 AND (c.Nom LIKE N'%TVQ%' OR c.Nom LIKE N'%QST%' OR c.Nom LIKE N'%QC%');
    ELSE IF @Regime = 'PST'
        SELECT @TVQ = MAX(c.TVQ) FROM @Codes c WHERE c.TVQ > 0 AND c.Nom LIKE N'%' + @Prov + N'%';

    DECLARE @Run INT = (SELECT MAX(d.[RunId]) FROM staging.ConnecteurDonnee d
                         WHERE d.[CompanyGUID] = @CompanyGUID AND d.[Ressource] = 'tax-agencies');
    DECLARE @NoTVQ NVARCHAR(100) = (SELECT TOP 1 NULLIF(LTRIM(RTRIM(JSON_VALUE(d.[Json], '$.TaxRegistrationNumber'))), '')
                                      FROM staging.ConnecteurDonnee d
                                     WHERE d.[RunId] = @Run AND d.[Ressource] = 'tax-agencies'
                                       AND JSON_VALUE(d.[Json], '$.DisplayName') LIKE N'%Revenu Qu%bec%'
                                       AND NULLIF(JSON_VALUE(d.[Json], '$.TaxRegistrationNumber'), '') IS NOT NULL);
    DECLARE @NoTPS NVARCHAR(100) = (SELECT TOP 1 NULLIF(LTRIM(RTRIM(JSON_VALUE(d.[Json], '$.TaxRegistrationNumber'))), '')
                                      FROM staging.ConnecteurDonnee d
                                     WHERE d.[RunId] = @Run AND d.[Ressource] = 'tax-agencies'
                                       AND (JSON_VALUE(d.[Json], '$.DisplayName') LIKE N'%Canada%'
                                            OR JSON_VALUE(d.[Json], '$.DisplayName') LIKE N'%ARC%'
                                            OR JSON_VALUE(d.[Json], '$.DisplayName') LIKE N'%CRA%')
                                       AND NULLIF(JSON_VALUE(d.[Json], '$.TaxRegistrationNumber'), '') IS NOT NULL);

    DECLARE @FinExercice DATE = (SELECT DATEADD(DAY, -1, DATEADD(YEAR, 1, e.[DebutExercice]))
                                   FROM dbo.T407DebutExerciceImport e WHERE e.[CompanyGUID] = @CompanyGUID);

    DECLARE @Freq VARCHAR(30) = CASE LOWER(ISNULL(@Frequence, ''))
                                    WHEN 'mois' THEN 'MENSUELLE'
                                    WHEN 'trimestre' THEN 'TRIMESTRIELLE'
                                    WHEN 'annee' THEN 'ANNUELLE' END;

    DECLARE @BNR VARCHAR(20) = (SELECT TOP 1 pc.[Compte]
                                  FROM staging.ImportPlanComptable i
                                  JOIN staging.CorrespondanceCompte c
                                    ON c.[CompanyGUID] = i.[CompanyGUID] AND c.[CleSource] = i.[CleSource]
                                  JOIN dbo.T121PlanComptable pc
                                    ON pc.[Id] = c.[PlanComptableId] AND pc.[CompanyGUID] = @CompanyGUID
                                 WHERE i.[CompanyGUID] = @CompanyGUID
                                   AND i.[SousTypeSource] = 'RetainedEarnings'
                                   AND c.[Action] IN ('LIER', 'CREER')
                                 ORDER BY i.[Id] DESC);

    -- ── Les valeurs, paramètre par paramètre ────────────────────────────────
    DECLARE @Valeurs TABLE (ShortName VARCHAR(50), Texte NVARCHAR(200), Nombre DECIMAL(18,6), Jour DATETIME);
    IF @TPS IS NOT NULL         INSERT INTO @Valeurs VALUES ('GST_RATE', NULL, @TPS, NULL);
    IF @TVQ IS NOT NULL         INSERT INTO @Valeurs VALUES ('QST_RATE', NULL, @TVQ, NULL);
    IF @NoTVQ IS NOT NULL       INSERT INTO @Valeurs VALUES ('QST_NO', @NoTVQ, NULL, NULL);
    IF @NoTPS IS NOT NULL       INSERT INTO @Valeurs VALUES ('GST_NO', @NoTPS, NULL, NULL);
    IF @FinExercice IS NOT NULL INSERT INTO @Valeurs VALUES ('FISCAL_YEAR_END', NULL, NULL, @FinExercice);
    IF @Freq IS NOT NULL        INSERT INTO @Valeurs VALUES ('TAX_FREQ', @Freq, NULL, NULL);
    IF @BNR IS NOT NULL         INSERT INTO @Valeurs VALUES ('BNR', @BNR, NULL, NULL);

    BEGIN TRANSACTION;

    UPDATE v
       SET v.[sVal] = CASE WHEN p.[ParamType] IN ('DECIMAL', 'DATE', 'INT') THEN v.[sVal] ELSE x.[Texte] END,
           v.[fVal] = CASE WHEN p.[ParamType] = 'DECIMAL' THEN x.[Nombre] ELSE v.[fVal] END,
           v.[dVal] = CASE WHEN p.[ParamType] = 'DATE' THEN x.[Jour] ELSE v.[dVal] END
    OUTPUT p.[ShortName],
           COALESCE(deleted.[sVal], CONVERT(NVARCHAR(40), deleted.[fVal]), CONVERT(NVARCHAR(10), deleted.[dVal], 23)),
           COALESCE(inserted.[sVal], CONVERT(NVARCHAR(40), inserted.[fVal]), CONVERT(NVARCHAR(10), inserted.[dVal], 23))
      INTO @Change
      FROM dbo.T101ParamValues v
      JOIN dbo.T100ParamComptable p ON p.[Id] = v.[T100Id] AND p.[CompanyGUID] = v.[CompanyGUID]
      JOIN @Valeurs x ON x.[ShortName] = p.[ShortName]
     WHERE v.[CompanyGUID] = @CompanyGUID
       AND (   (p.[ParamType] = 'DECIMAL' AND ISNULL(v.[fVal], -1) <> x.[Nombre])
            OR (p.[ParamType] = 'DATE'    AND ISNULL(v.[dVal], '19000101') <> x.[Jour])
            OR (p.[ParamType] NOT IN ('DECIMAL', 'DATE', 'INT') AND ISNULL(v.[sVal], '') <> ISNULL(x.[Texte], '')));

    -- Le taux de la compagnie (T069), dont se servent les factures.
    IF @TPS IS NOT NULL OR @TVQ IS NOT NULL
    BEGIN
        UPDATE r
           SET r.[TPS_Rate] = ISNULL(@TPS / 100.0, r.[TPS_Rate]),
               r.[TVQ_Rate] = ISNULL(@TVQ / 100.0, r.[TVQ_Rate])
        OUTPUT 'T069 taux', CONVERT(NVARCHAR(40), deleted.[TPS_Rate]) + N' / ' + CONVERT(NVARCHAR(40), deleted.[TVQ_Rate]),
               CONVERT(NVARCHAR(40), inserted.[TPS_Rate]) + N' / ' + CONVERT(NVARCHAR(40), inserted.[TVQ_Rate])
          INTO @Change
          FROM dbo.T069TaxeRate r
         WHERE r.[CompanyGUID] = @CompanyGUID
           AND r.[StateId] = @StateId   -- (T542) la province de la compagnie seulement
           AND (r.[TPS_Rate] <> ISNULL(@TPS / 100.0, r.[TPS_Rate]) OR r.[TVQ_Rate] <> ISNULL(@TVQ / 100.0, r.[TVQ_Rate]));
    END

    COMMIT TRANSACTION;

    SELECT Parametre, Avant, Apres FROM @Change;
END

GO
