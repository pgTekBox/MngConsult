-- =============================================================================
-- T522 : détection automatique, dans le relevé bancaire (Plaid, T142), du
-- paiement d'une remise au gouvernement.
--
--   s1145ListRetraitsGouvReleve : les sorties d'argent du relevé qui ressemblent
--     à un paiement à Revenu Québec (@Organisme = 'RQ') ou à l'ARC ('ARC'), du
--     montant donné (à 1 ¢ près), datées à partir de @Depuis, pas encore reliées
--     (ni ignorées). Convention Plaid : montant POSITIF = sortie.
--   s1146LierReleveEcriture : relie une ligne du relevé à une écriture existante
--     (l'écriture de remise de taxe) dans T208ReleveLien, puis recalcule l'état
--     de la ligne (s0991) : elle devient « Réglé ».
--   s1147DelierReleveRemiseTaxe : quand la remise d'un rapport de taxe est
--     annulée (extournée), retire les liens du relevé vers son écriture.
-- =============================================================================
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

CREATE OR ALTER PROCEDURE dbo.s1145ListRetraitsGouvReleve
    @CompanyGUID UNIQUEIDENTIFIER,
    @Organisme   VARCHAR(10),          -- 'RQ' | 'ARC'
    @Montant     DECIMAL(15, 2),
    @Depuis      DATE
AS
BEGIN
    SET NOCOUNT ON;
    SELECT t.Id, t.DateMouvement, t.Description, t.Reference, t.Montant
      FROM dbo.T142ReleveBancaire t
     WHERE t.CompanyGUID = @CompanyGUID
       AND t.Montant > 0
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

CREATE OR ALTER PROCEDURE dbo.s1146LierReleveEcriture
    @CompanyGUID UNIQUEIDENTIFIER,
    @ReleveId    INT,
    @EcrituresId INT,
    @UserId      INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    EXEC dbo.s0987VerifierVerrouReleve @CompanyGUID, @ReleveId;
    DECLARE @Ligne DECIMAL(15, 2) = (SELECT Montant FROM dbo.T142ReleveBancaire WHERE Id = @ReleveId AND CompanyGUID = @CompanyGUID);
    IF @Ligne IS NULL THROW 51030, 'Ligne du relevé introuvable.', 1;
    IF NOT EXISTS (SELECT 1 FROM dbo.T135Ecritures WHERE Id = @EcrituresId AND CompanyGUID = @CompanyGUID)
        THROW 51075, 'Écriture introuvable.', 1;
    DECLARE @Reste DECIMAL(15, 2) = ABS(@Ligne) - dbo.fReleveRelie(@ReleveId);
    IF @Reste > 0.005 AND NOT EXISTS (SELECT 1 FROM dbo.T208ReleveLien WHERE ReleveId = @ReleveId AND EcrituresId = @EcrituresId)
        INSERT INTO dbo.T208ReleveLien (CompanyGUID, ReleveId, EcrituresId, Montant, CreatedBy)
        VALUES (@CompanyGUID, @ReleveId, @EcrituresId, @Reste, @UserId);
    EXEC dbo.s0991MajStatutReleve @CompanyGUID, @ReleveId;
END
GO

CREATE OR ALTER PROCEDURE dbo.s1147DelierReleveRemiseTaxe
    @CompanyGUID UNIQUEIDENTIFIER,
    @RapportId   INT
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @E INT = (SELECT EcritureId FROM dbo.T070RapportTaxe WHERE Id = @RapportId AND CompanyGUID = @CompanyGUID);
    IF @E IS NULL RETURN;
    DECLARE @Lignes TABLE (ReleveId INT);
    DELETE FROM dbo.T208ReleveLien OUTPUT deleted.ReleveId INTO @Lignes WHERE CompanyGUID = @CompanyGUID AND EcrituresId = @E;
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
