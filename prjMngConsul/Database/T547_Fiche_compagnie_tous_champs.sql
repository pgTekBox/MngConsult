-- T547 : étape 1 de l'importation — tous les champs de la fiche de la compagnie
-- lus dans la source s'inscrivent dans 60secondes, y compris quand le champ est
-- vide ici (l'ancienne règle ne reprenait que les valeurs DIFFÉRENTES).
--
-- Les données en préparation (staging.SocieteImport) ne sont PAS modifiées :
-- l'état affiché se calcule en comparant la source aux paramètres de la compagnie.
--
--   1. Paramètres de la fiche entreprise pour les champs de la source qui n'en
--      avaient pas (courriel, devise, méthode comptable, mois de début
--      d'exercice, début et clôture des livres, taxes à la vente, identifiant).
--   2. f1166ChampSocieteImport : chaque champ de la source → son paramètre
--      (par le code du champ, sinon par son libellé) et la valeur d'ici.
--   3. s1166InscrireSocieteImport : inscrit chaque valeur de la source.
--   4. s1165GetDonneesImportCarte (carte « tiers ») : l'état de la fiche se lit
--      dans 60secondes, plus dans la préparation.
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- 1. Les paramètres manquants, dans la compagnie modèle (les compagnies les
--    reçoivent du modèle : s0150, et s1166 ci-dessous).
DECLARE @Modele UNIQUEIDENTIFIER = '00000000-0000-0000-0000-000000000001';
INSERT INTO dbo.T100ParamComptable ([Created], [ShortName], [Name], [ParamType], [Categorie], [Ordre], [CompanyGUID])
SELECT GETDATE(), x.ShortName, x.Nom, x.Genre, 'ENTREPRISE', x.Ordre, @Modele
  FROM (VALUES ('EMAIL',               N'Courriel de l''entreprise',              'STRING', 118),
               ('DEVISE',              N'Devise',                                 'STRING', 119),
               ('METHODE_COMPTABLE',   N'Méthode comptable',                      'STRING', 120),
               ('MOIS_DEBUT_EXERCICE', N'Mois de début d''exercice',              'STRING', 121),
               ('DEBUT_LIVRES',        N'Début des livres',                       'DATE',   122),
               ('CLOTURE_LIVRES',      N'Clôture des livres',                     'DATE',   123),
               ('TAXES_VENTE_ACTIVES', N'Taxes à la vente activées',              'STRING', 124),
               ('ID_SOURCE',           N'Identifiant chez le logiciel d''origine', 'STRING', 125)) x (ShortName, Nom, Genre, Ordre)
 WHERE NOT EXISTS (SELECT 1 FROM dbo.T100ParamComptable p WHERE p.[CompanyGUID] = @Modele AND p.[ShortName] = x.ShortName);
GO

-- 2. Le paramètre de chaque champ de la source, et la valeur actuelle ici.
CREATE OR ALTER FUNCTION dbo.f1166ChampSocieteImport (@CompanyGUID UNIQUEIDENTIFIER)
RETURNS TABLE
AS
RETURN
    SELECT s.[Id], s.[Ordre], s.[Libelle], s.[ValeurSource], m.ShortName,
           p.[Id] AS T100Id, ISNULL(p.[ParamType], pm.[ParamType]) AS ParamType,
           NULLIF(LTRIM(RTRIM(CASE ISNULL(p.[ParamType], pm.[ParamType])
                                   WHEN 'DATE' THEN CONVERT(NVARCHAR(10), v.[dVal], 23)
                                   WHEN 'INT'  THEN CONVERT(NVARCHAR(30), v.[iVal])
                                   ELSE v.[sVal] END)), N'') AS ValeurIci
      FROM staging.SocieteImport s
     CROSS APPLY (SELECT COALESCE(NULLIF(LTRIM(RTRIM(s.[Champ])), N''),
                    CASE WHEN s.[Libelle] LIKE N'Courriel%'                  THEN 'EMAIL'
                         WHEN s.[Libelle] LIKE N'Devise%'                    THEN 'DEVISE'
                         WHEN s.[Libelle] LIKE N'M_thode comptable%'         THEN 'METHODE_COMPTABLE'
                         WHEN s.[Libelle] LIKE N'Mois de d_but d%exercice%'  THEN 'MOIS_DEBUT_EXERCICE'
                         WHEN s.[Libelle] LIKE N'D_but des livres%'          THEN 'DEBUT_LIVRES'
                         WHEN s.[Libelle] LIKE N'Cl_ture des livres%'        THEN 'CLOTURE_LIVRES'
                         WHEN s.[Libelle] LIKE N'Taxes _ la vente%'          THEN 'TAXES_VENTE_ACTIVES'
                         WHEN s.[Libelle] LIKE N'Identifiant chez la source%' THEN 'ID_SOURCE'
                    END) AS ShortName) m
      LEFT JOIN dbo.T100ParamComptable p  ON p.[CompanyGUID] = @CompanyGUID AND p.[ShortName] = m.ShortName
      LEFT JOIN dbo.T100ParamComptable pm ON pm.[CompanyGUID] = '00000000-0000-0000-0000-000000000001' AND pm.[ShortName] = m.ShortName
      LEFT JOIN dbo.T101ParamValues v     ON v.[T100Id] = p.[Id] AND v.[CompanyGUID] = @CompanyGUID
     WHERE s.[CompanyGUID] = @CompanyGUID;
GO

-- 3. Inscrire chaque champ de la source dans les paramètres de la compagnie.
--    La source l'emporte (champ vide ici ou valeur différente). Rien n'est
--    écrit dans la préparation.
CREATE OR ALTER PROCEDURE dbo.s1166InscrireSocieteImport
    @CompanyGUID UNIQUEIDENTIFIER,
    @UserId      INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    DECLARE @c UNIQUEIDENTIFIER = @CompanyGUID;
    IF @c IS NULL THROW 50372, 'Aucune compagnie : refus d''inscrire la fiche d''entreprise.', 1;

    BEGIN TRANSACTION;

    -- Le paramètre manque à la compagnie : il vient du modèle.
    INSERT INTO dbo.T100ParamComptable ([Created], [ShortName], [Name], [ParamType], [Categorie], [Ordre], [CompanyGUID])
    SELECT GETDATE(), pm.[ShortName], pm.[Name], pm.[ParamType], pm.[Categorie], pm.[Ordre], @c
      FROM dbo.T100ParamComptable pm
     WHERE pm.[CompanyGUID] = '00000000-0000-0000-0000-000000000001'
       AND pm.[ShortName] IN (SELECT f.ShortName FROM dbo.f1166ChampSocieteImport(@c) f WHERE f.T100Id IS NULL AND f.ShortName IS NOT NULL AND f.[ValeurSource] IS NOT NULL)
       AND NOT EXISTS (SELECT 1 FROM dbo.T100ParamComptable p WHERE p.[CompanyGUID] = @c AND p.[ShortName] = pm.[ShortName]);

    DECLARE @a TABLE (T100Id INT PRIMARY KEY, Genre VARCHAR(20), Valeur NVARCHAR(500));
    INSERT INTO @a (T100Id, Genre, Valeur)
    SELECT f.T100Id, MAX(f.ParamType),
           MAX(CASE WHEN f.ShortName = 'TAXES_VENTE_ACTIVES' AND f.[ValeurSource] IN (N'True', N'true', N'1') THEN N'Oui'
                    WHEN f.ShortName = 'TAXES_VENTE_ACTIVES' AND f.[ValeurSource] IN (N'False', N'false', N'0') THEN N'Non'
                    ELSE LTRIM(RTRIM(f.[ValeurSource])) END)
      FROM dbo.f1166ChampSocieteImport(@c) f
     WHERE f.T100Id IS NOT NULL AND NULLIF(LTRIM(RTRIM(f.[ValeurSource])), N'') IS NOT NULL
       AND f.ParamType IN ('STRING', 'TEXT', 'DATE')
       AND (f.ParamType <> 'DATE' OR TRY_CONVERT(DATE, f.[ValeurSource]) IS NOT NULL)
     GROUP BY f.T100Id;

    UPDATE v
       SET v.[sVal] = CASE WHEN a.Genre = 'DATE' THEN v.[sVal] ELSE a.Valeur END,
           v.[dVal] = CASE WHEN a.Genre = 'DATE' THEN TRY_CONVERT(DATE, a.Valeur) ELSE v.[dVal] END
      FROM dbo.T101ParamValues v
      JOIN @a a ON a.T100Id = v.[T100Id]
     WHERE v.[CompanyGUID] = @c;

    INSERT INTO dbo.T101ParamValues ([T100Id], [CompanyGUID], [sVal], [dVal])
    SELECT a.T100Id, @c,
           CASE WHEN a.Genre = 'DATE' THEN NULL ELSE a.Valeur END,
           CASE WHEN a.Genre = 'DATE' THEN TRY_CONVERT(DATE, a.Valeur) END
      FROM @a a
     WHERE NOT EXISTS (SELECT 1 FROM dbo.T101ParamValues v WHERE v.[T100Id] = a.T100Id AND v.[CompanyGUID] = @c);

    COMMIT TRANSACTION;

    SELECT (SELECT COUNT(*) FROM @a) AS NbInscrits;
END
GO

-- 4. Le popup « Voir les données importées » : l'état de la fiche de la compagnie
--    se lit dans 60secondes (reprise de s1165 de T546, seule la partie COMPAGNIE change).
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
               CAST(NULL AS INT) AS RefId, 0 AS Tri1, f.[Ordre] AS Tri2, CAST(NULL AS NVARCHAR(400)) AS Tri3
          FROM dbo.f1166ChampSocieteImport(@c) f
        UNION ALL
        SELECT CASE f.[TypeImport] WHEN 'Client' THEN 'CLIENT' ELSE 'FOURNISSEUR' END, NULL,
               COALESCE(NULLIF(p.[DisplayName], ''), p.[Name]),
               NULLIF(CONCAT_WS(' · ', NULLIF(p.[City], ''), NULLIF(p.[Province], ''), NULLIF(p.[Email], ''), NULLIF(p.[Phone], '')), ''),
               NULL, p.[Balance],
               CASE p.[Status] WHEN 'Migrated' THEN 'CREE' WHEN 'Skipped' THEN 'EXISTE'
                               WHEN 'Error' THEN 'ERREUR' ELSE 'A_CREER' END,
               p.[ErrorMessage], NULL,
               CASE f.[TypeImport] WHEN 'Client' THEN 1 ELSE 2 END, 0, COALESCE(NULLIF(p.[DisplayName], ''), p.[Name])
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
               CAST(NULL AS INT) AS RefId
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
               p.[ErrorMessage] AS Note, CAST(NULL AS INT) AS RefId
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
               NULLIF(d.[Anomalie], '') AS Note, t.[Id] AS RefId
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
               d.Compte AS Note, CAST(NULL AS INT) AS RefId
          FROM (SELECT 'BALANCE' AS GroupeCode, 1 AS Tri,
                       CASE WHEN b.[Description] LIKE b.[Compte] + N' %' THEN b.[Description] ELSE LTRIM(CONCAT(b.[Compte], ' ', b.[Description])) END AS Element,
                       CAST(NULL AS DATE) AS DateEl,
                       ISNULL(b.[Debit], 0) - ISNULL(b.[Credit], 0) AS Montant, b.[Compte], b.[Description]
                  FROM staging.BalanceVerification b WHERE b.[CompanyGUID] = @c
                UNION ALL
                SELECT 'OUVERTURE', 2,
                       CASE WHEN o.[Description] LIKE o.[Compte] + N' %' THEN o.[Description] ELSE LTRIM(CONCAT(o.[Compte], ' ', o.[Description])) END,
                       CAST(o.[DateArret] AS DATE),
                       ISNULL(o.[Debit], 0) - ISNULL(o.[Credit], 0), o.[Compte], o.[Description]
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
        SELECT CAST(NULL AS VARCHAR(30)) AS GroupeCode, CAST(NULL AS NVARCHAR(200)) AS GroupeTexte,
               CASE WHEN ISNULL(t.[Code], '') IN ('', t.[Nom]) THEN t.[Nom] ELSE CONCAT(t.[Code], ' · ', t.[Nom]) END AS Element,
               CONCAT('TPS/TVH ', FORMAT(ISNULL(t.[TauxTPS], 0), '0.###'), ' % · TVQ ', FORMAT(ISNULL(t.[TauxTVQ], 0), '0.###'), ' %',
                      CASE WHEN ISNULL(t.[TauxAutre], 0) <> 0 THEN CONCAT(' · ', FORMAT(t.[TauxAutre], '0.###'), ' %') ELSE '' END) AS Detail,
               CAST(NULL AS DATE) AS DateEl, CAST(NULL AS DECIMAL(18,2)) AS Montant,
               ISNULL(t.[Statut], 'A_VERIFIER') AS Etat, NULLIF(t.[Anomalie], '') AS Note, CAST(NULL AS INT) AS RefId
          FROM staging.TaxeImport t
         WHERE t.[CompanyGUID] = @c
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
