-- T553 : codes de taxe, composantes et taux datés (comme QuickBooks).
--
--   T553TaxeCode        un code nommé (« TPS/TVQ QC - 9,975 », « Exonéré »…), par compagnie
--   T553TaxeComposante  les taxes qui forment le code (TPS, TVQ, TVH, TVP), avec l'organisme,
--                       les comptes et la part récupérable sur les achats
--   T553TaxeTaux        les taux d'une composante, chacun avec sa DATE EFFECTIVE : quand un
--                       taux change, on AJOUTE une ligne, l'ancienne reste. Le taux d'une
--                       date = la ligne la plus récente dont la date effective est <= la date.
--
-- Premier temps : tables, écran wbfTaxeCodes, versement des codes de QuickBooks (étape 9).
-- Les factures gardent leur calcul actuel (T069) jusqu'au deuxième temps.
-- La préparation (staging) est seulement lue.
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

IF OBJECT_ID('dbo.T553TaxeCode') IS NULL
CREATE TABLE dbo.T553TaxeCode (
    [Id]          INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_T553TaxeCode PRIMARY KEY,
    [CompanyGUID] UNIQUEIDENTIFIER NOT NULL,
    [Nom]         NVARCHAR(200) NOT NULL,
    [Description] NVARCHAR(500) NULL,
    [Usage]       VARCHAR(10)  NOT NULL CONSTRAINT DF_T553TaxeCode_Usage DEFAULT ('LES_DEUX'),   -- VENTE, ACHAT, LES_DEUX
    [Genre]       VARCHAR(12)  NOT NULL CONSTRAINT DF_T553TaxeCode_Genre DEFAULT ('TAXABLE'),    -- TAXABLE, DETAXE, EXONERE, HORS_CHAMP, REDRESSEMENT
    [Actif]       BIT NOT NULL CONSTRAINT DF_T553TaxeCode_Actif DEFAULT (1),
    [Origine]     VARCHAR(10)  NOT NULL CONSTRAINT DF_T553TaxeCode_Origine DEFAULT ('MANUEL'),   -- MANUEL, BASE, QBO
    [SourceId]    NVARCHAR(100) NULL,
    [Created]     DATETIME NOT NULL CONSTRAINT DF_T553TaxeCode_Created DEFAULT (GETDATE()),
    [Modified]    DATETIME NULL
);
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'UX_T553TaxeCode_Nom')
    CREATE UNIQUE INDEX UX_T553TaxeCode_Nom ON dbo.T553TaxeCode ([CompanyGUID], [Nom]);
GO

IF OBJECT_ID('dbo.T553TaxeComposante') IS NULL
CREATE TABLE dbo.T553TaxeComposante (
    [Id]              INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_T553TaxeComposante PRIMARY KEY,
    [CompanyGUID]     UNIQUEIDENTIFIER NOT NULL,
    [TaxeCodeId]      INT NOT NULL CONSTRAINT FK_T553TaxeComposante_Code REFERENCES dbo.T553TaxeCode ([Id]),
    [Ordre]           INT NOT NULL CONSTRAINT DF_T553TaxeComposante_Ordre DEFAULT (1),
    [Nom]             NVARCHAR(100) NOT NULL,
    [TypeTaxe]        VARCHAR(10) NOT NULL CONSTRAINT DF_T553TaxeComposante_Type DEFAULT ('TPS'),   -- TPS, TVQ, TVH, TVP, AUTRE
    [Organisme]       VARCHAR(10) NULL,                                                            -- ARC, RQ, BC, SK, MB…
    [CompteVente]     VARCHAR(20) NULL,     -- taxe perçue (à payer)
    [CompteAchat]     VARCHAR(20) NULL,     -- taxe payée (à recevoir : CTI / RTI)
    [PartRecuperable] DECIMAL(9,4) NOT NULL CONSTRAINT DF_T553TaxeComposante_Part DEFAULT (100),   -- % récupérable sur les achats
    [Created]         DATETIME NOT NULL CONSTRAINT DF_T553TaxeComposante_Created DEFAULT (GETDATE())
);
GO

IF OBJECT_ID('dbo.T553TaxeTaux') IS NULL
CREATE TABLE dbo.T553TaxeTaux (
    [Id]            INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_T553TaxeTaux PRIMARY KEY,
    [CompanyGUID]   UNIQUEIDENTIFIER NOT NULL,
    [ComposanteId]  INT NOT NULL CONSTRAINT FK_T553TaxeTaux_Composante REFERENCES dbo.T553TaxeComposante ([Id]),
    [Taux]          DECIMAL(9,4) NOT NULL,          -- en % : 5, 9.975, 13
    [DateEffective] DATE NOT NULL,
    [Note]          NVARCHAR(300) NULL,
    [CreatedBy]     INT NULL,
    [Created]       DATETIME NOT NULL CONSTRAINT DF_T553TaxeTaux_Created DEFAULT (GETDATE())
);
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'UX_T553TaxeTaux_Date')
    CREATE UNIQUE INDEX UX_T553TaxeTaux_Date ON dbo.T553TaxeTaux ([ComposanteId], [DateEffective]);
GO

-- Date de départ connue d'un taux canadien courant (QuickBooks ne transmet pas les dates).
CREATE OR ALTER FUNCTION dbo.f1175DateDepartTaux (@TypeTaxe VARCHAR(10), @Taux DECIMAL(9,4))
RETURNS DATE
AS
BEGIN
    RETURN CASE
        WHEN @TypeTaxe = 'TPS' AND @Taux = 5      THEN '2008-01-01'
        WHEN @TypeTaxe = 'TVQ' AND @Taux = 9.975  THEN '2013-01-01'
        WHEN @TypeTaxe = 'TVH' AND @Taux = 13     THEN '2010-07-01'
        WHEN @TypeTaxe = 'TVH' AND @Taux = 15     THEN '2016-07-01'
        WHEN @TypeTaxe = 'TVH' AND @Taux = 14     THEN '2025-04-01'
        ELSE '2000-01-01' END;
END
GO

-- Les composantes d'un code et le taux en vigueur à une date.
CREATE OR ALTER FUNCTION dbo.f1176TauxTaxeCode (@CompanyGUID UNIQUEIDENTIFIER, @TaxeCodeId INT, @Date DATE)
RETURNS TABLE
AS
RETURN
    SELECT c.[Id] AS ComposanteId, c.[TaxeCodeId], c.[Ordre], c.[Nom], c.[TypeTaxe], c.[Organisme],
           c.[CompteVente], c.[CompteAchat], c.[PartRecuperable],
           t.[Taux], t.[DateEffective]
      FROM dbo.T553TaxeComposante c
     OUTER APPLY (SELECT TOP 1 x.[Taux], x.[DateEffective]
                    FROM dbo.T553TaxeTaux x
                   WHERE x.[ComposanteId] = c.[Id] AND x.[DateEffective] <= ISNULL(@Date, CAST(GETDATE() AS DATE))
                   ORDER BY x.[DateEffective] DESC) t
     WHERE c.[CompanyGUID] = @CompanyGUID AND c.[TaxeCodeId] = @TaxeCodeId;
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

CREATE OR ALTER PROCEDURE dbo.s1168SaveTaxeCode
    @CompanyGUID UNIQUEIDENTIFIER,
    @Id          INT,
    @Nom         NVARCHAR(200),
    @Description NVARCHAR(500) = NULL,
    @Usage       VARCHAR(10),
    @Genre       VARCHAR(12),
    @Actif       BIT
AS
BEGIN
    SET NOCOUNT ON;
    SET @Nom = LTRIM(RTRIM(ISNULL(@Nom, N'')));
    IF @Nom = N'' BEGIN SELECT 0 AS Id, 'NOM' AS Erreur; RETURN; END
    IF EXISTS (SELECT 1 FROM dbo.T553TaxeCode WHERE [CompanyGUID] = @CompanyGUID AND [Nom] = @Nom AND [Id] <> ISNULL(@Id, 0))
    BEGIN SELECT 0 AS Id, 'DOUBLON' AS Erreur; RETURN; END

    IF ISNULL(@Id, 0) = 0
    BEGIN
        INSERT INTO dbo.T553TaxeCode ([CompanyGUID], [Nom], [Description], [Usage], [Genre], [Actif], [Origine])
        VALUES (@CompanyGUID, @Nom, NULLIF(@Description, N''), @Usage, @Genre, ISNULL(@Actif, 1), 'MANUEL');
        SELECT CAST(SCOPE_IDENTITY() AS INT) AS Id, CAST(NULL AS VARCHAR(10)) AS Erreur;
        RETURN;
    END

    UPDATE dbo.T553TaxeCode
       SET [Nom] = @Nom, [Description] = NULLIF(@Description, N''), [Usage] = @Usage, [Genre] = @Genre,
           [Actif] = ISNULL(@Actif, 1), [Modified] = GETDATE()
     WHERE [Id] = @Id AND [CompanyGUID] = @CompanyGUID;
    SELECT @Id AS Id, CAST(NULL AS VARCHAR(10)) AS Erreur;
