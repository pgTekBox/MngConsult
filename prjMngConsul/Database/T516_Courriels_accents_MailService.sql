-- =============================================================================
-- T516 (base MailService) — Les accents de TOUS les courriels de l'ERP
--
-- Les courriels sortants arrivaient avec « ?? » à la place de é et « ??? » à la
-- place de — ou ’ : seuls les caractères passés en entités HTML (é → &#233;)
-- survivaient. Les colonnes de T400Mails sont en varchar (page 1252) et
-- l'acheminement jusqu'à la boîte de réception brise les octets non ASCII.
--
-- s0610InsertOutboundMail (par où passent tous les courriels de l'ERP, de
-- l'admin et de la paie) range maintenant :
--   * HTMLBody : chaque caractère non ASCII en entité numérique (dbo.fHtmlEntites) ;
--   * TextBody et Subject : la ponctuation typographique en équivalent simple
--     (— – → -, ’ ‘ → ', “ ” → ", espaces insécables → espace) (dbo.fTexteSimple).
-- =============================================================================
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

CREATE OR ALTER FUNCTION dbo.fHtmlEntites (@s NVARCHAR(MAX))
RETURNS NVARCHAR(MAX)
AS
BEGIN
    IF @s IS NULL RETURN NULL;
    -- Un caractère hors ASCII imprimable (tab, CR, LF permis) ; comparaison binaire.
    DECLARE @motif NVARCHAR(40) = N'%[^' + NCHAR(9) + NCHAR(10) + NCHAR(13) + N' -~]%';
    DECLARE @p INT = PATINDEX(@motif, @s COLLATE Latin1_General_BIN2);
    DECLARE @garde INT = 0;
    WHILE @p > 0 AND @garde < 2000
    BEGIN
        DECLARE @c NCHAR(1) = SUBSTRING(@s, @p, 1);
        -- Toutes les occurrences de ce caractère d'un coup (binaire : é ≠ e)
        SET @s = REPLACE(@s COLLATE Latin1_General_BIN2, @c, N'&#' + CAST(UNICODE(@c) AS NVARCHAR(10)) + N';');
        SET @p = PATINDEX(@motif, @s COLLATE Latin1_General_BIN2);
        SET @garde += 1;
    END
    RETURN @s;
END
GO

CREATE OR ALTER FUNCTION dbo.fTexteSimple (@s NVARCHAR(MAX))
RETURNS NVARCHAR(MAX)
AS
BEGIN
    IF @s IS NULL RETURN NULL;
    RETURN REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(@s COLLATE Latin1_General_BIN2,
           NCHAR(8212), N'-'), NCHAR(8211), N'-'), NCHAR(8217), N''''), NCHAR(8216), N''''),
           NCHAR(8220), N'"'), NCHAR(8221), N'"'), NCHAR(160), N' '), NCHAR(8239), N' '), NCHAR(8230), N'...'), NCHAR(8594), N'->');
END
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

    -- (T516) Accents : entités HTML dans le corps HTML, ponctuation simple dans l objet et le texte
    SET @HTMLBody = dbo.fHtmlEntites(@HTMLBody);
    SET @TextBody = dbo.fTexteSimple(@TextBody);
    SET @Subject  = dbo.fTexteSimple(@Subject);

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
