-- =============================================================================
-- T515 — Console d'admin › « Transmissions au gouvernement »
-- s1140ListTransmissionsGouvAdmin : les transmissions (T514, simulation par courriel)
-- de toutes les compagnies, filtrées par type (TAXE / DAS / tous) et par période,
-- avec le nom de la compagnie, le contenu JSON et l'Id du courriel.
-- =============================================================================
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

CREATE OR ALTER PROCEDURE [dbo].[s1140ListTransmissionsGouvAdmin]
    @Type  VARCHAR(10) = NULL,   -- TAXE | DAS | NULL = tous
    @Jours INT = 90               -- 0 = toutes
AS
BEGIN
    SET NOCOUNT ON;
    SELECT TOP 500
           t.[Id], t.[CompanyGUID], ISNULL(dbo.fCompanyName(t.[CompanyGUID]), N'') AS Compagnie,
           t.[Type], t.[Organisme], t.[Cle], t.[Debut], t.[Fin], t.[Montant],
           t.[NumeroConfirmation], t.[CodePaiement], t.[Simulation], t.[Destinataire], t.[MailId],
           t.[Statut], t.[TransmisLe], t.[TransmisParNom], t.[Contenu]
      FROM [dbo].[T514TransmissionGouv] t
     WHERE (@Type IS NULL OR t.[Type] = @Type)
       AND (ISNULL(@Jours, 0) = 0 OR t.[TransmisLe] >= DATEADD(DAY, -@Jours, SYSDATETIME()))
     ORDER BY t.[TransmisLe] DESC, t.[Id] DESC;
END
GO
