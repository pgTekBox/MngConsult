-- =============================================================================
-- T525 : la réception d'un remboursement de taxes (TPS/TVQ, TPS/TVH).
--
--   s1150RecevoirRemboursementTaxe : un rapport de taxe en remboursement (total
--     négatif), à produire ou produit, dont la période est terminée : passe
--     l'écriture de réception (la banque reçoit le remboursement, les comptes de
--     taxes sont soldés, comme l'écriture de remise mais en sens inverse) et
--     marque le rapport « PAYE » (affiché « Remboursé »).
--   s1117AnnulerRemiseTaxe : l'annulation d'un remboursement reçu remet le
--     rapport « produit » (FINALISE) plutôt que « à produire ».
--   s1145ListRetraitsGouvReleve : un montant négatif cherche une ENTRÉE d'argent
--     (convention Plaid : négatif = entrée) — le dépôt du remboursement.
--   s1149ListPaiementsGouvReleve : le relevé repère aussi les dépôts de Revenu
--     Québec et de l'ARC (colonne Montant pour le sens) ; un dépôt se relie au
--     rapport en remboursement du même montant, à produire ou produit.
-- =============================================================================
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

CREATE OR ALTER PROCEDURE dbo.s1150RecevoirRemboursementTaxe
    @CompanyGUID   UNIQUEIDENTIFIER,
    @RapportId     INT,
    @DateReception DATE,
    @Reference     VARCHAR(200) = NULL,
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

    DECLARE @JournauxId INT, @PeriodeId INT, @EcrituresId INT,
            @CompteTPS_VId INT, @CompteQST_VId INT, @CompteTPS_AId INT, @CompteQST_AId INT, @CompteBankId INT;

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
            (5, @CompteBankId,  N'Remboursement de taxes reçu — ' + ISNULL(@Reference, ''), -(@TPS_Nette + @TVQ_Nette));

        INSERT INTO dbo.T136LignesEcriture ([LignesEcritureGUID], [EcrituresId], [PlanComptableId], [Libelle], [MontantDebit], [MontantCredit], [Ordre], [Created], [CreatedBy])
        SELECT NEWID(), @EcrituresId, PlanId, Libelle,
               CASE WHEN Montant > 0 THEN Montant ELSE 0 END,
               CASE WHEN Montant < 0 THEN -Montant ELSE 0 END,
               Ordre, GETDATE(), @UserId
          FROM @Lignes
         WHERE Montant <> 0;

        UPDATE dbo.T135Ecritures SET [Statut] = 'VALIDEE', [ValidatedAt] = GETDATE(), [ValidatedBy] = @UserId WHERE [Id] = @EcrituresId;

        UPDATE dbo.T070RapportTaxe
           SET [Statut] = 'PAYE', [PayerLe] = @DateReception, [EcritureId] = @EcrituresId,
               [Reference] = NULLIF(LTRIM(RTRIM(ISNULL(@Reference, ''))), '')
         WHERE [Id] = @RapportId AND [CompanyGUID] = @CompanyGUID;

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH

    SELECT @EcrituresId AS EcritureId, -(@TPS_Nette + @TVQ_Nette) AS TotalRecu;
END
GO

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
               PayerLe = NULL, EcritureId = NULL, Reference = NULL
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

CREATE OR ALTER PROCEDURE dbo.s1145ListRetraitsGouvReleve
    @CompanyGUID UNIQUEIDENTIFIER,
    @Organisme   VARCHAR(10),          -- 'RQ' | 'ARC'
    @Montant     DECIMAL(15, 2),       -- (T525) négatif = un dépôt (remboursement)
    @Depuis      DATE
AS
BEGIN
    SET NOCOUNT ON;
    SELECT t.Id, t.DateMouvement, t.Description, t.Reference, t.Montant
      FROM dbo.T142ReleveBancaire t
     WHERE t.CompanyGUID = @CompanyGUID
       AND SIGN(t.Montant) = SIGN(@Montant)
       AND ABS(t.Montant - @Montant) <= 0.01
       AND t.DateMouvement >= @Depuis
       AND ISNULL(t.Statut, '') NOT IN ('Ignoré', 'Ignore')
       AND dbo.fReleveRelie(t.Id) < 0.005
       AND (
             (@Organisme = 'RQ' AND (UPPER(t.Description) LIKE '%REVENU QU%' OR UPPER(t.Description) LIKE '%REVENUQU%'
                                  OR UPPER(t.Description) LIKE '%MINISTRE DU REVENU%' OR UPPER(t.Description) LIKE '%MRQ%'))
          OR (@Organisme = 'ARC' AND (UPPER(t.Description) LIKE '%RECEIVER GEN%' OR UPPER(t.Description) LIKE '%RECEVEUR G%'
                                  OR UPPER(t.Description) LIKE '%CANADA REVENUE%' OR UPPER(t.Description) LIKE '%AGENCE DU REVENU%'
                                  OR UPPER(t.Description) LIKE '%GOVT CANADA%' OR UPPER(t.Description) LIKE '%GOUV%CANADA%'
                                  OR UPPER(t.Description) LIKE 'ARC %' OR UPPER(t.Description) LIKE '% ARC %'
                                  OR UPPER(t.Description) LIKE 'CRA %' OR UPPER(t.Description) LIKE '% CRA %'))
           )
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
     WHERE x.Organisme IS NOT NULL
       AND (x.Montant > 0 OR x.Organisme IN ('RQ', 'ARC'));   -- (T525) les dépôts : remboursements de taxes seulement
END
GO
