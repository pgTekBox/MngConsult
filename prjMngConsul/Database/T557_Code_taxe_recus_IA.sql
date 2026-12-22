/* =====================================================================
   T557 : codes de taxe pour la lecture des reçus et factures par l'IA
   (suite de T553-T556)

   - s1181AssignerCodeTaxeParMontants : les montants lus sur la pièce
     restent ceux de la pièce ; les lignes sans code reçoivent le code de
     taxe dont les taux correspondent aux taxes de la pièce (taux effectifs
     TPS/TVQ sur le sous-total), sinon le code proposé ; sans taxe, le code
     proposé pour Exonéré. Le statut de taxe suit le code.
   - s0009SaveDocument (reçu fournisseur) et s0034SaveCustomerDocument
     (facture client) l'appellent à la fin.
   ===================================================================== */
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

/* T557 : f1178, le code proposé n'est jamais un code à récupération partielle */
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
                                                          -- T557 : jamais un code à récupération partielle (repas 50 %) comme code proposé
                                                          CASE WHEN EXISTS (SELECT 1 FROM dbo.T553TaxeComposante pc WHERE pc.[TaxeCodeId] = e.[Id] AND pc.[PartRecuperable] < 100) THEN 1 ELSE 0 END, e.[Id]) = 1
                     THEN 1 ELSE 0 END AS BIT) AS Defaut
      FROM e;
GO


CREATE OR ALTER PROCEDURE dbo.s1181AssignerCodeTaxeParMontants
    @DocumentId INT
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @g UNIQUEIDENTIFIER, @party UNIQUEIDENTIFIER, @d DATE, @vente BIT;
    SELECT @g = d.[CompanyGUID], @party = d.[PartyGUID], @d = CAST(ISNULL(d.[DocumentDate], GETDATE()) AS DATE),
           @vente = CASE WHEN d.[DocumentTypeId] IN (1, 3)
                           OR d.[DocumentTypeId] IN (SELECT t.[Id] FROM dbo.T065DocumentType t WHERE t.[Name] = 'FactureClient')
                         THEN 1 ELSE 0 END
      FROM dbo.T060Document d WHERE d.[Id] = @DocumentId;
    IF @g IS NULL OR NOT EXISTS (SELECT 1 FROM dbo.T553TaxeCode WHERE [CompanyGUID] = @g) RETURN;

    DECLARE @base DECIMAL(18,2), @t1 DECIMAL(18,2), @t2 DECIMAL(18,2);
    SELECT @base = SUM(ISNULL([Amount], 0)), @t1 = SUM(ISNULL([TPS], 0)), @t2 = SUM(ISNULL([TVQ], 0))
      FROM dbo.T061DocumentLine WHERE [DocumentId] = @DocumentId AND [TaxeCodeId] IS NULL;
    IF ISNULL(@base, 0) = 0 RETURN;
    DECLARE @R1 DECIMAL(9,4) = @t1 * 100 / @base, @R2 DECIMAL(9,4) = @t2 * 100 / @base;

    DECLARE @Codes TABLE (Id INT, Statut VARCHAR(20), T1 DECIMAL(9,4), T2 DECIMAL(9,4), Ok BIT, Defaut BIT);
    INSERT @Codes
    SELECT f.[Id], f.Statut, f.T1, f.T2,
           CASE WHEN f.[Actif] = 1 AND f.UsageOk = 1 AND f.NbTaux > 0 THEN 1 ELSE 0 END, f.Defaut
      FROM dbo.f1178CodesTaxeDoc(@g, CASE WHEN @vente = 1 THEN @party END, @d, @vente) f;

    DECLARE @code INT;
    IF @t1 = 0 AND @t2 = 0
        SET @code = (SELECT TOP 1 Id FROM @Codes WHERE Statut = 'EXEMPT' AND Defaut = 1);
    ELSE
    BEGIN
        SET @code = (SELECT TOP 1 cx.Id FROM @Codes cx
                      WHERE Statut = 'TAXABLE' AND Ok = 1 AND ABS(T1 - @R1) < 0.5 AND ABS(T2 - @R2) < 0.5
                      ORDER BY ABS(T1 - @R1) + ABS(T2 - @R2), Defaut DESC,
                               CASE WHEN EXISTS (SELECT 1 FROM dbo.T553TaxeComposante pc WHERE pc.[TaxeCodeId] = cx.Id AND pc.[PartRecuperable] < 100) THEN 1 ELSE 0 END, cx.Id);
        IF @code IS NULL SET @code = (SELECT TOP 1 Id FROM @Codes WHERE Statut = 'TAXABLE' AND Defaut = 1);
    END
    IF @code IS NULL RETURN;

    DECLARE @statut INT = (SELECT TOP 1 x.[Id] FROM dbo.T068TaxeStatus x
                            WHERE x.[TaxStatus] = (SELECT Statut FROM @Codes WHERE Id = @code)
                            ORDER BY CASE WHEN x.[CompanyGUID] = @g THEN 0 ELSE 1 END, x.[Id]);
    UPDATE dbo.T061DocumentLine
       SET [TaxeCodeId] = @code, [TaxeStatus] = ISNULL(@statut, [TaxeStatus])
     WHERE [DocumentId] = @DocumentId AND [TaxeCodeId] IS NULL;
