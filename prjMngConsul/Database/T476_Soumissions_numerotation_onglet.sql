-- =============================================================================
-- T476 : onglet « Soumission » des paramètres (numérotation + modèle PDF)
--   Catégorie SOUMISSION (wbfSetting, onglet Soumission) :
--     SOUM_NUM_START, SOUM_NUM_PREFIX, SOUM_NUM_DIGITS, SOUM_NUM_FORMAT,
--     SOUM_NUM_RESET_YEARLY (mêmes règles que INV_NUM_*) et SOUM_MODELE (déplacé de PDF).
--   Défauts = la numérotation d'avant : format {NUMERO}, départ 1001 ; avec ce
--   format, le compteur démarre après le plus grand numéro entier déjà utilisé.
--   Compteur : T062DocumentNumberCounter, DocumentTypeId = 468 (réservé aux soumissions).
--   f1103FormaterNumeroSoumission : applique le format à un rang donné.
--   s1104GenerateSoumissionNumber : réserve le numéro suivant (jamais un doublon).
--   f1105RangSuivantSoumission    : le rang que prendra la prochaine soumission (aperçu).
--   s1096SaveSoumission : une nouvelle soumission sans numéro saisi reçoit le suivant.
--   s1095GetSoumission  : ProchainNumero = l'aperçu (n'avance pas le compteur).
-- =============================================================================
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO

DECLARE @Model UNIQUEIDENTIFIER = '00000000-0000-0000-0000-000000000001';

INSERT INTO dbo.T100ParamComptable (ShortName, Name, ParamType, Categorie, Ordre, CompanyGUID)
SELECT v.ShortName, v.Name, v.ParamType, 'SOUMISSION', v.Ordre, @Model
FROM (VALUES
    ('SOUM_NUM_START',        N'Début du numéro',                 'INT',    510),
    ('SOUM_NUM_PREFIX',       N'Préfixe du numéro de soumission', 'STRING', 511),
    ('SOUM_NUM_DIGITS',       N'Nombre de chiffres',              'INT',    512),
    ('SOUM_NUM_FORMAT',       N'Format du numéro',                'STRING', 513),
    ('SOUM_NUM_RESET_YEARLY', N'Recommencer chaque année',        'BOOL',   514)
) v(ShortName, Name, ParamType, Ordre)
WHERE NOT EXISTS (SELECT 1 FROM dbo.T100ParamComptable p
                  WHERE p.CompanyGUID = @Model AND p.ShortName = v.ShortName);

INSERT INTO dbo.T101ParamValues (T100Id, CompanyGUID, iVal, sVal)
SELECT t.Id, @Model, d.iVal, d.sVal
FROM dbo.T100ParamComptable t
JOIN (VALUES ('SOUM_NUM_START', 1001, NULL), ('SOUM_NUM_PREFIX', NULL, 'SOU'),
             ('SOUM_NUM_DIGITS', 4, NULL), ('SOUM_NUM_FORMAT', NULL, '{NUMERO}'),
             ('SOUM_NUM_RESET_YEARLY', 0, NULL)) d(ShortName, iVal, sVal) ON d.ShortName = t.ShortName
WHERE t.CompanyGUID = @Model
  AND NOT EXISTS (SELECT 1 FROM dbo.T101ParamValues x WHERE x.T100Id = t.Id AND x.CompanyGUID = @Model);

-- Le modèle des soumissions passe dans l'onglet Soumission (toutes les compagnies).
UPDATE dbo.T100ParamComptable SET Categorie = 'SOUMISSION', Ordre = 520
WHERE ShortName = 'SOUM_MODELE' AND (Categorie <> 'SOUMISSION' OR Ordre <> 520);
GO

