-- =============================================================================
-- T499 : adresse de connexion de l'Agence du revenu du Canada (Mon dossier
--        d'entreprise), lien de la remise des retenues à la source (DAS) du
--        tableau de bord, avec celle de Revenu Québec (URL_RQ_DOSSIER_*, T498).
--        Paramètre global de T0000Parameters (s0000GetParameter), modifiable dans
--        l'admin (s0031 liste les URL%) :
--          URL_ARC_DOSSIER_FR : page française (fr, es)
--          URL_ARC_DOSSIER_EN : page anglaise (en)
-- =============================================================================
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

IF NOT EXISTS (SELECT 1 FROM dbo.T0000Parameters WHERE ParamName = 'URL_ARC_DOSSIER_FR')
    INSERT INTO dbo.T0000Parameters (ParamName, [Value], Created)
    VALUES ('URL_ARC_DOSSIER_FR', 'https://www.canada.ca/fr/agence-revenu/services/services-electroniques/services-ouverture-session-arc.html', GETDATE());
IF NOT EXISTS (SELECT 1 FROM dbo.T0000Parameters WHERE ParamName = 'URL_ARC_DOSSIER_EN')
    INSERT INTO dbo.T0000Parameters (ParamName, [Value], Created)
    VALUES ('URL_ARC_DOSSIER_EN', 'https://www.canada.ca/en/revenue-agency/services/e-services/cra-login-services.html', GETDATE());
GO
