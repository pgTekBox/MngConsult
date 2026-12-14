-- =============================================================================
-- T508 : adresse de 60Sec (l'ERP), lien « Retour à 60Sec » de l'en-tête de
--        60secPaie (Site.Master). Paramètre global de T0000Parameters, lu par
--        s0000GetParameter (nom ≤ 20 caractères) :
--          URL_ERP : adresse de production de l'ERP
--        Le lien vise {URL_ERP}Default.aspx (la racine est la page de présentation) :
--        portail du comptable, tableau de bord de la compagnie, ou connexion.
--        s0031GetOpenAPISetting liste les paramètres URL% : il se modifie dans
--        l'admin, sans redéploiement. En développement, l'appSetting « UrlErp »
--        du Web.config de la paie le remplace (retiré par Web.Release.config).
-- =============================================================================
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

IF NOT EXISTS (SELECT 1 FROM dbo.T0000Parameters WHERE ParamName = 'URL_ERP')
    INSERT INTO dbo.T0000Parameters (ParamName, [Value], Created)
    VALUES ('URL_ERP', 'https://60sec.ca/', GETDATE());
GO