END
GO
CREATE OR ALTER PROCEDURE [dbo].[s0009SaveDocument] @imageGUID uniqueidentifier as

--      s0009SaveDocument  '6E7F2478-69C1-4159-8A5B-F7FF38FDAF78'
--      s0009SaveDocument  'A091BD91-9738-4580-B5C8-FCC925CC7C9E'


--       exec A_DELETE_DOC


declare @CompanyGUID uniqueidentifier
declare @PartyGUID uniqueidentifier
declare @DocumentTypeId int 
declare @DocumentStatusId int
declare @DocumentSourceId int
declare @json varchar(max)
if (( select count(*) from [T060Document] where imageGUID = @imageGUID ) > 0 )
    return

declare @T060DocumentId int
declare @PartyId int
select  @CompanyGUID=CompanyGUID, @PartyGUID=PartyGUID,@json =[AI_JSON]  from [dbo].[T0001Receipt] where [imageGUID]=@imageGUID
 
select @PartyId=Id from  [dbo].[T050Party] where [PartyGUID]=@PartyGUID
 
select @DocumentTypeId = Id from [dbo].[T065DocumentType] where [Name] = 'ReceiptOCR'
select @DocumentStatusId = Id from [dbo].[T066DocumentStatus] where [Name] = 'Draft'
select @DocumentSourceId = Id from  [dbo].[T067DocumentSource]  where [Name] = 'OCR'

declare @Name varchar(500)
declare @DisplayName varchar(500)
declare @TPS varchar(20)
declare @TVQ varchar(20)


select @Name =Name,  @DisplayName= DisplayName,  @TPS= TPS,  @TVQ= TVQ from  [dbo].[T050Party] where id = @PartyId
declare @Total numeric(18,4) =  JSON_VALUE(@json, '$.total') 

declare @DocumentNumber varchar(200) = JSON_VALUE(@json, '$.receipt_number') 
declare @DocumentDate datetime  = dbo.fn_StringToDateTime (JSON_VALUE(@json, '$.receipt_date') )

declare @Address1 varchar(500)   
declare @Address2 varchar(500)    
declare @City varchar(50)
 
declare @State varchar(50)
declare @StateId int
declare @Country varchar(50)
declare @CountryId int
declare @PostalCode varchar(50)
declare @Phone varchar(50)
declare @Email varchar(150)
declare @Note varchar(max)
declare @AddressType int

select @AddressType = id from [dbo].[T064AddressType] where name = 'Billing'


select @Address1 = Address1 ,
      @Address2 = Address2,
      @City = City,
      @StateId = StateId,
      @CountryId = CountryId,
      @PostalCode = PostalCode,
      @Phone = Phone,
	  @Email = Email,
	  @Note = note
	  from [dbo].[T054PartyAddress] 
	  where [PartyId] =  @PartyId and [AddressTypeId] =@AddressType

select  @State = name from  [dbo].[T053State]  where [Id]=@StateId
select @Country =  Name from [dbo].[T052Country]  where [Id]=@CountryId
 