;WITH src (ShortName, NameFr, NameEn, NameEs) AS (
    SELECT * FROM (VALUES
        ('SOUM_NUM_START',        N'Début du numéro',                 N'Starting number',       N'Número inicial'),
        ('SOUM_NUM_PREFIX',       N'Préfixe du numéro de soumission', N'Quote number prefix',   N'Prefijo del número de presupuesto'),
        ('SOUM_NUM_DIGITS',       N'Nombre de chiffres',              N'Number of digits',      N'Cantidad de dígitos'),
        ('SOUM_NUM_FORMAT',       N'Format du numéro',                N'Number format',         N'Formato del número'),
        ('SOUM_NUM_RESET_YEARLY', N'Recommencer chaque année',        N'Restart every year',    N'Reiniciar cada año')
    ) v(ShortName, NameFr, NameEn, NameEs)
)
MERGE dbo.T102ParamI18n AS t
USING src AS s ON t.ShortName = s.ShortName
WHEN MATCHED THEN UPDATE SET NameFr = s.NameFr, NameEn = s.NameEn, NameEs = s.NameEs
WHEN NOT MATCHED THEN INSERT (ShortName, NameFr, NameEn, NameEs) VALUES (s.ShortName, s.NameFr, s.NameEn, s.NameEs);
GO

-- Le numéro de rang @Rang selon le format de la compagnie (date de référence @RefDate).
CREATE OR ALTER FUNCTION dbo.f1103FormaterNumeroSoumission(@CompanyGUID UNIQUEIDENTIFIER, @Rang INT, @RefDate DATE)
RETURNS NVARCHAR(50)
AS
BEGIN
    DECLARE @digits INT = ISNULL(NULLIF(dbo.fParamI(@CompanyGUID, 'SOUM_NUM_DIGITS'), 0), 4),
            @prefix NVARCHAR(50) = ISNULL(LTRIM(RTRIM(dbo.fParamS(@CompanyGUID, 'SOUM_NUM_PREFIX'))), ''),
            @format NVARCHAR(120) = ISNULL(NULLIF(LTRIM(RTRIM(dbo.fParamS(@CompanyGUID, 'SOUM_NUM_FORMAT'))), ''), '{NUMERO}');

    DECLARE @numStr VARCHAR(30) = CAST(@Rang AS VARCHAR(30));
    IF LEN(@numStr) < @digits SET @numStr = RIGHT(REPLICATE('0', @digits) + @numStr, @digits);
    IF @prefix = '' SET @format = REPLACE(REPLACE(@format, '{PREFIXE}-', ''), '{PREFIXE} ', '');

    SET @format = REPLACE(@format, '{PREFIXE}', @prefix);
    SET @format = REPLACE(@format, '{AAAA}', CAST(YEAR(@RefDate) AS VARCHAR(4)));
    SET @format = REPLACE(@format, '{MM}', RIGHT('0' + CAST(MONTH(@RefDate) AS VARCHAR(2)), 2));
    SET @format = REPLACE(@format, '{NUMERO}', @numStr);
    RETURN LEFT(@format, 50);
END
GO

-- Le rang que prendra la prochaine soumission (sans rien réserver).
CREATE OR ALTER FUNCTION dbo.f1105RangSuivantSoumission(@CompanyGUID UNIQUEIDENTIFIER, @RefDate DATE)
RETURNS INT
AS
BEGIN
    DECLARE @start INT = ISNULL(dbo.fParamI(@CompanyGUID, 'SOUM_NUM_START'), 1),
            @reset INT = ISNULL(dbo.fParamI(@CompanyGUID, 'SOUM_NUM_RESET_YEARLY'), 0),
            @format NVARCHAR(120) = ISNULL(NULLIF(LTRIM(RTRIM(dbo.fParamS(@CompanyGUID, 'SOUM_NUM_FORMAT'))), ''), '{NUMERO}');
    DECLARE @annee INT = CASE WHEN @reset = 1 THEN YEAR(@RefDate) ELSE 0 END;
    DECLARE @dernier INT = (SELECT DernierNumero FROM dbo.T062DocumentNumberCounter
                            WHERE CompanyGUID = @CompanyGUID AND DocumentTypeId = 468 AND Annee = @annee);
    -- Format purement numérique : jamais en dessous des numéros entiers déjà pris (reprise QuickBooks, saisie libre).
    IF @format = '{NUMERO}'
    BEGIN
        DECLARE @max BIGINT = (SELECT MAX(TRY_CAST(Numero AS BIGINT)) FROM dbo.T468Soumission WHERE CompanyGUID = @CompanyGUID);
        IF @max IS NOT NULL AND @max < 2000000000 AND @max > ISNULL(@dernier, 0) SET @dernier = CAST(@max AS INT);
    END
    DECLARE @n INT = ISNULL(@dernier, 0) + 1;
    IF @n < @start SET @n = @start;
    RETURN @n;
END
GO

