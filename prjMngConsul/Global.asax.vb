Imports System.Web.Optimization
Imports QuestPDF.Infrastructure

Public Class Global_asax
    Inherits HttpApplication

    Sub Application_Start(sender As Object, e As EventArgs)
        ' Se déclenche lorsque l'application est démarrée
        QuestPDF.Settings.License = LicenseType.Community
        RouteConfig.RegisterRoutes(RouteTable.Routes)
        BundleConfig.RegisterBundles(BundleTable.Bundles)
    End Sub

    ''' <summary>
    ''' « Se souvenir de moi » : si la session n'est pas authentifiée mais qu'un
    ''' cookie persistant valide est présent, restaure la session avant que les
    ''' pages ne redirigent vers le login. La Session est disponible ici.
    ''' </summary>
    Sub Application_AcquireRequestState(sender As Object, e As EventArgs)
        Dim ctx As System.Web.HttpContext = System.Web.HttpContext.Current
        If ctx Is Nothing OrElse ctx.Session Is Nothing Then Return

        ' Déjà connecté : vérifier la compagnie de session, puis rien d'autre à faire.
        Dim cur As Object = ctx.Session("UserId")
        If cur IsNot Nothing AndAlso Convert.ToInt32(cur) <> 0 Then
            ValiderCompagnie(ctx)
            Return
        End If

        ' Pas de cookie « souviens-toi de moi » : éviter tout accès BD inutile.
        If ctx.Request.Cookies(clsRememberMe.CookieName) Is Nothing Then Return

        clsRememberMe.TryRestore(ctx)
    End Sub

    ''' <summary>
    ''' La compagnie de session doit être une compagnie de l'utilisateur (s0210GetUserCompanies, par courriel).
    ''' Vérifié avant la page (l'en-tête le refaisait, mais après le chargement de la page) : sinon, comme
    ''' l'en-tête, un comptable passe au portail comptable, un autre utilisateur prend sa première compagnie.
    ''' La compagnie vérifiée est retenue en session : un seul appel BD par changement de compagnie.
    ''' </summary>
    Private Shared Sub ValiderCompagnie(ctx As System.Web.HttpContext)
        Try
            Dim s = ctx.Session
            If Not (TypeOf s("Company") Is Guid) Then Return
            Dim cie As Guid = CType(s("Company"), Guid)
            If cie = Guid.Empty Then Return
            Dim cle As String = cie.ToString().ToUpperInvariant()
            If String.Equals(TryCast(s("__CompagnieValidee"), String), cle) Then Return
            Dim courriel As String = TryCast(s("UserEmail"), String)
            If String.IsNullOrWhiteSpace(courriel) Then Return

            Dim permises As New List(Of Guid)
            Using cn As New SqlClient.SqlConnection(ConfigurationManager.AppSettings("ConnectionString"))
                cn.Open()
                ' L'accès, comme à l'entrée d'un dossier du portail comptable (s0211)
                Using cmd As New SqlClient.SqlCommand("dbo.s0211ValidateCompanyAccess", cn)
                    cmd.CommandType = Data.CommandType.StoredProcedure
                    cmd.Parameters.AddWithValue("@UserId", courriel)
                    cmd.Parameters.AddWithValue("@CompanyGUID", cie)
                    Dim acces As New SqlClient.SqlParameter("@HasAccess", Data.SqlDbType.Bit) With {.Direction = Data.ParameterDirection.Output}
                    cmd.Parameters.Add(acces)
                    cmd.ExecuteNonQuery()
                    If acces.Value IsNot Nothing AndAlso Not IsDBNull(acces.Value) AndAlso CBool(acces.Value) Then
                        s("__CompagnieValidee") = cle
                        Return
                    End If
                End Using
                ' Pas d'accès : la liste des compagnies de l'utilisateur, comme l'en-tête
                Using cmd As New SqlClient.SqlCommand("dbo.s0210GetUserCompanies", cn)
                    cmd.CommandType = Data.CommandType.StoredProcedure
                    cmd.Parameters.AddWithValue("@UserId", courriel)
                    Using rdr = cmd.ExecuteReader()
                        While rdr.Read()
                            If Not rdr.IsDBNull(rdr.GetOrdinal("CompanyGUID")) Then permises.Add(rdr.GetGuid(rdr.GetOrdinal("CompanyGUID")))
                        End While
                    End Using
                End Using
            End Using
            If permises.Count = 0 Then Return          ' comme l'en-tête : rien à imposer

            If permises.Contains(cie) Then
                s("__CompagnieValidee") = cle
            ElseIf TypeOf s("IsAccountant") Is Boolean AndAlso CBool(s("IsAccountant")) Then
                s("PortailComptable") = True
            Else
                s("Company") = permises(0)
                s("__CompagnieValidee") = permises(0).ToString().ToUpperInvariant()
            End If
        Catch
            ' En cas d'erreur, l'en-tête refait la vérification.
        End Try
    End Sub
End Class