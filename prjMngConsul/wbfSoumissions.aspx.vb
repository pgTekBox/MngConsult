Imports System.Data
Imports System.Data.SqlClient
Imports System.Globalization
Imports System.Linq
Imports System.Text
Imports Telerik.Web.UI

''' <summary>
''' Revenus › Soumissions (T468) : les soumissions (devis) de la compagnie.
''' À l'ouverture, les soumissions importées de QuickBooks Online (staging, import
''' Apideck) qui ne sont pas encore dans T468Soumission y sont recopiées (s1092,
''' idempotent). Quatre indicateurs, des puces de statut, une recherche, et une ligne
''' par soumission qui se déplie sur son détail ; une soumission facturée ouvre sa
''' facture dans la fiche habituelle. Une soumission ne touche pas au grand livre.
''' </summary>
Public Class wbfSoumissions
    Inherits clsData

    Private Shared ReadOnly STATUTS As String() = {"", "OUVERTE", "EXPIREE", "ACCEPTEE", "FACTUREE", "REFUSEE", "ANNULEE"}

    Private Property StatutChoisi As String
        Get
            Return If(TryCast(ViewState("StatutChoisi"), String), "")
        End Get
        Set(value As String)
            ViewState("StatutChoisi") = value
        End Set
    End Property

    Protected Sub Page_Load(ByVal sender As Object, ByVal e As System.EventArgs) Handles Me.Load
        If Not isAuthenticated Then
            Response.Redirect("~/Default.aspx")
            Return
        End If
        DirectCast(Master, SiteMaster).FondDePage = True
        litRubrique.Text = L("rubrique")
        litTitre.Text = L("titre")
        litSousTitre.Text = L("sousTitre")
        litTitreListe.Text = L("titreListe")
        tbSearch.Attributes("placeholder") = L("searchPh")
        btnNouveau.Text = L("nouveau")
        btnClear.ToolTip = L("clear")
        Page.Title = L("titre")
        If Not IsPostBack Then
            VerserImport()
            Charger()
        End If
    End Sub

    Private Sub btnSearch_Click(sender As Object, e As EventArgs) Handles btnSearch.Click
        pgListe.Reinitialiser()
        Charger()
    End Sub

    Private Sub btnClear_Click(sender As Object, e As EventArgs) Handles btnClear.Click
        tbSearch.Text = ""
        pgListe.Reinitialiser()
        Charger()
    End Sub

    ''' <summary>Un clic dans la pagination (page ou « Par page ») : la liste est refaite.</summary>
    Private Sub pgListe_PageChanged(sender As Object, e As EventArgs) Handles pgListe.PageChanged
        Charger()
    End Sub

    Private Sub Ram1_AjaxRequest(sender As Object, e As AjaxRequestEventArgs) Handles Ram1.AjaxRequest
        If e.Argument.StartsWith("statut:") Then
            Dim s As String = e.Argument.Substring(7)
            If STATUTS.Contains(s) Then StatutChoisi = s
            pgListe.Reinitialiser()
        End If
        Charger()
    End Sub

    ''' <summary>Les soumissions importées de QBO pas encore versées dans T468 (s1092).</summary>
    Private Sub VerserImport()
        Try
            Dim p As New Collection
            p.Add(New SqlParameter("@CompanyGUID", Company))
            ExecuteSQLds("s1092VerserSoumissionsImport", p)
        Catch
            ' Sans import (ou staging indisponible), la page montre ce qui est déjà versé.
        End Try
    End Sub

    ' ---------------------------------------------------------------------
    ' Données
    ' ---------------------------------------------------------------------
    Private Function Lire(recherche As String, statut As String) As List(Of DataRow)
        Dim p As New Collection
        p.Add(New SqlParameter("@CompanyGUID", Company))
        p.Add(New SqlParameter("@Search", recherche))
        p.Add(New SqlParameter("@Statut", statut))
        Dim ds As DataSet = ExecuteSQLds("s1093GetSoumissions", p)
        If ds Is Nothing OrElse ds.Tables.Count = 0 Then Return New List(Of DataRow)
        Return ds.Tables(0).Rows.Cast(Of DataRow)().ToList()
    End Function

    Private Function LireLignes() As Dictionary(Of Integer, List(Of DataRow))
        Dim d As New Dictionary(Of Integer, List(Of DataRow))
        Dim p As New Collection
        p.Add(New SqlParameter("@CompanyGUID", Company))
        p.Add(New SqlParameter("@SoumissionId", DBNull.Value))
        Dim ds As DataSet = ExecuteSQLds("s1094GetSoumissionLignes", p)
        If ds Is Nothing OrElse ds.Tables.Count = 0 Then Return d
        For Each r As DataRow In ds.Tables(0).Rows
            Dim id As Integer = Convert.ToInt32(r("SoumissionId"))
            If Not d.ContainsKey(id) Then d(id) = New List(Of DataRow)
            d(id).Add(r)
        Next
        Return d
    End Function

    Private Shared Function Dec(r As DataRow, col As String) As Decimal
        If IsDBNull(r(col)) Then Return 0D
        Return Convert.ToDecimal(r(col))
    End Function

    Private Function Ci() As CultureInfo
        Return CultureInfo.GetCultureInfo(If(CurrentLang = "en", "en-CA", If(CurrentLang = "es", "es-ES", "fr-CA")))
    End Function

    Private Sub Charger()
        ' Indicateurs et compteurs des puces : sur toutes les soumissions, quelle que soit la recherche.
        Dim tous As List(Of DataRow) = Lire("", "")
        Dim parStatut = tous.GroupBy(Function(r) Convert.ToString(r("Statut"))).ToDictionary(Function(g) g.Key, Function(g) g.ToList())
        Dim de = Function(s As String) If(parStatut.ContainsKey(s), parStatut(s), New List(Of DataRow))

        Dim ouvertes = de("OUVERTE"), expirees = de("EXPIREE"), facturees = de("FACTUREE"), acceptees = de("ACCEPTEE")
        Dim closes As Integer = facturees.Count + acceptees.Count + de("REFUSEE").Count + expirees.Count
        Dim gagnees As Integer = facturees.Count + acceptees.Count
        Dim taux As String = If(closes = 0, "—", (CDec(gagnees) / closes).ToString("P0", Ci()))

        Dim sb As New StringBuilder()
        sb.Append(Kpi(L("kpiOuvertes"), ouvertes.Sum(Function(r) Dec(r, "Total")).ToString("C0", Ci()), String.Format(L("kpiNb"), ouvertes.Count)))
        sb.Append(Kpi(L("kpiExpirees"), expirees.Sum(Function(r) Dec(r, "Total")).ToString("C0", Ci()), String.Format(L("kpiNbRelancer"), expirees.Count)))
        sb.Append(Kpi(L("kpiFacturees"), facturees.Sum(Function(r) Dec(r, "Total")).ToString("C0", Ci()), String.Format(L("kpiNb"), facturees.Count)))
        sb.Append(Kpi(L("kpiTaux"), taux, String.Format(L("kpiTauxSub"), gagnees, closes)))
        litKpis.Text = sb.ToString()

        ' Les puces : Toutes + chaque statut présent (le statut choisi reste affiché).
        sb.Clear()
        For Each s As String In STATUTS
            Dim n As Integer = If(s = "", tous.Count, de(s).Count)
            If s <> "" AndAlso n = 0 AndAlso s <> StatutChoisi Then Continue For
            sb.Append("<button type=""button"" class=""fc-chip").Append(If(s = StatutChoisi, " on", "")).Append(""" onclick=""choisirStatut('").Append(s).Append("')"">")
            sb.Append(Server.HtmlEncode(LibStatut(s, True))).Append(" <b>").Append(n).Append("</b></button>")
        Next
        litChips.Text = sb.ToString()

        ' La liste.
        Dim recherche As String = tbSearch.Text.Trim()
        Dim lignes As List(Of DataRow) = If(recherche = "" AndAlso StatutChoisi = "", tous, Lire(recherche, StatutChoisi))
        Dim detail = LireLignes()
        sb.Clear()
        For Each r As DataRow In pgListe.Decouper(lignes)
            Dim id As Integer = Convert.ToInt32(r("Id"))
            sb.Append(Ligne(r, If(detail.ContainsKey(id), detail(id), New List(Of DataRow))))
        Next
        If lignes.Count = 0 Then
            sb.Append("<p class=""sm-vide"">").Append(Server.HtmlEncode(If(tous.Count = 0, L("aucune"), L("vide")))).Append("</p>")
        End If
        litLignes.Text = sb.ToString()
    End Sub

    Private Function Kpi(lab As String, val As String, sub_ As String) As String
        Return "<div class=""fc-kpi""><span class=""lab"">" & Server.HtmlEncode(lab) & "</span><span class=""val"">" &
               Server.HtmlEncode(val) & "</span><span class=""sub"">" & Server.HtmlEncode(sub_) & "</span></div>"
    End Function

    ''' <summary>Une soumission : no, client et première ligne, dates, montant, statut ; dépliée, ses lignes et ses totaux.</summary>
    Private Function Ligne(r As DataRow, det As List(Of DataRow)) As String
        Dim c As CultureInfo = Ci()
        Dim statut As String = Convert.ToString(r("Statut"))
        Dim numero As String = Convert.ToString(r("Numero"))
        Dim client As String = Convert.ToString(r("Client"))
        If client = "" Then client = L("sansClient")
        Dim apercu As String = Convert.ToString(r("Resume"))
        Dim nb As Integer = Convert.ToInt32(r("NbLignes"))
        If nb > 1 Then apercu &= " " & String.Format(L("etAutres"), nb - 1)

        Dim dates As String = If(IsDBNull(r("DateSoumission")), "", CDate(r("DateSoumission")).ToString("d MMM yyyy", c))
        If Not IsDBNull(r("DateExpiration")) Then dates &= " · " & String.Format(L("expire"), CDate(r("DateExpiration")).ToString("d MMM yyyy", c))

        Dim sb As New StringBuilder()
        sb.Append("<details class=""sm-ligne ").Append(statut).Append("""><summary>")
        sb.Append("<svg class=""sm-chev"" viewBox=""0 0 24 24"" fill=""none"" stroke=""currentColor"" stroke-width=""2.4"" stroke-linecap=""round"" stroke-linejoin=""round"" aria-hidden=""true""><path d=""M9 6l6 6-6 6""></path></svg>")
        ' Numéro, et dessous le symbole PDF (dans le modèle choisi aux paramètres, SOUM_MODELE),
        ' comme dans la liste des factures clients.
        sb.Append("<span class=""sm-num""><span>").Append(Server.HtmlEncode(If(numero = "", "—", numero))).Append("</span>")
        sb.Append("<button type=""button"" class=""sm-pdf"" title=""").Append(Server.HtmlEncode(L("pdfTip"))).Append(""" aria-label=""").Append(Server.HtmlEncode(L("pdfTip"))).Append(""" onclick=""ouvrirPdf(event, ").Append(Convert.ToInt32(r("Id"))).Append(", ")
        sb.Append(Server.HtmlEncode(System.Web.HttpUtility.JavaScriptStringEncode(L("soumission") & " " & numero & " — " & client, True))).Append(")"">")
        sb.Append("<svg viewBox=""0 0 24 28"" width=""20"" height=""23"" aria-hidden=""true"">")
        sb.Append("<path d=""M4 1h11l6 6v19a1 1 0 0 1-1 1H4a1 1 0 0 1-1-1V2a1 1 0 0 1 1-1z"" fill=""#fff"" stroke=""#94A3B8"" stroke-width=""1.4""/>")
        sb.Append("<path d=""M15 1v5a1 1 0 0 0 1 1h5"" fill=""#E2E8F0"" stroke=""#94A3B8"" stroke-width=""1.4""/>")
        sb.Append("<rect x=""0.5"" y=""14"" width=""19"" height=""9"" rx=""1.5"" fill=""#D93025""/>")
        sb.Append("<text x=""10"" y=""21.2"" text-anchor=""middle"" font-family=""Arial, sans-serif"" font-weight=""700"" font-size=""7"" fill=""#fff"">PDF</text>")
        sb.Append("</svg></button></span>")
        sb.Append("<span class=""sm-qui""><b>").Append(Server.HtmlEncode(client)).Append("</b><span>").Append(Server.HtmlEncode(apercu)).Append("</span></span>")
        sb.Append("<span class=""sm-dates"">").Append(Server.HtmlEncode(dates)).Append("</span>")
        sb.Append("<span class=""sm-montant"">").Append(Server.HtmlEncode(Dec(r, "Total").ToString("C2", c))).Append("</span>")
        sb.Append("<span class=""sm-statut ").Append(statut).Append(""">").Append(Server.HtmlEncode(LibStatut(statut, False))).Append("</span>")
        If Not IsDBNull(r("FactureDocumentId")) Then
            Dim fno As String = Convert.ToString(r("FactureNumero"))
            Dim titre As String = L("facture") & " " & fno & " — " & client
            sb.Append("<button type=""button"" class=""sm-fact"" title=""").Append(Server.HtmlEncode(L("voirFactureTip"))).Append(""" onclick=""ouvrirFacture(event, ").Append(Convert.ToInt32(r("FactureDocumentId"))).Append(", ")
            sb.Append(Server.HtmlEncode(System.Web.HttpUtility.JavaScriptStringEncode(titre, True))).Append(")"">")
            sb.Append(Server.HtmlEncode(L("facture") & " " & fno)).Append("</button>")
        End If

        ' Ouvrir la fiche (modifier, changer le statut, convertir en facture).
        sb.Append("<button type=""button"" class=""sm-fact"" onclick=""ouvrirSoumission(event, ").Append(Convert.ToInt32(r("Id"))).Append(", ")
        sb.Append(Server.HtmlEncode(System.Web.HttpUtility.JavaScriptStringEncode(numero, True))).Append(")"">").Append(Server.HtmlEncode(L("ouvrir"))).Append("</button>")
        sb.Append("</summary>")

        ' Le détail.
        sb.Append("<div class=""sm-detail""><table><thead><tr><th>").Append(Server.HtmlEncode(L("colArticle"))).Append("</th>")
        sb.Append("<th class=""n"">").Append(Server.HtmlEncode(L("colQte"))).Append("</th><th class=""n"">").Append(Server.HtmlEncode(L("colPrix"))).Append("</th>")
        sb.Append("<th class=""n"">").Append(Server.HtmlEncode(L("colMontant"))).Append("</th></tr></thead><tbody>")
        For Each l As DataRow In det
            sb.Append("<tr><td>")
            Dim prod As String = Convert.ToString(l("ProduitNom")).Trim()
            Dim desc As String = Convert.ToString(l("Description")).Trim()
            If prod <> "" Then sb.Append("<div class=""prod"">").Append(Server.HtmlEncode(prod)).Append("</div>")
            If desc <> "" Then sb.Append("<div class=""desc"">").Append(Server.HtmlEncode(desc)).Append("</div>")
            sb.Append("</td><td class=""n"">").Append(If(IsDBNull(l("Quantite")), "", Server.HtmlEncode(Dec(l, "Quantite").ToString("0.##", c))))
            sb.Append("</td><td class=""n"">").Append(If(IsDBNull(l("PrixUnitaire")), "", Server.HtmlEncode(Dec(l, "PrixUnitaire").ToString("C2", c))))
            sb.Append("</td><td class=""n"">").Append(Server.HtmlEncode(Dec(l, "Montant").ToString("C2", c))).Append("</td></tr>")
        Next
        If det.Count = 0 Then sb.Append("<tr><td colspan=""4"">").Append(Server.HtmlEncode(L("sansLigne"))).Append("</td></tr>")
        sb.Append("</tbody><tfoot>")
        sb.Append(TotalLigne(L("sousTotal"), Dec(r, "SousTotal"), c, False))
        sb.Append(TotalLigne(L("taxes"), Dec(r, "TotalTaxes"), c, False))
        sb.Append(TotalLigne(L("total"), Dec(r, "Total"), c, True))
        sb.Append("</tfoot></table>")
        If Convert.ToString(r("SourceSysteme")) = "QBO" Then
            sb.Append("<div class=""sm-origine"">").Append(Server.HtmlEncode(L("origineQbo"))).Append("</div>")
        End If
        sb.Append("</div></details>")
        Return sb.ToString()
    End Function

    Private Function TotalLigne(lab As String, v As Decimal, c As CultureInfo, tot As Boolean) As String
        Return "<tr" & If(tot, " class=""tot""", "") & "><td colspan=""3"" class=""n"">" & Server.HtmlEncode(lab) &
               "</td><td class=""n"">" & Server.HtmlEncode(v.ToString("C2", c)) & "</td></tr>"
    End Function

    ''' <summary>Le libellé d'un statut ; au pluriel pour les puces.</summary>
    Private Function LibStatut(s As String, pluriel As Boolean) As String
        Select Case s
            Case "" : Return L("toutes")
            Case "OUVERTE" : Return If(pluriel, L("sOuvertes"), L("sOuverte"))
            Case "EXPIREE" : Return If(pluriel, L("sExpirees"), L("sExpiree"))
            Case "ACCEPTEE" : Return If(pluriel, L("sAcceptees"), L("sAcceptee"))
            Case "FACTUREE" : Return If(pluriel, L("sFacturees"), L("sFacturee"))
            Case "REFUSEE" : Return If(pluriel, L("sRefusees"), L("sRefusee"))
            Case "ANNULEE" : Return If(pluriel, L("sAnnulees"), L("sAnnulee"))
            Case Else : Return s
        End Select
    End Function

    ' ---------------------------------------------------------------------
    ' Traductions (fr/en/es)
    ' ---------------------------------------------------------------------
    Protected Function L(key As String) As String
        Dim lang As String = CurrentLang
        Select Case key
            Case "rubrique" : Return Choose3(lang, "Revenus", "Revenue", "Ingresos")
            Case "titre" : Return Choose3(lang, "Soumissions", "Quotes", "Presupuestos")
            Case "sousTitre" : Return Choose3(lang, "Les soumissions envoyées à vos clients, et ce qu'elles sont devenues.", "The quotes sent to your customers, and what became of them.", "Los presupuestos enviados a sus clientes, y lo que fue de ellos.")
            Case "nouveau" : Return Choose3(lang, "+ Nouvelle soumission", "+ New quote", "+ Nuevo presupuesto")
            Case "winNouvelle" : Return Choose3(lang, "Nouvelle soumission", "New quote", "Nuevo presupuesto")
            Case "winSoumission" : Return Choose3(lang, "Soumission", "Quote", "Presupuesto")
            Case "ouvrir" : Return Choose3(lang, "Ouvrir", "Open", "Abrir")
            Case "pdfTip" : Return Choose3(lang, "Voir le PDF de la soumission", "View the quote PDF", "Ver el PDF del presupuesto")
            Case "soumission" : Return Choose3(lang, "Soumission", "Quote", "Presupuesto")
            Case "titreListe" : Return Choose3(lang, "Vos soumissions", "Your quotes", "Sus presupuestos")
            Case "searchPh" : Return Choose3(lang, "Chercher un client, un numéro ou un article", "Search a customer, a number or an item", "Buscar un cliente, un número o un artículo")
            Case "clear" : Return Choose3(lang, "Effacer", "Clear", "Borrar")
            Case "kpiOuvertes" : Return Choose3(lang, "En attente de réponse", "Awaiting an answer", "En espera de respuesta")
            Case "kpiExpirees" : Return Choose3(lang, "Expirées", "Expired", "Vencidos")
            Case "kpiFacturees" : Return Choose3(lang, "Devenues factures", "Turned into invoices", "Convertidos en facturas")
            Case "kpiTaux" : Return Choose3(lang, "Taux de conversion", "Conversion rate", "Tasa de conversión")
            Case "kpiNb" : Return Choose3(lang, "{0} soumission(s)", "{0} quote(s)", "{0} presupuesto(s)")
            Case "kpiNbRelancer" : Return Choose3(lang, "{0} à relancer", "{0} to follow up", "{0} por relanzar")
            Case "kpiTauxSub" : Return Choose3(lang, "{0} gagnée(s) sur {1} répondue(s) ou expirée(s)", "{0} won out of {1} answered or expired", "{0} ganado(s) de {1} respondido(s) o vencido(s)")
            Case "toutes" : Return Choose3(lang, "Toutes", "All", "Todos")
            Case "sOuverte" : Return Choose3(lang, "Ouverte", "Open", "Abierto")
            Case "sOuvertes" : Return Choose3(lang, "Ouvertes", "Open", "Abiertos")
            Case "sExpiree" : Return Choose3(lang, "Expirée", "Expired", "Vencido")
            Case "sExpirees" : Return Choose3(lang, "Expirées", "Expired", "Vencidos")
            Case "sAcceptee" : Return Choose3(lang, "Acceptée", "Accepted", "Aceptado")
            Case "sAcceptees" : Return Choose3(lang, "Acceptées", "Accepted", "Aceptados")
            Case "sFacturee" : Return Choose3(lang, "Facturée", "Invoiced", "Facturado")
            Case "sFacturees" : Return Choose3(lang, "Facturées", "Invoiced", "Facturados")
            Case "sRefusee" : Return Choose3(lang, "Refusée", "Declined", "Rechazado")
            Case "sRefusees" : Return Choose3(lang, "Refusées", "Declined", "Rechazados")
            Case "sAnnulee" : Return Choose3(lang, "Annulée", "Cancelled", "Anulado")
            Case "sAnnulees" : Return Choose3(lang, "Annulées", "Cancelled", "Anulados")
            Case "expire" : Return Choose3(lang, "expire le {0}", "expires {0}", "vence el {0}")
            Case "etAutres" : Return Choose3(lang, "(+ {0} autre(s) ligne(s))", "(+ {0} more line(s))", "(+ {0} línea(s) más)")
            Case "sansClient" : Return Choose3(lang, "(sans client)", "(no customer)", "(sin cliente)")
            Case "facture" : Return Choose3(lang, "Facture", "Invoice", "Factura")
            Case "voirFactureTip" : Return Choose3(lang, "Ouvrir la facture tirée de cette soumission", "Open the invoice made from this quote", "Abrir la factura generada a partir de este presupuesto")
            Case "colArticle" : Return Choose3(lang, "Article", "Item", "Artículo")
            Case "colQte" : Return Choose3(lang, "Qté", "Qty", "Cant.")
            Case "colPrix" : Return Choose3(lang, "Prix unitaire", "Unit price", "Precio unitario")
            Case "colMontant" : Return Choose3(lang, "Montant", "Amount", "Importe")
            Case "sansLigne" : Return Choose3(lang, "Aucune ligne.", "No lines.", "Ninguna línea.")
            Case "sousTotal" : Return Choose3(lang, "Sous-total", "Subtotal", "Subtotal")
            Case "taxes" : Return Choose3(lang, "Taxes", "Taxes", "Impuestos")
            Case "total" : Return Choose3(lang, "Total", "Total", "Total")
            Case "origineQbo" : Return Choose3(lang, "Importée de QuickBooks Online.", "Imported from QuickBooks Online.", "Importado de QuickBooks Online.")
            Case "vide" : Return Choose3(lang, "Aucune soumission ne correspond.", "No quote matches.", "Ningún presupuesto coincide.")
            Case "aucune" : Return Choose3(lang, "Aucune soumission pour l'instant. Créez-en une avec « + Nouvelle soumission » ; celles importées de votre ancienne comptabilité apparaissent aussi ici.", "No quotes yet. Create one with '+ New quote'; the ones imported from your former accounting also appear here.", "Todavía no hay presupuestos. Cree uno con «+ Nuevo presupuesto»; los importados de su antigua contabilidad también aparecen aquí.")
            Case "pied" : Return Choose3(lang, "{0} sur {1} soumissions", "{0} of {1} quotes", "{0} de {1} presupuestos")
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

End Class
