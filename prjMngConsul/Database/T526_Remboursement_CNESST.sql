-- =============================================================================
-- T526 : la réception d'un remboursement de la CNESST.
--
--   Quand les versements périodiques (remis avec les DAS à Revenu Québec) dépassent
--   la cotisation de l'année, l'avis de cotisation de la CNESST donne un crédit,
--   remboursé par dépôt. Le montant réel est celui de l'avis : on le saisit.
--
--   T526CnesstRemboursement : une réception par compagnie et par année (RECU), ou
--     annulée (ANNULE).
--   s1151RecevoirRemboursementCnesst : écriture de réception (1010 Banque au débit,
--     2345 CNESST à payer au crédit), à la date de réception, et la ligne RECU.
--   s1152GetRemboursementCnesst : la réception de l'année (RECU), s'il y en a une.
--   s1153AnnulerRemboursementCnesst : retire les liens du relevé, extourne
--     l'écriture et passe la réception à ANNULE.
--   s1148ListRetraitsCNESSTReleve : @Depots = 1 cherche les ENTRÉES d'argent
--     de la CNESST (convention Plaid : montant négatif = entrée).
--   s1149ListPaiementsGouvReleve : le relevé repère aussi les dépôts de la CNESST.
-- =============================================================================
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

IF OBJECT_ID('dbo.T526CnesstRemboursement') IS NULL
BEGIN
    CREATE TABLE dbo.T526CnesstRemboursement (
        Id            INT IDENTITY(1, 1) NOT NULL CONSTRAINT PK_T526CnesstRemboursement PRIMARY KEY,
        CompanyGUID   UNIQUEIDENTIFIER NOT NULL,
        Annee         INT NOT NULL,
        Montant       DECIMAL(15, 2) NOT NULL,
        DateReception DATE NOT NULL,
        Reference     NVARCHAR(200) NULL,
        EcritureId    INT NULL,
        Statut        VARCHAR(10) NOT NULL CONSTRAINT DF_T526_Statut DEFAULT ('RECU'),
        Created       DATETIME NOT NULL CONSTRAINT DF_T526_Created DEFAULT (GETDATE()),
        CreatedBy     INT NULL,
        AnnuleLe      DATETIME NULL,
        AnnulePar     INT NULL
    );
    CREATE UNIQUE INDEX UX_T526_Recu ON dbo.T526CnesstRemboursement (CompanyGUID, Annee) WHERE Statut = 'RECU';
END
GO

