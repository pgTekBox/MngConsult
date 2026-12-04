-- =============================================================================
-- T454 : sélecteur d'exercice des rapports et indicateur d'exercices ouverts
--        dans l'en-tête.
--
--   s1086ListExercices @CompanyGUID
--     Les exercices de la compagnie, du plus récent au plus ancien : Id, Annee,
--     DateDebut, DateFin, Statut, Courant (contient aujourd'hui), Termine
--     (ouvert mais sa date de fin est passée — à fermer).
--     Utilisée par les rapports (états financiers, balance, BNR, flux de
--     trésorerie : un clic remplit les dates de l'exercice) et par l'en-tête
--     (« Exercices 2026 et 2027 ouverts · Fermer 2026 »).
-- =============================================================================
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

CREATE OR ALTER PROCEDURE dbo.s1086ListExercices
    @CompanyGUID UNIQUEIDENTIFIER
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Auj DATE = CAST(GETDATE() AS DATE);
    SELECT e.[id] AS Id, e.[annee] AS Annee,
           CAST(e.[date_debut] AS DATE) AS DateDebut, CAST(e.[date_fin] AS DATE) AS DateFin,
           e.[statut] AS Statut,
           CAST(CASE WHEN @Auj BETWEEN e.[date_debut] AND e.[date_fin] THEN 1 ELSE 0 END AS BIT) AS Courant,
           CAST(CASE WHEN e.[statut] = 'OUVERT' AND e.[date_fin] < @Auj THEN 1 ELSE 0 END AS BIT) AS Termine
      FROM dbo.T111Exercices e
     WHERE e.[CompanyGUID] = @CompanyGUID
     ORDER BY e.[date_debut] DESC;
END
GO
