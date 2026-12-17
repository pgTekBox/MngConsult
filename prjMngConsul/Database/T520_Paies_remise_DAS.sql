-- =============================================================================
-- T520 : onglet « Détail des paies » de la boîte Remettre (wbfRemisesDAS).
--   s1143ListPaiesRemiseDas : les paies confirmées non encore remises à @Gouvernement,
--   payées au plus tard le @Fin, une ligne par lot de paie : date de paie, période,
--   nombre d'employés, brut versé et montant à remettre à ce gouvernement (mêmes
--   composantes que paie.fnRemiseLignes).
-- =============================================================================
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

CREATE OR ALTER PROCEDURE dbo.s1143ListPaiesRemiseDas
    @CompanyGUID  UNIQUEIDENTIFIER,
    @Gouvernement CHAR(1),
    @Fin          DATE = '9999-12-31'
AS
BEGIN
    SET NOCOUNT ON;
    IF @Gouvernement NOT IN ('F', 'Q') THROW 51130, 'Gouvernement invalide.', 1;
    DECLARE @c INT = (SELECT TOP 1 Id FROM paie.Compagnie WHERE CompanyGUID = @CompanyGUID ORDER BY Id);

    SELECT l.Id AS LotPaieId, l.DatePaie, l.DateDebutPeriode, l.DateFinPeriode,
           COUNT(DISTINCT p.EmployeId) AS NbEmployes,
           SUM(p.BrutVerse) AS Brut,
           SUM(CASE WHEN @Gouvernement = 'F'
                    THEN p.ImpotFederal + p.AE + p.EmployeurAE
                         + CASE WHEN p.Province <> N'QC' THEN p.ImpotQuebec + p.RRQ + p.RRQ2 + p.EmployeurRRQ + p.EmployeurRRQ2 ELSE 0 END
                    ELSE p.ImpotQuebec + p.RRQ + p.RRQ2 + p.EmployeurRRQ + p.EmployeurRRQ2 + p.RQAP + p.EmployeurRQAP + p.EmployeurFSS + p.EmployeurCNESST
               END) AS Montant
      FROM paie.Paie p JOIN paie.LotPaie l ON l.Id = p.LotPaieId
     WHERE l.CompagnieId = @c AND l.Statut = 'C' AND p.Inclus = 1 AND l.DatePaie <= @Fin
       AND ((@Gouvernement = 'F' AND p.RemiseFederaleId IS NULL)
         OR (@Gouvernement = 'Q' AND p.RemiseQuebecId IS NULL AND p.Province = N'QC'))
     GROUP BY l.Id, l.DatePaie, l.DateDebutPeriode, l.DateFinPeriode
     ORDER BY l.DatePaie, l.Id;
END
GO
