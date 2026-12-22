/* =====================================================================
   T554 : code de taxe par ligne de facture (2e temps des codes de taxe T553)

   - T061DocumentLine.TaxeCodeId : le code de taxe de la ligne (NULL =
     ancien calcul, selon la province et le statut de taxe).
   - f1178CodesTaxeDoc : les codes utilisables pour un document, leurs
     taux à sa date et le code proposé par défaut selon le statut.
   - sp_RecalculerTotauxDocument : une ligne avec code prend les taux
     datés de ses composantes (TPS/TVH → colonne TPS ; TVQ/TVP → TVQ).
   - s0040SaveInvoiceItems : paramètre facultatif @Codes (ligne → code) ;
     le statut de taxe suit le genre du code.
   - s0039GetInvoiceItems : rend TaxeCodeId.
   - s1178GetCodesTaxeFacture : liste pour les écrans de facture.
   - s1179AssignerCodesTaxeImport : relie les lignes reprises de QuickBooks
     à leur code (staging lu seulement, préparation inchangée).
   - sp_ComptabiliserDocument : achats → la part non récupérable d'un code
     (ex. repas 50 %) va à la charge de la ligne, pas en taxe à recevoir.
   ===================================================================== */
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

IF COL_LENGTH('dbo.T061DocumentLine', 'TaxeCodeId') IS NULL
    ALTER TABLE dbo.T061DocumentLine ADD [TaxeCodeId] INT NULL;
GO

IF TYPE_ID('dbo.TVP_LigneTaxeCode') IS NULL
    CREATE TYPE dbo.TVP_LigneTaxeCode AS TABLE ([LigneId] INT NOT NULL, [TaxeCodeId] INT NULL);
GO

CREATE OR ALTER FUNCTION dbo.f1178CodesTaxeDoc
    (@CompanyGUID UNIQUEIDENTIFIER, @PartyGUID UNIQUEIDENTIFIER, @Date DATE, @Vente BIT)
RETURNS TABLE
AS
RETURN
    WITH r AS (
        SELECT TOP 1 CAST(ISNULL(TauxT1, 0) * 100 AS DECIMAL(9,4)) AS R1,
                     CAST(ISNULL(TauxT2, 0) * 100 AS DECIMAL(9,4)) AS R2
          FROM dbo.f1127RegimeTaxeTiers(@CompanyGUID, @PartyGUID, ISNULL(@Date, CAST(GETDATE() AS DATE)))
    ), k AS (
        SELECT c.[Id], c.[Nom], c.[Genre], c.[Usage], c.[Actif],
               CAST(ISNULL(t.T1, 0) AS DECIMAL(9,4)) AS T1,
               CAST(ISNULL(t.T2, 0) AS DECIMAL(9,4)) AS T2,
               ISNULL(t.Nb, 0) AS NbTaux,
               CASE c.[Genre] WHEN 'TAXABLE' THEN 'TAXABLE' WHEN 'DETAXE' THEN 'ZERO_RATED' ELSE 'EXEMPT' END AS Statut,
               CASE WHEN c.[Usage] = 'LES_DEUX' OR c.[Usage] = CASE WHEN @Vente = 1 THEN 'VENTE' ELSE 'ACHAT' END
                    THEN 1 ELSE 0 END AS UsageOk
          FROM dbo.T553TaxeCode c
         OUTER APPLY (SELECT SUM(CASE WHEN f.[TypeTaxe] IN ('TPS', 'TVH') THEN f.[Taux] ELSE 0 END) AS T1,
                             SUM(CASE WHEN f.[TypeTaxe] IN ('TPS', 'TVH') THEN 0 ELSE f.[Taux] END) AS T2,
                             COUNT(f.[Taux]) AS Nb
                        FROM dbo.f1176TauxTaxeCode(@CompanyGUID, c.[Id], @Date) f) t
         WHERE c.[CompanyGUID] = @CompanyGUID
    ), e AS (
        SELECT k.*,
               CASE WHEN k.[Actif] = 1 AND k.UsageOk = 1 AND k.[Genre] <> 'REDRESSEMENT'
                     AND (k.[Genre] <> 'TAXABLE'
                          OR (k.NbTaux > 0 AND EXISTS (SELECT 1 FROM r WHERE ABS(r.R1 - k.T1) < 0.001 AND ABS(r.R2 - k.T2) < 0.001)))
                    THEN 1 ELSE 0 END AS Eligible
          FROM k
    )
    SELECT e.[Id], e.[Nom], e.[Genre], e.[Usage], e.[Actif], e.T1, e.T2, e.NbTaux, e.Statut, e.UsageOk,
           CAST(CASE WHEN e.Eligible = 1
                      AND ROW_NUMBER() OVER (PARTITION BY e.Statut, e.Eligible
                                                 ORDER BY CASE e.[Genre] WHEN 'EXONERE' THEN 0 ELSE 1 END,
                                                          CASE WHEN e.[Usage] = 'LES_DEUX' THEN 1 ELSE 0 END, e.[Id]) = 1
                     THEN 1 ELSE 0 END AS BIT) AS Defaut
      FROM e;
GO

/* Liste pour les écrans de facture : codes actifs et du bon usage, plus
   ceux déjà posés sur une ligne du document (même inactifs). */
CREATE OR ALTER PROCEDURE dbo.s1178GetCodesTaxeFacture
    @CompanyGUID UNIQUEIDENTIFIER,
    @PartyGUID   UNIQUEIDENTIFIER = NULL,
    @Date        DATE = NULL,
    @Vente       BIT = 1,
    @DocumentId  INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SELECT f.[Id], f.[Nom], f.[Genre], f.T1, f.T2, f.NbTaux, f.Statut, f.Defaut,
           s.[Id] AS TaxeStatusId
      FROM dbo.f1178CodesTaxeDoc(@CompanyGUID, CASE WHEN @Vente = 1 THEN @PartyGUID END, @Date, @Vente) f
      OUTER APPLY (SELECT TOP 1 x.[Id] FROM dbo.T068TaxeStatus x
                    WHERE x.[TaxStatus] = f.Statut
                    ORDER BY CASE WHEN x.[CompanyGUID] = @CompanyGUID THEN 0 ELSE 1 END, x.[Id]) s
     WHERE (f.[Actif] = 1 AND f.UsageOk = 1)
        OR f.[Id] IN (SELECT l.[TaxeCodeId] FROM dbo.T061DocumentLine l WHERE l.[DocumentId] = @DocumentId)
     ORDER BY f.[Nom];
END
GO

/* Relie les lignes des factures reprises de QuickBooks à leur code de taxe
   (code de la ligne chez la source = T553TaxeCode.SourceId). Ne touche que
   les lignes sans code ; staging est seulement lu. */
CREATE OR ALTER PROCEDURE dbo.s1179AssignerCodesTaxeImport
    @CompanyGUID UNIQUEIDENTIFIER
AS
BEGIN
    SET NOCOUNT ON;
    UPDATE l
       SET l.[TaxeCodeId] = x.[TaxeCodeId]
      FROM dbo.T061DocumentLine l
      JOIN dbo.T060Document d ON d.[Id] = l.[DocumentId] AND d.[CompanyGUID] = @CompanyGUID
     CROSS APPLY (SELECT TOP 1 k.[Id] AS TaxeCodeId
                    FROM staging.DocumentImport s
                    JOIN staging.DocumentImportLigne sl ON sl.[EnteteId] = s.[Id]
                    JOIN dbo.T553TaxeCode k ON k.[CompanyGUID] = @CompanyGUID AND k.[Origine] = 'QBO'
                                           AND k.[SourceId] = sl.[TaxeCode]
                   WHERE s.[CompanyGUID] = @CompanyGUID AND s.[DocumentId] = l.[DocumentId]
                     AND sl.[LigneNo] = l.[Ordre]
                     AND ROUND(ISNULL(sl.[Montant], 0), 2) = ROUND(ISNULL(l.[Amount], 0), 2)
                   ORDER BY s.[Id] DESC) x
     WHERE l.[TaxeCodeId] IS NULL;
    SELECT @@ROWCOUNT AS NbLignes;
