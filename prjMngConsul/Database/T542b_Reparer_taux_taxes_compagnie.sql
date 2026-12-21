-- T542b (données) : remet les taux légaux de la compagnie e24cb7f2-… que l'import du
-- 2026-12-19 avait faussés (TPS 13 % + TVQ 9,975 % dans toutes les provinces) :
-- chaque ligne de T069 reprend le taux du modèle (…0001) de même province et même date,
-- et le paramètre GST_RATE revient à 5. Approuvé par l'usager le 2026-12-21.
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
BEGIN TRANSACTION;

UPDATE r
   SET r.[TPS_Rate] = m.[TPS_Rate], r.[TVQ_Rate] = m.[TVQ_Rate]
  FROM dbo.T069TaxeRate r
  JOIN dbo.T069TaxeRate m
    ON m.[CompanyGUID] = '00000000-0000-0000-0000-000000000001'
   AND m.[StateId] = r.[StateId] AND m.[DateValide] = r.[DateValide]
 WHERE r.[CompanyGUID] = 'e24cb7f2-03d2-4931-98ce-9ab50e7c2ac6'
   AND (r.[TPS_Rate] <> m.[TPS_Rate] OR r.[TVQ_Rate] <> m.[TVQ_Rate]);

UPDATE v SET v.[fVal] = 5
  FROM dbo.T101ParamValues v
  JOIN dbo.T100ParamComptable p ON p.[Id] = v.[T100Id] AND p.[CompanyGUID] = v.[CompanyGUID]
 WHERE v.[CompanyGUID] = 'e24cb7f2-03d2-4931-98ce-9ab50e7c2ac6' AND p.[ShortName] = 'GST_RATE' AND v.[fVal] = 13;

COMMIT TRANSACTION;
GO
