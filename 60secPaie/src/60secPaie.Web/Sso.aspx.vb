Imports System.Security.Cryptography
Imports System.Web.Security

''' <summary>
''' Connexion unique depuis 60Sec (script T507 de MngConsul). Le menu « Paie (60secPaie) » du
''' portail comptable passe par wbfPaie.aspx de l'ERP, qui crée un jeton aléatoire à usage unique
''' valable 60 secondes et redirige ici avec ?t=jeton. On consomme le jeton (dbo.s1132ConsommerJetonPaie :
''' une seule fois, avant expiration ; la base n'en garde que l'empreinte SHA-256), puis on ouvre la
''' session du même courriel, avec les mêmes contrôles qu'une connexion par mot de passe : compte actif
''' et au moins une compagnie accessible. La compagnie transmise par l'ERP n'est qu'une préférence :
''' Contexte.CompanyGuid la revalide contre les compagnies accessibles à chaque requête.
''' Jeton absent, déjà utilisé ou expiré : page de connexion habituelle.
''' </summary>
Public Class PageSso
    Inherits System.Web.UI.Page

    Private Sub Page_Load(sender As Object, e As EventArgs) Handles Me.Load
        Response.Cache.SetCacheability(HttpCacheability.NoCache)
        Response.Cache.SetNoStore()
        Response.AddHeader("Referrer-Policy", "no-referrer")

        Dim jeton = If(Request.QueryString("t"), "").Trim()
        If jeton.Length < 40 OrElse jeton.Length > 64 OrElse Not jeton.All(Function(c) Char.IsLetterOrDigit(c) OrElse c = "-"c OrElse c = "_"c) Then
            Response.Redirect("~/Login.aspx", True)
            Return
        End If

        Dim empreinte As Byte()
        Using sha = SHA256.Create()
            empreinte = sha.ComputeHash(Text.Encoding.ASCII.GetBytes(jeton))
        End Using

        Dim r = Db.Ligne("dbo.s1132ConsommerJetonPaie", Db.P("@JetonHash", empreinte))
        Dim courriel = If(r Is Nothing, "", r.Txt("Email").Trim().ToLowerInvariant())
        If courriel.Length = 0 OrElse ServiceConnexion.CompteActif(courriel) Is Nothing OrElse ServiceConnexion.CompagniesDe(courriel).Rows.Count = 0 Then
            Response.Redirect("~/Login.aspx", True)
            Return
        End If

        ' Comme Login.aspx : nouvelle session, la langue suit celle de l'ERP.
        Dim langue = r.Txt("Lang")
        If langue.Length = 0 Then langue = I18n.Langue
        Session.Clear()
        I18n.Langue = langue
        If Not IsDBNull(r("CompanyGUID")) Then Session("Company") = DirectCast(r("CompanyGUID"), Guid)
        FormsAuthentication.SetAuthCookie(courriel, False)
        Response.Redirect("~/Default.aspx", True)
    End Sub

End Class
