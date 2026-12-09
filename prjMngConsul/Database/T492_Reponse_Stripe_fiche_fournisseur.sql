-- =============================================================================
-- T492 : réponse Stripe du fournisseur affichée dans sa fiche (wbfSupplierEdit).
--   s1115GetReponseStripeFournisseur : la dernière réponse OUI / NON donnée par ce
--   fournisseur (toutes factures confondues, T490CourrielFournisseur) + le nombre
--   de courriels encore sans réponse.
-- =============================================================================
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

CREATE OR ALTER PROCEDURE dbo.s1115GetReponseStripeFournisseur
    @CompanyGUID UNIQUEIDENTIFIER,
    @PartyId     INT
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @pg UNIQUEIDENTIFIER =
        (SELECT PartyGUID FROM dbo.T050Party WHERE Id = @PartyId AND CompanyGUID = @CompanyGUID);

    SELECT TOP 1 r.Reponse, r.ReponduLe, r.Numero, x.EnAttente, x.Demandes
    FROM (SELECT COUNT(*) AS Demandes,
                 SUM(CASE WHEN cf.Reponse IS NULL THEN 1 ELSE 0 END) AS EnAttente
          FROM dbo.T490CourrielFournisseur cf
          JOIN dbo.T060Document d ON d.Id = cf.DocumentId AND d.CompanyGUID = cf.CompanyGUID
          WHERE cf.CompanyGUID = @CompanyGUID AND d.PartyGUID = @pg) x
    OUTER APPLY (SELECT TOP 1 cf.Reponse, cf.ReponduLe,
                        ISNULL(NULLIF(d.DocumentNumber, N''), CONVERT(nvarchar(20), d.Id)) AS Numero
                 FROM dbo.T490CourrielFournisseur cf
                 JOIN dbo.T060Document d ON d.Id = cf.DocumentId AND d.CompanyGUID = cf.CompanyGUID
                 WHERE cf.CompanyGUID = @CompanyGUID AND d.PartyGUID = @pg AND cf.Reponse IS NOT NULL
                 ORDER BY cf.ReponduLe DESC) r;
END
GO
