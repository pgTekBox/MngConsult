Imports System.Data
Imports System.Data.SqlClient
Imports System.Globalization
Imports System.Text.RegularExpressions

''' <summary>
''' « Inviter un client » du Portail comptable (T428, admin/solo) : le cabinet entre le
''' courriel du client, qui reçoit une invitation à s'inscrire et à payer lui-même son
''' abonnement. Au paiement, il devient un dossier du cabinet (clsInvitationClient).
''' À distinguer de « Inscrire un client » (T426), où c'est le cabinet qui paie.
''' </summary>
Public Class wbfCabInviterClient
    Inherits clsData

    Protected WithEvents litTitre As Literal
    Protected WithEvents litMsg As Literal
    Protected WithEvents litH1 As Literal
    Protected WithEvents litSous As Literal
    Protected WithEvents litEmail As Literal
    Protected WithEvents litNote As Literal
    Protected WithEvents litHListe As Literal
    Protected WithEvents txtEmail As TextBox
    Protected WithEvents btnInviter As Button
    Protected WithEvents pnlListe As Panel
    Protected WithEvents rptListe As Repeater

    Protected Sub Page_Load(sender As Object, e As EventArgs) Handles Me.Load
        If Not isAuthenticated OrElse Not IsAccountant Then
            Response.Redirect("~/Default.aspx") : Return
        End If
        Dim role As String = RoleCabinet()
        If role <> "admin" AndAlso role <> "solo" Then
            Response.Redirect("~/wbfCabJournee.aspx") : Return
        End If
        EnPortailComptable = True
        DirectCast(Master, SiteMaster).FondDePage = True
        Textes()
        If Not IsPostBack Then ChargerListe()
    End Sub

    Private Function RoleCabinet() As String
        Try
            Dim p As New Collection
            p.Add(New SqlParameter("@UserId", UserEmail))
            Dim ds As DataSet = ExecuteSQLds("s0919GetUserCabinet", p)
            If ds IsNot Nothing AndAlso ds.Tables.Count > 0 AndAlso ds.Tables(0).Rows.Count > 0 Then Return ds.Tables(0).Rows(0)("Role").ToString()
        Catch
        End Try
        Return ""
    End Function

    Public Function T(fr As String, en As String, es As String) As String
        Return clsInvitationClient.Dire(CurrentLang, fr, en, es)
    End Function

    Public Function Enc(o As Object) As String
        If o Is Nothing OrElse o Is DBNull.Value Then Return ""
        Return Server.HtmlEncode(o.ToString())
    End Function

    Private Sub Textes()
        Page.Title = T("Inviter un client", "Invite a client", "Invitar a un cliente")
        litTitre.Text = Page.Title
        litH1.Text = Page.Title
        litSous.Text = T("Entrez le courriel de votre client : il reçoit une invitation à 60secondes. Quand il l'accepte et que son abonnement est payé, il devient automatiquement un de vos dossiers. S'il a déjà un compte, il n'a qu'à accepter.",
                         "Enter your client's email: they receive an invitation to 60secondes. Once they accept it and their subscription is paid, they automatically become one of your files. If they already have an account, they only need to accept.",
                         "Indique el correo de su cliente: recibirá una invitación a 60secondes. Cuando la acepte y su suscripción esté pagada, pasará automáticamente a ser uno de sus expedientes. Si ya tiene una cuenta, solo debe aceptar.")
        litEmail.Text = T("Courriel du client", "Client's email", "Correo del cliente")
        litNote.Text = T("Le client choisit son forfait et paie lui-même. Pour payer à sa place, utilisez « Inscrire un client ».",
                         "The client chooses their plan and pays for it. To pay on their behalf, use &ldquo;Register a client&rdquo;.",
                         "El cliente elige su plan y lo paga. Para pagar en su lugar, use « Inscribir un cliente ».")
        btnInviter.Text = T("Envoyer l'invitation", "Send the invitation", "Enviar la invitación")
        litHListe.Text = T("Clients invités", "Invited clients", "Clientes invitados")
    End Sub

    Private Sub btnInviter_Click(sender As Object, e As EventArgs) Handles btnInviter.Click
        Dim courriel As String = txtEmail.Text.Trim().ToLowerInvariant()
        If courriel.Length > 200 OrElse Not Regex.IsMatch(courriel, "^[^\s@,;<>]+@[^\s@,;<>]+\.[^\s@,;<>]+$") Then
            Erreur(T("Le courriel n'est pas valide.", "The email is not valid.", "El correo no es válido."))
        Else
            Try
                Dim p As New Collection
                p.Add(New SqlParameter("@UserId", UserEmail))
                p.Add(New SqlParameter("@Email", courriel))
                p.Add(New SqlParameter("@Langue", CurrentLang))
                Dim oId As New SqlParameter("@NewId", SqlDbType.Int) With {.Direction = ParameterDirection.Output}
                Dim oErr As New SqlParameter("@ErrorCode", SqlDbType.Int) With {.Direction = ParameterDirection.Output}
                p.Add(oId) : p.Add(oErr)
                ExecuteSQL("s1057CreerInvitationClient", p)
                Select Case CInt(oErr.Value)
                    Case 0
                        txtEmail.Text = ""
                        Expedier(CInt(oId.Value), courriel)
                    Case 1 : Erreur(T("Ce courriel ne peut pas être invité : son compte n'est pas celui d'une entreprise sans comptable.",
                                      "This email cannot be invited: its account is not that of a business without an accountant.",
                                      "Este correo no se puede invitar: su cuenta no es la de una empresa sin contador."))
                    Case 5 : Erreur(T("Ce client est déjà associé à votre cabinet.", "This client is already linked to your firm.", "Este cliente ya está asociado a su despacho."))
                    Case 2 : Erreur(T("Seul un administrateur du cabinet peut inviter un client.", "Only a firm administrator can invite a client.", "Solo un administrador del despacho puede invitar a un cliente."))
                    Case 3 : Erreur(T("Limite de 100 invitations par jour atteinte. Réessayez demain.", "Limit of 100 invitations per day reached. Try again tomorrow.", "Límite de 100 invitaciones al día alcanzado. Inténtelo mañana."))
                    Case Else : Erreur(T("Ce client est déjà invité : voyez la liste ci-dessous.", "This client is already invited: see the list below.", "Este cliente ya está invitado: vea la lista de abajo."))
                End Select
            Catch ex As Exception
                System.Diagnostics.Debug.WriteLine("Invitation client : " & ex.Message)
                Erreur(T("L'invitation n'a pas pu être créée. Réessayez.", "The invitation could not be created. Please try again.", "No se pudo crear la invitación. Inténtelo de nuevo."))
            End Try
        End If
        ChargerListe()
    End Sub

    Private Sub Expedier(id As Integer, courriel As String)
        Dim ok As Boolean = False
        Try
            ok = clsInvitationClient.Inviter(id)
        Catch ex As Exception
            System.Diagnostics.Debug.WriteLine("Envoi invitation : " & ex.Message)
        End Try
        If ok Then
            litMsg.Text = "<div class=""msg ok"" role=""status"">" & String.Format(T("Invitation envoyée à {0}.", "Invitation sent to {0}.", "Invitación enviada a {0}."), Enc(courriel)) & "</div>"
        Else
            Erreur(T("L'invitation est enregistrée, mais le courriel n'a pas pu être envoyé. Utilisez « Renvoyer » dans 5 minutes.",
                     "The invitation is saved, but the email could not be sent. Use &ldquo;Resend&rdquo; in 5 minutes.",
                     "La invitación está guardada, pero no se pudo enviar el correo. Use « Reenviar » en 5 minutos."))
        End If
    End Sub

    Private Sub ChargerListe()
        Dim p As New Collection
        p.Add(New SqlParameter("@UserId", UserEmail))
        Dim ds As DataSet = ExecuteSQLds("s1058ListInvitationsClient", p)
        Dim dt As DataTable = If(ds Is Nothing OrElse ds.Tables.Count = 0, New DataTable(), ds.Tables(0))
        rptListe.DataSource = dt
        rptListe.DataBind()
        pnlListe.Visible = dt.Rows.Count > 0
    End Sub

    Private Sub rptListe_ItemCommand(source As Object, e As RepeaterCommandEventArgs) Handles rptListe.ItemCommand
        Dim id As Integer = CInt(e.CommandArgument)
        Try
            Dim p As New Collection
            p.Add(New SqlParameter("@UserId", UserEmail))
            p.Add(New SqlParameter("@Id", id))
            If e.CommandName = "Annuler" Then
                ExecuteSQL("s1061AnnulerInvitation", p)
            Else
                Dim oErr As New SqlParameter("@ErrorCode", SqlDbType.Int) With {.Direction = ParameterDirection.Output}
                p.Add(oErr)
                ExecuteSQL("s1060RenvoyerInvitation", p)
                Select Case CInt(oErr.Value)
                    Case 0 : Expedier(id, DirectCast(e.Item.FindControl("hfEmail"), HiddenField).Value)
                    Case 6 : Erreur(T("Invitation envoyée il y a moins de 5 minutes. Attendez un peu avant de la renvoyer.",
                                      "Invitation sent less than 5 minutes ago. Wait a moment before resending it.",
                                      "Invitación enviada hace menos de 5 minutos. Espere un poco antes de reenviarla."))
                    Case Else : Erreur(T("Cette invitation ne peut plus être renvoyée.", "This invitation can no longer be resent.", "Esta invitación ya no se puede reenviar."))
                End Select
            End If
        Catch ex As Exception
            System.Diagnostics.Debug.WriteLine("Invitation client : " & ex.Message)
            Erreur(T("L'opération a échoué. Réessayez.", "The operation failed. Please try again.", "La operación falló. Inténtelo de nuevo."))
        End Try
        ChargerListe()
    End Sub

    Public Function Detail(entreprise As Object, envoye As Object) As String
        Dim d As Date = Date.SpecifyKind(Convert.ToDateTime(envoye), DateTimeKind.Utc).ToLocalTime()
        Dim s As String = T("Envoyée le ", "Sent ", "Enviada el ") & clsAbonnementResume.DateLongue(d, CurrentLang)
        Return If(Enc(entreprise) = "", s, Enc(entreprise) & " · " & s)
    End Function

    Public Function Etat(statut As Object, expiree As Object) As String
        Select Case statut.ToString()
            Case "associee" : Return "<span class=""tag actif"">" & T("Associé au cabinet", "Linked to the firm", "Asociado al despacho") & "</span>"
            Case "dissociee" : Return "<span class=""tag expire"">" & T("Dissocié du cabinet", "Unlinked from the firm", "Desvinculado del despacho") & "</span>"
            Case "inscrite" : Return "<span class=""tag invite"">" & T("Accepté, paiement à faire", "Accepted, payment pending", "Aceptado, pago pendiente") & "</span>"
        End Select
        If CBool(expiree) Then Return "<span class=""tag expire"">" & T("Expirée", "Expired", "Caducada") & "</span>"
        Return "<span class=""tag attente"">" & T("En attente", "Pending", "Pendiente") & "</span>"
    End Function

    Private Sub Erreur(html As String)
        litMsg.Text = "<div class=""msg err"" role=""alert"">" & html & "</div>"
    End Sub

End Class