CREATE OR ALTER PROCEDURE dbo.s1151RecevoirRemboursementCnesst
    @CompanyGUID   UNIQUEIDENTIFIER,
    @Annee         INT,
    @Montant       DECIMAL(15, 2),
    @DateReception DATE,
    @Reference     NVARCHAR(200) = NULL,
    @UserId        INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    IF @Montant IS NULL OR @Montant <= 0 THROW 51160, 'Le montant du remboursement doit être positif.', 1;
    IF EXISTS (SELECT 1 FROM dbo.T526CnesstRemboursement WHERE CompanyGUID = @CompanyGUID AND Annee = @Annee AND Statut = 'RECU')
        THROW 51161, 'Le remboursement de cette année est déjà marqué reçu.', 1;

    DECLARE @JournauxId INT, @PeriodeId INT, @EcrituresId INT, @CompteBankId INT, @CompteCnesstId INT;
    SELECT TOP 1 @JournauxId = [Id] FROM dbo.T130Journaux
     WHERE [Type] = 'OD' AND [Actif] = 1 AND ([CompanyGUID] = @CompanyGUID OR [CompanyGUID] IS NULL)
     ORDER BY CASE WHEN [CompanyGUID] = @CompanyGUID THEN 0 ELSE 1 END;

    EXEC dbo.s1085OuvrirExerciceSuivant @CompanyGUID, @DateReception;
    SELECT @PeriodeId = p.[id]
      FROM dbo.T112Periodes p
      JOIN dbo.T111Exercices ex ON ex.[id] = p.[exercice_id]
     WHERE p.[mois] = MONTH(@DateReception)
       AND @DateReception BETWEEN ex.[date_debut] AND ex.[date_fin]
       AND ex.[CompanyGUID] = @CompanyGUID
       AND p.[statut] = 'OUVERTE' AND ex.[statut] = 'OUVERT';
    IF @PeriodeId IS NULL THROW 51162, 'Période comptable clôturée ou inexistante à la date de réception.', 1;

    SELECT TOP 1 @CompteBankId = [Id] FROM dbo.T121PlanComptable WHERE [Compte] = '1010' AND [Actif] = 1 AND ([CompanyGUID] = @CompanyGUID OR [CompanyGUID] IS NULL) ORDER BY CASE WHEN [CompanyGUID] = @CompanyGUID THEN 0 ELSE 1 END;
    SELECT TOP 1 @CompteCnesstId = [Id] FROM dbo.T121PlanComptable WHERE [Compte] = '2345' AND [Actif] = 1 AND ([CompanyGUID] = @CompanyGUID OR [CompanyGUID] IS NULL) ORDER BY CASE WHEN [CompanyGUID] = @CompanyGUID THEN 0 ELSE 1 END;
    IF @CompteBankId IS NULL OR @CompteCnesstId IS NULL
        THROW 51163, 'Comptes 1010 (banque) ou 2345 (CNESST à payer) absents du plan comptable.', 1;
    IF @JournauxId IS NULL THROW 51164, 'Aucun journal OD actif pour cette compagnie.', 1;

    BEGIN TRANSACTION;
    BEGIN TRY
        INSERT INTO dbo.T135Ecritures ([EcrituresGUID], [CompanyGUID], [JournauxId], [PeriodeId], [DateEcriture], [NumeroPiece],
                                       [Libelle], [Statut], [SourceType], [Created], [CreatedBy])
        VALUES (NEWID(), @CompanyGUID, @JournauxId, @PeriodeId, @DateReception, LEFT(ISNULL(@Reference, 'CNESST-' + CAST(@Annee AS VARCHAR)), 50),
                'Remboursement CNESST reçu — ' + CAST(@Annee AS VARCHAR), 'BROUILLON', 'MANUEL', GETDATE(), @UserId);
        SET @EcrituresId = SCOPE_IDENTITY();

        INSERT INTO dbo.T136LignesEcriture ([LignesEcritureGUID], [EcrituresId], [PlanComptableId], [Libelle], [MontantDebit], [MontantCredit], [Ordre], [Created], [CreatedBy])
        VALUES (NEWID(), @EcrituresId, @CompteBankId,   LEFT(N'Remboursement CNESST ' + CAST(@Annee AS NVARCHAR) + N' — ' + ISNULL(@Reference, N''), 120), @Montant, 0, 1, GETDATE(), @UserId),
               (NEWID(), @EcrituresId, @CompteCnesstId, N'Crédit de cotisation CNESST ' + CAST(@Annee AS NVARCHAR), 0, @Montant, 2, GETDATE(), @UserId);

        UPDATE dbo.T135Ecritures SET [Statut] = 'VALIDEE', [ValidatedAt] = GETDATE(), [ValidatedBy] = @UserId WHERE [Id] = @EcrituresId;

        INSERT INTO dbo.T526CnesstRemboursement (CompanyGUID, Annee, Montant, DateReception, Reference, EcritureId, Statut, CreatedBy)
        VALUES (@CompanyGUID, @Annee, @Montant, @DateReception, NULLIF(LTRIM(RTRIM(ISNULL(@Reference, N''))), N''), @EcrituresId, 'RECU', @UserId);

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH

    SELECT @EcrituresId AS EcritureId, @Montant AS Montant;
END
GO

CREATE OR ALTER PROCEDURE dbo.s1152GetRemboursementCnesst
    @CompanyGUID UNIQUEIDENTIFIER,
    @Annee       INT
AS
BEGIN
    SET NOCOUNT ON;
    SELECT Id, Annee, Montant, DateReception, Reference, EcritureId,
           CAST(CASE WHEN EXISTS (SELECT 1 FROM dbo.T208ReleveLien l WHERE l.EcrituresId = r.EcritureId) THEN 1 ELSE 0 END AS BIT) AS Rapproche
      FROM dbo.T526CnesstRemboursement r
     WHERE CompanyGUID = @CompanyGUID AND Annee = @Annee AND Statut = 'RECU';
END
GO

