-- T471 — Plan comptable : un compte utilisé ne se supprime pas
--   s1101GetUtilisationsCompte : où le compte de la compagnie est utilisé (une ligne par endroit, avec le nombre)
--   s0050DeletePlanComptableCompte (mise à jour) : refuse un compte système ou utilisé, en disant où
-- Le compte est repéré par son Id (écritures, modèles) ou par son numéro dans la compagnie
-- (lignes de factures, produits, catégories, clients/fournisseurs, banque, employés, paramètres,
-- correspondances de l'importation).
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE dbo.s1101GetUtilisationsCompte
    @CompanyGUID UNIQUEIDENTIFIER,
    @Id          INT,
    @Lang        VARCHAR(2) = 'fr'
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @c VARCHAR(20) = (SELECT Compte FROM dbo.T121PlanComptable WHERE Id = @Id AND CompanyGUID = @CompanyGUID);
    IF @c IS NULL RETURN;

    DECLARE @u TABLE (Ordre INT, Fr NVARCHAR(100), En NVARCHAR(100), Es NVARCHAR(100), Nb INT);

    INSERT @u SELECT 1, N'écritures comptables', N'journal entries', N'asientos contables', COUNT(*)
        FROM dbo.T136LignesEcriture WHERE PlanComptableId = @Id;
    INSERT @u SELECT 2, N'modèles d''écriture', N'entry templates', N'plantillas de asiento', COUNT(*)
        FROM dbo.T139TemplateLignes WHERE PlanComptableId = @Id;
    INSERT @u SELECT 3, N'lignes de factures et de dépenses', N'invoice and expense lines', N'líneas de facturas y gastos', COUNT(*)
        FROM dbo.T061DocumentLine l JOIN dbo.T060Document d ON d.Id = l.DocumentId
        WHERE d.CompanyGUID = @CompanyGUID AND l.CompteComptable = @c;
    INSERT @u SELECT 4, N'produits', N'products', N'productos', COUNT(*)
        FROM dbo.T075Products WHERE CompanyGUID = @CompanyGUID AND (Account = @c OR CompteVente = @c OR CompteAchat = @c);
    INSERT @u SELECT 5, N'catégories de produits', N'product categories', N'categorías de productos', COUNT(*)
        FROM dbo.T076ProductCategory WHERE CompanyGUID = @CompanyGUID AND (CompteVente = @c OR CompteAchat = @c);
    INSERT @u SELECT 6, N'clients et fournisseurs', N'customers and suppliers', N'clientes y proveedores', COUNT(*)
        FROM dbo.T050Party WHERE CompanyGUID = @CompanyGUID AND (CompteAuxClient = @c OR CompteAuxFournisseur = @c);
    INSERT @u SELECT 7, N'paiements reçus ou faits', N'payments received or made', N'pagos recibidos o realizados', COUNT(*)
        FROM dbo.T140Reglement WHERE CompanyGUID = @CompanyGUID AND CompteBanque = @c;
    INSERT @u SELECT 8, N'lignes de relevé bancaire', N'bank statement lines', N'líneas de extracto bancario', COUNT(*)
        FROM dbo.T142ReleveBancaire WHERE CompanyGUID = @CompanyGUID AND CompteBanque = @c;
    INSERT @u SELECT 9, N'conciliations bancaires', N'bank reconciliations', N'conciliaciones bancarias', COUNT(*)
        FROM dbo.T207ConciliationBancaire WHERE CompanyGUID = @CompanyGUID AND (CompteGL = @c OR CompteBanque = @c);
    INSERT @u SELECT 10, N'employés', N'employees', N'empleados', COUNT(*)
        FROM dbo.T300Employees WHERE CompanyGUID = @CompanyGUID AND (BankAccount = @c OR ExpenseAccount = @c OR PayrollLiabilityAccount = @c);
    INSERT @u SELECT 11, N'paramètres de la compagnie (comptes par défaut)', N'company settings (default accounts)', N'parámetros de la compañía (cuentas predeterminadas)', COUNT(*)
        FROM dbo.v_Parameters WHERE CompanyGUID = @CompanyGUID
          AND ((ShortName IN ('VP', 'AP', 'CC', 'CF', 'DP', 'BNR', 'BNE', 'TAX_PAY_BANK') AND sVal = @c)
               OR (ShortName = 'COMPTE_BANQUE' AND CAST(iVal AS VARCHAR(20)) = @c));
    INSERT @u SELECT 12, N'correspondances de l''importation', N'import account mappings', N'correspondencias de la importación', COUNT(*)
        FROM dbo.T122PlanComptableAlias WHERE CompanyGUID = @CompanyGUID AND Compte = @c;

    SELECT CASE @Lang WHEN 'en' THEN En WHEN 'es' THEN Es ELSE Fr END AS Ou, Nb
    FROM @u WHERE Nb > 0 ORDER BY Ordre;
END
GO

CREATE OR ALTER PROCEDURE dbo.s0050DeletePlanComptableCompte
    @CompanyGUID    UNIQUEIDENTIFIER,
    @Id             INT
AS
BEGIN
    SET NOCOUNT ON;

    IF NOT EXISTS (SELECT 1 FROM [dbo].[T121PlanComptable]
                    WHERE [Id] = @Id AND [CompanyGUID] = @CompanyGUID)
    BEGIN
        RAISERROR('Ce compte n''appartient pas à votre plan comptable.', 16, 1)
        RETURN
    END

    -- Ne pas supprimer les comptes système
    IF EXISTS (SELECT 1 FROM [dbo].[T121PlanComptable]
                WHERE [Id] = @Id AND [Systeme] = 1)
    BEGIN
        RAISERROR('Ce compte est un compte système et ne peut pas être supprimé.', 16, 1)
        RETURN
    END

    -- T471 : un compte utilisé ne se supprime pas ; on dit où il sert.
    DECLARE @u TABLE (Ou NVARCHAR(100), Nb INT);
    INSERT @u EXEC dbo.s1101GetUtilisationsCompte @CompanyGUID, @Id, 'fr';
    IF EXISTS (SELECT 1 FROM @u)
    BEGIN
        DECLARE @liste NVARCHAR(1000) =
            STUFF((SELECT N', ' + CAST(Nb AS NVARCHAR(10)) + N' ' + Ou FROM @u FOR XML PATH(''), TYPE).value('.', 'NVARCHAR(1000)'), 1, 2, N'');
        DECLARE @msg NVARCHAR(1500) = N'Ce compte est utilisé (' + @liste + N') : il ne peut pas être supprimé. Rendez-le plutôt inactif dans sa fiche.';
        RAISERROR(@msg, 16, 1);
        RETURN
    END

    DELETE FROM [dbo].[T121PlanComptable]
     WHERE [Id] = @Id
       AND [CompanyGUID] = @CompanyGUID;
END
GO
