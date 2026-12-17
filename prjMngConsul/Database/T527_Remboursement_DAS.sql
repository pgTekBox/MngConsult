-- =============================================================================
-- T527 : la réception d'un remboursement d'excédent de DAS (retenues à la source).
--
--   Un versement en trop (paiement en double, erreur, rapprochement de fin d'année)
--   est appliqué aux remises suivantes ou remboursé par l'ARC (fédéral, F) ou par
--   Revenu Québec (Q). Le montant réel est celui de l'avis : on le saisit.
--
--   T527DasRemboursement : les remboursements reçus (RECU) ou annulés (ANNULE).
--   s1154RecevoirRemboursementDas : écriture de réception (1010 Banque au débit ;
--     2300 Impôt fédéral retenu ou 2305 Impôt provincial retenu au crédit), à la
--     date de réception, et la ligne RECU.
--   s1155ListRemboursementsDas : les remboursements de la compagnie, du plus récent.
--   s1156AnnulerRemboursementDas : retire les liens du relevé, extourne l'écriture,
--     passe la ligne à ANNULE.
-- =============================================================================
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

IF OBJECT_ID('dbo.T527DasRemboursement') IS NULL
BEGIN
    CREATE TABLE dbo.T527DasRemboursement (
        Id            INT IDENTITY(1, 1) NOT NULL CONSTRAINT PK_T527DasRemboursement PRIMARY KEY,
        CompanyGUID   UNIQUEIDENTIFIER NOT NULL,
        Gouvernement  CHAR(1) NOT NULL,           -- F = ARC, Q = Revenu Québec
        Montant       DECIMAL(15, 2) NOT NULL,
        DateReception DATE NOT NULL,
        Reference     NVARCHAR(200) NULL,
        EcritureId    INT NULL,
        Statut        VARCHAR(10) NOT NULL CONSTRAINT DF_T527_Statut DEFAULT ('RECU'),
        Created       DATETIME NOT NULL CONSTRAINT DF_T527_Created DEFAULT (GETDATE()),
        CreatedBy     INT NULL,
        AnnuleLe      DATETIME NULL,
        AnnulePar     INT NULL
    );
    CREATE INDEX IX_T527_Company ON dbo.T527DasRemboursement (CompanyGUID, DateReception);
END
GO

CREATE OR ALTER PROCEDURE dbo.s1154RecevoirRemboursementDas
    @CompanyGUID   UNIQUEIDENTIFIER,
    @Gouvernement  CHAR(1),
    @Montant       DECIMAL(15, 2),
    @DateReception DATE,
    @Reference     NVARCHAR(200) = NULL,
    @UserId        INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    IF @Gouvernement NOT IN ('F', 'Q') THROW 51170, 'Gouvernement invalide.', 1;
    IF @Montant IS NULL OR @Montant <= 0 THROW 51171, 'Le montant du remboursement doit être positif.', 1;

    DECLARE @JournauxId INT, @PeriodeId INT, @EcrituresId INT, @CompteBankId INT, @CompteDasId INT;
    DECLARE @Compte VARCHAR(10) = CASE WHEN @Gouvernement = 'F' THEN '2300' ELSE '2305' END;
    DECLARE @Org NVARCHAR(30) = CASE WHEN @Gouvernement = 'F' THEN N'ARC' ELSE N'Revenu Québec' END;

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
    IF @PeriodeId IS NULL THROW 51172, 'Période comptable clôturée ou inexistante à la date de réception.', 1;

    SELECT TOP 1 @CompteBankId = [Id] FROM dbo.T121PlanComptable WHERE [Compte] = '1010' AND [Actif] = 1 AND ([CompanyGUID] = @CompanyGUID OR [CompanyGUID] IS NULL) ORDER BY CASE WHEN [CompanyGUID] = @CompanyGUID THEN 0 ELSE 1 END;
    SELECT TOP 1 @CompteDasId = [Id] FROM dbo.T121PlanComptable WHERE [Compte] = @Compte AND [Actif] = 1 AND ([CompanyGUID] = @CompanyGUID OR [CompanyGUID] IS NULL) ORDER BY CASE WHEN [CompanyGUID] = @CompanyGUID THEN 0 ELSE 1 END;
    IF @CompteBankId IS NULL OR @CompteDasId IS NULL
        THROW 51173, 'Comptes 1010 (banque), 2300 ou 2305 (impôt retenu) absents du plan comptable.', 1;
    IF @JournauxId IS NULL THROW 51174, 'Aucun journal OD actif pour cette compagnie.', 1;

    DECLARE @Id INT;
    BEGIN TRANSACTION;
    BEGIN TRY
        INSERT INTO dbo.T135Ecritures ([EcrituresGUID], [CompanyGUID], [JournauxId], [PeriodeId], [DateEcriture], [NumeroPiece],
                                       [Libelle], [Statut], [SourceType], [Created], [CreatedBy])
        VALUES (NEWID(), @CompanyGUID, @JournauxId, @PeriodeId, @DateReception, LEFT(ISNULL(@Reference, N'DAS-' + @Gouvernement), 50),
                N'Remboursement d''excédent de DAS reçu — ' + @Org, 'BROUILLON', 'MANUEL', GETDATE(), @UserId);
        SET @EcrituresId = SCOPE_IDENTITY();

        INSERT INTO dbo.T136LignesEcriture ([LignesEcritureGUID], [EcrituresId], [PlanComptableId], [Libelle], [MontantDebit], [MontantCredit], [Ordre], [Created], [CreatedBy])
        VALUES (NEWID(), @EcrituresId, @CompteBankId, LEFT(N'Remboursement DAS ' + @Org + N' — ' + ISNULL(@Reference, N''), 120), @Montant, 0, 1, GETDATE(), @UserId),
               (NEWID(), @EcrituresId, @CompteDasId,  LEFT(N'Excédent de DAS remboursé — ' + @Org, 120), 0, @Montant, 2, GETDATE(), @UserId);

        UPDATE dbo.T135Ecritures SET [Statut] = 'VALIDEE', [ValidatedAt] = GETDATE(), [ValidatedBy] = @UserId WHERE [Id] = @EcrituresId;

        INSERT INTO dbo.T527DasRemboursement (CompanyGUID, Gouvernement, Montant, DateReception, Reference, EcritureId, Statut, CreatedBy)
        VALUES (@CompanyGUID, @Gouvernement, @Montant, @DateReception, NULLIF(LTRIM(RTRIM(ISNULL(@Reference, N''))), N''), @EcrituresId, 'RECU', @UserId);
        SET @Id = SCOPE_IDENTITY();

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH

    SELECT @Id AS Id, @EcrituresId AS EcritureId, @Montant AS Montant;
END
GO

CREATE OR ALTER PROCEDURE dbo.s1155ListRemboursementsDas
    @CompanyGUID UNIQUEIDENTIFIER
AS
BEGIN
    SET NOCOUNT ON;
    SELECT r.Id, r.Gouvernement, r.Montant, r.DateReception, r.Reference, r.EcritureId, r.Statut,
           CAST(CASE WHEN EXISTS (SELECT 1 FROM dbo.T208ReleveLien l WHERE l.EcrituresId = r.EcritureId) THEN 1 ELSE 0 END AS BIT) AS Rapproche
      FROM dbo.T527DasRemboursement r
     WHERE r.CompanyGUID = @CompanyGUID
     ORDER BY r.DateReception DESC, r.Id DESC;
END
GO

CREATE OR ALTER PROCEDURE dbo.s1156AnnulerRemboursementDas
    @CompanyGUID UNIQUEIDENTIFIER,
    @Id          INT,
    @UserId      INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    DECLARE @E INT, @Statut VARCHAR(10);
    SELECT @E = EcritureId, @Statut = Statut FROM dbo.T527DasRemboursement WHERE Id = @Id AND CompanyGUID = @CompanyGUID;
    IF @Statut IS NULL THROW 51175, 'Remboursement introuvable.', 1;
    IF @Statut <> 'RECU' THROW 51176, 'Ce remboursement est déjà annulé.', 1;
    IF @E IS NOT NULL AND EXISTS (
        SELECT 1 FROM dbo.T135Ecritures e
        JOIN dbo.T112Periodes p ON p.id = e.PeriodeId
        JOIN dbo.T111Exercices ex ON ex.id = p.exercice_id
        WHERE e.Id = @E AND (p.statut <> 'OUVERTE' OR ex.statut <> 'OUVERT'))
        THROW 51177, 'La période comptable de la réception est clôturée.', 1;

    DECLARE @Lignes TABLE (ReleveId INT);
    BEGIN TRANSACTION;
    BEGIN TRY
        IF @E IS NOT NULL
        BEGIN
            DELETE FROM dbo.T208ReleveLien OUTPUT deleted.ReleveId INTO @Lignes WHERE CompanyGUID = @CompanyGUID AND EcrituresId = @E;
            UPDATE dbo.T136LignesEcriture SET LettreCode = NULL, LettreDate = NULL WHERE EcrituresId = @E AND LettreCode IS NOT NULL;
            UPDATE dbo.T135Ecritures SET Statut = 'EXTOURNEE' WHERE Id = @E AND CompanyGUID = @CompanyGUID;
        END
        UPDATE dbo.T527DasRemboursement SET Statut = 'ANNULE', AnnuleLe = GETDATE(), AnnulePar = @UserId WHERE Id = @Id;
        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH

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
