-- =============================================================================
-- Seed (T567) — Activités de démonstration entre le comptable et son client
-- (cabinet démo, CabinetId 1) : activités à faire par le cabinet et par le client,
-- statuts d'attente (pièces, signature, procurations, à réviser), « Hors forfait »,
-- une activité terminée, et des échanges avec le client rattachés aux activités.
-- Échéances et heures relatives à aujourd'hui. Les échanges sont marqués lus des
-- deux côtés (aucune pastille « non lu » parasite).
-- N'insère rien si ces activités existent déjà (repère : première activité).
-- =============================================================================
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

DECLARE @cab int = 1;
IF NOT EXISTS (SELECT 1 FROM dbo.T339DossierTache WHERE CabinetId = @cab AND Titre = N'Concilier le relevé bancaire de novembre' AND Attente IS NOT NULL)
BEGIN
    DECLARE @J uniqueidentifier = 'd108622e-3b9c-44f4-a15f-2d14633896de',  -- Jean Gagnon
            @G uniqueidentifier = '1c245968-15e2-4826-b4f2-944836ea5015',  -- Guy Tremblay
            @R uniqueidentifier = '8a7e5e6b-4db0-4713-bc0e-da3c496615c3',  -- Julie Roy
            @L uniqueidentifier = '2f09589e-f997-471c-84f6-0f816e6d3594';  -- Luc Bouchard
    DECLARE @ZEN uniqueidentifier = 'D4D4D4D4-0000-4000-8000-000000000004', @ZENc uniqueidentifier = '66810808-d726-460c-b351-3b93ebee40d8',
            @GAZ uniqueidentifier = 'D2D2D2D2-0000-4000-8000-000000000002', @GAZc uniqueidentifier = '2df74995-271b-4b08-b89f-15e08306e217',
            @K9  uniqueidentifier = 'D89EB638-6B05-443D-B1C9-01A6316443BF', @K9c  uniqueidentifier = '0ac3b390-284d-4be6-ad35-ba7c0ed3bb8c',
            @PLO uniqueidentifier = 'D5D5D5D5-0000-4000-8000-000000000005', @PLOc uniqueidentifier = 'b5af28c9-a5cd-4320-a2ce-e2ca7d94bb0d',
            @NOR uniqueidentifier = 'D3D3D3D3-0000-4000-8000-000000000003', @NORc uniqueidentifier = 'e9b91a85-9db4-44e9-879e-ac918007d1e2';
    DECLARE @auj date = CAST(SYSDATETIME() AS date);
    DECLARE @dec int = DATEDIFF(minute, SYSDATETIME(), SYSUTCDATETIME());
    DECLARE @minuit datetime2(0) = CAST(@auj AS datetime2(0));
    DECLARE @id int;

    -- Échange : @jour = décalage en jours (négatif = passé), @min = minutes depuis minuit (heure locale)
    DECLARE @E TABLE (Tache int, Cg uniqueidentifier, Exp varchar(10), Ug uniqueidentifier, Tx nvarchar(2000), C varchar(10), Jour int, Mn int);

    -- ── À faire par le cabinet ──────────────────────────────────────────────
    INSERT dbo.T339DossierTache (CabinetId, CompanyGUID, Titre, Description, AssignedUserGUID, Echeance, Statut, CreatedBy, Responsabilite, Attente, HorsForfait)
    VALUES (@cab, @PLO, N'Concilier le relevé bancaire de novembre', N'Le client a déposé ses relevés ; il manque celui de la marge de crédit.', @J, DATEADD(day, 4, @auj), 'afaire', @J, 'cabinet', NULL, 0);
    SET @id = SCOPE_IDENTITY();
    INSERT @E VALUES (@id, @PLO, 'cabinet', @J, N'Pouvez-vous déposer vos relevés bancaires de novembre dans le portail ?', 'jaune', -5, 9*60+15),
                     (@id, @PLO, 'client', @PLOc, N'Déposés. Il manque celui de la marge de crédit, je l''attends de la banque.', NULL, -4, 14*60);

    INSERT dbo.T339DossierTache (CabinetId, CompanyGUID, Titre, Description, AssignedUserGUID, Echeance, Statut, CreatedBy, Responsabilite, Attente, HorsForfait)
    VALUES (@cab, @ZEN, N'Ajouter une employée à la paie', N'Nouvelle réceptionniste : TD1, TP-1015.3 et spécimen de chèque à obtenir.', @G, DATEADD(day, 3, @auj), 'afaire', @J, 'cabinet', NULL, 0);
    SET @id = SCOPE_IDENTITY();
    INSERT @E VALUES (@id, @ZEN, 'client', @ZENc, N'Une nouvelle réceptionniste commence lundi : pouvez-vous l''ajouter à la paie ?', 'rouge', -2, 8*60+5);

    INSERT dbo.T339DossierTache (CabinetId, CompanyGUID, Titre, Description, AssignedUserGUID, Echeance, Statut, CreatedBy, Responsabilite, Attente, HorsForfait)
    VALUES (@cab, @NOR, N'Concilier le relevé bancaire du mois', NULL, @L, DATEADD(day, -2, @auj), 'afaire', @J, 'cabinet', NULL, 0),
           (@cab, @GAZ, N'Réviser les écritures d''amortissement', N'Préparées par Julie, à réviser avant la fermeture du mois.', @R, DATEADD(day, 1, @auj), 'afaire', @J, 'cabinet', 'reviser', 0),
           (@cab, @ZEN, N'Produire les déclarations T2 et CO-17', N'Exercice clos le 30 juin.', @G, DATEADD(day, 20, @auj), 'afaire', @J, 'cabinet', NULL, 0);

    -- ── À faire par le client ───────────────────────────────────────────────
    INSERT dbo.T339DossierTache (CabinetId, CompanyGUID, Titre, Description, AssignedUserGUID, Echeance, Statut, CreatedBy, Responsabilite, Attente, HorsForfait)
    VALUES (@cab, @K9, N'Fournir les factures d''achat manquantes', N'Trois factures d''achat de novembre sont introuvables.', @J, DATEADD(day, -6, @auj), 'afaire', @J, 'client', 'pieces', 0);
    SET @id = SCOPE_IDENTITY();
    INSERT @E VALUES (@id, @K9, 'cabinet', @J, N'Il manque trois factures d''achat de novembre : Bureau en Gros, Vidéotron et Esso.', 'jaune', -8, 10*60);

    INSERT dbo.T339DossierTache (CabinetId, CompanyGUID, Titre, Description, AssignedUserGUID, Echeance, Statut, CreatedBy, Responsabilite, Attente, HorsForfait)
    VALUES (@cab, @PLO, N'Signer la déclaration TPS/TVQ de novembre', N'Déclaration prête, en attente de la signature du client.', @J, DATEADD(day, 3, @auj), 'afaire', @J, 'client', 'signature', 0);
    SET @id = SCOPE_IDENTITY();
    INSERT @E VALUES (@id, @PLO, 'cabinet', @J, N'La déclaration TPS/TVQ de novembre est prête : pouvez-vous la signer dans le portail ?', 'rouge', -1, 10*60+40);

    INSERT dbo.T339DossierTache (CabinetId, CompanyGUID, Titre, Description, AssignedUserGUID, Echeance, Statut, CreatedBy, Responsabilite, Attente, HorsForfait)
    VALUES (@cab, @GAZ, N'Signer les procurations Revenu Québec et ARC', NULL, @R, DATEADD(day, 11, @auj), 'afaire', @J, 'client', 'procuration', 0);

    INSERT dbo.T339DossierTache (CabinetId, CompanyGUID, Titre, Description, AssignedUserGUID, Echeance, Statut, CreatedBy, Responsabilite, Attente, HorsForfait)
    VALUES (@cab, @NOR, N'Calculer les frais de bureau à domicile', N'Travail de fin d''année hors forfait.', @L, DATEADD(day, 35, @auj), 'afaire', @J, 'client', 'client', 1);
    SET @id = SCOPE_IDENTITY();
    INSERT @E VALUES (@id, @NOR, 'cabinet', @L, N'Pour la fin d''année, pouvez-vous nous envoyer la superficie du bureau et vos factures d''électricité ?', 'bleu', -3, 15*60+45);

    INSERT dbo.T339DossierTache (CabinetId, CompanyGUID, Titre, Description, AssignedUserGUID, Echeance, Statut, CreatedBy, Responsabilite, Attente, HorsForfait)
    VALUES (@cab, @GAZ, N'Comptabiliser le bail de l''entrepôt', NULL, @R, NULL, 'afaire', @J, 'client', 'pieces', 0);
    SET @id = SCOPE_IDENTITY();
    INSERT @E VALUES (@id, @GAZ, 'cabinet', @R, N'Il manque le contrat de location de l''entrepôt pour comptabiliser le bail.', 'bleu', -3, 14*60);

    -- ── Terminée ────────────────────────────────────────────────────────────
    INSERT dbo.T339DossierTache (CabinetId, CompanyGUID, Titre, Description, AssignedUserGUID, Echeance, Statut, CreatedBy, DoneUtc, Responsabilite, Attente, HorsForfait)
    VALUES (@cab, @ZEN, N'Obtenir la facture de l''ordinateur', NULL, @G, NULL, 'fait', @J, DATEADD(minute, -6*24*60 + 9*60+30 + @dec, @minuit), 'client', NULL, 0);
    SET @id = SCOPE_IDENTITY();
    INSERT @E VALUES (@id, @ZEN, 'cabinet', @G, N'Pouvez-vous nous transmettre la facture du nouvel ordinateur ?', 'noir', -7, 13*60+20),
                     (@id, @ZEN, 'client', @ZENc, N'La voici, déposée dans le portail.', NULL, -6, 9*60+10);

    INSERT dbo.T341Echange (CabinetId, CompanyGUID, Utc, Expediteur, UserGUID, Texte, LuCabinet, LuClient, TacheId, Couleur)
    SELECT @cab, Cg, DATEADD(minute, Jour*24*60 + Mn + @dec, @minuit), Exp, Ug, Tx, 1, 1, Tache, C
    FROM @E;
END
GO
