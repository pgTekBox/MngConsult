-- T549 : retirer le champ METHODE_COMPTABLE (méthode comptable) de la fiche
-- entreprise, jugé inutile. Paramètre et valeurs supprimés ; f1166 ne le relie plus.
-- Les données en préparation ne sont pas touchées.
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

DELETE v FROM dbo.T101ParamValues v
  JOIN dbo.T100ParamComptable p ON p.[Id] = v.[T100Id]
 WHERE p.[ShortName] = 'METHODE_COMPTABLE';
DELETE FROM dbo.T100ParamComptable WHERE [ShortName] = 'METHODE_COMPTABLE';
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
