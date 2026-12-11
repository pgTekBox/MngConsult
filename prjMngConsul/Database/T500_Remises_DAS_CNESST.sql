-- =============================================================================
-- T500 : pages Comptabilité › Remises DAS (wbfRemisesDAS) et CNESST (wbfCNESST)
--        de l'ERP, sur les paies de 60secPaie (schéma paie, même base).
--   La compagnie de paie est celle dont paie.Compagnie.CompanyGUID = la compagnie
--   de l'ERP : toutes les procédures partent du CompanyGUID (isolation).
--   Les règles de calcul restent celles de 60secPaie (paie.spRemise_*,
--   paie.fnRemiseLignes, paie.spCNESST_*) : rien n'est recopié.
--   s1118GetRemisesDasPaie     : compagnie, soldes F / Q, historique
--   s1119GetLignesRemiseDas    : lignes et solde d'une remise à faire (rien n'est écrit)
--   s1120EnregistrerRemiseDas  : enregistre le paiement (paie.spRemise_Enregistrer, virement)
--   s1121AnnulerRemiseDas      : annule une remise (paie.spRemise_Annuler)
--   s1122GetCNESSTPaie         : CNESST de l'année : compagnie, par mois, par unité,
--                                versements payés, années disponibles
-- =============================================================================
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

CREATE OR ALTER PROCEDURE dbo.s1118GetRemisesDasPaie
    @CompanyGUID UNIQUEIDENTIFIER
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @c INT = (SELECT TOP 1 Id FROM paie.Compagnie WHERE CompanyGUID = @CompanyGUID ORDER BY Id);

    SELECT Id, Nom, NumeroEntrepriseFederal, NumeroIdentificationRQ,
           FrequenceRemiseFederale, FrequenceRemiseQuebec, Province
      FROM paie.Compagnie WHERE Id = @c;

    DECLARE @Soldes TABLE (Montant DECIMAL(18,2), NbPaies INT, PlusAncienne DATE);
    DECLARE @R TABLE (Gouvernement CHAR(1), Montant DECIMAL(18,2), NbPaies INT, PlusAncienne DATE);
    IF @c IS NOT NULL
    BEGIN
        INSERT INTO @Soldes EXEC paie.spRemise_Solde @c = @c, @fin = '9999-12-31', @g = 'F';
        INSERT INTO @R SELECT 'F', Montant, NbPaies, PlusAncienne FROM @Soldes;
        DELETE FROM @Soldes;
        INSERT INTO @Soldes EXEC paie.spRemise_Solde @c = @c, @fin = '9999-12-31', @g = 'Q';
        INSERT INTO @R SELECT 'Q', Montant, NbPaies, PlusAncienne FROM @Soldes;
    END
    SELECT Gouvernement, Montant, NbPaies, PlusAncienne FROM @R;

    -- Les dates de paie des paies non remises (pour proposer les fins de période)
    SELECT DISTINCT g.Gouvernement, l.DatePaie
      FROM paie.Paie p JOIN paie.LotPaie l ON l.Id = p.LotPaieId
     CROSS APPLY (SELECT 'F' AS Gouvernement WHERE p.RemiseFederaleId IS NULL
                  UNION ALL SELECT 'Q' WHERE p.RemiseQuebecId IS NULL AND p.Province = N'QC') g
     WHERE l.CompagnieId = @c AND l.Statut = 'C' AND p.Inclus = 1
     ORDER BY g.Gouvernement, l.DatePaie;

    SELECT Id, Gouvernement, DateFinPeriode, DatePaiement, ModePaiement, NumeroCheque, Reference,
           Total, RemunerationBrute, NbPaies, Statut, CreePar, DateCreation
      FROM paie.Remise WHERE CompagnieId = @c
     ORDER BY DatePaiement DESC, Id DESC;
END
GO

CREATE OR ALTER PROCEDURE dbo.s1119GetLignesRemiseDas
    @CompanyGUID  UNIQUEIDENTIFIER,
    @Gouvernement CHAR(1),
    @Fin          DATE
AS
BEGIN
    SET NOCOUNT ON;
    IF @Gouvernement NOT IN ('F', 'Q') THROW 51130, 'Gouvernement invalide.', 1;
    DECLARE @c INT = (SELECT TOP 1 Id FROM paie.Compagnie WHERE CompanyGUID = @CompanyGUID ORDER BY Id);
    IF @c IS NULL THROW 51131, 'Aucune paie pour cette compagnie.', 1;

    SELECT Code, Libelle, Ordre, Montant FROM paie.fnRemiseLignes(@Gouvernement, @c, @Fin, NULL, NULL) ORDER BY Ordre;
    EXEC paie.spRemise_Solde @c = @c, @fin = @Fin, @g = @Gouvernement;
END
GO

