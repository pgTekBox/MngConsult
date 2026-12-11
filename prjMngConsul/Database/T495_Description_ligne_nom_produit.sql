-- =============================================================================
-- T495 : une ligne de facture sans description affiche le nom de son produit.
--   s0039GetInvoiceItems : Description = description, sinon le nom du produit
--     (fiches facture client / fournisseur ; les lignes reprises de QuickBooks
--     n'ont souvent que l'article).
--   s0785CreerDocumentsDepuisImport : la reprise inscrit le nom du produit comme
--     description quand la source n'en donne pas.
-- =============================================================================
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

CREATE OR ALTER PROCEDURE [dbo].[s0039GetInvoiceItems] @InvoiceId int as
 
 --    s0039GetInvoiceItems  158
if @InvoiceId > 0 
   exec sp_ResoudreComptesDocument   @InvoiceId

   declare @CompanyGUID uniqueIdentifier 
   select @CompanyGUID = companyGUID from [dbo].[T060Document] where id = @InvoiceId

SELECT T061.[Id]
      ,T061.[Created]
      ,T061.[DocumentId]
      -- (T495) Sans description (lignes reprises de QuickBooks), le nom du produit
      ,COALESCE(NULLIF(LTRIM(RTRIM(T061.[Description])), N''), T075.Name) AS [Description]
      ,T061.[Qty]
	  , coalesce(T061.productId ,0) productId
	  ,coalesce(T075.Name,'') ProductName
      ,T061.[UnitPrice]
      ,T061.[Amount]
      --,T061.[TaxeType]
      ,T061.[TPS]
      ,T061.[TVQ]
      ,T061.[IncludeInRepport_TPS_TVQ]
	  ,1 ItemCode
	  ,T121.[Compte] AccountId
	  ,T121.nom AccountName
	  ,T061.TaxeStatus 
  FROM  [T061DocumentLine] T061
  left join [dbo].[T075Products] T075 on T075.Id = T061.ProductId
  left join [dbo].[T121PlanComptable] T121 on T121.[Compte] = T061.[CompteComptable] and t121.CompanyGUID=@CompanyGUID
  where T061.DocumentId = @InvoiceId
  order by T061.ordre
GO

