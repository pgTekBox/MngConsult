-- =============================================================================
-- T435 : « Inviter un client » — un client qui s'est dissocié du cabinet (s1066) restait
-- affiché « Associé au cabinet ». s1058 : Statut suit le lien réel (T010Company.ComptableGUID) ;
-- 'dissociee' = l'invitation avait été acceptée, mais le client n'est plus lié au cabinet.
-- =============================================================================
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE dbo.s1058ListInvitationsClient
    @UserId VARCHAR(200)
AS
BEGIN
    SET NOCOUNT ON;
    SELECT i.Id, i.Email, 
           CASE WHEN i.Statut <> 'associee' OR lie.Ok = 1 THEN i.Statut ELSE 'dissociee' END AS Statut, i.EnvoyeUtc, i.AssocieUtc, i.EnvoyeA,
           CAST(CASE WHEN i.ExpireUtc < SYSUTCDATETIME() THEN 1 ELSE 0 END AS BIT) AS Expiree,
           CASE WHEN i.ClientUserId IS NULL THEN NULL ELSE dbo.fCompanyName(cl.CompanyGUID) END AS Entreprise,
           CASE WHEN s.SendWithSuccess = 1 THEN 'ok' WHEN s.LastError IS NOT NULL AND s.LastError <> '' THEN 'echec'
                WHEN i.Statut = 'envoyee' AND i.MailId IS NULL AND dbo.fCourrielJoignable(i.Email) = 0 THEN 'echec'
                ELSE '' END AS Livraison
    FROM dbo.T015User p
    JOIN dbo.T332CabinetMembre m      ON m.UserGUID = p.UserGUID AND m.IsActive = 1 AND m.Role IN ('admin', 'solo')
    JOIN dbo.T331Cabinet cab          ON cab.Id = m.CabinetId AND cab.IsActive = 1 AND cab.IsDeleted = 0
    JOIN dbo.T345InvitationClient i   ON i.CabinetId = m.CabinetId AND i.Statut <> 'annulee'
    LEFT JOIN dbo.T015User cl         ON cl.Id = i.ClientUserId
    -- le lien réel : le comptable de la compagnie est un membre actif de ce cabinet
    OUTER APPLY (SELECT TOP 1 1 AS Ok FROM dbo.T010Company k
                 JOIN dbo.T332CabinetMembre mk ON mk.UserGUID = k.ComptableGUID AND mk.CabinetId = i.CabinetId AND mk.IsActive = 1
                 WHERE k.CompanyGUID = cl.CompanyGUID) lie
    OUTER APPLY (SELECT TOP 1 r.SendWithSuccess, CAST(r.LastError AS NVARCHAR(400)) AS LastError
                 FROM MailService.dbo.T404MailRecipientStatus r WHERE r.MailId = i.MailId ORDER BY r.Id DESC) s
    WHERE p.Email = @UserId AND p.IsDeleted = 0
    ORDER BY CASE i.Statut WHEN 'inscrite' THEN 0 WHEN 'envoyee' THEN 1 ELSE 2 END, i.Id DESC;
END
GO
