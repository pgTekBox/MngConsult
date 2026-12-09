<%@ WebHandler Language="VB" Class="ReponseFournisseurHandler" %>

Imports System
Imports System.Web
Imports System.Data
Imports System.Data.SqlClient
Imports System.Configuration

' (T490) Page PUBLIQUE de réponse du fournisseur au courriel de paiement :
' « Voulez-vous être payé par l'entremise de Stripe ? ».
'   GET  ?t=<jeton>&r=oui|non&l=fr|en|es : page de confirmation (rien n'est enregistré :
'        les antivirus de messagerie ouvrent les liens des courriels tout seuls).
'   POST t, r : enregistre la réponse (s1114SetReponseFournisseur) et remercie.
' Le jeton (GUID aléatoire, un par envoi) est la seule clé : aucune donnée de la facture
' n'est exposée au-delà du numéro, du nom du fournisseur et de la compagnie.
Public Class ReponseFournisseurHandler
    Implements IHttpHandler

    Private _l As String = "fr"

    Private Function T(fr As String, en As String, es As String) As String
        Return If(_l = "en", en, If(_l = "es", es, fr))
    End Function

    Public Sub ProcessRequest(ByVal ctx As HttpContext) Implements IHttpHandler.ProcessRequest
        Dim l As String = If(ctx.Request("l"), "").ToLowerInvariant()
        If l = "en" OrElse l = "es" Then _l = l
        ctx.Response.ContentType = "text/html"
        ctx.Response.Charset = "utf-8"
        ctx.Response.Cache.SetCacheability(HttpCacheability.NoCache)
        ctx.Response.AddHeader("X-Robots-Tag", "noindex")

        Dim jeton As Guid
        If Not Guid.TryParse(If(ctx.Request("t"), ""), jeton) Then
            Ecrire(ctx, T("Lien invalide", "Invalid link", "Enlace no válido"), "<p>" & H(T("Ce lien de réponse n'est pas valide.", "This reply link is not valid.", "Este enlace de respuesta no es válido.")) & "</p>")
            Return
        End If

        Dim info As DataRow = Lire(jeton)
        If info Is Nothing Then
            Ecrire(ctx, T("Lien expiré", "Expired link", "Enlace caducado"), "<p>" & H(T("Ce lien de réponse n'existe plus.", "This reply link no longer exists.", "Este enlace de respuesta ya no existe.")) & "</p>")
            Return
        End If
        Dim numero As String = Convert.ToString(info("Numero"))
        Dim compagnie As String = Convert.ToString(info("Compagnie"))
        Dim fournisseur As String = Convert.ToString(info("Fournisseur"))

        Dim r As String = If(ctx.Request("r"), "").ToLowerInvariant()
        If ctx.Request.HttpMethod.ToUpperInvariant() = "POST" AndAlso (r = "oui" OrElse r = "non") Then
            Enregistrer(jeton, r.ToUpperInvariant(), ctx.Request.UserHostAddress)
            Dim msg As String = If(r = "oui",
                T("Merci ! Vous avez choisi d'être payé par l'entremise de Stripe. {0} communiquera avec vous pour finaliser le paiement de la facture {1}.",
                  "Thank you! You chose to be paid through Stripe. {0} will contact you to complete the payment of invoice {1}.",
                  "¡Gracias! Eligió recibir el pago a través de Stripe. {0} se comunicará con usted para completar el pago de la factura {1}."),
                T("Merci ! Votre réponse est notée : {0} vous paiera la facture {1} par un autre moyen.",
                  "Thank you! Your answer is recorded: {0} will pay invoice {1} by another method.",
                  "¡Gracias! Su respuesta quedó registrada: {0} le pagará la factura {1} por otro medio."))
            Ecrire(ctx, T("Réponse enregistrée", "Answer recorded", "Respuesta registrada"),
                   "<div class=""ok"">✓</div><p>" & H(String.Format(msg, compagnie, numero)) & "</p><p class=""petit"">" &
                   H(T("Vous pouvez fermer cette page. Pour changer d'avis, rouvrez le lien du courriel.", "You can close this page. To change your mind, open the email link again.", "Puede cerrar esta página. Para cambiar de opinión, vuelva a abrir el enlace del correo.")) & "</p>")
            Return
        End If

        ' Page de confirmation : deux boutons qui envoient la réponse (POST)
        Dim deja As String = ""
        If Not IsDBNull(info("Reponse")) Then
            deja = "<p class=""petit"">" & H(String.Format(T("Réponse déjà donnée : {0}. Vous pouvez la changer ci-dessous.", "Answer already given: {0}. You can change it below.", "Respuesta ya dada: {0}. Puede cambiarla abajo."),
                If(Convert.ToString(info("Reponse")) = "OUI", T("Oui, par Stripe", "Yes, through Stripe", "Sí, por Stripe"), T("Non, un autre moyen", "No, another method", "No, otro medio")))) & "</p>"
        End If
        Dim formulaire As String =
            "<form method=""post"" action=""ReponseFournisseur.ashx"">" &
            "<input type=""hidden"" name=""t"" value=""" & jeton.ToString() & """><input type=""hidden"" name=""l"" value=""" & _l & """>" &
            "<button type=""submit"" name=""r"" value=""oui"" class=""b oui" & If(r = "oui", " choisi", "") & """>" & H(T("Oui, payez-moi par Stripe", "Yes, pay me through Stripe", "Sí, páguenme por Stripe")) & "</button>" &
            "<button type=""submit"" name=""r"" value=""non"" class=""b non" & If(r = "non", " choisi", "") & """>" & H(T("Non, un autre moyen", "No, another method", "No, otro medio")) & "</button>" &
            "</form>"
        Ecrire(ctx, T("Votre préférence de paiement", "Your payment preference", "Su preferencia de pago"),
               "<p>" & H(String.Format(T("Bonjour {0},", "Hello {0},", "Hola {0}:"), fournisseur)) & "</p>" &
               "<p>" & H(String.Format(T("{0} souhaite savoir si vous voulez être payé par l'entremise de Stripe pour votre facture {1}.",
                                         "{0} would like to know whether you want to be paid through Stripe for your invoice {1}.",
                                         "{0} desea saber si quiere recibir el pago a través de Stripe por su factura {1}."), compagnie, numero)) & "</p>" &
               "<p class=""q"">" & H(T("Confirmez votre choix :", "Confirm your choice:", "Confirme su elección:")) & "</p>" & formulaire & deja)
    End Sub

    Private Shared Function H(s As String) As String
        Return HttpUtility.HtmlEncode(s)
    End Function

    Private Sub Ecrire(ctx As HttpContext, titre As String, corps As String)
        ctx.Response.Write("<!DOCTYPE html><html lang=""" & _l & """><head><meta charset=""utf-8""><meta name=""viewport"" content=""width=device-width,initial-scale=1"">" &
            "<meta name=""robots"" content=""noindex""><title>" & H(titre) & "</title><style>" &
            "body{margin:0;background:#F2F5F9;font-family:Segoe UI,Arial,sans-serif;color:#0E1F3D}" &
            ".c{max-width:520px;margin:40px auto;background:#fff;border:1px solid #E3E9F1;border-radius:16px;overflow:hidden}" &
            ".h{background:#1B4F9C;color:#fff;padding:16px 24px;font-size:19px;font-weight:800}.x{padding:18px 24px 22px;font-size:15px;line-height:1.5}" &
            ".q{font-weight:700;margin-top:16px}form{display:flex;flex-wrap:wrap;gap:10px;margin-top:6px}" &
            ".b{font:inherit;font-weight:800;border-radius:999px;padding:11px 22px;cursor:pointer}.oui{background:#635BFF;color:#fff;border:0}" &
            ".non{background:#fff;color:#3C2A8F;border:1px solid #C9BEF7}.choisi{box-shadow:0 0 0 3px #C9BEF7}" &
            ".petit{font-size:13px;color:#5B6B86}.ok{font-size:40px;color:#16A34A;font-weight:800}" &
            "</style></head><body><div class=""c""><div class=""h"">" & H(titre) & "</div><div class=""x"">" & corps & "</div></div></body></html>")
    End Sub

    Private Shared Function Lire(jeton As Guid) As DataRow
        Using conn As New SqlConnection(ConfigurationManager.AppSettings("ConnectionString"))
            Using cmd As New SqlCommand("s1113GetCourrielFournisseur", conn) With {.CommandType = CommandType.StoredProcedure}
                cmd.Parameters.Add(New SqlParameter("@Jeton", jeton))
                Dim dt As New DataTable()
                Using da As New SqlDataAdapter(cmd) : da.Fill(dt) : End Using
                If dt.Rows.Count = 0 Then Return Nothing
                Return dt.Rows(0)
            End Using
        End Using
    End Function

    Private Shared Sub Enregistrer(jeton As Guid, reponse As String, ip As String)
        Using conn As New SqlConnection(ConfigurationManager.AppSettings("ConnectionString"))
            Using cmd As New SqlCommand("s1114SetReponseFournisseur", conn) With {.CommandType = CommandType.StoredProcedure}
                cmd.Parameters.Add(New SqlParameter("@Jeton", jeton))
                cmd.Parameters.Add(New SqlParameter("@Reponse", reponse))
                cmd.Parameters.Add(New SqlParameter("@IP", If(ip, CObj(DBNull.Value))))
                conn.Open()
                cmd.ExecuteNonQuery()
            End Using
        End Using
    End Sub

    Public ReadOnly Property IsReusable() As Boolean Implements IHttpHandler.IsReusable
        Get
            Return False
        End Get
    End Property
End Class
