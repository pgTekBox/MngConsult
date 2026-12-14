Imports System.Web.Security

Public Class SiteMaster
    Inherits System.Web.UI.MasterPage

    Private Sub Page_Init(sender As Object, e As EventArgs) Handles Me.Init
        ' Protection CSRF : lie le ViewState à l'utilisateur connecté.
        Page.ViewStateUserKey = Contexte.Utilisateur
    End Sub

    Private Sub Page_Load(sender As Object, e As EventArgs) Handles Me.Load
        ' La feuille de style porte la date de sa dernière modification : un navigateur qui
        ' l'avait en cache la recharge dès qu'elle change (sinon l'assistant flottant, par
        ' exemple, apparaîtrait sans ses styles jusqu'à expiration du cache).
        lnkCss.Href = ResolveUrl("~/Content/site.css") & "?v=" & IO.File.GetLastWriteTimeUtc(Server.MapPath("~/Content/site.css")).Ticks.ToString()
        Dim compte = Contexte.Compte
        If compte IsNot Nothing Then
            lblUtilisateur.Text = Server.HtmlEncode(If(compte.Txt("NomComplet").Length > 0, compte.Txt("NomComplet"), compte.Txt("Courriel")))
            lblUtilisateur.ToolTip = compte.Txt("Courriel")
        End If
        litLangues.Text = I18n.SelecteurLangues(Request)
        lnkAideHaut.HRef = I18n.CheminAide()
        Dim erp = Contexte.AdresseErp
        lnkErp.Visible = erp.Length > 0
        If erp.Length > 0 Then lnkErp.HRef = erp & "Default.aspx?lang=" & I18n.Langue     ' pas la racine : elle affiche la page de présentation publique
        lnkAidePied.HRef = I18n.CheminAide()

        If Not IsPostBack Then RemplirCompagnies()

        ' Le nom et l'adresse de la compagnie viennent de MngConsul : on les recopie une fois par session et par compagnie.
        Dim courante = Contexte.CompanyGuid
        If Not courante.Equals(Session("CompagnieSynchronisee")) Then
            Contexte.SynchroniserCompagnie()
            Session("CompagnieSynchronisee") = courante
        End If

        Dim chemin = Request.AppRelativeCurrentExecutionFilePath.ToLowerInvariant()
        Activer(lnkTableau, chemin = "~/default.aspx")
        Activer(lnkPaie, chemin = "~/paie/calculer.aspx")
        Activer(lnkHistorique, chemin.StartsWith("~/paie/") AndAlso chemin <> "~/paie/calculer.aspx")
        Activer(lnkRemises, chemin.StartsWith("~/remises/"))
        Activer(lnkRapports, chemin.StartsWith("~/rapports/"))
        Activer(lnkEmployes, chemin.StartsWith("~/employes/"))
        Activer(lnkConfig, chemin.StartsWith("~/config/"))
        Activer(lnkAssistant, chemin = "~/assistant.aspx")
    End Sub

    ''' <summary>Une compagnie : son nom. Plusieurs (utilisateur comptable dans MngConsul) : liste déroulante.</summary>
    Private Sub RemplirCompagnies()
        Dim compagnies = Contexte.Compagnies
        If compagnies.Rows.Count > 1 Then
            phClient.Visible = True
            lblCompagnie.Visible = False
            ddlCompagnie.Items.Clear()
            For Each c As DataRow In compagnies.Rows
                ddlCompagnie.Items.Add(New ListItem(c.Txt("Name"), DirectCast(c("CompanyGUID"), Guid).ToString()))
            Next
            Dim courante = ddlCompagnie.Items.FindByValue(Contexte.CompanyGuid.ToString())
            If courante IsNot Nothing Then ddlCompagnie.SelectedValue = courante.Value
        Else
            lblCompagnie.Text = Server.HtmlEncode(Contexte.NomCompagnie)
        End If
    End Sub

    Private Sub ddlCompagnie_SelectedIndexChanged(sender As Object, e As EventArgs) Handles ddlCompagnie.SelectedIndexChanged
        Dim nouvelle As Guid
        ' L'accès est revalidé côté serveur : la valeur de la liste ne suffit pas.
        If Guid.TryParse(ddlCompagnie.SelectedValue, nouvelle) AndAlso Contexte.ChangerCompagnie(nouvelle) Then
            Contexte.SynchroniserCompagnie()
        End If
        ' On recharge la page courante sur la nouvelle compagnie, sans sa chaîne de requête :
        ' un identifiant (employé, lot, paie, remise...) appartient à l'ancienne compagnie.
        Response.Redirect(PageApresChangement(), True)
    End Sub

    ''' <summary>
    ''' La page où revenir après un changement de compagnie : la même page, sans paramètres.
    ''' Les fiches qui exigent un identifiant (fiche d'employé, détail d'une paie ou d'une remise, talon)
    ''' n'ont pas de sens sans lui : on remonte alors à leur liste.
    ''' </summary>
    Private Function PageApresChangement() As String
        Dim chemin = Request.AppRelativeCurrentExecutionFilePath
        Select Case chemin.ToLowerInvariant()
            Case "~/employes/fiche.aspx", "~/employes/cumulatifs.aspx", "~/employes/elementspaie.aspx"
                Return "~/Employes/Liste.aspx"
            Case "~/paie/detail.aspx", "~/paie/talon.aspx"
                Return "~/Paie/Historique.aspx"
            Case "~/remises/detail.aspx"
                Return "~/Remises/Historique.aspx"
            Case "~/rapports/feuillet.aspx"
                Return "~/Rapports/Feuillets.aspx"
        End Select
        Return chemin
    End Function

    Private Shared Sub Activer(lien As HtmlControls.HtmlAnchor, actif As Boolean)
        If actif Then lien.Attributes("class") = "actif"
    End Sub

    Private Sub Page_PreRender(sender As Object, e As EventArgs) Handles Me.PreRender
        Dim flash = TryCast(Session("flash"), String)
        If flash IsNot Nothing AndAlso Not _messageAffiche Then
            Session.Remove("flash")
            Afficher(flash, False)
        End If
    End Sub

    Private _messageAffiche As Boolean

    ''' <summary>
    ''' Ouvre la fenêtre de message au centre de l'écran : résultat (« Fait », vert) ou erreur (rouge).
    ''' Les titres sont du texte de la page : ils sont traduits au rendu comme le reste.
    ''' </summary>
    Public Sub Afficher(message As String, estErreur As Boolean)
        _messageAffiche = True
        msgVoile.Attributes.Remove("hidden")
        msgBoite.Attributes("class") = If(estErreur, "msg-boite erreur", "msg-boite succes")
        litMsgTitre.Text = If(estErreur, "Erreur", "Fait")
        litMsgTexte.Text = Server.HtmlEncode(message)
    End Sub

    Private Sub lnkDeconnexion_Click(sender As Object, e As EventArgs) Handles lnkDeconnexion.Click
        FormsAuthentication.SignOut()
        Session.Abandon()
        Response.Redirect("~/Login.aspx", True)
    End Sub

End Class
