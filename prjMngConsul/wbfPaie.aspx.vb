Imports System.Data
Imports System.Data.SqlClient
Imports System.Security.Cryptography

''' <summary>
''' T507 : connexion unique vers 60secPaie. Crée un jeton aléatoire à usage unique (60 s)
''' pour l'usager connecté (s1131CreerJetonPaie, seule l'empreinte SHA-256 est gardée),
''' puis redirige vers {adresse de la paie}Sso.aspx?t=jeton. La paie consomme le jeton
''' (s1132ConsommerJetonPaie) et ouvre la session du même courriel sans mot de passe.
''' Hors du portail, la compagnie courante est transmise : la paie s'ouvre dessus.
''' </summary>
Public Class wbfPaie
    Inherits clsData

    Private Sub Page_Load(sender As Object, e As EventArgs) Handles Me.Load
        Response.Cache.SetCacheability(HttpCacheability.NoCache)
        Response.Cache.SetNoStore()

        Dim adresse As String = clsAdressePaie.Lire()
        If adresse = "" Then
            Response.Redirect("~/Default.aspx", True)
            Return
        End If

        ' Pas connecté à l'ERP : la paie demandera ses identifiants, comme avant.
        If Not isAuthenticated OrElse String.IsNullOrEmpty(UserEmail) Then
            Response.Redirect(adresse, True)
            Return
        End If

        Dim octets(31) As Byte
        Using rng As RandomNumberGenerator = RandomNumberGenerator.Create()
            rng.GetBytes(octets)
        End Using
        Dim jeton As String = Convert.ToBase64String(octets).TrimEnd("="c).Replace("+"c, "-"c).Replace("/"c, "_"c)
        Dim empreinte As Byte()
        Using sha As SHA256 = SHA256.Create()
            empreinte = sha.ComputeHash(Text.Encoding.ASCII.GetBytes(jeton))
        End Using

        Dim cree As Boolean = False
        Try
            Dim p As New Collection
            p.Add(New SqlParameter("@JetonHash", SqlDbType.VarBinary, 32) With {.Value = empreinte})
            p.Add(New SqlParameter("@Email", UserEmail))
            p.Add(New SqlParameter("@CompanyGUID", If(EnPortailComptable OrElse Company = Guid.Empty, CObj(DBNull.Value), CObj(Company))))
            p.Add(New SqlParameter("@Lang", CurrentLang))
            Dim ds As DataSet = ExecuteSQLds("s1131CreerJetonPaie", p)
            cree = ds IsNot Nothing AndAlso ds.Tables.Count > 0 AndAlso ds.Tables(0).Rows.Count > 0 AndAlso CBool(ds.Tables(0).Rows(0)("Cree"))
        Catch
            cree = False
        End Try

        ' Jeton refusé (compte inactif) ou erreur : on ouvre la paie sur sa page de connexion.
        If Not cree Then
            Response.Redirect(adresse, True)
            Return
        End If
        Response.Redirect(adresse & "Sso.aspx?t=" & jeton, True)
    End Sub

End Class
