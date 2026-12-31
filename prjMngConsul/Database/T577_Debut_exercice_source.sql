-- =============================================================================
-- T577 : la date de début d'exercice prise dans QuickBooks, et inscrite dans les
--        paramètres de la compagnie
--
-- Demande du 2026-12-31 :
--   · à l'import, une case « Prendre la date de début d'exercice de QuickBooks »
--     (le 1er du mois de début d'exercice de la source) ;
--   · la date de début est inscrite dans les paramètres : nouveau paramètre
--     FISCAL_YEAR_START (Entreprise, DATE), et FISCAL_YEAR_END suit ;
--   · carte 4 : les documents datés entre le début de la reprise et le début de
--     l'exercice ouvert dans 60secondes n'ont aucune période. s1197 les compte
--     pour proposer de corriger la date de début (sans toucher à QuickBooks).
--
--   s1034SaveDebutExercice @CompanyGUID, @DebutExercice, @UserId
--     → T407 + paramètres FISCAL_YEAR_START / FISCAL_YEAR_END
--   s1197GetCorrectionExercice @CompanyGUID
--     → DebutImport, DebutOuvert, NbAvantOuvert
-- =============================================================================
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ── Le paramètre dans la compagnie modèle (les autres le reçoivent par s0150) ──
DECLARE @Modele UNIQUEIDENTIFIER = '00000000-0000-0000-0000-000000000001';
IF NOT EXISTS (SELECT 1 FROM dbo.T100ParamComptable WHERE CompanyGUID = @Modele AND ShortName = 'FISCAL_YEAR_START')
    INSERT INTO dbo.T100ParamComptable (Created, ShortName, Name, ParamType, Categorie, Ordre, CompanyGUID)
    VALUES (GETDATE(), 'FISCAL_YEAR_START', N'Date de début d''année fiscale', 'DATE', 'ENTREPRISE', 110, @Modele);
INSERT INTO dbo.T101ParamValues (T100Id, CompanyGUID)
SELECT p.Id, @Modele FROM dbo.T100ParamComptable p
 WHERE p.CompanyGUID = @Modele AND p.ShortName = 'FISCAL_YEAR_START'
   AND NOT EXISTS (SELECT 1 FROM dbo.T101ParamValues v WHERE v.T100Id = p.Id AND v.CompanyGUID = @Modele);

MERGE dbo.T102ParamI18n AS c
USING (SELECT 'FISCAL_YEAR_START' AS ShortName, N'Date de début d''année fiscale' AS NameFr,
              N'Fiscal year start date' AS NameEn, N'Fecha de inicio del ejercicio fiscal' AS NameEs) AS s
   ON c.ShortName = s.ShortName
WHEN MATCHED THEN UPDATE SET NameFr = s.NameFr, NameEn = s.NameEn, NameEs = s.NameEs
WHEN NOT MATCHED THEN INSERT (ShortName, NameFr, NameEn, NameEs) VALUES (s.ShortName, s.NameFr, s.NameEn, s.NameEs);
GO

-- ── s1034 : la date de début mémorisée pour l'import ET dans les paramètres ──
CREATE OR ALTER PROCEDURE [dbo].[s1034SaveDebutExercice]
    @CompanyGUID   UNIQUEIDENTIFIER,
    @DebutExercice DATE,
    @UserId        INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    IF @CompanyGUID IS NULL OR @DebutExercice IS NULL
        THROW 50411, 'Compagnie et date de début de l''exercice obligatoires.', 1;

    DECLARE @Modele UNIQUEIDENTIFIER = '00000000-0000-0000-0000-000000000001';

    BEGIN TRANSACTION;

    MERGE dbo.T407DebutExerciceImport AS c
    USING (SELECT @CompanyGUID AS CompanyGUID) AS s ON c.[CompanyGUID] = s.CompanyGUID
    WHEN MATCHED THEN
        UPDATE SET [DebutExercice] = @DebutExercice, [ModifieLe] = GETDATE(), [ModifiePar] = @UserId
    WHEN NOT MATCHED THEN
        INSERT ([CompanyGUID], [DebutExercice], [ModifiePar]) VALUES (@CompanyGUID, @DebutExercice, @UserId);

    -- T577 : les paramètres de la compagnie (début et fin d'année fiscale),
    -- clonés du modèle s'ils manquent encore.
    IF @CompanyGUID <> @Modele
    BEGIN
        INSERT INTO dbo.T100ParamComptable (Created, ShortName, Name, ParamType, Categorie, Ordre, CompanyGUID)
        SELECT GETDATE(), m.ShortName, m.Name, m.ParamType, m.Categorie, m.Ordre, @CompanyGUID
          FROM dbo.T100ParamComptable m
         WHERE m.CompanyGUID = @Modele AND m.ShortName IN ('FISCAL_YEAR_START', 'FISCAL_YEAR_END')
           AND NOT EXISTS (SELECT 1 FROM dbo.T100ParamComptable c
                            WHERE c.CompanyGUID = @CompanyGUID AND c.ShortName = m.ShortName);

        INSERT INTO dbo.T101ParamValues (T100Id, CompanyGUID)
        SELECT c.Id, @CompanyGUID
          FROM dbo.T100ParamComptable c
         WHERE c.CompanyGUID = @CompanyGUID AND c.ShortName IN ('FISCAL_YEAR_START', 'FISCAL_YEAR_END')
           AND NOT EXISTS (SELECT 1 FROM dbo.T101ParamValues v WHERE v.T100Id = c.Id AND v.CompanyGUID = @CompanyGUID);

        UPDATE v
           SET v.[dVal] = CASE p.[ShortName] WHEN 'FISCAL_YEAR_START' THEN CAST(@DebutExercice AS DATETIME)
                               ELSE CAST(DATEADD(DAY, -1, DATEADD(YEAR, 1, @DebutExercice)) AS DATETIME) END,
               v.[sVal] = NULL
          FROM dbo.T101ParamValues v
          JOIN dbo.T100ParamComptable p ON p.[Id] = v.[T100Id] AND p.[CompanyGUID] = v.[CompanyGUID]
         WHERE v.[CompanyGUID] = @CompanyGUID AND p.[ShortName] IN ('FISCAL_YEAR_START', 'FISCAL_YEAR_END');
    END

    COMMIT TRANSACTION;
END
GO

-- ── s1197 : les documents de la reprise qu'aucun exercice ouvert ne couvre ──
-- Datés entre le début de la reprise (T407) et le début du premier exercice
-- ouvert dans 60secondes (T111) : aucune période ne les reçoit. Le tableau
-- propose alors de prendre le bon début d'exercice et de refaire l'import.
CREATE OR ALTER PROCEDURE [dbo].[s1197GetCorrectionExercice]
    @CompanyGUID UNIQUEIDENTIFIER
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @Debut DATE = (SELECT CAST(x.[DebutExercice] AS DATE) FROM dbo.T407DebutExerciceImport x
                            WHERE x.[CompanyGUID] = @CompanyGUID);
    DECLARE @Ouvert DATE = (SELECT MIN(CAST(e.[date_debut] AS DATE)) FROM dbo.T111Exercices e
                             WHERE e.[CompanyGUID] = @CompanyGUID AND e.[statut] = 'OUVERT');

    SELECT @Debut AS DebutImport, @Ouvert AS DebutOuvert,
           CASE WHEN @Debut IS NULL OR @Ouvert IS NULL OR @Ouvert <= @Debut THEN 0 ELSE
               (SELECT COUNT(DISTINCT t.[Id])
                  FROM staging.DocumentImport di
                  JOIN dbo.T060Document t ON t.[Id] = di.[DocumentId] AND t.[CompanyGUID] = @CompanyGUID
                 WHERE di.[CompanyGUID] = @CompanyGUID
                   AND ISNULL(t.[ComptabilisationStatus], '') <> 'COMPTABILISE'
                   AND t.[DocumentTypeId] IN (1, 2, 3, 4, 5, 6)
                   AND CAST(t.[DocumentDate] AS DATE) >= @Debut
                   AND CAST(t.[DocumentDate] AS DATE) < @Ouvert) END AS NbAvantOuvert;
END
GO
