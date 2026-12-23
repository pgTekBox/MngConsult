
Imports System.Data.SqlClient
Imports Telerik.Web.UI

Public Class ucJournalList
    Inherits clsDataUC


    Protected Sub Page_Load(ByVal sender As Object, ByVal e As System.EventArgs) Handles Me.Load
        If Not IsPostBack Then
            ' Période par défaut : mois en cours
            dpDateFrom.SelectedDate = New Date(Date.Today.Year, Date.Today.Month, 1)
            dpDateTo.SelectedDate = Date.Today
            cbStatusFilter.SelectedValue = ""
            RestaurerDates()
            RestaurerTaille()

            LoadJournauxFilter()
            BindList()
        End If

        ' Localisation (fr/en/es) à chaque chargement, y compris les postbacks AJAX.
        ApplyLocalization()
    End Sub

    ''' <summary>Applique la langue (fr/en/es) aux contrôles serveur / Literal de l'écran Journaux.</summary>
    Private Sub ApplyLocalization()
        ' La tête de page
        SetLiteral(Me, "litRubrique", L("rubrique"))
        SetLiteral(Me, "litTitre", L("titre"))
        SetLiteral(Me, "litSousTitre", L("sousTitre"))
        SetLiteral(Me, "litBtnNouveau", L("newEntry"))
        SetLiteral(Me, "litBtnImprimer", L("imprimer"))

        ' Libellés des filtres
        SetLiteral(Me, "litLblDateFrom", L("lblDateFrom"))
        SetLiteral(Me, "litLblDateTo", L("lblDateTo"))
        SetLiteral(Me, "litLblJournal", L("lblJournal"))
        SetLiteral(Me, "litLblNumDe", L("lblNumDe"))
        SetLiteral(Me, "litLblNumA", L("lblNumA"))
        SetLiteral(Me, "litLblStatus", L("lblStatus"))
        SetLiteral(Me, "litLblSearch", L("lblSearch"))

        ' En-têtes de la grille
        SetLiteral(Me, "litColNoPiece", L("colNoPiece"))
        SetLiteral(Me, "litColDate", L("colDate"))
        SetLiteral(Me, "litColJournal", L("colJournal"))
        SetLiteral(Me, "litColLibelle", L("colLibelle"))
        SetLiteral(Me, "litColDebit", L("colDebit"))
        SetLiteral(Me, "litColCredit", L("colCredit"))
        SetLiteral(Me, "litColStatut", L("colStatut"))
        SetLiteral(Me, "litColActions", L("colActions"))

        ' Pied de page (totaux)
        SetLiteral(Me, "litFtEntries", L("ftEntries"))
        SetLiteral(Me, "litFtTotalDebit", L("ftTotalDebit"))
        SetLiteral(Me, "litFtTotalCredit", L("ftTotalCredit"))

        ' Message liste vide
        SetLiteral(Me, "litEmpty", L("empty"))
        SetLiteral(Me, "litParPage", L("parPage"))
        btnPrev.ToolTip = L("pagePrec")
        btnNext.ToolTip = L("pageSuiv")

        ' Contrôles serveur
        btnFilter.Text = L("filter")
        txtSearch.EmptyMessage = L("searchPh")
        txtNumDe.EmptyMessage = L("numDePh")
        txtNumA.EmptyMessage = L("numAPh")

        ' Items des combos
        Dim itAll = cbJournalFilter.Items.FindItemByValue("")
        If itAll IsNot Nothing Then itAll.Text = L("all")

        SetStatusItem("", L("all"))
        SetStatusItem("BROUILLON", L("draft"))
        SetStatusItem("VALIDEE", L("validated"))
        SetStatusItem("EXTOURNEE", L("reversed"))

        ' FAB « Nouvelle écriture »
        Dim fab As Control = FindDeep(Me, "fabNew")
        If TypeOf fab Is System.Web.UI.HtmlControls.HtmlControl Then
            CType(fab, System.Web.UI.HtmlControls.HtmlControl).Attributes("title") = L("newEntry")
        End If
        Dim imgFab As Control = FindDeep(Me, "imgFabNew")
        If TypeOf imgFab Is System.Web.UI.HtmlControls.HtmlControl Then
            CType(imgFab, System.Web.UI.HtmlControls.HtmlControl).Attributes("alt") = L("newEntry")
        End If
    End Sub

    Private Sub SetStatusItem(value As String, text As String)
        Dim it = cbStatusFilter.Items.FindItemByValue(value)
        If it IsNot Nothing Then it.Text = text
    End Sub

    ' =========================================================
    '  CHARGEMENT DU FILTRE JOURNAL (T130Journaux)
    ' =========================================================

    ''' <summary>
    ''' Charge la liste des journaux dans le combo de filtre.
    ''' L'item "(Tous)" reste défini en ASPX et n'est pas écrasé.
    ''' </summary>
    Sub LoadJournauxFilter()
        Dim p As New Collection
        p.Add(New SqlParameter("@CompanyGUID", Company()))

        Dim ds As DataSet = ExecuteSQLds("s0114Get_Journaux", p)
        If ds Is Nothing OrElse ds.Tables.Count = 0 Then Return

        For Each row As DataRow In ds.Tables(0).Rows
            cbJournalFilter.Items.Add(New RadComboBoxItem(
                row("DisplayName").ToString(),
                row("Id").ToString()))
        Next
    End Sub

    ' =========================================================
    '  CHARGEMENT DE LA LISTE DES ÉCRITURES
    ' =========================================================

    ''' <summary>
    ''' Charge les écritures depuis la BD selon les filtres.
    ''' Procédure : s0112SearchEcritures
    ''' Retourne : Id, NumeroPiece, DateEcriture, JournauxId, JournalCode, JournalLibelle,
    '''            Libelle, Statut, SourceType, TotalDebit, TotalCredit, Created
    ''' </summary>
    Sub BindList()
        Dim p As New Collection
        p.Add(New SqlParameter("@CompanyGUID", Company()))
        p.Add(New SqlParameter("@DateFrom",
            If(dpDateFrom.SelectedDate.HasValue,
               CType(dpDateFrom.SelectedDate.Value, Object), DBNull.Value)))
        p.Add(New SqlParameter("@DateTo",
            If(dpDateTo.SelectedDate.HasValue,
               CType(dpDateTo.SelectedDate.Value, Object), DBNull.Value)))
        p.Add(New SqlParameter("@JournauxId",
            If(String.IsNullOrEmpty(cbJournalFilter.SelectedValue),
               CType(DBNull.Value, Object), CInt(cbJournalFilter.SelectedValue))))
        p.Add(New SqlParameter("@Statut",
            If(String.IsNullOrEmpty(cbStatusFilter.SelectedValue),
               CType(DBNull.Value, Object), cbStatusFilter.SelectedValue)))
        p.Add(New SqlParameter("@Search",
            If(String.IsNullOrEmpty(txtSearch.Text),
               CType(DBNull.Value, Object), txtSearch.Text.Trim())))
        ' T473 : numéro de pièce de / à
        p.Add(New SqlParameter("@NumeroDe",
            If(String.IsNullOrWhiteSpace(txtNumDe.Text), CType(DBNull.Value, Object), txtNumDe.Text.Trim())))
        p.Add(New SqlParameter("@NumeroA",
            If(String.IsNullOrWhiteSpace(txtNumA.Text), CType(DBNull.Value, Object), txtNumA.Text.Trim())))

        Dim ds As DataSet = ExecuteSQLds("s0112SearchEcritures", p)

        If ds Is Nothing OrElse ds.Tables.Count = 0 OrElse ds.Tables(0).Rows.Count = 0 Then
            rpEcritures.DataSource = Nothing
            rpEcritures.DataBind()
            pnlEmpty.Visible = True
            pnlPager.Visible = False
            PageCourante = 0
            lblCount.Text = "0"
            lblTotalDebit.Text = "0.00"
            lblTotalCredit.Text = "0.00"
            hidImpr.Value = ""
            Return
        End If

        pnlEmpty.Visible = False
        LierPage(ds.Tables(0))
        RemplirImpression(ds.Tables(0))

        ' Totaux pied de page
        Dim totD As Double = ds.Tables(0).AsEnumerable().Sum(
            Function(r) If(IsDBNull(r("TotalDebit")), 0D, Convert.ToDouble(r("TotalDebit"))))
        Dim totC As Double = ds.Tables(0).AsEnumerable().Sum(
            Function(r) If(IsDBNull(r("TotalCredit")), 0D, Convert.ToDouble(r("TotalCredit"))))

        lblCount.Text = ds.Tables(0).Rows.Count.ToString()
        lblTotalDebit.Text = totD.ToString("N2")
        lblTotalCredit.Text = totC.ToString("N2")
    End Sub

    ''' <summary>
    ''' Bouton Imprimer : toutes les écritures filtrées (pas seulement la page affichée)
    ''' et le résumé des filtres, en JSON dans hidImpr ; la page d'impression est montée en JS.
    ''' </summary>
    Private Sub RemplirImpression(dt As DataTable)
        Dim lignes As New List(Of Object)
        For Each r As DataRow In dt.Rows
            lignes.Add(New With {
                .p = Convert.ToString(r("NumeroPiece")),
                .dt = If(IsDBNull(r("DateEcriture")), "", CDate(r("DateEcriture")).ToString("yyyy-MM-dd")),
                .j = Convert.ToString(r("JournalCode")),
                .l = Convert.ToString(r("Libelle")),
                .d = If(IsDBNull(r("TotalDebit")), 0D, Convert.ToDecimal(r("TotalDebit"))),
                .c = If(IsDBNull(r("TotalCredit")), 0D, Convert.ToDecimal(r("TotalCredit"))),
                .s = GetStatutLabel(r("Statut"))})
        Next

        Dim filtres As New List(Of String)
        Dim du As String = If(dpDateFrom.SelectedDate.HasValue, dpDateFrom.SelectedDate.Value.ToString("yyyy-MM-dd"), "…")
        Dim au As String = If(dpDateTo.SelectedDate.HasValue, dpDateTo.SelectedDate.Value.ToString("yyyy-MM-dd"), "…")
        filtres.Add(String.Format(L("imprPeriode"), du, au))
        If Not String.IsNullOrEmpty(cbJournalFilter.SelectedValue) Then filtres.Add(L("lblJournal") & " : " & cbJournalFilter.Text)
        If Not String.IsNullOrWhiteSpace(txtNumDe.Text) OrElse Not String.IsNullOrWhiteSpace(txtNumA.Text) Then
            filtres.Add(L("lblNumDe") & " " & txtNumDe.Text.Trim() & " " & L("lblNumA") & " " & txtNumA.Text.Trim())
        End If
        If Not String.IsNullOrEmpty(cbStatusFilter.SelectedValue) Then filtres.Add(L("lblStatus") & " : " & cbStatusFilter.Text)
        If Not String.IsNullOrWhiteSpace(txtSearch.Text) Then filtres.Add(L("searchPh").TrimEnd("."c) & " : « " & txtSearch.Text.Trim() & " »")

        hidImpr.Value = Newtonsoft.Json.JsonConvert.SerializeObject(New With {
            .compagnie = CompanyName,
            .filtres = String.Join(" · ", filtres),
            .lignes = lignes})
    End Sub

    ' =========================================================
    '  FILTRER / SUPPRIMER
    ' =========================================================

    Private Sub btnFilter_Click(sender As Object, e As EventArgs) Handles btnFilter.Click
        ' Retour de la fenêtre d'édition (garderPage) : on reste sur la même page.
        If Request("__EVENTARGUMENT") <> "garderPage" Then PageCourante = 0
        MemoriserDates()
        BindList()
    End Sub

    ' Une date choisie dans le calendrier : la liste suit tout de suite, et la période est retenue.
    Private Sub dpDate_SelectedDateChanged(sender As Object, e As Telerik.Web.UI.Calendar.SelectedDateChangedEventArgs) Handles dpDateFrom.SelectedDateChanged, dpDateTo.SelectedDateChanged
        PageCourante = 0
        MemoriserDates()
        BindList()
    End Sub

    ' =========================================================
    '  PAGINATION (T475) — la recherche rend toutes les écritures filtrées (les
    '  totaux du pied portent sur l'ensemble) ; la grille n'en montre qu'une page.
    ' =========================================================

    Private Const CleTaillePage As String = "JOURNAUX_TAILLE_PAGE"

    Private Property PageCourante As Integer
        Get
            Return If(ViewState("Page") Is Nothing, 0, CInt(ViewState("Page")))
        End Get
        Set(value As Integer)
            ViewState("Page") = value
        End Set
    End Property

    Private ReadOnly Property TaillePage As Integer
        Get
            Dim n As Integer
            If Integer.TryParse(ddlTaille.SelectedValue, n) AndAlso n > 0 Then Return n
            Return 50
        End Get
    End Property

    Private Class PageLien
        Public Property Texte As String
        Public Property Page As Integer
        Public Property Courant As Boolean
        Public Property Ellipse As Boolean
    End Class

    Private Sub LierPage(dt As DataTable)
        Dim total As Integer = dt.Rows.Count
        Dim taille As Integer = TaillePage
        Dim nbPages As Integer = CInt(Math.Ceiling(total / CDbl(taille)))
        Dim page As Integer = Math.Max(0, Math.Min(PageCourante, nbPages - 1))
        PageCourante = page

        Dim pds As New PagedDataSource With {.DataSource = dt.DefaultView, .AllowPaging = True, .PageSize = taille, .CurrentPageIndex = page}
        rpEcritures.DataSource = pds
        rpEcritures.DataBind()

        Dim debut As Integer = page * taille + 1
        Dim fin As Integer = Math.Min(total, (page + 1) * taille)
        litPageInfo.Text = Server.HtmlEncode(String.Format(L("pageInfo"), debut, fin, total))
        pnlPager.Visible = True

        btnPrev.CssClass = If(page = 0, "pg off", "pg")
        btnNext.CssClass = If(page >= nbPages - 1, "pg off", "pg")

        ' Les numéros : la première, la dernière et deux de part et d'autre de la page courante.
        Dim liens As New List(Of PageLien)
        Dim precedent As Integer = -1
        For i As Integer = 0 To nbPages - 1
            If i = 0 OrElse i = nbPages - 1 OrElse Math.Abs(i - page) <= 2 Then
                If precedent >= 0 AndAlso i - precedent > 1 Then liens.Add(New PageLien With {.Ellipse = True, .Texte = "", .Page = -1})
                liens.Add(New PageLien With {.Texte = (i + 1).ToString(), .Page = i, .Courant = (i = page)})
                precedent = i
            End If
        Next
        rpPages.DataSource = liens
        rpPages.DataBind()
    End Sub

    Protected Sub Pager_Command(sender As Object, e As CommandEventArgs)
        Dim a As String = Convert.ToString(e.CommandArgument)
        Dim n As Integer
        If a = "prev" Then
            PageCourante = Math.Max(0, PageCourante - 1)
        ElseIf a = "next" Then
            PageCourante += 1          ' LierPage ramène à la dernière page au besoin
        ElseIf Integer.TryParse(a, n) AndAlso n >= 0 Then
            PageCourante = n
        End If
        BindList()
    End Sub

    Private Sub ddlTaille_SelectedIndexChanged(sender As Object, e As EventArgs) Handles ddlTaille.SelectedIndexChanged
        PageCourante = 0
        EnregistrerPreference(CleTaillePage, ddlTaille.SelectedValue)
        BindList()
    End Sub

    Private Sub RestaurerTaille()
        Dim v As String = LirePreference(CleTaillePage)
        If ddlTaille.Items.FindByValue(v) IsNot Nothing Then ddlTaille.SelectedValue = v
    End Sub

    Private Function LirePreference(cle As String) As String
        Try
            Dim p As New Collection
            p.Add(New SqlParameter("@UserId", UserId))
            p.Add(New SqlParameter("@CompanyGUID", Company()))
            p.Add(New SqlParameter("@Rapport", cle))
            Dim ds As DataSet = ExecuteSQLds("s1087GetPreferenceRapport", p)
            If ds Is Nothing OrElse ds.Tables.Count = 0 OrElse ds.Tables(0).Rows.Count = 0 Then Return ""
            Return Convert.ToString(ds.Tables(0).Rows(0)("Valeur"))
        Catch
            Return ""
        End Try
    End Function

    Private Sub EnregistrerPreference(cle As String, valeur As String)
        Try
            Dim p As New Collection
            p.Add(New SqlParameter("@UserId", UserId))
            p.Add(New SqlParameter("@CompanyGUID", Company()))
            p.Add(New SqlParameter("@Rapport", cle))
            p.Add(New SqlParameter("@Valeur", valeur))
            ExecuteSQLds("s1088SavePreferenceRapport", p)
        Catch
            ' Une préférence non enregistrée n'empêche pas la liste.
        End Try
    End Sub

    ' =========================================================
    '  DATES MÉMORISÉES — par usager et par compagnie (T455, s1087 / s1088)
    '  Valeur : « aaaa-mm-jj|aaaa-mm-jj » ; un côté vide = pas de borne.
    ' =========================================================

    Private Const ClePreferenceDates As String = "JOURNAUX_DATES"

    Private Sub RestaurerDates()
        Try
            Dim p As New Collection
            p.Add(New SqlParameter("@UserId", UserId))
            p.Add(New SqlParameter("@CompanyGUID", Company()))
            p.Add(New SqlParameter("@Rapport", ClePreferenceDates))
            Dim ds As DataSet = ExecuteSQLds("s1087GetPreferenceRapport", p)
            If ds Is Nothing OrElse ds.Tables.Count = 0 OrElse ds.Tables(0).Rows.Count = 0 Then Return
            Dim morceaux() As String = Convert.ToString(ds.Tables(0).Rows(0)("Valeur")).Split("|"c)
            If morceaux.Length <> 2 Then Return
            dpDateFrom.SelectedDate = LireDate(morceaux(0))
            dpDateTo.SelectedDate = LireDate(morceaux(1))
        Catch
            ' Sans préférence lisible, on garde le mois en cours.
        End Try
    End Sub

    Private Shared Function LireDate(s As String) As Date?
        Dim d As Date
        If Date.TryParseExact(s.Trim(), "yyyy-MM-dd", Globalization.CultureInfo.InvariantCulture, Globalization.DateTimeStyles.None, d) Then Return d
        Return Nothing
    End Function

    Private Sub MemoriserDates()
        Try
            Dim inv = Globalization.CultureInfo.InvariantCulture
            Dim valeur As String =
                If(dpDateFrom.SelectedDate.HasValue, dpDateFrom.SelectedDate.Value.ToString("yyyy-MM-dd", inv), "") & "|" &
                If(dpDateTo.SelectedDate.HasValue, dpDateTo.SelectedDate.Value.ToString("yyyy-MM-dd", inv), "")
            Dim p As New Collection
            p.Add(New SqlParameter("@UserId", UserId))
            p.Add(New SqlParameter("@CompanyGUID", Company()))
            p.Add(New SqlParameter("@Rapport", ClePreferenceDates))
            p.Add(New SqlParameter("@Valeur", valeur))
            ExecuteSQLds("s1088SavePreferenceRapport", p)
        Catch
            ' Une préférence non enregistrée n'empêche pas la liste.
        End Try
    End Sub

    Private Sub rpEcritures_ItemCommand(source As Object, e As RepeaterCommandEventArgs) Handles rpEcritures.ItemCommand
        If e.CommandName = "DeleteEcriture" Then
            Dim id As Integer = Convert.ToInt32(e.CommandArgument)
            If Not Appartient("ECRITURE", id) Then Return

            Try
                Dim p As New Collection
                p.Add(New SqlParameter("@EcritureId", id))
                ExecuteSQL("s0113DeleteEcriture", p)
            Catch ex As Exception
                Dim safe As String = ex.Message.Replace("'", "\'").Replace(Chr(13), " ").Replace(Chr(10), " ")
                ScriptManager.RegisterStartupScript(Page, Page.GetType(),
                    "alert_" & Guid.NewGuid().ToString("N"),
                    "showAppMessage('" & L("errorPrefix").Replace("'", "\'") & safe & "');", True)
                Return
            End Try

            BindList()
        End If
    End Sub

    ' =========================================================
    '  HELPERS POUR LE BINDING (appelés depuis l'ASPX)
    ' =========================================================

    ''' <summary>
    ''' Retourne le label affiché pour un statut.
    ''' </summary>
    Public Function GetStatutLabel(statut As Object) As String
        Dim s As String = If(IsDBNull(statut) OrElse statut Is Nothing, "BROUILLON", statut.ToString())
        Select Case s
            Case "VALIDEE" : Return L("validated")
            Case "EXTOURNEE" : Return L("reversed")
            Case Else : Return L("draft")
        End Select
    End Function

    ''' <summary>
    ''' Retourne la classe CSS du badge selon le statut.
    ''' </summary>
    Public Function GetStatutCssClass(statut As Object) As String
        Dim s As String = If(IsDBNull(statut) OrElse statut Is Nothing, "BROUILLON", statut.ToString())
        Select Case s
            Case "VALIDEE" : Return "badge-validee"
            Case "EXTOURNEE" : Return "badge-extournee"
            Case Else : Return "badge-brouillon"
        End Select
    End Function

    ''' <summary>
    ''' Indique si l'écriture peut être supprimée.
    ''' Seules les écritures BROUILLON manuelles peuvent être supprimées.
    ''' </summary>
    Public Function CanDelete(statut As Object) As Boolean
        Dim s As String = If(IsDBNull(statut) OrElse statut Is Nothing, "BROUILLON", statut.ToString())
        Return (s = "BROUILLON")
    End Function

    ''' <summary>
    ''' Affiche un petit badge à côté du libellé pour indiquer la source
    ''' (FACTURE_CLIENT, FACTURE_FOURN, REGLEMENT, MANUEL).
    ''' </summary>
    Public Function RenderSourceBadge(sourceType As Object) As String
        If IsDBNull(sourceType) OrElse sourceType Is Nothing Then Return ""
        Dim s As String = sourceType.ToString()

        Select Case s
            Case "FACTURE_CLIENT" : Return "<span class='badge-source'>" & L("srcClient") & "</span>"
            Case "FACTURE_FOURN" : Return "<span class='badge-source'>" & L("srcFourn") & "</span>"
            Case "REGLEMENT" : Return "<span class='badge-source'>" & L("srcReglement") & "</span>"
            Case "MANUEL" : Return ""   ' pas de badge pour les écritures manuelles (cas par défaut)
            Case Else : Return ""
        End Select
    End Function

    ' =========================================================
    '  LOCALISATION (fr/en/es)
    ' =========================================================

    ''' <summary>Traductions de l'écran Journaux (fr/en/es).</summary>
    Protected Function L(key As String) As String
        Dim lang As String = CurrentLang
        Select Case key
            ' Tête de page
            Case "rubrique" : Return Choose3(lang, "Comptabilité", "Accounting", "Contabilidad")
            Case "titre" : Return Choose3(lang, "Journaux", "Journals", "Diarios")
            Case "sousTitre" : Return Choose3(lang, "Toutes vos écritures, passées automatiquement à partir de vos ventes, de vos achats et de vos règlements.", "All your entries, posted automatically from your sales, purchases and payments.", "Todos sus asientos, contabilizados automáticamente a partir de sus ventas, compras y pagos.")
            ' Filtres
            Case "lblDateFrom" : Return Choose3(lang, "Date de", "Date from", "Fecha desde")
            Case "lblDateTo" : Return Choose3(lang, "Date à", "Date to", "Fecha hasta")
            Case "lblNumDe" : Return Choose3(lang, "No pièce de", "Voucher no. from", "N.º comprobante desde")
            Case "lblNumA" : Return Choose3(lang, "à", "to", "hasta")
            Case "numDePh" : Return Choose3(lang, "ex. 1050", "e.g. 1050", "p. ej. 1050")
            Case "numAPh" : Return Choose3(lang, "ex. 1099", "e.g. 1099", "p. ej. 1099")
            Case "lblJournal" : Return Choose3(lang, "Journal", "Journal", "Diario")
            Case "lblStatus" : Return Choose3(lang, "Statut", "Status", "Estado")
            Case "lblSearch" : Return Choose3(lang, "Recherche (no pièce, libellé)", "Search (voucher no., description)", "Buscar (n.º comprobante, descripción)")
            Case "searchPh" : Return Choose3(lang, "Rechercher...", "Search...", "Buscar...")
            Case "filter" : Return Choose3(lang, "Filtrer", "Filter", "Filtrar")
            Case "all" : Return Choose3(lang, "(Tous)", "(All)", "(Todos)")
            ' Statuts
            Case "draft" : Return Choose3(lang, "Brouillon", "Draft", "Borrador")
            Case "validated" : Return Choose3(lang, "Validée", "Validated", "Validado")
            Case "reversed" : Return Choose3(lang, "Extournée", "Reversed", "Reversado")
            ' En-têtes de grille
            Case "colNoPiece" : Return Choose3(lang, "No pièce", "Voucher no.", "N.º comprobante")
            Case "colDate" : Return Choose3(lang, "Date", "Date", "Fecha")
            Case "colJournal" : Return Choose3(lang, "Journal", "Journal", "Diario")
            Case "colLibelle" : Return Choose3(lang, "Libellé", "Description", "Descripción")
            Case "colDebit" : Return Choose3(lang, "Débit", "Debit", "Débito")
            Case "colCredit" : Return Choose3(lang, "Crédit", "Credit", "Crédito")
            Case "colStatut" : Return Choose3(lang, "Statut", "Status", "Estado")
            Case "colActions" : Return Choose3(lang, "Actions", "Actions", "Acciones")
            ' Pied de page
            Case "pageInfo" : Return Choose3(lang, "{0}–{1} sur {2}", "{0}–{1} of {2}", "{0}–{1} de {2}")
            Case "parPage" : Return Choose3(lang, "Par page", "Per page", "Por página")
            Case "pagePrec" : Return Choose3(lang, "Page précédente", "Previous page", "Página anterior")
            Case "pageSuiv" : Return Choose3(lang, "Page suivante", "Next page", "Página siguiente")
            Case "ftEntries" : Return Choose3(lang, "écriture(s)", "entry(ies)", "asiento(s)")
            Case "ftTotalDebit" : Return Choose3(lang, "Total Débit :", "Total debit:", "Total débito:")
            Case "ftTotalCredit" : Return Choose3(lang, "Total Crédit :", "Total credit:", "Total crédito:")
            ' Liste vide
            Case "empty" : Return Choose3(lang, "Aucune écriture trouvée pour ces critères.", "No entry found for these criteria.", "No se encontró ningún asiento con estos criterios.")
            ' Actions / fenêtre
            Case "newEntry" : Return Choose3(lang, "Nouvelle écriture", "New entry", "Nuevo asiento")
            Case "imprimer" : Return Choose3(lang, "🖨 Imprimer", "🖨 Print", "🖨 Imprimir")
            Case "imprTotal" : Return Choose3(lang, "Total", "Total", "Total")
            Case "imprLe" : Return Choose3(lang, "Imprimé le", "Printed on", "Impreso el")
            Case "imprPeriode" : Return Choose3(lang, "Du {0} au {1}", "From {0} to {1}", "Del {0} al {1}")
            Case "imprVide" : Return Choose3(lang, "Aucune écriture à imprimer pour ces critères.", "No entry to print for these criteria.", "Ningún asiento que imprimir para estos criterios.")
            Case "imprBloque" : Return Choose3(lang, "Le navigateur a bloqué la fenêtre d’impression : autorisez les fenêtres pour cette page.", "The browser blocked the print window: allow pop-ups for this page.", "El navegador bloqueó la ventana de impresión: permita las ventanas emergentes para esta página.")
            Case "editEntry" : Return Choose3(lang, "Modifier l'écriture", "Edit entry", "Editar asiento")
            Case "edit" : Return Choose3(lang, "Modifier", "Edit", "Editar")
            Case "delete" : Return Choose3(lang, "Supprimer", "Delete", "Eliminar")
            Case "confirmDelete" : Return Choose3(lang, "Supprimer cette écriture ?", "Delete this entry?", "¿Eliminar este asiento?")
            ' Badges source
            Case "srcClient" : Return Choose3(lang, "Fact. client", "Cust. inv.", "Fact. cliente")
            Case "srcFourn" : Return Choose3(lang, "Fact. fourn.", "Supp. inv.", "Fact. prov.")
            Case "srcReglement" : Return Choose3(lang, "Règlement", "Payment", "Pago")
            ' Messages
            Case "errorPrefix" : Return Choose3(lang, "Erreur : ", "Error: ", "Error: ")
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

    Private Shared Sub SetLiteral(root As Control, id As String, text As String)
        Dim lit = TryCast(FindDeep(root, id), Literal)
        If lit IsNot Nothing Then lit.Text = text
    End Sub

    Private Shared Function FindDeep(root As Control, id As String) As Control
        If root Is Nothing Then Return Nothing
        Dim direct As Control = root.FindControl(id)
        If direct IsNot Nothing Then Return direct
        For Each ch As Control In root.Controls
            Dim r As Control = FindDeep(ch, id)
            If r IsNot Nothing Then Return r
        Next
        Return Nothing
    End Function

End Class