CREATE OR ALTER PROCEDURE dbo.s1120EnregistrerRemiseDas
    @CompanyGUID  UNIQUEIDENTIFIER,
    @Gouvernement CHAR(1),
    @Fin          DATE,
    @DatePaiement DATE,
    @Reference    NVARCHAR(60) = NULL,
    @Utilisateur  NVARCHAR(256) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    IF @Gouvernement NOT IN ('F', 'Q') THROW 51130, 'Gouvernement invalide.', 1;
    DECLARE @c INT = (SELECT TOP 1 Id FROM paie.Compagnie WHERE CompanyGUID = @CompanyGUID ORDER BY Id);
    IF @c IS NULL THROW 51131, 'Aucune paie pour cette compagnie.', 1;
    -- Virement / paiement électronique (pas de chèque : le numéro de chèque de la paie n'avance pas)
    EXEC paie.spRemise_Enregistrer @c = @c, @g = @Gouvernement, @fin = @Fin, @paiement = @DatePaiement,
         @parCheque = 0, @ref = @Reference, @u = @Utilisateur, @LibellesImpot = NULL;
END
GO

CREATE OR ALTER PROCEDURE dbo.s1121AnnulerRemiseDas
    @CompanyGUID UNIQUEIDENTIFIER,
    @RemiseId    INT
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @c INT = (SELECT TOP 1 Id FROM paie.Compagnie WHERE CompanyGUID = @CompanyGUID ORDER BY Id);
    DECLARE @Statut CHAR(1) = (SELECT Statut FROM paie.Remise WHERE Id = @RemiseId AND CompagnieId = @c);
    IF @Statut IS NULL THROW 51132, 'Remise introuvable.', 1;
    IF @Statut = 'A' THROW 51133, 'Cette remise est déjà annulée.', 1;
    EXEC paie.spRemise_Annuler @id = @RemiseId;
    SELECT @RemiseId AS RemiseId;
END
GO

CREATE OR ALTER PROCEDURE dbo.s1122GetCNESSTPaie
    @CompanyGUID UNIQUEIDENTIFIER,
    @Annee       INT
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @c INT = (SELECT TOP 1 Id FROM paie.Compagnie WHERE CompanyGUID = @CompanyGUID ORDER BY Id);

    SELECT Id, Nom, TauxCNESST, Province FROM paie.Compagnie WHERE Id = @c;

    SELECT MONTH(l.DatePaie) AS Mois, SUM(p.GainsCNESST) AS Assurable, SUM(p.EmployeurCNESST) AS Cotisation
      FROM paie.Paie p JOIN paie.LotPaie l ON l.Id = p.LotPaieId
     WHERE l.CompagnieId = @c AND l.Statut = 'C' AND p.Inclus = 1 AND YEAR(l.DatePaie) = @Annee AND p.Province = N'QC'
     GROUP BY MONTH(l.DatePaie) ORDER BY Mois;

    SELECT ISNULL(u.Code, N'') AS Code, u.Description, MAX(p.TauxCNESST) AS Taux,
           COUNT(DISTINCT p.EmployeId) AS NbEmployes, SUM(p.GainsCNESST) AS Assurable, SUM(p.EmployeurCNESST) AS Cotisation
      FROM paie.Paie p JOIN paie.LotPaie l ON l.Id = p.LotPaieId LEFT JOIN paie.UniteCNESST u ON u.Id = p.UniteCNESSTId
     WHERE l.CompagnieId = @c AND l.Statut = 'C' AND p.Inclus = 1 AND YEAR(l.DatePaie) = @Annee AND p.Province = N'QC'
     GROUP BY u.Code, u.Description ORDER BY CASE WHEN u.Code IS NULL THEN 1 ELSE 0 END, u.Code;

    -- Versements périodiques payés : la ligne CNESST des remises à Revenu Québec de l'année
    SELECT ISNULL(SUM(rl.Montant), 0) AS Payes
      FROM paie.RemiseLigne rl JOIN paie.Remise r ON r.Id = rl.RemiseId
     WHERE r.CompagnieId = @c AND r.Statut = 'P' AND rl.Code = 'CNESST' AND YEAR(r.DateFinPeriode) = @Annee;

    SELECT DISTINCT YEAR(l.DatePaie) AS Annee
      FROM paie.LotPaie l WHERE l.CompagnieId = @c AND l.Statut = 'C'
     ORDER BY Annee DESC;
END
GO

-- Adresse de Mon espace CNESST (lien de la page CNESST), modifiable dans l'admin (URL%)
IF NOT EXISTS (SELECT 1 FROM dbo.T0000Parameters WHERE ParamName = 'URL_CNESST_ESPACE')
    INSERT INTO dbo.T0000Parameters (ParamName, [Value], Created)
    VALUES ('URL_CNESST_ESPACE', 'https://www.cnesst.gouv.qc.ca/fr/monespace-cnesst', GETDATE());
GO
