SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- s1027 (T510) : « Recommencer l’assistant » efface aussi toute la préparation
-- (staging) de la compagnie et la date de début mémorisée (T407) : état initial.
-- s1027 (T442) : retire aussi les opérations du grand livre de la reprise.
-- s1027 (T441) : retire d'abord les règlements de la reprise.
-- s1027 (T439) : retire aussi les écritures validées des documents de la reprise.
CREATE OR ALTER PROCEDURE [dbo].[s1027RecommencerReprise]
    @CompanyGUID  UNIQUEIDENTIFIER,
    @Confirmation VARCHAR(20)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    IF @Confirmation IS NULL OR @Confirmation <> 'RECOMMENCER'
        THROW 51080, N'Recommencement non confirmé.', 1;
    IF @CompanyGUID IS NULL OR @CompanyGUID = '00000000-0000-0000-0000-000000000001'
        THROW 51081, N'Compagnie invalide.', 1;

    DECLARE @c UNIQUEIDENTIFIER = @CompanyGUID;
    DECLARE @n TABLE (Quoi NVARCHAR(80), Nb INT);
    DECLARE @Systeme VARCHAR(20) =
        (SELECT TOP 1 [SystemeSource] FROM staging.ImportPlanComptable WHERE [CompanyGUID] = @c);

    BEGIN TRANSACTION;

    -- ── 0. Règlements de la reprise (T441) ──────────────────────────────────
    -- Les paiements de la source repris par s1074 (SourceExterneId) : leur
    -- écriture, leurs imputations ; les factures qu'ils soldaient redeviennent dues.
    DECLARE @reglReprise TABLE (Id INT PRIMARY KEY, EcrituresId INT);
    INSERT INTO @reglReprise SELECT [Id], [EcrituresId] FROM dbo.T140Reglement
     WHERE [CompanyGUID] = @c AND [SourceExterneId] IS NOT NULL;
    UPDATE t SET t.[StatusId] = 2
      FROM dbo.T060Document t
     WHERE t.[CompanyGUID] = @c AND t.[StatusId] = 3
       AND t.[Id] IN (SELECT rd.[DocumentId] FROM dbo.T141ReglementDocument rd JOIN @reglReprise r ON r.Id = rd.[ReglementId]);
    UPDATE dbo.T142ReleveBancaire SET [ReglementId] = NULL WHERE [ReglementId] IN (SELECT Id FROM @reglReprise);
    DELETE FROM dbo.T208ReleveLien WHERE [EcrituresId] IN (SELECT EcrituresId FROM @reglReprise);
    DELETE FROM dbo.T137DocumentEcriture WHERE [EcrituresId] IN (SELECT EcrituresId FROM @reglReprise);
    DELETE FROM dbo.T141ReglementDocument WHERE [ReglementId] IN (SELECT Id FROM @reglReprise);
    DELETE FROM dbo.T140Reglement WHERE [Id] IN (SELECT Id FROM @reglReprise);
    UPDATE dbo.T135Ecritures SET [EcritureOrigId] = NULL WHERE [EcritureOrigId] IN (SELECT EcrituresId FROM @reglReprise);
    DELETE FROM dbo.T136LignesEcriture WHERE [EcrituresId] IN (SELECT EcrituresId FROM @reglReprise);
    DELETE FROM dbo.T135Ecritures WHERE [Id] IN (SELECT EcrituresId FROM @reglReprise);
    INSERT INTO @n VALUES (N'Règlements de la reprise', (SELECT COUNT(*) FROM @reglReprise));

    -- ── 0b. Opérations du grand livre de la reprise (T442) ───────────────────
    DECLARE @opReprise TABLE (Id INT PRIMARY KEY);
    INSERT INTO @opReprise SELECT [Id] FROM dbo.T135Ecritures WHERE [CompanyGUID] = @c AND [SourceSysteme] = 'QBO-GL';
    DELETE FROM dbo.T208ReleveLien WHERE [EcrituresId] IN (SELECT Id FROM @opReprise);
    UPDATE dbo.T135Ecritures SET [EcritureOrigId] = NULL WHERE [EcritureOrigId] IN (SELECT Id FROM @opReprise);
    DELETE FROM dbo.T136LignesEcriture WHERE [EcrituresId] IN (SELECT Id FROM @opReprise);
    DELETE FROM dbo.T135Ecritures WHERE [Id] IN (SELECT Id FROM @opReprise);
    INSERT INTO @n VALUES (N'Opérations du grand livre de la reprise', (SELECT COUNT(*) FROM @opReprise));

    -- ── 1. Écritures de la reprise ──────────────────────────────────────────
    -- Les factures créées depuis la préparation, et les écritures qui y mènent.
    DECLARE @docsImport TABLE (Id INT PRIMARY KEY);
    INSERT INTO @docsImport
    SELECT DISTINCT d.[Id]
      FROM staging.DocumentImport di
      JOIN dbo.T060Document d ON d.[Id] = di.[DocumentId] AND d.[CompanyGUID] = @c
     WHERE di.[CompanyGUID] = @c;

    -- Écritures candidates : celles des factures importées + l'ouverture.
    DECLARE @ecrCand TABLE (Id INT PRIMARY KEY);
    INSERT INTO @ecrCand
    SELECT de.[EcrituresId] FROM dbo.T137DocumentEcriture de JOIN @docsImport d ON d.Id = de.[DocumentId]
    UNION
    SELECT e.[Id] FROM dbo.T135Ecritures e WHERE e.[CompanyGUID] = @c AND e.[NumeroPiece] = 'OUV-REPRISE';

    -- Gardées : validées, ou liées à un règlement.
    DECLARE @ecr TABLE (Id INT PRIMARY KEY);
    INSERT INTO @ecr
    SELECT x.Id FROM @ecrCand x JOIN dbo.T135Ecritures e ON e.[Id] = x.Id
     -- T439 : les documents de la reprise sont comptabilisés d'office (écriture
     -- validée) ; comme l'ouverture OUV-REPRISE, leurs écritures se retirent.
     WHERE ISNULL(e.[Statut], '') <> 'EXTOURNEE'
       AND NOT EXISTS (SELECT 1 FROM dbo.T140Reglement r WHERE r.[EcrituresId] = x.Id);
    INSERT INTO @n SELECT N'Écritures validées gardées', COUNT(*) FROM @ecrCand WHERE Id NOT IN (SELECT Id FROM @ecr);

    -- Une facture dont une écriture est gardée reste aussi.
    DECLARE @docs TABLE (Id INT PRIMARY KEY);
    INSERT INTO @docs
    SELECT d.Id FROM @docsImport d
     WHERE NOT EXISTS (SELECT 1 FROM dbo.T137DocumentEcriture de
                        WHERE de.[DocumentId] = d.Id AND de.[EcrituresId] NOT IN (SELECT Id FROM @ecr))
       AND NOT EXISTS (SELECT 1 FROM dbo.T141ReglementDocument rd WHERE rd.[DocumentId] = d.Id);
    INSERT INTO @n SELECT N'Factures gardées (validées ou réglées)', COUNT(*) FROM @docsImport WHERE Id NOT IN (SELECT Id FROM @docs);

    -- ── 2. Factures ─────────────────────────────────────────────────────────
    DELETE x FROM dbo.T071_T061DocumentLine_T070RapportTaxe x
     WHERE x.[T061DocumentLine_id] IN (SELECT l.[Id] FROM dbo.T061DocumentLine l JOIN @docs d ON d.Id = l.[DocumentId]);
    DELETE l FROM dbo.T061DocumentLine l JOIN @docs d ON d.Id = l.[DocumentId];
    DELETE a FROM dbo.T062DocumentAddress a JOIN @docs d ON d.Id = a.[DocumentId];
    DELETE FROM dbo.T208ReleveLien WHERE [EcrituresId] IN (SELECT Id FROM @ecr);
    DELETE de FROM dbo.T137DocumentEcriture de
     WHERE de.[DocumentId] IN (SELECT Id FROM @docs) OR de.[EcrituresId] IN (SELECT Id FROM @ecr);
    DELETE FROM dbo.T060Document WHERE [Id] IN (SELECT Id FROM @docs);
    INSERT INTO @n VALUES (N'Factures créées par la reprise', @@ROWCOUNT);

    UPDATE dbo.T135Ecritures SET [EcritureOrigId] = NULL WHERE [EcritureOrigId] IN (SELECT Id FROM @ecr);
    DELETE l FROM dbo.T136LignesEcriture l JOIN @ecr e ON e.Id = l.[EcrituresId];
    DELETE FROM dbo.T135Ecritures WHERE [Id] IN (SELECT Id FROM @ecr);
    INSERT INTO @n VALUES (N'Écritures (ouverture, factures)', @@ROWCOUNT);

    -- ── 3. Clients et fournisseurs créés par la reprise ─────────────────────
    DECLARE @tiersCand TABLE (Id INT PRIMARY KEY, PartyGUID UNIQUEIDENTIFIER);
    INSERT INTO @tiersCand
    SELECT DISTINCT p.[Id], p.[PartyGUID]
      FROM staging.PartyImport pi
      JOIN staging.ImportFiles f ON f.[Id] = pi.[ImportFileId] AND f.[CompanyGUID] = @c
      JOIN dbo.T050Party p ON p.[Id] = pi.[MigratedToPartyId] AND p.[CompanyGUID] = @c;

    DECLARE @tiers TABLE (Id INT PRIMARY KEY, PartyGUID UNIQUEIDENTIFIER);
    INSERT INTO @tiers
    SELECT t.Id, t.PartyGUID FROM @tiersCand t
     WHERE NOT EXISTS (SELECT 1 FROM dbo.T060Document d WHERE d.[PartyGUID] = t.PartyGUID)
       AND NOT EXISTS (SELECT 1 FROM dbo.T140Reglement r WHERE r.[PartyId] = t.Id)
       AND NOT EXISTS (SELECT 1 FROM dbo.T135Ecritures e WHERE e.[PartyId] = t.Id)
       AND NOT EXISTS (SELECT 1 FROM dbo.T136LignesEcriture l WHERE l.[PartyId] = t.Id)
       AND NOT EXISTS (SELECT 1 FROM dbo.Appointments a WHERE a.[CompanyGUID] = @c AND a.[CustomerId] = t.Id)
       AND NOT EXISTS (SELECT 1 FROM dbo.T050Party enf WHERE enf.[ParentPartyId] = t.Id
                          AND enf.[Id] NOT IN (SELECT Id FROM @tiersCand));
    INSERT INTO @n SELECT N'Tiers gardés (utilisés depuis)', COUNT(*) FROM @tiersCand WHERE Id NOT IN (SELECT Id FROM @tiers);

    UPDATE r SET r.[PartyId] = NULL, r.[PartyGUID] = NULL
      FROM dbo.T0001Receipt r
     WHERE r.[PartyId] IN (SELECT Id FROM @tiers) OR r.[PartyGUID] IN (SELECT PartyGUID FROM @tiers);
    DELETE FROM dbo.T145AutoPayAttempt WHERE [PartyId] IN (SELECT Id FROM @tiers);
    DELETE FROM dbo.T144AuthorizationAutoPay
     WHERE [PartyId] IN (SELECT Id FROM @tiers) OR [PartyGUID] IN (SELECT PartyGUID FROM @tiers);
    UPDATE dbo.T050Party SET [ParentPartyId] = NULL WHERE [ParentPartyId] IN (SELECT Id FROM @tiers);
    DELETE FROM dbo.T054PartyAddress WHERE [PartyId] IN (SELECT Id FROM @tiers);
    DELETE FROM dbo.T057PartyDocument WHERE [PartyId] IN (SELECT Id FROM @tiers);
    DELETE FROM dbo.T050Party WHERE [Id] IN (SELECT Id FROM @tiers);
    INSERT INTO @n VALUES (N'Clients et fournisseurs créés par la reprise', @@ROWCOUNT);

    -- ── 4. Produits créés par la reprise ────────────────────────────────────
    DECLARE @prodCand TABLE (Id INT PRIMARY KEY);
    INSERT INTO @prodCand
    SELECT DISTINCT p.[Id]
      FROM staging.ProductImport pr
      JOIN staging.ImportFiles f ON f.[Id] = pr.[ImportFileId] AND f.[CompanyGUID] = @c
      JOIN dbo.T075Products p ON p.[Id] = pr.[MigratedToProductId] AND p.[CompanyGUID] = @c;

    DECLARE @prod TABLE (Id INT PRIMARY KEY);
    INSERT INTO @prod
    SELECT x.Id FROM @prodCand x
     WHERE NOT EXISTS (SELECT 1 FROM dbo.T061DocumentLine l WHERE l.[ProductId] = x.Id);
    INSERT INTO @n SELECT N'Produits gardés (sur une facture)', COUNT(*) FROM @prodCand WHERE Id NOT IN (SELECT Id FROM @prod);

    DELETE FROM dbo.T331ServiceLieu WHERE [ProductId] IN (SELECT Id FROM @prod);
    DELETE FROM dbo.T075Products WHERE [Id] IN (SELECT Id FROM @prod);
    INSERT INTO @n VALUES (N'Produits créés par la reprise', @@ROWCOUNT);

    -- ── 5. Comptes créés au plan par « Créer » ──────────────────────────────
    DECLARE @cptCand TABLE (Id INT PRIMARY KEY, Compte VARCHAR(50));
    INSERT INTO @cptCand
    SELECT DISTINCT pc.[Id], pc.[Compte]
      FROM staging.CorrespondanceCompte cc
      JOIN staging.ImportPlanComptable p
        ON p.[CompanyGUID] = @c AND p.[CleSource] = cc.[CleSource] AND p.[AppliqueLe] IS NOT NULL
      JOIN dbo.T121PlanComptable pc ON pc.[Id] = cc.[PlanComptableId] AND pc.[CompanyGUID] = @c
     WHERE cc.[CompanyGUID] = @c AND cc.[Action] = 'CREER'
       AND ISNULL(pc.[Systeme], 0) = 0;

    DECLARE @cpt TABLE (Id INT PRIMARY KEY);
    INSERT INTO @cpt
    SELECT x.Id FROM @cptCand x
     WHERE NOT EXISTS (SELECT 1 FROM dbo.T136LignesEcriture l WHERE l.[PlanComptableId] = x.Id)
       AND NOT EXISTS (SELECT 1 FROM dbo.T139TemplateLignes t WHERE t.[PlanComptableId] = x.Id)
       AND NOT EXISTS (SELECT 1 FROM dbo.T061DocumentLine l JOIN dbo.T060Document d ON d.[Id] = l.[DocumentId]
                        WHERE d.[CompanyGUID] = @c AND l.[CompteComptable] = x.Compte)
       AND NOT EXISTS (SELECT 1 FROM dbo.T075Products pr WHERE pr.[CompanyGUID] = @c
                          AND x.Compte IN (pr.[CompteVente], pr.[CompteAchat], pr.[Account]));
    INSERT INTO @n SELECT N'Comptes créés gardés (utilisés depuis)', COUNT(*) FROM @cptCand WHERE Id NOT IN (SELECT Id FROM @cpt);

    -- La préparation qui pointe vers ces comptes n'y pointe plus.
    UPDATE staging.ImportPlanComptable
       SET [PlanComptableId] = NULL,
           [Statut] = CASE WHEN [Statut] = 'EXISTE' THEN 'OK' ELSE [Statut] END
     WHERE [CompanyGUID] = @c AND [PlanComptableId] IN (SELECT Id FROM @cpt);
    UPDATE staging.ImportPlanComptable SET [ProposeIAId] = NULL
     WHERE [CompanyGUID] = @c AND [ProposeIAId] IN (SELECT Id FROM @cpt);

    -- ── 6. Décisions de correspondance : toutes remises à décider ──────────
    DELETE FROM staging.CorrespondanceCompte WHERE [CompanyGUID] = @c;
    INSERT INTO @n VALUES (N'Décisions de correspondance remises à décider', @@ROWCOUNT);

    DELETE FROM dbo.T121PlanComptable WHERE [Id] IN (SELECT Id FROM @cpt);
    INSERT INTO @n VALUES (N'Comptes créés au plan par la reprise', @@ROWCOUNT);

    UPDATE staging.ImportPlanComptable
       SET [AppliqueLe] = NULL, [AppliquePar] = NULL
     WHERE [CompanyGUID] = @c AND [AppliqueLe] IS NOT NULL;

    -- ── 7. T510 : toute la préparation est effacée (état initial) ──────────
    -- Les données lues de la source (Apideck, fichiers) et tout ce qui en a été
    -- préparé : la prochaine importation repart d'une préparation vide.
    DECLARE @av INT = 0;
    DELETE l FROM staging.DocumentImportLigne l JOIN staging.DocumentImport e ON e.[Id] = l.[EnteteId] WHERE e.[CompanyGUID] = @c;
    DELETE l FROM staging.EcritureImportLigne l JOIN staging.EcritureImport e ON e.[Id] = l.[EnteteId] WHERE e.[CompanyGUID] = @c;
    DELETE l FROM staging.PaiementImportAffectation l JOIN staging.PaiementImport e ON e.[Id] = l.[PaiementId] WHERE e.[CompanyGUID] = @c;
    DELETE l FROM staging.PieceCommercialeImportLigne l JOIN staging.PieceCommercialeImport e ON e.[Id] = l.[EnteteId] WHERE e.[CompanyGUID] = @c;
    DELETE l FROM staging.RapportImportLigne l JOIN staging.RapportImport e ON e.[Id] = l.[RapportId] WHERE e.[CompanyGUID] = @c;
    DELETE FROM staging.BudgetLigneImport WHERE [CompanyGUID] = @c;
    DELETE FROM staging.MouvementBancaireLigneImport WHERE [CompanyGUID] = @c;
    DELETE pi FROM staging.PartyImport pi JOIN staging.ImportFiles f ON f.[Id] = pi.[ImportFileId] WHERE f.[CompanyGUID] = @c;
    SET @av += @@ROWCOUNT;
    DELETE pr FROM staging.ProductImport pr JOIN staging.ImportFiles f ON f.[Id] = pr.[ImportFileId] WHERE f.[CompanyGUID] = @c;
    SET @av += @@ROWCOUNT;
    DELETE FROM staging.DocumentImport WHERE [CompanyGUID] = @c;                SET @av += @@ROWCOUNT;
    DELETE FROM staging.EcritureImport WHERE [CompanyGUID] = @c;                SET @av += @@ROWCOUNT;
    DELETE FROM staging.PaiementImport WHERE [CompanyGUID] = @c;                SET @av += @@ROWCOUNT;
    DELETE FROM staging.PieceCommercialeImport WHERE [CompanyGUID] = @c;        SET @av += @@ROWCOUNT;
    DELETE FROM staging.RapportImport WHERE [CompanyGUID] = @c;                 SET @av += @@ROWCOUNT;
    DELETE FROM staging.BudgetImport WHERE [CompanyGUID] = @c;                  SET @av += @@ROWCOUNT;
    DELETE FROM staging.MouvementBancaireImport WHERE [CompanyGUID] = @c;       SET @av += @@ROWCOUNT;
    DELETE FROM staging.AgenceTaxeImport WHERE [CompanyGUID] = @c;              SET @av += @@ROWCOUNT;
    DELETE FROM staging.BalanceAgeeImport WHERE [CompanyGUID] = @c;             SET @av += @@ROWCOUNT;
    DELETE FROM staging.BalanceOuverture WHERE [CompanyGUID] = @c;              SET @av += @@ROWCOUNT;
    DELETE FROM staging.BalanceVerification WHERE [CompanyGUID] = @c;           SET @av += @@ROWCOUNT;
    DELETE FROM staging.CategorieSuiviImport WHERE [CompanyGUID] = @c;          SET @av += @@ROWCOUNT;
    DELETE FROM staging.ClasseImport WHERE [CompanyGUID] = @c;                  SET @av += @@ROWCOUNT;
    DELETE FROM staging.CompteBancaireImport WHERE [CompanyGUID] = @c;          SET @av += @@ROWCOUNT;
    DELETE FROM staging.ConditionPaiementImport WHERE [CompanyGUID] = @c;       SET @av += @@ROWCOUNT;
    DELETE FROM staging.CorrespondanceCompte WHERE [CompanyGUID] = @c;          SET @av += @@ROWCOUNT;
    DELETE FROM staging.DepartementImport WHERE [CompanyGUID] = @c;             SET @av += @@ROWCOUNT;
    DELETE FROM staging.DeviseImport WHERE [CompanyGUID] = @c;                  SET @av += @@ROWCOUNT;
    DELETE FROM staging.EmplacementImport WHERE [CompanyGUID] = @c;             SET @av += @@ROWCOUNT;
    DELETE FROM staging.FeuilleTempsImport WHERE [CompanyGUID] = @c;            SET @av += @@ROWCOUNT;
    DELETE FROM staging.GrandLivreImport WHERE [CompanyGUID] = @c;              SET @av += @@ROWCOUNT;
    DELETE FROM staging.ImportPlanComptable WHERE [CompanyGUID] = @c;           SET @av += @@ROWCOUNT;
    DELETE FROM staging.InventaireImport WHERE [CompanyGUID] = @c;              SET @av += @@ROWCOUNT;
    DELETE FROM staging.ModePaiementImport WHERE [CompanyGUID] = @c;            SET @av += @@ROWCOUNT;
    DELETE FROM staging.PaieLigneImport WHERE [CompanyGUID] = @c;               SET @av += @@ROWCOUNT;
    DELETE FROM staging.PaieImport WHERE [CompanyGUID] = @c;                    SET @av += @@ROWCOUNT;
    DELETE FROM staging.PaieEmployeImport WHERE [CompanyGUID] = @c;             SET @av += @@ROWCOUNT;
    DELETE FROM staging.PaieLotImport WHERE [CompanyGUID] = @c;                 SET @av += @@ROWCOUNT;
    DELETE FROM staging.PieceJointeImport WHERE [CompanyGUID] = @c;             SET @av += @@ROWCOUNT;
    DELETE FROM staging.RapprochementImport WHERE [CompanyGUID] = @c;           SET @av += @@ROWCOUNT;
    DELETE FROM staging.RemiseDasImport WHERE [CompanyGUID] = @c;               SET @av += @@ROWCOUNT;
    DELETE FROM staging.SocieteImport WHERE [CompanyGUID] = @c;                 SET @av += @@ROWCOUNT;
    DELETE FROM staging.TauxChangeImport WHERE [CompanyGUID] = @c;              SET @av += @@ROWCOUNT;
    DELETE FROM staging.TaxeImport WHERE [CompanyGUID] = @c;                    SET @av += @@ROWCOUNT;
    DELETE FROM staging.TaxeRapportImport WHERE [CompanyGUID] = @c;             SET @av += @@ROWCOUNT;
    DELETE FROM staging.TransactionRecurrenteImport WHERE [CompanyGUID] = @c;   SET @av += @@ROWCOUNT;
    DELETE FROM staging.ImportFiles WHERE [CompanyGUID] = @c;
    DELETE FROM staging.ConnecteurDonnee WHERE [CompanyGUID] = @c;              SET @av += @@ROWCOUNT;
    DELETE FROM staging.ConnecteurRessource WHERE [CompanyGUID] = @c;
    DELETE FROM staging.ConnecteurRun WHERE [CompanyGUID] = @c;
    -- La date de début mémorisée pour l'import est oubliée aussi.
    DELETE FROM dbo.T407DebutExerciceImport WHERE [CompanyGUID] = @c;
    INSERT INTO @n VALUES (N'Données en préparation effacées', @av);

    COMMIT TRANSACTION;

    SELECT Quoi, Nb FROM @n;
END


GO
