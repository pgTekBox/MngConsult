-- =============================================================================
-- T524 : le relevé bancaire repère les paiements au gouvernement.
--
--   fOrganismeGouvReleve(@Description) : 'RQ' (Revenu Québec), 'ARC' (Agence du
--     revenu du Canada / Receveur général), 'CNESST' ou NULL, d'après la
--     description de la ligne du relevé (mêmes motifs que s1145 et s1148).
--   s1149ListPaiementsGouvReleve : les sorties d'argent du relevé (Plaid, T142,
--     montant POSITIF = sortie) de la compagnie qui vont au gouvernement et ne sont
--     pas encore rapprochées (ni ignorées), avec, quand le montant égale le total à
--     remettre d'un rapport de taxe non remis dont la période est terminée, la fin
--     de cette période (pour ouvrir ce rapport).
-- =============================================================================
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

CREATE OR ALTER FUNCTION dbo.fOrganismeGouvReleve (@Description VARCHAR(500))
RETURNS VARCHAR(10)
WITH INLINE = OFF   -- l’inlining des UDF scalaires tronquait le résultat à la longueur du 1er RETURN
AS
BEGIN
    DECLARE @d VARCHAR(500) = ' ' + UPPER(ISNULL(@Description, '')) + ' ';
    DECLARE @r VARCHAR(10) = NULL;
    IF @d LIKE '%CNESST%' OR @d LIKE '%CSST%' OR @d LIKE '%COMMISSION DES NORMES%'
       OR @d LIKE '%SANTE ET DE LA SECURITE DU TRAVAIL%' OR @d LIKE '%SANTÉ ET DE LA SÉCURITÉ DU TRAVAIL%'
        SET @r = 'CNESST';
    ELSE IF @d LIKE '%REVENU QU%' OR @d LIKE '%REVENUQU%' OR @d LIKE '%MINISTRE DU REVENU%' OR @d LIKE '%MRQ%'
        SET @r = 'RQ';
    ELSE IF @d LIKE '%RECEIVER GEN%' OR @d LIKE '%RECEVEUR G%' OR @d LIKE '%CANADA REVENUE%' OR @d LIKE '%AGENCE DU REVENU%'
       OR @d LIKE '%GOVT CANADA%' OR @d LIKE '%GOUV%CANADA%' OR @d LIKE '% ARC %' OR @d LIKE '% CRA %'
        SET @r = 'ARC';
    RETURN @r;
END
GO

CREATE OR ALTER PROCEDURE dbo.s1149ListPaiementsGouvReleve
    @CompanyGUID UNIQUEIDENTIFIER
AS
BEGIN
    SET NOCOUNT ON;
    SELECT x.Id, x.Organisme, x.DateMouvement,
           (SELECT TOP 1 r.FinPeriode
              FROM dbo.T070RapportTaxe r
             WHERE r.CompanyGUID = @CompanyGUID
               AND x.Organisme IN ('RQ', 'ARC')
               AND ISNULL(r.Statut, '') NOT IN ('PAYE', 'FINALISE')
               AND r.FinPeriode <= x.DateMouvement
               AND (ABS(ISNULL(r.TPS_Nette, 0) + ISNULL(r.TVQ_Nette, 0) - x.Montant) <= 0.01
                    OR ABS(ISNULL(r.TPS_Nette, 0) - x.Montant) <= 0.01
                    OR ABS(ISNULL(r.TVQ_Nette, 0) - x.Montant) <= 0.01)
             ORDER BY r.FinPeriode DESC) AS RapportFin
      FROM (SELECT t.Id, t.DateMouvement, t.Montant, dbo.fOrganismeGouvReleve(t.Description) AS Organisme
              FROM dbo.T142ReleveBancaire t
             WHERE t.CompanyGUID = @CompanyGUID
               AND t.Montant > 0
               AND ISNULL(t.Statut, '') NOT IN ('Ignoré', 'Ignore')
               AND dbo.fReleveRelie(t.Id) < 0.005) x
     WHERE x.Organisme IS NOT NULL;
END
GO
