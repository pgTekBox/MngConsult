-- =============================================================================
-- T449 : étape 7 « Contrôle » de la page Importation des données
--        (ImportationDonnees.aspx). Deux lectures, aucune écriture :
--
--   s1078ControleRepriseBalance   la balance de vérification de la source,
--        compte par compte, face au grand livre de 60secondes à la même date
--        (écritures VALIDEE). Chaque ligne de la balance va au compte de
--        60secondes décidé dans la correspondance (même rapprochement que
--        s0771 / s1025 : numéro d'abord, sinon nom).
--        RS0 : les écarts (compte, nom, source, 60secondes, écart), plus gros d'abord
--        RS1 : le résumé (comptes comparés, écarts, total des écarts, lignes non liées,
--              écritures non validées)
--
--   s1079ControleRepriseDocuments les factures de la source (staging.DocumentImport)
--        face aux pièces créées dans 60secondes (T060Document).
--        RS0 : par type de pièce (nombre et total source, repris, total repris,
--              écarts de montant, non repris, non comptabilisés, sans tiers)
--        RS1 : le détail des pièces à regarder (non reprises, montant différent,
--              non comptabilisées), 200 au plus
-- =============================================================================
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

CREATE OR ALTER PROCEDURE [dbo].[s1078ControleRepriseBalance]
    @CompanyGUID UNIQUEIDENTIFIER,
    @DateFin     DATE
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @Systeme VARCHAR(20);
    SELECT TOP 1 @Systeme = p.[SystemeSource]
      FROM staging.ImportPlanComptable p
     WHERE p.[CompanyGUID] = @CompanyGUID
     ORDER BY p.[Id] DESC;

    DECLARE @plan TABLE (CleSource NVARCHAR(400), Compte VARCHAR(20), NomCle NVARCHAR(400));
    INSERT INTO @plan
    SELECT p.[CleSource], p.[Compte], UPPER(LTRIM(RTRIM(ISNULL(p.[Nom], ''))))
      FROM staging.ImportPlanComptable p
     WHERE p.[CompanyGUID] = @CompanyGUID AND p.[Statut] IN ('OK', 'EXISTE');

    DECLARE @bal TABLE (Compte VARCHAR(20), Nom NVARCHAR(400), NomCle NVARCHAR(400), Net DECIMAL(18,2),
                        Debit DECIMAL(18,2), Credit DECIMAL(18,2), CleSource NVARCHAR(400), PlanComptableId INT);
    INSERT INTO @bal (Compte, Nom, NomCle, Net, Debit, Credit)
    SELECT b.[Compte], b.[Description], UPPER(LTRIM(RTRIM(ISNULL(b.[Description], '')))),
           ISNULL(b.[Debit], 0) - ISNULL(b.[Credit], 0), ISNULL(b.[Debit], 0), ISNULL(b.[Credit], 0)
      FROM staging.BalanceVerification b
     WHERE b.[CompanyGUID] = @CompanyGUID;

    UPDATE b SET b.CleSource = m.CleSource
      FROM @bal b
     OUTER APPLY (SELECT TOP 1 pl.CleSource FROM @plan pl
                   WHERE (b.Compte IS NOT NULL AND pl.Compte IS NOT NULL AND pl.Compte = b.Compte)
                      OR (b.NomCle <> '' AND pl.NomCle = b.NomCle)
                   ORDER BY CASE WHEN b.Compte IS NOT NULL AND pl.Compte = b.Compte THEN 0 ELSE 1 END) m;

    UPDATE b SET b.PlanComptableId = pc.[Id]
      FROM @bal b
      JOIN staging.CorrespondanceCompte c
        ON c.[CompanyGUID] = @CompanyGUID AND c.[SystemeSource] = @Systeme AND c.[CleSource] = b.CleSource
      JOIN dbo.T121PlanComptable pc ON pc.[Id] = c.[PlanComptableId] AND pc.[CompanyGUID] = @CompanyGUID;

    -- La source, par compte de 60secondes
    DECLARE @src TABLE (Pid INT PRIMARY KEY, Net DECIMAL(18,2));
    INSERT INTO @src
    SELECT PlanComptableId, SUM(Net) FROM @bal WHERE PlanComptableId IS NOT NULL GROUP BY PlanComptableId;

    -- Le grand livre de 60secondes à la même date (écritures validées)
    DECLARE @gl TABLE (Pid INT PRIMARY KEY, Net DECIMAL(18,2));
    INSERT INTO @gl
    SELECT l.[PlanComptableId], SUM(ISNULL(l.[MontantDebit], 0) - ISNULL(l.[MontantCredit], 0))
      FROM dbo.T136LignesEcriture l
      JOIN dbo.T135Ecritures e ON e.[Id] = l.[EcrituresId]
     WHERE e.[CompanyGUID] = @CompanyGUID
       AND e.[Statut] = 'VALIDEE'
       AND CAST(e.[DateEcriture] AS DATE) <= @DateFin
       AND l.[PlanComptableId] IS NOT NULL
     GROUP BY l.[PlanComptableId];

    DECLARE @cmp TABLE (Pid INT, Compte VARCHAR(20), Nom NVARCHAR(400), Source DECIMAL(18,2), Soixante DECIMAL(18,2), Ecart DECIMAL(18,2), NonLie BIT);
    INSERT INTO @cmp
    SELECT pc.[Id], pc.[Compte], pc.[Nom], ISNULL(s.Net, 0), ISNULL(g.Net, 0), ISNULL(g.Net, 0) - ISNULL(s.Net, 0), 0
      FROM (SELECT Pid FROM @src UNION SELECT Pid FROM @gl) k
      JOIN dbo.T121PlanComptable pc ON pc.[Id] = k.Pid AND pc.[CompanyGUID] = @CompanyGUID
      LEFT JOIN @src s ON s.Pid = k.Pid
      LEFT JOIN @gl  g ON g.Pid = k.Pid
     WHERE ISNULL(s.Net, 0) <> 0 OR ISNULL(g.Net, 0) <> 0;

    -- Les lignes de la balance qui ne tombent sur aucun compte de 60secondes
    INSERT INTO @cmp
    SELECT NULL, b.Compte, b.Nom, b.Net, 0, -b.Net, 1
      FROM @bal b
     WHERE b.PlanComptableId IS NULL AND b.Net <> 0;

    -- RS0 : les écarts
    SELECT TOP 300 Pid AS PlanComptableId, Compte, Nom, Source, Soixante, Ecart, NonLie
      FROM @cmp
     WHERE ABS(Ecart) >= 0.01
     ORDER BY ABS(Ecart) DESC, Compte;

    -- RS1 : le résumé
    SELECT (SELECT COUNT(*) FROM @bal)                                   AS NbLignesSource,
           (SELECT ISNULL(SUM(Debit), 0)  FROM @bal)                     AS TotalDebitSource,
           (SELECT ISNULL(SUM(Credit), 0) FROM @bal)                     AS TotalCreditSource,
           (SELECT COUNT(*) FROM @cmp WHERE NonLie = 0)                  AS NbComptes,
           (SELECT COUNT(*) FROM @cmp WHERE ABS(Ecart) >= 0.01)          AS NbEcarts,
           (SELECT ISNULL(SUM(ABS(Ecart)), 0) FROM @cmp WHERE ABS(Ecart) >= 0.01) AS TotalEcarts,
           (SELECT COUNT(*) FROM @cmp WHERE NonLie = 1)                  AS NbNonLies,
           (SELECT COUNT(*) FROM dbo.T135Ecritures e
             WHERE e.[CompanyGUID] = @CompanyGUID
               AND e.[Statut] NOT IN ('VALIDEE', 'EXTOURNEE'))           AS NbEcrituresNonValidees,
           @DateFin                                                      AS DateFin;
END
GO

CREATE OR ALTER PROCEDURE [dbo].[s1079ControleRepriseDocuments]
    @CompanyGUID UNIQUEIDENTIFIER
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @d TABLE (Id INT, TypeId INT, Numero NVARCHAR(100), DateDocument DATE, TiersNom NVARCHAR(400),
                      Statut VARCHAR(30), Anomalie NVARCHAR(1000), TotalSource DECIMAL(18,2),
                      DocumentId INT, Total60 DECIMAL(18,2), Compta VARCHAR(30), SansTiers BIT, Deja BIT);
    INSERT INTO @d
    SELECT di.[Id], di.[DocumentTypeId], di.[Numero], CAST(di.[DateDocument] AS DATE), di.[TiersNom],
           di.[Statut], di.[Anomalie], ISNULL(di.[Total], 0),
           doc.[Id], doc.[Total], doc.[ComptabilisationStatus],
           CASE WHEN NULLIF(LTRIM(RTRIM(ISNULL(di.[TiersExterneId], ''))), '') IS NULL
                 AND NULLIF(LTRIM(RTRIM(ISNULL(di.[TiersNom], ''))), '') IS NULL THEN 1 ELSE 0 END,
           CASE WHEN di.[Statut] IN ('EXISTE', 'DOUBLON_FICHIER') THEN 1 ELSE 0 END
      FROM staging.DocumentImport di
      LEFT JOIN dbo.T060Document doc ON doc.[Id] = di.[DocumentId] AND doc.[CompanyGUID] = @CompanyGUID
     WHERE di.[CompanyGUID] = @CompanyGUID;

    -- RS0 : par type de pièce
    SELECT d.TypeId                                                                  AS DocumentTypeId,
           COUNT(*)                                                                  AS NbSource,
           SUM(d.TotalSource)                                                        AS TotalSource,
           SUM(CASE WHEN d.DocumentId IS NOT NULL THEN 1 ELSE 0 END)                 AS NbRepris,
           SUM(CASE WHEN d.DocumentId IS NOT NULL THEN ISNULL(d.Total60, 0) ELSE 0 END) AS TotalRepris,
           SUM(CASE WHEN d.DocumentId IS NOT NULL AND ABS(ISNULL(d.Total60, 0) - d.TotalSource) >= 0.01 THEN 1 ELSE 0 END) AS NbEcartMontant,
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
                WHEN ABS(ISNULL(d.Total60, 0) - d.TotalSource) >= 0.01 THEN 'ECART'
                ELSE 'NON_COMPTA' END AS Motif
      FROM @d d
     WHERE (d.DocumentId IS NULL AND d.Deja = 0 AND d.SansTiers = 0)
        OR (d.DocumentId IS NOT NULL AND ABS(ISNULL(d.Total60, 0) - d.TotalSource) >= 0.01)
        OR (d.DocumentId IS NOT NULL AND ISNULL(d.Compta, '') <> 'COMPTABILISE')
     ORDER BY CASE WHEN d.DocumentId IS NULL THEN 0 WHEN ABS(ISNULL(d.Total60, 0) - d.TotalSource) >= 0.01 THEN 1 ELSE 2 END,
              d.DateDocument, d.Numero;
END
GO
