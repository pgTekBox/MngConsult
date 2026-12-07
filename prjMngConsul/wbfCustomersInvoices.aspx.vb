Imports System.Data.SqlClient
Imports System.Drawing
Imports Telerik.Web.UI
Imports Telerik.Web.UI.OrgChartStyles
Imports Telerik.Web.UI.PageLayout

Public Class wbfCustomersInvoices
    Inherits clsData

    Public CustomerInvoiceId As Integer

    Protected Sub Page_Load(ByVal sender As Object, ByVal e As System.EventArgs) Handles Me.Load

        If Not isAuthenticated Then
            Response.Redirect("~/Default.aspx")
            Return
        End If

        ' Les boîtes posent sur le fond de la page, comme dans le gabarit.
        DirectCast(Master, SiteMaster).FondDePage = True
        ApplyLocalization()

        If Not IsPostBack Then
            ' Liens des activités du tableau de bord :
            '   ?etat=Brouillon            → la liste filtrée sur cet état comptable ;
            '   ?factures=FCD-0012,FCD-0018 → ces factures seulement (recherche par numéros, T365).
            Dim etat As String = If(Request.QueryString("etat"), "").Trim()
            Dim factures As String = If(Request.QueryString("factures"), "").Trim()
            If etat.Equals("Brouillon", StringComparison.OrdinalIgnoreCase) OrElse etat.Equals("Comptabilise", StringComparison.OrdinalIgnoreCase) Then
                EtatsCsv = If(etat.Equals("Brouillon", StringComparison.OrdinalIgnoreCase), "Brouillon", "Comptabilise")
                PaiementsCsv = "" : tbSearch.Text = ""
            ElseIf factures <> "" Then
                tbSearch.Text = If(factures.Length > 1000, factures.Substring(0, 1000), factures)
                EtatsCsv = "" : PaiementsCsv = ""
            End If
            rlvClientsFactures.Rebind()
        End If
    End Sub

    ' =====================================================================
    ' Filtres à sélection multiple (état comptable / statut de paiement)
    ' ---------------------------------------------------------------------
    ' Les valeurs envoyées à s0026 sont celles de la vue vwCustomersInvoices,
    ' jamais les libellés traduits. Rien de choisi = aucun filtre. Les puces de
    ' la carte « recherche et filtres » basculent une valeur ; les indicateurs
    ' posent exactement leur jeu de valeurs (un second clic l'enlève). Les
    ' choix sont conservés en session, comme le tri.
    ' =====================================================================

    Private Property EtatsCsv As String
        Get
            Return If(TryCast(Session("CustInv.Etats"), String), "")
        End Get
        Set(value As String)
            Session("CustInv.Etats") = value
        End Set
    End Property

    Private Property PaiementsCsv As String
        Get
            Return If(TryCast(Session("CustInv.Paiements"), String), "")
        End Get
        Set(value As String)
            Session("CustInv.Paiements") = value
        End Set
    End Property

    Private Shared Function LireCsv(csv As String) As HashSet(Of String)
        Dim s As New HashSet(Of String)(StringComparer.OrdinalIgnoreCase)
        For Each v As String In If(csv, "").Split(New Char() {","c}, StringSplitOptions.RemoveEmptyEntries)
            s.Add(v.Trim())
        Next
        Return s
    End Function

    ''' <summary>Le jeu en texte, trié : deux jeux égaux s'écrivent pareil.</summary>
    Private Shared Function EcrireCsv(s As IEnumerable(Of String)) As String
        Return String.Join(",", s.OrderBy(Function(x) x, StringComparer.OrdinalIgnoreCase))
    End Function

    Private Shared Function Basculer(csv As String, valeur As String) As String
        If String.IsNullOrEmpty(valeur) Then Return ""
        Dim s As HashSet(Of String) = LireCsv(csv)
        If Not s.Remove(valeur) Then s.Add(valeur)
        Return EcrireCsv(s)
    End Function

    ''' <summary>Un indicateur ou une puce cliqué (hfChip = « groupe|valeur »).</summary>
    Protected Sub btnChip_Click(sender As Object, e As EventArgs) Handles btnChip.Click
        Dim v As String = If(hfChip.Value, "")
        hfChip.Value = ""
        Dim i As Integer = v.IndexOf("|"c)
        If i < 0 Then Return
        Dim groupe As String = v.Substring(0, i)
        Dim valeur As String = EcrireCsv(LireCsv(v.Substring(i + 1)))
        Select Case groupe
            Case "etat" : EtatsCsv = Basculer(EtatsCsv, valeur)
            Case "pay" : PaiementsCsv = Basculer(PaiementsCsv, valeur)
            Case "kpi-etat"
                If EtatsCsv = valeur AndAlso PaiementsCsv = "" Then
                    EtatsCsv = ""
                Else
                    EtatsCsv = valeur : PaiementsCsv = ""
                End If
            Case "kpi-pay"
                If PaiementsCsv = valeur AndAlso EtatsCsv = "" Then
                    PaiementsCsv = ""
                Else
                    PaiementsCsv = valeur : EtatsCsv = ""
                End If
        End Select
        pgListe.Reinitialiser()
        rlvClientsFactures.Rebind()
    End Sub

    ' =====================================================================
    ' Les indicateurs et les puces : comptés sur TOUTES les factures de la
    ' compagnie (sans recherche ni filtre), pour que les nombres restent les
    ' mêmes quel que soit le filtre posé.
    ' =====================================================================

    Private Const PAY_OUVERTS As String = "EN_RETARD,OUVERTE,PARTIELLE"
    Private TotalFactures As Integer

    Private Shared Function PayDe(r As DataRow) As String
        Return Convert.ToString(r("StatutPaiement")).Trim().ToUpperInvariant()
    End Function

    Private Shared Function Montant(r As DataRow, col As String) As Decimal
        If IsDBNull(r(col)) Then Return 0D
        Return Convert.ToDecimal(r(col))
    End Function

    Private Sub ChargerIndicateurs()
        Dim rows As New List(Of DataRow)
        Try
            Dim p As New Collection
            p.Add(New SqlClient.SqlParameter("@CompanyGUID", Company))
            p.Add(New SqlClient.SqlParameter("@Search", ""))
            p.Add(New SqlClient.SqlParameter("@Etats", ""))
            p.Add(New SqlClient.SqlParameter("@StatutsPaiement", ""))
            Dim ds As DataSet = ExecuteSQLds("s0026GetCustomersInvoices", p)
            If ds IsNot Nothing AndAlso ds.Tables.Count > 0 Then rows = ds.Tables(0).Rows.Cast(Of DataRow)().ToList()
        Catch
        End Try
        TotalFactures = rows.Count

        Dim ouverts = LireCsv(PAY_OUVERTS)
        Dim lOuvertes = rows.Where(Function(r) ouverts.Contains(PayDe(r))).ToList()
        Dim lRetard = rows.Where(Function(r) PayDe(r) = "EN_RETARD").ToList()
        Dim lPayees = rows.Where(Function(r) PayDe(r) = "PAYEE").ToList()
        Dim nBrouillons As Integer = rows.Where(Function(r) Convert.ToString(r("Status")) = "Brouillon").Count()
        Dim nCompta As Integer = rows.Where(Function(r) Convert.ToString(r("Status")) = "Comptabilisé").Count()

        Dim sb As New StringBuilder()
        sb.Append(Kpi("kpi-pay", PAY_OUVERTS, L("kpiARecevoir"), lOuvertes.Sum(Function(r) Montant(r, "ResteAPayer")).ToString("C0"),
                      String.Format(L("kpiOuvertes"), lOuvertes.Count), "#1B4F9C"))
        sb.Append(Kpi("kpi-pay", "EN_RETARD", L("payLate"), lRetard.Sum(Function(r) Montant(r, "ResteAPayer")).ToString("C0"),
                      String.Format(L("kpiFactures"), lRetard.Count), If(lRetard.Count > 0, "#E35D55", "#43B47A")))
        sb.Append(Kpi("kpi-etat", "Brouillon", L("kpiBrouillons"), nBrouillons.ToString(), L("kpiACompta"), "#E3B341"))
        sb.Append(Kpi("kpi-pay", "PAYEE", L("kpiPayees"), lPayees.Sum(Function(r) Montant(r, "Total")).ToString("C0"),
                      String.Format(L("kpiFactures"), lPayees.Count), "#43B47A"))
        litKpis.Text = sb.ToString()

        Dim etats As New List(Of Tuple(Of String, String, Integer, String)) From {
            Tuple.Create("", L("chipToutes"), rows.Count, ""),
            Tuple.Create("Brouillon", L("chipBrouillons"), nBrouillons, ""),
            Tuple.Create("Comptabilisé", L("chipComptabilisees"), nCompta, "")}
        Dim pays As New List(Of Tuple(Of String, String, Integer, String)) From {
            Tuple.Create("", L("chipTous"), rows.Count, ""),
            Tuple.Create("EN_RETARD", L("payLate"), lRetard.Count, "#E35D55"),
            Tuple.Create("PARTIELLE", L("payPartial"), rows.Where(Function(r) PayDe(r) = "PARTIELLE").Count(), "#E3B341"),
            Tuple.Create("OUVERTE", L("payOpen"), rows.Where(Function(r) PayDe(r) = "OUVERTE").Count(), "#1B4F9C"),
            Tuple.Create("PAYEE", L("payPaid"), lPayees.Count, "#43B47A"),
            Tuple.Create("IN_PROGRESS", L("payInProgressShort"), rows.Where(Function(r) PayDe(r) = "IN_PROGRESS").Count(), "#AEBBCD")}
        litChips.Text = Groupe(L("colEtat"), "etat", EtatsCsv, etats) & Groupe(L("colPaiement"), "pay", PaiementsCsv, pays)
    End Sub

    ''' <summary>Un indicateur : actif quand son jeu est exactement le filtre posé.</summary>
    Private Function Kpi(groupe As String, valeurs As String, lab As String, val As String, sub_ As String, point As String) As String
        Dim actif As Boolean
        If groupe = "kpi-etat" Then
            actif = (EtatsCsv = valeurs AndAlso PaiementsCsv = "")
        Else
            actif = (PaiementsCsv = valeurs AndAlso EtatsCsv = "")
        End If
        Return "<button type=""button"" class=""fc-kpi" & If(actif, " on", "") & """ aria-pressed=""" & If(actif, "true", "false") &
               """ onclick=""fcChip('" & groupe & "','" & valeurs & "')"">" &
               "<span class=""lab""><i style=""background:" & point & """></i>" & Server.HtmlEncode(lab) & "</span>" &
               "<span class=""val"">" & Server.HtmlEncode(val) & "</span>" &
               "<span class=""sub"">" & Server.HtmlEncode(sub_) & "</span></button>"
    End Function

    ''' <summary>Un groupe de puces (libellé, puis une puce par valeur avec son décompte).</summary>
    Private Function Groupe(titre As String, grp As String, csv As String, puces As List(Of Tuple(Of String, String, Integer, String))) As String
        Dim choisis As HashSet(Of String) = LireCsv(csv)
        Dim sb As New StringBuilder()
        sb.Append("<div class=""fc-groupe"">").Append(Server.HtmlEncode(titre)).Append("<div class=""fc-chips"">")
        For Each p In puces
            Dim actif As Boolean = If(p.Item1 = "", choisis.Count = 0, choisis.Contains(p.Item1))
            sb.Append("<button type=""button"" class=""fc-chip").Append(If(actif, " on", "")).Append(""" aria-pressed=""").Append(If(actif, "true", "false")).
               Append(""" onclick=""fcChip('").Append(grp).Append("','").Append(HttpUtility.JavaScriptStringEncode(p.Item1)).Append("')"">")
            If p.Item4 <> "" Then sb.Append("<i style=""background:").Append(p.Item4).Append("""></i>")
            sb.Append(Server.HtmlEncode(p.Item2)).Append(" <b>").Append(p.Item3).Append("</b></button>")
        Next
        sb.Append("</div></div>")
        Return sb.ToString()
    End Function


    ''' <summary>Applique les libellés localisés (fr/en/es) aux contrôles serveur de la page.</summary>
    Private Sub ApplyLocalization()
        SetLiteral(Me, "litPageTitle", L("pageTitleShort"))
        litRubrique.Text = L("rubrique")
        litSousTitre.Text = L("sousTitre")
        btnAddCustomerInvoice.Text = L("addInvoice")
        btnImportSquare.Text = L("importSquare")
        btnImportSquare.ToolTip = L("importSquareTip")
        tbSearch.Attributes("placeholder") = L("searchPh")
        rwInvoice.Title = L("winInvoiceTitle")
        rwEncaissement.Title = L("winCashInTitle")
        rwSquarePay.Title = L("winSquare")
        SetLiteral(Me, "litDlgTitle", L("dlgEmailTitle"))
        SetLiteral(Me, "litDlgQuestion", L("dlgEmailQuestion"))
        SetLiteral(Me, "litDlgCancel", L("dlgCancel"))
        SetLiteral(Me, "litDlgWithout", L("dlgWithout"))
        SetLiteral(Me, "litDlgWithoutSub", L("dlgWithoutSub"))
        SetLiteral(Me, "litDlgWith", L("dlgWith"))
        SetLiteral(Me, "litDlgWithSub", L("dlgWithSub"))
        SetLiteral(Me, "litDlgLink", L("dlgLink"))
        SetLiteral(Me, "litDlgLinkSub", L("dlgLinkSub"))
        SetLiteral(Me, "litDlgPaidNote", L("dlgPaidNote"))
        SetLiteral(Me, "litMediaOptTitle", L("mediaOptTitle"))
        SetLiteral(Me, "litInclGeo", L("inclGeo"))
        ' Titre/sous-titre de la visionneuse : posés par LoadInvoicePhotos (qui
        ' s'exécute après Page_Load), pas ici.
        SetLiteral(Me, "litPhotoClose", L("dlgCancel"))
    End Sub

    ''' <summary>Libellés des en-têtes de colonnes / message vide (dans les templates du RadListView).</summary>
    Private Sub rlvClientsFactures_PreRender(sender As Object, e As EventArgs) Handles rlvClientsFactures.PreRender
        SetSortHeader(rlvClientsFactures, "lnkSortNum", L("colNum"), "NumeroSort")
        SetSortHeader(rlvClientsFactures, "lnkSortDue", L("colDueDate"), "DueDate")
        SetSortHeader(rlvClientsFactures, "lnkSortCustomer", L("colCustomer"), "NameSort")
        SetSortHeader(rlvClientsFactures, "lnkSortPay", L("colStatutPaiement"), "StatutPaiement")
        SetSortHeader(rlvClientsFactures, "lnkSortReste", L("colResteAPayer"), "ResteAPayer")
        SetSortHeader(rlvClientsFactures, "lnkSortTotal", L("colTotal"), "Total")
        SetSortHeader(rlvClientsFactures, "lnkSortEtat", L("colEtat"), "Status")
        SetLiteral(rlvClientsFactures, "litColAction", L("colAction"))
        SetLiteral(rlvClientsFactures, "litEmpty", L("empty"))
    End Sub

    ' =====================================================================
    ' Tri de la grille — toutes les colonnes sauf « Action »
    ' ---------------------------------------------------------------------
    ' Le tri s'applique sur la DataTable, donc sur les colonnes BRUTES :
    ' NumeroSort et NameSort (le numéro et le client affichés contiennent du
    ' HTML), DocumentDate, DueDate, StatutPaiement, ResteAPayer, DejaRecu,
    ' Total, Status. Colonne et sens sont conservés en session, comme les
    ' filtres : on retrouve son tri en revenant sur la page.
    ' =====================================================================

    Private Property SortCol() As String
        Get
            Return If(TryCast(Session("CustInv.SortCol"), String), "DocumentDate")
        End Get
        Set(value As String)
            Session("CustInv.SortCol") = value
        End Set
    End Property

    Private Property SortDesc() As Boolean
        Get
            Dim v As Object = Session("CustInv.SortDesc")
            Return v Is Nothing OrElse CBool(v)   ' défaut : plus récent en premier
        End Get
        Set(value As Boolean)
            Session("CustInv.SortDesc") = value
        End Set
    End Property

    ''' <summary>Libellé d'un entête cliquable, avec la flèche du tri courant.</summary>
    Private Sub SetSortHeader(root As Control, id As String, text As String, col As String)
        Dim lnk = TryCast(FindDeep(root, id), LinkButton)
        If lnk Is Nothing Then Return
        Dim fleche As String = ""
        If String.Equals(SortCol, col, StringComparison.OrdinalIgnoreCase) Then
            fleche = If(SortDesc, " ▼", " ▲")
        End If
        lnk.Text = Server.HtmlEncode(text) & fleche
    End Sub

    ''' <summary>Clic sur un entête : même colonne = sens inversé, sinon
    ''' nouvelle colonne en ordre croissant.</summary>
    Private Sub ApplySortCommand(col As String)
        If String.IsNullOrEmpty(col) Then Return
        If String.Equals(SortCol, col, StringComparison.OrdinalIgnoreCase) Then
            SortDesc = Not SortDesc
        Else
            SortCol = col
            SortDesc = False
        End If
    End Sub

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

    ''' <summary>Traductions (fr/en/es).</summary>
    Protected Function L(key As String) As String
        Dim lang As String = CurrentLang
        Select Case key
            Case "pageTitle" : Return Choose3(lang, "Factures clients — 60Sec-AI", "Customer invoices — 60Sec-AI", "Facturas de clientes — 60Sec-AI")
            Case "pageTitleShort" : Return Choose3(lang, "Factures clients", "Customer invoices", "Facturas de clientes")
            Case "addInvoice" : Return Choose3(lang, "+ Nouvelle facture", "+ New invoice", "+ Nueva factura")
            Case "importSquare" : Return Choose3(lang, "Importer de Square", "Import from Square", "Importar de Square")
            Case "importSquareTip" : Return Choose3(lang, "Rapatrier les factures et paiements Square comme factures clients", "Bring back Square invoices and payments as customer invoices", "Traer facturas y pagos de Square como facturas de clientes")
            Case "searchPh" : Return Choose3(lang, "Chercher un client ou des n° de facture (FCD-0012, FCD-0018)", "Search a customer or invoice no. (FCD-0012, FCD-0018)", "Buscar un cliente o n.º de factura (FCD-0012, FCD-0018)")
            Case "colNum" : Return Choose3(lang, "Numéro", "Number", "Número")
            Case "colDate" : Return Choose3(lang, "Date", "Date", "Fecha")
            Case "colDueDate" : Return Choose3(lang, "Échéance", "Due date", "Vencimiento")
            Case "colCustomer" : Return Choose3(lang, "Client", "Customer", "Cliente")
            Case "colStatutPaiement" : Return Choose3(lang, "Paiement", "Payment", "Pago")
            Case "colResteAPayer" : Return Choose3(lang, "Reste", "Balance", "Saldo")
            Case "colDejaRecu" : Return Choose3(lang, "Déjà reçu", "Received", "Recibido")
            Case "colTotal" : Return Choose3(lang, "Total", "Total", "Total")
            Case "colEtat" : Return Choose3(lang, "État", "Status", "Estado")
            Case "colAction" : Return Choose3(lang, "Action", "Action", "Acción")
            Case "tipCashIn" : Return Choose3(lang, "Encaissement", "Cash receipt", "Cobro")
            Case "tipInvoiceSend" : Return Choose3(lang, "Envoyer la facture / Encaisser", "Send invoice / Collect", "Enviar factura / Cobrar")
            Case "checkAll" : Return Choose3(lang, "Tout cocher", "Check all", "Marcar todo")
            Case "filterStateAll" : Return Choose3(lang, "État : tous", "State: all", "Estado: todos")
            Case "filterPayAll" : Return Choose3(lang, "Paiement : tous", "Payment: all", "Pago: todos")
            Case "stDraft" : Return Choose3(lang, "Brouillon", "Draft", "Borrador")
            Case "stPosted" : Return Choose3(lang, "Comptabilisé", "Posted", "Contabilizado")
            Case "payOpen" : Return Choose3(lang, "Ouverte", "Open", "Abierta")
            Case "payPartial" : Return Choose3(lang, "Partielle", "Partial", "Parcial")
            Case "payLate" : Return Choose3(lang, "En retard", "Overdue", "Vencida")
            Case "payPaid" : Return Choose3(lang, "Payée", "Paid", "Pagada")
            Case "payInProgress" : Return Choose3(lang, "En cours (brouillon)", "In progress (draft)", "En curso (borrador)")
            Case "tipPost" : Return Choose3(lang, "Comptabiliser la facture", "Post the invoice", "Contabilizar la factura")
            Case "confirmPost" : Return Choose3(lang,
                "Comptabiliser ce brouillon ? Le numéro officiel, la date de facture et l'échéance seront attribués, et la facture ne pourra plus être modifiée.",
                "Post this draft? The official number, invoice date and due date will be assigned, and the invoice can no longer be edited.",
                "¿Contabilizar este borrador? Se asignarán el número oficial, la fecha de factura y el vencimiento, y la factura ya no podrá modificarse.")
            Case "confirmPostTitle" : Return Choose3(lang, "Comptabiliser la facture", "Post the invoice", "Contabilizar la factura")
            Case "msgPosted" : Return Choose3(lang, "Facture comptabilisée.", "Invoice posted.", "Factura contabilizada.")
            Case "msgPostFailed" : Return Choose3(lang, "Comptabilisation impossible.", "Posting failed.", "No se pudo contabilizar.")
            Case "tipEdit" : Return Choose3(lang, "Modifier", "Edit", "Editar")
            Case "tipDelete" : Return Choose3(lang, "Supprimer", "Delete", "Eliminar")
            Case "empty" : Return Choose3(lang, "Aucune facture ne correspond à ces filtres.", "No invoice matches these filters.", "Ninguna factura coincide con estos filtros.")
            Case "winInvoiceTitle" : Return Choose3(lang, "Ajouter / Modifier une facture", "Add / Edit invoice", "Agregar / Editar factura")
            Case "winCashInTitle" : Return Choose3(lang, "Ajouter / Modifier un encaissement", "Add / Edit cash receipt", "Agregar / Editar cobro")
            Case "winEditInvoice" : Return Choose3(lang, "Modifier une facture", "Edit invoice", "Editar factura")
            Case "winViewInvoice" : Return Choose3(lang, "Consulter la facture (lecture seule)", "View invoice (read-only)", "Ver la factura (solo lectura)")
            Case "winAddInvoice" : Return Choose3(lang, "Ajouter une facture", "Add invoice", "Agregar factura")
            Case "winEditCashIn" : Return Choose3(lang, "Modifier un encaissement", "Edit cash receipt", "Editar cobro")
            Case "winAddCashIn" : Return Choose3(lang, "Ajouter un encaissement", "Add cash receipt", "Agregar cobro")
            Case "winSquare" : Return Choose3(lang, "Encaisser (Square)", "Collect (Square)", "Cobrar (Square)")
            Case "dlgEmailTitle" : Return Choose3(lang, "Envoyer la facture / Encaisser", "Send invoice / Collect", "Enviar factura / Cobrar")
            Case "dlgEmailQuestion" : Return Choose3(lang, "Que voulez-vous faire&nbsp;?", "What do you want to do?", "¿Qué desea hacer?")
            Case "dlgCancel" : Return Choose3(lang, "Annuler", "Cancel", "Cancelar")
            Case "dlgWithout" : Return Choose3(lang, "Envoyer la facture par courriel", "Send the invoice by email", "Enviar la factura por correo")
            Case "dlgWithoutSub" : Return Choose3(lang, "PDF en pièce jointe, sans lien de paiement.", "PDF attached, no payment link.", "PDF adjunto, sin enlace de pago.")
            Case "dlgWith" : Return Choose3(lang, "Envoyer par courriel avec lien de paiement", "Send by email with payment link", "Enviar por correo con enlace de pago")
            Case "dlgWithSub" : Return Choose3(lang, "PDF en pièce jointe + bouton « Payer maintenant » (Square).", "PDF attached + « Pay now » button (Square).", "PDF adjunto + botón « Pagar ahora » (Square).")
            Case "dlgLink" : Return Choose3(lang, "Obtenir le lien de paiement seulement", "Get the payment link only", "Obtener solo el enlace de pago")
            Case "dlgLinkSub" : Return Choose3(lang, "Génère le lien Square à copier (texto, téléphone, en personne). Aucun courriel envoyé.", "Generates the Square link to copy (text, phone, in person). No email sent.", "Genera el enlace Square para copiar (SMS, teléfono, en persona). No se envía correo.")
            Case "dlgPaidNote" : Return Choose3(lang, "Facture déjà payée : les options de paiement ne sont pas offertes.", "Invoice already paid: payment options are not available.", "Factura ya pagada: las opciones de pago no están disponibles.")
            Case "msgNotFound" : Return Choose3(lang, "Facture introuvable.", "Invoice not found.", "Factura no encontrada.")
            Case "msgNoEmail" : Return Choose3(lang, "Aucun courriel de facturation pour ce client.", "No billing email for this customer.", "No hay correo de facturación para este cliente.")
            Case "msgPdfFail" : Return Choose3(lang, "Impossible de générer le PDF de la facture.", "Unable to generate the invoice PDF.", "No se pudo generar el PDF de la factura.")
            Case "msgSent" : Return Choose3(lang, "Facture {0} envoyée à {1}.", "Invoice {0} sent to {1}.", "Factura {0} enviada a {1}.")
            Case "noteAlreadyPaid" : Return Choose3(lang, " (lien Square non ajouté : facture déjà payée)", " (Square link not added: invoice already paid)", " (enlace Square no agregado: factura ya pagada)")
            Case "noteNotConnected" : Return Choose3(lang, " (lien Square non ajouté : compte Square non connecté)", " (Square link not added: Square account not connected)", " (enlace Square no agregado: cuenta Square no conectada)")
            Case "noteNotGenerated" : Return Choose3(lang, " (lien Square non généré)", " (Square link not generated)", " (enlace Square no generado)")
            Case "noteError" : Return Choose3(lang, " (lien Square non ajouté : ", " (Square link not added: ", " (enlace Square no agregado: ")
            Case "msgImportDone" : Return Choose3(lang, "{0} facture(s) et {1} paiement(s) traités depuis Square.", "{0} invoice(s) and {1} payment(s) processed from Square.", "{0} factura(s) y {1} pago(s) procesados desde Square.")
            Case "msgImportError" : Return Choose3(lang, "Erreur lors de l'import Square : ", "Error during Square import: ", "Error durante la importación de Square: ")
            Case "msgBoxTitle" : Return Choose3(lang, "Information", "Information", "Información")
            Case "mediaOptTitle" : Return Choose3(lang, "À inclure dans le courriel", "Include in the email", "Incluir en el correo")
            Case "inclPhotos" : Return Choose3(lang, "Joindre les {0} photo(s) prises sur place", "Attach the {0} photo(s) taken on site", "Adjuntar las {0} foto(s) tomadas en el lugar")
            Case "inclGeo" : Return Choose3(lang, "Inclure le lien vers le lieu d'intervention", "Include the link to the job location", "Incluir el enlace al lugar de intervención")
            Case "notePhotos" : Return Choose3(lang, " ({0} photo(s) jointe(s), {1})", " ({0} photo(s) attached, {1})", " ({0} foto(s) adjuntada(s), {1})")
            Case "noteGeo" : Return Choose3(lang, " (lieu d'intervention inclus)", " (job location included)", " (lugar de intervención incluido)")
            Case "tipPhotos" : Return Choose3(lang, "{0} photo(s) prise(s) sur place — cliquer pour voir", "{0} photo(s) taken on site — click to view", "{0} foto(s) tomadas en el lugar — clic para ver")
            Case "tipGeo" : Return Choose3(lang, "Lieu d'intervention — ouvrir la carte", "Job location — open the map", "Lugar de intervención — abrir el mapa")
            Case "photoTitle" : Return Choose3(lang, "Photos — facture {0}", "Photos — invoice {0}", "Fotos — factura {0}")
            Case "photoSubtitle" : Return Choose3(lang, "{0} photo(s)", "{0} photo(s)", "{0} foto(s)")
            Case "photoNone" : Return Choose3(lang, "Aucune photo pour cette facture.", "No photo for this invoice.", "Ninguna foto para esta factura.")
            Case "photoGeoLabel" : Return Choose3(lang, "Lieu d'intervention", "Job location", "Lugar de intervención")
            Case "photoGeoAt" : Return Choose3(lang, "capté le {0}", "captured on {0}", "capturado el {0}")
            Case "photoGeoLink" : Return Choose3(lang, "Ouvrir dans Google Maps", "Open in Google Maps", "Abrir en Google Maps")
            Case "rubrique" : Return Choose3(lang, "Ventes", "Sales", "Ventas")
            Case "sousTitre" : Return Choose3(lang, "Vos factures et ce qu'on vous doit.", "Your invoices and what you are owed.", "Sus facturas y lo que le deben.")
            Case "kpiARecevoir" : Return Choose3(lang, "À recevoir", "To receive", "Por cobrar")
            Case "kpiOuvertes" : Return Choose3(lang, "{0} facture(s) ouverte(s)", "{0} open invoice(s)", "{0} factura(s) abierta(s)")
            Case "kpiFactures" : Return Choose3(lang, "{0} facture(s)", "{0} invoice(s)", "{0} factura(s)")
            Case "kpiBrouillons" : Return Choose3(lang, "Brouillons", "Drafts", "Borradores")
            Case "kpiACompta" : Return Choose3(lang, "à comptabiliser", "to post", "por contabilizar")
            Case "kpiPayees" : Return Choose3(lang, "Payées", "Paid", "Pagadas")
            Case "chipToutes" : Return Choose3(lang, "Toutes", "All", "Todas")
            Case "chipTous" : Return Choose3(lang, "Tous", "All", "Todos")
            Case "chipBrouillons" : Return Choose3(lang, "Brouillons", "Drafts", "Borradores")
            Case "chipComptabilisees" : Return Choose3(lang, "Comptabilisées", "Posted", "Contabilizadas")
            Case "colPaiement" : Return Choose3(lang, "Paiement", "Payment", "Pago")
            Case "payInProgressShort" : Return Choose3(lang, "En cours", "In progress", "En curso")
            Case "emise" : Return Choose3(lang, "émise ", "issued ", "emitida ")
            Case "recu" : Return Choose3(lang, "reçu {0}", "received {0}", "recibido {0}")
            Case "pied" : Return Choose3(lang, "{0} sur {1} factures · le numéro ouvre la facture, le $ enregistre un paiement", "{0} of {1} invoices · the number opens the invoice, the $ records a payment", "{0} de {1} facturas · el número abre la factura, el $ registra un pago")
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
    Private Sub rlvClientsFactures_NeedDataSource(sender As Object, e As RadListViewNeedDataSourceEventArgs) Handles rlvClientsFactures.NeedDataSource
        ChargerIndicateurs()
        Dim dt As DataTable = GetData()
        rlvClientsFactures.DataSource = pgListe.Decouper(dt)
        litPied.Text = Server.HtmlEncode(String.Format(L("pied"), If(dt Is Nothing, 0, dt.Rows.Count), TotalFactures))
    End Sub




    Private Function GetData() As DataTable
        Dim q As String = tbSearch.Text.Trim()
        Dim sSearch As String = tbSearch.Text


        Dim p As New Collection
        p.Add(New SqlClient.SqlParameter("@CompanyGUID", Company))
        p.Add(New SqlClient.SqlParameter("@Search", sSearch))
        p.Add(New SqlClient.SqlParameter("@Etats", EtatsCsv))
        p.Add(New SqlClient.SqlParameter("@StatutsPaiement", PaiementsCsv))
        Dim ds As DataSet = ExecuteSQLds("s0026GetCustomersInvoices", p)
        If ds Is Nothing OrElse ds.Tables.Count = 0 Then Return Nothing

        Dim dt As DataTable = ds.Tables(0)
        If dt.Columns.Contains(SortCol) Then
            dt.DefaultView.Sort = "[" & SortCol & "]" & If(SortDesc, " DESC", " ASC")
            dt = dt.DefaultView.ToTable()
        End If
        Return dt
    End Function

    ''' <summary>Le bouton "Encaisser" est visible tant que la facture n'est pas entièrement payée.</summary>
    Public Function CanCollect(statutPaiement As Object) As Boolean
        If statutPaiement Is Nothing OrElse IsDBNull(statutPaiement) Then Return True
        Return statutPaiement.ToString().Trim().ToUpperInvariant() <> "PAYEE"
    End Function

    ' =====================================================================
    ' Visibilité des actions de la grille
    '   Brouillon         → seul « Comptabiliser » est offert.
    '   Facture impayée   → encaissement et envoi.
    '   Facture payée     → ni encaissement ni envoi (plus rien à réclamer).
    ' =====================================================================

    ''' <summary>
    ''' Vrai pour un brouillon, c'est-à-dire un document explicitement marqué
    ''' NON_COMPTABILISE (ce qu'écrit s0040SaveInvoiceItems à la création).
    ''' Le statut vide ou NULL, lui, désigne des factures anciennes jamais
    ''' estampillées (19 en base au 2026-09-03, avec de vrais numéros) : elles
    ''' ne sont PAS des brouillons et gardent leurs boutons habituels.
    ''' </summary>
    Public Function IsDraft(item As Object) As Boolean
        Dim v As Object = DataBinder.Eval(item, "ComptabilisationStatus")
        If v Is Nothing OrElse IsDBNull(v) Then Return False
        Return v.ToString().Trim().ToUpperInvariant() = "NON_COMPTABILISE"
    End Function

    ''' <summary>Vrai si la facture est entièrement payée.</summary>
    Public Function IsPaid(item As Object) As Boolean
        Return Not CanCollect(DataBinder.Eval(item, "StatutPaiement"))
    End Function

    ''' <summary>« Comptabiliser » : uniquement sur un brouillon.</summary>
    Public Function ShowPost(item As Object) As Boolean
        Return IsDraft(item)
    End Function

    ''' <summary>« Encaisser » : facture comptabilisée et pas encore soldée.</summary>
    Public Function ShowCollect(item As Object) As Boolean
        Return (Not IsDraft(item)) AndAlso (Not IsPaid(item))
    End Function

    ''' <summary>« Envoyer la facture » : même règle que l'encaissement.</summary>
    Public Function ShowSend(item As Object) As Boolean
        Return (Not IsDraft(item)) AndAlso (Not IsPaid(item))
    End Function

    ''' <summary>
    ''' Confirmation avant comptabilisation (geste irréversible).
    '''
    ''' Surtout pas de « return confirm(...); » ici : ces boutons sont rendus en
    ''' <c>type="button"</c>, donc ASP.NET colle son <c>__doPostBack</c> À LA SUITE
    ''' du script d'OnClientClick. Un <c>return</c> sortirait du gestionnaire avant
    ''' l'appel et le clic ne partirait jamais au serveur. On sort donc uniquement
    ''' quand l'utilisateur annule.
    ''' </summary>
    Public Function FormatDate2Lines(value As Object) As String
        ' Date sur deux lignes dans la grille : « 26 sept. » puis l'année en
        ' dessous, en gris. La colonne reste étroite sans que la date soit
        ' coupée à un endroit arbitraire.
        If value Is Nothing OrElse IsDBNull(value) Then Return ""
        Dim d As DateTime = CDate(value)
        Dim fr As New Globalization.CultureInfo("fr-FR")
        Return Server.HtmlEncode(d.ToString("dd MMM", fr)) &
               "<span class=""year"">" & d.Year.ToString() & "</span>"
    End Function

    Public Function ConfirmPost() As String
        Dim msg As String = HttpUtility.JavaScriptStringEncode(L("confirmPost"), True)
        Dim ttl As String = HttpUtility.JavaScriptStringEncode(L("confirmPostTitle"), True)
        Return "return confirmPostInvoice(this, " & msg & ", " & ttl & ");"
    End Function

    ''' <summary>Entier sûr pour un argument JavaScript (0 si NULL / non numérique) :
    ''' évite un « openInvoiceActions(5,,... ) » qui casserait tout le dialogue.</summary>
    Public Function FormatIntForJs(value As Object) As String
        If value Is Nothing OrElse IsDBNull(value) Then Return "0"
        Dim n As Integer
        If Integer.TryParse(value.ToString(), n) Then Return n.ToString(System.Globalization.CultureInfo.InvariantCulture)
        Return "0"
    End Function

    ''' <summary>Formate un montant pour l'URL (point décimal, InvariantCulture).</summary>
    Public Function FormatAmountForUrl(value As Object) As String
        If value Is Nothing OrElse IsDBNull(value) Then Return "0"
        Try
            Return Convert.ToDecimal(value).ToString("F2", System.Globalization.CultureInfo.InvariantCulture)
        Catch
            Return "0"
        End Try
    End Function

    ' =====================================================================
    ' Les cellules de la liste, au style du gabarit « Portail du client »
    ' =====================================================================

    ''' <summary>La date courte dans la langue de la session (« 26 sept. 2026 »).</summary>
    Private Function DateCourte(v As Object) As String
        If v Is Nothing OrElse IsDBNull(v) Then Return "—"
        Dim d As DateTime = CDate(v)
        Dim ci As New Globalization.CultureInfo(If(CurrentLang = "en", "en-CA", If(CurrentLang = "es", "es-ES", "fr-CA")))
        Return Server.HtmlEncode(d.ToString("d MMM yyyy", ci))
    End Function

    ''' <summary>L'échéance en gras, la date d'émission en petit dessous.</summary>
    Public Function EcheanceCell(due As Object, docDate As Object) As String
        Dim sb As New StringBuilder()
        sb.Append("<b>").Append(DateCourte(due)).Append("</b>")
        If docDate IsNot Nothing AndAlso Not IsDBNull(docDate) Then
            sb.Append("<span>").Append(Server.HtmlEncode(String.Format(L("emise"), ""))).Append(DateCourte(docDate)).Append("</span>")
        End If
        Return sb.ToString()
    End Function

    ''' <summary>Le statut de paiement en pastille colorée (les couleurs du gabarit).</summary>
    Public Function PayPill(statut As Object) As String
        Dim code As String = Convert.ToString(statut).Trim().ToUpperInvariant()
        Dim lab As String, bg As String, fg As String
        Select Case code
            Case "EN_RETARD" : lab = L("payLate") : bg = "#FDECEA" : fg = "#A3261C"
            Case "PARTIELLE" : lab = L("payPartial") : bg = "#FBF1DC" : fg = "#7A5200"
            Case "OUVERTE" : lab = L("payOpen") : bg = "#E8EDF5" : fg = "#143A73"
            Case "PAYEE" : lab = L("payPaid") : bg = "#E3F3EA" : fg = "#0F5A3A"
            Case "IN_PROGRESS" : lab = L("payInProgressShort") : bg = "#F2F5F9" : fg = "#5B6B86"
            Case Else : Return "<span class=""fc-pay"" style=""color:#5B6B86"">—</span>"
        End Select
        Return "<span class=""fc-pay"" style=""background:" & bg & ";color:" & fg & """>" & Server.HtmlEncode(lab) & "</span>"
    End Function

    ''' <summary>La classe de la cellule « Reste » : en rouge quand la facture est en retard.</summary>
    Public Function ResteClass(statut As Object) As String
        Return "c-reste" & If(Convert.ToString(statut).Trim().ToUpperInvariant() = "EN_RETARD", " retard", "")
    End Function

    ''' <summary>Le reste à payer ; le déjà reçu en petit dessous quand il y en a un.</summary>
    Public Function ResteCell(reste As Object, deja As Object) As String
        Dim r As Decimal = If(reste Is Nothing OrElse IsDBNull(reste), 0D, Convert.ToDecimal(reste))
        Dim d As Decimal = If(deja Is Nothing OrElse IsDBNull(deja), 0D, Convert.ToDecimal(deja))
        Dim s As String = Server.HtmlEncode(r.ToString("C2"))
        If d > 0D Then s &= "<span>" & Server.HtmlEncode(String.Format(L("recu"), d.ToString("C2"))) & "</span>"
        Return s
    End Function

    ''' <summary>L'état comptable : vert avec un cadenas quand la facture est comptabilisée, gris sinon.</summary>
    Public Function EtatCell(status As Object, compta As Object) As String
        Dim comptabilisee As Boolean = (Convert.ToString(compta) = "COMPTABILISE")
        Dim brut As String = Convert.ToString(status)
        Dim lab As String = brut
        If brut = "Comptabilisé" Then lab = L("stPosted")
        If brut = "Brouillon" Then lab = L("stDraft")
        Dim fg As String = If(comptabilisee OrElse brut = "Comptabilisé", "#0F5A3A", "#44536E")
        Dim sb As New StringBuilder()
        sb.Append("<span class=""fc-etat"" style=""color:").Append(fg).Append(""">")
        If comptabilisee Then
            sb.Append("<svg aria-hidden=""true"" width=""15"" height=""15"" viewBox=""0 0 24 24"" fill=""none"" stroke=""currentColor"" stroke-width=""2.4"" stroke-linecap=""round"" stroke-linejoin=""round""><path d=""M6 11h12v10H6zM8 11V7a4 4 0 0 1 8 0v4""></path></svg>")
        End If
        sb.Append(Server.HtmlEncode(lab)).Append("</span>")
        Return sb.ToString()
    End Function



    ' =====================================================================
    ' MÉDIAS CAPTÉS PAR L'APP MOBILE (60SecAI) : photos de chantier + géoloc.
    ' Les données sont écrites par 60SecAI.Api (T063DocumentPhoto et
    ' T060Document.Latitude/Longitude) ; ici on ne fait que les consulter.
    ' =====================================================================

    ''' <summary>
    ''' Badges « photos » et « lieu » affichés sous le nom du client. Retourne ""
    ''' quand la facture n'a ni photo ni géolocalisation (cas le plus courant),
    ''' pour ne pas alourdir la grille d'un conteneur vide.
    ''' </summary>
    Public Function RenderMediaBadges(idObj As Object, photoCountObj As Object,
                                      latObj As Object, lngObj As Object) As String
        Dim id As Integer = 0
        If Not Integer.TryParse(FormatIntForJs(idObj), id) OrElse id <= 0 Then Return ""

        Dim count As Integer = 0
        If photoCountObj IsNot Nothing AndAlso Not IsDBNull(photoCountObj) Then
            Integer.TryParse(photoCountObj.ToString(), count)
        End If

        Dim lat As Double = 0, lng As Double = 0
        Dim hasGeo As Boolean = TryGetGeo(latObj, lngObj, lat, lng)

        If count <= 0 AndAlso Not hasGeo Then Return ""

        Dim sb As New System.Text.StringBuilder()
        sb.Append("<span class=""media-badges"">")

        If count > 0 Then
            sb.Append("<span class=""media-badge"" title=""")
            sb.Append(Server.HtmlEncode(String.Format(L("tipPhotos"), count)))
            sb.Append(""" onclick=""openPhotos(").Append(id).Append(");"">")
            sb.Append(SvgCamera()).Append(count.ToString(System.Globalization.CultureInfo.InvariantCulture))
            sb.Append("</span>")
        End If

        If hasGeo Then
            sb.Append("<span class=""media-badge"" title=""")
            sb.Append(Server.HtmlEncode(L("tipGeo")))
            sb.Append(""" onclick=""openMap(").Append(InvariantNum(lat)).Append(",").Append(InvariantNum(lng))
            sb.Append(");"">").Append(SvgPin()).Append("</span>")
        End If

        sb.Append("</span>")
        Return sb.ToString()
    End Function

    ''' <summary>
    ''' Extrait la géolocalisation d'une ligne. Latitude/Longitude sont des FLOAT :
    ''' on convertit depuis l'objet SQL plutôt que depuis sa chaîne, qui serait
    ''' formatée selon la culture courante (« 45,52 » en fr-CA) et ne se reparserait
    ''' pas en invariant.
    ''' </summary>
    Private Shared Function TryGetGeo(latObj As Object, lngObj As Object,
                                      ByRef lat As Double, ByRef lng As Double) As Boolean
        lat = 0 : lng = 0
        If latObj Is Nothing OrElse IsDBNull(latObj) OrElse
           lngObj Is Nothing OrElse IsDBNull(lngObj) Then Return False
        Try
            lat = Convert.ToDouble(latObj)
            lng = Convert.ToDouble(lngObj)
            Return True
        Catch
            Return False
        End Try
    End Function

    ''' <summary>La facture porte-t-elle une géolocalisation ? (liaison de la grille)</summary>
    Public Function HasGeo(latObj As Object, lngObj As Object) As Boolean
        Dim lat As Double, lng As Double
        Return TryGetGeo(latObj, lngObj, lat, lng)
    End Function

    ''' <summary>Nombre en culture invariante (point décimal) pour un argument JS.</summary>
    Private Shared Function InvariantNum(value As Double) As String
        Return value.ToString("0.######", System.Globalization.CultureInfo.InvariantCulture)
    End Function

    Private Shared Function SvgCamera() As String
        Return "<svg viewBox=""0 0 24 24"" fill=""none"" stroke=""currentColor"" stroke-width=""2"" " &
               "stroke-linecap=""round"" stroke-linejoin=""round"">" &
               "<path d=""M14.5 4h-5L7 7H4a2 2 0 0 0-2 2v9a2 2 0 0 0 2 2h16a2 2 0 0 0 2-2V9a2 2 0 0 0-2-2h-3l-2.5-3Z""/>" &
               "<circle cx=""12"" cy=""13"" r=""3""/></svg>"
    End Function

    Private Shared Function SvgPin() As String
        Return "<svg viewBox=""0 0 24 24"" fill=""none"" stroke=""currentColor"" stroke-width=""2"" " &
               "stroke-linecap=""round"" stroke-linejoin=""round"">" &
               "<path d=""M20 10c0 6-8 12-8 12s-8-6-8-12a8 8 0 0 1 16 0Z""/>" &
               "<circle cx=""12"" cy=""10"" r=""3""/></svg>"
    End Function

    ''' <summary>
    ''' Remplit la visionneuse avec les photos de la facture puis l'affiche.
    ''' La lecture est scopée à la compagnie de la session (s0727) : la grille
    ''' n'expose que le nombre de photos, jamais leurs identifiants.
    ''' </summary>
    Private Sub LoadInvoicePhotos(invoiceId As Integer)
        Dim p As New Collection
        p.Add(New SqlClient.SqlParameter("@CompanyGUID", Company))
        p.Add(New SqlClient.SqlParameter("@DocumentId", invoiceId))
        Dim ds As DataSet = ExecuteSQLds("s0727GetInvoicePhotos", p)

        ' Jeu 0 = en-tête du document ; vide = facture inexistante ou d'une autre compagnie.
        If ds Is Nothing OrElse ds.Tables.Count = 0 OrElse ds.Tables(0).Rows.Count = 0 Then
            ShowSquareMessage(L("msgNotFound"))
            Return
        End If
        Dim head As DataRow = ds.Tables(0).Rows(0)
        Dim docNumber As String = If(IsDBNull(head("DocumentNumber")), invoiceId.ToString(),
                                     head("DocumentNumber").ToString())

        Dim photos As DataTable = If(ds.Tables.Count > 1, ds.Tables(1), Nothing)
        Dim nb As Integer = If(photos Is Nothing, 0, photos.Rows.Count)

        SetLiteral(Me, "litPhotoTitle", String.Format(L("photoTitle"), Server.HtmlEncode(docNumber)))
        SetLiteral(Me, "litPhotoSubtitle", String.Format(L("photoSubtitle"), nb))

        Dim sb As New System.Text.StringBuilder()

        ' Bloc géolocalisation (si l'app mobile l'a captée).
        If Not IsDBNull(head("Latitude")) AndAlso Not IsDBNull(head("Longitude")) Then
            Dim lat As Double = Convert.ToDouble(head("Latitude"))
            Dim lng As Double = Convert.ToDouble(head("Longitude"))
            Dim coords As String = InvariantNum(lat) & ", " & InvariantNum(lng)
            sb.Append("<div class=""photo-geo""><strong>").Append(Server.HtmlEncode(L("photoGeoLabel")))
            sb.Append("</strong> : ").Append(Server.HtmlEncode(coords))
            If Not IsDBNull(head("GeoCapturedAt")) Then
                sb.Append(" (").Append(Server.HtmlEncode(String.Format(L("photoGeoAt"),
                    CDate(head("GeoCapturedAt")).ToString("yyyy-MM-dd HH:mm")))).Append(")")
            End If
            sb.Append(" — <a href=""https://www.google.com/maps?q=").Append(InvariantNum(lat)).Append(",")
            sb.Append(InvariantNum(lng)).Append(""" target=""_blank"" rel=""noopener"">")
            sb.Append(Server.HtmlEncode(L("photoGeoLink"))).Append("</a></div>")
        End If

        If nb = 0 Then
            sb.Append("<div style=""color:#64748b;font-size:13px"">").Append(Server.HtmlEncode(L("photoNone"))).Append("</div>")
        Else
            sb.Append("<div class=""photo-grid"">")
            For Each r As DataRow In photos.Rows
                ' Le blob n'est jamais dans le DataSet : chaque vignette est servie
                ' par InvoicePhoto.ashx, lui aussi scopé à la compagnie de la session.
                Dim url As String = "InvoicePhoto.ashx?d=" & invoiceId.ToString(System.Globalization.CultureInfo.InvariantCulture) &
                                    "&p=" & Convert.ToInt32(r("Id")).ToString(System.Globalization.CultureInfo.InvariantCulture)
                sb.Append("<a class=""photo-item"" href=""").Append(url).Append(""" target=""_blank"" rel=""noopener"">")
                sb.Append("<img src=""").Append(url).Append(""" alt="""" loading=""lazy"" />")
                sb.Append("<span class=""photo-cap"">").Append(Server.HtmlEncode(PhotoCaption(r))).Append("</span></a>")
            Next
            sb.Append("</div>")
        End If

        SetLiteral(Me, "litPhotoBody", sb.ToString())
        ScriptManager.RegisterStartupScript(Me, Me.GetType(), "showPhotos", "showPhotos();", True)
    End Sub

    ''' <summary>Légende d'une vignette : date de prise (EXIF si connue) et poids.</summary>
    Private Shared Function PhotoCaption(r As DataRow) As String
        Dim parts As New List(Of String)
        If Not IsDBNull(r("Created")) Then
            parts.Add(CDate(r("Created")).ToString("yyyy-MM-dd HH:mm"))
        End If
        If Not IsDBNull(r("SizeBytes")) Then
            Dim ko As Double = Convert.ToDouble(r("SizeBytes")) / 1024.0
            If ko >= 1024 Then
                parts.Add((ko / 1024.0).ToString("N1") & " Mo")
            Else
                parts.Add(ko.ToString("N0") & " Ko")
            End If
        End If
        Return String.Join(" · ", parts)
    End Function

    Private Sub SaveInvoicePdfToDb(fileName As String, contentType As String, pdfBytes As Byte())
        'Dim cs As String = ConfigurationManager.ConnectionStrings("YourConnectionStringName").ConnectionString

        '        Using cn As New SqlConnection(cs)
        '            cn.Open()

        '            Dim sql As String =
        '    "MERGE dbo.CustomerInvoicePdf AS tgt
        'USING (SELECT @InvoiceId AS InvoiceId) AS src
        'ON tgt.InvoiceId = src.InvoiceId
        'WHEN MATCHED THEN
        '    UPDATE SET FileName=@FileName, ContentType=@ContentType, PdfData=@PdfData, CreatedOn=SYSUTCDATETIME()
        'WHEN NOT MATCHED THEN
        '    INSERT (InvoiceId, FileName, ContentType, PdfData)
        '    VALUES (@InvoiceId, @FileName, @ContentType, @PdfData);"

        '            Using cmd As New SqlCommand(sql, cn)
        '                cmd.Parameters.AddWithValue("@InvoiceId", invoiceId)
        '                cmd.Parameters.AddWithValue("@FileName", fileName)
        '                cmd.Parameters.AddWithValue("@ContentType", contentType)
        '                cmd.Parameters.Add("@PdfData", SqlDbType.VarBinary, -1).Value = pdfBytes
        '                cmd.ExecuteNonQuery()
        '            End Using
        '        End Using
    End Sub

    Private Sub RAP1_AjaxRequest(sender As Object, e As AjaxRequestEventArgs) Handles RAP1.AjaxRequest
        Dim arg As String = If(e.Argument, "")
        If arg = "refreshgrid" Then
            rlvClientsFactures.Rebind()
        ElseIf arg.StartsWith("photos|") Then
            ' Format : photos|<invoiceId>
            Dim photoId As Integer = 0
            Integer.TryParse(arg.Split("|"c)(1), photoId)
            If photoId > 0 Then LoadInvoicePhotos(photoId)
            ' Le RadAjaxPanel re-rend tout son contenu : sans rebind, la grille
            ' repartirait du ViewState. On la relit, comme le fait l'envoi courriel.
            rlvClientsFactures.Rebind()
        ElseIf arg.StartsWith("sendmail|") Then
            ' Format : sendmail|<invoiceId>|<includeSquare>|<includePhotos>|<includeGeo> (0/1)
            Dim parts As String() = arg.Split("|"c)
            Dim invoiceId As Integer = 0
            Dim includeSquare As Boolean = False
            Dim includePhotos As Boolean = False
            Dim includeGeo As Boolean = False
            If parts.Length >= 3 Then
                Integer.TryParse(parts(1), invoiceId)
                includeSquare = (parts(2) = "1")
            End If
            If parts.Length >= 5 Then
                includePhotos = (parts(3) = "1")
                includeGeo = (parts(4) = "1")
            End If
            If invoiceId > 0 Then SendInvoiceByEmail(invoiceId, includeSquare, includePhotos, includeGeo)
            rlvClientsFactures.Rebind()
        End If
    End Sub



    Private Sub rlvClientsFactures_ItemDataBound(sender As Object, e As RadListViewItemEventArgs) Handles rlvClientsFactures.ItemDataBound
        If TypeOf e.Item Is Telerik.Web.UI.RadListViewDataItem Then


            Dim item As Telerik.Web.UI.RadListViewDataItem = CType(e.Item, Telerik.Web.UI.RadListViewDataItem)
            Dim data As DataRowView = CType(item.DataItem, DataRowView)



            If Convert.ToString(data("ComptabilisationStatus")) = "COMPTABILISE" Then
                Dim btnDelete As Button = CType(item.FindControl("btnDelete"), Button)
                btnDelete.CssClass &= " btn-icon-lock-red readonly-click-block"

                btnDelete.CommandName = ""


            End If


        End If

    End Sub

    ''' <summary>
    ''' Gère les boutons CommandName de la grille (DownloadPdf, DeleteInvoice, etc.)
    ''' </summary>
    Private Sub rlvClientsFactures_ItemCommand(sender As Object, e As RadListViewCommandEventArgs) Handles rlvClientsFactures.ItemCommand


        Select Case e.CommandName

            Case "CreatePdf"
                Dim invoiceId As Integer = 0
                Integer.TryParse(e.CommandArgument.ToString(), invoiceId)
                If invoiceId > 0 Then
                    Dim oPdf As New clsGenerateInvoicePDF()
                    oPdf.GenerateAndDownloadPdf(invoiceId)
                    rlvClientsFactures.Rebind()
                End If

            Case "DeleteInvoice"
                Dim invoiceId As Integer = 0
                Integer.TryParse(e.CommandArgument.ToString(), invoiceId)
                DeleteDocument(invoiceId)
                rlvClientsFactures.Rebind()

            Case "SortBy"
                ApplySortCommand(If(e.CommandArgument, "").ToString())
                pgListe.Reinitialiser()
                rlvClientsFactures.Rebind()

        End Select
    End Sub

    ''' <summary>
    ''' Envoie la facture (PDF en pièce jointe) au courriel de facturation du
    ''' client via le service de courriels (T400Mails + T402Attachments).
    ''' Reply-To = courriel vérifié de la compagnie. Le PDF est généré au besoin.
    ''' </summary>
    Private Sub SendInvoiceByEmail(invoiceId As Integer, includeSquare As Boolean,
                                   includePhotos As Boolean, includeGeo As Boolean)

        ' Le numéro de facture arrive dans un argument AJAX : il doit être à la compagnie (T306).
        If Not Appartient("DOCUMENT", invoiceId) Then
            ShowSquareMessage(L("msgNotFound"))
            Return
        End If

        ' 1. Charger les données de la facture
        Dim p As New Collection
        p.Add(New SqlClient.SqlParameter("@InvoiceId", invoiceId))
        Dim ds As DataSet = ExecuteSQLds("s0696GetInvoiceForEmail", p)
        If ds Is Nothing OrElse ds.Tables(0).Rows.Count = 0 Then
            ShowSquareMessage(L("msgNotFound"))
            Return
        End If
        Dim r As DataRow = ds.Tables(0).Rows(0)

        Dim toEmail As String = If(IsDBNull(r("Email")), "", r("Email").ToString().Trim())
        If toEmail = "" Then
            ShowSquareMessage(L("msgNoEmail"))
            Return
        End If

        ' 2. S'assurer que le PDF existe (sinon le générer)
        If IsDBNull(r("PdfData")) Then
            Dim oGen As New clsGenerateInvoicePDF()
            oGen.GenerateAndDownloadPdf(invoiceId)
            ds = ExecuteSQLds("s0696GetInvoiceForEmail", p)
            r = ds.Tables(0).Rows(0)
        End If
        If IsDBNull(r("PdfData")) Then
            ShowSquareMessage(L("msgPdfFail"))
            Return
        End If

        Dim pdfBytes As Byte() = CType(r("PdfData"), Byte())
        Dim docNumber As String = If(IsDBNull(r("DocumentNumber")), invoiceId.ToString(), r("DocumentNumber").ToString())
        Dim companyName As String = If(IsDBNull(r("CompanyName")), "", r("CompanyName").ToString())
        Dim docGuid As String = If(IsDBNull(r("DocumentGUID")), "", r("DocumentGUID").ToString())
        Dim fileName As String = If(IsDBNull(r("PdfFileName")) OrElse r("PdfFileName").ToString() = "",
                                    "Facture_" & docNumber & ".pdf", r("PdfFileName").ToString())
        Dim companyGuid As Guid = CType(r("CompanyGUID"), Guid)
        Dim reste As Decimal = If(IsDBNull(r("ResteAPayer")), 0D, CDec(r("ResteAPayer")))

        ' 3b. Lien de paiement Square (optionnel, sur le solde restant)
        Dim squareLinkHtml As String = ""
        Dim squareNote As String = ""
        If includeSquare Then
            squareLinkHtml = BuildSquarePaymentLink(invoiceId, docNumber, companyName, toEmail, reste, companyGuid, squareNote)
        End If

        ' 3c. Médias captés par l'app mobile. Un seul appel sert les deux options :
        ' s0727 renvoie l'en-tête (géoloc) puis la liste des photos, scopé compagnie.
        Dim geoHtml As String = ""
        Dim photoRows As New List(Of DataRow)
        If includePhotos OrElse includeGeo Then
            Dim pm2 As New Collection
            pm2.Add(New SqlClient.SqlParameter("@CompanyGUID", Company))
            pm2.Add(New SqlClient.SqlParameter("@DocumentId", invoiceId))
            Dim dsm2 As DataSet = ExecuteSQLds("s0727GetInvoicePhotos", pm2)
            If dsm2 IsNot Nothing AndAlso dsm2.Tables.Count > 0 AndAlso dsm2.Tables(0).Rows.Count > 0 Then
                If includeGeo Then
                    Dim h As DataRow = dsm2.Tables(0).Rows(0)
                    Dim glat As Double, glng As Double
                    If TryGetGeo(h("Latitude"), h("Longitude"), glat, glng) Then
                        ' Lien Google Maps public : le destinataire n'a pas de session ici.
                        Dim mapUrl As String = "https://www.google.com/maps?q=" &
                                               InvariantNum(glat) & "," & InvariantNum(glng)
                        geoHtml = "<p style=""margin-top:18px""><strong>Lieu d'intervention :</strong> " &
                                  "<a href=""" & mapUrl & """>" & Server.HtmlEncode(
                                      InvariantNum(glat) & ", " & InvariantNum(glng)) & "</a></p>"
                    End If
                End If
                If includePhotos AndAlso dsm2.Tables.Count > 1 Then
                    For Each pr As DataRow In dsm2.Tables(1).Rows
                        photoRows.Add(pr)
                    Next
                End If
            End If
        End If

        ' 4. Corps HTML (+ lien de visualisation en secours)
        Dim viewUrl As String = "https://60sec.ca/InvoicePdf.ashx?g=" & docGuid
        Dim subject As String = "Facture " & docNumber & If(companyName <> "", " — " & companyName, "")
        Dim body As New System.Text.StringBuilder()
        body.Append("<div style=""font-family:Arial,sans-serif;font-size:14px;color:#0f172a"">")
        body.Append("<p>Bonjour,</p>")
        body.Append("<p>Veuillez trouver ci-jointe la facture <strong>").Append(Server.HtmlEncode(docNumber)).Append("</strong>")
        If companyName <> "" Then body.Append(" de ").Append(Server.HtmlEncode(companyName))
        body.Append(".</p>")
        body.Append("<p><a href=""").Append(viewUrl).Append(""" style=""display:inline-block;padding:10px 18px;background:#2563eb;color:#ffffff;text-decoration:none;border-radius:8px;font-weight:700"">Voir la facture (PDF)</a></p>")
        If squareLinkHtml <> "" Then body.Append(squareLinkHtml)
        If photoRows.Count > 0 Then
            body.Append("<p style=""margin-top:18px"">Vous trouverez également ")
            body.Append(photoRows.Count.ToString(System.Globalization.CultureInfo.InvariantCulture))
            body.Append(If(photoRows.Count = 1, " photo prise", " photos prises"))
            body.Append(" sur place en pièce jointe.</p>")
        End If
        If geoHtml <> "" Then body.Append(geoHtml)
        body.Append("<p>Merci de votre confiance.</p>")
        If companyName <> "" Then body.Append("<p>").Append(Server.HtmlEncode(companyName)).Append("</p>")
        body.Append("</div>")

        ' 5. Insérer le courriel sortant (BD MailService) -> MailId
        Dim pm As New Collection
        pm.Add(New SqlClient.SqlParameter("@To", toEmail))
        pm.Add(New SqlClient.SqlParameter("@Subject", subject))
        pm.Add(New SqlClient.SqlParameter("@HTMLBody", body.ToString()))
        ' Reply-To = courriel vérifié de la compagnie (règle centralisée, sinon NULL)
        CompanyMail.AddReplyToParam(pm, ConnectionString, companyGuid)
        Dim dsm As DataSet = ExecuteSQLdsMail("s0610InsertOutboundMail", pm)
        Dim mailId As Integer = Convert.ToInt32(dsm.Tables(0).Rows(0)(0))

        ' 6. Joindre le PDF (T402Attachments + drapeau HaveAttachment)
        Dim pa As New Collection
        pa.Add(New SqlClient.SqlParameter("@FileName", fileName))
        pa.Add(New SqlClient.SqlParameter("@content", pdfBytes))
        pa.Add(New SqlClient.SqlParameter("@MailId", mailId))
        pa.Add(New SqlClient.SqlParameter("@ContentType", "application/pdf"))
        pa.Add(New SqlClient.SqlParameter("@ContentId", ""))
        ExecuteSQLMail("s1579InsertAttachemnt_A", pa)

        ' 7. Joindre les photos demandées. Le blob n'était pas dans la liste (s0727
        ' ne renvoie que les métadonnées) : on le relit photo par photo via s0728,
        ' lui aussi scopé compagnie. Ce sont des originaux d'appareil photo, donc
        ' quelques Mo chacun — d'où le total rappelé dans la confirmation.
        Dim photoNote As String = ""
        If photoRows.Count > 0 Then
            Dim attached As Integer = 0
            Dim totalBytes As Long = 0
            Dim optimizer As New clsReceiptImageOptimizer()
            For Each pr As DataRow In photoRows
                Dim pc As New Collection
                pc.Add(New SqlClient.SqlParameter("@CompanyGUID", Company))
                pc.Add(New SqlClient.SqlParameter("@DocumentId", invoiceId))
                pc.Add(New SqlClient.SqlParameter("@PhotoId", Convert.ToInt32(pr("Id"))))
                Dim dsp As DataSet = ExecuteSQLds("s0728GetInvoicePhotoContent", pc)
                If dsp Is Nothing OrElse dsp.Tables.Count = 0 OrElse dsp.Tables(0).Rows.Count = 0 Then Continue For
                Dim prow As DataRow = dsp.Tables(0).Rows(0)
                If IsDBNull(prow("ImageSource")) Then Continue For

                Dim bytes As Byte() = CType(prow("ImageSource"), Byte())
                Dim pName As String = If(IsDBNull(prow("FileName")) OrElse prow("FileName").ToString() = "",
                                         "photo_" & Convert.ToInt32(pr("Id")).ToString() & ".jpg",
                                         prow("FileName").ToString())
                Dim pType As String = If(IsDBNull(prow("ContentType")) OrElse prow("ContentType").ToString() = "",
                                         "image/jpeg", prow("ContentType").ToString())

                ' Redimensionnement pour le courriel : les originaux font 2-3 Mo pièce
                ' et plusieurs photos dépasseraient vite les limites des serveurs de
                ' courriel. L'original reste intact en base ; seule la copie jointe
                ' est réduite. OptimizeForEmail retourne le tableau d'entrée lui-même
                ' quand elle n'a rien pu (ou rien eu) à réduire : la comparaison de
                ' référence dit s'il faut annoncer du JPEG.
                Dim sendBytes As Byte() = optimizer.OptimizeForEmail(bytes)
                If Not Object.ReferenceEquals(sendBytes, bytes) Then
                    pType = "image/jpeg"
                    pName = System.IO.Path.ChangeExtension(pName, ".jpg")
                End If

                Dim pp As New Collection
                pp.Add(New SqlClient.SqlParameter("@FileName", pName))
                pp.Add(New SqlClient.SqlParameter("@content", sendBytes))
                pp.Add(New SqlClient.SqlParameter("@MailId", mailId))
                pp.Add(New SqlClient.SqlParameter("@ContentType", pType))
                pp.Add(New SqlClient.SqlParameter("@ContentId", ""))
                ExecuteSQLMail("s1579InsertAttachemnt_A", pp)

                attached += 1
                totalBytes += sendBytes.LongLength
            Next
            If attached > 0 Then
                photoNote = String.Format(L("notePhotos"), attached, FormatBytes(totalBytes))
            End If
        End If

        Dim geoNote As String = If(geoHtml <> "", L("noteGeo"), "")

        ShowSquareMessage(String.Format(L("msgSent"), docNumber, toEmail) &
                          squareNote & photoNote & geoNote)
    End Sub

    ''' <summary>Taille lisible (Ko / Mo) pour la confirmation d'envoi.</summary>
    Private Shared Function FormatBytes(bytes As Long) As String
        Dim ko As Double = bytes / 1024.0
        If ko >= 1024 Then Return (ko / 1024.0).ToString("N1") & " Mo"
        Return ko.ToString("N0") & " Ko"
    End Function

    ''' <summary>
    ''' Génère un lien de paiement Square (page hébergée) sur le solde restant de la
    ''' facture et retourne le bloc HTML (bouton « Payer ») à insérer dans le courriel.
    ''' Estampille la facture avec le SquareOrderId (réconciliation webhook, s0688).
    ''' Après paiement le client est renvoyé sur la page « merci » brandée, comme pour
    ''' le lien généré depuis la fenêtre « Encaisser » (clsSquare.PaymentRedirectUrl).
    ''' Retourne "" si impossible (Square non connecté, solde nul, erreur) et remplit
    ''' <paramref name="note"/> avec la raison (affichée dans la confirmation).
    ''' </summary>
    Private Function BuildSquarePaymentLink(invoiceId As Integer, docNumber As String,
                                            companyName As String, buyerEmail As String,
                                            reste As Decimal, companyGuid As Guid,
                                            ByRef note As String) As String
        Try
            If reste <= 0D Then
                note = L("noteAlreadyPaid")
                Return ""
            End If

            Dim token As String = ""
            Try
                token = GetValidSquareAccessToken()
            Catch
            End Try
            If String.IsNullOrEmpty(token) Then
                note = L("noteNotConnected")
                Return ""
            End If

            Dim locationId As String = clsSquare.GetMainLocationId(token)
            Dim cents As Long = CLng(Math.Round(reste * 100D))
            Dim name As String = "Facture #" & docNumber
            Dim redirectUrl As String = clsSquare.PaymentRedirectUrl(CurrentLang, reste, companyName, companyGuid)
            Dim linkRes As clsSquare.SquarePaymentLinkResult =
                clsSquare.CreatePaymentLink(token, locationId, cents, name, "Facture client #" & docNumber,
                                            companyName, buyerEmail, UserEmail, redirectUrl)

            If linkRes Is Nothing OrElse String.IsNullOrEmpty(linkRes.Url) Then
                note = L("noteNotGenerated")
                Return ""
            End If

            ' Réconciliation : estampiller la facture avec le SquareOrderId.
            If Not String.IsNullOrEmpty(linkRes.OrderId) Then
                Dim ps As New Collection
                ps.Add(New SqlClient.SqlParameter("@CompanyGUID", Company))
                ps.Add(New SqlClient.SqlParameter("@DocumentId", invoiceId))
                ps.Add(New SqlClient.SqlParameter("@SquareOrderId", linkRes.OrderId))
                ExecuteSQL("s0688LinkDocumentToSquareOrder", ps)
            End If

            Return "<p><a href=""" & linkRes.Url & """ style=""display:inline-block;padding:10px 18px;" &
                   "background:#16a34a;color:#ffffff;text-decoration:none;border-radius:8px;font-weight:700"">" &
                   "Payer maintenant (" & reste.ToString("N2") & " $)</a></p>"
        Catch ex As Exception
            note = L("noteError") & ex.Message & ")"
            Return ""
        End Try
    End Function

    ''' <summary>
    ''' Clic sur « Comptabiliser » d'une ligne de la grille. Le bouton appelle
    ''' directement ce gestionnaire (plutôt que de passer par ItemCommand du
    ''' RadListView) : l'identifiant du document voyage dans CommandArgument.
    ''' </summary>
    Protected Sub btnPost_Click(sender As Object, e As EventArgs)
        Dim b As Button = TryCast(sender, Button)
        If b Is Nothing Then Return

        Dim invoiceId As Integer = 0
        Integer.TryParse(If(b.CommandArgument, "").Trim(), invoiceId)
        If invoiceId <= 0 Then
            ShowSquareMessage(L("msgPostFailed"))
            Return
        End If

        PostDocument(invoiceId)
        rlvClientsFactures.Rebind()
    End Sub

    ''' <summary>
    ''' Comptabilise un brouillon depuis la grille : sp_ComptabiliserDocument
    ''' attribue le numéro officiel, la date de facture (aujourd'hui) et
    ''' l'échéance (date + délai du client), puis écrit au journal. Toute erreur
    ''' remontée par la procédure est affichée telle quelle : elle explique ce
    ''' qui manque (aucune ligne, total à zéro, période fermée…).
    ''' </summary>
    Sub PostDocument(invoiceId As Integer)
        If Not Appartient("DOCUMENT", invoiceId) Then Return
        Try
            Dim p As New Collection
            p.Add(New SqlClient.SqlParameter("@DocumentId", invoiceId))
            ExecuteSQL("sp_ComptabiliserDocument", p)
            ShowSquareMessage(L("msgPosted"))
        Catch ex As SqlClient.SqlException
            ShowSquareMessage(ex.Message)
        Catch ex As Exception
            ShowSquareMessage(L("msgPostFailed"))
            System.Diagnostics.Debug.WriteLine("PostDocument: " & ex.Message)
        End Try
    End Sub

    Sub DeleteDocument(invoiceId As Integer)

        Dim p As New Collection
        p.Add(New SqlClient.SqlParameter("@DocumentId", invoiceId))
        p.Add(New SqlClient.SqlParameter("@CompanyGUID", Company))
        Dim ds As DataSet = ExecuteSQLds("s317DeleteDocument ", p)
        If ds.Tables(0).Rows(0)("RetCode") = 2 Then


        End If
    End Sub



    Private Sub btnSearch_Click(sender As Object, e As EventArgs) Handles btnSearch.Click
        pgListe.Reinitialiser()
        rlvClientsFactures.Rebind()
    End Sub

    ''' <summary>Un clic dans la pagination (page ou « Par page ») : la liste est reliée.</summary>
    Private Sub pgListe_PageChanged(sender As Object, e As EventArgs) Handles pgListe.PageChanged
        rlvClientsFactures.Rebind()
    End Sub

    Private Sub btnClear_Click(sender As Object, e As EventArgs) Handles btnClear.Click
        pgListe.Reinitialiser()
        tbSearch.Text = ""
        ' Le bouton « effacer » remet aussi les filtres à zéro : sinon la grille
        ' reste filtrée alors que la recherche paraît vide.
        EtatsCsv = "" : PaiementsCsv = ""
        rlvClientsFactures.Rebind()
    End Sub

    ' ── Import des factures + paiements Square (sens entrant, a la demande) ──

    Protected Sub btnImportSquare_Click(sender As Object, e As EventArgs) Handles btnImportSquare.Click
        Try
            Dim token As String = GetValidSquareAccessToken()
            Dim locationId As String = GetCompanySquareLocationId()

            Dim invCount As Integer = 0, payCount As Integer = 0

            ' 1. Factures Square -> Factures Clients (entete + lignes via l'Order)
            Dim invoices As List(Of clsSquare.SquareInvoiceRemote) = clsSquare.ListInvoices(token, locationId)
            If invoices IsNot Nothing Then
                For Each inv As clsSquare.SquareInvoiceRemote In invoices
                    If String.IsNullOrEmpty(inv.InvoiceId) Then Continue For
                    EnsureClient(inv)
                    Dim order As clsSquare.SquareOrderRemote = Nothing
                    If Not String.IsNullOrEmpty(inv.OrderId) Then order = clsSquare.RetrieveOrder(token, inv.OrderId)
                    UpsertSquareInvoice(inv, order, Nothing, Nothing)
                    invCount += 1
                Next
            End If

            ' 2. Paiements Square -> rapprochement (Paye) ou creation facture payee (vente TPV)
            Dim payments As List(Of clsSquare.SquarePaymentRemote) = clsSquare.ListPayments(token, locationId)
            If payments IsNot Nothing Then
                For Each pay As clsSquare.SquarePaymentRemote In payments
                    If String.IsNullOrEmpty(pay.PaymentId) Then Continue For
                    Dim needsInvoice As Boolean = ApplyPayment(pay)
                    If needsInvoice Then
                        Dim order As clsSquare.SquareOrderRemote = Nothing
                        If Not String.IsNullOrEmpty(pay.OrderId) Then order = clsSquare.RetrieveOrder(token, pay.OrderId)
                        If order Is Nothing Then order = SyntheticOrder(pay)
                        Dim inv As New clsSquare.SquareInvoiceRemote()
                        inv.OrderId = pay.OrderId
                        inv.CustomerId = pay.CustomerId
                        inv.Status = pay.Status
                        UpsertSquareInvoice(inv, order, pay.PaymentId, pay.Status)
                    End If
                    payCount += 1
                Next
            End If

            ShowSquareMessage(String.Format(L("msgImportDone"), invCount, payCount))
            rlvClientsFactures.Rebind()
        Catch ex As Exception
            ShowSquareMessage(L("msgImportError") & ex.Message)
        End Try
    End Sub

    ''' <summary>Garantit le client local (SquareCustomerId -> T050Party) via le snapshot destinataire.</summary>
    Private Sub EnsureClient(inv As clsSquare.SquareInvoiceRemote)
        If inv Is Nothing OrElse String.IsNullOrEmpty(inv.CustomerId) Then Return
        Dim p As New Collection
        p.Add(New SqlClient.SqlParameter("@CompanyGUID", Company))
        p.Add(New SqlClient.SqlParameter("@SquareCustomerId", inv.CustomerId))
        p.Add(New SqlClient.SqlParameter("@SquareCustomerVersion", DBNull.Value))
        p.Add(New SqlClient.SqlParameter("@ReferenceId", DBNull.Value))
        p.Add(New SqlClient.SqlParameter("@Name", NzP(inv.RecipientName)))
        p.Add(New SqlClient.SqlParameter("@Email", NzP(inv.RecipientEmail)))
        p.Add(New SqlClient.SqlParameter("@Phone", NzP(inv.RecipientPhone)))
        p.Add(New SqlClient.SqlParameter("@Address1", NzP(inv.RecipientAddress1)))
        p.Add(New SqlClient.SqlParameter("@Address2", NzP(inv.RecipientAddress2)))
        p.Add(New SqlClient.SqlParameter("@City", NzP(inv.RecipientCity)))
        p.Add(New SqlClient.SqlParameter("@PostalCode", NzP(inv.RecipientPostalCode)))
        ExecuteSQLds("s0666UpsertClientFromSquare", p)
    End Sub

    ''' <summary>Rapproche un paiement (s0672) ; retourne True si aucune facture ne correspond.</summary>
    Private Function ApplyPayment(pay As clsSquare.SquarePaymentRemote) As Boolean
        Dim p As New Collection
        p.Add(New SqlClient.SqlParameter("@CompanyGUID", Company))
        p.Add(New SqlClient.SqlParameter("@SquareOrderId", NzP(pay.OrderId)))
        p.Add(New SqlClient.SqlParameter("@SquarePaymentId", pay.PaymentId))
        p.Add(New SqlClient.SqlParameter("@SquareStatus", NzP(pay.Status)))
        p.Add(New SqlClient.SqlParameter("@AmountCents", If(pay.AmountCents <> 0, CObj(pay.AmountCents), DBNull.Value)))
        Dim ds As DataSet = ExecuteSQLds("s0672ApplySquarePayment", p)
        If ds IsNot Nothing AndAlso ds.Tables.Count > 0 AndAlso ds.Tables(0).Rows.Count > 0 _
           AndAlso ds.Tables(0).Columns.Contains("NeedsInvoice") Then
            Return CBool(ds.Tables(0).Rows(0)("NeedsInvoice"))
        End If
        Return False
    End Function

    ''' <summary>Appelle s0671UpsertInvoiceFromSquare (entete + lignes TVP).</summary>
    Private Sub UpsertSquareInvoice(inv As clsSquare.SquareInvoiceRemote,
                                    order As clsSquare.SquareOrderRemote,
                                    paymentId As String,
                                    paymentStatus As String)

        Dim status As String = If(Not String.IsNullOrEmpty(paymentStatus), paymentStatus,
                                  If(inv IsNot Nothing, inv.Status, Nothing))
        Dim orderId As String = If(order IsNot Nothing, order.OrderId,
                                   If(inv IsNot Nothing, inv.OrderId, Nothing))
        Dim customerId As String = If(inv IsNot Nothing AndAlso Not String.IsNullOrEmpty(inv.CustomerId),
                                      inv.CustomerId, If(order IsNot Nothing, order.CustomerId, Nothing))

        Using conn As New SqlClient.SqlConnection(ConnectionString)
            Using cmd As New SqlClient.SqlCommand("s0671UpsertInvoiceFromSquare", conn)
                cmd.CommandType = CommandType.StoredProcedure
                cmd.Parameters.AddWithValue("@CompanyGUID", Company)
                cmd.Parameters.AddWithValue("@SquareInvoiceId", NzP(If(inv IsNot Nothing, inv.InvoiceId, Nothing)))
                cmd.Parameters.AddWithValue("@SquareInvoiceVersion", If(inv IsNot Nothing AndAlso inv.Version > 0, CObj(inv.Version), DBNull.Value))
                cmd.Parameters.AddWithValue("@SquareOrderId", NzP(orderId))
                cmd.Parameters.AddWithValue("@SquarePaymentId", NzP(paymentId))
                cmd.Parameters.AddWithValue("@SquareCustomerId", NzP(customerId))
                cmd.Parameters.AddWithValue("@InvoiceNumber", NzP(If(inv IsNot Nothing, inv.InvoiceNumber, Nothing)))
                cmd.Parameters.AddWithValue("@SquareStatus", NzP(status))
                cmd.Parameters.AddWithValue("@IssueDate", DateP(If(inv IsNot Nothing, inv.IssueDate, Nothing)))
                cmd.Parameters.AddWithValue("@DueDate", DateP(If(inv IsNot Nothing, inv.DueDate, Nothing)))
                cmd.Parameters.AddWithValue("@SubTotalCents", If(order IsNot Nothing, CObj(order.SubTotalCents), DBNull.Value))
                cmd.Parameters.AddWithValue("@TpsCents", If(order IsNot Nothing, CObj(order.TpsCents), DBNull.Value))
                cmd.Parameters.AddWithValue("@TvqCents", If(order IsNot Nothing, CObj(order.TvqCents), DBNull.Value))
                cmd.Parameters.AddWithValue("@TotalCents", If(order IsNot Nothing, CObj(order.TotalCents), DBNull.Value))
                cmd.Parameters.AddWithValue("@RecipientName", NzP(If(inv IsNot Nothing, inv.RecipientName, Nothing)))
                cmd.Parameters.AddWithValue("@RecipientEmail", NzP(If(inv IsNot Nothing, inv.RecipientEmail, Nothing)))
                cmd.Parameters.AddWithValue("@RecipientPhone", NzP(If(inv IsNot Nothing, inv.RecipientPhone, Nothing)))
                cmd.Parameters.AddWithValue("@RecipientAddress1", NzP(If(inv IsNot Nothing, inv.RecipientAddress1, Nothing)))
                cmd.Parameters.AddWithValue("@RecipientAddress2", NzP(If(inv IsNot Nothing, inv.RecipientAddress2, Nothing)))
                cmd.Parameters.AddWithValue("@RecipientCity", NzP(If(inv IsNot Nothing, inv.RecipientCity, Nothing)))
                cmd.Parameters.AddWithValue("@RecipientState", NzP(If(inv IsNot Nothing, inv.RecipientState, Nothing)))
                cmd.Parameters.AddWithValue("@RecipientPostalCode", NzP(If(inv IsNot Nothing, inv.RecipientPostalCode, Nothing)))

                Dim pLines As New SqlClient.SqlParameter("@Lines", SqlDbType.Structured)
                pLines.TypeName = "dbo.TVP_SquareInvoiceLine"
                pLines.Value = BuildLinesTable(order)
                cmd.Parameters.Add(pLines)

                conn.Open()
                cmd.ExecuteNonQuery()
            End Using
        End Using
    End Sub

    ''' <summary>Order synthetique (1 ligne = montant total) pour une vente sans Order Square.</summary>
    Private Shared Function SyntheticOrder(pay As clsSquare.SquarePaymentRemote) As clsSquare.SquareOrderRemote
        Dim o As New clsSquare.SquareOrderRemote()
        o.OrderId = pay.OrderId
        o.CustomerId = pay.CustomerId
        o.TotalCents = pay.AmountCents
        o.SubTotalCents = pay.AmountCents
        o.TpsCents = 0
        o.TvqCents = 0
        Dim ln As New clsSquare.SquareOrderLine()
        ln.Name = "Vente au terminal (Square)"
        ln.Qty = 1D
        ln.UnitPriceCents = pay.AmountCents
        ln.AmountCents = pay.AmountCents
        ln.HasTax = False
        o.Lines.Add(ln)
        Return o
    End Function

    ''' <summary>Construit le TVP_SquareInvoiceLine a partir des lignes de l'Order.</summary>
    Private Shared Function BuildLinesTable(order As clsSquare.SquareOrderRemote) As DataTable
        Dim dt As New DataTable()
        dt.Columns.Add("Ordre", GetType(Integer))
        dt.Columns.Add("SquareItemId", GetType(String))
        dt.Columns.Add("Description", GetType(String))
        dt.Columns.Add("Qty", GetType(Decimal))
        dt.Columns.Add("UnitPrice", GetType(Decimal))
        dt.Columns.Add("Amount", GetType(Decimal))
        dt.Columns.Add("HasTax", GetType(Boolean))
        If order IsNot Nothing AndAlso order.Lines IsNot Nothing Then
            Dim i As Integer = 0
            For Each l As clsSquare.SquareOrderLine In order.Lines
                i += 1
                dt.Rows.Add(i,
                            If(String.IsNullOrEmpty(l.CatalogObjectId), CType(DBNull.Value, Object), l.CatalogObjectId),
                            If(l.Name, CType(DBNull.Value, Object)),
                            l.Qty,
                            l.UnitPriceCents / 100D,
                            l.AmountCents / 100D,
                            l.HasTax)
            Next
        End If
        Return dt
    End Function

    Private Shared Function NzP(s As String) As Object
        If String.IsNullOrEmpty(s) Then Return DBNull.Value
        Return s
    End Function

    Private Shared Function DateP(d As DateTime?) As Object
        If d.HasValue Then Return d.Value
        Return DBNull.Value
    End Function

    ' radalert levait « Cannot read properties of undefined (reading 'radalert') »
    ' quand il partait d'un script de demarrage, ce qui cassait le traitement de la
    ' reponse AJAX et rendait la page sourde aux clics : voir clsData.ShowMessageBox.
    Private Sub ShowSquareMessage(msg As String)
        ShowMessageBox(msg, L("msgBoxTitle"))
    End Sub
End Class
