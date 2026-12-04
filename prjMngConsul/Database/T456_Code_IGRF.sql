-- =============================================================================
-- T456 — Code IGRF (index général des renseignements financiers de l'ARC) par compte
--
--   * T121PlanComptable.CodeIGRF : le code choisi pour le compte (NULL = pas encore
--     choisi : on affiche alors la proposition).
--   * T456IGRFProposition : la table des propositions, par sous-classe (Code de
--     T120, le même dans toutes les compagnies), affinée par numéro de compte du
--     plan modèle, puis par section en dernier recours.
--   * f1089ProposerCodeIGRF(@Compte, @ClasseId) : la proposition pour un compte.
--   * s0049 / s0084 rendent CodeIGRF (choisi ou proposé) et IGRFPropose ;
--     s0054 / s0055 acceptent @CodeIGRF (vide = revenir à la proposition ;
--     '#' = ne pas toucher, valeur par défaut de s0055).
-- =============================================================================
SET QUOTED_IDENTIFIER ON;
GO

IF COL_LENGTH('dbo.T121PlanComptable', 'CodeIGRF') IS NULL
    ALTER TABLE dbo.T121PlanComptable ADD CodeIGRF VARCHAR(4) NULL;
GO

IF OBJECT_ID('dbo.T456IGRFProposition', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.T456IGRFProposition (
        Id        INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_T456IGRFProposition PRIMARY KEY,
        Niveau    TINYINT     NOT NULL,   -- 1 = compte précis, 2 = sous-classe, 3 = section
        ClasseCode VARCHAR(20) NOT NULL,  -- code de sous-classe (niveaux 1-2) ou de section (niveau 3)
        Compte    VARCHAR(10) NULL,       -- niveau 1 seulement
        CodeIGRF  VARCHAR(4)  NOT NULL
    );
END
GO

DELETE FROM dbo.T456IGRFProposition;
GO

-- ── Niveau 3 : par section (dernier recours) ──
INSERT INTO dbo.T456IGRFProposition (Niveau, ClasseCode, Compte, CodeIGRF) VALUES
 (3,'ACT-CT',NULL,'1480'),(3,'ACT-LT',NULL,'2420'),(3,'PAS-CT',NULL,'2960'),(3,'PAS-LT',NULL,'3320'),
 (3,'CP',NULL,'3540'),(3,'REV',NULL,'8230'),(3,'CDV',NULL,'8518'),(3,'CHG-EXP',NULL,'9270'),(3,'IMP-EXT',NULL,'9990');

-- ── Niveau 2 : par sous-classe ──
INSERT INTO dbo.T456IGRFProposition (Niveau, ClasseCode, Compte, CodeIGRF) VALUES
 (2,'ACT-BNQ',NULL,'1001'),(2,'ACT-CLI',NULL,'1060'),(2,'ACT-ERC',NULL,'1240'),(2,'ACT-STK',NULL,'1120'),
 (2,'ACT-FPA',NULL,'1484'),(2,'ACT-PLC',NULL,'1180'),(2,'ACT-TAX',NULL,'1066'),
 (2,'ACT-IMC',NULL,'1740'),(2,'ACT-AMC',NULL,'1741'),(2,'ACT-IMI',NULL,'2010'),(2,'ACT-PLT',NULL,'2300'),(2,'ACT-ERL',NULL,'2360'),
 (2,'PAS-FRN',NULL,'2620'),(2,'PAS-CC',NULL,'2707'),(2,'PAS-CAP',NULL,'2620'),(2,'PAS-TAX',NULL,'2680'),(2,'PAS-RET',NULL,'2627'),
 (2,'PAS-RVR',NULL,'2770'),(2,'PAS-PCL',NULL,'2920'),
 (2,'PAS-HYP',NULL,'3141'),(2,'PAS-EBL',NULL,'3140'),(2,'PAS-OBL',NULL,'3148'),(2,'PAS-IDF',NULL,'3240'),(2,'PAS-ADL',NULL,'3320'),
 (2,'CP-ACT',NULL,'3500'),(2,'CP-APP',NULL,'3541'),(2,'CP-RET',NULL,'3740'),(2,'CP-BNR',NULL,'3600'),(2,'CP-BNE',NULL,'3680'),(2,'CP-SUR',NULL,'3541'),
 (2,'REV-VTE',NULL,'8000'),(2,'REV-SVC',NULL,'8000'),(2,'REV-INT',NULL,'8090'),(2,'REV-LOC',NULL,'8140'),(2,'REV-AUT',NULL,'8230'),
 (2,'CDV-ACH',NULL,'8320'),(2,'CDV-MOD',NULL,'8340'),(2,'CDV-STR',NULL,'8450'),(2,'CDV-TRN',NULL,'8460'),(2,'CDV-VAR',NULL,'8450'),
 (2,'CHG-SAL',NULL,'9060'),(2,'CHG-LOY',NULL,'8910'),(2,'CHG-FRB',NULL,'8810'),(2,'CHG-TEL',NULL,'9225'),(2,'CHG-PUB',NULL,'8520'),
 (2,'CHG-DEP',NULL,'9200'),(2,'CHG-HON',NULL,'8860'),(2,'CHG-ASS',NULL,'8690'),(2,'CHG-AMO',NULL,'8670'),(2,'CHG-IFB',NULL,'8710'),
 (2,'CHG-CRD',NULL,'8590'),
 (2,'IMP-REV',NULL,'9990'),(2,'IMP-DIF',NULL,'9995'),(2,'EXT-GAN',NULL,'9975'),(2,'EXT-PER',NULL,'9975'),(2,'EXT-INH',NULL,'9975');

-- ── Niveau 1 : comptes précis du plan modèle (numéro + sous-classe) ──
INSERT INTO dbo.T456IGRFProposition (Niveau, ClasseCode, Compte, CodeIGRF) VALUES
 (1,'ACT-CLI','1110','1061'),
 (1,'ACT-ERC','1150','1243'),(1,'ACT-ERC','1180','1300'),(1,'ACT-ERC','1190','1060'),
 (1,'ACT-STK','1200','1121'),(1,'ACT-STK','1210','1124'),(1,'ACT-STK','1220','1125'),(1,'ACT-STK','1230','1126'),(1,'ACT-STK','1240','1122'),
 (1,'ACT-IMC','1500','1600'),(1,'ACT-IMC','1510','1680'),(1,'ACT-IMC','1520','1900'),(1,'ACT-IMC','1530','1787'),
 (1,'ACT-IMC','1550','1774'),(1,'ACT-IMC','1570','1742'),(1,'ACT-IMC','1580','1744'),
 (1,'ACT-AMC','1600','1681'),(1,'ACT-AMC','1610','1901'),(1,'ACT-AMC','1620','1788'),(1,'ACT-AMC','1640','1775'),
 (1,'ACT-AMC','1660','1743'),(1,'ACT-AMC','1670','1745'),
 (1,'ACT-IMI','1700','2012'),(1,'ACT-IMI','1760','2011'),
 (1,'ACT-PLT','1820','2420'),(1,'ACT-ERL','1920','2220'),
 (1,'PAS-FRN','2000','2621'),(1,'PAS-CAP','2100','2624'),(1,'PAS-CAP','2120','2629'),
 (1,'PAS-PCL','2420','2701'),
 (1,'PAS-ADL','2900','3260'),(1,'PAS-ADL','2910','3300'),(1,'PAS-ADL','2920','3260'),
 (1,'CP-ACT','3010','3520'),(1,'CP-RET','3210','3700'),
 (1,'REV-INT','4210','8095'),(1,'REV-AUT','4400','8210'),(1,'REV-AUT','4410','8231'),
 (1,'CDV-ACH','5040','8460'),(1,'CDV-ACH','5070','8460'),(1,'CDV-MOD','5110','8360'),
 (1,'CHG-SAL','6010','9061'),(1,'CHG-SAL','6030','8620'),(1,'CHG-SAL','6040','8622'),(1,'CHG-SAL','6045','8622'),
 (1,'CHG-SAL','6050','8622'),(1,'CHG-SAL','6055','8622'),(1,'CHG-SAL','6060','8622'),
 (1,'CHG-LOY','6110','9180'),(1,'CHG-LOY','6120','8960'),(1,'CHG-LOY','6130','9220'),
 (1,'CHG-FRB','6240','8760'),
 (1,'CHG-TEL','6320','9150'),(1,'CHG-TEL','6330','9150'),(1,'CHG-TEL','6340','9150'),(1,'CHG-TEL','6350','9270'),
 (1,'CHG-DEP','6500','9281'),(1,'CHG-DEP','6510','9281'),(1,'CHG-DEP','6520','9281'),(1,'CHG-DEP','6530','9281'),
 (1,'CHG-DEP','6540','9281'),(1,'CHG-DEP','6502','8523'),(1,'CHG-DEP','6590','8523'),
 (1,'CHG-HON','6600','8862'),(1,'CHG-HON','6610','8862'),(1,'CHG-HON','6620','8861'),(1,'CHG-HON','6630','8863'),
 (1,'CHG-AMO','6860','8570'),
 (1,'CHG-IFB','6900','8714'),(1,'CHG-IFB','6910','8713'),(1,'CHG-IFB','6920','8711'),(1,'CHG-IFB','6930','8715'),(1,'CHG-IFB','6935','8716');
GO

-- ── La proposition pour un compte : compte précis, puis sous-classe, puis section ──
CREATE OR ALTER FUNCTION dbo.f1089ProposerCodeIGRF (@Compte VARCHAR(10), @ClasseId INT, @ClasseParentId INT)
RETURNS VARCHAR(4)
AS
BEGIN
    DECLARE @sc VARCHAR(20) = (SELECT [Code] FROM dbo.T120PlanComptable_Classe WHERE [Id] = @ClasseId);
    DECLARE @pc VARCHAR(20) = (SELECT [Code] FROM dbo.T120PlanComptable_Classe WHERE [Id] = @ClasseParentId);
    RETURN COALESCE(
        (SELECT TOP 1 CodeIGRF FROM dbo.T456IGRFProposition WHERE Niveau = 1 AND ClasseCode = @sc AND Compte = @Compte),
        (SELECT TOP 1 CodeIGRF FROM dbo.T456IGRFProposition WHERE Niveau = 2 AND ClasseCode = @sc),
        (SELECT TOP 1 CodeIGRF FROM dbo.T456IGRFProposition WHERE Niveau = 3 AND ClasseCode = @pc));
END
GO

CREATE OR ALTER PROCEDURE [dbo].[s0049GetOneCompte]
    @CompanyGUID UNIQUEIDENTIFIER,
    @Id          INT
AS
BEGIN
    SET NOCOUNT ON;
    SELECT c.[Id],
           c.[Compte]               AS [Numero],
           c.[Nom], c.[TypeBilan], c.[Sens], c.[Actif], c.[Systeme], c.[Description],
           c.[ClasseId], c.[ClasseParentId], c.[Ordre],
           sc.[Code]                AS [ClasseCode],
           sc.[Description]         AS [SousClasseDescription],
           p.[Description]          AS [ClasseDescription],
           p.[GroupeEtatFinancier],
           CAST(NULL AS DATETIME)   AS [Created],
           (SELECT STRING_AGG(a.[NomSource] + CASE WHEN a.[Langue] IS NULL THEN '' ELSE ' (' + a.[Langue] + ')' END
                              + CASE WHEN a.[SousType] IS NULL THEN '' ELSE ' [' + a.[SousType] + ']' END, ' · ')
                       WITHIN GROUP (ORDER BY a.[Langue], a.[NomSource])
              FROM dbo.T122PlanComptableAlias a
             WHERE a.[CompanyGUID] = c.[CompanyGUID] AND a.[Compte] = c.[Compte]) AS QBOAlias,
           -- T456 : le code IGRF choisi, sinon la proposition
           COALESCE(c.[CodeIGRF], dbo.f1089ProposerCodeIGRF(c.[Compte], c.[ClasseId], c.[ClasseParentId])) AS [CodeIGRF],
           CAST(CASE WHEN c.[CodeIGRF] IS NULL THEN 1 ELSE 0 END AS BIT) AS [IGRFPropose]
      FROM [dbo].[T121PlanComptable] c
      LEFT JOIN [dbo].[T120PlanComptable_Classe] sc ON sc.[Id] = c.[ClasseId]
      LEFT JOIN [dbo].[T120PlanComptable_Classe] p  ON p.[Id]  = c.[ClasseParentId]
     WHERE c.[Id] = @Id
       AND c.[CompanyGUID] = @CompanyGUID;
END
GO

CREATE OR ALTER PROCEDURE [dbo].[s0054InsertPlanComptableCompte]
    @CompanyGUID    UNIQUEIDENTIFIER,
    @Numero         VARCHAR(10),
    @Nom            VARCHAR(150),
    @ClasseId       INT,
    @ClasseParentId INT,
    @TypeBilan      VARCHAR(10),
    @Sens           VARCHAR(10),
    @Actif          BIT = 1,
    @Description    VARCHAR(250) = NULL,
    @CodeIGRF       VARCHAR(4) = NULL      -- T456 : vide = la proposition
AS
BEGIN
    SET NOCOUNT ON;
    IF EXISTS (SELECT 1 FROM [dbo].[T121PlanComptable]
                WHERE [CompanyGUID] = @CompanyGUID AND [Compte] = @Numero)
    BEGIN
        RAISERROR('Le numéro de compte "%s" existe déjà.', 16, 1, @Numero);
        RETURN;
    END
    IF NOT EXISTS (SELECT 1 FROM [dbo].[T120PlanComptable_Classe]
                    WHERE [Id] = @ClasseId AND [CompanyGUID] = @CompanyGUID)
    BEGIN
        RAISERROR('La classe choisie n''appartient pas à cette compagnie.', 16, 1);
        RETURN;
    END
    DECLARE @NewId INT;
    SELECT @NewId = ISNULL(MAX([Id]), 0) + 1 FROM [dbo].[T121PlanComptable];
    INSERT INTO [dbo].[T121PlanComptable]
        ([Id], [CompanyGUID], [Compte], [Nom], [NomFr], [ClasseId], [ClasseParentId], [TypeBilan], [Sens],
         [Ordre], [Actif], [Systeme], [Description], [CodeIGRF])
    VALUES
        (@NewId, @CompanyGUID, @Numero, @Nom, @Nom, @ClasseId, @ClasseParentId, @TypeBilan, @Sens,
         TRY_CONVERT(INT, @Numero), @Actif, 0, @Description, NULLIF(LTRIM(RTRIM(@CodeIGRF)), ''));
    SELECT @NewId AS [Id];
END
GO

CREATE OR ALTER PROCEDURE [dbo].[s0055UpdatePlanComptableCompte]
    @CompanyGUID    UNIQUEIDENTIFIER,
    @Id             INT,
    @Numero         VARCHAR(10),
    @Nom            VARCHAR(150),
    @ClasseId       INT,
    @ClasseParentId INT,
    @TypeBilan      VARCHAR(10),
    @Sens           VARCHAR(10),
    @Actif          BIT = 1,
    @Description    VARCHAR(250) = NULL,
    @CodeIGRF       VARCHAR(4) = '#'       -- T456 : '#' = inchangé, vide = la proposition
AS
BEGIN
    SET NOCOUNT ON;
    IF NOT EXISTS (SELECT 1 FROM [dbo].[T121PlanComptable]
                    WHERE [Id] = @Id AND [CompanyGUID] = @CompanyGUID)
    BEGIN
        RAISERROR('Ce compte n''appartient pas à votre plan comptable.', 16, 1);
        RETURN;
    END
    IF EXISTS (SELECT 1 FROM [dbo].[T121PlanComptable]
                WHERE [CompanyGUID] = @CompanyGUID AND [Compte] = @Numero AND [Id] <> @Id)
    BEGIN
        RAISERROR('Le numéro de compte "%s" est déjà utilisé par un autre compte.', 16, 1, @Numero);
        RETURN;
    END
    -- Un changement de numéro emmène les alias avec lui.
    DECLARE @ancien VARCHAR(10) = (SELECT [Compte] FROM [dbo].[T121PlanComptable] WHERE [Id] = @Id);
    UPDATE [dbo].[T121PlanComptable]
       SET [Compte]         = @Numero,
           [Nom]            = @Nom,
           [NomFr]          = CASE WHEN [NomFr] IS NULL OR [NomFr] = [Nom] THEN @Nom ELSE [NomFr] END,
           [ClasseId]       = @ClasseId,
           [ClasseParentId] = @ClasseParentId,
           [TypeBilan]      = @TypeBilan,
           [Sens]           = @Sens,
           [Ordre]          = ISNULL(TRY_CONVERT(INT, @Numero), [Ordre]),
           [Actif]          = @Actif,
           [Description]    = @Description,
           [CodeIGRF]       = CASE WHEN @CodeIGRF = '#' THEN [CodeIGRF] ELSE NULLIF(LTRIM(RTRIM(@CodeIGRF)), '') END
     WHERE [Id] = @Id
       AND [CompanyGUID] = @CompanyGUID;
    IF @ancien IS NOT NULL AND @ancien <> @Numero
        UPDATE dbo.T122PlanComptableAlias SET [Compte] = @Numero
         WHERE [CompanyGUID] = @CompanyGUID AND [Compte] = @ancien;
END
GO

CREATE OR ALTER PROCEDURE [dbo].[s0084GetComptesForReport]
    @CompanyGUID UNIQUEIDENTIFIER,
    @Filtre      VARCHAR(20) = 'ALL'
AS
BEGIN
    SET NOCOUNT ON;
    SELECT c.[Id], c.[Compte] AS [Numero], c.[Nom], c.[Description], c.[TypeBilan], c.[Sens],
           c.[Actif], c.[Systeme], c.[ClasseId], c.[ClasseParentId], c.[Ordre],
           -- T456 : le code IGRF choisi, sinon la proposition
           COALESCE(c.[CodeIGRF], dbo.f1089ProposerCodeIGRF(c.[Compte], c.[ClasseId], c.[ClasseParentId])) AS [CodeIGRF],
           CAST(CASE WHEN c.[CodeIGRF] IS NULL THEN 1 ELSE 0 END AS BIT) AS [IGRFPropose]
      FROM [dbo].[T121PlanComptable] c
     INNER JOIN [dbo].[T120PlanComptable_Classe] p ON c.[ClasseParentId] = p.[Id]
     WHERE (@CompanyGUID IS NULL OR c.[CompanyGUID] = @CompanyGUID)
       AND (@Filtre = 'ALL' OR p.[GroupeEtatFinancier] = @Filtre)
     ORDER BY c.[Ordre];
END
GO