insert into [dbo].[T060Document] (  Address1,  Address2,    City , State , Country , PostalCode, Phone, Email, Note, [DocumentDate],Total,Name,DisplayName,TPS_Number,TVQ_Number, [DocumentNumber] ,[CompanyGUID],[PartyGUID],[DocumentTypeId] ,[StatusId],imageGUID,SourceId) 
                            values( @Address1, @Address2,   @City ,@State ,@Country ,@PostalCode,@Phone,@Email,@Note,@DocumentDate, @Total,@Name,@DisplayName,@TPS,@TVQ, @DocumentNumber,  @CompanyGUID,@PartyGUID,  @DocumentTypeId,@DocumentStatusId,@imageGUID,@DocumentSourceId)

set @T060DocumentId = @@IDENTITY

declare @Description varchar(2000)
declare @Qty numeric(18,4)
declare @UnitPrice numeric(18,4) 
declare @Amount numeric(18,4)
 --"items": [
 --   {
 --     "desc": "TABLETTE GRILLAGEE SUPER SLIDE 12\"X12' 471921",
 --     "qty": 1,
 --     "unit_price": 34.99,
 --     "amount": 34.99
 --   },
 --   {
 --     "desc": "SUPPORT FAST TRACK 12\" BLANC",
 --     "qty": 3,
 --     "unit_price": 5.99,
 --     "amount": 17.97
 --   }


INSERT INTO T061DocumentLine
(
    DocumentId,
    Description,
    Amount,
	UnitPrice,
	Qty,
	IncludeInRepport_TPS_TVQ,
	TaxeStatus
)
SELECT
    @T060DocumentId,
    [desc],
    amount,
	unit_price,
	qty,
	1,
	-- TaxeStatus n'etait pas renseigne : sp_RecalculerTotauxDocument, appelee
	-- au bout de s0024NormaliseTaxe, remet TPS et TVQ a 0 pour toute ligne dont
	-- TaxeStatus <> 1. Les documents issus de l'OCR sortaient donc toujours
	-- sans taxes, et leur Total valait le sous-total.
	1

FROM OPENJSON(@json, '$.items')
WITH
(
    [desc] VARCHAR(1000),
    amount numeric(18,4),
	unit_price  numeric(18,4),
	qty numeric(18,4)
)

/*
   Insert les ligne du document pour le rapport de taxe

   L'Id du rapport etait ecrit en dur (= 1). Ce rapport n'existe plus dans
   T070RapportTaxe : chaque insertion violait donc la cle etrangere
   FK_T071_T061DocumentLine_T070RapportTaxe_T070RapportTaxe et l'instruction
   etait annulee ("The INSERT statement conflicted with the FOREIGN KEY
   constraint..."), aussi bien depuis wbfReceipt.aspx que depuis le service.

   On resout maintenant le rapport de la compagnie du document dont la periode
   couvre la date du document. S'il n'y en a pas (date hors periode connue, ou
   compagnie sans rapport ouvert), on ne cree simplement pas le lien : le
   document reste valide, il sera rattache quand le rapport de la periode
   existera.
*/
declare @T070RapportTaxe_Id int
declare @DateRapport date = convert(date, coalesce(@DocumentDate, getdate()))

select top 1 @T070RapportTaxe_Id = [Id]
  from [dbo].[T070RapportTaxe]
 where [CompanyGUID]   = @CompanyGUID
   and @DateRapport   >= [DebutPeriode]
   and @DateRapport   <= [FinPeriode]
 order by [DebutPeriode] desc

if @T070RapportTaxe_Id is not null
begin
    insert into [dbo].[T071_T061DocumentLine_T070RapportTaxe]
        (T070RapportTaxe_Id  , T061DocumentLine_id )
        select  @T070RapportTaxe_Id, Id from  [dbo].[T061DocumentLine] where [DocumentId]=@T060DocumentId and [IncludeInRepport_TPS_TVQ] =1
end


--  Normalise les ligne du document, calcule TPS et TVQ
exec s0024NormaliseTaxe @T060DocumentId

/*
   Taxes reellement facturees.

   s0024NormaliseTaxe recalcule les taxes a partir des taux (5 % / 9,975 %).
   C'est le bon repli, mais ce n'est pas ce qu'on doit inscrire : pour un CTI /
   RTI, c'est le montant imprime sur le recu qui fait foi, pas une reestimation.
   Quand le JSON porte des montants de taxes, ils remplacent donc le calcul.

   Repartition au prorata du montant de chaque ligne, l'ecart d'arrondi allant
   sur la ligne la plus importante : la somme des lignes redonne exactement le
   montant du recu.
*/
declare @TPS_Json numeric(18,2)
declare @TVQ_Json numeric(18,2)

select @TPS_Json = sum(case when upper(t.name) like 'TPS%' or upper(t.name) like 'GST%' then t.amount end),
       @TVQ_Json = sum(case when upper(t.name) like 'TVQ%' or upper(t.name) like 'QST%' then t.amount end)
  from openjson(@json, '$.taxes')
  with ( name varchar(100), amount numeric(18,4) ) t

if (@TPS_Json is not null or @TVQ_Json is not null)
begin
    declare @Base numeric(18,4)
    select @Base = sum(coalesce([Amount], 0)) from [dbo].[T061DocumentLine] where [DocumentId] = @T060DocumentId

    if coalesce(@Base, 0) > 0
    begin
        update [dbo].[T061DocumentLine]
           set [TPS] = round(coalesce(@TPS_Json, 0) * coalesce([Amount], 0) / @Base, 2),
               [TVQ] = round(coalesce(@TVQ_Json, 0) * coalesce([Amount], 0) / @Base, 2)
         where [DocumentId] = @T060DocumentId

        -- Ecart d'arrondi : on le pose sur la ligne la plus grosse.
        declare @TPS_Reparti numeric(18,2)
        declare @TVQ_Reparti numeric(18,2)
        select @TPS_Reparti = sum(coalesce([TPS], 0)), @TVQ_Reparti = sum(coalesce([TVQ], 0))
          from [dbo].[T061DocumentLine] where [DocumentId] = @T060DocumentId

        declare @LigneMax int
        select top 1 @LigneMax = [Id] from [dbo].[T061DocumentLine]
         where [DocumentId] = @T060DocumentId order by coalesce([Amount], 0) desc, [Id]

        if @LigneMax is not null
            update [dbo].[T061DocumentLine]
               set [TPS] = coalesce([TPS], 0) + (coalesce(@TPS_Json, 0) - @TPS_Reparti),
                   [TVQ] = coalesce([TVQ], 0) + (coalesce(@TVQ_Json, 0) - @TVQ_Reparti)
             where [Id] = @LigneMax

        update [dbo].[T061DocumentLine]
           set [Total] = coalesce([Amount], 0) + coalesce([TPS], 0) + coalesce([TVQ], 0)
         where [DocumentId] = @T060DocumentId

        -- Les totaux de l'entete suivent les lignes.
        update d
           set [SubTotal] = x.SousTotal,
               [TPS]      = x.TPS,
               [TVQ]      = x.TVQ,
               [Total]    = x.SousTotal + x.TPS + x.TVQ
          from [dbo].[T060Document] d
         cross apply ( select sum(coalesce(l.[Amount], 0)) SousTotal,
                              sum(coalesce(l.[TPS], 0))    TPS,
                              sum(coalesce(l.[TVQ], 0))    TVQ
                         from [dbo].[T061DocumentLine] l where l.[DocumentId] = d.[Id] ) x
         where d.[Id] = @T060DocumentId
    end
end

-- T557 : code de taxe des lignes selon les taxes lues sur la pièce
exec s1181AssignerCodeTaxeParMontants @T060DocumentId
exec sp_ResoudreComptesDocument @T060DocumentId
exec s0025BuildTaxeRepport

GO
CREATE OR ALTER PROCEDURE [dbo].[s0034SaveCustomerDocument] @imageGUID uniqueidentifier as

--     s0034SaveCustomerDocument   '804E48CA-CBCE-4715-B233-44A7BF152028'
--      s0009SaveDocument  'A091BD91-9738-4580-B5C8-FCC925CC7C9E'


--       exec A_DELETE_DOC


declare @CompanyGUID uniqueidentifier
declare @PartyGUID uniqueidentifier
declare @DocumentTypeId int 
declare @DocumentStatusId int
declare @DocumentSourceId int
declare @json varchar(max)
if (( select count(*) from [T060Document] where imageGUID = @imageGUID ) > 0 )
    return

declare @T060DocumentId int
declare @PartyId int
select  @CompanyGUID=CompanyGUID, @PartyGUID=PartyGUID,@json =[AI_JSON]  from [dbo].[T0001Receipt] where [imageGUID]=@imageGUID
 
select @PartyId=Id from  [dbo].[T050Party] where [PartyGUID]=@PartyGUID
 
select @DocumentTypeId = Id from [dbo].[T065DocumentType] where [Name] = 'FactureClient'
select @DocumentStatusId = Id from [dbo].[T066DocumentStatus] where [Name] = 'Draft'
select @DocumentSourceId = Id from  [dbo].[T067DocumentSource]  where [Name] = 'OCR'

declare @Name varchar(500)
declare @DisplayName varchar(500)
 


  select @Name =Name,  
         @DisplayName= DisplayName   
  from  [dbo].[T050Party] where id = @PartyId

declare @Total numeric(18,4) =  JSON_VALUE(@json, '$.totals.total') 
declare @SubTotal numeric(18,4) =  JSON_VALUE(@json, '$.totals.subtotal') 

-- (un « select @SubTotal » de mise au point trainait ici : il renvoyait un jeu
--  de resultats parasite a l'appelant, il est retire.)
declare @TPS_amount numeric(18,2)
declare @TVQ_amount numeric(18,2)
set @TPS_amount = ( 
                    select top 1 amount 
					  from openjson(@json,'$.totals.taxes')
					  with (
					  code nvarchar(20)  '$.code' ,
					  amount numeric(18,2) '$.amount'
					  ) 
					  where code in ('TPS')
				     )
set @TVQ_amount = ( 
                    select top 1 amount 
					  from openjson(@json,'$.totals.taxes')
					  with (
					  code nvarchar(20)  '$.code' ,
					  amount numeric(18,2) '$.amount'
					  ) 
					  where code in ('TVQ')
				     )

declare @InvoiceNumber varchar(20) =JSON_VALUE(@json, '$.invoice.number') 
declare @DateFacturaion date       = dbo.fn_StringToDateTime (JSON_VALUE(@json, '$.invoice.issue_date') )  
declare @DueDate date       = dbo.fn_StringToDateTime (JSON_VALUE(@json, '$.invoice.due_date') )




--select @TPS_amount,@TVQ_amount,@DateFacturaion,@InvoiceNumber
--     s0034SaveCustomerDocument   '804E48CA-CBCE-4715-B233-44A7BF152028'
 
  
declare @Address1 varchar(500)   
declare @Address2 varchar(500)    
declare @City varchar(50)
 
declare @State varchar(50)
declare @StateId int
declare @Country varchar(50)
declare @CountryId int
declare @PostalCode varchar(50)
declare @Phone varchar(50)
declare @Email varchar(150)
declare @Note varchar(max)
declare @AddressType int

select @AddressType = id from [dbo].[T064AddressType] where name = 'Billing'


select @Address1 = Address1 ,
      @Address2 = Address2,
      @City = City,
      @StateId = StateId,
      @CountryId = CountryId,
      @PostalCode = PostalCode,
      @Phone = Phone,
	  @Email = Email,
	  @Note = note
	  from [dbo].[T054PartyAddress] 
	  where [PartyId] =  @PartyId and [AddressTypeId] =@AddressType

select  @State = name from  [dbo].[T053State]  where [Id]=@StateId
select @Country =  Name from [dbo].[T052Country]  where [Id]=@CountryId
 


insert into [dbo].[T060Document] (  Address1,  Address2,    City , State , Country , PostalCode, Phone, Email, Note, [DocumentDate],DueDate, Total,Name,DisplayName,  [DocumentNumber] ,[CompanyGUID],[PartyGUID],[DocumentTypeId] ,[StatusId],imageGUID,SourceId) 
                            values( @Address1, @Address2,   @City ,@State ,@Country ,@PostalCode,@Phone,@Email,@Note,@DateFacturaion,@DueDate, @Total,@Name,@DisplayName,  @InvoiceNumber,  @CompanyGUID,@PartyGUID,  @DocumentTypeId,@DocumentStatusId,@imageGUID,@DocumentSourceId)

 set @T060DocumentId = @@IDENTITY
  


INSERT INTO T061DocumentLine
(
    DocumentId,
    Description,
    Amount,
	UnitPrice,
	Qty,
	IncludeInRepport_TPS_TVQ,
	TaxeStatus
)
SELECT
    @T060DocumentId,
    [description],
    line_total,
	unit_price,
	quantity,
	1,
	-- TaxeStatus n'etait pas renseigne : sp_RecalculerTotauxDocument remet TPS
	-- et TVQ a 0 pour toute ligne dont TaxeStatus <> 1, et recalcule ensuite le
	-- Total de l'entete a partir des lignes. La facture client issue de l'OCR
	-- perdait donc ses taxes, et son Total tombait au sous-total alors que le
	-- JSON portait le bon montant.
	1

FROM OPENJSON(@json, '$.line_items')
WITH
(
    description VARCHAR(1000),
    line_total numeric(18,4),
	unit_price  numeric(18,4),
	quantity numeric(18,4)
)

/*
   Insert les ligne du document pour le rapport de taxe

declare @T070RapportTaxe_Id int = 1
insert into [dbo].[T071_T061DocumentLine_T070RapportTaxe]
    (T070RapportTaxe_Id  , T061DocumentLine_id )
	select  @T070RapportTaxe_Id, Id from  [dbo].[T061DocumentLine] where [DocumentId]=@T060DocumentId and [IncludeInRepport_TPS_TVQ] =1


--  Normalise les ligne du document, calcule TPS et TVQ
exec s0024NormaliseTaxe @T060DocumentId
exec s0025BuildTaxeRepport
*/
-- Calule les totaux a partir des ligne vers la T060Document
exec sp_RecalculerTotauxDocument  @T060DocumentId

/*
   Taxes reellement facturees.

   sp_RecalculerTotauxDocument recalcule les taxes aux taux courants. Sur une
   facture client, c'est le montant reellement facture qui fait foi : @TPS_amount
   et @TVQ_amount, deja lus plus haut dans $.totals.taxes, le remplacent.

   Repartition au prorata du montant de chaque ligne, l'ecart d'arrondi allant
   sur la ligne la plus importante : la somme des lignes redonne exactement le
   total de la facture.
*/
if (@TPS_amount is not null or @TVQ_amount is not null)
begin
    declare @Base numeric(18,4)
    select @Base = sum(coalesce([Amount], 0)) from [dbo].[T061DocumentLine] where [DocumentId] = @T060DocumentId

    if coalesce(@Base, 0) > 0
    begin
        update [dbo].[T061DocumentLine]
           set [TPS] = round(coalesce(@TPS_amount, 0) * coalesce([Amount], 0) / @Base, 2),
               [TVQ] = round(coalesce(@TVQ_amount, 0) * coalesce([Amount], 0) / @Base, 2)
         where [DocumentId] = @T060DocumentId

        declare @TPS_Reparti numeric(18,2)
        declare @TVQ_Reparti numeric(18,2)
        select @TPS_Reparti = sum(coalesce([TPS], 0)), @TVQ_Reparti = sum(coalesce([TVQ], 0))
          from [dbo].[T061DocumentLine] where [DocumentId] = @T060DocumentId

        declare @LigneMax int
        select top 1 @LigneMax = [Id] from [dbo].[T061DocumentLine]
         where [DocumentId] = @T060DocumentId order by coalesce([Amount], 0) desc, [Id]

        if @LigneMax is not null
            update [dbo].[T061DocumentLine]
               set [TPS] = coalesce([TPS], 0) + (coalesce(@TPS_amount, 0) - @TPS_Reparti),
                   [TVQ] = coalesce([TVQ], 0) + (coalesce(@TVQ_amount, 0) - @TVQ_Reparti)
             where [Id] = @LigneMax

        update [dbo].[T061DocumentLine]
           set [Total] = coalesce([Amount], 0) + coalesce([TPS], 0) + coalesce([TVQ], 0)
         where [DocumentId] = @T060DocumentId

        update d
           set [SubTotal] = x.SousTotal,
               [TPS]      = x.TPS,
               [TVQ]      = x.TVQ,
               [Total]    = x.SousTotal + x.TPS + x.TVQ
          from [dbo].[T060Document] d
         cross apply ( select sum(coalesce(l.[Amount], 0)) SousTotal,
                              sum(coalesce(l.[TPS], 0))    TPS,
                              sum(coalesce(l.[TVQ], 0))    TVQ
                         from [dbo].[T061DocumentLine] l where l.[DocumentId] = d.[Id] ) x
         where d.[Id] = @T060DocumentId
    end
end

-- T557 : code de taxe des lignes selon les taxes lues sur la pièce
exec s1181AssignerCodeTaxeParMontants @T060DocumentId

GO
