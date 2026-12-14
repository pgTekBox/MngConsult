Imports System.Security.Cryptography

''' <summary>
''' « Retour à 60Sec » (script T509 de MngConsul). La session de 60Sec vit en mémoire et expire
''' après 20 minutes d'inactivité : pour ne pas redemander la connexion, on crée un jeton aléatoire
''' à usage unique valable 60 secondes (dbo.s1133CreerJetonErp, la base n'en garde que l'empreinte
''' SHA-256) et on redirige vers wbfDepuisPaie.aspx de 60Sec, qui ouvre la session du même courriel.
''' Sans jeton (compte inactif, erreur) : le tableau de bord de 60Sec, qui demandera la connexion.
''' </summary>
Public Class PageVersErp
    Inherits System.Web.UI.Page

    Private Sub Page_Load(sender As Object, e As EventArgs) Handles Me.Load
        Response.Cache.SetCacheability(HttpCacheability.NoCache)
        Response.Cache.SetNoStore()

        Dim erp = Contexte.AdresseErp
        If erp.Length = 0 Then
            Response.Redirect("~/Default.aspx", True)
            Return
        End If
        Dim langue = I18n.Langue
        Dim repli = erp & "Default.aspx?lang=" & langue     ' pas la racine : elle affiche la page de présentation

        Dim courriel = Contexte.Utilisateur
        If courriel.Length = 0 OrElse Contexte.Compte Is Nothing Then
            Response.Redirect(repli, True)
            Return
        End If

        Dim octets(31) As Byte
        Using rng = RandomNumberGenerator.Create()
            rng.GetBytes(octets)
        End Using
        Dim jeton = Convert.ToBase64String(octets).TrimEnd("="c).Replace("+"c, "-"c).Replace("/"c, "_"c)
        Dim empreinte As Byte()
        Using sha = SHA256.Create()
            empreinte = sha.ComputeHash(Text.Encoding.ASCII.GetBytes(jeton))
        End Using

        Dim cree = False
        Try
            Dim g = Contexte.CompanyGuid
            Dim r = Db.Ligne("dbo.s1133CreerJetonErp",
                             Db.P("@JetonHash", empreinte), Db.P("@Email", courriel),
                             Db.P("@CompanyGUID", If(g = Guid.Empty, CObj(DBNull.Value), CObj(g))), Db.P("@Lang", langue))
            cree = r IsNot Nothing AndAlso Convert.ToBoolean(r("Cree"))
        Catch
            cree = False
        End Try

        Response.Redirect(If(cree, erp & "wbfDepuisPaie.aspx?t=" & jeton, repli), True)
    End Sub

End Class