END
GO
CREATE OR ALTER PROCEDURE [dbo].[sp_RecalculerTotauxDocument]
    @DocumentId INT
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE
        @SousTotal DECIMAL(15,2) = 0,
        @TPS DECIMAL(15,2) = 0,
        @TVQ DECIMAL(15,2) = 0,
        @TauxTPS DECIMAL(18,6),
        @TauxTVQ DECIMAL(18,6);

    -- T504 : vente (facture, avoir client) → province du client ; sinon celle de la compagnie
    DECLARE @Cie UNIQUEIDENTIFIER, @DateDoc DATE, @PartyVente UNIQUEIDENTIFIER;
    SELECT @Cie = [CompanyGUID], @DateDoc = CAST(ISNULL([DocumentDate], GETDATE()) AS DATE),
           @PartyVente = CASE WHEN [DocumentTypeId] IN (1, 3) THEN [PartyGUID] END
      FROM dbo.T060Document WHERE [Id] = @DocumentId;
    SELECT @TauxTPS = TauxT1, @TauxTVQ = TauxT2 FROM dbo.f1127RegimeTaxeTiers(@Cie, @PartyVente, @DateDoc);
    SET @TauxTPS = ISNULL(@TauxTPS, 0);
    SET @TauxTVQ = ISNULL(@TauxTVQ, 0);

    -- Taxes ligne par ligne.
    -- T554 : une ligne avec un code de taxe prend les taux de ses composantes
    -- en vigueur à la date du document (TPS/TVH → TPS ; TVQ/TVP/autre → TVQ).
    -- Sans code : l'ancien calcul (province + statut Taxable).
    UPDATE l
       SET l.TPS   = x.T1,
           l.TVQ   = x.T2,
           l.Total = ISNULL(l.Amount, 0) + x.T1 + x.T2
      FROM dbo.T061DocumentLine l
      LEFT JOIN dbo.T068TaxeStatus s ON s.Id = l.TaxeStatus
     OUTER APPLY (SELECT SUM(CASE WHEN f.[TypeTaxe] IN ('TPS', 'TVH') THEN ISNULL(f.[Taux], 0) ELSE 0 END) AS P1,
                         SUM(CASE WHEN f.[TypeTaxe] IN ('TPS', 'TVH') THEN 0 ELSE ISNULL(f.[Taux], 0) END) AS P2
                    FROM dbo.f1176TauxTaxeCode(@Cie, l.[TaxeCodeId], @DateDoc) f
                   WHERE l.[TaxeCodeId] IS NOT NULL) c
     CROSS APPLY (SELECT
            CAST(CASE WHEN l.[TaxeCodeId] IS NOT NULL THEN ROUND(ISNULL(l.Amount, 0) * ISNULL(c.P1, 0) / 100, 2)
                      WHEN s.TaxStatus = 'TAXABLE'   THEN ROUND(ISNULL(l.Amount, 0) * @TauxTPS, 2)
                      ELSE 0 END AS DECIMAL(15,2)) AS T1,
            CAST(CASE WHEN l.[TaxeCodeId] IS NOT NULL THEN ROUND(ISNULL(l.Amount, 0) * ISNULL(c.P2, 0) / 100, 2)
                      WHEN s.TaxStatus = 'TAXABLE'   THEN ROUND(ISNULL(l.Amount, 0) * @TauxTVQ, 2)
                      ELSE 0 END AS DECIMAL(15,2)) AS T2) x
     WHERE l.DocumentId = @DocumentId;

    SELECT @SousTotal = ISNULL(SUM(ISNULL(l.Amount, 0)), 0),
           @TPS = ISNULL(SUM(ISNULL(l.TPS, 0)), 0),
           @TVQ = ISNULL(SUM(ISNULL(l.TVQ, 0)), 0)
      FROM dbo.T061DocumentLine l
     WHERE l.DocumentId = @DocumentId;

    UPDATE dbo.T060Document
       SET SubTotal = @SousTotal, TPS = @TPS, TVQ = @TVQ, Total = @SousTotal + @TPS + @TVQ
     WHERE Id = @DocumentId;
END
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
	  ,T061.[TaxeCodeId]   -- T554
  FROM  [T061DocumentLine] T061
  left join [dbo].[T075Products] T075 on T075.Id = T061.ProductId
  left join [dbo].[T121PlanComptable] T121 on T121.[Compte] = T061.[CompteComptable] and t121.CompanyGUID=@CompanyGUID
  where T061.DocumentId = @InvoiceId
  order by T061.ordre

GO
CREATE OR ALTER PROCEDURE [dbo].[s0040SaveInvoiceItems]
(
    @InvoiceId   INT,
    @toPost      INT,
    @PartyGUID   UNIQUEIDENTIFIER,
    @DueDate     DATETIME,
    @IssueDate   DATETIME,
	@DocumentType varchar(20),
    @CompanyGUID UNIQUEIDENTIFIER = NULL,   -- optionnel : pour la création
    @Items       dbo.TVP_InvoiceItem_v6 READONLY,
    @Codes       dbo.TVP_LigneTaxeCode READONLY   -- T554 : code de taxe par ligne (facultatif)
)
AS
/*
DECLARE @items dbo.TVP_InvoiceItem_v6;
-- (laisser vide pour test rapide ou ajouter des lignes)

EXEC dbo.s0040SaveInvoiceItems
    @InvoiceId   = 0,
    @toPost      = 0,
    @PartyGUID   = '465231CA-1F89-4813-B855-2242AA25EAD5',
    @DueDate     = '2026-06-13',
    @IssueDate   = '2026-05-13',
    @CompanyGUID = '5B674F82-8914-4A87-8C05-8F92E105338E',
    @Items       = @items;


*/


