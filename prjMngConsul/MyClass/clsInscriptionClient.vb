Imports System.Configuration
Imports System.Data
Imports System.Data.SqlClient
Imports System.Web

''' <summary>
''' Inscription d'un client par son cabinet (T426) : ce qui suit le paiement. Appelé par
''' le webhook Stripe et par la page de retour ; s1053 ne change l'état qu'une fois, donc
''' un seul courriel d'invitation part, quel que soit celui des deux qui arrive d'abord.
''' </summary>
Public Class clsInscriptionClient

    ''' <summary>Clés de la metadata Stripe, en plus de MngConsul_UserId (le client).</summary>
    Public Const CleInscription As String = "MngConsul_InscriptionId"
    Public Const ClePayeur As String = "MngConsul_PayeurUserId"

    ''' <summary>Nombre lu dans la metadata Stripe, 0 si absent.</summary>
    Public Shared Function Lire(metadata As Dictionary(Of String, String), cle As String) As Integer
        Dim v As String = Nothing, n As Integer = 0
        If metadata IsNot Nothing AndAlso metadata.TryGetValue(cle, v) Then Integer.TryParse(v, n)
        Return n
    End Function

    ''' <summary>
    ''' Paiement confirmé : rattache la compagnie au cabinet et invite le client (une fois).
    ''' Rend la ligne de l'inscription, ou Nothing si elle n'existe pas pour ce payeur.
    ''' </summary>
    Public Shared Function Confirmer(inscriptionId As Integer, payeurId As Integer) As DataRow
        Dim r As DataRow = Ligne("s1053ConfirmerInscriptionClient",
                                 New SqlParameter("@Id", inscriptionId), New SqlParameter("@PayeurUserId", payeurId))
        ' Un échec d'envoi ne doit pas faire rejouer l'événement Stripe : la page permet de renvoyer.
        If r IsNot Nothing AndAlso CBool(r("Change")) Then
            Try
                Inviter(r)
            Catch ex As Exception
                System.Diagnostics.Debug.WriteLine("Invitation du client non envoyée : " & ex.Message)
            End Try
        End If
        Return r
    End Function

    ''' <summary>Nouveau lien d'invitation ; "" si le compte est déjà actif ou hors du cabinet, sinon le courriel.</summary>
    Public Shared Function Renvoyer(userEmail As String, inscriptionId As Integer) As String
        Dim r As DataRow = Ligne("s1054RenvoyerInvitationClient",
                                 New SqlParameter("@UserId", userEmail), New SqlParameter("@Id", inscriptionId))
        If r Is Nothing Then Return ""
        Inviter(r)
        Return r("Email").ToString()
    End Function

    Private Shared Sub Inviter(r As DataRow)
        Dim lang As String = r("Langue").ToString()
        Dim T = Function(fr As String, en As String, es As String) If(lang = "en", en, If(lang = "es", es, fr))
        Dim cabinet As String = r("CabinetNom").ToString()
        Dim entreprise As String = r("Entreprise").ToString()
        Dim prenom As String = If(IsDBNull(r("FirstName")), "", r("FirstName").ToString().Trim())
        Dim lien As String = HttpContext.Current.Request.Url.GetLeftPart(UriPartial.Authority) &
            VirtualPathUtility.ToAbsolute("~/wbfCabInvitation.aspx") & "?token=" & r("Token").ToString() & "&lang=" & lang

        Dim titre As String = T("Votre compte est prêt", "Your account is ready", "Su cuenta está lista")
        Dim paragraphes As New List(Of String) From {
            String.Format(T("Votre cabinet comptable, {0}, a inscrit {1} à 60secondes.",
                            "Your accounting firm, {0}, has registered {1} with 60secondes.",
                            "Su despacho contable, {0}, inscribió a {1} en 60secondes."), cabinet, entreprise),
            T("L'abonnement est payé par votre cabinet : vous n'avez rien à payer. Il reste à choisir votre mot de passe.",
              "Your firm pays for the subscription: you have nothing to pay. All that is left is to choose your password.",
              "Su despacho paga la suscripción: usted no tiene nada que pagar. Solo falta elegir su contraseña.")}
        Dim html As String = clsCourrielModele.Construire(lang, titre, titre,
            If(prenom = "", T("Bonjour,", "Hello,", "Hola:"), String.Format(T("Bonjour {0},", "Hello {0},", "Hola {0}:"), prenom)),
            paragraphes, T("Choisir mon mot de passe", "Choose my password", "Elegir mi contraseña"), lien,
            T("Ce lien est valide 7 jours.", "This link is valid for 7 days.", "Este enlace es válido durante 7 días."), "")

        Using cn As New SqlConnection(ConfigurationManager.AppSettings("ConnectionStringMail"))
            Using cmd As New SqlCommand("s0610InsertOutboundMail", cn) With {.CommandType = CommandType.StoredProcedure}
                cmd.Parameters.AddWithValue("@To", r("Email").ToString())
                cmd.Parameters.AddWithValue("@Subject", T("Votre compte 60secondes est prêt", "Your 60secondes account is ready", "Su cuenta 60secondes está lista"))
                cmd.Parameters.AddWithValue("@HTMLBody", html)
                cmd.Parameters.AddWithValue("@TextBody", DBNull.Value)
                cn.Open()
                cmd.ExecuteNonQuery()
            End Using
        End Using
    End Sub

    Private Shared Function Ligne(proc As String, ParamArray params() As SqlParameter) As DataRow
        Using cn As New SqlConnection(ConfigurationManager.AppSettings("ConnectionString"))
            Using cmd As New SqlCommand(proc, cn) With {.CommandType = CommandType.StoredProcedure}
                cmd.Parameters.AddRange(params)
                Using da As New SqlDataAdapter(cmd)
                    Dim ds As New DataSet()
                    da.Fill(ds)
                    If ds.Tables.Count > 0 AndAlso ds.Tables(0).Rows.Count > 0 Then Return ds.Tables(0).Rows(0)
                End Using
            End Using
        End Using
        Return Nothing
    End Function

End Class
