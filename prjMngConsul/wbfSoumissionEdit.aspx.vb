Imports System.Data
Imports System.Data.SqlClient
Imports System.Globalization
Imports System.Linq
Imports System.Web.Script.Serialization

''' <summary>
''' Fiche d'une soumission (fenêtre de Revenus › Soumissions, T470) : client, numéro,
''' dates, lignes (produit, description, quantité, prix, taxable) et note. Les lignes
''' sont tenues en JavaScript et envoyées en JSON à s1096SaveSoumission, qui recalcule
''' les totaux. Boutons de statut (s1097) et « Convertir en facture » (s1098 : crée une
''' facture brouillon par s0040 et la relie). Facturée ou annulée : lecture seule.
''' Toute lecture est bornée à la compagnie de session (s1095 ne rend rien sinon).
''' </summary>
Public Class wbfSoumissionEdit
    Inherits clsData

    Private Property SoumissionId As Integer
        Get
            Return If(ViewState("SoumissionId") Is Nothing, 0, CInt(ViewState("SoumissionId")))
        End Get
        Set(value As Integer)
            ViewState("SoumissionId") = value
        End Set
    End Property

    ' Gardés d'un aller-retour à l'autre : un envoi refusé réaffiche la fiche sans la relire.
    Private Property Statut As String
        Get
            Return If(TryCast(ViewState("Statut"), String), "NOUVELLE")
        End Get
        Set(value As String)
            ViewState("Statut") = value
        End Set
    End Property
    Private Property FactureId As Integer
        Get
            Return If(ViewState("FactureId") Is Nothing, 0, CInt(ViewState("FactureId")))
        End Get
        Set(value As Integer)
            ViewState("FactureId") = value
        End Set
    End Property
    Private Property FactureNumero As String
        Get
            Return If(TryCast(ViewState("FactureNumero"), String), "")
        End Get
        Set(value As String)
            ViewState("FactureNumero") = value
        End Set
    End Property
    Private Property TauxTps As Decimal
        Get
            Return If(ViewState("TauxTps") Is Nothing, 0.05D, CDec(ViewState("TauxTps")))
        End Get
        Set(value As Decimal)
            ViewState("TauxTps") = value
        End Set
    End Property
    Private Property TauxTvq As Decimal
        Get
            Return If(ViewState("TauxTvq") Is Nothing, 0.09975D, CDec(ViewState("TauxTvq")))
        End Get
        Set(value As Decimal)
            ViewState("TauxTvq") = value
        End Set
    End Property
    Private Property EnvoyeeLe As String
        Get
            Return If(TryCast(ViewState("EnvoyeeLe"), String), "")
        End Get
        Set(value As String)
            ViewState("EnvoyeeLe") = value
        End Set
    End Property
    ' Courriel de chaque client (PartyGUID → adresse), pour remplir le champ au changement de client.
    Private Courriels As New Dictionary(Of String, String)
    ' (T504) Taxes de chaque client (PartyGUID → taux et noms selon sa province).
    Private Taxes As New Dictionary(Of String, Object)
    Private LignesJson As String = "[]"
    Private Message As String = "", MessageTitre As String = ""
    Private FermerAvec As Object = Nothing

    Protected Sub Page_Load(ByVal sender As Object, ByVal e As System.EventArgs) Handles Me.Load
        If Not isAuthenticated Then
            Response.Redirect("~/Default.aspx")
            Return
        End If
        Libelles()
        If Not IsPostBack Then
            SoumissionId = CInt(Val(Request.QueryString("Id")))
            ChargerClients()
            Charger()
            If Request.QueryString("ok") = "1" Then Message = L("enregistre")
            If Request.QueryString("env") = "1" Then Message = String.Format(L("envoyee"), tbNumero.Text, tbCourriel.Text)
        Else
            ChargerCourriels()
        End If
    End Sub

    ' ---------------------------------------------------------------------
    ' Lecture
    ' ---------------------------------------------------------------------
    Private Sub ChargerClients()
        ddlClient.Items.Clear()
        ddlClient.Items.Add(New ListItem(L("choisirClient"), ""))
        Dim p As New Collection
        p.Add(New SqlParameter("@CompanyGUID", Company))
        Dim ds As DataSet = ExecuteSQLds("s1099GetClientsSoumission", p)
        If ds IsNot Nothing AndAlso ds.Tables.Count > 0 Then
            For Each r As DataRow In ds.Tables(0).Rows
                ddlClient.Items.Add(New ListItem(Convert.ToString(r("Nom")), Convert.ToString(r("PartyGUID"))))
                RetenirClient(r)
            Next
        End If
    End Sub

    ''' <summary>Au retour d'un envoi : seulement les courriels (la liste déroulante garde son état).</summary>
    Private Sub ChargerCourriels()
        Dim p As New Collection
        p.Add(New SqlParameter("@CompanyGUID", Company))
        Dim ds As DataSet = ExecuteSQLds("s1099GetClientsSoumission", p)
        If ds Is Nothing OrElse ds.Tables.Count = 0 Then Return
        For Each r As DataRow In ds.Tables(0).Rows
            RetenirClient(r)
        Next
    End Sub

    ''' <summary>Courriel et taxes (T504 : selon la province du client) d un client de s1099.</summary>
    Private Sub RetenirClient(r As DataRow)
        Dim g As String = Convert.ToString(r("PartyGUID"))
        Dim em As String = Convert.ToString(r("Email"))
        If em <> "" Then Courriels(g) = em
        Dim rt As clsRegimeTaxe = clsRegimeTaxe.DepuisLigne(r)
        If Convert.ToString(r("Province")) = "EX" Then rt.Regime = "EXP"
        Taxes(g) = New Dictionary(Of String, Object) From {
            {"t1", rt.TauxT1}, {"t2", rt.TauxT2}, {"c1", rt.Libelle(1, CurrentLang)}, {"c2", rt.Libelle(2, CurrentLang)}}
    End Sub

    ''' <summary>Lit la soumission (ou prépare une nouvelle) et remplit la fiche.</summary>
    Private Sub Charger()
        Dim p As New Collection
        p.Add(New SqlParameter("@CompanyGUID", Company))
        p.Add(New SqlParameter("@SoumissionId", SoumissionId))
        Dim ds As DataSet = ExecuteSQLds("s1095GetSoumission", p)
        If ds Is Nothing OrElse ds.Tables.Count < 3 Then Return

        Dim cfg As DataRow = ds.Tables(2).Rows(0)
        TauxTps = Convert.ToDecimal(cfg("TauxTPS")) : TauxTvq = Convert.ToDecimal(cfg("TauxTVQ"))

        If SoumissionId > 0 Then
            If ds.Tables(0).Rows.Count = 0 Then
                ' Pas à la compagnie de session (adresse modifiée à la main).
                Response.Clear() : Response.StatusCode = 403 : Response.Write("Accès refusé.") : Response.End()
                Return
            End If
            Dim h As DataRow = ds.Tables(0).Rows(0)
            Statut = Convert.ToString(h("Statut"))
            If Statut = "OUVERTE" AndAlso Not IsDBNull(h("DateExpiration")) AndAlso CDate(h("DateExpiration")) < Date.Today Then Statut = "EXPIREE"
            tbNumero.Text = Convert.ToString(h("Numero"))
            tbDate.Text = If(IsDBNull(h("DateSoumission")), "", CDate(h("DateSoumission")).ToString("yyyy-MM-dd"))
            tbExpiration.Text = If(IsDBNull(h("DateExpiration")), "", CDate(h("DateExpiration")).ToString("yyyy-MM-dd"))
            tbNote.Text = Convert.ToString(h("Note"))
            ' (T479) L'adresse du dernier envoi, sinon celle du client.
            tbCourriel.Text = If(Convert.ToString(h("Courriel")) <> "", Convert.ToString(h("Courriel")), Convert.ToString(h("ClientCourriel")))
            EnvoyeeLe = If(IsDBNull(h("EnvoyeeLe")), "", CDate(h("EnvoyeeLe")).ToString("yyyy-MM-dd HH:mm"))
            Dim g As String = Convert.ToString(h("PartyGUID"))
            If g <> "" AndAlso ddlClient.Items.FindByValue(g) IsNot Nothing Then
                ddlClient.SelectedValue = g
            ElseIf Convert.ToString(h("Client")) <> "" Then
                ' Client importé non retrouvé : son nom reste visible, à remplacer avant d'enregistrer.
                ddlClient.Items(0).Text = Convert.ToString(h("Client")) & " — " & L("aChoisir")
            End If
            If Not IsDBNull(h("FactureDocumentId")) Then
                FactureId = Convert.ToInt32(h("FactureDocumentId"))
                FactureNumero = Convert.ToString(h("FactureNumero"))
            End If
            Dim lignes As New List(Of Object)
            For Each l As DataRow In ds.Tables(1).Rows
                lignes.Add(New Dictionary(Of String, Object) From {
                    {"p", If(IsDBNull(l("ProductId")), Nothing, CObj(Convert.ToInt32(l("ProductId"))))},
                    {"n", Convert.ToString(l("ProduitNom"))},
                    {"d", Convert.ToString(l("Description"))},
                    {"q", If(IsDBNull(l("Quantite")), 1D, Convert.ToDecimal(l("Quantite")))},
                    {"u", If(IsDBNull(l("PrixUnitaire")), Convert.ToDecimal(l("Montant")), Convert.ToDecimal(l("PrixUnitaire")))},
                    {"t", If(Convert.ToBoolean(l("Taxable")), 1, 0)},
                    {"c", If(l.Table.Columns.Contains("TaxeCodeId") AndAlso Not IsDBNull(l("TaxeCodeId")), CObj(Convert.ToInt32(l("TaxeCodeId"))), Nothing)}})
            Next
            LignesJson = New JavaScriptSerializer().Serialize(lignes)
        Else
            Statut = "NOUVELLE"
            ' (T476) Le numéro est attribué à l'enregistrement selon Paramètres › Soumission ;
            ' l'aperçu s'affiche en filigrane. Un numéro saisi à la main est gardé tel quel.
            tbNumero.Text = ""
            tbNumero.Attributes("placeholder") = String.Format(L("numeroAuto"), Convert.ToString(cfg("ProchainNumero")))
            tbNumero.ToolTip = L("numeroAutoTip")
            tbDate.Text = Date.Today.ToString("yyyy-MM-dd")
            tbExpiration.Text = Date.Today.AddDays(30).ToString("yyyy-MM-dd")
        End If
    End Sub

    ' ---------------------------------------------------------------------
    ' Actions
    ' ---------------------------------------------------------------------
    ''' <summary>Enregistre la fiche (s1096) ; vrai si tout s'est bien passé.</summary>
    Private Function Enregistrer() As Boolean
        Dim g As Guid
        If Not Guid.TryParse(ddlClient.SelectedValue, g) Then
            Erreur(L("errClient")) : Return False
        End If
        Try
            Dim p As New Collection
            p.Add(New SqlParameter("@CompanyGUID", Company))
            p.Add(New SqlParameter("@SoumissionId", SoumissionId))
            p.Add(New SqlParameter("@PartyGUID", g))
            p.Add(New SqlParameter("@Numero", tbNumero.Text.Trim()))
            p.Add(New SqlParameter("@DateSoumission", DateOuNull(tbDate.Text)))
            p.Add(New SqlParameter("@DateExpiration", DateOuNull(tbExpiration.Text)))
            p.Add(New SqlParameter("@Note", If(tbNote.Text.Trim() = "", CObj(DBNull.Value), tbNote.Text.Trim())))
            p.Add(New SqlParameter("@Lignes", If(hidLignes.Value = "", "[]", hidLignes.Value)))
            Dim ds As DataSet = ExecuteSQLds("s1096SaveSoumission", p)
            If ds Is Nothing OrElse ds.Tables.Count = 0 OrElse ds.Tables(0).Rows.Count = 0 Then
                Erreur(L("errEnreg")) : Return False
            End If
            SoumissionId = Convert.ToInt32(ds.Tables(0).Rows(0)("SoumissionId"))
            Return True
        Catch ex As Exception
            Erreur(MessageSql(ex)) : Return False
        End Try
    End Function

    ''' <summary>
    ''' Enregistre (si modifiable), produit le PDF dans le modèle des paramètres (SOUM_MODELE)
    ''' et l'envoie en pièce jointe à l'adresse du champ Courriel (BD MailService, Reply-To =
    ''' courriel vérifié de la compagnie). L'envoi est noté sur la soumission (s1106).
    ''' </summary>
    Private Sub btnEnvoyer_Click(sender As Object, e As EventArgs) Handles btnEnvoyer.Click
        Dim courriel As String = tbCourriel.Text.Trim()
        If Not System.Text.RegularExpressions.Regex.IsMatch(courriel, "^[^@\s;,]+@[^@\s;,]+\.[^@\s;,]+$") Then
            Erreur(L("errCourriel")) : Return
        End If
        Dim lecture As Boolean = (Statut = "FACTUREE" OrElse Statut = "ANNULEE")
        If Not lecture AndAlso Not Enregistrer() Then Return
        Try
            Dim numero As String = ""
            Dim pdf As Byte() = New clsGenerateInvoicePDF().BuildSoumissionPdf(Company, SoumissionId, numero)
            If pdf Is Nothing Then
                Erreur(L("errPdf")) : Return
            End If
            If numero = "" Then numero = SoumissionId.ToString()
            Dim compagnie As String = CompanyName
            Dim sujet As String = "Soumission " & numero & If(compagnie <> "", " — " & compagnie, "")
            Dim b As New System.Text.StringBuilder()
            b.Append("<div style=""font-family:Arial,sans-serif;font-size:14px;color:#0f172a"">")
            b.Append("<p>Bonjour,</p>")
            b.Append("<p>Veuillez trouver ci-jointe la soumission <strong>").Append(Server.HtmlEncode(numero)).Append("</strong>")
            If compagnie <> "" Then b.Append(" de ").Append(Server.HtmlEncode(compagnie))
            b.Append(".</p>")
            Dim d As Date
            If Date.TryParseExact(tbExpiration.Text, "yyyy-MM-dd", CultureInfo.InvariantCulture, DateTimeStyles.None, d) Then
                b.Append("<p>Elle est valide jusqu'au ").Append(d.ToString("d MMMM yyyy", New CultureInfo("fr-CA"))).Append(".</p>")
            End If
            b.Append("<p>N'hésitez pas à répondre à ce courriel pour toute question.</p>")
            b.Append("<p>Merci de votre confiance.</p>")
            If compagnie <> "" Then b.Append("<p>").Append(Server.HtmlEncode(compagnie)).Append("</p>")
            b.Append("</div>")

            Dim pm As New Collection
            pm.Add(New SqlParameter("@To", courriel))
            pm.Add(New SqlParameter("@Subject", sujet))
            pm.Add(New SqlParameter("@HTMLBody", b.ToString()))
            CompanyMail.AddReplyToParam(pm, ConnectionString, Company)
            Dim dsm As DataSet = ExecuteSQLdsMail("s0610InsertOutboundMail", pm)
            Dim mailId As Integer = Convert.ToInt32(dsm.Tables(0).Rows(0)(0))

            Dim fichier As String = "Soumission_" & System.Text.RegularExpressions.Regex.Replace(numero, "[^\w\-]", "_") & ".pdf"
            Dim pa As New Collection
            pa.Add(New SqlParameter("@FileName", fichier))
            pa.Add(New SqlParameter("@content", pdf))
            pa.Add(New SqlParameter("@MailId", mailId))
            pa.Add(New SqlParameter("@ContentType", "application/pdf"))
            pa.Add(New SqlParameter("@ContentId", ""))
            ExecuteSQLMail("s1579InsertAttachemnt_A", pa)

            Dim pe As New Collection
            pe.Add(New SqlParameter("@CompanyGUID", Company))
            pe.Add(New SqlParameter("@SoumissionId", SoumissionId))
            pe.Add(New SqlParameter("@Courriel", courriel))
            ExecuteSQLds("s1106MarquerSoumissionEnvoyee", pe)
            Response.Redirect("wbfSoumissionEdit.aspx?Id=" & SoumissionId & "&env=1", False)
        Catch ex As Exception
            Erreur(MessageSql(ex))
        End Try
    End Sub

    Private Sub btnSave_Click(sender As Object, e As EventArgs) Handles btnSave.Click
        If Enregistrer() Then Response.Redirect("wbfSoumissionEdit.aspx?Id=" & SoumissionId & "&ok=1", False)
    End Sub

    ''' <summary>Enregistre puis crée la facture brouillon (s1098) ; la fenêtre se ferme et la liste ouvre la facture.</summary>
    Private Sub btnConvertir_Click(sender As Object, e As EventArgs) Handles btnConvertir.Click
        If Not Enregistrer() Then Return
        Try
            Dim p As New Collection
            p.Add(New SqlParameter("@CompanyGUID", Company))
            p.Add(New SqlParameter("@SoumissionId", SoumissionId))
            Dim ds As DataSet = ExecuteSQLds("s1098ConvertirSoumission", p)
            Dim r As DataRow = ds.Tables(0).Rows(0)
            Dim fno As String = Convert.ToString(r("FactureNumero"))
            FermerAvec = New Dictionary(Of String, Object) From {
                {"facture", Convert.ToInt32(r("FactureId"))},
                {"titre", L("facture") & " " & fno & " — " & ddlClient.SelectedItem.Text}}
            Charger()
        Catch ex As Exception
            Erreur(MessageSql(ex))
            Charger()
        End Try
    End Sub

    Private Sub ChangerStatut(statut As String, enregistrerAvant As Boolean)
        If enregistrerAvant AndAlso Not Enregistrer() Then Return
        Try
            Dim p As New Collection
            p.Add(New SqlParameter("@CompanyGUID", Company))
            p.Add(New SqlParameter("@SoumissionId", SoumissionId))
            p.Add(New SqlParameter("@Statut", statut))
            ExecuteSQLds("s1097ChangerStatutSoumission", p)
            Response.Redirect("wbfSoumissionEdit.aspx?Id=" & SoumissionId, False)
        Catch ex As Exception
            Erreur(MessageSql(ex))
            Charger()
        End Try
    End Sub

    Private Sub btnAccepter_Click(sender As Object, e As EventArgs) Handles btnAccepter.Click
        ChangerStatut("ACCEPTEE", True)
    End Sub
    Private Sub btnRefuser_Click(sender As Object, e As EventArgs) Handles btnRefuser.Click
        ChangerStatut("REFUSEE", True)
    End Sub
    Private Sub btnRouvrir_Click(sender As Object, e As EventArgs) Handles btnRouvrir.Click
        ChangerStatut("OUVERTE", False)
    End Sub
    Private Sub btnAnnuler_Click(sender As Object, e As EventArgs) Handles btnAnnuler.Click
        ChangerStatut("ANNULEE", False)
    End Sub

    ''' <summary>Après une erreur, la fiche est réaffichée avec ce que l'usager avait saisi.</summary>
    Private Sub Erreur(texte As String)
        Message = texte : MessageTitre = L("attention")
        If hidLignes.Value <> "" Then LignesJson = hidLignes.Value
        ErreurLignesGardees = True
    End Sub
    Private ErreurLignesGardees As Boolean = False

    Private Shared Function MessageSql(ex As Exception) As String
        Dim e As Exception = ex
        While e.InnerException IsNot Nothing : e = e.InnerException : End While
        Return e.Message
    End Function

    Private Shared Function DateOuNull(s As String) As Object
        Dim d As Date
        If Date.TryParseExact(s, "yyyy-MM-dd", CultureInfo.InvariantCulture, DateTimeStyles.None, d) Then Return d
        Return DBNull.Value
    End Function

    ' ---------------------------------------------------------------------
    ' Rendu
    ' ---------------------------------------------------------------------
    Private Sub Page_PreRender(sender As Object, e As EventArgs) Handles Me.PreRender
        If ErreurLignesGardees AndAlso hidLignes.Value <> "" Then LignesJson = hidLignes.Value
        Dim lecture As Boolean = (Statut = "FACTUREE" OrElse Statut = "ANNULEE")
        Dim nouvelle As Boolean = (SoumissionId = 0)

        litTitre.Text = Server.HtmlEncode(If(nouvelle, L("nouvelle"), L("soumission") & " " & tbNumero.Text))
        Page.Title = If(nouvelle, L("nouvelle"), L("soumission") & " " & tbNumero.Text)
        litStatut.Text = If(nouvelle, "", "<span class=""se-statut " & Statut & """>" & Server.HtmlEncode(LibStatut(Statut)) & "</span>")

        Dim bandeau As String = ""
        If Statut = "FACTUREE" Then bandeau = "<div class=""se-bandeau"">" & Server.HtmlEncode(String.Format(L("bandFacturee"), FactureNumero)) & "</div>"
        If Statut = "ANNULEE" Then bandeau = "<div class=""se-bandeau gris"">" & Server.HtmlEncode(L("bandAnnulee")) & "</div>"
        If Statut = "EXPIREE" Then bandeau = "<div class=""se-bandeau gris"">" & Server.HtmlEncode(L("bandExpiree")) & "</div>"
        litBandeau.Text = bandeau

        ddlClient.Enabled = Not lecture : tbNumero.Enabled = Not lecture : tbDate.Enabled = Not lecture
        tbExpiration.Enabled = Not lecture : tbNote.Enabled = Not lecture
        tbCourriel.Enabled = (Statut <> "ANNULEE")
        tbCourriel.Attributes("placeholder") = L("courrielPh")
        litEnvoi.Text = If(EnvoyeeLe = "", "", "<span class=""se-envoi"">" & Server.HtmlEncode(String.Format(L("dernierEnvoi"), EnvoyeeLe)) & "</span>")
        btnEnvoyer.Visible = (Statut <> "ANNULEE")
        btnEnvoyer.OnClientClick = "serialiser(); if (!appConfirmClic(this, " & JsStr(If(lecture, L("confEnvoyerLecture"), L("confEnvoyer"))) & ")) { return false; }"

        btnSave.Visible = Not lecture
        btnConvertir.Visible = (Statut = "NOUVELLE" OrElse Statut = "OUVERTE" OrElse Statut = "EXPIREE" OrElse Statut = "ACCEPTEE")
        btnAccepter.Visible = (Statut = "OUVERTE" OrElse Statut = "EXPIREE")
        btnRefuser.Visible = (Statut = "OUVERTE" OrElse Statut = "EXPIREE" OrElse Statut = "ACCEPTEE")
        btnRouvrir.Visible = (Statut = "ACCEPTEE" OrElse Statut = "REFUSEE" OrElse Statut = "ANNULEE")
        btnAnnuler.Visible = Not nouvelle AndAlso Not lecture
        btnConvertir.OnClientClick = "serialiser(); if (!appConfirmClic(this, " & JsStr(L("confConvertir")) & ")) { return false; }"
        btnAnnuler.OnClientClick = "if (!appConfirmClic(this, " & JsStr(L("confAnnuler")) & ", { danger: true })) { return false; }"

        litBtnFacture.Text = ""
        If SoumissionId > 0 Then
            ' Le PDF, dans le modèle choisi aux paramètres (SOUM_MODELE), dans un nouvel onglet.
            litBtnFacture.Text = "<a class=""se-btn"" style=""display:inline-flex;align-items:center;text-decoration:none"" target=""_blank"" href=""ModelePdf.ashx?soumission=" & SoumissionId & """>" & Server.HtmlEncode(L("pdf")) & "</a>"
        End If
        If FactureId > 0 Then
            Dim titre As String = L("facture") & " " & FactureNumero & " — " & ddlClient.SelectedItem.Text
            litBtnFacture.Text &= "<button type=""button"" class=""se-btn"" onclick=""ouvrirFacture(" & FactureId & ", " &
                                 Server.HtmlEncode(JsStr(titre)) & ")"">" & Server.HtmlEncode(L("voirFacture") & " " & FactureNumero) & "</button>"
        End If

        Dim js As New JavaScriptSerializer()
        Dim produits As New List(Of Object)
        Dim pp As New Collection
        pp.Add(New SqlParameter("@CompanyGUID", Company))
        Dim dsp As DataSet = ExecuteSQLds("s1100GetProduitsSoumission", pp)
        If dsp IsNot Nothing AndAlso dsp.Tables.Count > 0 Then
            For Each r As DataRow In dsp.Tables(0).Rows
                produits.Add(New Dictionary(Of String, Object) From {
                    {"id", Convert.ToInt32(r("Id"))}, {"nom", Convert.ToString(r("Name"))},
                    {"desc", Convert.ToString(r("Description"))}, {"prix", Convert.ToDecimal(r("Prix"))},
                    {"tx", Convert.ToBoolean(r("Taxable"))}})
            Next
        End If
        ' T555 : les codes de taxe de la compagnie (vente), avec leurs taux à la date de la soumission
        Dim codes As New List(Of Object)
        Dim pc As New Collection
        pc.Add(New SqlParameter("@CompanyGUID", Company))
        Dim dSoum As Date
        pc.Add(New SqlParameter("@Date", If(Date.TryParse(tbDate.Text, dSoum), CObj(dSoum), CObj(DBNull.Value))))
        pc.Add(New SqlParameter("@Vente", True))
        pc.Add(New SqlParameter("@SoumissionId", SoumissionId))
        Try
            Dim dsc As DataSet = ExecuteSQLds("s1178GetCodesTaxeFacture", pc)
            If dsc IsNot Nothing AndAlso dsc.Tables.Count > 0 Then
                For Each r As DataRow In dsc.Tables(0).Rows
                    codes.Add(New Dictionary(Of String, Object) From {
                        {"id", Convert.ToInt32(r("Id"))}, {"nom", Convert.ToString(r("Nom"))},
                        {"t1", Convert.ToDecimal(r("T1")) / 100D}, {"t2", Convert.ToDecimal(r("T2")) / 100D},
                        {"nb", Convert.ToInt32(r("NbTaux"))}, {"statut", Convert.ToString(r("Statut"))}, {"defaut", Convert.ToBoolean(r("Defaut"))}})
                Next
            End If
        Catch
        End Try
        Dim txt As New Dictionary(Of String, String) From {
            {"sansProduit", L("sansProduit")}, {"desc", L("descPh")}, {"taxable", L("taxable")}, {"suppr", L("suppr")}}
        Dim d As New Dictionary(Of String, Object) From {
            {"lignes", js.DeserializeObject(LignesJson)}, {"produits", produits}, {"codes", codes},
            {"tps", TauxTps}, {"tvq", TauxTvq}, {"lecture", lecture}, {"lang", CurrentLang}, {"txt", txt},
            {"courriels", Courriels}, {"taxes", Taxes},
            {"message", Message}, {"messageTitre", If(MessageTitre = "", L("info"), MessageTitre)}, {"fermerAvec", FermerAvec}}
        ' « </ » neutralisé : le JSON est posé dans un bloc <script>.
        litDonnees.Text = "var DONNEES = " & js.Serialize(d).Replace("</", "<\/") & ";"
    End Sub

    Private Shared Function JsStr(s As String) As String
        Return System.Web.HttpUtility.JavaScriptStringEncode(s, True)
    End Function

    Private Sub Libelles()
        litRub.Text = Server.HtmlEncode(L("rubrique"))
        litLblClient.Text = L("client") : litLblNumero.Text = L("numero") : litLblDate.Text = L("date")
        litLblExp.Text = L("expiration") : litLblLignes.Text = L("lignes") : litLblNote.Text = L("note")
        litColArticle.Text = L("colArticle") : litColQte.Text = L("colQte") : litColPrix.Text = L("colPrix")
        litColTx.Text = "Tx" : litColMontant.Text = L("colMontant") : litAjout.Text = L("ajout")
        litSousTotal.Text = L("sousTotal") : litTotal.Text = L("total") : litFermer.Text = L("fermer")
        ' (T503) Noms et taux des taxes de la province de la compagnie
        Dim rt As clsRegimeTaxe = RegimeTaxe()
        litNomT1.Text = Server.HtmlEncode(rt.Libelle(1, CurrentLang))
        litNomT2.Text = Server.HtmlEncode(rt.Libelle(2, CurrentLang))
        If Not rt.AvecTaxe2 Then pnlTvq.Style("display") = "none"
        litLblCourriel.Text = L("courriel") : btnEnvoyer.Text = L("envoyer")
        btnSave.Text = L("enregistrer") : btnConvertir.Text = L("convertir") : btnAccepter.Text = L("accepter")
        btnRefuser.Text = L("refuser") : btnRouvrir.Text = L("rouvrir") : btnAnnuler.Text = L("annulerSoum")
        tbNote.Attributes("placeholder") = L("notePh")
    End Sub

    Private Function LibStatut(s As String) As String
        Select Case s
            Case "OUVERTE" : Return L("sOuverte")
            Case "EXPIREE" : Return L("sExpiree")
            Case "ACCEPTEE" : Return L("sAcceptee")
            Case "FACTUREE" : Return L("sFacturee")
            Case "REFUSEE" : Return L("sRefusee")
            Case "ANNULEE" : Return L("sAnnulee")
            Case Else : Return s
        End Select
    End Function

    ' ---------------------------------------------------------------------
    ' Traductions (fr/en/es)
    ' ---------------------------------------------------------------------
    Protected Function L(key As String) As String
        Dim lang As String = CurrentLang
        Select Case key
            Case "rubrique" : Return Choose3(lang, "Revenus · Soumission", "Revenue · Quote", "Ingresos · Presupuesto")
            Case "nouvelle" : Return Choose3(lang, "Nouvelle soumission", "New quote", "Nuevo presupuesto")
            Case "soumission" : Return Choose3(lang, "Soumission", "Quote", "Presupuesto")
            Case "client" : Return Choose3(lang, "Client", "Customer", "Cliente")
            Case "choisirClient" : Return Choose3(lang, "— Choisir un client —", "— Choose a customer —", "— Elegir un cliente —")
            Case "aChoisir" : Return Choose3(lang, "à choisir dans la liste", "choose from the list", "elegir en la lista")
            Case "numero" : Return Choose3(lang, "Numéro", "Number", "Número")
            Case "numeroAuto" : Return Choose3(lang, "Auto : {0}", "Auto: {0}", "Auto: {0}")
            Case "numeroAutoTip" : Return Choose3(lang, "Laissez vide : le numéro suivant (Paramètres › Soumission) est attribué à l'enregistrement.", "Leave empty: the next number (Settings › Quote) is assigned when you save.", "Déjelo vacío: el número siguiente (Ajustes › Presupuesto) se asigna al guardar.")
            Case "date" : Return Choose3(lang, "Date", "Date", "Fecha")
            Case "expiration" : Return Choose3(lang, "Valide jusqu'au", "Valid until", "Válido hasta")
            Case "lignes" : Return Choose3(lang, "Lignes", "Lines", "Líneas")
            Case "note" : Return Choose3(lang, "Note au client", "Note to the customer", "Nota al cliente")
            Case "notePh" : Return Choose3(lang, "Conditions, délais, ce qui est inclus…", "Terms, timing, what is included…", "Condiciones, plazos, lo que incluye…")
            Case "colArticle" : Return Choose3(lang, "Produit et description", "Product and description", "Producto y descripción")
            Case "colQte" : Return Choose3(lang, "Qté", "Qty", "Cant.")
            Case "colPrix" : Return Choose3(lang, "Prix unitaire", "Unit price", "Precio unitario")
            Case "colMontant" : Return Choose3(lang, "Montant", "Amount", "Importe")
            Case "ajout" : Return Choose3(lang, "+ Ajouter une ligne", "+ Add a line", "+ Añadir una línea")
            Case "sansProduit" : Return Choose3(lang, "(sans produit)", "(no product)", "(sin producto)")
            Case "descPh" : Return Choose3(lang, "Description", "Description", "Descripción")
            Case "taxable"
                ' (T503) Les taxes de la province : « Taxable (TVH) », « Taxable (TPS et TVQ) »…
                Dim rt As clsRegimeTaxe = RegimeTaxe()
                Dim noms As String = rt.Nom(1, lang) & If(rt.AvecTaxe2, Choose3(lang, " et ", " and ", " y ") & rt.Nom(2, lang), "")
                Return Choose3(lang, "Taxable (", "Taxable (", "Gravable (") & noms & ")"
            Case "suppr" : Return Choose3(lang, "Retirer la ligne", "Remove the line", "Quitar la línea")
            Case "sousTotal" : Return Choose3(lang, "Sous-total", "Subtotal", "Subtotal")
            Case "total" : Return Choose3(lang, "Total", "Total", "Total")
            Case "fermer" : Return Choose3(lang, "Fermer", "Close", "Cerrar")
            Case "pdf" : Return Choose3(lang, "Voir le PDF", "View PDF", "Ver el PDF")
            Case "enregistrer" : Return Choose3(lang, "Enregistrer", "Save", "Guardar")
            Case "convertir" : Return Choose3(lang, "Convertir en facture", "Convert to invoice", "Convertir en factura")
            Case "accepter" : Return Choose3(lang, "Acceptée par le client", "Accepted by the customer", "Aceptado por el cliente")
            Case "refuser" : Return Choose3(lang, "Refusée", "Declined", "Rechazado")
            Case "rouvrir" : Return Choose3(lang, "Rouvrir", "Reopen", "Reabrir")
            Case "annulerSoum" : Return Choose3(lang, "Annuler la soumission", "Cancel the quote", "Anular el presupuesto")
            Case "confConvertir" : Return Choose3(lang, "Créer une facture brouillon à partir de cette soumission ?" & vbLf & vbLf & "La soumission est d'abord enregistrée, puis passe « Facturée » et ne se modifie plus. La facture s'ouvre ensuite : vérifiez-la, puis comptabilisez-la comme d'habitude.",
                                                  "Create a draft invoice from this quote?" & vbLf & vbLf & "The quote is saved first, then becomes 'Invoiced' and can no longer be changed. The invoice then opens: check it, then post it as usual.",
                                                  "¿Crear una factura borrador a partir de este presupuesto?" & vbLf & vbLf & "El presupuesto se guarda primero, luego pasa a «Facturado» y ya no se modifica. La factura se abre después: revísela y contabilícela como de costumbre.")
            Case "confAnnuler" : Return Choose3(lang, "Annuler cette soumission ? Elle reste dans la liste, marquée « Annulée », et peut être rouverte.", "Cancel this quote? It stays in the list, marked 'Cancelled', and can be reopened.", "¿Anular este presupuesto? Sigue en la lista, marcado «Anulado», y puede reabrirse.")
            Case "facture" : Return Choose3(lang, "Facture", "Invoice", "Factura")
            Case "voirFacture" : Return Choose3(lang, "Voir la facture", "View invoice", "Ver la factura")
            Case "bandFacturee" : Return Choose3(lang, "Cette soumission est devenue la facture {0} : elle est en lecture seule.", "This quote became invoice {0}: it is read-only.", "Este presupuesto se convirtió en la factura {0}: es de solo lectura.")
            Case "bandAnnulee" : Return Choose3(lang, "Soumission annulée : en lecture seule. « Rouvrir » la rend modifiable.", "Cancelled quote: read-only. 'Reopen' makes it editable.", "Presupuesto anulado: solo lectura. «Reabrir» lo vuelve editable.")
            Case "bandExpiree" : Return Choose3(lang, "La date de validité est passée : relancez le client ou repoussez la date.", "The validity date has passed: follow up with the customer or push the date back.", "La fecha de validez ya pasó: relance al cliente o aplace la fecha.")
            Case "courriel" : Return Choose3(lang, "Courriel du client", "Customer email", "Correo del cliente")
            Case "courrielPh" : Return Choose3(lang, "adresse@client.com", "address@customer.com", "direccion@cliente.com")
            Case "dernierEnvoi" : Return Choose3(lang, "Dernier envoi : {0}", "Last sent: {0}", "Último envío: {0}")
            Case "envoyer" : Return Choose3(lang, "Envoyer par courriel", "Send by email", "Enviar por correo")
            Case "confEnvoyer" : Return Choose3(lang, "Enregistrer la soumission puis l'envoyer par courriel, PDF joint, à l'adresse du champ « Courriel du client » ?", "Save the quote, then email it with the PDF attached to the address in 'Customer email'?", "¿Guardar el presupuesto y enviarlo por correo, con el PDF adjunto, a la dirección del campo «Correo del cliente»?")
            Case "confEnvoyerLecture" : Return Choose3(lang, "Envoyer la soumission par courriel, PDF joint, à l'adresse du champ « Courriel du client » ?", "Email the quote with the PDF attached to the address in 'Customer email'?", "¿Enviar el presupuesto por correo, con el PDF adjunto, a la dirección del campo «Correo del cliente»?")
            Case "envoyee" : Return Choose3(lang, "La soumission {0} est partie à {1}, PDF joint.", "Quote {0} was sent to {1}, PDF attached.", "El presupuesto {0} se envió a {1}, con el PDF adjunto.")
            Case "errCourriel" : Return Choose3(lang, "Entrez une adresse courriel valide pour le client.", "Enter a valid email address for the customer.", "Introduzca un correo válido para el cliente.")
            Case "errPdf" : Return Choose3(lang, "Le PDF de la soumission n'a pas pu être produit.", "The quote PDF could not be produced.", "No se pudo generar el PDF del presupuesto.")
            Case "enregistre" : Return Choose3(lang, "Soumission enregistrée.", "Quote saved.", "Presupuesto guardado.")
            Case "errClient" : Return Choose3(lang, "Choisissez le client de la soumission.", "Choose the quote's customer.", "Elija el cliente del presupuesto.")
            Case "errEnreg" : Return Choose3(lang, "La soumission n'a pas pu être enregistrée.", "The quote could not be saved.", "No se pudo guardar el presupuesto.")
            Case "attention" : Return Choose3(lang, "Attention", "Warning", "Atención")
            Case "info" : Return Choose3(lang, "Information", "Information", "Información")
            Case "sOuverte" : Return Choose3(lang, "Ouverte", "Open", "Abierto")
            Case "sExpiree" : Return Choose3(lang, "Expirée", "Expired", "Vencido")
            Case "sAcceptee" : Return Choose3(lang, "Acceptée", "Accepted", "Aceptado")
            Case "sFacturee" : Return Choose3(lang, "Facturée", "Invoiced", "Facturado")
            Case "sRefusee" : Return Choose3(lang, "Refusée", "Declined", "Rechazado")
            Case "sAnnulee" : Return Choose3(lang, "Annulée", "Cancelled", "Anulado")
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