END
GO

-- Composante : création (avec son premier taux) ou modification (le taux se change par s1170).
CREATE OR ALTER PROCEDURE dbo.s1169SaveTaxeComposante
    @CompanyGUID     UNIQUEIDENTIFIER,
    @Id              INT,
    @TaxeCodeId      INT,
    @Nom             NVARCHAR(100),
    @TypeTaxe        VARCHAR(10),
    @Organisme       VARCHAR(10) = NULL,
    @CompteVente     VARCHAR(20) = NULL,
    @CompteAchat     VARCHAR(20) = NULL,
    @PartRecuperable DECIMAL(9,4) = 100,
    @Taux            DECIMAL(9,4) = NULL,
    @DateEffective   DATE = NULL,
    @UserId          INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    IF NOT EXISTS (SELECT 1 FROM dbo.T553TaxeCode WHERE [Id] = @TaxeCodeId AND [CompanyGUID] = @CompanyGUID)
    BEGIN SELECT 0 AS Id, 'CODE' AS Erreur; RETURN; END
    SET @Nom = LTRIM(RTRIM(ISNULL(@Nom, N'')));
    IF @Nom = N'' BEGIN SELECT 0 AS Id, 'NOM' AS Erreur; RETURN; END

    IF ISNULL(@Id, 0) = 0
    BEGIN
        IF @Taux IS NULL OR @DateEffective IS NULL BEGIN SELECT 0 AS Id, 'TAUX' AS Erreur; RETURN; END
        BEGIN TRANSACTION;
        INSERT INTO dbo.T553TaxeComposante ([CompanyGUID], [TaxeCodeId], [Ordre], [Nom], [TypeTaxe], [Organisme],
                                            [CompteVente], [CompteAchat], [PartRecuperable])
        VALUES (@CompanyGUID, @TaxeCodeId,
                ISNULL((SELECT MAX([Ordre]) FROM dbo.T553TaxeComposante WHERE [TaxeCodeId] = @TaxeCodeId), 0) + 1,
                @Nom, @TypeTaxe, NULLIF(@Organisme, ''), NULLIF(@CompteVente, ''), NULLIF(@CompteAchat, ''), ISNULL(@PartRecuperable, 100));
        DECLARE @n INT = SCOPE_IDENTITY();
        INSERT INTO dbo.T553TaxeTaux ([CompanyGUID], [ComposanteId], [Taux], [DateEffective], [CreatedBy])
        VALUES (@CompanyGUID, @n, @Taux, @DateEffective, @UserId);
        COMMIT TRANSACTION;
        SELECT @n AS Id, CAST(NULL AS VARCHAR(10)) AS Erreur;
        RETURN;
    END

    UPDATE dbo.T553TaxeComposante
       SET [Nom] = @Nom, [TypeTaxe] = @TypeTaxe, [Organisme] = NULLIF(@Organisme, ''),
           [CompteVente] = NULLIF(@CompteVente, ''), [CompteAchat] = NULLIF(@CompteAchat, ''),
           [PartRecuperable] = ISNULL(@PartRecuperable, 100)
     WHERE [Id] = @Id AND [CompanyGUID] = @CompanyGUID;
    SELECT @Id AS Id, CAST(NULL AS VARCHAR(10)) AS Erreur;
END
GO

