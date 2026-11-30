Imports System.Data
Imports System.Data.SqlClient
Imports System.Globalization
Imports Telerik.Web.UI

''' <summary>
''' Abonnements › Gestion des cabinets : les cabinets du portail comptable (T331),
''' inscrits depuis la page d'accueil ou créés ici. Liste avec recherche et filtre
''' (s1044) ; fiche en fenêtre (wbfCabinetPortailEdit.aspx). L'annuaire des cabinets
''' certifiés (T319) reste dans wbfCabinets.aspx.
''' </summary>
Public Class wbfCabinetsPortail
    Inherits clsData

    Protected WithEvents lnkRafraichir As LinkButton
    Protected WithEvents tbSearch As TextBox
    Protected WithEvents ddlFiltre As DropDownList
    Protected WithEvents btnSearch As Button
    Protected WithEvents btnClear As Button
    Protected WithEvents rlvCabinets As RadListView

    Protected Sub Page_Load(ByVal sender As Object, ByVal e As System.EventArgs) Handles Me.Load
        If Not IsPostBack Then rlvCabinets.Rebind()
        ClientScript.RegisterClientScriptBlock(Me.GetType(), "rafraichirCabinets",
            "function rafraichirCabinets(){" & ClientScript.GetPostBackEventReference(lnkRafraichir, "") & ";}", True)
    End Sub

    Private Sub rlvCabinets_NeedDataSource(sender As Object, e As RadListViewNeedDataSourceEventArgs) Handles rlvCabinets.NeedDataSource
        Dim p As New Collection
        p.Add(New SqlParameter("@Search", tbSearch.Text.Trim()))
        p.Add(New SqlParameter("@Filtre", ddlFiltre.SelectedValue))
        Dim ds As DataSet = ExecuteSQLds("s1044GetCabinetsPortail", p)
        rlvCabinets.DataSource = If(ds Is Nothing OrElse ds.Tables.Count = 0, Nothing, ds.Tables(0))
    End Sub

    Private Sub Rechercher(sender As Object, e As EventArgs) Handles btnSearch.Click, ddlFiltre.SelectedIndexChanged
        rlvCabinets.Rebind()
    End Sub

    Private Sub btnClear_Click(sender As Object, e As EventArgs) Handles btnClear.Click
        tbSearch.Text = ""
        ddlFiltre.SelectedIndex = 0
        rlvCabinets.Rebind()
    End Sub

    Private Sub lnkRafraichir_Click(sender As Object, e As EventArgs) Handles lnkRafraichir.Click
        rlvCabinets.Rebind()
    End Sub

    ' ---------------------------------------------------------------- rendu
    Public Function S(o As Object) As String
        If o Is Nothing OrElse o Is DBNull.Value Then Return ""
        Return o.ToString()
    End Function

    ''' <summary>Sous le nom : le responsable, le courriel (lien), le téléphone, la ville.</summary>
    Public Function GetMeta(resp As Object, courriel As Object, tel As Object, ville As Object) As String
        Dim parts As New List(Of String)
        If S(resp) <> "" Then parts.Add(Server.HtmlEncode(S(resp)))
        If S(courriel) <> "" Then parts.Add("<a href=""mailto:" & Server.HtmlEncode(S(courriel)) & """>" & Server.HtmlEncode(S(courriel)) & "</a>")
        If S(tel) <> "" Then parts.Add(Server.HtmlEncode(S(tel)))
        If S(ville) <> "" Then parts.Add(Server.HtmlEncode(S(ville)))
        Return String.Join(" · ", parts)
    End Function

    ''' <summary>Membres actifs, puis un badge pour ceux qui n'ont pas encore activé leur compte.</summary>
    Public Function GetMembres(actifs As Object, attente As Object) As String
        Dim h As String = S(actifs)
        If Convert.ToInt32(attente) > 0 Then h &= " <span class=""badge attente"">" & S(attente) & " en attente</span>"
        Return h
    End Function

    Public Function DateCourte(o As Object, utc As Boolean) As String
        If o Is Nothing OrElse o Is DBNull.Value Then Return "—"
        Dim d As Date = Convert.ToDateTime(o)
        If utc Then d = Date.SpecifyKind(d, DateTimeKind.Utc).ToLocalTime()
        Return d.ToString("yyyy-MM-dd", CultureInfo.InvariantCulture)
    End Function

End Class
