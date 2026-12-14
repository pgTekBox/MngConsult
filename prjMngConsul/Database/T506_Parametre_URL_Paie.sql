-- =============================================================================
-- T506 : adresse de 60secPaie, lien « Paie » du menu du portail comptable
--        (Controls/LeftMenu.ascx.vb, BuildPortailMenu). Paramètre global de
--        T0000Parameters, lu par s0000GetParameter (nom ≤ 20 caractères) :
--          URL_PAIE : adresse de production de 60secPaie
--        s0031GetOpenAPISetting liste les paramètres URL% : il se modifie dans
--        l'admin (Paramètres › Prompts OpenAI), sans redéploiement.
--        En développement, l'appSetting « UrlPaie » du Web.config local le
--        remplace (http://localhost:50960/).
-- =============================================================================
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

IF NOT EXISTS (SELECT 1 FROM dbo.T0000Parameters WHERE ParamName = 'URL_PAIE')
    INSERT INTO dbo.T0000Parameters (ParamName, [Value], Created)
    VALUES ('URL_PAIE', 'https://60sec.ca:8765/', GETDATE());
GO
