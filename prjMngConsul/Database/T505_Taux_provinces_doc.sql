-- =============================================================================
-- T505 : taux de chaque province pour la fenêtre « Pourquoi et comment remettre ? »
--        du rapport de taxe (section Ventes et achats entre provinces)
-- =============================================================================
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

CREATE OR ALTER PROCEDURE dbo.s1130ListTauxProvinces
    @CompanyGUID UNIQUEIDENTIFIER,
    @Date        DATE = NULL
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Auj DATE = ISNULL(@Date, CAST(GETDATE() AS DATE)), @ProvCie VARCHAR(4) = 'QC';
    SELECT @ProvCie = Province FROM dbo.f1125RegimeTaxe(@CompanyGUID, @Auj);

    SELECT t.Province, t.Regime, t.TauxT1, t.TauxT2, t.NomT1, t.NomT2,
           ISNULL(s.NameFr, s.Name) AS NomFr, ISNULL(s.NameEn, s.Name) AS NomEn, ISNULL(s.NameEs, s.Name) AS NomEs,
           CAST(CASE WHEN t.Province = @ProvCie THEN 1 ELSE 0 END AS BIT) AS ProvinceCie
      FROM (VALUES ('QC',1),('ON',2),('NB',3),('NS',4),('PE',5),('NL',6),('BC',7),('SK',8),('MB',9),('AB',10),('YT',11),('NT',12),('NU',13)) v(Code, Ordre)
     CROSS APPLY dbo.f1126RegimeTaxeProvince(@CompanyGUID, v.Code, @Auj) t
      LEFT JOIN dbo.T053State s ON s.Id = t.StateId
     ORDER BY CASE WHEN t.Province = @ProvCie THEN 0 ELSE 1 END, v.Ordre;
END
GO
