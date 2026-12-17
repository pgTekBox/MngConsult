-- =============================================================================
-- T521 : onglet « Détail des paies » de la page CNESST (wbfCNESST).
--   s1144ListPaiesCNESST : les paies confirmées du Québec de l'année, une ligne par
--   lot de paie : date de paie, période, employés, salaire assurable et cotisation
--   CNESST (mêmes filtres que s1122GetCNESSTPaie).
-- =============================================================================
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

CREATE OR ALTER PROCEDURE dbo.s1144ListPaiesCNESST
    @CompanyGUID UNIQUEIDENTIFIER,
    @Annee       INT
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @c INT = (SELECT TOP 1 Id FROM paie.Compagnie WHERE CompanyGUID = @CompanyGUID ORDER BY Id);

    SELECT l.Id AS LotPaieId, l.DatePaie, l.DateDebutPeriode, l.DateFinPeriode,
           COUNT(DISTINCT p.EmployeId) AS NbEmployes,
           SUM(p.GainsCNESST) AS Assurable, SUM(p.EmployeurCNESST) AS Cotisation
      FROM paie.Paie p JOIN paie.LotPaie l ON l.Id = p.LotPaieId
     WHERE l.CompagnieId = @c AND l.Statut = 'C' AND p.Inclus = 1 AND YEAR(l.DatePaie) = @Annee AND p.Province = N'QC'
     GROUP BY l.Id, l.DatePaie, l.DateDebutPeriode, l.DateFinPeriode
     ORDER BY l.DatePaie, l.Id;
END
GO
