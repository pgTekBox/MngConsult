Imports System.Data
Imports System.Data.SqlClient
Imports System.Security.Cryptography

''' <summary>
''' T509 : retour de 60secPaie sans redemander la connexion. Le lien « Retour à 60Sec » de la
''' paie passe par sa page VersErp.aspx, qui crée un jeton à usage unique (60 s) et redirige
''' ici avec ?t=jeton. On le consomme (s1134ConsommerJetonErp : une seule fois, avant expiration,
''' compte actif) et on ouvre la session avec les mêmes clés et le même aiguillage que wbfLogin :
''' comptable → son portail (« Ma journée »), sinon le tableau de bord de sa compagnie.
''' Déjà connecté avec le même courriel : la session en cours est gardée telle quelle.
''' Jeton absent, utilisé ou expiré : page de connexion.
''' </summary>
Public Class wbfDepuisPaie
    Inherits clsData

    Private Sub Page_Load(sender As Object, e As EventArgs) Handles Me.Load
        Response.Cache.SetCacheability(HttpCacheability.NoCache)
        Response.Cache.SetNoStore()
        Response.AddHeader("Referrer-Policy", "no-referrer")

        Dim jeton As String = If(Request.QueryString("t"), "").Trim()
        If jeton.Length < 40 OrElse jeton.Length > 64 OrElse
           Not jeton.All(Function(c) Char.IsLetterOrDigit(c) OrElse c = "-"c OrElse c = "_"c) Then
            Aller(If(isAuthenticated, "~/Default.aspx", "~/wbfLogin.aspx"))
            Return
        End If

        Dim empreinte As Byte()
        Using sha As SHA256 = SHA256.Create()
            empreinte = sha.ComputeHash(Text.Encoding.ASCII.GetBytes(jeton))
        End Using

        Dim r As DataRow = Nothing
        Try
            Dim p As New Collection
            p.Add(New SqlParameter("@JetonHash", SqlDbType.VarBinary, 32) With {.Value = empreinte})
            Dim ds As DataSet = ExecuteSQLds("s1134ConsommerJetonErp", p)
            If ds IsNot Nothing AndAlso ds.Tables.Count > 0 AndAlso ds.Tables(0).Rows.Count > 0 Then r = ds.Tables(0).Rows(0)
        Catch
            r = Nothing
        End Try

        If r Is Nothing Then
            Aller(If(isAuthenticated, "~/Default.aspx", "~/wbfLogin.aspx"))
            Return
        End If

        Dim courriel As String = Convert.ToString(r("Email")).Trim()
        Dim langue As String = If(IsDBNull(r("Lang")), "", Convert.ToString(r("Lang")))

        ' Déjà connecté avec ce compte : on garde la session (compagnie ou portail en cours).
        If isAuthenticated AndAlso String.Equals(UserEmail, courriel, StringComparison.OrdinalIgnoreCase) Then
            Aller("~/Default.aspx" & If(langue <> "", "?lang=" & langue, ""))
            Return
        End If

        ' Nouvelle session, comme wbfLogin (la langue de la paie est reprise).
        Session.Clear()
        If langue = "fr" OrElse langue = "en" OrElse langue = "es" Then Session("Lang") = langue
        UserId = CInt(r("UserId"))
        UserEmail = courriel
        MettreAJourDerniereConnexion(UserId)

        If CBool(r("EstMembreCabinet")) Then
            Company = Guid.Empty
            EnPortailComptable = True
            Aller("~/wbfCabJournee.aspx")
            Return
        End If

        Company = If(IsDBNull(r("CompanyGUID")), Guid.Empty, CType(r("CompanyGUID"), Guid))
        If CBool(r("IsAccountant")) Then
            EnPortailComptable = True
            Aller("~/wbfCabJournee.aspx")
            Return
        End If
        Aller("~/Default.aspx")
    End Sub

    Private Sub Aller(url As String)
        Response.Redirect(url, False)
        Context.ApplicationInstance.CompleteRequest()
    End Sub

    Private Sub MettreAJourDerniereConnexion(id As Integer)
        Try
            Dim p As New Collection
            p.Add(New SqlParameter("@UserId", id))
            ExecuteSQL("s0201UpdateLastLogin", p)
        Catch
            ' Non bloquant, comme dans wbfLogin.
        End Try
    End Sub

End Class
