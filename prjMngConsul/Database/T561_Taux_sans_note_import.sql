/* =====================================================================
   T561 : plus de note « QuickBooks » sur les taux versés à l étape 9
   - s1174VerserTaxesImport : les taux versés n ont plus de note.
   ===================================================================== */
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- Étape 9 : verser les codes de QuickBooks (staging.TaxeImport, lecture seule) dans T553.
-- Un code déjà versé n'est pas dupliqué ; un taux qui diffère du taux en vigueur
-- est AJOUTÉ (date du jour), l'ancien reste. @Compter = 1 : compte sans écrire.
CREATE OR ALTER PROCEDURE dbo.s1174VerserTaxesImport
    @CompanyGUID UNIQUEIDENTIFIER,
    @UserId      INT = NULL,
    @Compter     BIT = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    DECLARE @c UNIQUEIDENTIFIER = @CompanyGUID, @j DATE = CAST(GETDATE() AS DATE);
    DECLARE @Run INT = (SELECT MAX([RunId]) FROM staging.TaxeImport WHERE [CompanyGUID] = @c);
    DECLARE @Prov VARCHAR(4) = ISNULL(NULLIF(dbo.fParamS(@c, 'PROVINCE'), ''), 'QC');

    DECLARE @S TABLE (ExterneId NVARCHAR(200), Nom NVARCHAR(200), Description NVARCHAR(500), Actif BIT,
                      Genre VARCHAR(12), Usage VARCHAR(10), Composantes NVARCHAR(MAX));
    INSERT INTO @S
    SELECT t.[ExterneId], LEFT(LTRIM(RTRIM(COALESCE(NULLIF(t.[Nom], N''), t.[Code]))), 200), LEFT(t.[Description], 500),
           CASE WHEN t.[StatutSource] = 'inactive' THEN 0 ELSE 1 END,
           CASE WHEN t.[Nom] LIKE N'%Redressement%' THEN 'REDRESSEMENT'
                WHEN t.[Nom] LIKE N'%D_tax_%' OR t.[Nom] LIKE N'%z_ro%' THEN 'DETAXE'
                WHEN t.[Nom] LIKE N'%Exon_r_%' THEN 'EXONERE'
                WHEN t.[Nom] LIKE N'%Hors champ%' OR t.[Nom] LIKE N'%sans taxe%' THEN 'HORS_CHAMP'
                ELSE 'TAXABLE' END,
           CASE WHEN t.[Nom] LIKE N'%D_pense%' OR t.[Nom] LIKE N'%Repas%' OR t.[Nom] LIKE N'%repr_sentation%' THEN 'ACHAT'
                ELSE 'LES_DEUX' END,
           t.[Composantes]
      FROM staging.TaxeImport t
     WHERE t.[CompanyGUID] = @c AND t.[RunId] = @Run
       AND NULLIF(LTRIM(RTRIM(COALESCE(NULLIF(t.[Nom], N''), t.[Code]))), N'') IS NOT NULL;

    DECLARE @Cp TABLE (ExterneId NVARCHAR(200), Nom NVARCHAR(200), Ordre INT, Comp NVARCHAR(100), TypeTaxe VARCHAR(10), Taux DECIMAL(9,4));
    INSERT INTO @Cp
    SELECT s.ExterneId, s.Nom, CAST(j.[key] AS INT) + 1, LEFT(LTRIM(RTRIM(JSON_VALUE(j.[value], '$.nom'))), 100),
           CASE WHEN JSON_VALUE(j.[value], '$.nom') LIKE N'TVQ%' OR JSON_VALUE(j.[value], '$.nom') LIKE N'%QST%' THEN 'TVQ'
                WHEN JSON_VALUE(j.[value], '$.nom') LIKE N'TVH%' OR JSON_VALUE(j.[value], '$.nom') LIKE N'HST%' THEN 'TVH'
                WHEN JSON_VALUE(j.[value], '$.nom') LIKE N'TPS%' OR JSON_VALUE(j.[value], '$.nom') LIKE N'GST%' THEN 'TPS'
                WHEN JSON_VALUE(j.[value], '$.nom') LIKE N'TVP%' OR JSON_VALUE(j.[value], '$.nom') LIKE N'PST%'
                  OR JSON_VALUE(j.[value], '$.nom') LIKE N'TVD%' THEN 'TVP'
                ELSE 'AUTRE' END,
           ISNULL(TRY_CAST(REPLACE(JSON_VALUE(j.[value], '$.taux'), N',', N'.') AS DECIMAL(9,4)), 0)
      FROM @S s
     CROSS APPLY OPENJSON(CASE WHEN ISJSON(s.Composantes) = 1 THEN s.Composantes ELSE N'[]' END) j
     WHERE NULLIF(LTRIM(RTRIM(JSON_VALUE(j.[value], '$.nom'))), N'') IS NOT NULL;

    -- Codes à verser : absents de T553 (par identifiant QuickBooks, sinon par nom).
    DECLARE @Nouveaux INT = (SELECT COUNT(*) FROM @S s
                              WHERE NOT EXISTS (SELECT 1 FROM dbo.T553TaxeCode k WHERE k.[CompanyGUID] = @c
                                                  AND ((k.[Origine] = 'QBO' AND k.[SourceId] = s.ExterneId) OR k.[Nom] = s.Nom)));
    IF @Compter = 1
    BEGIN
        SELECT @Nouveaux AS NbAVerser, (SELECT COUNT(*) FROM @S) AS NbSource;
        RETURN;
    END

    BEGIN TRANSACTION;
    -- Un code de base du même nom devient le code de QuickBooks.
    UPDATE k SET k.[Origine] = 'QBO', k.[SourceId] = s.ExterneId, k.[Actif] = s.Actif,
                 k.[Description] = COALESCE(k.[Description], s.Description), k.[Modified] = GETDATE()
      FROM dbo.T553TaxeCode k JOIN @S s ON k.[Nom] = s.Nom
     WHERE k.[CompanyGUID] = @c AND (k.[SourceId] IS NULL OR k.[SourceId] <> s.ExterneId OR k.[Actif] <> s.Actif);

    INSERT INTO dbo.T553TaxeCode ([CompanyGUID], [Nom], [Description], [Usage], [Genre], [Actif], [Origine], [SourceId])
    SELECT @c, s.Nom, s.Description, s.Usage, s.Genre, s.Actif, 'QBO', s.ExterneId
      FROM @S s
     WHERE NOT EXISTS (SELECT 1 FROM dbo.T553TaxeCode k WHERE k.[CompanyGUID] = @c
                         AND ((k.[Origine] = 'QBO' AND k.[SourceId] = s.ExterneId) OR k.[Nom] = s.Nom));

    -- Composantes manquantes.
    INSERT INTO dbo.T553TaxeComposante ([CompanyGUID], [TaxeCodeId], [Ordre], [Nom], [TypeTaxe], [Organisme], [CompteVente], [CompteAchat], [PartRecuperable])
    SELECT @c, k.[Id], x.Ordre, x.Comp, x.TypeTaxe,
           CASE WHEN x.TypeTaxe = 'TVP' THEN @Prov WHEN x.TypeTaxe = 'TVH' THEN 'ARC' WHEN @Prov = 'QC' THEN 'RQ' ELSE 'ARC' END,
           CASE WHEN x.TypeTaxe IN ('TVQ', 'TVP') THEN '2210' ELSE '2200' END,
           CASE WHEN x.TypeTaxe IN ('TVQ', 'TVP') THEN '1460' ELSE '1450' END,
           CASE WHEN x.TypeTaxe = 'TVP' THEN 0 ELSE 100 END
      FROM @Cp x
      JOIN dbo.T553TaxeCode k ON k.[CompanyGUID] = @c AND ((k.[Origine] = 'QBO' AND k.[SourceId] = x.ExterneId) OR k.[Nom] = x.Nom)
     WHERE NOT EXISTS (SELECT 1 FROM dbo.T553TaxeComposante y WHERE y.[TaxeCodeId] = k.[Id] AND y.[Nom] = x.Comp);

    -- Taux : le premier reçoit sa date de départ connue ; un taux différent du taux
    -- en vigueur s'AJOUTE à la date du jour, l'ancien reste.
    INSERT INTO dbo.T553TaxeTaux ([CompanyGUID], [ComposanteId], [Taux], [DateEffective], [Note], [CreatedBy])
    SELECT @c, y.[Id], x.Taux,
           CASE WHEN NOT EXISTS (SELECT 1 FROM dbo.T553TaxeTaux z WHERE z.[ComposanteId] = y.[Id])
                THEN dbo.f1175DateDepartTaux(x.TypeTaxe, x.Taux) ELSE @j END,
           NULL,   -- T561 : aucune note sur les taux versés (aucune mention du logiciel d'origine)
           @UserId
      FROM @Cp x
      JOIN dbo.T553TaxeCode k ON k.[CompanyGUID] = @c AND ((k.[Origine] = 'QBO' AND k.[SourceId] = x.ExterneId) OR k.[Nom] = x.Nom)
      JOIN dbo.T553TaxeComposante y ON y.[TaxeCodeId] = k.[Id] AND y.[Nom] = x.Comp
     WHERE NOT EXISTS (SELECT 1 FROM dbo.T553TaxeTaux z WHERE z.[ComposanteId] = y.[Id] AND z.[Taux] = x.Taux)
       AND NOT EXISTS (SELECT 1 FROM dbo.T553TaxeTaux z WHERE z.[ComposanteId] = y.[Id] AND z.[DateEffective] = @j);
    COMMIT TRANSACTION;

    SELECT @Nouveaux AS NbVerses;
END

GO
