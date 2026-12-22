/* =====================================================================
   T560 : Codes et taux de taxe, modifier un code dans une fenêtre et
   supprimer un code qui ne sert nulle part.
   - s1167GetTaxeCodes : colonne NbUtilisations (lignes de facture et de
     soumission qui utilisent le code).
   - s1182DeleteTaxeCode : supprime le code, ses composantes et leurs taux,
     seulement s'il ne sert nulle part (sinon Erreur = EN_USAGE).
   ===================================================================== */
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- L'écran : 1) les codes  2) les composantes avec le taux du jour  3) tout l'historique des taux.
CREATE OR ALTER PROCEDURE dbo.s1167GetTaxeCodes
    @CompanyGUID UNIQUEIDENTIFIER
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @j DATE = CAST(GETDATE() AS DATE);

    SELECT k.[Id], k.[Nom], k.[Description], k.[Usage], k.[Genre], k.[Actif], k.[Origine], k.[SourceId],
           (SELECT COUNT(*) FROM dbo.T553TaxeComposante c WHERE c.[TaxeCodeId] = k.[Id]) AS NbComposantes,
           -- T560 : lignes de facture et de soumission qui utilisent le code (0 = supprimable)
           (SELECT COUNT(*) FROM dbo.T061DocumentLine l WHERE l.[TaxeCodeId] = k.[Id])
         + (SELECT COUNT(*) FROM dbo.T469SoumissionLigne s WHERE s.[TaxeCodeId] = k.[Id]) AS NbUtilisations,
           (SELECT SUM(ISNULL(f.[Taux], 0)) FROM dbo.f1176TauxTaxeCode(@CompanyGUID, k.[Id], @j) f) AS TauxTotal,
           CAST(CASE WHEN k.[Genre] = 'TAXABLE'
                      AND NOT EXISTS (SELECT 1 FROM dbo.f1176TauxTaxeCode(@CompanyGUID, k.[Id], @j) f WHERE f.[Taux] > 0)
                     THEN 1 ELSE 0 END AS BIT) AS ACompleter
      FROM dbo.T553TaxeCode k
     WHERE k.[CompanyGUID] = @CompanyGUID
     ORDER BY k.[Actif] DESC, k.[Nom];

    SELECT f.*
      FROM dbo.T553TaxeCode k
     CROSS APPLY dbo.f1176TauxTaxeCode(@CompanyGUID, k.[Id], @j) f
     WHERE k.[CompanyGUID] = @CompanyGUID
     ORDER BY f.[TaxeCodeId], f.[Ordre], f.[ComposanteId];

    SELECT t.[Id], t.[ComposanteId], t.[Taux], t.[DateEffective], t.[Note], t.[Created],
           CAST(CASE WHEN t.[DateEffective] > @j THEN 1 ELSE 0 END AS BIT) AS AVenir,
           CAST(CASE WHEN t.[Id] = (SELECT TOP 1 y.[Id] FROM dbo.T553TaxeTaux y
                                     WHERE y.[ComposanteId] = t.[ComposanteId] AND y.[DateEffective] <= @j
                                     ORDER BY y.[DateEffective] DESC) THEN 1 ELSE 0 END AS BIT) AS EnVigueur
      FROM dbo.T553TaxeTaux t
     WHERE t.[CompanyGUID] = @CompanyGUID
     ORDER BY t.[ComposanteId], t.[DateEffective] DESC;
END

GO

CREATE OR ALTER PROCEDURE dbo.s1182DeleteTaxeCode
    @CompanyGUID UNIQUEIDENTIFIER,
    @Id INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    IF NOT EXISTS (SELECT 1 FROM dbo.T553TaxeCode WHERE [Id] = @Id AND [CompanyGUID] = @CompanyGUID)
    BEGIN
        SELECT 'INTROUVABLE' AS Erreur, 0 AS NbUtilisations; RETURN;
    END
    DECLARE @n INT = (SELECT COUNT(*) FROM dbo.T061DocumentLine WHERE [TaxeCodeId] = @Id)
                   + (SELECT COUNT(*) FROM dbo.T469SoumissionLigne WHERE [TaxeCodeId] = @Id);
    IF @n > 0
    BEGIN
        SELECT 'EN_USAGE' AS Erreur, @n AS NbUtilisations; RETURN;
    END
    BEGIN TRAN;
        DELETE t FROM dbo.T553TaxeTaux t
          JOIN dbo.T553TaxeComposante c ON c.[Id] = t.[ComposanteId]
         WHERE c.[TaxeCodeId] = @Id;
        DELETE FROM dbo.T553TaxeComposante WHERE [TaxeCodeId] = @Id;
        DELETE FROM dbo.T553TaxeCode WHERE [Id] = @Id AND [CompanyGUID] = @CompanyGUID;
    COMMIT;
    SELECT CAST(NULL AS VARCHAR(20)) AS Erreur, 0 AS NbUtilisations;
END
GO
