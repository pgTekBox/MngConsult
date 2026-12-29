-- =============================================================================
-- Seed (T568) — Activités de 60 de démonstration (cabinet démo, CabinetId 1) :
-- entrées du journal des dossiers sans auteur (UserGUID NULL = faites par 60),
-- datées relativement à aujourd'hui. Type = famille (depenses, relances,
-- paiements, banque, paie, taxes).
-- N'insère rien si ces entrées existent déjà (repère : première entrée).
-- =============================================================================
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

DECLARE @cab int = 1;
IF NOT EXISTS (SELECT 1 FROM dbo.T340DossierJournal WHERE CabinetId = @cab AND UserGUID IS NULL AND Texte = N'9 reçus classés, taxes extraites')
BEGIN
    DECLARE @ZEN uniqueidentifier = 'D4D4D4D4-0000-4000-8000-000000000004',
            @GAZ uniqueidentifier = 'D2D2D2D2-0000-4000-8000-000000000002',
            @K9  uniqueidentifier = 'D89EB638-6B05-443D-B1C9-01A6316443BF',
            @PLO uniqueidentifier = 'D5D5D5D5-0000-4000-8000-000000000005',
            @NOR uniqueidentifier = 'D3D3D3D3-0000-4000-8000-000000000003';
    DECLARE @dec int = DATEDIFF(minute, SYSDATETIME(), SYSUTCDATETIME());
    DECLARE @minuit datetime2(0) = CAST(CAST(SYSDATETIME() AS date) AS datetime2(0));

    -- Jour = décalage en jours (0 = aujourd'hui), Mn = minutes depuis minuit (heure locale)
    INSERT dbo.T340DossierJournal (CabinetId, CompanyGUID, Utc, UserGUID, [Type], Texte)
    SELECT @cab, v.Cg, DATEADD(minute, -v.Jour*24*60 + v.Mn + @dec, @minuit), NULL, v.Ty, v.Tx
    FROM (VALUES
        (@PLO, 0,  7*60+12, 'depenses',  N'9 reçus classés, taxes extraites'),
        (@K9,  0,  6*60+30, 'relances',  N'Relance envoyée au client : document manquant'),
        (@K9,  1,  8*60+2,  'relances',  N'Relance d''une facture impayée (F-0077)'),
        (@ZEN, 1,  7*60+45, 'banque',    N'12 transactions bancaires importées et appariées'),
        (@PLO, 2, 14*60+10, 'paiements', N'Lot de paiements fournisseurs préparé (3 paiements)'),
        (@GAZ, 4, 10*60+20, 'paie',      N'Paie de la semaine calculée (6 employés), à valider'),
        (@NOR, 5,  9*60+0,  'depenses',  N'4 factures fournisseurs saisies et classées'),
        (@PLO, 8,  9*60+5,  'banque',    N'18 transactions bancaires importées et appariées'),
        (@K9,  9, 11*60+40, 'depenses',  N'5 reçus classés, taxes extraites'),
        (@ZEN, 14, 8*60+15, 'taxes',     N'Déclaration TPS/TVQ préparée, à réviser'),
        (@GAZ, 21, 13*60+30,'relances',  N'Rappel envoyé : relevé Visa de novembre à fournir')
    ) v(Cg, Jour, Mn, Ty, Tx);
END
GO
