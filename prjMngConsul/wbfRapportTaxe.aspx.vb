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
            ' La liste ouverte dans une fenêtre par-dessus le relevé bancaire (?fenetre=1) : sans le cadre de l'ERP.
            If EnListeFenetre Then Page.Header.Controls.Add(New LiteralControl(clsTransmissionGouv.HtmlFenetre(False)))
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
            {"lienTxt", L("lienMonDossier")}, {"lienAide", L("lienMonDossierAide")}, {"lienUrl", UrlMonDossier()}, {"t2", If(RegimeTaxe().AvecTaxe2, "1", "0")}}).Replace("</", "<\/") & ";" &
            "window.REMB_L=" & Newtonsoft.Json.JsonConvert.SerializeObject(New Dictionary(Of String, String) From {
            {"titre", L("winTitleRemb")}, {"total", L("totalRemb")}, {"intro", L("winIntroRemb")}, {"li1", L("winLi1Remb")}, {"li2", L("winLi2Remb")},
            {"date", L("winDateRemb")}, {"confirmer", L("btnConfirmerRemb")}, {"lienUrl", ""}}).Replace("</", "<\/") & ";</script>"

        ' Documentation « Pourquoi et comment remettre ? » (bouton + fenêtre)
        litDocBouton.Text = "<span style=""display:flex;flex-wrap:wrap;gap:8px""><button type=""button"" class=""tax-doc-btn"" onclick=""rtImprimer('liste')"">" & Server.HtmlEncode(L("imprimer")) & "</button>" &
            "<button type=""button"" class=""tax-doc-btn"" onclick=""taxDocOuvrir()"">" & Server.HtmlEncode(L("docBouton")) & "</button></span>"
        SetLiteral(Me, "litBtnImprimerRapport", L("imprimer"))
        litDoc.Text = DocRemiseTaxe()

        ' Titre + sous-titre (Literal : pas de <%= %> dans la zone RadAjax)
        SetLiteral(Me, "litH2Title", L("h2Title"))
        SetLiteral(Me, "litRubrique", L("rubrique"))
        SetLiteral(Me, "litSubtitle", L("subtitle"))

        ' Bloc TPS / TVQ (Literal de libellés statiques)
        SetLiteral(Me, "litDetailTitre", L("detailTitre"))
        ' Onglets de la fenêtre du rapport
        SetLiteral(Me, "litOnglet1", L("detailTitre"))
        SetLiteral(Me, "litOnglet2", Choose3(CurrentLang, "Votre déclaration, ligne par ligne", "Your return, line by line", "Su declaración, línea por línea"))
        SetLiteral(Me, "litOnglet3", Choose3(CurrentLang, "Détail des écritures", "Entry details", "Detalle de los asientos"))
        SetLiteral(Me, "litOnglet4", Choose3(CurrentLang, "Comment payer", "How to pay", "Cómo pagar"))
        SetLiteral(Me, "litListeTitre", L("listeTitre"))
        SetLiteral(Me, "litTPSTitre", L("tpsTitre"))
        SetLiteral(Me, "litTPSPercueLbl", L("percueVentes"))
        SetLiteral(Me, "litTPSPayeeLbl", L("ctiAchats"))
        SetLiteral(Me, "litTPSNetteLbl", L("tpsNette"))
        SetLiteral(Me, "litTVQTitre", L("tvqTitre"))
        phBlocTvq.Visible = RegimeTaxe().AvecTaxe2   ' (T503) pas de 2e taxe en Ontario, en Alberta…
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

    ''' <summary>
    ''' (T503) Les libellés d'une compagnie hors Québec, selon son régime de taxes :
    '''   TVH (ON, NB, NS, NL, PE) : une seule taxe harmonisée, déclarée et payée à l'ARC ;
    '''   TPS (AB, NT, NU, YT)     : TPS seulement, à l'ARC ;
    '''   PST (BC, SK, MB)         : TPS à l'ARC + taxe provinciale (TVP/TVD) déclarée à part à la province,
    '''                              non récupérable sur les achats.
    ''' Nothing = le libellé du Québec convient.
    ''' </summary>
    Private Function LProvince(key As String, lang As String) As String
        Dim rt As clsRegimeTaxe = RegimeTaxe()
        Dim n1 As String = rt.Nom(1, lang), n2 As String = rt.Nom(2, lang)
        Dim pst As Boolean = rt.Regime = "PST"
        Dim noms As String = n1 & If(rt.AvecTaxe2, " / " & n2, "")
        Dim et As String = n1 & If(rt.AvecTaxe2, Choose3(lang, " et la ", " and ", " y el ") & n2, "")
        Dim prov As String = rt.Organisme(2, lang)
        Dim taux As String = rt.Libelle(1, lang) & If(rt.AvecTaxe2, Choose3(lang, " et ", " and ", " y ") & rt.Libelle(2, lang), "")
        Select Case key
            Case "h2Title" : Return Choose3(lang, "Rapport de remise de taxes (", "Tax remittance report (", "Informe de remesa de impuestos (") & noms & ")"
            Case "tpsTitre" : Return rt.Titre(1, lang)
            Case "tvqTitre" : Return rt.Titre(2, lang)
            Case "lblTPS" : Return n1
            Case "lblTVQ" : Return n2
            Case "tpsNette" : Return Choose3(lang, n1 & " nette à remettre", "Net " & n1 & " to remit", n1 & " neto a remitir")
            Case "tvqNette" : Return Choose3(lang, n2 & " nette à remettre", "Net " & n2 & " to remit", n2 & " neto a remitir")
            Case "rtiAchats"
                If pst Then Return Choose3(lang, n2 & " sur achats (non récupérable)", n2 & " on purchases (not recoverable)", n2 & " sobre compras (no recuperable)")
                Return Nothing
            Case "totalARemettre"
                If pst Then Return Choose3(lang, "TOTAL À REMETTRE (ARC ET PROVINCE)", "TOTAL TO REMIT (CRA AND PROVINCE)", "TOTAL A REMITIR (ARC Y PROVINCIA)")
                Return Choose3(lang, "TOTAL À REMETTRE À L’ARC", "TOTAL TO REMIT TO THE CRA", "TOTAL A REMITIR A LA ARC")
            Case "noteRemb" : Return Choose3(lang, "Rien à remettre : un remboursement de {0} est à réclamer. Produisez quand même la déclaration TPS/TVH auprès de l’ARC, puis marquez-la produite. À l’arrivée du dépôt, cliquez « Marquer le remboursement reçu ».", "Nothing to remit: a refund of {0} is to be claimed. File the GST/HST return with the CRA anyway, then mark it as filed. When the deposit arrives, click ""Mark the refund as received"".", "Nada que remitir: hay que reclamar un reembolso de {0}. Presente igualmente la declaración GST/HST ante la ARC y luego márquela como presentada. Cuando llegue el depósito, haga clic en «Marcar el reembolso como recibido».")
            Case "detailEcart" : Return Choose3(lang, "Rapport finalisé : ses montants sont figés, mais les écritures de la période ont changé depuis (écart " & n1 & " {0}, " & If(rt.AvecTaxe2, n2, "—") & " {1}). Le détail montre les écritures actuelles.", "Finalized report: its amounts are frozen, but the period’s entries have changed since (difference " & n1 & " {0}, " & If(rt.AvecTaxe2, n2, "—") & " {1}). The detail shows the current entries.", "Informe finalizado: sus importes están fijados, pero los asientos del período cambiaron desde entonces (diferencia " & n1 & " {0}, " & If(rt.AvecTaxe2, n2, "—") & " {1}). El detalle muestra los asientos actuales.")
            Case "lienMonDossier" : Return Choose3(lang, "Ouvrir Mon dossier d’entreprise (ARC)", "Open My Business Account (CRA)", "Abrir Mi cuenta de empresa (ARC)")
            Case "lienMonDossierAide"
                If pst Then Return Choose3(lang, "Produisez la déclaration TPS/TVH et payez la " & n1 & " à l’ARC ; la " & n2 & " se déclare et se paie à part, à " & prov & ". Confirmez ensuite la remise ici.", "File the GST/HST return and pay the " & n1 & " to the CRA; the " & n2 & " is filed and paid separately to " & prov & ". Then confirm the remittance here.", "Presente la declaración GST/HST y pague el " & n1 & " a la ARC; el " & n2 & " se declara y se paga aparte, a " & prov & ". Luego confirme la remesa aquí.")
                Return Choose3(lang, "Produisez la déclaration TPS/TVH et payez à l’ARC, puis confirmez la remise ici.", "File the GST/HST return and pay the CRA, then confirm the remittance here.", "Presente la declaración GST/HST y pague a la ARC, luego confirme la remesa aquí.")
            Case "docTitre" : Return Choose3(lang, "Pourquoi et comment remettre la ", "Why and how to remit ", "¿Por qué y cómo remitir el ") & et & Choose3(lang, " ?", "?", "?")
            Case "docIntro" : Return Choose3(lang, "Quand vous facturez la " & et & ", vous les percevez pour le gouvernement : cet argent ne vous appartient pas. À chaque période, vous déclarez ce que vous avez perçu, vous déduisez la taxe payée sur vos achats d’affaires quand elle est récupérable, et vous remettez la différence.", "When you charge " & et & ", you collect them for the government: this money is not yours. Each period, you report what you collected, deduct the tax paid on your business purchases when it is recoverable, and remit the difference.", "Cuando factura el " & et & ", lo recauda para el gobierno: ese dinero no le pertenece. En cada período, declara lo recaudado, deduce el impuesto pagado en sus compras de negocio cuando es recuperable y remite la diferencia.")
            Case "docP1" : Return Choose3(lang, "La " & taux & " ajoutée à vos factures est détenue en fiducie. Ne pas la remettre expose à des pénalités, à des intérêts et, pour une société, à la responsabilité personnelle des administrateurs. Mieux vaut garder ces montants à part dès l’encaissement.", taux & " added to your invoices is held in trust. Not remitting it exposes you to penalties, interest and, for a corporation, the directors’ personal liability. It is best to set these amounts aside as soon as they are collected.", "El " & taux & " añadido a sus facturas se guarda en fideicomiso. No remitirlo expone a penalidades, intereses y, para una sociedad, a la responsabilidad personal de los administradores. Conviene apartar esos importes desde el cobro.")
            Case "docT2" : Return Choose3(lang, "2. Le calcul : perçu moins CTI", "2. The calculation: collected minus ITCs", "2. El cálculo: recaudado menos CTI")
            Case "docP2"
                Dim s As String = Choose3(lang, n1 & " nette = " & n1 & " perçue sur vos ventes − crédits de taxe sur les intrants (CTI) sur vos achats et dépenses d’affaires, ± ajustements. Un CTI n’est permis qu’avec une facture du fournisseur portant son numéro de TPS/TVH.", "Net " & n1 & " = " & n1 & " collected on your sales − input tax credits (ITCs) on your business purchases and expenses, ± adjustments. An ITC is allowed only with a supplier invoice showing its GST/HST number.", n1 & " neto = " & n1 & " recaudado en sus ventas − créditos de impuesto sobre insumos (CTI) en sus compras y gastos de negocio, ± ajustes. Un CTI solo se permite con una factura del proveedor que muestre su número GST/HST.")
                If pst Then s &= Choose3(lang, " La " & n2 & " payée à vos fournisseurs n’est pas récupérable : elle fait partie du coût de vos achats (l’ERP la passe dans la charge).", " The " & n2 & " paid to your suppliers is not recoverable: it is part of the cost of your purchases (the ERP posts it to the expense).", " El " & n2 & " pagado a sus proveedores no es recuperable: forma parte del costo de sus compras (el ERP lo registra en el gasto).")
                Return s
            Case "docT3"
                If pst Then Return Choose3(lang, "3. Deux déclarations séparées", "3. Two separate returns", "3. Dos declaraciones separadas")
                Return Choose3(lang, "3. Une seule déclaration, à l’ARC", "3. A single return, to the CRA", "3. Una sola declaración, a la ARC")
            Case "docP3"
                Select Case rt.Regime
                    Case "TVH" : Return Choose3(lang, "La TVH remplace la TPS et la taxe de vente provinciale : vous produisez une seule déclaration TPS/TVH et faites un seul paiement à l’Agence du revenu du Canada. La TVH payée sur vos achats d’affaires est entièrement récupérable par les CTI.", "HST replaces GST and the provincial sales tax: you file a single GST/HST return and make a single payment to the Canada Revenue Agency. HST paid on your business purchases is fully recoverable through ITCs.", "El HST reemplaza al GST y al impuesto provincial: usted presenta una sola declaración GST/HST y hace un solo pago a la Agencia de ingresos de Canadá. El HST pagado en sus compras de negocio es totalmente recuperable mediante los CTI.")
                    Case "PST" : Return Choose3(lang, "La " & n1 & " se déclare et se paie à l’ARC (déclaration TPS/TVH). La " & n2 & " se déclare et se paie séparément à " & prov & ", avec sa propre inscription, sa propre fréquence et sa propre déclaration. Le total du rapport réunit les deux ; payez chaque partie au bon organisme.", "The " & n1 & " is filed and paid to the CRA (GST/HST return). The " & n2 & " is filed and paid separately to " & prov & ", with its own registration, frequency and return. The report total combines both; pay each part to the right agency.", "El " & n1 & " se declara y se paga a la ARC (declaración GST/HST). El " & n2 & " se declara y se paga aparte a " & prov & ", con su propia inscripción, frecuencia y declaración. El total del informe reúne ambos; pague cada parte al organismo correcto.")
                    Case Else : Return Choose3(lang, "Votre province n’a pas de taxe de vente provinciale : seule la TPS se déclare, dans la déclaration TPS/TVH produite auprès de l’Agence du revenu du Canada.", "Your province has no provincial sales tax: only GST is reported, on the GST/HST return filed with the Canada Revenue Agency.", "Su provincia no tiene impuesto provincial a las ventas: solo se declara el GST, en la declaración GST/HST presentada ante la Agencia de ingresos de Canadá.")
                End Select
            Case "docP5" : Return Choose3(lang, "Quand vos CTI dépassent la taxe perçue (beaucoup d’achats, ventes détaxées ou exportations), la déclaration TPS/TVH donne un remboursement. Il faut quand même la produire pour l’obtenir.", "When your ITCs exceed the tax collected (many purchases, zero-rated sales or exports), the GST/HST return gives a refund. You still have to file it to get it.", "Cuando sus CTI superan el impuesto recaudado (muchas compras, ventas de tasa cero o exportaciones), la declaración GST/HST da un reembolso. Hay que presentarla igualmente para obtenerlo.")
            Case "docP6"
                Dim s As String = Choose3(lang, "On produit et on paie la déclaration TPS/TVH dans Mon dossier d’entreprise de l’ARC (ou par IMPÔTNET TPS/TVH), par la banque en ligne (fournisseur « Receveur général – TPS/TVH ») ou au comptoir de son institution financière. Une déclaration ou un paiement en retard entraîne des pénalités et des intérêts.", "You file and pay the GST/HST return in the CRA’s My Business Account (or GST/HST NETFILE), through online banking (payee ""Receiver General – GST/HST"") or at your financial institution’s counter. A late return or payment brings penalties and interest.", "La declaración GST/HST se presenta y se paga en Mi cuenta de empresa de la ARC (o por GST/HST NETFILE), por banca en línea (beneficiario «Receiver General – GST/HST») o en la ventanilla de su institución financiera. Una declaración o un pago atrasado conlleva penalidades e intereses.")
                If pst Then s &= Choose3(lang, " La " & n2 & " se produit et se paie dans le service en ligne de " & prov & ".", " The " & n2 & " is filed and paid in the online service of " & prov & ".", " El " & n2 & " se presenta y se paga en el servicio en línea de " & prov & ".")
                Return s
            Case "docP7" : Return Choose3(lang, "Elle calcule, à partir de vos factures comptabilisées, la taxe perçue, les CTI et le montant net de chaque période, et liste les rapports de l’exercice. Marquer un rapport comme remis le fige et passe l’écriture de remise en comptabilité ; « Annuler la remise » la contrepasse. Elle n’envoie ni la déclaration ni l’argent : cela se fait dans les services en ligne du gouvernement.", "From your posted invoices, it calculates the tax collected, the ITCs and the net amount of each period, and lists the year’s reports. Marking a report as remitted locks it and posts the remittance entry; Cancel the remittance reverses it. It does not send the return or the money: that is done in the government’s online services.", "A partir de sus facturas contabilizadas, calcula el impuesto recaudado, los CTI y el importe neto de cada período, y lista los informes del ejercicio. Marcar un informe como remitido lo fija y registra el asiento de remesa; «Anular la remesa» lo revierte. No envía ni la declaración ni el dinero: eso se hace en los servicios en línea del gobierno.")
            Case "docE2" : Return Choose3(lang, "Contrôlez le détail " & noms & " : taxe perçue, CTI et ajustements.", "Check the " & noms & " detail: tax collected, ITCs and adjustments.", "Controle el detalle " & noms & ": impuesto recaudado, CTI y ajustes.")
            Case "docE3"
                Dim s As String = Choose3(lang, "Dans Mon dossier d’entreprise de l’ARC, produisez la déclaration TPS/TVH et payez avant l’échéance ; notez le numéro de confirmation.", "In the CRA’s My Business Account, file the GST/HST return and pay before the due date; note the confirmation number.", "En Mi cuenta de empresa de la ARC, presente la declaración GST/HST y pague antes del vencimiento; anote el número de confirmación.")
                If pst Then s &= Choose3(lang, " Faites de même pour la " & n2 & " auprès de " & prov & ".", " Do the same for the " & n2 & " with " & prov & ".", " Haga lo mismo con el " & n2 & " ante " & prov & ".")
                Return s
            Case "docE5" : Return Choose3(lang, "Conservez les factures qui appuient vos CTI : l’ARC peut les demander pendant six ans.", "Keep the invoices that support your ITCs: the CRA can ask for them for six years.", "Conserve las facturas que respaldan sus CTI: la ARC puede pedirlas durante seis años.")
            Case Else : Return Nothing
        End Select
    End Function

    Protected Function L(key As String) As String
        Dim lang As String = CurrentLang
        ' (T503) Hors Québec : libellés selon la province (TVH, TPS seule, TPS + TVP)
        If RegimeTaxe().Regime <> "QC" Then
            Dim alt As String = LProvince(key, lang)
            If alt IsNot Nothing Then Return alt
        End If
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
            Case "noteRemb" : Return Choose3(lang, "Rien à remettre : un remboursement de {0} est à réclamer. Produisez quand même la déclaration auprès de Revenu Québec, puis marquez-la produite. À l’arrivée du dépôt, cliquez « Marquer le remboursement reçu ».", "Nothing to remit: a refund of {0} is to be claimed. File the return with Revenu Québec anyway, then mark it as filed. When the deposit arrives, click ""Mark the refund as received"".", "Nada que remitir: hay un reembolso de {0} por reclamar. Presente igualmente la declaración ante Revenu Québec y márquela como presentada. Cuando llegue el depósito, haga clic en «Marcar el reembolso como recibido».")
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
            Case "pillBrouillon" : Return Choose3(lang, "À produire", "To file", "Por presentar")
            Case "pillFinalise" : Return Choose3(lang, "Finalisé", "Finalized", "Finalizado")
            Case "pillRemis" : Return Choose3(lang, "Remis", "Remitted", "Remitido")
            Case "pillTransmis" : Return Choose3(lang, "Transmis", "Filed", "Transmitido")
            Case "pillTransmisTitre" : Return Choose3(lang, "Déclaration transmise, paiement pas encore confirmé (« Marquer comme remis »)", "Return filed, payment not yet confirmed (""Mark as remitted"")", "Declaración transmitida, pago aún no confirmado («Marcar como remitido»)")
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
            ' (T525) Réception d'un remboursement
            Case "btnRecuRemb" : Return Choose3(lang, "Marquer le remboursement reçu", "Mark the refund as received", "Marcar el reembolso como recibido")
            ' (T528) Dépôts à relier et remboursements reçus, sous la liste
            Case "rbDepotsTitre" : Return Choose3(lang, "Dépôts de Revenu Québec ou de l’ARC à relier", "Deposits from Revenu Québec or the CRA to match", "Depósitos de Revenu Québec o de la ARC por relacionar")
            Case "rbDepotsAide" : Return Choose3(lang, "Ces dépôts du relevé bancaire n’ont pas le montant d’un rapport en remboursement (intérêts versés, rajustement du gouvernement). Choisissez le rapport qu’ils remboursent : l’écriture est passée au montant du dépôt, l’écart va en revenus d’intérêts (4200) ou en divers (6350), et la ligne du relevé est rapprochée.", "These bank statement deposits do not have the amount of a report in refund (interest paid, government adjustment). Choose the report they refund: the entry is posted at the deposit amount, the difference goes to interest income (4200) or miscellaneous (6350), and the statement line is reconciled.", "Estos depósitos del estado de cuenta no tienen el monto de un informe en reembolso (intereses pagados, ajuste del gobierno). Elija el informe que reembolsan: el asiento se registra al monto del depósito, la diferencia va a ingresos por intereses (4200) o a varios (6350), y la línea del estado de cuenta se concilia.")
            Case "rbOrgRQ" : Return Choose3(lang, "Revenu Québec", "Revenu Québec", "Revenu Québec")
            Case "rbOrgARC" : Return Choose3(lang, "ARC", "CRA", "ARC")
            Case "rbRapport" : Return Choose3(lang, "Rapport :", "Report:", "Informe:")
            Case "rbConfirmer" : Return Choose3(lang, "Confirmer la réception", "Confirm the receipt", "Confirmar la recepción")
            Case "rbAucunRapport" : Return Choose3(lang, "Aucun rapport en remboursement à recevoir. S’il s’agit d’un excédent de DAS :", "No report in refund to receive. If it is a source deduction overpayment:", "Ningún informe en reembolso por recibir. Si es un excedente de retenciones:")
            Case "rbLienDas" : Return Choose3(lang, "Remises DAS", "Source deductions", "Remesas de retenciones")
            Case "rbRecuEcart" : Return Choose3(lang, "Montant reçu selon le dépôt : {0}. L’écart avec le rapport sera passé en revenus d’intérêts (4200) s’il est en plus, en divers (6350) s’il est en moins.", "Amount received per the deposit: {0}. The difference with the report will be posted to interest income (4200) if higher, to miscellaneous (6350) if lower.", "Monto recibido según el depósito: {0}. La diferencia con el informe se registrará en ingresos por intereses (4200) si es mayor, en varios (6350) si es menor.")
            Case "rbRecusTitre" : Return Choose3(lang, "Remboursements de taxes reçus", "Tax refunds received", "Reembolsos de impuestos recibidos")
            Case "rbRecusVide" : Return Choose3(lang, "Aucun remboursement de taxes reçu pour le moment.", "No tax refund received yet.", "Ningún reembolso de impuestos recibido por ahora.")
            Case "rbRecuLe" : Return Choose3(lang, "Reçu le", "Received on", "Recibido el")
            Case "rbMontantRecu" : Return Choose3(lang, "Montant reçu", "Amount received", "Monto recibido")
            Case "rbReference" : Return Choose3(lang, "Référence", "Reference", "Referencia")
            Case "rbAttendu" : Return Choose3(lang, "rapport : {0}", "report: {0}", "informe: {0}")
            Case "rbStRecu" : Return Choose3(lang, "Reçu", "Received", "Recibido")
            Case "rbStRapproche" : Return Choose3(lang, "Reçu et rapproché", "Received and reconciled", "Recibido y conciliado")
            Case "btnRecuListe" : Return Choose3(lang, "Remboursement reçu", "Refund received", "Reembolso recibido")
            Case "pillRembourse" : Return Choose3(lang, "Remboursé", "Refunded", "Reembolsado")
            Case "rembRecu" : Return Choose3(lang, "Remboursement reçu le", "Refund received on", "Reembolso recibido el")
            Case "winTitleRemb" : Return Choose3(lang, "Confirmer la réception du remboursement", "Confirm the refund received", "Confirmar la recepción del reembolso")
            Case "totalRemb" : Return Choose3(lang, "REMBOURSEMENT À RECEVOIR", "REFUND TO RECEIVE", "REEMBOLSO POR RECIBIR")
            Case "winIntroRemb" : Return Choose3(lang, "Vous allez marquer le remboursement de cette déclaration comme reçu. Cette action :", "You are about to mark the refund of this return as received. This action:", "Va a marcar el reembolso de esta declaración como recibido. Esta acción:")
            Case "winLi1Remb" : Return Choose3(lang, "créera l’écriture comptable de réception (le remboursement entre en banque et les comptes de taxes sont soldés)", "will create the accounting entry for the receipt (the refund goes into the bank and the tax accounts are cleared)", "creará el asiento contable de recepción (el reembolso entra en el banco y las cuentas de impuestos quedan saldadas)")
            Case "winLi2Remb" : Return Choose3(lang, "verrouillera la déclaration (statut « Remboursé »)", "will lock the return (""Refunded"" status)", "bloqueará la declaración (estado «Reembolsado»)")
            Case "winDateRemb" : Return Choose3(lang, "Date de réception", "Date received", "Fecha de recepción")
            Case "btnConfirmerRemb" : Return Choose3(lang, "Confirmer la réception", "Confirm the receipt", "Confirmar la recepción")
            Case "msgRembOk" : Return Choose3(lang, "Remboursement reçu enregistré : {0}.", "Refund received recorded: {0}.", "Reembolso recibido registrado: {0}.")
            Case "btnAnnulerRemb" : Return Choose3(lang, "Annuler la réception", "Cancel the receipt", "Anular la recepción")
            Case "confAnnulerRemb" : Return Choose3(lang, "Annuler la réception du remboursement de {0} ? L’écriture de réception sera extournée (retirée des livres) et le rapport redeviendra « Finalisé ».", "Cancel the refund receipt of {0}? The receipt entry will be reversed (removed from the books) and the report will be back to ""Finalized"".", "¿Anular la recepción del reembolso de {0}? El asiento de recepción se anulará (saldrá de los libros) y el informe volverá a «Finalizado».")
            Case "msgAnnuleRembOk" : Return Choose3(lang, "Réception annulée : le rapport est redevenu « Finalisé ».", "Receipt cancelled: the report is back to ""Finalized"".", "Recepción anulada: el informe volvió a «Finalizado».")
            Case "ajustement" : Return Choose3(lang, "Ajustement", "Adjustment", "Ajuste")
            Case "lienMonDossier" : Return Choose3(lang, "Ouvrir Mon dossier pour les entreprises", "Open My Account for businesses", "Abrir Mon dossier para empresas")
            Case "lienMonDossierAide" : Return Choose3(lang, "Produisez la déclaration et payez chez Revenu Québec, puis confirmez la remise ici.", "File the return and pay with Revenu Québec, then confirm the remittance here.", "Presente la declaración y pague en Revenu Québec; luego confirme la remesa aquí.")
            Case "btnConfirmerRemise" : Return Choose3(lang, "Confirmer la remise", "Confirm the remittance", "Confirmar la remesa")
            Case "btnAnnulerRemise" : Return Choose3(lang, "Annuler la remise", "Cancel the remittance", "Anular la remesa")
            Case "btnAnnulerProduite" : Return Choose3(lang, "Annuler « produite »", "Cancel ""filed""", "Anular «presentada»")
            Case "confAnnulerRemise" : Return Choose3(lang, "Annuler la remise de {0} ? L’écriture de remise sera extournée (retirée des livres) et le rapport redeviendra « À produire ».", "Cancel the remittance of {0}? The remittance entry will be reversed (removed from the books) and the report will be back to ""To file"".", "¿Anular la remesa de {0}? El asiento de remesa se anulará (saldrá de los libros) y el informe volverá a «Por presentar».")
            Case "confAnnulerProduite" : Return Choose3(lang, "Annuler la production de la déclaration {0} ? Le rapport redeviendra « À produire ».", "Cancel the filing of the {0} return? The report will be back to ""To file"".", "¿Anular la presentación de la declaración {0}? El informe volverá a «Por presentar».")
            Case "msgAnnuleOk" : Return Choose3(lang, "Remise annulée : le rapport est redevenu « À produire ».", "Remittance cancelled: the report is back to ""To file"".", "Remesa anulada: el informe volvió a «Por presentar».")
            Case "msgErreurAnnule" : Return Choose3(lang, "Annulation impossible : ", "Cannot cancel: ", "No se puede anular: ")
            Case "docBouton" : Return Choose3(lang, "Pourquoi et comment remettre ?", "Why and how to remit?", "¿Por qué y cómo remitir?")
            Case "imprimer" : Return Choose3(lang, "🖨 Imprimer", "🖨 Print", "🖨 Imprimir")
            Case "imprTitre" : Return Choose3(lang, "Rapport de taxes", "Tax report", "Informe de impuestos")
            Case "imprLe" : Return Choose3(lang, "Imprimé le", "Printed on", "Impreso el")
            Case "imprVide" : Return Choose3(lang, "Rien à imprimer pour l’instant.", "Nothing to print yet.", "Nada que imprimir por ahora.")
            Case "imprBloque" : Return Choose3(lang, "Le navigateur a bloqué la fenêtre d’impression : autorisez les fenêtres pour cette page.", "The browser blocked the print window: allow pop-ups for this page.", "El navegador bloqueó la ventana de impresión: permita las ventanas emergentes para esta página.")
            Case "docFermer" : Return Choose3(lang, "Fermer", "Close", "Cerrar")
            Case "docTitre" : Return Choose3(lang, "Pourquoi et comment remettre la TPS et la TVQ ?", "Why and how to remit GST and QST?", "¿Por qué y cómo remitir la TPS y la TVQ?")
            Case "docIntro" : Return Choose3(lang, "Quand vous facturez la TPS et la TVQ, vous les percevez pour le gouvernement : cet argent ne vous appartient pas. À chaque période, vous déclarez ce que vous avez perçu, vous déduisez les taxes payées sur vos achats d’affaires, et vous remettez la différence.", "When you charge GST and QST, you collect them for the government: this money is not yours. Each period, you report what you collected, deduct the taxes paid on your business purchases, and remit the difference.", "Cuando factura la TPS y la TVQ, las recauda para el gobierno: ese dinero no le pertenece. En cada período, declara lo que recaudó, deduce los impuestos pagados en sus compras de negocio y remite la diferencia.")
            Case "docT1" : Return Choose3(lang, "1. Des taxes perçues pour l’État", "1. Taxes collected for the State", "1. Impuestos recaudados para el Estado")
            Case "docP1" : Return Choose3(lang, "La TPS (5 %) et la TVQ (9,975 %) ajoutées à vos factures sont détenues en fiducie. Ne pas les remettre expose à des pénalités, à des intérêts et, pour une société, à la responsabilité personnelle des administrateurs. Mieux vaut garder ces montants à part dès l’encaissement.", "The GST (5%) and QST (9.975%) added to your invoices are held in trust. Not remitting them exposes you to penalties, interest and, for a corporation, the directors’ personal liability. It is best to set these amounts aside as soon as they are collected.", "La TPS (5 %) y la TVQ (9,975 %) añadidas a sus facturas se guardan en fideicomiso. No remitirlas expone a penalidades, intereses y, para una sociedad, a la responsabilidad personal de los administradores. Conviene apartar esos importes desde el cobro.")
            Case "docT2" : Return Choose3(lang, "2. Le calcul : perçu moins CTI / RTI", "2. The calculation: collected minus ITC / ITR", "2. El cálculo: recaudado menos CTI / RTI")
            Case "docP2" : Return Choose3(lang, "Taxe nette = taxes perçues sur vos ventes − crédits de taxe sur les intrants (CTI, pour la TPS) et remboursements de taxe sur les intrants (RTI, pour la TVQ) sur vos achats et dépenses d’affaires, ± ajustements. Un CTI ou un RTI n’est permis qu’avec une facture du fournisseur portant ses numéros de taxes.", "Net tax = taxes collected on your sales − input tax credits (ITC, for GST) and input tax refunds (ITR, for QST) on your business purchases and expenses, ± adjustments. An ITC or ITR is allowed only with a supplier invoice showing its tax numbers.", "Impuesto neto = impuestos recaudados en sus ventas − créditos de impuesto sobre insumos (CTI, para la TPS) y reembolsos de impuesto sobre insumos (RTI, para la TVQ) en sus compras y gastos de negocio, ± ajustes. Un CTI o RTI solo se permite con una factura del proveedor que muestre sus números de impuestos.")
            Case "docT3" : Return Choose3(lang, "3. Au Québec, une seule déclaration", "3. In Québec, a single return", "3. En Quebec, una sola declaración")
            Case "docP3" : Return Choose3(lang, "Pour la plupart des entreprises québécoises, Revenu Québec administre à la fois la TPS et la TVQ : vous produisez une seule déclaration et faites un seul paiement à Revenu Québec, qui comporte une partie TPS et une partie TVQ.", "For most Québec businesses, Revenu Québec administers both GST and QST: you file a single return and make a single payment to Revenu Québec, with a GST part and a QST part.", "Para la mayoría de las empresas de Quebec, Revenu Québec administra tanto la TPS como la TVQ: usted presenta una sola declaración y hace un solo pago a Revenu Québec, con una parte TPS y una parte TVQ.")
            Case "docT4" : Return Choose3(lang, "4. Fréquence et échéance", "4. Frequency and due date", "4. Frecuencia y vencimiento")
            Case "docP4" : Return Choose3(lang, "La période de déclaration dépend de votre chiffre d’affaires : annuelle (petites entreprises, ou sur choix), trimestrielle ou mensuelle. La déclaration et le paiement sont dus au plus tard un mois après la fin de la période (trois mois pour une période annuelle, sauf exceptions). La fréquence se règle dans les paramètres de la compagnie.", "The reporting period depends on your revenue: annual (small businesses, or by election), quarterly or monthly. The return and payment are due no later than one month after the end of the period (three months for an annual period, with exceptions). The frequency is set in the company parameters.", "El período de declaración depende de su volumen de negocios: anual (pequeñas empresas, o por elección), trimestral o mensual. La declaración y el pago vencen a más tardar un mes después del fin del período (tres meses para un período anual, salvo excepciones). La frecuencia se configura en los parámetros de la compañía.")
            Case "docT5" : Return Choose3(lang, "5. Si le montant est négatif", "5. If the amount is negative", "5. Si el importe es negativo")
            Case "docP5" : Return Choose3(lang, "Quand vos CTI et RTI dépassent les taxes perçues (beaucoup d’achats, ventes détaxées ou exportations), la déclaration donne un remboursement. Il faut quand même la produire pour l’obtenir.", "When your ITCs and ITRs exceed the taxes collected (many purchases, zero-rated sales or exports), the return gives a refund. You still have to file it to get it.", "Cuando sus CTI y RTI superan los impuestos recaudados (muchas compras, ventas de tasa cero o exportaciones), la declaración da un reembolso. Hay que presentarla igualmente para obtenerlo.")
            Case "docT6" : Return Choose3(lang, "6. Payer, et le retard", "6. Paying, and late filing", "6. Pagar, y el retraso")
            Case "docP6" : Return Choose3(lang, "On produit et on paie dans Mon dossier de Revenu Québec, par la banque en ligne (fournisseur Revenu Québec – TPS/TVQ) ou au comptoir de son institution financière. Une déclaration ou un paiement en retard entraîne des pénalités et des intérêts.", "You file and pay in Revenu Québec’s My Account, through online banking (Revenu Québec – GST/QST payee) or at your financial institution’s counter. A late return or payment brings penalties and interest.", "Se declara y se paga en Mon dossier de Revenu Québec, por banca en línea (beneficiario Revenu Québec – TPS/TVQ) o en la ventanilla de su institución financiera. Una declaración o un pago atrasado conlleva penalidades e intereses.")
            Case "docT7" : Return Choose3(lang, "7. Ce que cette page fait pour vous", "7. What this page does for you", "7. Lo que esta página hace por usted")
            Case "docP7" : Return Choose3(lang, "Elle calcule, à partir de vos factures comptabilisées, les taxes perçues, les CTI/RTI et le montant net de chaque période, et liste les rapports de l’exercice. Marquer un rapport comme remis le fige et passe l’écriture de remise en comptabilité ; « Annuler la remise » la contrepasse. Elle n’envoie ni la déclaration ni l’argent : cela se fait dans Mon dossier.", "From your posted invoices, it calculates the taxes collected, the ITCs/ITRs and the net amount of each period, and lists the year’s reports. Marking a report as remitted locks it and posts the remittance entry; Cancel the remittance reverses it. It does not send the return or the money: that is done in My Account.", "A partir de sus facturas contabilizadas, calcula los impuestos recaudados, los CTI/RTI y el importe neto de cada período, y lista los informes del ejercicio. Marcar un informe como remitido lo fija y registra el asiento de remesa; «Anular la remesa» lo revierte. No envía ni la declaración ni el dinero: eso se hace en Mon dossier.")
            Case "docT8" : Return Choose3(lang, "Marche à suivre", "Steps", "Pasos")
            Case "docE1" : Return Choose3(lang, "Vérifiez que toutes les factures clients et fournisseurs de la période sont saisies et comptabilisées, puis Recalculer.", "Check that all customer and supplier invoices for the period are entered and posted, then Recalculate.", "Verifique que todas las facturas de clientes y proveedores del período estén ingresadas y contabilizadas, y luego Recalcular.")
            Case "docE2" : Return Choose3(lang, "Contrôlez le détail TPS / TVQ : taxes perçues, CTI, RTI et ajustements.", "Check the GST / QST detail: taxes collected, ITCs, ITRs and adjustments.", "Controle el detalle TPS / TVQ: impuestos recaudados, CTI, RTI y ajustes.")
            Case "docE3" : Return Choose3(lang, "Dans Mon dossier, produisez la déclaration avec ces montants et payez le total avant l’échéance ; notez le numéro de confirmation.", "In My Account, file the return with these amounts and pay the total before the due date; note the confirmation number.", "En Mon dossier, presente la declaración con esos importes y pague el total antes del vencimiento; anote el número de confirmación.")
            Case "docE4" : Return Choose3(lang, "Revenez ici, cliquez Remettre sur la ligne du rapport, entrez la date du paiement et la référence, puis confirmez.", "Come back here, click Remit on the report’s row, enter the payment date and reference, then confirm.", "Vuelva aquí, haga clic en Remitir en la fila del informe, ingrese la fecha del pago y la referencia, y confirme.")
            Case "docE5" : Return Choose3(lang, "Conservez les factures qui appuient vos CTI et RTI : Revenu Québec peut les demander pendant six ans.", "Keep the invoices that support your ITCs and ITRs: Revenu Québec can ask for them for six years.", "Conserve las facturas que respaldan sus CTI y RTI: Revenu Québec puede pedirlas durante seis años.")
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
    ''' <summary>
    ''' Dans la fenêtre (?popup=1) : après une transmission, une remise, une production ou une réinitialisation,
    ''' la liste des rapports de la page derrière se relit tout de suite (rafraichirListeTaxes), sans attendre
    ''' la fermeture de la fenêtre.
    ''' </summary>
    Private Sub ListeParentAJour()
        If Not EnFenetre Then Return
        ScriptManager.RegisterStartupScript(Me, Me.GetType(), "listeParent",
            "try { var p = window.parent; if (p && p !== window && typeof p.rafraichirListeTaxes === 'function') { p.rafraichirListeTaxes(); } } catch (e) { }", True)
    End Sub

    ''' <summary>Relit la liste des rapports seulement (fenêtre fermée, ou action faite dans la fenêtre).</summary>
    Protected Sub btnRafraichirListe_Click(sender As Object, e As EventArgs)
        AfficherListe()
        ReleveParentAJour()
    End Sub

    ''' <summary>La liste ouverte dans une fenêtre par-dessus le relevé bancaire (?fenetre=1).</summary>
    Private ReadOnly Property EnListeFenetre As Boolean
        Get
            Return Request.QueryString("fenetre") = "1"
        End Get
    End Property

    ''' <summary>
    ''' Liste dans une fenêtre par-dessus le relevé : après une remise, une annulation ou une action dans le
    ''' rapport, le relevé derrière se relit (rafraichirParent).
    ''' </summary>
    Private Sub ReleveParentAJour()
        If Not EnListeFenetre Then Return
        ScriptManager.RegisterStartupScript(Me, Me.GetType(), "releveParent",
            "try { var p = window.parent; if (p && p !== window && typeof p.rafraichirParent === 'function') { p.rafraichirParent(); } } catch (e) { }", True)
    End Sub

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
        Dim releveId As Integer = 0
        Integer.TryParse(hfReleveId.Value, releveId)
        ' (T528) Le montant du dépôt, quand la réception part d'un dépôt non relié
        Dim montantRecu As Decimal = 0D
        Decimal.TryParse(hfMontantRecu.Value, Globalization.NumberStyles.Number, Globalization.CultureInfo.InvariantCulture, montantRecu)
        hfRemiseDate.Value = "" : hfRemiseRef.Value = "" : hfReleveId.Value = "" : hfMontantRecu.Value = ""

        Try
            ' (T525) Rapport en remboursement : la réception du remboursement (s1150), rapprochée du dépôt du relevé
            Dim total As Decimal? = TotalRapport(id)
            If total.HasValue AndAlso total.Value < 0D Then
                Dim p As New Collection
                p.Add(New SqlParameter("@CompanyGUID", Company))
                p.Add(New SqlParameter("@RapportId", id))
                p.Add(New SqlParameter("@DateReception", datePaie))
                p.Add(New SqlParameter("@Reference", If(ref, CObj(DBNull.Value))))
                p.Add(New SqlParameter("@MontantRecu", If(montantRecu > 0D, CObj(montantRecu), DBNull.Value)))
                p.Add(New SqlParameter("@UserId", UserId))
                Dim ds As DataSet = ExecuteSQLds("s1150RecevoirRemboursementTaxe", p)
                If ds Is Nothing OrElse ds.Tables.Count = 0 OrElse ds.Tables(0).Rows.Count = 0 Then Throw New Exception(Choose3(CurrentLang, "réception non enregistrée.", "receipt not recorded.", "recepción no registrada."))
                Dim rr As DataRow = ds.Tables(0).Rows(0)
                If releveId > 0 Then
                    Try
                        Dim pl As New Collection
                        pl.Add(New SqlParameter("@CompanyGUID", Company))
                        pl.Add(New SqlParameter("@ReleveId", releveId))
                        pl.Add(New SqlParameter("@EcrituresId", Convert.ToInt32(rr("EcritureId"))))
                        pl.Add(New SqlParameter("@UserId", UserId))
                        ExecuteSQLds("s1146LierReleveEcriture", pl)
                    Catch
                    End Try
                End If
                ShowStatus("success", String.Format(L("msgRembOk"), FormatMontant(Convert.ToDecimal(rr("TotalRecu")))))
                If EnFenetre Then ChargerRapport() : ListeParentAJour() Else AfficherListe() : ReleveParentAJour()
                Return
            End If

            Dim res = MarquerCommeRemis(id, datePaie, ref)
            ' (T522) Paiement détecté dans le relevé : la ligne est rapprochée de l'écriture de remise
            If releveId > 0 AndAlso res.ContainsKey("EcritureId") AndAlso Not IsDBNull(res("EcritureId")) Then
                Try
                    Dim p As New Collection
                    p.Add(New SqlParameter("@CompanyGUID", Company))
                    p.Add(New SqlParameter("@ReleveId", releveId))
                    p.Add(New SqlParameter("@EcrituresId", Convert.ToInt32(res("EcritureId"))))
                    p.Add(New SqlParameter("@UserId", UserId))
                    ExecuteSQLds("s1146LierReleveEcriture", p)
                Catch
                End Try
            End If
            ShowStatus("success",
                L("msgRemiseOk") & " " & L("lblTPS") & " : " & FormatMontant(Convert.ToDecimal(res("TPS_Remise"))) &
                " — " & L("lblTVQ") & " : " & FormatMontant(Convert.ToDecimal(res("TVQ_Remise"))) &
                " — " & L("lblTotal") & " : " & FormatMontant(Convert.ToDecimal(res("TotalRemis"))))

            If EnFenetre Then ChargerRapport() : ListeParentAJour() Else AfficherListe() : ReleveParentAJour()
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
        Dim rembRecu As Boolean = False
        Try
            Dim tot As Decimal? = TotalRapport(id)
            rembRecu = tot.HasValue AndAlso tot.Value < 0D AndAlso StatutRapport(id) = "PAYE"
            DelierReleve(id)   ' (T522) avant l'extourne : la ligne du relevé n'est plus rapprochée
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
            ShowStatus("success", L(If(rembRecu, "msgAnnuleRembOk", "msgAnnuleOk")))
        Catch ex As Exception
            ShowStatus("danger", L("msgErreurAnnule") & ex.Message)
        End Try
        AfficherListe()
        ReleveParentAJour()
    End Sub

    ''' <summary>
    ''' (T517) Petit bouton « Réinitialiser (test) » de la déclaration : s1141ReinitialiserRapportTaxe
    ''' annule la transmission (simulation) et, si le rapport est remis ou produit, la remise.
    ''' </summary>
    Protected Sub btnReinitTest_Click(sender As Object, e As EventArgs) Handles btnReinitTest.Click
        If RapportId = 0 Then
            ShowStatus("warning", L("msgAucunRapport"))
            Return
        End If
        Try
            DelierReleve(RapportId)   ' (T522)
            Using cn As New SqlConnection(ConnectionString)
                Using cmd As New SqlCommand("dbo.s1141ReinitialiserRapportTaxe", cn)
                    cmd.CommandType = CommandType.StoredProcedure
                    cmd.Parameters.AddWithValue("@CompanyGUID", Company)
                    cmd.Parameters.AddWithValue("@RapportId", RapportId)
                    cmd.Parameters.AddWithValue("@UserId", UserId)
                    cn.Open()
                    cmd.ExecuteNonQuery()
                End Using
            End Using
            ShowStatus("success", Choose3(CurrentLang, "Rapport réinitialisé : vous pouvez le remettre et le transmettre de nouveau.",
                "Report reset: you can remit and file it again.", "Informe restablecido: puede remitirlo y transmitirlo de nuevo."))
            ListeParentAJour()
        Catch ex As Exception
            ShowStatus("danger", ex.Message)
        End Try
        ChargerRapport()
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
            {"total", FormatMontant(Math.Abs(dec("TotalARemettre")))}, {"ref", RefRapport(id, r)},
            {"remb", dec("TotalARemettre") < 0D}}   ' (T525) remboursement : la boîte « Confirmer la réception »
        Return Newtonsoft.Json.JsonConvert.SerializeObject(d)
    End Function

    ''' <summary>
    ''' (T528) Sous la liste des rapports : « Dépôts de Revenu Québec ou de l'ARC à relier » — les dépôts du relevé
    ''' (s1149) qu'aucun rapport n'explique, chacun avec la liste des rapports en remboursement à recevoir et
    ''' « Confirmer la réception » (la boîte de réception, au montant du dépôt) ; puis « Remboursements de taxes
    ''' reçus » (s1157), avec « Annuler la réception ».
    ''' </summary>
    ''' <summary>(T530) Ouvert depuis le relevé (?depot=Id) : le dépôt visé, en évidence, est amené à l'écran.</summary>
    Private Function ScriptCible() As String
        Dim d As Integer
        If Not Integer.TryParse(Request.QueryString("depot"), d) OrElse d <= 0 Then Return ""
        Return "<script>(function () { var go = function () { var e = document.getElementById('dep-" & d & "'); if (e) { e.scrollIntoView({ block: 'center' }); } };" &
               " if (document.readyState === 'loading') { document.addEventListener('DOMContentLoaded', go); } else { go(); } })();</script>"
    End Function

    Private Function CartesRemboursements() As String
        Dim H = Function(s As String) Server.HtmlEncode(s)
        Dim ci = System.Globalization.CultureInfo.GetCultureInfo(PeriodeCulture())
        Dim inv = System.Globalization.CultureInfo.InvariantCulture
        Dim sb As New System.Text.StringBuilder()

        ' Les rapports en remboursement à recevoir (toutes les périodes)
        Dim cands As New List(Of DataRow)
        Try
            Using cn As New SqlConnection(ConnectionString)
                Using cmd As New SqlCommand("dbo.s1116ListRapportsTaxe", cn)
                    cmd.CommandType = CommandType.StoredProcedure
                    cmd.Parameters.AddWithValue("@CompanyGUID", Company)
                    Dim t As New DataTable()
                    Using da As New SqlDataAdapter(cmd)
                        da.Fill(t)
                    End Using
                    For Each r As DataRow In t.Rows
                        Dim st As String = Convert.ToString(r("Statut"))
                        If (st = "BROUILLON" OrElse st = "FINALISE") AndAlso Convert.ToDecimal(r("TotalARemettre")) < 0D AndAlso CDate(r("FinPeriode")) < Date.Today Then cands.Add(r)
                    Next
                End Using
            End Using
        Catch
        End Try

        ' Les dépôts de Revenu Québec / de l'ARC du relevé qu'aucun rapport n'explique
        Dim depots As New List(Of DataRow)
        Try
            Dim p As New Collection
            p.Add(New SqlParameter("@CompanyGUID", Company))
            Dim ds As DataSet = ExecuteSQLds("s1149ListPaiementsGouvReleve", p)
            If ds IsNot Nothing AndAlso ds.Tables.Count > 0 Then
                For Each r As DataRow In ds.Tables(0).Rows
                    Dim org As String = Convert.ToString(r("Organisme"))
                    If (org = "RQ" OrElse org = "ARC") AndAlso Convert.ToDecimal(r("Montant")) < 0D AndAlso IsDBNull(r("RapportFin")) Then depots.Add(r)
                Next
            End If
        Catch
        End Try

        If depots.Count > 0 Then
            sb.Append("<div class=""rt-remb""><h4>").Append(H(L("rbDepotsTitre"))).Append("</h4><p class=""aide"">").Append(H(L("rbDepotsAide"))).Append("</p>")
            For Each dep As DataRow In depots
                Dim m As Decimal = Math.Abs(Convert.ToDecimal(dep("Montant")))
                Dim dt As Date = CDate(dep("DateMouvement"))
                Dim org As String = If(Convert.ToString(dep("Organisme")) = "ARC", L("rbOrgARC"), L("rbOrgRQ"))
                Dim cible As Boolean = (Request.QueryString("depot") = Convert.ToInt32(dep("Id")).ToString())
                sb.Append("<div class=""dep").Append(If(cible, " dep-cible", "")).Append(""" id=""dep-").Append(Convert.ToInt32(dep("Id"))).Append("""><span>").Append(H(dt.ToString("d MMM yyyy", ci))).Append("</span><span>").Append(H(org)).Append("</span><b>").Append(H(FormatMontant(m))).Append("</b>")
                If cands.Count = 0 Then
                    sb.Append("<span class=""sans"">").Append(H(L("rbAucunRapport"))).Append("</span> <a class=""rt-lien"" href=""wbfRemisesDAS.aspx"">").Append(H(L("rbLienDas"))).Append("</a>")
                Else
                    ' Le rapport du même montant d'abord choisi, sinon le plus proche
                    Dim choisi As DataRow = cands.OrderBy(Function(c) Math.Abs(Math.Abs(Convert.ToDecimal(c("TotalARemettre"))) - m)).First()
                    sb.Append("<label>").Append(H(L("rbRapport"))).Append(" <select>")
                    For Each c As DataRow In cands
                        Dim debut As Date = CDate(c("DebutPeriode")), fin As Date = CDate(c("FinPeriode"))
                        Dim libelle As String = FormaterLibellePeriode(debut, fin, LirePeriode(debut))
                        Dim attendu As Decimal = Math.Abs(Convert.ToDecimal(c("TotalARemettre")))
                        Dim donnees As String = DonneesRemise(Convert.ToInt32(c("Id")), libelle, If(IsDBNull(c("DateLimitePaiement")), Nothing, CType(CDate(c("DateLimitePaiement")), Date?)), c)
                        sb.Append("<option data-m=""").Append(attendu.ToString("0.00", inv)).Append(""" data-d=""").Append(H(donnees)).Append("""").
                           Append(If(c Is choisi, " selected", "")).Append(">").Append(H(libelle & " — " & FormatMontant(attendu))).Append("</option>")
                    Next
                    Dim recuTxt As String = String.Format(L("rbRecuEcart"), FormatMontant(m))
                    sb.Append("</select></label> <button type=""button"" class=""rt-btn"" onclick=""").
                       Append(H("rtDepotRecu(this, " & Convert.ToInt32(dep("Id")) & ", '" & dt.ToString("yyyy-MM-dd") & "', '" & m.ToString("0.00", inv) & "', " & System.Web.HttpUtility.JavaScriptStringEncode(recuTxt, True) & ")")).
                       Append(""">").Append(H(L("rbConfirmer"))).Append("</button>")
                End If
                sb.Append("</div>")
            Next
            sb.Append("</div>").Append(ScriptCible())
        End If

        ' Les remboursements de taxes reçus
        Dim recus As DataTable = Nothing
        Try
            Dim p As New Collection
            p.Add(New SqlParameter("@CompanyGUID", Company))
            Dim ds As DataSet = ExecuteSQLds("s1157ListRemboursementsTaxe", p)
            If ds IsNot Nothing AndAlso ds.Tables.Count > 0 Then recus = ds.Tables(0)
        Catch
        End Try
        sb.Append("<div class=""rt-remb""><h4>").Append(H(L("rbRecusTitre"))).Append("</h4>")
        If recus Is Nothing OrElse recus.Rows.Count = 0 Then
            sb.Append("<p class=""aide"">").Append(H(L("rbRecusVide"))).Append("</p>")
        Else
            sb.Append("<table class=""rt-liste""><thead><tr><th>").Append(H(L("listePeriode"))).Append("</th><th>").Append(H(L("rbRecuLe"))).
               Append("</th><th class=""num"">").Append(H(L("rbMontantRecu"))).Append("</th><th>").Append(H(L("rbReference"))).Append("</th><th>").Append(H(L("listeStatut"))).
               Append("</th><th></th></tr></thead><tbody>")
            For Each r As DataRow In recus.Rows
                Dim debut As Date = CDate(r("DebutPeriode")), fin As Date = CDate(r("FinPeriode"))
                Dim libelle As String = FormaterLibellePeriode(debut, fin, LirePeriode(debut))
                Dim recu As Decimal = Convert.ToDecimal(r("MontantRecu")), attendu As Decimal = Convert.ToDecimal(r("MontantAttendu"))
                Dim montantTxt As String = FormatMontant(recu)
                If recu <> attendu Then montantTxt &= " (" & String.Format(L("rbAttendu"), FormatMontant(attendu)) & ")"
                Dim msg As String = String.Format(L("confAnnulerRemb"), libelle)
                sb.Append("<tr><td>").Append(H(libelle)).Append("</td><td>").Append(H(If(IsDBNull(r("PayerLe")), "", CDate(r("PayerLe")).ToString("d MMM yyyy", ci)))).
                   Append("</td><td class=""num"">").Append(H(montantTxt)).Append("</td><td>").Append(H(If(IsDBNull(r("Reference")) OrElse Convert.ToString(r("Reference")) = "", "—", Convert.ToString(r("Reference"))))).
                   Append("</td><td><span class=""rt-pill-ok"">").Append(H(L(If(Convert.ToBoolean(r("Rapproche")), "rbStRapproche", "rbStRecu")))).Append("</span></td><td class=""act"">").
                   Append("<button type=""button"" class=""rt-btn annul"" onclick=""").Append(H("annulerRemiseTaxe(" & Convert.ToInt32(r("Id")) & ", " & System.Web.HttpUtility.JavaScriptStringEncode(msg, True) & ")")).Append(""">").
                   Append(H(L("btnAnnulerRemb"))).Append("</button></td></tr>")
            Next
            sb.Append("</tbody></table>")
        End If
        sb.Append("</div>")
        Return sb.ToString()
    End Function

    ''' <summary>(T530) La référence proposée : le numéro de confirmation inscrit au rapport, sinon celui de la transmission.</summary>
    Private Function RefRapport(id As Integer, r As DataRow) As String
        Dim lr As DataRow = If(r IsNot Nothing AndAlso r.Table.Columns.Contains("Reference") AndAlso r.Table.Columns.Contains("Statut"), r, LigneRapport(id))
        If lr IsNot Nothing AndAlso Not IsDBNull(lr("Reference")) AndAlso Convert.ToString(lr("Reference")).Trim() <> "" Then Return Convert.ToString(lr("Reference")).Trim()
        Return RefTransmission(id)
    End Function

    ''' <summary>(T514) Le numéro de confirmation de la transmission du rapport : la référence proposée à la remise.</summary>
    Private Function RefTransmission(id As Integer) As String
        Dim t As DataTable = clsTransmissionGouv.Lister(ConnectionString, Company, clsTransmissionGouv.TypeTaxe, "RT:" & id)
        Return If(t.Rows.Count > 0, Convert.ToString(t.Rows(0)("NumeroConfirmation")), "")
    End Function

    ''' <summary>
    ''' (T505) Section « Ventes et achats entre provinces » de la fenêtre d'explication :
    ''' lieu de fourniture, taxe à facturer selon la province du client (taux lus en base,
    ''' s1130), où déclarer, inscription dans une autre province, achats, ce que fait l'ERP.
    ''' </summary>
    Private Function DocInterprovinces() As String
        Dim lg As String = CurrentLang
        Dim rt As clsRegimeTaxe = RegimeTaxe()
        Dim org As String = rt.Organisme(1, lg)
        Dim n1 As String = rt.Nom(1, lg)
        Dim estQc As Boolean = (rt.Regime = "QC")
        Dim sb As New System.Text.StringBuilder()
        Dim H = Function(s As String) Server.HtmlEncode(s)
        Dim T = Function(fr As String, en As String, es As String) Choose3(lg, fr, en, es)

        ' Taux de chaque province (compagnie d'abord)
        Dim rows As New List(Of DataRow)
        Try
            Dim p As New Collection
            p.Add(New SqlParameter("@CompanyGUID", Company))
            Dim ds As DataSet = ExecuteSQLds("s1130ListTauxProvinces", p)
            If ds IsNot Nothing AndAlso ds.Tables.Count > 0 Then
                For Each r As DataRow In ds.Tables(0).Rows : rows.Add(r) : Next
            End If
        Catch
        End Try
        Dim tauxOn As Decimal = 0.13D
        For Each r As DataRow In rows
            If Convert.ToString(r("Province")) = "ON" Then tauxOn = Convert.ToDecimal(r("TauxT1"))
        Next

        sb.Append("<h3>").Append(H(T("8. Ventes et achats entre provinces", "8. Sales and purchases between provinces", "8. Ventas y compras entre provincias"))).Append("</h3>")
        sb.Append("<p>").Append(H(T(
            "La taxe à facturer ne dépend pas de l’endroit où se trouve votre entreprise, mais du lieu de fourniture : la province où votre client reçoit le bien ou le service. Une même compagnie perçoit donc des taux différents selon le client, et la remise doit en tenir compte.",
            "The tax to charge does not depend on where your business is located, but on the place of supply: the province where your customer receives the goods or the service. The same company therefore collects different rates depending on the customer, and the remittance must reflect it.",
            "El impuesto a facturar no depende de dónde está su empresa, sino del lugar de suministro: la provincia donde su cliente recibe el bien o el servicio. Una misma compañía recauda entonces tasas distintas según el cliente, y la remesa debe reflejarlo."))).Append("</p>")

        ' Lieu de fourniture
        sb.Append("<h4>").Append(H(T("Le lieu de fourniture", "The place of supply", "El lugar de suministro"))).Append("</h4><ul>")
        sb.Append("<li>").Append(H(T("Bien : la province où il est livré au client (adresse de livraison).", "Goods: the province where they are delivered to the customer (shipping address).", "Bienes: la provincia donde se entregan al cliente (dirección de entrega)."))).Append("</li>")
        sb.Append("<li>").Append(H(T("Service : en général, la province de l’adresse du client (son adresse d’affaires ou de facturation).", "Services: generally, the province of the customer’s address (business or billing address).", "Servicios: en general, la provincia de la dirección del cliente (dirección comercial o de facturación)."))).Append("</li>")
        sb.Append("<li>").Append(H(T("Immeuble, ou service lié à un immeuble (rénovation, entretien de terrain) : la province où se trouve l’immeuble.", "Real property, or a service related to it (renovation, grounds maintenance): the province where the property is located.", "Inmuebles, o servicios relacionados (renovación, mantenimiento de terrenos): la provincia donde está el inmueble."))).Append("</li>")
        sb.Append("<li>").Append(H(T("Client hors Canada : exportation détaxée (0 %) ; conservez la preuve d’exportation ou l’adresse du client à l’étranger.", "Customer outside Canada: zero-rated export (0%); keep the proof of export or the customer’s foreign address.", "Cliente fuera de Canadá: exportación de tasa cero (0 %); conserve la prueba de exportación o la dirección del cliente en el extranjero."))).Append("</li></ul>")

        ' Tableau des taux
        sb.Append("<h4>").Append(H(T("Ce que vous facturez selon la province du client", "What you charge based on the customer’s province", "Lo que factura según la provincia del cliente"))).Append("</h4>")
        sb.Append("<table class=""tax-doc-tab""><thead><tr><th>").Append(H(T("Province du client", "Customer’s province", "Provincia del cliente")))
        sb.Append("</th><th>").Append(H(T("Taxe à facturer", "Tax to charge", "Impuesto a facturar")))
        sb.Append("</th><th>").Append(H(T("Où la déclarer", "Where to report it", "Dónde declararlo"))).Append("</th></tr></thead><tbody>")
        For Each r As DataRow In rows
            Dim x As clsRegimeTaxe = clsRegimeTaxe.DepuisLigne(r)
            Dim nom As String = Convert.ToString(r(If(lg = "en", "NomEn", If(lg = "es", "NomEs", "NomFr"))))
            Dim cie As Boolean = Convert.ToBoolean(r("ProvinceCie"))
            Dim taxe As String, ou As String
            If cie Then
                nom &= T(" (votre province)", " (your province)", " (su provincia)")
                taxe = x.Libelle(1, lg) & If(x.AvecTaxe2, " + " & x.Libelle(2, lg), "")
                If x.Regime = "QC" Then
                    ou = T("Revenu Québec, une seule déclaration TPS/TVQ", "Revenu Québec, a single GST/QST return", "Revenu Québec, una sola declaración TPS/TVQ")
                ElseIf x.AvecTaxe2 Then
                    ou = T(x.Nom(1, lg) & " à l’ARC ; " & x.Nom(2, lg) & " à " & x.Organisme(2, lg) & ", déclaration distincte", x.Nom(1, lg) & " to the CRA; " & x.Nom(2, lg) & " to " & x.Organisme(2, lg) & ", separate return", x.Nom(1, lg) & " a la ARC; " & x.Nom(2, lg) & " a " & x.Organisme(2, lg) & ", declaración aparte")
                Else
                    ou = T("Votre déclaration TPS/TVH à l’ARC", "Your GST/HST return to the CRA", "Su declaración GST/HST a la ARC")
                End If
            Else
                taxe = x.Libelle(1, lg)
                If x.AvecTaxe2 Then
                    taxe &= T(" ; " & x.Nom(2, lg) & " (" & x.TauxTexte(2, lg) & " %) seulement si vous y êtes inscrit", "; " & x.Nom(2, lg) & " (" & x.TauxTexte(2, lg) & "%) only if you are registered there", "; " & x.Nom(2, lg) & " (" & x.TauxTexte(2, lg) & " %) solo si está inscrito allí")
                End If
                ou = T("Avec votre " & n1 & ", dans votre déclaration à " & org, "With your " & n1 & ", on your return to " & org, "Con su " & n1 & ", en su declaración a " & org)
                If x.AvecTaxe2 Then ou &= T(" (la " & x.Nom(2, lg) & " : déclaration distincte à la province)", " (" & x.Nom(2, lg) & ": separate return to the province)", " (el " & x.Nom(2, lg) & ": declaración aparte a la provincia)")
            End If
            sb.Append("<tr><td>").Append(H(nom)).Append("</td><td>").Append(H(taxe)).Append("</td><td>").Append(H(ou)).Append("</td></tr>")
        Next
        sb.Append("<tr><td>").Append(H(T("Hors Canada", "Outside Canada", "Fuera de Canadá"))).Append("</td><td>").Append(H(T("Aucune (0 %, exportation)", "None (0%, export)", "Ninguno (0 %, exportación)"))).Append("</td><td>").Append(H(T("Ventes détaxées de votre déclaration", "Zero-rated sales on your return", "Ventas de tasa cero de su declaración"))).Append("</td></tr>")
        sb.Append("</tbody></table>")

        ' Où va l'argent
        sb.Append("<h4>").Append(H(T("Où va l’argent", "Where the money goes", "Adónde va el dinero"))).Append("</h4><p>")
        sb.Append(H(T(
            "La TPS et la TVH sont la même taxe fédérale : la TVH est la TPS à laquelle s’ajoute une part provinciale. Elles se déclarent sous le même numéro d’entreprise (RT) et dans la même déclaration, sans déclaration par province : c’est le gouvernement fédéral qui redistribue la part provinciale.",
            "GST and HST are the same federal tax: HST is GST plus a provincial part. They are reported under the same business number (RT) and on the same return, with no return per province: the federal government redistributes the provincial part.",
            "El GST y el HST son el mismo impuesto federal: el HST es el GST más una parte provincial. Se declaran con el mismo número de empresa (RT) y en la misma declaración, sin declaración por provincia: el gobierno federal redistribuye la parte provincial.")))
        sb.Append(" ")
        If estQc Then
            sb.Append(H(T(
                "Pour une entreprise du Québec, Revenu Québec administre la TPS/TVH : la TVH facturée à un client de l’Ontario se déclare avec votre TPS, dans votre déclaration à Revenu Québec.",
                "For a Québec business, Revenu Québec administers GST/HST: HST charged to an Ontario customer is reported with your GST, on your return to Revenu Québec.",
                "Para una empresa de Quebec, Revenu Québec administra el GST/HST: el HST facturado a un cliente de Ontario se declara con su TPS, en su declaración a Revenu Québec.")))
        Else
            sb.Append(H(T(
                "La TVH facturée à un client d’une autre province se déclare donc avec votre " & n1 & ", dans votre déclaration TPS/TVH à l’ARC.",
                "HST charged to a customer in another province is therefore reported with your " & n1 & ", on your GST/HST return to the CRA.",
                "El HST facturado a un cliente de otra provincia se declara entonces con su " & n1 & ", en su declaración GST/HST a la ARC.")))
        End If
        sb.Append(" ").Append(H(T(
            "La TVQ, la TVP (Colombie-Britannique, Saskatchewan) et la TVD (Manitoba) sont au contraire des taxes provinciales distinctes : chacune exige une inscription dans sa province, sa propre déclaration et son propre paiement. Si vous n’y êtes pas inscrit, vous ne la facturez pas ; c’est au client de la payer lui-même à sa province lorsque la loi le prévoit.",
            "QST, PST (British Columbia, Saskatchewan) and RST (Manitoba) are, on the contrary, separate provincial taxes: each requires a registration in its province, its own return and its own payment. If you are not registered there, you do not charge it; the customer pays it to their province when the law requires it.",
            "El TVQ, el PST (Columbia Británica, Saskatchewan) y el RST (Manitoba) son, al contrario, impuestos provinciales distintos: cada uno exige una inscripción en su provincia, su propia declaración y su propio pago. Si no está inscrito, no lo factura; el cliente lo paga a su provincia cuando la ley lo prevé."))).Append("</p>")

        ' Exemple chiffré
        Dim mt As Decimal = 1000D
        Dim tvh As Decimal = Math.Round(mt * tauxOn, 2)
        Dim ci = System.Globalization.CultureInfo.GetCultureInfo(If(lg = "en", "en-CA", "fr-CA"))
        sb.Append("<h4>").Append(H(T("Exemple", "Example", "Ejemplo"))).Append("</h4><p>")
        sb.Append(H(T(
            "Vous vendez un service de " & mt.ToString("#,##0.00", ci) & " $ à un client de l’Ontario : la facture porte la TVH de " & (tauxOn * 100D).ToString("0.###", ci) & " %, soit " & tvh.ToString("#,##0.00", ci) & " $" & If(estQc, ", et aucune TVQ", "") & ". Ces " & tvh.ToString("#,##0.00", ci) & " $ s’ajoutent à la taxe perçue de la période et sont remis avec votre " & n1 & " à " & org & ".",
            "You sell a $" & mt.ToString("#,##0.00", ci) & " service to an Ontario customer: the invoice shows HST at " & (tauxOn * 100D).ToString("0.###", ci) & "%, i.e. $" & tvh.ToString("#,##0.00", ci) & If(estQc, ", and no QST", "") & ". This $" & tvh.ToString("#,##0.00", ci) & " is added to the period’s tax collected and remitted with your " & n1 & " to " & org & ".",
            "Usted vende un servicio de " & mt.ToString("#,##0.00", ci) & " $ a un cliente de Ontario: la factura lleva el HST de " & (tauxOn * 100D).ToString("0.###", ci) & " %, es decir " & tvh.ToString("#,##0.00", ci) & " $" & If(estQc, ", y ningún TVQ", "") & ". Esos " & tvh.ToString("#,##0.00", ci) & " $ se suman al impuesto recaudado del período y se remiten con su " & n1 & " a " & org & "."))).Append("</p>")

        ' Inscription dans une autre province
        sb.Append("<h4>").Append(H(T("Quand faut-il s’inscrire dans une autre province ?", "When must you register in another province?", "¿Cuándo hay que inscribirse en otra provincia?"))).Append("</h4><ul>")
        sb.Append("<li>").Append(H(T("TPS/TVH : aucune inscription de plus ; votre numéro couvre toutes les provinces.", "GST/HST: no extra registration; your number covers every province.", "GST/HST: ninguna inscripción adicional; su número cubre todas las provincias."))).Append("</li>")
        sb.Append("<li>").Append(H(T("TVQ : une entreprise de l’extérieur du Québec qui vend à des consommateurs du Québec doit en général s’inscrire au régime simplifié au-delà de 30 000 $ de ventes taxables au Québec sur 12 mois.", "QST: a business outside Québec selling to Québec consumers generally has to register under the simplified system beyond $30,000 of taxable sales in Québec over 12 months.", "TVQ: una empresa de fuera de Quebec que vende a consumidores de Quebec en general debe inscribirse en el régimen simplificado al superar 30 000 $ de ventas gravables en Quebec en 12 meses."))).Append("</li>")
        sb.Append("<li>").Append(H(T("TVP de la Colombie-Britannique, TVP de la Saskatchewan et TVD du Manitoba : un vendeur d’une autre province qui livre des biens taxables (ou certains logiciels et services) à des clients de ces provinces doit en général s’y inscrire, souvent dès 10 000 $ de ventes par année dans la province.", "British Columbia PST, Saskatchewan PST and Manitoba RST: a seller from another province delivering taxable goods (or certain software and services) to customers in those provinces generally has to register there, often from $10,000 of sales a year in the province.", "PST de Columbia Británica, PST de Saskatchewan y RST de Manitoba: un vendedor de otra provincia que entrega bienes gravables (o ciertos programas y servicios) a clientes de esas provincias en general debe inscribirse allí, a menudo desde 10 000 $ de ventas al año en la provincia."))).Append("</li>")
        sb.Append("<li>").Append(H(T("Ces seuils et ces règles changent : validez votre situation avec votre comptable avant de facturer une taxe provinciale d’une autre province.", "These thresholds and rules change: check your situation with your accountant before charging another province’s provincial tax.", "Estos umbrales y reglas cambian: verifique su situación con su contador antes de facturar un impuesto provincial de otra provincia."))).Append("</li></ul>")

        ' Achats
        sb.Append("<h4>").Append(H(T("Vos achats dans une autre province", "Your purchases in another province", "Sus compras en otra provincia"))).Append("</h4><ul>")
        sb.Append("<li>").Append(H(T("TPS ou TVH payée à un fournisseur d’une autre province (par exemple la TVH de 13 % d’un fournisseur ontarien) : récupérable en entier en CTI, comme la TPS, avec une facture qui porte son numéro de TPS/TVH.", "GST or HST paid to a supplier in another province (for example 13% HST from an Ontario supplier): fully recoverable as an ITC, like GST, with an invoice showing their GST/HST number.", "GST o HST pagado a un proveedor de otra provincia (por ejemplo el HST de 13 % de un proveedor de Ontario): recuperable por completo como CTI, como el GST, con una factura que lleve su número de GST/HST."))).Append("</li>")
        sb.Append("<li>").Append(H(T("TVQ : récupérable en RTI seulement si vous êtes inscrit à la TVQ.", "QST: recoverable as an ITR only if you are registered for QST.", "TVQ: recuperable como RTI solo si está inscrito en la TVQ."))).Append("</li>")
        sb.Append("<li>").Append(H(T("TVP et TVD : jamais récupérables ; elles font partie du coût de l’achat.", "PST and RST: never recoverable; they are part of the cost of the purchase.", "PST y RST: nunca recuperables; forman parte del costo de la compra."))).Append("</li></ul>")

        ' Ce que fait l'ERP
        sb.Append("<h4>").Append(H(T("Ce que fait l’ERP", "What the ERP does", "Lo que hace el ERP"))).Append("</h4><ul>")
        sb.Append("<li>").Append(H(T("La province du client est lue dans son adresse (celle de facturation d’abord). Sans province connue, c’est celle de votre compagnie qui s’applique : complétez l’adresse de vos clients hors province.", "The customer’s province is read from their address (billing first). With no known province, your company’s province applies: complete the address of your out-of-province customers.", "La provincia del cliente se lee en su dirección (primero la de facturación). Sin provincia conocida, se aplica la de su compañía: complete la dirección de sus clientes de fuera de la provincia."))).Append("</li>")
        sb.Append("<li>").Append(H(T("Factures, soumissions et brouillons d’agenda : TPS ou TVH de la province du client ; la 2e taxe (TVQ, TVP, TVD) seulement pour un client de votre province, l’ERP supposant que vous n’êtes inscrit qu’à la taxe de votre propre province ; 0 % pour un client hors Canada.", "Invoices, quotes and calendar drafts: GST or HST of the customer’s province; the 2nd tax (QST, PST, RST) only for a customer in your province, since the ERP assumes you are registered only for your own province’s tax; 0% for a customer outside Canada.", "Facturas, cotizaciones y borradores de agenda: GST o HST de la provincia del cliente; el 2.º impuesto (TVQ, PST, RST) solo para un cliente de su provincia, ya que el ERP supone que solo está inscrito en el impuesto de su propia provincia; 0 % para un cliente fuera de Canadá."))).Append("</li>")
        sb.Append("<li>").Append(H(T("À la comptabilisation, la TVH perçue va dans le même compte que la TPS (2200) et la TVH payée dans le même compte que la TPS à recevoir (1450) : ce rapport les additionne dans la carte " & n1 & ", comme la déclaration.", "When posted, HST collected goes to the same account as GST (2200) and HST paid to the same account as GST receivable (1450): this report adds them up in the " & n1 & " card, like the return.", "Al contabilizar, el HST recaudado va a la misma cuenta que el GST (2200) y el HST pagado a la misma cuenta que el GST por cobrar (1450): este informe los suma en la tarjeta " & n1 & ", como la declaración."))).Append("</li>")
        sb.Append("<li>").Append(H(T("Les factures fournisseurs sont calculées au taux de votre province : pour un fournisseur d’une autre province, comparez la taxe avec celle de sa facture avant de comptabiliser.", "Supplier invoices are calculated at your province’s rate: for a supplier in another province, compare the tax with the one on their invoice before posting.", "Las facturas de proveedores se calculan a la tasa de su provincia: para un proveedor de otra provincia, compare el impuesto con el de su factura antes de contabilizar."))).Append("</li></ul>")
        Return sb.ToString()
    End Function

    ''' <summary>
    ''' (T498) Adresse de « Mon dossier pour les entreprises » de Revenu Québec : paramètre global
    ''' URL_RQ_DOSSIER_FR / URL_RQ_DOSSIER_EN (T0000Parameters, s0000GetParameter), modifiable dans l'admin.
    ''' Seules les adresses https sont acceptées ; sans paramètre, pas de lien.
    ''' </summary>
    ''' <summary>
    ''' La fenêtre « Pourquoi et comment remettre la TPS et la TVQ ? » : argent perçu pour l'État,
    ''' calcul (perçu − CTI/RTI), une seule déclaration au Québec, fréquence et échéance, remboursement,
    ''' payer et retard, ce que fait la page, et la marche à suivre.
    ''' </summary>
    Private Function DocRemiseTaxe() As String
        Dim url As String = UrlMonDossier()
        Dim sb As New System.Text.StringBuilder()
        sb.Append("<style>.tax-doc-btn{font:inherit;font-weight:800;font-size:14px;border-radius:999px;padding:9px 18px;cursor:pointer;background:#fff;color:#1B4F9C;border:1px solid #C9D3E1}.tax-doc-btn:hover{background:#F4F7FB}")
        sb.Append(".rm-boite.rm-large{width:min(720px,calc(100vw - 24px))}.tax-doc{line-height:1.55;max-height:64vh;overflow:auto}")
        sb.Append(".tax-doc-intro{font-size:15px;font-weight:600;background:#F4F7FB;border-left:4px solid #1B4F9C;border-radius:8px;padding:10px 14px;margin:0 0 6px}")
        sb.Append(".tax-doc h3{font-size:15px;font-weight:800;margin:16px 0 4px;color:#1B4F9C}.tax-doc p{margin:0;color:#24324D}.tax-doc ol{margin:4px 0 0;padding-left:22px}.tax-doc li{margin:4px 0}.tax-doc h4{font-size:14px;font-weight:800;margin:12px 0 4px;color:#24324D}.tax-doc ul{margin:4px 0 0;padding-left:22px}.tax-doc-tab{width:100%;border-collapse:collapse;font-size:13px;margin:4px 0}.tax-doc-tab th,.tax-doc-tab td{border:1px solid #DCE3EC;padding:5px 8px;text-align:left;vertical-align:top}.tax-doc-tab th{background:#F4F7FB;color:#1B4F9C}a.rm-b{text-decoration:none;display:inline-block}</style>")
        sb.Append("<div id=""taxDoc"" class=""rm-voile"" hidden><div class=""rm-boite rm-large"" role=""dialog"" aria-modal=""true"" aria-labelledby=""taxDocTitre"">")
        sb.Append("<div class=""rm-tete""><span id=""taxDocTitre"">").Append(Server.HtmlEncode(L("docTitre"))).Append("</span>")
        sb.Append("<button type=""button"" class=""rm-x"" onclick=""taxDocFermer()"" aria-label=""").Append(Server.HtmlEncode(L("docFermer"))).Append(""">✕</button></div>")
        sb.Append("<div class=""rm-corps tax-doc""><p class=""tax-doc-intro"">").Append(Server.HtmlEncode(L("docIntro"))).Append("</p>")
        For i As Integer = 1 To 7
            sb.Append("<h3>").Append(Server.HtmlEncode(L("docT" & i))).Append("</h3><p>").Append(Server.HtmlEncode(L("docP" & i))).Append("</p>")
        Next
        sb.Append(DocInterprovinces())   ' T505
        sb.Append("<h3>").Append(Server.HtmlEncode(L("docT8"))).Append("</h3><ol>")
        For i As Integer = 1 To 5
            sb.Append("<li>").Append(Server.HtmlEncode(L("docE" & i))).Append("</li>")
        Next
        sb.Append("</ol></div><div class=""rm-pied"">")
        If url <> "" Then
            sb.Append("<a class=""rm-b sec"" href=""").Append(Server.HtmlEncode(url)).Append(""" target=""_blank"" rel=""noopener noreferrer"">").Append(Server.HtmlEncode(L("lienMonDossier"))).Append(" ↗</a>")
        End If
        sb.Append("<button type=""button"" class=""rm-b"" onclick=""taxDocFermer()"">").Append(Server.HtmlEncode(L("docFermer"))).Append("</button></div></div></div>")
        Return sb.ToString()
    End Function

    ''' <summary>
    ''' (T513) « Votre déclaration, ligne par ligne » : les montants du rapport sous les numéros
    ''' de ligne du formulaire officiel — FPZ-500 de Revenu Québec (TPS 101-109, TVQ 203-209)
    ''' ou déclaration TPS/TVH de l'ARC (101-109) — chacun avec un bouton Copier, puis les
    ''' renseignements de paiement par la banque en ligne (bénéficiaire, numéro, montant).
    ''' Ligne 101 = ventes et autres revenus de la période (s1136, classe REV du plan).
    ''' Les ajustements du rapport (CTI/RTI_Ajustement) vont en 104/204 s'ils augmentent la
    ''' taxe nette, en 107/207 s'ils la diminuent.
    ''' </summary>
    ' (T514) La dernière déclaration construite (ChargerRapport), pour la transmettre
    Private _declLignes As New List(Of String())
    Private _declJson As New Newtonsoft.Json.Linq.JArray()
    Private _declSolde As Decimal
    Private _declOrg As String = ""
    Private _declFormulaire As String = ""
    Private _declDebut, _declFin As Date

    ''' <summary>
    ''' (T514) « Transmettre à Revenu Québec / l'ARC » — SIMULATION : la déclaration du rapport
    ''' affiché part par courriel (clsTransmissionGouv) avec son corps JSON ; elle reçoit un numéro
    ''' de confirmation et un code de paiement (s1137). Une seule fois par rapport (clé RT:{Id}) ;
    ''' seulement une fois la période terminée.
    ''' </summary>
    Protected Sub btnTransmettre_Click(sender As Object, e As EventArgs) Handles btnTransmettre.Click
        If RapportId = 0 Then
            ShowStatus("warning", L("msgAucunRapport"))
            Return
        End If
        Try
            ChargerRapport()   ' recalcule et construit la déclaration (_decl*)
            If _declFin >= Date.Today Then
                ShowStatus("warning", Choose3(CurrentLang, "La période n’est pas terminée : la déclaration ne peut pas encore être transmise.",
                    "The period has not ended: the return cannot be filed yet.", "El período no ha terminado: la declaración aún no puede transmitirse."))
                Return
            End If
            Dim orgNom As String = If(_declOrg = "RQ", "Revenu Québec", "ARC")
            Dim numero As String = LireParametre(If(_declOrg = "RQ", "QST_NO", "GST_NO"), "").Trim()
            Dim periode As String = _declDebut.ToString("yyyy-MM-dd") & " au " & _declFin.ToString("yyyy-MM-dd")
            Dim entete As New List(Of KeyValuePair(Of String, String)) From {
                New KeyValuePair(Of String, String)("Formulaire", _declFormulaire),
                New KeyValuePair(Of String, String)("Compagnie", Convert.ToString(Company)),
                New KeyValuePair(Of String, String)(If(_declOrg = "RQ", "Numéro de dossier TVQ", "Numéro d’entreprise"), If(numero = "", "(absent des Paramètres)", numero)),
                New KeyValuePair(Of String, String)("Période", periode),
                New KeyValuePair(Of String, String)("Transmise par", Convert.ToString(UserEmail))}
            Dim corps As New Newtonsoft.Json.Linq.JObject From {
                {"simulation", True}, {"type", "TPS_TVQ"}, {"organisme", _declOrg}, {"formulaire", If(_declOrg = "RQ", "FPZ-500", "GST34")},
                {"compagnie", Convert.ToString(Company)}, {"numero", numero},
                {"periode", New Newtonsoft.Json.Linq.JObject From {{"debut", _declDebut.ToString("yyyy-MM-dd")}, {"fin", _declFin.ToString("yyyy-MM-dd")}}},
                {"lignes", _declJson}, {"solde", _declSolde},
                {"reponse", New Newtonsoft.Json.Linq.JObject From {{"numeroConfirmation", "{CONFIRMATION}"}, {"codePaiement", "{CODE_PAIEMENT}"}}}}
            Dim titre As String = "Déclaration de taxes — " & orgNom & " — " & periode
            Dim r As DataRow = clsTransmissionGouv.Transmettre(ConnectionString, ConnectionStringMail, Company, clsTransmissionGouv.TypeTaxe, _declOrg,
                "RT:" & RapportId, _declDebut, _declFin, _declSolde, corps.ToString(Newtonsoft.Json.Formatting.Indented),
                "[SIMULATION] " & titre & " — {CONFIRMATION}",
                clsTransmissionGouv.GabaritHtml(titre, entete, _declLignes, "Corps de la transmission (JSON) en pièce jointe."),
                clsTransmissionGouv.GabaritTexte(titre, entete, _declLignes), UserId, Convert.ToString(UserEmail))
            If r Is Nothing Then
                ShowStatus("danger", Choose3(CurrentLang, "La transmission n’a pas pu être enregistrée.", "The filing could not be recorded.", "No se pudo registrar la transmisión."))
                Return
            End If
            ShowStatus("success", String.Format(Choose3(CurrentLang,
                If(Convert.ToBoolean(r("Existait")), "Déjà transmise : confirmation {0}, code de paiement {1}.", "Transmise (simulation) : confirmation {0}, code de paiement {1}."),
                If(Convert.ToBoolean(r("Existait")), "Already filed: confirmation {0}, payment code {1}.", "Filed (simulation): confirmation {0}, payment code {1}."),
                If(Convert.ToBoolean(r("Existait")), "Ya transmitida: confirmación {0}, código de pago {1}.", "Transmitida (simulación): confirmación {0}, código de pago {1}.")),
                r("NumeroConfirmation"), r("CodePaiement")))
            ChargerRapport()
            ListeParentAJour()
        Catch ex As Exception
            ShowStatus("danger", ex.Message)
        End Try
    End Sub

    ''' <summary>Le bloc « Transmission au gouvernement » construit par Declaration(), affiché dans le 1er onglet.</summary>
    Private _declTrans As String = ""
    Private _declPayer As String = ""   ' 4e onglet « Comment payer »

    Private Function Declaration(r As DataRow, debut As Date, fin As Date, statut As String) As String
        _declDebut = debut : _declFin = fin
        Dim lg As String = CurrentLang
        Dim rt As clsRegimeTaxe = RegimeTaxe()
        Dim estQc As Boolean = (rt.Regime = "QC")
        Dim estPst As Boolean = (rt.Regime = "PST")
        Dim n1 As String = rt.Nom(1, lg), n2 As String = rt.Nom(2, lg)
        Dim T = Function(fr As String, en As String, es As String) Choose3(lg, fr, en, es)
        Dim H = Function(s As String) Server.HtmlEncode(s)
        Dim dec = Function(c As String) As Decimal
                      Return If(r.Table.Columns.Contains(c) AndAlso Not IsDBNull(r(c)), Convert.ToDecimal(r(c)), 0D)
                  End Function
        Dim copie As String = T("Copier", "Copy", "Copiar"), copie2 As String = T("Copié", "Copied", "Copiado")
        Dim Bouton = Function(v As String) "<button type=""button"" class=""dl-cp"" data-v=""" & H(v) & """ data-ok=""" & H(copie2) & """ onclick=""dlCopier(this)"">" & H(copie) & "</button>"
        Dim Brut = Function(m As Decimal) m.ToString("0.00", Globalization.CultureInfo.InvariantCulture)

        ' Ventes et autres revenus de la période (ligne 101)
        Dim ventes As Decimal = 0D
        Try
            Dim p As New Collection
            p.Add(New SqlParameter("@CompanyGUID", Company))
            p.Add(New SqlParameter("@Debut", debut))
            p.Add(New SqlParameter("@Fin", fin))
            Dim ds As DataSet = ExecuteSQLds("s1136GetVentesPeriodeTaxe", p)
            If ds IsNot Nothing AndAlso ds.Tables.Count > 0 AndAlso ds.Tables(0).Rows.Count > 0 AndAlso Not IsDBNull(ds.Tables(0).Rows(0)("Ventes")) Then
                ventes = Convert.ToDecimal(ds.Tables(0).Rows(0)("Ventes"))
            End If
        Catch
        End Try

        ' (T514) Les mêmes lignes, pour la transmission (courriel et corps JSON)
        _declLignes = New List(Of String())
        _declJson = New Newtonsoft.Json.Linq.JArray()
        Dim sb As New System.Text.StringBuilder()
        Dim Ligne = Sub(no As String, libelle As String, m As Decimal, calc As Boolean)
                        sb.Append("<tr").Append(If(calc, " class=""calc""", "")).Append("><td class=""no"">").Append(H(no)).Append("</td><td>").Append(H(libelle)).
                           Append("</td><td class=""mt"">").Append(H(FormatMontant(m))).Append("</td><td class=""cp"">").Append(If(calc, "", Bouton(Brut(m)))).Append("</td></tr>")
                        _declLignes.Add(New String() {no, libelle, FormatMontant(m), ""})
                        _declJson.Add(New Newtonsoft.Json.Linq.JObject From {{"ligne", no}, {"libelle", libelle}, {"montant", m}, {"calculee", calc}})
                    End Sub
        Dim Section = Sub(titre As String)
                          sb.Append("<tr class=""sect""><td colspan=""4"">").Append(H(titre)).Append("</td></tr>")
                      End Sub
        ' Une taxe : perçue, ajustements, total ; crédits, ajustements, total ; nette.
        Dim Bloc = Function(base As Integer, nom As String, percue As Decimal, payee As Decimal, aj As Decimal, credits As String) As Decimal
                       Dim plus As Decimal = If(aj > 0D, aj, 0D), moins As Decimal = If(aj < 0D, -aj, 0D)
                       Ligne(CStr(base + 3), T(nom & " perçue ou exigible", nom & " collected or collectible", nom & " cobrado o exigible"), percue, False)
                       If plus <> 0D Then Ligne(CStr(base + 4), T("Redressements à ajouter", "Adjustments to add", "Ajustes a sumar"), plus, False)
                       Ligne(CStr(base + 5), T("Total (calculé en ligne)", "Total (calculated online)", "Total (calculado en línea)"), percue + plus, True)
                       Ligne(CStr(base + 6), credits, payee, False)
                       If moins <> 0D Then Ligne(CStr(base + 7), T("Redressements à déduire", "Adjustments to deduct", "Ajustes a deducir"), moins, False)
                       Ligne(CStr(base + 8), T("Total des crédits (calculé en ligne)", "Total credits (calculated online)", "Total de créditos (calculado en línea)"), payee + moins, True)
                       Dim nette As Decimal = (percue + plus) - (payee + moins)
                       Ligne(CStr(base + 9), T(nom & " nette (calculée en ligne)", "Net " & nom & " (calculated online)", nom & " neto (calculado en línea)"), nette, True)
                       Return nette
                   End Function

        Dim formulaire As String = If(estQc,
            T("Déclaration de la TPS/TVH et de la TVQ (FPZ-500), à Revenu Québec", "GST/HST and QST return (FPZ-500), to Revenu Québec", "Declaración de TPS/TVH y TVQ (FPZ-500), a Revenu Québec"),
            T("Déclaration de TPS/TVH, à l’ARC", "GST/HST return, to the CRA", "Declaración de TPS/TVH, a la ARC"))
        sb.Append("<div class=""tax-card""><h3>").Append(H(T("Votre déclaration, ligne par ligne", "Your return, line by line", "Su declaración, línea por línea"))).Append("</h3>")
        sb.Append("<p class=""dl-intro"">").Append(H(formulaire & ". " &
            T("Recopiez ces montants dans Mon dossier ; les lignes grisées se calculent seules en ligne : vérifiez qu’elles concordent.",
              "Enter these amounts in your online account; the greyed lines are calculated online: check that they match.",
              "Copie estos montos en su cuenta en línea; las líneas en gris se calculan solas: verifique que coincidan."))).Append("</p>")
        ' Le lien vers Mon dossier, toujours offert (à payer, en remboursement ou à solde nul)
        Dim urlDossier As String = UrlMonDossier()
        If urlDossier <> "" Then
            sb.Append("<p class=""dl-dossier""><a href=""").Append(H(urlDossier)).Append(""" target=""_blank"" rel=""noopener noreferrer"">").
               Append(H(L("lienMonDossier"))).Append(" <span aria-hidden=""true"">↗</span></a></p>")
        End If
        sb.Append("<table class=""dl-table""><tbody>")
        Ligne("101", T("Ventes et autres revenus (sans les taxes)", "Sales and other revenue (excluding taxes)", "Ventas y otros ingresos (sin impuestos)"), ventes, False)

        Section(n1)
        Dim net1 As Decimal = Bloc(100, n1, dec("TPS_Percue"), dec("TPS_Payee"), dec("CTI_Ajustement"),
            T("Crédits de taxe sur les intrants (CTI)", "Input tax credits (ITCs)", "Créditos de impuesto soportado (CTI)"))
        Dim net2 As Decimal = 0D
        If estQc Then
            Section(n2)
            net2 = Bloc(200, n2, dec("TVQ_Percue"), dec("TVQ_Payee"), dec("RTI_Ajustement"),
                T("Remboursements de la taxe sur les intrants (RTI)", "Input tax refunds (ITRs)", "Reembolsos de impuesto soportado (RTI)"))
        End If

        ' Le solde de CETTE déclaration (avec la TVP, déclarée à part, il ne comprend que la TPS).
        Dim solde As Decimal = If(estQc, net1 + net2, net1)
        Dim libSolde As String = If(solde > 0D, T("Solde à payer", "Balance to pay", "Saldo a pagar"),
                                 If(solde < 0D, T("Remboursement à demander", "Refund to claim", "Reembolso a solicitar"), T("Solde nul", "Nil balance", "Saldo cero")))
        sb.Append("<tr class=""solde""><td class=""no""></td><td>").Append(H(libSolde)).Append("</td><td class=""mt"">").Append(H(FormatMontant(Math.Abs(solde)))).
           Append("</td><td class=""cp"">").Append(If(solde = 0D, "", Bouton(Brut(Math.Abs(solde))))).Append("</td></tr>")
        sb.Append("</tbody></table>")

        sb.Append("<p class=""dl-note"">").Append(H(
            T("Acomptes déjà versés (ligne 110) et autres crédits ou montants (lignes 111 et suivantes) : l’ERP ne les connaît pas ; inscrivez-les dans Mon dossier s’il y a lieu, le solde change alors.",
              "Instalments already paid (line 110) and other credits or amounts (lines 111 and following): the ERP does not know them; enter them in your online account if applicable, and the balance will change.",
              "Pagos a cuenta ya hechos (línea 110) y otros créditos o montos (líneas 111 y siguientes): el ERP no los conoce; ingréselos en línea si corresponde, y el saldo cambiará.")))
        If estPst Then
            sb.Append(" ").Append(H(String.Format(T("La {0} nette ({1}) ne figure pas sur cette déclaration : elle se déclare et se paie à part, à {2}.",
                "The net {0} ({1}) is not on this return: it is filed and paid separately, to {2}.",
                "El {0} neto ({1}) no figura en esta declaración: se declara y se paga aparte, a {2}."),
                n2, FormatMontant(dec("TVQ_Nette") + dec("RTI_Ajustement")), rt.Organisme(2, lg))))
        End If
        sb.Append("</p>")
        _declLignes.Add(New String() {"", libSolde, FormatMontant(Math.Abs(solde)), "1"})
        _declSolde = solde
        _declOrg = If(estQc, "RQ", "ARC")
        _declFormulaire = formulaire

        ' (T514) La transmission au gouvernement — SIMULATION par courriel en attendant l'autorisation
        Dim tr As DataRow = Nothing
        Dim trs As DataTable = clsTransmissionGouv.Lister(ConnectionString, Company, clsTransmissionGouv.TypeTaxe, "RT:" & RapportId)
        If trs.Rows.Count > 0 Then tr = trs.Rows(0)
        Dim org As String = If(estQc, "Revenu Québec", T("l’ARC", "the CRA", "la ARC"))
        ' Le bloc de la transmission va dans le 1er onglet (litTransmission) : on le découpe ci-dessous.
        Dim posTrans As Integer = sb.Length
        sb.Append("<div class=""dl-trans").Append(If(tr IsNot Nothing, " fait", "")).Append("""><h4>").
           Append(H(T("Transmission au gouvernement", "Filing with the government", "Transmisión al gobierno"))).Append("</h4>")
        If tr IsNot Nothing Then
            sb.Append("<p class=""dl-note"">").Append(H(String.Format(T("Transmise le {0} par {1} (simulation : envoyée par courriel à {2}, rien n’a été transmis à {3}).",
                "Filed on {0} by {1} (simulation: sent by email to {2}; nothing was sent to {3}).",
                "Transmitida el {0} por {1} (simulación: enviada por correo a {2}; nada se transmitió a {3})."),
                CDate(tr("TransmisLe")).ToString("yyyy-MM-dd HH:mm"), If(IsDBNull(tr("TransmisParNom")), "—", Convert.ToString(tr("TransmisParNom"))),
                Convert.ToString(tr("Destinataire")), org))).Append("</p>")
            For Each kv In {New KeyValuePair(Of String, String)(T("Numéro de confirmation", "Confirmation number", "Número de confirmación"), Convert.ToString(tr("NumeroConfirmation"))),
                            New KeyValuePair(Of String, String)(T("Code de paiement", "Payment code", "Código de pago"), Convert.ToString(tr("CodePaiement")))}
                sb.Append("<div class=""ln""><span class=""k"">").Append(H(kv.Key)).Append("</span><span class=""v"">").Append(H(kv.Value)).Append("</span>").Append(Bouton(kv.Value)).Append("</div>")
            Next
        ElseIf fin >= Date.Today Then
            sb.Append("<p class=""dl-note"">").Append(H(String.Format(T("La déclaration pourra être transmise après la fin de la période, le {0}.",
                "The return can be filed once the period ends, on {0}.", "La declaración podrá transmitirse al terminar el período, el {0}."), fin.ToString("yyyy-MM-dd")))).Append("</p>")
        Else
            Dim conf As String = String.Format(T("Transmettre cette déclaration à {0} ? Simulation : elle sera envoyée par courriel à {1}, avec un numéro de confirmation et un code de paiement fictifs. Une déclaration ne se transmet qu’une fois.",
                "File this return with {0}? Simulation: it will be emailed to {1}, with a mock confirmation number and payment code. A return is filed only once.",
                "¿Transmitir esta declaración a {0}? Simulación: se enviará por correo a {1}, con un número de confirmación y un código de pago ficticios. Una declaración se transmite una sola vez."),
                org, clsTransmissionGouv.Adresse(ConnectionString, clsTransmissionGouv.TypeTaxe))
            sb.Append("<p class=""dl-note"">").Append(H(T("Envoie la déclaration (onglet « Votre déclaration, ligne par ligne ») et reçoit un numéro de confirmation et un code de paiement. En attendant l’autorisation du gouvernement, c’est une simulation : la déclaration part par courriel.",
                "Sends the return (""Your return, line by line"" tab) and receives a confirmation number and a payment code. Until the government authorizes it, this is a simulation: the return is sent by email.",
                "Envía la declaración (pestaña «Su declaración, línea por línea») y recibe un número de confirmación y un código de pago. Hasta la autorización del gobierno, es una simulación: la declaración se envía por correo."))).Append("</p>")
            sb.Append("<button type=""button"" class=""dl-btn"" onclick=""").Append(H("dlTransmettre(" & HttpUtility.JavaScriptStringEncode(conf, True) & ")")).Append(""">").
               Append(H(String.Format(T("Transmettre à {0}", "File with {0}", "Transmitir a {0}"), org))).Append("</button>")
        End If
        ' (T517) Remise à zéro pour les tests : annule la transmission (simulation) et la remise
        If tr IsNot Nothing OrElse statut = "PAYE" OrElse statut = "FINALISE" Then
            Dim confR As String = T("Réinitialiser ce rapport pour un test ? La transmission (simulation) est annulée et, s’il est remis, la remise est annulée et son écriture extournée. Vous pourrez ensuite le remettre et le transmettre de nouveau.",
                "Reset this report for a test? The (simulated) filing is cancelled and, if remitted, the remittance is cancelled and its entry reversed. You can then remit and file it again.",
                "¿Restablecer este informe para una prueba? La transmisión (simulación) se anula y, si fue remitido, la remesa se anula y su asiento se revierte. Luego podrá remitirlo y transmitirlo de nuevo.")
            sb.Append("<div class=""dl-reinit-zone""><button type=""button"" class=""dl-reinit"" title=""").Append(H(T("Pour les tests seulement", "For testing only", "Solo para pruebas"))).
               Append(""" onclick=""").Append(H("dlReinit(" & HttpUtility.JavaScriptStringEncode(confR, True) & ")")).Append(""">").
               Append(H(T("Réinitialiser (test)", "Reset (test)", "Restablecer (prueba)"))).Append("</button></div>")
        End If
        sb.Append("</div>")
        _declTrans = sb.ToString(posTrans, sb.Length - posTrans)
        sb.Length = posTrans

        ' Le paiement par la banque en ligne (rapport pas encore remis, solde à payer) : étapes numérotées (T531)
        If statut <> "PAYE" AndAlso solde > 0D Then
            sb.Append(BlocPayerBanque(estQc, solde, debut, fin, tr IsNot Nothing, If(tr Is Nothing OrElse IsDBNull(tr("CodePaiement")), "", Convert.ToString(tr("CodePaiement")).Trim()), T, H, Bouton, Brut))
        ElseIf statut <> "PAYE" AndAlso solde < 0D Then
            sb.Append(BlocProduireRemb(estQc, statut, solde, debut, fin, T, H, Bouton))
        End If
        sb.Append("</div>")
        _declPayer = CommentPayer(estQc, statut, solde, tr, T, H, Bouton, Brut)
        Return sb.ToString()
    End Function

    ''' <summary>
    ''' (T531) « Payer par votre banque en ligne » : le solde à payer en tête et cinq étapes numérotées
    ''' (produire la déclaration, ajouter le bénéficiaire, numéro de dossier, montant, marquer comme remis),
    ''' chaque valeur avec son bouton « Copier » ; l'étape 1 est verte une fois la déclaration transmise.
    ''' </summary>
    Private Function BlocPayerBanque(estQc As Boolean, solde As Decimal, debut As Date, fin As Date, transmise As Boolean, codePaiement As String,
                                     T As Func(Of String, String, String, String), H As Func(Of String, String),
                                     Bouton As Func(Of String, String), Brut As Func(Of Decimal, String)) As String
        Dim ciP = System.Globalization.CultureInfo.GetCultureInfo(PeriodeCulture())
        Dim per As String = debut.ToString("d MMMM yyyy", ciP) & " – " & fin.ToString("d MMMM yyyy", ciP)
        Dim url As String = UrlMonDossier()
        Dim numero As String = LireParametre(If(estQc, "QST_NO", "GST_NO"), "").Trim()
        Dim nomDossier As String = If(estQc, T("Mon dossier pour les entreprises", "My Account for businesses", "Mon dossier para empresas"),
                                             T("Mon dossier d’entreprise de l’ARC", "CRA My Business Account", "Mi cuenta de empresa de la ARC"))
        ' (T534) Le numéro de confirmation de la déclaration, inscrit à l'étape 1 (référence du rapport) ou celui de la transmission
        Dim lr As DataRow = LigneRapport(RapportId)
        Dim noConf As String = If(lr Is Nothing OrElse IsDBNull(lr("Reference")), "", Convert.ToString(lr("Reference")).Trim())
        If noConf = "" Then noConf = RefTransmission(RapportId)
        Dim terminee As Boolean = fin < Date.Today
        Dim Val = Function(v As String, copiable As String, manque As Boolean) "<div class=""pr-val" & If(manque, " manque", "") & """><span>" & H(v) & "</span>" & If(copiable = "", "", Bouton(copiable)) & "</div>"
        Dim sb As New System.Text.StringBuilder("<div class=""pr-boite"">")
        sb.Append("<div class=""pr-tete""><div><h4>").Append(H(T("Payer par votre banque en ligne", "Pay through your online banking", "Pagar en su banca en línea"))).
           Append("</h4><p>").Append(H(T("Période du ", "Period ", "Período del ") & per)).Append("</p></div><div class=""pr-mt du""><span>").
           Append(H(T("Solde à payer", "Balance owing", "Saldo a pagar"))).Append("</span><b>").Append(H(FormatMontant(solde))).Append("</b></div></div><ol class=""pr-etapes"">")
        Dim Etape = Sub(fait As Boolean, titre As String, corps As String)
                        sb.Append("<li").Append(If(fait, " class=""fait""", "")).Append("><span class=""pr-n""></span><div><b>").Append(H(titre)).Append("</b>").Append(corps).Append("</div></li>")
                    End Sub
        ' 1. Produire la déclaration
        Dim c1 As New System.Text.StringBuilder("<p>")
        c1.Append(H(If(transmise, T("La déclaration est transmise.", "The return is filed.", "La declaración está transmitida."),
                       T("Dans ", "In ", "En ") & nomDossier & T(", recopiez les montants du tableau ci-dessus, transmettez la déclaration, puis inscrivez ici le numéro de confirmation.",
                                                                ", enter the amounts from the table above, submit the return, then enter the confirmation number here.",
                                                                ", copie los montos de la tabla de arriba, transmita la declaración y luego ingrese aquí el número de confirmación.")))).Append("</p>")
        If url <> "" AndAlso Not transmise Then c1.Append("<a class=""pr-lien"" href=""").Append(H(url)).Append(""" target=""_blank"" rel=""noopener noreferrer"">").Append(H(L("lienMonDossier"))).Append(" ↗</a>")
        If terminee AndAlso Not transmise Then
            c1.Append("<div class=""pr-conf""><label for=""prNoConf"">").Append(H(T("Numéro de confirmation", "Confirmation number", "Número de confirmación"))).Append("</label>").
               Append("<input type=""text"" id=""prNoConf"" maxlength=""100"" autocomplete=""off"" value=""").Append(H(noConf)).Append(""" placeholder=""").Append(H(T("ex. : 1234567890", "e.g. 1234567890", "p. ej.: 1234567890"))).Append(""">").
               Append("<button type=""button"" class=""pr-b sec"" onclick=""prConfirmation(false)"">").Append(H(T("Enregistrer le numéro", "Save the number", "Guardar el número"))).Append("</button></div>")
        End If
        If noConf <> "" Then c1.Append("<p class=""pr-ok"">✓ ").Append(H(T("Déclaration transmise · confirmation ", "Return filed · confirmation ", "Declaración transmitida · confirmación ") & noConf)).Append(" ").Append(Bouton(noConf)).Append("</p>")
        If codePaiement <> "" Then c1.Append("<p class=""pr-ok"">✓ ").Append(H(T("Code de paiement ", "Payment code ", "Código de pago ") & codePaiement)).Append(" ").Append(Bouton(codePaiement)).Append("</p>")
        Etape(transmise OrElse noConf <> "", T("Produisez la déclaration", "File the return", "Presente la declaración"), c1.ToString())
        ' 2. Bénéficiaire
        Etape(False, T("Ajoutez le bénéficiaire dans votre banque", "Add the payee in your bank", "Agregue el beneficiario en su banco"),
              "<p>" & H(T("Une seule fois : cherchez-le dans la liste des fournisseurs de votre banque (le nom exact varie).", "Only once: look for it in your bank’s payee list (the exact name varies).", "Solo una vez: búsquelo en la lista de beneficiarios de su banco (el nombre exacto varía).")) & "</p>" &
              Val(If(estQc, T("Revenu Québec – TPS/TVQ", "Revenu Québec – GST/QST", "Revenu Québec – TPS/TVQ"), T("ARC – TPS/TVH, paiement", "CRA – GST/HST payment", "ARC – TPS/TVH, pago")), "", False))
        ' 3. Numéro de compte du bénéficiaire
        Etape(False, If(estQc, T("Inscrivez votre numéro de dossier TVQ", "Enter your QST file number", "Ingrese su número de expediente TVQ"),
                               T("Inscrivez votre numéro d’entreprise (TPS/TVH)", "Enter your business number (GST/HST)", "Ingrese su número de empresa (TPS/TVH)")),
              "<p>" & H(T("C’est le numéro de compte du bénéficiaire dans votre banque.", "It is the payee account number in your bank.", "Es el número de cuenta del beneficiario en su banco.")) & "</p>" &
              If(numero = "", Val(T("Absent : inscrivez-le dans Paramètres", "Missing: enter it in Settings", "Falta: ingréselo en Parámetros"), "", True), Val(numero, numero, False)))
        ' 4. Montant
        Etape(False, T("Payez le montant", "Pay the amount", "Pague el monto"),
              "<p>" & H(T("Avant la date limite, pour éviter les intérêts et la pénalité.", "Before the due date, to avoid interest and penalty.", "Antes de la fecha límite, para evitar intereses y penalidad.")) & "</p>" &
              Val(FormatMontant(solde), Brut(solde), False) &
              If(url = "", "", "<p>" & H(T("Vous pouvez aussi payer en ligne dans ", "You can also pay online in ", "También puede pagar en línea en ")) & "<a href=""" & H(url) & """ target=""_blank"" rel=""noopener noreferrer"">" & H(nomDossier) & "</a>.</p>"))
        ' 5. Marquer comme remis
        Etape(False, T("Marquez comme remis", "Mark as remitted", "Marque como remitido"),
              "<p>" & H(T("Après le paiement, cliquez « Marquer comme remis » (ou « Confirmer la remise » si le relevé bancaire a détecté le retrait) : l’ERP enregistre la remise dans votre comptabilité. Le numéro de confirmation de la déclaration y est proposé comme référence ; remplacez-le au besoin par celui du paiement de la banque.",
                          "After paying, click ""Mark as remitted"" (or confirm the remittance if the bank statement found the withdrawal): the ERP records the remittance in your books. The return confirmation number is offered as the reference; replace it with the bank payment one if needed.",
                          "Después de pagar, haga clic en «Marcar como remitido» (o confirme la remesa si el estado de cuenta detectó el retiro): el ERP registra la remesa en su contabilidad. El número de confirmación de la declaración se propone como referencia; reemplácelo por el del pago del banco si es necesario.")) & "</p>")
        Return sb.Append("</ol></div>").ToString()
    End Function

    ''' <summary>
    ''' (T530) « Produire la déclaration et obtenir le remboursement » : cinq étapes numérotées (faites en vert
    ''' une fois la déclaration produite), le numéro de confirmation de Mon dossier saisi à l'étape 3 (gardé
    ''' dans la référence du rapport : s0994 à la production, s1159 ensuite ; repris à la réception).
    ''' </summary>
    Private Function BlocProduireRemb(estQc As Boolean, statut As String, solde As Decimal, debut As Date, fin As Date,
                                      T As Func(Of String, String, String, String), H As Func(Of String, String),
                                      Bouton As Func(Of String, String)) As String
        Dim ciP = System.Globalization.CultureInfo.GetCultureInfo(PeriodeCulture())
        Dim per As String = debut.ToString("d MMMM yyyy", ciP) & " – " & fin.ToString("d MMMM yyyy", ciP)
        Dim url As String = UrlMonDossier()
        Dim produite As Boolean = (statut = "FINALISE")
        Dim terminee As Boolean = fin < Date.Today
        Dim lr As DataRow = LigneRapport(RapportId)
        Dim noConf As String = If(lr Is Nothing OrElse IsDBNull(lr("Reference")), "", Convert.ToString(lr("Reference")))
        If noConf = "" AndAlso Not produite Then noConf = RefTransmission(RapportId)
        Dim nomDossier As String = If(estQc, T("Mon dossier pour les entreprises", "My Account for businesses", "Mon dossier para empresas"),
                                             T("Mon dossier d’entreprise de l’ARC", "CRA My Business Account", "Mi cuenta de empresa de la ARC"))

        Dim sb As New System.Text.StringBuilder("<div class=""pr-boite"">")
        sb.Append("<div class=""pr-tete""><div><h4>").Append(H(T("Produire la déclaration et obtenir le remboursement", "File the return and get the refund", "Presentar la declaración y obtener el reembolso"))).
           Append("</h4><p>").Append(H(T("Période du ", "Period ", "Período del ") & per)).Append("</p></div><div class=""pr-mt""><span>").
           Append(H(T("Remboursement attendu", "Expected refund", "Reembolso esperado"))).Append("</span><b>").Append(H(FormatMontant(-solde))).Append("</b></div></div><ol class=""pr-etapes"">")
        Dim Etape = Sub(fait As Boolean, titre As String, corps As String)
                        sb.Append("<li").Append(If(fait, " class=""fait""", "")).Append("><span class=""pr-n""></span><div><b>").Append(H(titre)).Append("</b>").Append(corps).Append("</div></li>")
                    End Sub
        ' 1. Ouvrir Mon dossier
        Etape(produite, T("Ouvrez ", "Open ", "Abra ") & nomDossier,
              "<p>" & H(If(estQc, T("Dans la section TPS/TVQ, choisissez « Produire une déclaration » pour cette période.", "In the GST/QST section, choose ""File a return"" for this period.", "En la sección TPS/TVQ, elija «Presentar una declaración» para este período."),
                               T("Dans TPS/TVH, choisissez « Produire une déclaration » pour cette période.", "Under GST/HST, choose ""File a return"" for this period.", "En TPS/TVH, elija «Presentar una declaración» para este período."))) & "</p>" &
              If(url = "", "", "<a class=""pr-lien"" href=""" & H(url) & """ target=""_blank"" rel=""noopener noreferrer"">" & H(L("lienMonDossier")) & " ↗</a>"))
        ' 2. Recopier les montants
        Etape(produite, T("Recopiez les montants", "Enter the amounts", "Copie los montos"),
              "<p>" & H(String.Format(T("Ligne par ligne, depuis le tableau ci-dessus (boutons « Copier »). Le solde calculé en ligne doit être un remboursement de {0}.",
                                        "Line by line, from the table above (""Copy"" buttons). The balance calculated online must be a refund of {0}.",
                                        "Línea por línea, desde la tabla de arriba (botones «Copiar»). El saldo calculado en línea debe ser un reembolso de {0}."), FormatMontant(-solde))) & "</p>")
        ' 3. Transmettre et inscrire le numéro de confirmation
        Dim c3 As New System.Text.StringBuilder("<p>")
        c3.Append(H(T("Transmettez la déclaration (il n’y a rien à payer), puis inscrivez ici le numéro de confirmation affiché par Mon dossier.",
                      "Submit the return (there is nothing to pay), then enter here the confirmation number shown by your online account.",
                      "Transmita la declaración (no hay nada que pagar) y luego ingrese aquí el número de confirmación que muestra su cuenta en línea."))).Append("</p>")
        If produite OrElse terminee Then
            c3.Append("<div class=""pr-conf""><label for=""prNoConf"">").Append(H(T("Numéro de confirmation", "Confirmation number", "Número de confirmación"))).Append("</label>").
               Append("<input type=""text"" id=""prNoConf"" maxlength=""100"" autocomplete=""off"" value=""").Append(H(noConf)).Append(""" placeholder=""").Append(H(T("ex. : 1234567890", "e.g. 1234567890", "p. ej.: 1234567890"))).Append(""">")
            If produite Then
                c3.Append("<button type=""button"" class=""pr-b sec"" onclick=""prConfirmation(false)"">").Append(H(T("Enregistrer le numéro", "Save the number", "Guardar el número"))).Append("</button>")
            Else
                c3.Append("<button type=""button"" class=""pr-b"" onclick=""").Append(H("prConfirmation(true, " & System.Web.HttpUtility.JavaScriptStringEncode(String.Format(L("confProduiteRemb"), FormatMontant(-solde)), True) & ")")).Append(""">").
                   Append(H(T("Marquer comme produite", "Mark as filed", "Marcar como presentada"))).Append("</button>")
            End If
            c3.Append("</div>")
            If produite AndAlso noConf <> "" Then c3.Append("<p class=""pr-ok"">✓ ").Append(H(T("Déclaration produite · confirmation ", "Return filed · confirmation ", "Declaración presentada · confirmación ") & noConf)).Append(" ").Append(Bouton(noConf)).Append("</p>")
            If produite AndAlso noConf = "" Then c3.Append("<p class=""pr-ok"">✓ ").Append(H(T("Déclaration produite. Ajoutez le numéro de confirmation pour vos dossiers.", "Return filed. Add the confirmation number for your records.", "Declaración presentada. Agregue el número de confirmación para sus registros."))).Append("</p>")
        Else
            c3.Append("<p class=""pr-attente"">").Append(H(T("Disponible après la fin de la période.", "Available after the period ends.", "Disponible después del fin del período."))).Append("</p>")
        End If
        Etape(produite, T("Transmettez et notez la confirmation", "Submit and note the confirmation", "Transmita y anote la confirmación"), c3.ToString())
        ' 4. Recevoir le remboursement
        Etape(False, T("Recevez le remboursement", "Receive the refund", "Reciba el reembolso"),
              "<p>" & H(T("Par dépôt direct si votre compte bancaire est inscrit dans Mon dossier (sinon par chèque), habituellement quelques semaines plus tard.",
                          "By direct deposit if your bank account is registered in your online account (otherwise by cheque), usually a few weeks later.",
                          "Por depósito directo si su cuenta bancaria está inscrita en su cuenta en línea (si no, por cheque), normalmente unas semanas después.")) & "</p>")
        ' 5. Confirmer la réception
        Etape(False, T("Confirmez la réception", "Confirm the receipt", "Confirme la recepción"),
              "<p>" & H(T("Cliquez « Marquer le remboursement reçu » (ou « Confirmer la réception avec ce dépôt » si le relevé bancaire l’a détecté). Le numéro de confirmation est repris comme référence.",
                          "Click ""Mark the refund as received"" (or ""Confirm the receipt with this deposit"" if the bank statement found it). The confirmation number is used as the reference.",
                          "Haga clic en «Marcar el reembolso como recibido» (o «Confirmar la recepción con este depósito» si el estado de cuenta lo detectó). El número de confirmación se usa como referencia.")) & "</p>")
        Return sb.Append("</ol></div>").ToString()
    End Function

    ''' <summary>(T530) Étape 3 : « Marquer comme produite » avec le numéro de confirmation (s0994), ou le numéro corrigé (s1159).</summary>
    Protected Sub btnConfirmation_Click(sender As Object, e As EventArgs) Handles btnConfirmation.Click
        Dim noConf As String = If(hfNoConfirmation.Value, "").Trim()
        hfNoConfirmation.Value = ""
        If noConf.Length > 100 Then noConf = noConf.Substring(0, 100)
        If RapportId = 0 Then
            ShowStatus("warning", L("msgAucunRapport"))
            Return
        End If
        Try
            ' Rien à remettre (remboursement ou solde nul) : la production ; à payer (T534) ou déjà produite : le numéro seul
            Dim tot As Decimal? = TotalRapport(RapportId)
            Dim produire As Boolean = (StatutRapport(RapportId) = "BROUILLON" AndAlso tot.HasValue AndAlso tot.Value <= 0D)
            Using cn As New SqlConnection(ConnectionString)
                Using cmd As New SqlCommand(If(produire, "dbo.s0994MarquerRapportTaxeProduit", "dbo.s1159SetReferenceRapportTaxe"), cn)
                    cmd.CommandType = CommandType.StoredProcedure
                    cmd.Parameters.AddWithValue("@CompanyGUID", Company)
                    cmd.Parameters.AddWithValue("@RapportId", RapportId)
                    cmd.Parameters.AddWithValue("@Reference", If(noConf = "", CObj(DBNull.Value), noConf))
                    If produire Then cmd.Parameters.AddWithValue("@UserId", UserId)
                    cn.Open()
                    cmd.ExecuteNonQuery()
                End Using
            End Using
            ShowStatus("success", If(produire, L("msgProduiteOk"), Choose3(CurrentLang, "Numéro de confirmation enregistré.", "Confirmation number saved.", "Número de confirmación guardado.")))
            ChargerRapport()
            ListeParentAJour()
        Catch ex As Exception
            ShowStatus("danger", ex.Message)
        End Try
    End Sub

    ''' <summary>Le 4e onglet « Comment payer » : les façons de payer Revenu Québec ou l'ARC, le montant,
    ''' le numéro de dossier et le code de paiement reçu à la transmission, puis « Marquer comme remis ».</summary>
    Private Function CommentPayer(estQc As Boolean, statut As String, solde As Decimal, tr As DataRow,
                                  T As Func(Of String, String, String, String), H As Func(Of String, String),
                                  Bouton As Func(Of String, String), Brut As Func(Of Decimal, String)) As String
        Dim sb As New StringBuilder("<div class=""tax-card cp"">")
        sb.Append("<h3>").Append(H(T("Comment payer", "How to pay", "Cómo pagar"))).Append("</h3>")
        If statut = "PAYE" AndAlso solde < 0D Then
            sb.Append("<p class=""cp-etat ok"">").Append(H(T("Le remboursement de ce rapport est reçu : il n’y a rien à payer.", "The refund of this report has been received: there is nothing to pay.", "El reembolso de este informe ya se recibió: no hay nada que pagar."))).Append("</p>")
        ElseIf statut = "PAYE" Then
            sb.Append("<p class=""cp-etat ok"">").Append(H(T("Ce rapport est déjà remis : il n’y a rien à payer.", "This report is already remitted: there is nothing to pay.", "Este informe ya está remitido: no hay nada que pagar."))).Append("</p>")
        ElseIf solde < 0D Then
            ' (T525) Remboursement : rien à payer ; sa réception se confirme ici
            sb.Append("<p class=""cp-etat ok"">").Append(H(T("Rien à payer pour cette période : un remboursement de " & FormatMontant(-solde) & " est à recevoir. Quand le dépôt arrive dans votre compte bancaire, cliquez « Marquer le remboursement reçu » (ou « Confirmer la réception avec ce dépôt » si le relevé bancaire l’a détecté).",
                "Nothing to pay for this period: a refund of " & FormatMontant(-solde) & " is to be received. When the deposit reaches your bank account, click ""Mark the refund as received"" (or ""Confirm the receipt with this deposit"" if the bank statement found it).",
                "Nada que pagar en este período: hay un reembolso de " & FormatMontant(-solde) & " por recibir. Cuando el depósito llegue a su cuenta bancaria, haga clic en «Marcar el reembolso como recibido» (o «Confirmar la recepción con este depósito» si el estado de cuenta lo detectó)."))).Append("</p>")
        ElseIf solde <= 0D Then
            sb.Append("<p class=""cp-etat ok"">").Append(H(T("Rien à payer pour cette période (solde nul ou remboursement).", "Nothing to pay for this period (zero balance or refund).", "Nada que pagar en este período (saldo nulo o reembolso)."))).Append("</p>")
        End If

        ' Les renseignements à avoir sous la main
        Dim numero As String = LireParametre(If(estQc, "QST_NO", "GST_NO"), "").Trim()
        sb.Append("<div class=""dl-paie""><h4>").Append(H(T("Ce qu’il vous faut", "What you need", "Lo que necesita"))).Append("</h4>")
        Dim Ln = Sub(k As String, v As String, copiable As String)
                     sb.Append("<div class=""ln""><span class=""k"">").Append(H(k)).Append("</span><span class=""v").Append(If(copiable = "" AndAlso v.StartsWith("—"), " manque", "")).Append(""">").
                        Append(H(v)).Append("</span>").Append(If(copiable = "", "", Bouton(copiable))).Append("</div>")
                 End Sub
        If statut <> "PAYE" AndAlso solde > 0D Then Ln(T("Montant à payer", "Amount to pay", "Monto a pagar"), FormatMontant(solde), Brut(solde))
        Ln(If(estQc, T("Numéro de dossier TVQ", "QST file number", "Número de expediente TVQ"), T("Numéro d’entreprise (TPS/TVH)", "Business number (GST/HST)", "Número de empresa (TPS/TVH)")),
           If(numero = "", T("— absent : inscrivez-le dans Paramètres", "— missing: enter it in Settings", "— falta: ingréselo en Parámetros"), numero), numero)
        If tr IsNot Nothing Then
            Ln(T("Numéro de confirmation", "Confirmation number", "Número de confirmación"), Convert.ToString(tr("NumeroConfirmation")), Convert.ToString(tr("NumeroConfirmation")))
            Ln(T("Code de paiement", "Payment code", "Código de pago"), Convert.ToString(tr("CodePaiement")), Convert.ToString(tr("CodePaiement")))
        End If
        sb.Append("</div>")

        ' Les façons de payer
        Dim url As String = UrlMonDossier()
        Dim lien As String = If(url = "", "", " <a href=""" & H(url) & """ target=""_blank"" rel=""noopener"">" & H(L("lienMonDossier")) & "</a>")
        Dim Facon = Sub(no As Integer, titre As String, texte As String, extra As String)
                        sb.Append("<div class=""cp-facon""><span class=""cp-no"">").Append(no).Append("</span><div><b>").Append(H(titre)).Append("</b><p>").Append(H(texte)).Append(extra).Append("</p></div></div>")
                    End Sub
        sb.Append("<h4 class=""cp-titre"">").Append(H(T("Les façons de payer", "Ways to pay", "Formas de pagar"))).Append("</h4>")
        If estQc Then
            Facon(1, T("Par votre banque en ligne", "Through your online banking", "Por su banca en línea"),
                  T("Ajoutez le fournisseur « Revenu Québec – TPS/TVQ » (le nom exact varie selon la banque). Comme numéro de compte, entrez votre numéro de dossier TVQ, puis payez le montant. Le plus simple et le plus courant.",
                    "Add the payee ""Revenu Québec – TPS/TVQ"" (the exact name varies by bank). As the account number, enter your QST file number, then pay the amount. The simplest and most common way.",
                    "Agregue el beneficiario «Revenu Québec – TPS/TVQ» (el nombre exacto varía según el banco). Como número de cuenta, ingrese su número de expediente TVQ y pague el monto. La forma más simple y común."), "")
            Facon(2, T("Dans Mon dossier pour les entreprises", "In My Account for businesses", "En Mon dossier para empresas"),
                  T("Payez en ligne ou autorisez un prélèvement sur votre compte bancaire à la date de votre choix.",
                    "Pay online or authorize a pre-authorized debit from your bank account on the date you choose.",
                    "Pague en línea o autorice un débito preautorizado de su cuenta bancaria en la fecha que elija."), lien)
            Facon(3, T("Au comptoir de votre institution financière", "At your financial institution’s counter", "En la ventanilla de su institución financiera"),
                  T("Avec le bordereau de paiement de Revenu Québec.", "With the Revenu Québec remittance slip.", "Con el comprobante de pago de Revenu Québec."), "")
            Facon(4, T("Par chèque", "By cheque", "Con cheque"),
                  T("À l’ordre du ministre du Revenu du Québec, envoyé avec le bordereau de paiement. Prévoyez le délai de la poste.",
                    "Payable to the Ministre du Revenu du Québec, mailed with the remittance slip. Allow for mail delays.",
                    "A la orden del Ministre du Revenu du Québec, enviado con el comprobante de pago. Prevea el plazo del correo."), "")
        Else
            Facon(1, T("Par votre banque en ligne", "Through your online banking", "Por su banca en línea"),
                  T("Ajoutez le fournisseur « ARC – TPS/TVH, paiement » (le nom exact varie selon la banque). Comme numéro de compte, entrez votre numéro d’entreprise (RT), puis payez le montant. Le plus simple et le plus courant.",
                    "Add the payee ""CRA – GST/HST payment"" (the exact name varies by bank). As the account number, enter your business number (RT), then pay the amount. The simplest and most common way.",
                    "Agregue el beneficiario «ARC – TPS/TVH, pago» (el nombre exacto varía según el banco). Como número de cuenta, ingrese su número de empresa (RT) y pague el monto. La forma más simple y común."), "")
            Facon(2, T("Dans Mon dossier d’entreprise de l’ARC", "In CRA My Business Account", "En Mon dossier d’entreprise de la ARC"),
                  T("Payez avec Mon paiement (Interac en ligne ou carte de débit) ou autorisez un débit préautorisé.",
                    "Pay with My Payment (Interac Online or debit card) or set up a pre-authorized debit.",
                    "Pague con Mon paiement (Interac en línea o tarjeta de débito) o autorice un débito preautorizado."), lien)
            Facon(3, T("Au comptoir de votre institution financière", "At your financial institution’s counter", "En la ventanilla de su institución financiera"),
                  T("Avec le bordereau de versement de l’ARC.", "With the CRA remittance voucher.", "Con el comprobante de pago de la ARC."), "")
            Facon(4, T("Par chèque", "By cheque", "Con cheque"),
                  T("À l’ordre du Receveur général du Canada, envoyé avec le bordereau de versement. Prévoyez le délai de la poste.",
                    "Payable to the Receiver General for Canada, mailed with the remittance voucher. Allow for mail delays.",
                    "A la orden del Receveur général du Canada, enviado con el comprobante. Prevea el plazo del correo."), "")
        End If
        Facon(5, T("Par carte de crédit", "By credit card", "Con tarjeta de crédito"),
              T("Possible seulement par un service tiers accepté par le gouvernement (ex. PaySimply, Plastiq). Des frais d’environ 2,5 % s’ajoutent au montant, et le paiement n’est pas immédiat : il prend quelques jours ouvrables à parvenir au gouvernement, payez donc avant l’échéance.",
                "Only through a third-party service accepted by the government (e.g. PaySimply, Plastiq). Fees of about 2.5% are added to the amount, and the payment is not immediate: it takes a few business days to reach the government, so pay before the due date.",
                "Solo mediante un servicio de terceros aceptado por el gobierno (p. ej. PaySimply, Plastiq). Se añaden cargos de aproximadamente 2,5 % al monto, y el pago no es inmediato: tarda algunos días hábiles en llegar al gobierno, así que pague antes del vencimiento."), "")

        sb.Append("<p class=""dl-note"">").Append(H(T("Payez quelques jours avant l’échéance : un paiement par la banque peut prendre de 1 à 3 jours ouvrables. Un paiement en retard entraîne des intérêts et des pénalités.",
            "Pay a few days before the due date: a bank payment can take 1 to 3 business days. A late payment brings interest and penalties.",
            "Pague unos días antes del vencimiento: un pago bancario puede tardar de 1 a 3 días hábiles. Un pago atrasado genera intereses y multas."))).Append("</p>")
        sb.Append("<div class=""dl-paie""><h4>").Append(H(T("Une fois payé", "Once paid", "Una vez pagado"))).Append("</h4><p class=""cp-p"">").
           Append(H(T("Cliquez « Marquer comme remis », puis entrez la date et la référence du paiement (numéro de confirmation de la banque, par exemple). L’ERP enregistre la remise dans votre comptabilité et le rapport passe à « Remis ».",
                      "Click ""Mark as remitted"", then enter the payment date and reference (the bank’s confirmation number, for example). The ERP records the remittance in your books and the report becomes ""Remitted"".",
                      "Haga clic en «Marcar como remitido» e ingrese la fecha y la referencia del pago (el número de confirmación del banco, por ejemplo). El ERP registra la remesa en su contabilidad y el informe pasa a «Remitido»."))).Append("</p></div>")
        Return sb.Append("</div>").ToString()
    End Function

    ''' <summary>(T522) Retire les liens du relevé bancaire vers l'écriture de remise du rapport (s1147).</summary>
    Private Sub DelierReleve(id As Integer)
        Try
            Dim p As New Collection
            p.Add(New SqlParameter("@CompanyGUID", Company))
            p.Add(New SqlParameter("@RapportId", id))
            ExecuteSQLds("s1147DelierReleveRemiseTaxe", p)
        Catch
        End Try
    End Sub

    ''' <summary>
    ''' (T522) « Paiement détecté » : une sortie du relevé bancaire (Plaid) vers Revenu Québec ou l'ARC,
    ''' du montant du rapport, après la fin de la période et pas encore rapprochée (s1145). Un bouton
    ''' ouvre la boîte « Confirmer la remise » avec la date et la référence du relevé.
    ''' </summary>
    Private Function BlocPaiementDetecte(statut As String) As String
        ' (T525) En remboursement (solde négatif) : le DÉPÔT du remboursement, même si la déclaration est produite.
        Dim remb As Boolean = (_declSolde < 0D)
        If statut = "PAYE" OrElse (statut = "FINALISE" AndAlso Not remb) OrElse _declSolde = 0D OrElse _declOrg = "" Then Return ""
        Dim t As DataTable = Nothing
        Try
            Dim p As New Collection
            p.Add(New SqlParameter("@CompanyGUID", Company))
            p.Add(New SqlParameter("@Organisme", _declOrg))
            p.Add(New SqlParameter("@Montant", _declSolde))
            p.Add(New SqlParameter("@Depuis", _declFin))
            Dim ds As DataSet = ExecuteSQLds("s1145ListRetraitsGouvReleve", p)
            If ds IsNot Nothing AndAlso ds.Tables.Count > 0 Then t = ds.Tables(0)
        Catch
        End Try
        If t Is Nothing OrElse t.Rows.Count = 0 Then Return ""
        Dim r As DataRow = t.Rows(0)
        Dim H = Function(s As String) Server.HtmlEncode(s)
        Dim T3 = Function(fr As String, en As String, es As String) Choose3(CurrentLang, fr, en, es)
        Dim dt As String = CDate(r("DateMouvement")).ToString("yyyy-MM-dd")
        Dim desc As String = Convert.ToString(r("Description"))
        Dim refRel As String = Convert.ToString(r("Reference")).Trim()
        Dim refProp As String = If(refRel <> "" AndAlso Not refRel.StartsWith("SIM-"), refRel, desc)
        If refProp.Length > 60 Then refProp = refProp.Substring(0, 60)
        Dim js As String = "rtPaiementDetecte(" & Convert.ToInt32(r("Id")) & ", " & HttpUtility.JavaScriptStringEncode(dt, True) & ", " & HttpUtility.JavaScriptStringEncode(refProp, True) & ")"
        Dim sb As New StringBuilder("<div class=""dl-detect""><h4>")
        If remb Then
            sb.Append(H(T3("Remboursement détecté dans votre relevé bancaire", "Refund found in your bank statement", "Reembolso detectado en su estado de cuenta"))).Append("</h4>")
            sb.Append("<div class=""ln""><span class=""k"">").Append(H(dt)).Append("</span><span class=""v"">").Append(H(desc)).Append("</span><b>").Append(H(FormatMontant(Math.Abs(Convert.ToDecimal(r("Montant")))))).Append("</b></div>")
            sb.Append("<p class=""dl-note"">").Append(H(T3("Ce dépôt correspond au remboursement de ce rapport. Confirmez la réception : l’ERP passe l’écriture de réception à la date du dépôt et rapproche la ligne du relevé.",
                "This deposit matches the refund of this report. Confirm the receipt: the ERP posts the receipt entry on the deposit date and reconciles the statement line.",
                "Este depósito corresponde al reembolso de este informe. Confirme la recepción: el ERP registra el asiento de recepción en la fecha del depósito y concilia la línea del estado de cuenta."))).Append("</p>")
            sb.Append("<button type=""button"" class=""dl-detect-b"" onclick=""").Append(H(js)).Append(""">").
               Append(H(T3("Confirmer la réception avec ce dépôt", "Confirm the receipt with this deposit", "Confirmar la recepción con este depósito"))).Append("</button></div>")
            Return sb.ToString()
        End If
        sb.Append(H(T3("Paiement détecté dans votre relevé bancaire", "Payment found in your bank statement", "Pago detectado en su estado de cuenta"))).Append("</h4>")
        sb.Append("<div class=""ln""><span class=""k"">").Append(H(dt)).Append("</span><span class=""v"">").Append(H(desc)).Append("</span><b>").Append(H(FormatMontant(Convert.ToDecimal(r("Montant"))))).Append("</b></div>")
        sb.Append("<p class=""dl-note"">").Append(H(T3("Ce retrait correspond au montant de ce rapport. Confirmez la remise : l’ERP passe l’écriture de remise à la date du retrait et rapproche la ligne du relevé.",
            "This withdrawal matches the amount of this report. Confirm the remittance: the ERP posts the remittance entry on the withdrawal date and reconciles the statement line.",
            "Este retiro corresponde al monto de este informe. Confirme la remesa: el ERP registra el asiento de remesa en la fecha del retiro y concilia la línea del estado de cuenta."))).Append("</p>")
        sb.Append("<button type=""button"" class=""dl-detect-b"" onclick=""").Append(H(js)).Append(""">").
           Append(H(T3("Confirmer la remise avec ce paiement", "Confirm the remittance with this payment", "Confirmar la remesa con este pago"))).Append("</button></div>")
        Return sb.ToString()
    End Function

    ''' <summary>La déclaration de ce rapport est-elle transmise (et pas annulée) ?</summary>
    Private Function EstTransmis(id As Integer) As Boolean
        If id = 0 Then Return False
        Return clsTransmissionGouv.Lister(ConnectionString, Company, clsTransmissionGouv.TypeTaxe, "RT:" & id).Rows.Count > 0
    End Function

    Private Function UrlMonDossier() As String
        Dim cle As String = If(RegimeTaxe().Regime = "QC", If(CurrentLang = "en", "URL_RQ_DOSSIER_EN", "URL_RQ_DOSSIER_FR"), If(CurrentLang = "en", "URL_ARC_DOSSIER_EN", "URL_ARC_DOSSIER_FR"))   ' (T503) hors Québec : ARC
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
        Return TotalRapport(id).HasValue
    End Function

    ''' <summary>(T525) Le total à remettre d'un rapport de la compagnie (négatif = remboursement) ; Nothing s'il n'est pas à elle.</summary>
    Private Function TotalRapport(id As Integer) As Decimal?
        Dim r As DataRow = LigneRapport(id)
        If r Is Nothing Then Return Nothing
        Return If(IsDBNull(r("TotalARemettre")), 0D, Convert.ToDecimal(r("TotalARemettre")))
    End Function

    ''' <summary>(T525) Le statut d'un rapport de la compagnie (« » s'il n'est pas à elle).</summary>
    Private Function StatutRapport(id As Integer) As String
        Dim r As DataRow = LigneRapport(id)
        Return If(r Is Nothing, "", Convert.ToString(r("Statut")))
    End Function

    ''' <summary>La ligne d'un rapport de la compagnie de session (s1116, sans bornes) ; Nothing s'il n'est pas à elle.</summary>
    Private Function LigneRapport(id As Integer) As DataRow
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
                        If Convert.ToInt32(r("Id")) = id Then Return r
                    Next
                End Using
            End Using
        Catch
        End Try
        Return Nothing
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
            ListeParentAJour()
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
        ' Statut affiché « Transmis » : brouillon dont la déclaration est transmise (T514), pas encore remis
        If statut = "BROUILLON" AndAlso EstTransmis(RapportId) Then
            pillClass = "transmis" : statut = "TRANSMIS"
        End If
        Select Case statut
            Case "TRANSMIS" : pillText = L("pillTransmis")
            Case "BROUILLON" : pillText = L("pillBrouillon")
            Case "FINALISE" : pillText = L("pillFinalise")
            Case "PAYE" : pillText = L(If(Convert.ToDecimal(r("TotalARemettre")) < 0D, "pillRembourse", "pillRemis"))   ' (T525)
            Case Else : pillText = statut
        End Select
        litStatutPill.Text = "<span class='status-pill " & pillClass & "'" & If(pillClass = "transmis", " title=""" & Server.HtmlEncode(L("pillTransmisTitre")) & """", "") & ">" & pillText & "</span>"

        ' Bloc paiement (si remis)
        If statut = "PAYE" AndAlso Not Convert.IsDBNull(r("PayerLe")) Then
            pnlPaye.Visible = True
            SetLiteral(Me, "litRemiseFaiteLbl", L(If(Convert.ToDecimal(r("TotalARemettre")) < 0D, "rembRecu", "remiseFaite")))   ' (T525)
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
        ' (T513) La déclaration ligne par ligne, à recopier dans Mon dossier, et le paiement
        litDeclaration.Text = Declaration(r, debut, fin, statut)
        litTransmission.Text = BlocPaiementDetecte(statut) & _declTrans
        litPayer.Text = _declPayer
        Dim terminee As Boolean = fin < Date.Today
        btnProduite.Visible = (statut = "BROUILLON" AndAlso total <= 0D AndAlso terminee)
        btnProduite.Text = L("btnProduite")
        btnProduite.CommandArgument = If(total < 0D, String.Format(L("confProduiteRemb"), FormatMontant(-total)), L("confProduiteNul"))
        ' (T525) En remboursement, période terminée, pas encore reçu : « Marquer le remboursement reçu »
        ' (même boîte que la remise, libellés de réception ; s1150 côté serveur).
        If total < 0D Then
            btnRemettre.Text = L("btnRecuRemb")
            btnRemettre.Visible = (statut <> "PAYE" AndAlso terminee)
            btnRemettre.Enabled = btnRemettre.Visible
        End If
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
            litSansDetail.Text = ""
            SetLiteral(Me, "litDetailNote", NoteDetail(statut, r, detail))
        Else
            phDetail.Visible = False
            litSansDetail.Text = "<div class=""tax-card""><p class=""rt-vide"">" & Server.HtmlEncode(Choose3(CurrentLang,
                "Aucune écriture n’entre dans le calcul de cette période.", "No entry is included in this period’s calculation.",
                "Ningún asiento entra en el cálculo de este período.")) & "</p></div>"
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
        AfficherListeRapports(dt)
        ' (T528) Sous la liste : les dépôts non reliés et les remboursements reçus
        litListe.Text &= CartesRemboursements()
    End Sub

    Private Sub AfficherListeRapports(dt As DataTable)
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
        ' Les rapports dont la déclaration est transmise (T514) : statut affiché « Transmis » tant qu'ils ne sont pas remis
        Dim transmis As New HashSet(Of String)
        For Each t As DataRow In clsTransmissionGouv.Lister(ConnectionString, Company, clsTransmissionGouv.TypeTaxe).Rows
            transmis.Add(Convert.ToString(t("Cle")))
        Next
        For Each r As DataRow In dt.Rows
            Dim debut As Date = CDate(r("DebutPeriode")), fin As Date = CDate(r("FinPeriode"))
            Dim statut As String = Convert.ToString(r("Statut"))
            Dim estTr As Boolean = (statut = "BROUILLON" AndAlso transmis.Contains("RT:" & Convert.ToString(r("Id"))))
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
                Dim txt As String = If(estTr, L("pillTransmis"), If(statut = "PAYE", L(If(total < 0D, "pillRembourse", "pillRemis")), If(statut = "FINALISE", L("pillFinalise"), If(statut = "BROUILLON", L("pillBrouillon"), statut))))
                pill = "<span class='status-pill " & If(estTr, "transmis", statut.ToLower()) & "'" & If(estTr, " title=""" & Server.HtmlEncode(L("pillTransmisTitre")) & """", "") & ">" & Server.HtmlEncode(txt) & "</span>"
            End If
            sb.Append("<td>").Append(pill).Append("</td>")
            ' (T496) Remettre (brouillon avec un montant à remettre, période commencée) ou annuler la remise / la production
            Dim idR As Integer = Convert.ToInt32(r("Id"))
            sb.Append("<td class=""act"">")
            If statut = "BROUILLON" AndAlso total > 0D AndAlso Not aVenir Then
                Dim donnees As String = DonneesRemise(idR, libelle, If(IsDBNull(r("DateLimitePaiement")), Nothing, CType(CDate(r("DateLimitePaiement")), Date?)), r)
                sb.Append("<button type=""button"" class=""rt-btn"" onclick=""").Append(Server.HtmlEncode("event.stopPropagation();remettreRapportTaxe(" & donnees & ")")).Append(""">")
                sb.Append(Server.HtmlEncode(L("btnRemettreListe"))).Append("</button>")
            ElseIf (statut = "BROUILLON" OrElse statut = "FINALISE") AndAlso total < 0D AndAlso fin < Date.Today Then
                ' (T525) Remboursement à recevoir : la boîte « Confirmer la réception »
                Dim donnees As String = DonneesRemise(idR, libelle, If(IsDBNull(r("DateLimitePaiement")), Nothing, CType(CDate(r("DateLimitePaiement")), Date?)), r)
                sb.Append("<button type=""button"" class=""rt-btn"" onclick=""").Append(Server.HtmlEncode("event.stopPropagation();remettreRapportTaxe(" & donnees & ")")).Append(""">")
                sb.Append(Server.HtmlEncode(L("btnRecuListe"))).Append("</button>")
            End If
            If statut = "PAYE" OrElse statut = "FINALISE" Then
                Dim rembRecu As Boolean = (statut = "PAYE" AndAlso total < 0D)
                Dim msg As String = String.Format(L(If(rembRecu, "confAnnulerRemb", If(statut = "PAYE", "confAnnulerRemise", "confAnnulerProduite"))), libelle)
                sb.Append("<button type=""button"" class=""rt-btn annul"" onclick=""").Append(Server.HtmlEncode("event.stopPropagation();annulerRemiseTaxe(" & idR & ", " & System.Web.HttpUtility.JavaScriptStringEncode(msg, True) & ")")).Append(""">")
                sb.Append(Server.HtmlEncode(L(If(rembRecu, "btnAnnulerRemb", If(statut = "PAYE", "btnAnnulerRemise", "btnAnnulerProduite"))))).Append("</button>")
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
        ' Dans la fenêtre du rapport, pas de boîte verte de confirmation en haut : le résultat se voit
        ' dans le rapport lui-même (montants recalculés, transmission, statut). Avertissements et erreurs restent.
        If EnFenetre AndAlso level = "success" Then
            phStatus.Visible = False
            Return
        End If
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
