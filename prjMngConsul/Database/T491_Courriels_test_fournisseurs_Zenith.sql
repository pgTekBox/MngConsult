-- =============================================================================
-- T491 : courriels de TEST pour les FOURNISSEURS de CLINIQUE ZÉNITH (demandé le 2026-12-09)
--   Pour tester le courriel de paiement aux fournisseurs sans écrire aux vrais :
--     - adresses des fiches FOURNISSEURS (T050Party.Type = 2 → T054PartyAddress.Email)
--     - courriel inscrit sur les FACTURES FOURNISSEURS (T060Document.DocumentTypeId = 2)
--   de la compagnie d4d4d4d4-0000-4000-8000-000000000004 → fournisseur@60sec.ca.
--   Seules les adresses déjà remplies changent (les vides restent vides).
--   Sauvegarde avant changement dans T485CourrielSauvegarde (même table que T485) ;
--   pour tout remettre : bloc RESTAURER en bas, à exécuter à la main.
-- =============================================================================
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO

DECLARE @test NVARCHAR(100) = N'fournisseur@60sec.ca';
DECLARE @z UNIQUEIDENTIFIER = 'd4d4d4d4-0000-4000-8000-000000000004';

BEGIN TRANSACTION;

-- Fiches fournisseurs
INSERT INTO dbo.T485CourrielSauvegarde (Source, RowId, CompanyGUID, EmailAvant)
SELECT 'T054', a.Id, p.CompanyGUID, a.Email
FROM dbo.T054PartyAddress a
JOIN dbo.T050Party p ON p.Id = a.PartyId
WHERE p.Type = 2
  AND p.CompanyGUID = @z
  AND NULLIF(LTRIM(RTRIM(a.Email)), N'') IS NOT NULL
  AND a.Email <> @test
  AND NOT EXISTS (SELECT 1 FROM dbo.T485CourrielSauvegarde s WHERE s.Source = 'T054' AND s.RowId = a.Id);

UPDATE a SET Email = @test
FROM dbo.T054PartyAddress a
JOIN dbo.T050Party p ON p.Id = a.PartyId
WHERE p.Type = 2
  AND p.CompanyGUID = @z
  AND NULLIF(LTRIM(RTRIM(a.Email)), N'') IS NOT NULL
  AND a.Email <> @test;

-- Factures fournisseurs
INSERT INTO dbo.T485CourrielSauvegarde (Source, RowId, CompanyGUID, EmailAvant)
SELECT 'T060', d.Id, d.CompanyGUID, d.Email
FROM dbo.T060Document d
WHERE d.DocumentTypeId = 2
  AND d.CompanyGUID = @z
  AND NULLIF(LTRIM(RTRIM(d.Email)), N'') IS NOT NULL
  AND d.Email <> @test
  AND NOT EXISTS (SELECT 1 FROM dbo.T485CourrielSauvegarde s WHERE s.Source = 'T060' AND s.RowId = d.Id);

UPDATE d SET Email = @test
FROM dbo.T060Document d
WHERE d.DocumentTypeId = 2
  AND d.CompanyGUID = @z
  AND NULLIF(LTRIM(RTRIM(d.Email)), N'') IS NOT NULL
  AND d.Email <> @test;

COMMIT TRANSACTION;
GO

-- -----------------------------------------------------------------------------
-- RESTAURER les fournisseurs de Zénith (à la main) :
--   UPDATE a SET Email = s.EmailAvant FROM dbo.T054PartyAddress a
--     JOIN dbo.T485CourrielSauvegarde s ON s.Source = 'T054' AND s.RowId = a.Id
--     JOIN dbo.T050Party p ON p.Id = a.PartyId AND p.Type = 2
--    WHERE s.CompanyGUID = 'd4d4d4d4-0000-4000-8000-000000000004';
--   UPDATE d SET Email = s.EmailAvant FROM dbo.T060Document d
--     JOIN dbo.T485CourrielSauvegarde s ON s.Source = 'T060' AND s.RowId = d.Id
--    WHERE d.DocumentTypeId = 2 AND s.CompanyGUID = 'd4d4d4d4-0000-4000-8000-000000000004';
-- -----------------------------------------------------------------------------
