-- T550 : « Taxes à la vente activées » (TAXES_VENTE_ACTIVES) devient une liste
-- Oui / Non dans Paramètres › Entreprise : type BOOL (iVal 1/0), comme les autres
-- choix Oui/Non. La valeur texte actuelle (Oui/Non) est convertie.
-- f1166 rend Oui/Non pour un BOOL ; s1166 inscrit un BOOL depuis la source
-- (True/False). Les données en préparation ne sont pas touchées.
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

UPDATE v SET v.[iVal] = CASE WHEN v.[sVal] IN (N'Oui', N'True', N'true', N'1') THEN 1 ELSE 0 END, v.[sVal] = NULL
  FROM dbo.T101ParamValues v
  JOIN dbo.T100ParamComptable p ON p.[Id] = v.[T100Id]
 WHERE p.[ShortName] = 'TAXES_VENTE_ACTIVES' AND p.[ParamType] = 'STRING';
UPDATE dbo.T100ParamComptable SET [ParamType] = 'BOOL' WHERE [ShortName] = 'TAXES_VENTE_ACTIVES';
GO

CREATE OR ALTER FUNCTION dbo.f1166ChampSocieteImport (@CompanyGUID UNIQUEIDENTIFIER)
RETURNS TABLE
AS
RETURN
    SELECT s.[Id], s.[Ordre], s.[Libelle], s.[ValeurSource], m.ShortName,
           p.[Id] AS T100Id, ISNULL(p.[ParamType], pm.[ParamType]) AS ParamType,
           NULLIF(LTRIM(RTRIM(CASE ISNULL(p.[ParamType], pm.[ParamType])
                                   WHEN 'DATE' THEN CONVERT(NVARCHAR(10), v.[dVal], 23)
                                   WHEN 'INT'  THEN CONVERT(NVARCHAR(30), v.[iVal])
                                   WHEN 'BOOL' THEN CASE v.[iVal] WHEN 1 THEN N'Oui' WHEN 0 THEN N'Non' END
                                   ELSE v.[sVal] END)), N'') AS ValeurIci
      FROM staging.SocieteImport s
     CROSS APPLY (SELECT COALESCE(NULLIF(LTRIM(RTRIM(s.[Champ])), N''),
                    CASE WHEN s.[Libelle] LIKE N'Courriel%'                  THEN 'EMAIL'
                         WHEN s.[Libelle] LIKE N'Devise%'                    THEN 'DEVISE'
                         WHEN s.[Libelle] LIKE N'D_but des livres%'          THEN 'DEBUT_LIVRES'
                         WHEN s.[Libelle] LIKE N'Cl_ture des livres%'        THEN 'CLOTURE_LIVRES'
                         WHEN s.[Libelle] LIKE N'Taxes _ la vente%'          THEN 'TAXES_VENTE_ACTIVES'
                    END) AS ShortName) m
      LEFT JOIN dbo.T100ParamComptable p  ON p.[CompanyGUID] = @CompanyGUID AND p.[ShortName] = m.ShortName
      LEFT JOIN dbo.T100ParamComptable pm ON pm.[CompanyGUID] = '00000000-0000-0000-0000-000000000001' AND pm.[ShortName] = m.ShortName
      LEFT JOIN dbo.T101ParamValues v     ON v.[T100Id] = p.[Id] AND v.[CompanyGUID] = @CompanyGUID
     WHERE s.[CompanyGUID] = @CompanyGUID;
GO

