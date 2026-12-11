-- =============================================================================
-- T497 : s1116ListRapportsTaxe rend aussi le détail des montants (TPS/TVQ perçues,
--        CTI/RTI, ajustements) pour la boîte « Confirmer la remise » de la liste.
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
           r.PayerLe, r.Reference, r.GenereLe,
           r.TPS_Percue, r.TPS_Payee, r.TVQ_Percue, r.TVQ_Payee,
           ISNULL(r.CTI_Ajustement, 0) AS CTI_Ajustement, ISNULL(r.RTI_Ajustement, 0) AS RTI_Ajustement
    FROM dbo.T070RapportTaxe r
    WHERE r.CompanyGUID = @CompanyGUID
      AND (@Frequence IS NULL OR r.Frequence = @Frequence OR r.Frequence IS NULL)
      AND (@Debut IS NULL OR r.FinPeriode >= @Debut)
      AND (@Fin IS NULL OR r.DebutPeriode <= @Fin)
    ORDER BY r.DebutPeriode;
END
GO
