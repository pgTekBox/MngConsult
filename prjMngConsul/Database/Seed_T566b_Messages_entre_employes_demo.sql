-- =============================================================================
-- Seed (T566b) — Messages internes de test ENTRE EMPLOYÉS du cabinet démo (CabinetId 1)
-- Guy Tremblay, Julie Roy et Luc Bouchard s'écrivent entre eux (sans Jean Gagnon),
-- pour se connecter comme employé et voir son périmètre : chacun ne voit que ses
-- échanges ; Jean (administrateur) les voit tous.
-- Heures relatives à aujourd'hui (heure locale du serveur, stockées en UTC).
-- N'insère rien si ces messages existent déjà (repère : premier texte ci-dessous).
-- =============================================================================
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

DECLARE @cab int = 1;
IF NOT EXISTS (SELECT 1 FROM dbo.T347CabinetMessage WHERE CabinetId = @cab
               AND Texte = N'Luc, peux-tu me passer le dossier de BOULANGERIE ST-JEAN pour la fin de mois ?')
BEGIN
    DECLARE @G uniqueidentifier = '1c245968-15e2-4826-b4f2-944836ea5015',  -- Guy Tremblay
            @R uniqueidentifier = '8a7e5e6b-4db0-4713-bc0e-da3c496615c3',  -- Julie Roy
            @L uniqueidentifier = '2f09589e-f997-471c-84f6-0f816e6d3594';  -- Luc Bouchard
    DECLARE @dec int = DATEDIFF(minute, SYSDATETIME(), SYSUTCDATETIME());
    DECLARE @auj datetime2(0) = CAST(CAST(SYSDATETIME() AS date) AS datetime2(0));
    DECLARE @id int;

    -- Guy ↔ Luc : demande avec retour, puis relance réglée
    INSERT dbo.T347CabinetMessage (CabinetId, DeUserGUID, AUserGUID, Texte, Couleur, CreatedUtc)
    VALUES (@cab, @G, @L, N'Luc, peux-tu me passer le dossier de BOULANGERIE ST-JEAN pour la fin de mois ?', 'jaune', DATEADD(minute, 8*60+5 + @dec, @auj));
    SET @id = SCOPE_IDENTITY();
    INSERT dbo.T347CabinetMessage (CabinetId, ParentId, DeUserGUID, AUserGUID, Texte, Couleur, CreatedUtc)
    VALUES (@cab, @id, @L, @G, N'Oui, je te le transfère cet après-midi. Il manque encore le relevé Visa.', 'bleu', DATEADD(minute, 10*60+30 + @dec, @auj));

    -- Julie → Luc : urgent, sans retour
    INSERT dbo.T347CabinetMessage (CabinetId, DeUserGUID, AUserGUID, Texte, Couleur, CreatedUtc)
    VALUES (@cab, @R, @L, N'Le client TRANSPORT BÉLANGER attend sa remise DAS aujourd''hui, peux-tu la vérifier ?', 'rouge', DATEADD(minute, 11*60+50 + @dec, @auj));

    -- Luc → Julie : hier, réglé par un retour noir
    INSERT dbo.T347CabinetMessage (CabinetId, DeUserGUID, AUserGUID, Texte, Couleur, CreatedUtc)
    VALUES (@cab, @L, @R, N'As-tu fini la conciliation bancaire de GAZON CHARBONNEAU pour novembre ?', 'jaune', DATEADD(minute, -24*60 + 9*60+20 + @dec, @auj));
    SET @id = SCOPE_IDENTITY();
    INSERT dbo.T347CabinetMessage (CabinetId, ParentId, DeUserGUID, AUserGUID, Texte, Couleur, CreatedUtc)
    VALUES (@cab, @id, @R, @L, N'Oui, c''est fait et tout balance.', 'noir', DATEADD(minute, -24*60 + 14*60+5 + @dec, @auj));

    -- Julie → Guy : hier, non urgent
    INSERT dbo.T347CabinetMessage (CabinetId, DeUserGUID, AUserGUID, Texte, Couleur, CreatedUtc)
    VALUES (@cab, @R, @G, N'Je prends congé le 2 janvier, peux-tu surveiller mes relances ce jour-là ?', 'bleu', DATEADD(minute, -24*60 + 16*60+40 + @dec, @auj));

    -- Guy → Julie : échange à trois messages (question, retour, relance urgente)
    INSERT dbo.T347CabinetMessage (CabinetId, DeUserGUID, AUserGUID, Texte, Couleur, CreatedUtc)
    VALUES (@cab, @G, @R, N'Quel taux de TVQ as-tu appliqué sur la facture 1042 de PLOMBERIE LAURENTIDES ?', 'jaune', DATEADD(minute, -3*24*60 + 13*60+10 + @dec, @auj));
    SET @id = SCOPE_IDENTITY();
    INSERT dbo.T347CabinetMessage (CabinetId, ParentId, DeUserGUID, AUserGUID, Texte, Couleur, CreatedUtc)
    VALUES (@cab, @id, @R, @G, N'9,975 %, comme d''habitude. Pourquoi ?', 'jaune', DATEADD(minute, -3*24*60 + 15*60 + @dec, @auj)),
           (@cab, @id, @G, @R, N'Le client dit qu''il est exempté : peux-tu vérifier son certificat avant la déclaration ?', 'rouge', DATEADD(minute, -2*24*60 + 9*60 + @dec, @auj));

    -- Luc → Guy : la semaine dernière, réglé
    INSERT dbo.T347CabinetMessage (CabinetId, DeUserGUID, AUserGUID, Texte, Couleur, CreatedUtc)
    VALUES (@cab, @L, @G, N'Pour info : les paies de CLINIQUE ZÉNITH sont déposées.', 'noir', DATEADD(minute, -6*24*60 + 15*60+25 + @dec, @auj));

    -- Il y a deux semaines : Julie → Luc, déjà classé
    INSERT dbo.T347CabinetMessage (CabinetId, DeUserGUID, AUserGUID, Texte, Couleur, CreatedUtc, ClasseUtc, ClasseParGUID)
    VALUES (@cab, @R, @L, N'Merci pour ton aide sur l''importation QuickBooks de K9EXCEL !', 'noir', DATEADD(minute, -14*24*60 + 10*60 + @dec, @auj), DATEADD(minute, -13*24*60 + @dec, @auj), @L);

    -- Il y a trois semaines : Guy → Luc, non urgent, toujours ouvert
    INSERT dbo.T347CabinetMessage (CabinetId, DeUserGUID, AUserGUID, Texte, Couleur, CreatedUtc)
    VALUES (@cab, @G, @L, N'Quand tu auras un moment, montre-moi ta méthode pour les écritures d''amortissement.', 'bleu', DATEADD(minute, -21*24*60 + 14*60 + @dec, @auj));
END
GO
