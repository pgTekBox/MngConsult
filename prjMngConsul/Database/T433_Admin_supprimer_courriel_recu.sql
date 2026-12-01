-- =============================================================================
-- T433 : console Sec60Admin, Courriel › Réception — supprimer un courriel reçu
-- Base MailService. Le message et ses pièces jointes sont effacés définitivement,
-- pour tous ses destinataires (un seul enregistrement par message reçu).
--   s1069AdminDeleteInboundMail : Deleted = 1 ou 0 (déjà supprimé)
-- =============================================================================
USE [MailService];
GO
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE dbo.s1069AdminDeleteInboundMail
    @Id BIGINT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    DECLARE @n INT;
    BEGIN TRANSACTION;
    DELETE FROM dbo.T991SmtpInboundAttachment WHERE SmtpInboundMessageId = @Id;
    DELETE FROM dbo.T990SmtpInboundMessage WHERE Id = @Id;
    SET @n = @@ROWCOUNT;
    COMMIT TRANSACTION;
    SELECT @n AS Deleted;
END
GO
