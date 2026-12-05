-- ═════════════════════════════════════════════════════════════════════
-- T466 (2026-12-05) — Correction des documents déjà importés (suite de T465).
-- DONNÉES MÉTIER : appliqué seulement avec l'accord explicite de l'usager.
-- Aucun montant du grand livre ne change ; aucune ligne n'est dans une
-- déclaration de taxes (T071 vérifié vide pour ces lignes).
--  1. Prix unitaire à 0 alors que le montant ne l'est pas (22 lignes) :
--     prix = montant / quantité. Le montant ne change pas.
--  2. Lignes Exempt / Détaxé qui portent de la TPS/TVQ (27 lignes, Gazon) :
--     statut Taxable de leur compagnie. Les taxes ne changent pas.
--  3. Remboursements importés restés en positif (6 dépenses) : document et
--     lignes en négatif, comme leur écriture déjà inversée.
-- ═════════════════════════════════════════════════════════════════════
SET QUOTED_IDENTIFIER ON;
SET XACT_ABORT ON;
GO
BEGIN TRANSACTION;

-- 1. Prix unitaire
UPDATE dbo.T061DocumentLine
   SET UnitPrice = CAST(Amount / NULLIF(ISNULL(Qty, 1), 0) AS DECIMAL(18,4))
 WHERE ISNULL(UnitPrice, 0) = 0 AND ISNULL(Amount, 0) <> 0 AND ISNULL(Qty, 1) <> 0;
PRINT CONCAT('1. prix unitaire : ', @@ROWCOUNT, ' ligne(s)');

-- 2. Statut Taxable quand la ligne porte de la taxe
UPDATE l
   SET l.TaxeStatus = tx.Id
  FROM dbo.T061DocumentLine l
  JOIN dbo.T060Document d ON d.Id = l.DocumentId
  JOIN dbo.T068TaxeStatus t ON t.Id = l.TaxeStatus
 CROSS APPLY (SELECT TOP (1) s.Id FROM dbo.T068TaxeStatus s
               WHERE s.CompanyGUID = d.CompanyGUID AND s.TaxStatus = 'TAXABLE' ORDER BY s.Id) tx
 WHERE t.TaxStatus <> 'TAXABLE'
   AND (ISNULL(l.TPS, 0) <> 0 OR ISNULL(l.TVQ, 0) <> 0);
PRINT CONCAT('2. statut Taxable : ', @@ROWCOUNT, ' ligne(s)');

-- 3. Remboursements : les dépenses dont la source dit « refund » et dont
--    l'écriture est déjà inversée (compte payeur au débit).
DECLARE @remb TABLE (Id INT PRIMARY KEY);
INSERT INTO @remb (Id)
SELECT DISTINCT d.DocumentId
  FROM staging.DocumentImport d
  JOIN staging.ConnecteurDonnee cd ON cd.RunId = d.RunId AND cd.Ressource = 'expenses' AND cd.ExterneId = d.ExterneId
  JOIN dbo.T060Document t ON t.Id = d.DocumentId
 WHERE d.DocumentTypeId = 6 AND JSON_VALUE(cd.[Json], '$.type') = 'refund' AND t.Total > 0
   -- écriture déjà traitée (donc inversée) par s1075 : marquée QBO / expense:
   AND EXISTS (SELECT 1 FROM dbo.T137DocumentEcriture de
                 JOIN dbo.T135Ecritures e ON e.Id = de.EcrituresId
                WHERE de.DocumentId = t.Id AND e.SourceSysteme = 'QBO' AND e.SourceExterneId LIKE N'expense:%');
UPDATE l SET l.Amount = -ABS(l.Amount), l.UnitPrice = -ABS(l.UnitPrice),
             l.TPS = -ABS(l.TPS), l.TVQ = -ABS(l.TVQ), l.Total = -ABS(l.Total)
  FROM dbo.T061DocumentLine l JOIN @remb r ON r.Id = l.DocumentId;
UPDATE t SET t.SubTotal = -ABS(t.SubTotal), t.TPS = -ABS(t.TPS), t.TVQ = -ABS(t.TVQ), t.Total = -ABS(t.Total)
  FROM dbo.T060Document t JOIN @remb r ON r.Id = t.Id;
PRINT CONCAT('3. remboursements en négatif : ', @@ROWCOUNT, ' document(s)');

COMMIT TRANSACTION;
GO
