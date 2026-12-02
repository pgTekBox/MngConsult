-- =============================================================================
-- Envoi vers l'extérieur des boîtes @60sec.ca (anti-pourriel)
--
-- BASE DE DONNÉES CIBLE : MailService. À exécuter AVANT s0610InsertOutboundMail.sql.
--
-- SmtpLocalRecipient.CanSendExternal : 1 = la boîte peut envoyer (boîte web de MngConsul,
-- SMTP de soumission 587, …), 0 = refusé par s0610InsertOutboundMail (erreur 50611).
--   - boîtes existantes au premier passage : 1 (rien ne change pour elles) ;
--   - nouvelles boîtes (inscription d'une compagnie, s0712AssignMailbox, s0717, s0718) : 0,
--     jusqu'à l'approbation dans la console Admin (Comptes de courriel, s0719).
-- Idempotent.
-- =============================================================================

USE [MailService];
GO

IF COL_LENGTH('dbo.SmtpLocalRecipient', 'CanSendExternal') IS NULL
BEGIN
    ALTER TABLE dbo.SmtpLocalRecipient ADD CanSendExternal BIT NULL;
    -- Boîtes existantes : autorisées (colonne ajoutée dans ce lot, d'où le SQL dynamique)
    EXEC sp_executesql N'UPDATE dbo.SmtpLocalRecipient SET CanSendExternal = 1 WHERE CanSendExternal IS NULL;';
    EXEC sp_executesql N'ALTER TABLE dbo.SmtpLocalRecipient ALTER COLUMN CanSendExternal BIT NOT NULL;';
    EXEC sp_executesql N'ALTER TABLE dbo.SmtpLocalRecipient ADD CONSTRAINT DF_SmtpLocalRecipient_CanSendExternal DEFAULT (0) FOR CanSendExternal;';
    PRINT 'SmtpLocalRecipient.CanSendExternal ajoutée (boîtes existantes autorisées).';
END
GO

-- Limite d'envoi de s0610 : compte des courriels récents d'un expéditeur
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'IX_T400Mails_Sender_Created' AND object_id = OBJECT_ID('dbo.T400Mails'))
    CREATE INDEX IX_T400Mails_Sender_Created ON dbo.T400Mails (Sender, Created) INCLUDE ([To], CC, BCC, SMTPMail);
GO
