Imports System.Data
Imports System.Data.SqlClient
Imports System.Globalization
Imports System.Linq
Imports System.Text
Imports Telerik.Web.UI

''' <summary>
''' Ventes › Encaissements : les paiements reçus des clients (T140Reglement,
''' Sens = ENCAISSEMENT), à la signature du gabarit « Portail du client ».
''' Trois indicateurs (reçu ce mois, rapprochés avec la banque, encore à
''' recevoir), une recherche, une ligne par paiement : client, date · type
''' · référence, factures imputées, montant, et d'où il vient (rapproché par
''' la banque ou saisi ici). « + Enregistrer un paiement reçu » ouvre la
''' fenêtre d'encaissement habituelle (wbfReceiptEditPopup, usercontrol
''' ucReceiptEdit) ; la liste se recharge à sa fermeture.
''' </summary>
Public Class wbfEncaissements
    Inherits clsData

    Protected Sub Page_Load(ByVal sender As Object, ByVal e As System.EventArgs) Handles Me.Load
        If Not isAuthenticated Then
            Response.Redirect("~/Default.aspx")
            Return
        End If
        ' Les boîtes posent sur le fond de la page, comme dans le gabarit.
        DirectCast(Master, SiteMaster).FondDePage = True
        litRubrique.Text = L("rubrique")
        litTitre.Text = L("titre")
        litSousTitre.Text = L("sousTitre")
        litTitreListe.Text = L("titreListe")
        btnNouveau.Text = L("nouveau")
        tbSearch.Attributes("placeholder") = L("searchPh")
        btnClear.ToolTip = L("clear")
        rwEncaissement.Title = L("winNouveau")
        If Not IsPostBack Then Charger()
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
        If e.Argument = "refresh" Then Charger()
        If e.Argument.StartsWith("annuler:") Then Annuler(e.Argument.Substring(8))
    End Sub

    ''' <summary>Annuler un encaissement saisi par erreur (s0992, T371) : le règlement passe
    ''' « Annulé », son écriture « Extournée », la facture redevient ouverte. Refusé s'il est
    ''' relié au relevé bancaire ou si sa période est clôturée (message de la procédure).</summary>
    Private Sub Annuler(arg As String)
        Dim id As Integer
        If Not Integer.TryParse(arg, id) OrElse id <= 0 Then Return
        Try
            Dim p As New Collection
            p.Add(New SqlParameter("@CompanyGUID", Company))
            p.Add(New SqlParameter("@ReglementId", id))
            p.Add(New SqlParameter("@UserId", UserId))
            ExecuteSQLds("s0992AnnulerReglement", p)
            Message = "ok|" & String.Format(L("annuleOk"), "ENC-" & id.ToString("000000"))
        Catch ex As Exception
            Message = "err|" & If(ex.InnerException IsNot Nothing, ex.InnerException.Message, ex.Message)
        End Try
        Charger()
    End Sub

    Private Message As String = ""
    ' ---------------------------------------------------------------------
    ' Données
    ' ---------------------------------------------------------------------
    Private Function Lire(recherche As String) As List(Of DataRow)
        Dim p As New Collection
        p.Add(New SqlParameter("@CompanyGUID", Company))
        p.Add(New SqlParameter("@Search", recherche))
        Dim ds As DataSet = ExecuteSQLds("s0905GetEncaissements", p)
        If ds Is Nothing OrElse ds.Tables.Count = 0 Then Return New List(Of DataRow)
        Return ds.Tables(0).Rows.Cast(Of DataRow)().ToList()
    End Function

    Private Shared Function Montant(r As DataRow, col As String) As Decimal
        If IsDBNull(r(col)) Then Return 0D
        Return Convert.ToDecimal(r(col))
    End Function

    Private Sub Charger()
        ' Les indicateurs comptent tout, quelle que soit la recherche.
        Dim tous As List(Of DataRow) = Lire("")
        Dim debutMois As Date = New Date(Date.Today.Year, Date.Today.Month, 1)
        Dim actifs = tous.Where(Function(r) Convert.ToString(r("Statut")) <> "ANNULE").ToList()
        Dim duMois = actifs.Where(Function(r) Not IsDBNull(r("DateReglement")) AndAlso CDate(r("DateReglement")) >= debutMois).ToList()
        Dim rapproches As Integer = tous.Where(Function(r) Convert.ToInt32(r("Rapproche")) = 1).Count()

        ' Encore à recevoir : les factures comptabilisées non soldées (même source que les factures clients).
        Dim aRecevoir As Decimal = 0D, nOuvertes As Integer = 0
        Try
            Dim p As New Collection
            p.Add(New SqlParameter("@CompanyGUID", Company))
            p.Add(New SqlParameter("@Search", ""))
            p.Add(New SqlParameter("@Etats", ""))
            p.Add(New SqlParameter("@StatutsPaiement", "EN_RETARD,OUVERTE,PARTIELLE"))
            Dim ds As DataSet = ExecuteSQLds("s0026GetCustomersInvoices", p)
            If ds IsNot Nothing AndAlso ds.Tables.Count > 0 Then
                For Each r As DataRow In ds.Tables(0).Rows
                    aRecevoir += Montant(r, "ResteAPayer") : nOuvertes += 1
                Next
            End If
        Catch
        End Try

        Dim mois As String = CultureInfo.GetCultureInfo(If(CurrentLang = "en", "en-CA", If(CurrentLang = "es", "es-ES", "fr-CA"))).DateTimeFormat.GetMonthName(Date.Today.Month)
        Dim sb As New StringBuilder()
        sb.Append(Kpi(String.Format(L("kpiRecuMois"), mois), duMois.Sum(Function(r) Montant(r, "Montant")).ToString("C0"), String.Format(L("kpiPaiements"), duMois.Count)))
        sb.Append(Kpi(L("kpiRapproches"), rapproches.ToString(), L("kpiRapprochesSub")))
        sb.Append(Kpi(L("kpiARecevoir"), aRecevoir.ToString("C0"), String.Format(L("kpiFactures"), nOuvertes)))
        litKpis.Text = sb.ToString()

        ' La liste, avec la recherche.
        Dim lignes As List(Of DataRow) = If(tbSearch.Text.Trim() = "", tous, Lire(tbSearch.Text.Trim()))
        sb.Clear()
        For Each r As DataRow In pgListe.Decouper(lignes)
            sb.Append(Ligne(r))
        Next
        If lignes.Count = 0 Then sb.Append("<p class=""en-vide"">").Append(Server.HtmlEncode(L("vide"))).Append("</p>")
        If Message <> "" Then
            Dim i As Integer = Message.IndexOf("|"c)
            sb.Insert(0, "<div class=""en-msg " & Message.Substring(0, i) & """>" & Server.HtmlEncode(Message.Substring(i + 1)) & "</div>")
            Message = ""
        End If
        litLignes.Text = sb.ToString()
        litPied.Text = Server.HtmlEncode(String.Format(L("pied"), lignes.Count, tous.Count))
    End Sub

    Private Function Kpi(lab As String, val As String, sub_ As String) As String
        Return "<div class=""fc-kpi""><span class=""lab"">" & Server.HtmlEncode(lab) & "</span><span class=""val"">" &
               Server.HtmlEncode(val) & "</span><span class=""sub"">" & Server.HtmlEncode(sub_) & "</span></div>"
    End Function

    ''' <summary>Une ligne : l'icône, le client et « date · type no référence », les factures, le montant, la provenance.</summary>
    Private Function Ligne(r As DataRow) As String
        Dim ci As New CultureInfo(If(CurrentLang = "en", "en-CA", If(CurrentLang = "es", "es-ES", "fr-CA")))
        Dim det As String = If(IsDBNull(r("DateReglement")), "", CDate(r("DateReglement")).ToString("d MMM yyyy", ci))
        det &= " · " & TypeLibelle(Convert.ToString(r("TypeReglement")))
        Dim ref As String = Convert.ToString(r("Reference")).Trim()
        If ref <> "" Then det &= " " & L("no") & " " & ref
        Dim rapproche As Boolean = Convert.ToInt32(r("Rapproche")) = 1
        Dim client As String = Convert.ToString(r("PartyName"))
        If client = "" Then client = L("sansClient")

        Dim sb As New StringBuilder()
        sb.Append("<div class=""en-ligne").Append(If(Convert.ToString(r("Statut")) = "ANNULE", " annule", "")).Append(""">")
        sb.Append("<span class=""en-ico"" aria-hidden=""true""><svg viewBox=""0 0 24 24"" fill=""none"" stroke=""currentColor"" stroke-width=""2.2"" stroke-linecap=""round"" stroke-linejoin=""round""><path d=""M12 3v18M7 8a4 3 0 0 1 4-3h2a4 3 0 0 1 0 6h-2a4 3 0 0 0 0 6h2a4 3 0 0 0 4-3""></path></svg></span>")
        sb.Append("<span class=""en-qui""><b>").Append(Server.HtmlEncode(client)).Append("</b><span>").Append(Server.HtmlEncode(det)).Append("</span></span>")
        sb.Append("<span class=""en-fact"">").Append(Server.HtmlEncode(Convert.ToString(r("Factures")))).Append("</span>")
        sb.Append("<span class=""en-montant"">").Append(Server.HtmlEncode(Montant(r, "Montant").ToString("C2"))).Append("</span>")
        If Convert.ToString(r("Statut")) = "ANNULE" Then
            sb.Append("<span class=""en-par annule"">").Append(Server.HtmlEncode(L("annule"))).Append("</span>")
        Else
            sb.Append("<span class=""en-par ").Append(If(rapproche, "banque", "vous")).Append(""">").Append(Server.HtmlEncode(If(rapproche, L("parBanque"), L("parVous")))).Append("</span>")
        End If
        ' Imprimer : le reçu PDF avec le détail des factures (EncaissementPdf.ashx, T369).
        Dim id As Integer = Convert.ToInt32(r("Id"))
        Dim titre As String = L("recu") & " ENC-" & id.ToString("000000") & " — " & client
        sb.Append("<button type=""button"" class=""en-imp"" title=""").Append(Server.HtmlEncode(L("imprimerTip"))).Append(""" onclick=""openPdfOverlay('EncaissementPdf.ashx?id=").Append(id).Append("', ")
        sb.Append(Server.HtmlEncode(System.Web.HttpUtility.JavaScriptStringEncode(titre, True))).Append(")"">")
        sb.Append("<svg viewBox=""0 0 24 24"" fill=""none"" stroke=""currentColor"" stroke-width=""2"" stroke-linecap=""round"" stroke-linejoin=""round"" aria-hidden=""true""><path d=""M6 9V3h12v6""></path><rect x=""6"" y=""14"" width=""12"" height=""7""></rect><path d=""M6 18H4a2 2 0 0 1-2-2v-5a2 2 0 0 1 2-2h16a2 2 0 0 1 2 2v5a2 2 0 0 1-2 2h-2""></path></svg>")
        sb.Append(Server.HtmlEncode(L("imprimer"))).Append("</button>")
        If Convert.ToString(r("Statut")) <> "ANNULE" Then
            Dim conf As String = String.Format(L("annulerConf"), "ENC-" & id.ToString("000000"), client, Montant(r, "Montant").ToString("C2"))
            sb.Append("<button type=""button"" class=""en-imp en-annuler"" title=""").Append(Server.HtmlEncode(L("annulerTip"))).Append(""" onclick=""annulerEncaissement(").Append(id).Append(", ")
            sb.Append(Server.HtmlEncode(System.Web.HttpUtility.JavaScriptStringEncode(conf, True))).Append(")"">").Append(Server.HtmlEncode(L("annuler"))).Append("</button>")
        End If
        sb.Append("</div>")
        Return sb.ToString()
    End Function

    ''' <summary>Le type de règlement (code de T140) dans la langue de la session.</summary>
    Private Function TypeLibelle(code As String) As String
        Select Case code.Trim().ToUpperInvariant()
            Case "CHEQUE" : Return L("tChq")
            Case "COMPTANT", "CASH" : Return L("tCash")
            Case "VIREMENT" : Return L("tVir")
            Case "INTERAC" : Return L("tInterac")
            Case "CARTE", "CARD" : Return L("tCarte")
            Case "STRIPE" : Return "Stripe"
            Case "SQUARE" : Return "Square"
            Case "" : Return L("tAutre")
            Case Else : Return code
        End Select
    End Function

    ' ---------------------------------------------------------------------
    ' Traductions (fr/en/es)
    ' ---------------------------------------------------------------------
    Protected Function L(key As String) As String
        Dim lang As String = CurrentLang
        Select Case key
            Case "rubrique" : Return Choose3(lang, "Ventes", "Sales", "Ventas")
            Case "titre" : Return Choose3(lang, "Encaissements", "Cash receipts", "Cobros")
            Case "sousTitre" : Return Choose3(lang, "Les paiements reçus de vos clients : virements, dépôts, chèques et comptant.", "The payments received from your customers: transfers, deposits, cheques and cash.", "Los pagos recibidos de sus clientes: transferencias, depósitos, cheques y efectivo.")
            Case "nouveau" : Return Choose3(lang, "+ Enregistrer un paiement reçu", "+ Record a received payment", "+ Registrar un pago recibido")
            Case "winNouveau" : Return Choose3(lang, "Enregistrer un paiement reçu", "Record a received payment", "Registrar un pago recibido")
            Case "titreListe" : Return Choose3(lang, "Paiements reçus", "Payments received", "Pagos recibidos")
            Case "searchPh" : Return Choose3(lang, "Chercher un client, une référence ou une facture", "Search a customer, a reference or an invoice", "Buscar un cliente, una referencia o una factura")
            Case "clear" : Return Choose3(lang, "Effacer", "Clear", "Borrar")
            Case "kpiRecuMois" : Return Choose3(lang, "Reçu en {0}", "Received in {0}", "Recibido en {0}")
            Case "kpiPaiements" : Return Choose3(lang, "{0} paiement(s)", "{0} payment(s)", "{0} pago(s)")
            Case "kpiRapproches" : Return Choose3(lang, "Rapprochés avec la banque", "Matched with the bank", "Conciliados con el banco")
            Case "kpiRapprochesSub" : Return Choose3(lang, "virements et dépôts", "transfers and deposits", "transferencias y depósitos")
            Case "kpiARecevoir" : Return Choose3(lang, "Encore à recevoir", "Still to receive", "Aún por cobrar")
            Case "kpiFactures" : Return Choose3(lang, "{0} facture(s)", "{0} invoice(s)", "{0} factura(s)")
            Case "no" : Return Choose3(lang, "no", "no.", "n.º")
            Case "sansClient" : Return Choose3(lang, "(sans client)", "(no customer)", "(sin cliente)")
            Case "parBanque" : Return Choose3(lang, "Rapproché avec la banque", "Matched with the bank", "Conciliado con el banco")
            Case "parVous" : Return Choose3(lang, "Saisi par vous", "Entered by you", "Registrado por usted")
            Case "vide" : Return Choose3(lang, "Aucun paiement reçu ne correspond.", "No received payment matches.", "Ningún pago recibido coincide.")
            Case "pied" : Return Choose3(lang, "{0} sur {1} paiements reçus", "{0} of {1} payments received", "{0} de {1} pagos recibidos")
            Case "tChq" : Return Choose3(lang, "Chèque", "Cheque", "Cheque")
            Case "tCash" : Return Choose3(lang, "Comptant", "Cash", "Efectivo")
            Case "tVir" : Return Choose3(lang, "Virement", "Transfer", "Transferencia")
            Case "tInterac" : Return Choose3(lang, "Virement Interac", "Interac transfer", "Transferencia Interac")
            Case "tCarte" : Return Choose3(lang, "Carte", "Card", "Tarjeta")
            Case "tAutre" : Return Choose3(lang, "Paiement", "Payment", "Pago")
            Case "imprimer" : Return Choose3(lang, "Imprimer", "Print", "Imprimir")
            Case "annule" : Return Choose3(lang, "Annulé", "Cancelled", "Anulado")
            Case "annuler" : Return Choose3(lang, "Annuler", "Cancel", "Anular")
            Case "annulerTip" : Return Choose3(lang, "Annuler ce paiement saisi par erreur : la facture redevient ouverte", "Cancel this payment entered by mistake: the invoice becomes open again", "Anular este pago registrado por error: la factura vuelve a quedar abierta")
            Case "annulerConf" : Return Choose3(lang, "Annuler le paiement {0} de {1} ({2}) ?" & vbLf & vbLf & "Le paiement ne comptera plus, son écriture sera extournée et la facture redeviendra ouverte. Il reste visible dans la liste, marqué « Annulé ».",
                                                "Cancel payment {0} from {1} ({2})?" & vbLf & vbLf & "The payment will no longer count, its entry will be reversed and the invoice will become open again. It stays visible in the list, marked 'Cancelled'.",
                                                "¿Anular el pago {0} de {1} ({2})?" & vbLf & vbLf & "El pago dejará de contar, su asiento se reversará y la factura volverá a quedar abierta. Sigue visible en la lista, marcado «Anulado».")
            Case "annuleOk" : Return Choose3(lang, "Le paiement {0} est annulé. La facture est de nouveau ouverte.", "Payment {0} is cancelled. The invoice is open again.", "El pago {0} está anulado. La factura vuelve a estar abierta.")
            Case "imprimerTip" : Return Choose3(lang, "Ouvrir le reçu avec le détail des factures, pour l'imprimer ou l'enregistrer", "Open the receipt with the invoice details, to print or save it", "Abrir el recibo con el detalle de las facturas, para imprimirlo o guardarlo")
            Case "recu" : Return Choose3(lang, "Reçu", "Receipt", "Recibo")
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
