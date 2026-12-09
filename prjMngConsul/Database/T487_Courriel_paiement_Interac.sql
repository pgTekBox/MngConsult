-- =============================================================================
-- T487 : courriel à afficher dans le bloc « Payer par virement Interac » du courriel
--        de relance (RappelFacture.ashx).
-- s1110GetCourrielInterac(@CompanyGUID) : l'adresse d'envoi de la compagnie
--   (paramètre MAIL_FROM_EMAIL), vérifiée ou non. Le Reply-To, lui, reste réservé
--   à l'adresse vérifiée (s0694) ; ici il s'agit seulement d'un texte affiché.
-- =============================================================================
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

CREATE OR ALTER PROCEDURE dbo.s1110GetCourrielInterac
    @CompanyGUID UNIQUEIDENTIFIER
AS
BEGIN
    SET NOCOUNT ON;
    SELECT NULLIF(LTRIM(RTRIM(dbo.fParamS(@CompanyGUID, 'MAIL_FROM_EMAIL'))), '') AS Courriel;
END
GO
