


Imports System.Data.SqlClient
Imports Telerik.Web.UI

Public Class usJournalTemplateList
    Inherits clsDataUC

    ' =========================================================
    '  PAGE LOAD
    ' =========================================================

    Protected Sub Page_Load(ByVal sender As Object, ByVal e As System.EventArgs) Handles Me.Load
        If Not IsPostBack Then
            LoadJournauxFilter()
            BindList()
        End If

        ' La tête de page (fr/en/es), à chaque chargement.
        SetLiteral("litRubrique", L("rubrique"))
        SetLiteral("litTitre", L("titre"))
        SetLiteral("litSousTitre", L("sousTitre"))
        SetLiteral("litBtnNouveau", L("nouveau"))
        SetLiteral("litBtnImprimer", L("imprimer"))
    End Sub

    ''' <summary>Traductions de la tête de l'écran Modèles (fr/en/es).</summary>
    Protected Function L(key As String) As String
        Dim lang As String = CurrentLang
        Select Case key
            Case "rubrique" : Return Choose3(lang, "Comptabilité", "Accounting", "Contabilidad")
            Case "titre" : Return Choose3(lang, "Modèles de journaux", "Journal templates", "Plantillas de diarios")
            Case "sousTitre" : Return Choose3(lang, "Vos écritures récurrentes, prêtes à charger d'un clic dans une nouvelle écriture.", "Your recurring entries, ready to load with one click into a new entry.", "Sus asientos recurrentes, listos para cargar con un clic en un nuevo asiento.")
            Case "nouveau" : Return Choose3(lang, "Nouveau modèle", "New template", "Nueva plantilla")
            Case "imprimer" : Return Choose3(lang, "🖨 Imprimer", "🖨 Print", "🖨 Imprimir")
            Case "colCode" : Return Choose3(lang, "Code", "Code", "Código")
            Case "colLibelle" : Return Choose3(lang, "Libellé / Description", "Name / Description", "Nombre / Descripción")
            Case "colJournal" : Return Choose3(lang, "Journal", "Journal", "Diario")
            Case "colLignes" : Return Choose3(lang, "Lignes", "Lines", "Líneas")
            Case "colPrerempli" : Return Choose3(lang, "Pré-rempli", "Pre-filled", "Prellenado")
            Case "colStatut" : Return Choose3(lang, "Statut", "Status", "Estado")
            Case "oui" : Return Choose3(lang, "Oui", "Yes", "Sí")
            Case "actif" : Return Choose3(lang, "Actif", "Active", "Activo")
            Case "inactif" : Return Choose3(lang, "Inactif", "Inactive", "Inactivo")
            Case "seulActifs" : Return Choose3(lang, "Seulement les actifs", "Active only", "Solo los activos")
            Case "tousStatuts" : Return Choose3(lang, "Actifs et inactifs", "Active and inactive", "Activos e inactivos")
            Case "recherche" : Return Choose3(lang, "Recherche", "Search", "Búsqueda")
            Case "modeles" : Return Choose3(lang, "modèle(s)", "template(s)", "plantilla(s)")
            Case "imprLe" : Return Choose3(lang, "Imprimé le", "Printed on", "Impreso el")
            Case "imprVide" : Return Choose3(lang, "Aucun modèle à imprimer pour ces critères.", "No template to print for these criteria.", "Ninguna plantilla que imprimir para estos criterios.")
            Case "imprBloque" : Return Choose3(lang, "Le navigateur a bloqué la fenêtre d’impression : autorisez les fenêtres pour cette page.", "The browser blocked the print window: allow pop-ups for this page.", "El navegador bloqueó la ventana de impresión: permita las ventanas emergentes para esta página.")
            Case Else : Return ""
        End Select
    End Function

    Private Shared Function Choose3(lang As String, fr As String, en As String, es As String) As String
        Select Case lang
            Case "en" : Return en
            Case "es" : Return es
            Case Else : Return fr
        End Select
    End Function

    Private Sub SetLiteral(id As String, text As String)
        Dim lit = TryCast(FindControl(id), Literal)
        If lit IsNot Nothing Then lit.Text = text
    End Sub

    ' =========================================================
    '  CHARGEMENT FILTRE JOURNAL
    ' =========================================================

    Sub LoadJournauxFilter()
        Dim p As New Collection
        p.Add(New SqlParameter("@CompanyGUID", Company))

        Dim ds As DataSet = ExecuteSQLds("s0114Get_Journaux", p)
        If ds Is Nothing OrElse ds.Tables.Count = 0 Then Return

        For Each row As DataRow In ds.Tables(0).Rows
            cbJournalFilter.Items.Add(New RadComboBoxItem(
                row("DisplayName").ToString(),
                row("Id").ToString()))
        Next
    End Sub

    ' =========================================================
    '  CHARGEMENT DE LA LISTE
    ' =========================================================

    ''' <summary>
    ''' Charge la liste des templates depuis la BD selon les filtres.
    ''' Procédure : s0120SearchTemplates
    ''' Retourne : Id, Code, Libelle, Description, JournauxId, JournalCode,
    '''            JournalLibelle, MontantsPreRemplis, Actif, NbLignes, search
    ''' </summary>
    Sub BindList()
        Dim p As New Collection
        p.Add(New SqlParameter("@CompanyGUID", Company))
        p.Add(New SqlParameter("@Search",
            If(String.IsNullOrEmpty(txtSearch.Text), CType(DBNull.Value, Object), txtSearch.Text.Trim())))
        p.Add(New SqlParameter("@OnlyActive", If(chkOnlyActive.Checked, 1, 0)))
        p.Add(New SqlParameter("@JournauxId",
            If(String.IsNullOrEmpty(cbJournalFilter.SelectedValue),
               CType(DBNull.Value, Object), CInt(cbJournalFilter.SelectedValue))))

        Dim ds As DataSet = ExecuteSQLds("s0120SearchTemplates", p)

        If ds Is Nothing OrElse ds.Tables.Count = 0 OrElse ds.Tables(0).Rows.Count = 0 Then
            rpTemplates.DataSource = Nothing
            rpTemplates.DataBind()
            pnlEmpty.Visible = True
            lblCount.Text = "0"
            Return
        End If

        pnlEmpty.Visible = False
        rpTemplates.DataSource = ds.Tables(0)
        rpTemplates.DataBind()
        lblCount.Text = ds.Tables(0).Rows.Count.ToString()
    End Sub

    ' =========================================================
    '  ACTIONS
    ' =========================================================

    Private Sub btnFilter_Click(sender As Object, e As EventArgs) Handles btnFilter.Click
        BindList()
    End Sub

    Private Sub rpTemplates_ItemCommand(source As Object, e As RepeaterCommandEventArgs) Handles rpTemplates.ItemCommand
        If e.CommandName = "DeleteTemplate" Then
            Dim id As Integer = Convert.ToInt32(e.CommandArgument)
            If Not Appartient("TEMPLATE", id) Then Return
            Try
                Dim p As New Collection
                p.Add(New SqlParameter("@TemplateId", id))
                ExecuteSQL("s0124DeleteTemplate", p)
            Catch ex As Exception
                Dim safe As String = ex.Message.Replace("'", "\'").Replace(Chr(13), " ").Replace(Chr(10), " ")
                ScriptManager.RegisterStartupScript(Page, Page.GetType(),
                    "alert_" & Guid.NewGuid().ToString("N"),
                    "showAppMessage('Erreur : " & safe & "');", True)
                Return
            End Try
            BindList()
        End If
    End Sub



End Class