-- =============================================================================
-- T478 : suppression définitive du paramètre PDF_TEMPLATE (« Nom du modèle PDF »)
--   Approuvée par l'usager le 2026-12-08. Texte libre jamais utilisé par les PDF
--   (masqué par T477, remplacé par INV_MODELE / SOUM_MODELE de T475).
--   Toutes les compagnies, compagnie modèle comprise (sinon s0150 le recrée).
--   Valeurs vérifiées avant : vides ou « Le model PDF » (aucune donnée réelle).
-- =============================================================================
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO

SET XACT_ABORT ON;
BEGIN TRAN;

DELETE v
FROM dbo.T101ParamValues v
JOIN dbo.T100ParamComptable t ON t.Id = v.T100Id
WHERE t.ShortName = 'PDF_TEMPLATE';

DELETE dbo.T100ParamComptable WHERE ShortName = 'PDF_TEMPLATE';

DELETE dbo.T102ParamI18n WHERE ShortName = 'PDF_TEMPLATE';

COMMIT;
GO