CREATE OR ALTER PROCEDURE [dbo].[s0785CreerDocumentsDepuisImport]
    @CompanyGUID UNIQUEIDENTIFIER,
    @Ids         NVARCHAR(MAX),
    @UserId      INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    EXEC dbo.s0855ResoudreDocumentsImport @CompanyGUID = @CompanyGUID;

    DECLARE @Aptes TABLE ([Id] INT PRIMARY KEY);
    INSERT INTO @Aptes ([Id])
    SELECT d.[Id]
      FROM staging.DocumentImport d
     INNER JOIN (SELECT TRY_CONVERT(INT, LTRIM(RTRIM([value]))) AS [Id]
                   FROM STRING_SPLIT(@Ids, ',')) x ON x.[Id] = d.[Id]
     WHERE d.[CompanyGUID] = @CompanyGUID
       AND d.[DocumentId] IS NULL
       AND d.[Statut] = 'OK'
       AND d.[PartyGUID] IS NOT NULL
       AND (d.[Total] IS NULL
            OR ABS(ISNULL(d.[SousTotal], ISNULL(d.[Total], 0))
                   + ISNULL(d.[TPS], 0) + ISNULL(d.[TVQ], 0)
                   - d.[Total]) <= 0.01);

    DECLARE @TaxableId INT =
        (SELECT TOP 1 [Id] FROM dbo.T068TaxeStatus
          WHERE [CompanyGUID] = @CompanyGUID AND [TaxStatus] = 'TAXABLE' ORDER BY [Id]);
    DECLARE @ExemptId INT =
        (SELECT TOP 1 [Id] FROM dbo.T068TaxeStatus
          WHERE [CompanyGUID] = @CompanyGUID AND [TaxStatus] = 'EXEMPT' ORDER BY [Id]);
    -- Détaxé (taux 0 %, mais dans le champ de la taxe) : le code de la source
    -- le dit par son nom — « Détaxé », « Zero-rated » (T288). À défaut, Exempt.
    DECLARE @ZeroId INT = ISNULL(
        (SELECT TOP 1 [Id] FROM dbo.T068TaxeStatus
          WHERE [CompanyGUID] = @CompanyGUID AND [TaxStatus] = 'ZERO_RATED' ORDER BY [Id]), @ExemptId);

    BEGIN TRANSACTION;

    DECLARE @Crees TABLE ([EnteteId] INT, [DocumentId] INT);

    MERGE dbo.T060Document AS cible
    USING (
        SELECT d.[Id] AS [EnteteId], d.[CompanyGUID], d.[PartyGUID], d.[DocumentTypeId],
               d.[DateDocument], d.[DateEcheance], d.[Numero],
               ISNULL(d.[SousTotal], ISNULL(d.[Total], 0)) AS [SousTotal],
               ISNULL(d.[TPS], 0) AS [TPS],
               ISNULL(d.[TVQ], 0) AS [TVQ],
               ISNULL(d.[Total], 0) AS [Total],
               p.[Name], p.[DisplayName]
          FROM staging.DocumentImport d
         INNER JOIN @Aptes a ON a.[Id] = d.[Id]
          LEFT JOIN dbo.T050Party p ON p.[PartyGUID] = d.[PartyGUID]
    ) AS src ON 1 = 0
    WHEN NOT MATCHED THEN
        INSERT ([DocumentGUID], [CompanyGUID], [PartyGUID], [DocumentTypeId], [StatusId],
                [DocumentDate], [DueDate], [DocumentNumber],
                [SubTotal], [TPS], [TVQ], [Total],
                [Name], [DisplayName], [ComptabilisationStatus], [Created])
        VALUES (NEWID(), src.[CompanyGUID], src.[PartyGUID], src.[DocumentTypeId], 1,
                ISNULL(src.[DateDocument], GETDATE()), src.[DateEcheance], src.[Numero],
                src.[SousTotal], src.[TPS], src.[TVQ], src.[Total],
                src.[Name], src.[DisplayName], 'NON_COMPTABILISE', GETDATE())
    OUTPUT src.[EnteteId], INSERTED.[Id] INTO @Crees;

    INSERT INTO dbo.T061DocumentLine
        ([Created], [DocumentId], [ProductId], [Description], [Qty], [UnitPrice],
         [Amount], [TaxeStatus], [TPS], [TVQ], [CompteComptable], [Ordre], [Total])
    -- (T495) Sans description chez la source (QuickBooks ne donne souvent que l'article), le nom du produit
    SELECT GETDATE(), c.[DocumentId], l.[ProductId],
           COALESCE(NULLIF(LTRIM(RTRIM(l.[Description])), N''), (SELECT TOP 1 pr.[Name] FROM dbo.T075Products pr WHERE pr.[Id] = l.[ProductId])),
           ISNULL(l.[Quantite], 1),
           -- T465 : sans prix unitaire chez la source, on le déduit du montant (sinon la
           -- fiche recalcule Qté × 0 et affiche une ligne, un sous-total et un total à 0).
           CASE WHEN ISNULL(l.[PrixUnitaire], 0) = 0 AND ISNULL(l.[Montant], 0) <> 0
                THEN CAST(l.[Montant] / NULLIF(ISNULL(l.[Quantite], 1), 0) AS DECIMAL(18,4))
                ELSE ISNULL(l.[PrixUnitaire], 0) END,
           ISNULL(l.[Montant], 0),
           -- Le statut de taxe de la ligne, d'après son code chez la source :
           -- taux > 0 → Taxable ; taux 0 nommé Détaxé / Zero-rated → Détaxé ;
           -- taux 0 autrement → Exempt ; sans code → Exempt (T288).
           -- T465 : une ligne qui porte de la TPS ou de la TVQ est taxable, quel que soit le code.
           CASE WHEN ISNULL(l.[TPS], 0) <> 0 OR ISNULL(l.[TVQ], 0) <> 0 THEN @TaxableId
                WHEN ISNULL(l.[TaxeCode], '') = '' THEN @ExemptId
                WHEN tx.[Id] IS NULL THEN @TaxableId
                WHEN ISNULL(tx.[TauxTPS], 0) + ISNULL(tx.[TauxTVQ], 0) + ISNULL(tx.[TauxAutre], 0) > 0 THEN @TaxableId
                WHEN tx.[Nom] LIKE N'%détax%' OR tx.[Nom] LIKE N'%detax%' OR tx.[Nom] LIKE N'%zero%' OR tx.[Code] LIKE N'%zero%' THEN @ZeroId
                ELSE @ExemptId END,
           ISNULL(l.[TPS], 0), ISNULL(l.[TVQ], 0),
           l.[CompteCible],
           l.[LigneNo],
           ISNULL(l.[Montant], 0)
      FROM staging.DocumentImportLigne l
     INNER JOIN @Crees c ON c.[EnteteId] = l.[EnteteId]
     OUTER APPLY (SELECT TOP 1 t.[Id], t.[Code], t.[Nom], t.[TauxTPS], t.[TauxTVQ], t.[TauxAutre]
                    FROM staging.TaxeImport t
                   WHERE t.[CompanyGUID] = @CompanyGUID
                     AND (t.[Code] = l.[TaxeCode] OR t.[ExterneId] = l.[TaxeCode])
                   ORDER BY t.[Id] DESC) tx
     ORDER BY l.[EnteteId], l.[LigneNo];

    UPDATE d
       SET d.[DocumentId]   = c.[DocumentId],
           d.[MigratedDate] = GETDATE(),
           d.[Statut]       = 'MIGRE',
           d.[Anomalie]     = NULL
      FROM staging.DocumentImport d
     INNER JOIN @Crees c ON c.[EnteteId] = d.[Id];

    COMMIT TRANSACTION;

    SELECT (SELECT COUNT(*) FROM @Crees) AS [NbCrees],
           (SELECT COUNT(*) FROM staging.DocumentImport d
             INNER JOIN (SELECT TRY_CONVERT(INT, LTRIM(RTRIM([value]))) AS [Id]
                           FROM STRING_SPLIT(@Ids, ',')) x ON x.[Id] = d.[Id]
             WHERE d.[CompanyGUID] = @CompanyGUID
               AND d.[DocumentId] IS NULL
               AND d.[PartyGUID] IS NULL) AS [NbSansTiers],
           (SELECT COUNT(*) FROM staging.DocumentImport d
             INNER JOIN (SELECT TRY_CONVERT(INT, LTRIM(RTRIM([value]))) AS [Id]
                           FROM STRING_SPLIT(@Ids, ',')) x ON x.[Id] = d.[Id]
             WHERE d.[CompanyGUID] = @CompanyGUID
               AND d.[DocumentId] IS NULL
               AND d.[PartyGUID] IS NOT NULL
               AND d.[Statut] <> 'OK') AS [NbEcartes],
           (SELECT COUNT(*) FROM staging.DocumentImport d
             INNER JOIN (SELECT TRY_CONVERT(INT, LTRIM(RTRIM([value]))) AS [Id]
                           FROM STRING_SPLIT(@Ids, ',')) x ON x.[Id] = d.[Id]
             WHERE d.[CompanyGUID] = @CompanyGUID
               AND d.[DocumentId] IS NULL
               AND d.[Statut] = 'OK'
               AND d.[PartyGUID] IS NOT NULL
               AND d.[Total] IS NOT NULL
               AND ABS(ISNULL(d.[SousTotal], ISNULL(d.[Total], 0))
                       + ISNULL(d.[TPS], 0) + ISNULL(d.[TVQ], 0)
                       - d.[Total]) > 0.01) AS [NbDesequilibres];
END

GO
