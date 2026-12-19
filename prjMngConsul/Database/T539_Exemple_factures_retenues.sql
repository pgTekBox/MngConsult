-- =============================================================================
-- T539 : pourquoi une facture de la reprise n'est pas au grand livre, avec un exemple.
--   Lecture seule. La cause est celle d'AUJOURD'HUI : la raison notée sur la pièce
--   (Anomalie) date du dernier essai et ne vaut plus une fois le compte décidé.
--   Mêmes pièces et mêmes contrôles que s1072. Une ligne par cause :
--     IGNORE / COMPTE : un compte source ignoré, ou sans décision (Detail = son nom)
--     SANS_COMPTE     : une ligne sans aucun compte
--     PERIODE         : aucun exercice ouvert ne couvre la date (Detail = son début)
--     AUTRE           : le dernier refus noté (Detail)
--     PRETE           : plus rien ne la retient, il reste à comptabiliser
-- =============================================================================
SET ANSI_NULLS ON;
GO
SET QUOTED_IDENTIFIER ON;
GO
CREATE OR ALTER PROCEDURE dbo.s1163GetFacturesRetenues
    @CompanyGUID UNIQUEIDENTIFIER
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @Debut DATE, @Fin DATE;
    SELECT @Debut = CAST(x.[DebutExercice] AS DATE),
           @Fin   = DATEADD(DAY, -1, DATEADD(YEAR, 1, CAST(x.[DebutExercice] AS DATE)))
      FROM dbo.T407DebutExerciceImport x WHERE x.[CompanyGUID] = @CompanyGUID;
    IF @Fin IS NULL
        SELECT TOP 1 @Fin = CAST(e.[date_fin] AS DATE)
          FROM dbo.T111Exercices e
         WHERE e.[CompanyGUID] = @CompanyGUID AND e.[statut] = 'OUVERT'
           AND CAST(GETDATE() AS DATE) BETWEEN e.[date_debut] AND e.[date_fin];

    DECLARE @Ouvert DATE = (SELECT MIN(CAST(e.[date_debut] AS DATE)) FROM dbo.T111Exercices e
                             WHERE e.[CompanyGUID] = @CompanyGUID AND e.[statut] = 'OUVERT');

    WITH d AS (
        SELECT t.[Id], di.[Id] AS EnteteId, t.[DocumentTypeId], t.[DocumentNumber] AS Numero,
               CAST(t.[DocumentDate] AS DATE) AS Jour, NULLIF(LTRIM(RTRIM(di.[TiersNom])), '') AS TiersNom, di.[Total],
               NULLIF(REPLACE(ISNULL(di.[Anomalie], ''), N'Comptabilisation : ', ''), '') AS Motif,
               ROW_NUMBER() OVER (PARTITION BY t.[Id] ORDER BY di.[Id] DESC) AS rn
          FROM staging.DocumentImport di
          JOIN dbo.T060Document t ON t.[Id] = di.[DocumentId] AND t.[CompanyGUID] = @CompanyGUID
         WHERE di.[CompanyGUID] = @CompanyGUID
           AND ISNULL(t.[ComptabilisationStatus], '') <> 'COMPTABILISE'
           AND t.[DocumentTypeId] IN (1, 2, 3, 4, 5, 6)
           AND (@Fin IS NULL OR CAST(t.[DocumentDate] AS DATE) <= @Fin)
           AND (@Debut IS NULL OR CAST(t.[DocumentDate] AS DATE) >= @Debut)
    ), q AS (
        SELECT d.*, k.Nom AS CompteNom, k.Montant AS MontantLigne,
               CASE WHEN k.Bloque = 1 THEN CASE WHEN k.Nom IS NULL THEN 'SANS_COMPTE' WHEN k.Ignore = 1 THEN 'IGNORE' ELSE 'COMPTE' END
                    WHEN pe.Ok IS NULL THEN 'PERIODE'
                    -- un refus pour un compte ou une période, réglé depuis
                    WHEN d.Motif IS NULL OR d.Motif LIKE N'%compte%plan comptable%' OR d.Motif LIKE N'Période comptable%' THEN 'PRETE'
                    ELSE 'AUTRE' END AS Cause
          FROM d
         OUTER APPLY (SELECT TOP 1 1 AS Bloque, l.[Amount] AS Montant, NULLIF(LTRIM(RTRIM(sl.[CompteNom])), '') AS Nom,
                             CASE WHEN EXISTS (SELECT 1 FROM staging.ImportPlanComptable p
                                                 JOIN staging.CorrespondanceCompte cc ON cc.[CompanyGUID] = p.[CompanyGUID] AND cc.[SystemeSource] = p.[SystemeSource]
                                                                                     AND cc.[CleSource] = p.[CleSource]
                                                WHERE p.[Id] = sl.[CompteImportId] AND cc.[Action] = 'IGNORER') THEN 1 ELSE 0 END AS Ignore
                        FROM dbo.T061DocumentLine l
                        LEFT JOIN staging.DocumentImportLigne sl ON sl.[EnteteId] = d.EnteteId AND sl.[LigneNo] = l.[Ordre]
                       WHERE l.[DocumentId] = d.[Id] AND ISNULL(l.[Amount], 0) <> 0 AND l.[ProductId] IS NULL
                         AND ISNULL(l.[CompteComptable], '') = '' AND ISNULL(sl.[CompteCible], '') = ''
                       ORDER BY l.[Ordre]) k
         OUTER APPLY (SELECT TOP 1 1 AS Ok
                        FROM dbo.T112Periodes p JOIN dbo.T111Exercices e ON e.[id] = p.[exercice_id]
                       WHERE e.[CompanyGUID] = @CompanyGUID AND p.[mois] = MONTH(d.Jour)
                         AND d.Jour BETWEEN e.[date_debut] AND e.[date_fin]
                         AND p.[statut] = 'OUVERTE' AND e.[statut] = 'OUVERT') pe
         WHERE d.rn = 1
    ), c AS (
        SELECT q.*, CASE q.Cause WHEN 'AUTRE' THEN q.Motif WHEN 'PERIODE' THEN CONVERT(NCHAR(10), @Ouvert, 23)
                                 WHEN 'PRETE' THEN NULL ELSE q.CompteNom END AS Detail
          FROM q
    ), n AS (
        SELECT c.*, COUNT(*) OVER (PARTITION BY c.Cause, c.Detail) AS Nb,
               -- l'exemple le plus parlant : avec un tiers, puis le plus gros montant
               ROW_NUMBER() OVER (PARTITION BY c.Cause, c.Detail
                                  ORDER BY CASE WHEN c.TiersNom IS NULL THEN 1 ELSE 0 END, ABS(ISNULL(c.[Total], 0)) DESC, c.[Id]) AS rang
          FROM c
    )
    SELECT n.Cause, n.Detail, n.Nb, n.[Id] AS DocumentId, n.[DocumentTypeId], n.Numero, n.Jour, n.TiersNom, n.[Total], n.MontantLigne
      FROM n WHERE n.rang = 1
     ORDER BY CASE n.Cause WHEN 'PRETE' THEN 1 ELSE 0 END, n.Nb DESC;
END
GO
