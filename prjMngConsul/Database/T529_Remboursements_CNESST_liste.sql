-- =============================================================================
-- T529 : CNESST — la liste de tous les remboursements reçus (toutes années),
--        pour la carte « Remboursements de la CNESST » de la page CNESST.
-- =============================================================================
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

CREATE OR ALTER PROCEDURE dbo.s1158ListRemboursementsCnesst
    @CompanyGUID UNIQUEIDENTIFIER
AS
BEGIN
    SET NOCOUNT ON;
    SELECT r.Id, r.Annee, r.Montant, r.DateReception, r.Reference, r.EcritureId, r.Statut,
           CAST(CASE WHEN EXISTS (SELECT 1 FROM dbo.T208ReleveLien l WHERE l.EcrituresId = r.EcritureId) THEN 1 ELSE 0 END AS BIT) AS Rapproche
      FROM dbo.T526CnesstRemboursement r
     WHERE r.CompanyGUID = @CompanyGUID
     ORDER BY r.DateReception DESC, r.Id DESC;
END
GO
