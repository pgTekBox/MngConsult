-- =============================================================================
-- T511 — Un import QuickBooks efface aussi toute la préparation
--
-- Demande du 2026-12-16 : avant de lire la source, l'import vide toute la
-- préparation (staging) de la compagnie — extractions Apideck, fichiers
-- déposés à la main, correspondances, propositions — comme « Recommencer
-- l'assistant » (T510). La date de début de l'exercice mémorisée (T407) est
-- gardée : l'extraction en a besoin.
--
--   s1135ViderPreparation @CompanyGUID, @Confirmation='VIDER' → Quoi, Nb
--   s1035ReinitialiserAvantImport : s1026 (comptabilité) puis s1135 (préparation)
-- =============================================================================
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

CREATE OR ALTER PROCEDURE [dbo].[s1135ViderPreparation]
    @CompanyGUID  UNIQUEIDENTIFIER,
    @Confirmation VARCHAR(20)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    IF @Confirmation IS NULL OR @Confirmation <> 'VIDER'
        THROW 51082, N'Vidage de la préparation non confirmé.', 1;
    IF @CompanyGUID IS NULL OR @CompanyGUID = '00000000-0000-0000-0000-000000000001'
        THROW 51081, N'Compagnie invalide.', 1;

    DECLARE @c UNIQUEIDENTIFIER = @CompanyGUID;
    DECLARE @av INT = 0;

    BEGIN TRANSACTION;

    -- Les enfants d'abord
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

    COMMIT TRANSACTION;

    SELECT CAST(N'Données en préparation effacées' AS NVARCHAR(80)) AS Quoi, @av AS Nb;
END
GO

CREATE OR ALTER PROCEDURE [dbo].[s1035ReinitialiserAvantImport]
    @CompanyGUID  UNIQUEIDENTIFIER,
    @Confirmation VARCHAR(20)
AS
BEGIN
    SET NOCOUNT ON;

    IF @Confirmation IS NULL OR @Confirmation <> 'IMPORTER'
        THROW 51080, N'Réinitialisation avant import non confirmée.', 1;

    EXEC dbo.s1026ReinitialiserReprise @CompanyGUID = @CompanyGUID, @Confirmation = 'REINITIALISER';
    -- T511 : toute la préparation repart vide aussi (la date de début T407 reste).
    EXEC dbo.s1135ViderPreparation @CompanyGUID = @CompanyGUID, @Confirmation = 'VIDER';
END
GO
