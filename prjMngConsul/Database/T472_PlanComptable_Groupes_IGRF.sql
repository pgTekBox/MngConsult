-- T472 — Plan comptable : la liste regroupée par classe et sous-classe, avec le code IGRF
--   s0048GetPlanComptable rend en plus : le code et la plage de la classe et de la sous-classe,
--   le code IGRF (choisi, sinon proposé par f1089) et IGRFPropose ; tri classe › sous-classe › compte.
--   (L'ancien rapport wbfRapportPlanComptable est retiré du menu Rapports.)
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [dbo].[s0048GetPlanComptable]
    @CompanyGUID UNIQUEIDENTIFIER,
    @Search      VARCHAR(100) = '',
    @Filtre      VARCHAR(20)  = 'ALL',
    @Lang        VARCHAR(2)   = 'fr'
AS
BEGIN
    SET NOCOUNT ON;
    SELECT
        c.[Id],
        c.Compte [Numero],
        CASE LOWER(@Lang)
            WHEN 'en' THEN COALESCE(c.NomEn, c.NomFr, c.[Nom])
            WHEN 'es' THEN COALESCE(c.NomEs, c.NomEn, c.[Nom])
            ELSE            COALESCE(c.NomFr, c.[Nom])
        END AS [Nom],
        c.[TypeBilan],
        c.[Sens],
        c.[Actif],
        c.[Systeme],
        c.[Description],
        c.[ClasseId],
        c.[ClasseParentId],
        sc.[Code]                AS ClasseCode,
        CASE LOWER(@Lang)
            WHEN 'en' THEN COALESCE(sc.DescriptionEn, sc.DescriptionFr, sc.[Description])
            WHEN 'es' THEN COALESCE(sc.DescriptionEs, sc.DescriptionEn, sc.[Description])
            ELSE            COALESCE(sc.DescriptionFr, sc.[Description])
        END AS SousClasseDescription,
        CASE LOWER(@Lang)
            WHEN 'en' THEN COALESCE(p.DescriptionEn, p.DescriptionFr, p.[Description])
            WHEN 'es' THEN COALESCE(p.DescriptionEs, p.DescriptionEn, p.[Description])
            ELSE            COALESCE(p.DescriptionFr, p.[Description])
        END AS ClasseDescription,
        p.[GroupeEtatFinancier]  AS GroupeEtatFinancier,
        (SELECT STRING_AGG(a.[NomSource] + CASE WHEN a.[Langue] IS NULL THEN '' ELSE ' (' + a.[Langue] + ')' END
                           + CASE WHEN a.[SousType] IS NULL THEN '' ELSE ' [' + a.[SousType] + ']' END, N' · ')
                    WITHIN GROUP (ORDER BY a.[Langue], a.[NomSource])
           FROM dbo.T122PlanComptableAlias a
          WHERE a.[CompanyGUID] = c.[CompanyGUID] AND a.[Compte] = c.[Compte]) AS QBOAlias,
        -- T472 : de quoi faire les en-têtes de groupe, et le code IGRF
        p.[Code]                 AS ParentCode,
        p.[NumeroDebut]          AS ParentDebut,
        p.[NumeroFin]            AS ParentFin,
        sc.[NumeroDebut]         AS SousClasseDebut,
        sc.[NumeroFin]           AS SousClasseFin,
        COALESCE(c.[CodeIGRF], dbo.f1089ProposerCodeIGRF(c.[Compte], c.[ClasseId], c.[ClasseParentId])) AS CodeIGRF,
        CAST(CASE WHEN c.[CodeIGRF] IS NULL THEN 1 ELSE 0 END AS BIT) AS IGRFPropose
    FROM [dbo].[T121PlanComptable] c
    INNER JOIN [dbo].[T120PlanComptable_Classe] sc ON c.[ClasseId] = sc.[Id]
    INNER JOIN [dbo].[T120PlanComptable_Classe] p  ON c.[ClasseParentId] = p.[Id]
    WHERE
        c.[CompanyGUID] = @CompanyGUID
        AND (@Filtre = 'ALL' OR p.[GroupeEtatFinancier] = @Filtre)
        AND (
            @Search = ''
            OR c.Compte LIKE '%' + @Search + '%'
            OR c.[Nom]  LIKE '%' + @Search + '%'
            OR c.NomEn  LIKE '%' + @Search + '%'
            OR c.NomEs  LIKE '%' + @Search + '%'
            OR sc.[Code] LIKE '%' + @Search + '%'
            OR sc.[Description] LIKE '%' + @Search + '%'
            OR sc.DescriptionEn LIKE '%' + @Search + '%'
            OR sc.DescriptionEs LIKE '%' + @Search + '%'
            OR c.[CodeIGRF] LIKE '%' + @Search + '%'
            OR EXISTS (SELECT 1 FROM dbo.T122PlanComptableAlias a
                        WHERE a.[CompanyGUID] = c.[CompanyGUID] AND a.[Compte] = c.[Compte]
                          AND (a.[NomSource] LIKE '%' + @Search + '%' OR a.[SousType] LIKE '%' + @Search + '%'))
        )
    ORDER BY p.[Ordre], sc.[Ordre], c.[Ordre];
END
GO
