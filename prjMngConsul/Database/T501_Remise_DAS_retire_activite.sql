-- =============================================================================
-- T501 : une remise faite dans Comptabilité › Remises DAS retire aussi l'activité
--        « Remise des retenues à la source » du tableau de bord (ACT_DAS, T377).
--   s1123SyncRemiseDasTableauBord : note dans T209RemiseDAS chaque période de remise
--     du tableau de bord (fPeriodeDAS, fréquence SAL_REMISE_FREQ) terminée dont toutes
--     les paies sont remises — au fédéral, et au Québec pour les paies du Québec.
--     Une période sans paie à remettre (avant la première paie, mois sans paie) compte
--     comme remise : il n y a rien à y remettre.
--     Ces lignes portent la référence « PAIE-REMISE » ; si une remise est annulée et
--     qu'une paie de la période redevient à remettre, la ligne est retirée (l'activité
--     revient au prochain chargement du tableau de bord).
--   s1120EnregistrerRemiseDas / s1121AnnulerRemiseDas l'appellent (@UserId ajouté).
-- =============================================================================
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

CREATE OR ALTER PROCEDURE dbo.s1123SyncRemiseDasTableauBord
    @CompanyGUID UNIQUEIDENTIFIER,
    @RemiseLe    DATE = NULL,
    @UserId      INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @c INT = (SELECT TOP 1 Id FROM paie.Compagnie WHERE CompanyGUID = @CompanyGUID ORDER BY Id);
    IF @c IS NULL RETURN;
    DECLARE @Auj DATE = CAST(GETDATE() AS DATE);

    -- La plus ancienne paie encore à remettre (fédéral, ou Québec pour une paie du Québec)
    DECLARE @PlusAncienne DATE = (
        SELECT MIN(l.DatePaie)
          FROM paie.Paie p JOIN paie.LotPaie l ON l.Id = p.LotPaieId
         WHERE l.CompagnieId = @c AND l.Statut = 'C' AND p.Inclus = 1
           AND (p.RemiseFederaleId IS NULL OR (p.RemiseQuebecId IS NULL AND p.Province = N'QC')));

    -- Une remise annulée : les périodes notées automatiquement qui ne sont plus entièrement remises
    DELETE FROM dbo.T209RemiseDAS
     WHERE CompanyGUID = @CompanyGUID AND Reference = 'PAIE-REMISE'
       AND @PlusAncienne IS NOT NULL AND FinPeriode >= @PlusAncienne;

    -- Les périodes terminées des 400 derniers jours, entièrement remises, pas encore notées
    ;WITH Jours AS (
        SELECT TOP (400) DATEADD(DAY, -ROW_NUMBER() OVER (ORDER BY (SELECT NULL)), @Auj) AS Jour
          FROM sys.all_objects
    ), Periodes AS (
        SELECT DISTINCT p.Frequence, p.DebutPeriode, p.FinPeriode, p.DateLimite
          FROM Jours j CROSS APPLY dbo.fPeriodeDAS(@CompanyGUID, j.Jour) p
         WHERE p.FinPeriode < @Auj
    )
    INSERT INTO dbo.T209RemiseDAS (CompanyGUID, Frequence, DebutPeriode, FinPeriode, DateLimite, RemiseLe, Montant, Reference, CreatedBy)
    SELECT @CompanyGUID, p.Frequence, p.DebutPeriode, p.FinPeriode, p.DateLimite,
           ISNULL(@RemiseLe, @Auj), NULL, 'PAIE-REMISE', @UserId
      FROM Periodes p
     WHERE (@PlusAncienne IS NULL OR p.FinPeriode < @PlusAncienne)
       AND NOT EXISTS (SELECT 1 FROM dbo.T209RemiseDAS r
                        WHERE r.CompanyGUID = @CompanyGUID AND r.DebutPeriode = p.DebutPeriode AND r.FinPeriode = p.FinPeriode);
END
GO

CREATE OR ALTER PROCEDURE dbo.s1120EnregistrerRemiseDas
    @CompanyGUID  UNIQUEIDENTIFIER,
    @Gouvernement CHAR(1),
    @Fin          DATE,
    @DatePaiement DATE,
    @Reference    NVARCHAR(60) = NULL,
    @Utilisateur  NVARCHAR(256) = NULL,
    @UserId       INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    IF @Gouvernement NOT IN ('F', 'Q') THROW 51130, 'Gouvernement invalide.', 1;
    DECLARE @c INT = (SELECT TOP 1 Id FROM paie.Compagnie WHERE CompanyGUID = @CompanyGUID ORDER BY Id);
    IF @c IS NULL THROW 51131, 'Aucune paie pour cette compagnie.', 1;

    -- Rien à payer : on ne passe pas par paie.spRemise_Enregistrer (son ROLLBACK ne peut pas
    -- s'exécuter sous INSERT … EXEC).
    DECLARE @Solde TABLE (Montant DECIMAL(18,2), NbPaies INT, PlusAncienne DATE);
    INSERT INTO @Solde EXEC paie.spRemise_Solde @c = @c, @fin = @Fin, @g = @Gouvernement;
    IF ISNULL((SELECT TOP 1 NbPaies FROM @Solde), 0) = 0 BEGIN SELECT 0 AS RemiseId; RETURN; END;

    -- Virement / paiement électronique (pas de chèque : le numéro de chèque de la paie n'avance pas)
    DECLARE @R TABLE (Id INT);
    INSERT INTO @R EXEC paie.spRemise_Enregistrer @c = @c, @g = @Gouvernement, @fin = @Fin, @paiement = @DatePaiement,
         @parCheque = 0, @ref = @Reference, @u = @Utilisateur, @LibellesImpot = NULL;
    DECLARE @Id INT = ISNULL((SELECT TOP 1 Id FROM @R), 0);

    -- T501 : l'activité du tableau de bord
    IF @Id > 0 EXEC dbo.s1123SyncRemiseDasTableauBord @CompanyGUID = @CompanyGUID, @RemiseLe = @DatePaiement, @UserId = @UserId;

    SELECT @Id AS RemiseId;
END
GO

CREATE OR ALTER PROCEDURE dbo.s1121AnnulerRemiseDas
    @CompanyGUID UNIQUEIDENTIFIER,
    @RemiseId    INT,
    @UserId      INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @c INT = (SELECT TOP 1 Id FROM paie.Compagnie WHERE CompanyGUID = @CompanyGUID ORDER BY Id);
    DECLARE @Statut CHAR(1) = (SELECT Statut FROM paie.Remise WHERE Id = @RemiseId AND CompagnieId = @c);
    IF @Statut IS NULL THROW 51132, 'Remise introuvable.', 1;
    IF @Statut = 'A' THROW 51133, 'Cette remise est déjà annulée.', 1;
    EXEC paie.spRemise_Annuler @id = @RemiseId;
    -- T501 : l'activité du tableau de bord revient si la période n'est plus entièrement remise
    EXEC dbo.s1123SyncRemiseDasTableauBord @CompanyGUID = @CompanyGUID, @RemiseLe = NULL, @UserId = @UserId;
    SELECT @RemiseId AS RemiseId;
END
GO