-- Réserve le numéro de la prochaine soumission (sauts des numéros déjà utilisés).
CREATE OR ALTER PROCEDURE dbo.s1104GenerateSoumissionNumber
    @CompanyGUID UNIQUEIDENTIFIER,
    @RefDate     DATE,
    @Numero      NVARCHAR(50) OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET @RefDate = ISNULL(@RefDate, CAST(GETDATE() AS DATE));
    DECLARE @annee INT = CASE WHEN ISNULL(dbo.fParamI(@CompanyGUID, 'SOUM_NUM_RESET_YEARLY'), 0) = 1 THEN YEAR(@RefDate) ELSE 0 END;
    DECLARE @n INT = dbo.f1105RangSuivantSoumission(@CompanyGUID, @RefDate), @essais INT = 0;

    SET @Numero = dbo.f1103FormaterNumeroSoumission(@CompanyGUID, @n, @RefDate);
    WHILE EXISTS (SELECT 1 FROM dbo.T468Soumission WHERE CompanyGUID = @CompanyGUID AND Numero = @Numero) AND @essais < 10000
    BEGIN
        SET @n += 1; SET @essais += 1;
        SET @Numero = dbo.f1103FormaterNumeroSoumission(@CompanyGUID, @n, @RefDate);
    END

    UPDATE dbo.T062DocumentNumberCounter WITH (UPDLOCK, HOLDLOCK) SET DernierNumero = @n
    WHERE CompanyGUID = @CompanyGUID AND DocumentTypeId = 468 AND Annee = @annee;
    IF @@ROWCOUNT = 0
        INSERT dbo.T062DocumentNumberCounter (CompanyGUID, DocumentTypeId, Annee, DernierNumero)
        VALUES (@CompanyGUID, 468, @annee, @n);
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
           COALESCE(NULLIF(p.DisplayName, ''), p.Name, s.TiersNom) AS Client
    FROM dbo.T468Soumission s
    LEFT JOIN dbo.T050Party p ON p.PartyGUID = s.PartyGUID AND p.CompanyGUID = @CompanyGUID
    LEFT JOIN dbo.T060Document d ON d.Id = s.FactureDocumentId AND d.CompanyGUID = @CompanyGUID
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

