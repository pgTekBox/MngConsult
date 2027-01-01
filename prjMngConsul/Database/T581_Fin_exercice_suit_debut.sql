-- =============================================================================
-- T581 : « Date de fin d'année fiscale » retirée de l'écran des paramètres
--
-- Demande du 2027-01-01 : enlever le paramètre FISCAL_YEAR_END de l'écran
-- Paramètres. Il reste en base (création de l'exercice s0500, rapport de taxes,
-- fDebutExerciceMois, profil) : il suit désormais la date de début d'année
-- fiscale (FISCAL_YEAR_START) à chaque enregistrement des paramètres.
--
--   s1199SyncFinExercice @CompanyGUID
--     → FISCAL_YEAR_END = FISCAL_YEAR_START + 1 an − 1 jour (si le début est saisi)
-- =============================================================================
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

CREATE OR ALTER PROCEDURE [dbo].[s1199SyncFinExercice]
    @CompanyGUID UNIQUEIDENTIFIER
AS
BEGIN
    SET NOCOUNT ON;
    IF @CompanyGUID IS NULL RETURN;

    DECLARE @Debut DATE;
    SELECT TOP 1 @Debut = CAST(v.[dVal] AS DATE)
      FROM dbo.T101ParamValues v
      JOIN dbo.T100ParamComptable p ON p.[Id] = v.[T100Id] AND p.[CompanyGUID] = v.[CompanyGUID]
     WHERE v.[CompanyGUID] = @CompanyGUID AND p.[ShortName] = 'FISCAL_YEAR_START';
    IF @Debut IS NULL RETURN;

    -- s1198 provisionne au besoin et écrit le début (inchangé) et la fin.
    EXEC dbo.s1198SaveExerciceSource @CompanyGUID = @CompanyGUID, @DebutExercice = @Debut;
END
GO
