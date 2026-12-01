-- =============================================================================
-- T431 : « Cabinets certifiés » (Mon cabinet comptable) — le cabinet réellement associé à
-- la compagnie (T010Company.ComptableGUID) et sa dissociation par le client.
--   s1065GetCabinetAssocie : le cabinet (ou le comptable sans cabinet), 0 ligne si aucun ;
--     PeutDissocier = l'appelant est un administrateur de la compagnie (pas le comptable)
--   s1066DissocierCabinet  : retire le comptable ; la compagnie et ses données restent.
--     L'employé du cabinet chargé du dossier perd aussi son accès. Trace en T346
--     (CabinetId 0 = comptable sans cabinet). @ErrorCode : 0 OK, 2 non autorisé, 5 aucun.
-- =============================================================================
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE dbo.s1065GetCabinetAssocie
    @UserId      INT,
    @CompanyGUID UNIQUEIDENTIFIER
AS
BEGIN
    SET NOCOUNT ON;
    SELECT cab.Id AS CabinetId, cab.Nom AS CabinetNom, cab.CabinetCertifieId, cab.Responsable,
           cab.Courriel AS CabinetCourriel, cab.Telephone AS CabinetTelephone, cab.SiteWeb AS CabinetSite,
           cab.Ville AS CabinetVille, cab.Province AS CabinetProvince,
           p.Email AS ComptableCourriel, LTRIM(RTRIM(ISNULL(p.FirstName, N'') + N' ' + ISNULL(p.LastName, N''))) AS ComptableNom,
           LTRIM(RTRIM(ISNULL(a.FirstName, N'') + N' ' + ISNULL(a.LastName, N''))) AS EmployeNom,
           CAST(CASE WHEN EXISTS (SELECT 1 FROM dbo.T015User u
                                  WHERE u.Id = @UserId AND u.CompanyGUID = @CompanyGUID AND u.IsDeleted = 0 AND u.IsActive = 1
                                    AND u.IsAdmin = 1 AND ISNULL(u.isAccountant, 0) = 0)
                     THEN 1 ELSE 0 END AS BIT) AS PeutDissocier
    FROM dbo.T010Company k
    JOIN dbo.T015User p ON p.UserGUID = k.ComptableGUID AND p.IsDeleted = 0
    OUTER APPLY (SELECT TOP 1 c.* FROM dbo.T332CabinetMembre m
                 JOIN dbo.T331Cabinet c ON c.Id = m.CabinetId AND c.IsActive = 1 AND c.IsDeleted = 0
                 WHERE m.UserGUID = p.UserGUID AND m.IsActive = 1 ORDER BY m.Id) cab
    OUTER APPLY (SELECT TOP 1 d.AssignedUserGUID FROM dbo.T334CabinetDossier d
                 WHERE d.CabinetId = cab.Id AND d.CompanyGUID = k.CompanyGUID ORDER BY d.Id) d
    LEFT JOIN dbo.T015User a ON a.UserGUID = d.AssignedUserGUID AND a.IsDeleted = 0
    WHERE k.CompanyGUID = @CompanyGUID;
END
GO

CREATE OR ALTER PROCEDURE dbo.s1066DissocierCabinet
    @UserId      INT,
    @CompanyGUID UNIQUEIDENTIFIER,
    @ErrorCode   INT OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    SET @ErrorCode = 0;

    IF NOT EXISTS (SELECT 1 FROM dbo.T015User u
                   WHERE u.Id = @UserId AND u.CompanyGUID = @CompanyGUID AND u.IsDeleted = 0 AND u.IsActive = 1
                     AND u.IsAdmin = 1 AND ISNULL(u.isAccountant, 0) = 0)
    BEGIN SET @ErrorCode = 2; RETURN; END

    BEGIN TRANSACTION;
    DECLARE @comptable UNIQUEIDENTIFIER, @cabId INT = 0;
    SELECT @comptable = ComptableGUID FROM dbo.T010Company WITH (UPDLOCK, HOLDLOCK) WHERE CompanyGUID = @CompanyGUID;
    IF @comptable IS NULL BEGIN SET @ErrorCode = 5; COMMIT TRANSACTION; RETURN; END

    SELECT TOP 1 @cabId = m.CabinetId FROM dbo.T332CabinetMembre m
    JOIN dbo.T331Cabinet c ON c.Id = m.CabinetId AND c.IsDeleted = 0
    WHERE m.UserGUID = @comptable AND m.IsActive = 1 ORDER BY m.Id;

    INSERT INTO dbo.T346CabinetClientRetire (CabinetId, CompanyGUID, ComptableGUID) VALUES (@cabId, @CompanyGUID, @comptable);
    UPDATE dbo.T010Company SET ComptableGUID = NULL WHERE CompanyGUID = @CompanyGUID;

    -- un employé voit un dossier par son affectation, sans égard au comptable (fCabinetDossiers)
    UPDATE dbo.T334CabinetDossier SET AssignedUserGUID = NULL, EquipeId = NULL WHERE CompanyGUID = @CompanyGUID;

    -- le cabinet choisi dans « Mon cabinet » ; la répartition « qui fait quoi » reste
    UPDATE dbo.T323MonCabinet SET Etat = JSON_MODIFY(Etat, '$.cabinet', NULL)
    WHERE CompanyGUID = @CompanyGUID AND ISJSON(Etat) = 1;
    COMMIT TRANSACTION;
END
GO
