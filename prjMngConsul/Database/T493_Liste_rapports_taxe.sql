-- =============================================================================
-- T493 : liste des rapports de taxes d'une compagnie (wbfRapportTaxe).
--   s1116ListRapportsTaxe : un rapport par période (T070RapportTaxe), avec les
--   taxes nettes (ajustements compris), le total à remettre, la date limite et
--   le statut. @Frequence (facultatif) : seulement les rapports de cette fréquence.
-- =============================================================================
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

CREATE OR ALTER PROCEDURE dbo.s1116ListRapportsTaxe
    @CompanyGUID UNIQUEIDENTIFIER,
    @Frequence   VARCHAR(20) = NULL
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
    ORDER BY r.DebutPeriode DESC;
END
GO
