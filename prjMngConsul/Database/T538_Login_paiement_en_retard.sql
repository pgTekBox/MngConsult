-- =============================================================================
-- T538 : les avis Stripe de notre compte arrivent désormais (2e point de livraison).
--   s0313 : un abonné dont le prélèvement est refusé (past_due) existe toujours chez
--   Stripe, qui réessaie ; le renvoyer au paiement lui créerait un 2e abonnement.
-- =============================================================================
SET ANSI_NULLS ON;
GO
SET QUOTED_IDENTIFIER ON;
GO
CREATE OR ALTER PROCEDURE dbo.s0313GetSubscriptionForPaiement
    @CompanyGUID UNIQUEIDENTIFIER
AS
BEGIN
    SET NOCOUNT ON;

    -- Lignes « à payer » (la connexion mène au paiement s'il y en a exactement une) ;
    -- aucune si la compagnie a déjà un abonnement en cours. 'trial' : essai inscrit par
    -- le webhook ; 'past_due' : prélèvement refusé, Stripe réessaie.
    SELECT
        Id, CompanyGUID, UserId, PlanCode, PlanName, Amount, Currency, BillingCycle,
        CardLast4, CardBrand, CardHolderName, TransactionId, ProcessorName,
        StartDate, EndDate, NextBillingDate, Status,
        CreatedOn, CreatedBy, ModifiedOn, ModifiedBy, IsDeleted, IsTrial, TrialEndOn
    FROM dbo.T020Subscription t
    WHERE t.CompanyGUID = @CompanyGUID
      AND t.Status = 'Paiement'
      AND ISNULL(t.IsDeleted, 0) = 0
      AND NOT EXISTS (
          SELECT 1
          FROM dbo.T020Subscription a
          WHERE a.CompanyGUID = @CompanyGUID
            AND a.Status IN ('active', 'trialing', 'trial', 'past_due')
            AND ISNULL(a.IsDeleted, 0) = 0
      );
END
GO
