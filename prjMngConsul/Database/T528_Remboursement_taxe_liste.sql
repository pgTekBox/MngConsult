-- =============================================================================
-- T528 : rapport de taxes — le montant réellement reçu d'un remboursement, et la
--        liste des remboursements de taxes reçus.
--
--   T070RapportTaxe.MontantRecu : le montant du dépôt quand il diffère du rapport
--     (intérêts versés par le gouvernement, ou rajustement à la baisse).
--   s1150RecevoirRemboursementTaxe : nouveau @MontantRecu (facultatif). La banque est
--     débitée du montant reçu ; l'écart va à 4200 Revenus d'intérêts (reçu en plus)
--     ou à 6350 Divers (reçu en moins).
--   s1157ListRemboursementsTaxe : les remboursements de taxes reçus (statut PAYE,
--     total négatif), avec la date, la référence, le montant reçu et le rapprochement.
-- =============================================================================
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

IF COL_LENGTH('dbo.T070RapportTaxe', 'MontantRecu') IS NULL
    ALTER TABLE dbo.T070RapportTaxe ADD MontantRecu DECIMAL(15, 2) NULL;
GO

CREATE OR ALTER PROCEDURE dbo.s1150RecevoirRemboursementTaxe
    @CompanyGUID   UNIQUEIDENTIFIER,
    @RapportId     INT,
    @DateReception DATE,
    @Reference     VARCHAR(200) = NULL,
    @MontantRecu   DECIMAL(15, 2) = NULL,
    @UserId        INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @Statut VARCHAR(20), @Fin DATE,
            @TPS_Percue DECIMAL(15, 2), @TVQ_Percue DECIMAL(15, 2),
            @TPS_Nette DECIMAL(15, 2), @TVQ_Nette DECIMAL(15, 2);
    SELECT @Statut = [Statut], @Fin = [FinPeriode],
           @TPS_Percue = ISNULL([TPS_Percue], 0), @TVQ_Percue = ISNULL([TVQ_Percue], 0),
           @TPS_Nette = ISNULL([TPS_Nette], 0) + ISNULL([CTI_Ajustement], 0),
           @TVQ_Nette = ISNULL([TVQ_Nette], 0) + ISNULL([RTI_Ajustement], 0)
      FROM dbo.T070RapportTaxe
     WHERE [Id] = @RapportId AND [CompanyGUID] = @CompanyGUID;

    IF @Statut IS NULL THROW 51150, 'Rapport de taxes introuvable.', 1;
    IF @Statut = 'PAYE' THROW 51151, 'Ce remboursement est déjà marqué reçu.', 1;
    IF @TPS_Nette + @TVQ_Nette >= 0 THROW 51152, 'Ce rapport n''est pas en remboursement : utilisez « Marquer comme remis ».', 1;
    IF @Fin >= CAST(GETDATE() AS DATE) THROW 51153, 'La période n''est pas terminée.', 1;
    IF @MontantRecu IS NOT NULL AND @MontantRecu <= 0 THROW 51157, 'Le montant reçu doit être positif.', 1;
    DECLARE @Attendu DECIMAL(15, 2) = -(@TPS_Nette + @TVQ_Nette);
    DECLARE @Recu DECIMAL(15, 2) = ISNULL(@MontantRecu, @Attendu);
    DECLARE @Ecart DECIMAL(15, 2) = @Recu - @Attendu;

    DECLARE @JournauxId INT, @PeriodeId INT, @EcrituresId INT,
            @CompteTPS_VId INT, @CompteQST_VId INT, @CompteTPS_AId INT, @CompteQST_AId INT, @CompteBankId INT, @CompteEcartId INT;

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
    IF @PeriodeId IS NULL THROW 51154, 'Période comptable clôturée ou inexistante à la date de réception.', 1;

    -- Les comptes du plan de la compagnie (T445), comme sp_PayerDeclarationTaxe
    SELECT TOP 1 @CompteTPS_VId = [Id] FROM dbo.T121PlanComptable WHERE [Compte] = '2200' AND [Actif] = 1 AND ([CompanyGUID] = @CompanyGUID OR [CompanyGUID] IS NULL) ORDER BY CASE WHEN [CompanyGUID] = @CompanyGUID THEN 0 ELSE 1 END;
    SELECT TOP 1 @CompteQST_VId = [Id] FROM dbo.T121PlanComptable WHERE [Compte] = '2210' AND [Actif] = 1 AND ([CompanyGUID] = @CompanyGUID OR [CompanyGUID] IS NULL) ORDER BY CASE WHEN [CompanyGUID] = @CompanyGUID THEN 0 ELSE 1 END;
    SELECT TOP 1 @CompteTPS_AId = [Id] FROM dbo.T121PlanComptable WHERE [Compte] = '1450' AND [Actif] = 1 AND ([CompanyGUID] = @CompanyGUID OR [CompanyGUID] IS NULL) ORDER BY CASE WHEN [CompanyGUID] = @CompanyGUID THEN 0 ELSE 1 END;
    SELECT TOP 1 @CompteQST_AId = [Id] FROM dbo.T121PlanComptable WHERE [Compte] = '1460' AND [Actif] = 1 AND ([CompanyGUID] = @CompanyGUID OR [CompanyGUID] IS NULL) ORDER BY CASE WHEN [CompanyGUID] = @CompanyGUID THEN 0 ELSE 1 END;
    SELECT TOP 1 @CompteBankId  = [Id] FROM dbo.T121PlanComptable WHERE [Compte] = '1010' AND [Actif] = 1 AND ([CompanyGUID] = @CompanyGUID OR [CompanyGUID] IS NULL) ORDER BY CASE WHEN [CompanyGUID] = @CompanyGUID THEN 0 ELSE 1 END;

    IF @Ecart <> 0
        SELECT TOP 1 @CompteEcartId = [Id] FROM dbo.T121PlanComptable WHERE [Compte] = CASE WHEN @Ecart > 0 THEN '4200' ELSE '6350' END AND [Actif] = 1 AND ([CompanyGUID] = @CompanyGUID OR [CompanyGUID] IS NULL) ORDER BY CASE WHEN [CompanyGUID] = @CompanyGUID THEN 0 ELSE 1 END;
    IF @Ecart <> 0 AND @CompteEcartId IS NULL THROW 51158, 'Compte d''écart (4200 Revenus d''intérêts ou 6350 Divers) absent du plan comptable.', 1;

    IF @CompteTPS_VId IS NULL OR @CompteQST_VId IS NULL OR @CompteTPS_AId IS NULL OR @CompteQST_AId IS NULL OR @CompteBankId IS NULL
        THROW 51155, 'Comptes de taxes (2200, 2210, 1450, 1460) ou de banque (1010) absents du plan comptable.', 1;
    IF @JournauxId IS NULL THROW 51156, 'Aucun journal OD actif pour cette compagnie.', 1;

    BEGIN TRANSACTION;
    BEGIN TRY
        INSERT INTO dbo.T135Ecritures ([EcrituresGUID], [CompanyGUID], [JournauxId], [PeriodeId], [DateEcriture], [NumeroPiece],
                                       [Libelle], [Statut], [SourceType], [Created], [CreatedBy])
        VALUES (NEWID(), @CompanyGUID, @JournauxId, @PeriodeId, @DateReception, ISNULL(@Reference, 'TAXE-' + CAST(@RapportId AS VARCHAR)),
                'Remboursement de taxes reçu', 'BROUILLON', 'MANUEL', GETDATE(), @UserId);
        SET @EcrituresId = SCOPE_IDENTITY();

        -- Montant signé : positif = débit, négatif = crédit. La taxe nette est négative :
        -- la banque est débitée du remboursement, les comptes « à recevoir » sont crédités.
        DECLARE @Lignes TABLE (Ordre INT, PlanId INT, Libelle NVARCHAR(200), Montant DECIMAL(15, 2));
        INSERT INTO @Lignes VALUES
            (1, @CompteTPS_VId, N'TPS perçue — déclaration', @TPS_Percue),
            (2, @CompteQST_VId, N'TVQ perçue — déclaration', @TVQ_Percue),
            (3, @CompteTPS_AId, N'TPS payée (CTI)',          -(@TPS_Percue - @TPS_Nette)),
            (4, @CompteQST_AId, N'TVQ payée (RTI)',          -(@TVQ_Percue - @TVQ_Nette)),
            (5, @CompteBankId,  N'Remboursement de taxes reçu — ' + ISNULL(@Reference, ''), @Recu),
            (6, @CompteEcartId, CASE WHEN @Ecart > 0 THEN N'Intérêts sur remboursement de taxes' ELSE N'Écart sur remboursement de taxes' END, -@Ecart);

        INSERT INTO dbo.T136LignesEcriture ([LignesEcritureGUID], [EcrituresId], [PlanComptableId], [Libelle], [MontantDebit], [MontantCredit], [Ordre], [Created], [CreatedBy])
        SELECT NEWID(), @EcrituresId, PlanId, Libelle,
               CASE WHEN Montant > 0 THEN Montant ELSE 0 END,
               CASE WHEN Montant < 0 THEN -Montant ELSE 0 END,
               Ordre, GETDATE(), @UserId
          FROM @Lignes
         WHERE Montant <> 0 AND PlanId IS NOT NULL;

        UPDATE dbo.T135Ecritures SET [Statut] = 'VALIDEE', [ValidatedAt] = GETDATE(), [ValidatedBy] = @UserId WHERE [Id] = @EcrituresId;

        UPDATE dbo.T070RapportTaxe
           SET [Statut] = 'PAYE', [PayerLe] = @DateReception, [EcritureId] = @EcrituresId,
               [Reference] = NULLIF(LTRIM(RTRIM(ISNULL(@Reference, ''))), ''),
               [MontantRecu] = CASE WHEN @Ecart <> 0 THEN @Recu END
         WHERE [Id] = @RapportId AND [CompanyGUID] = @CompanyGUID;

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH

    SELECT @EcrituresId AS EcritureId, @Recu AS TotalRecu, @Ecart AS Ecart;
