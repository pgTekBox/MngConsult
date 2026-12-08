-- =============================================================================
-- T479 : courriel du client dans la fiche soumission + envoi par courriel
--   T468Soumission.Courriel  : l'adresse à laquelle la soumission a été envoyée
--   T468Soumission.EnvoyeeLe : la date du dernier envoi
--   s1099GetClientsSoumission : rend aussi le courriel du client (T054, adresse type 1 d'abord)
--   s1095GetSoumission        : l'en-tête rend Courriel, EnvoyeeLe et ClientCourriel
--   s1106MarquerSoumissionEnvoyee : note l'envoi (adresse + date) ; une soumission
--                                   « NOUVELLE » passe « OUVERTE » (elle est chez le client)
-- =============================================================================
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO

IF COL_LENGTH('dbo.T468Soumission', 'Courriel') IS NULL
    ALTER TABLE dbo.T468Soumission ADD Courriel NVARCHAR(250) NULL;
IF COL_LENGTH('dbo.T468Soumission', 'EnvoyeeLe') IS NULL
    ALTER TABLE dbo.T468Soumission ADD EnvoyeeLe DATETIME NULL;
GO

-- Les clients de la compagnie pour la fiche de soumission (valeur = PartyGUID) + leur courriel.
CREATE OR ALTER PROCEDURE dbo.s1099GetClientsSoumission
    @CompanyGUID UNIQUEIDENTIFIER
AS
BEGIN
    SET NOCOUNT ON;
    SELECT p.PartyGUID, COALESCE(NULLIF(LTRIM(RTRIM(p.DisplayName)), ''), p.Name) AS Nom,
           ISNULL(LTRIM(RTRIM(a.Email)), '') AS Email
    FROM dbo.T050Party p
    OUTER APPLY (SELECT TOP 1 pa.Email FROM dbo.T054PartyAddress pa
                 WHERE pa.PartyId = p.Id AND ISNULL(LTRIM(RTRIM(pa.Email)), '') <> ''
                 ORDER BY CASE WHEN pa.AddressTypeId = 1 THEN 0 ELSE 1 END, pa.Id) a
    WHERE p.CompanyGUID = @CompanyGUID AND p.[Type] IN (1, 3) AND ISNULL(p.isDeleted, 0) = 0
    ORDER BY Nom;
END
GO

CREATE OR ALTER PROCEDURE dbo.s1095GetSoumission
    @CompanyGUID  UNIQUEIDENTIFIER,
    @SoumissionId INT
AS
BEGIN
    SET NOCOUNT ON;
    -- 1) L'en-tête (aucune ligne si la soumission n'est pas à la compagnie)
    SELECT s.Id, s.PartyGUID, s.TiersNom, s.Numero, s.DateSoumission, s.DateExpiration,
           s.Statut, s.SousTotal, s.TotalTaxes, s.Total, s.Note, s.SourceSysteme,
           s.FactureDocumentId, d.DocumentNumber AS FactureNumero,
           COALESCE(NULLIF(p.DisplayName, ''), p.Name, s.TiersNom) AS Client,
           s.Courriel, s.EnvoyeeLe, ISNULL(LTRIM(RTRIM(a.Email)), '') AS ClientCourriel
    FROM dbo.T468Soumission s
    LEFT JOIN dbo.T050Party p ON p.PartyGUID = s.PartyGUID AND p.CompanyGUID = @CompanyGUID
    LEFT JOIN dbo.T060Document d ON d.Id = s.FactureDocumentId AND d.CompanyGUID = @CompanyGUID
    OUTER APPLY (SELECT TOP 1 pa.Email FROM dbo.T054PartyAddress pa
                 WHERE pa.PartyId = p.Id AND ISNULL(LTRIM(RTRIM(pa.Email)), '') <> ''
                 ORDER BY CASE WHEN pa.AddressTypeId = 1 THEN 0 ELSE 1 END, pa.Id) a
    WHERE s.Id = @SoumissionId AND s.CompanyGUID = @CompanyGUID AND s.isDeleted = 0;

    -- 2) Les lignes
    SELECT l.Id, l.LigneNo, l.ProductId, l.ProduitNom, l.Description, l.Quantite, l.PrixUnitaire, l.Montant, l.Taxable
    FROM dbo.T469SoumissionLigne l
    JOIN dbo.T468Soumission s ON s.Id = l.SoumissionId
    WHERE s.Id = @SoumissionId AND s.CompanyGUID = @CompanyGUID AND s.isDeleted = 0
    ORDER BY l.LigneNo;

    -- 3) Le prochain numéro proposé : le plus grand numéro entier de la compagnie + 1
    -- (T476) aperçu selon la numérotation des paramètres ; le numéro est réservé à l enregistrement (s1096)
    SELECT dbo.f1103FormaterNumeroSoumission(@CompanyGUID, dbo.f1105RangSuivantSoumission(@CompanyGUID, CAST(GETDATE() AS DATE)), CAST(GETDATE() AS DATE)) AS ProchainNumero,
           ISNULL(dbo.fGetTX('TPS', 2), 0) AS TauxTPS, ISNULL(dbo.fGetTX('TVQ', 2), 0) AS TauxTVQ;
END
GO

-- Note l'envoi par courriel d'une soumission de la compagnie.
CREATE OR ALTER PROCEDURE dbo.s1106MarquerSoumissionEnvoyee
    @CompanyGUID  UNIQUEIDENTIFIER,
    @SoumissionId INT,
    @Courriel     NVARCHAR(250)
AS
BEGIN
    SET NOCOUNT ON;
    UPDATE dbo.T468Soumission
       SET Courriel = @Courriel,
           EnvoyeeLe = GETDATE(),
           Statut = CASE WHEN Statut = 'NOUVELLE' THEN 'OUVERTE' ELSE Statut END
     WHERE Id = @SoumissionId AND CompanyGUID = @CompanyGUID AND isDeleted = 0;
    SELECT @@ROWCOUNT AS Lignes;
END
GO
