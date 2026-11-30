Imports System.Data
Imports System.Data.SqlClient
Imports System.Text
Imports System.Text.RegularExpressions

''' <summary>
''' « Inscrire un client » du Portail comptable (T426, admin/solo) : le cabinet crée la
''' compagnie de son client, choisit le forfait et paie l'abonnement par Stripe Checkout
''' (essai du forfait compris). Dans la metadata, MngConsul_UserId est le CLIENT, pour que
''' l'abonnement se rattache à sa compagnie ; le payeur y est à part, et c'est à lui que le
''' webhook lie le client Stripe et envoie le reçu. Après paiement (webhook, ou retour sur
''' cette page), le client devient un dossier du cabinet et reçoit son invitation.
''' </summary>
Public Class wbfCabInscrireClient
    Inherits clsData

    Protected WithEvents litTitre As Literal
    Protected WithEvents litMsg As Literal
    Protected WithEvents litH1 As Literal
    Protected WithEvents litSous As Literal
    Protected WithEvents litHClient As Literal
    Protected WithEvents litEntreprise As Literal
    Protected WithEvents litEmail As Literal
    Protected WithEvents litPrenom As Literal
    Protected WithEvents litNom As Literal
    Protected WithEvents litHForfait As Literal
    Protected WithEvents litPlans As Literal
    Protected WithEvents litNote As Literal
    Protected WithEvents litHListe As Literal
    Protected WithEvents txtEntreprise As TextBox
    Protected WithEvents txtEmail As TextBox
    Protected WithEvents txtPrenom As TextBox
    Protected WithEvents txtNom As TextBox
    Protected WithEvents btnPayer As Button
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
        If Not IsPostBack Then
            RetourStripe()
            ChargerListe()
        End If
    End Sub

    Protected Sub Page_PreRender(sender As Object, e As EventArgs) Handles Me.PreRender
        litPlans.Text = HtmlPlans()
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
        Select Case CurrentLang
            Case "en" : Return en
            Case "es" : Return es
            Case Else : Return fr
        End Select
    End Function

    Public Function Enc(o As Object) As String
        If o Is Nothing OrElse o Is DBNull.Value Then Return ""
        Return Server.HtmlEncode(o.ToString())
    End Function

    Private Sub Textes()
        Page.Title = T("Inscrire un client", "Register a client", "Inscribir un cliente")
        litTitre.Text = Page.Title
        litH1.Text = Page.Title
        litSous.Text = T("Créez le compte de votre client et payez son abonnement. Dès le paiement confirmé, il devient un de vos dossiers et reçoit un courriel pour choisir son mot de passe.",
                         "Create your client's account and pay for their subscription. Once the payment is confirmed, they become one of your files and receive an email to choose their password.",
                         "Cree la cuenta de su cliente y pague su suscripción. Una vez confirmado el pago, pasa a ser uno de sus expedientes y recibe un correo para elegir su contraseña.")
        litHClient.Text = T("Le client", "The client", "El cliente")
        litEntreprise.Text = T("Nom de l'entreprise *", "Business name *", "Nombre de la empresa *")
        litEmail.Text = T("Courriel du client *", "Client's email *", "Correo del cliente *")
        litPrenom.Text = T("Prénom", "First name", "Nombre")
        litNom.Text = T("Nom", "Last name", "Apellido")
        litHForfait.Text = T("Le forfait", "The plan", "El plan")
        litNote.Text = T("Prix avant taxes. Votre carte sera demandée par Stripe ; c'est votre cabinet qui est facturé, pas le client.",
                         "Prices before tax. Stripe will ask for your card; your firm is billed, not the client.",
                         "Precios antes de impuestos. Stripe le pedirá su tarjeta; se factura a su despacho, no al cliente.")
        btnPayer.Text = T("Continuer vers le paiement", "Continue to payment", "Continuar al pago")
        litHListe.Text = T("Clients inscrits par votre cabinet", "Clients registered by your firm", "Clientes inscritos por su despacho")
    End Sub

    ' ---------------------------------------------------------------- forfaits
    Private Function LirePlans() As DataTable
        Dim p As New Collection
        p.Add(New SqlParameter("@Lang", CurrentLang))
        Dim ds As DataSet = ExecuteSQLds("s0630GetPlansForLanding", p)
        Return If(ds Is Nothing OrElse ds.Tables.Count = 0, New DataTable(), ds.Tables(0))
    End Function

    Private Function HtmlPlans() As String
        Dim choix As String = If(Request.Form("forfait"), "")
        Dim sb As New StringBuilder()
        For Each r As DataRow In LirePlans().Rows
            Dim code As String = r("Code").ToString()
            Dim plan As DataRow = clsAbonnementResume.LirePlan(Me, code, CurrentLang)
            If plan Is Nothing Then Continue For
            Dim essai As Integer = If(IsDBNull(plan("TrialDays")), 0, CInt(plan("TrialDays")))
            sb.Append("<label class=""plan""><input type=""radio"" name=""forfait"" value=""").Append(Enc(code)).Append("""")
            If choix = code Then sb.Append(" checked=""checked""")
            sb.Append(" /><b>").Append(Enc(plan("Name"))).Append("</b><span class=""prix"">")
            sb.Append(Enc(clsAbonnementResume.PrixParPeriode(plan, CurrentLang))).Append("</span>")
            If essai > 0 Then sb.Append("<small>").Append(String.Format(T("{0} jours d'essai : rien n'est prélevé aujourd'hui.", "{0}-day trial: nothing is charged today.", "{0} días de prueba: hoy no se cobra nada."), essai)).Append("</small>")
            If Not IsDBNull(plan("Tagline")) Then sb.Append("<small>").Append(Enc(plan("Tagline"))).Append("</small>")
            sb.Append("</label>")
        Next
        Return sb.ToString()
    End Function

    ' ---------------------------------------------------------------- inscription
    Private Sub btnPayer_Click(sender As Object, e As EventArgs) Handles btnPayer.Click
        Dim entreprise As String = txtEntreprise.Text.Trim()
        Dim courriel As String = txtEmail.Text.Trim().ToLowerInvariant()
        Dim code As String = If(Request.Form("forfait"), "")
        If entreprise = "" Then
            Erreur(T("Entrez le nom de l'entreprise.", "Enter the business name.", "Indique el nombre de la empresa."))
        ElseIf Not Regex.IsMatch(courriel, "^[^\s@]+@[^\s@]+\.[^\s@]+$") Then
            Erreur(T("Le courriel du client n'est pas valide.", "The client's email is not valid.", "El correo del cliente no es válido."))
        ElseIf code = "" Then
            Erreur(T("Choisissez un forfait.", "Choose a plan.", "Elija un plan."))
        Else
            Dim id As Integer = Creer(entreprise, courriel, code)
            If id > 0 Then
                ' Vidés : si Stripe ne répond pas, l'inscription est déjà dans la liste, à payer.
                txtEntreprise.Text = "" : txtEmail.Text = "" : txtPrenom.Text = "" : txtNom.Text = ""
                Payer(id)
            End If
        End If
        ChargerListe()
    End Sub

    Private Function Creer(entreprise As String, courriel As String, code As String) As Integer
        Try
            Dim p As New Collection
            p.Add(New SqlParameter("@UserId", UserEmail))
            p.Add(New SqlParameter("@Entreprise", entreprise))
            p.Add(New SqlParameter("@FirstName", Nz(txtPrenom.Text)))
            p.Add(New SqlParameter("@LastName", Nz(txtNom.Text)))
            p.Add(New SqlParameter("@Email", courriel))
            p.Add(New SqlParameter("@PlanCode", code))
            ' Mot de passe impossible à deviner : le client pose le sien par l'invitation.
            p.Add(New SqlParameter("@PlaceholderHash", BCrypt.Net.BCrypt.HashPassword(Guid.NewGuid().ToString("N") & Guid.NewGuid().ToString("N"), 11)))
            p.Add(New SqlParameter("@Langue", CurrentLang))
            Dim oId As New SqlParameter("@NewId", SqlDbType.Int) With {.Direction = ParameterDirection.Output}
            Dim oErr As New SqlParameter("@ErrorCode", SqlDbType.Int) With {.Direction = ParameterDirection.Output}
            p.Add(oId) : p.Add(oErr)
            ExecuteSQL("s1050CreerInscriptionClient", p)
            Select Case CInt(oErr.Value)
                Case 0 : Return CInt(oId.Value)
                Case 1 : Erreur(T("Ce courriel a déjà un compte 60secondes. Si c'est votre client, demandez-lui de choisir votre cabinet ; si son inscription est à payer, elle est dans la liste ci-dessous.",
                                  "This email already has a 60secondes account. If it is your client, ask them to choose your firm; if their registration is awaiting payment, it is in the list below.",
                                  "Este correo ya tiene una cuenta 60secondes. Si es su cliente, pídale que elija su despacho; si su inscripción está por pagar, aparece en la lista de abajo."))
                Case 2 : Erreur(T("Seul un administrateur du cabinet peut inscrire un client.", "Only a firm administrator can register a client.", "Solo un administrador del despacho puede inscribir a un cliente."))
                Case Else : Erreur(T("Le client n'a pas pu être inscrit. Réessayez.", "The client could not be registered. Please try again.", "No se pudo inscribir al cliente. Inténtelo de nuevo."))
            End Select
        Catch ex As Exception
            System.Diagnostics.Debug.WriteLine("Inscription client : " & ex.Message)
            Erreur(T("Le client n'a pas pu être inscrit. Réessayez.", "The client could not be registered. Please try again.", "No se pudo inscribir al cliente. Inténtelo de nuevo."))
        End Try
        Return 0
    End Function

    ''' <summary>Ouvre Stripe Checkout pour une inscription « à payer » du cabinet.</summary>
    Private Sub Payer(id As Integer)
        Dim url As String = ""
        Try
            Dim p As New Collection
            p.Add(New SqlParameter("@UserId", UserEmail))
            p.Add(New SqlParameter("@Id", id))
            Dim ds As DataSet = ExecuteSQLds("s1051GetInscriptionClient", p)
            If ds Is Nothing OrElse ds.Tables.Count = 0 OrElse ds.Tables(0).Rows.Count = 0 Then Throw New ApplicationException("introuvable")
            Dim r As DataRow = ds.Tables(0).Rows(0)
            If r("Statut").ToString() <> "attente" Then
                Info(T("Cette inscription est déjà payée.", "This registration is already paid.", "Esta inscripción ya está pagada."))
                Return
            End If
            Dim plan As DataRow = clsAbonnementResume.LirePlan(Me, r("PlanCode").ToString(), CurrentLang)
            If plan Is Nothing OrElse IsDBNull(plan("StripePriceId")) OrElse plan("StripePriceId").ToString() = "" Then Throw New ApplicationException("prix Stripe manquant")

            ' Le payeur enregistré doit être celui qui paie : un autre administrateur du
            ' cabinet peut terminer un paiement commencé par un collègue.
            Dim payeur As Integer = ReprendrePaiement(id, CInt(r("PayeurId")))

            Dim meta As New Dictionary(Of String, String) From {
                {"MngConsul_UserId", r("ClientUserId").ToString()},
                {"MngConsul_CompanyGUID", r("CompanyGUID").ToString()},
                {"MngConsul_PlanCode", plan("Code").ToString()},
                {"MngConsul_BillingCycle", "monthly"},
                {clsInscriptionClient.CleInscription, id.ToString()},
                {clsInscriptionClient.ClePayeur, payeur.ToString()}}
            Dim page_ As String = Request.Url.GetLeftPart(UriPartial.Authority) & ResolveUrl("~/wbfCabInscrireClient.aspx") & "?lang=" & CurrentLang
            Dim essai As Integer = If(IsDBNull(plan("TrialDays")), 0, CInt(plan("TrialDays")))
            Dim loc As String = T("fr-CA", "en", "es")
            Dim cus As String = If(IsDBNull(r("StripeCustomerId")), "", r("StripeCustomerId").ToString())
            Try
                url = clsStripe.CreateCheckoutSession(UserEmail, cus, plan("StripePriceId").ToString(), page_, page_ & "&annule=1", essai, meta, loc)
            Catch ex As Stripe.StripeException When cus <> ""
                ' Client Stripe d'un autre mode (test / réel) ou supprimé : Stripe en crée un neuf.
                url = clsStripe.CreateCheckoutSession(UserEmail, "", plan("StripePriceId").ToString(), page_, page_ & "&annule=1", essai, meta, loc)
            End Try
        Catch ex As Exception
            System.Diagnostics.Debug.WriteLine("Paiement inscription client : " & ex.Message)
            Erreur(T("Le client est inscrit, mais la page de paiement n'a pas pu s'ouvrir. Réessayez avec « Payer » dans la liste.",
                     "The client is registered, but the payment page could not open. Try again with &ldquo;Pay&rdquo; in the list.",
                     "El cliente está inscrito, pero no se pudo abrir la página de pago. Inténtelo de nuevo con « Pagar » en la lista."))
            Return
        End Try
        Response.Redirect(url, False)
        Context.ApplicationInstance.CompleteRequest()
    End Sub

    Private Function ReprendrePaiement(id As Integer, moi As Integer) As Integer
        Dim p As New Collection
        p.Add(New SqlParameter("@Id", id))
        p.Add(New SqlParameter("@PayeurUserId", moi))
        ExecuteSQL("s1055SetPayeurInscription", p)
        Return moi
    End Function

    ''' <summary>
    ''' Retour de Stripe. Le webhook fait le même travail ; ceci évite d'attendre son
    ''' passage. La session vient de Stripe et doit nommer cet utilisateur comme payeur.
    ''' </summary>
    Private Sub RetourStripe()
        If Request.QueryString("annule") = "1" Then
            Erreur(T("Paiement non terminé. L'inscription reste dans la liste : vous pouvez la payer plus tard.",
                     "Payment not completed. The registration stays in the list: you can pay for it later.",
                     "Pago no terminado. La inscripción queda en la lista: puede pagarla más tarde."))
            Return
        End If
        Dim sid As String = If(Request.QueryString("session_id"), "")
        If Not sid.StartsWith("cs_") Then Return
        Try
            Dim s As Stripe.Checkout.Session = clsStripe.GetCheckoutSession(sid)
            Dim id As Integer = clsInscriptionClient.Lire(s.Metadata, clsInscriptionClient.CleInscription)
            Dim payeur As Integer = clsInscriptionClient.Lire(s.Metadata, clsInscriptionClient.ClePayeur)
            If id = 0 OrElse payeur <> UserId OrElse s.Status <> "complete" Then Return
            clsStripe.SetCustomerLocale(s.CustomerId, T("fr-CA", "en", "es"))
            Dim r As DataRow = clsInscriptionClient.Confirmer(id, payeur)
            If r Is Nothing Then Return
            Info(String.Format(T("{0} est inscrit. Une invitation est envoyée à {1}.", "{0} is registered. An invitation is sent to {1}.", "{0} está inscrito. Se envía una invitación a {1}."),
                               Enc(r("Entreprise")), Enc(r("Email"))))
        Catch ex As Exception
            System.Diagnostics.Debug.WriteLine("Retour Stripe inscription client : " & ex.Message)
            Info(T("Paiement reçu. L'inscription sera confirmée dans quelques instants.", "Payment received. The registration will be confirmed shortly.", "Pago recibido. La inscripción se confirmará en unos instantes."))
        End Try
    End Sub

    ' ---------------------------------------------------------------- liste
    Private Sub ChargerListe()
        Dim p As New Collection
        p.Add(New SqlParameter("@UserId", UserEmail))
        Dim ds As DataSet = ExecuteSQLds("s1052ListInscriptionsClient", p)
        Dim dt As DataTable = If(ds Is Nothing OrElse ds.Tables.Count = 0, New DataTable(), ds.Tables(0))
        rptListe.DataSource = dt
        rptListe.DataBind()
        pnlListe.Visible = dt.Rows.Count > 0
    End Sub

    Private Sub rptListe_ItemCommand(source As Object, e As RepeaterCommandEventArgs) Handles rptListe.ItemCommand
        Dim id As Integer = CInt(e.CommandArgument)
        If e.CommandName = "Payer" Then
            Payer(id)
        ElseIf e.CommandName = "Renvoyer" Then
            Try
                Dim courriel As String = clsInscriptionClient.Renvoyer(UserEmail, id)
                If courriel = "" Then
                    Erreur(T("Ce client a déjà activé son compte.", "This client has already activated their account.", "Este cliente ya activó su cuenta."))
                Else
                    Info(String.Format(T("Invitation renvoyée à {0}.", "Invitation resent to {0}.", "Invitación reenviada a {0}."), Enc(courriel)))
                End If
            Catch ex As Exception
                System.Diagnostics.Debug.WriteLine("Renvoi invitation client : " & ex.Message)
                Erreur(T("L'invitation n'a pas pu être envoyée. Réessayez.", "The invitation could not be sent. Please try again.", "No se pudo enviar la invitación. Inténtelo de nuevo."))
            End Try
        End If
        ChargerListe()
    End Sub

    Public Function LibSuite(statut As Object) As String
        Return If(statut.ToString() = "attente", T("Payer", "Pay", "Pagar"), T("Renvoyer l'invitation", "Resend invitation", "Reenviar la invitación"))
    End Function

    Public Function Etat(statut As Object, actif As Object) As String
        If statut.ToString() = "attente" Then Return "<span class=""tag attente"">" & T("À payer", "To pay", "Por pagar") & "</span>"
        If CBool(actif) Then Return "<span class=""tag actif"">" & T("Compte actif", "Account active", "Cuenta activa") & "</span>"
        Return "<span class=""tag invite"">" & T("Payé, invitation envoyée", "Paid, invitation sent", "Pagado, invitación enviada") & "</span>"
    End Function

    Private Function Nz(s As String) As Object
        If String.IsNullOrWhiteSpace(s) Then Return DBNull.Value
        Return s.Trim()
    End Function

    Private Sub Erreur(html As String)
        litMsg.Text = "<div class=""msg err"" role=""alert"">" & html & "</div>"
    End Sub

    Private Sub Info(html As String)
        litMsg.Text = "<div class=""msg ok"" role=""status"">" & html & "</div>"
    End Sub

End Class