BEGIN
    SET NOCOUNT ON;

    /* T554 : code de taxe choisi par ligne ; le statut de taxe suit le genre du code. */
    DECLARE @Cx TABLE (LigneId INT PRIMARY KEY, TaxeCodeId INT NULL, TaxeStatusId INT NULL);
    INSERT INTO @Cx (LigneId, TaxeCodeId, TaxeStatusId)
    SELECT c.LigneId, k.[Id],
           (SELECT TOP 1 x.[Id] FROM dbo.T068TaxeStatus x
             WHERE x.[TaxStatus] = CASE k.[Genre] WHEN 'TAXABLE' THEN 'TAXABLE' WHEN 'DETAXE' THEN 'ZERO_RATED' ELSE 'EXEMPT' END
             ORDER BY CASE WHEN x.[CompanyGUID] = k.[CompanyGUID] THEN 0 ELSE 1 END, x.[Id])
      FROM @Codes c
      LEFT JOIN dbo.T553TaxeCode k ON k.[Id] = c.TaxeCodeId
                                 AND k.[CompanyGUID] = ISNULL(@CompanyGUID, (SELECT TOP 1 [CompanyGUID] FROM dbo.T060Document WHERE [Id] = @InvoiceId));



    /* T463 : quand l'appelant donne sa compagnie, on refuse de modifier la facture
       ou d'utiliser le tiers d'une autre compagnie. */
    IF @CompanyGUID IS NOT NULL
    BEGIN
        IF ISNULL(@InvoiceId, 0) > 0
           AND NOT EXISTS (SELECT 1 FROM dbo.T060Document WHERE Id = @InvoiceId AND CompanyGUID = @CompanyGUID)
        BEGIN
            RAISERROR('Facture introuvable pour cette compagnie.', 16, 1);
            RETURN;
        END
        IF @PartyGUID IS NOT NULL AND @PartyGUID <> '00000000-0000-0000-0000-000000000000'
           AND NOT EXISTS (SELECT 1 FROM dbo.T050Party WHERE PartyGUID = @PartyGUID AND CompanyGUID = @CompanyGUID)
        BEGIN
            RAISERROR('Tiers introuvable pour cette compagnie.', 16, 1);
            RETURN;
        END
    END

    DECLARE @PartyId INT;
	declare @DocumentTypeId int = 0
	if @DocumentType = 'CLIENT'
			set @DocumentTypeId = 1
	if @DocumentType = 'FOURNISSEUR'
		set @DocumentTypeId = 2


    /* =================================================================
       0) Si la facture n'existe pas (Id = 0), on la CRÉE d'abord
       ================================================================= */
    IF ISNULL(@InvoiceId, 0) = 0
    BEGIN
        -- Récupérer le CompanyGUID depuis le client si non fourni
        IF @CompanyGUID IS NULL
        BEGIN
            SELECT TOP 1 @CompanyGUID = CompanyGUID
            FROM dbo.T050Party
            WHERE PartyGUID = @PartyGUID;
        END

        INSERT INTO dbo.T060Document
        (
            CompanyGUID,
            PartyGUID,
            DocumentTypeId,    -- 1 (Facture)
            StatusId,          -- 1
            SourceId,          -- 2
            DocumentDate,
            DueDate,
            ComptabilisationStatus
        )
        VALUES
        (
            @CompanyGUID,
            @PartyGUID,
            @DocumentTypeId,
            1,
            2,
            @IssueDate,
            @DueDate,
            'NON_COMPTABILISE'
        );

        SET @InvoiceId = SCOPE_IDENTITY();

        -- Numéro provisoire. Pour une facture client non comptabilisée, il est
        -- prefixé par le paramètre de compagnie INV_DRAFT_PREFIX (onglet
        -- « Facture » des Réglages) ; 'BRO' si le paramètre n'est pas encore
        -- provisionné chez la compagnie. Le numéro officiel est attribué plus
        -- tard, à la comptabilisation (sp_ComptabiliserDocument).
        DECLARE @DraftPrefix VARCHAR(20) =
            NULLIF(LTRIM(RTRIM(ISNULL(dbo.fParamS(@CompanyGUID, 'INV_DRAFT_PREFIX'), ''))), '');
        IF @DraftPrefix IS NULL SET @DraftPrefix = 'BRO';

        UPDATE dbo.T060Document
        SET DocumentNumber = CASE WHEN @DocumentTypeId = 1 THEN @DraftPrefix + '-' + CAST(@InvoiceId AS VARCHAR(20)) ELSE CAST(@InvoiceId AS VARCHAR(20)) END
        WHERE Id = @InvoiceId;
    END

    /* =================================================================
       (T544) Faut-il recalculer les taxes ? Non quand rien ne les touche :
       même fournisseur/client, aucune ligne ajoutée ou supprimée, mêmes
       montants et statuts de taxe. Les taxes de la source (import) restent
       alors celles de la pièce (ex. TPS seule, sans TVQ).
       ================================================================= */
    DECLARE @Recalculer BIT = 1;
    IF EXISTS (SELECT 1 FROM dbo.T060Document WHERE Id = @InvoiceId AND PartyGUID = @PartyGUID)
       AND EXISTS (SELECT 1 FROM dbo.T061DocumentLine WHERE DocumentId = @InvoiceId)
       AND NOT EXISTS (SELECT 1 FROM @Items I WHERE ISNULL(I.Id, 0) <= 0 AND I.Deleted = 0)
       AND NOT EXISTS (SELECT 1 FROM @Items I WHERE ISNULL(I.Id, 0) > 0 AND I.Deleted = 1)
       AND NOT EXISTS (SELECT 1 FROM @Items I
                         JOIN dbo.T061DocumentLine L ON L.Id = I.Id AND L.DocumentId = @InvoiceId
                         LEFT JOIN @Cx C ON C.LigneId = I.Id
                        WHERE I.Deleted = 0
                          AND (ROUND(ISNULL(L.Amount, 0), 2) <> ROUND(ISNULL(I.Amount, 0), 2)
                               OR ISNULL(L.TaxeStatus, 0) <> ISNULL(I.TaxeStatus, 0)
                               -- T554 : un autre code de taxe (une ligne sans code garde le code proposé par défaut)
                               OR (C.LigneId IS NOT NULL AND ISNULL(L.TaxeCodeId, -1) <> ISNULL(C.TaxeCodeId, -1)
                                   AND NOT (L.TaxeCodeId IS NULL AND C.TaxeCodeId IN
                                       (SELECT f.[Id] FROM dbo.T060Document dd
                                         CROSS APPLY dbo.f1178CodesTaxeDoc(dd.[CompanyGUID], CASE WHEN dd.[DocumentTypeId] IN (1, 3) THEN dd.[PartyGUID] END,
                                                                           CAST(ISNULL(dd.[DocumentDate], GETDATE()) AS DATE), CASE WHEN dd.[DocumentTypeId] IN (1, 3) THEN 1 ELSE 0 END) f
                                         JOIN dbo.T068TaxeStatus ls ON ls.[Id] = L.TaxeStatus AND ls.[TaxStatus] = f.Statut
                                        WHERE dd.[Id] = @InvoiceId AND f.Defaut = 1)))))
        SET @Recalculer = 0;

    /* =================================================================
       1) Mise à jour du client (Name / DisplayName / TPS / TVQ / PartyGUID)
          + récupération de @PartyId
       ================================================================= */
    UPDATE T060
    SET
        T060.[Name]        = T050.[Name],
        T060.[DisplayName] = T050.[DisplayName],
        T060.[PartyGUID]   = T050.PartyGUID,
        T060.[TPS_Number]  = T050.[TPS],
        T060.[TVQ_Number]  = T050.[TVQ],
        @PartyId           = T050.Id
    FROM dbo.T060Document T060
    INNER JOIN dbo.T050Party T050 ON T050.PartyGUID = @PartyGUID
    WHERE T060.Id = @InvoiceId;

    /* =================================================================
       2) Récupérer l'adresse principale du client
       ================================================================= */
    DECLARE @Address1   VARCHAR(1000);
    DECLARE @Address2   VARCHAR(1000);
    DECLARE @City       VARCHAR(1000);
    DECLARE @State      VARCHAR(1000);
    DECLARE @Country    VARCHAR(1000);
    DECLARE @PostalCode VARCHAR(1000);
    DECLARE @Phone      VARCHAR(1000);
    DECLARE @Email      VARCHAR(1000);

    SELECT
        @Address1   = T054.[Address1],
        @Address2   = T054.[Address2],
        @City       = T054.[City],
        @State      = T053.Name,
        @Country    = T052.Name,
        @PostalCode = T054.[PostalCode],
        @Phone      = T054.Phone,
        @Email      = T054.Email
    FROM dbo.T054PartyAddress T054
    LEFT JOIN dbo.T053State   T053 ON T053.id = T054.StateId
    LEFT JOIN dbo.T052Country T052 ON T052.id = T054.CountryId
    WHERE AddressTypeId = 1
      AND PartyId = @PartyId;

    /* =================================================================
       3) Mise à jour des dates et infos d'adresse sur la facture
       ================================================================= */
    UPDATE dbo.T060Document
    SET DueDate       = @DueDate,
        DocumentDate  = @IssueDate,
        Address1      = @Address1,
        Address2      = @Address2,
        City          = @City,
        State         = @State,
        Country       = @Country,
        PostalCode    = @PostalCode,
        Phone         = @Phone,
        Email         = @Email
    WHERE Id = @InvoiceId;

    /* =================================================================
       4) DELETE des lignes (Deleted = 1 et Id existant)
       ================================================================= */
    DELETE L
    FROM dbo.T061DocumentLine L
    JOIN @Items I ON I.Id = L.Id
    WHERE L.DocumentId = @InvoiceId
      AND I.Deleted = 1
      AND ISNULL(I.Id, 0) > 0;

    /* =================================================================
       5) UPDATE des lignes (Dirty = 1, Deleted = 0, Id existant)
       ================================================================= */
    UPDATE L
       SET L.ProductId       = CASE WHEN I.ProductId = 0 THEN NULL ELSE I.ProductId END,
           L.[Description]   = I.[Description],
           L.Qty             = I.Qty,
           L.CompteComptable = CONVERT(VARCHAR(20), I.AccountId),
           L.UnitPrice       = I.UnitPrice,
           L.Amount          = I.Amount,
           L.Ordre           = I.Ordre,
           L.TaxeStatus      = CASE WHEN C.LigneId IS NOT NULL AND C.TaxeStatusId IS NOT NULL THEN C.TaxeStatusId ELSE I.TaxeStatus END,
           L.TaxeCodeId      = CASE WHEN C.LigneId IS NOT NULL THEN C.TaxeCodeId ELSE L.TaxeCodeId END   -- T554
    FROM dbo.T061DocumentLine L
    JOIN @Items I ON I.Id = L.Id
    LEFT JOIN @Cx C ON C.LigneId = I.Id
    WHERE L.DocumentId = @InvoiceId
      AND I.Deleted = 0
      AND I.Dirty = 1
      AND ISNULL(I.Id, 0) > 0;

    /* =================================================================
       6) INSERT des nouvelles lignes (Id null/0, Deleted = 0)
       ================================================================= */
    DECLARE @Inserted TABLE (NewId INT NOT NULL);

    INSERT INTO dbo.T061DocumentLine
    (
        DocumentId,
        ProductId,
        CompteComptable,
        [Description],
        Qty,
        UnitPrice,
        Amount,
        Ordre,
        TaxeStatus,
        TaxeCodeId
    )
    OUTPUT inserted.Id INTO @Inserted (NewId)
    SELECT
        @InvoiceId,
        CASE WHEN I.ProductId = 0 THEN NULL ELSE I.ProductId END,
        CONVERT(VARCHAR(20), I.AccountId),
        I.[Description],
        I.Qty,
        I.UnitPrice,
        I.Amount,
        I.Ordre,
        CASE WHEN C.TaxeStatusId IS NOT NULL THEN C.TaxeStatusId ELSE I.TaxeStatus END,
        C.TaxeCodeId
    FROM @Items I
    LEFT JOIN @Cx C ON C.LigneId = I.Id
    WHERE ISNULL(I.Id, 0) < 0
      AND I.Deleted = 0;

    /* =================================================================
       7) Réordonner les lignes + recalculer les totaux
       ================================================================= */
    EXEC s0091ReorderItem @InvoiceId;
    IF @Recalculer = 1   -- (T544)
        EXEC sp_RecalculerTotauxDocument @InvoiceId;

    /* =================================================================
       8) Comptabilisation si demandée
       ================================================================= */
    IF @toPost = 1
    BEGIN
        EXEC sp_ComptabiliserDocument @DocumentId = @InvoiceId;
    END

    /* =================================================================
       9) Retour : l'Id de la facture (utile si elle vient d'être créée)
       ================================================================= */
    SELECT @InvoiceId AS InvoiceId; 
