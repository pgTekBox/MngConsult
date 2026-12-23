Imports System.Data
Imports System.Data.SqlClient
Imports System.Globalization

''' <summary>
''' Comptabilité › CNESST (T500) : la cotisation CNESST de l'année, calculée sur les paies de 60secPaie
''' (salaire assurable, cotisation par unité de classification et par mois), les versements périodiques
''' payés avec les remises à Revenu Québec, l'écart, et la Déclaration des salaires à produire dans
''' Mon espace CNESST avant le 15 mars (lien : paramètre global URL_CNESST_ESPACE). Lecture seule.
''' </summary>
Partial Public Class wbfCNESST
    Inherits clsData

    Protected Sub Page_Load(sender As Object, e As EventArgs) Handles Me.Load
        If Not isAuthenticated Then
            Response.Redirect("~/Default.aspx")
            Return
        End If
        DirectCast(Master, SiteMaster).FondDePage = True
        litTitre.Text = Server.HtmlEncode(L("titre"))
        litH1.Text = Server.HtmlEncode(L("titre"))
        litSous.Text = Server.HtmlEncode(L("sous"))
        AfficherMessage()
        Afficher()
        If EnFenetre Then
            Dim maj As Boolean = Session(CleParentAJour) IsNot Nothing
            Session.Remove(CleParentAJour)
            Page.Header.Controls.Add(New LiteralControl(clsTransmissionGouv.HtmlFenetre(maj)))
        End If
        If Session(CleOngletPayer) IsNot Nothing Then
            Session.Remove(CleOngletPayer)
            ' Lu par cnOnglet() au chargement (onglet gardé pour la session du navigateur).
            litContenu.Text &= "<script>try { sessionStorage.setItem('cnesstOnglet', '4'); } catch (e) { }</script>"
        End If
    End Sub

    Private Sub Afficher()
        Dim annee As Integer
        If Not Integer.TryParse(Request.QueryString("a"), annee) OrElse annee < 2000 OrElse annee > 2100 Then annee = Date.Today.Year
        Dim p As New Collection
        p.Add(New SqlParameter("@CompanyGUID", Company))
        p.Add(New SqlParameter("@Annee", annee))
        Dim ds As DataSet = ExecuteSQLds("s1122GetCNESSTPaie", p)
        If ds Is Nothing OrElse ds.Tables.Count < 5 OrElse ds.Tables(0).Rows.Count = 0 Then
            _sansPaie = True
            litContenu.Text = BarreDoc() & "<div class=""rg-msg info"">" & Server.HtmlEncode(L("sansPaie")) & "</div>" & CarteDeclaration(annee)
            Return
        End If
        Dim cie As DataRow = ds.Tables(0).Rows(0)
        Dim mois As DataTable = ds.Tables(1), unites As DataTable = ds.Tables(2)
        Dim payes As Decimal = Dcm(ds.Tables(3).Rows(0)(0))
        _sansPaie = (mois.Rows.Count = 0)
        Dim annees As DataTable = ds.Tables(4)

        Dim sb As New StringBuilder()
        ' Sélecteur d'année
        Dim liste As New List(Of Integer)
        For Each r As DataRow In annees.Rows : liste.Add(Convert.ToInt32(r("Annee"))) : Next
        If Not liste.Contains(Date.Today.Year) Then liste.Insert(0, Date.Today.Year)
        If Not liste.Contains(annee) Then liste.Add(annee)
        liste.Sort() : liste.Reverse()
        sb.Append("<div class=""rg-annee"">").Append(Server.HtmlEncode(L("annee"))).Append(" ")
        For Each a As Integer In liste
            sb.Append("<a href=""wbfCNESST.aspx?a=").Append(a).Append("""").Append(If(a = annee, " class=""choisi""", "")).Append(">").Append(a).Append("</a>")
        Next
        sb.Append("</div>")

        Dim assurable As Decimal = 0D, cotisation As Decimal = 0D
        For Each r As DataRow In mois.Rows : assurable += Dcm(r("Assurable")) : cotisation += Dcm(r("Cotisation")) : Next
        Dim taux As Decimal = Dcm(cie("TauxCNESST"))

        ' Trois onglets, comme le rapport de taxe et les Remises DAS
        sb.Append("<div class=""rg-onglets cn"" role=""tablist"">")
        For n As Integer = 1 To 4
            sb.Append("<button type=""button"" class=""rg-onglet"" data-o=""").Append(n).Append(""" role=""tab"" onclick=""cnOnglet(").Append(n).Append(")"">").
               Append(Server.HtmlEncode(L("o" & n))).Append("</button>")
        Next
        sb.Append("</div>")

        ' --- Onglet 1 : la cotisation de l'année et la transmission ---
        sb.Append("<div class=""rg-panneau cn"" data-o=""1"">")
        ' Sommaire
        sb.Append("<div class=""rg-carte""><h2>").Append(Server.HtmlEncode(String.Format(L("sommaire"), annee))).Append(PillTransmis(annee)).Append("</h2><div class=""rg-kpi"">")
        sb.Append(Kpi(L("kTaux"), taux.ToString("0.00##", Culture()) & " $ / 100 $"))
        sb.Append(Kpi(L("kAssurable"), Montant(assurable)))
        sb.Append(Kpi(L("kCotisation"), Montant(cotisation)))
        sb.Append(Kpi(L("kPayes"), Montant(payes)))
        sb.Append("<div class=""ecart""><span>").Append(Server.HtmlEncode(L("kEcart"))).Append("</span><b>").Append(Server.HtmlEncode(Montant(cotisation - payes))).Append("</b></div>")
        sb.Append("</div><p class=""rg-note"">").Append(Server.HtmlEncode(L("noteVersements"))).Append(" <a class=""rg-lien"" href=""wbfRemisesDAS.aspx"">").Append(Server.HtmlEncode(L("lienRemises"))).Append("</a></p></div>")

        sb.Append(BlocPaiementDetecte(annee, cotisation - payes))
        sb.Append(BlocRemboursement(annee, cotisation - payes))
        sb.Append("<div class=""rg-carte"">").Append(BlocTransmission(annee)).Append("</div>")
        sb.Append("</div>")

        ' --- Onglet 2 : la déclaration, par unité de classification (avec Copier) ---
        sb.Append("<div class=""rg-panneau cn"" data-o=""2"">")
        sb.Append(CarteDeclaration(annee, False))
        ' (T531) Produire la déclaration : étapes numérotées et numéro de confirmation
        sb.Append(BlocProduire(annee, cotisation - payes))
        ' Par unité de classification
        sb.Append("<div class=""rg-carte""><h2>").Append(Server.HtmlEncode(L("parUnite"))).Append("</h2>")
        sb.Append("<p class=""rg-aide"">").Append(Server.HtmlEncode(L("uniteAide"))).Append("</p>")
        If unites.Rows.Count = 0 Then
            sb.Append("<p class=""rg-vide"">").Append(Server.HtmlEncode(L("aucunePaie"))).Append("</p>")
        Else
            sb.Append("<table class=""rg-table""><thead><tr><th>").Append(Server.HtmlEncode(L("uUnite"))).Append("</th><th class=""n"">").Append(Server.HtmlEncode(L("uTaux")))
            sb.Append("</th><th class=""n"">").Append(Server.HtmlEncode(L("uEmployes"))).Append("</th><th class=""n"">").Append(Server.HtmlEncode(L("kAssurable")))
            sb.Append("</th><th class=""n"">").Append(Server.HtmlEncode(L("uCotisation"))).Append("</th><th></th></tr></thead><tbody>")
            For Each u As DataRow In unites.Rows
                Dim code As String = Txt(u("Code"))
                Dim nom As String = If(code = "", L("tauxCompagnie"), code & If(Txt(u("Description")) = "", "", " — " & Txt(u("Description"))))
                sb.Append("<tr><td>").Append(Server.HtmlEncode(nom)).Append("</td><td class=""n"">").Append(If(IsDBNull(u("Taux")), "", Dcm(u("Taux")).ToString("0.00##", Culture())))
                sb.Append("</td><td class=""n"">").Append(Convert.ToInt32(u("NbEmployes"))).Append("</td><td class=""n"">").Append(Server.HtmlEncode(Montant(Dcm(u("Assurable")))))
                sb.Append("</td><td class=""n"">").Append(Server.HtmlEncode(Montant(Dcm(u("Cotisation"))))).Append("</td><td class=""c"">").Append(Copier(Dcm(u("Assurable")))).Append("</td></tr>")
            Next
            sb.Append("</tbody><tfoot><tr><td>").Append(Server.HtmlEncode(L("total"))).Append("</td><td></td><td></td><td class=""n"">").Append(Server.HtmlEncode(Montant(assurable)))
            sb.Append("</td><td class=""n"">").Append(Server.HtmlEncode(Montant(cotisation))).Append("</td><td class=""c"">").Append(Copier(assurable)).Append("</td></tr></tfoot></table>")
        End If
        sb.Append("</div>")
        sb.Append("</div>")

        ' --- Onglet 3 : les paies (par mois, puis une ligne par paie) ---
        sb.Append("<div class=""rg-panneau cn"" data-o=""3"">")
        ' Par mois
        sb.Append("<div class=""rg-grille""><div class=""rg-carte""><h2>").Append(Server.HtmlEncode(L("parMois"))).Append("</h2>")
        If mois.Rows.Count = 0 Then
            sb.Append("<p class=""rg-vide"">").Append(Server.HtmlEncode(L("aucunePaie"))).Append("</p>")
        Else
            sb.Append("<table class=""rg-table""><thead><tr><th>").Append(Server.HtmlEncode(L("mMois"))).Append("</th><th class=""n"">").Append(Server.HtmlEncode(L("kAssurable")))
            sb.Append("</th><th class=""n"">").Append(Server.HtmlEncode(L("uCotisation"))).Append("</th></tr></thead><tbody>")
            For Each r As DataRow In mois.Rows
                Dim nomMois As String = Culture().DateTimeFormat.GetMonthName(Convert.ToInt32(r("Mois")))
                sb.Append("<tr><td>").Append(Server.HtmlEncode(Char.ToUpper(nomMois(0)) & nomMois.Substring(1))).Append("</td><td class=""n"">").Append(Server.HtmlEncode(Montant(Dcm(r("Assurable")))))
                sb.Append("</td><td class=""n"">").Append(Server.HtmlEncode(Montant(Dcm(r("Cotisation"))))).Append("</td></tr>")
            Next
            sb.Append("</tbody><tfoot><tr><td>").Append(Server.HtmlEncode(L("total"))).Append("</td><td class=""n"">").Append(Server.HtmlEncode(Montant(assurable)))
            sb.Append("</td><td class=""n"">").Append(Server.HtmlEncode(Montant(cotisation))).Append("</td></tr></tfoot></table>")
        End If
        sb.Append("</div>")
        sb.Append(CartePaies(annee))
        sb.Append("</div>")
        sb.Append("</div>")

        ' --- Onglet 4 : comment payer ---
        sb.Append("<div class=""rg-panneau cn"" data-o=""4"">").Append(CartePayer(annee, cotisation - payes)).Append("</div>")
        sb.Append("<p class=""rg-note"">").Append(Server.HtmlEncode(L("noteSource"))).Append("</p>")
        ' (T529) Sous les onglets : les dépôts de la CNESST à relier et les remboursements reçus (toutes années)
        sb.Append(CarteRemboursements(annee))
        litContenu.Text = BarreDoc() & sb.ToString()
    End Sub

    ''' <summary>
    ''' (T529) La carte « Remboursements de la CNESST » : les dépôts de la CNESST du relevé pas encore rapprochés
    ''' (s1148, toutes dates), chacun avec le choix de l'année remboursée et « Confirmer la réception » (la boîte
    ''' de réception, au montant du dépôt) ; puis les remboursements reçus de toutes les années (s1158), avec
    ''' « Annuler la réception ».
    ''' </summary>
    ''' <summary>(T530) Ouvert depuis le relevé (?depot=Id) : le dépôt visé, en évidence, est amené à l'écran.</summary>
    Private Function ScriptCible() As String
        Dim d As Integer
        If Not Integer.TryParse(Request.QueryString("depot"), d) OrElse d <= 0 Then Return ""
        Return "<script>(function () { var go = function () { var e = document.getElementById('dep-" & d & "'); if (e) { e.scrollIntoView({ block: 'center' }); } };" &
               " if (document.readyState === 'loading') { document.addEventListener('DOMContentLoaded', go); } else { go(); } })();</script>"
    End Function

    Private Function CarteRemboursements(anneeAffichee As Integer) As String
        Dim H = Function(s As String) Server.HtmlEncode(s)
        Dim depots As DataTable = Nothing, recus As DataTable = Nothing
        Try
            Dim p As New Collection
            p.Add(New SqlParameter("@CompanyGUID", Company))
            p.Add(New SqlParameter("@Depuis", New Date(2000, 1, 1)))
            p.Add(New SqlParameter("@Jusqu", Date.Today))
            p.Add(New SqlParameter("@Depots", True))
            Dim ds As DataSet = ExecuteSQLds("s1148ListRetraitsCNESSTReleve", p)
            If ds IsNot Nothing AndAlso ds.Tables.Count > 0 Then depots = ds.Tables(0)
        Catch
        End Try
        Try
            Dim p As New Collection
            p.Add(New SqlParameter("@CompanyGUID", Company))
            Dim ds As DataSet = ExecuteSQLds("s1158ListRemboursementsCnesst", p)
            If ds IsNot Nothing AndAlso ds.Tables.Count > 0 Then recus = ds.Tables(0)
        Catch
        End Try
        Dim anneesRecues As New HashSet(Of Integer)
        If recus IsNot Nothing Then
            For Each r As DataRow In recus.Rows
                If Txt(r("Statut")) = "RECU" Then anneesRecues.Add(Convert.ToInt32(r("Annee")))
            Next
        End If

        Dim sb As New StringBuilder("<div class=""rg-carte cn-remb""><h2>")
        sb.Append(H(L("rlTitre"))).Append("</h2><p class=""rg-aide"">").Append(H(L("rlAide"))).Append("</p>")

        If depots IsNot Nothing AndAlso depots.Rows.Count > 0 Then
            Dim libellesBoite As New Dictionary(Of String, String) From {
                {"titre", L("rbBoiteTitre")}, {"intro", L("rbIntro")}, {"li1", L("rbLi1")}, {"li2", L("rbLi2")},
                {"montant", L("rbMontantAvis")}, {"date", L("rbDate")}, {"ref", L("rbRef")}, {"annuler", L("rbFermer")}, {"confirmer", L("rbConfirmer")}}
            sb.Append("<div class=""rg-detect""><h4>").Append(H(L("rlDepots"))).Append("</h4>")
            For Each r As DataRow In depots.Rows
                Dim m As Decimal = Math.Abs(Dcm(r("Montant")))
                Dim dDep As Date = CDate(r("DateMouvement"))
                Dim refRel As String = Txt(r("Reference")).Trim()
                Dim refProp As String = If(refRel <> "" AndAlso Not refRel.StartsWith("SIM-"), refRel, Txt(r("Description")))
                If refProp.Length > 60 Then refProp = refProp.Substring(0, 60)
                Dim d As New Dictionary(Of String, Object) From {
                    {"montant", m.ToString("0.00", CultureInfo.InvariantCulture)}, {"date", dDep.ToString("yyyy-MM-dd")}, {"ref", refProp},
                    {"releveId", Convert.ToInt32(r("Id"))}, {"txt", libellesBoite}}
                Dim cible As Boolean = (Request.QueryString("depot") = Convert.ToInt32(r("Id")).ToString())
                sb.Append("<div class=""ln").Append(If(cible, " dep-cible", "")).Append(""" id=""dep-").Append(Convert.ToInt32(r("Id"))).Append("""><span class=""k"">").Append(dDep.ToString("yyyy-MM-dd")).Append("</span><span class=""v"">").
                   Append(H(Txt(r("Description")))).Append("</span><b>").Append(H(Montant(m))).Append("</b></div>")
                ' L'année remboursée : celle qui précède le dépôt par défaut (l'avis suit la Déclaration des salaires)
                Dim defaut As Integer = dDep.Year - 1
                sb.Append("<p class=""cn-dep""><label>").Append(H(L("rlAnnee"))).Append(" <select>")
                For a As Integer = dDep.Year To Math.Max(2000, dDep.Year - 4) Step -1
                    If a > Date.Today.Year Then Continue For
                    Dim pris As Boolean = anneesRecues.Contains(a)
                    sb.Append("<option value=""").Append(a).Append("""").Append(If(a = defaut AndAlso Not pris, " selected", "")).Append(If(pris, " disabled", "")).Append(">").
                       Append(a).Append(If(pris, " — " & H(L("rlDejaRecu")), "")).Append("</option>")
                Next
                sb.Append("</select></label> <button type=""button"" class=""rg-btn"" onclick=""").Append(H("cnDepotRecu(this, " & Newtonsoft.Json.JsonConvert.SerializeObject(d) & ")")).Append(""">").
                   Append(H(L("rbAvecDepot"))).Append("</button></p>")
            Next
            sb.Append("<p>").Append(H(L("rlDepotsNote"))).Append("</p></div>")
            sb.Append(ScriptCible())
        End If

        sb.Append("<h3 class=""cn-remb-st"">").Append(H(L("rlRecus"))).Append("</h3>")
        If recus Is Nothing OrElse recus.Rows.Count = 0 Then
            sb.Append("<p class=""rg-vide"">").Append(H(L("rlVide"))).Append("</p>")
        Else
            sb.Append("<table class=""rg-table""><thead><tr><th>").Append(H(L("rlHAnnee"))).Append("</th><th>").Append(H(L("rlHRecuLe"))).
               Append("</th><th class=""n"">").Append(H(L("rbMontant"))).Append("</th><th>").Append(H(L("rlHRef"))).Append("</th><th>").Append(H(L("rlHStatut"))).
               Append("</th><th></th></tr></thead><tbody>")
            For Each r As DataRow In recus.Rows
                Dim annule As Boolean = Txt(r("Statut")) <> "RECU"
                Dim a As Integer = Convert.ToInt32(r("Annee"))
                sb.Append("<tr").Append(If(annule, " class=""annulee""", "")).Append("><td><a class=""rg-lien"" href=""wbfCNESST.aspx?a=").Append(a).Append(""">").Append(a).Append("</a></td><td>").
                   Append(H(CDate(r("DateReception")).ToString("yyyy-MM-dd"))).Append("</td><td class=""n"">").Append(H(Montant(Dcm(r("Montant"))))).Append("</td><td>").
                   Append(H(If(Txt(r("Reference")) = "", "—", Txt(r("Reference"))))).Append("</td><td class=""st""><span class=""rg-pill ").Append(If(annule, "an", "ok")).Append(""">").
                   Append(H(L(If(annule, "rlStAnnule", If(Convert.ToBoolean(r("Rapproche")), "rlStRapproche", "rlStRecu"))))).Append("</span></td><td class=""act"">")
                If Not annule Then
                    sb.Append("<button type=""button"" class=""rg-btn annul"" onclick=""").Append(H("cnRembAnnuler(" & a & ", " & HttpUtility.JavaScriptStringEncode(String.Format(L("rbConfAnnuler"), a), True) & ")")).Append(""">").
                       Append(H(L("rbAnnuler"))).Append("</button>")
                End If
                sb.Append("</td></tr>")
            Next
            sb.Append("</tbody></table>")
        End If
        Return sb.Append("</div>").ToString()
    End Function

    ' ---------- (T519) Transmission de la Déclaration des salaires — SIMULATION ----------

    Private Const CleMessage As String = "RG_MSG_CNESST"
    ' Après une transmission : la page (relue, statut à jour) s'ouvre sur l'onglet « Comment payer ».
    Private Const CleOngletPayer As String = "RG_ONGLET_PAYER_CNESST"

    ''' <summary>Le bloc « Transmission à la CNESST » de la carte de la déclaration : numéros si transmise
    ''' (+ petit bouton « Réinitialiser (test) »), sinon le bouton Transmettre une fois l'année terminée.</summary>
    Private Function BlocTransmission(annee As Integer) As String
        Dim trs As DataTable = clsTransmissionGouv.Lister(ConnectionString, Company, clsTransmissionGouv.TypeCnesst, "DSA:" & annee)
        Dim tr As DataRow = If(trs.Rows.Count > 0, trs.Rows(0), Nothing)
        Dim sb As New StringBuilder("<div class=""rg-trans")
        sb.Append(If(tr IsNot Nothing, " fait", "")).Append("""><h4>").Append(Server.HtmlEncode(L("transTitre"))).Append("</h4>")
        If tr IsNot Nothing Then
            sb.Append("<p>").Append(Server.HtmlEncode(String.Format(L("transLe"), CDate(tr("TransmisLe")).ToString("yyyy-MM-dd HH:mm"), Txt(tr("Destinataire"))))).Append("</p>")
            sb.Append("<div class=""ln""><span class=""k"">").Append(Server.HtmlEncode(L("confNo"))).Append("</span><b>").Append(Server.HtmlEncode(Txt(tr("NumeroConfirmation")))).Append("</b></div>")
            sb.Append("<div class=""ln""><span class=""k"">").Append(Server.HtmlEncode(L("codePai"))).Append("</span><b>").Append(Server.HtmlEncode(Txt(tr("CodePaiement")))).Append("</b></div>")
            sb.Append("<div class=""rg-reinit-zone""><button type=""button"" class=""rg-reinit"" title=""").Append(Server.HtmlEncode(L("reinitTitre"))).Append(""" onclick=""").
               Append(Server.HtmlEncode("dsaReinit(" & annee & ", " & HttpUtility.JavaScriptStringEncode(L("reinitConf"), True) & ")")).Append(""">").
               Append(Server.HtmlEncode(L("reinit"))).Append("</button></div>")
        ElseIf annee > Date.Today.Year Then
            sb.Append("<p>").Append(Server.HtmlEncode(String.Format(L("transApres"), annee))).Append("</p>")
        Else
            Dim conf As String = String.Format(L("transConf"), annee, clsTransmissionGouv.Adresse(ConnectionString, clsTransmissionGouv.TypeCnesst))
            ' Année en cours : permis en simulation (pour les tests), avec un avertissement
            If annee = Date.Today.Year Then conf &= " " & L("transEnCours")
            sb.Append("<p>").Append(Server.HtmlEncode(L("transAide"))).Append("</p>")
            sb.Append("<button type=""button"" class=""rm-b"" onclick=""").Append(Server.HtmlEncode("dsaTransmettre(" & annee & ", " & HttpUtility.JavaScriptStringEncode(conf, True) & ")")).Append(""">").
               Append(Server.HtmlEncode(L("transmettre"))).Append("</button>")
        End If
        Return sb.Append("</div>").ToString()
    End Function

    ''' <summary>(T519) Transmettre la Déclaration des salaires de l'année (simulation par courriel, s1137) :
    ''' salaire assurable et cotisation par unité de classification, versements périodiques et solde.</summary>
    Private Sub btnTransmettreDsa_Click(sender As Object, e As EventArgs) Handles btnTransmettreDsa.Click
        Dim annee As Integer
        If Not Integer.TryParse(hfAnnee.Value, annee) OrElse annee < 2000 OrElse annee > Date.Today.Year Then
            Retour(annee, "err", L("msgAnnee"))
            Return
        End If
        Try
            Dim p As New Collection
            p.Add(New SqlParameter("@CompanyGUID", Company))
            p.Add(New SqlParameter("@Annee", annee))
            Dim ds As DataSet = ExecuteSQLds("s1122GetCNESSTPaie", p)
            If ds Is Nothing OrElse ds.Tables.Count < 5 OrElse ds.Tables(0).Rows.Count = 0 OrElse ds.Tables(2).Rows.Count = 0 Then
                Retour(annee, "err", L("msgRienDsa"))
                Return
            End If
            Dim payes As Decimal = Dcm(ds.Tables(3).Rows(0)(0))
            Dim assurable As Decimal = 0D, cotisation As Decimal = 0D
            Dim lignes As New List(Of String())
            Dim jl As New Newtonsoft.Json.Linq.JArray()
            For Each u As DataRow In ds.Tables(2).Rows
                Dim code As String = Txt(u("Code"))
                Dim nom As String = If(code = "", "Taux de la compagnie", code & If(Txt(u("Description")) = "", "", " — " & Txt(u("Description"))))
                assurable += Dcm(u("Assurable")) : cotisation += Dcm(u("Cotisation"))
                lignes.Add(New String() {code, nom & " — salaire assurable", Montant(Dcm(u("Assurable"))), ""})
                jl.Add(New Newtonsoft.Json.Linq.JObject From {{"unite", code}, {"description", Txt(u("Description"))}, {"taux", If(IsDBNull(u("Taux")), 0D, Dcm(u("Taux")))},
                       {"nbEmployes", Convert.ToInt32(u("NbEmployes"))}, {"salaireAssurable", Dcm(u("Assurable"))}, {"cotisation", Dcm(u("Cotisation"))}})
            Next
            Dim solde As Decimal = cotisation - payes
            lignes.Add(New String() {"", "Salaire assurable total", Montant(assurable), "1"})
            lignes.Add(New String() {"", "Cotisation calculée", Montant(cotisation), ""})
            lignes.Add(New String() {"", "Versements périodiques payés", Montant(payes), ""})
            lignes.Add(New String() {"", If(solde >= 0D, "Solde à payer", "Montant versé en trop"), Montant(Math.Abs(solde)), "1"})

            Dim cie As DataRow = ds.Tables(0).Rows(0)
            Dim titre As String = "Déclaration des salaires " & annee & " — CNESST"
            Dim entete As New List(Of KeyValuePair(Of String, String)) From {
                New KeyValuePair(Of String, String)("Compagnie", Txt(cie("Nom")) & " (" & Convert.ToString(Company) & ")"),
                New KeyValuePair(Of String, String)("Année", annee.ToString()),
                New KeyValuePair(Of String, String)("Taux de la compagnie", Dcm(cie("TauxCNESST")).ToString("0.00##", CultureInfo.InvariantCulture) & " $ / 100 $"),
                New KeyValuePair(Of String, String)("Transmise par", Convert.ToString(UserEmail))}
            Dim corps As New Newtonsoft.Json.Linq.JObject From {
                {"simulation", True}, {"type", "CNESST"}, {"formulaire", "Déclaration des salaires"}, {"organisme", "CNESST"},
                {"compagnie", Convert.ToString(Company)}, {"annee", annee}, {"unites", jl},
                {"salaireAssurable", assurable}, {"cotisation", cotisation}, {"versementsPayes", payes}, {"solde", solde},
                {"reponse", New Newtonsoft.Json.Linq.JObject From {{"numeroConfirmation", "{CONFIRMATION}"}, {"codePaiement", "{CODE_PAIEMENT}"}}}}
            Dim r0 As DataRow = clsTransmissionGouv.Transmettre(ConnectionString, ConnectionStringMail, Company, clsTransmissionGouv.TypeCnesst, "CNESST",
                "DSA:" & annee, New Date(annee, 1, 1), New Date(annee, 12, 31), solde, corps.ToString(Newtonsoft.Json.Formatting.Indented),
                "[SIMULATION] " & titre & " — {CONFIRMATION}",
                clsTransmissionGouv.GabaritHtml(titre, entete, lignes, "Corps de la transmission (JSON) en pièce jointe."),
                clsTransmissionGouv.GabaritTexte(titre, entete, lignes), UserId, Convert.ToString(UserEmail))
            If r0 Is Nothing Then
                Retour(annee, "err", L("msgErreur"))
                Return
            End If
            Session(CleOngletPayer) = True   ' la page revient sur l'onglet « Comment payer »
            Retour(annee, "ok", String.Format(L(If(Convert.ToBoolean(r0("Existait")), "msgDejaTransmise", "msgTransmise")), Txt(r0("NumeroConfirmation")), Txt(r0("CodePaiement"))))
        Catch ex As LectureSeuleException
            Retour(annee, "err", ex.Message)
        Catch ex As Exception
            Retour(annee, "err", L("msgErreur") & ex.Message)
        End Try
    End Sub

    ''' <summary>(T519) « Réinitialiser (test) » : la transmission de l'année passe à ANNULEE (s1142) ; elle pourra être transmise de nouveau.</summary>
    Private Sub btnReinitDsa_Click(sender As Object, e As EventArgs) Handles btnReinitDsa.Click
        Dim annee As Integer
        If Not Integer.TryParse(hfAnnee.Value, annee) OrElse annee < 2000 Then
            Retour(annee, "err", L("msgAnnee"))
            Return
        End If
        Try
            clsTransmissionGouv.Annuler(ConnectionString, Company, clsTransmissionGouv.TypeCnesst, "DSA:" & annee, UserId)
            Retour(annee, "ok", L("msgReinit"))
        Catch ex As Exception
            Retour(annee, "err", L("msgErreur") & ex.Message)
        End Try
    End Sub

    ''' <summary>Message gardé en session, puis retour à l'année de la page (une actualisation ne renvoie rien).</summary>
    ''' <summary>Ouverte dans une fenêtre par-dessus le relevé bancaire (?popup=1).</summary>
    Private ReadOnly Property EnFenetre As Boolean
        Get
            Return Request.QueryString("popup") = "1"
        End Get
    End Property
    ' Après une action réussie dans la fenêtre : la page derrière (relevé) se relit au retour.
    Private Const CleParentAJour As String = "RG_PARENT_CNESST"

    Private Sub Retour(annee As Integer, niveau As String, message As String)
        Session(CleMessage) = niveau & "|" & message
        If niveau = "ok" AndAlso EnFenetre Then Session(CleParentAJour) = True
        Response.Redirect(clsTransmissionGouv.AvecFenetre(Request.Url.AbsolutePath & If(annee >= 2000, "?a=" & annee, ""), EnFenetre), False)
        Context.ApplicationInstance.CompleteRequest()
    End Sub

    Private Sub AfficherMessage()
        Dim m As String = Convert.ToString(Session(CleMessage))
        Session.Remove(CleMessage)
        If String.IsNullOrEmpty(m) Then Return
        Dim i As Integer = m.IndexOf("|"c)
        If i < 0 Then Return
        ' Pas de boîte verte de confirmation en haut : le résultat se voit dans la page (statut de la
        ' transmission, réinitialisation). Les erreurs restent affichées.
        If m.Substring(0, i) = "ok" Then Return
        litStatut.Text = "<div class=""rg-msg " & If(m.Substring(0, i) = "ok", "ok", "err") & """>" & Server.HtmlEncode(m.Substring(i + 1)) & "</div>"
    End Sub

    ''' <summary>La Déclaration des salaires de l'année : échéance (15 mars suivant) et lien Mon espace CNESST.</summary>
    ''' <summary>Le bouton de la documentation, en haut de la page (comme Remises DAS et le rapport de taxe).</summary>
    Private Function BarreDoc() As String
        Return "<div class=""rg-barre-doc""><button type=""button"" class=""rg-btn sec"" onclick=""dsaDocOuvrir()"">" & Server.HtmlEncode(L("docBouton")) & "</button></div>"
    End Function

    ''' <summary>Un bouton « Copier » (montant brut, point décimal) pour l'onglet de la déclaration.</summary>
    Private Function Copier(m As Decimal) As String
        Return "<button type=""button"" class=""rg-cp"" data-v=""" & m.ToString("0.00", CultureInfo.InvariantCulture) & """ data-ok=""" & Server.HtmlEncode(L("copie")) &
               """ onclick=""cnCopier(this)"">" & Server.HtmlEncode(L("copier")) & "</button>"
    End Function

    ''' <summary>Onglet « Comment payer » : le solde estimé, le code de paiement de la transmission, les façons de payer.</summary>
    Private Function CartePayer(annee As Integer, solde As Decimal) As String
        Dim H = Function(s As String) Server.HtmlEncode(s)
        Dim sb As New StringBuilder("<div class=""rg-carte""><h2>")
        sb.Append(H(L("o4"))).Append("</h2>")
        sb.Append(BlocPaiementDetecte(annee, solde))
        sb.Append(BlocRemboursement(annee, solde))
        Dim trs As DataTable = clsTransmissionGouv.Lister(ConnectionString, Company, clsTransmissionGouv.TypeCnesst, "DSA:" & annee)
        Dim tr As DataRow = If(trs.Rows.Count > 0, trs.Rows(0), Nothing)
        Dim url As String = ParametreUrl("URL_CNESST_ESPACE")
        ' (T533) Solde à payer (ou nul) : « Payer par votre banque en ligne » en étapes numérotées (comme les taxes et
        ' les DAS) ; un remboursement estimé garde le bloc « Ce qu'il vous faut » (la réception est dans BlocRemboursement).
        If solde >= 0D Then
            Dim Val = Function(v As String, c As String) "<div class=""pr-val""><span>" & H(v) & "</span>" & If(c = "", "", Copier2(c)) & "</div>"
            sb.Append("<div class=""pr-boite""><div class=""pr-tete""><div><h4>").Append(H(L("pbTitre"))).Append("</h4><p>").Append(H(String.Format(L("pbSous"), annee))).
               Append("</p></div><div class=""pr-mt du""><span>").Append(H(L("cpSolde"))).Append("</span><b>").Append(H(Montant(solde))).Append("</b></div></div><ol class=""pr-etapes"">")
            Dim Etape = Sub(fait As Boolean, titre As String, corps As String)
                            sb.Append("<li").Append(If(fait, " class=""fait""", "")).Append("><span class=""pr-n""></span><div><b>").Append(H(titre)).Append("</b>").Append(corps).Append("</div></li>")
                        End Sub
            Etape(DeclarationProduite(annee) IsNot Nothing OrElse tr IsNot Nothing, L("pbE1"), "<p>" & H(L("pbE1t")) & "</p>")
            Etape(False, L("pbE2"), "<p>" & H(L("pbE2t")) & "</p>" & Val(L("pbPayee"), ""))
            Etape(False, L("pbE3"), "<p>" & H(L("pbE3t")) & "</p>")
            Etape(False, L("pbE4"), "<p>" & H(L("pbE4t")) & "</p>" & If(solde > 0D, Val(Montant(solde), solde.ToString("0.00", CultureInfo.InvariantCulture)), Val(L("cpRien"), "")) &
                  If(url = "", "", "<p>" & H(L("pbAussi")) & " <a href=""" & H(url) & """ target=""_blank"" rel=""noopener noreferrer"">Mon espace CNESST</a>.</p>"))
            Etape(False, L("pbE5"), "<p>" & H(L("pbE5t")) & "</p>")
            sb.Append("</ol></div>")
            sb.Append("<details class=""pr-autres""><summary>").Append(H(L("pbAutres"))).Append("</summary>").
               Append(clsTransmissionGouv.FaconsDePayer("CNESST", CurrentLang, url, L("cpLienEspace"))).Append("</details>")
            Return sb.Append("</div>").ToString()
        End If
        Dim Ln = Sub(k As String, v As String, c As String)
                     sb.Append("<div class=""ln""><span class=""k"">").Append(H(k)).Append("</span><span class=""v"">").Append(H(v)).Append("</span>").Append(If(c = "", "", Copier2(c))).Append("</div>")
                 End Sub
        sb.Append("<div class=""cp-besoin""><h4>").Append(H(L("cpBesoin"))).Append("</h4>")
        If solde > 0D Then
            Ln(L("cpSolde"), Montant(solde), solde.ToString("0.00", CultureInfo.InvariantCulture))
        ElseIf solde < 0D Then
            Ln(L("cpRemb"), Montant(-solde), "")   ' (T526) versé en trop : un remboursement à recevoir
        Else
            Ln(L("cpSolde"), L("cpRien"), "")
        End If
        If tr IsNot Nothing Then
            Ln(L("codePai"), Txt(tr("CodePaiement")), Txt(tr("CodePaiement")))
            Ln(L("confNo"), Txt(tr("NumeroConfirmation")), Txt(tr("NumeroConfirmation")))
        End If
        sb.Append("<p class=""cp-p"">").Append(H(L("cpSoldeNote"))).Append("</p></div>")
        sb.Append(clsTransmissionGouv.FaconsDePayer("CNESST", CurrentLang, ParametreUrl("URL_CNESST_ESPACE"), L("cpLienEspace")))
        Return sb.Append("</div>").ToString()
    End Function

    ''' <summary>
    ''' (T523) « Paiement détecté » : les sorties du relevé bancaire (Plaid) vers la CNESST pendant l'année
    ''' qui suit (s1148), pas encore rapprochées. Tout montant : le solde réel est celui de l'avis de
    ''' cotisation ; on indique s'il correspond au solde estimé. La remise des versements périodiques se
    ''' fait avec les DAS (Revenu Québec) : sa détection est dans les Remises DAS.
    ''' </summary>
    Private Function BlocPaiementDetecte(annee As Integer, solde As Decimal) As String
        Dim t As DataTable = Nothing
        Try
            Dim p As New Collection
            p.Add(New SqlParameter("@CompanyGUID", Company))
            p.Add(New SqlParameter("@Depuis", New Date(annee + 1, 1, 1)))
            p.Add(New SqlParameter("@Jusqu", New Date(annee + 1, 12, 31)))
            Dim ds As DataSet = ExecuteSQLds("s1148ListRetraitsCNESSTReleve", p)
            If ds IsNot Nothing AndAlso ds.Tables.Count > 0 Then t = ds.Tables(0)
        Catch
        End Try
        If t Is Nothing OrElse t.Rows.Count = 0 Then Return ""
        Dim H = Function(s As String) Server.HtmlEncode(s)
        Dim sb As New StringBuilder("<div class=""rg-detect""><h4>")
        sb.Append(H(L("detTitre"))).Append("</h4>")
        Dim egal As Boolean = False
        For Each r As DataRow In t.Rows
            Dim m As Decimal = Dcm(r("Montant"))
            If solde > 0D AndAlso Math.Abs(m - solde) <= 0.01D Then egal = True
            sb.Append("<div class=""ln""><span class=""k"">").Append(CDate(r("DateMouvement")).ToString("yyyy-MM-dd")).Append("</span><span class=""v"">").
               Append(H(Txt(r("Description")))).Append("</span><b>").Append(H(Montant(m))).Append("</b></div>")
        Next
        sb.Append("<p>").Append(H(If(egal, L("detEgal"), L("detDiff")))).Append(" <a class=""rg-lien"" href=""wbfReleve.aspx"">").Append(H(L("detLien"))).Append("</a></p></div>")
        Return sb.ToString()
    End Function

    ' ---------- (T526) Réception d'un remboursement de la CNESST ----------

    ''' <summary>La réception de l'année (s1152), ou Nothing.</summary>
    Private Function RemboursementRecu(annee As Integer) As DataRow
        Try
            Dim p As New Collection
            p.Add(New SqlParameter("@CompanyGUID", Company))
            p.Add(New SqlParameter("@Annee", annee))
            Dim ds As DataSet = ExecuteSQLds("s1152GetRemboursementCnesst", p)
            If ds IsNot Nothing AndAlso ds.Tables.Count > 0 AndAlso ds.Tables(0).Rows.Count > 0 Then Return ds.Tables(0).Rows(0)
        Catch
        End Try
        Return Nothing
    End Function

    ''' <summary>
    ''' (T526) Le remboursement de l'année : reçu (date, montant, rapprochement, « Annuler la réception »), ou
    ''' à recevoir quand les versements dépassent la cotisation estimée ou qu'un dépôt de la CNESST paraît dans
    ''' le relevé pendant l'année qui suit (s1148, @Depots = 1). Le montant réel est celui de l'avis de cotisation.
    ''' </summary>
    Private Function BlocRemboursement(annee As Integer, solde As Decimal) As String
        Dim H = Function(s As String) Server.HtmlEncode(s)
        Dim rec As DataRow = RemboursementRecu(annee)
        If rec IsNot Nothing Then
            Dim sbR As New StringBuilder("<div class=""rg-detect rb-recu""><h4>")
            sbR.Append(H(String.Format(L("rbRecuTitre"), CDate(rec("DateReception")).ToString("yyyy-MM-dd")))).Append("</h4>")
            sbR.Append("<div class=""ln""><span class=""k"">").Append(H(L("rbMontant"))).Append("</span><span class=""v"">").Append(H(Txt(rec("Reference")))).Append("</span><b>").Append(H(Montant(Dcm(rec("Montant"))))).Append("</b></div>")
            sbR.Append("<p>").Append(H(L(If(Convert.ToBoolean(rec("Rapproche")), "rbRapproche", "rbNonRapproche"))))
            sbR.Append(" <button type=""button"" class=""rg-btn annul"" onclick=""").Append(H("cnRembAnnuler(" & annee & ", " & HttpUtility.JavaScriptStringEncode(String.Format(L("rbConfAnnuler"), annee), True) & ")")).Append(""">").
                Append(H(L("rbAnnuler"))).Append("</button></p></div>")
            Return sbR.ToString()
        End If
        Dim t As DataTable = Nothing
        Try
            Dim p As New Collection
            p.Add(New SqlParameter("@CompanyGUID", Company))
            p.Add(New SqlParameter("@Depuis", New Date(annee + 1, 1, 1)))
            p.Add(New SqlParameter("@Jusqu", New Date(annee + 1, 12, 31)))
            p.Add(New SqlParameter("@Depots", True))
            Dim ds As DataSet = ExecuteSQLds("s1148ListRetraitsCNESSTReleve", p)
            If ds IsNot Nothing AndAlso ds.Tables.Count > 0 Then t = ds.Tables(0)
        Catch
        End Try
        Dim depots As Boolean = t IsNot Nothing AndAlso t.Rows.Count > 0
        If solde >= 0D AndAlso Not depots Then Return ""
        If Not depots AndAlso annee >= Date.Today.Year Then Return ""   ' l'année n'est pas finie : pas encore d'avis de cotisation
        Dim libellesBoite As String = Newtonsoft.Json.JsonConvert.SerializeObject(New Dictionary(Of String, String) From {
            {"titre", L("rbBoiteTitre")}, {"intro", L("rbIntro")}, {"li1", L("rbLi1")}, {"li2", L("rbLi2")},
            {"montant", L("rbMontantAvis")}, {"date", L("rbDate")}, {"ref", L("rbRef")}, {"annuler", L("rbFermer")}, {"confirmer", L("rbConfirmer")}})
        Dim Ouvrir = Function(montant As Decimal, dt As String, ref As String, releveId As Integer) "cnRemb(" & Newtonsoft.Json.JsonConvert.SerializeObject(New Dictionary(Of String, Object) From {
            {"annee", annee}, {"montant", If(montant > 0D, montant.ToString("0.00", CultureInfo.InvariantCulture), "")}, {"date", dt}, {"ref", ref}, {"releveId", releveId}}).TrimEnd("}"c) & ",""txt"":" & libellesBoite & "})"
        Dim sb As New StringBuilder("<div class=""rg-detect""><h4>")
        sb.Append(H(L(If(depots, "rbDetTitre", "rbTitre")))).Append("</h4>")
        If solde < 0D Then sb.Append("<p>").Append(H(String.Format(L("rbEstime"), Montant(-solde)))).Append("</p>")
        If depots Then
            For Each r As DataRow In t.Rows
                Dim m As Decimal = Math.Abs(Dcm(r("Montant")))
                Dim refRel As String = Txt(r("Reference")).Trim()
                Dim refProp As String = If(refRel <> "" AndAlso Not refRel.StartsWith("SIM-"), refRel, Txt(r("Description")))
                If refProp.Length > 60 Then refProp = refProp.Substring(0, 60)
                sb.Append("<div class=""ln""><span class=""k"">").Append(CDate(r("DateMouvement")).ToString("yyyy-MM-dd")).Append("</span><span class=""v"">").
                   Append(H(Txt(r("Description")))).Append("</span><b>").Append(H(Montant(m))).Append("</b></div>")
                sb.Append("<p><button type=""button"" class=""rg-btn"" onclick=""").Append(H(Ouvrir(m, CDate(r("DateMouvement")).ToString("yyyy-MM-dd"), refProp, Convert.ToInt32(r("Id"))))).Append(""">").
                   Append(H(L("rbAvecDepot"))).Append("</button></p>")
            Next
            sb.Append("<p>").Append(H(L("rbDetNote"))).Append("</p>")
        Else
            sb.Append("<p>").Append(H(L("rbAttente"))).Append("</p>")
            sb.Append("<p><button type=""button"" class=""rg-btn"" onclick=""").Append(H(Ouvrir(If(solde < 0D, -solde, 0D), "", "", 0))).Append(""">").
               Append(H(L("rbMarquer"))).Append("</button></p>")
        End If
        Return sb.Append("</div>").ToString()
    End Function

    ''' <summary>(T526) « Confirmer la réception » : écriture de réception (s1151), rapprochée du dépôt du relevé s'il y en a un.</summary>
    Private Sub btnRecevoirRemb_Click(sender As Object, e As EventArgs) Handles btnRecevoirRemb.Click
        Dim annee As Integer
        If Not Integer.TryParse(hfAnnee.Value, annee) OrElse annee < 2000 OrElse annee > Date.Today.Year Then
            Retour(annee, "err", L("msgAnnee"))
            Return
        End If
        Dim montant As Decimal, dt As Date, releveId As Integer
        If Not Decimal.TryParse(hfRbMontant.Value, NumberStyles.Number, CultureInfo.InvariantCulture, montant) OrElse montant <= 0D OrElse
           Not Date.TryParseExact(hfRbDate.Value, "yyyy-MM-dd", CultureInfo.InvariantCulture, DateTimeStyles.None, dt) Then
            Retour(annee, "err", L("rbInvalide"))
            Return
        End If
        Integer.TryParse(hfRbReleve.Value, releveId)
        Dim ref As String = If(hfRbRef.Value, "").Trim()
        Try
            Dim p As New Collection
            p.Add(New SqlParameter("@CompanyGUID", Company))
            p.Add(New SqlParameter("@Annee", annee))
            p.Add(New SqlParameter("@Montant", montant))
            p.Add(New SqlParameter("@DateReception", dt))
            p.Add(New SqlParameter("@Reference", If(ref = "", CObj(DBNull.Value), ref)))
            p.Add(New SqlParameter("@UserId", UserId))
            Dim ds As DataSet = ExecuteSQLds("s1151RecevoirRemboursementCnesst", p)
            If ds Is Nothing OrElse ds.Tables.Count = 0 OrElse ds.Tables(0).Rows.Count = 0 Then
                Retour(annee, "err", L("msgErreur"))
                Return
            End If
            If releveId > 0 Then
                Try
                    Dim pl As New Collection
                    pl.Add(New SqlParameter("@CompanyGUID", Company))
                    pl.Add(New SqlParameter("@ReleveId", releveId))
                    pl.Add(New SqlParameter("@EcrituresId", Convert.ToInt32(ds.Tables(0).Rows(0)("EcritureId"))))
                    pl.Add(New SqlParameter("@UserId", UserId))
                    ExecuteSQLds("s1146LierReleveEcriture", pl)
                Catch
                End Try
            End If
            Retour(annee, "ok", "")
        Catch ex As LectureSeuleException
            Retour(annee, "err", ex.Message)
        Catch ex As Exception
            Retour(annee, "err", L("msgErreur") & ex.Message)
        End Try
    End Sub

    ''' <summary>(T526) « Annuler la réception » : s1153 délie le relevé, extourne l'écriture et annule la réception.</summary>
    Private Sub btnAnnulerRemb_Click(sender As Object, e As EventArgs) Handles btnAnnulerRemb.Click
        Dim annee As Integer
        If Not Integer.TryParse(hfAnnee.Value, annee) OrElse annee < 2000 Then
            Retour(annee, "err", L("msgAnnee"))
            Return
        End If
        Try
            Dim p As New Collection
            p.Add(New SqlParameter("@CompanyGUID", Company))
            p.Add(New SqlParameter("@Annee", annee))
            p.Add(New SqlParameter("@UserId", UserId))
            ExecuteSQLds("s1153AnnulerRemboursementCnesst", p)
            Retour(annee, "ok", "")
        Catch ex As Exception
            Retour(annee, "err", L("msgErreur") & ex.Message)
        End Try
    End Sub

    Private Function Copier2(v As String) As String
        Return "<button type=""button"" class=""rg-cp"" data-v=""" & Server.HtmlEncode(v) & """ data-ok=""" & Server.HtmlEncode(L("copie")) &
               """ onclick=""cnCopier(this)"">" & Server.HtmlEncode(L("copier")) & "</button>"
    End Function

    ''' <summary>(T521) Onglet « Détail des paies » : une ligne par paie de l'année (s1144).</summary>
    Private Function CartePaies(annee As Integer) As String
        Dim sb As New StringBuilder("<div class=""rg-carte""><h2>")
        sb.Append(Server.HtmlEncode(L("parPaie"))).Append("</h2>")
        Dim t As DataTable = Nothing
        Try
            Dim p As New Collection
            p.Add(New SqlParameter("@CompanyGUID", Company))
            p.Add(New SqlParameter("@Annee", annee))
            Dim ds As DataSet = ExecuteSQLds("s1144ListPaiesCNESST", p)
            If ds IsNot Nothing AndAlso ds.Tables.Count > 0 Then t = ds.Tables(0)
        Catch
        End Try
        If t Is Nothing OrElse t.Rows.Count = 0 Then
            Return sb.Append("<p class=""rg-vide"">").Append(Server.HtmlEncode(L("aucunePaie"))).Append("</p></div>").ToString()
        End If
        sb.Append("<table class=""rg-table""><thead><tr><th>").Append(Server.HtmlEncode(L("pDate"))).Append("</th><th>").Append(Server.HtmlEncode(L("pPeriode")))
        sb.Append("</th><th class=""n"">").Append(Server.HtmlEncode(L("uEmployes"))).Append("</th><th class=""n"">").Append(Server.HtmlEncode(L("kAssurable")))
        sb.Append("</th><th class=""n"">").Append(Server.HtmlEncode(L("uCotisation"))).Append("</th></tr></thead><tbody>")
        For Each r As DataRow In t.Rows
            Dim per As String = If(IsDBNull(r("DateDebutPeriode")) OrElse IsDBNull(r("DateFinPeriode")), "",
                                   CDate(r("DateDebutPeriode")).ToString("yyyy-MM-dd") & " → " & CDate(r("DateFinPeriode")).ToString("yyyy-MM-dd"))
            sb.Append("<tr><td>").Append(CDate(r("DatePaie")).ToString("yyyy-MM-dd")).Append("</td><td>").Append(Server.HtmlEncode(per))
            sb.Append("</td><td class=""n"">").Append(Convert.ToInt32(r("NbEmployes"))).Append("</td><td class=""n"">").Append(Server.HtmlEncode(Montant(Dcm(r("Assurable")))))
            sb.Append("</td><td class=""n"">").Append(Server.HtmlEncode(Montant(Dcm(r("Cotisation"))))).Append("</td></tr>")
        Next
        Return sb.Append("</tbody></table></div>").ToString()
    End Function

    ''' <summary>
    ''' La pastille de statut de la Déclaration des salaires de l'année, comme les Remises DAS : « Transmis »
    ''' (T519, non annulée) ; sinon « En cours » (année pas finie), « À produire » (jusqu'au 15 mars suivant)
    ''' ou « En retard ».
    ''' </summary>
    Private _sansPaie As Boolean   ' aucune paie dans l'année : rien à déclarer, pas de pastille

    Private Function PillTransmis(annee As Integer) As String
        If clsTransmissionGouv.Lister(ConnectionString, Company, clsTransmissionGouv.TypeCnesst, "DSA:" & annee).Rows.Count = 0 Then
            ' (T531) Produite dans Mon espace CNESST
            If DeclarationProduite(annee) IsNot Nothing Then Return " <span class=""rg-pill ok"">" & Server.HtmlEncode(L("prPill")) & "</span>"
            If _sansPaie Then Return ""
            Dim cle As String, cls As String
            If Date.Today <= New Date(annee, 12, 31) Then
                cle = "enCours" : cls = "an"
            ElseIf Date.Today <= New Date(annee + 1, 3, 15) Then
                cle = "aProduire" : cls = "af"
            Else
                cle = "enRetard" : cls = "rt"
            End If
            Return " <span class=""rg-pill " & cls & """>" & Server.HtmlEncode(L(cle)) & "</span>"
        End If
        Return " <span class=""rg-pill tr"" title=""" & Server.HtmlEncode(L("transmisTitre")) & """>" & Server.HtmlEncode(L("transmis")) & "</span>"
    End Function

    ' ---------- (T531) Déclaration produite dans Mon espace CNESST ----------

    Private _declProduite As New Dictionary(Of Integer, DataRow)
    ''' <summary>(T531) La déclaration produite de l'année (s1161), ou Nothing.</summary>
    Private Function DeclarationProduite(annee As Integer) As DataRow
        Dim r As DataRow = Nothing
        If _declProduite.TryGetValue(annee, r) Then Return r
        Try
            Dim p As New Collection
            p.Add(New SqlParameter("@CompanyGUID", Company))
            p.Add(New SqlParameter("@Annee", annee))
            Dim ds As DataSet = ExecuteSQLds("s1161GetDeclarationCnesst", p)
            If ds IsNot Nothing AndAlso ds.Tables.Count > 0 AndAlso ds.Tables(0).Rows.Count > 0 Then r = ds.Tables(0).Rows(0)
        Catch
        End Try
        _declProduite(annee) = r
        Return r
    End Function

    ''' <summary>
    ''' (T531) « Produire la déclaration » : le solde estimé en tête, cinq étapes numérotées (vertes une fois
    ''' produite) et, à l'étape 3, le numéro de confirmation de Mon espace CNESST avec « Marquer comme produite »
    ''' (s1160), puis « Enregistrer le numéro » et « Annuler » (s1162).
    ''' </summary>
    Private Function BlocProduire(annee As Integer, solde As Decimal) As String
        Dim H = Function(s As String) Server.HtmlEncode(s)
        Dim url As String = ParametreUrl("URL_CNESST_ESPACE")
        Dim dp As DataRow = DeclarationProduite(annee)
        Dim produite As Boolean = dp IsNot Nothing
        Dim terminee As Boolean = annee < Date.Today.Year
        Dim noConf As String = If(produite, Txt(dp("NumeroConfirmation")), "")
        Dim ech As New Date(annee + 1, 3, 15)
        Dim sb As New StringBuilder("<div class=""pr-boite"">")
        sb.Append("<div class=""pr-tete""><div><h4>").Append(H(String.Format(L("prTitre"), annee))).Append("</h4><p>").Append(H(String.Format(L("dsaEch"), DateLongue(ech)))).
           Append("</p></div><div class=""pr-mt").Append(If(solde < 0D, "", " du")).Append("""><span>").Append(H(L(If(solde < 0D, "prRembEst", "prSoldeEst")))).Append("</span><b>").
           Append(H(Montant(Math.Abs(solde)))).Append("</b></div></div><ol class=""pr-etapes"">")
        Dim Etape = Sub(fait As Boolean, titre As String, corps As String)
                        sb.Append("<li").Append(If(fait, " class=""fait""", "")).Append("><span class=""pr-n""></span><div><b>").Append(H(titre)).Append("</b>").Append(corps).Append("</div></li>")
                    End Sub
        Etape(produite, L("prE1"), "<p>" & H(L("prE1t")) & "</p>" &
              If(url = "", "", "<a class=""pr-lien"" href=""" & H(url) & """ target=""_blank"" rel=""noopener noreferrer"">" & H(L("lienEspace")) & " ↗</a>"))
        Etape(produite, L("prE2"), "<p>" & H(L("prE2t")) & "</p>")
        Dim c3 As New StringBuilder("<p>" & H(L("prE3t")) & "</p>")
        If terminee Then
            c3.Append("<div class=""pr-conf""><label for=""prNoConf"">").Append(H(L("prNo"))).Append("</label><input type=""text"" id=""prNoConf"" maxlength=""100"" autocomplete=""off"" value=""").
               Append(H(noConf)).Append(""" placeholder=""").Append(H(L("prNoPh"))).Append(""">")
            If produite Then
                c3.Append("<button type=""button"" class=""pr-b sec"" onclick=""").Append(H("prConfirmation(" & annee & ", false)")).Append(""">").Append(H(L("prEnregistrer"))).Append("</button>")
            Else
                c3.Append("<button type=""button"" class=""pr-b"" onclick=""").Append(H("prConfirmation(" & annee & ", true, " & HttpUtility.JavaScriptStringEncode(String.Format(L("prConf"), annee), True) & ")")).Append(""">").
                   Append(H(L("prMarquer"))).Append("</button>")
            End If
            c3.Append("</div>")
            If produite Then
                c3.Append("<p class=""pr-ok"">✓ ").Append(H(String.Format(L(If(noConf = "", "prFaiteSans", "prFaite")), CDate(dp("ProduiteLe")).ToString("yyyy-MM-dd"), noConf))).Append(" ")
                If noConf <> "" Then c3.Append("<button type=""button"" class=""rg-cp"" data-v=""").Append(H(noConf)).Append(""" data-ok=""").Append(H(L("copie"))).Append(""" onclick=""cnCopier(this)"">").Append(H(L("copier"))).Append("</button> ")
                c3.Append("<button type=""button"" class=""pr-annul"" onclick=""").Append(H("dsaEnvoyer(" & annee & ", " & HttpUtility.JavaScriptStringEncode(String.Format(L("prConfAnnuler"), annee), True) & ", 'btnAnnulerProduite')")).Append(""">").
                   Append(H(L("prAnnuler"))).Append("</button></p>")
            End If
        Else
            c3.Append("<p class=""pr-attente"">").Append(H(String.Format(L("prAttente"), annee + 1))).Append("</p>")
        End If
        Etape(produite, L("prE3"), c3.ToString())
        Etape(False, L("prE4"), "<p>" & H(L("prE4t")) & "</p>")
        Etape(False, L("prE5"), "<p>" & H(L("prE5t")) & "</p>")
        Return sb.Append("</ol></div>").ToString()
    End Function

    ''' <summary>(T531) Étape 3 : marquer produite avec le numéro de confirmation, ou corriger le numéro (s1160).</summary>
    Private Sub btnProduite_Click(sender As Object, e As EventArgs) Handles btnProduite.Click
        Dim annee As Integer
        If Not Integer.TryParse(hfAnnee.Value, annee) OrElse annee < 2000 OrElse annee >= Date.Today.Year Then
            Retour(annee, "err", L("msgAnnee"))
            Return
        End If
        Dim no As String = If(hfNoConfirmation.Value, "").Trim()
        hfNoConfirmation.Value = ""
        If no.Length > 100 Then no = no.Substring(0, 100)
        Try
            Dim p As New Collection
            p.Add(New SqlParameter("@CompanyGUID", Company))
            p.Add(New SqlParameter("@Annee", annee))
            p.Add(New SqlParameter("@NumeroConfirmation", If(no = "", CObj(DBNull.Value), no)))
            p.Add(New SqlParameter("@UserId", UserId))
            ExecuteSQLds("s1160MarquerDeclarationCnesst", p)
            Retour(annee, "ok", "")
        Catch ex As Exception
            Retour(annee, "err", L("msgErreur") & ex.Message)
        End Try
    End Sub

    ''' <summary>(T531) Retirer la marque « produite » (s1162).</summary>
    Private Sub btnAnnulerProduite_Click(sender As Object, e As EventArgs) Handles btnAnnulerProduite.Click
        Dim annee As Integer
        If Not Integer.TryParse(hfAnnee.Value, annee) OrElse annee < 2000 Then
            Retour(annee, "err", L("msgAnnee"))
            Return
        End If
        Try
            Dim p As New Collection
            p.Add(New SqlParameter("@CompanyGUID", Company))
            p.Add(New SqlParameter("@Annee", annee))
            ExecuteSQLds("s1162AnnulerDeclarationCnesst", p)
            Retour(annee, "ok", "")
        Catch ex As Exception
            Retour(annee, "err", L("msgErreur") & ex.Message)
        End Try
    End Sub

    Private Function CarteDeclaration(annee As Integer, Optional avecTransmission As Boolean = True) As String
        Dim ech As New Date(annee + 1, 3, 15)
        Dim url As String = ParametreUrl("URL_CNESST_ESPACE")
        Dim sb As New StringBuilder("<div class=""rg-carte""><h2>")
        sb.Append(Server.HtmlEncode(String.Format(L("dsa"), annee))).Append(PillTransmis(annee)).Append("</h2>")
        sb.Append("<p class=""rg-info").Append(If(ech < Date.Today, "", "")).Append(""">").Append(Server.HtmlEncode(String.Format(L("dsaEch"), DateLongue(ech)))).Append("</p>")
        sb.Append("<p class=""rg-info"">").Append(Server.HtmlEncode(L("dsaTexte"))).Append("</p>")
        sb.Append("<div class=""rg-actions"">")
        If url <> "" Then
            sb.Append("<a class=""rg-btn"" href=""").Append(Server.HtmlEncode(url)).Append(""" target=""_blank"" rel=""noopener noreferrer"">")
            sb.Append(Server.HtmlEncode(L("lienEspace"))).Append(" ↗</a>")
        End If
        ' Documentation de la déclaration, dans une fenêtre
        sb.Append("<button type=""button"" class=""rg-btn sec"" onclick=""dsaDocOuvrir()"">").Append(Server.HtmlEncode(L("docBouton"))).Append("</button>")
        sb.Append("</div>").Append(If(avecTransmission, BlocTransmission(annee), "")).Append("</div>")
        sb.Append(DocDeclaration(annee, ech, url))
        Return sb.ToString()
    End Function

    ''' <summary>
    ''' La fenêtre « Pourquoi produire la Déclaration des salaires ? » : à quoi elle sert (cotisation
    ''' réelle, ajustement des versements, taux de l'année suivante, unités de classification, couverture
    ''' des employés), l'échéance, le retard, et comment la préparer avec cette page.
    ''' </summary>
    Private Function DocDeclaration(annee As Integer, ech As Date, url As String) As String
        Dim sb As New StringBuilder("<div id=""dsaDoc"" class=""rm-voile"" hidden><div class=""rm-boite rm-large"" role=""dialog"" aria-modal=""true"" aria-labelledby=""dsaDocTitre"">")
        sb.Append("<div class=""rm-tete""><span id=""dsaDocTitre"">").Append(Server.HtmlEncode(L("docTitre"))).Append("</span>")
        sb.Append("<button type=""button"" class=""rm-x"" onclick=""dsaDocFermer()"" aria-label=""").Append(Server.HtmlEncode(L("docFermer"))).Append(""">✕</button></div>")
        sb.Append("<div class=""rm-corps rg-doc"">")
        sb.Append("<p class=""rg-doc-intro"">").Append(Server.HtmlEncode(L("docIntro"))).Append("</p>")
        For i As Integer = 1 To 6
            sb.Append("<h3>").Append(Server.HtmlEncode(L("docT" & i))).Append("</h3><p>").Append(Server.HtmlEncode(String.Format(L("docP" & i), annee, DateLongue(ech), annee + 1))).Append("</p>")
        Next
        sb.Append("<h3>").Append(Server.HtmlEncode(L("docT7"))).Append("</h3><ol>")
        For i As Integer = 1 To 5
            sb.Append("<li>").Append(Server.HtmlEncode(String.Format(L("docE" & i), annee, DateLongue(ech), annee + 1))).Append("</li>")
        Next
        sb.Append("</ol></div><div class=""rm-pied"">")
        If url <> "" Then
            sb.Append("<a class=""rm-b sec"" href=""").Append(Server.HtmlEncode(url)).Append(""" target=""_blank"" rel=""noopener noreferrer"">").Append(Server.HtmlEncode(L("lienEspace"))).Append(" ↗</a>")
        End If
        sb.Append("<button type=""button"" class=""rm-b"" onclick=""dsaDocFermer()"">").Append(Server.HtmlEncode(L("docFermer"))).Append("</button></div></div></div>")
        Return sb.ToString()
    End Function

    Private Function Kpi(libelle As String, val As String) As String
        Return "<div><span>" & Server.HtmlEncode(libelle) & "</span><b>" & Server.HtmlEncode(val) & "</b></div>"
    End Function

    Private Function ParametreUrl(cle As String) As String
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

    Private Function Culture() As CultureInfo
        Return CultureInfo.GetCultureInfo(If(CurrentLang = "en", "en-CA", If(CurrentLang = "es", "es-ES", "fr-CA")))
    End Function
    Private Function DateLongue(d As Date) As String
        Return d.ToString(If(CurrentLang = "en", "MMMM d, yyyy", "d MMMM yyyy"), Culture())
    End Function
    Private Shared Function Montant(m As Decimal) As String
        Return m.ToString("N2", CultureInfo.GetCultureInfo("fr-CA")) & " $"
    End Function
    Private Shared Function Txt(o As Object) As String
        Return If(o Is Nothing OrElse IsDBNull(o), "", Convert.ToString(o).Trim())
    End Function
    Private Shared Function Dcm(o As Object) As Decimal
        Return If(o Is Nothing OrElse IsDBNull(o), 0D, Convert.ToDecimal(o))
    End Function

    Private Shared Function Choose3(lang As String, fr As String, en As String, es As String) As String
        Select Case lang
            Case "en" : Return en
            Case "es" : Return es
            Case Else : Return fr
        End Select
    End Function

    Protected Function L(key As String) As String
        Dim lang As String = CurrentLang
        Select Case key
            Case "titre" : Return Choose3(lang, "CNESST", "CNESST", "CNESST")
            Case "sous" : Return Choose3(lang, "La cotisation à la CNESST calculée sur vos paies, les versements périodiques payés et la Déclaration des salaires.", "The CNESST premium calculated on your payrolls, the periodic payments made and the Statement of wages.", "La cotización a la CNESST calculada en sus nóminas, los pagos periódicos efectuados y la Declaración de salarios.")
            Case "sansPaie" : Return Choose3(lang, "Aucune paie n’est tenue pour cette compagnie dans 60secPaie : la cotisation ne peut pas être calculée ici.", "No payroll is kept for this company in 60secPaie: the premium cannot be calculated here.", "No se lleva nómina para esta empresa en 60secPaie: la cotización no puede calcularse aquí.")
            Case "annee" : Return Choose3(lang, "Année :", "Year:", "Año:")
            Case "sommaire" : Return Choose3(lang, "Cotisation {0}", "{0} premium", "Cotización {0}")
            Case "kTaux" : Return Choose3(lang, "Taux de versement périodique", "Periodic payment rate", "Tasa de pago periódico")
            Case "kAssurable" : Return Choose3(lang, "Salaire assurable", "Insurable earnings", "Salario asegurable")
            Case "kCotisation" : Return Choose3(lang, "Cotisation calculée sur les paies", "Premium calculated on pays", "Cotización calculada en las nóminas")
            Case "kPayes" : Return Choose3(lang, "Versements payés (remises Revenu Québec)", "Payments made (Revenu Québec remittances)", "Pagos efectuados (remesas Revenu Québec)")
            Case "kEcart" : Return Choose3(lang, "Écart", "Difference", "Diferencia")
            Case "noteVersements" : Return Choose3(lang, "Les versements périodiques à la CNESST se paient à Revenu Québec, avec les retenues à la source :", "Periodic CNESST payments are paid to Revenu Québec, with source deductions:", "Los pagos periódicos a la CNESST se pagan a Revenu Québec, con las retenciones:")
            Case "lienRemises" : Return Choose3(lang, "Remises DAS", "Source deduction remittances", "Remesas de retenciones")
            Case "dsa" : Return Choose3(lang, "Déclaration des salaires {0}", "{0} Statement of wages", "Declaración de salarios {0}")
            Case "dsaEch" : Return Choose3(lang, "À produire avant le {0}", "To file by {0}", "A presentar antes del {0}")
            Case "o1" : Return Choose3(lang, "Détail de la cotisation", "Premium details", "Detalle de la cotización")
            Case "o2" : Return Choose3(lang, "Votre déclaration, ligne par ligne", "Your statement, line by line", "Su declaración, línea por línea")
            Case "o3" : Return Choose3(lang, "Détail des paies", "Pay details", "Detalle de las nóminas")
            ' (T531) Produire la Déclaration des salaires
            Case "prPill" : Return Choose3(lang, "Produite", "Filed", "Presentada")
            Case "prTitre" : Return Choose3(lang, "Produire la Déclaration des salaires {0}", "File the {0} Statement of wages", "Presentar la Declaración de salarios {0}")
            Case "prSoldeEst" : Return Choose3(lang, "Solde estimé à payer", "Estimated balance owing", "Saldo estimado a pagar")
            Case "prRembEst" : Return Choose3(lang, "Remboursement estimé", "Estimated refund", "Reembolso estimado")
            Case "prE1" : Return Choose3(lang, "Ouvrez Mon espace CNESST", "Open My CNESST space", "Abra Mon espace CNESST")
            Case "prE1t" : Return Choose3(lang, "Choisissez « Déclaration des salaires » pour l’année visée.", "Choose ""Statement of wages"" for the year.", "Elija «Declaración de salarios» para el año.")
            Case "prE2" : Return Choose3(lang, "Recopiez les salaires", "Enter the wages", "Copie los salarios")
            Case "prE2t" : Return Choose3(lang, "Le salaire assurable de l’année, par unité de classification, depuis le tableau ci-dessous (boutons « Copier »).", "The insurable wages of the year, by classification unit, from the table below (""Copy"" buttons).", "El salario asegurable del año, por unidad de clasificación, desde la tabla de abajo (botones «Copiar»).")
            Case "prE3" : Return Choose3(lang, "Transmettez et notez la confirmation", "Submit and note the confirmation", "Transmita y anote la confirmación")
            Case "prE3t" : Return Choose3(lang, "Transmettez la déclaration, puis inscrivez ici le numéro de confirmation affiché par Mon espace CNESST.", "Submit the statement, then enter here the confirmation number shown by My CNESST space.", "Transmita la declaración y luego ingrese aquí el número de confirmación que muestra Mon espace CNESST.")
            Case "prNo" : Return Choose3(lang, "Numéro de confirmation", "Confirmation number", "Número de confirmación")
            Case "prNoPh" : Return Choose3(lang, "ex. : 1234567890", "e.g. 1234567890", "p. ej.: 1234567890")
            Case "prMarquer" : Return Choose3(lang, "Marquer comme produite", "Mark as filed", "Marcar como presentada")
            Case "prEnregistrer" : Return Choose3(lang, "Enregistrer le numéro", "Save the number", "Guardar el número")
            Case "prConf" : Return Choose3(lang, "Marquer la Déclaration des salaires {0} comme produite dans Mon espace CNESST ?", "Mark the {0} Statement of wages as filed in My CNESST space?", "¿Marcar la Declaración de salarios {0} como presentada en Mon espace CNESST?")
            Case "prFaite" : Return Choose3(lang, "Déclaration produite le {0} · confirmation {1}", "Statement filed on {0} · confirmation {1}", "Declaración presentada el {0} · confirmación {1}")
            Case "prFaiteSans" : Return Choose3(lang, "Déclaration produite le {0}. Ajoutez le numéro de confirmation pour vos dossiers.", "Statement filed on {0}. Add the confirmation number for your records.", "Declaración presentada el {0}. Agregue el número de confirmación para sus registros.")
            Case "prAnnuler" : Return Choose3(lang, "Annuler", "Undo", "Anular")
            Case "prConfAnnuler" : Return Choose3(lang, "Retirer la marque « produite » de la Déclaration des salaires {0} ? Le numéro de confirmation sera effacé.", "Remove the ""filed"" mark from the {0} Statement of wages? The confirmation number will be erased.", "¿Quitar la marca «presentada» de la Declaración de salarios {0}? El número de confirmación se borrará.")
            Case "prAttente" : Return Choose3(lang, "Disponible à partir du 1er janvier {0}, une fois l’année terminée.", "Available from January 1, {0}, once the year is over.", "Disponible a partir del 1 de enero de {0}, una vez terminado el año.")
            Case "prE4" : Return Choose3(lang, "Recevez l’avis de cotisation", "Receive the assessment notice", "Reciba el aviso de cotización")
            Case "prE4t" : Return Choose3(lang, "La CNESST calcule la cotisation réelle de l’année et la compare aux versements périodiques : l’avis indique le solde à payer ou le remboursement.", "The CNESST calculates the actual premium for the year and compares it with the periodic payments: the notice shows the balance owing or the refund.", "La CNESST calcula la cotización real del año y la compara con los pagos periódicos: el aviso indica el saldo a pagar o el reembolso.")
            Case "prE5" : Return Choose3(lang, "Payez le solde ou confirmez le remboursement", "Pay the balance or confirm the refund", "Pague el saldo o confirme el reembolso")
            Case "prE5t" : Return Choose3(lang, "Un solde se paie comme un versement (onglet « Comment payer »). Un remboursement se confirme avec « Marquer le remboursement reçu » ou, s’il est dans le relevé bancaire, dans la carte « Remboursements de la CNESST ».", "A balance is paid like a payment (""How to pay"" tab). A refund is confirmed with ""Mark the refund received"" or, if it is in the bank statement, in the ""CNESST refunds"" card.", "Un saldo se paga como un pago (pestaña «Cómo pagar»). Un reembolso se confirma con «Marcar el reembolso recibido» o, si está en el estado de cuenta, en la tarjeta «Reembolsos de la CNESST».")
            Case "enCours" : Return Choose3(lang, "En cours", "In progress", "En curso")
            Case "aProduire" : Return Choose3(lang, "À produire", "To file", "Por presentar")
            Case "enRetard" : Return Choose3(lang, "En retard", "Overdue", "Atrasado")
            Case "transmis" : Return Choose3(lang, "Transmis", "Filed", "Transmitido")
            Case "transmisTitre" : Return Choose3(lang, "Déclaration des salaires transmise à la CNESST ; le solde se paie selon l’avis de cotisation", "Statement of wages filed with the CNESST; the balance is paid according to the assessment notice", "Declaración de salarios transmitida a la CNESST; el saldo se paga según el aviso de cotización")
            Case "o4" : Return Choose3(lang, "Comment payer", "How to pay", "Cómo pagar")
            ' (T533) « Payer par votre banque en ligne » en étapes
            Case "pbTitre" : Return Choose3(lang, "Payer par votre banque en ligne", "Pay through your online banking", "Pagar en su banca en línea")
            Case "pbSous" : Return Choose3(lang, "Cotisation {0} · selon les paies", "{0} premium · based on the pays", "Cotización {0} · según las nóminas")
            Case "pbE1" : Return Choose3(lang, "Produisez la Déclaration des salaires", "File the Statement of wages", "Presente la Declaración de salarios")
            Case "pbE1t" : Return Choose3(lang, "Recopiez dans Mon espace CNESST les salaires de l’onglet « Votre déclaration, ligne par ligne ». La CNESST envoie ensuite l’avis de cotisation avec le solde réel.", "Enter in My CNESST space the wages from the ""Your return, line by line"" tab. The CNESST then sends the assessment notice with the actual balance.", "Copie en Mon espace CNESST los salarios de la pestaña «Su declaración, línea por línea». La CNESST envía luego el aviso de cotización con el saldo real.")
            Case "pbE2" : Return Choose3(lang, "Ajoutez le bénéficiaire dans votre banque", "Add the payee in your bank", "Agregue el beneficiario en su banco")
            Case "pbE2t" : Return Choose3(lang, "Une seule fois : cherchez-le dans la liste des fournisseurs de votre banque (le nom exact varie).", "Only once: look for it in your bank’s payee list (the exact name varies).", "Solo una vez: búsquelo en la lista de beneficiarios de su banco (el nombre exacto varía).")
            Case "pbPayee" : Return Choose3(lang, "CNESST", "CNESST", "CNESST")
            Case "pbE3" : Return Choose3(lang, "Inscrivez votre numéro de dossier CNESST", "Enter your CNESST file number", "Ingrese su número de expediente CNESST")
            Case "pbE3t" : Return Choose3(lang, "Il figure sur l’avis de cotisation et dans Mon espace CNESST : c’est le numéro de compte du bénéficiaire dans votre banque.", "It is on the assessment notice and in My CNESST space: it is the payee account number in your bank.", "Figura en el aviso de cotización y en Mon espace CNESST: es el número de cuenta del beneficiario en su banco.")
            Case "pbE4" : Return Choose3(lang, "Payez le solde de l’avis", "Pay the notice balance", "Pague el saldo del aviso")
            Case "pbE4t" : Return Choose3(lang, "Le montant à payer est celui de l’avis de cotisation ; voici le solde estimé selon vos paies.", "The amount to pay is the one on the assessment notice; here is the estimated balance from your pays.", "El monto a pagar es el del aviso de cotización; este es el saldo estimado según sus nóminas.")
            Case "pbAussi" : Return Choose3(lang, "Vous pouvez aussi payer en ligne dans", "You can also pay online in", "También puede pagar en línea en")
            Case "pbE5" : Return Choose3(lang, "Rapprochez le paiement", "Reconcile the payment", "Concilie el pago")
            Case "pbE5t" : Return Choose3(lang, "Quand le retrait paraît dans le relevé bancaire, il est détecté ici (« Paiement détecté ») et se rapproche en un clic.", "When the withdrawal shows in the bank statement, it is detected here (""Payment detected"") and reconciled in one click.", "Cuando el retiro aparece en el estado de cuenta, se detecta aquí («Pago detectado») y se concilia en un clic.")
            Case "pbAutres" : Return Choose3(lang, "Autres façons de payer", "Other ways to pay", "Otras formas de pagar")
            Case "cpBesoin" : Return Choose3(lang, "Ce qu’il vous faut", "What you need", "Lo que necesita")
            Case "detTitre" : Return Choose3(lang, "Paiement à la CNESST détecté dans votre relevé bancaire", "CNESST payment found in your bank statement", "Pago a la CNESST detectado en su estado de cuenta")
            Case "detEgal" : Return Choose3(lang, "Ce retrait correspond au solde estimé de l’année : le solde semble payé. Rapprochez la ligne dans le relevé bancaire.", "This withdrawal matches the year’s estimated balance: the balance appears to be paid. Reconcile the line in the bank statement.", "Este retiro corresponde al saldo estimado del año: el saldo parece pagado. Concilie la línea en el estado de cuenta.")
            Case "detDiff" : Return Choose3(lang, "Ce retrait ne correspond pas au solde estimé : c’est normal si l’avis de cotisation de la CNESST indique un autre montant. Rapprochez la ligne dans le relevé bancaire.", "This withdrawal does not match the estimated balance: that is normal if the CNESST assessment notice shows another amount. Reconcile the line in the bank statement.", "Este retiro no corresponde al saldo estimado: es normal si el aviso de cotización de la CNESST indica otro monto. Concilie la línea en el estado de cuenta.")
            Case "detLien" : Return Choose3(lang, "Ouvrir le relevé bancaire", "Open the bank statement", "Abrir el estado de cuenta")
            Case "cpSolde" : Return Choose3(lang, "Solde estimé à payer", "Estimated balance to pay", "Saldo estimado a pagar")
            ' (T526) Remboursement de la CNESST
            Case "cpRemb" : Return Choose3(lang, "Remboursement estimé à recevoir", "Estimated refund to receive", "Reembolso estimado por recibir")
            Case "rbTitre" : Return Choose3(lang, "Remboursement de la CNESST à recevoir", "CNESST refund to receive", "Reembolso de la CNESST por recibir")
            Case "rbDetTitre" : Return Choose3(lang, "Remboursement de la CNESST détecté dans votre relevé bancaire", "CNESST refund found in your bank statement", "Reembolso de la CNESST detectado en su estado de cuenta")
            Case "rbEstime" : Return Choose3(lang, "Les versements périodiques dépassent la cotisation calculée sur les paies : un remboursement d’environ {0} est à recevoir. Le montant réel est celui de l’avis de cotisation de la CNESST.", "The periodic payments exceed the premium calculated on the pays: a refund of about {0} is to be received. The actual amount is the one on the CNESST notice of assessment.", "Los pagos periódicos superan la cotización calculada en las nóminas: hay un reembolso de unos {0} por recibir. El monto real es el del aviso de cotización de la CNESST.")
            Case "rbAttente" : Return Choose3(lang, "Produisez la Déclaration des salaires ; la CNESST envoie ensuite l’avis de cotisation et verse le remboursement. À son arrivée, marquez-le reçu.", "File the Statement of wages; the CNESST then sends the notice of assessment and pays the refund. When it arrives, mark it as received.", "Presente la Declaración de salarios; la CNESST envía luego el aviso de cotización y paga el reembolso. Cuando llegue, márquelo como recibido.")
            Case "rbDetNote" : Return Choose3(lang, "Confirmez la réception : l’ERP passe l’écriture (Banque au débit, CNESST à payer au crédit) à la date du dépôt et rapproche la ligne du relevé.", "Confirm the receipt: the ERP posts the entry (Bank debit, CNESST payable credit) on the deposit date and reconciles the statement line.", "Confirme la recepción: el ERP registra el asiento (Banco al débito, CNESST por pagar al crédito) en la fecha del depósito y concilia la línea del estado de cuenta.")
            Case "rbMarquer" : Return Choose3(lang, "Marquer le remboursement reçu", "Mark the refund as received", "Marcar el reembolso como recibido")
            ' (T529) Carte « Remboursements de la CNESST » (toutes années)
            Case "rlTitre" : Return Choose3(lang, "Remboursements de la CNESST", "CNESST refunds", "Reembolsos de la CNESST")
            Case "rlAide" : Return Choose3(lang, "Toutes années confondues : les dépôts de la CNESST du relevé bancaire pas encore rapprochés, et les remboursements déjà reçus.", "All years: the CNESST deposits in the bank statement not yet reconciled, and the refunds already received.", "Todos los años: los depósitos de la CNESST del estado de cuenta aún no conciliados y los reembolsos ya recibidos.")
            Case "rlDepots" : Return Choose3(lang, "Dépôts de la CNESST à relier", "CNESST deposits to match", "Depósitos de la CNESST por relacionar")
            Case "rlAnnee" : Return Choose3(lang, "Année remboursée :", "Year refunded:", "Año reembolsado:")
            Case "rlDejaRecu" : Return Choose3(lang, "déjà reçu", "already received", "ya recibido")
            Case "rlDepotsNote" : Return Choose3(lang, "Choisissez l’année que le dépôt rembourse (celle de l’avis de cotisation), puis confirmez la réception : l’écriture est passée au montant du dépôt, à sa date, et la ligne du relevé est rapprochée.", "Choose the year the deposit refunds (the one on the assessment notice), then confirm the receipt: the entry is posted at the deposit amount and date, and the statement line is reconciled.", "Elija el año que reembolsa el depósito (el del aviso de cotización) y confirme la recepción: el asiento se registra al monto y fecha del depósito, y la línea del estado de cuenta se concilia.")
            Case "rlRecus" : Return Choose3(lang, "Remboursements reçus", "Refunds received", "Reembolsos recibidos")
            Case "rlVide" : Return Choose3(lang, "Aucun remboursement de la CNESST reçu pour le moment.", "No CNESST refund received yet.", "Ningún reembolso de la CNESST recibido por ahora.")
            Case "rlHAnnee" : Return Choose3(lang, "Année", "Year", "Año")
            Case "rlHRecuLe" : Return Choose3(lang, "Reçu le", "Received on", "Recibido el")
            Case "rlHRef" : Return Choose3(lang, "Référence", "Reference", "Referencia")
            Case "rlHStatut" : Return Choose3(lang, "Statut", "Status", "Estado")
            Case "rlStRecu" : Return Choose3(lang, "Reçu", "Received", "Recibido")
            Case "rlStRapproche" : Return Choose3(lang, "Reçu et rapproché", "Received and reconciled", "Recibido y conciliado")
            Case "rlStAnnule" : Return Choose3(lang, "Annulé", "Cancelled", "Anulado")
            Case "rbAvecDepot" : Return Choose3(lang, "Confirmer la réception avec ce dépôt", "Confirm the receipt with this deposit", "Confirmar la recepción con este depósito")
            Case "rbBoiteTitre" : Return Choose3(lang, "Confirmer la réception du remboursement", "Confirm the refund received", "Confirmar la recepción del reembolso")
            Case "rbIntro" : Return Choose3(lang, "Vous allez marquer le remboursement de la CNESST comme reçu. Cette action :", "You are about to mark the CNESST refund as received. This action:", "Va a marcar el reembolso de la CNESST como recibido. Esta acción:")
            Case "rbLi1" : Return Choose3(lang, "créera l’écriture de réception (1010 Banque au débit, 2345 CNESST à payer au crédit)", "will create the receipt entry (1010 Bank debit, 2345 CNESST payable credit)", "creará el asiento de recepción (1010 Banco al débito, 2345 CNESST por pagar al crédito)")
            Case "rbLi2" : Return Choose3(lang, "rapprochera la ligne du relevé bancaire, si vous partez d’un dépôt détecté", "will reconcile the bank statement line, if you start from a detected deposit", "conciliará la línea del estado de cuenta, si parte de un depósito detectado")
            Case "rbMontantAvis" : Return Choose3(lang, "Montant reçu (selon l’avis)", "Amount received (per the notice)", "Monto recibido (según el aviso)")
            Case "rbDate" : Return Choose3(lang, "Date de réception", "Date received", "Fecha de recepción")
            Case "rbRef" : Return Choose3(lang, "Référence (facultatif)", "Reference (optional)", "Referencia (opcional)")
            Case "rbFermer" : Return Choose3(lang, "Annuler", "Cancel", "Cancelar")
            Case "rbConfirmer" : Return Choose3(lang, "Confirmer la réception", "Confirm the receipt", "Confirmar la recepción")
            Case "rbRecuTitre" : Return Choose3(lang, "Remboursement de la CNESST reçu le {0}", "CNESST refund received on {0}", "Reembolso de la CNESST recibido el {0}")
            Case "rbMontant" : Return Choose3(lang, "Montant reçu", "Amount received", "Monto recibido")
            Case "rbRapproche" : Return Choose3(lang, "L’écriture de réception est passée et rapprochée du relevé bancaire.", "The receipt entry is posted and reconciled with the bank statement.", "El asiento de recepción está registrado y conciliado con el estado de cuenta.")
            Case "rbNonRapproche" : Return Choose3(lang, "L’écriture de réception est passée ; rapprochez le dépôt dans le relevé bancaire.", "The receipt entry is posted; reconcile the deposit in the bank statement.", "El asiento de recepción está registrado; concilie el depósito en el estado de cuenta.")
            Case "rbAnnuler" : Return Choose3(lang, "Annuler la réception", "Cancel the receipt", "Anular la recepción")
            Case "rbConfAnnuler" : Return Choose3(lang, "Annuler la réception du remboursement CNESST {0} ? L’écriture sera extournée (retirée des livres) et le dépôt redeviendra à rapprocher.", "Cancel the receipt of the {0} CNESST refund? The entry will be reversed (removed from the books) and the deposit will be back to reconcile.", "¿Anular la recepción del reembolso CNESST {0}? El asiento se anulará (saldrá de los libros) y el depósito volverá a estar por conciliar.")
            Case "rbInvalide" : Return Choose3(lang, "Montant ou date invalide.", "Invalid amount or date.", "Monto o fecha no válidos.")
            Case "cpRien" : Return Choose3(lang, "rien à payer selon les paies (versements suffisants)", "nothing to pay according to the pays (payments sufficient)", "nada que pagar según las nóminas (pagos suficientes)")
            Case "cpSoldeNote" : Return Choose3(lang, "Le solde réel est celui de l’avis de cotisation que la CNESST envoie après la Déclaration des salaires : payez ce montant-là, avec votre numéro de dossier CNESST.", "The actual balance is the one on the assessment notice the CNESST sends after the Statement of wages: pay that amount, with your CNESST file number.", "El saldo real es el del aviso de cotización que la CNESST envía después de la Declaración de salarios: pague ese monto, con su número de expediente CNESST.")
            Case "cpLienEspace" : Return Choose3(lang, "Ouvrir Mon espace CNESST", "Open Mon espace CNESST", "Abrir Mon espace CNESST")
            Case "uniteAide" : Return Choose3(lang, "Recopiez le salaire assurable de chaque unité dans Mon espace CNESST (bouton Copier).", "Copy each unit’s insurable earnings into Mon espace CNESST (Copy button).", "Copie el salario asegurable de cada unidad en Mon espace CNESST (botón Copiar).")
            Case "parPaie" : Return Choose3(lang, "Par paie", "By pay", "Por nómina")
            Case "pDate" : Return Choose3(lang, "Date de paie", "Pay date", "Fecha de pago")
            Case "pPeriode" : Return Choose3(lang, "Période de paie", "Pay period", "Período de pago")
            Case "copier" : Return Choose3(lang, "Copier", "Copy", "Copiar")
            Case "copie" : Return Choose3(lang, "Copié", "Copied", "Copiado")
            Case "transTitre" : Return Choose3(lang, "Transmission à la CNESST", "Filing with the CNESST", "Transmisión a la CNESST")
            Case "transLe" : Return Choose3(lang, "Transmise le {0} (simulation : envoyée par courriel à {1}, rien n’a été transmis à la CNESST).", "Filed on {0} (simulation: emailed to {1}; nothing was sent to the CNESST).", "Transmitida el {0} (simulación: enviada por correo a {1}; nada se transmitió a la CNESST).")
            Case "confNo" : Return Choose3(lang, "Numéro de confirmation", "Confirmation number", "Número de confirmación")
            Case "codePai" : Return Choose3(lang, "Code de paiement", "Payment code", "Código de pago")
            Case "transApres" : Return Choose3(lang, "La déclaration {0} pourra être transmise une fois l’année terminée.", "The {0} return can be filed once the year has ended.", "La declaración {0} podrá transmitirse una vez terminado el año.")
            Case "transAide" : Return Choose3(lang, "Envoie la déclaration (salaire assurable et cotisation par unité, versements et solde) et reçoit un numéro de confirmation et un code de paiement. En attendant l’autorisation, c’est une simulation : la déclaration part par courriel.", "Sends the return (insurable earnings and premium by unit, payments and balance) and receives a confirmation number and a payment code. Until it is authorized, this is a simulation: the return is sent by email.", "Envía la declaración (salario asegurable y cotización por unidad, pagos y saldo) y recibe un número de confirmación y un código de pago. Hasta la autorización, es una simulación: la declaración se envía por correo.")
            Case "transmettre" : Return Choose3(lang, "Transmettre à la CNESST", "File with the CNESST", "Transmitir a la CNESST")
            Case "transConf" : Return Choose3(lang, "Transmettre la Déclaration des salaires {0} à la CNESST ? Simulation : elle sera envoyée par courriel à {1}, avec un numéro de confirmation et un code de paiement fictifs.", "File the {0} Declaration of wages with the CNESST? Simulation: it will be emailed to {1}, with a mock confirmation number and payment code.", "¿Transmitir la Declaración de salarios {0} a la CNESST? Simulación: se enviará por correo a {1}, con un número de confirmación y un código de pago ficticios.")
            Case "reinit" : Return Choose3(lang, "Réinitialiser (test)", "Reset (test)", "Restablecer (prueba)")
            Case "reinitTitre" : Return Choose3(lang, "Pour les tests seulement", "For testing only", "Solo para pruebas")
            Case "reinitConf" : Return Choose3(lang, "Réinitialiser cette déclaration pour un test ? La transmission (simulation) est annulée : vous pourrez la transmettre de nouveau, avec de nouveaux numéros.", "Reset this return for a test? The (simulated) filing is cancelled: you can file it again, with new numbers.", "¿Restablecer esta declaración para una prueba? La transmisión (simulación) se anula: podrá transmitirla de nuevo, con números nuevos.")
            Case "msgTransmise" : Return Choose3(lang, "Déclaration transmise (simulation) : confirmation {0}, code de paiement {1}.", "Return filed (simulation): confirmation {0}, payment code {1}.", "Declaración transmitida (simulación): confirmación {0}, código de pago {1}.")
            Case "msgDejaTransmise" : Return Choose3(lang, "Déjà transmise : confirmation {0}, code de paiement {1}.", "Already filed: confirmation {0}, payment code {1}.", "Ya transmitida: confirmación {0}, código de pago {1}.")
            Case "msgReinit" : Return Choose3(lang, "Réinitialisée : vous pouvez transmettre cette déclaration de nouveau.", "Reset: you can file this return again.", "Restablecida: puede transmitir esta declaración de nuevo.")
            Case "msgAnnee" : Return Choose3(lang, "Année invalide.", "Invalid year.", "Año no válido.")
            Case "transEnCours" : Return Choose3(lang, "Attention : l’année n’est pas terminée ; la vraie déclaration se produit après le 31 décembre (permis ici parce que c’est une simulation).", "Note: the year has not ended; the real return is filed after December 31 (allowed here because this is a simulation).", "Atención: el año no ha terminado; la declaración real se presenta después del 31 de diciembre (permitido aquí porque es una simulación).")
            Case "msgRienDsa" : Return Choose3(lang, "Aucune paie au Québec pour cette année : rien à déclarer.", "No Québec pays for this year: nothing to report.", "Ninguna nómina en Quebec este año: nada que declarar.")
            Case "msgErreur" : Return Choose3(lang, "Erreur : ", "Error: ", "Error: ")
            Case "dsaTexte" : Return Choose3(lang, "Déclarez dans Mon espace CNESST le salaire assurable de l’année, par unité de classification (tableau ci-dessous). La CNESST établit ensuite la cotisation réelle et l’ajuste selon les versements périodiques.", "Report the year’s insurable earnings by classification unit (table below) in Mon espace CNESST. The CNESST then sets the actual premium and adjusts it against the periodic payments.", "Declare en Mon espace CNESST el salario asegurable del año, por unidad de clasificación (tabla abajo). La CNESST fija luego la cotización real y la ajusta según los pagos periódicos.")
            Case "lienEspace" : Return Choose3(lang, "Ouvrir Mon espace CNESST", "Open Mon espace CNESST", "Abrir Mon espace CNESST")
            Case "docBouton" : Return Choose3(lang, "Pourquoi cette déclaration ?", "Why this statement?", "¿Por qué esta declaración?")
            Case "docFermer" : Return Choose3(lang, "Fermer", "Close", "Cerrar")
            Case "docTitre" : Return Choose3(lang, "Pourquoi produire la Déclaration des salaires ?", "Why file the Statement of wages?", "¿Por qué presentar la Declaración de salarios?")
            Case "docIntro" : Return Choose3(lang, "Pendant l’année, vous payez la CNESST par versements périodiques, avec vos remises à Revenu Québec. Ces versements ne sont qu’une estimation : la Déclaration des salaires donne à la CNESST les vrais chiffres de l’année, et c’est elle qui fixe ce que vous devez réellement.", "During the year, you pay the CNESST through periodic payments, with your Revenu Québec remittances. These payments are only an estimate: the Statement of wages gives the CNESST the year’s actual figures, and it sets what you really owe.", "Durante el año, usted paga a la CNESST mediante pagos periódicos, con sus remesas a Revenu Québec. Esos pagos son solo una estimación: la Declaración de salarios da a la CNESST las cifras reales del año, y fija lo que usted debe realmente.")
            Case "docT1" : Return Choose3(lang, "1. Établir la cotisation réelle de {0}", "1. Set the actual {0} premium", "1. Fijar la cotización real de {0}")
            Case "docP1" : Return Choose3(lang, "Les versements périodiques sont calculés avec un taux provisoire. La CNESST ne voit pas vos paies : elle a besoin de votre salaire assurable réel de {0} pour calculer la cotisation exacte. Elle la compare ensuite aux versements déjà payés : si vous avez trop payé, elle vous crédite la différence ; sinon, elle vous la facture sur votre avis de cotisation.", "Periodic payments are calculated with a provisional rate. The CNESST does not see your payroll: it needs your actual {0} insurable earnings to calculate the exact premium. It then compares it with the payments already made: if you overpaid, it credits you the difference; otherwise, it bills it on your notice of assessment.", "Los pagos periódicos se calculan con una tasa provisional. La CNESST no ve sus nóminas: necesita su salario asegurable real de {0} para calcular la cotización exacta. Luego la compara con los pagos ya efectuados: si pagó de más, le acredita la diferencia; si no, se la factura en su aviso de cotización.")
            Case "docT2" : Return Choose3(lang, "2. Préparer la cotisation de {2}", "2. Prepare the {2} premium", "2. Preparar la cotización de {2}")
            Case "docP2" : Return Choose3(lang, "La déclaration contient aussi une estimation de vos salaires de {2}. La CNESST s’en sert pour fixer votre taux de versement périodique de cette année-là : une bonne estimation évite un gros rattrapage l’année suivante.", "The statement also includes an estimate of your {2} wages. The CNESST uses it to set your periodic payment rate for that year: a good estimate avoids a large catch-up the following year.", "La declaración contiene también una estimación de sus salarios de {2}. La CNESST la usa para fijar su tasa de pago periódico de ese año: una buena estimación evita un gran ajuste el año siguiente.")
            Case "docT3" : Return Choose3(lang, "3. Classer les salaires par activité", "3. Classify wages by activity", "3. Clasificar los salarios por actividad")
            Case "docP3" : Return Choose3(lang, "Chaque unité de classification correspond à un type de travail, avec son propre taux : un employé de bureau coûte moins cher qu’un ouvrier de chantier. C’est pourquoi la déclaration se fait par unité, et non en un seul total ; le tableau « Par unité de classification » de cette page donne les montants dans ce format.", "Each classification unit corresponds to a type of work, with its own rate: an office employee costs less than a construction worker. That is why the statement is made by unit, not as a single total; this page’s By classification unit table gives the amounts in that format.", "Cada unidad de clasificación corresponde a un tipo de trabajo, con su propia tasa: un empleado de oficina cuesta menos que un obrero de obra. Por eso la declaración se hace por unidad, y no en un solo total; la tabla «Por unidad de clasificación» de esta página da los importes en ese formato.")
            Case "docT4" : Return Choose3(lang, "4. Garder vos employés couverts", "4. Keep your employees covered", "4. Mantener cubiertos a sus empleados")
            Case "docP4" : Return Choose3(lang, "La cotisation finance l’indemnisation des accidents du travail et des maladies professionnelles. Un dossier d’employeur à jour assure que vos employés seront indemnisés s’ils se blessent au travail ; en contrepartie, vous êtes protégé contre les poursuites de vos employés pour une lésion professionnelle.", "The premium funds compensation for work accidents and occupational diseases. An up-to-date employer file ensures your employees are compensated if injured at work; in return, you are protected from lawsuits by your employees for an employment injury.", "La cotización financia la indemnización de los accidentes de trabajo y las enfermedades profesionales. Un expediente de empleador al día asegura que sus empleados serán indemnizados si se lesionan en el trabajo; a cambio, usted está protegido contra las demandas de sus empleados por una lesión profesional.")
            Case "docT5" : Return Choose3(lang, "5. Échéance : avant le {1}", "5. Deadline: by {1}", "5. Plazo: antes del {1}")
            Case "docP5" : Return Choose3(lang, "La déclaration de {0} se produit dans Mon espace CNESST avant le {1}. Sans déclaration, la CNESST estime elle-même vos salaires, souvent à la hausse, et peut ajouter une pénalité et des intérêts.", "The {0} statement is filed in Mon espace CNESST by {1}. Without a statement, the CNESST estimates your wages itself, often upward, and may add a penalty and interest.", "La declaración de {0} se presenta en Mon espace CNESST antes del {1}. Sin declaración, la CNESST estima ella misma sus salarios, a menudo al alza, y puede añadir una penalidad e intereses.")
            Case "docT6" : Return Choose3(lang, "6. Ce que cette page vous donne", "6. What this page gives you", "6. Lo que le da esta página")
            Case "docP6" : Return Choose3(lang, "Les montants viennent de vos paies de 60secPaie : salaire assurable et cotisation par unité et par mois, versements périodiques payés et écart. L’écart donne une idée de l’ajustement à venir ; le montant officiel est celui de l’avis de cotisation de la CNESST.", "The amounts come from your 60secPaie payrolls: insurable earnings and premium by unit and by month, periodic payments made and the difference. The difference gives an idea of the coming adjustment; the official amount is the one on the CNESST notice of assessment.", "Los importes vienen de sus nóminas de 60secPaie: salario asegurable y cotización por unidad y por mes, pagos periódicos efectuados y la diferencia. La diferencia da una idea del ajuste por venir; el importe oficial es el del aviso de cotización de la CNESST.")
            Case "docT7" : Return Choose3(lang, "Marche à suivre", "Steps", "Pasos")
            Case "docE1" : Return Choose3(lang, "Choisissez l’année {0} en haut de la page et vérifiez que toutes les paies de l’année sont faites dans 60secPaie.", "Choose the year {0} at the top of the page and check that all the year’s pays are done in 60secPaie.", "Elija el año {0} arriba de la página y verifique que todas las nóminas del año estén hechas en 60secPaie.")
            Case "docE2" : Return Choose3(lang, "Retirez du salaire assurable les salaires des travailleurs non couverts, selon les règles de la CNESST.", "Remove from insurable earnings the wages of workers not covered, according to CNESST rules.", "Retire del salario asegurable los salarios de los trabajadores no cubiertos, según las reglas de la CNESST.")
            Case "docE3" : Return Choose3(lang, "Ouvrez Mon espace CNESST et entrez le salaire assurable de {0} pour chaque unité de classification (tableau « Par unité de classification »).", "Open Mon espace CNESST and enter the {0} insurable earnings for each classification unit (By classification unit table).", "Abra Mon espace CNESST e ingrese el salario asegurable de {0} para cada unidad de clasificación (tabla «Por unidad de clasificación»).")
            Case "docE4" : Return Choose3(lang, "Entrez l’estimation des salaires de {2}, puis transmettez la déclaration avant le {1}.", "Enter the {2} wage estimate, then submit the statement by {1}.", "Ingrese la estimación de salarios de {2} y luego envíe la declaración antes del {1}.")
            Case "docE5" : Return Choose3(lang, "À la réception de l’avis de cotisation, payez le solde ou vérifiez le crédit ; le nouveau taux de versement périodique s’applique à vos remises suivantes.", "When you receive the notice of assessment, pay the balance or check the credit; the new periodic payment rate applies to your next remittances.", "Al recibir el aviso de cotización, pague el saldo o verifique el crédito; la nueva tasa de pago periódico se aplica a sus remesas siguientes.")
            Case "parUnite" : Return Choose3(lang, "Par unité de classification", "By classification unit", "Por unidad de clasificación")
            Case "parMois" : Return Choose3(lang, "Par mois", "By month", "Por mes")
            Case "uUnite" : Return Choose3(lang, "Unité", "Unit", "Unidad")
            Case "uTaux" : Return Choose3(lang, "Taux ($ / 100 $)", "Rate ($ / $100)", "Tasa ($ / 100 $)")
            Case "uEmployes" : Return Choose3(lang, "Employés", "Employees", "Empleados")
            Case "uCotisation" : Return Choose3(lang, "Cotisation", "Premium", "Cotización")
            Case "mMois" : Return Choose3(lang, "Mois", "Month", "Mes")
            Case "total" : Return Choose3(lang, "Total", "Total", "Total")
            Case "tauxCompagnie" : Return Choose3(lang, "Taux de la compagnie", "Company rate", "Tasa de la empresa")
            Case "aucunePaie" : Return Choose3(lang, "Aucune paie au Québec cette année.", "No Québec pay this year.", "Ninguna nómina en Quebec este año.")
            Case "noteSource" : Return Choose3(lang, "Calculé sur les paies comptabilisées de 60secPaie, au Québec. Les salaires des travailleurs non couverts doivent être exclus selon les règles de la CNESST.", "Calculated on the posted 60secPaie pays, in Québec. Wages of workers not covered must be excluded according to CNESST rules.", "Calculado en las nóminas contabilizadas de 60secPaie, en Quebec. Los salarios de los trabajadores no cubiertos deben excluirse según las reglas de la CNESST.")
        End Select
        Return key
    End Function

End Class