CREATE OR ALTER PROCEDURE dbo.s1166InscrireSocieteImport
    @CompanyGUID UNIQUEIDENTIFIER,
    @UserId      INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    DECLARE @c UNIQUEIDENTIFIER = @CompanyGUID;
    IF @c IS NULL THROW 50372, 'Aucune compagnie : refus d''inscrire la fiche d''entreprise.', 1;

    BEGIN TRANSACTION;

    -- Le paramètre manque à la compagnie : il vient du modèle.
    INSERT INTO dbo.T100ParamComptable ([Created], [ShortName], [Name], [ParamType], [Categorie], [Ordre], [CompanyGUID])
    SELECT GETDATE(), pm.[ShortName], pm.[Name], pm.[ParamType], pm.[Categorie], pm.[Ordre], @c
      FROM dbo.T100ParamComptable pm
     WHERE pm.[CompanyGUID] = '00000000-0000-0000-0000-000000000001'
       AND pm.[ShortName] IN (SELECT f.ShortName FROM dbo.f1166ChampSocieteImport(@c) f WHERE f.T100Id IS NULL AND f.ShortName IS NOT NULL AND f.[ValeurSource] IS NOT NULL)
       AND NOT EXISTS (SELECT 1 FROM dbo.T100ParamComptable p WHERE p.[CompanyGUID] = @c AND p.[ShortName] = pm.[ShortName]);

    DECLARE @a TABLE (T100Id INT PRIMARY KEY, Genre VARCHAR(20), Valeur NVARCHAR(500));
    INSERT INTO @a (T100Id, Genre, Valeur)
    SELECT f.T100Id, MAX(f.ParamType),
           MAX(CASE WHEN f.ShortName = 'TAXES_VENTE_ACTIVES' AND f.[ValeurSource] IN (N'True', N'true', N'1') THEN N'Oui'
                    WHEN f.ShortName = 'TAXES_VENTE_ACTIVES' AND f.[ValeurSource] IN (N'False', N'false', N'0') THEN N'Non'
                    ELSE LTRIM(RTRIM(f.[ValeurSource])) END)
      FROM dbo.f1166ChampSocieteImport(@c) f
     WHERE f.T100Id IS NOT NULL AND NULLIF(LTRIM(RTRIM(f.[ValeurSource])), N'') IS NOT NULL
       AND f.ParamType IN ('STRING', 'TEXT', 'DATE', 'BOOL')
       AND (f.ParamType <> 'DATE' OR TRY_CONVERT(DATE, f.[ValeurSource]) IS NOT NULL)
       AND (f.ParamType <> 'BOOL' OR f.[ValeurSource] IN (N'True', N'true', N'1', N'False', N'false', N'0', N'Oui', N'Non'))
     GROUP BY f.T100Id;

    UPDATE v
       SET v.[sVal] = CASE WHEN a.Genre IN ('DATE', 'BOOL') THEN v.[sVal] ELSE a.Valeur END,
           v.[dVal] = CASE WHEN a.Genre = 'DATE' THEN TRY_CONVERT(DATE, a.Valeur) ELSE v.[dVal] END,
           v.[iVal] = CASE WHEN a.Genre = 'BOOL' THEN CASE WHEN a.Valeur IN (N'Oui', N'True', N'true', N'1') THEN 1 ELSE 0 END ELSE v.[iVal] END
      FROM dbo.T101ParamValues v
      JOIN @a a ON a.T100Id = v.[T100Id]
     WHERE v.[CompanyGUID] = @c;

    INSERT INTO dbo.T101ParamValues ([T100Id], [CompanyGUID], [sVal], [dVal], [iVal])
    SELECT a.T100Id, @c,
           CASE WHEN a.Genre IN ('DATE', 'BOOL') THEN NULL ELSE a.Valeur END,
           CASE WHEN a.Genre = 'DATE' THEN TRY_CONVERT(DATE, a.Valeur) END,
           CASE WHEN a.Genre = 'BOOL' THEN CASE WHEN a.Valeur IN (N'Oui', N'True', N'true', N'1') THEN 1 ELSE 0 END END
      FROM @a a
     WHERE NOT EXISTS (SELECT 1 FROM dbo.T101ParamValues v WHERE v.[T100Id] = a.T100Id AND v.[CompanyGUID] = @c);

    COMMIT TRANSACTION;

    SELECT (SELECT COUNT(*) FROM @a) AS NbInscrits;
END
GO
