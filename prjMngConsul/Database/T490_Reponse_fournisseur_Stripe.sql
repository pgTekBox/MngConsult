-- =============================================================================
-- T490 : réponse du fournisseur au courriel de paiement (« Voulez-vous être payé par
--        l'entremise de Stripe ? »), enregistrée dans l'ERP.
--   T490CourrielFournisseur : un envoi = un jeton ; les boutons Oui / Non du courriel
--     mènent à ReponseFournisseur.ashx?t=<jeton> (page publique, confirmation par POST).
--   s1112InsertCourrielFournisseur : inscrit l'envoi et son jeton.
--   s1113GetCourrielFournisseur   : l'envoi d'un jeton (pour la page publique).
--   s1114SetReponseFournisseur    : enregistre la réponse OUI / NON.
--   s0956GetJourneeTaches         : rend FacStripe / FacStripeLe / FacStripeDemande.
-- =============================================================================
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

IF OBJECT_ID('dbo.T490CourrielFournisseur') IS NULL
CREATE TABLE dbo.T490CourrielFournisseur (
    Id          INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_T490CourrielFournisseur PRIMARY KEY,
    CompanyGUID UNIQUEIDENTIFIER NOT NULL,
    DocumentId  INT NOT NULL,
    Jeton       UNIQUEIDENTIFIER NOT NULL CONSTRAINT UQ_T490_Jeton UNIQUE,
    Destinataire VARCHAR(200) NULL,
    MailId      INT NULL,
    UserId      INT NULL,
    EnvoyeLe    DATETIME NOT NULL CONSTRAINT DF_T490_EnvoyeLe DEFAULT (GETDATE()),
    Reponse     VARCHAR(10) NULL,       -- OUI / NON
    ReponduLe   DATETIME NULL,
    ReponseIP   VARCHAR(60) NULL
);
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'IX_T490_Document')
    CREATE INDEX IX_T490_Document ON dbo.T490CourrielFournisseur (CompanyGUID, DocumentId);
GO

CREATE OR ALTER PROCEDURE dbo.s1112InsertCourrielFournisseur
    @CompanyGUID UNIQUEIDENTIFIER,
    @DocumentId  INT,
    @Jeton       UNIQUEIDENTIFIER,
    @Destinataire VARCHAR(200) = NULL,
    @MailId      INT = NULL,
    @UserId      INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    IF NOT EXISTS (SELECT 1 FROM dbo.T060Document WHERE Id = @DocumentId AND CompanyGUID = @CompanyGUID)
        THROW 51021, 'Facture introuvable.', 1;
    INSERT INTO dbo.T490CourrielFournisseur (CompanyGUID, DocumentId, Jeton, Destinataire, MailId, UserId)
    VALUES (@CompanyGUID, @DocumentId, @Jeton, LEFT(@Destinataire, 200), @MailId, @UserId);
END
GO

CREATE OR ALTER PROCEDURE dbo.s1113GetCourrielFournisseur
    @Jeton UNIQUEIDENTIFIER
AS
BEGIN
    SET NOCOUNT ON;
    SELECT cf.Id, cf.Reponse, cf.ReponduLe,
           ISNULL(NULLIF(d.DocumentNumber, N''), CONVERT(nvarchar(20), d.Id)) AS Numero,
           COALESCE(NULLIF(LTRIM(RTRIM(d.Name)), N''), p.DisplayName, p.Name, N'') AS Fournisseur,
           dbo.fCompanyName(cf.CompanyGUID) AS Compagnie
    FROM dbo.T490CourrielFournisseur cf
    JOIN dbo.T060Document d ON d.Id = cf.DocumentId AND d.CompanyGUID = cf.CompanyGUID
    LEFT JOIN dbo.T050Party p ON p.PartyGUID = d.PartyGUID
    WHERE cf.Jeton = @Jeton;
END
GO

CREATE OR ALTER PROCEDURE dbo.s1114SetReponseFournisseur
    @Jeton   UNIQUEIDENTIFIER,
    @Reponse VARCHAR(10),
    @IP      VARCHAR(60) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    IF UPPER(@Reponse) NOT IN ('OUI', 'NON') THROW 51022, 'Réponse invalide.', 1;
    UPDATE dbo.T490CourrielFournisseur
       SET Reponse = UPPER(@Reponse), ReponduLe = GETDATE(), ReponseIP = LEFT(@IP, 60)
     WHERE Jeton = @Jeton;
    SELECT @@ROWCOUNT AS Lignes;
END
GO

