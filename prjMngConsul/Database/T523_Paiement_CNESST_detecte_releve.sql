-- =============================================================================
-- T523 : détection, dans le relevé bancaire (Plaid, T142), du paiement du solde
-- de la cotisation CNESST d'une année.
--
--   s1148ListRetraitsCNESSTReleve : les sorties d'argent du relevé vers la CNESST
--     (« CNESST », « CSST », « COMMISSION DES NORMES »…), datées entre @Depuis et
--     @Jusqu, pas encore reliées (ni ignorées). Tout montant : le solde réel est
--     celui de l'avis de cotisation, qui peut différer du solde estimé par l'ERP.
--     Convention Plaid : montant POSITIF = sortie.
-- =============================================================================
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

CREATE OR ALTER PROCEDURE dbo.s1148ListRetraitsCNESSTReleve
    @CompanyGUID UNIQUEIDENTIFIER,
    @Depuis      DATE,
    @Jusqu       DATE
AS
BEGIN
    SET NOCOUNT ON;
    SELECT t.Id, t.DateMouvement, t.Description, t.Reference, t.Montant
      FROM dbo.T142ReleveBancaire t
     WHERE t.CompanyGUID = @CompanyGUID
       AND t.Montant > 0
       AND t.DateMouvement BETWEEN @Depuis AND @Jusqu
       AND ISNULL(t.Statut, '') NOT IN ('Ignoré', 'Ignore')
       AND dbo.fReleveRelie(t.Id) < 0.005
       AND (UPPER(t.Description) LIKE '%CNESST%' OR UPPER(t.Description) LIKE '%CSST%'
            OR UPPER(t.Description) LIKE '%COMMISSION DES NORMES%' OR UPPER(t.Description) LIKE '%SANTE ET DE LA SECURITE DU TRAVAIL%'
            OR UPPER(t.Description) LIKE '%SANTÉ ET DE LA SÉCURITÉ DU TRAVAIL%')
     ORDER BY t.DateMouvement, t.Id;
END
GO
