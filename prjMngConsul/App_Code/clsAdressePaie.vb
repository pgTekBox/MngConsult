Imports System.Data
Imports System.Data.SqlClient

''' <summary>
''' T506 : adresse de 60secPaie, terminée par « / ». L'appSetting « UrlPaie » du Web.config
''' (développement : http://localhost:50960/) prime sur le paramètre global URL_PAIE
''' (s0000GetParameter, modifiable dans l'admin). Rend "" si aucune adresse http(s) valide.
''' </summary>
Public NotInheritable Class clsAdressePaie

    Private Sub New()
    End Sub

    Public Shared Function Lire() As String
        Dim url As String = Convert.ToString(System.Configuration.ConfigurationManager.AppSettings("UrlPaie")).Trim()
        If url = "" Then
            Try
                Using cn As New SqlConnection(System.Configuration.ConfigurationManager.AppSettings("ConnectionString"))
                    Using cmd As New SqlCommand("s0000GetParameter", cn)
                        cmd.CommandType = CommandType.StoredProcedure
                        cmd.Parameters.AddWithValue("@Parameter", "URL_PAIE")
                        cn.Open()
                        url = Convert.ToString(cmd.ExecuteScalar()).Trim()
                    End Using
                End Using
            Catch
                ' Le menu se dessine sur chaque page : une erreur ici ne doit pas le faire tomber.
                url = ""
            End Try
        End If
        If Not (url.StartsWith("https://", StringComparison.OrdinalIgnoreCase) OrElse
                url.StartsWith("http://", StringComparison.OrdinalIgnoreCase)) Then Return ""
        If Not url.EndsWith("/") Then url &= "/"
        Return url
    End Function

End Class
