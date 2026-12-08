-- =============================================================================
-- T477 : retrait du paramètre « Nom du modèle PDF » (PDF_TEMPLATE)
--   Texte libre jamais utilisé par la production des PDF ; remplacé par le choix
--   des modèles (INV_MODELE, SOUM_MODELE, T475). Le paramètre reste en base mais
--   n'est plus affiché (wbfSetting) ni lu par l'importation des données.
--   s0862GetAssistantProfilData : l'assistant IA lit les modèles choisis à la place.
-- =============================================================================
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO

-- ---------------------------------------------------------------------------
-- s0862 : tout ce qu'il faut pour générer le profil, en plusieurs jeux de
--         résultats. AUCUNE donnée nominative : ni nom, ni adresse, ni numéro
--         d'identification (NEQ, NAS, BN, TPS/TVQ), ni compte bancaire.
--   1. paramètres de la compagnie (liste blanche par code)
--   2. présence des identifiants (oui/non seulement)
--   3. volumes des tiers et du catalogue
--   4. documents par type, état comptable et statut de paiement
--   5. échéances (factures clients en retard, à recevoir, à payer)
--   6. plan comptable (comptes actifs : numéro, nom, classe, sens)
--   7. exercices et périodes
--   8. journaux
--   9. écritures par statut
--  10. banque, relevé et paiements automatiques
--  11. intégrations, utilisateurs, abonnement
--  12. agenda, employés, reçus
-- ---------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE dbo.s0862GetAssistantProfilData
    @CompanyGUID uniqueidentifier
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Aujourdhui date = CAST(GETDATE() AS date);

    -- 1. paramètres non nominatifs
    SELECT p.ShortName, p.Name, p.ParamType, p.Categorie,
           CASE p.ParamType
                WHEN 'BOOL'    THEN CASE WHEN ISNULL(v.iVal, 0) = 1 THEN 'Oui' ELSE 'Non' END
                WHEN 'INT'     THEN CAST(v.iVal AS varchar(20))
                WHEN 'DECIMAL' THEN CAST(v.fVal AS varchar(30))
                WHEN 'DATE'    THEN CONVERT(varchar(10), v.dVal, 23)
                ELSE v.sVal
           END AS Valeur
      FROM dbo.T100ParamComptable p
      LEFT JOIN dbo.T101ParamValues v ON v.T100Id = p.Id AND v.CompanyGUID = @CompanyGUID
     WHERE p.CompanyGUID = @CompanyGUID
       AND p.ShortName IN ('PROVINCE','COUNTRY','FISCAL_YEAR_END','INCORP_DATE','CAE','STRUCTURE',
                           'TAX_FREQ','TAX_PAY_BANK','GST_RATE','QST_RATE','TAX_ROUNDING','TAX_MODE','TPS_REG_DATE','TVQ_REG_DATE',
                           'INV_MODELE','SOUM_MODELE','PDF_PAYMENT_TERMS','PDF_PAID_STAMP','PDF_EMAIL_AFTER_PAY',
                           'INV_NUM_START','INV_NUM_PREFIX','INV_NUM_DIGITS','INV_NUM_FORMAT','INV_NUM_RESET_YEARLY','INV_DRAFT_PREFIX',
                           'RECEIPT_AUTO_POST','VP','AP','CC','CF','DP','BNR','BNE','JOURNAL_OD')
     ORDER BY p.Categorie, p.Ordre;

    -- 2. identifiants : renseignés ou non (jamais la valeur)
    SELECT p.ShortName, p.Name,
           CASE WHEN NULLIF(LTRIM(RTRIM(ISNULL(v.sVal, ''))), '') IS NOT NULL OR ISNULL(v.iVal, 0) <> 0 THEN 1 ELSE 0 END AS Renseigne
      FROM dbo.T100ParamComptable p
      LEFT JOIN dbo.T101ParamValues v ON v.T100Id = p.Id AND v.CompanyGUID = @CompanyGUID
     WHERE p.CompanyGUID = @CompanyGUID
       AND p.ShortName IN ('LEGAL_NAME','TRADE_NAME','NEQ','FED_BN','GST_NO','QST_NO','HST_NO','ADDR1','CITY','POSTAL','PHONE','MAIL_FROM_EMAIL','MAIL_SIGNATURE','COMPTE_BANQUE','COMPTABLE')
     ORDER BY p.Categorie, p.Ordre;

    -- 3. tiers et catalogue
    SELECT
        (SELECT COUNT(*) FROM dbo.T050Party pa JOIN dbo.T055PartyType t ON t.Id = pa.Type WHERE pa.CompanyGUID = @CompanyGUID AND ISNULL(pa.isDeleted, 0) = 0 AND t.TypeCode IN ('CLIENT','CLIENT_FOURNISSEUR')) AS Clients,
        (SELECT COUNT(*) FROM dbo.T050Party pa JOIN dbo.T055PartyType t ON t.Id = pa.Type WHERE pa.CompanyGUID = @CompanyGUID AND ISNULL(pa.isDeleted, 0) = 0 AND t.TypeCode IN ('FOURNISSEUR','CLIENT_FOURNISSEUR')) AS Fournisseurs,
        (SELECT COUNT(*) FROM dbo.T050Party pa WHERE pa.CompanyGUID = @CompanyGUID AND ISNULL(pa.isDeleted, 0) = 0 AND pa.StripeAccountId IS NOT NULL AND pa.StripeAccountId <> '') AS FournisseursStripe,
        (SELECT COUNT(*) FROM dbo.T050Party pa WHERE pa.CompanyGUID = @CompanyGUID AND ISNULL(pa.isDeleted, 0) = 0 AND pa.SquareCustomerId IS NOT NULL AND pa.SquareCustomerId <> '') AS ClientsSquare,
        (SELECT COUNT(*) FROM dbo.T075Products pr WHERE pr.CompanyGUID = @CompanyGUID AND ISNULL(pr.Actif, 1) = 1) AS ProduitsActifs,
        (SELECT COUNT(*) FROM dbo.T075Products pr WHERE pr.CompanyGUID = @CompanyGUID AND ISNULL(pr.Actif, 1) = 0) AS ProduitsInactifs,
        (SELECT COUNT(*) FROM dbo.T075Products pr WHERE pr.CompanyGUID = @CompanyGUID AND (pr.CompteVente IS NULL OR pr.CompteVente = '') AND (pr.CategoryId IS NULL OR pr.CategoryId = 0)) AS ProduitsSansCompteNiCategorie,
        (SELECT COUNT(*) FROM dbo.T076ProductCategory c WHERE c.CompanyGUID = @CompanyGUID) AS Categories,
        (SELECT COUNT(*) FROM dbo.T076ProductCategory c WHERE c.CompanyGUID = @CompanyGUID AND (c.CompteVente IS NULL OR c.CompteVente = '')) AS CategoriesSansCompteVente;

    -- 4. documents par type / état comptable / statut de paiement
    SELECT t.Name AS TypeDocument,
           ISNULL(d.ComptabilisationStatus, '') AS EtatComptable,
           ISNULL(s.Name, '') AS Statut,
           COUNT(*) AS Nb, ISNULL(SUM(d.Total), 0) AS Total
      FROM dbo.T060Document d
      JOIN dbo.T065DocumentType t ON t.Id = d.DocumentTypeId
      LEFT JOIN dbo.T066DocumentStatus s ON s.Id = d.StatusId
     WHERE d.CompanyGUID = @CompanyGUID
     GROUP BY t.Name, ISNULL(d.ComptabilisationStatus, ''), ISNULL(s.Name, '')
     ORDER BY t.Name, EtatComptable, Statut;

    -- 5. échéances (documents comptabilisés, non payés)
    SELECT t.Name AS TypeDocument,
           SUM(CASE WHEN d.DueDate < @Aujourdhui THEN 1 ELSE 0 END) AS NbEnRetard,
           SUM(CASE WHEN d.DueDate < @Aujourdhui THEN ISNULL(d.Total, 0) ELSE 0 END) AS TotalEnRetard,
           SUM(CASE WHEN d.DueDate >= @Aujourdhui THEN 1 ELSE 0 END) AS NbAVenir,
           SUM(CASE WHEN d.DueDate >= @Aujourdhui THEN ISNULL(d.Total, 0) ELSE 0 END) AS TotalAVenir,
           MIN(CASE WHEN d.DueDate < @Aujourdhui THEN d.DueDate END) AS PlusAncienneEcheance
      FROM dbo.T060Document d
      JOIN dbo.T065DocumentType t ON t.Id = d.DocumentTypeId
      LEFT JOIN dbo.T066DocumentStatus s ON s.Id = d.StatusId
     WHERE d.CompanyGUID = @CompanyGUID
       AND t.Name IN ('FactureClient','FactureFournisseur')
       AND ISNULL(s.Name, '') NOT IN ('Paid','Cancelled')
       AND ISNULL(d.ComptabilisationStatus, '') = 'COMPTABILISE'
     GROUP BY t.Name
     ORDER BY t.Name;

    -- 6. plan comptable
    SELECT pc.Compte, pc.Nom, pc.TypeBilan, pc.Sens, pc.Actif, pc.Systeme,
           cl.Code AS ClasseCode, cl.Description AS ClasseDescription, cp.Code AS ClasseParentCode
      FROM dbo.T121PlanComptable pc
      LEFT JOIN dbo.T120PlanComptable_Classe cl ON cl.Id = pc.ClasseId
      LEFT JOIN dbo.T120PlanComptable_Classe cp ON cp.Id = pc.ClasseParentId
     WHERE pc.CompanyGUID = @CompanyGUID
     ORDER BY pc.Compte;

    -- 7. exercices et périodes
    SELECT e.annee, e.date_debut, e.date_fin, e.statut,
           (SELECT COUNT(*) FROM dbo.T112Periodes p WHERE p.exercice_id = e.id) AS Periodes,
           (SELECT COUNT(*) FROM dbo.T112Periodes p WHERE p.exercice_id = e.id AND p.statut <> 'OUVERTE') AS PeriodesFermees
      FROM dbo.T111Exercices e
     WHERE e.CompanyGUID = @CompanyGUID
     ORDER BY e.annee;

    -- 8. journaux
    SELECT j.Code, j.Libelle, j.Type, j.Actif
      FROM dbo.T130Journaux j
     WHERE j.CompanyGUID = @CompanyGUID
     ORDER BY j.Code;

    -- 9. écritures par statut
    SELECT ISNULL(ec.Statut, '') AS Statut, COUNT(*) AS Nb, MIN(ec.DateEcriture) AS Premiere, MAX(ec.DateEcriture) AS Derniere
      FROM dbo.T135Ecritures ec
     WHERE ec.CompanyGUID = @CompanyGUID
     GROUP BY ISNULL(ec.Statut, '')
     ORDER BY Statut;

    -- 10. banque, relevé, paiements automatiques
    SELECT
        (SELECT COUNT(*) FROM dbo.T143PlaidAccount b WHERE b.CompanyGUID = @CompanyGUID AND ISNULL(b.Active, 0) = 1) AS ComptesBancairesActifs,
        (SELECT STRING_AGG(x.BankName, ', ') FROM (SELECT DISTINCT b.BankName FROM dbo.T143PlaidAccount b WHERE b.CompanyGUID = @CompanyGUID AND ISNULL(b.Active, 0) = 1) x) AS Banques,
        (SELECT ISNULL(c.PlaidAutoImport, 0) FROM dbo.T010Company c WHERE c.CompanyGUID = @CompanyGUID) AS ImportAutomatique,
        (SELECT COUNT(*) FROM dbo.T142ReleveBancaire r WHERE r.CompanyGUID = @CompanyGUID) AS MouvementsReleve,
        (SELECT COUNT(*) FROM dbo.T142ReleveBancaire r WHERE r.CompanyGUID = @CompanyGUID AND ISNULL(r.Statut, '') NOT IN (N'Réglé', N'Ignoré')) AS MouvementsNonRegles,
        (SELECT MAX(r.DateMouvement) FROM dbo.T142ReleveBancaire r WHERE r.CompanyGUID = @CompanyGUID) AS DernierMouvement,
        (SELECT COUNT(*) FROM dbo.T140Reglement g WHERE g.CompanyGUID = @CompanyGUID) AS Reglements,
        (SELECT COUNT(*) FROM dbo.T144AuthorizationAutoPay a WHERE a.CompanyGUID = @CompanyGUID AND a.RevokedDate IS NULL) AS AutorisationsAutoPay,
        (SELECT COUNT(*) FROM dbo.T060Document d WHERE d.CompanyGUID = @CompanyGUID AND ISNULL(d.AutoPay, 0) = 1 AND ISNULL(d.AutoPayStatus, '') IN ('PLANIFIE','SCHEDULED','PENDING')) AS PaiementsAutoProgrammes;

    -- 11. intégrations, utilisateurs, abonnement
    SELECT
        CASE WHEN c.SquareMerchantId IS NOT NULL AND c.SquareMerchantId <> '' THEN 1 ELSE 0 END AS SquareConnecte,
        c.SquareConnectedDate,
        CASE WHEN c.MailVerifiedAddress IS NOT NULL AND c.MailVerifiedAddress <> '' THEN 1 ELSE 0 END AS CourrielVerifie,
        CASE WHEN c.Sec60Email IS NOT NULL AND c.Sec60Email <> '' THEN 1 ELSE 0 END AS BoiteSec60,
        CASE WHEN c.Logo IS NOT NULL THEN 1 ELSE 0 END AS LogoPresent,
        CASE WHEN c.ComptableGUID IS NOT NULL THEN 1 ELSE 0 END AS ComptableRelie,
        (SELECT COUNT(*) FROM dbo.T015User u WHERE u.CompanyGUID = @CompanyGUID AND ISNULL(u.IsDeleted, 0) = 0 AND ISNULL(u.IsActive, 1) = 1) AS UtilisateursActifs,
        (SELECT COUNT(*) FROM dbo.T015User u WHERE u.CompanyGUID = @CompanyGUID AND ISNULL(u.IsDeleted, 0) = 0 AND ISNULL(u.IsAdmin, 0) = 1) AS Administrateurs,
        s.PlanName, s.Status AS StatutAbonnement, s.IsTrial, s.TrialEndOn, s.NextBillingDate, s.BillingCycle
      FROM dbo.T010Company c
      LEFT JOIN dbo.T020Subscription s ON s.Id = (SELECT TOP 1 Id FROM dbo.T020Subscription WHERE CompanyGUID = @CompanyGUID AND ISNULL(IsDeleted, 0) = 0 ORDER BY CreatedOn DESC)
     WHERE c.CompanyGUID = @CompanyGUID;

    -- 12. agenda, employés, reçus
    SELECT
        (SELECT COUNT(*) FROM dbo.T300Employees e WHERE e.CompanyGUID = @CompanyGUID AND ISNULL(e.Active, 1) = 1) AS EmployesActifs,
        (SELECT COUNT(*) FROM dbo.T300Employees e WHERE e.CompanyGUID = @CompanyGUID AND e.Sec60Email IS NOT NULL AND e.Sec60Email <> '') AS EmployesAvecBoite,
        (SELECT COUNT(*) FROM dbo.Appointments a WHERE a.CompanyGUID = @CompanyGUID AND ISNULL(a.IsDeleted, 0) = 0 AND a.StartDateTime >= GETDATE()) AS RendezVousAVenir,
        (SELECT COUNT(*) FROM dbo.Appointments a WHERE a.CompanyGUID = @CompanyGUID AND ISNULL(a.IsDeleted, 0) = 0 AND a.StartDateTime >= DATEADD(day, -30, GETDATE()) AND a.StartDateTime < GETDATE()) AS RendezVous30Jours,
        (SELECT COUNT(*) FROM dbo.T0001Receipt r WHERE r.CompanyGUID = @CompanyGUID) AS Recus,
        (SELECT COUNT(*) FROM dbo.T0001Receipt r WHERE r.CompanyGUID = @CompanyGUID AND r.AI_JSON IS NULL) AS RecusNonAnalyses;
END

GO
