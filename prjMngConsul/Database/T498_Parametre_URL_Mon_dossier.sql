-- =============================================================================
-- T498 : adresse de « Mon dossier pour les entreprises » (Revenu Québec), lien de la
--        boîte « Confirmer la remise » de wbfRapportTaxe. Paramètre global de
--        T0000Parameters (lu par s0000GetParameter, nom ≤ 20 caractères) :
--          URL_RQ_DOSSIER_FR  : page française (fr, es)
--          URL_RQ_DOSSIER_EN  : page anglaise (en)
--        s0031GetOpenAPISetting liste aussi les paramètres URL% : ils se modifient
--        dans l'admin (Paramètres › Prompts OpenAI), sans redéploiement.
-- =============================================================================
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

IF NOT EXISTS (SELECT 1 FROM dbo.T0000Parameters WHERE ParamName = 'URL_RQ_DOSSIER_FR')
    INSERT INTO dbo.T0000Parameters (ParamName, [Value], Created)
    VALUES ('URL_RQ_DOSSIER_FR', 'https://www.revenuquebec.ca/fr/entreprises/mon-dossier-pour-les-entreprises/', GETDATE());
IF NOT EXISTS (SELECT 1 FROM dbo.T0000Parameters WHERE ParamName = 'URL_RQ_DOSSIER_EN')
    INSERT INTO dbo.T0000Parameters (ParamName, [Value], Created)
    VALUES ('URL_RQ_DOSSIER_EN', 'https://www.revenuquebec.ca/en/businesses/my-account-for-businesses/', GETDATE());
GO

CREATE OR ALTER PROCEDURE [dbo].[s0031GetOpenAPISetting] AS
SELECT Id, COALESCE([ParamName], '') ParamName
  FROM [dbo].[T0000Parameters]
 WHERE ParamName LIKE 'PROMPT%' OR ParamName LIKE 'URL%';   -- T498 : les adresses aussi
GO