END

GO

-- sp_ComptabiliserDocument (T439) : une description de ligne plus longue que 250
-- caractères (le libellé de T136LignesEcriture) faisait échouer toute la pièce.
-- ============================================================
-- sp_ComptabiliserDocument — Version v5
-- Adapté au nouveau plan comptable (numéros corrigés)
--
-- TABLE INCHANGÉE : T121PlanComptable, colonne [Compte]
-- SEULS les numéros de comptes sont mis à jour :
--
--   Ancien → Nouveau   Description
--   1020   → 1010      Banque - Compte chèques
--   1100   → 1100      Comptes clients (INCHANGÉ)
--   1200   → 1450      TPS à recevoir
--   1205   → 1460      TVQ à recevoir
--   3010   → 2000      Comptes fournisseurs
--   3100   → 2200      TPS à payer
--   3105   → 2210      TVQ à payer
--   6020   → 4000      Ventes de produits (fallback revenus)
--   7010   → 5000      Achats de marchandises (fallback charges)
-- ============================================================
--    sp_ComptabiliserDocument 92
CREATE OR ALTER PROCEDURE [dbo].[sp_ComptabiliserDocument]
    @DocumentId   INT,
    @UserId       INT = 1
AS
BEGIN
    SET NOCOUNT ON;
    BEGIN TRANSACTION;
    BEGIN TRY

        -- ── Variables en-tête ──────────────────────────────────
        DECLARE
            @CompanyGUID        UNIQUEIDENTIFIER,
            @PartyId            INT,
            @DocumentTypeId     INT,
            @DocumentDate       DATE,
            @DocumentNumber     VARCHAR(200),
            @DejaCompta         VARCHAR(20),
            @TypeOperation      VARCHAR(20),
            @JournalType        VARCHAR(20),
            @TypeEcriture       VARCHAR(20),
            @JournauxId         INT,
            @PeriodeId          INT,
            @EcrituresId        INT;

        -- ── Montants globaux depuis T060Document (Option A) ────
        DECLARE
            @SubTotal           DECIMAL(15,2),
            @TPS_Doc            DECIMAL(15,2),
            @TVQ_Doc            DECIMAL(15,2),
            @TotalTTC           DECIMAL(15,2),
            @TotalTTCAbs        DECIMAL(15,2);

        -- ── Variables par ligne ────────────────────────────────
        DECLARE
            @LineId             INT,
            @Description        VARCHAR(1000),
            @Amount             DECIMAL(15,4),
            @AmountAbs          DECIMAL(15,4),
            @TaxeStatus         INT,
            @CompteNumero       VARCHAR(20),
            @CompteHtId         INT,
            @EstNegatif         BIT,
            @SensInverse        BIT,
            @DebitHT            DECIMAL(15,2),
            @CreditHT           DECIMAL(15,2),
            @Ordre              INT;

        -- ── Variables comptes ──────────────────────────────────
        DECLARE
            @CompteClientId     INT,
            @CompteFournId      INT,
            @CompteTPS_VId      INT,
            @CompteQST_VId      INT,
            @CompteTPS_AId      INT,
            @CompteQST_AId      INT,
            @CompteRevenuId     INT,
            @CompteChargeId     INT,
            @CompteBankId       INT,
            @CompteTiersId      INT,
            @SensTiers          BIT;

        -- ----------------------------------------------------
        -- 1. Récupère l'en-tête + montants de T060Document
        -- ----------------------------------------------------
        SELECT
            @CompanyGUID    = d.[CompanyGUID],
            @DocumentTypeId = d.[DocumentTypeId],
            @DocumentDate   = CAST(d.[DocumentDate] AS DATE),
            @DocumentNumber = d.[DocumentNumber],
            @DejaCompta     = d.[ComptabilisationStatus],
            @SubTotal       = CAST(ISNULL(d.[SubTotal], 0) AS DECIMAL(15,2)),
            @TPS_Doc        = CAST(ISNULL(d.[TPS],      0) AS DECIMAL(15,2)),
            @TVQ_Doc        = CAST(ISNULL(d.[TVQ],      0) AS DECIMAL(15,2)),
            @TotalTTC       = CAST(ISNULL(d.[Total],    0) AS DECIMAL(15,2)),
            @PartyId        = p.[Id]
        FROM [dbo].[T060Document] d
        LEFT JOIN [dbo].[T050Party] p ON p.[PartyGUID] = d.[PartyGUID]
        WHERE d.[Id] = @DocumentId;
        DECLARE @nDoc INT = @@ROWCOUNT;  -- T504 : avant le SELECT du régime


        -- T503 : régime de taxes de la province de la compagnie (libellés, TVP non récupérable)
        DECLARE @RegTaxe VARCHAR(4) = 'QC', @NomT1 VARCHAR(10) = 'TPS', @NomT2 VARCHAR(10) = 'TVQ',
                @TxT1 VARCHAR(12) = '5', @TxT2 VARCHAR(12) = '9,975', @CompteMaxHt INT = NULL, @MaxHt DECIMAL(15,2) = 0;
        SELECT @RegTaxe = Regime, @NomT1 = NomT1, @NomT2 = NomT2,
               @TxT1 = REPLACE(FORMAT(TauxT1 * 100, '0.###'), '.', ','), @TxT2 = REPLACE(FORMAT(TauxT2 * 100, '0.###'), '.', ',')
          FROM dbo.f1127RegimeTaxeTiers(@CompanyGUID, CASE WHEN @DocumentTypeId IN (1, 3) THEN (SELECT [PartyGUID] FROM [dbo].[T060Document] WHERE [Id] = @DocumentId) END, ISNULL(@DocumentDate, CAST(GETDATE() AS DATE)));

        IF @nDoc = 0
            THROW 50001, 'Document introuvable dans T060Document.', 1;

        IF @DejaCompta = 'COMPTABILISE'
            THROW 50002, 'Ce document est déjà comptabilisé.', 1;

        IF @PartyId IS NULL
            THROW 50003, 'Tiers introuvable dans T050Party.', 1;

        IF NOT EXISTS (
            SELECT 1 FROM [dbo].[T061DocumentLine]
            WHERE [DocumentId] = @DocumentId
        )
            THROW 50004, 'Aucune ligne dans T061DocumentLine.', 1;

        -- (T543) Un total de 0 $ n'est refusé que si la pièce n'a vraiment rien : un crédit
        -- fournisseur remboursé sur la carte (ligne Visa qui annule le total) a une écriture
        -- (débit Visa / crédit charge et taxes), sans ligne fournisseur.
        IF ABS(@TotalTTC) = 0 AND ABS(@TPS_Doc) + ABS(@TVQ_Doc) = 0
           AND NOT EXISTS (SELECT 1 FROM [dbo].[T061DocumentLine] WHERE [DocumentId] = @DocumentId AND ISNULL([Amount], 0) <> 0)
            THROW 50005, 'Total TTC = 0 dans T060Document.', 1;

        IF ABS(@SubTotal + @TPS_Doc + @TVQ_Doc - @TotalTTC) > 0.02
            THROW 50006, 'Incohérence montants. Exécuter sp_RecalculerTotauxDocument.', 1;
        -- ----------------------------------------------------
        -- 1bis. Numéro officiel (factures clients) généré ICI, à la
        --       comptabilisation seulement. Remplace le numéro provisoire
        --       (BROUILLON-xxx ou Id) une seule fois, avant l'écriture au journal.
        -- ----------------------------------------------------
        DECLARE @DraftPrefix VARCHAR(20) =
            NULLIF(LTRIM(RTRIM(ISNULL(dbo.fParamS(@CompanyGUID, 'INV_DRAFT_PREFIX'), ''))), '');
        IF @DraftPrefix IS NULL SET @DraftPrefix = 'BRO';

        -- ----------------------------------------------------
        -- 1ter. Dates attribuees ICI, a la transformation en facture :
        --       un brouillon n'a ni date de facture ni date d'echeance.
        --         DocumentDate : aujourd'hui, si vide
        --         DueDate      : DocumentDate + delai du tiers
        --                        (T050Party.PaymentTermDays, 0 par defaut), si vide
        --       Une date deja saisie n'est jamais ecrasee.
        -- ----------------------------------------------------
        IF @DocumentDate IS NULL
        BEGIN
            SET @DocumentDate = CAST(GETDATE() AS DATE);
            UPDATE dbo.T060Document SET DocumentDate = @DocumentDate WHERE Id = @DocumentId;
        END

        IF EXISTS (SELECT 1 FROM dbo.T060Document WHERE Id = @DocumentId AND DueDate IS NULL)
        BEGIN
            DECLARE @TermDays INT = ISNULL((
                SELECT TOP 1 p.PaymentTermDays
                FROM dbo.T050Party p
                JOIN dbo.T060Document d ON d.PartyGUID = p.PartyGUID
                WHERE d.Id = @DocumentId), 0);
            IF @TermDays < 0 SET @TermDays = 0;

            UPDATE dbo.T060Document
               SET DueDate = DATEADD(DAY, @TermDays, CAST(@DocumentDate AS DATE))
             WHERE Id = @DocumentId;
        END

        IF @DocumentTypeId = 1
           AND (@DocumentNumber IS NULL
                OR @DocumentNumber LIKE 'BROUILLON-%'                                  -- ancien prefixe, documents deja en base
                OR LEFT(@DocumentNumber, LEN(@DraftPrefix) + 1) = @DraftPrefix + '-'   -- prefixe configure (LEFT : pas de joker LIKE)
                OR @DocumentNumber = CAST(@DocumentId AS VARCHAR(20)))
        BEGIN
            EXEC dbo.s0695GenerateInvoiceNumber
                 @CompanyGUID    = @CompanyGUID,
                 @DocumentTypeId = @DocumentTypeId,
                 @RefDate        = @DocumentDate,
                 @Number         = @DocumentNumber OUTPUT;

            UPDATE dbo.T060Document
               SET DocumentNumber = @DocumentNumber
             WHERE Id = @DocumentId;
        END

        -- ----------------------------------------------------
        -- 2. TypeOperation selon T065DocumentType
        -- ----------------------------------------------------
        SELECT
            @TypeOperation = CASE @DocumentTypeId
                WHEN 1 THEN 'VENTE'
                WHEN 2 THEN 'ACHAT'
                WHEN 3 THEN 'AVOIR_CLIENT'
                WHEN 4 THEN 'AVOIR_FOURN'
                WHEN 5 THEN 'ACHAT'
                WHEN 6 THEN 'DEPENSE'
                WHEN 9 THEN 'MANUEL'
                ELSE NULL
            END,
            @JournalType = CASE @DocumentTypeId
                WHEN 1 THEN 'VENTE'
                WHEN 2 THEN 'ACHAT'
                WHEN 3 THEN 'VENTE'
                WHEN 4 THEN 'ACHAT'
                WHEN 5 THEN 'ACHAT'
                WHEN 6 THEN 'BANQUE'
                WHEN 9 THEN 'OD'
                ELSE NULL
            END,
            @TypeEcriture = CASE @DocumentTypeId
                WHEN 3 THEN 'AVOIR'
                WHEN 4 THEN 'AVOIR'
                ELSE        'COMPTABILISATION'
            END;

        IF @TypeOperation IS NULL
            THROW 50007, 'DocumentTypeId non reconnu dans T065DocumentType.', 1;

        IF @TypeOperation = 'MANUEL'
            THROW 50008, 'Type Autre (Id=9) : saisie manuelle requise.', 1;

        -- ----------------------------------------------------
        -- 3. Journal dans T130Journaux
        -- ----------------------------------------------------
        SELECT TOP 1 @JournauxId = [Id]
        FROM [dbo].[T130Journaux]
        WHERE [Type]  = @JournalType AND [Actif] = 1
          AND ([CompanyGUID] = @CompanyGUID OR [CompanyGUID] IS NULL)
        ORDER BY CASE WHEN [CompanyGUID] = @CompanyGUID THEN 0 ELSE 1 END;

        IF @JournauxId IS NULL
            THROW 50009, 'Journal introuvable dans T130Journaux.', 1;

        -- ----------------------------------------------------
        -- 4. Période ouverte
        -- ----------------------------------------------------
        EXEC dbo.s1085OuvrirExerciceSuivant @CompanyGUID, @DocumentDate;   -- T453
        SELECT @PeriodeId = p.[id]
        FROM [dbo].[T112Periodes]  p
        JOIN [dbo].[T111Exercices] ex ON ex.[id] = p.[exercice_id]
        WHERE p.[mois]    = MONTH(@DocumentDate)
          AND CAST(@DocumentDate AS DATE) BETWEEN ex.[date_debut] AND ex.[date_fin]   -- T453
          AND ex.[CompanyGUID] = @CompanyGUID
          AND p.[statut]  = 'OUVERTE'
          AND ex.[statut] = 'OUVERT';

        IF @PeriodeId IS NULL
            THROW 50010, 'Période comptable clôturée ou inexistante.', 1;

        -- ----------------------------------------------------
        -- 4b. Résout les comptes de toutes les lignes
        -- ----------------------------------------------------
        EXEC [dbo].[sp_ResoudreComptesDocument]
            @DocumentId = @DocumentId;

        -- ----------------------------------------------------
        -- 4c. Vérifie qu aucune ligne n a de compte manquant
        -- ----------------------------------------------------
        IF EXISTS (
            SELECT 1
            FROM [dbo].[T061DocumentLine]
            WHERE [DocumentId]      = @DocumentId
              AND [CompteComptable]  IS NULL
        )
            THROW 50011,
                'Certaines lignes n ont pas de compte comptable résolu. Vérifier les produits et catégories.',
                1;

        -- ----------------------------------------------------
        -- 5. Comptes fixes dans T121PlanComptable
        --    *** NUMÉROS MIS À JOUR ***
        -- ----------------------------------------------------

        -- 1100 Comptes clients (inchangé)
        SELECT @CompteClientId = [Id] FROM [dbo].[T121PlanComptable]
        WHERE [Compte] = '1100' AND [Actif] = 1
          AND ([CompanyGUID] = @CompanyGUID OR [CompanyGUID] IS NULL)
        ORDER BY CASE WHEN [CompanyGUID] = @CompanyGUID THEN 0 ELSE 1 END
        OFFSET 0 ROWS FETCH NEXT 1 ROWS ONLY;

        -- 2000 Comptes fournisseurs (était 3010)
        SELECT @CompteFournId = [Id] FROM [dbo].[T121PlanComptable]
        WHERE [Compte] = '2000' AND [Actif] = 1
          AND ([CompanyGUID] = @CompanyGUID OR [CompanyGUID] IS NULL)
        ORDER BY CASE WHEN [CompanyGUID] = @CompanyGUID THEN 0 ELSE 1 END
        OFFSET 0 ROWS FETCH NEXT 1 ROWS ONLY;

        -- 2200 TPS à payer (était 3100)[Id]
        SELECT @CompteTPS_VId = [Id] FROM [dbo].[T121PlanComptable]
        WHERE [Compte] = '2200' AND [Actif] = 1
          AND ([CompanyGUID] = @CompanyGUID OR [CompanyGUID] IS NULL)
        ORDER BY CASE WHEN [CompanyGUID] = @CompanyGUID THEN 0 ELSE 1 END
        OFFSET 0 ROWS FETCH NEXT 1 ROWS ONLY;

        -- 2210 TVQ à payer (était 3105)
        SELECT @CompteQST_VId = [Id] FROM [dbo].[T121PlanComptable]
        WHERE [Compte] = '2210' AND [Actif] = 1
          AND ([CompanyGUID] = @CompanyGUID OR [CompanyGUID] IS NULL)
        ORDER BY CASE WHEN [CompanyGUID] = @CompanyGUID THEN 0 ELSE 1 END
        OFFSET 0 ROWS FETCH NEXT 1 ROWS ONLY;

        -- 1450 TPS à recevoir (était 1200)
        SELECT @CompteTPS_AId = [Id] FROM [dbo].[T121PlanComptable]
        WHERE [Compte] = '1450' AND [Actif] = 1
          AND ([CompanyGUID] = @CompanyGUID OR [CompanyGUID] IS NULL)
        ORDER BY CASE WHEN [CompanyGUID] = @CompanyGUID THEN 0 ELSE 1 END
        OFFSET 0 ROWS FETCH NEXT 1 ROWS ONLY;

        -- 1460 TVQ à recevoir (était 1205)
        SELECT @CompteQST_AId = [Id] FROM [dbo].[T121PlanComptable]
        WHERE [Compte] = '1460' AND [Actif] = 1
          AND ([CompanyGUID] = @CompanyGUID OR [CompanyGUID] IS NULL)
        ORDER BY CASE WHEN [CompanyGUID] = @CompanyGUID THEN 0 ELSE 1 END
        OFFSET 0 ROWS FETCH NEXT 1 ROWS ONLY;

        -- 4000 Ventes de produits — fallback revenus (était 6020)
        SELECT @CompteRevenuId = [Id] FROM [dbo].[T121PlanComptable]
        WHERE [Compte] = '4000' AND [Actif] = 1
          AND ([CompanyGUID] = @CompanyGUID OR [CompanyGUID] IS NULL)
        ORDER BY CASE WHEN [CompanyGUID] = @CompanyGUID THEN 0 ELSE 1 END
        OFFSET 0 ROWS FETCH NEXT 1 ROWS ONLY;

        -- 5000 Achats de marchandises — fallback charges (était 7010)
        SELECT @CompteChargeId = [Id] FROM [dbo].[T121PlanComptable]
        WHERE [Compte] = '5000' AND [Actif] = 1
          AND ([CompanyGUID] = @CompanyGUID OR [CompanyGUID] IS NULL)
        ORDER BY CASE WHEN [CompanyGUID] = @CompanyGUID THEN 0 ELSE 1 END
        OFFSET 0 ROWS FETCH NEXT 1 ROWS ONLY;

        -- 1010 Banque - Compte chèques (était 1020)
        SELECT @CompteBankId = [Id] FROM [dbo].[T121PlanComptable]
        WHERE [Compte] = '1010' AND [Actif] = 1
          AND ([CompanyGUID] = @CompanyGUID OR [CompanyGUID] IS NULL)
        ORDER BY CASE WHEN [CompanyGUID] = @CompanyGUID THEN 0 ELSE 1 END
        OFFSET 0 ROWS FETCH NEXT 1 ROWS ONLY;
		-- --------------------------------------------------
		--    sp_ComptabiliserDocument 92
		--select @CompanyGUID,@JournauxId,@PeriodeId,
  --          @PartyId,@DocumentDate,@DocumentNumber,
  --          CASE @TypeOperation
  --              WHEN 'VENTE'        THEN 'Facture client — '
  --              WHEN 'ACHAT'        THEN 'Facture fournisseur — '
  --              WHEN 'AVOIR_CLIENT' THEN 'Avoir client — '
  --              WHEN 'AVOIR_FOURN'  THEN 'Avoir fournisseur — '
  --              WHEN 'DEPENSE'      THEN 'Dépense — '
  --          END + ISNULL(@DocumentNumber,''),
  --          'BROUILLON',
  --          CASE WHEN @TypeOperation IN ('VENTE','AVOIR_CLIENT')
  --               THEN 'FACTURE_CLIENT'
  --               ELSE 'FACTURE_FOURN'
  --          END,
  --          @DocumentId,GETDATE(),@UserId
		--	rollback 
		--return 
        -- ----------------------------------------------------
        -- 6. Crée l'en-tête dans T135Ecritures
        -- ----------------------------------------------------
        INSERT INTO [dbo].[T135Ecritures] (
            [EcrituresGUID],[CompanyGUID],[JournauxId],[PeriodeId],
            [PartyId],[DateEcriture],[NumeroPiece],[Libelle],
            [Statut],[SourceType],[SourceId],[Created],[CreatedBy]
        )
        VALUES (
            NEWID(),@CompanyGUID,@JournauxId,@PeriodeId,
            @PartyId,@DocumentDate,LEFT(@DocumentNumber, 50),   -- T440 : NumeroPiece = 50
            LEFT(CASE @TypeOperation
                WHEN 'VENTE'        THEN 'Facture client — '
                WHEN 'ACHAT'        THEN 'Facture fournisseur — '
                WHEN 'AVOIR_CLIENT' THEN 'Avoir client — '
                WHEN 'AVOIR_FOURN'  THEN 'Avoir fournisseur — '
                WHEN 'DEPENSE'      THEN 'Dépense — '
            END + ISNULL(@DocumentNumber,''), 250),   -- T440 : Libelle = 250
            'BROUILLON',
            CASE WHEN @TypeOperation IN ('VENTE','AVOIR_CLIENT')
                 THEN 'FACTURE_CLIENT'
                 ELSE 'FACTURE_FOURN'
            END,
            @DocumentId,GETDATE(),@UserId
        );
        SET @EcrituresId = SCOPE_IDENTITY();
        SET @Ordre = 1;
		
        -- ----------------------------------------------------
        -- 7. Ligne tiers — ordre 0, ABS(TotalTTC)
        -- ----------------------------------------------------
        SET @TotalTTCAbs = ABS(@TotalTTC);

        SET @CompteTiersId = CASE
            WHEN @TypeOperation IN ('VENTE','AVOIR_CLIENT') THEN @CompteClientId
            WHEN @TypeOperation IN ('ACHAT','AVOIR_FOURN')  THEN @CompteFournId
            WHEN @TypeOperation = 'DEPENSE'                 THEN @CompteBankId
        END;

        SET @SensTiers = CASE
            WHEN @TypeOperation = 'VENTE'        AND @TotalTTC >= 0 THEN 0
            WHEN @TypeOperation = 'VENTE'        AND @TotalTTC <  0 THEN 1
            WHEN @TypeOperation = 'AVOIR_CLIENT' AND @TotalTTC >= 0 THEN 1
            WHEN @TypeOperation = 'AVOIR_CLIENT' AND @TotalTTC <  0 THEN 0
            WHEN @TypeOperation = 'ACHAT'        AND @TotalTTC >= 0 THEN 1
            WHEN @TypeOperation = 'ACHAT'        AND @TotalTTC <  0 THEN 0
            WHEN @TypeOperation = 'AVOIR_FOURN'  AND @TotalTTC >= 0 THEN 0
            WHEN @TypeOperation = 'AVOIR_FOURN'  AND @TotalTTC <  0 THEN 1
            WHEN @TypeOperation = 'DEPENSE'                          THEN 1
            ELSE 0
        END;

        IF @TotalTTCAbs > 0   -- (T543) pas de ligne tiers à 0 $
        INSERT INTO [dbo].[T136LignesEcriture] (
            [LignesEcritureGUID],[EcrituresId],[PlanComptableId],
            [PartyId],[Libelle],[MontantDebit],[MontantCredit],
            [Ordre],[Created],[CreatedBy]
        )
        VALUES (
            NEWID(),@EcrituresId,@CompteTiersId,@PartyId,
            CASE @TypeOperation
                WHEN 'VENTE'        THEN 'Créance — '
                WHEN 'AVOIR_CLIENT' THEN 'Avoir — '
                WHEN 'ACHAT'        THEN 'Dette — '
                WHEN 'AVOIR_FOURN'  THEN 'Avoir fourn. — '
                WHEN 'DEPENSE'      THEN 'Dépense — '
            END + ISNULL(@DocumentNumber,''),
            CASE @SensTiers WHEN 0 THEN @TotalTTCAbs ELSE 0 END,
            CASE @SensTiers WHEN 1 THEN @TotalTTCAbs ELSE 0 END,
            0,GETDATE(),@UserId
        );

        -- ----------------------------------------------------
        -- 8. Lignes HT — curseur sur T061DocumentLine
        --    *** FALLBACK NUMÉROS MIS À JOUR ***
        -- ----------------------------------------------------
        DECLARE cur_lines CURSOR FOR
            SELECT
                l.[Id],
                LEFT(l.[Description], 250),   -- T439 : T136LignesEcriture.Libelle = 250
                CAST(ISNULL(l.[Amount], 0) AS DECIMAL(15,4)),
                l.[TaxeStatus],
                ISNULL(
                    l.[CompteComptable],
                    CASE @TypeOperation
                        WHEN 'VENTE'        THEN '4000'   -- était 6020
                        WHEN 'AVOIR_CLIENT' THEN '4000'   -- était 6020
                        ELSE '5000'                        -- était 7010
                    END
                ) AS CompteNumero
            FROM [dbo].[T061DocumentLine] l
            WHERE l.[DocumentId] = @DocumentId
            ORDER BY l.[Id];

        OPEN cur_lines;
        FETCH NEXT FROM cur_lines INTO
            @LineId,@Description,@Amount,@TaxeStatus,@CompteNumero;

        WHILE @@FETCH_STATUS = 0
        BEGIN
            SET @AmountAbs  = ABS(@Amount);
            SET @EstNegatif = CASE WHEN @Amount < 0 THEN 1 ELSE 0 END;

            IF @AmountAbs > 0
            BEGIN
                SELECT @CompteHtId = [Id]
                FROM [dbo].[T121PlanComptable]
                WHERE [Compte] = @CompteNumero AND [Actif] = 1
                  AND ([CompanyGUID] = @CompanyGUID OR [CompanyGUID] IS NULL)
                ORDER BY CASE WHEN [CompanyGUID] = @CompanyGUID THEN 0 ELSE 1 END
                OFFSET 0 ROWS FETCH NEXT 1 ROWS ONLY;

                IF @CompteHtId IS NULL
                    SET @CompteHtId = CASE
                        WHEN @TypeOperation IN ('VENTE','AVOIR_CLIENT')
                        THEN @CompteRevenuId
                        ELSE @CompteChargeId
                    END;

                -- T503 : compte de la ligne la plus forte (reçoit la TVP non récupérable)
                IF @AmountAbs > @MaxHt SELECT @MaxHt = @AmountAbs, @CompteMaxHt = @CompteHtId;

                SET @SensInverse = CASE
                    WHEN @TypeOperation = 'VENTE'
                     AND @EstNegatif = 0 THEN 0
                    WHEN @TypeOperation = 'VENTE'
                     AND @EstNegatif = 1 THEN 1
                    WHEN @TypeOperation = 'AVOIR_CLIENT'
                     AND @EstNegatif = 0 THEN 1
                    WHEN @TypeOperation = 'AVOIR_CLIENT'
                     AND @EstNegatif = 1 THEN 0
                    WHEN @TypeOperation IN ('ACHAT','DEPENSE')
                     AND @EstNegatif = 0 THEN 0
                    WHEN @TypeOperation IN ('ACHAT','DEPENSE')
                     AND @EstNegatif = 1 THEN 1
                    WHEN @TypeOperation = 'AVOIR_FOURN'
                     AND @EstNegatif = 0 THEN 1
                    WHEN @TypeOperation = 'AVOIR_FOURN'
                     AND @EstNegatif = 1 THEN 0
                    ELSE 0
                END;

                IF @TypeOperation IN ('VENTE','AVOIR_CLIENT')
                BEGIN
                    SET @DebitHT  = CASE @SensInverse WHEN 1 THEN @AmountAbs ELSE 0 END;
                    SET @CreditHT = CASE @SensInverse WHEN 0 THEN @AmountAbs ELSE 0 END;
                END
                ELSE
                BEGIN
                    SET @DebitHT  = CASE @SensInverse WHEN 0 THEN @AmountAbs ELSE 0 END;
                    SET @CreditHT = CASE @SensInverse WHEN 1 THEN @AmountAbs ELSE 0 END;
                END;

                INSERT INTO [dbo].[T136LignesEcriture] (
                    [LignesEcritureGUID],[EcrituresId],[PlanComptableId],
                    [Libelle],[MontantDebit],[MontantCredit],
                    [Ordre],[Created],[CreatedBy]
                )
                VALUES (
                    NEWID(),@EcrituresId,@CompteHtId,
                    ISNULL(@Description,
                        CASE @EstNegatif
                            WHEN 1 THEN 'Rabais/Escompte'
                            ELSE CASE @TypeOperation
                                WHEN 'VENTE'        THEN 'Vente'
                                WHEN 'AVOIR_CLIENT' THEN 'Avoir'
                                ELSE 'Achat'
                            END
                        END),
                    @DebitHT,@CreditHT,
                    @Ordre,GETDATE(),@UserId
                );
                SET @Ordre = @Ordre + 1;
            END

            FETCH NEXT FROM cur_lines INTO
                @LineId,@Description,@Amount,@TaxeStatus,@CompteNumero;
        END

        CLOSE cur_lines;
        DEALLOCATE cur_lines;

        -- ----------------------------------------------------
        -- 9. Taxes globales Option A
        --    Comptes identiques à section 5 (déjà corrigés)
        -- ----------------------------------------------------
        IF @TypeOperation IN ('VENTE','AVOIR_CLIENT')
        BEGIN
            IF @TPS_Doc <> 0
            BEGIN
                SET @SensInverse = CASE
                    WHEN @TypeOperation = 'VENTE'        AND @TPS_Doc >= 0 THEN 0
                    WHEN @TypeOperation = 'VENTE'        AND @TPS_Doc <  0 THEN 1
                    WHEN @TypeOperation = 'AVOIR_CLIENT' AND @TPS_Doc >= 0 THEN 1
                    WHEN @TypeOperation = 'AVOIR_CLIENT' AND @TPS_Doc <  0 THEN 0
                END;
                INSERT INTO [dbo].[T136LignesEcriture] (
                    [LignesEcritureGUID],[EcrituresId],[PlanComptableId],
                    [Libelle],[MontantDebit],[MontantCredit],[Ordre],[Created],[CreatedBy])
                VALUES (NEWID(),@EcrituresId,@CompteTPS_VId,
                    @NomT1 + ' ' + @TxT1 + '% — '+ISNULL(@DocumentNumber,''),
                    CASE @SensInverse WHEN 1 THEN ABS(@TPS_Doc) ELSE 0 END,
                    CASE @SensInverse WHEN 0 THEN ABS(@TPS_Doc) ELSE 0 END,
                    @Ordre,GETDATE(),@UserId);
                SET @Ordre = @Ordre + 1;
            END

            IF @TVQ_Doc <> 0
            BEGIN
                SET @SensInverse = CASE
                    WHEN @TypeOperation = 'VENTE'        AND @TVQ_Doc >= 0 THEN 0
                    WHEN @TypeOperation = 'VENTE'        AND @TVQ_Doc <  0 THEN 1
                    WHEN @TypeOperation = 'AVOIR_CLIENT' AND @TVQ_Doc >= 0 THEN 1
                    WHEN @TypeOperation = 'AVOIR_CLIENT' AND @TVQ_Doc <  0 THEN 0
                END;
                INSERT INTO [dbo].[T136LignesEcriture] (
                    [LignesEcritureGUID],[EcrituresId],[PlanComptableId],
                    [Libelle],[MontantDebit],[MontantCredit],[Ordre],[Created],[CreatedBy])
                VALUES (NEWID(),@EcrituresId,@CompteQST_VId,
                    @NomT2 + ' ' + @TxT2 + '% — '+ISNULL(@DocumentNumber,''),
                    CASE @SensInverse WHEN 1 THEN ABS(@TVQ_Doc) ELSE 0 END,
                    CASE @SensInverse WHEN 0 THEN ABS(@TVQ_Doc) ELSE 0 END,
                    @Ordre,GETDATE(),@UserId);
                SET @Ordre = @Ordre + 1;
            END
        END

        -- T554 : part non récupérable des codes de taxe (ex. repas et frais de
        -- représentation : 50 %). Elle va à la charge de la ligne, pas en taxe à
        -- recevoir. Calculée ligne par ligne sur la taxe enregistrée.
        DECLARE @NonRec TABLE (CompteId INT NULL, NR1 DECIMAL(15,2), NR2 DECIMAL(15,2));
        IF @TypeOperation IN ('ACHAT','AVOIR_FOURN','DEPENSE')
        BEGIN
            INSERT INTO @NonRec (CompteId, NR1, NR2)
            SELECT ISNULL(pc.[Id], ISNULL(@CompteMaxHt, @CompteChargeId)),
                   SUM(ROUND(ISNULL(l.[TPS], 0) * (100 - ISNULL(p.P1, 100)) / 100, 2)),
                   SUM(ROUND(ISNULL(l.[TVQ], 0) * (100 - ISNULL(p.P2, 100)) / 100, 2))
              FROM [dbo].[T061DocumentLine] l
             CROSS APPLY (SELECT MIN(CASE WHEN c.[TypeTaxe] IN ('TPS','TVH') THEN c.[PartRecuperable] END) AS P1,
                                 MIN(CASE WHEN c.[TypeTaxe] NOT IN ('TPS','TVH') THEN c.[PartRecuperable] END) AS P2
                            FROM [dbo].[T553TaxeComposante] c WHERE c.[TaxeCodeId] = l.[TaxeCodeId]) p
             OUTER APPLY (SELECT TOP 1 t.[Id] FROM [dbo].[T121PlanComptable] t
                           WHERE t.[Compte] = l.[CompteComptable] AND t.[Actif] = 1
                             AND (t.[CompanyGUID] = @CompanyGUID OR t.[CompanyGUID] IS NULL)
                           ORDER BY CASE WHEN t.[CompanyGUID] = @CompanyGUID THEN 0 ELSE 1 END) pc
             WHERE l.[DocumentId] = @DocumentId AND l.[TaxeCodeId] IS NOT NULL
             GROUP BY ISNULL(pc.[Id], ISNULL(@CompteMaxHt, @CompteChargeId))
            HAVING SUM(ROUND(ISNULL(l.[TPS], 0) * (100 - ISNULL(p.P1, 100)) / 100, 2)) <> 0
                OR SUM(ROUND(ISNULL(l.[TVQ], 0) * (100 - ISNULL(p.P2, 100)) / 100, 2)) <> 0;

            SET @TPS_Doc = @TPS_Doc - ISNULL((SELECT SUM(NR1) FROM @NonRec), 0);
            SET @TVQ_Doc = @TVQ_Doc - ISNULL((SELECT SUM(NR2) FROM @NonRec), 0);

            INSERT INTO [dbo].[T136LignesEcriture] (
                [LignesEcritureGUID],[EcrituresId],[PlanComptableId],
                [Libelle],[MontantDebit],[MontantCredit],[Ordre],[Created],[CreatedBy])
            SELECT NEWID(), @EcrituresId, n.CompteId,
                   N'Taxes non récupérables — ' + ISNULL(@DocumentNumber, ''),
                   CASE WHEN (@TypeOperation IN ('ACHAT','DEPENSE') AND n.NR1 + n.NR2 >= 0)
                          OR (@TypeOperation = 'AVOIR_FOURN' AND n.NR1 + n.NR2 < 0) THEN ABS(n.NR1 + n.NR2) ELSE 0 END,
                   CASE WHEN (@TypeOperation IN ('ACHAT','DEPENSE') AND n.NR1 + n.NR2 >= 0)
                          OR (@TypeOperation = 'AVOIR_FOURN' AND n.NR1 + n.NR2 < 0) THEN 0 ELSE ABS(n.NR1 + n.NR2) END,
                   @Ordre + ROW_NUMBER() OVER (ORDER BY n.CompteId) - 1, GETDATE(), @UserId
              FROM @NonRec n
             WHERE n.NR1 + n.NR2 <> 0;
            SET @Ordre = @Ordre + (SELECT COUNT(*) FROM @NonRec WHERE NR1 + NR2 <> 0);
        END

        IF @TypeOperation IN ('ACHAT','AVOIR_FOURN','DEPENSE')
        BEGIN
            IF @TPS_Doc <> 0
            BEGIN
                SET @SensInverse = CASE
                    WHEN @TypeOperation IN ('ACHAT','DEPENSE') AND @TPS_Doc >= 0 THEN 0
                    WHEN @TypeOperation IN ('ACHAT','DEPENSE') AND @TPS_Doc <  0 THEN 1
                    WHEN @TypeOperation = 'AVOIR_FOURN'        AND @TPS_Doc >= 0 THEN 1
                    WHEN @TypeOperation = 'AVOIR_FOURN'        AND @TPS_Doc <  0 THEN 0
                END;
                INSERT INTO [dbo].[T136LignesEcriture] (
                    [LignesEcritureGUID],[EcrituresId],[PlanComptableId],
                    [Libelle],[MontantDebit],[MontantCredit],[Ordre],[Created],[CreatedBy])
                VALUES (NEWID(),@EcrituresId,@CompteTPS_AId,
                    @NomT1 + ' récupérable ' + @TxT1 + '% — '+ISNULL(@DocumentNumber,''),
                    CASE @SensInverse WHEN 0 THEN ABS(@TPS_Doc) ELSE 0 END,
                    CASE @SensInverse WHEN 1 THEN ABS(@TPS_Doc) ELSE 0 END,
                    @Ordre,GETDATE(),@UserId);
                SET @Ordre = @Ordre + 1;
            END

            IF @TVQ_Doc <> 0
            BEGIN
                SET @SensInverse = CASE
                    WHEN @TypeOperation IN ('ACHAT','DEPENSE') AND @TVQ_Doc >= 0 THEN 0
                    WHEN @TypeOperation IN ('ACHAT','DEPENSE') AND @TVQ_Doc <  0 THEN 1
                    WHEN @TypeOperation = 'AVOIR_FOURN'        AND @TVQ_Doc >= 0 THEN 1
                    WHEN @TypeOperation = 'AVOIR_FOURN'        AND @TVQ_Doc <  0 THEN 0
                END;
                INSERT INTO [dbo].[T136LignesEcriture] (
                    [LignesEcritureGUID],[EcrituresId],[PlanComptableId],
                    [Libelle],[MontantDebit],[MontantCredit],[Ordre],[Created],[CreatedBy])
                VALUES (NEWID(),@EcrituresId,CASE WHEN @RegTaxe = 'PST' THEN ISNULL(@CompteMaxHt, @CompteChargeId) ELSE @CompteQST_AId END,
                    @NomT2 + CASE WHEN @RegTaxe = 'PST' THEN ' non récupérable ' ELSE ' récupérable ' END + @TxT2 + '% — '+ISNULL(@DocumentNumber,''),
                    CASE @SensInverse WHEN 0 THEN ABS(@TVQ_Doc) ELSE 0 END,
                    CASE @SensInverse WHEN 1 THEN ABS(@TVQ_Doc) ELSE 0 END,
                    @Ordre,GETDATE(),@UserId);
                SET @Ordre = @Ordre + 1;
            END
        END


		-- --------------------------------------------------
		--    sp_ComptabiliserDocument 92
		--select * from T135Ecritures
		--select * from T136LignesEcriture
		--rollback
		--return
        -- ----------------------------------------------------
        -- 10. Valide l'écriture
        -- ----------------------------------------------------
        UPDATE [dbo].[T135Ecritures]
        SET [Statut]='VALIDEE',[ValidatedAt]=GETDATE(),[ValidatedBy]=@UserId
        WHERE [Id] = @EcrituresId;

        -- ----------------------------------------------------
        -- 11. Lien T137DocumentEcriture
        -- ----------------------------------------------------
        INSERT INTO [dbo].[T137DocumentEcriture] (
            [DocumentEcritureGUID],[CompanyGUID],[DocumentId],
            [EcrituresId],[TypeEcriture],[Created],[CreatedBy]
        )
        VALUES (
            NEWID(),@CompanyGUID,@DocumentId,
            @EcrituresId,@TypeEcriture,GETDATE(),@UserId
        );

        -- ----------------------------------------------------
        -- 12. Marque T060Document comme comptabilisé
        -- ----------------------------------------------------
        UPDATE [dbo].[T060Document]
        SET [ComptabilisationStatus]='COMPTABILISE',
            [ComptabiliseeAt]=GETDATE()
        WHERE [Id] = @DocumentId;

        COMMIT TRANSACTION;
        SELECT @EcrituresId AS EcrituresId, @TypeOperation AS TypeOperation;

    END TRY
    BEGIN CATCH
        IF CURSOR_STATUS('global','cur_lines') >= 0
        BEGIN
            CLOSE cur_lines;
            DEALLOCATE cur_lines;
        END
        ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END;

GO
