-- =============================================================================
-- T582 : le champ « Taxes déclarées » retiré de l'import ; trimestriel par défaut
--
-- Demande du 2027-01-01 : au début de l'import, enlever le champ de fréquence ;
-- inscrire par défaut « trimestrielle » pour les taxes (TAX_FREQ) et les DAS
-- (SAL_REMISE_FREQ). Corrige aussi la fin d'exercice (FISCAL_YEAR_END) : elle
-- suit FISCAL_YEAR_START (T580), plus la date de début de l'importation (T407).
-- =============================================================================
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- s1036 : un taux de T069 qui change s'ajoute (daté), l'ancien reste.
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

    -- (T582) La fin d'exercice suit le début d'année fiscale lu chez la source
    -- (FISCAL_YEAR_START, s1198) ; T407 n'est plus que la date de début de l'importation.
    DECLARE @FinExercice DATE = (SELECT TOP 1 DATEADD(DAY, -1, DATEADD(YEAR, 1, CAST(v.[dVal] AS DATE)))
                                   FROM dbo.T101ParamValues v
                                   JOIN dbo.T100ParamComptable p ON p.[Id] = v.[T100Id] AND p.[CompanyGUID] = v.[CompanyGUID]
                                  WHERE v.[CompanyGUID] = @CompanyGUID AND p.[ShortName] = 'FISCAL_YEAR_START' AND v.[dVal] IS NOT NULL);

    DECLARE @Freq VARCHAR(30) = CASE LOWER(ISNULL(@Frequence, ''))
                                    WHEN 'mois' THEN 'MENSUELLE'
                                    WHEN 'trimestre' THEN 'TRIMESTRIELLE'
                                    WHEN 'annee' THEN 'ANNUELLE' ELSE 'TRIMESTRIELLE' END;   -- (T582) trimestriel par défaut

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
    -- (T582) Les DAS : trimestriel par défaut (QuickBooks Paie ne donne pas sa fréquence).
    INSERT INTO @Valeurs VALUES ('SAL_REMISE_FREQ', 'TRIMESTRIELLE', NULL, NULL);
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
    -- (T553) Un taux qui change s'AJOUTE, daté du jour : l'ancien reste pour les
    -- factures antérieures (avant : UPDATE, l'historique était perdu).
    IF @TPS IS NOT NULL OR @TVQ IS NOT NULL
    BEGIN
        DECLARE @j069 DATE = CAST(GETDATE() AS DATE);
        DECLARE @dId INT, @dTPS DECIMAL(18,6), @dTVQ DECIMAL(18,6), @dDate DATE;
        SELECT TOP 1 @dId = r.[Id], @dTPS = r.[TPS_Rate], @dTVQ = r.[TVQ_Rate], @dDate = r.[DateValide]
          FROM dbo.T069TaxeRate r
         WHERE r.[CompanyGUID] = @CompanyGUID AND r.[StateId] = @StateId AND r.[DateValide] <= @j069
         ORDER BY r.[DateValide] DESC;
        DECLARE @nTPS DECIMAL(18,6) = ISNULL(@TPS / 100.0, ISNULL(@dTPS, 0)),
                @nTVQ DECIMAL(18,6) = ISNULL(@TVQ / 100.0, ISNULL(@dTVQ, 0));
        IF @dId IS NULL OR @nTPS <> @dTPS OR @nTVQ <> @dTVQ
        BEGIN
            IF @dId IS NOT NULL AND @dDate = @j069
                UPDATE dbo.T069TaxeRate SET [TPS_Rate] = @nTPS, [TVQ_Rate] = @nTVQ WHERE [Id] = @dId;
            ELSE
                INSERT INTO dbo.T069TaxeRate ([StateId], [TPS_Rate], [TVQ_Rate], [DateValide], [Created], [CompanyGUID])
                VALUES (@StateId, @nTPS, @nTVQ, @j069, GETDATE(), @CompanyGUID);
            INSERT INTO @Change VALUES ('T069 taux',
                CONVERT(NVARCHAR(40), @dTPS) + N' / ' + CONVERT(NVARCHAR(40), @dTVQ),
                CONVERT(NVARCHAR(40), @nTPS) + N' / ' + CONVERT(NVARCHAR(40), @nTVQ) + N' dès ' + CONVERT(NVARCHAR(10), @j069, 23));
        END
    END

    COMMIT TRANSACTION;

    SELECT Parametre, Avant, Apres FROM @Change;
END
GO
