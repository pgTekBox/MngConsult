-- =============================================================================
-- T574 — Importation, « Voir les données importées » (carte Balance de
--        vérification) : voir la ligne telle que QuickBooks l'a donnée.
--
--   s1165 : la carte « balance » rend aussi SrcId (staging.BalanceVerification.Id ;
--           rien pour les soldes d'ouverture).
--   s1195 : @Carte = 'balance' — RS0 la ligne lue (préparation) et le compte
--           60secondes décidé, RS1 la réponse brute de la source
--           (staging.ConnecteurDonnee trial-balance, dernière extraction,
--           retrouvée par le nom du compte), RS2 le compte de la source
--           (ledger-accounts) par son identifiant.
-- =============================================================================
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- s1165 : la carte « balance » rend aussi SrcId.

-- s1165 : les cartes « plan » et « produits » rendent aussi SrcId.

-- s1165 : la carte « tiers » rend aussi SrcId.

-- s1165 : le popup de l'étape 9 lit l'état dans les codes de 60secondes (T553).
CREATE OR ALTER PROCEDURE dbo.s1165GetDonneesImportCarte
    @CompanyGUID UNIQUEIDENTIFIER,
    @Carte       VARCHAR(30)
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @c UNIQUEIDENTIFIER = @CompanyGUID;

    -- Début et fin de l'exercice repris (comme s1072).
    DECLARE @Debut DATE = (SELECT CAST(x.[DebutExercice] AS DATE) FROM dbo.T407DebutExerciceImport x WHERE x.[CompanyGUID] = @c);
    DECLARE @Fin DATE = DATEADD(DAY, -1, DATEADD(YEAR, 1, @Debut));
    IF @Fin IS NULL
        SELECT TOP 1 @Fin = CAST(e.[date_fin] AS DATE)
          FROM dbo.T111Exercices e
         WHERE e.[CompanyGUID] = @c AND e.[statut] = 'OUVERT'
           AND CAST(GETDATE() AS DATE) BETWEEN e.[date_debut] AND e.[date_fin];

    -- Le compte décidé de chaque compte de la source, par clé (numéro) ou par nom.
    DECLARE @decide TABLE (Cle NVARCHAR(400) PRIMARY KEY, Compte VARCHAR(20));
    IF @Carte IN ('balance', 'comptesbanque')
    BEGIN
        ;WITH f AS (
            SELECT x.[Compte], x.[ImportId], v.Cle
              FROM dbo.f1028CompteDecide(@c) x
             CROSS APPLY (VALUES (UPPER(x.[CleSource])), (x.[NomCle]), (x.[NomCompletCle]),
                                 (NULLIF(UPPER(x.[CompteSource]), '') + N' ' + x.[NomCle])) v(Cle)
             WHERE x.[Compte] IS NOT NULL AND v.Cle IS NOT NULL AND v.Cle <> N''),
        r AS (SELECT Cle, [Compte], ROW_NUMBER() OVER (PARTITION BY Cle ORDER BY [ImportId] DESC) AS rn FROM f)
        INSERT INTO @decide (Cle, Compte) SELECT Cle, [Compte] FROM r WHERE rn = 1;
    END

    -- 1. Compagnie, clients et fournisseurs
    IF @Carte = 'tiers'
    BEGIN
        -- T547 : l'état se lit dans 60secondes (f1166), pas dans la préparation.
        SELECT 'COMPAGNIE' AS GroupeCode, CAST(NULL AS NVARCHAR(200)) AS GroupeTexte,
               f.[Libelle] AS Element, f.[ValeurSource] AS Detail, CAST(NULL AS DATE) AS DateEl,
               CAST(NULL AS DECIMAL(18,2)) AS Montant,
               CASE WHEN NULLIF(LTRIM(RTRIM(f.[ValeurSource])), N'') IS NULL THEN 'ABSENT_SOURCE'
                    WHEN f.ShortName IS NULL THEN 'SANS_CHAMP'
                    WHEN f.ValeurIci IS NULL THEN 'A_INSCRIRE'
                    WHEN f.ParamType = 'DATE' AND TRY_CONVERT(DATE, f.[ValeurSource]) = TRY_CONVERT(DATE, f.ValeurIci) THEN 'INSCRIT_FICHE'
                    WHEN f.ShortName = 'TAXES_VENTE_ACTIVES'
                         AND CASE WHEN f.[ValeurSource] IN (N'True', N'true', N'1') THEN N'Oui' WHEN f.[ValeurSource] IN (N'False', N'false', N'0') THEN N'Non' ELSE f.[ValeurSource] END = f.ValeurIci THEN 'INSCRIT_FICHE'
                    WHEN LTRIM(RTRIM(f.[ValeurSource])) = f.ValeurIci THEN 'INSCRIT_FICHE'
                    ELSE 'A_INSCRIRE' END AS Etat,
               CASE WHEN f.ValeurIci IS NOT NULL AND LTRIM(RTRIM(f.[ValeurSource])) <> f.ValeurIci
                         AND NOT (f.ParamType = 'DATE' AND TRY_CONVERT(DATE, f.[ValeurSource]) = TRY_CONVERT(DATE, f.ValeurIci))
                         AND NOT (f.ShortName = 'TAXES_VENTE_ACTIVES' AND f.ValeurIci IN (N'Oui', N'Non'))
                    THEN f.ValeurIci END AS Note,
               CAST(NULL AS INT) AS RefId, 0 AS Tri1, f.[Ordre] AS Tri2, CAST(NULL AS NVARCHAR(400)) AS Tri3, CAST(NULL AS INT) AS SrcId
          FROM dbo.f1166ChampSocieteImport(@c) f
        UNION ALL
        SELECT CASE f.[TypeImport] WHEN 'Client' THEN 'CLIENT' ELSE 'FOURNISSEUR' END, NULL,
               COALESCE(NULLIF(p.[DisplayName], ''), p.[Name]),
               NULLIF(CONCAT_WS(' · ', NULLIF(p.[City], ''), NULLIF(p.[Province], ''), NULLIF(p.[Email], ''), NULLIF(p.[Phone], '')), ''),
               NULL, p.[Balance],
               CASE p.[Status] WHEN 'Migrated' THEN 'CREE' WHEN 'Skipped' THEN 'EXISTE'
                               WHEN 'Error' THEN 'ERREUR' ELSE 'A_CREER' END,
               p.[ErrorMessage], p.[MigratedToPartyId],
               CASE f.[TypeImport] WHEN 'Client' THEN 1 ELSE 2 END, 0, COALESCE(NULLIF(p.[DisplayName], ''), p.[Name]), p.[Id]
          FROM staging.PartyImport p
          JOIN staging.ImportFiles f ON f.[Id] = p.[ImportFileId]
         WHERE f.[CompanyGUID] = @c AND f.[TypeImport] IN ('Client', 'Fournisseur')
           AND f.[Id] = (SELECT MAX(g.[Id]) FROM staging.ImportFiles g WHERE g.[CompanyGUID] = @c AND g.[TypeImport] = f.[TypeImport])
        ORDER BY Tri1, Tri2, Tri3;
        RETURN;
    END

    -- 2. Plan comptable : chaque compte de la source et la décision prise
    IF @Carte = 'plan'
    BEGIN
        SELECT CAST(NULL AS VARCHAR(30)) AS GroupeCode, CAST(NULL AS NVARCHAR(200)) AS GroupeTexte,
               LTRIM(CONCAT(p.[CompteSource], ' ', COALESCE(NULLIF(p.[NomComplet], ''), p.[NomSource]))) AS Element,
               p.[TypeSource] AS Detail, CAST(NULL AS DATE) AS DateEl,
               TRY_CAST(REPLACE(REPLACE(NULLIF(LTRIM(RTRIM(p.[SoldeSource])), N''), N' ', N''), N',', N'.') AS DECIMAL(18,2)) AS Montant,
               CASE WHEN cc.[Action] = 'IGNORER' THEN 'IGNORE'
                    WHEN cc.[Action] = 'LIER' THEN 'LIE'
                    WHEN cc.[Action] = 'CREER' AND pd.[Id] IS NOT NULL THEN 'CREE'
                    WHEN cc.[Action] = 'CREER' THEN 'A_CREER'
                    WHEN pp.[Id] IS NOT NULL THEN 'LIE'
                    ELSE 'A_DECIDER' END AS Etat,
               COALESCE(LTRIM(CONCAT(pd.[Compte], ' ', pd.[Nom])), LTRIM(CONCAT(pp.[Compte], ' ', pp.[Nom])),
                        CASE WHEN cc.[Action] = 'LIER' THEN NULLIF(CONCAT(cc.[CompteCible], ' ', cc.[NomCible]), ' ') END) AS Note,
               COALESCE(pd.[Id], pp.[Id]) AS RefId, p.[Id] AS SrcId
          FROM staging.ImportPlanComptable p
         OUTER APPLY (SELECT TOP 1 x.[Action], x.[PlanComptableId], x.[CompteCible], x.[NomCible]
                        FROM staging.CorrespondanceCompte x
                       WHERE x.[CompanyGUID] = @c AND x.[SystemeSource] = p.[SystemeSource] AND x.[CleSource] = p.[CleSource]
                       ORDER BY x.[Id] DESC) cc
          LEFT JOIN dbo.T121PlanComptable pd ON pd.[Id] = cc.[PlanComptableId] AND pd.[CompanyGUID] = @c
          LEFT JOIN dbo.T121PlanComptable pp ON pp.[Id] = p.[PlanComptableId] AND pp.[CompanyGUID] = @c
         WHERE p.[CompanyGUID] = @c AND p.[Statut] IN ('OK', 'EXISTE')
         ORDER BY p.[CompteSource], p.[NomSource];
        RETURN;
    END

    -- 3. Produits et services
    IF @Carte = 'produits'
    BEGIN
        SELECT CAST(NULL AS VARCHAR(30)) AS GroupeCode, CAST(NULL AS NVARCHAR(200)) AS GroupeTexte,
               p.[Name] AS Element,
               NULLIF(CONCAT_WS(' · ', NULLIF(p.[ItemType], ''), NULLIF(p.[Code], ''), NULLIF(p.[IncomeAccountName], '')), '') AS Detail,
               CAST(NULL AS DATE) AS DateEl, p.[Price] AS Montant,
               CASE p.[Status] WHEN 'Migrated' THEN 'CREE' WHEN 'Skipped' THEN 'EXISTE'
                               WHEN 'Error' THEN 'ERREUR' ELSE 'A_CREER' END AS Etat,
               p.[ErrorMessage] AS Note, p.[MigratedToProductId] AS RefId, p.[Id] AS SrcId
          FROM staging.ProductImport p
          JOIN staging.ImportFiles f ON f.[Id] = p.[ImportFileId]
         WHERE f.[CompanyGUID] = @c AND f.[TypeImport] = 'Produit'
           AND f.[Id] = (SELECT MAX(g.[Id]) FROM staging.ImportFiles g WHERE g.[CompanyGUID] = @c AND g.[TypeImport] = 'Produit')
         ORDER BY p.[Name];
        RETURN;
    END

    -- 4. Factures et autres pièces : créées ? comptabilisées ?
    IF @Carte = 'factures'
    BEGIN
        SELECT 'DOC' + CAST(d.[DocumentTypeId] AS VARCHAR(5)) AS GroupeCode, CAST(NULL AS NVARCHAR(200)) AS GroupeTexte,
               COALESCE(NULLIF(d.[Numero], ''), t.[DocumentNumber], '—') AS Element,
               d.[TiersNom] AS Detail, CAST(d.[DateDocument] AS DATE) AS DateEl, d.[Total] AS Montant,
               CASE WHEN t.[Id] IS NULL AND d.[Statut] IN ('EXISTE', 'DOUBLON_FICHIER') THEN 'EXISTE'
                    WHEN t.[Id] IS NULL AND d.[Statut] = 'OK' THEN 'A_CREER'
                    WHEN t.[Id] IS NULL THEN 'ERREUR'
                    WHEN t.[ComptabilisationStatus] = 'COMPTABILISE' THEN 'COMPTABILISE'
                    WHEN @Fin IS NOT NULL AND CAST(t.[DocumentDate] AS DATE) > @Fin THEN 'APRES_EXERCICE'
                    WHEN @Debut IS NOT NULL AND CAST(t.[DocumentDate] AS DATE) < @Debut THEN 'AVANT_EXERCICE'
                    ELSE 'NON_COMPTA' END AS Etat,
               NULLIF(d.[Anomalie], '') AS Note, t.[Id] AS RefId, d.[Id] AS SrcId
          FROM staging.DocumentImport d
          LEFT JOIN dbo.T060Document t ON t.[Id] = d.[DocumentId] AND t.[CompanyGUID] = @c
         WHERE d.[CompanyGUID] = @c
         ORDER BY d.[DocumentTypeId], d.[DateDocument] DESC, d.[Numero];
        RETURN;
    END

    -- 5. Balance de vérification et soldes d'ouverture
    IF @Carte = 'balance'
    BEGIN
        SELECT x.GroupeCode, CAST(NULL AS NVARCHAR(200)) AS GroupeTexte, x.Element, CAST(NULL AS NVARCHAR(1000)) AS Detail,
               x.DateEl, x.Montant,
               CASE WHEN d.Compte IS NOT NULL THEN 'LIE' ELSE 'SANS_COMPTE' END AS Etat,
               d.Compte AS Note, CAST(NULL AS INT) AS RefId, x.[SrcId]
          FROM (SELECT 'BALANCE' AS GroupeCode, 1 AS Tri,
                       CASE WHEN b.[Description] LIKE b.[Compte] + N' %' THEN b.[Description] ELSE LTRIM(CONCAT(b.[Compte], ' ', b.[Description])) END AS Element,
                       CAST(NULL AS DATE) AS DateEl,
                       ISNULL(b.[Debit], 0) - ISNULL(b.[Credit], 0) AS Montant, b.[Compte], b.[Description], b.[Id] AS SrcId
                  FROM staging.BalanceVerification b WHERE b.[CompanyGUID] = @c
                UNION ALL
                SELECT 'OUVERTURE', 2,
                       CASE WHEN o.[Description] LIKE o.[Compte] + N' %' THEN o.[Description] ELSE LTRIM(CONCAT(o.[Compte], ' ', o.[Description])) END,
                       CAST(o.[DateArret] AS DATE),
                       ISNULL(o.[Debit], 0) - ISNULL(o.[Credit], 0), o.[Compte], o.[Description], CAST(NULL AS INT)
                  FROM staging.BalanceOuverture o WHERE o.[CompanyGUID] = @c) x
         OUTER APPLY (SELECT TOP 1 k.Compte FROM @decide k
                       WHERE k.Cle IN (UPPER(LTRIM(RTRIM(x.[Compte]))), UPPER(LTRIM(RTRIM(x.[Description]))))) d
         ORDER BY x.Tri, x.[Compte];
        RETURN;
    END

    -- 6. Comptes bancaires et cartes de crédit
    IF @Carte = 'comptesbanque'
    BEGIN
        DECLARE @runCb INT = (SELECT MAX(RunId) FROM staging.CompteBancaireImport WHERE CompanyGUID = @c);
        SELECT CAST(NULL AS VARCHAR(30)) AS GroupeCode, b.[TypeCompte] AS GroupeTexte,
               LTRIM(CONCAT(b.[Numero], ' ', COALESCE(NULLIF(b.[NomComplet], ''), b.[Nom]))) AS Element,
               NULLIF(CONCAT_WS(' · ', NULLIF(b.[SousType], ''), NULLIF(b.[Devise], ''), NULLIF(b.[MasqueCompte], '')), '') AS Detail,
               CAST(b.[ArreteLe] AS DATE) AS DateEl, b.[SoldeCourant] AS Montant,
               CASE WHEN d.Compte IS NOT NULL THEN 'LIE' ELSE 'SANS_COMPTE' END AS Etat,
               d.Compte AS Note, CAST(NULL AS INT) AS RefId
          FROM staging.CompteBancaireImport b
         OUTER APPLY (SELECT TOP 1 k.Compte FROM @decide k
                       WHERE k.Cle IN (UPPER(LTRIM(RTRIM(b.[Numero]))), UPPER(LTRIM(RTRIM(b.[Nom]))), UPPER(LTRIM(RTRIM(b.[NomComplet]))))) d
         WHERE b.[CompanyGUID] = @c AND b.[RunId] = @runCb
         ORDER BY b.[TypeCompte], b.[Numero], b.[Nom];
        RETURN;
    END

    -- 7. Encaissements, décaissements et autres opérations du grand livre
    IF @Carte = 'reglements'
    BEGIN
        SELECT CASE p.[Sens] WHEN 'Encaissement' THEN 'ENCAISSEMENT' ELSE 'DECAISSEMENT' END AS GroupeCode,
               CAST(NULL AS NVARCHAR(200)) AS GroupeTexte,
               COALESCE(NULLIF(p.[TiersNom], ''), '—') AS Element,
               NULLIF(CONCAT_WS(' · ', NULLIF(p.[Reference], ''), NULLIF(p.[ModePaiementNom], ''), NULLIF(p.[CompteNom], '')), '') AS Detail,
               CAST(p.[DatePaiement] AS DATE) AS DateEl, p.[Montant] AS Montant,
               CASE WHEN r.[Id] IS NOT NULL THEN 'INSCRIT'
                    WHEN p.[Statut] <> 'OK' THEN 'ERREUR'
                    WHEN ISNULL(p.[Montant], 0) <= 0 THEN 'ZERO'
                    WHEN @Debut IS NOT NULL AND p.[DatePaiement] < @Debut THEN 'AVANT_EXERCICE'
                    ELSE 'A_INSCRIRE' END AS Etat,
               NULLIF(p.[Anomalie], '') AS Note, CAST(NULL AS INT) AS RefId,
               CASE p.[Sens] WHEN 'Encaissement' THEN 1 ELSE 2 END AS Tri
          FROM staging.PaiementImport p
         OUTER APPLY (SELECT TOP 1 x.[Id] FROM dbo.T140Reglement x
                       WHERE x.[CompanyGUID] = @c AND x.[SourceSysteme] = 'QBO' AND x.[SourceExterneId] = p.[ExterneId]
                         AND x.[Sens] = CASE p.[Sens] WHEN 'Encaissement' THEN 'ENCAISSEMENT' ELSE 'DECAISSEMENT' END
                         AND x.[Statut] <> 'ANNULE') r
         WHERE p.[CompanyGUID] = @c AND p.[Sens] IN ('Encaissement', 'Decaissement')
        UNION ALL
        SELECT 'OPERATION', NULL,
               COALESCE(NULLIF(e.[Libelle], ''), e.[NumeroPiece], '—'),
               NULLIF(e.[NumeroPiece], ''), CAST(e.[DateEcriture] AS DATE),
               (SELECT SUM(ISNULL(l.[MontantDebit], 0)) FROM dbo.T136LignesEcriture l WHERE l.[EcrituresId] = e.[Id]),
               'INSCRIT', NULL, NULL, 3
          FROM dbo.T135Ecritures e
         WHERE e.[CompanyGUID] = @c AND e.[SourceSysteme] = 'QBO-GL' AND ISNULL(e.[Statut], '') <> 'EXTOURNEE'
        ORDER BY Tri, DateEl DESC;
        RETURN;
    END

    -- 8. Rapprochement bancaire : chaque opération et son pointage dans la source
    IF @Carte = 'rapprochement'
    BEGIN
        DECLARE @runRa INT = (SELECT MAX(RunId) FROM staging.RapprochementImport WHERE CompanyGUID = @c);
        SELECT CASE WHEN NULLIF(r.[CompteNom], N'') IS NULL THEN 'SANS_COMPTE_RAP' END AS GroupeCode, NULLIF(r.[CompteNom], N'') AS GroupeTexte,
               LTRIM(CONCAT(r.[TypeOperation], ' ', r.[Numero])) AS Element,
               NULLIF(CONCAT_WS(' · ', NULLIF(r.[TiersNom], ''), NULLIF(r.[Memo], '')), '') AS Detail,
               CAST(r.[DateOperation] AS DATE) AS DateEl, r.[Montant],
               CASE WHEN NULLIF(r.[CompteNom], N'') IS NULL THEN 'DETAIL' WHEN r.[EtatPointage] LIKE N'Rapproch%' OR r.[EtatPointage] LIKE N'Reconcil%' THEN 'RAPPROCHE'
                    WHEN r.[EtatPointage] LIKE N'Compens%' OR r.[EtatPointage] LIKE N'Cleared%' THEN 'COMPENSE'
                    ELSE 'NON_POINTE' END AS Etat,
               CAST(NULL AS NVARCHAR(1000)) AS Note, CAST(NULL AS INT) AS RefId
          FROM staging.RapprochementImport r
         WHERE r.[CompanyGUID] = @c AND r.[RunId] = @runRa
         ORDER BY CASE WHEN NULLIF(r.[CompteNom], N'') IS NULL THEN 1 ELSE 0 END, r.[CompteNom], CASE WHEN r.[EtatPointage] LIKE N'Rapproch%' OR r.[EtatPointage] LIKE N'Reconcil%' THEN 2 WHEN r.[EtatPointage] LIKE N'Compens%' OR r.[EtatPointage] LIKE N'Cleared%' THEN 1 ELSE 0 END, r.[DateOperation] DESC, r.[Rang];
        RETURN;
    END

    -- 9. Codes et taux de taxe
    IF @Carte = 'taxes'
    BEGIN
        -- (T553) L'état se lit dans les codes de taxe de 60secondes (T553), pas dans la préparation.
        DECLARE @runTx INT = (SELECT MAX([RunId]) FROM staging.TaxeImport WHERE [CompanyGUID] = @c);
        DECLARE @jTx DATE = CAST(GETDATE() AS DATE);
        SELECT CAST(NULL AS VARCHAR(30)) AS GroupeCode, CAST(NULL AS NVARCHAR(200)) AS GroupeTexte,
               CASE WHEN ISNULL(t.[Code], '') IN ('', t.[Nom]) THEN t.[Nom] ELSE CONCAT(t.[Code], ' · ', t.[Nom]) END AS Element,
               CASE WHEN k.[Id] IS NOT NULL
                    THEN NULLIF((SELECT STRING_AGG(CONCAT(f.[Nom], ' ', FORMAT(ISNULL(f.[Taux], 0), '0.####', 'fr-CA'), ' %'), ' + ')
                                         WITHIN GROUP (ORDER BY f.[Ordre])
                                   FROM dbo.f1176TauxTaxeCode(@c, k.[Id], @jTx) f), '')
                    ELSE CONCAT('TPS/TVH ', FORMAT(ISNULL(t.[TauxTPS], 0), '0.###'), ' % · TVQ ', FORMAT(ISNULL(t.[TauxTVQ], 0), '0.###'), ' %') END AS Detail,
               CAST(NULL AS DATE) AS DateEl, CAST(NULL AS DECIMAL(18,2)) AS Montant,
               CASE WHEN k.[Id] IS NULL THEN 'A_VERSER'
                    WHEN k.[Actif] = 1 AND k.[Genre] = 'TAXABLE'
                         AND NOT EXISTS (SELECT 1 FROM dbo.f1176TauxTaxeCode(@c, k.[Id], @jTx) f WHERE f.[Taux] > 0) THEN 'TAXE_A_COMPLETER'
                    WHEN k.[Actif] = 0 THEN 'TAXE_INACTIVE'
                    ELSE 'TAXE_VERSEE' END AS Etat,
               CASE WHEN k.[Id] IS NOT NULL AND k.[Actif] = 1 AND k.[Genre] = 'TAXABLE'
                         AND NOT EXISTS (SELECT 1 FROM dbo.f1176TauxTaxeCode(@c, k.[Id], @jTx) f WHERE f.[Taux] > 0)
                    THEN NULLIF(t.[Anomalie], '') END AS Note,
               k.[Id] AS RefId
          FROM staging.TaxeImport t
          OUTER APPLY (SELECT TOP 1 x.[Id], x.[Actif], x.[Genre] FROM dbo.T553TaxeCode x
                        WHERE x.[CompanyGUID] = @c
                          AND ((x.[Origine] = 'QBO' AND x.[SourceId] = t.[ExterneId])
                               OR x.[Nom] = LTRIM(RTRIM(COALESCE(NULLIF(t.[Nom], N''), t.[Code])))) 
                        ORDER BY CASE WHEN x.[SourceId] = t.[ExterneId] THEN 0 ELSE 1 END) k
         WHERE t.[CompanyGUID] = @c AND t.[RunId] = @runTx
         ORDER BY t.[Nom];
        RETURN;
    END

    -- 10. Rapports de taxes : chaque ligne de chaque déclaration lue
    IF @Carte = 'rapportstaxes'
    BEGIN
        DECLARE @runTr INT = (SELECT MAX(RunId) FROM staging.TaxeRapportImport WHERE CompanyGUID = @c);
        SELECT CAST(NULL AS VARCHAR(30)) AS GroupeCode,
               CONCAT(t.[AgenceNom], ' · ', FORMAT(t.[PeriodeDebut], 'yyyy-MM-dd'), ' → ', FORMAT(t.[PeriodeFin], 'yyyy-MM-dd')) AS GroupeTexte,
               t.[Libelle] AS Element, NULLIF(t.[Groupe], '') AS Detail, CAST(NULL AS DATE) AS DateEl, t.[Montant],
               'LU' AS Etat, CAST(NULL AS NVARCHAR(1000)) AS Note, CAST(NULL AS INT) AS RefId
          FROM staging.TaxeRapportImport t
         WHERE t.[CompanyGUID] = @c AND t.[RunId] = @runTr
         ORDER BY t.[PeriodeOrdre], t.[AgenceNom], t.[LigneOrdre], t.[ColonneOrdre];
        RETURN;
    END

    -- 11. Paie : employés et paies
    IF @Carte = 'paie'
    BEGIN
        SELECT 'EMPLOYE' AS GroupeCode, CAST(NULL AS NVARCHAR(200)) AS GroupeTexte,
               LTRIM(CONCAT(e.[Prenom], ' ', e.[Nom])) AS Element,
               NULLIF(CONCAT_WS(' · ', NULLIF(e.[Poste], ''), NULLIF(e.[Courriel], '')), '') AS Detail,
               CAST(e.[DateEmbauche] AS DATE) AS DateEl, ISNULL(e.[SalaireAnnuel], e.[TauxHoraire]) AS Montant,
               CASE WHEN e.[Statut] = 'OK' THEN 'LU' ELSE ISNULL(e.[Statut], 'LU') END AS Etat,
               NULLIF(e.[Anomalie], '') AS Note, CAST(NULL AS INT) AS RefId, 1 AS Tri
          FROM staging.PaieEmployeImport e
         WHERE e.[CompanyGUID] = @c
        UNION ALL
        SELECT 'PAIE', NULL,
               COALESCE(LTRIM(CONCAT(e.[Prenom], ' ', e.[Nom])), p.[EmployeExterneId]),
               NULLIF(CONCAT_WS(' · ', NULLIF(p.[NumeroCheque], ''), CONCAT('brut ', FORMAT(ISNULL(p.[BrutVerse], 0), 'N2'))), ''),
               CAST(l.[DatePaie] AS DATE), p.[Net],
               CASE WHEN p.[Statut] = 'OK' THEN 'LU' ELSE ISNULL(p.[Statut], 'LU') END,
               NULLIF(p.[Anomalie], ''), NULL, 2
          FROM staging.PaieImport p
          LEFT JOIN staging.PaieEmployeImport e ON e.[CompanyGUID] = p.[CompanyGUID] AND e.[ExterneId] = p.[EmployeExterneId] AND e.[RunId] = p.[RunId]
          LEFT JOIN staging.PaieLotImport l ON l.[CompanyGUID] = p.[CompanyGUID] AND l.[ExterneId] = p.[LotExterneId] AND l.[RunId] = p.[RunId]
         WHERE p.[CompanyGUID] = @c
        ORDER BY Tri, DateEl DESC, Element;
        RETURN;
    END

    -- Carte inconnue : un jeu vide aux mêmes colonnes.
    SELECT CAST(NULL AS VARCHAR(30)) AS GroupeCode, CAST(NULL AS NVARCHAR(200)) AS GroupeTexte,
           CAST(NULL AS NVARCHAR(400)) AS Element, CAST(NULL AS NVARCHAR(1000)) AS Detail, CAST(NULL AS DATE) AS DateEl,
           CAST(NULL AS DECIMAL(18,2)) AS Montant, CAST(NULL AS VARCHAR(30)) AS Etat, CAST(NULL AS NVARCHAR(1000)) AS Note,
           CAST(NULL AS INT) AS RefId
     WHERE 1 = 0;
END

GO

CREATE OR ALTER PROCEDURE [dbo].[s1195GetElementImportSource]
    @CompanyGUID UNIQUEIDENTIFIER,
    @Carte       VARCHAR(30),
    @Id          INT
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @c UNIQUEIDENTIFIER = @CompanyGUID;

    IF @Carte = 'plan'
    BEGIN
        SELECT p.[Id], p.[CompteSource], p.[NomSource], p.[NomComplet], p.[TypeSource], p.[SousTypeSource],
               p.[DescriptionSource], p.[SoldeSource], p.[SensSource], p.[SousCompte], p.[CleSource],
               p.[Statut], p.[Anomalie], cc.[Action],
               COALESCE(pd.[Id], pp.[Id]) AS RefId,
               COALESCE(LTRIM(CONCAT(pd.[Compte], ' ', pd.[Nom])), LTRIM(CONCAT(pp.[Compte], ' ', pp.[Nom])),
                        CASE WHEN cc.[Action] = 'LIER' THEN NULLIF(CONCAT(cc.[CompteCible], ' ', cc.[NomCible]), ' ') END) AS Compte60
          FROM staging.ImportPlanComptable p
         OUTER APPLY (SELECT TOP 1 x.[Action], x.[PlanComptableId], x.[CompteCible], x.[NomCible]
                        FROM staging.CorrespondanceCompte x
                       WHERE x.[CompanyGUID] = @c AND x.[SystemeSource] = p.[SystemeSource] AND x.[CleSource] = p.[CleSource]
                       ORDER BY x.[Id] DESC) cc
          LEFT JOIN dbo.T121PlanComptable pd ON pd.[Id] = cc.[PlanComptableId] AND pd.[CompanyGUID] = @c
          LEFT JOIN dbo.T121PlanComptable pp ON pp.[Id] = p.[PlanComptableId] AND pp.[CompanyGUID] = @c
         WHERE p.[CompanyGUID] = @c AND p.[Id] = @Id;

        SELECT TOP 1 c.[Ressource], c.[Json]
          FROM staging.ImportPlanComptable p
          JOIN staging.ConnecteurDonnee c ON c.[CompanyGUID] = p.[CompanyGUID] AND c.[Ressource] = 'ledger-accounts' AND ISJSON(c.[Json]) = 1
         WHERE p.[CompanyGUID] = @c AND p.[Id] = @Id
           AND (UPPER(LTRIM(RTRIM(JSON_VALUE(c.[Json], '$.fully_qualified_name')))) = UPPER(p.[CleSource])
                OR UPPER(LTRIM(RTRIM(JSON_VALUE(c.[Json], '$.name')))) = UPPER(p.[CleSource])
                OR (NULLIF(LTRIM(RTRIM(p.[CompteSource])), N'') IS NOT NULL AND JSON_VALUE(c.[Json], '$.code') = LTRIM(RTRIM(p.[CompteSource]))))
         ORDER BY c.[RunId] DESC,
                  CASE WHEN UPPER(LTRIM(RTRIM(JSON_VALUE(c.[Json], '$.fully_qualified_name')))) = UPPER(p.[CleSource]) THEN 0 ELSE 1 END;
        RETURN;
    END

    IF @Carte = 'balance'
    BEGIN
        DECLARE @decide TABLE (Cle NVARCHAR(400) PRIMARY KEY, Compte VARCHAR(20));
        ;WITH f AS (
            SELECT x.[Compte], x.[ImportId], v.Cle
              FROM dbo.f1028CompteDecide(@c) x
             CROSS APPLY (VALUES (UPPER(x.[CleSource])), (x.[NomCle]), (x.[NomCompletCle]),
                                 (NULLIF(UPPER(x.[CompteSource]), '') + N' ' + x.[NomCle])) v(Cle)
             WHERE x.[Compte] IS NOT NULL AND v.Cle IS NOT NULL AND v.Cle <> N''),
        r AS (SELECT Cle, [Compte], ROW_NUMBER() OVER (PARTITION BY Cle ORDER BY [ImportId] DESC) AS rn FROM f)
        INSERT INTO @decide (Cle, Compte) SELECT Cle, [Compte] FROM r WHERE rn = 1;

        SELECT b.[Id], b.[Compte], b.[Description], b.[Debit], b.[Credit], b.[NomFichier], b.[Source], b.[Created],
               d.Compte AS Compte60, NULLIF(LTRIM(CONCAT(p.[Compte], ' ', p.[Nom])), '') AS Compte60Nom, p.[Id] AS RefId
          FROM staging.BalanceVerification b
         OUTER APPLY (SELECT TOP 1 k.Compte FROM @decide k
                       WHERE k.Cle IN (UPPER(LTRIM(RTRIM(b.[Compte]))), UPPER(LTRIM(RTRIM(b.[Description]))))) d
         OUTER APPLY (SELECT TOP 1 t.[Id], t.[Compte], t.[Nom] FROM dbo.T121PlanComptable t
                       WHERE t.[CompanyGUID] = @c AND t.[Compte] = d.Compte) p
         WHERE b.[CompanyGUID] = @c AND b.[Id] = @Id;

        DECLARE @tb NVARCHAR(MAX), @ext NVARCHAR(200);
        SELECT TOP 1 @tb = c.[Json], @ext = JSON_VALUE(c.[Json], '$.externe_id')
          FROM staging.BalanceVerification b
          JOIN staging.ConnecteurDonnee c ON c.[CompanyGUID] = b.[CompanyGUID] AND c.[Ressource] = 'trial-balance' AND ISJSON(c.[Json]) = 1
         WHERE b.[CompanyGUID] = @c AND b.[Id] = @Id
           AND (UPPER(LTRIM(RTRIM(JSON_VALUE(c.[Json], '$.nom')))) = UPPER(LTRIM(RTRIM(b.[Description])))
                OR (NULLIF(LTRIM(RTRIM(b.[Compte])), '') IS NOT NULL
                    AND UPPER(LTRIM(RTRIM(JSON_VALUE(c.[Json], '$.nom')))) = UPPER(LTRIM(CONCAT(LTRIM(RTRIM(b.[Compte])), ' ', LTRIM(RTRIM(b.[Description])))))))
         ORDER BY c.[RunId] DESC;
        SELECT 'trial-balance' AS Ressource, @tb AS [Json] WHERE @tb IS NOT NULL;

        -- RS2 : le compte de la source (ledger-accounts) par son identifiant.
        SELECT TOP 1 c.[Ressource], c.[Json]
          FROM staging.ConnecteurDonnee c
         WHERE c.[CompanyGUID] = @c AND c.[Ressource] = 'ledger-accounts' AND @ext IS NOT NULL
           AND (c.[ExterneId] = @ext OR (ISJSON(c.[Json]) = 1 AND JSON_VALUE(c.[Json], '$.id') = @ext))
         ORDER BY c.[RunId] DESC;
        RETURN;
    END

    IF @Carte = 'produits'
    BEGIN
        SELECT p.[Id], p.[SourceId], p.[Name], p.[Code], p.[Description], p.[ItemType], p.[Price], p.[PurchasePrice],
               p.[Unit], p.[Taxable], p.[SalesTaxRateName], p.[PurchaseTaxRateName],
               p.[IncomeAccountCode], p.[IncomeAccountName], p.[ExpenseAccountCode], p.[ExpenseAccountName],
               p.[AssetAccountCode], p.[AssetAccountName], p.[Quantity], p.[Category], p.[Currency], p.[Active],
               p.[Status], p.[ErrorMessage], p.[MigratedToProductId], p.[SourceCreated], p.[SourceUpdated]
          FROM staging.ProductImport p
          JOIN staging.ImportFiles f ON f.[Id] = p.[ImportFileId]
         WHERE f.[CompanyGUID] = @c AND p.[Id] = @Id;

        SELECT TOP 1 c.[Ressource], c.[Json]
          FROM staging.ProductImport p
          JOIN staging.ImportFiles f ON f.[Id] = p.[ImportFileId]
          JOIN staging.ConnecteurDonnee c ON c.[CompanyGUID] = f.[CompanyGUID] AND c.[Ressource] = 'invoice-items' AND c.[ExterneId] = p.[SourceId]
         WHERE f.[CompanyGUID] = @c AND p.[Id] = @Id
         ORDER BY c.[RunId] DESC;
        RETURN;
    END
END
GO