-- Un taux daté. Nouvelle date : une ligne de plus (l'ancien taux reste). Même date : correction.
CREATE OR ALTER PROCEDURE dbo.s1170AddTaxeTaux
    @CompanyGUID   UNIQUEIDENTIFIER,
    @ComposanteId  INT,
    @Taux          DECIMAL(9,4),
    @DateEffective DATE,
    @Note          NVARCHAR(300) = NULL,
    @UserId        INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    IF NOT EXISTS (SELECT 1 FROM dbo.T553TaxeComposante WHERE [Id] = @ComposanteId AND [CompanyGUID] = @CompanyGUID)
    BEGIN SELECT 0 AS Id, 'COMPOSANTE' AS Erreur; RETURN; END
    IF @Taux IS NULL OR @Taux < 0 OR @Taux > 100 OR @DateEffective IS NULL
    BEGIN SELECT 0 AS Id, 'TAUX' AS Erreur; RETURN; END

    DECLARE @Id INT = (SELECT [Id] FROM dbo.T553TaxeTaux WHERE [ComposanteId] = @ComposanteId AND [DateEffective] = @DateEffective);
    IF @Id IS NOT NULL
    BEGIN
        UPDATE dbo.T553TaxeTaux SET [Taux] = @Taux, [Note] = NULLIF(@Note, N''), [CreatedBy] = @UserId WHERE [Id] = @Id;
        SELECT @Id AS Id, 'CORRIGE' AS Erreur;
        RETURN;
    END
    INSERT INTO dbo.T553TaxeTaux ([CompanyGUID], [ComposanteId], [Taux], [DateEffective], [Note], [CreatedBy])
    VALUES (@CompanyGUID, @ComposanteId, @Taux, @DateEffective, NULLIF(@Note, N''), @UserId);
    SELECT CAST(SCOPE_IDENTITY() AS INT) AS Id, CAST(NULL AS VARCHAR(10)) AS Erreur;
END
GO

-- Retirer un taux saisi par erreur (jamais le dernier qui reste à la composante).
CREATE OR ALTER PROCEDURE dbo.s1171DeleteTaxeTaux
    @CompanyGUID UNIQUEIDENTIFIER,
    @Id          INT
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @c INT = (SELECT [ComposanteId] FROM dbo.T553TaxeTaux WHERE [Id] = @Id AND [CompanyGUID] = @CompanyGUID);
    IF @c IS NULL BEGIN SELECT 0 AS Fait, 'ABSENT' AS Erreur; RETURN; END
    IF (SELECT COUNT(*) FROM dbo.T553TaxeTaux WHERE [ComposanteId] = @c) <= 1
    BEGIN SELECT 0 AS Fait, 'DERNIER' AS Erreur; RETURN; END
    DELETE FROM dbo.T553TaxeTaux WHERE [Id] = @Id AND [CompanyGUID] = @CompanyGUID;
    SELECT 1 AS Fait, CAST(NULL AS VARCHAR(10)) AS Erreur;
END
GO

-- Retirer une composante (et ses taux).
CREATE OR ALTER PROCEDURE dbo.s1172DeleteTaxeComposante
    @CompanyGUID UNIQUEIDENTIFIER,
    @Id          INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    IF NOT EXISTS (SELECT 1 FROM dbo.T553TaxeComposante WHERE [Id] = @Id AND [CompanyGUID] = @CompanyGUID)
    BEGIN SELECT 0 AS Fait; RETURN; END
    BEGIN TRANSACTION;
    DELETE FROM dbo.T553TaxeTaux WHERE [ComposanteId] = @Id AND [CompanyGUID] = @CompanyGUID;
    DELETE FROM dbo.T553TaxeComposante WHERE [Id] = @Id AND [CompanyGUID] = @CompanyGUID;
    COMMIT TRANSACTION;
    SELECT 1 AS Fait;
END
GO

-- Les codes de base d'une compagnie qui n'en a aucun, selon sa province.
CREATE OR ALTER PROCEDURE dbo.s1173CreerTaxesDeBase
    @CompanyGUID UNIQUEIDENTIFIER,
    @UserId      INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    IF EXISTS (SELECT 1 FROM dbo.T553TaxeCode WHERE [CompanyGUID] = @CompanyGUID)
    BEGIN SELECT 0 AS NbCrees; RETURN; END

    DECLARE @Prov VARCHAR(4) = ISNULL(NULLIF(dbo.fParamS(@CompanyGUID, 'PROVINCE'), ''), 'QC');
    DECLARE @Org VARCHAR(10) = CASE WHEN @Prov = 'QC' THEN 'RQ' ELSE 'ARC' END;

    DECLARE @Base TABLE (Nom NVARCHAR(200), Genre VARCHAR(12), Ordre INT, Comp NVARCHAR(100), TypeTaxe VARCHAR(10), Taux DECIMAL(9,4));
    INSERT INTO @Base VALUES
        (N'TPS/TVQ QC - 9,975', 'TAXABLE', 1, N'TPS', 'TPS', 5),
        (N'TPS/TVQ QC - 9,975', 'TAXABLE', 2, N'TVQ 9,975', 'TVQ', 9.975),
        (N'TPS', 'TAXABLE', 1, N'TPS', 'TPS', 5),
        (N'TVQ QC - 9,975', 'TAXABLE', 1, N'TVQ 9,975', 'TVQ', 9.975),
        (N'TVH ON', 'TAXABLE', 1, N'TVH ON', 'TVH', 13),
        (N'Détaxé', 'DETAXE', 1, N'TPS/TVH détaxée', 'TPS', 0),
        (N'Exonéré', 'EXONERE', NULL, NULL, NULL, NULL),
        (N'Hors champ', 'HORS_CHAMP', NULL, NULL, NULL, NULL);

    BEGIN TRANSACTION;
    INSERT INTO dbo.T553TaxeCode ([CompanyGUID], [Nom], [Usage], [Genre], [Actif], [Origine])
    SELECT DISTINCT @CompanyGUID, b.Nom, 'LES_DEUX', b.Genre, 1, 'BASE' FROM @Base b;

    INSERT INTO dbo.T553TaxeComposante ([CompanyGUID], [TaxeCodeId], [Ordre], [Nom], [TypeTaxe], [Organisme], [CompteVente], [CompteAchat], [PartRecuperable])
    SELECT @CompanyGUID, k.[Id], b.Ordre, b.Comp, b.TypeTaxe,
           CASE WHEN b.TypeTaxe = 'TVH' THEN 'ARC' ELSE @Org END,
           CASE WHEN b.TypeTaxe IN ('TVQ', 'TVP') THEN '2210' ELSE '2200' END,
           CASE WHEN b.TypeTaxe IN ('TVQ', 'TVP') THEN '1460' ELSE '1450' END, 100
      FROM @Base b JOIN dbo.T553TaxeCode k ON k.[CompanyGUID] = @CompanyGUID AND k.[Nom] = b.Nom
     WHERE b.Comp IS NOT NULL;

    INSERT INTO dbo.T553TaxeTaux ([CompanyGUID], [ComposanteId], [Taux], [DateEffective], [Note], [CreatedBy])
    SELECT @CompanyGUID, c.[Id], b.Taux, dbo.f1175DateDepartTaux(b.TypeTaxe, b.Taux), N'Taux de base', @UserId
      FROM @Base b
      JOIN dbo.T553TaxeCode k ON k.[CompanyGUID] = @CompanyGUID AND k.[Nom] = b.Nom
      JOIN dbo.T553TaxeComposante c ON c.[TaxeCodeId] = k.[Id] AND c.[Nom] = b.Comp
     WHERE b.Comp IS NOT NULL;
    COMMIT TRANSACTION;

    SELECT COUNT(*) AS NbCrees FROM dbo.T553TaxeCode WHERE [CompanyGUID] = @CompanyGUID;
END
GO

-- Étape 9 : verser les codes de QuickBooks (staging.TaxeImport, lecture seule) dans T553.
-- Un code déjà versé n'est pas dupliqué ; un taux qui diffère du taux en vigueur
-- est AJOUTÉ (date du jour), l'ancien reste. @Compter = 1 : compte sans écrire.
CREATE OR ALTER PROCEDURE dbo.s1174VerserTaxesImport
    @CompanyGUID UNIQUEIDENTIFIER,
    @UserId      INT = NULL,
    @Compter     BIT = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    DECLARE @c UNIQUEIDENTIFIER = @CompanyGUID, @j DATE = CAST(GETDATE() AS DATE);
    DECLARE @Run INT = (SELECT MAX([RunId]) FROM staging.TaxeImport WHERE [CompanyGUID] = @c);
    DECLARE @Prov VARCHAR(4) = ISNULL(NULLIF(dbo.fParamS(@c, 'PROVINCE'), ''), 'QC');

    DECLARE @S TABLE (ExterneId NVARCHAR(200), Nom NVARCHAR(200), Description NVARCHAR(500), Actif BIT,
                      Genre VARCHAR(12), Usage VARCHAR(10), Composantes NVARCHAR(MAX));
    INSERT INTO @S
    SELECT t.[ExterneId], LEFT(LTRIM(RTRIM(COALESCE(NULLIF(t.[Nom], N''), t.[Code]))), 200), LEFT(t.[Description], 500),
           CASE WHEN t.[StatutSource] = 'inactive' THEN 0 ELSE 1 END,
           CASE WHEN t.[Nom] LIKE N'%Redressement%' THEN 'REDRESSEMENT'
                WHEN t.[Nom] LIKE N'%D_tax_%' OR t.[Nom] LIKE N'%z_ro%' THEN 'DETAXE'
                WHEN t.[Nom] LIKE N'%Exon_r_%' THEN 'EXONERE'
                WHEN t.[Nom] LIKE N'%Hors champ%' OR t.[Nom] LIKE N'%sans taxe%' THEN 'HORS_CHAMP'
                ELSE 'TAXABLE' END,
           CASE WHEN t.[Nom] LIKE N'%D_pense%' OR t.[Nom] LIKE N'%Repas%' OR t.[Nom] LIKE N'%repr_sentation%' THEN 'ACHAT'
                ELSE 'LES_DEUX' END,
           t.[Composantes]
      FROM staging.TaxeImport t
     WHERE t.[CompanyGUID] = @c AND t.[RunId] = @Run
       AND NULLIF(LTRIM(RTRIM(COALESCE(NULLIF(t.[Nom], N''), t.[Code]))), N'') IS NOT NULL;

    DECLARE @Cp TABLE (ExterneId NVARCHAR(200), Nom NVARCHAR(200), Ordre INT, Comp NVARCHAR(100), TypeTaxe VARCHAR(10), Taux DECIMAL(9,4));
    INSERT INTO @Cp
    SELECT s.ExterneId, s.Nom, CAST(j.[key] AS INT) + 1, LEFT(LTRIM(RTRIM(JSON_VALUE(j.[value], '$.nom'))), 100),
           CASE WHEN JSON_VALUE(j.[value], '$.nom') LIKE N'TVQ%' OR JSON_VALUE(j.[value], '$.nom') LIKE N'%QST%' THEN 'TVQ'
                WHEN JSON_VALUE(j.[value], '$.nom') LIKE N'TVH%' OR JSON_VALUE(j.[value], '$.nom') LIKE N'HST%' THEN 'TVH'
                WHEN JSON_VALUE(j.[value], '$.nom') LIKE N'TPS%' OR JSON_VALUE(j.[value], '$.nom') LIKE N'GST%' THEN 'TPS'
                WHEN JSON_VALUE(j.[value], '$.nom') LIKE N'TVP%' OR JSON_VALUE(j.[value], '$.nom') LIKE N'PST%'
                  OR JSON_VALUE(j.[value], '$.nom') LIKE N'TVD%' THEN 'TVP'
                ELSE 'AUTRE' END,
           ISNULL(TRY_CAST(REPLACE(JSON_VALUE(j.[value], '$.taux'), N',', N'.') AS DECIMAL(9,4)), 0)
      FROM @S s
     CROSS APPLY OPENJSON(CASE WHEN ISJSON(s.Composantes) = 1 THEN s.Composantes ELSE N'[]' END) j
     WHERE NULLIF(LTRIM(RTRIM(JSON_VALUE(j.[value], '$.nom'))), N'') IS NOT NULL;

    -- Codes à verser : absents de T553 (par identifiant QuickBooks, sinon par nom).
    DECLARE @Nouveaux INT = (SELECT COUNT(*) FROM @S s
                              WHERE NOT EXISTS (SELECT 1 FROM dbo.T553TaxeCode k WHERE k.[CompanyGUID] = @c
                                                  AND ((k.[Origine] = 'QBO' AND k.[SourceId] = s.ExterneId) OR k.[Nom] = s.Nom)));
    IF @Compter = 1
    BEGIN
        SELECT @Nouveaux AS NbAVerser, (SELECT COUNT(*) FROM @S) AS NbSource;
        RETURN;
    END

    BEGIN TRANSACTION;
    -- Un code de base du même nom devient le code de QuickBooks.
    UPDATE k SET k.[Origine] = 'QBO', k.[SourceId] = s.ExterneId, k.[Actif] = s.Actif,
                 k.[Description] = COALESCE(k.[Description], s.Description), k.[Modified] = GETDATE()
      FROM dbo.T553TaxeCode k JOIN @S s ON k.[Nom] = s.Nom
     WHERE k.[CompanyGUID] = @c AND (k.[SourceId] IS NULL OR k.[SourceId] <> s.ExterneId OR k.[Actif] <> s.Actif);

    INSERT INTO dbo.T553TaxeCode ([CompanyGUID], [Nom], [Description], [Usage], [Genre], [Actif], [Origine], [SourceId])
    SELECT @c, s.Nom, s.Description, s.Usage, s.Genre, s.Actif, 'QBO', s.ExterneId
      FROM @S s
     WHERE NOT EXISTS (SELECT 1 FROM dbo.T553TaxeCode k WHERE k.[CompanyGUID] = @c
                         AND ((k.[Origine] = 'QBO' AND k.[SourceId] = s.ExterneId) OR k.[Nom] = s.Nom));

    -- Composantes manquantes.
    INSERT INTO dbo.T553TaxeComposante ([CompanyGUID], [TaxeCodeId], [Ordre], [Nom], [TypeTaxe], [Organisme], [CompteVente], [CompteAchat], [PartRecuperable])
    SELECT @c, k.[Id], x.Ordre, x.Comp, x.TypeTaxe,
           CASE WHEN x.TypeTaxe = 'TVP' THEN @Prov WHEN x.TypeTaxe = 'TVH' THEN 'ARC' WHEN @Prov = 'QC' THEN 'RQ' ELSE 'ARC' END,
           CASE WHEN x.TypeTaxe IN ('TVQ', 'TVP') THEN '2210' ELSE '2200' END,
           CASE WHEN x.TypeTaxe IN ('TVQ', 'TVP') THEN '1460' ELSE '1450' END,
           CASE WHEN x.TypeTaxe = 'TVP' THEN 0 ELSE 100 END
      FROM @Cp x
      JOIN dbo.T553TaxeCode k ON k.[CompanyGUID] = @c AND ((k.[Origine] = 'QBO' AND k.[SourceId] = x.ExterneId) OR k.[Nom] = x.Nom)
     WHERE NOT EXISTS (SELECT 1 FROM dbo.T553TaxeComposante y WHERE y.[TaxeCodeId] = k.[Id] AND y.[Nom] = x.Comp);

    -- Taux : le premier reçoit sa date de départ connue ; un taux différent du taux
    -- en vigueur s'AJOUTE à la date du jour, l'ancien reste.
    INSERT INTO dbo.T553TaxeTaux ([CompanyGUID], [ComposanteId], [Taux], [DateEffective], [Note], [CreatedBy])
    SELECT @c, y.[Id], x.Taux,
           CASE WHEN NOT EXISTS (SELECT 1 FROM dbo.T553TaxeTaux z WHERE z.[ComposanteId] = y.[Id])
                THEN dbo.f1175DateDepartTaux(x.TypeTaxe, x.Taux) ELSE @j END,
           CASE WHEN NOT EXISTS (SELECT 1 FROM dbo.T553TaxeTaux z WHERE z.[ComposanteId] = y.[Id])
                THEN N'QuickBooks (date de départ : QuickBooks ne transmet pas la date du taux)'
                ELSE N'QuickBooks : nouveau taux' END,
           @UserId
      FROM @Cp x
      JOIN dbo.T553TaxeCode k ON k.[CompanyGUID] = @c AND ((k.[Origine] = 'QBO' AND k.[SourceId] = x.ExterneId) OR k.[Nom] = x.Nom)
      JOIN dbo.T553TaxeComposante y ON y.[TaxeCodeId] = k.[Id] AND y.[Nom] = x.Comp
     WHERE NOT EXISTS (SELECT 1 FROM dbo.T553TaxeTaux z WHERE z.[ComposanteId] = y.[Id] AND z.[Taux] = x.Taux)
       AND NOT EXISTS (SELECT 1 FROM dbo.T553TaxeTaux z WHERE z.[ComposanteId] = y.[Id] AND z.[DateEffective] = @j);
    COMMIT TRANSACTION;

    SELECT @Nouveaux AS NbVerses;
END
GO

-- La carte 9 : codes de la source, codes versés, à verser, à compléter (actifs taxables sans taux).
CREATE OR ALTER PROCEDURE dbo.s1177GetEtatTaxesCodes
    @CompanyGUID UNIQUEIDENTIFIER
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @v TABLE (NbAVerser INT, NbSource INT);
    INSERT INTO @v EXEC dbo.s1174VerserTaxesImport @CompanyGUID, NULL, 1;
    DECLARE @j DATE = CAST(GETDATE() AS DATE);
    SELECT v.NbSource, v.NbAVerser,
           (SELECT COUNT(*) FROM dbo.T553TaxeCode k WHERE k.[CompanyGUID] = @CompanyGUID) AS NbCodes,
           (SELECT COUNT(*) FROM dbo.T553TaxeCode k WHERE k.[CompanyGUID] = @CompanyGUID AND k.[Actif] = 1 AND k.[Genre] = 'TAXABLE'
               AND NOT EXISTS (SELECT 1 FROM dbo.f1176TauxTaxeCode(@CompanyGUID, k.[Id], @j) f WHERE f.[Taux] > 0)) AS NbACompleter
      FROM @v v;
END
GO

-- s1036 : un taux de T069 qui change s'ajoute (daté), l'ancien reste.
CREATE OR ALTER PROCEDURE [dbo].[s1036AppliquerParametresSource]
    @CompanyGUID UNIQUEIDENTIFIER,
    @Frequence   VARCHAR(20) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @Change TABLE (Parametre VARCHAR(50), Avant NVARCHAR(200), Apres NVARCHAR(200));

    -- ── Ce que dit la source ────────────────────────────────────────────────
    -- (T542) Les taux de la PROVINCE DE LA COMPAGNIE seulement. Avant : le plus haut taux de
    -- tous les codes de QuickBooks (13 % du code « TVH ON » pour une compagnie du Québec),
    -- copié sur toutes les provinces de T069.
    DECLARE @Prov VARCHAR(4) = ISNULL(NULLIF(dbo.fParamS(@CompanyGUID, 'PROVINCE'), ''), 'QC');
    DECLARE @StateId INT, @Regime VARCHAR(10);
    SELECT @Prov = r.[Province], @StateId = r.[StateId], @Regime = r.[Regime]
      FROM dbo.f1126RegimeTaxeProvince(@CompanyGUID, @Prov, NULL) r;

    DECLARE @Codes TABLE (Nom NVARCHAR(200), TPS DECIMAL(9,4), TVQ DECIMAL(9,4));
    INSERT INTO @Codes
    SELECT ISNULL(t.[Nom], N'') + N' ' + ISNULL(t.[Code], N''), t.[TauxTPS], t.[TauxTVQ]
      FROM staging.TaxeImport t
     WHERE t.[CompanyGUID] = @CompanyGUID AND t.[Statut] = 'RECONNUE';

    DECLARE @TPS DECIMAL(9,4), @TVQ DECIMAL(9,4);
    IF @Regime = 'TVH'
        -- Taxe harmonisée : le code de la province d'abord, sinon le seul taux harmonisé (> 5 %).
        SELECT @TPS = COALESCE(
            (SELECT MAX(c.TPS) FROM @Codes c WHERE c.TPS > 5 AND c.Nom LIKE N'%' + @Prov + N'%'),
            (SELECT CASE WHEN COUNT(DISTINCT c.TPS) = 1 THEN MAX(c.TPS) END FROM @Codes c WHERE c.TPS > 5));
    ELSE
        -- TPS fédérale : jamais un code TVH/HST.
        SELECT @TPS = MAX(c.TPS) FROM @Codes c
         WHERE c.TPS > 0 AND c.TPS <= 5 AND c.Nom NOT LIKE N'%TVH%' AND c.Nom NOT LIKE N'%HST%';

    IF @Regime = 'QC'
        SELECT @TVQ = MAX(c.TVQ) FROM @Codes c
         WHERE c.TVQ > 0 AND (c.Nom LIKE N'%TVQ%' OR c.Nom LIKE N'%QST%' OR c.Nom LIKE N'%QC%');
    ELSE IF @Regime = 'PST'
        SELECT @TVQ = MAX(c.TVQ) FROM @Codes c WHERE c.TVQ > 0 AND c.Nom LIKE N'%' + @Prov + N'%';

    DECLARE @Run INT = (SELECT MAX(d.[RunId]) FROM staging.ConnecteurDonnee d
                         WHERE d.[CompanyGUID] = @CompanyGUID AND d.[Ressource] = 'tax-agencies');
    DECLARE @NoTVQ NVARCHAR(100) = (SELECT TOP 1 NULLIF(LTRIM(RTRIM(JSON_VALUE(d.[Json], '$.TaxRegistrationNumber'))), '')
                                      FROM staging.ConnecteurDonnee d
                                     WHERE d.[RunId] = @Run AND d.[Ressource] = 'tax-agencies'
                                       AND JSON_VALUE(d.[Json], '$.DisplayName') LIKE N'%Revenu Qu%bec%'
                                       AND NULLIF(JSON_VALUE(d.[Json], '$.TaxRegistrationNumber'), '') IS NOT NULL);
    DECLARE @NoTPS NVARCHAR(100) = (SELECT TOP 1 NULLIF(LTRIM(RTRIM(JSON_VALUE(d.[Json], '$.TaxRegistrationNumber'))), '')
                                      FROM staging.ConnecteurDonnee d
                                     WHERE d.[RunId] = @Run AND d.[Ressource] = 'tax-agencies'
                                       AND (JSON_VALUE(d.[Json], '$.DisplayName') LIKE N'%Canada%'
                                            OR JSON_VALUE(d.[Json], '$.DisplayName') LIKE N'%ARC%'
                                            OR JSON_VALUE(d.[Json], '$.DisplayName') LIKE N'%CRA%')
                                       AND NULLIF(JSON_VALUE(d.[Json], '$.TaxRegistrationNumber'), '') IS NOT NULL);

    DECLARE @FinExercice DATE = (SELECT DATEADD(DAY, -1, DATEADD(YEAR, 1, e.[DebutExercice]))
                                   FROM dbo.T407DebutExerciceImport e WHERE e.[CompanyGUID] = @CompanyGUID);

    DECLARE @Freq VARCHAR(30) = CASE LOWER(ISNULL(@Frequence, ''))
                                    WHEN 'mois' THEN 'MENSUELLE'
                                    WHEN 'trimestre' THEN 'TRIMESTRIELLE'
                                    WHEN 'annee' THEN 'ANNUELLE' END;

    DECLARE @BNR VARCHAR(20) = (SELECT TOP 1 pc.[Compte]
                                  FROM staging.ImportPlanComptable i
                                  JOIN staging.CorrespondanceCompte c
                                    ON c.[CompanyGUID] = i.[CompanyGUID] AND c.[CleSource] = i.[CleSource]
                                  JOIN dbo.T121PlanComptable pc
                                    ON pc.[Id] = c.[PlanComptableId] AND pc.[CompanyGUID] = @CompanyGUID
                                 WHERE i.[CompanyGUID] = @CompanyGUID
                                   AND i.[SousTypeSource] = 'RetainedEarnings'
                                   AND c.[Action] IN ('LIER', 'CREER')
                                 ORDER BY i.[Id] DESC);

    -- ── Les valeurs, paramètre par paramètre ────────────────────────────────
    DECLARE @Valeurs TABLE (ShortName VARCHAR(50), Texte NVARCHAR(200), Nombre DECIMAL(18,6), Jour DATETIME);
    IF @TPS IS NOT NULL         INSERT INTO @Valeurs VALUES ('GST_RATE', NULL, @TPS, NULL);
    IF @TVQ IS NOT NULL         INSERT INTO @Valeurs VALUES ('QST_RATE', NULL, @TVQ, NULL);
    IF @NoTVQ IS NOT NULL       INSERT INTO @Valeurs VALUES ('QST_NO', @NoTVQ, NULL, NULL);
    IF @NoTPS IS NOT NULL       INSERT INTO @Valeurs VALUES ('GST_NO', @NoTPS, NULL, NULL);
    IF @FinExercice IS NOT NULL INSERT INTO @Valeurs VALUES ('FISCAL_YEAR_END', NULL, NULL, @FinExercice);
    IF @Freq IS NOT NULL        INSERT INTO @Valeurs VALUES ('TAX_FREQ', @Freq, NULL, NULL);
    IF @BNR IS NOT NULL         INSERT INTO @Valeurs VALUES ('BNR', @BNR, NULL, NULL);

    BEGIN TRANSACTION;

    UPDATE v
       SET v.[sVal] = CASE WHEN p.[ParamType] IN ('DECIMAL', 'DATE', 'INT') THEN v.[sVal] ELSE x.[Texte] END,
           v.[fVal] = CASE WHEN p.[ParamType] = 'DECIMAL' THEN x.[Nombre] ELSE v.[fVal] END,
           v.[dVal] = CASE WHEN p.[ParamType] = 'DATE' THEN x.[Jour] ELSE v.[dVal] END
    OUTPUT p.[ShortName],
           COALESCE(deleted.[sVal], CONVERT(NVARCHAR(40), deleted.[fVal]), CONVERT(NVARCHAR(10), deleted.[dVal], 23)),
           COALESCE(inserted.[sVal], CONVERT(NVARCHAR(40), inserted.[fVal]), CONVERT(NVARCHAR(10), inserted.[dVal], 23))
      INTO @Change
      FROM dbo.T101ParamValues v
      JOIN dbo.T100ParamComptable p ON p.[Id] = v.[T100Id] AND p.[CompanyGUID] = v.[CompanyGUID]
      JOIN @Valeurs x ON x.[ShortName] = p.[ShortName]
     WHERE v.[CompanyGUID] = @CompanyGUID
       AND (   (p.[ParamType] = 'DECIMAL' AND ISNULL(v.[fVal], -1) <> x.[Nombre])
            OR (p.[ParamType] = 'DATE'    AND ISNULL(v.[dVal], '19000101') <> x.[Jour])
            OR (p.[ParamType] NOT IN ('DECIMAL', 'DATE', 'INT') AND ISNULL(v.[sVal], '') <> ISNULL(x.[Texte], '')));

    -- Le taux de la compagnie (T069), dont se servent les factures.
    -- (T553) Un taux qui change s'AJOUTE, daté du jour : l'ancien reste pour les
    -- factures antérieures (avant : UPDATE, l'historique était perdu).
    IF @TPS IS NOT NULL OR @TVQ IS NOT NULL
    BEGIN
        DECLARE @j069 DATE = CAST(GETDATE() AS DATE);
        DECLARE @dId INT, @dTPS DECIMAL(18,6), @dTVQ DECIMAL(18,6), @dDate DATE;
        SELECT TOP 1 @dId = r.[Id], @dTPS = r.[TPS_Rate], @dTVQ = r.[TVQ_Rate], @dDate = r.[DateValide]
          FROM dbo.T069TaxeRate r
         WHERE r.[CompanyGUID] = @CompanyGUID AND r.[StateId] = @StateId AND r.[DateValide] <= @j069
         ORDER BY r.[DateValide] DESC;
        DECLARE @nTPS DECIMAL(18,6) = ISNULL(@TPS / 100.0, ISNULL(@dTPS, 0)),
                @nTVQ DECIMAL(18,6) = ISNULL(@TVQ / 100.0, ISNULL(@dTVQ, 0));
        IF @dId IS NULL OR @nTPS <> @dTPS OR @nTVQ <> @dTVQ
        BEGIN
            IF @dId IS NOT NULL AND @dDate = @j069
                UPDATE dbo.T069TaxeRate SET [TPS_Rate] = @nTPS, [TVQ_Rate] = @nTVQ WHERE [Id] = @dId;
            ELSE
                INSERT INTO dbo.T069TaxeRate ([StateId], [TPS_Rate], [TVQ_Rate], [DateValide], [Created], [CompanyGUID])
                VALUES (@StateId, @nTPS, @nTVQ, @j069, GETDATE(), @CompanyGUID);
            INSERT INTO @Change VALUES ('T069 taux',
                CONVERT(NVARCHAR(40), @dTPS) + N' / ' + CONVERT(NVARCHAR(40), @dTVQ),
                CONVERT(NVARCHAR(40), @nTPS) + N' / ' + CONVERT(NVARCHAR(40), @nTVQ) + N' dès ' + CONVERT(NVARCHAR(10), @j069, 23));
        END
    END

    COMMIT TRANSACTION;

    SELECT Parametre, Avant, Apres FROM @Change;
END
GO

-- s1165 : le popup de l'étape 9 lit l'état dans les codes de 60secondes (T553).
CREATE OR ALTER PROCEDURE dbo.s1165GetDonneesImportCarte
    @CompanyGUID UNIQUEIDENTIFIER,
    @Carte       VARCHAR(30)
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @c UNIQUEIDENTIFIER = @CompanyGUID;

    -- Début et fin de l'exercice repris (comme s1072).
    DECLARE @Debut DATE = (SELECT CAST(x.[DebutExercice] AS DATE) FROM dbo.T407DebutExerciceImport x WHERE x.[CompanyGUID] = @c);
    DECLARE @Fin DATE = DATEADD(DAY, -1, DATEADD(YEAR, 1, @Debut));
    IF @Fin IS NULL
        SELECT TOP 1 @Fin = CAST(e.[date_fin] AS DATE)
          FROM dbo.T111Exercices e
         WHERE e.[CompanyGUID] = @c AND e.[statut] = 'OUVERT'
           AND CAST(GETDATE() AS DATE) BETWEEN e.[date_debut] AND e.[date_fin];

    -- Le compte décidé de chaque compte de la source, par clé (numéro) ou par nom.
    DECLARE @decide TABLE (Cle NVARCHAR(400) PRIMARY KEY, Compte VARCHAR(20));
    IF @Carte IN ('balance', 'comptesbanque')
    BEGIN
        ;WITH f AS (
            SELECT x.[Compte], x.[ImportId], v.Cle
              FROM dbo.f1028CompteDecide(@c) x
             CROSS APPLY (VALUES (UPPER(x.[CleSource])), (x.[NomCle]), (x.[NomCompletCle]),
                                 (NULLIF(UPPER(x.[CompteSource]), '') + N' ' + x.[NomCle])) v(Cle)
             WHERE x.[Compte] IS NOT NULL AND v.Cle IS NOT NULL AND v.Cle <> N''),
        r AS (SELECT Cle, [Compte], ROW_NUMBER() OVER (PARTITION BY Cle ORDER BY [ImportId] DESC) AS rn FROM f)
        INSERT INTO @decide (Cle, Compte) SELECT Cle, [Compte] FROM r WHERE rn = 1;
    END

    -- 1. Compagnie, clients et fournisseurs
    IF @Carte = 'tiers'
    BEGIN
        -- T547 : l'état se lit dans 60secondes (f1166), pas dans la préparation.
        SELECT 'COMPAGNIE' AS GroupeCode, CAST(NULL AS NVARCHAR(200)) AS GroupeTexte,
               f.[Libelle] AS Element, f.[ValeurSource] AS Detail, CAST(NULL AS DATE) AS DateEl,
               CAST(NULL AS DECIMAL(18,2)) AS Montant,
               CASE WHEN NULLIF(LTRIM(RTRIM(f.[ValeurSource])), N'') IS NULL THEN 'ABSENT_SOURCE'
                    WHEN f.ShortName IS NULL THEN 'SANS_CHAMP'
                    WHEN f.ValeurIci IS NULL THEN 'A_INSCRIRE'
                    WHEN f.ParamType = 'DATE' AND TRY_CONVERT(DATE, f.[ValeurSource]) = TRY_CONVERT(DATE, f.ValeurIci) THEN 'INSCRIT_FICHE'
                    WHEN f.ShortName = 'TAXES_VENTE_ACTIVES'
                         AND CASE WHEN f.[ValeurSource] IN (N'True', N'true', N'1') THEN N'Oui' WHEN f.[ValeurSource] IN (N'False', N'false', N'0') THEN N'Non' ELSE f.[ValeurSource] END = f.ValeurIci THEN 'INSCRIT_FICHE'
                    WHEN LTRIM(RTRIM(f.[ValeurSource])) = f.ValeurIci THEN 'INSCRIT_FICHE'
                    ELSE 'A_INSCRIRE' END AS Etat,
               CASE WHEN f.ValeurIci IS NOT NULL AND LTRIM(RTRIM(f.[ValeurSource])) <> f.ValeurIci
                         AND NOT (f.ParamType = 'DATE' AND TRY_CONVERT(DATE, f.[ValeurSource]) = TRY_CONVERT(DATE, f.ValeurIci))
                         AND NOT (f.ShortName = 'TAXES_VENTE_ACTIVES' AND f.ValeurIci IN (N'Oui', N'Non'))
                    THEN f.ValeurIci END AS Note,
               CAST(NULL AS INT) AS RefId, 0 AS Tri1, f.[Ordre] AS Tri2, CAST(NULL AS NVARCHAR(400)) AS Tri3
          FROM dbo.f1166ChampSocieteImport(@c) f
        UNION ALL
        SELECT CASE f.[TypeImport] WHEN 'Client' THEN 'CLIENT' ELSE 'FOURNISSEUR' END, NULL,
               COALESCE(NULLIF(p.[DisplayName], ''), p.[Name]),
               NULLIF(CONCAT_WS(' · ', NULLIF(p.[City], ''), NULLIF(p.[Province], ''), NULLIF(p.[Email], ''), NULLIF(p.[Phone], '')), ''),
               NULL, p.[Balance],
               CASE p.[Status] WHEN 'Migrated' THEN 'CREE' WHEN 'Skipped' THEN 'EXISTE'
                               WHEN 'Error' THEN 'ERREUR' ELSE 'A_CREER' END,
               p.[ErrorMessage], p.[MigratedToPartyId],
               CASE f.[TypeImport] WHEN 'Client' THEN 1 ELSE 2 END, 0, COALESCE(NULLIF(p.[DisplayName], ''), p.[Name])
          FROM staging.PartyImport p
          JOIN staging.ImportFiles f ON f.[Id] = p.[ImportFileId]
         WHERE f.[CompanyGUID] = @c AND f.[TypeImport] IN ('Client', 'Fournisseur')
           AND f.[Id] = (SELECT MAX(g.[Id]) FROM staging.ImportFiles g WHERE g.[CompanyGUID] = @c AND g.[TypeImport] = f.[TypeImport])
        ORDER BY Tri1, Tri2, Tri3;
        RETURN;
    END

    -- 2. Plan comptable : chaque compte de la source et la décision prise
    IF @Carte = 'plan'
    BEGIN
        SELECT CAST(NULL AS VARCHAR(30)) AS GroupeCode, CAST(NULL AS NVARCHAR(200)) AS GroupeTexte,
               LTRIM(CONCAT(p.[CompteSource], ' ', COALESCE(NULLIF(p.[NomComplet], ''), p.[NomSource]))) AS Element,
               p.[TypeSource] AS Detail, CAST(NULL AS DATE) AS DateEl,
               TRY_CAST(REPLACE(REPLACE(NULLIF(LTRIM(RTRIM(p.[SoldeSource])), N''), N' ', N''), N',', N'.') AS DECIMAL(18,2)) AS Montant,
               CASE WHEN cc.[Action] = 'IGNORER' THEN 'IGNORE'
                    WHEN cc.[Action] = 'LIER' THEN 'LIE'
                    WHEN cc.[Action] = 'CREER' AND pd.[Id] IS NOT NULL THEN 'CREE'
                    WHEN cc.[Action] = 'CREER' THEN 'A_CREER'
                    WHEN pp.[Id] IS NOT NULL THEN 'LIE'
                    ELSE 'A_DECIDER' END AS Etat,
               COALESCE(LTRIM(CONCAT(pd.[Compte], ' ', pd.[Nom])), LTRIM(CONCAT(pp.[Compte], ' ', pp.[Nom])),
                        CASE WHEN cc.[Action] = 'LIER' THEN NULLIF(CONCAT(cc.[CompteCible], ' ', cc.[NomCible]), ' ') END) AS Note,
               COALESCE(pd.[Id], pp.[Id]) AS RefId
          FROM staging.ImportPlanComptable p
         OUTER APPLY (SELECT TOP 1 x.[Action], x.[PlanComptableId], x.[CompteCible], x.[NomCible]
                        FROM staging.CorrespondanceCompte x
                       WHERE x.[CompanyGUID] = @c AND x.[SystemeSource] = p.[SystemeSource] AND x.[CleSource] = p.[CleSource]
                       ORDER BY x.[Id] DESC) cc
          LEFT JOIN dbo.T121PlanComptable pd ON pd.[Id] = cc.[PlanComptableId] AND pd.[CompanyGUID] = @c
          LEFT JOIN dbo.T121PlanComptable pp ON pp.[Id] = p.[PlanComptableId] AND pp.[CompanyGUID] = @c
         WHERE p.[CompanyGUID] = @c AND p.[Statut] IN ('OK', 'EXISTE')
         ORDER BY p.[CompteSource], p.[NomSource];
        RETURN;
    END

    -- 3. Produits et services
    IF @Carte = 'produits'
    BEGIN
        SELECT CAST(NULL AS VARCHAR(30)) AS GroupeCode, CAST(NULL AS NVARCHAR(200)) AS GroupeTexte,
               p.[Name] AS Element,
               NULLIF(CONCAT_WS(' · ', NULLIF(p.[ItemType], ''), NULLIF(p.[Code], ''), NULLIF(p.[IncomeAccountName], '')), '') AS Detail,
               CAST(NULL AS DATE) AS DateEl, p.[Price] AS Montant,
               CASE p.[Status] WHEN 'Migrated' THEN 'CREE' WHEN 'Skipped' THEN 'EXISTE'
                               WHEN 'Error' THEN 'ERREUR' ELSE 'A_CREER' END AS Etat,
               p.[ErrorMessage] AS Note, p.[MigratedToProductId] AS RefId
          FROM staging.ProductImport p
          JOIN staging.ImportFiles f ON f.[Id] = p.[ImportFileId]
         WHERE f.[CompanyGUID] = @c AND f.[TypeImport] = 'Produit'
           AND f.[Id] = (SELECT MAX(g.[Id]) FROM staging.ImportFiles g WHERE g.[CompanyGUID] = @c AND g.[TypeImport] = 'Produit')
         ORDER BY p.[Name];
        RETURN;
    END

    -- 4. Factures et autres pièces : créées ? comptabilisées ?
    IF @Carte = 'factures'
    BEGIN
        SELECT 'DOC' + CAST(d.[DocumentTypeId] AS VARCHAR(5)) AS GroupeCode, CAST(NULL AS NVARCHAR(200)) AS GroupeTexte,
               COALESCE(NULLIF(d.[Numero], ''), t.[DocumentNumber], '—') AS Element,
               d.[TiersNom] AS Detail, CAST(d.[DateDocument] AS DATE) AS DateEl, d.[Total] AS Montant,
               CASE WHEN t.[Id] IS NULL AND d.[Statut] IN ('EXISTE', 'DOUBLON_FICHIER') THEN 'EXISTE'
                    WHEN t.[Id] IS NULL AND d.[Statut] = 'OK' THEN 'A_CREER'
                    WHEN t.[Id] IS NULL THEN 'ERREUR'
                    WHEN t.[ComptabilisationStatus] = 'COMPTABILISE' THEN 'COMPTABILISE'
                    WHEN @Fin IS NOT NULL AND CAST(t.[DocumentDate] AS DATE) > @Fin THEN 'APRES_EXERCICE'
                    WHEN @Debut IS NOT NULL AND CAST(t.[DocumentDate] AS DATE) < @Debut THEN 'AVANT_EXERCICE'
                    ELSE 'NON_COMPTA' END AS Etat,
               NULLIF(d.[Anomalie], '') AS Note, t.[Id] AS RefId
          FROM staging.DocumentImport d
          LEFT JOIN dbo.T060Document t ON t.[Id] = d.[DocumentId] AND t.[CompanyGUID] = @c
         WHERE d.[CompanyGUID] = @c
         ORDER BY d.[DocumentTypeId], d.[DateDocument] DESC, d.[Numero];
        RETURN;
    END

    -- 5. Balance de vérification et soldes d'ouverture
    IF @Carte = 'balance'
    BEGIN
        SELECT x.GroupeCode, CAST(NULL AS NVARCHAR(200)) AS GroupeTexte, x.Element, CAST(NULL AS NVARCHAR(1000)) AS Detail,
               x.DateEl, x.Montant,
               CASE WHEN d.Compte IS NOT NULL THEN 'LIE' ELSE 'SANS_COMPTE' END AS Etat,
               d.Compte AS Note, CAST(NULL AS INT) AS RefId
          FROM (SELECT 'BALANCE' AS GroupeCode, 1 AS Tri,
                       CASE WHEN b.[Description] LIKE b.[Compte] + N' %' THEN b.[Description] ELSE LTRIM(CONCAT(b.[Compte], ' ', b.[Description])) END AS Element,
                       CAST(NULL AS DATE) AS DateEl,
                       ISNULL(b.[Debit], 0) - ISNULL(b.[Credit], 0) AS Montant, b.[Compte], b.[Description]
                  FROM staging.BalanceVerification b WHERE b.[CompanyGUID] = @c
                UNION ALL
                SELECT 'OUVERTURE', 2,
                       CASE WHEN o.[Description] LIKE o.[Compte] + N' %' THEN o.[Description] ELSE LTRIM(CONCAT(o.[Compte], ' ', o.[Description])) END,
                       CAST(o.[DateArret] AS DATE),
                       ISNULL(o.[Debit], 0) - ISNULL(o.[Credit], 0), o.[Compte], o.[Description]
                  FROM staging.BalanceOuverture o WHERE o.[CompanyGUID] = @c) x
         OUTER APPLY (SELECT TOP 1 k.Compte FROM @decide k
                       WHERE k.Cle IN (UPPER(LTRIM(RTRIM(x.[Compte]))), UPPER(LTRIM(RTRIM(x.[Description]))))) d
         ORDER BY x.Tri, x.[Compte];
        RETURN;
    END

    -- 6. Comptes bancaires et cartes de crédit
    IF @Carte = 'comptesbanque'
    BEGIN
        DECLARE @runCb INT = (SELECT MAX(RunId) FROM staging.CompteBancaireImport WHERE CompanyGUID = @c);
        SELECT CAST(NULL AS VARCHAR(30)) AS GroupeCode, b.[TypeCompte] AS GroupeTexte,
               LTRIM(CONCAT(b.[Numero], ' ', COALESCE(NULLIF(b.[NomComplet], ''), b.[Nom]))) AS Element,
               NULLIF(CONCAT_WS(' · ', NULLIF(b.[SousType], ''), NULLIF(b.[Devise], ''), NULLIF(b.[MasqueCompte], '')), '') AS Detail,
               CAST(b.[ArreteLe] AS DATE) AS DateEl, b.[SoldeCourant] AS Montant,
               CASE WHEN d.Compte IS NOT NULL THEN 'LIE' ELSE 'SANS_COMPTE' END AS Etat,
               d.Compte AS Note, CAST(NULL AS INT) AS RefId
          FROM staging.CompteBancaireImport b
         OUTER APPLY (SELECT TOP 1 k.Compte FROM @decide k
                       WHERE k.Cle IN (UPPER(LTRIM(RTRIM(b.[Numero]))), UPPER(LTRIM(RTRIM(b.[Nom]))), UPPER(LTRIM(RTRIM(b.[NomComplet]))))) d
         WHERE b.[CompanyGUID] = @c AND b.[RunId] = @runCb
         ORDER BY b.[TypeCompte], b.[Numero], b.[Nom];
        RETURN;
    END

    -- 7. Encaissements, décaissements et autres opérations du grand livre
    IF @Carte = 'reglements'
    BEGIN
        SELECT CASE p.[Sens] WHEN 'Encaissement' THEN 'ENCAISSEMENT' ELSE 'DECAISSEMENT' END AS GroupeCode,
               CAST(NULL AS NVARCHAR(200)) AS GroupeTexte,
               COALESCE(NULLIF(p.[TiersNom], ''), '—') AS Element,
               NULLIF(CONCAT_WS(' · ', NULLIF(p.[Reference], ''), NULLIF(p.[ModePaiementNom], ''), NULLIF(p.[CompteNom], '')), '') AS Detail,
               CAST(p.[DatePaiement] AS DATE) AS DateEl, p.[Montant] AS Montant,
               CASE WHEN r.[Id] IS NOT NULL THEN 'INSCRIT'
                    WHEN p.[Statut] <> 'OK' THEN 'ERREUR'
                    WHEN ISNULL(p.[Montant], 0) <= 0 THEN 'ZERO'
                    WHEN @Debut IS NOT NULL AND p.[DatePaiement] < @Debut THEN 'AVANT_EXERCICE'
                    ELSE 'A_INSCRIRE' END AS Etat,
               NULLIF(p.[Anomalie], '') AS Note, CAST(NULL AS INT) AS RefId,
               CASE p.[Sens] WHEN 'Encaissement' THEN 1 ELSE 2 END AS Tri
          FROM staging.PaiementImport p
         OUTER APPLY (SELECT TOP 1 x.[Id] FROM dbo.T140Reglement x
                       WHERE x.[CompanyGUID] = @c AND x.[SourceSysteme] = 'QBO' AND x.[SourceExterneId] = p.[ExterneId]
                         AND x.[Sens] = CASE p.[Sens] WHEN 'Encaissement' THEN 'ENCAISSEMENT' ELSE 'DECAISSEMENT' END
                         AND x.[Statut] <> 'ANNULE') r
         WHERE p.[CompanyGUID] = @c AND p.[Sens] IN ('Encaissement', 'Decaissement')
        UNION ALL
        SELECT 'OPERATION', NULL,
               COALESCE(NULLIF(e.[Libelle], ''), e.[NumeroPiece], '—'),
               NULLIF(e.[NumeroPiece], ''), CAST(e.[DateEcriture] AS DATE),
               (SELECT SUM(ISNULL(l.[MontantDebit], 0)) FROM dbo.T136LignesEcriture l WHERE l.[EcrituresId] = e.[Id]),
               'INSCRIT', NULL, NULL, 3
          FROM dbo.T135Ecritures e
         WHERE e.[CompanyGUID] = @c AND e.[SourceSysteme] = 'QBO-GL' AND ISNULL(e.[Statut], '') <> 'EXTOURNEE'
        ORDER BY Tri, DateEl DESC;
        RETURN;
    END

    -- 8. Rapprochement bancaire : chaque opération et son pointage dans la source
    IF @Carte = 'rapprochement'
    BEGIN
        DECLARE @runRa INT = (SELECT MAX(RunId) FROM staging.RapprochementImport WHERE CompanyGUID = @c);
        SELECT CASE WHEN NULLIF(r.[CompteNom], N'') IS NULL THEN 'SANS_COMPTE_RAP' END AS GroupeCode, NULLIF(r.[CompteNom], N'') AS GroupeTexte,
               LTRIM(CONCAT(r.[TypeOperation], ' ', r.[Numero])) AS Element,
               NULLIF(CONCAT_WS(' · ', NULLIF(r.[TiersNom], ''), NULLIF(r.[Memo], '')), '') AS Detail,
               CAST(r.[DateOperation] AS DATE) AS DateEl, r.[Montant],
               CASE WHEN NULLIF(r.[CompteNom], N'') IS NULL THEN 'DETAIL' WHEN r.[EtatPointage] LIKE N'Rapproch%' OR r.[EtatPointage] LIKE N'Reconcil%' THEN 'RAPPROCHE'
                    WHEN r.[EtatPointage] LIKE N'Compens%' OR r.[EtatPointage] LIKE N'Cleared%' THEN 'COMPENSE'
                    ELSE 'NON_POINTE' END AS Etat,
               CAST(NULL AS NVARCHAR(1000)) AS Note, CAST(NULL AS INT) AS RefId
          FROM staging.RapprochementImport r
         WHERE r.[CompanyGUID] = @c AND r.[RunId] = @runRa
         ORDER BY CASE WHEN NULLIF(r.[CompteNom], N'') IS NULL THEN 1 ELSE 0 END, r.[CompteNom], CASE WHEN r.[EtatPointage] LIKE N'Rapproch%' OR r.[EtatPointage] LIKE N'Reconcil%' THEN 2 WHEN r.[EtatPointage] LIKE N'Compens%' OR r.[EtatPointage] LIKE N'Cleared%' THEN 1 ELSE 0 END, r.[DateOperation] DESC, r.[Rang];
        RETURN;
    END

    -- 9. Codes et taux de taxe
    IF @Carte = 'taxes'
    BEGIN
        -- (T553) L'état se lit dans les codes de taxe de 60secondes (T553), pas dans la préparation.
        DECLARE @runTx INT = (SELECT MAX([RunId]) FROM staging.TaxeImport WHERE [CompanyGUID] = @c);
        DECLARE @jTx DATE = CAST(GETDATE() AS DATE);
        SELECT CAST(NULL AS VARCHAR(30)) AS GroupeCode, CAST(NULL AS NVARCHAR(200)) AS GroupeTexte,
               CASE WHEN ISNULL(t.[Code], '') IN ('', t.[Nom]) THEN t.[Nom] ELSE CONCAT(t.[Code], ' · ', t.[Nom]) END AS Element,
               CASE WHEN k.[Id] IS NOT NULL
                    THEN NULLIF((SELECT STRING_AGG(CONCAT(f.[Nom], ' ', FORMAT(ISNULL(f.[Taux], 0), '0.####', 'fr-CA'), ' %'), ' + ')
                                         WITHIN GROUP (ORDER BY f.[Ordre])
                                   FROM dbo.f1176TauxTaxeCode(@c, k.[Id], @jTx) f), '')
                    ELSE CONCAT('TPS/TVH ', FORMAT(ISNULL(t.[TauxTPS], 0), '0.###'), ' % · TVQ ', FORMAT(ISNULL(t.[TauxTVQ], 0), '0.###'), ' %') END AS Detail,
               CAST(NULL AS DATE) AS DateEl, CAST(NULL AS DECIMAL(18,2)) AS Montant,
               CASE WHEN k.[Id] IS NULL THEN 'A_VERSER'
                    WHEN k.[Actif] = 1 AND k.[Genre] = 'TAXABLE'
                         AND NOT EXISTS (SELECT 1 FROM dbo.f1176TauxTaxeCode(@c, k.[Id], @jTx) f WHERE f.[Taux] > 0) THEN 'TAXE_A_COMPLETER'
                    WHEN k.[Actif] = 0 THEN 'TAXE_INACTIVE'
                    ELSE 'TAXE_VERSEE' END AS Etat,
               CASE WHEN k.[Id] IS NOT NULL AND k.[Actif] = 1 AND k.[Genre] = 'TAXABLE'
                         AND NOT EXISTS (SELECT 1 FROM dbo.f1176TauxTaxeCode(@c, k.[Id], @jTx) f WHERE f.[Taux] > 0)
                    THEN NULLIF(t.[Anomalie], '') END AS Note,
               k.[Id] AS RefId
          FROM staging.TaxeImport t
          OUTER APPLY (SELECT TOP 1 x.[Id], x.[Actif], x.[Genre] FROM dbo.T553TaxeCode x
                        WHERE x.[CompanyGUID] = @c
                          AND ((x.[Origine] = 'QBO' AND x.[SourceId] = t.[ExterneId])
                               OR x.[Nom] = LTRIM(RTRIM(COALESCE(NULLIF(t.[Nom], N''), t.[Code])))) 
                        ORDER BY CASE WHEN x.[SourceId] = t.[ExterneId] THEN 0 ELSE 1 END) k
         WHERE t.[CompanyGUID] = @c AND t.[RunId] = @runTx
         ORDER BY t.[Nom];
        RETURN;
    END

    -- 10. Rapports de taxes : chaque ligne de chaque déclaration lue
    IF @Carte = 'rapportstaxes'
    BEGIN
        DECLARE @runTr INT = (SELECT MAX(RunId) FROM staging.TaxeRapportImport WHERE CompanyGUID = @c);
        SELECT CAST(NULL AS VARCHAR(30)) AS GroupeCode,
               CONCAT(t.[AgenceNom], ' · ', FORMAT(t.[PeriodeDebut], 'yyyy-MM-dd'), ' → ', FORMAT(t.[PeriodeFin], 'yyyy-MM-dd')) AS GroupeTexte,
               t.[Libelle] AS Element, NULLIF(t.[Groupe], '') AS Detail, CAST(NULL AS DATE) AS DateEl, t.[Montant],
               'LU' AS Etat, CAST(NULL AS NVARCHAR(1000)) AS Note, CAST(NULL AS INT) AS RefId
          FROM staging.TaxeRapportImport t
         WHERE t.[CompanyGUID] = @c AND t.[RunId] = @runTr
         ORDER BY t.[PeriodeOrdre], t.[AgenceNom], t.[LigneOrdre], t.[ColonneOrdre];
        RETURN;
    END

    -- 11. Paie : employés et paies
    IF @Carte = 'paie'
    BEGIN
        SELECT 'EMPLOYE' AS GroupeCode, CAST(NULL AS NVARCHAR(200)) AS GroupeTexte,
               LTRIM(CONCAT(e.[Prenom], ' ', e.[Nom])) AS Element,
               NULLIF(CONCAT_WS(' · ', NULLIF(e.[Poste], ''), NULLIF(e.[Courriel], '')), '') AS Detail,
               CAST(e.[DateEmbauche] AS DATE) AS DateEl, ISNULL(e.[SalaireAnnuel], e.[TauxHoraire]) AS Montant,
               CASE WHEN e.[Statut] = 'OK' THEN 'LU' ELSE ISNULL(e.[Statut], 'LU') END AS Etat,
               NULLIF(e.[Anomalie], '') AS Note, CAST(NULL AS INT) AS RefId, 1 AS Tri
          FROM staging.PaieEmployeImport e
         WHERE e.[CompanyGUID] = @c
        UNION ALL
        SELECT 'PAIE', NULL,
               COALESCE(LTRIM(CONCAT(e.[Prenom], ' ', e.[Nom])), p.[EmployeExterneId]),
               NULLIF(CONCAT_WS(' · ', NULLIF(p.[NumeroCheque], ''), CONCAT('brut ', FORMAT(ISNULL(p.[BrutVerse], 0), 'N2'))), ''),
               CAST(l.[DatePaie] AS DATE), p.[Net],
               CASE WHEN p.[Statut] = 'OK' THEN 'LU' ELSE ISNULL(p.[Statut], 'LU') END,
               NULLIF(p.[Anomalie], ''), NULL, 2
          FROM staging.PaieImport p
          LEFT JOIN staging.PaieEmployeImport e ON e.[CompanyGUID] = p.[CompanyGUID] AND e.[ExterneId] = p.[EmployeExterneId] AND e.[RunId] = p.[RunId]
          LEFT JOIN staging.PaieLotImport l ON l.[CompanyGUID] = p.[CompanyGUID] AND l.[ExterneId] = p.[LotExterneId] AND l.[RunId] = p.[RunId]
         WHERE p.[CompanyGUID] = @c
        ORDER BY Tri, DateEl DESC, Element;
        RETURN;
    END

    -- Carte inconnue : un jeu vide aux mêmes colonnes.
    SELECT CAST(NULL AS VARCHAR(30)) AS GroupeCode, CAST(NULL AS NVARCHAR(200)) AS GroupeTexte,
           CAST(NULL AS NVARCHAR(400)) AS Element, CAST(NULL AS NVARCHAR(1000)) AS Detail, CAST(NULL AS DATE) AS DateEl,
           CAST(NULL AS DECIMAL(18,2)) AS Montant, CAST(NULL AS VARCHAR(30)) AS Etat, CAST(NULL AS NVARCHAR(1000)) AS Note,
           CAST(NULL AS INT) AS RefId
     WHERE 1 = 0;
END
GO
