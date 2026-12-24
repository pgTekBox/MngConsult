-- =============================================================================
-- Seed (T566) — Messages internes de démonstration du cabinet démo (CabinetId 1)
-- Jean Gagnon (admin), Guy Tremblay (supervisé par Jean), Julie Roy, Luc Bouchard.
-- Heures relatives à aujourd'hui (heure locale du serveur, stockées en UTC).
-- N'insère rien si le cabinet a déjà des messages internes.
-- =============================================================================
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

DECLARE @cab int = 1;
IF NOT EXISTS (SELECT 1 FROM dbo.T347CabinetMessage WHERE CabinetId = @cab)
BEGIN
    DECLARE @J uniqueidentifier = 'd108622e-3b9c-44f4-a15f-2d14633896de',  -- Jean Gagnon
            @G uniqueidentifier = '1c245968-15e2-4826-b4f2-944836ea5015',  -- Guy Tremblay
            @R uniqueidentifier = '8a7e5e6b-4db0-4713-bc0e-da3c496615c3',  -- Julie Roy
            @L uniqueidentifier = '2f09589e-f997-471c-84f6-0f816e6d3594';  -- Luc Bouchard
    DECLARE @dec int = DATEDIFF(minute, SYSDATETIME(), SYSUTCDATETIME());
    DECLARE @auj datetime2(0) = CAST(CAST(SYSDATETIME() AS date) AS datetime2(0));
    DECLARE @id int;

    -- Aujourd'hui
    INSERT dbo.T347CabinetMessage (CabinetId, DeUserGUID, AUserGUID, Texte, Couleur, CreatedUtc)
    VALUES (@cab, @G, @J, N'Peux-tu valider la paie de CLINIQUE ZÉNITH avant 16 h ?', 'rouge', DATEADD(minute, 14*60+20 + @dec, @auj)),
           (@cab, @R, @J, N'As-tu reçu les relevés de K9Excel pour novembre ?', 'jaune', DATEADD(minute, 9*60+40 + @dec, @auj));
    -- Hier
    INSERT dbo.T347CabinetMessage (CabinetId, DeUserGUID, AUserGUID, Texte, Couleur, CreatedUtc)
    VALUES (@cab, @J, @L, N'Peux-tu regarder le lot de paiements de SERVICES NORDIK cette semaine ?', 'jaune', DATEADD(minute, -24*60 + 16*60+10 + @dec, @auj)),
           (@cab, @J, @G, N'Il me faut ta signature pour la déclaration TPS/TVQ de PLOMBERIE LAURENTIDES avant vendredi.', 'rouge', DATEADD(minute, -24*60 + 11*60+15 + @dec, @auj));
    -- Les 7 derniers jours
    INSERT dbo.T347CabinetMessage (CabinetId, DeUserGUID, AUserGUID, Texte, Couleur, CreatedUtc)
    VALUES (@cab, @L, @J, N'Je serai en formation jeudi après-midi.', 'bleu', DATEADD(minute, -2*24*60 + 15*60+45 + @dec, @auj)),
           (@cab, @J, @R, N'Les états financiers de K9Excel sont prêts pour ta révision, quand tu auras le temps.', 'bleu', DATEADD(minute, -2*24*60 + 9*60+15 + @dec, @auj)),
           (@cab, @G, @R, N'Julie, as-tu le relevé de la carte de crédit de Zénith ?', 'jaune', DATEADD(minute, -4*24*60 + 8*60+30 + @dec, @auj));
    -- Un échange avec son retour (réglé)
    INSERT dbo.T347CabinetMessage (CabinetId, DeUserGUID, AUserGUID, Texte, Couleur, CreatedUtc)
    VALUES (@cab, @L, @J, N'Peux-tu me confirmer le solde d''ouverture de Gazon ?', 'jaune', DATEADD(minute, -3*24*60 + 10*60 + @dec, @auj));
    SET @id = SCOPE_IDENTITY();
    INSERT dbo.T347CabinetMessage (CabinetId, ParentId, DeUserGUID, AUserGUID, Texte, Couleur, CreatedUtc)
    VALUES (@cab, @id, @J, @L, N'Confirmé, le solde est bon.', 'noir', DATEADD(minute, -3*24*60 + 13*60 + @dec, @auj));
END
GO
