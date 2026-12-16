-- =============================================================================
-- T512 — Boîte « Des données sont déjà en préparation » : état de la lecture
--
-- s1024 rend aussi le statut de la plus récente extraction encore présente
-- (TERMINE, PARTIEL, ECHEC, INTERROMPUE, EN_COURS), le nombre de ressources
-- demandées et en échec, et sa note : la boîte dit si la lecture est complète.
-- =============================================================================
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

CREATE OR ALTER PROCEDURE [dbo].[s1024GetPreparationConnecteur]
    @CompanyGUID UNIQUEIDENTIFIER
AS
BEGIN
    SET NOCOUNT ON;

    -- La plus récente extraction encore présente en préparation.
    DECLARE @RunId INT =
        (SELECT TOP 1 r.[Id]
           FROM staging.ConnecteurRun r
          WHERE r.[CompanyGUID] = @CompanyGUID
            AND EXISTS (SELECT 1 FROM staging.ConnecteurDonnee x WHERE x.[RunId] = r.[Id])
          ORDER BY r.[Id] DESC);

    -- Une ligne, même vide : NbEnregistrements = 0 veut dire « rien en préparation ».
    SELECT COUNT(*)                    AS [NbEnregistrements],
           COUNT(DISTINCT d.[Ressource]) AS [NbRessources],
           MAX(d.[Created])            AS [Derniere],
           (SELECT r.[Service]     FROM staging.ConnecteurRun r WHERE r.[Id] = @RunId) AS [Service],
           (SELECT r.[Statut]      FROM staging.ConnecteurRun r WHERE r.[Id] = @RunId) AS [LectureStatut],
           (SELECT r.[NbDemandees] FROM staging.ConnecteurRun r WHERE r.[Id] = @RunId) AS [LectureDemandees],
           (SELECT r.[NbEchecs]    FROM staging.ConnecteurRun r WHERE r.[Id] = @RunId) AS [LectureEchecs],
           (SELECT r.[Fin]         FROM staging.ConnecteurRun r WHERE r.[Id] = @RunId) AS [LectureFin]
      FROM staging.ConnecteurDonnee d
     WHERE d.[CompanyGUID] = @CompanyGUID;
END
GO