CREATE OR ALTER PROCEDURE dbo.s1153AnnulerRemboursementCnesst
    @CompanyGUID UNIQUEIDENTIFIER,
    @Annee       INT,
    @UserId      INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    DECLARE @Id INT, @E INT;
    SELECT @Id = Id, @E = EcritureId FROM dbo.T526CnesstRemboursement
     WHERE CompanyGUID = @CompanyGUID AND Annee = @Annee AND Statut = 'RECU';
    IF @Id IS NULL THROW 51165, 'Aucun remboursement reçu pour cette année.', 1;
    IF @E IS NOT NULL AND EXISTS (
        SELECT 1 FROM dbo.T135Ecritures e
        JOIN dbo.T112Periodes p ON p.id = e.PeriodeId
        JOIN dbo.T111Exercices ex ON ex.id = p.exercice_id
        WHERE e.Id = @E AND (p.statut <> 'OUVERTE' OR ex.statut <> 'OUVERT'))
        THROW 51166, 'La période comptable de la réception est clôturée.', 1;

    DECLARE @Lignes TABLE (ReleveId INT);
    BEGIN TRANSACTION;
    BEGIN TRY
        IF @E IS NOT NULL
        BEGIN
            DELETE FROM dbo.T208ReleveLien OUTPUT deleted.ReleveId INTO @Lignes WHERE CompanyGUID = @CompanyGUID AND EcrituresId = @E;
            UPDATE dbo.T136LignesEcriture SET LettreCode = NULL, LettreDate = NULL WHERE EcrituresId = @E AND LettreCode IS NOT NULL;
            UPDATE dbo.T135Ecritures SET Statut = 'EXTOURNEE' WHERE Id = @E AND CompanyGUID = @CompanyGUID;
        END
        UPDATE dbo.T526CnesstRemboursement SET Statut = 'ANNULE', AnnuleLe = GETDATE(), AnnulePar = @UserId WHERE Id = @Id;
        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH

    -- La ligne du relevé redevient à rapprocher
    DECLARE @R INT;
    DECLARE c CURSOR LOCAL FAST_FORWARD FOR SELECT DISTINCT ReleveId FROM @Lignes;
    OPEN c; FETCH NEXT FROM c INTO @R;
    WHILE @@FETCH_STATUS = 0
    BEGIN
        EXEC dbo.s0991MajStatutReleve @CompanyGUID, @R;
        FETCH NEXT FROM c INTO @R;
    END
    CLOSE c; DEALLOCATE c;
END
GO

CREATE OR ALTER PROCEDURE dbo.s1148ListRetraitsCNESSTReleve
    @CompanyGUID UNIQUEIDENTIFIER,
    @Depuis      DATE,
    @Jusqu       DATE,
    @Depots      BIT = 0      -- (T526) 1 = les dépôts (remboursements)
AS
BEGIN
    SET NOCOUNT ON;
    SELECT t.Id, t.DateMouvement, t.Description, t.Reference, t.Montant
      FROM dbo.T142ReleveBancaire t
     WHERE t.CompanyGUID = @CompanyGUID
       AND ((@Depots = 0 AND t.Montant > 0) OR (@Depots = 1 AND t.Montant < 0))
       AND t.DateMouvement BETWEEN @Depuis AND @Jusqu
       AND ISNULL(t.Statut, '') NOT IN ('Ignoré', 'Ignore')
       AND dbo.fReleveRelie(t.Id) < 0.005
       AND (UPPER(t.Description) LIKE '%CNESST%' OR UPPER(t.Description) LIKE '%CSST%'
            OR UPPER(t.Description) LIKE '%COMMISSION DES NORMES%' OR UPPER(t.Description) LIKE '%SANTE ET DE LA SECURITE DU TRAVAIL%'
            OR UPPER(t.Description) LIKE '%SANTÉ ET DE LA SÉCURITÉ DU TRAVAIL%')
     ORDER BY t.DateMouvement, t.Id;
END
GO

CREATE OR ALTER PROCEDURE dbo.s1149ListPaiementsGouvReleve
    @CompanyGUID UNIQUEIDENTIFIER
AS
BEGIN
    SET NOCOUNT ON;
    SELECT x.Id, x.Organisme, x.DateMouvement, x.Montant,
           (SELECT TOP 1 r.FinPeriode
              FROM dbo.T070RapportTaxe r
             WHERE r.CompanyGUID = @CompanyGUID
               AND x.Organisme IN ('RQ', 'ARC')
               AND ISNULL(r.Statut, '') <> 'PAYE'
               -- une sortie : un rapport pas encore remis ni produit ; un dépôt : un rapport en remboursement, produit ou non
               AND (x.Montant < 0 OR ISNULL(r.Statut, '') <> 'FINALISE')
               AND r.FinPeriode <= x.DateMouvement
               AND (ABS(ISNULL(r.TPS_Nette, 0) + ISNULL(r.TVQ_Nette, 0) - x.Montant) <= 0.01
                    OR ABS(ISNULL(r.TPS_Nette, 0) - x.Montant) <= 0.01
                    OR ABS(ISNULL(r.TVQ_Nette, 0) - x.Montant) <= 0.01)
             ORDER BY r.FinPeriode DESC) AS RapportFin
      FROM (SELECT t.Id, t.DateMouvement, t.Montant, dbo.fOrganismeGouvReleve(t.Description) AS Organisme
              FROM dbo.T142ReleveBancaire t
             WHERE t.CompanyGUID = @CompanyGUID
               AND t.Montant <> 0
               AND ISNULL(t.Statut, '') NOT IN ('Ignoré', 'Ignore')
               AND dbo.fReleveRelie(t.Id) < 0.005) x
     WHERE x.Organisme IS NOT NULL;   -- (T526) les dépôts de la CNESST aussi (remboursements)
END
GO