CREATE OR ALTER PROCEDURE dbo.s1096SaveSoumission
    @CompanyGUID    UNIQUEIDENTIFIER,
    @SoumissionId   INT,               -- 0 = nouvelle
    @PartyGUID      UNIQUEIDENTIFIER,
    @Numero         NVARCHAR(50),
    @DateSoumission DATE,
    @DateExpiration DATE,
    @Note           NVARCHAR(MAX),
    @Lignes         NVARCHAR(MAX)      -- [{"p":12,"n":"Produit","d":"Texte","q":1,"u":100,"t":1}, …]
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    IF @PartyGUID IS NULL OR NOT EXISTS (SELECT 1 FROM dbo.T050Party WHERE PartyGUID = @PartyGUID AND CompanyGUID = @CompanyGUID)
    BEGIN RAISERROR('Choisissez un client de la compagnie.', 16, 1); RETURN; END

    IF ISNULL(@SoumissionId, 0) > 0
    BEGIN
        DECLARE @st VARCHAR(20) = (SELECT Statut FROM dbo.T468Soumission
                                   WHERE Id = @SoumissionId AND CompanyGUID = @CompanyGUID AND isDeleted = 0);
        IF @st IS NULL BEGIN RAISERROR('Soumission introuvable pour cette compagnie.', 16, 1); RETURN; END
        IF @st IN ('FACTUREE', 'ANNULEE') BEGIN RAISERROR('Cette soumission est facturée ou annulée : elle ne se modifie plus.', 16, 1); RETURN; END
    END

    DECLARE @tps DECIMAL(18,6) = ISNULL(dbo.fGetTX('TPS', 2), 0),
            @tvq DECIMAL(18,6) = ISNULL(dbo.fGetTX('TVQ', 2), 0);

    DECLARE @l TABLE (No INT IDENTITY(1,1), ProductId INT, ProduitNom NVARCHAR(250), Description NVARCHAR(MAX),
                      Quantite DECIMAL(18,4), PrixUnitaire DECIMAL(18,4), Montant DECIMAL(18,2), Taxable BIT);
    INSERT @l (ProductId, ProduitNom, Description, Quantite, PrixUnitaire, Montant, Taxable)
    SELECT pr.Id, COALESCE(pr.Name, NULLIF(LTRIM(RTRIM(j.n)), '')), NULLIF(LTRIM(RTRIM(j.d)), ''),
           ISNULL(j.q, 0), ISNULL(j.u, 0), ROUND(ISNULL(j.q, 0) * ISNULL(j.u, 0), 2), ISNULL(j.t, 1)
    FROM OPENJSON(ISNULL(@Lignes, '[]'))
         WITH (o INT '$.o', p INT '$.p', n NVARCHAR(250) '$.n', d NVARCHAR(MAX) '$.d',
               q DECIMAL(18,4) '$.q', u DECIMAL(18,4) '$.u', t BIT '$.t') j
    -- le produit doit être à la compagnie ; sinon la ligne reste sans produit
    LEFT JOIN dbo.T075Products pr ON pr.Id = j.p AND pr.CompanyGUID = @CompanyGUID
    WHERE NULLIF(LTRIM(RTRIM(ISNULL(j.d, ''))), '') IS NOT NULL OR pr.Id IS NOT NULL OR ISNULL(j.u, 0) <> 0
    ORDER BY j.o;

    IF NOT EXISTS (SELECT 1 FROM @l)
    BEGIN RAISERROR('Ajoutez au moins une ligne.', 16, 1); RETURN; END

    DECLARE @sous DECIMAL(18,2) = (SELECT SUM(Montant) FROM @l),
            @tax  DECIMAL(18,2) = (SELECT SUM(CASE WHEN Taxable = 1 THEN ROUND(Montant * @tps, 2) + ROUND(Montant * @tvq, 2) ELSE 0 END) FROM @l);

    SET @Numero = NULLIF(LTRIM(RTRIM(@Numero)), '');
    -- (T476) sans numéro saisi : le suivant selon la numérotation des paramètres
    IF @Numero IS NULL
        EXEC dbo.s1104GenerateSoumissionNumber @CompanyGUID, @DateSoumission, @Numero OUTPUT;

    BEGIN TRAN;
    IF ISNULL(@SoumissionId, 0) = 0
    BEGIN
        INSERT dbo.T468Soumission (CompanyGUID, PartyGUID, TiersNom, Numero, DateSoumission, DateExpiration, Statut,
                                   SousTotal, TotalTaxes, Total, Devise, Note, ModifiedAt)
        SELECT @CompanyGUID, @PartyGUID, COALESCE(NULLIF(p.DisplayName, ''), p.Name), @Numero,
               ISNULL(@DateSoumission, CAST(GETDATE() AS DATE)), @DateExpiration, 'OUVERTE',
               @sous, @tax, @sous + @tax, 'CAD', @Note, GETDATE()
        FROM dbo.T050Party p WHERE p.PartyGUID = @PartyGUID AND p.CompanyGUID = @CompanyGUID;
        SET @SoumissionId = SCOPE_IDENTITY();
    END
    ELSE
    BEGIN
        UPDATE s SET PartyGUID = @PartyGUID, TiersNom = COALESCE(NULLIF(p.DisplayName, ''), p.Name),
                     Numero = @Numero, DateSoumission = ISNULL(@DateSoumission, s.DateSoumission),
                     DateExpiration = @DateExpiration, Note = @Note,
                     SousTotal = @sous, TotalTaxes = @tax, Total = @sous + @tax, ModifiedAt = GETDATE()
        FROM dbo.T468Soumission s
        JOIN dbo.T050Party p ON p.PartyGUID = @PartyGUID AND p.CompanyGUID = @CompanyGUID
        WHERE s.Id = @SoumissionId AND s.CompanyGUID = @CompanyGUID;
        DELETE dbo.T469SoumissionLigne WHERE SoumissionId = @SoumissionId;
    END

    INSERT dbo.T469SoumissionLigne (SoumissionId, LigneNo, ProductId, ProduitNom, Description, Quantite, PrixUnitaire, Montant, Taxable)
    SELECT @SoumissionId, No, ProductId, ProduitNom, Description, Quantite, PrixUnitaire, Montant, Taxable FROM @l;
    COMMIT;

    SELECT @SoumissionId AS SoumissionId;
END
GO
