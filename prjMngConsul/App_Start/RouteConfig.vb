Imports System.Web.Routing
Imports Microsoft.AspNet.FriendlyUrls

Public Module RouteConfig
    Sub RegisterRoutes(ByVal routes As RouteCollection)
        Dim settings As FriendlyUrlSettings = New FriendlyUrlSettings() With {
            .AutoRedirectMode = RedirectMode.Permanent
        }
        ' Anciennes adresses de la page de reprise (avant son renommage en ImportationDonnees.aspx) :
        ' elles l'ouvrent, et ImportationDonnees.Page_Load redirige vers /ImportationDonnees.
        routes.MapPageRoute("Importation2", "Importation2", "~/ImportationDonnees.aspx")
        routes.MapPageRoute("Importation2Aspx", "Importation2.aspx", "~/ImportationDonnees.aspx")
        ' Ancienne adresse de l'ancienne page d'importation (renommée ImportationsAncienne.aspx).
        routes.MapPageRoute("Importations", "Importations", "~/ImportationsAncienne.aspx")
        routes.MapPageRoute("ImportationsAspx", "Importations.aspx", "~/ImportationsAncienne.aspx")
        routes.EnableFriendlyUrls(settings)
    End Sub
End Module
