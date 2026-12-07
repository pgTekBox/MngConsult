-- T473 — Journaux : filtre par numéro de pièce (de / à)
--   s0112SearchEcritures : @NumeroDe / @NumeroA (facultatifs). Un numéro entièrement
--   chiffré se compare comme un nombre (1055 avant 1184) ; sinon comme du texte (QBO-2026…).
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [dbo].[s0112SearchEcritures]
    @CompanyGUID UNIQUEIDENTIFIER = NULL,
    @DateFrom    DATE             = NULL,
    @DateTo      DATE             = NULL,
    @JournauxId  INT              = NULL,
    @Statut      VARCHAR(15)      = NULL,
    @Search      VARCHAR(200)     = NULL,
    @NumeroDe    VARCHAR(50)      = NULL,
    @NumeroA     VARCHAR(50)      = NULL
AS
BEGIN
    SET NOCOUNT ON;

    SET @NumeroDe = NULLIF(LTRIM(RTRIM(@NumeroDe)), '');
    SET @NumeroA  = NULLIF(LTRIM(RTRIM(@NumeroA)), '');
    DECLARE @nDe BIGINT = TRY_CAST(@NumeroDe AS BIGINT),
            @nA  BIGINT = TRY_CAST(@NumeroA  AS BIGINT);

    ;WITH TotauxParEcriture AS (
        SELECT
            l.[EcrituresId],
            SUM(ISNULL(l.[MontantDebit], 0))  AS TotalDebit,
            SUM(ISNULL(l.[MontantCredit], 0)) AS TotalCredit
        FROM [dbo].[T136LignesEcriture] l
        GROUP BY l.[EcrituresId]
    )
    SELECT
        e.[Id],
        e.[NumeroPiece],
        e.[DateEcriture],
        e.[JournauxId],
        j.[Code]                            AS JournalCode,
        j.[Libelle]                         AS JournalLibelle,
        e.[Libelle],
        e.[Statut],
        e.[SourceType],
        ISNULL(t.TotalDebit, 0)             AS TotalDebit,
        ISNULL(t.TotalCredit, 0)            AS TotalCredit,
        e.[Created]
    FROM [dbo].[T135Ecritures] e
    LEFT JOIN [dbo].[T130Journaux] j  ON j.[Id] = e.[JournauxId]
    LEFT JOIN TotauxParEcriture t     ON t.[EcrituresId] = e.[Id]
    WHERE (@CompanyGUID IS NULL OR e.[CompanyGUID] = @CompanyGUID)
      AND (@DateFrom    IS NULL OR e.[DateEcriture] >= @DateFrom)
      AND (@DateTo      IS NULL OR e.[DateEcriture] <= @DateTo)
      AND (@JournauxId  IS NULL OR e.[JournauxId]   = @JournauxId)
      AND (
            @Statut IS NULL OR @Statut = ''
         OR e.[Statut] = @Statut
      )
      AND (
            @Search IS NULL OR @Search = ''
         OR e.[NumeroPiece] LIKE '%' + @Search + '%'
         OR e.[Libelle]     LIKE '%' + @Search + '%'
      )
      -- T473 : numéro de pièce de / à
      AND (@NumeroDe IS NULL
           OR (@nDe IS NOT NULL AND TRY_CAST(e.[NumeroPiece] AS BIGINT) >= @nDe)
           OR (@nDe IS NULL     AND e.[NumeroPiece] >= @NumeroDe))
      AND (@NumeroA IS NULL
           OR (@nA IS NOT NULL  AND TRY_CAST(e.[NumeroPiece] AS BIGINT) <= @nA)
           OR (@nA IS NULL      AND e.[NumeroPiece] <= @NumeroA))
    ORDER BY e.[DateEcriture] DESC, e.[Id] DESC;
END;
GO
