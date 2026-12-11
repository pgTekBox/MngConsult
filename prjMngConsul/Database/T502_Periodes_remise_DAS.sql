-- =============================================================================
-- T502 : liste des remises DAS de l'exercice (wbfRemisesDAS) : une ligne par
--        gouvernement et par période de remise (fin du mois ou du trimestre selon la
--        fréquence de 60secPaie) des paies datées de l'exercice.
--   s1124ListPeriodesRemiseDas @CompanyGUID, @Debut, @Fin :
--     Gouvernement (F/Q), FinPeriode, NbPaies, Montant (dû selon paie.fnDuFederal /
--     paie.fnDuQuebec), NbRemises, MontantRemis, DernierPaiement, Reference.
-- =============================================================================
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

CREATE OR ALTER PROCEDURE dbo.s1124ListPeriodesRemiseDas
    @CompanyGUID UNIQUEIDENTIFIER,
    @Debut       DATE,
    @Fin         DATE
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @c INT, @FreqF CHAR(1), @FreqQ CHAR(1);
    SELECT TOP 1 @c = Id, @FreqF = FrequenceRemiseFederale, @FreqQ = FrequenceRemiseQuebec
      FROM paie.Compagnie WHERE CompanyGUID = @CompanyGUID ORDER BY Id;

    ;WITH Lignes AS (
        SELECT 'F' AS Gouvernement, l.DatePaie, p.RemiseFederaleId AS RemiseId,
               paie.fnDuFederal(p.Province, p.ImpotFederal, p.AE, p.EmployeurAE, p.ImpotQuebec, p.RRQ, p.RRQ2, p.EmployeurRRQ, p.EmployeurRRQ2) AS Du,
               @FreqF AS Freq
          FROM paie.Paie p JOIN paie.LotPaie l ON l.Id = p.LotPaieId
         WHERE l.CompagnieId = @c AND l.Statut = 'C' AND p.Inclus = 1 AND l.DatePaie BETWEEN @Debut AND @Fin
        UNION ALL
        SELECT 'Q', l.DatePaie, p.RemiseQuebecId,
               paie.fnDuQuebec(p.Province, p.ImpotQuebec, p.RRQ, p.RRQ2, p.EmployeurRRQ, p.EmployeurRRQ2, p.RQAP, p.EmployeurRQAP, p.EmployeurFSS, p.EmployeurCNESST),
               @FreqQ
          FROM paie.Paie p JOIN paie.LotPaie l ON l.Id = p.LotPaieId
         WHERE l.CompagnieId = @c AND l.Statut = 'C' AND p.Inclus = 1 AND p.Province = N'QC' AND l.DatePaie BETWEEN @Debut AND @Fin
    ), Periodes AS (
        SELECT x.*, CASE WHEN x.Freq = 'T'
                         THEN EOMONTH(DATEFROMPARTS(YEAR(x.DatePaie), ((MONTH(x.DatePaie) - 1) / 3 + 1) * 3, 1))
                         ELSE EOMONTH(x.DatePaie) END AS FinPeriode
          FROM Lignes x
    )
    SELECT pe.Gouvernement, pe.FinPeriode, COUNT(*) AS NbPaies,
           SUM(pe.Du) AS Montant,
           SUM(CASE WHEN r.Id IS NOT NULL AND r.Statut = 'P' THEN 1 ELSE 0 END) AS NbRemises,
           SUM(CASE WHEN r.Id IS NOT NULL AND r.Statut = 'P' THEN pe.Du ELSE 0 END) AS MontantRemis,
           MAX(CASE WHEN r.Statut = 'P' THEN r.DatePaiement END) AS DernierPaiement,
           MAX(CASE WHEN r.Statut = 'P' THEN r.Reference END) AS Reference
      FROM Periodes pe
      LEFT JOIN paie.Remise r ON r.Id = pe.RemiseId
     GROUP BY pe.Gouvernement, pe.FinPeriode
     ORDER BY pe.FinPeriode, pe.Gouvernement;
END
GO
