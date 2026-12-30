-- =============================================================================
-- T570 — Importation, étape 7 (carte 12) :
--   1. le détail des taxes à payer de la source (lien sur le solde au plan) ;
--   2. « Pièces à regarder » : un remboursement de dépense n'est plus un écart.
--
--   s1084 : nouvelle colonne Det — CC (comptes clients), CF (fournisseurs),
--           TX (TPS/TVQ/TVH à payer), '' sinon. Le lien s'affiche quand Det <> ''.
--   s1192 : @Genre = 'TX' rend les pièces datées après la fin de la balance de
--           vérification qui portent des taxes, signées comme au compte de taxes
--           (vente : crédit −, achat : débit +). Le plan de QuickBooks les compte,
--           la balance non. Lecture seule.
--   s1079 : une dépense (type 6) reprise au même montant en sens inverse est un
--           remboursement (la source donne le montant en positif, 60secondes le
--           passe en négatif) : elle ne compte plus comme écart de montant.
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
                         TypeNormalise VARCHAR(20), Solde DECIMAL(18,2), TypeSource NVARCHAR(100));
    INSERT INTO @plan
    SELECT p.[CleSource], p.[Compte], p.[Nom], UPPER(LTRIM(RTRIM(ISNULL(p.[Nom], '')))), p.[TypeNormalise], ISNULL(p.[Solde], 0), p.[TypeSource]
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
                      SoldePlan DECIMAL(18,2), SoldeBalance DECIMAL(18,2), Ecart DECIMAL(18,2), Motif VARCHAR(20), Sens BIT, TypeSource NVARCHAR(100));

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
                THEN 1 ELSE 0 END, pl.TypeSource
      FROM @plan pl
      OUTER APPLY (SELECT SUM(b.Net) AS Net FROM @bal b WHERE b.CleSource = pl.CleSource HAVING COUNT(*) > 0) bb;

    -- Les lignes de la balance sans compte au plan
    INSERT INTO @r
    SELECT b.Compte, b.Nom, NULL, NULL, b.Net, b.Net, CASE WHEN b.Net = 0 THEN 'OK' ELSE 'ABSENT_PLAN' END, 0, NULL
      FROM @bal b
     WHERE b.CleSource IS NULL;

    -- RS0 : les comptes qui portent un solde d'un côté ou de l'autre
    SELECT Compte, Nom, TypeNormalise, SoldePlan, SoldeBalance, Ecart, Motif, Sens, TypeSource,
           CASE WHEN SoldePlan IS NULL THEN ''
                WHEN TypeSource = 'accounts_receivable' THEN 'CC'
                WHEN TypeSource = 'accounts_payable' THEN 'CF'
                WHEN TypeNormalise IN ('PASSIF', 'ACTIF')
                 AND (Nom LIKE '%TPS%' OR Nom LIKE '%TVQ%' OR Nom LIKE '%TVH%' OR Nom LIKE '%GST%' OR Nom LIKE '%HST%' OR Nom LIKE '%QST%')
                 AND Nom NOT LIKE '%attente%' AND Nom NOT LIKE '%suspense%' THEN 'TX'
                ELSE '' END AS Det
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


