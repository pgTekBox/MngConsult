-- =============================================================================
-- T494 : s1116ListRapportsTaxe borne la liste à une plage de dates (l'exercice en
--        cours dans wbfRapportTaxe) : @Debut / @Fin facultatifs.
-- =============================================================================
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

CREATE OR ALTER PROCEDURE dbo.s1116ListRapportsTaxe
    @CompanyGUID UNIQUEIDENTIFIER,
    @Frequence   VARCHAR(20) = NULL,
    @Debut       DATE = NULL,
    @Fin         DATE = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SELECT r.Id, r.DebutPeriode, r.FinPeriode, r.DateLimitePaiement, r.Frequence, r.Statut,
           r.TPS_Nette + ISNULL(r.CTI_Ajustement, 0) AS TPS,
           r.TVQ_Nette + ISNULL(r.RTI_Ajustement, 0) AS TVQ,
           r.TPS_Nette + ISNULL(r.CTI_Ajustement, 0) + r.TVQ_Nette + ISNULL(r.RTI_Ajustement, 0) AS TotalARemettre,
           r.PayerLe, r.Reference, r.GenereLe
    FROM dbo.T070RapportTaxe r
    WHERE r.CompanyGUID = @CompanyGUID
      AND (@Frequence IS NULL OR r.Frequence = @Frequence OR r.Frequence IS NULL)
      AND (@Debut IS NULL OR r.FinPeriode >= @Debut)
      AND (@Fin IS NULL OR r.DebutPeriode <= @Fin)
    ORDER BY r.DebutPeriode;
END
GO
