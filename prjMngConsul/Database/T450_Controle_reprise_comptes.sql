-- =============================================================================
-- T450 : contrôle de la reprise (ImportationDonnees.aspx, étape 7) — tous les
--        comptes de la source face à leur compte de 60secondes.
--
--   s1080ControleRepriseComptes   une ligne par compte du plan de la source
--        (staging.ImportPlanComptable), avec la décision prise (correspondance),
--        le compte de 60secondes, le solde net de la balance de la source et le
--        solde net du grand livre de 60secondes à la même date (VALIDEE).
--        Quand plusieurs comptes de la source vont au même compte de 60secondes,
--        l'écart se lit sur le groupe (SourceGroupe face à Soixante).
--        S'ajoutent les lignes de la balance qui ne tombent sur aucun compte du
--        plan (Genre NON_LIE) et les comptes de 60secondes qui portent un solde
--        sans compte de la source (Genre SOIXANTE_SEUL).
-- =============================================================================
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

CREATE OR ALTER PROCEDURE [dbo].[s1080ControleRepriseComptes]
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

    -- Le plan de la source et sa décision
    DECLARE @plan TABLE (CleSource NVARCHAR(400), Compte VARCHAR(20), Nom NVARCHAR(400), NomCle NVARCHAR(400),
                         TypeSource NVARCHAR(200), Action VARCHAR(30), Pid INT);
    INSERT INTO @plan
    SELECT p.[CleSource], p.[Compte], p.[Nom], UPPER(LTRIM(RTRIM(ISNULL(p.[Nom], '')))),
           ISNULL(NULLIF(p.[TypeSource], ''), p.[TypeNormalise]), c.[Action], pc.[Id]
      FROM staging.ImportPlanComptable p
      LEFT JOIN staging.CorrespondanceCompte c
        ON c.[CompanyGUID] = @CompanyGUID AND c.[SystemeSource] = @Systeme AND c.[CleSource] = p.[CleSource]
      LEFT JOIN dbo.T121PlanComptable pc ON pc.[Id] = c.[PlanComptableId] AND pc.[CompanyGUID] = @CompanyGUID
     WHERE p.[CompanyGUID] = @CompanyGUID AND p.[Statut] IN ('OK', 'EXISTE');

    -- La balance de la source, rattachée au plan (même règle que s1078)
    DECLARE @bal TABLE (Compte VARCHAR(20), Nom NVARCHAR(400), NomCle NVARCHAR(400), Net DECIMAL(18,2), CleSource NVARCHAR(400));
    INSERT INTO @bal (Compte, Nom, NomCle, Net)
    SELECT b.[Compte], b.[Description], UPPER(LTRIM(RTRIM(ISNULL(b.[Description], '')))),
           ISNULL(b.[Debit], 0) - ISNULL(b.[Credit], 0)
      FROM staging.BalanceVerification b
     WHERE b.[CompanyGUID] = @CompanyGUID;

    UPDATE b SET b.CleSource = m.CleSource
      FROM @bal b
     OUTER APPLY (SELECT TOP 1 pl.CleSource FROM @plan pl
                   WHERE (b.Compte IS NOT NULL AND pl.Compte IS NOT NULL AND pl.Compte = b.Compte)
                      OR (b.NomCle <> '' AND pl.NomCle = b.NomCle)
                   ORDER BY CASE WHEN b.Compte IS NOT NULL AND pl.Compte = b.Compte THEN 0 ELSE 1 END) m;

    -- Le grand livre de 60secondes à la même date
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

    -- Solde de la source par compte du plan, puis par compte de 60secondes
    DECLARE @src TABLE (CleSource NVARCHAR(400), Net DECIMAL(18,2));
    INSERT INTO @src SELECT CleSource, SUM(Net) FROM @bal WHERE CleSource IS NOT NULL GROUP BY CleSource;

    DECLARE @grp TABLE (Pid INT PRIMARY KEY, Net DECIMAL(18,2), Nb INT);
    INSERT INTO @grp
    SELECT p.Pid, SUM(ISNULL(s.Net, 0)), COUNT(*)
      FROM @plan p LEFT JOIN @src s ON s.CleSource = p.CleSource
     WHERE p.Pid IS NOT NULL
     GROUP BY p.Pid;

    SELECT x.Genre, x.CompteSource, x.NomSource, x.TypeSource, x.Action, x.Compte60, x.Nom60,
           x.Source, x.SourceGroupe, x.Soixante, x.Ecart, x.NbGroupe
      FROM (
        -- Les comptes du plan de la source
        SELECT 'LIE' AS Genre, p.Compte AS CompteSource, p.Nom AS NomSource, p.TypeSource, p.Action,
               pc.[Compte] AS Compte60, pc.[Nom] AS Nom60,
               ISNULL(s.Net, 0) AS Source,
               g.Net AS SourceGroupe,
               CASE WHEN p.Pid IS NULL THEN NULL ELSE ISNULL(gl.Net, 0) END AS Soixante,
               CASE WHEN p.Pid IS NULL THEN -ISNULL(s.Net, 0) ELSE ISNULL(gl.Net, 0) - ISNULL(g.Net, 0) END AS Ecart,
               ISNULL(g.Nb, 0) AS NbGroupe,
               ISNULL(pc.[Compte], 'zzz') AS Tri1, p.Compte AS Tri2
          FROM @plan p
          LEFT JOIN dbo.T121PlanComptable pc ON pc.[Id] = p.Pid
          LEFT JOIN @src s ON s.CleSource = p.CleSource
          LEFT JOIN @grp g ON g.Pid = p.Pid
          LEFT JOIN @gl gl ON gl.Pid = p.Pid
        UNION ALL
        -- Les lignes de la balance sans compte du plan
        SELECT 'NON_LIE', b.Compte, b.Nom, NULL, NULL, NULL, NULL, b.Net, NULL, NULL, -b.Net, 0, 'zzz', b.Compte
          FROM @bal b
         WHERE b.CleSource IS NULL AND b.Net <> 0
        UNION ALL
        -- Les comptes de 60secondes qui portent un solde sans compte de la source
        SELECT 'SOIXANTE_SEUL', NULL, NULL, NULL, NULL, pc.[Compte], pc.[Nom], NULL, 0, gl.Net, gl.Net, 0, pc.[Compte], ''
          FROM @gl gl
          JOIN dbo.T121PlanComptable pc ON pc.[Id] = gl.Pid AND pc.[CompanyGUID] = @CompanyGUID
         WHERE gl.Net <> 0 AND NOT EXISTS (SELECT 1 FROM @plan p WHERE p.Pid = gl.Pid)
      ) x
     ORDER BY x.Tri1, x.Tri2;
END
GO