END
GO

CREATE OR ALTER PROCEDURE dbo.s1157ListRemboursementsTaxe
    @CompanyGUID UNIQUEIDENTIFIER
AS
BEGIN
    SET NOCOUNT ON;
    SELECT r.Id, r.DebutPeriode, r.FinPeriode, r.PayerLe, r.Reference, r.EcritureId,
           -(ISNULL(r.TPS_Nette, 0) + ISNULL(r.CTI_Ajustement, 0) + ISNULL(r.TVQ_Nette, 0) + ISNULL(r.RTI_Ajustement, 0)) AS MontantAttendu,
           ISNULL(r.MontantRecu, -(ISNULL(r.TPS_Nette, 0) + ISNULL(r.CTI_Ajustement, 0) + ISNULL(r.TVQ_Nette, 0) + ISNULL(r.RTI_Ajustement, 0))) AS MontantRecu,
           CAST(CASE WHEN EXISTS (SELECT 1 FROM dbo.T208ReleveLien l WHERE l.EcrituresId = r.EcritureId) THEN 1 ELSE 0 END AS BIT) AS Rapproche
      FROM dbo.T070RapportTaxe r
     WHERE r.CompanyGUID = @CompanyGUID AND r.Statut = 'PAYE'
       AND ISNULL(r.TPS_Nette, 0) + ISNULL(r.CTI_Ajustement, 0) + ISNULL(r.TVQ_Nette, 0) + ISNULL(r.RTI_Ajustement, 0) < 0
     ORDER BY r.PayerLe DESC, r.Id DESC;
