Imports System.Web.Routing
Imports Microsoft.AspNet.FriendlyUrls

Public Module RouteConfig
    Sub RegisterRoutes(ByVal routes As RouteCollection)
        Dim settings As FriendlyUrlSettings = New FriendlyUrlSettings() With {
            .AutoRedirectMode = RedirectMode.Permanent
        }
        ' L'adresse publique de la page de reprise (le fichier reste Importation2.aspx) ;
        ' l'ancienne adresse /Importation2 y redirige (Importation2.Page_Load).
        routes.MapPageRoute("ImportationDonnees", "ImportationDonnees", "~/Importation2.aspx")
        routes.EnableFriendlyUrls(settings)
    End Sub
End Module
