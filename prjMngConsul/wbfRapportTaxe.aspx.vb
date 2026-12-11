Imports System.Data
Imports System.Data.SqlClient
Imports Telerik.Web.UI

Partial Public Class wbfRapportTaxe
    Inherits clsData

    ' =========================================================
    '  ÉTAT (ViewState)
    ' =========================================================

    ''' <summary>
    ''' Date de référence pour la période courante. Conservée en ViewState
    ''' pour la navigation Précédent / Suivant.
    ''' </summary>
    Private Property DateReference As Date
        Get
            If ViewState("DateRef") Is Nothing Then
                Return Date.Today
            End If
            Return DirectCast(ViewState("DateRef"), Date)
        End Get
        Set(value As Date)
            ViewState("DateRef") = value
        End Set
    End Property

    Private Property RapportId As Integer
        Get
            Return If(ViewState("RapportId"), 0)
        End Get
        Set(value As Integer)
            ViewState("RapportId") = value
        End Set
    End Property

    Private Property Frequence As String
        Get
            Return If(ViewState("Freq"), "TRIMESTRIELLE").ToString()
        End Get
        Set(value As String)
            ViewState("Freq") = value
        End Set
    End Property

    ' =========================================================
    '  PAGE LIFECYCLE
    ' =========================================================

    Protected Sub Page_Load(sender As Object, e As EventArgs) Handles Me.Load
        If Not isAuthenticated Then
            Response.Redirect("~/Default.aspx")
            Return
        End If

        ' Les boîtes posent sur le fond de la page, comme dans le gabarit.
        DirectCast(Master, SiteMaster).FondDePage = True
        ApplyLocalization()
        If EnFenetre Then
            ' (T493) Le détail d'un rapport, dans la fenêtre ouverte depuis la liste.
            litPopupCss.Text = "<style>" &
                ".mc-sidebar, .mc-app > *:not(.mc-shell), .ia-flottant, .cp-flottant, .fc-tete, .rt-carte, .period-nav .RadButton { display: none !important }" &
                ".mc-shell, .mc-maincol { padding: 0 !important; margin: 0 !important; display: block !important }" &
                ".mc-mainwrap { margin: 0 !important; padding: 0 !important; border: 0 !important; box-shadow: none !important; border-radius: 0 !important }" &
                ".tax-page { max-width: none; padding: 10px 16px 16px }" &
                "</style>"
        Else
            ' Page principale : la liste des rapports de l'exercice en cours ; le rapport
            ' d'une période (et le détail de ses écritures) s'ouvre dans la fenêtre.
            litPopupCss.Text = "<style>.rt-rapport { display: none !important }</style>"
        End If

        If Not IsPostBack Then
            DateReference = Date.Today
            ' Ouvert depuis l'activité « Déclaration de taxes à produire » (ACT_TAXES, T375) :
            ' ?date=aaaa-mm-jj = une date de la période à afficher.
            Dim qDate As Date = Date.MinValue
            If Date.TryParseExact(Request.QueryString("date"), "yyyy-MM-dd", Globalization.CultureInfo.InvariantCulture, Globalization.DateTimeStyles.None, qDate) Then
                DateReference = qDate
            Else
                qDate = Date.MinValue
            End If

            LoadFrequence()
            If EnFenetre Then
                ChargerRapport()
            Else
                PreparerExercice()
                AfficherListe()
                ' ?date= (activité « Déclaration de taxes à produire ») : ouvrir ce rapport tout de suite.
                If qDate <> Date.MinValue Then
                    Dim per As DataRow = LirePeriode(qDate)
                    If per IsNot Nothing Then
                        Dim deb As Date = CDate(per("DebutPeriode"))
                        Dim titre As String = L("listeTitre") & " — " & FormaterLibellePeriode(deb, CDate(per("FinPeriode")), per)
                        ScriptManager.RegisterStartupScript(Me, Me.GetType(), "ouvrirRapport",
                            "Sys.Application.add_load(function f(){Sys.Application.remove_load(f);choisirRapportTaxe('" & deb.ToString("yyyy-MM-dd") & "'," &
                            System.Web.HttpUtility.JavaScriptStringEncode(titre, True) & ");});", True)
                    End If
                End If
            End If
        End If
    End Sub

    ''' <summary>
    ''' Les rapports de toutes les périodes de l'exercice en cours (fPeriodeTaxe, via s0995) :
    ''' chacun est calculé par sp_GenererRapportTaxe (créé s'il manque, recalculé s'il est en
    ''' brouillon ; un rapport finalisé ou remis ne change pas). Bornes gardées pour la liste.
    ''' </summary>
    Private Sub PreparerExercice()
        Dim per As DataRow = LirePeriode(Date.Today)
        If per Is Nothing Then Return
        Dim exDebut As Date = CDate(per("ExerciceDebut")), exFin As Date = CDate(per("ExerciceFin"))
        ViewState("ExDebut") = exDebut
        ViewState("ExFin") = exFin
        Dim d As Date = exDebut, garde As Integer = 0
        While d <= exFin AndAlso garde < 13
            Try
                Using cn As New SqlConnection(ConnectionString)
                    Using cmd As New SqlCommand("dbo.sp_GenererRapportTaxe", cn)
                        cmd.CommandType = CommandType.StoredProcedure
                        cmd.Parameters.AddWithValue("@CompanyGUID", Company)
                        cmd.Parameters.AddWithValue("@DateReference", d)
                        cmd.Parameters.AddWithValue("@UserId", UserId)
                        cn.Open()
                        cmd.ExecuteNonQuery()
                    End Using
                End Using
            Catch
            End Try
            Dim p As DataRow = LirePeriode(d)
            If p Is Nothing Then Exit While
            d = CDate(p("FinPeriode")).AddDays(1)
            garde += 1
        End While
    End Sub

    ''' <summary>Applique la langue (fr/en/es) aux contrôles serveur et Literal de mise en page.</summary>
    Private Sub ApplyLocalization()
        ' Boutons / contrôles serveur
        btnPrev.Text = L("btnPrev")
        btnNext.Text = L("btnNext")
        btnRecalcul.Text = L("btnRecalcul")
        btnRemettre.Text = L("btnRemettre")
        ' (T497) Libellés de la boîte « Confirmer la remise » (construite en JavaScript)
        litRemiseLib.Text = "<script>window.REM_L=" & Newtonsoft.Json.JsonConvert.SerializeObject(New Dictionary(Of String, String) From {
            {"titre", L("winTitle")}, {"tps", L("tpsTitre")}, {"tvq", L("tvqTitre")}, {"percue", L("percueVentes")},
            {"cti", L("ctiAchats")}, {"rti", L("rtiAchats")}, {"ajust", L("ajustement")}, {"tpsN", L("tpsNette")}, {"tvqN", L("tvqNette")},
            {"total", L("totalARemettre")}, {"intro", L("winIntro")}, {"li1", L("winLi1")}, {"li2", L("winLi2")},
            {"date", L("winDateLbl").TrimEnd(":"c, " "c)}, {"ref", L("winRefLbl").TrimEnd(":"c, " "c)}, {"refPh", L("refPlaceholder")},
            {"confirmer", L("btnConfirmerRemise")}, {"annuler", L("btnAnnuler")},
            {"lienTxt", L("lienMonDossier")}, {"lienAide", L("lienMonDossierAide")}, {"lienUrl", UrlMonDossier()}}).Replace("</", "<\/") & ";</script>"

        ' Titre + sous-titre (Literal : pas de <%= %> dans la zone RadAjax)
        SetLiteral(Me, "litH2Title", L("h2Title"))
        SetLiteral(Me, "litRubrique", L("rubrique"))
        SetLiteral(Me, "litSubtitle", L("subtitle"))

        ' Bloc TPS / TVQ (Literal de libellés statiques)
        SetLiteral(Me, "litDetailTitre", L("detailTitre"))
        SetLiteral(Me, "litListeTitre", L("listeTitre"))
        SetLiteral(Me, "litTPSTitre", L("tpsTitre"))
        SetLiteral(Me, "litTPSPercueLbl", L("percueVentes"))
        SetLiteral(Me, "litTPSPayeeLbl", L("ctiAchats"))
        SetLiteral(Me, "litTPSNetteLbl", L("tpsNette"))
        SetLiteral(Me, "litTVQTitre", L("tvqTitre"))
        SetLiteral(Me, "litTVQPercueLbl", L("percueVentes"))
        SetLiteral(Me, "litTVQPayeeLbl", L("rtiAchats"))
        SetLiteral(Me, "litTVQNetteLbl", L("tvqNette"))
        SetLiteral(Me, "litTotalLbl", L("totalARemettre"))
        SetLiteral(Me, "litRemiseFaiteLbl", L("remiseFaite"))
        SetLiteral(Me, "litRefSepLbl", L("refSep"))

        ' Tableau de détail
        SetLiteral(Me, "litDetailEcrituresTitre", L("detailEcritures"))
        SetLiteral(Me, "litColDate", L("colDate"))
        SetLiteral(Me, "litColPiece", L("colPiece"))
        SetLiteral(Me, "litColLibelle", L("colLibelle"))
        SetLiteral(Me, "litColCompte", L("colCompte"))
        SetLiteral(Me, "litColCategorie", L("colCategorie"))
        SetLiteral(Me, "litColDebit", L("colDebit"))
        SetLiteral(Me, "litColCredit", L("colCredit"))

        ' Modale de confirmation de remise

    End Sub

    ''' <summary>Traductions de l'interface Rapport de remise de taxes (fr/en/es).</summary>
    ''' <summary>
    ''' Le numéro de pièce du détail : un lien qui ouvre la facture d'origine quand
    ''' l'écriture vient d'une facture (SourceType FACTURE_CLIENT / FACTURE_FOURN,
    ''' DocumentId renvoyé par sp_GenererRapportTaxe, T373) ; sinon le texte seul
    ''' (règlement, écriture manuelle).
    ''' </summary>
    Protected Function PieceCell(numero As Object, sourceType As Object, documentId As Object) As String
        Dim num As String = If(numero Is Nothing OrElse IsDBNull(numero), "", Convert.ToString(numero))
        Dim id As Integer = 0
        If documentId IsNot Nothing AndAlso Not IsDBNull(documentId) Then id = Convert.ToInt32(documentId)
        Dim src As String = If(sourceType Is Nothing OrElse IsDBNull(sourceType), "", Convert.ToString(sourceType).ToUpperInvariant())
        If id <= 0 OrElse (src <> "FACTURE_CLIENT" AndAlso src <> "FACTURE_FOURN") Then Return Server.HtmlEncode(num)
        Dim page As String = If(src = "FACTURE_CLIENT", "wbfInvoiceEdit.aspx", "wbfSupplierInvoinceEdit.aspx")
        Dim titre As String = String.Format(L(If(src = "FACTURE_CLIENT", "titreFactClient", "titreFactFourn")), num)
        Return "<button type=""button"" class=""lien-piece"" title=""" & Server.HtmlEncode(L("voirFacture")) & """ onclick=""ouvrirFacture(" & id & ", '" & page & "', " &
               Server.HtmlEncode(System.Web.HttpUtility.JavaScriptStringEncode(titre, True)) & ")"">" & Server.HtmlEncode(num) & "</button>"
    End Function

    Protected Function L(key As String) As String
        Dim lang As String = CurrentLang
        Select Case key
            Case "rubrique" : Return Choose3(lang, "Comptabilité", "Accounting", "Contabilidad")
            Case "pageTitle" : Return Choose3(lang, "Rapport de remise de taxes", "Tax remittance report", "Informe de remesa de impuestos")
            Case "h2Title" : Return Choose3(lang, "Rapport de remise de taxes (TPS / TVQ)", "Tax remittance report (GST / QST)", "Informe de remesa de impuestos (IVA / IVQ)")
            Case "subtitle" : Return Choose3(lang, "Calcul automatique des taxes perçues et payées sur la période, selon la fréquence de remise configurée.", "Automatic calculation of taxes collected and paid during the period, according to the configured remittance frequency.", "Cálculo automático de los impuestos recaudados y pagados en el período, según la frecuencia de remesa configurada.")
            Case "freqInfo" : Return Choose3(lang, "Fréquence configurée : <strong>{0}</strong>.", "Configured frequency: <strong>{0}</strong>.", "Frecuencia configurada: <strong>{0}</strong>.")
            Case "freqMensuelle" : Return Choose3(lang, "mensuelle", "monthly", "mensual")
            Case "freqTrimestrielle" : Return Choose3(lang, "trimestrielle", "quarterly", "trimestral")
            Case "freqAnnuelle" : Return Choose3(lang, "annuelle", "annual", "anual")
            Case "btnPrev" : Return Choose3(lang, "‹ Précédent", "‹ Previous", "‹ Anterior")
            Case "btnNext" : Return Choose3(lang, "Suivant ›", "Next ›", "Siguiente ›")
            Case "btnRecalcul" : Return Choose3(lang, "Recalculer", "Recalculate", "Recalcular")
            Case "btnRemettre" : Return Choose3(lang, "Marquer comme remis", "Mark as remitted", "Marcar como remitido")
            Case "periodeLabel" : Return Choose3(lang, "Période", "Period", "Período")
            Case "aucuneDonnee" : Return Choose3(lang, "Aucune donnée", "No data", "Sin datos")
            Case "detailTitre" : Return Choose3(lang, "Détail du rapport", "Report details", "Detalle del informe")
            Case "tpsTitre" : Return Choose3(lang, "TPS — 5 %", "GST — 5%", "IVA — 5 %")
            Case "tvqTitre" : Return Choose3(lang, "TVQ — 9,975 %", "QST — 9.975%", "IVQ — 9,975 %")
            Case "percueVentes" : Return Choose3(lang, "Perçue sur ventes", "Collected on sales", "Recaudado sobre ventas")
            Case "ctiAchats" : Return Choose3(lang, "CTI sur achats", "ITC on purchases", "CTI sobre compras")
            Case "rtiAchats" : Return Choose3(lang, "RTI sur achats", "ITR on purchases", "RTI sobre compras")
            Case "tpsNette" : Return Choose3(lang, "TPS nette à remettre", "Net GST to remit", "IVA neto a remitir")
            Case "tvqNette" : Return Choose3(lang, "TVQ nette à remettre", "Net QST to remit", "IVQ neto a remitir")
            Case "totalARemettre" : Return Choose3(lang, "TOTAL À REMETTRE À REVENU QUÉBEC", "TOTAL TO REMIT TO REVENU QUÉBEC", "TOTAL A REMITIR A REVENU QUÉBEC")
            Case "remiseFaite" : Return Choose3(lang, "Remise effectuée le", "Remittance made on", "Remesa efectuada el")
            Case "refSep" : Return Choose3(lang, "— Référence :", "— Reference:", "— Referencia:")
            Case "detailEcritures" : Return Choose3(lang, "Détail des écritures incluses dans le calcul", "Details of entries included in the calculation", "Detalle de los asientos incluidos en el cálculo")
            Case "colDate" : Return Choose3(lang, "Date", "Date", "Fecha")
            Case "colPiece" : Return Choose3(lang, "Pièce", "Voucher", "Comprobante")
            Case "voirFacture" : Return Choose3(lang, "Afficher la facture", "Show the invoice", "Mostrar la factura")
            Case "echeance" : Return Choose3(lang, "Déclaration et paiement avant le {0}", "Return and payment due by {0}", "Declaración y pago antes del {0}")
            Case "echeanceRetard" : Return Choose3(lang, "en retard", "overdue", "atrasado")
            Case "btnProduite" : Return Choose3(lang, "Marquer comme produite", "Mark as filed", "Marcar como presentada")
            Case "confProduiteRemb" : Return Choose3(lang, "Marquer la déclaration comme produite ? Remboursement à recevoir : {0}. Le rapport sera finalisé et ne changera plus.", "Mark the return as filed? Refund to receive: {0}. The report will be finalized and will no longer change.", "¿Marcar la declaración como presentada? Reembolso por recibir: {0}. El informe quedará finalizado y no cambiará.")
            Case "confProduiteNul" : Return Choose3(lang, "Marquer la déclaration comme produite (solde nul) ? Le rapport sera finalisé et ne changera plus.", "Mark the return as filed (nil balance)? The report will be finalized and will no longer change.", "¿Marcar la declaración como presentada (saldo cero)? El informe quedará finalizado y no cambiará.")
            Case "noteRemb" : Return Choose3(lang, "Rien à remettre : un remboursement de {0} est à réclamer. Produisez quand même la déclaration auprès de Revenu Québec, puis marquez-la produite.", "Nothing to remit: a refund of {0} is to be claimed. File the return with Revenu Québec anyway, then mark it as filed.", "Nada que remitir: hay un reembolso de {0} por reclamar. Presente igualmente la declaración ante Revenu Québec y márquela como presentada.")
            Case "noteNul" : Return Choose3(lang, "Rien à remettre (solde nul). La déclaration doit quand même être produite, puis marquée produite.", "Nothing to remit (nil balance). The return must still be filed, then marked as filed.", "Nada que remitir (saldo cero). La declaración debe presentarse igualmente y marcarse como presentada.")
            Case "notePasFinie" : Return Choose3(lang, "La période n’est pas terminée : le montant peut encore changer.", "The period is not over: the amount may still change.", "El período no ha terminado: el importe aún puede cambiar.")
            Case "msgProduiteOk" : Return Choose3(lang, "Déclaration marquée produite : le rapport est finalisé.", "Return marked as filed: the report is finalized.", "Declaración marcada como presentada: el informe está finalizado.")
            Case "detailFige" : Return Choose3(lang, "Rapport finalisé : ses montants sont figés. Le détail montre les écritures de la période, qui concordent avec ces montants.", "Finalized report: its amounts are frozen. The detail shows the period’s entries, which agree with these amounts.", "Informe finalizado: sus importes están fijados. El detalle muestra los asientos del período, que coinciden con esos importes.")
            Case "detailEcart" : Return Choose3(lang, "Rapport finalisé : ses montants sont figés, mais les écritures de la période ont changé depuis (écart TPS {0}, TVQ {1}). Le détail montre les écritures actuelles.", "Finalized report: its amounts are frozen, but the period’s entries have changed since (GST difference {0}, QST {1}). The detail shows the current entries.", "Informe finalizado: sus importes están fijados, pero los asientos del período han cambiado desde entonces (diferencia TPS {0}, TVQ {1}). El detalle muestra los asientos actuales.")
            Case "titreFactClient" : Return Choose3(lang, "Facture client {0}", "Customer invoice {0}", "Factura de cliente {0}")
            Case "titreFactFourn" : Return Choose3(lang, "Facture fournisseur {0}", "Supplier invoice {0}", "Factura de proveedor {0}")
            Case "colLibelle" : Return Choose3(lang, "Libellé", "Description", "Descripción")
            Case "colCompte" : Return Choose3(lang, "Compte", "Account", "Cuenta")
            Case "colCategorie" : Return Choose3(lang, "Catégorie", "Category", "Categoría")
            Case "colDebit" : Return Choose3(lang, "Débit", "Debit", "Débito")
            Case "colCredit" : Return Choose3(lang, "Crédit", "Credit", "Crédito")
            Case "winTitle" : Return Choose3(lang, "Confirmer la remise", "Confirm the remittance", "Confirmar la remesa")
            Case "winIntro" : Return Choose3(lang, "Vous allez marquer cette déclaration comme remise. Cette action :", "You are about to mark this declaration as remitted. This action:", "Va a marcar esta declaración como remitida. Esta acción:")
            Case "winLi1" : Return Choose3(lang, "créera l'écriture comptable de remise", "will create the remittance accounting entry", "creará el asiento contable de remesa")
            Case "winLi2" : Return Choose3(lang, "verrouillera la déclaration (statut PAYE)", "will lock the declaration (PAID status)", "bloqueará la declaración (estado PAGADO)")
            Case "winDateLbl" : Return Choose3(lang, "Date du paiement :", "Payment date:", "Fecha del pago:")
            Case "winRefLbl" : Return Choose3(lang, "Référence :", "Reference:", "Referencia:")
            Case "refPlaceholder" : Return Choose3(lang, "Numéro de chèque, confirmation, ...", "Cheque number, confirmation, ...", "Número de cheque, confirmación, ...")
            Case "btnConfirmer" : Return Choose3(lang, "Confirmer", "Confirm", "Confirmar")
            Case "btnAnnuler" : Return Choose3(lang, "Annuler", "Cancel", "Cancelar")
            Case "pillBrouillon" : Return Choose3(lang, "Brouillon", "Draft", "Borrador")
            Case "pillFinalise" : Return Choose3(lang, "Finalisé", "Finalized", "Finalizado")
            Case "pillRemis" : Return Choose3(lang, "Remis", "Remitted", "Remitido")
            Case "msgRecalcule" : Return Choose3(lang, "Rapport recalculé.", "Report recalculated.", "Informe recalculado.")
            Case "msgAucunRapport" : Return Choose3(lang, "Aucun rapport sélectionné.", "No report selected.", "Ningún informe seleccionado.")
            Case "msgRemiseOk" : Return Choose3(lang, "Remise effectuée.", "Remittance completed.", "Remesa completada.")
            Case "msgErreurRemise" : Return Choose3(lang, "Erreur lors de la remise : ", "Error during remittance: ", "Error durante la remesa: ")
            Case "lblTPS" : Return Choose3(lang, "TPS", "GST", "IVA")
            Case "lblTVQ" : Return Choose3(lang, "TVQ", "QST", "IVQ")
            Case "lblTotal" : Return Choose3(lang, "Total", "Total", "Total")
            Case "periodeAnnee" : Return Choose3(lang, "Année", "Year", "Año")
            Case "periodeTrim" : Return Choose3(lang, "T", "Q", "T")
            Case "listeTitre" : Return Choose3(lang, "Rapports de taxes", "Tax reports", "Informes de impuestos")
            Case "listePeriode" : Return Choose3(lang, "Période", "Period", "Período")
            Case "listeLimite" : Return Choose3(lang, "Date limite", "Due date", "Fecha límite")
            Case "listeTotal" : Return Choose3(lang, "Total à remettre", "Total to remit", "Total a remitir")
            Case "listeStatut" : Return Choose3(lang, "Statut", "Status", "Estado")
            Case "listeAVenir" : Return Choose3(lang, "À venir", "Upcoming", "Por venir")
            Case "listeVoir" : Return Choose3(lang, "Afficher ce rapport et son détail", "Show this report and its details", "Mostrar este informe y su detalle")
            Case "listeVide" : Return Choose3(lang, "Aucun rapport de taxes pour l’instant.", "No tax report yet.", "Aún no hay informes de impuestos.")
            Case "listeNote" : Return Choose3(lang, "Cliquez sur une période : son rapport s’ouvre dans une fenêtre, avec le détail de ses écritures et les boutons de remise.", "Click a period: its report opens in a window, with the detail of its entries and the remittance buttons.", "Haga clic en un período: su informe se abre en una ventana, con el detalle de sus asientos y los botones de remesa.")
            Case "listeExercice" : Return Choose3(lang, "exercice", "fiscal year", "ejercicio")
            Case "btnRemettreListe" : Return Choose3(lang, "Remettre", "Remit", "Remitir")
            Case "ajustement" : Return Choose3(lang, "Ajustement", "Adjustment", "Ajuste")
            Case "lienMonDossier" : Return Choose3(lang, "Ouvrir Mon dossier pour les entreprises", "Open My Account for businesses", "Abrir Mon dossier para empresas")
            Case "lienMonDossierAide" : Return Choose3(lang, "Produisez la déclaration et payez chez Revenu Québec, puis confirmez la remise ici.", "File the return and pay with Revenu Québec, then confirm the remittance here.", "Presente la declaración y pague en Revenu Québec; luego confirme la remesa aquí.")
            Case "btnConfirmerRemise" : Return Choose3(lang, "Confirmer la remise", "Confirm the remittance", "Confirmar la remesa")
            Case "btnAnnulerRemise" : Return Choose3(lang, "Annuler la remise", "Cancel the remittance", "Anular la remesa")
            Case "btnAnnulerProduite" : Return Choose3(lang, "Annuler « produite »", "Cancel ""filed""", "Anular «presentada»")
            Case "confAnnulerRemise" : Return Choose3(lang, "Annuler la remise de {0} ? L’écriture de remise sera extournée (retirée des livres) et le rapport redeviendra un brouillon.", "Cancel the remittance of {0}? The remittance entry will be reversed (removed from the books) and the report will be a draft again.", "¿Anular la remesa de {0}? El asiento de remesa se anulará (saldrá de los libros) y el informe volverá a ser un borrador.")
            Case "confAnnulerProduite" : Return Choose3(lang, "Annuler la production de la déclaration {0} ? Le rapport redeviendra un brouillon.", "Cancel the filing of the {0} return? The report will be a draft again.", "¿Anular la presentación de la declaración {0}? El informe volverá a ser un borrador.")
            Case "msgAnnuleOk" : Return Choose3(lang, "Remise annulée : le rapport est redevenu un brouillon.", "Remittance cancelled: the report is a draft again.", "Remesa anulada: el informe volvió a ser un borrador.")
            Case "msgErreurAnnule" : Return Choose3(lang, "Annulation impossible : ", "Cannot cancel: ", "No se puede anular: ")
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

    Private Sub LoadFrequence()
        Dim freq = LireParametre("TAX_FREQ", "TRIMESTRIELLE")
        Frequence = freq

        Dim libelleFreq As String
        Select Case freq
            Case "MENSUELLE" : libelleFreq = L("freqMensuelle")
            Case "ANNUELLE" : libelleFreq = L("freqAnnuelle")
            Case Else : libelleFreq = L("freqTrimestrielle")
        End Select
        litFreqInfo.Text = String.Format(L("freqInfo"), libelleFreq)
    End Sub

    ' =========================================================
    '  ÉVÉNEMENTS
    ' =========================================================

    ''' <summary>Dans la fenêtre ouverte depuis la liste des rapports (?popup=1).</summary>
    Private ReadOnly Property EnFenetre As Boolean
        Get
            Return Request.QueryString("popup") = "1"
        End Get
    End Property

    ''' <summary>
    ''' (T493) La fenêtre d'un rapport vient de se fermer : la page se relit (le rapport a pu
    ''' y être recalculé, remis ou produit). Avec une date, cette période devient celle affichée.
    ''' </summary>
    Protected Sub btnChoisirRapport_Click(sender As Object, e As EventArgs)
        Dim d As Date
        If Date.TryParseExact(hfDateRapport.Value, "yyyy-MM-dd", Globalization.CultureInfo.InvariantCulture, Globalization.DateTimeStyles.None, d) Then
            DateReference = d
        End If
        AfficherListe()
    End Sub

    Protected Sub btnPrev_Click(sender As Object, e As EventArgs)
        DateReference = DeplacerPeriode(DateReference, -1)
        ChargerRapport()
    End Sub

    Protected Sub btnNext_Click(sender As Object, e As EventArgs)
        DateReference = DeplacerPeriode(DateReference, 1)
        ChargerRapport()
    End Sub

    Protected Sub btnRecalcul_Click(sender As Object, e As EventArgs)
        ChargerRapport()
        ShowStatus("success", L("msgRecalcule"))
    End Sub

    Protected Sub btnRemettre_Click(sender As Object, e As EventArgs)
        ' La modale s'ouvre via JavaScript, pas besoin d'action serveur ici
    End Sub

    Protected Sub btnConfirmerRemise_Click(sender As Object, e As EventArgs)
        ' (T496) Depuis la liste : le rapport de la ligne (hfRapportId), s'il est bien à la compagnie.
        Dim id As Integer = RapportId
        Dim x As Integer
        If Not EnFenetre AndAlso Integer.TryParse(hfRapportId.Value, x) AndAlso x > 0 Then
            id = If(RapportDeLaCompagnie(x), x, 0)
        End If
        hfRapportId.Value = ""
        If id = 0 Then
            ShowStatus("warning", L("msgAucunRapport"))
            Return
        End If

        ' (T497) Date et référence saisies dans la boîte « Confirmer la remise »
        Dim datePaie As Date
        If Not Date.TryParseExact(hfRemiseDate.Value, "yyyy-MM-dd", Globalization.CultureInfo.InvariantCulture, Globalization.DateTimeStyles.None, datePaie) Then datePaie = Date.Today
        Dim ref As String = If(String.IsNullOrWhiteSpace(hfRemiseRef.Value), Nothing, hfRemiseRef.Value.Trim())
        hfRemiseDate.Value = "" : hfRemiseRef.Value = ""

        Try
            Dim res = MarquerCommeRemis(id, datePaie, ref)
            ShowStatus("success",
                L("msgRemiseOk") & " " & L("lblTPS") & " : " & FormatMontant(Convert.ToDecimal(res("TPS_Remise"))) &
                " — " & L("lblTVQ") & " : " & FormatMontant(Convert.ToDecimal(res("TVQ_Remise"))) &
                " — " & L("lblTotal") & " : " & FormatMontant(Convert.ToDecimal(res("TotalRemis"))))

            If EnFenetre Then ChargerRapport() Else AfficherListe()
        Catch ex As Exception
            ShowStatus("danger", L("msgErreurRemise") & ex.Message)
        End Try
    End Sub

    ''' <summary>
    ''' (T496) Annuler la remise (ou la production) d'un rapport de la liste :
    ''' s1117AnnulerRemiseTaxe extourne l'écriture de remise et remet le rapport en brouillon.
    ''' </summary>
    Protected Sub btnAnnulerRemiseRapport_Click(sender As Object, e As EventArgs)
        Dim id As Integer
        Integer.TryParse(hfRapportId.Value, id)
        hfRapportId.Value = ""
        If id <= 0 Then
            ShowStatus("warning", L("msgAucunRapport"))
            Return
        End If
        Try
            Using cn As New SqlConnection(ConnectionString)
                Using cmd As New SqlCommand("dbo.s1117AnnulerRemiseTaxe", cn)
                    cmd.CommandType = CommandType.StoredProcedure
                    cmd.Parameters.AddWithValue("@CompanyGUID", Company)
                    cmd.Parameters.AddWithValue("@RapportId", id)
                    cmd.Parameters.AddWithValue("@UserId", UserId)
                    cn.Open()
                    cmd.ExecuteNonQuery()
                End Using
            End Using
            ShowStatus("success", L("msgAnnuleOk"))
        Catch ex As Exception
            ShowStatus("danger", L("msgErreurAnnule") & ex.Message)
        End Try
        AfficherListe()
    End Sub

    ''' <summary>
    ''' (T497) Les montants d'une remise, en JSON pour la boîte « Confirmer la remise » :
    ''' période, date limite, TPS / TVQ perçues, CTI / RTI, ajustements, nettes et total.
    ''' r = une ligne de s1116 ou de sp_GenererRapportTaxe (mêmes colonnes de montants).
    ''' </summary>
    Private Function DonneesRemise(id As Integer, libelle As String, limite As Date?, r As DataRow) As String
        Dim ci = System.Globalization.CultureInfo.GetCultureInfo(PeriodeCulture())
        Dim dec = Function(c As String) As Decimal
                      Return If(r.Table.Columns.Contains(c) AndAlso Not IsDBNull(r(c)), Convert.ToDecimal(r(c)), 0D)
                  End Function
        Dim ctiAj As Decimal = dec("CTI_Ajustement"), rtiAj As Decimal = dec("RTI_Ajustement")
        Dim tpsN As Decimal = dec("TPS_Nette") + ctiAj, tvqN As Decimal = dec("TVQ_Nette") + rtiAj
        If Not r.Table.Columns.Contains("TPS_Nette") Then tpsN = dec("TPS") : tvqN = dec("TVQ")
        Dim d As New Dictionary(Of String, Object) From {
            {"id", id}, {"periode", libelle},
            {"limite", If(limite.HasValue, String.Format(L("echeance"), limite.Value.ToString("d MMMM yyyy", ci)), "")},
            {"tpsP", FormatMontant(dec("TPS_Percue"))}, {"tpsA", FormatMontant(dec("TPS_Payee"))},
            {"ctiAj", If(ctiAj = 0D, "", FormatMontant(ctiAj))}, {"tpsN", FormatMontant(tpsN)},
            {"tvqP", FormatMontant(dec("TVQ_Percue"))}, {"tvqA", FormatMontant(dec("TVQ_Payee"))},
            {"rtiAj", If(rtiAj = 0D, "", FormatMontant(rtiAj))}, {"tvqN", FormatMontant(tvqN)},
            {"total", FormatMontant(dec("TotalARemettre"))}}
        Return Newtonsoft.Json.JsonConvert.SerializeObject(d)
    End Function

    ''' <summary>
    ''' (T498) Adresse de « Mon dossier pour les entreprises » de Revenu Québec : paramètre global
    ''' URL_RQ_DOSSIER_FR / URL_RQ_DOSSIER_EN (T0000Parameters, s0000GetParameter), modifiable dans l'admin.
    ''' Seules les adresses https sont acceptées ; sans paramètre, pas de lien.
    ''' </summary>
    Private Function UrlMonDossier() As String
        Dim cle As String = If(CurrentLang = "en", "URL_RQ_DOSSIER_EN", "URL_RQ_DOSSIER_FR")
        Try
            Dim p As New Collection
            p.Add(New SqlParameter("@Parameter", cle))
            Dim ds As DataSet = ExecuteSQLds("s0000GetParameter", p)
            If ds IsNot Nothing AndAlso ds.Tables.Count > 0 AndAlso ds.Tables(0).Rows.Count > 0 Then
                Dim u As String = Convert.ToString(ds.Tables(0).Rows(0)("Value")).Trim()
                If u.StartsWith("https://", StringComparison.OrdinalIgnoreCase) Then Return u
            End If
        Catch
        End Try
        Return ""
    End Function

    ''' <summary>(T496) Le rapport appartient-il à la compagnie de session ? (s1116, sans bornes)</summary>
    Private Function RapportDeLaCompagnie(id As Integer) As Boolean
        Try
            Using cn As New SqlConnection(ConnectionString)
                Using cmd As New SqlCommand("dbo.s1116ListRapportsTaxe", cn)
                    cmd.CommandType = CommandType.StoredProcedure
                    cmd.Parameters.AddWithValue("@CompanyGUID", Company)
                    Dim dt As New DataTable()
                    Using da As New SqlDataAdapter(cmd)
                        da.Fill(dt)
                    End Using
                    For Each r As DataRow In dt.Rows
                        If Convert.ToInt32(r("Id")) = id Then Return True
                    Next
                End Using
            End Using
        Catch
        End Try
        Return False
    End Function

    ' =========================================================
    '  CALCUL DE LA PÉRIODE (selon fréquence)
    ' =========================================================

    Private Function DeplacerPeriode(d As Date, sens As Integer) As Date
        Select Case Frequence
            Case "MENSUELLE" : Return d.AddMonths(sens)
            Case "ANNUELLE" : Return d.AddYears(sens)
            Case Else : Return d.AddMonths(sens * 3) ' TRIMESTRIELLE
        End Select
    End Function

    ''' <summary>
    ''' Le nom de la période, dans l'EXERCICE de la compagnie (T375) : un exercice civil
    ''' s'appelle « 2026 », un exercice décalé « 2026-2027 » ; le trimestre est celui de
    ''' l'exercice (T1 = les trois premiers mois de l'exercice).
    ''' </summary>
    Private Function FormaterLibellePeriode(debut As Date, fin As Date, per As DataRow) As String
        Dim ci = System.Globalization.CultureInfo.GetCultureInfo(PeriodeCulture())
        Dim exDebut As Date = If(per Is Nothing, New Date(debut.Year, 1, 1), CDate(per("ExerciceDebut")))
        Dim exFin As Date = If(per Is Nothing, New Date(debut.Year, 12, 31), CDate(per("ExerciceFin")))
        Dim exercice As String = If(exDebut.Month = 1, exFin.Year.ToString(), exDebut.Year & "-" & exFin.Year)
        Select Case Frequence
            Case "MENSUELLE"
                Return CapitalizeFirst(debut.ToString("MMMM yyyy", ci))
            Case "ANNUELLE"
                Return L("periodeAnnee") & " " & exercice &
                    If(exDebut.Month = 1, "", " (" & exDebut.ToString("dd MMM yyyy", ci) & " — " & exFin.ToString("dd MMM yyyy", ci) & ")")
            Case Else  ' TRIMESTRIELLE
                Dim trim As Integer = If(per Is Nothing, ((debut.Month - 1) \ 3) + 1, Convert.ToInt32(per("NoPeriode")))
                Return L("periodeTrim") & trim & " " & exercice &
                    " (" & debut.ToString("dd MMM", ci) &
                    " — " & fin.ToString("dd MMM yyyy", ci) & ")"
        End Select
    End Function

    ''' <summary>La période de taxes d'une date (s0995 → fPeriodeTaxe) : exercice, n°, date limite.</summary>
    Private Function LirePeriode(d As Date) As DataRow
        Try
            Using cn As New SqlConnection(ConnectionString)
                Using cmd As New SqlCommand("dbo.s0995GetPeriodeTaxe", cn)
                    cmd.CommandType = CommandType.StoredProcedure
                    cmd.Parameters.AddWithValue("@CompanyGUID", Company)
                    cmd.Parameters.AddWithValue("@Date", d)
                    Dim dt As New DataTable()
                    Using da As New SqlDataAdapter(cmd)
                        da.Fill(dt)
                    End Using
                    If dt.Rows.Count > 0 Then Return dt.Rows(0)
                End Using
            End Using
        Catch
        End Try
        Return Nothing
    End Function

    ''' <summary>
    ''' « Déclaration et paiement avant le 31 janvier 2027 » sous le nom de la période :
    ''' rouge si la date est passée et que le rapport n'est ni finalisé ni remis.
    ''' </summary>
    Private Function LigneEcheance(per As DataRow, statut As String) As String
        If per Is Nothing OrElse IsDBNull(per("DateLimite")) Then Return ""
        Dim ci = System.Globalization.CultureInfo.GetCultureInfo(PeriodeCulture())
        Dim limite As Date = CDate(per("DateLimite"))
        Dim fait As Boolean = (statut = "PAYE" OrElse statut = "FINALISE")
        Dim retard As Boolean = Not fait AndAlso limite < Date.Today
        Dim txt As String = String.Format(L("echeance"), limite.ToString("d MMMM yyyy", ci)) & If(retard, " — " & L("echeanceRetard"), "")
        Return "<span class=""period-deadline" & If(retard, " retard", If(fait, " fait", "")) & """>" & Server.HtmlEncode(txt) & "</span>"
    End Function

    ''' <summary>Rien à remettre : marquer la déclaration produite (s0994, T375).</summary>
    Protected Sub btnProduite_Click(sender As Object, e As EventArgs)
        If RapportId = 0 Then
            ShowStatus("warning", L("msgAucunRapport"))
            Return
        End If
        Try
            Using cn As New SqlConnection(ConnectionString)
                Using cmd As New SqlCommand("dbo.s0994MarquerRapportTaxeProduit", cn)
                    cmd.CommandType = CommandType.StoredProcedure
                    cmd.Parameters.AddWithValue("@CompanyGUID", Company)
                    cmd.Parameters.AddWithValue("@RapportId", RapportId)
                    cmd.Parameters.AddWithValue("@UserId", UserId)
                    cn.Open()
                    cmd.ExecuteNonQuery()
                End Using
            End Using
            ShowStatus("success", L("msgProduiteOk"))
            ChargerRapport()
        Catch ex As Exception
            ShowStatus("danger", ex.Message)
        End Try
    End Sub

    ''' <summary>Culture d'affichage des dates/mois selon la langue courante.</summary>
    Private Function PeriodeCulture() As String
        Select Case CurrentLang
            Case "en" : Return "en-CA"
            Case "es" : Return "es-ES"
            Case Else : Return "fr-CA"
        End Select
    End Function

    Private Function CapitalizeFirst(s As String) As String
        If String.IsNullOrEmpty(s) Then Return s
        Return Char.ToUpper(s(0)) & s.Substring(1)
    End Function

    ' =========================================================
    '  APPELS SQL — UNIQUEMENT VIA PROCÉDURES STOCKÉES
    '  Aucun T-SQL inline dans ce code-behind.
    ' =========================================================

    ''' <summary>
    ''' Lit un paramètre T100/T101 via s0160GetParamValue.
    ''' Retourne la valeur défaut si le paramètre est inexistant ou non configuré.
    ''' </summary>
    Private Function LireParametre(shortName As String, defaut As String) As String
        Using cn As New SqlConnection(ConnectionString)
            cn.Open()
            Using cmd As New SqlCommand("dbo.s0160GetParamValue", cn)
                cmd.CommandType = CommandType.StoredProcedure
                cmd.Parameters.AddWithValue("@CompanyGUID", Company)
                cmd.Parameters.AddWithValue("@ShortName", shortName)

                Using rdr = cmd.ExecuteReader()
                    If rdr.Read() Then
                        Dim v = rdr("sVal")
                        If v Is Nothing OrElse Convert.IsDBNull(v) Then Return defaut
                        Dim s = v.ToString()
                        Return If(String.IsNullOrEmpty(s), defaut, s)
                    End If
                End Using
            End Using
        End Using
        Return defaut
    End Function

    ''' <summary>
    ''' Charge le rapport courant via sp_GenererRapportTaxe.
    ''' </summary>
    Private Sub ChargerRapport()
        Dim ds As New DataSet()

        Using cn As New SqlConnection(ConnectionString)
            cn.Open()
            Using cmd As New SqlCommand("dbo.sp_GenererRapportTaxe", cn)
                cmd.CommandType = CommandType.StoredProcedure
                cmd.Parameters.AddWithValue("@CompanyGUID", Company)
                cmd.Parameters.AddWithValue("@DateReference", DateReference)
                cmd.Parameters.AddWithValue("@UserId", UserId)

                Using da As New SqlDataAdapter(cmd)
                    da.Fill(ds)
                End Using
            End Using
        End Using

        If ds.Tables.Count = 0 OrElse ds.Tables(0).Rows.Count = 0 Then
            lblPeriode.Text = L("aucuneDonnee")
            AfficherListe()
            Return
        End If

        Dim r = ds.Tables(0).Rows(0)
        RapportId = Convert.ToInt32(r("Id"))
        Dim debut = Convert.ToDateTime(r("DebutPeriode"))
        Dim fin = Convert.ToDateTime(r("FinPeriode"))


        ' Montants TPS
        litTPSPercue.Text = FormatMontant(Convert.ToDecimal(r("TPS_Percue")))
        litTPSPayee.Text = FormatMontant(Convert.ToDecimal(r("TPS_Payee")))
        litTPSNette.Text = FormatMontant(Convert.ToDecimal(r("TPS_Nette")) + Convert.ToDecimal(r("CTI_Ajustement")))

        ' Montants TVQ
        litTVQPercue.Text = FormatMontant(Convert.ToDecimal(r("TVQ_Percue")))
        litTVQPayee.Text = FormatMontant(Convert.ToDecimal(r("TVQ_Payee")))
        litTVQNette.Text = FormatMontant(Convert.ToDecimal(r("TVQ_Nette")) + Convert.ToDecimal(r("RTI_Ajustement")))

        ' Total à remettre
        litTotal.Text = FormatMontant(Convert.ToDecimal(r("TotalARemettre")))

        ' Statut & pill
        Dim statut = r("Statut").ToString()
        Dim pillClass = statut.ToLower()
        Dim pillText As String
        Select Case statut
            Case "BROUILLON" : pillText = L("pillBrouillon")
            Case "FINALISE" : pillText = L("pillFinalise")
            Case "PAYE" : pillText = L("pillRemis")
            Case Else : pillText = statut
        End Select
        litStatutPill.Text = "<span class='status-pill " & pillClass & "'>" & pillText & "</span>"

        ' Bloc paiement (si remis)
        If statut = "PAYE" AndAlso Not Convert.IsDBNull(r("PayerLe")) Then
            pnlPaye.Visible = True
            litDatePaiement.Text = Convert.ToDateTime(r("PayerLe")).ToString("yyyy-MM-dd")
            litReference.Text = If(Convert.IsDBNull(r("Reference")), "—", r("Reference").ToString())
            btnRemettre.Enabled = False
        Else
            pnlPaye.Visible = False
            btnRemettre.Enabled = (Convert.ToDecimal(r("TotalARemettre")) > 0)
        End If

        ' Période de l'exercice et date limite (fPeriodeTaxe, T375), puis le geste possible
        ' quand il n'y a rien à remettre (remboursement ou solde nul).
        Dim per As DataRow = LirePeriode(DateReference)
        lblPeriode.Text = FormaterLibellePeriode(debut, fin, per) & LigneEcheance(per, statut)
        ' (T497) Les montants de ce rapport pour la boîte « Confirmer la remise »
        hfRemiseJson.Value = DonneesRemise(RapportId, FormaterLibellePeriode(debut, fin, per),
            If(per Is Nothing OrElse IsDBNull(per("DateLimite")), CType(Nothing, Date?), CDate(per("DateLimite"))), r)
        Dim total As Decimal = Convert.ToDecimal(r("TotalARemettre"))
        Dim terminee As Boolean = fin < Date.Today
        btnProduite.Visible = (statut = "BROUILLON" AndAlso total <= 0D AndAlso terminee)
        btnProduite.Text = L("btnProduite")
        btnProduite.CommandArgument = If(total < 0D, String.Format(L("confProduiteRemb"), FormatMontant(-total)), L("confProduiteNul"))
        Dim note As String = ""
        If statut = "BROUILLON" AndAlso total <= 0D Then
            note = If(total < 0D, String.Format(L("noteRemb"), FormatMontant(-total)), L("noteNul"))
            If Not terminee Then note &= " " & L("notePasFinie")
        End If
        litActionNote.Text = If(note = "", "", "<span class=""action-note"">" & Server.HtmlEncode(note) & "</span>")

        ' Détail : toujours lu par s0993 (T374), même quand le rapport est finalisé ou
        ' remis (sp_GenererRapportTaxe n'en renvoie plus dans ce cas).
        Dim detail As DataTable = LireDetail()
        If detail IsNot Nothing AndAlso detail.Rows.Count > 0 Then
            MarquerGroupes(detail)
            rpDetail.DataSource = detail
            rpDetail.DataBind()
            phDetail.Visible = True
            SetLiteral(Me, "litDetailNote", NoteDetail(statut, r, detail))
        Else
            phDetail.Visible = False
        End If

        ' (T493) La liste, après le calcul : le rapport affiché y est à jour et surligné.
        AfficherListe()
    End Sub

    ''' <summary>
    ''' (T493) Liste des rapports de taxes de la compagnie (s1116ListRapportsTaxe), à la
    ''' fréquence configurée, du plus récent au plus ancien. Chaque ligne ouvre son rapport
    ''' (choisirRapportTaxe → btnChoisirRapport) ; celle affichée est surlignée.
    ''' </summary>
    Private Sub AfficherListe()
        Dim dt As New DataTable()
        Try
            Using cn As New SqlConnection(ConnectionString)
                Using cmd As New SqlCommand("dbo.s1116ListRapportsTaxe", cn)
                    cmd.CommandType = CommandType.StoredProcedure
                    cmd.Parameters.AddWithValue("@CompanyGUID", Company)
                    cmd.Parameters.AddWithValue("@Frequence", Frequence)
                    ' L'exercice en cours (PreparerExercice) ; sans bornes, tous les rapports.
                    If ViewState("ExDebut") IsNot Nothing Then
                        cmd.Parameters.AddWithValue("@Debut", CDate(ViewState("ExDebut")))
                        cmd.Parameters.AddWithValue("@Fin", CDate(ViewState("ExFin")))
                    End If
                    Using da As New SqlDataAdapter(cmd)
                        da.Fill(dt)
                    End Using
                End Using
            End Using
        Catch ex As Exception
            litListe.Text = "<p class=""rt-vide"">" & Server.HtmlEncode(ex.Message) & "</p>"
            Return
        End Try
        If EnFenetre Then Return
        If ViewState("ExDebut") IsNot Nothing Then
            Dim exD As Date = CDate(ViewState("ExDebut")), exF As Date = CDate(ViewState("ExFin"))
            SetLiteral(Me, "litListeTitre", Server.HtmlEncode(L("listeTitre") & " — " & L("listeExercice") & " " & If(exD.Month = 1, exF.Year.ToString(), exD.Year & "-" & exF.Year)))
        End If
        If dt.Rows.Count = 0 Then
            litListe.Text = "<p class=""rt-vide"">" & Server.HtmlEncode(L("listeVide")) & "</p>"
            Return
        End If

        Dim ci = System.Globalization.CultureInfo.GetCultureInfo(PeriodeCulture())
        Dim sb As New System.Text.StringBuilder()
        sb.Append("<table class=""rt-liste""><thead><tr><th>").Append(Server.HtmlEncode(L("listePeriode")))
        sb.Append("</th><th>").Append(Server.HtmlEncode(L("listeLimite")))
        sb.Append("</th><th class=""num"">").Append(Server.HtmlEncode(L("lblTPS")))
        sb.Append("</th><th class=""num"">").Append(Server.HtmlEncode(L("lblTVQ")))
        sb.Append("</th><th class=""num"">").Append(Server.HtmlEncode(L("listeTotal")))
        sb.Append("</th><th>").Append(Server.HtmlEncode(L("listeStatut"))).Append("</th><th></th></tr></thead><tbody>")
        For Each r As DataRow In dt.Rows
            Dim debut As Date = CDate(r("DebutPeriode")), fin As Date = CDate(r("FinPeriode"))
            Dim statut As String = Convert.ToString(r("Statut"))
            Dim total As Decimal = Convert.ToDecimal(r("TotalARemettre"))
            Dim aVenir As Boolean = debut > Date.Today
            Dim fait As Boolean = (statut = "PAYE" OrElse statut = "FINALISE")
            Dim choisi As Boolean = (Convert.ToInt32(r("Id")) = RapportId)
            Dim cle As String = debut.ToString("yyyy-MM-dd")
            Dim libelle As String = FormaterLibellePeriode(debut, fin, LirePeriode(debut))
            Dim js As String = Server.HtmlEncode("choisirRapportTaxe('" & cle & "', " & System.Web.HttpUtility.JavaScriptStringEncode(L("listeTitre") & " — " & libelle, True) & ")")
            Dim cls As String = (If(choisi, "choisi ", "") & If(aVenir, "avenir", "")).Trim()
            sb.Append("<tr").Append(If(cls = "", "", " class=""" & cls & """")).Append(" onclick=""").Append(js).Append(""">")
            sb.Append("<td><button type=""button"" class=""rt-lien"" title=""").Append(Server.HtmlEncode(L("listeVoir"))).Append(""" onclick=""event.stopPropagation();").Append(js).Append(""">")
            sb.Append(Server.HtmlEncode(libelle)).Append("</button></td>")
            Dim limiteTxt As String = "", retard As Boolean = False
            If Not IsDBNull(r("DateLimitePaiement")) Then
                Dim limite As Date = CDate(r("DateLimitePaiement"))
                limiteTxt = limite.ToString("d MMM yyyy", ci)
                retard = Not fait AndAlso limite < Date.Today AndAlso total > 0D
            End If
            sb.Append("<td").Append(If(retard, " class=""retard""", "")).Append(">").Append(Server.HtmlEncode(limiteTxt & If(retard, " — " & L("echeanceRetard"), ""))).Append("</td>")
            sb.Append("<td class=""num"">").Append(FormatMontant(Convert.ToDecimal(r("TPS")))).Append("</td>")
            sb.Append("<td class=""num"">").Append(FormatMontant(Convert.ToDecimal(r("TVQ")))).Append("</td>")
            sb.Append("<td class=""num").Append(If(total < 0D, " neg", "")).Append(""">").Append(FormatMontant(total)).Append("</td>")
            Dim pill As String
            If aVenir AndAlso statut = "BROUILLON" Then
                pill = "<span class='status-pill brouillon'>" & Server.HtmlEncode(L("listeAVenir")) & "</span>"
            Else
                Dim txt As String = If(statut = "PAYE", L("pillRemis"), If(statut = "FINALISE", L("pillFinalise"), If(statut = "BROUILLON", L("pillBrouillon"), statut)))
                pill = "<span class='status-pill " & statut.ToLower() & "'>" & Server.HtmlEncode(txt) & "</span>"
            End If
            sb.Append("<td>").Append(pill).Append("</td>")
            ' (T496) Remettre (brouillon avec un montant à remettre, période commencée) ou annuler la remise / la production
            Dim idR As Integer = Convert.ToInt32(r("Id"))
            sb.Append("<td class=""act"">")
            If statut = "BROUILLON" AndAlso total > 0D AndAlso Not aVenir Then
                Dim donnees As String = DonneesRemise(idR, libelle, If(IsDBNull(r("DateLimitePaiement")), Nothing, CType(CDate(r("DateLimitePaiement")), Date?)), r)
                sb.Append("<button type=""button"" class=""rt-btn"" onclick=""").Append(Server.HtmlEncode("event.stopPropagation();remettreRapportTaxe(" & donnees & ")")).Append(""">")
                sb.Append(Server.HtmlEncode(L("btnRemettreListe"))).Append("</button>")
            ElseIf statut = "PAYE" OrElse statut = "FINALISE" Then
                Dim msg As String = String.Format(L(If(statut = "PAYE", "confAnnulerRemise", "confAnnulerProduite")), libelle)
                sb.Append("<button type=""button"" class=""rt-btn annul"" onclick=""").Append(Server.HtmlEncode("event.stopPropagation();annulerRemiseTaxe(" & idR & ", " & System.Web.HttpUtility.JavaScriptStringEncode(msg, True) & ")")).Append(""">")
                sb.Append(Server.HtmlEncode(L(If(statut = "PAYE", "btnAnnulerRemise", "btnAnnulerProduite")))).Append("</button>")
            End If
            sb.Append("</td></tr>")
        Next
        sb.Append("</tbody></table><p class=""rt-note"">").Append(Server.HtmlEncode(L("listeNote"))).Append("</p>")
        litListe.Text = sb.ToString()
    End Sub

    ''' <summary>
    ''' Regroupe les lignes d'une même pièce (même date, même numéro, consécutives) :
    ''' colonne RangPiece = nombre de lignes de la pièce sur sa première ligne, 0 sur
    ''' les suivantes. La Date et la Pièce s'affichent une fois (rowspan), le reste
    ''' (libellé, compte, catégorie, débit, crédit) garde une ligne par compte de taxe.
    ''' </summary>
    Private Shared Sub MarquerGroupes(dt As DataTable)
        If Not dt.Columns.Contains("RangPiece") Then dt.Columns.Add("RangPiece", GetType(Integer))
        Dim cle = Function(r As DataRow) Convert.ToString(r("DateEcriture")) & "|" & Convert.ToString(r("NumeroPiece"))
        Dim i As Integer = 0
        While i < dt.Rows.Count
            Dim j As Integer = i + 1
            While j < dt.Rows.Count AndAlso cle(dt.Rows(j)) = cle(dt.Rows(i))
                dt.Rows(j)("RangPiece") = 0
                j += 1
            End While
            dt.Rows(i)("RangPiece") = j - i
            i = j
        End While
    End Sub

    ''' <summary>Les cellules Date et Pièce, seulement sur la première ligne de la pièce.</summary>
    Protected Function CellulesPiece(item As Object) As String
        Dim r As DataRowView = TryCast(item, DataRowView)
        If r Is Nothing Then Return ""
        Dim rang As Integer = If(IsDBNull(r("RangPiece")), 1, Convert.ToInt32(r("RangPiece")))
        If rang = 0 Then Return ""
        Dim span As String = If(rang > 1, " rowspan=""" & rang & """", "")
        Dim dateTxt As String = If(IsDBNull(r("DateEcriture")), "", Convert.ToDateTime(r("DateEcriture")).ToString("yyyy-MM-dd"))
        Return "<td class=""piece-groupe""" & span & ">" & dateTxt & "</td>" &
               "<td class=""piece-groupe""" & span & ">" & PieceCell(r("NumeroPiece"), r("SourceType"), r("DocumentId")) & "</td>"
    End Function

    ''' <summary>La première ligne d'une pièce porte un filet plus marqué.</summary>
    Protected Function ClassePiece(item As Object) As String
        Dim r As DataRowView = TryCast(item, DataRowView)
        If r Is Nothing OrElse IsDBNull(r("RangPiece")) Then Return ""
        Return If(Convert.ToInt32(r("RangPiece")) > 0, "piece-debut", "")
    End Function

    Private Function LireDetail() As DataTable
        Try
            Using cn As New SqlConnection(ConnectionString)
                Using cmd As New SqlCommand("dbo.s0993GetRapportTaxeDetail", cn)
                    cmd.CommandType = CommandType.StoredProcedure
                    cmd.Parameters.AddWithValue("@CompanyGUID", Company)
                    cmd.Parameters.AddWithValue("@RapportId", RapportId)
                    Dim dt As New DataTable()
                    Using da As New SqlDataAdapter(cmd)
                        da.Fill(dt)
                    End Using
                    Return dt
                End Using
            End Using
        Catch
            Return Nothing
        End Try
    End Function

    ''' <summary>
    ''' Rapport finalisé ou remis : ses montants sont figés. On le dit, et on signale
    ''' quand les écritures actuelles de la période ne donnent plus les mêmes taxes nettes.
    ''' </summary>
    Private Function NoteDetail(statut As String, r As DataRow, detail As DataTable) As String
        If statut <> "FINALISE" AndAlso statut <> "PAYE" Then Return ""
        Dim net = Function(vte As String, ach As String) As Decimal
                      Dim s As Decimal = 0D
                      For Each x As DataRow In detail.Rows
                          Dim d As Decimal = Convert.ToDecimal(x("MontantDebit")), c As Decimal = Convert.ToDecimal(x("MontantCredit"))
                          Select Case Convert.ToString(x("CodeCategorie"))
                              Case vte : s += c - d
                              Case ach : s -= d - c
                          End Select
                      Next
                      Return s
                  End Function
        Dim ecartTps As Decimal = net("TPS_VTE", "TPS_ACH") - Convert.ToDecimal(r("TPS_Nette"))
        Dim ecartTvq As Decimal = net("TVQ_VTE", "TVQ_ACH") - Convert.ToDecimal(r("TVQ_Nette"))
        If Math.Abs(ecartTps) < 0.005D AndAlso Math.Abs(ecartTvq) < 0.005D Then
            Return "<p class=""detail-note"">" & Server.HtmlEncode(L("detailFige")) & "</p>"
        End If
        Return "<p class=""detail-note ecart"">" & Server.HtmlEncode(String.Format(L("detailEcart"), FormatMontant(ecartTps), FormatMontant(ecartTvq))) & "</p>"
    End Function

    ''' <summary>
    ''' Marque le rapport comme remis via sp_MarquerRapportTaxePaye.
    ''' Cette SP encapsule sp_PayerDeclarationTaxe + UPDATE Statut dans une transaction.
    ''' </summary>
    Private Function MarquerCommeRemis(rapportId As Integer, datePaiement As Date, reference As String) As Dictionary(Of String, Object)
        Dim out As New Dictionary(Of String, Object)

        Using cn As New SqlConnection(ConnectionString)
            cn.Open()
            Using cmd As New SqlCommand("dbo.sp_MarquerRapportTaxePaye", cn)
                cmd.CommandType = CommandType.StoredProcedure
                cmd.CommandTimeout = 60
                cmd.Parameters.AddWithValue("@RapportId", rapportId)
                cmd.Parameters.AddWithValue("@DatePaiement", datePaiement)
                cmd.Parameters.AddWithValue("@Reference",
                    If(String.IsNullOrEmpty(reference), CObj(DBNull.Value), reference))
                cmd.Parameters.AddWithValue("@UserId", UserId)

                Using rdr = cmd.ExecuteReader()
                    If rdr.Read() Then
                        For i = 0 To rdr.FieldCount - 1
                            out(rdr.GetName(i)) = rdr.GetValue(i)
                        Next
                    End If
                End Using
            End Using
        End Using

        Return out
    End Function

    ' =========================================================
    '  HELPERS DE PRÉSENTATION
    ' =========================================================

    Private Function FormatMontant(m As Decimal) As String
        Return m.ToString("N2", System.Globalization.CultureInfo.GetCultureInfo("fr-CA")) & " $"
    End Function

    Private Sub ShowStatus(level As String, message As String)
        Dim bg As String, color As String, border As String
        Select Case level
            Case "success"
                bg = "#dcfce7" : color = "#166534" : border = "#16a34a"
            Case "warning"
                bg = "#fef3c7" : color = "#92400e" : border = "#f59e0b"
            Case "danger"
                bg = "#fee2e2" : color = "#991b1b" : border = "#dc2626"
            Case Else
                bg = "#dbeafe" : color = "#1e40af" : border = "#3b82f6"
        End Select

        divStatus.Style("background") = bg
        divStatus.Style("color") = color
        divStatus.Style("border-color") = border
        litStatus.Text = message
        phStatus.Visible = True
    End Sub

End Class
