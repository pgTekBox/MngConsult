-- =============================================================================
-- s0610InsertOutboundMail
-- Insère un courriel sortant dans T400Mails de la BD MailService.
-- Le service Windows SrvAI poll régulièrement cette table et envoie via SMTP
-- les rows avec ToSend = 1 et SendWithSuccess IS NULL.
--
-- BASE DE DONNÉES CIBLE : MailService (PAS MngConsul)
--
-- Retourne l'Id du mail créé pour permettre au caller de suivre l'envoi.
--
-- Utilisé par : wbfRegister.aspx.vb (envoi du courriel d'activation)
--               Toute autre page qui doit envoyer un mail système.
--
-- Anti-pourriel (expéditeur = une boîte locale SmtpLocalRecipient, sauf noreply@…) :
--   - boîte inactive ou non autorisée à envoyer (CanSendExternal = 0)  -> erreur 50611 ;
--   - boîte sans mot de passe (PasswordHash NULL ou vide)              -> erreur 50614 ;
--   - plus de 50 destinataires (To + CC + BCC) dans un courriel         -> erreur 50612 ;
--   - plus de 100 destinataires en 1 h ou 500 en 24 h pour cette boîte  -> erreur 50613.
-- Ces vérifications couvrent tous les chemins d'envoi : boîte web de MngConsul (wbfMailbox),
-- SMTP de soumission 587 (ServiceIMAP), application mobile, Bourse.
-- Prérequis : SmtpLocalRecipient_CanSendExternal.sql (colonne CanSendExternal, index).
-- CREATE OR ALTER : garde les GRANT EXECUTE déjà donnés (MngConsulMail, WebBourse, …).
-- =============================================================================

USE [MailService];
GO

CREATE OR ALTER PROCEDURE dbo.s0610InsertOutboundMail
    @To             NVARCHAR(500),                              -- Destinataire(s) séparés par ;
    @Subject        NVARCHAR(500),
    @HTMLBody       NVARCHAR(MAX),
    @TextBody       NVARCHAR(MAX)   = NULL,
    @Sender         NVARCHAR(200)   = 'noreply@60sec.ca',  -- Adresse d'envoi
    @From           NVARCHAR(200)   = 'noreply@60sec.ca',
    @ReplyTo        NVARCHAR(200)   = NULL,
    @CC             NVARCHAR(500)   = NULL,
    @BCC            NVARCHAR(500)   = NULL,
    @Importance     VARCHAR(20)     = 'normal',
    @SendAt         DATETIME        = NULL                      -- NULL = envoi immédiat (1 min)
AS
BEGIN
    SET NOCOUNT ON;

    -- ---- Anti-pourriel -------------------------------------------------------
    DECLARE @snd NVARCHAR(200) = LOWER(LTRIM(RTRIM(ISNULL(NULLIF(@Sender, ''), @From))));

    IF @snd NOT LIKE N'noreply@%'
       AND EXISTS (SELECT 1 FROM dbo.SmtpLocalRecipient WHERE LTRIM(RTRIM(Email)) = @snd)
    BEGIN
        IF EXISTS (SELECT 1 FROM dbo.SmtpLocalRecipient
                   WHERE LTRIM(RTRIM(Email)) = @snd AND (IsActive = 0 OR CanSendExternal = 0))
            THROW 50611, N'Envoi refusé : cette boîte n''est pas encore autorisée à envoyer des courriels. Contactez le support de 60sec.', 1;

        -- Boîte sans mot de passe propre (PasswordHash NULL ou vide) : aucun envoi
        IF EXISTS (SELECT 1 FROM dbo.SmtpLocalRecipient
                   WHERE LTRIM(RTRIM(Email)) = @snd AND LTRIM(RTRIM(ISNULL(PasswordHash, ''))) = '')
            THROW 50614, N'Envoi refusé : cette boîte n''a pas de mot de passe. Contactez le support de 60sec.', 1;

        -- Nombre d'adresses d'une liste séparée par ; ou ,
        DECLARE @n INT =
              CASE WHEN LTRIM(ISNULL(@To,  '')) = '' THEN 0 ELSE LEN(@To)  - LEN(REPLACE(REPLACE(@To,  ';', ''), ',', '')) + 1 END
            + CASE WHEN LTRIM(ISNULL(@CC,  '')) = '' THEN 0 ELSE LEN(@CC)  - LEN(REPLACE(REPLACE(@CC,  ';', ''), ',', '')) + 1 END
            + CASE WHEN LTRIM(ISNULL(@BCC, '')) = '' THEN 0 ELSE LEN(@BCC) - LEN(REPLACE(REPLACE(@BCC, ';', ''), ',', '')) + 1 END;

        IF @n > 50
            THROW 50612, N'Envoi refusé : 50 destinataires au plus par courriel.', 1;

        DECLARE @lastHour INT, @lastDay INT;
        SELECT
            @lastHour = ISNULL(SUM(CASE WHEN m.Created >= DATEADD(HOUR, -1, GETDATE()) THEN x.n ELSE 0 END), 0),
            @lastDay  = ISNULL(SUM(x.n), 0)
        FROM dbo.T400Mails m
        CROSS APPLY (SELECT
              CASE WHEN LTRIM(ISNULL(m.[To], '')) = '' THEN 0 ELSE LEN(m.[To]) - LEN(REPLACE(REPLACE(m.[To], ';', ''), ',', '')) + 1 END
            + CASE WHEN LTRIM(ISNULL(m.CC,   '')) = '' THEN 0 ELSE LEN(m.CC)   - LEN(REPLACE(REPLACE(m.CC,   ';', ''), ',', '')) + 1 END
            + CASE WHEN LTRIM(ISNULL(m.BCC,  '')) = '' THEN 0 ELSE LEN(m.BCC)  - LEN(REPLACE(REPLACE(m.BCC,  ';', ''), ',', '')) + 1 END AS n) x
        WHERE m.Sender = @snd
          AND m.Created >= DATEADD(HOUR, -24, GETDATE())
          AND ISNULL(m.SMTPMail, 0) = 0;

        IF @lastHour + @n > 100 OR @lastDay + @n > 500
            THROW 50613, N'Envoi refusé : limite d''envoi atteinte pour cette boîte (100 destinataires par heure, 500 par jour). Réessayez plus tard.', 1;
    END

    -- Default sendAt = maintenant moins 1 minute (sera ramassé au prochain cycle SrvAI)
    IF @SendAt IS NULL
        SET @SendAt = DATEADD(MINUTE, -1, GETDATE());

    INSERT INTO dbo.T400Mails (
        [To],
        [Subject],
        HTMLBody,
        TextBody,
        Sender,
        [From],
        ReplyTo,
        CC,
        BCC,
        Importance,
        Created,
        SendAt,
        ToSend,
        SMTPMail,
        CountResend,
        recipientIDList,
        HasBeenNotifie
    )
    OUTPUT INSERTED.Id
    VALUES (
        @To,
        @Subject,
        @HTMLBody,
        @TextBody,
        @Sender,
        @From,
        @ReplyTo,
        @CC,
        @BCC,
        @Importance,
        GETDATE(),
        @SendAt,
        1,                                                      -- ToSend = 1 (sortant)
        0,                                                      -- SMTPMail = 0 (pas reçu via SMTP)
        0,                                                      -- CountResend initial
        '00000000-0000-0000-0000-000000000000',                 -- Empty GUID par défaut
        0                                                       -- HasBeenNotifie
    );
END
GO

-- Accorder EXECUTE au user MngConsulMail (créé par setup_MailService_user.sql)
IF EXISTS (SELECT 1 FROM sys.database_principals WHERE name = 'MngConsulMail')
BEGIN
    GRANT EXECUTE ON dbo.s0610InsertOutboundMail TO [MngConsulMail];
    PRINT 'GRANT EXECUTE sur s0610InsertOutboundMail accordé à MngConsulMail.';
END
GO