CREATE OR ALTER PROCEDURE [dbo].[s1079ControleRepriseDocuments]
    @CompanyGUID UNIQUEIDENTIFIER
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @d TABLE (Id INT, TypeId INT, Numero NVARCHAR(100), DateDocument DATE, TiersNom NVARCHAR(400),
                      Statut VARCHAR(30), Anomalie NVARCHAR(1000), TotalSource DECIMAL(18,2),
                      DocumentId INT, Total60 DECIMAL(18,2), Compta VARCHAR(30), SansTiers BIT, Deja BIT, Ecart BIT);
    INSERT INTO @d
    SELECT di.[Id], di.[DocumentTypeId], di.[Numero], CAST(di.[DateDocument] AS DATE), di.[TiersNom],
           di.[Statut], di.[Anomalie], ISNULL(di.[Total], 0),
           doc.[Id], doc.[Total], doc.[ComptabilisationStatus],
           CASE WHEN NULLIF(LTRIM(RTRIM(ISNULL(di.[TiersExterneId], ''))), '') IS NULL
                 AND NULLIF(LTRIM(RTRIM(ISNULL(di.[TiersNom], ''))), '') IS NULL THEN 1 ELSE 0 END,
           CASE WHEN di.[Statut] IN ('EXISTE', 'DOUBLON_FICHIER') THEN 1 ELSE 0 END,
           0
      FROM staging.DocumentImport di
      LEFT JOIN dbo.T060Document doc ON doc.[Id] = di.[DocumentId] AND doc.[CompanyGUID] = @CompanyGUID
     WHERE di.[CompanyGUID] = @CompanyGUID;

    -- Un écart de montant, sauf le remboursement d'une dépense (T570) : la source le
    -- donne en positif, 60secondes le passe en négatif ; même montant, sens inverse.
    UPDATE @d SET Ecart = CASE WHEN DocumentId IS NOT NULL AND ABS(ISNULL(Total60, 0) - TotalSource) >= 0.01
                                 AND NOT (TypeId = 6 AND ABS(ISNULL(Total60, 0) + TotalSource) < 0.01) THEN 1 ELSE 0 END;

    -- RS0 : par type de pièce
    SELECT d.TypeId                                                                  AS DocumentTypeId,
           COUNT(*)                                                                  AS NbSource,
           SUM(d.TotalSource)                                                        AS TotalSource,
           SUM(CASE WHEN d.DocumentId IS NOT NULL THEN 1 ELSE 0 END)                 AS NbRepris,
           SUM(CASE WHEN d.DocumentId IS NOT NULL THEN ISNULL(d.Total60, 0) ELSE 0 END) AS TotalRepris,
           SUM(CASE WHEN d.Ecart = 1 THEN 1 ELSE 0 END) AS NbEcartMontant,
           SUM(CASE WHEN d.DocumentId IS NULL AND d.Deja = 0 AND d.SansTiers = 0 THEN 1 ELSE 0 END) AS NbNonRepris,
           SUM(CASE WHEN d.DocumentId IS NOT NULL AND ISNULL(d.Compta, '') <> 'COMPTABILISE' THEN 1 ELSE 0 END) AS NbNonComptabilises,
           SUM(CASE WHEN d.DocumentId IS NULL AND d.SansTiers = 1 THEN 1 ELSE 0 END) AS NbSansTiers,
           SUM(CASE WHEN d.DocumentId IS NULL AND d.Deja = 1 THEN 1 ELSE 0 END)      AS NbDeja
      FROM @d d
     GROUP BY d.TypeId
     ORDER BY d.TypeId;

    -- RS1 : les pièces à regarder
    SELECT TOP 200 d.TypeId AS DocumentTypeId, d.Numero, d.DateDocument, d.TiersNom, d.TotalSource, d.Total60,
           d.DocumentId, d.Anomalie,
           CASE WHEN d.DocumentId IS NULL THEN 'NON_REPRIS'
                WHEN d.Ecart = 1 THEN 'ECART'
                ELSE 'NON_COMPTA' END AS Motif
      FROM @d d
     WHERE (d.DocumentId IS NULL AND d.Deja = 0 AND d.SansTiers = 0)
        OR (d.Ecart = 1)
        OR (d.DocumentId IS NOT NULL AND ISNULL(d.Compta, '') <> 'COMPTABILISE')
     ORDER BY CASE WHEN d.DocumentId IS NULL THEN 0 WHEN d.Ecart = 1 THEN 1 ELSE 2 END,
              d.DateDocument, d.Numero;
END
GO

CREATE OR ALTER PROCEDURE [dbo].[s1192GetDetailSoldePlan]
    @CompanyGUID UNIQUEIDENTIFIER,
    @Genre       VARCHAR(2),
    @DateFin     DATE
AS
BEGIN
    SET NOCOUNT ON;

    IF @Genre = 'TX'
    BEGIN
        -- Les taxes des pièces datées après la fin de la balance de vérification.
        SELECT d.[Id], d.[DocumentTypeId], d.[Numero], d.[DateDocument], d.[DateEcheance], d.[TiersNom],
               d.[Total], ISNULL(d.[TotalTaxes], ISNULL(d.[TPS], 0) + ISNULL(d.[TVQ], 0)) AS [Solde],
               CAST(CASE WHEN d.[DocumentTypeId] IN (1, 4, 7) THEN -1 ELSE 1 END
                    * ISNULL(d.[TotalTaxes], ISNULL(d.[TPS], 0) + ISNULL(d.[TVQ], 0)) AS DECIMAL(18,2)) AS SoldeSigne,
               CAST(1 AS BIT) AS Apres
          FROM staging.DocumentImport d
         WHERE d.[CompanyGUID] = @CompanyGUID
           AND CAST(d.[DateDocument] AS DATE) > @DateFin
           AND ISNULL(d.[TotalTaxes], ISNULL(d.[TPS], 0) + ISNULL(d.[TVQ], 0)) <> 0
         ORDER BY d.[DateDocument], d.[Numero];
        RETURN;
    END

    SELECT d.[Id], d.[DocumentTypeId], d.[Numero], d.[DateDocument], d.[DateEcheance], d.[TiersNom],
           d.[Total], d.[Solde],
           CAST(CASE WHEN @Genre = 'CC' THEN (CASE WHEN d.[DocumentTypeId] = 1 THEN 1 ELSE -1 END)
                     ELSE (CASE WHEN d.[DocumentTypeId] = 2 THEN -1 ELSE 1 END) END * ISNULL(d.[Solde], 0) AS DECIMAL(18,2)) AS SoldeSigne,
           CAST(CASE WHEN CAST(d.[DateDocument] AS DATE) > @DateFin THEN 1 ELSE 0 END AS BIT) AS Apres
      FROM staging.DocumentImport d
     WHERE d.[CompanyGUID] = @CompanyGUID
       AND ISNULL(d.[Solde], 0) <> 0
       AND d.[DocumentTypeId] IN (CASE WHEN @Genre = 'CC' THEN 1 ELSE 2 END, CASE WHEN @Genre = 'CC' THEN 3 ELSE 4 END)
     ORDER BY d.[DateDocument], d.[Numero];
END
GO
