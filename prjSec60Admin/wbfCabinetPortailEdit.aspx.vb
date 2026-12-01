Imports System.Configuration
Imports System.Data
Imports System.Data.SqlClient
Imports System.Globalization
Imports System.Text
Imports System.Text.RegularExpressions

''' <summary>
''' La fiche d'un cabinet du portail comptable (T331), en fenêtre depuis
''' wbfCabinetsPortail.aspx. Nouveau : nom + administrateur à inviter (s1047), qui
''' reçoit le lien wbfCabInvitation de l'ERP (7 jours). Existant : coordonnées,
''' statut, publication (s1046), membres (renvoi d'invitation s1048) et clients (s1045).
''' </summary>
Public Class wbfCabinetPortailEdit
    Inherits clsData

    Protected WithEvents litTitle As Literal
    Protected WithEvents litSub As Literal
    Protected WithEvents btnSave As Button
    Protected WithEvents btnSupprimer As Button
    Protected WithEvents pnlSuppr As Panel
    Protected WithEvents litSuppr As Literal
    Protected WithEvents txtSupprNom As TextBox
    Protected WithEvents btnSupprOui As Button
    Protected WithEvents btnSupprNon As Button
    Protected WithEvents pnlMsg As Panel
    Protected WithEvents litMsg As Literal
    Protected WithEvents hfId As HiddenField
    Protected WithEvents txtNom As TextBox
    Protected WithEvents pnlNouveau As Panel
    Protected WithEvents txtPrenom As TextBox
    Protected WithEvents txtNomFamille As TextBox
    Protected WithEvents txtEmailAdmin As TextBox
    Protected WithEvents pnlFiche As Panel
    Protected WithEvents txtResponsable As TextBox
    Protected WithEvents txtVille As TextBox
    Protected WithEvents ddlProvince As DropDownList
    Protected WithEvents txtCourriel As TextBox
    Protected WithEvents txtTelephone As TextBox
    Protected WithEvents txtSiteWeb As TextBox
    Protected WithEvents txtDescription As TextBox
    Protected WithEvents cbActive As CheckBox
    Protected WithEvents cbAccepte As CheckBox
    Protected WithEvents cbPublique As CheckBox
    Protected WithEvents rptMembres As Repeater
    Protected WithEvents rptClients As Repeater
    Protected WithEvents litAucunClient As Literal

    Private ReadOnly Property CabinetId As Integer
        Get
            Dim id As Integer = 0
            Integer.TryParse(hfId.Value, id)
            Return id
        End Get
    End Property

    Protected Sub Page_Load(ByVal sender As Object, ByVal e As System.EventArgs) Handles Me.Load
        If IsPostBack Then Return
        Dim id As Integer = 0
        Integer.TryParse(Request.QueryString("id"), id)
        hfId.Value = id.ToString(CultureInfo.InvariantCulture)
        AfficherMode()
        If id > 0 Then
            Charger(True)
            If Request.QueryString("suppr") = "1" AndAlso pnlFiche.Visible Then DemanderSuppression()
        End If
    End Sub

    Private Sub AfficherMode()
        Dim nouveau As Boolean = (CabinetId = 0)
        pnlNouveau.Visible = nouveau
        pnlFiche.Visible = Not nouveau
        btnSupprimer.Visible = Not nouveau
        litTitle.Text = If(nouveau, "Nouveau cabinet", "Modifier un cabinet")
        btnSave.Text = If(nouveau, "Créer et inviter", "Enregistrer")
    End Sub

    ''' <summary>Relit le cabinet ; avec champs=False, seulement les membres et les clients.</summary>
    Private Sub Charger(champs As Boolean)
        Dim p As New Collection
        p.Add(New SqlParameter("@Id", CabinetId))
        Dim ds As DataSet = ExecuteSQLds("s1045GetCabinetPortail", p)
        If ds Is Nothing OrElse ds.Tables.Count < 3 OrElse ds.Tables(0).Rows.Count = 0 Then
            pnlFiche.Visible = False
            btnSave.Visible = False
            btnSupprimer.Visible = False
            pnlSuppr.Visible = False
            Afficher("Cabinet introuvable.", False)
            Return
        End If
        Dim r As DataRow = ds.Tables(0).Rows(0)
        ViewState("NomEnregistre") = S(r("Nom")).Trim()   ' celui à retaper pour supprimer
        If champs Then
            txtNom.Text = S(r("Nom"))
            txtResponsable.Text = S(r("Responsable"))
            txtVille.Text = S(r("Ville"))
            Dim prov As String = S(r("Province"))
            If prov <> "" AndAlso ddlProvince.Items.FindByValue(prov) Is Nothing Then ddlProvince.Items.Add(New ListItem(prov, prov))
            ddlProvince.SelectedValue = prov
            txtCourriel.Text = S(r("Courriel"))
            txtTelephone.Text = S(r("Telephone"))
            txtSiteWeb.Text = S(r("SiteWeb"))
            txtDescription.Text = S(r("Description"))
            cbActive.Checked = CBool(r("IsActive"))
            cbAccepte.Checked = CBool(r("AccepteNouveauxClients"))
            cbPublique.Checked = CBool(r("FichePublique"))
        End If
        litSub.Text = "Créé le " & Date.SpecifyKind(Convert.ToDateTime(r("CreatedUtc")), DateTimeKind.Utc).ToLocalTime().ToString("yyyy-MM-dd", CultureInfo.InvariantCulture)
        rptMembres.DataSource = ds.Tables(1)
        rptMembres.DataBind()
        rptClients.DataSource = ds.Tables(2)
        rptClients.DataBind()
        litAucunClient.Visible = (ds.Tables(2).Rows.Count = 0)
    End Sub

    Private Sub btnSave_Click(sender As Object, e As EventArgs) Handles btnSave.Click
        If txtNom.Text.Trim() = "" Then Afficher("Le nom du cabinet est obligatoire.", False) : Return
        Try
            If CabinetId = 0 Then Creer() Else Enregistrer()
        Catch ex As Exception
            System.Diagnostics.Debug.WriteLine("Cabinet : " & ex.Message)
            Afficher("Erreur : " & ex.Message, False)
        End Try
    End Sub

    Private Sub Creer()
        Dim email As String = txtEmailAdmin.Text.Trim().ToLowerInvariant()
        If Not EstCourriel(email) Then Afficher("Le courriel de l'administrateur n'est pas valide.", False) : Return

        Dim p As New Collection
        p.Add(New SqlParameter("@Nom", txtNom.Text.Trim()))
        p.Add(New SqlParameter("@Email", email))
        p.Add(New SqlParameter("@FirstName", Nz(txtPrenom.Text)))
        p.Add(New SqlParameter("@LastName", Nz(txtNomFamille.Text)))
        ' Mot de passe impossible à deviner : la personne pose le sien par le lien d'invitation.
        p.Add(New SqlParameter("@PlaceholderHash", BCrypt.Net.BCrypt.HashPassword(Guid.NewGuid().ToString("N") & Guid.NewGuid().ToString("N"))))
        Dim oId As New SqlParameter("@NewId", SqlDbType.Int) With {.Direction = ParameterDirection.Output}
        Dim oTok As New SqlParameter("@Token", SqlDbType.UniqueIdentifier) With {.Direction = ParameterDirection.Output}
        Dim oErr As New SqlParameter("@ErrorCode", SqlDbType.Int) With {.Direction = ParameterDirection.Output}
        p.Add(oId) : p.Add(oTok) : p.Add(oErr)
        ExecuteSQL("s1047CreateCabinetPortail", p)

        Select Case CInt(oErr.Value)
            Case 0
                hfId.Value = CInt(oId.Value).ToString(CultureInfo.InvariantCulture)
                AfficherMode()
                Charger(True)
                Inviter(email, CType(oTok.Value, Guid), "Cabinet créé. ")
            Case 1 : Afficher("Ce courriel est déjà utilisé par un compte.", False)
            Case 7 : Afficher("Le nom du cabinet est obligatoire.", False)
            Case Else : Afficher("Le cabinet n'a pas pu être créé (code " & oErr.Value.ToString() & ").", False)
        End Select
    End Sub

    Private Sub Enregistrer()
        Dim courriel As String = txtCourriel.Text.Trim()
        If courriel <> "" AndAlso Not EstCourriel(courriel) Then Afficher("Le courriel n'est pas valide.", False) : Return
        Dim site As String = txtSiteWeb.Text.Trim()
        If site <> "" AndAlso Not Regex.IsMatch(site, "^https?://", RegexOptions.IgnoreCase) Then
            Afficher("Le site web doit commencer par https:// (ou http://).", False) : Return
        End If
        If txtDescription.Text.Trim().Length > 500 Then Afficher("La description dépasse 500 caractères.", False) : Return

        Dim p As New Collection
        p.Add(New SqlParameter("@Id", CabinetId))
        p.Add(New SqlParameter("@Nom", txtNom.Text.Trim()))
        p.Add(New SqlParameter("@Responsable", Nz(txtResponsable.Text)))
        p.Add(New SqlParameter("@Description", Nz(txtDescription.Text)))
        p.Add(New SqlParameter("@Ville", Nz(txtVille.Text)))
        p.Add(New SqlParameter("@Province", Nz(ddlProvince.SelectedValue)))
        p.Add(New SqlParameter("@Courriel", Nz(courriel)))
        p.Add(New SqlParameter("@Telephone", Nz(txtTelephone.Text)))
        p.Add(New SqlParameter("@SiteWeb", Nz(site)))
        p.Add(New SqlParameter("@AccepteNouveauxClients", cbAccepte.Checked))
        p.Add(New SqlParameter("@FichePublique", cbPublique.Checked))
        p.Add(New SqlParameter("@IsActive", cbActive.Checked))
        Dim oErr As New SqlParameter("@ErrorCode", SqlDbType.Int) With {.Direction = ParameterDirection.Output}
        p.Add(oErr)
        ExecuteSQL("s1046SaveCabinetPortail", p)
        If CInt(oErr.Value) <> 0 Then Afficher("Cabinet introuvable.", False) : Return
        ClientScript.RegisterStartupScript(Me.GetType(), "closewin", "closeWin();", True)
    End Sub

    ' ------------------------------------------------------------- suppression
    ''' <summary>Confirmation dans la page ; s1049 retire les clients du cabinet, sans les supprimer.</summary>
    Private Sub DemanderSuppression()
        Dim n As Integer = rptClients.Items.Count
        litSuppr.Text = "Supprimer le cabinet <b>" & Server.HtmlEncode(S(ViewState("NomEnregistre"))) & "</b> ? Ses " &
            rptMembres.Items.Count.ToString(CultureInfo.InvariantCulture) & " membre(s) perdront leur accès, et les comptes qui ne servent qu'à ce cabinet seront supprimés. Ses invitations de clients seront effacées."
        If n > 0 Then
            litSuppr.Text &= "<br/><br/>Ses <b>" & n.ToString(CultureInfo.InvariantCulture) & " client(s)</b> seront retirés du cabinet : leurs compagnies, leurs données et leurs accès restent, mais elles n'auront plus de comptable." &
                "<br/>Un abonnement payé par le cabinet continue d'être facturé à sa carte : annulez-le dans Stripe au besoin."
        End If
        txtSupprNom.Text = ""
        pnlSuppr.Visible = True
        txtSupprNom.Focus()
    End Sub
    Private Sub btnSupprimer_Click(sender As Object, e As EventArgs) Handles btnSupprimer.Click
        DemanderSuppression()
    End Sub

    Private Sub btnSupprNon_Click(sender As Object, e As EventArgs) Handles btnSupprNon.Click
        pnlSuppr.Visible = False
    End Sub

    Private Sub btnSupprOui_Click(sender As Object, e As EventArgs) Handles btnSupprOui.Click
        Dim attendu As String = S(ViewState("NomEnregistre"))
        If attendu = "" OrElse Not String.Equals(txtSupprNom.Text.Trim(), attendu, StringComparison.Ordinal) Then
            Afficher("Le nom tapé ne correspond pas. Tapez exactement le nom du cabinet, majuscules comprises.", False)
            txtSupprNom.Focus()
            Return
        End If
        pnlSuppr.Visible = False
        Try
            Dim p As New Collection
            p.Add(New SqlParameter("@Id", CabinetId))
            Dim oErr As New SqlParameter("@ErrorCode", SqlDbType.Int) With {.Direction = ParameterDirection.Output}
            p.Add(oErr)
            ExecuteSQL("s1049DeleteCabinetPortail", p)
            Select Case CInt(oErr.Value)
                Case 0, 5 : ClientScript.RegisterStartupScript(Me.GetType(), "closewin", "closeWin();", True)
                Case Else : Afficher("Le cabinet n'a pas pu être supprimé.", False)
            End Select
        Catch ex As Exception
            Afficher("Erreur : " & ex.Message, False)
        End Try
    End Sub

    Private Sub rptMembres_ItemCommand(source As Object, e As RepeaterCommandEventArgs) Handles rptMembres.ItemCommand
        If e.CommandName <> "Renvoyer" Then Return
        Try
            Dim p As New Collection
            p.Add(New SqlParameter("@CabinetId", CabinetId))
            p.Add(New SqlParameter("@MembreId", CInt(e.CommandArgument)))
            Dim oTok As New SqlParameter("@Token", SqlDbType.UniqueIdentifier) With {.Direction = ParameterDirection.Output}
            Dim oMail As New SqlParameter("@Email", SqlDbType.NVarChar, 200) With {.Direction = ParameterDirection.Output}
            Dim oErr As New SqlParameter("@ErrorCode", SqlDbType.Int) With {.Direction = ParameterDirection.Output}
            p.Add(oTok) : p.Add(oMail) : p.Add(oErr)
            ExecuteSQL("s1048ResendCabinetInvite", p)
            If CInt(oErr.Value) = 0 Then
                Inviter(oMail.Value.ToString(), CType(oTok.Value, Guid), "")
            Else
                Afficher("Ce membre a déjà activé son compte.", False)
            End If
            Charger(False)
        Catch ex As Exception
            Afficher("Erreur : " & ex.Message, False)
        End Try
    End Sub

    ' ---------------------------------------------------------------- courriel
    ''' <summary>Dépose l'invitation dans la file MailService, et montre le lien à copier.</summary>
    Private Sub Inviter(email As String, token As Guid, avant As String)
        ' Adresse publique de l'ERP (clé facultative « ErpUrl » du Web.config).
        Dim erp As String = ConfigurationManager.AppSettings("ErpUrl")
        If String.IsNullOrWhiteSpace(erp) Then erp = "https://60sec.ca"
        Dim lien As String = erp.TrimEnd("/"c) & "/wbfCabInvitation.aspx?token=" & token.ToString()
        Dim ok As Boolean = True
        Try
            Dim nom As String = Server.HtmlEncode(txtNom.Text.Trim())
            Dim sb As New StringBuilder()
            sb.Append("<div style=""font-family:Arial,sans-serif;font-size:15px;color:#0f172a"">")
            sb.Append("<p>Bonjour,</p><p>Vous êtes invité à activer votre compte au cabinet <b>").Append(nom).Append("</b> sur 60secondes.</p>")
            sb.Append("<p><a href=""").Append(lien).Append(""" style=""background:#1B4F9C;color:#fff;padding:12px 24px;border-radius:10px;text-decoration:none;font-weight:bold"">Activer mon compte</a></p>")
            sb.Append("<p style=""font-size:13px;color:#64748b"">Ce lien est valide 7 jours :<br>").Append(lien).Append("</p></div>")
            Dim p As New Collection
            p.Add(New SqlParameter("@To", email))
            p.Add(New SqlParameter("@Subject", "Activez votre compte de cabinet sur 60secondes"))
            p.Add(New SqlParameter("@HTMLBody", sb.ToString()))
            p.Add(New SqlParameter("@TextBody", DBNull.Value))
            ExecuteSQLMail("s0610InsertOutboundMail", p)
        Catch ex As Exception
            System.Diagnostics.Debug.WriteLine("Invitation cabinet : " & ex.Message)
            ok = False
        End Try
        Afficher(avant & If(ok, "Invitation envoyée à " & email & ".", "Le courriel n'a pas pu être envoyé ; transmettez ce lien à " & email & "."), ok, lien)
    End Sub

    ' ---------------------------------------------------------------- rendu
    Public Function S(o As Object) As String
        If o Is Nothing OrElse o Is DBNull.Value Then Return ""
        Return o.ToString()
    End Function

    Public Function H(o As Object) As String
        Return Server.HtmlEncode(S(o))
    End Function

    Public Function RoleLib(role As Object, nom As Object) As String
        If S(nom) <> "" Then Return H(nom)
        Select Case S(role)
            Case "admin" : Return "Administrateur"
            Case "solo" : Return "Solo"
            Case "technicien" : Return "Accès restreint"
            Case Else : Return "Employé"
        End Select
    End Function

    Public Function Etat(actif As Object, derniere As Object, expire As Object, activeLe As Object) As String
        If CBool(actif) Then
            If derniere Is DBNull.Value Then Return "<span class=""tag ok"">Actif</span>"
            Return "<span class=""tag ok"">Actif</span> <span class=""hint"">connexion " & Convert.ToDateTime(derniere).ToString("yyyy-MM-dd", CultureInfo.InvariantCulture) & "</span>"
        End If
        If activeLe IsNot DBNull.Value Then Return "<span class=""tag bad"">Désactivé</span>"
        If expire IsNot DBNull.Value AndAlso Convert.ToDateTime(expire) > Date.Now Then Return "<span class=""tag att"">En attente</span>"
        Return "<span class=""tag bad"">Lien expiré</span>"
    End Function

    Private Function EstCourriel(s As String) As Boolean
        Return Regex.IsMatch(s, "^[^\s@]+@[^\s@]+\.[^\s@]+$")
    End Function

    Private Function Nz(s As String) As Object
        If String.IsNullOrWhiteSpace(s) Then Return DBNull.Value
        Return s.Trim()
    End Function

    Private Sub Afficher(texte As String, ok As Boolean, Optional lien As String = "")
        pnlMsg.Visible = True
        litMsg.Text = "<div class=""msg " & If(ok, "ok", "bad") & """>" & Server.HtmlEncode(texte) &
            If(lien = "", "", "<div class=""lien"">" & Server.HtmlEncode(lien) & "</div>") & "</div>"
    End Sub

End Class
