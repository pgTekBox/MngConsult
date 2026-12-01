Imports System.Data
Imports System.Data.SqlClient
Imports System.Text

''' <summary>
''' Page publique ouverte par le courriel d'invitation d'un cabinet (T428, ?i=jeton) : qui
''' invite, et le choix du forfait. Chaque forfait mène à wbfRegister avec le jeton ; la
''' suite (courriel de validation, paiement Stripe) est le tunnel habituel.
''' </summary>
Public Class wbfInvitationClient
    Inherits clsData

    Private Function T(fr As String, en As String, es As String) As String
        Return clsInvitationClient.Dire(CurrentLang, fr, en, es)
    End Function

    Private Function E(o As Object) As String
        If o Is Nothing OrElse o Is DBNull.Value Then Return ""
        Return Server.HtmlEncode(o.ToString())
    End Function

    Private Function Jeton() As String
        Dim g As Guid
        Return If(Guid.TryParse(If(Request.QueryString("i"), ""), g), g.ToString(), "")
    End Function

    Protected Function LiensLangues() As String
        Dim sb As New StringBuilder()
        For Each lg As String In New String() {"fr", "en", "es"}
            sb.Append("<a href=""wbfInvitationClient.aspx?i=").Append(Jeton()).Append("&amp;lang=").Append(lg).Append(""" lang=""").Append(lg).Append("""")
            If lg = CurrentLang Then sb.Append(" class=""on"" aria-current=""true""")
            sb.Append(">").Append(lg.ToUpperInvariant()).Append("</a>")
        Next
        Return sb.ToString()
    End Function

    Protected Function Corps() As String
        Dim r As DataRow = clsInvitationClient.Lire(Jeton())
        Dim sb As New StringBuilder()
        If r Is Nothing Then
            sb.Append("<div class=""carte""><h1>").Append(T("Invitation non valide", "Invalid invitation", "Invitación no válida")).Append("</h1><p>")
            sb.Append(T("Cette invitation est expirée, annulée ou déjà utilisée. Si vous êtes déjà inscrit, connectez-vous ; sinon, demandez à votre cabinet de vous la renvoyer.",
                        "This invitation is expired, cancelled or already used. If you have already signed up, sign in; otherwise, ask your firm to resend it.",
                        "Esta invitación caducó, fue anulada o ya se utilizó. Si ya se inscribió, inicie sesión; si no, pida a su despacho que se la reenvíe."))
            sb.Append("</p><a class=""btn"" style=""max-width:260px"" href=""wbfLogin.aspx?lang=").Append(CurrentLang).Append(""">").Append(T("Se connecter", "Sign in", "Iniciar sesión")).Append("</a></div>")
            Return sb.ToString()
        End If

        Dim cabinet As String = E(r("CabinetNom"))
        sb.Append("<div class=""carte""><h1>").Append(String.Format(T("{0} vous invite sur 60secondes", "{0} invites you to 60secondes", "{0} le invita a 60secondes"), cabinet)).Append("</h1><p>")
        sb.Append(T("Choisissez votre forfait, créez votre compte, puis payez votre abonnement. Votre entreprise sera alors associée à votre cabinet, qui aura accès à ses données pour tenir votre comptabilité.",
                    "Choose your plan, create your account, then pay for your subscription. Your business will then be linked to your firm, which will have access to its data to do your accounting.",
                    "Elija su plan, cree su cuenta y pague su suscripción. Su empresa quedará asociada a su despacho, que tendrá acceso a sus datos para llevar su contabilidad."))
        sb.Append("</p><div class=""qui"">")
        Dim infos As New List(Of String)
        For Each col As String In New String() {"ParNom", "CabinetCourriel", "CabinetTelephone", "CabinetVille"}
            If E(r(col)) <> "" Then infos.Add(E(r(col)))
        Next
        sb.Append(String.Join(" · ", infos)).Append("</div></div>")

        sb.Append("<h2>").Append(T("Choisissez votre forfait", "Choose your plan", "Elija su plan")).Append("</h2><div class=""plans"">")
        Dim p As New Collection
        p.Add(New SqlParameter("@Lang", CurrentLang))
        Dim ds As DataSet = ExecuteSQLds("s0630GetPlansForLanding", p)
        If ds IsNot Nothing AndAlso ds.Tables.Count > 0 Then
            For Each l As DataRow In ds.Tables(0).Rows
                Dim code As String = l("Code").ToString()
                Dim plan As DataRow = clsAbonnementResume.LirePlan(Me, code, CurrentLang)
                If plan Is Nothing Then Continue For
                sb.Append("<div class=""plan""><b>").Append(E(plan("Name"))).Append("</b><span class=""prix"">").Append(E(clsAbonnementResume.PrixParPeriode(plan, CurrentLang))).Append("</span>")
                Dim essai As Integer = clsAbonnementResume.JoursEssai(plan)
                If essai > 0 Then sb.Append("<small>").Append(String.Format(T("{0} jours d'essai gratuit", "{0}-day free trial", "{0} días de prueba gratis"), essai)).Append("</small>")
                sb.Append("<ul>")
                For Each f As String In E(plan("Features")).Split({vbCr, vbLf}, StringSplitOptions.RemoveEmptyEntries)
                    If f.Trim() <> "" Then sb.Append("<li>").Append(f.Trim()).Append("</li>")
                Next
                sb.Append("</ul><a class=""btn"" href=""wbfRegister.aspx?ab=").Append(Server.UrlEncode(code)).Append("&amp;i=").Append(Jeton()).Append("&amp;lang=").Append(CurrentLang).Append(""">")
                sb.Append(T("Choisir ce forfait", "Choose this plan", "Elegir este plan")).Append("</a></div>")
            Next
        End If
        sb.Append("</div><p class=""note"">").Append(T("Prix avant taxes. Vous ne payez qu'après avoir créé votre compte et validé votre courriel.",
                                                       "Prices before tax. You only pay after creating your account and validating your email.",
                                                       "Precios antes de impuestos. Solo paga después de crear su cuenta y validar su correo.")).Append("</p>")
        Return sb.ToString()
    End Function

End Class
