-- =============================================================================
-- T488 : historique des relances d'une facture (Ma journée du portail comptable).
-- s1111ListRelancesFacture(@CompanyGUID, @DocumentId) : toutes les relances inscrites
--   dans T206RappelFacture pour la facture, de la plus récente à la plus ancienne,
--   avec date et heure, canal, destinataire et l'usager qui l'a envoyée.
--   La 1re ligne sert aussi au délai de 24 h entre deux relances (RappelFacture.ashx).
-- =============================================================================
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

CREATE OR ALTER PROCEDURE dbo.s1111ListRelancesFacture
    @CompanyGUID UNIQUEIDENTIFIER,
    @DocumentId  INT
AS
BEGIN
    SET NOCOUNT ON;
    SELECT r.[EnvoyeLe],
           r.[Canal],
           r.[Destinataire],
           NULLIF(LTRIM(RTRIM(COALESCE(u.[FirstName], '') + ' ' + COALESCE(u.[LastName], ''))), '') AS Par
    FROM dbo.T206RappelFacture r
    LEFT JOIN dbo.T015User u ON u.[Id] = r.[UserId]
    WHERE r.[CompanyGUID] = @CompanyGUID
      AND r.[DocumentId] = @DocumentId
    ORDER BY r.[EnvoyeLe] DESC, r.[Id] DESC;
END
GO
