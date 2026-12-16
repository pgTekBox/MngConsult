Imports System.Data
Imports System.Data.SqlClient

''' <summary>
''' Console d'admin → « Transmissions au gouvernement » (T515) : les déclarations de taxes et
''' remises DAS « transmises » depuis l'ERP (T514TransmissionGouv). En attendant les autorisations
''' de Revenu Québec et de l'ARC, c'est une simulation par courriel ; chaque ligne montre le
''' numéro de confirmation et le code de paiement (SIM-), et se déplie sur le contenu JSON.
''' Filtres dans l'adresse : t = tous | taxe | das ; j = 30 | 90 | 0 (toutes les dates).
''' </summary>
Public Class wbfTransmissionsGouv
    Inherits clsData

    Protected WithEvents lnkTous As System.Web.UI.WebControls.HyperLink
    Protected WithEvents lnkTaxe As System.Web.UI.WebControls.HyperLink
    Protected WithEvents lnkDas As System.Web.UI.WebControls.HyperLink
    Protected WithEvents lnkJ30 As System.Web.UI.WebControls.HyperLink
    Protected WithEvents lnkJ90 As System.Web.UI.WebControls.HyperLink
    Protected WithEvents lnkJ0 As System.Web.UI.WebControls.HyperLink
    Protected WithEvents litNb As System.Web.UI.WebControls.Literal
    Protected WithEvents litNbTaxe As System.Web.UI.WebControls.Literal
    Protected WithEvents litNbDas As System.Web.UI.WebControls.Literal
    Protected WithEvents litNbCnesst As System.Web.UI.WebControls.Literal
    Protected WithEvents lnkCnesst As System.Web.UI.WebControls.HyperLink
    Protected WithEvents litTotal As System.Web.UI.WebControls.Literal
    Protected WithEvents litCies As System.Web.UI.WebControls.Literal
    Protected WithEvents litSansCourriel As System.Web.UI.WebControls.Literal
    Protected WithEvents pnlListe As System.Web.UI.WebControls.Panel
    Protected WithEvents litListe As System.Web.UI.WebControls.Literal
    Protected WithEvents pnlVide As System.Web.UI.WebControls.Panel

    Private ReadOnly Property TypeFiltre As String
        Get
            Dim t As String = If(Request.QueryString("t"), "").Trim().ToLowerInvariant()
            Return If(t = "taxe" OrElse t = "das" OrElse t = "cnesst", t, "tous")
        End Get
    End Property

    Private ReadOnly Property Jours As Integer
        Get
            Dim j As Integer
            If Integer.TryParse(Request.QueryString("j"), j) AndAlso (j = 0 OrElse j = 30 OrElse j = 90) Then Return j
            Return 90
        End Get
    End Property

    Private Function Adresse(t As String, j As Integer) As String
        Return "wbfTransmissionsGouv.aspx?t=" & t & "&j=" & j
    End Function

    Protected Sub Page_Load(sender As Object, e As EventArgs) Handles Me.Load
        If IsPostBack Then Return
        For Each x In {New With {.l = lnkTous, .t = "tous"}, New With {.l = lnkTaxe, .t = "taxe"}, New With {.l = lnkDas, .t = "das"}, New With {.l = lnkCnesst, .t = "cnesst"}}
            x.l.NavigateUrl = Adresse(x.t, Jours) : x.l.CssClass = If(TypeFiltre = x.t, "on", "")
        Next
        For Each x In {New With {.l = lnkJ30, .j = 30}, New With {.l = lnkJ90, .j = 90}, New With {.l = lnkJ0, .j = 0}}
            x.l.NavigateUrl = Adresse(TypeFiltre, x.j) : x.l.CssClass = If(Jours = x.j, "on", "")
        Next
        Charger()
    End Sub

    Private Sub Charger()
        Dim t As DataTable = Nothing
        Try
            Dim p As New Collection
            p.Add(New SqlParameter("@Type", If(TypeFiltre = "tous", CObj(DBNull.Value), TypeFiltre.ToUpperInvariant())))
            p.Add(New SqlParameter("@Jours", Jours))
            Dim ds As DataSet = ExecuteSQLds("s1140ListTransmissionsGouvAdmin", p)
            If ds IsNot Nothing AndAlso ds.Tables.Count > 0 Then t = ds.Tables(0)
        Catch ex As Exception
            litListe.Text = "<div class=""tg-vide"">" & Server.HtmlEncode(ex.Message) & "</div>"
            Return
        End Try
        If t Is Nothing OrElse t.Rows.Count = 0 Then
            pnlListe.Visible = False : pnlVide.Visible = True
            litNb.Text = "0" : litNbTaxe.Text = "0" : litNbDas.Text = "0" : litNbCnesst.Text = "0" : litTotal.Text = Montant(0D) : litCies.Text = "0" : litSansCourriel.Text = "0"
            Return
        End If

        Dim H = Function(o As Object) Server.HtmlEncode(If(o Is Nothing OrElse IsDBNull(o), "", Convert.ToString(o)))
        Dim nbTaxe, nbDas, nbCnesst, sansCourriel As Integer, total As Decimal = 0D
        Dim cies As New HashSet(Of String)
        Dim sb As New Text.StringBuilder()
        For Each r As DataRow In t.Rows
            Dim type As String = Convert.ToString(r("Type"))
            Dim annulee As Boolean = Convert.ToString(r("Statut")) = "ANNULEE"   ' (T518/T519) réinitialisée pour un test
            If type = "TAXE" Then nbTaxe += 1 Else If type = "CNESST" Then nbCnesst += 1 Else nbDas += 1
            If IsDBNull(r("MailId")) Then sansCourriel += 1
            If Not annulee Then total += Convert.ToDecimal(r("Montant"))
            cies.Add(Convert.ToString(r("CompanyGUID")))
            Dim periode As String = If(IsDBNull(r("Debut")), "", CDate(r("Debut")).ToString("yyyy-MM-dd") & " → ") & If(IsDBNull(r("Fin")), "", CDate(r("Fin")).ToString("yyyy-MM-dd"))
            Dim cie As String = Convert.ToString(r("Compagnie"))
            If cie = "" Then cie = Convert.ToString(r("CompanyGUID"))

            sb.Append("<details><summary>")
            sb.Append("<span class=""dt"">").Append(H(CDate(r("TransmisLe")).ToString("yyyy-MM-dd HH:mm"))).Append("</span>")
            sb.Append("<span><span class=""st ").Append(If(type = "TAXE", "ok", "zero")).Append(""">").Append(If(type = "TAXE", "Taxes", If(type = "CNESST", "CNESST", "DAS"))).Append("</span>").
               Append(If(annulee, " <span class=""st err"" title=""Réinitialisée pour un test"">annulée</span>", "")).Append("</span>")
            sb.Append("<span>").Append(H(r("Organisme"))).Append("</span>")
            sb.Append("<span class=""cie"" title=""").Append(H(r("CompanyGUID"))).Append(""">").Append(H(cie)).Append("</span>")
            sb.Append("<span class=""dt"" title=""").Append(H(periode)).Append(""">").Append(H(If(IsDBNull(r("Fin")), "", "au " & CDate(r("Fin")).ToString("yyyy-MM-dd")))).Append("</span>")
            sb.Append("<span class=""num"">").Append(H(Montant(Convert.ToDecimal(r("Montant"))))).Append("</span>")
            sb.Append("<span class=""ch"">").Append(H(r("NumeroConfirmation"))).Append("</span>")
            sb.Append("<span class=""ch"">").Append(H(r("CodePaiement"))).Append("</span>")
            sb.Append("</summary><div class=""tg-detail"">")
            sb.Append("<div class=""meta"">Transmise par <b>").Append(H(If(IsDBNull(r("TransmisParNom")), "—", r("TransmisParNom")))).Append("</b> · période ").Append(H(periode)).
               Append(" · pièce ").Append(H(r("Cle"))).Append(" · ").Append(If(Convert.ToBoolean(r("Simulation")), "simulation", "réelle")).Append("</div>")
            sb.Append("<div class=""meta"">Courriel à <b>").Append(H(r("Destinataire"))).Append("</b> · ").
               Append(If(IsDBNull(r("MailId")), "<span class=""st err"">non mis en file</span>", "n° " & H(r("MailId")))).Append("</div>")
            sb.Append("<h4>Contenu transmis (JSON)</h4><pre>").Append(H(r("Contenu"))).Append("</pre>")
            sb.Append("</div></details>")
        Next
        litListe.Text = sb.ToString()
        litNb.Text = t.Rows.Count.ToString("N0")
        litNbTaxe.Text = nbTaxe.ToString("N0")
        litNbDas.Text = nbDas.ToString("N0")
        litNbCnesst.Text = nbCnesst.ToString("N0")
        litTotal.Text = Server.HtmlEncode(Montant(total))
        litCies.Text = cies.Count.ToString()
        litSansCourriel.Text = If(sansCourriel > 0, "<span style=""color:#A3261C"">" & sansCourriel & "</span>", "0")
    End Sub

    Private Shared Function Montant(m As Decimal) As String
        Return m.ToString("N2", Globalization.CultureInfo.GetCultureInfo("fr-CA")) & " $"
    End Function
End Class
