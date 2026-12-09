-- =============================================================================
-- T485 : courriels de TEST pour les clients des dossiers du cabinet (approuvé le 2026-12-09)
--   Pour tester les relances de factures sans écrire aux vrais clients :
--     - adresses des fiches CLIENTS (T050Party.Type = 1 → T054PartyAddress.Email)
--     - courriel inscrit sur les FACTURES CLIENTS (T060Document.DocumentTypeId = 1)
--   des compagnies confiées à un cabinet (T334CabinetDossier) → client@60sec.ca.
--   Sauvegarde avant changement dans T485CourrielSauvegarde (pour tout remettre :
--   voir le bloc RESTAURER en bas, à exécuter à la main).
-- =============================================================================
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO

IF OBJECT_ID('dbo.T485CourrielSauvegarde', 'U') IS NULL
    CREATE TABLE dbo.T485CourrielSauvegarde (
        Id          INT IDENTITY(1, 1) NOT NULL CONSTRAINT PK_T485 PRIMARY KEY,
        Source      VARCHAR(10)      NOT NULL,   -- 'T054' | 'T060'
        RowId       INT              NOT NULL,
        CompanyGUID UNIQUEIDENTIFIER NOT NULL,
        EmailAvant  NVARCHAR(400)    NULL,
        ChangeLe    DATETIME         NOT NULL CONSTRAINT DF_T485_Le DEFAULT (GETDATE())
    );
GO

DECLARE @test NVARCHAR(100) = N'client@60sec.ca';

BEGIN TRANSACTION;

-- Fiches clients
INSERT INTO dbo.T485CourrielSauvegarde (Source, RowId, CompanyGUID, EmailAvant)
SELECT 'T054', a.Id, p.CompanyGUID, a.Email
FROM dbo.T054PartyAddress a
JOIN dbo.T050Party p ON p.Id = a.PartyId
WHERE p.Type = 1
  AND p.CompanyGUID IN (SELECT DISTINCT CompanyGUID FROM dbo.T334CabinetDossier)
  AND NULLIF(LTRIM(RTRIM(a.Email)), N'') IS NOT NULL
  AND a.Email <> @test
  AND NOT EXISTS (SELECT 1 FROM dbo.T485CourrielSauvegarde s WHERE s.Source = 'T054' AND s.RowId = a.Id);

UPDATE a SET Email = @test
FROM dbo.T054PartyAddress a
JOIN dbo.T050Party p ON p.Id = a.PartyId
WHERE p.Type = 1
  AND p.CompanyGUID IN (SELECT DISTINCT CompanyGUID FROM dbo.T334CabinetDossier)
  AND NULLIF(LTRIM(RTRIM(a.Email)), N'') IS NOT NULL
  AND a.Email <> @test;

-- Factures clients
INSERT INTO dbo.T485CourrielSauvegarde (Source, RowId, CompanyGUID, EmailAvant)
SELECT 'T060', d.Id, d.CompanyGUID, d.Email
FROM dbo.T060Document d
WHERE d.DocumentTypeId = 1
  AND d.CompanyGUID IN (SELECT DISTINCT CompanyGUID FROM dbo.T334CabinetDossier)
  AND NULLIF(LTRIM(RTRIM(d.Email)), N'') IS NOT NULL
  AND d.Email <> @test
  AND NOT EXISTS (SELECT 1 FROM dbo.T485CourrielSauvegarde s WHERE s.Source = 'T060' AND s.RowId = d.Id);

UPDATE d SET Email = @test
FROM dbo.T060Document d
WHERE d.DocumentTypeId = 1
  AND d.CompanyGUID IN (SELECT DISTINCT CompanyGUID FROM dbo.T334CabinetDossier)
  AND NULLIF(LTRIM(RTRIM(d.Email)), N'') IS NOT NULL
  AND d.Email <> @test;

COMMIT TRANSACTION;
GO

-- -----------------------------------------------------------------------------
-- RESTAURER (à la main, seulement si on veut remettre les vraies adresses) :
--   UPDATE a SET Email = s.EmailAvant FROM dbo.T054PartyAddress a
--     JOIN dbo.T485CourrielSauvegarde s ON s.Source = 'T054' AND s.RowId = a.Id;
--   UPDATE d SET Email = s.EmailAvant FROM dbo.T060Document d
--     JOIN dbo.T485CourrielSauvegarde s ON s.Source = 'T060' AND s.RowId = d.Id;
-- -----------------------------------------------------------------------------
