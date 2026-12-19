-- =============================================================================
-- T533 : plan comptable par défaut dès l'inscription et au début d'un import.
--   s0500 n'était appelée qu'au premier enregistrement des Paramètres : un client qui
--   importait QuickBooks avant restait sans plan, sans journaux et sans taxes.
--   s0500 : plan et exercice créés séparément, chacun seulement s'il manque.
--   s0220 (inscription) et s0752 (dépôt du plan importé) l'appellent sans l'exercice.
-- =============================================================================
SET ANSI_NULLS ON;
GO
SET QUOTED_IDENTIFIER ON;
GO
CREATE OR ALTER PROCEDURE [dbo].[s0500InitializeCompanyData]
    @CompanyGUID    UNIQUEIDENTIFIER,
    @CreatedBy      NVARCHAR(200) = N'system',
    @SansExercice   BIT           = 0   -- (T533) 1 = plan, taxes et journaux seulement ; l'exercice attend la fin d'année des Paramètres
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @ModelGUID UNIQUEIDENTIFIER = '00000000-0000-0000-0000-000000000001';
    DECLARE @nb INT;   -- compteur réutilisable pour les PRINT

    -- ==========================================================
    -- VÉRIFICATIONS PRÉLIMINAIRES
    -- ==========================================================
    IF @CompanyGUID IS NULL OR @CompanyGUID = '00000000-0000-0000-0000-000000000000'
    BEGIN
        RAISERROR('CompanyGUID invalide.', 16, 1);
        RETURN;
    END

    IF @CompanyGUID = @ModelGUID
    BEGIN
        RAISERROR('Impossible d''initialiser la compagnie modèle elle-même.', 16, 1);
        RETURN;
    END

    IF NOT EXISTS (SELECT 1 FROM dbo.T010Company WHERE CompanyGUID = @CompanyGUID)
    BEGIN
        RAISERROR('La compagnie cible n''existe pas dans T010Company.', 16, 1);
        RETURN;
    END

    IF NOT EXISTS (SELECT 1 FROM dbo.T010Company WHERE CompanyGUID = @ModelGUID)
    BEGIN
        RAISERROR('La compagnie modèle n''existe pas (GUID 00000000-0000-0000-0000-000000000001).', 16, 1);
        RETURN;
    END

    -- (T533) Deux volets indépendants : le plan (étapes 1 à 8) et l'exercice (étapes 9 et 10).
    -- Chacun n'est créé que s'il manque : l'inscription et l'import créent le plan,
    -- l'enregistrement des Paramètres crée l'exercice selon FISCAL_YEAR_END.
    DECLARE @FairePlan BIT = CASE WHEN EXISTS (SELECT 1 FROM dbo.T121PlanComptable WHERE CompanyGUID = @CompanyGUID) THEN 0 ELSE 1 END;
    DECLARE @FaireExercice BIT = CASE WHEN @SansExercice = 1 OR EXISTS (SELECT 1 FROM dbo.T111Exercices WHERE CompanyGUID = @CompanyGUID) THEN 0 ELSE 1 END;
    IF @FairePlan = 0 AND @FaireExercice = 0 RETURN;

    -- Vérifier que la DÉFINITION FISCAL_YEAR_END existe dans la compagnie modèle.
    -- La VALEUR est facultative : l'Étape 9 applique une valeur par défaut si absente.
    IF NOT EXISTS (
        SELECT 1
        FROM dbo.T100ParamComptable p
        WHERE p.CompanyGUID = @ModelGUID
          AND p.ShortName   = N'FISCAL_YEAR_END'
    )
    BEGIN
        RAISERROR('La définition FISCAL_YEAR_END est introuvable dans la compagnie modèle (T100ParamComptable).', 16, 1);
        RETURN;
    END


    BEGIN TRY
        BEGIN TRANSACTION;

        IF @FairePlan = 1
        BEGIN
        -- ==========================================================
        -- ÉTAPE 1 : T068TaxeStatus
        -- ==========================================================
        INSERT INTO dbo.T068TaxeStatus (TaxStatus, Name, ShortName, Description, CompanyGUID)
        SELECT TaxStatus, Name, ShortName, Description, @CompanyGUID
        FROM dbo.T068TaxeStatus
        WHERE CompanyGUID = @ModelGUID
          AND NOT EXISTS (SELECT 1 FROM dbo.T068TaxeStatus d WHERE d.CompanyGUID = @CompanyGUID);

        PRINT '✓ T068TaxeStatus : ' + CAST(@@ROWCOUNT AS VARCHAR(10)) + ' lignes copiées';


        -- ==========================================================
        -- ÉTAPE 2 : T069TaxeRate
        -- ==========================================================
        INSERT INTO dbo.T069TaxeRate (StateId, TPS_Rate, TVQ_Rate, DateValide, CompanyGUID)
        SELECT StateId, TPS_Rate, TVQ_Rate, DateValide, @CompanyGUID
        FROM dbo.T069TaxeRate
        WHERE CompanyGUID = @ModelGUID
          AND NOT EXISTS (SELECT 1 FROM dbo.T069TaxeRate d WHERE d.CompanyGUID = @CompanyGUID);

        PRINT '✓ T069TaxeRate : ' + CAST(@@ROWCOUNT AS VARCHAR(10)) + ' lignes copiées';


        -- ==========================================================
        -- ÉTAPES 3-4 : Paramètres comptables (T100 définitions + T101 valeurs)
        -- Ne cloner QUE si la compagnie n'a encore AUCUN paramètre. Sinon ils ont
        -- déjà été provisionnés par s0150GetParamsForCompany (éviter les doublons).
        -- ==========================================================
        IF NOT EXISTS (SELECT 1 FROM dbo.T100ParamComptable WHERE CompanyGUID = @CompanyGUID)
        BEGIN

        -- ÉTAPE 3 : T100ParamComptable (avec mapping pour T101)
        DECLARE @MapT100 TABLE (OldId INT NOT NULL, NewId INT NOT NULL);

        -- 1) Capturer les anciens Id ordonnés
        DECLARE @SrcT100 TABLE (rn INT NOT NULL, OldId INT NOT NULL);
        INSERT INTO @SrcT100 (rn, OldId)
        SELECT ROW_NUMBER() OVER (ORDER BY Id), Id
        FROM dbo.T100ParamComptable
        WHERE CompanyGUID = @ModelGUID;

        -- 2) INSERT simple
        INSERT INTO dbo.T100ParamComptable (ShortName, Name, ParamType, Categorie, Ordre, CompanyGUID)
        SELECT ShortName, Name, ParamType, Categorie, Ordre, @CompanyGUID
        FROM dbo.T100ParamComptable
        WHERE CompanyGUID = @ModelGUID
        ORDER BY Id;

        -- 3) Construire le mapping (alignement par ROW_NUMBER)
        INSERT INTO @MapT100 (OldId, NewId)
        SELECT s.OldId, n.Id
        FROM @SrcT100 s
        INNER JOIN (
            SELECT Id, ROW_NUMBER() OVER (ORDER BY Id) AS rn
            FROM dbo.T100ParamComptable
            WHERE CompanyGUID = @CompanyGUID
        ) n ON n.rn = s.rn;

        SELECT @nb = COUNT(*) FROM @MapT100;
        PRINT '✓ T100ParamComptable : ' + CAST(@nb AS VARCHAR(10)) + ' lignes copiées';


        -- ==========================================================
        -- ÉTAPE 4 : T101ParamValues
        -- ==========================================================
        INSERT INTO dbo.T101ParamValues (T100Id, CompanyGUID, iVal, sVal, dVal, fVal)
        SELECT m.NewId, @CompanyGUID, v.iVal, v.sVal, v.dVal, v.fVal
        FROM dbo.T101ParamValues v
        INNER JOIN @MapT100 m ON m.OldId = v.T100Id
        WHERE v.CompanyGUID = @ModelGUID;

        PRINT '✓ T101ParamValues : ' + CAST(@@ROWCOUNT AS VARCHAR(10)) + ' lignes copiées';

        END
        ELSE
            PRINT 'i T100/T101 : paramètres déjà présents (provisionnés par s0150) — clonage ignoré';


        -- ==========================================================
        -- ÉTAPE 5 : T120PlanComptable_Classe (pas d'IDENTITY)
        -- ==========================================================
        DECLARE @MapT120 TABLE (OldId INT NOT NULL, NewId INT NOT NULL PRIMARY KEY);
        DECLARE @NextT120Id INT;
        SELECT @NextT120Id = ISNULL(MAX(Id) + 1, 1) FROM dbo.T120PlanComptable_Classe;

        -- 5a : insérer SANS ParentId (auto-référence)
        INSERT INTO dbo.T120PlanComptable_Classe
            (Id, Code, Description, TypeBilan, Sens, Ordre, Actif,
             NumeroDebut, NumeroFin, GroupeEtatFinancier, ParentId, Niveau, CompanyGUID)
        SELECT
            @NextT120Id - 1 + ROW_NUMBER() OVER (ORDER BY Id),
            Code, Description, TypeBilan, Sens, Ordre, Actif,
            NumeroDebut, NumeroFin, GroupeEtatFinancier,
            NULL,
            Niveau, @CompanyGUID
        FROM dbo.T120PlanComptable_Classe
        WHERE CompanyGUID = @ModelGUID
        ORDER BY Id;

        -- 5b : construire le mapping
        ;WITH OldData AS (
            SELECT Id, ROW_NUMBER() OVER (ORDER BY Id) AS rn
            FROM dbo.T120PlanComptable_Classe WHERE CompanyGUID = @ModelGUID
        ),
        NewData AS (
            SELECT Id, ROW_NUMBER() OVER (ORDER BY Id) AS rn
            FROM dbo.T120PlanComptable_Classe WHERE CompanyGUID = @CompanyGUID
        )
        INSERT INTO @MapT120 (OldId, NewId)
        SELECT o.Id, n.Id
        FROM OldData o
        INNER JOIN NewData n ON n.rn = o.rn;

        -- 5c : remettre les ParentId via le mapping
        UPDATE c
        SET c.ParentId = m.NewId
        FROM dbo.T120PlanComptable_Classe c
        INNER JOIN dbo.T120PlanComptable_Classe orig ON orig.CompanyGUID = @ModelGUID
        INNER JOIN @MapT120 mOld ON mOld.OldId = orig.Id AND mOld.NewId = c.Id
        INNER JOIN @MapT120 m ON m.OldId = orig.ParentId
        WHERE c.CompanyGUID = @CompanyGUID
          AND orig.ParentId IS NOT NULL;

        SELECT @nb = COUNT(*) FROM @MapT120;
        PRINT '✓ T120PlanComptable_Classe : ' + CAST(@nb AS VARCHAR(10)) + ' lignes copiées';


        -- ==========================================================
        -- ÉTAPE 6 : T121PlanComptable (pas d'IDENTITY)
        -- ==========================================================
        DECLARE @NextT121Id INT;
        SELECT @NextT121Id = ISNULL(MAX(Id) + 1, 1) FROM dbo.T121PlanComptable;

        -- Les alias QuickBooks vivent dans T122PlanComptableAlias sur la compagnie
        -- modèle seulement (T298) : rien à copier ici, la correspondance les lit
        -- par numéro de compte.
        INSERT INTO dbo.T121PlanComptable
            (Id, Compte, Nom, ClasseId, ClasseParentId, TypeBilan, Sens, Ordre, Actif, Systeme, Description, CompanyGUID)
        SELECT
            @NextT121Id - 1 + ROW_NUMBER() OVER (ORDER BY p.Id),
            p.Compte, p.Nom,
            mClasse.NewId,
            mParent.NewId,
            p.TypeBilan, p.Sens, p.Ordre, p.Actif, p.Systeme, p.Description,
            @CompanyGUID
        FROM dbo.T121PlanComptable p
        LEFT JOIN @MapT120 mClasse ON mClasse.OldId = p.ClasseId
        LEFT JOIN @MapT120 mParent ON mParent.OldId = p.ClasseParentId
        WHERE p.CompanyGUID = @ModelGUID
        ORDER BY p.Id;

        PRINT '✓ T121PlanComptable : ' + CAST(@@ROWCOUNT AS VARCHAR(10)) + ' lignes copiées';


        -- ==========================================================
        -- ÉTAPE 7 : T130Journaux (IDENTITY) - même technique mapping
        -- ==========================================================
        DECLARE @MapT130 TABLE (OldId INT NOT NULL, NewId INT NOT NULL);

        DECLARE @SrcT130 TABLE (rn INT NOT NULL, OldId INT NOT NULL);
        INSERT INTO @SrcT130 (rn, OldId)
        SELECT ROW_NUMBER() OVER (ORDER BY Id), Id
        FROM dbo.T130Journaux
        WHERE CompanyGUID = @ModelGUID;

        INSERT INTO dbo.T130Journaux (CompanyGUID, Code, Libelle, Type, Actif)
        SELECT @CompanyGUID, Code, Libelle, Type, Actif
        FROM dbo.T130Journaux
        WHERE CompanyGUID = @ModelGUID
          AND NOT EXISTS (SELECT 1 FROM dbo.T130Journaux d WHERE d.CompanyGUID = @CompanyGUID)
        ORDER BY Id;

        INSERT INTO @MapT130 (OldId, NewId)
        SELECT s.OldId, n.Id
        FROM @SrcT130 s
        INNER JOIN (
            SELECT Id, ROW_NUMBER() OVER (ORDER BY Id) AS rn
            FROM dbo.T130Journaux
            WHERE CompanyGUID = @CompanyGUID
        ) n ON n.rn = s.rn;

        SELECT @nb = COUNT(*) FROM @MapT130;
        PRINT '✓ T130Journaux : ' + CAST(@nb AS VARCHAR(10)) + ' lignes copiées';


        -- ==========================================================
        -- ÉTAPE 8 : T138EcrituresTemplate + T139TemplateLignes
        -- (Placeholder - à compléter quand structure connue)
        -- ==========================================================
        IF EXISTS (SELECT 1 FROM dbo.T138EcrituresTemplate WHERE CompanyGUID = @ModelGUID)
        BEGIN
            PRINT '⚠ T138EcrituresTemplate : données présentes dans le modèle mais structure non implémentée';
            PRINT '   (envoyer EXEC sp_columns T138EcrituresTemplate pour activer la copie)';
        END
        ELSE
        BEGIN
            PRINT 'ℹ T138EcrituresTemplate : aucune donnée dans la compagnie modèle (ignoré)';
        END


        END   -- @FairePlan

        IF @FaireExercice = 1
        BEGIN
        -- ==========================================================
        -- ÉTAPE 9 : T111Exercices
        --   La fin d'année fiscale est lue depuis les paramètres
        --   comptables (T100ParamComptable / T101ParamValues),
        --   copiés aux Étapes 3 et 4 pour @CompanyGUID.
        -- ==========================================================
        DECLARE @FiscalYearEnd DATE;

        SELECT @FiscalYearEnd = TRY_CONVERT(DATE, v.dVal)
        FROM dbo.T100ParamComptable p
        INNER JOIN dbo.T101ParamValues v
                ON v.T100Id = p.Id AND v.CompanyGUID = p.CompanyGUID
        WHERE p.CompanyGUID = @CompanyGUID
          AND p.ShortName   = N'FISCAL_YEAR_END';
       
      IF @FiscalYearEnd IS NULL
	    begin
            SET @FiscalYearEnd = DATEFROMPARTS(YEAR(GETDATE()), 12, 31);
			declare @T100Id int 
             select @T100Id = id  from [dbo].[T100ParamComptable] where ShortName = 'FISCAL_YEAR_END' and CompanyGUID =@CompanyGUID
			 -- DATE stockée dans la colonne typée dVal
			 update [dbo].[T101ParamValues] set dVal = @FiscalYearEnd   where [T100Id]  = @T100Id   and CompanyGUID =@CompanyGUID
		end

        IF @FiscalYearEnd IS NULL
        BEGIN
            RAISERROR('La valeur du paramètre FISCAL_YEAR_END est absente ou n''est pas une date valide (T101ParamValues.sVal).', 16, 1);
            RETURN;  -- XACT_ABORT + TRY/CATCH => rollback automatique
        END

        DECLARE @FiscalYear INT = YEAR(@FiscalYearEnd);
        DECLARE @FiscalStart DATE = DATEADD(DAY, 1, DATEADD(YEAR, -1, @FiscalYearEnd));
        DECLARE @ExerciceId INT;

        INSERT INTO dbo.T111Exercices (annee, date_debut, date_fin, statut, CompanyGUID)
        VALUES (@FiscalYear, @FiscalStart, @FiscalYearEnd, 'OUVERT', @CompanyGUID);

        SET @ExerciceId = SCOPE_IDENTITY();

        PRINT '✓ T111Exercices : exercice ' + CAST(@FiscalYear AS VARCHAR(4)) +
              ' (' + CONVERT(VARCHAR, @FiscalStart, 23) + ' → ' + CONVERT(VARCHAR, @FiscalYearEnd, 23) + ')' +
              ' [FISCAL_YEAR_END lu depuis T100/T101]';


        -- ==========================================================
        -- ÉTAPE 10 : T112Periodes (12 mois) — suit l'exercice fiscal
        -- ==========================================================
        DECLARE @MoisFR TABLE (Mois INT PRIMARY KEY, Libelle VARCHAR(50));
        INSERT INTO @MoisFR VALUES
            (1, 'Janvier'),   (2, 'Février'),   (3, 'Mars'),       (4, 'Avril'),
            (5, 'Mai'),       (6, 'Juin'),      (7, 'Juillet'),    (8, 'Août'),
            (9, 'Septembre'), (10,'Octobre'),   (11,'Novembre'),   (12,'Décembre');

        -- Générer les 12 mois de l'exercice à partir de @FiscalStart
        ;WITH Sequence AS (
            SELECT 0 AS Offset
            UNION ALL
            SELECT Offset + 1 FROM Sequence WHERE Offset < 11
        ),
        PeriodesExercice AS (
            SELECT
                Offset,
                DATEADD(MONTH, Offset, @FiscalStart) AS DateMois
            FROM Sequence
        )
        INSERT INTO dbo.T112Periodes (exercice_id, mois, statut, Libelle, CompanyGUID)
        SELECT
            @ExerciceId,
            MONTH(pe.DateMois),
            'OUVERTE',
            m.Libelle + ' ' + CAST(YEAR(pe.DateMois) AS VARCHAR(4)),
            @CompanyGUID
        FROM PeriodesExercice pe
        INNER JOIN @MoisFR m ON m.Mois = MONTH(pe.DateMois)
        ORDER BY pe.Offset;

        PRINT '✓ T112Periodes : 12 périodes créées (exercice ' +
              CONVERT(VARCHAR, @FiscalStart, 23) + ' → ' +
              CONVERT(VARCHAR, @FiscalYearEnd, 23) + ')';
        END   -- @FaireExercice


        COMMIT TRANSACTION;
        PRINT '';
        PRINT '=== INITIALISATION TERMINÉE AVEC SUCCÈS ===';
        PRINT 'CompanyGUID : ' + CAST(@CompanyGUID AS VARCHAR(50));

    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0
            ROLLBACK TRANSACTION;

        DECLARE @ErrMsg NVARCHAR(MAX) = ERROR_MESSAGE();
        DECLARE @ErrLine INT = ERROR_LINE();

        PRINT '❌ ERREUR à la ligne ' + CAST(@ErrLine AS VARCHAR(10)) + ' : ' + @ErrMsg;
        THROW;
    END CATCH
END
GO
-- =============================================================================
-- s0220RegisterUser
-- Inscription : crée la compagnie (T010Company = identité seule), l'utilisateur
-- admin, et un abonnement en attente de paiement.
-- Le NOM de l'entreprise saisi (@CompanyName) est désormais provisionné et écrit
-- dans les PARAMÈTRES (T101) LEGAL_NAME et TRADE_NAME — source unique — au lieu
-- de l'ancienne colonne T010Company.Name (supprimée).
-- =============================================================================
CREATE OR ALTER PROCEDURE [dbo].[s0220RegisterUser]
    @Email           NVARCHAR(200),
    @PasswordHash    NVARCHAR(500),
    @FirstName       NVARCHAR(100) = NULL,
    @LastName        NVARCHAR(100) = NULL,
    @CompanyName     NVARCHAR(100) = NULL,
    @Abonnement      VARCHAR(200)
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @NewUserId       INT = 0;
    DECLARE @NewCompanyGUID   UNIQUEIDENTIFIER = NULL;
    DECLARE @ActivationToken  UNIQUEIDENTIFIER = NULL;
    DECLARE @Errorcode        INT = 0;
    DECLARE @Model            UNIQUEIDENTIFIER = '00000000-0000-0000-0000-000000000001';

    -- Email déjà utilisé ?
    IF EXISTS (SELECT 1 FROM dbo.T015User WHERE Email = @Email AND IsDeleted = 0)
    BEGIN
        SET @Errorcode = 1;
        SELECT @NewUserId NewUserId, @NewCompanyGUID NewCompanyGUID, @ActivationToken ActivationToken, @Errorcode Errorcode;
        RETURN;
    END

    BEGIN TRY
        BEGIN TRANSACTION;

        -- 1. Créer la compagnie (identité seule)
        DECLARE @CompanyGUID UNIQUEIDENTIFIER = NEWID();

        INSERT INTO dbo.T010Company (CompanyGUID) VALUES (@CompanyGUID);

        -- 1b. Nom d'entreprise (repli : prénom+nom, puis « Mon entreprise »)
        DECLARE @CompName NVARCHAR(100) = NULLIF(LTRIM(RTRIM(ISNULL(@CompanyName, ''))), '');
        IF @CompName IS NULL
            SET @CompName = NULLIF(LTRIM(RTRIM(ISNULL(@FirstName, '') + ' ' + ISNULL(@LastName, ''))), '');
        IF @CompName IS NULL
            SET @CompName = N'Mon entreprise';

        -- 1c. Provisionner les paramètres de la compagnie (clone du modèle)
        INSERT INTO dbo.T100ParamComptable (ShortName, Name, ParamType, Categorie, Ordre, CompanyGUID)
        SELECT m.ShortName, m.Name, m.ParamType, m.Categorie, m.Ordre, @CompanyGUID
        FROM dbo.T100ParamComptable m
        WHERE m.CompanyGUID = @Model AND m.ShortName IS NOT NULL;

        INSERT INTO dbo.T101ParamValues (T100Id, CompanyGUID, iVal, sVal, dVal, fVal)
        SELECT c.Id, @CompanyGUID, vm.iVal, vm.sVal, vm.dVal, vm.fVal
        FROM dbo.T100ParamComptable c
        LEFT JOIN dbo.T100ParamComptable m ON m.CompanyGUID = @Model AND m.ShortName = c.ShortName
        LEFT JOIN dbo.T101ParamValues   vm ON vm.T100Id = m.Id AND vm.CompanyGUID = @Model
        WHERE c.CompanyGUID = @CompanyGUID AND c.ShortName IS NOT NULL;

        -- 1d. Écrire le nom saisi dans LEGAL_NAME et TRADE_NAME
        UPDATE v SET v.sVal = @CompName
        FROM dbo.T101ParamValues v INNER JOIN dbo.T100ParamComptable p ON p.Id = v.T100Id
        WHERE p.CompanyGUID = @CompanyGUID AND p.ShortName IN ('LEGAL_NAME', 'TRADE_NAME');

        -- 2. Token d'activation
        DECLARE @Token UNIQUEIDENTIFIER = NEWID();

        -- 3. Créer l'utilisateur (admin de sa compagnie)
        INSERT INTO dbo.T015User
            (CompanyGUID, Email, PasswordHash, FirstName, LastName,
             IsAdmin, IsAccountant, IsActive, IsEmailVerified,
             ActivationToken, ActivationExpires, CreatedBy)
        VALUES
            (@CompanyGUID, @Email, @PasswordHash, @FirstName, @LastName,
             1, 0, 0, 0,
             @Token, DATEADD(HOUR, 24, GETDATE()),
             N'self-registration');

        SET @NewUserId       = SCOPE_IDENTITY();
        SET @NewCompanyGUID  = @CompanyGUID;
        SET @ActivationToken = @Token;

        -- 4. Abonnement en attente de paiement
        INSERT INTO dbo.[T020Subscription] ([CompanyGUID], [UserId], [PlanCode], [Status], [Amount])
        VALUES (@CompanyGUID, @NewUserId, @Abonnement, 'Paiement', 0);

        COMMIT TRANSACTION;

        -- 5. (T533) Plan comptable par défaut dès l'inscription (avant, seulement au premier
        --    enregistrement des Paramètres). Non bloquant : l'import (s0752) le refait au besoin.
        BEGIN TRY
            EXEC dbo.s0500InitializeCompanyData @CompanyGUID = @CompanyGUID, @SansExercice = 1;
        END TRY
        BEGIN CATCH
            IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        END CATCH

        SELECT @NewUserId NewUserId, @NewCompanyGUID NewCompanyGUID, @ActivationToken ActivationToken, @Errorcode Errorcode;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        SET @Errorcode = 10000;
        SELECT @NewUserId NewUserId, @NewCompanyGUID NewCompanyGUID, @ActivationToken ActivationToken, @Errorcode Errorcode, ERROR_MESSAGE() ErrorMessage;
    END CATCH
END
GO
CREATE OR ALTER PROCEDURE [dbo].[s0752ChargerPlanComptableStaging]
    @CompanyGUID   UNIQUEIDENTIFIER,
    @SystemeSource VARCHAR(20),
    @ImportFileId  INT = NULL,
    @Lignes        NVARCHAR(MAX)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    IF @CompanyGUID IS NULL
        THROW 50302, 'Aucune compagnie : impossible de déposer un plan comptable.', 1;

    IF @ImportFileId IS NOT NULL
       AND NOT EXISTS (SELECT 1 FROM staging.ImportFiles
                        WHERE [Id] = @ImportFileId
                          AND ([CompanyGUID] IS NULL OR [CompanyGUID] = @CompanyGUID))
        THROW 50367, 'Le fichier d''importation n''appartient pas à cette compagnie.', 1;

    -- (T533) Sans plan par défaut, aucun compte de la source ne peut se relier : le créer d'abord.
    IF @CompanyGUID <> '00000000-0000-0000-0000-000000000001'
        EXEC dbo.s0500InitializeCompanyData @CompanyGUID = @CompanyGUID, @SansExercice = 1;

    BEGIN TRANSACTION;

    DELETE FROM staging.ImportPlanComptable WHERE [CompanyGUID] = @CompanyGUID;

    INSERT INTO staging.ImportPlanComptable
        ([CompanyGUID], [SystemeSource], [ImportFileId], [LigneNo],
         [CompteSource], [NomSource], [TypeSource], [SousTypeSource], [SoldeSource], [SensSource],
         [Compte], [Nom], [TypeNormalise], [Solde], [Sens],
         [CleSource], [TypeCle],
         [CreeLe], [ModifieLe], [DescriptionSource], [SousCompte], [NomComplet])
    SELECT
        @CompanyGUID, @SystemeSource, @ImportFileId, j.LigneNo,
        j.CompteSource, j.NomSource, j.TypeSource, NULLIF(j.SousTypeSource, ''), j.SoldeSource, j.SensSource,
        NULLIF(LEFT(LTRIM(RTRIM(ISNULL(j.Compte, ''))), 20), ''),
        NULLIF(LTRIM(RTRIM(ISNULL(j.Nom, ''))), ''),
        NULLIF(j.TypeNormalise, ''),
        j.Solde,
        j.Sens,
        COALESCE(
            NULLIF(LEFT(LTRIM(RTRIM(ISNULL(j.Compte, ''))), 20), ''),
            NULLIF(UPPER(LTRIM(RTRIM(ISNULL(j.Nom, '')))), '')),
        CASE WHEN NULLIF(LTRIM(RTRIM(ISNULL(j.Compte, ''))), '') IS NOT NULL
             THEN 'NUMERO' ELSE 'NOM' END,
        TRY_CONVERT(DATETIME, TRY_CONVERT(DATETIMEOFFSET, NULLIF(j.CreeLe, ''))),
        TRY_CONVERT(DATETIME, TRY_CONVERT(DATETIMEOFFSET, NULLIF(j.ModifieLe, ''))),
        NULLIF(j.DescriptionSource, ''),
        dbo.fImportBit(j.SousCompte),
        NULLIF(j.NomComplet, '')
    FROM OPENJSON(@Lignes)
         WITH (
            LigneNo           INT            '$.LigneNo',
            CompteSource      NVARCHAR(50)   '$.CompteSource',
            NomSource         NVARCHAR(200)  '$.NomSource',
            TypeSource        NVARCHAR(100)  '$.TypeSource',
            SousTypeSource    NVARCHAR(100)  '$.SousTypeSource',
            SoldeSource       NVARCHAR(50)   '$.SoldeSource',
            SensSource        NVARCHAR(20)   '$.SensSource',
            Compte            NVARCHAR(50)   '$.Compte',
            Nom               NVARCHAR(200)  '$.Nom',
            TypeNormalise     VARCHAR(20)    '$.TypeNormalise',
            Solde             DECIMAL(18,2)  '$.Solde',
            Sens              VARCHAR(10)    '$.Sens',
            CreeLe            NVARCHAR(40)   '$.CreeLe',
            ModifieLe         NVARCHAR(40)   '$.ModifieLe',
            DescriptionSource NVARCHAR(500)  '$.DescriptionSource',
            SousCompte        NVARCHAR(10)   '$.SousCompte',
            NomComplet        NVARCHAR(300)  '$.NomComplet'
         ) j;

    -- ── L'origine : par défaut ou ajouté ──────────────────────────────────
    DECLARE @Naissance DATETIME =
        (SELECT MIN([CreeLe]) FROM staging.ImportPlanComptable WHERE [CompanyGUID] = @CompanyGUID);

    UPDATE staging.ImportPlanComptable
       SET [Origine] = CASE WHEN [CreeLe] IS NULL THEN NULL
                            WHEN [CreeLe] <= DATEADD(MINUTE, 10, @Naissance) THEN 'DEFAUT'
                            ELSE 'AJOUTE' END
     WHERE [CompanyGUID] = @CompanyGUID;

    -- ── Verdicts ──────────────────────────────────────────────────────────
    UPDATE staging.ImportPlanComptable
       SET [Statut]   = 'INVALIDE',
           [Anomalie] = N'Ligne sans numéro ni nom de compte : rien ne permet de l''identifier.'
     WHERE [CompanyGUID] = @CompanyGUID
       AND [CleSource] IS NULL;

    ;WITH d AS (
        SELECT [Id],
               ROW_NUMBER() OVER (PARTITION BY [CleSource] ORDER BY [LigneNo]) AS rn,
               MIN([LigneNo])  OVER (PARTITION BY [CleSource])                 AS PremiereLigne
          FROM staging.ImportPlanComptable
         WHERE [CompanyGUID] = @CompanyGUID AND [Statut] = 'OK'
    )
    UPDATE p
       SET p.[Statut]   = 'DOUBLON_FICHIER',
           p.[Anomalie] = N'Même clé (« ' + p.[CleSource] + N' ») que la ligne '
                        + CAST(d.PremiereLigne AS NVARCHAR(20)) + N' du fichier.'
      FROM staging.ImportPlanComptable p
     INNER JOIN d ON d.[Id] = p.[Id]
     WHERE d.rn > 1;

    UPDATE p
       SET p.[PlanComptableId] = pc.[Id],
           p.[Statut]          = 'EXISTE',
           p.[Anomalie]        = N'Déjà au plan comptable : ' + pc.[Nom]
      FROM staging.ImportPlanComptable p
     INNER JOIN dbo.T121PlanComptable pc
             ON pc.[CompanyGUID] = p.[CompanyGUID]
            AND pc.[Compte] = p.[Compte]
     WHERE p.[CompanyGUID] = @CompanyGUID
       AND p.[Statut] = 'OK'
       AND p.[TypeCle] = 'NUMERO';

    UPDATE p
       SET p.[PlanComptableId] = n.[Id],
           p.[Statut]          = 'EXISTE',
           p.[Anomalie]        = N'Déjà au plan comptable : ' + n.[Compte] + N' - ' + n.[Nom]
      FROM staging.ImportPlanComptable p
     CROSS APPLY (
        SELECT TOP 1 pc.[Id], pc.[Compte], pc.[Nom]
          FROM dbo.T121PlanComptable pc
         CROSS APPLY (VALUES (pc.[Nom]), (pc.[NomFr]), (pc.[NomEn]), (pc.[NomEs])) AS l([Libelle])
         WHERE pc.[CompanyGUID] = p.[CompanyGUID]
           AND ISNULL(pc.[Actif], 1) = 1
           AND UPPER(LTRIM(RTRIM(l.[Libelle]))) = p.[CleSource]
           AND (p.[TypeNormalise] IS NULL
                OR dbo.fTypeBilanDeNature(p.[TypeNormalise]) IS NULL
                OR pc.[TypeBilan] = dbo.fTypeBilanDeNature(p.[TypeNormalise]))
         ORDER BY pc.[Compte]
     ) n
     WHERE p.[CompanyGUID] = @CompanyGUID
       AND p.[Statut] = 'OK'
       AND p.[TypeCle] = 'NOM';

    -- ── Les alias QuickBooks du plan par défaut (T292) ─────────────────────
    -- Un compte QBO dont le nom (FR ou EN) ou le sous-type est connu du plan
    -- modèle est lié d'office au compte de même numéro chez la compagnie.
    EXEC dbo.s0874ProposerParAliasQBO @CompanyGUID = @CompanyGUID, @Silencieux = 1;

    UPDATE p
       SET p.[Anomalie] = N'Même nom que ' + n.[Compte] + N' - ' + n.[Nom]
                        + N', mais d''une autre nature (' + ISNULL(p.[TypeNormalise], N'?')
                        + N' ici, ' + n.[TypeBilan] + N' au plan) : à décider.'
      FROM staging.ImportPlanComptable p
     CROSS APPLY (
        SELECT TOP 1 pc.[Compte], pc.[Nom], pc.[TypeBilan]
          FROM dbo.T121PlanComptable pc
         CROSS APPLY (VALUES (pc.[Nom]), (pc.[NomFr]), (pc.[NomEn]), (pc.[NomEs])) AS l([Libelle])
         WHERE pc.[CompanyGUID] = p.[CompanyGUID]
           AND ISNULL(pc.[Actif], 1) = 1
           AND UPPER(LTRIM(RTRIM(l.[Libelle]))) = p.[CleSource]
         ORDER BY pc.[Compte]
     ) n
     WHERE p.[CompanyGUID] = @CompanyGUID
       AND p.[Statut] = 'OK'
       AND p.[TypeCle] = 'NOM'
       AND p.[PlanComptableId] IS NULL
       AND p.[Anomalie] IS NULL;

    COMMIT TRANSACTION;

    SELECT COUNT(*)                                                                    AS [NbLignesLues],
           SUM(CASE WHEN [Statut] IN ('OK', 'EXISTE') THEN 1 ELSE 0 END)                AS [NbLignesRetenues],
           SUM(CASE WHEN [Statut] IN ('INVALIDE', 'DOUBLON_FICHIER') THEN 1 ELSE 0 END) AS [NbAnomalies],
           SUM(CASE WHEN [Origine] = 'AJOUTE' THEN 1 ELSE 0 END)                        AS [NbAjoutes],
           'CHARGE'                                                                     AS [Statut]
      FROM staging.ImportPlanComptable
     WHERE [CompanyGUID] = @CompanyGUID;
END
GO
