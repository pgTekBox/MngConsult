Imports System.Web
Imports System.Web.SessionState

''' <summary>
''' PDF selon les modèles choisis dans les paramètres (T475), affiché en ligne :
'''   ?soumission=Id              la soumission, dans le modèle SOUM_MODELE de la compagnie
'''   ?apercu=CODE&amp;type=F|S       un aperçu du modèle CODE avec des données fictives
''' L'usager doit être authentifié ; la soumission doit appartenir à la compagnie de session (s1102).
''' </summary>
Public Class ModelePdfHandler
    Implements IHttpHandler, IRequiresSessionState

    Public ReadOnly Property IsReusable As Boolean Implements IHttpHandler.IsReusable
        Get
            Return False
        End Get
    End Property

    Public Sub ProcessRequest(context As HttpContext) Implements IHttpHandler.ProcessRequest
        Dim userId As Integer = 0
        Dim company As Guid = Guid.Empty
        Try
            If context.Session("UserId") IsNot Nothing Then userId = Convert.ToInt32(context.Session("UserId"))
            If context.Session("Company") IsNot Nothing Then company = CType(context.Session("Company"), Guid)
        Catch
        End Try
        If userId = 0 OrElse company = Guid.Empty Then
            context.Response.StatusCode = 403
            Return
        End If

        Dim pdf As Byte() = Nothing
        Dim nom As String = "document.pdf"

        Dim apercu As String = If(context.Request.QueryString("apercu"), "").Trim().ToUpperInvariant()
        If apercu <> "" Then
            If Array.IndexOf(InvoicePdfBuilder.MODELES, apercu) < 0 Then
                context.Response.StatusCode = 400
                Return
            End If
            Dim estSoumission As Boolean = String.Equals(context.Request.QueryString("type"), "S", StringComparison.OrdinalIgnoreCase)
            If String.Equals(context.Request.QueryString("format"), "png", StringComparison.OrdinalIgnoreCase) Then
                ' Vignette des paramètres : l'image de la 1re page (mise en cache une heure).
                Dim dpi As Integer = 48
                Integer.TryParse(context.Request.QueryString("dpi"), dpi)
                dpi = Math.Max(24, Math.Min(150, dpi))
                Dim png As Byte() = InvoicePdfBuilder.BuildApercuImage(apercu, estSoumission, dpi)
                context.Response.Cache.SetCacheability(HttpCacheability.Private)
                context.Response.Cache.SetMaxAge(TimeSpan.FromHours(1))
                context.Response.ContentType = "image/png"
                context.Response.BinaryWrite(png)
                Return
            End If
            pdf = InvoicePdfBuilder.BuildApercu(apercu, estSoumission)
            nom = "Apercu_" & apercu & ".pdf"
        Else
            Dim id As Integer
            If Not Integer.TryParse(context.Request.QueryString("soumission"), id) OrElse id <= 0 Then
                context.Response.StatusCode = 400
                Return
            End If
            Dim numero As String = ""
            Dim enImage As Boolean = String.Equals(context.Request.QueryString("format"), "png", StringComparison.OrdinalIgnoreCase)
            pdf = New clsGenerateInvoicePDF().BuildSoumissionPdf(company, id, numero, If(enImage, 96, 0))
            If pdf Is Nothing Then
                context.Response.StatusCode = 404
                Return
            End If
            If enImage Then
                context.Response.Cache.SetCacheability(HttpCacheability.NoCache)
                context.Response.ContentType = "image/png"
                context.Response.BinaryWrite(pdf)
                Return
            End If
            nom = "Soumission_" & If(numero = "", id.ToString(), numero) & ".pdf"
        End If

        context.Response.Cache.SetCacheability(HttpCacheability.NoCache)
        context.Response.ContentType = "application/pdf"
        context.Response.AppendHeader("Content-Disposition", "inline; filename=" & nom)
        context.Response.BinaryWrite(pdf)
    End Sub
End Class