CREATE OR ALTER PROCEDURE dbo.s0956GetJourneeTaches
    @UserId varchar(200)
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @uid uniqueidentifier;
    SELECT TOP 1 @uid = u.UserGUID
    FROM dbo.T015User u
    JOIN dbo.T332CabinetMembre m ON m.UserGUID = u.UserGUID AND m.IsActive = 1
    WHERE u.email = @UserId AND u.IsDeleted = 0
    ORDER BY m.Id;
    IF @uid IS NULL RETURN;

    SELECT
        t.Id,
        t.Titre,
        t.Description,
        CONVERT(varchar(40), t.CompanyGUID)       AS CompanyGUID,
        dbo.fCompanyName(t.CompanyGUID)            AS DossierNom,
        CONVERT(varchar(40), t.AssignedUserGUID)  AS AssignedUserGUID,
        LTRIM(RTRIM(ISNULL(au.FirstName, N'') + N' ' + ISNULL(au.LastName, N''))) AS AssignedNom,
        DATEDIFF(DAY, CAST(GETDATE() AS date), t.Echeance) AS Jours,
        t.Statut,
        t.Source,
        t.DocumentId,
        fac.FacNumero,
        fac.FacTiers,
        fac.FacDate,
        fac.FacEcheance,
        fac.FacMontant,
        fac.FacCourriel,
        fac.FacContact,
        fac.FacTel,
        rel.EnvoyeLe AS DernierRelance,
        rel.Canal    AS DernierRelanceCanal,
        stp.Reponse   AS FacStripe,
        stp.ReponduLe AS FacStripeLe,
        stp.Envoye    AS FacStripeDemande
    FROM dbo.T339DossierTache t
    JOIN dbo.fCabinetDossiers(@uid) f ON f.CompanyGUID = t.CompanyGUID
    LEFT JOIN dbo.T015User au ON au.UserGUID = t.AssignedUserGUID
    OUTER APPLY (
        SELECT
            ISNULL(NULLIF(d.DocumentNumber, N''), CONVERT(nvarchar(20), d.Id)) AS FacNumero,
            COALESCE(NULLIF(v.NameRaw, N''), d.Name, N'')                      AS FacTiers,
            CAST(d.DocumentDate AS date)                                       AS FacDate,
            CAST(d.DueDate AS date)                                            AS FacEcheance,
            CASE WHEN t.Source = N'FACT_RETARD' THEN ISNULL(v.ResteAPayer, 0)
                 ELSE ISNULL(d.Total, 0) - ISNULL(pc.Paye, 0) END              AS FacMontant,
            COALESCE(NULLIF(LTRIM(RTRIM(d.Email)), N''), adr.Email, N'')                       AS FacCourriel,
            COALESCE(adr.Attention, NULLIF(LTRIM(RTRIM(ISNULL(p.FirstName, N'') + N' ' + ISNULL(p.LastName, N''))), N''), N'') AS FacContact,
            COALESCE(NULLIF(LTRIM(RTRIM(d.Phone)), N''), NULLIF(LTRIM(RTRIM(p.Mobile)), N''), adr.Phone, NULLIF(LTRIM(RTRIM(p.AltPhone)), N''), N'') AS FacTel
        FROM dbo.T060Document d
        LEFT JOIN dbo.T050Party p ON p.PartyGUID = d.PartyGUID
        OUTER APPLY (SELECT TOP 1 NULLIF(LTRIM(RTRIM(a.Email)), N'') AS Email, NULLIF(LTRIM(RTRIM(a.Phone)), N'') AS Phone,
                            NULLIF(LTRIM(RTRIM(a.Attention)), N'') AS Attention
                     FROM dbo.T054PartyAddress a
                     WHERE a.PartyId = p.Id
                       AND (NULLIF(LTRIM(RTRIM(a.Email)), N'') IS NOT NULL OR NULLIF(LTRIM(RTRIM(a.Phone)), N'') IS NOT NULL)
                     ORDER BY a.Id) adr
        LEFT JOIN dbo.vwCustomersInvoices v ON t.Source = N'FACT_RETARD' AND v.Id = d.Id
        OUTER APPLY (SELECT SUM(rd.MontantImpute) AS Paye
                     FROM dbo.T141ReglementDocument rd
                     JOIN dbo.T140Reglement rg ON rg.Id = rd.ReglementId
                     WHERE t.Source = N'FACT_FOURN_RETARD' AND rd.DocumentId = d.Id
                       AND rg.Statut <> 'ANNULE' AND rg.Sens = 'DECAISSEMENT') pc
        WHERE d.Id = t.DocumentId
          AND d.CompanyGUID = t.CompanyGUID
          AND t.Source IN (N'FACT_RETARD', N'FACT_FOURN_RETARD')
    ) fac
    OUTER APPLY (SELECT TOP 1 r.EnvoyeLe, r.Canal FROM dbo.T206RappelFacture r
                 WHERE r.DocumentId = t.DocumentId AND r.CompanyGUID = t.CompanyGUID
                 ORDER BY r.EnvoyeLe DESC) rel
    -- (T490) Réponse du fournisseur à « Voulez-vous être payé par Stripe ? » : la plus récente
    OUTER APPLY (SELECT TOP 1 cf.Reponse, cf.ReponduLe, 1 AS Envoye FROM dbo.T490CourrielFournisseur cf
                 WHERE t.Source = N'FACT_FOURN_RETARD' AND cf.DocumentId = t.DocumentId AND cf.CompanyGUID = t.CompanyGUID
                 ORDER BY CASE WHEN cf.Reponse IS NULL THEN 1 ELSE 0 END, ISNULL(cf.ReponduLe, cf.EnvoyeLe) DESC) stp
    ORDER BY ISNULL(t.Echeance, '9999-12-31'), t.Id;
END

GO
