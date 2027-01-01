-- =============================================================================
-- T580 : la date de début de l'importation et le début d'exercice séparés
--
-- Demande du 2027-01-01 :
--   · à l'import, le champ devient « Date de début de l'importation » (au plus
--     2 ans en arrière) ; la case « Prendre la date de début d'exercice de
--     QuickBooks » est retirée ;
--   · pendant l'importation, le début d'exercice est lu chez la source (le 1er
--     de son mois de début d'exercice : juin → 1er juin) et inscrit dans les
--     paramètres FISCAL_YEAR_START / FISCAL_YEAR_END.
--
--   s1034SaveDebutExercice @CompanyGUID, @DebutExercice, @UserId
--     → T407 seulement (la date de début de l'importation)
--   s1198SaveExerciceSource @CompanyGUID, @DebutExercice, @UserId
--     → paramètres FISCAL_YEAR_START / FISCAL_YEAR_END (clonés du modèle au besoin)
-- =============================================================================
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ── s1034 : la date de début de l'importation (T407), rien d'autre ──────────
CREATE OR ALTER PROCEDURE [dbo].[s1034SaveDebutExercice]
    @CompanyGUID   UNIQUEIDENTIFIER,
    @DebutExercice DATE,
    @UserId        INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    IF @CompanyGUID IS NULL OR @DebutExercice IS NULL
        THROW 50411, 'Compagnie et date de début de l''importation obligatoires.', 1;

    MERGE dbo.T407DebutExerciceImport AS c
    USING (SELECT @CompanyGUID AS CompanyGUID) AS s ON c.[CompanyGUID] = s.CompanyGUID
    WHEN MATCHED THEN
        UPDATE SET [DebutExercice] = @DebutExercice, [ModifieLe] = GETDATE(), [ModifiePar] = @UserId
    WHEN NOT MATCHED THEN
        INSERT ([CompanyGUID], [DebutExercice], [ModifiePar]) VALUES (@CompanyGUID, @DebutExercice, @UserId);
END
GO

-- ── s1198 : le début d'exercice de la source, inscrit dans les paramètres ───
CREATE OR ALTER PROCEDURE [dbo].[s1198SaveExerciceSource]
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
    IF @CompanyGUID = @Modele RETURN;

    BEGIN TRANSACTION;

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

    COMMIT TRANSACTION;
END
GO