END
GO

-- s1117 : l'annulation remet aussi MontantRecu à NULL
CREATE OR ALTER PROCEDURE dbo.s1117AnnulerRemiseTaxe
    @CompanyGUID UNIQUEIDENTIFIER,
    @RapportId   INT,
    @UserId      INT = NULL
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @Statut VARCHAR(20), @EcritureId INT, @Total DECIMAL(15, 2);
    SELECT @Statut = Statut, @EcritureId = EcritureId,
           @Total = ISNULL(TPS_Nette, 0) + ISNULL(CTI_Ajustement, 0) + ISNULL(TVQ_Nette, 0) + ISNULL(RTI_Ajustement, 0)
    FROM dbo.T070RapportTaxe WHERE Id = @RapportId AND CompanyGUID = @CompanyGUID;

    IF @Statut IS NULL THROW 51110, 'Rapport de taxes introuvable.', 1;
    IF @Statut NOT IN ('PAYE', 'FINALISE') THROW 51111, 'Ce rapport n''est ni remis ni produit : rien à annuler.', 1;
    IF @EcritureId IS NOT NULL AND EXISTS (SELECT 1 FROM dbo.T208ReleveLien WHERE EcrituresId = @EcritureId)
        THROW 51112, 'La remise est reliée au relevé bancaire : déliez-la d''abord.', 1;
    IF @EcritureId IS NOT NULL AND EXISTS (
        SELECT 1 FROM dbo.T135Ecritures e
        JOIN dbo.T112Periodes p ON p.id = e.PeriodeId
        JOIN dbo.T111Exercices ex ON ex.id = p.exercice_id
        WHERE e.Id = @EcritureId AND (p.statut <> 'OUVERTE' OR ex.statut <> 'OUVERT'))
        THROW 51113, 'La période comptable de la remise est clôturée.', 1;

    BEGIN TRANSACTION;
    BEGIN TRY
        IF @EcritureId IS NOT NULL
        BEGIN
            UPDATE dbo.T136LignesEcriture SET LettreCode = NULL, LettreDate = NULL
            WHERE EcrituresId = @EcritureId AND LettreCode IS NOT NULL;
            UPDATE dbo.T135Ecritures SET Statut = 'EXTOURNEE'
            WHERE Id = @EcritureId AND CompanyGUID = @CompanyGUID;
        END

        -- (T525) Un remboursement reçu annulé : la déclaration reste produite.
        UPDATE dbo.T070RapportTaxe
           SET Statut = CASE WHEN @Statut = 'PAYE' AND @Total < 0 THEN 'FINALISE' ELSE 'BROUILLON' END,
               PayerLe = NULL, EcritureId = NULL, Reference = NULL, MontantRecu = NULL
         WHERE Id = @RapportId AND CompanyGUID = @CompanyGUID;

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH

    SELECT @RapportId AS RapportId, @EcritureId AS EcritureId, @Statut AS StatutAvant;
END
GO
