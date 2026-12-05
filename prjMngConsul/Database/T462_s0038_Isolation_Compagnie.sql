-- ═════════════════════════════════════════════════════════════════════
-- T462 (2026-12-05) — Faille d'isolation : s0038GetInvoiceById lisait une facture
-- par son seul numéro, sans vérifier la compagnie. Un usager qui devinait un Id
-- (wbfInvoiceEdit.aspx?Id=… / wbfSupplierInvoinceEdit.aspx?Id=…) voyait la facture
-- d'une autre compagnie.
-- La proc reçoit @CompanyGUID et ne rend la facture que si elle est à cette compagnie.
-- @CompanyGUID est facultatif le temps que l'API mobile (MAUI/60SecAI.Api, qui
-- vérifie déjà la propriété par Ownership.OwnsDocumentAsync) soit redéployée avec
-- le paramètre ; ensuite, il pourra devenir obligatoire.
-- ═════════════════════════════════════════════════════════════════════
SET QUOTED_IDENTIFIER ON;
GO
CREATE OR ALTER PROCEDURE [dbo].[s0038GetInvoiceById]
    @InvoiceId   INT,
    @CompanyGUID UNIQUEIDENTIFIER = NULL
AS
SELECT [Id]
      ,[Created]
      ,[DocumentGUID]
      ,[CompanyGUID]
      ,coalesce([PartyGUID],CONVERT(UNIQUEIDENTIFIER, '00000000-0000-0000-0000-000000000000')) [PartyGUID]
      ,[DocumentTypeId]
      ,[StatusId]
      -- Dates renvoyees TELLES QUELLES : un brouillon n'a ni date de facture ni
      -- date d'echeance (les champs restent vides a l'ecran). Les deux sont
      -- attribuees a la comptabilisation par sp_ComptabiliserDocument.
      ,[DocumentDate] IssueDate
      ,DueDate
      ,[DocumentNumber]
      ,[SubTotal]
      ,[TPS]
      ,[TVQ]
      ,[SourceId]
      ,[imageGUID]
      ,[Name]
      ,[DisplayName]
      ,[TPS_Number]
      ,[TVQ_Number]
      ,[Total]
      ,[Address1]
      ,[Address2]
      ,[Address1] + ', ' + [City]   FullName
      ,[City]
      ,[State]
      ,[Country]
      ,[PostalCode]
      ,[Phone]
      ,[Email]
      ,[Note]
      ,ReceivedDate
      ,[PoNumber] PoNumber
      ,[DocumentNumber]  RefNo,
      case when [ComptabilisationStatus] ='COMPTABILISE' then 1 else 0 end Comptabilise
  FROM [dbo].[T060Document]
 WHERE [Id] = @InvoiceId
   AND (@CompanyGUID IS NULL OR [CompanyGUID] = @CompanyGUID);   -- T462
GO
