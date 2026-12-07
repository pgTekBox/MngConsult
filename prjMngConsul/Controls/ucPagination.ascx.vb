Imports System.Data
Imports System.Data.SqlClient
Imports System.Text

''' <summary>
''' Pagination d'une liste, réutilisable (Clients, Fournisseurs, Soumissions, Factures, Encaissements, Reçus) :
''' « 1–50 sur 1261 », ‹ 1 2 3 … 26 ›, et le choix « Par page » (8 à 200) mémorisé par usager et compagnie
''' sous la clé <see cref="Cle"/> (T455RapportPreference, s1087/s1088).
''' La page découpe ses données avec <see cref="Decouper"/> puis se relie quand <see cref="PageChanged"/> est levé.
''' Les clics renvoient un __doPostBack vers ce contrôle (IPostBackEventHandler) : sur une page à RadAjaxManager,
''' ajouter un AjaxSetting dont l'initiateur est ce contrôle.
''' </summary>
Public Class ucPagination
    Inherits clsDataUC
    Implements IPostBackEventHandler

    Private Shared ReadOnly TAILLES As Integer() = {8, 15, 20, 25, 50, 100, 200}
    Private Const TAILLE_DEFAUT As Integer = 50

    ''' <summary>Levé quand l'usager change de page ou de taille : la page doit relier sa liste.</summary>
    Public Event PageChanged As EventHandler

    ''' <summary>Clé de la préférence « Par page » de cet écran, ex. CLIENTS_TAILLE_PAGE.</summary>
    Public Property Cle As String

    ''' <summary>Nombre total de lignes (renseigné par Decouper ; gardé en ViewState pour les postbacks sans reliaison).</summary>
    Public Property Total As Integer
        Get
            Return If(ViewState("Total") Is Nothing, 0, CInt(ViewState("Total")))
        End Get
        Set(value As Integer)
            ViewState("Total") = value
        End Set
    End Property

    Public Property PageCourante As Integer
        Get
            Return If(ViewState("Page") Is Nothing, 0, CInt(ViewState("Page")))
        End Get
        Set(value As Integer)
            ViewState("Page") = Math.Max(0, value)
        End Set
    End Property

    ''' <summary>Lignes par page. La préférence est lue au premier besoin : la page peut découper
    ''' sa liste dans son propre Page_Load, qui passe AVANT le Load de ce contrôle.</summary>
    Public Property TaillePage As Integer
        Get
            If ViewState("Taille") Is Nothing Then
                Dim n As Integer
                ViewState("Taille") = If(Integer.TryParse(LirePreference(), n) AndAlso Array.IndexOf(TAILLES, n) >= 0, n, TAILLE_DEFAUT)
            End If
            Return CInt(ViewState("Taille"))
        End Get
        Set(value As Integer)
            ViewState("Taille") = value
        End Set
    End Property

    ''' <summary>Retour à la première page (nouvelle recherche, autre filtre).</summary>
    Public Sub Reinitialiser()
        PageCourante = 0
    End Sub

    Private ReadOnly Property NbPages As Integer
        Get
            Return Math.Max(1, CInt(Math.Ceiling(Total / CDbl(TaillePage))))
        End Get
    End Property

    ''' <summary>Retient le total et ramène la page courante dans les bornes ; rend l'indice de la 1re ligne.</summary>
    Private Function Borner(total_ As Integer) As Integer
        Total = total_
        PageCourante = Math.Min(PageCourante, NbPages - 1)
        Return PageCourante * TaillePage
    End Function

    ''' <summary>Les lignes de la page courante d'une table (même structure).</summary>
    Public Function Decouper(dt As DataTable) As DataTable
        If dt Is Nothing Then
            Total = 0
            Return Nothing
        End If
        Dim debut As Integer = Borner(dt.Rows.Count)
        Dim res As DataTable = dt.Clone()
        For i As Integer = debut To Math.Min(dt.Rows.Count, debut + TaillePage) - 1
            res.ImportRow(dt.Rows(i))
        Next
        Return res
    End Function

    ''' <summary>Les lignes de la page courante d'une vue (tri et filtre de la vue respectés).</summary>
    Public Function Decouper(dv As DataView) As DataTable
        If dv Is Nothing Then
            Total = 0
            Return Nothing
        End If
        Dim debut As Integer = Borner(dv.Count)
        Dim res As DataTable = dv.Table.Clone()
        For i As Integer = debut To Math.Min(dv.Count, debut + TaillePage) - 1
            res.ImportRow(dv(i).Row)
        Next
        Return res
    End Function

    ''' <summary>Les éléments de la page courante d'une liste.</summary>
    Public Function Decouper(Of T)(liste As IList(Of T)) As List(Of T)
        Dim n As Integer = If(liste Is Nothing, 0, liste.Count)
        Dim debut As Integer = Borner(n)
        Dim res As New List(Of T)
        For i As Integer = debut To Math.Min(n, debut + TaillePage) - 1
            res.Add(liste(i))
        Next
        Return res
    End Function


    Protected Overrides Sub OnPreRender(e As EventArgs)
        MyBase.OnPreRender(e)
        ' Garantit la présence de __doPostBack dans la page.
        Page.ClientScript.GetPostBackEventReference(Me, "")
        ' Le style va dans le <head> : posé dans la liste, une règle comme « .list-shell > * { display:block } »
        ' l'affichait en texte au bas de l'écran. Le <head> n'est pas renvoyé en AJAX : il reste du 1er affichage.
        If Page.Header IsNot Nothing AndAlso Page.Header.FindControl("stylePagination") Is Nothing Then
            Dim st As New System.Web.UI.HtmlControls.HtmlGenericControl("style") With {.ID = "stylePagination"}
            st.InnerHtml = CSS
            Page.Header.Controls.Add(st)
        End If
    End Sub

    ' display:flex et flex-direction:row !important : les listes Telerik posent « .fc-liste .list-shell > * { display:block } »
    ' et css/listvew.css « .list-shell > * { flex-direction:column } », plus forts qu'une classe seule.
    Private Const CSS As String =
        ".pg-barre{display:flex !important;flex-direction:row !important;flex-wrap:nowrap;align-items:center;justify-content:flex-start;gap:18px;white-space:nowrap;padding:12px 6px 4px;margin-top:8px;border-top:1px solid #E3E9F1;color:#44536E;font-size:14px}" &
        ".pg-barre .pages{display:flex;flex-wrap:nowrap;align-items:center;gap:4px;margin-left:auto}" &
        ".pg-barre .pg{display:inline-flex;align-items:center;justify-content:center;min-width:36px;height:36px;padding:0 10px;border:1px solid #D5DDE8;border-radius:999px;background:#fff;color:#0E1F3D;font:inherit;font-weight:700;cursor:pointer;box-sizing:border-box}" &
        ".pg-barre .pg:hover{background:#F2F5F9}" &
        ".pg-barre .pg.on{background:#1B4F9C;border-color:#1B4F9C;color:#fff;cursor:default}" &
        ".pg-barre .pg:disabled{opacity:.4;cursor:default}" &
        ".pg-barre .pg-gap{padding:0 4px;color:#94A3B8}" &
        ".pg-barre .taille{display:flex;align-items:center;gap:8px;font-weight:700}" &
        ".pg-barre .taille select{height:36px;padding:0 10px;border:1px solid #D5DDE8;border-radius:10px;background:#fff;font:inherit;color:#0E1F3D}"

    Public Sub RaisePostBackEvent(eventArgument As String) Implements IPostBackEventHandler.RaisePostBackEvent
        Dim a As String = If(eventArgument, "")
        Dim n As Integer
        If a.StartsWith("t:") Then
            If Integer.TryParse(a.Substring(2), n) AndAlso Array.IndexOf(TAILLES, n) >= 0 Then
                TaillePage = n
                PageCourante = 0
                EnregistrerPreference(n.ToString())
            End If
        ElseIf a.StartsWith("p:") Then
            If Integer.TryParse(a.Substring(2), n) Then PageCourante = n
        Else
            Return
        End If
        RaiseEvent PageChanged(Me, EventArgs.Empty)
    End Sub

    Protected Overrides Sub Render(writer As HtmlTextWriter)
        If Total <= 0 Then Return
        Dim page_ As Integer = PageCourante
        Dim nb As Integer = NbPages
        Dim taille As Integer = TaillePage
        Dim debut As Integer = page_ * taille + 1
        Dim fin As Integer = Math.Min(Total, (page_ + 1) * taille)

        Dim sb As New StringBuilder()
        sb.Append("<div class=""pg-barre"" id=""").Append(ClientID).Append(""">")
        sb.Append("<span class=""info"">").Append(Server.HtmlEncode(String.Format(L("info"), debut, fin, Total))).Append("</span>")
        sb.Append("<span class=""pages"">")
        Bouton(sb, "‹", page_ - 1, page_ = 0, False, L("prec"))
        Dim precedent As Integer = -1
        For i As Integer = 0 To nb - 1
            If i = 0 OrElse i = nb - 1 OrElse Math.Abs(i - page_) <= 2 Then
                If precedent >= 0 AndAlso i - precedent > 1 Then sb.Append("<span class=""pg-gap"">…</span>")
                Bouton(sb, (i + 1).ToString(), i, False, i = page_, "")
                precedent = i
            End If
        Next
        Bouton(sb, "›", page_ + 1, page_ >= nb - 1, False, L("suiv"))
        sb.Append("</span>")

        sb.Append("<span class=""taille"">").Append(Server.HtmlEncode(L("parPage")))
        Dim js As String = "__doPostBack(" & System.Web.HttpUtility.JavaScriptStringEncode(UniqueID, True) & ",'t:'+this.value)"
        sb.Append(" <select onchange=""").Append(Server.HtmlEncode(js)).Append(""">")
        For Each t As Integer In TAILLES
            sb.Append("<option value=""").Append(t).Append("""").Append(If(t = taille, " selected", "")).Append(">").Append(t).Append("</option>")
        Next
        sb.Append("</select></span></div>")
        writer.Write(sb.ToString())
    End Sub

    Private Sub Bouton(sb As StringBuilder, texte As String, page_ As Integer, desactive As Boolean, courant As Boolean, titre As String)
        sb.Append("<button type=""button"" class=""pg").Append(If(courant, " on", "")).Append("""")
        If titre <> "" Then sb.Append(" title=""").Append(Server.HtmlEncode(titre)).Append("""")
        If desactive OrElse courant Then
            sb.Append(If(desactive, " disabled", ""))
        Else
            sb.Append(" onclick=""").Append(Server.HtmlEncode(Page.ClientScript.GetPostBackEventReference(Me, "p:" & page_))).Append("""")
        End If
        sb.Append(">").Append(Server.HtmlEncode(texte)).Append("</button>")
    End Sub

    ' ---------------------------------------------------------------------
    ' Préférence « Par page »
    ' ---------------------------------------------------------------------

    Private Function LirePreference() As String
        If String.IsNullOrEmpty(Cle) Then Return ""
        Try
            Dim p As New Collection
            p.Add(New SqlParameter("@UserId", UserId))
            p.Add(New SqlParameter("@CompanyGUID", Company()))
            p.Add(New SqlParameter("@Rapport", Cle))
            Dim ds As DataSet = ExecuteSQLds("s1087GetPreferenceRapport", p)
            If ds Is Nothing OrElse ds.Tables.Count = 0 OrElse ds.Tables(0).Rows.Count = 0 Then Return ""
            Return Convert.ToString(ds.Tables(0).Rows(0)("Valeur"))
        Catch
            Return ""
        End Try
    End Function

    Private Sub EnregistrerPreference(valeur As String)
        If String.IsNullOrEmpty(Cle) Then Return
        Try
            Dim p As New Collection
            p.Add(New SqlParameter("@UserId", UserId))
            p.Add(New SqlParameter("@CompanyGUID", Company()))
            p.Add(New SqlParameter("@Rapport", Cle))
            p.Add(New SqlParameter("@Valeur", valeur))
            ExecuteSQLds("s1088SavePreferenceRapport", p)
        Catch
            ' Une préférence non enregistrée n'empêche pas la liste.
        End Try
    End Sub

    Private Function L(key As String) As String
        Dim lang As String = CurrentLang
        Select Case key
            Case "info" : Return Choose3(lang, "{0}–{1} sur {2}", "{0}–{1} of {2}", "{0}–{1} de {2}")
            Case "parPage" : Return Choose3(lang, "Par page", "Per page", "Por página")
            Case "prec" : Return Choose3(lang, "Page précédente", "Previous page", "Página anterior")
            Case "suiv" : Return Choose3(lang, "Page suivante", "Next page", "Página siguiente")
        End Select
        Return key
    End Function

    Private Shared Function Choose3(lang As String, fr As String, en As String, es As String) As String
        Select Case lang
            Case "en" : Return en
            Case "es" : Return es
            Case Else : Return fr
        End Select
    End Function

End Class
