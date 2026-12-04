-- =============================================================================
-- T452 : contrôle de la reprise (ImportationDonnees.aspx, étape 7) — dans la
--        source elle-même, la balance de vérification face au solde de chaque
--        compte du plan comptable (deux rapports de QuickBooks).
--
--   s1084ControleReprisePlanBalance @CompanyGUID, @DateFin
--     RS0 : un compte par ligne (plan et balance rapprochés comme s0771 :
--           numéro d'abord, sinon nom), soldes nets au débit :
--           Compte, Nom, TypeNormalise, SoldePlan, SoldeBalance, Ecart
--           (balance − plan), Motif, Sens (solde de la balance contraire à la
--           nature du compte).
--           Motif : OK · RESULTAT (revenu ou dépense : QuickBooks ne garde pas
--           de solde au plan, la balance montre le cumul de l'exercice — normal)
--           · ECART · ABSENT_PLAN · ABSENT_BALANCE.
--     RS1 : le résumé, plus les pièces de la source datées après la balance
--           (comptées au solde du plan, pas à la balance).
-- =============================================================================
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

CREATE OR ALTER PROCEDURE [dbo].[s1084ControleReprisePlanBalance]
    @CompanyGUID UNIQUEIDENTIFIER,
    @DateFin     DATE
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @plan TABLE (CleSource NVARCHAR(400), Compte VARCHAR(20), Nom NVARCHAR(400), NomCle NVARCHAR(400),
                         TypeNormalise VARCHAR(20), Solde DECIMAL(18,2));
    INSERT INTO @plan
    SELECT p.[CleSource], p.[Compte], p.[Nom], UPPER(LTRIM(RTRIM(ISNULL(p.[Nom], '')))), p.[TypeNormalise], ISNULL(p.[Solde], 0)
      FROM staging.ImportPlanComptable p
     WHERE p.[CompanyGUID] = @CompanyGUID AND p.[Statut] IN ('OK', 'EXISTE');

    DECLARE @bal TABLE (Id INT, Compte VARCHAR(20), Nom NVARCHAR(400), NomCle NVARCHAR(400), Net DECIMAL(18,2), CleSource NVARCHAR(400));
    INSERT INTO @bal (Id, Compte, Nom, NomCle, Net)
    SELECT b.[Id], b.[Compte], b.[Description], UPPER(LTRIM(RTRIM(ISNULL(b.[Description], '')))),
           ISNULL(b.[Debit], 0) - ISNULL(b.[Credit], 0)
      FROM staging.BalanceVerification b
     WHERE b.[CompanyGUID] = @CompanyGUID;

    UPDATE b SET b.CleSource = m.CleSource
      FROM @bal b
     OUTER APPLY (SELECT TOP 1 pl.CleSource FROM @plan pl
                   WHERE (b.Compte IS NOT NULL AND pl.Compte IS NOT NULL AND pl.Compte = b.Compte)
                      OR (b.NomCle <> '' AND pl.NomCle = b.NomCle)
                   ORDER BY CASE WHEN b.Compte IS NOT NULL AND pl.Compte = b.Compte THEN 0 ELSE 1 END) m;

    DECLARE @r TABLE (Compte VARCHAR(20), Nom NVARCHAR(400), TypeNormalise VARCHAR(20),
                      SoldePlan DECIMAL(18,2), SoldeBalance DECIMAL(18,2), Ecart DECIMAL(18,2), Motif VARCHAR(20), Sens BIT);

    -- Les comptes du plan, avec leur ligne de balance s'il y en a une
    INSERT INTO @r
    SELECT pl.Compte, pl.Nom, pl.TypeNormalise, pl.Solde, bb.Net,
           ISNULL(bb.Net, 0) - pl.Solde,
           CASE WHEN ABS(ISNULL(bb.Net, 0) - pl.Solde) < 0.01 THEN 'OK'
                WHEN pl.TypeNormalise IN ('CHARGE', 'PRODUIT') AND pl.Solde = 0 THEN 'RESULTAT'
                WHEN bb.Net IS NULL THEN 'ABSENT_BALANCE'
                ELSE 'ECART' END,
           CASE WHEN bb.Net IS NOT NULL AND bb.Net <> 0 AND pl.TypeNormalise IS NOT NULL
                 AND (CASE WHEN pl.TypeNormalise IN ('ACTIF', 'CHARGE') THEN 1 ELSE -1 END) * SIGN(bb.Net) < 0
                THEN 1 ELSE 0 END
      FROM @plan pl
      OUTER APPLY (SELECT SUM(b.Net) AS Net FROM @bal b WHERE b.CleSource = pl.CleSource HAVING COUNT(*) > 0) bb;

    -- Les lignes de la balance sans compte au plan
    INSERT INTO @r
    SELECT b.Compte, b.Nom, NULL, NULL, b.Net, b.Net, CASE WHEN b.Net = 0 THEN 'OK' ELSE 'ABSENT_PLAN' END, 0
      FROM @bal b
     WHERE b.CleSource IS NULL;

    -- RS0 : les comptes qui portent un solde d'un côté ou de l'autre
    SELECT Compte, Nom, TypeNormalise, SoldePlan, SoldeBalance, Ecart, Motif, Sens
      FROM @r
     WHERE ISNULL(SoldePlan, 0) <> 0 OR ISNULL(SoldeBalance, 0) <> 0
     ORDER BY CASE Motif WHEN 'ABSENT_PLAN' THEN 0 WHEN 'ECART' THEN 1 WHEN 'ABSENT_BALANCE' THEN 2 WHEN 'RESULTAT' THEN 3 ELSE 4 END,
              ABS(Ecart) DESC, Nom;

    -- RS1 : le résumé
    SELECT (SELECT COUNT(*) FROM @r WHERE ISNULL(SoldePlan, 0) <> 0 OR ISNULL(SoldeBalance, 0) <> 0) AS NbComptes,
           (SELECT COUNT(*) FROM @r WHERE Motif = 'OK' AND (ISNULL(SoldePlan, 0) <> 0 OR ISNULL(SoldeBalance, 0) <> 0)) AS NbOk,
           (SELECT COUNT(*) FROM @r WHERE Motif IN ('ECART', 'ABSENT_PLAN', 'ABSENT_BALANCE')) AS NbEcarts,
           (SELECT ISNULL(SUM(ABS(Ecart)), 0) FROM @r WHERE Motif IN ('ECART', 'ABSENT_PLAN', 'ABSENT_BALANCE')) AS TotalEcarts,
           (SELECT COUNT(*) FROM @r WHERE Motif = 'RESULTAT') AS NbResultat,
           (SELECT COUNT(*) FROM @r WHERE Sens = 1) AS NbSens,
           (SELECT COUNT(*) FROM staging.DocumentImport d
             WHERE d.[CompanyGUID] = @CompanyGUID AND CAST(d.[DateDocument] AS DATE) > @DateFin) AS NbPiecesApres,
           (SELECT ISNULL(SUM(d.[Total]), 0) FROM staging.DocumentImport d
             WHERE d.[CompanyGUID] = @CompanyGUID AND CAST(d.[DateDocument] AS DATE) > @DateFin) AS TotalPiecesApres;
END
GO
