Imports System.Data
Imports System.Data.SqlClient
Imports System.Globalization
Imports Newtonsoft.Json

''' <summary>
''' Comptabilité › Remises DAS (T500) : les retenues à la source dues au fédéral (ARC, Receveur
''' général) et au Québec (Revenu Québec), calculées sur les paies de 60secPaie (schéma paie, même
''' base) ; « Remettre » enregistre le paiement (paie.spRemise_Enregistrer via s1120) et retire l activité DAS du tableau de bord (T501), l historique
''' permet d'annuler une remise (s1121). La CNESST (versement périodique) fait partie de la remise
''' à Revenu Québec. Liens Mon dossier : paramètres globaux URL_RQ_DOSSIER_* / URL_ARC_DOSSIER_*.
''' </summary>
Partial Public Class wbfRemisesDAS
    Inherits clsData

    Private Const CleMessage As String = "RG_MSG_DAS"

    Protected Sub Page_Load(sender As Object, e As EventArgs) Handles Me.Load
        If Not isAuthenticated Then
            Response.Redirect("~/Default.aspx")
            Return
        End If
        DirectCast(Master, SiteMaster).FondDePage = True
        litTitre.Text = Server.HtmlEncode(L("titre"))
        litH1.Text = Server.HtmlEncode(L("titre"))
        litSous.Text = Server.HtmlEncode(L("sous"))
        If IsPostBack Then Return
        AfficherMessage()
        Afficher()
        If EnFenetre Then
            Dim maj As Boolean = Session(CleParentAJour) IsNot Nothing
            Session.Remove(CleParentAJour)
            Page.Header.Controls.Add(New LiteralControl(clsTransmissionGouv.HtmlFenetre(maj)))
        End If
    End Sub

    ''' <summary>Ouverte dans une fenêtre par-dessus le relevé bancaire (?popup=1).</summary>
    Private ReadOnly Property EnFenetre As Boolean
        Get
            Return Request.QueryString("popup") = "1"
        End Get
    End Property
    ' Après une action réussie dans la fenêtre : la page derrière (relevé) se relit au retour.
    Private Const CleParentAJour As String = "RG_PARENT_DAS"

    ' ---------- Gestes ----------

    Private Sub btnEnregistrer_Click(sender As Object, e As EventArgs) Handles btnEnregistrer.Click
        Dim g As String = hfGouv.Value
        Dim fin, paie As Date
        If (g <> "F" AndAlso g <> "Q") OrElse
           Not Date.TryParseExact(hfFin.Value, "yyyy-MM-dd", CultureInfo.InvariantCulture, DateTimeStyles.None, fin) OrElse
           Not Date.TryParseExact(hfDate.Value, "yyyy-MM-dd", CultureInfo.InvariantCulture, DateTimeStyles.None, paie) Then
            Retour("err", L("msgSaisie"))
            Return
        End If
        Dim ref As String = hfRef.Value.Trim()
        If ref.Length > 60 Then ref = ref.Substring(0, 60)
        Try
            Dim p As New Collection
            p.Add(New SqlParameter("@CompanyGUID", Company))
            p.Add(New SqlParameter("@Gouvernement", g))
            p.Add(New SqlParameter("@Fin", fin))
            p.Add(New SqlParameter("@DatePaiement", paie))
            p.Add(New SqlParameter("@Reference", If(ref = "", CObj(DBNull.Value), ref)))
            p.Add(New SqlParameter("@Utilisateur", If(String.IsNullOrEmpty(UserEmail), CObj(DBNull.Value), UserEmail)))
            p.Add(New SqlParameter("@UserId", UserId))
            Dim ds As DataSet = ExecuteSQLds("s1120EnregistrerRemiseDas", p)
            Dim id As Integer = 0
            If ds IsNot Nothing AndAlso ds.Tables.Count > 0 AndAlso ds.Tables(ds.Tables.Count - 1).Rows.Count > 0 Then
                Integer.TryParse(Convert.ToString(ds.Tables(ds.Tables.Count - 1).Rows(0)(0)), id)
            End If
            If id = 0 Then
                Retour("err", L("msgRien"))
            Else
                Retour("ok", String.Format(L("msgRemis"), NomGouv(g)))
            End If
        Catch ex As LectureSeuleException
            Retour("err", ex.Message)
        Catch ex As Exception
            Retour("err", L("msgErreur") & ex.Message)
        End Try
    End Sub

    Private Sub btnAnnulerRemise_Click(sender As Object, e As EventArgs) Handles btnAnnulerRemise.Click
        Dim id As Integer
        If Not Integer.TryParse(hfRemiseId.Value, id) OrElse id <= 0 Then
            Retour("err", L("msgSaisie"))
            Return
        End If
        Try
            Dim p As New Collection
            p.Add(New SqlParameter("@CompanyGUID", Company))
            p.Add(New SqlParameter("@RemiseId", id))
            p.Add(New SqlParameter("@UserId", UserId))
            ExecuteSQLds("s1121AnnulerRemiseDas", p)
            Retour("ok", L("msgAnnule"))
        Catch ex As LectureSeuleException
            Retour("err", ex.Message)
        Catch ex As Exception
            Retour("err", L("msgErreur") & ex.Message)
        End Try
    End Sub

    ''' <summary>
    ''' (T518) « Réinitialiser (test) » : annule la remise (s1121, si hfRemiseId est donné) puis la
    ''' transmission (simulation) de la période (s1142) ; la période peut être remise et transmise de nouveau.
    ''' </summary>
    Private Sub btnReinitDas_Click(sender As Object, e As EventArgs) Handles btnReinitDas.Click
        Dim g As String = hfGouv.Value
        Dim fin As Date
        Dim remiseId As Integer
        Integer.TryParse(hfRemiseId.Value, remiseId)
        If (g <> "F" AndAlso g <> "Q") OrElse
           Not Date.TryParseExact(hfFin.Value, "yyyy-MM-dd", CultureInfo.InvariantCulture, DateTimeStyles.None, fin) Then
            Retour("err", L("msgSaisie"))
            Return
        End If
        Try
            If remiseId > 0 Then
                Dim p As New Collection
                p.Add(New SqlParameter("@CompanyGUID", Company))
                p.Add(New SqlParameter("@RemiseId", remiseId))
                p.Add(New SqlParameter("@UserId", UserId))
                ExecuteSQLds("s1121AnnulerRemiseDas", p)
            End If
            Dim pt As New Collection
            pt.Add(New SqlParameter("@CompanyGUID", Company))
            pt.Add(New SqlParameter("@Type", clsTransmissionGouv.TypeDas))
            pt.Add(New SqlParameter("@Cle", g & ":" & fin.ToString("yyyy-MM-dd")))
            pt.Add(New SqlParameter("@UserId", UserId))
            ExecuteSQLds("s1142AnnulerTransmissionGouv", pt)
            Retour("ok", L("msgReinit"))
        Catch ex As LectureSeuleException
            Retour("err", ex.Message)
        Catch ex As Exception
            Retour("err", L("msgErreur") & ex.Message)
        End Try
    End Sub

    ' Après une transmission : « g|aaaa-mm-jj », la boîte « Remettre » se rouvre sur cette période, le tableau derrière à jour.
    Private Const CleRouvrir As String = "RG_ROUVRIR_DAS"

    ''' <summary>Message gardé en session, puis retour à la page (une actualisation ne renvoie rien).</summary>
    Private Sub Retour(niveau As String, message As String)
        Session(CleMessage) = niveau & "|" & message
        If niveau = "ok" AndAlso EnFenetre Then Session(CleParentAJour) = True
        Response.Redirect(clsTransmissionGouv.AvecFenetre(Request.Url.AbsolutePath, EnFenetre), False)
        Context.ApplicationInstance.CompleteRequest()
    End Sub

    Private Sub AfficherMessage()
        Dim m As String = Convert.ToString(Session(CleMessage))
        Session.Remove(CleMessage)
        If String.IsNullOrEmpty(m) Then Return
        Dim i As Integer = m.IndexOf("|"c)
        If i < 0 Then Return
        ' Pas de boîte verte de confirmation en haut : le résultat se voit dans la page (remise dans
        ' l'historique, transmission, réinitialisation). Les erreurs restent affichées.
        If m.Substring(0, i) = "ok" Then Return
        litStatut.Text = "<div class=""rg-msg " & If(m.Substring(0, i) = "ok", "ok", "err") & """>" & Server.HtmlEncode(m.Substring(i + 1)) & "</div>"
    End Sub

    ' ---------- Affichage ----------

    Private Sub Afficher()
        Dim p As New Collection
        p.Add(New SqlParameter("@CompanyGUID", Company))
        Dim ds As DataSet = ExecuteSQLds("s1118GetRemisesDasPaie", p)
        If ds Is Nothing OrElse ds.Tables.Count < 4 OrElse ds.Tables(0).Rows.Count = 0 Then
            litContenu.Text = BarreDoc() & "<div class=""rg-msg info"">" & Server.HtmlEncode(L("sansPaie")) & "</div>" & DocRemises()
            Return
        End If
        Dim cie As DataRow = ds.Tables(0).Rows(0)
        Dim soldes As DataTable = ds.Tables(1)
        Dim dates As DataTable = ds.Tables(2)
        Dim histo As DataTable = ds.Tables(3)

        Dim donnees As New Dictionary(Of String, Object)
        Dim sb As New StringBuilder("<div class=""rg-grille"">")
        For Each g As String In {"F", "Q"}
            Dim s As DataRow = soldes.Select("Gouvernement = '" & g & "'").FirstOrDefault()
            If g = "Q" AndAlso Txt(cie("Province")) <> "QC" AndAlso (s Is Nothing OrElse Ent(s("NbPaies")) = 0) Then Continue For
            Dim freq As String = Txt(cie(If(g = "F", "FrequenceRemiseFederale", "FrequenceRemiseQuebec")))
            Dim du As Decimal = If(s Is Nothing, 0D, Dcm(s("Montant")))
            Dim nb As Integer = If(s Is Nothing, 0, Ent(s("NbPaies")))
            Dim url As String = ParametreUrl(If(g = "F", If(CurrentLang = "en", "URL_ARC_DOSSIER_EN", "URL_ARC_DOSSIER_FR"),
                                                         If(CurrentLang = "en", "URL_RQ_DOSSIER_EN", "URL_RQ_DOSSIER_FR")))
            Dim lien As String = L(If(g = "F", "lienARC", "lienRQ"))
            Dim numero As String = Txt(cie(If(g = "F", "NumeroEntrepriseFederal", "NumeroIdentificationRQ")))

            sb.Append("<div class=""rg-carte""><h2>").Append(Server.HtmlEncode(NomGouv(g))).Append("</h2>")
            sb.Append("<p class=""rg-org"">").Append(Server.HtmlEncode(L(If(g = "F", "orgF", "orgQ"))))
            If numero <> "" Then sb.Append(" · ").Append(Server.HtmlEncode(L("numero"))).Append(" ").Append(Server.HtmlEncode(numero))
            sb.Append("</p>")
            sb.Append("<div class=""rg-solde").Append(If(du = 0D, " zero", "")).Append(""">").Append(Server.HtmlEncode(Montant(du))).Append("</div>")
            Dim retard As Boolean = False
            If nb > 0 AndAlso s IsNot Nothing AndAlso Not IsDBNull(s("PlusAncienne")) Then
                Dim plusAncienne As Date = CDate(s("PlusAncienne"))
                Dim ech As Date = FinPeriode(plusAncienne, freq).AddDays(15)
                retard = ech < Date.Today
                sb.Append("<p class=""rg-info"">").Append(Server.HtmlEncode(String.Format(L("aRemettre"), nb, DateLongue(plusAncienne)))).Append("</p>")
                sb.Append("<p class=""rg-info").Append(If(retard, " retard", "")).Append(""">").Append(Server.HtmlEncode(String.Format(L(If(retard, "echeanceRetard", "echeance")), DateLongue(ech)))).Append("</p>")
            Else
                sb.Append("<p class=""rg-info"">").Append(Server.HtmlEncode(L("rienDu"))).Append("</p>")
            End If
            sb.Append("<p class=""rg-info"">").Append(Server.HtmlEncode(L("frequence") & " : " & L(If(freq = "T", "freqT", "freqM")))).Append("</p>")
            sb.Append("<div class=""rg-actions"">")
            If nb > 0 Then
                sb.Append("<button type=""button"" class=""rg-btn"" onclick=""rgRemettre('").Append(g).Append("')"">").Append(Server.HtmlEncode(L("btnRemettre"))).Append("</button>")
            End If
            If url <> "" Then
                sb.Append("<a class=""rg-lien"" href=""").Append(Server.HtmlEncode(url)).Append(""" target=""_blank"" rel=""noopener noreferrer"">").Append(Server.HtmlEncode(lien)).Append(" ↗</a>")
            End If
            sb.Append("</div></div>")

            ' Les périodes proposées dans la boîte : chaque fin de période des paies non remises (cumulative).
            If nb > 0 Then
                Dim fins As New SortedSet(Of Date)
                For Each r As DataRow In dates.Select("Gouvernement = '" & g & "'")
                    fins.Add(FinPeriode(CDate(r("DatePaie")), freq))
                Next
                Dim periodes As New List(Of Object)
                For Each f As Date In fins
                    periodes.Add(Periode(g, f))
                Next
                donnees(g) = New Dictionary(Of String, Object) From {
                    {"titre", L("btnRemettre") & " — " & NomGouv(g)}, {"periodes", periodes},
                    {"url", url}, {"lien", lien}, {"aide", L(If(g = "F", "aideARC", "aideRQ"))},
                    {"numero", numero}, {"numLib", L(If(g = "F", "numLibF", "numLibQ"))},
                    {"facons", clsTransmissionGouv.FaconsDePayer(If(g = "F", "ARC_DAS", "RQ_DAS"), CurrentLang, url, lien)}}
            End If
        Next
        sb.Append("</div>")

        ' (T527) Remboursements d'excédent de DAS : dépôts détectés et remboursements reçus
        sb.Append(CarteRemboursements())

        ' (T502) Les remises de l'exercice : une ligne par période de remise
        sb.Append(ListeExercice(cie, donnees))

        ' Historique
        sb.Append("<div class=""rg-carte""><h2>").Append(Server.HtmlEncode(L("historique"))).Append("</h2>")
        If histo.Rows.Count = 0 Then
            sb.Append("<p class=""rg-vide"">").Append(Server.HtmlEncode(L("histoVide"))).Append("</p>")
        Else
            sb.Append("<table class=""rg-table""><thead><tr><th>").Append(Server.HtmlEncode(L("hDate"))).Append("</th><th>").Append(Server.HtmlEncode(L("hGouv")))
            sb.Append("</th><th>").Append(Server.HtmlEncode(L("hJusquau"))).Append("</th><th class=""n"">").Append(Server.HtmlEncode(L("hPaies")))
            sb.Append("</th><th class=""n"">").Append(Server.HtmlEncode(L("hTotal"))).Append("</th><th>").Append(Server.HtmlEncode(L("hRef")))
            sb.Append("</th><th>").Append(Server.HtmlEncode(L("hStatut"))).Append("</th><th></th></tr></thead><tbody>")
            For Each r As DataRow In histo.Rows
                Dim annulee As Boolean = Txt(r("Statut")) = "A"
                Dim g As String = Txt(r("Gouvernement"))
                sb.Append("<tr").Append(If(annulee, " class=""annulee""", "")).Append("><td>").Append(Server.HtmlEncode(DateCourte(r("DatePaiement"))))
                sb.Append("</td><td>").Append(Server.HtmlEncode(NomGouv(g))).Append("</td><td>").Append(Server.HtmlEncode(DateCourte(r("DateFinPeriode"))))
                sb.Append("</td><td class=""n"">").Append(If(IsDBNull(r("NbPaies")), "", Ent(r("NbPaies")).ToString()))
                sb.Append("</td><td class=""n"">").Append(Server.HtmlEncode(Montant(Dcm(r("Total"))))).Append("</td><td>")
                Dim ref As String = Txt(r("Reference"))
                If ref = "" AndAlso Not IsDBNull(r("NumeroCheque")) Then ref = L("cheque") & " " & Txt(r("NumeroCheque"))
                sb.Append(Server.HtmlEncode(If(ref = "", "—", ref))).Append("</td><td class=""st""><span class=""rg-pill ").Append(If(annulee, "an", "ok")).Append(""">")
                sb.Append(Server.HtmlEncode(L(If(annulee, "stAnnulee", "stPayee")))).Append("</span></td><td class=""act"">")
                If Not annulee Then
                    Dim msg As String = String.Format(L("confAnnuler"), Montant(Dcm(r("Total"))), NomGouv(g), DateCourte(r("DatePaiement")))
                    sb.Append("<button type=""button"" class=""rg-btn annul"" onclick=""").Append(Server.HtmlEncode("rgAnnulerRemise(" & Ent(r("Id")) & ", " & HttpUtility.JavaScriptStringEncode(msg, True) & ")")).Append(""">")
                    sb.Append(Server.HtmlEncode(L("btnAnnuler"))).Append("</button>")
                    ' (T518) Réinitialiser pour un test : annule la remise ET sa transmission (simulation)
                    Dim finR As String = If(IsDBNull(r("DateFinPeriode")), "", CDate(r("DateFinPeriode")).ToString("yyyy-MM-dd"))
                    If finR <> "" Then
                        sb.Append(" <button type=""button"" class=""rg-reinit"" title=""").Append(Server.HtmlEncode(L("reinitTitre"))).Append(""" onclick=""").
                           Append(Server.HtmlEncode("rgReinit(" & Ent(r("Id")) & ", " & HttpUtility.JavaScriptStringEncode(g, True) & ", " & HttpUtility.JavaScriptStringEncode(finR, True) & ", " & HttpUtility.JavaScriptStringEncode(L("reinitConfRemise"), True) & ")")).
                           Append(""">").Append(Server.HtmlEncode(L("reinit"))).Append("</button>")
                    End If
                End If
                sb.Append("</td></tr>")
            Next
            sb.Append("</tbody></table>")
        End If
        sb.Append("<p class=""rg-note"">").Append(Server.HtmlEncode(L("note"))).Append("</p></div>")
        litContenu.Text = BarreDoc() & sb.ToString() & DocRemises()

        Dim libelles As New Dictionary(Of String, String) From {
            {"periode", L("bPeriode")}, {"total", L("bTotal")}, {"date", L("bDate")}, {"ref", L("bRef")},
            {"refPh", L("bRefPh")}, {"confirmer", L("bConfirmer")}, {"annuler", L("bAnnuler")},
            {"transTitre", L("bTransTitre")}, {"transmettre", L("bTransmettre")}, {"transAide", L("bTransAide")}, {"transConf", L("bTransConf")},
            {"confNo", L("bConfNo")}, {"code", L("bCode")}, {"reinit", L("reinit")}, {"o1", L("o1")}, {"o2", L("o2")}, {"o3", L("o3")}, {"o4", L("o4")}, {"detTitre", L("detTitre")}, {"detTexte", L("detTexte")}, {"detBouton", L("detBouton")}, {"transmis", L("transmis")}, {"transmisTitre", L("transmisTitre")}, {"cpBesoin", L("cpBesoin")}, {"cpMontant", L("cpMontant")}, {"cpManque", L("cpManque")}, {"cpFini", L("cpFini")}, {"cpFiniTxt", L("cpFiniTxt")},
            {"pbTitre", L("pbTitre")}, {"pbE1", L("pbE1")}, {"pbE1t", L("pbE1t")}, {"pbPayeeF", L("pbPayeeF")}, {"pbPayeeQ", L("pbPayeeQ")},
            {"pbE2F", L("pbE2F")}, {"pbE2Q", L("pbE2Q")}, {"pbE2t", L("pbE2t")}, {"pbE3", L("pbE3")}, {"pbE3t", L("pbE3t")}, {"pbAussi", L("pbAussi")},
            {"pbE4", L("pbE4")}, {"pbE4t", L("pbE4t")}, {"pbE5", L("pbE5")}, {"pbAutres", L("pbAutres")}, {"copier", L("copier")}, {"copie", L("copie")},
            {"pDate", L("pDate")}, {"pPeriode", L("pPeriode")}, {"pEmp", L("pEmp")}, {"pBrut", L("pBrut")}, {"pMontant", L("pMontant")}, {"pVide", L("pVide")}, {"lignesAide", L("lignesAide")}, {"reinitTitre", L("reinitTitre")}, {"reinitConf", L("reinitConfTrans")}, {"dest", clsTransmissionGouv.Adresse(ConnectionString, clsTransmissionGouv.TypeDas)}}
        Dim libRemb As New Dictionary(Of String, String) From {
            {"titre", L("rdBoiteTitre")}, {"intro", L("rdIntro")}, {"li1", L("rdLi1")}, {"li2", L("rdLi2")}, {"gouv", L("rdGouv")},
            {"gF", L("rdGF")}, {"gQ", L("rdGQ")}, {"montant", L("rdMontantAvis")}, {"date", L("rdDate")}, {"ref", L("rdRef")},
            {"annuler", L("bAnnuler")}, {"confirmer", L("rdConfirmer")}}
        litDonnees.Text = "<script>window.RG_D=" & JsonConvert.SerializeObject(donnees).Replace("</", "<\/") &
                          ";window.RG_L=" & JsonConvert.SerializeObject(libelles).Replace("</", "<\/") &
                          ";window.RD_L=" & JsonConvert.SerializeObject(libRemb).Replace("</", "<\/") & ";</script>"
        Dim rouvrir As String = Convert.ToString(Session(CleRouvrir))
        Session.Remove(CleRouvrir)
        Dim pr As String() = rouvrir.Split("|"c)
        If pr.Length = 2 AndAlso (pr(0) = "F" OrElse pr(0) = "Q") Then
            litDonnees.Text &= "<script>document.addEventListener('DOMContentLoaded', function () { if (window.rgRemettre) { rgRemettre(" &
                HttpUtility.JavaScriptStringEncode(pr(0), True) & ", " & HttpUtility.JavaScriptStringEncode(pr(1), True) & "); } });</script>"
        End If
    End Sub

    ' ---------- (T527) Remboursements d'excédent de DAS ----------

    ''' <summary>
    ''' (T527) La carte « Remboursements d'excédent de DAS » : les dépôts de Revenu Québec ou de l'ARC du relevé
    ''' (s1149) qui ne correspondent à aucun rapport de taxe en remboursement, chacun avec « Confirmer la réception
    ''' avec ce dépôt » ; « Enregistrer un remboursement reçu » (saisie libre) ; les remboursements reçus (s1155),
    ''' avec « Annuler la réception ».
    ''' </summary>
    ''' <summary>(T530) Ouvert depuis le relevé (?depot=Id) : le dépôt visé, en évidence, est amené à l'écran.</summary>
    Private Function ScriptCible() As String
        Dim d As Integer
        If Not Integer.TryParse(Request.QueryString("depot"), d) OrElse d <= 0 Then Return ""
        Return "<script>(function () { var go = function () { var e = document.getElementById('dep-" & d & "'); if (e) { e.scrollIntoView({ block: 'center' }); } };" &
               " if (document.readyState === 'loading') { document.addEventListener('DOMContentLoaded', go); } else { go(); } })();</script>"
    End Function

    Private Function CarteRemboursements() As String
        Dim H = Function(s As String) Server.HtmlEncode(s)
        Dim depots As New List(Of DataRow)
        Try
            Dim p As New Collection
            p.Add(New SqlParameter("@CompanyGUID", Company))
            Dim ds As DataSet = ExecuteSQLds("s1149ListPaiementsGouvReleve", p)
            If ds IsNot Nothing AndAlso ds.Tables.Count > 0 Then
                For Each r As DataRow In ds.Tables(0).Rows
                    Dim org As String = Txt(r("Organisme"))
                    If (org = "RQ" OrElse org = "ARC") AndAlso Dcm(r("Montant")) < 0D AndAlso IsDBNull(r("RapportFin")) Then depots.Add(r)
                Next
            End If
        Catch
        End Try
        Dim recus As DataTable = Nothing
        Try
            Dim p As New Collection
            p.Add(New SqlParameter("@CompanyGUID", Company))
            Dim ds As DataSet = ExecuteSQLds("s1155ListRemboursementsDas", p)
            If ds IsNot Nothing AndAlso ds.Tables.Count > 0 Then recus = ds.Tables(0)
        Catch
        End Try

        Dim sb As New StringBuilder("<div class=""rg-carte""><h2>")
        sb.Append(H(L("rdCarteTitre"))).Append("</h2><p class=""rg-aide"">").Append(H(L("rdCarteAide"))).Append("</p>")
        If depots.Count > 0 Then
            sb.Append("<div class=""rg-detect""><h4>").Append(H(L("rdDetTitre"))).Append("</h4>")
            For Each r As DataRow In depots
                Dim g As String = If(Txt(r("Organisme")) = "ARC", "F", "Q")
                Dim m As Decimal = Math.Abs(Dcm(r("Montant")))
                Dim dt As String = CDate(r("DateMouvement")).ToString("yyyy-MM-dd")
                Dim d As New Dictionary(Of String, Object) From {
                    {"g", g}, {"montant", m.ToString("0.00", CultureInfo.InvariantCulture)}, {"date", dt}, {"ref", ""}, {"releveId", Convert.ToInt32(r("Id"))}}
                Dim cible As Boolean = (Request.QueryString("depot") = Convert.ToInt32(r("Id")).ToString())
                sb.Append("<div class=""ln").Append(If(cible, " dep-cible", "")).Append(""" id=""dep-").Append(Convert.ToInt32(r("Id"))).Append("""><span class=""k"">").Append(dt).Append("</span><span class=""v"">").Append(H(NomGouv(g))).
                   Append("</span><b>").Append(H(Montant(m))).Append("</b> <button type=""button"" class=""rg-btn"" onclick=""").
                   Append(H("rdRemb(" & JsonConvert.SerializeObject(d) & ")")).Append(""">").Append(H(L("rdAvecDepot"))).Append("</button></div>")
            Next
            sb.Append("<p>").Append(H(L("rdDetNote"))).Append("</p></div>")
            sb.Append(ScriptCible())
        End If
        sb.Append("<div class=""rg-actions""><button type=""button"" class=""rg-btn sec"" onclick=""rdRemb()"">").Append(H(L("rdMarquer"))).Append("</button></div>")
        If recus IsNot Nothing AndAlso recus.Rows.Count > 0 Then
            sb.Append("<table class=""rg-table""><thead><tr><th>").Append(H(L("hDate"))).Append("</th><th>").Append(H(L("hGouv"))).
               Append("</th><th class=""n"">").Append(H(L("rdMontant"))).Append("</th><th>").Append(H(L("hRef"))).Append("</th><th>").Append(H(L("hStatut"))).
               Append("</th><th></th></tr></thead><tbody>")
            For Each r As DataRow In recus.Rows
                Dim annule As Boolean = Txt(r("Statut")) <> "RECU"
                Dim g As String = Txt(r("Gouvernement"))
                sb.Append("<tr").Append(If(annule, " class=""annulee""", "")).Append("><td>").Append(H(DateCourte(r("DateReception")))).Append("</td><td>").Append(H(NomGouv(g))).
                   Append("</td><td class=""n"">").Append(H(Montant(Dcm(r("Montant"))))).Append("</td><td>").Append(H(If(Txt(r("Reference")) = "", "—", Txt(r("Reference"))))).
                   Append("</td><td class=""st""><span class=""rg-pill ").Append(If(annule, "an", "ok")).Append(""">").
                   Append(H(L(If(annule, "stAnnulee", If(Convert.ToBoolean(r("Rapproche")), "rdStRapproche", "rdStRecu"))))).Append("</span></td><td class=""act"">")
                If Not annule Then
                    Dim msg As String = String.Format(L("rdConfAnnuler"), Montant(Dcm(r("Montant"))), NomGouv(g), DateCourte(r("DateReception")))
                    sb.Append("<button type=""button"" class=""rg-btn annul"" onclick=""").Append(H("rdAnnulerRemb(" & Ent(r("Id")) & ", " & HttpUtility.JavaScriptStringEncode(msg, True) & ")")).Append(""">").
                       Append(H(L("rdAnnuler"))).Append("</button>")
                End If
                sb.Append("</td></tr>")
            Next
            sb.Append("</tbody></table>")
        End If
        Return sb.Append("</div>").ToString()
    End Function

    ''' <summary>(T527) « Confirmer la réception » : écriture de réception (s1154), rapprochée du dépôt du relevé s'il y en a un.</summary>
    Private Sub btnRecevoirRemb_Click(sender As Object, e As EventArgs) Handles btnRecevoirRemb.Click
        Dim g As String = hfRbGouv.Value
        Dim montant As Decimal, dt As Date, releveId As Integer
        If (g <> "F" AndAlso g <> "Q") OrElse
           Not Decimal.TryParse(hfRbMontant.Value, NumberStyles.Number, CultureInfo.InvariantCulture, montant) OrElse montant <= 0D OrElse
           Not Date.TryParseExact(hfRbDate.Value, "yyyy-MM-dd", CultureInfo.InvariantCulture, DateTimeStyles.None, dt) Then
            Retour("err", L("rdInvalide"))
            Return
        End If
        Integer.TryParse(hfRbReleve.Value, releveId)
        Dim ref As String = If(hfRbRef.Value, "").Trim()
        Try
            Dim p As New Collection
            p.Add(New SqlParameter("@CompanyGUID", Company))
            p.Add(New SqlParameter("@Gouvernement", g))
            p.Add(New SqlParameter("@Montant", montant))
            p.Add(New SqlParameter("@DateReception", dt))
            p.Add(New SqlParameter("@Reference", If(ref = "", CObj(DBNull.Value), ref)))
            p.Add(New SqlParameter("@UserId", UserId))
            Dim ds As DataSet = ExecuteSQLds("s1154RecevoirRemboursementDas", p)
            If ds Is Nothing OrElse ds.Tables.Count = 0 OrElse ds.Tables(0).Rows.Count = 0 Then
                Retour("err", L("rdErreur"))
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
            Retour("ok", "")
        Catch ex As Exception
            Retour("err", L("rdErreur") & " " & ex.Message)
        End Try
    End Sub

    ''' <summary>(T527) « Annuler la réception » : s1156 délie le relevé, extourne l'écriture et annule la ligne.</summary>
    Private Sub btnAnnulerRemb_Click(sender As Object, e As EventArgs) Handles btnAnnulerRemb.Click
        Dim id As Integer
        If Not Integer.TryParse(hfRbId.Value, id) OrElse id <= 0 Then
            Retour("err", L("rdErreur"))
            Return
        End If
        Try
            Dim p As New Collection
            p.Add(New SqlParameter("@CompanyGUID", Company))
            p.Add(New SqlParameter("@Id", id))
            p.Add(New SqlParameter("@UserId", UserId))
            ExecuteSQLds("s1156AnnulerRemboursementDas", p)
            Retour("ok", "")
        Catch ex As Exception
            Retour("err", L("rdErreur") & " " & ex.Message)
        End Try
    End Sub

    ''' <summary>
    ''' (T502) « Remises de l'exercice » : l'exercice choisi (?ex=Id, sinon l'exercice en cours ; à défaut
    ''' l'année civile), une ligne par fin de période de remise (fréquence de 60secPaie de chaque
    ''' gouvernement), le montant dû, remis ou à remettre au fédéral et au Québec (s1124), et un bouton
    ''' Remettre qui ouvre la boîte sur cette période.
    ''' </summary>
    Private Function ListeExercice(cie As DataRow, donnees As Dictionary(Of String, Object)) As String
        Dim debut As New Date(Date.Today.Year, 1, 1), fin As New Date(Date.Today.Year, 12, 31)
        Dim annee As String = Date.Today.Year.ToString()
        Dim exId As Integer
        Integer.TryParse(Request.QueryString("ex"), exId)
        Dim ex As DataTable = Nothing
        Try
            ex = ExercicesCompagnie()
        Catch
        End Try
        Dim choisi As DataRow = Nothing
        If ex IsNot Nothing Then
            For Each r As DataRow In ex.Rows
                If exId > 0 AndAlso Convert.ToInt32(r("Id")) = exId Then choisi = r
            Next
            If choisi Is Nothing Then choisi = ex.Rows.Cast(Of DataRow)().FirstOrDefault(Function(r) Convert.ToBoolean(r("Courant")))
        End If
        If choisi IsNot Nothing Then
            debut = CDate(choisi("DateDebut")) : fin = CDate(choisi("DateFin")) : annee = Txt(choisi("Annee"))
        End If

        Dim p As New Collection
        p.Add(New SqlParameter("@CompanyGUID", Company))
        p.Add(New SqlParameter("@Debut", debut))
        p.Add(New SqlParameter("@Fin", fin))
        Dim t As DataTable = ExecuteSQLds("s1124ListPeriodesRemiseDas", p).Tables(0)

        Dim freqF As String = Txt(cie("FrequenceRemiseFederale")), freqQ As String = Txt(cie("FrequenceRemiseQuebec"))
        Dim avecQ As Boolean = Txt(cie("Province")) = "QC" OrElse t.Select("Gouvernement = 'Q'").Length > 0
        ' Les fins de période de l'exercice, pour chaque gouvernement
        Dim fins As New SortedSet(Of Date)
        Dim finsF As New HashSet(Of Date), finsQ As New HashSet(Of Date)
        Dim m As New Date(debut.Year, debut.Month, 1)
        While m <= fin
            Dim fm As Date = m.AddMonths(1).AddDays(-1)
            If fm > fin Then fm = fin
            If freqF <> "T" OrElse m.Month Mod 3 = 0 Then finsF.Add(fm) : fins.Add(fm)
            If avecQ AndAlso (freqQ <> "T" OrElse m.Month Mod 3 = 0) Then finsQ.Add(fm) : fins.Add(fm)
            m = m.AddMonths(1)
        End While

        Dim sb As New StringBuilder("<div class=""rg-carte""><h2>")
        sb.Append(Server.HtmlEncode(String.Format(L("exTitre"), annee))).Append("</h2>")
        If ex IsNot Nothing AndAlso ex.Rows.Count > 1 Then
            sb.Append("<div class=""rg-annee"">").Append(Server.HtmlEncode(L("exercice"))).Append(" ")
            For Each r As DataRow In ex.Rows
                Dim id As Integer = Convert.ToInt32(r("Id"))
                sb.Append("<a href=""wbfRemisesDAS.aspx?ex=").Append(id).Append("""").Append(If(choisi IsNot Nothing AndAlso Convert.ToInt32(choisi("Id")) = id, " class=""choisi""", "")).Append(">")
                sb.Append(Server.HtmlEncode(Txt(r("Annee")))).Append("</a>")
            Next
            sb.Append("</div>")
        End If
        sb.Append("<p class=""rg-org"">").Append(Server.HtmlEncode(String.Format(L("exDu"), DateLongue(debut), DateLongue(fin)))).Append("</p>")
        sb.Append("<table class=""rg-table rg-liste""><thead><tr><th>").Append(Server.HtmlEncode(L("lPeriode"))).Append("</th><th>").Append(Server.HtmlEncode(L("lEcheance")))
        sb.Append("</th><th>").Append(Server.HtmlEncode(NomGouv("F"))).Append("</th>")
        If avecQ Then sb.Append("<th>").Append(Server.HtmlEncode(NomGouv("Q"))).Append("</th>")
        sb.Append("</tr></thead><tbody>")
        Dim totDu As Decimal = 0D, totRemis As Decimal = 0D
        For Each f As Date In fins
            Dim ech As Date = f.AddDays(15)
            Dim trimestre As Boolean = (freqF = "T" OrElse Not avecQ OrElse freqQ = "T") AndAlso (freqF = "T") AndAlso (Not avecQ OrElse freqQ = "T")
            Dim libelle As String = If(trimestre, String.Format(L("trimestre"), (f.Month - 1) \ 3 + 1, f.Year), MoisAnnee(f))
            sb.Append("<tr").Append(If(f >= Date.Today, " class=""avenir""", "")).Append("><td><b>").Append(Server.HtmlEncode(libelle)).Append("</b></td><td>").Append(Server.HtmlEncode(DateCourte(ech))).Append("</td>")
            For Each g As String In If(avecQ, {"F", "Q"}, {"F"})
                sb.Append("<td>")
                If Not If(g = "F", finsF, finsQ).Contains(f) Then
                    sb.Append("<span class=""rg-gris"">—</span>")
                Else
                    Dim r As DataRow = t.Select("Gouvernement = '" & g & "' AND FinPeriode = #" & f.ToString("MM/dd/yyyy", CultureInfo.InvariantCulture) & "#").FirstOrDefault()
                    sb.Append(Cellule(g, f, ech, r, donnees, totDu, totRemis))
                End If
                sb.Append("</td>")
            Next
            sb.Append("</tr>")
        Next
        sb.Append("</tbody><tfoot><tr><td colspan=""2"">").Append(Server.HtmlEncode(L("exTotal"))).Append("</td><td colspan=""").Append(If(avecQ, 2, 1)).Append(""">")
        sb.Append(Server.HtmlEncode(String.Format(L("exTotaux"), Montant(totRemis), Montant(totDu - totRemis)))).Append("</td></tr></tfoot></table>")
        sb.Append("<p class=""rg-note"">").Append(Server.HtmlEncode(L("exNote"))).Append("</p></div>")
        Return sb.ToString()
    End Function

    ''' <summary>(T502) La case d'un gouvernement pour une période : remis, à remettre (bouton), en cours ou sans paie.</summary>
    Private Function Cellule(g As String, f As Date, ech As Date, r As DataRow, donnees As Dictionary(Of String, Object),
                             ByRef totDu As Decimal, ByRef totRemis As Decimal) As String
        If r Is Nothing Then Return "<span class=""rg-gris"">" & Server.HtmlEncode(L("aucunePaie")) & "</span>"
        Dim du As Decimal = Dcm(r("Montant")), remis As Decimal = Dcm(r("MontantRemis"))
        Dim nb As Integer = Ent(r("NbPaies")), nbR As Integer = Ent(r("NbRemises"))
        totDu += du : totRemis += remis
        Dim sb As New StringBuilder()
        If nbR >= nb Then
            sb.Append("<span class=""rg-pill ok"">✓ ").Append(Server.HtmlEncode(L("remis"))).Append("</span> <b>").Append(Server.HtmlEncode(Montant(du))).Append("</b>")
            If Not IsDBNull(r("DernierPaiement")) Then sb.Append("<div class=""rg-sous"">").Append(Server.HtmlEncode(String.Format(L("le"), DateCourte(r("DernierPaiement")))))
            If Txt(r("Reference")) <> "" Then sb.Append(" · ").Append(Server.HtmlEncode(Txt(r("Reference"))))
            If Not IsDBNull(r("DernierPaiement")) Then sb.Append("</div>")
            Return sb.ToString()
        End If
        Dim reste As Decimal = du - remis
        Dim enCours As Boolean = f >= Date.Today
        Dim retard As Boolean = Not enCours AndAlso ech < Date.Today
        ' Transmise au gouvernement (T514) mais pas encore remise : « Transmis »
        If TransmissionDe(g, f) IsNot Nothing Then
            sb.Append("<span class=""rg-pill tr"" title=""").Append(Server.HtmlEncode(L("transmisTitre"))).Append(""">").Append(Server.HtmlEncode(L("transmis"))).Append("</span> <b>")
        Else
        sb.Append("<span class=""rg-pill ").Append(If(retard, "rt", If(enCours, "an", "af"))).Append(""">")
        sb.Append(Server.HtmlEncode(L(If(retard, "enRetard", If(enCours, "enCours", "aRemettreCourt"))))).Append("</span> <b>")
        End If
        sb.Append(Server.HtmlEncode(Montant(reste))).Append("</b>")
        If nbR > 0 Then sb.Append("<div class=""rg-sous"">").Append(Server.HtmlEncode(String.Format(L("partiel"), Montant(remis)))).Append("</div>")
        If donnees.ContainsKey(g) Then
            sb.Append("<div><button type=""button"" class=""rg-btn petit"" onclick=""rgRemettre('").Append(g).Append("', '").Append(f.ToString("yyyy-MM-dd")).Append("')"">")
            sb.Append(Server.HtmlEncode(L("btnRemettre"))).Append("</button></div>")
        End If
        Return sb.ToString()
    End Function

    Private Function MoisAnnee(d As Date) As String
        Dim s As String = d.ToString("MMMM yyyy", Culture())
        Return Char.ToUpper(s(0)) & s.Substring(1)
    End Function

    ''' <summary>Le bouton qui ouvre la documentation des remises (en haut de la page).</summary>
    Private Function BarreDoc() As String
        Return "<div class=""rg-barre-doc""><button type=""button"" class=""rg-btn sec"" onclick=""rgImprimer('page')"">" & Server.HtmlEncode(L("imprimer")) & "</button> " &
               "<button type=""button"" class=""rg-btn sec"" onclick=""rgDocOuvrir()"">" &
               Server.HtmlEncode(L("docBouton")) & "</button></div>"
    End Function

    ''' <summary>
    ''' La fenêtre « Pourquoi et comment remettre les DAS ? » : ce que sont les retenues (argent détenu en
    ''' fiducie), où va chaque montant, la fréquence et l'échéance, les façons de payer, les pénalités, la
    ''' fin d'année (T4 / RL-1), ce que fait la page, et la marche à suivre.
    ''' </summary>
    Private Function DocRemises() As String
        Dim urlRQ As String = ParametreUrl(If(CurrentLang = "en", "URL_RQ_DOSSIER_EN", "URL_RQ_DOSSIER_FR"))
        Dim urlARC As String = ParametreUrl(If(CurrentLang = "en", "URL_ARC_DOSSIER_EN", "URL_ARC_DOSSIER_FR"))
        Dim sb As New StringBuilder("<div id=""rgDoc"" class=""rm-voile"" hidden><div class=""rm-boite rm-large"" role=""dialog"" aria-modal=""true"" aria-labelledby=""rgDocTitre"">")
        sb.Append("<div class=""rm-tete""><span id=""rgDocTitre"">").Append(Server.HtmlEncode(L("docTitre"))).Append("</span>")
        sb.Append("<button type=""button"" class=""rm-x"" onclick=""rgDocFermer()"" aria-label=""").Append(Server.HtmlEncode(L("docFermer"))).Append(""">✕</button></div>")
        sb.Append("<div class=""rm-corps rg-doc""><p class=""rg-doc-intro"">").Append(Server.HtmlEncode(L("docIntro"))).Append("</p>")
        For i As Integer = 1 To 7
            sb.Append("<h3>").Append(Server.HtmlEncode(L("docT" & i))).Append("</h3><p>").Append(Server.HtmlEncode(L("docP" & i))).Append("</p>")
        Next
        sb.Append("<h3>").Append(Server.HtmlEncode(L("docT8"))).Append("</h3><ol>")
        For i As Integer = 1 To 5
            sb.Append("<li>").Append(Server.HtmlEncode(L("docE" & i))).Append("</li>")
        Next
        sb.Append("</ol></div><div class=""rm-pied"">")
        If urlRQ <> "" Then sb.Append("<a class=""rm-b sec"" href=""").Append(Server.HtmlEncode(urlRQ)).Append(""" target=""_blank"" rel=""noopener noreferrer"">").Append(Server.HtmlEncode(L("lienRQ"))).Append(" ↗</a>")
        If urlARC <> "" Then sb.Append("<a class=""rm-b sec"" href=""").Append(Server.HtmlEncode(urlARC)).Append(""" target=""_blank"" rel=""noopener noreferrer"">").Append(Server.HtmlEncode(L("lienARC"))).Append(" ↗</a>")
        sb.Append("<button type=""button"" class=""rm-b"" onclick=""rgDocFermer()"">").Append(Server.HtmlEncode(L("docFermer"))).Append("</button></div></div></div>")
        Return sb.ToString()
    End Function

    ''' <summary>Une période proposée : les lignes de la remise des paies jusqu'à <paramref name="fin"/> (s1119, rien n'est écrit).</summary>
    Private Function Periode(g As String, fin As Date) As Object
        Dim p As New Collection
        p.Add(New SqlParameter("@CompanyGUID", Company))
        p.Add(New SqlParameter("@Gouvernement", g))
        p.Add(New SqlParameter("@Fin", fin))
        Dim ds As DataSet = ExecuteSQLds("s1119GetLignesRemiseDas", p)
        Dim lignes As New List(Of Object)
        For Each r As DataRow In ds.Tables(0).Rows
            If Dcm(r("Montant")) = 0D Then Continue For
            lignes.Add(New With {.libelle = Txt(r("Libelle")), .montant = Montant(Dcm(r("Montant"))),
                                 .brut = Dcm(r("Montant")).ToString("0.00", CultureInfo.InvariantCulture)})
        Next
        Dim total As Decimal = 0D, nb As Integer = 0
        If ds.Tables.Count > 1 AndAlso ds.Tables(1).Rows.Count > 0 Then
            total = Dcm(ds.Tables(1).Rows(0)("Montant")) : nb = Ent(ds.Tables(1).Rows(0)("NbPaies"))
        End If
        Dim ech As Date = fin.AddDays(15)
        Return New With {
            .fin = fin.ToString("yyyy-MM-dd"),
            .libelle = String.Format(L("paiesJusquau"), DateLongue(fin)),
            .echeance = String.Format(L(If(ech < Date.Today, "echeanceRetard", "echeance")), DateLongue(ech)),
            .retard = ech < Date.Today,
            .nbPaies = String.Format(L("nbPaies"), nb),
            .total = Montant(total), .brutTotal = total.ToString("0.00", CultureInfo.InvariantCulture),
            .lignes = lignes, .paies = PaiesDe(g, fin), .trans = TransmissionDe(g, fin), .detecte = RetraitDetecte(g, total, fin)}
    End Function

    ''' <summary>(T520) Les paies non remises d'un gouvernement (s1143), lues une fois par gouvernement.</summary>
    Private ReadOnly _paies As New Dictionary(Of String, DataTable)

    ''' <summary>(T520) Onglet « Détail des paies » : les lots de paie inclus dans la remise jusqu'à <paramref name="fin"/>.</summary>
    Private Function PaiesDe(g As String, fin As Date) As List(Of Object)
        If Not _paies.ContainsKey(g) Then
            Dim t As DataTable = Nothing
            Try
                Dim p As New Collection
                p.Add(New SqlParameter("@CompanyGUID", Company))
                p.Add(New SqlParameter("@Gouvernement", g))
                Dim ds As DataSet = ExecuteSQLds("s1143ListPaiesRemiseDas", p)
                If ds IsNot Nothing AndAlso ds.Tables.Count > 0 Then t = ds.Tables(0)
            Catch
            End Try
            _paies(g) = t
        End If
        Dim res As New List(Of Object)
        Dim tb As DataTable = _paies(g)
        If tb Is Nothing Then Return res
        For Each r As DataRow In tb.Rows
            If CDate(r("DatePaie")) > fin Then Continue For
            res.Add(New With {
                .date = CDate(r("DatePaie")).ToString("yyyy-MM-dd"),
                .periode = If(IsDBNull(r("DateDebutPeriode")) OrElse IsDBNull(r("DateFinPeriode")), "",
                              CDate(r("DateDebutPeriode")).ToString("yyyy-MM-dd") & " → " & CDate(r("DateFinPeriode")).ToString("yyyy-MM-dd")),
                .nb = Ent(r("NbEmployes")), .brut = Montant(Dcm(r("Brut"))), .montant = Montant(Dcm(r("Montant")))})
        Next
        Return res
    End Function

    ''' <summary>
    ''' (T522) Un paiement de cette remise trouvé dans le relevé bancaire (Plaid) : une sortie vers l'ARC (F)
    ''' ou Revenu Québec (Q), du total de la période, après sa fin, pas encore rapprochée (s1145) ; sinon Nothing.
    ''' </summary>
    Private Function RetraitDetecte(g As String, total As Decimal, fin As Date) As Object
        If total <= 0D Then Return Nothing
        Try
            Dim p As New Collection
            p.Add(New SqlParameter("@CompanyGUID", Company))
            p.Add(New SqlParameter("@Organisme", If(g = "F", "ARC", "RQ")))
            p.Add(New SqlParameter("@Montant", total))
            p.Add(New SqlParameter("@Depuis", fin))
            Dim ds As DataSet = ExecuteSQLds("s1145ListRetraitsGouvReleve", p)
            If ds Is Nothing OrElse ds.Tables.Count = 0 OrElse ds.Tables(0).Rows.Count = 0 Then Return Nothing
            Dim r As DataRow = ds.Tables(0).Rows(0)
            Dim refRel As String = Txt(r("Reference"))
            Dim refProp As String = If(refRel <> "" AndAlso Not refRel.StartsWith("SIM-"), refRel, Txt(r("Description")))
            If refProp.Length > 60 Then refProp = refProp.Substring(0, 60)
            Return New With {.date = CDate(r("DateMouvement")).ToString("yyyy-MM-dd"), .desc = Txt(r("Description")),
                             .montant = Montant(Dcm(r("Montant"))), .ref = refProp}
        Catch
            Return Nothing
        End Try
    End Function

    ''' <summary>(T514) Les transmissions DAS de la compagnie, lues une fois par affichage (clé {F|Q}:{aaaa-mm-jj}).</summary>
    Private _trans As DataTable

    ''' <summary>(T514) La transmission (simulation) d'une période : numéro de confirmation, code de paiement, date ; sinon Nothing.</summary>
    Private Function TransmissionDe(g As String, fin As Date) As Object
        If _trans Is Nothing Then _trans = clsTransmissionGouv.Lister(ConnectionString, Company, clsTransmissionGouv.TypeDas)
        ' Une transmission « jusqu'à » une fin de période couvre aussi les périodes antérieures non remises :
        ' la plus proche transmission du même gouvernement dont la fin est égale ou postérieure.
        Dim trouve As DataRow = Nothing, finTrouve As Date = Date.MaxValue
        For Each r As DataRow In _trans.Rows
            Dim cle As String = Convert.ToString(r("Cle"))
            Dim d As Date
            If cle.Length < 3 OrElse Not cle.StartsWith(g & ":") OrElse
               Not Date.TryParseExact(cle.Substring(2), "yyyy-MM-dd", CultureInfo.InvariantCulture, DateTimeStyles.None, d) Then Continue For
            If d >= fin AndAlso d < finTrouve Then trouve = r : finTrouve = d
        Next
        If trouve Is Nothing Then Return Nothing
        Return New With {.conf = Txt(trouve("NumeroConfirmation")), .code = Txt(trouve("CodePaiement")), .fin = finTrouve.ToString("yyyy-MM-dd"),
                         .le = String.Format(L("transLe"), CDate(trouve("TransmisLe")).ToString("yyyy-MM-dd HH:mm"), Txt(trouve("Destinataire")))}
    End Function

    ''' <summary>
    ''' (T514) « Transmettre » une remise DAS — SIMULATION : les lignes de la période (s1119) partent
    ''' par courriel (clsTransmissionGouv, adresse TRANSMISSION_COURRIEL_DAS) avec le corps JSON ;
    ''' la transmission reçoit un numéro de confirmation et un code de paiement (s1137), une seule
    ''' fois par gouvernement et période.
    ''' </summary>
    Private Sub btnTransmettreDas_Click(sender As Object, e As EventArgs) Handles btnTransmettreDas.Click
        Dim g As String = hfGouv.Value
        Dim fin As Date
        If (g <> "F" AndAlso g <> "Q") OrElse
           Not Date.TryParseExact(hfFin.Value, "yyyy-MM-dd", CultureInfo.InvariantCulture, DateTimeStyles.None, fin) Then
            Retour("err", L("msgSaisie"))
            Return
        End If
        Try
            Dim p As New Collection
            p.Add(New SqlParameter("@CompanyGUID", Company))
            p.Add(New SqlParameter("@Gouvernement", g))
            p.Add(New SqlParameter("@Fin", fin))
            Dim ds As DataSet = ExecuteSQLds("s1119GetLignesRemiseDas", p)
            Dim total As Decimal = 0D, nb As Integer = 0
            If ds.Tables.Count > 1 AndAlso ds.Tables(1).Rows.Count > 0 Then
                total = Dcm(ds.Tables(1).Rows(0)("Montant")) : nb = Ent(ds.Tables(1).Rows(0)("NbPaies"))
            End If
            If nb = 0 Then
                Retour("err", L("msgRien"))
                Return
            End If
            Dim lignes As New List(Of String())
            Dim jl As New Newtonsoft.Json.Linq.JArray()
            For Each r As DataRow In ds.Tables(0).Rows
                If Dcm(r("Montant")) = 0D Then Continue For
                lignes.Add(New String() {"", Txt(r("Libelle")), Montant(Dcm(r("Montant"))), ""})
                jl.Add(New Newtonsoft.Json.Linq.JObject From {{"libelle", Txt(r("Libelle"))}, {"montant", Dcm(r("Montant"))}})
            Next
            lignes.Add(New String() {"", "Total à remettre", Montant(total), "1"})

            ' Le numéro d'employeur (s1118, 1re table)
            Dim pc As New Collection
            pc.Add(New SqlParameter("@CompanyGUID", Company))
            Dim dc As DataSet = ExecuteSQLds("s1118GetRemisesDasPaie", pc)
            Dim numero As String = ""
            If dc IsNot Nothing AndAlso dc.Tables.Count > 0 AndAlso dc.Tables(0).Rows.Count > 0 Then
                numero = Txt(dc.Tables(0).Rows(0)(If(g = "F", "NumeroEntrepriseFederal", "NumeroIdentificationRQ")))
            End If

            Dim org As String = If(g = "F", "ARC", "RQ")
            Dim titre As String = "Remise des retenues à la source (DAS) — " & If(g = "F", "ARC (Receveur général)", "Revenu Québec") & " — paies jusqu’au " & fin.ToString("yyyy-MM-dd")
            Dim entete As New List(Of KeyValuePair(Of String, String)) From {
                New KeyValuePair(Of String, String)("Compagnie", Convert.ToString(Company)),
                New KeyValuePair(Of String, String)(If(g = "F", "Numéro d’entreprise (RP)", "Numéro d’identification RQ"), If(numero = "", "(absent)", numero)),
                New KeyValuePair(Of String, String)("Fin de la période", fin.ToString("yyyy-MM-dd")),
                New KeyValuePair(Of String, String)("Nombre de paies", nb.ToString()),
                New KeyValuePair(Of String, String)("Transmise par", Convert.ToString(UserEmail))}
            Dim corps As New Newtonsoft.Json.Linq.JObject From {
                {"simulation", True}, {"type", "DAS"}, {"organisme", org}, {"gouvernement", g},
                {"compagnie", Convert.ToString(Company)}, {"numero", numero}, {"finPeriode", fin.ToString("yyyy-MM-dd")},
                {"nbPaies", nb}, {"lignes", jl}, {"total", total},
                {"reponse", New Newtonsoft.Json.Linq.JObject From {{"numeroConfirmation", "{CONFIRMATION}"}, {"codePaiement", "{CODE_PAIEMENT}"}}}}
            Dim r0 As DataRow = clsTransmissionGouv.Transmettre(ConnectionString, ConnectionStringMail, Company, clsTransmissionGouv.TypeDas, org,
                g & ":" & fin.ToString("yyyy-MM-dd"), Nothing, fin, total, corps.ToString(Newtonsoft.Json.Formatting.Indented),
                "[SIMULATION] " & titre & " — {CONFIRMATION}",
                clsTransmissionGouv.GabaritHtml(titre, entete, lignes, "Corps de la transmission (JSON) en pièce jointe."),
                clsTransmissionGouv.GabaritTexte(titre, entete, lignes), UserId, Convert.ToString(UserEmail))
            If r0 Is Nothing Then
                Retour("err", L("msgErreur"))
                Return
            End If
            Session(CleRouvrir) = g & "|" & fin.ToString("yyyy-MM-dd")   ' la boîte se rouvre sur cette période
            Retour("ok", String.Format(L(If(Convert.ToBoolean(r0("Existait")), "msgDejaTransmise", "msgTransmise")), NomGouv(g), Txt(r0("NumeroConfirmation")), Txt(r0("CodePaiement"))))
        Catch ex As LectureSeuleException
            Retour("err", ex.Message)
        Catch ex As Exception
            Retour("err", L("msgErreur") & ex.Message)
        End Try
    End Sub

    ' ---------- Outils ----------

    ''' <summary>Fin de la période de remise d'une paie : fin du mois (M) ou du trimestre (T) — règle de 60secPaie.</summary>
    Private Shared Function FinPeriode(datePaie As Date, frequence As String) As Date
        Dim mois As Integer = If(frequence = "T", ((datePaie.Month - 1) \ 3 + 1) * 3, datePaie.Month)
        Return New Date(datePaie.Year, mois, 1).AddMonths(1).AddDays(-1)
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

    Private Function NomGouv(g As String) As String
        Return L(If(g = "F", "gouvF", "gouvQ"))
    End Function

    Private Function Culture() As CultureInfo
        Return CultureInfo.GetCultureInfo(If(CurrentLang = "en", "en-CA", If(CurrentLang = "es", "es-ES", "fr-CA")))
    End Function
    Private Function DateLongue(d As Date) As String
        Return d.ToString(If(CurrentLang = "en", "MMMM d, yyyy", "d MMMM yyyy"), Culture())
    End Function
    Private Function DateCourte(o As Object) As String
        If o Is Nothing OrElse IsDBNull(o) Then Return ""
        Return CDate(o).ToString(If(CurrentLang = "en", "MMM d, yyyy", "d MMM yyyy"), Culture())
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
    Private Shared Function Ent(o As Object) As Integer
        Return If(o Is Nothing OrElse IsDBNull(o), 0, Convert.ToInt32(o))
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
            ' (T527) Remboursements d'excédent de DAS
            Case "rdCarteTitre" : Return Choose3(lang, "Remboursements d’excédent de DAS", "Source deduction overpayment refunds", "Reembolsos de excedente de retenciones")
            Case "rdCarteAide" : Return Choose3(lang, "Un versement en trop (paiement en double, erreur, rapprochement de fin d’année) est appliqué aux remises suivantes ou remboursé par l’ARC ou Revenu Québec. Enregistrez ici le remboursement reçu : l’ERP passe l’écriture (Banque au débit, impôt retenu au crédit).", "An overpayment (double payment, error, year-end reconciliation) is applied to the next remittances or refunded by the CRA or Revenu Québec. Record the refund received here: the ERP posts the entry (Bank debit, tax withheld credit).", "Un pago en exceso (pago doble, error, conciliación de fin de año) se aplica a las remesas siguientes o lo reembolsa la ARC o Revenu Québec. Registre aquí el reembolso recibido: el ERP registra el asiento (Banco al débito, impuesto retenido al crédito).")
            Case "rdDetTitre" : Return Choose3(lang, "Dépôt de Revenu Québec ou de l’ARC détecté dans votre relevé bancaire", "Deposit from Revenu Québec or the CRA found in your bank statement", "Depósito de Revenu Québec o de la ARC detectado en su estado de cuenta")
            Case "rdDetNote" : Return Choose3(lang, "Aucun rapport de taxe en remboursement n’a ce montant. Si c’est un remboursement d’excédent de DAS, confirmez la réception : l’écriture est passée à la date du dépôt et la ligne du relevé est rapprochée.", "No tax report in refund has this amount. If it is a source deduction overpayment refund, confirm the receipt: the entry is posted on the deposit date and the statement line is reconciled.", "Ningún informe de impuestos en reembolso tiene este monto. Si es un reembolso de excedente de retenciones, confirme la recepción: el asiento se registra en la fecha del depósito y la línea del estado de cuenta se concilia.")
            Case "rdAvecDepot" : Return Choose3(lang, "Confirmer la réception avec ce dépôt", "Confirm the receipt with this deposit", "Confirmar la recepción con este depósito")
            Case "rdMarquer" : Return Choose3(lang, "Enregistrer un remboursement reçu", "Record a refund received", "Registrar un reembolso recibido")
            Case "rdBoiteTitre" : Return Choose3(lang, "Confirmer la réception du remboursement", "Confirm the refund received", "Confirmar la recepción del reembolso")
            Case "rdIntro" : Return Choose3(lang, "Vous allez enregistrer un remboursement d’excédent de DAS. Cette action :", "You are about to record a source deduction overpayment refund. This action:", "Va a registrar un reembolso de excedente de retenciones. Esta acción:")
            Case "rdLi1" : Return Choose3(lang, "créera l’écriture de réception (1010 Banque au débit ; 2300 Impôt fédéral retenu ou 2305 Impôt provincial retenu au crédit — à reclasser au besoin)", "will create the receipt entry (1010 Bank debit; 2300 Federal tax withheld or 2305 Provincial tax withheld credit — reclassify if needed)", "creará el asiento de recepción (1010 Banco al débito; 2300 Impuesto federal retenido o 2305 Impuesto provincial retenido al crédito — reclasificar si es necesario)")
            Case "rdLi2" : Return Choose3(lang, "rapprochera la ligne du relevé bancaire, si vous partez d’un dépôt détecté", "will reconcile the bank statement line, if you start from a detected deposit", "conciliará la línea del estado de cuenta, si parte de un depósito detectado")
            Case "rdGouv" : Return Choose3(lang, "Remboursé par", "Refunded by", "Reembolsado por")
            Case "rdGF" : Return Choose3(lang, "ARC (fédéral)", "CRA (federal)", "ARC (federal)")
            Case "rdGQ" : Return Choose3(lang, "Revenu Québec", "Revenu Québec", "Revenu Québec")
            Case "rdMontantAvis" : Return Choose3(lang, "Montant reçu (selon l’avis)", "Amount received (per the notice)", "Monto recibido (según el aviso)")
            Case "rdMontant" : Return Choose3(lang, "Montant reçu", "Amount received", "Monto recibido")
            Case "rdDate" : Return Choose3(lang, "Date de réception", "Date received", "Fecha de recepción")
            Case "rdRef" : Return Choose3(lang, "Référence (facultatif)", "Reference (optional)", "Referencia (opcional)")
            Case "rdConfirmer" : Return Choose3(lang, "Confirmer la réception", "Confirm the receipt", "Confirmar la recepción")
            Case "rdStRecu" : Return Choose3(lang, "Reçu", "Received", "Recibido")
            Case "rdStRapproche" : Return Choose3(lang, "Reçu et rapproché", "Received and reconciled", "Recibido y conciliado")
            Case "rdAnnuler" : Return Choose3(lang, "Annuler la réception", "Cancel the receipt", "Anular la recepción")
            Case "rdConfAnnuler" : Return Choose3(lang, "Annuler la réception du remboursement de {0} ({1}, {2}) ? L’écriture sera extournée (retirée des livres) et le dépôt redeviendra à rapprocher.", "Cancel the receipt of the {0} refund ({1}, {2})? The entry will be reversed (removed from the books) and the deposit will be back to reconcile.", "¿Anular la recepción del reembolso de {0} ({1}, {2})? El asiento se anulará (saldrá de los libros) y el depósito volverá a estar por conciliar.")
            Case "rdInvalide" : Return Choose3(lang, "Gouvernement, montant ou date invalide.", "Invalid government, amount or date.", "Gobierno, monto o fecha no válidos.")
            Case "rdErreur" : Return Choose3(lang, "Le remboursement n’a pas pu être enregistré.", "The refund could not be recorded.", "No se pudo registrar el reembolso.")
            Case "titre" : Return Choose3(lang, "Remises DAS", "Source deduction remittances", "Remesas de retenciones")
            Case "sous" : Return Choose3(lang, "Les retenues à la source et les cotisations de l’employeur calculées sur vos paies, à remettre au fédéral et au Québec.", "Source deductions and employer contributions calculated on your payrolls, to remit to the federal and Québec governments.", "Las retenciones en la fuente y las cotizaciones del empleador calculadas en sus nóminas, a remitir al gobierno federal y a Quebec.")
            Case "sansPaie" : Return Choose3(lang, "Aucune paie n’est tenue pour cette compagnie dans 60secPaie : il n’y a pas de retenues à remettre ici.", "No payroll is kept for this company in 60secPaie: there are no deductions to remit here.", "No se lleva nómina para esta empresa en 60secPaie: no hay retenciones que remitir aquí.")
            Case "gouvF" : Return Choose3(lang, "Fédéral", "Federal", "Federal")
            Case "gouvQ" : Return Choose3(lang, "Québec", "Québec", "Quebec")
            Case "orgF" : Return Choose3(lang, "Agence du revenu du Canada (Receveur général) — impôt fédéral, AE", "Canada Revenue Agency (Receiver General) — federal tax, EI", "Agencia de ingresos de Canadá (Receptor general) — impuesto federal, SE")
            Case "orgQ" : Return Choose3(lang, "Revenu Québec — impôt du Québec, RRQ, RQAP, FSS, CNESST", "Revenu Québec — Québec tax, QPP, QPIP, HSF, CNESST", "Revenu Québec — impuesto de Quebec, RRQ, RQAP, FSS, CNESST")
            Case "numero" : Return Choose3(lang, "N°", "No.", "N.º")
            Case "aRemettre" : Return Choose3(lang, "{0} paie(s) à remettre, la plus ancienne du {1}", "{0} pay(s) to remit, the oldest on {1}", "{0} nómina(s) a remitir, la más antigua del {1}")
            Case "echeance" : Return Choose3(lang, "Échéance : {0}", "Due: {0}", "Vencimiento: {0}")
            Case "echeanceRetard" : Return Choose3(lang, "En retard — échéance : {0}", "Overdue — due: {0}", "Atrasado — vencimiento: {0}")
            Case "rienDu" : Return Choose3(lang, "Rien à remettre : toutes les paies sont remises.", "Nothing to remit: all pays are remitted.", "Nada que remitir: todas las nóminas están remitidas.")
            Case "frequence" : Return Choose3(lang, "Fréquence", "Frequency", "Frecuencia")
            Case "freqM" : Return Choose3(lang, "mensuelle", "monthly", "mensual")
            Case "freqT" : Return Choose3(lang, "trimestrielle", "quarterly", "trimestral")
            Case "btnRemettre" : Return Choose3(lang, "Remettre", "Remit", "Remitir")
            Case "lienRQ" : Return Choose3(lang, "Mon dossier — Revenu Québec", "My Account — Revenu Québec", "Mon dossier — Revenu Québec")
            Case "lienARC" : Return Choose3(lang, "Mon dossier d’entreprise — ARC", "My Business Account — CRA", "Mon dossier d’entreprise — ARC")
            Case "aideRQ" : Return Choose3(lang, "Payez à Revenu Québec (Mon dossier, banque en ligne ou prélèvement), puis confirmez la remise ici.", "Pay Revenu Québec (My Account, online banking or debit), then confirm the remittance here.", "Pague a Revenu Québec (Mon dossier, banca en línea o débito); luego confirme la remesa aquí.")
            Case "aideARC" : Return Choose3(lang, "Payez au Receveur général (Mon dossier d’entreprise ou banque en ligne), puis confirmez la remise ici.", "Pay the Receiver General (My Business Account or online banking), then confirm the remittance here.", "Pague al Receptor general (Mon dossier d’entreprise o banca en línea); luego confirme la remesa aquí.")
            Case "paiesJusquau" : Return Choose3(lang, "Paies jusqu’au {0}", "Pays up to {0}", "Nóminas hasta el {0}")
            Case "nbPaies" : Return Choose3(lang, "{0} paie(s)", "{0} pay(s)", "{0} nómina(s)")
            Case "historique" : Return Choose3(lang, "Historique des remises", "Remittance history", "Historial de remesas")
            Case "histoVide" : Return Choose3(lang, "Aucune remise enregistrée.", "No remittance recorded.", "Ninguna remesa registrada.")
            Case "hDate" : Return Choose3(lang, "Payée le", "Paid on", "Pagada el")
            Case "hGouv" : Return Choose3(lang, "Gouvernement", "Government", "Gobierno")
            Case "hJusquau" : Return Choose3(lang, "Paies jusqu’au", "Pays up to", "Nóminas hasta")
            Case "hPaies" : Return Choose3(lang, "Paies", "Pays", "Nóminas")
            Case "hTotal" : Return Choose3(lang, "Total", "Total", "Total")
            Case "hRef" : Return Choose3(lang, "Référence", "Reference", "Referencia")
            Case "hStatut" : Return Choose3(lang, "Statut", "Status", "Estado")
            Case "cheque" : Return Choose3(lang, "Chèque", "Cheque", "Cheque")
            Case "stPayee" : Return Choose3(lang, "Payée", "Paid", "Pagada")
            Case "stAnnulee" : Return Choose3(lang, "Annulée", "Cancelled", "Anulada")
            Case "btnAnnuler" : Return Choose3(lang, "Annuler", "Cancel", "Anular")
            Case "confAnnuler" : Return Choose3(lang, "Annuler la remise de {0} au {1} payée le {2} ? Ses paies redeviendront à remettre.", "Cancel the {0} remittance to {1} paid on {2}? Its pays will be to remit again.", "¿Anular la remesa de {0} a {1} pagada el {2}? Sus nóminas volverán a estar por remitir.")
            Case "note" : Return Choose3(lang, "Les montants viennent des paies de 60secPaie ; une remise enregistrée ici l’est aussi dans 60secPaie. La cotisation CNESST (versement périodique) se paie avec la remise à Revenu Québec.", "The amounts come from 60secPaie payrolls; a remittance recorded here is also recorded in 60secPaie. The CNESST premium (periodic payment) is paid with the Revenu Québec remittance.", "Los importes vienen de las nóminas de 60secPaie; una remesa registrada aquí también lo está en 60secPaie. La cotización CNESST (pago periódico) se paga con la remesa a Revenu Québec.")
            Case "o1" : Return Choose3(lang, "Détail de la remise", "Remittance details", "Detalle de la remesa")
            Case "o2" : Return Choose3(lang, "Votre remise, ligne par ligne", "Your remittance, line by line", "Su remesa, línea por línea")
            Case "o3" : Return Choose3(lang, "Détail des paies", "Pay details", "Detalle de las nóminas")
            Case "transmis" : Return Choose3(lang, "Transmis", "Filed", "Transmitido")
            Case "transmisTitre" : Return Choose3(lang, "Remise transmise au gouvernement, paiement pas encore confirmé (« Confirmer la remise »)", "Remittance filed with the government, payment not yet confirmed (""Confirm the remittance"")", "Remesa transmitida al gobierno, pago aún no confirmado («Confirmar la remesa»)")
            Case "detTitre" : Return Choose3(lang, "Paiement détecté dans votre relevé bancaire", "Payment found in your bank statement", "Pago detectado en su estado de cuenta")
            Case "detTexte" : Return Choose3(lang, "Ce retrait correspond au total de cette remise. Utilisez-le : la date et la référence du retrait sont reprises ci-dessous, puis « Confirmer la remise ».", "This withdrawal matches this remittance’s total. Use it: the withdrawal date and reference are filled in below, then ""Confirm the remittance"".", "Este retiro corresponde al total de esta remesa. Úselo: la fecha y la referencia del retiro se copian abajo, luego «Confirmar la remesa».")
            Case "detBouton" : Return Choose3(lang, "Utiliser ce paiement", "Use this payment", "Usar este pago")
            Case "o4" : Return Choose3(lang, "Comment payer", "How to pay", "Cómo pagar")
            ' (T532) « Payer par votre banque en ligne » en étapes
            Case "pbTitre" : Return Choose3(lang, "Payer par votre banque en ligne", "Pay through your online banking", "Pagar en su banca en línea")
            Case "pbE1" : Return Choose3(lang, "Ajoutez le bénéficiaire dans votre banque", "Add the payee in your bank", "Agregue el beneficiario en su banco")
            Case "pbE1t" : Return Choose3(lang, "Une seule fois : cherchez-le dans la liste des fournisseurs de votre banque (le nom exact varie).", "Only once: look for it in your bank’s payee list (the exact name varies).", "Solo una vez: búsquelo en la lista de beneficiarios de su banco (el nombre exacto varía).")
            Case "pbPayeeF" : Return Choose3(lang, "ARC – Retenues sur la paie (versement courant)", "CRA – Payroll deductions (current remittance)", "ARC – Retenciones sobre la nómina (remesa corriente)")
            Case "pbPayeeQ" : Return Choose3(lang, "Revenu Québec – Retenues à la source et cotisations de l’employeur", "Revenu Québec – Source deductions and employer contributions", "Revenu Québec – Retenciones en la fuente y cotizaciones del empleador")
            Case "pbE2F" : Return Choose3(lang, "Inscrivez votre numéro d’entreprise (RP)", "Enter your business number (RP)", "Ingrese su número de empresa (RP)")
            Case "pbE2Q" : Return Choose3(lang, "Inscrivez votre numéro d’identification (RS)", "Enter your identification number (RS)", "Ingrese su número de identificación (RS)")
            Case "pbE2t" : Return Choose3(lang, "C’est le numéro de compte du bénéficiaire dans votre banque.", "It is the payee account number in your bank.", "Es el número de cuenta del beneficiario en su banco.")
            Case "pbE3" : Return Choose3(lang, "Payez le montant", "Pay the amount", "Pague el monto")
            Case "pbE3t" : Return Choose3(lang, "Le total de la remise pour cette période, avant l’échéance, pour éviter les intérêts et la pénalité.", "The total remittance for this period, before the due date, to avoid interest and penalty.", "El total de la remesa para este período, antes del vencimiento, para evitar intereses y penalidad.")
            Case "pbAussi" : Return Choose3(lang, "Vous pouvez aussi payer en ligne dans", "You can also pay online in", "También puede pagar en línea en")
            Case "pbE4" : Return Choose3(lang, "Notez la confirmation", "Note the confirmation", "Anote la confirmación")
            Case "pbE4t" : Return Choose3(lang, "Gardez le numéro de confirmation de la banque : il sert de référence à la remise.", "Keep the bank confirmation number: it is the remittance reference.", "Guarde el número de confirmación del banco: sirve de referencia a la remesa.")
            Case "pbE5" : Return Choose3(lang, "Confirmez la remise", "Confirm the remittance", "Confirme la remesa")
            Case "pbAutres" : Return Choose3(lang, "Autres façons de payer", "Other ways to pay", "Otras formas de pagar")
            Case "cpBesoin" : Return Choose3(lang, "Ce qu’il vous faut", "What you need", "Lo que necesita")
            Case "cpMontant" : Return Choose3(lang, "Montant à payer", "Amount to pay", "Monto a pagar")
            Case "cpManque" : Return Choose3(lang, "absent : inscrivez-le dans la fiche de la compagnie (60secPaie)", "missing: enter it in the company file (60secPaie)", "falta: ingréselo en la ficha de la compañía (60secPaie)")
            Case "numLibF" : Return Choose3(lang, "Numéro d’entreprise (RP)", "Business number (RP)", "Número de empresa (RP)")
            Case "numLibQ" : Return Choose3(lang, "Numéro d’identification (RS)", "Identification number (RS)", "Número de identificación (RS)")
            Case "cpFini" : Return Choose3(lang, "Une fois payé", "Once paid", "Una vez pagado")
            Case "cpFiniTxt" : Return Choose3(lang, "Entrez la date du paiement et la référence (numéro de confirmation de la banque, par exemple) sous les onglets, puis cliquez « Confirmer la remise » : l’ERP enregistre la remise et ses paies ne sont plus à remettre.", "Enter the payment date and reference (the bank’s confirmation number, for example) below the tabs, then click ""Confirm the remittance"": the ERP records the remittance and its pays are no longer due.", "Ingrese la fecha del pago y la referencia (el número de confirmación del banco, por ejemplo) debajo de las pestañas y haga clic en «Confirmar la remesa»: el ERP registra la remesa y sus nóminas ya no están pendientes.")
            Case "copier" : Return Choose3(lang, "Copier", "Copy", "Copiar")
            Case "copie" : Return Choose3(lang, "Copié", "Copied", "Copiado")
            Case "pDate" : Return Choose3(lang, "Date de paie", "Pay date", "Fecha de pago")
            Case "pPeriode" : Return Choose3(lang, "Période de paie", "Pay period", "Período de pago")
            Case "pEmp" : Return Choose3(lang, "Employés", "Employees", "Empleados")
            Case "pBrut" : Return Choose3(lang, "Brut versé", "Gross paid", "Bruto pagado")
            Case "pMontant" : Return Choose3(lang, "À remettre", "To remit", "A remitir")
            Case "pVide" : Return Choose3(lang, "Aucune paie dans cette période.", "No pay in this period.", "Ninguna nómina en este período.")
            Case "lignesAide" : Return Choose3(lang, "Recopiez ces montants dans le formulaire de paiement du gouvernement (ou dans votre banque en ligne).", "Copy these amounts into the government’s payment form (or your online banking).", "Copie estos montos en el formulario de pago del gobierno (o en su banca en línea).")
            Case "bPeriode" : Return Choose3(lang, "Remettre les paies", "Remit the pays", "Remitir las nóminas")
            Case "bTotal" : Return Choose3(lang, "TOTAL À REMETTRE", "TOTAL TO REMIT", "TOTAL A REMITIR")
            Case "bDate" : Return Choose3(lang, "Date du paiement", "Payment date", "Fecha del pago")
            Case "bRef" : Return Choose3(lang, "Référence", "Reference", "Referencia")
            Case "bRefPh" : Return Choose3(lang, "N° de confirmation, …", "Confirmation no., …", "N.º de confirmación, …")
            Case "bConfirmer" : Return Choose3(lang, "Confirmer la remise", "Confirm the remittance", "Confirmar la remesa")
            Case "bAnnuler" : Return Choose3(lang, "Annuler", "Cancel", "Cancelar")
            Case "msgRemis" : Return Choose3(lang, "Remise au {0} enregistrée.", "Remittance to {0} recorded.", "Remesa a {0} registrada.")
            Case "msgTransmise" : Return Choose3(lang, "Remise au {0} transmise (simulation) : confirmation {1}.", "Remittance to {0} filed (simulation): confirmation {1}.", "Remesa a {0} transmitida (simulación): confirmación {1}.")
            Case "reinit" : Return Choose3(lang, "Réinitialiser (test)", "Reset (test)", "Restablecer (prueba)")
            Case "reinitTitre" : Return Choose3(lang, "Pour les tests seulement", "For testing only", "Solo para pruebas")
            Case "reinitConfTrans" : Return Choose3(lang, "Réinitialiser cette période pour un test ? La transmission (simulation) est annulée.", "Reset this period for a test? The (simulated) filing is cancelled.", "¿Restablecer este período para una prueba? La transmisión (simulación) se anula.")
            Case "reinitConfRemise" : Return Choose3(lang, "Réinitialiser cette remise pour un test ? La remise est annulée (ses paies redeviennent à remettre) et sa transmission (simulation) aussi : vous pourrez la remettre de nouveau.", "Reset this remittance for a test? The remittance is cancelled (its pays are to remit again) and so is its (simulated) filing: you can remit it again.", "¿Restablecer esta remesa para una prueba? La remesa se anula (sus nóminas vuelven a estar por remitir) y también su transmisión (simulación): podrá remitirla de nuevo.")
            Case "msgReinit" : Return Choose3(lang, "Réinitialisé : vous pouvez remettre cette période de nouveau.", "Reset: you can remit this period again.", "Restablecido: puede remitir este período de nuevo.")
            Case "msgDejaTransmise" : Return Choose3(lang, "Déjà transmise au {0} : confirmation {1}.", "Already filed with {0}: confirmation {1}.", "Ya transmitida a {0}: confirmación {1}.")
            Case "transLe" : Return Choose3(lang, "Transmise le {0} (simulation : envoyée par courriel à {1}, rien n’a été transmis au gouvernement).", "Filed on {0} (simulation: emailed to {1}; nothing was sent to the government).", "Transmitida el {0} (simulación: enviada por correo a {1}; nada se transmitió al gobierno).")
            Case "bTransTitre" : Return Choose3(lang, "Transmission au gouvernement", "Filing with the government", "Transmisión al gobierno")
            Case "bTransmettre" : Return Choose3(lang, "Transmettre", "File", "Transmitir")
            Case "bTransAide" : Return Choose3(lang, "Envoie la remise de cette période et reçoit un numéro de confirmation. En attendant l’autorisation du gouvernement, c’est une simulation : la remise part par courriel.", "Sends this period's remittance and receives a confirmation number. Until the government authorizes it, this is a simulation: the remittance is sent by email.", "Envía la remesa de este período y recibe un número de confirmación. Hasta la autorización del gobierno, es una simulación: la remesa se envía por correo.")
            Case "bTransConf" : Return Choose3(lang, "Transmettre la remise de cette période ({0}) ? Simulation : elle sera envoyée par courriel à {1}, avec un numéro de confirmation fictif. Une remise ne se transmet qu’une fois.", "File this period's remittance ({0})? Simulation: it will be emailed to {1}, with a mock confirmation number. A remittance is filed only once.", "¿Transmitir la remesa de este período ({0})? Simulación: se enviará por correo a {1}, con un número de confirmación ficticio. Una remesa se transmite una sola vez.")
            Case "bConfNo" : Return Choose3(lang, "Numéro de confirmation", "Confirmation number", "Número de confirmación")
            Case "bCode" : Return Choose3(lang, "Code de paiement", "Payment code", "Código de pago")
            Case "msgRien" : Return Choose3(lang, "Rien à remettre pour cette période : aucune paie n’a été enregistrée.", "Nothing to remit for this period: no pay was recorded.", "Nada que remitir para este período: no se registró ninguna nómina.")
            Case "msgAnnule" : Return Choose3(lang, "Remise annulée : ses paies sont de nouveau à remettre.", "Remittance cancelled: its pays are to remit again.", "Remesa anulada: sus nóminas vuelven a estar por remitir.")
            Case "msgSaisie" : Return Choose3(lang, "Saisie invalide.", "Invalid entry.", "Entrada no válida.")
            Case "msgErreur" : Return Choose3(lang, "Erreur : ", "Error: ", "Error: ")
            Case "docBouton" : Return Choose3(lang, "Pourquoi et comment remettre ?", "Why and how to remit?", "¿Por qué y cómo remitir?")
            Case "imprimer" : Return Choose3(lang, "🖨 Imprimer", "🖨 Print", "🖨 Imprimir")
            Case "imprLe" : Return Choose3(lang, "Imprimé le", "Printed on", "Impreso el")
            Case "imprVide" : Return Choose3(lang, "Rien à imprimer pour l’instant.", "Nothing to print yet.", "Nada que imprimir por ahora.")
            Case "imprBloque" : Return Choose3(lang, "Le navigateur a bloqué la fenêtre d’impression : autorisez les fenêtres pour cette page.", "The browser blocked the print window: allow pop-ups for this page.", "El navegador bloqueó la ventana de impresión: permita las ventanas emergentes para esta página.")
            Case "docFermer" : Return Choose3(lang, "Fermer", "Close", "Cerrar")
            Case "docTitre" : Return Choose3(lang, "Pourquoi et comment remettre les retenues à la source (DAS) ?", "Why and how to remit source deductions?", "¿Por qué y cómo remitir las retenciones en la fuente?")
            Case "docIntro" : Return Choose3(lang, "À chaque paie, vous retenez de l’impôt et des cotisations sur le salaire de vos employés et vous y ajoutez vos propres cotisations d’employeur. Cet argent ne vous appartient pas : vous le détenez pour les gouvernements et devez le leur remettre à date fixe.", "With each pay, you withhold tax and contributions from your employees’ wages and add your own employer contributions. This money is not yours: you hold it for the governments and must remit it to them on a set date.", "En cada nómina, usted retiene impuestos y cotizaciones del salario de sus empleados y añade sus propias cotizaciones de empleador. Ese dinero no le pertenece: lo guarda para los gobiernos y debe remitírselo en una fecha fija.")
            Case "docT1" : Return Choose3(lang, "1. De l’argent détenu en fiducie", "1. Money held in trust", "1. Dinero guardado en fideicomiso")
            Case "docP1" : Return Choose3(lang, "Les retenues appartiennent aux employés et aux gouvernements dès la paie. Ne pas les remettre, c’est garder l’argent des autres : les pénalités sont sévères et les administrateurs de la compagnie peuvent en être tenus personnellement responsables. C’est souvent la première dette réclamée quand une entreprise éprouve des difficultés.", "Deductions belong to the employees and the governments from the moment of the pay. Not remitting them means keeping other people’s money: penalties are severe and the company’s directors can be held personally liable. It is often the first debt claimed when a business struggles.", "Las retenciones pertenecen a los empleados y a los gobiernos desde la nómina. No remitirlas es quedarse con el dinero ajeno: las penalidades son severas y los administradores de la empresa pueden ser responsables personalmente. A menudo es la primera deuda reclamada cuando una empresa tiene dificultades.")
            Case "docT2" : Return Choose3(lang, "2. Deux gouvernements, deux remises", "2. Two governments, two remittances", "2. Dos gobiernos, dos remesas")
            Case "docP2" : Return Choose3(lang, "Au Québec, chaque période donne deux paiements séparés. Au fédéral (Agence du revenu du Canada, Receveur général) : l’impôt fédéral et l’assurance-emploi, part de l’employé et de l’employeur. À Revenu Québec : l’impôt du Québec, le RRQ, le RQAP (employé et employeur), le Fonds des services de santé et le versement périodique à la CNESST.", "In Québec, each period gives two separate payments. To the federal government (Canada Revenue Agency, Receiver General): federal tax and employment insurance, employee and employer shares. To Revenu Québec: Québec tax, QPP, QPIP (employee and employer), the Health Services Fund and the CNESST periodic payment.", "En Quebec, cada período da dos pagos separados. Al gobierno federal (Agencia de ingresos de Canadá, Receptor general): impuesto federal y seguro de empleo, parte del empleado y del empleador. A Revenu Québec: impuesto de Quebec, RRQ, RQAP (empleado y empleador), el Fondo de servicios de salud y el pago periódico a la CNESST.")
            Case "docT3" : Return Choose3(lang, "3. Fréquence et échéance", "3. Frequency and due date", "3. Frecuencia y vencimiento")
            Case "docP3" : Return Choose3(lang, "Chaque gouvernement vous attribue une fréquence selon le montant moyen de vos retenues : trimestrielle pour les petits employeurs, mensuelle (le cas le plus courant, paiement au plus tard le 15 du mois suivant), ou deux à quatre fois par mois pour les plus gros. Le paiement doit être reçu à la date d’échéance, pas seulement envoyé : prévoyez le délai de votre banque.", "Each government assigns you a frequency based on your average deductions: quarterly for small employers, monthly (the most common case, payment due by the 15th of the following month), or two to four times a month for the largest. The payment must be received by the due date, not just sent: allow for your bank’s delay.", "Cada gobierno le asigna una frecuencia según el importe medio de sus retenciones: trimestral para los pequeños empleadores, mensual (el caso más común, pago a más tardar el 15 del mes siguiente), o de dos a cuatro veces al mes para los más grandes. El pago debe recibirse en la fecha de vencimiento, no solo enviarse: prevea el plazo de su banco.")
            Case "docT4" : Return Choose3(lang, "4. Comment payer", "4. How to pay", "4. Cómo pagar")
            Case "docP4" : Return Choose3(lang, "Par la banque en ligne (fournisseurs Receveur général – retenues et Revenu Québec – retenues, avec votre numéro d’entreprise ou d’identification), par débit préautorisé dans Mon dossier d’entreprise de l’ARC ou Mon dossier de Revenu Québec, ou au comptoir de votre institution financière avec le bordereau. Les liens Mon dossier sont sur chaque carte de cette page.", "Through online banking (Receiver General – payroll deductions and Revenu Québec – source deductions payees, with your business or identification number), by pre-authorized debit in the CRA’s My Business Account or Revenu Québec’s My Account, or at your financial institution’s counter with the voucher. The My Account links are on each card of this page.", "Por banca en línea (beneficiarios Receptor general – retenciones y Revenu Québec – retenciones, con su número de empresa o de identificación), por débito preautorizado en Mon dossier d’entreprise de la ARC o Mon dossier de Revenu Québec, o en la ventanilla de su institución financiera con el comprobante. Los enlaces Mon dossier están en cada tarjeta de esta página.")
            Case "docT5" : Return Choose3(lang, "5. En cas de retard", "5. If you are late", "5. En caso de retraso")
            Case "docP5" : Return Choose3(lang, "Une remise en retard entraîne une pénalité qui augmente avec le nombre de jours de retard (de 3 % à 10 % du montant, et davantage en cas de récidive au fédéral), plus des intérêts. Une remise partielle à temps vaut mieux qu’aucune remise.", "A late remittance brings a penalty that grows with the number of days late (3% to 10% of the amount, and more for repeated late federal remittances), plus interest. A partial remittance on time is better than none.", "Una remesa atrasada conlleva una penalidad que aumenta con los días de retraso (del 3 % al 10 % del importe, y más en caso de reincidencia a nivel federal), más intereses. Una remesa parcial a tiempo es mejor que ninguna.")
            Case "docT6" : Return Choose3(lang, "6. En fin d’année", "6. At year end", "6. Al final del año")
            Case "docP6" : Return Choose3(lang, "Avant la fin de février, les feuillets T4 et RL-1 et leurs sommaires concilient les retenues de l’année avec les remises faites. Des remises complètes et à l’heure évitent un solde à payer et les avis de cotisation qui suivent.", "Before the end of February, the T4 and RL-1 slips and their summaries reconcile the year’s deductions with the remittances made. Complete, on-time remittances avoid a balance to pay and the notices of assessment that follow.", "Antes de fin de febrero, los comprobantes T4 y RL-1 y sus resúmenes concilian las retenciones del año con las remesas efectuadas. Remesas completas y a tiempo evitan un saldo a pagar y los avisos de cotización que siguen.")
            Case "docT7" : Return Choose3(lang, "7. Ce que cette page fait pour vous", "7. What this page does for you", "7. Lo que esta página hace por usted")
            Case "docP7" : Return Choose3(lang, "Les montants viennent de vos paies de 60secPaie : soldes dus, échéances, lignes de chaque remise et liste des remises de l’exercice. Une remise confirmée ici est enregistrée dans 60secPaie et retire l’activité du tableau de bord ; elle n’envoie pas l’argent : le paiement se fait chez le gouvernement.", "The amounts come from your 60secPaie payrolls: balances due, due dates, each remittance’s lines and the list of the year’s remittances. A remittance confirmed here is recorded in 60secPaie and removes the dashboard activity; it does not send the money: payment is made with the government.", "Los importes vienen de sus nóminas de 60secPaie: saldos adeudados, vencimientos, líneas de cada remesa y lista de las remesas del ejercicio. Una remesa confirmada aquí se registra en 60secPaie y retira la actividad del tablero; no envía el dinero: el pago se hace con el gobierno.")
            Case "docT8" : Return Choose3(lang, "Marche à suivre", "Steps", "Pasos")
            Case "docE1" : Return Choose3(lang, "Vérifiez que les paies de la période sont faites et comptabilisées dans 60secPaie.", "Check that the period’s pays are done and posted in 60secPaie.", "Verifique que las nóminas del período estén hechas y contabilizadas en 60secPaie.")
            Case "docE2" : Return Choose3(lang, "Sur la carte du gouvernement, cliquez Remettre et choisissez la période : la boîte donne chaque ligne et le total à payer.", "On the government’s card, click Remit and choose the period: the box gives each line and the total to pay.", "En la tarjeta del gobierno, haga clic en Remitir y elija el período: el cuadro da cada línea y el total a pagar.")
            Case "docE3" : Return Choose3(lang, "Payez ce total au gouvernement (lien Mon dossier, banque en ligne ou institution financière) avant l’échéance et notez le numéro de confirmation.", "Pay that total to the government (My Account link, online banking or financial institution) before the due date and note the confirmation number.", "Pague ese total al gobierno (enlace Mon dossier, banca en línea o institución financiera) antes del vencimiento y anote el número de confirmación.")
            Case "docE4" : Return Choose3(lang, "Revenez dans la boîte, entrez la date du paiement et la référence, puis Confirmer la remise.", "Come back to the box, enter the payment date and reference, then Confirm the remittance.", "Vuelva al cuadro, ingrese la fecha del pago y la referencia, y luego Confirmar la remesa.")
            Case "docE5" : Return Choose3(lang, "Faites de même pour l’autre gouvernement ; la période est alors entièrement remise dans la liste de l’exercice.", "Do the same for the other government; the period is then fully remitted in the year’s list.", "Haga lo mismo con el otro gobierno; el período queda entonces totalmente remitido en la lista del ejercicio.")
            Case "exTitre" : Return Choose3(lang, "Remises de l’exercice {0}", "Remittances for fiscal year {0}", "Remesas del ejercicio {0}")
            Case "exercice" : Return Choose3(lang, "Exercice :", "Fiscal year:", "Ejercicio:")
            Case "exDu" : Return Choose3(lang, "Du {0} au {1}", "From {0} to {1}", "Del {0} al {1}")
            Case "lPeriode" : Return Choose3(lang, "Période", "Period", "Período")
            Case "lEcheance" : Return Choose3(lang, "Échéance", "Due date", "Vencimiento")
            Case "trimestre" : Return Choose3(lang, "T{0} {1}", "Q{0} {1}", "T{0} {1}")
            Case "aucunePaie" : Return Choose3(lang, "Aucune paie", "No pay", "Ninguna nómina")
            Case "remis" : Return Choose3(lang, "Remis", "Remitted", "Remitido")
            Case "le" : Return Choose3(lang, "le {0}", "on {0}", "el {0}")
            Case "enRetard" : Return Choose3(lang, "En retard", "Overdue", "Atrasado")
            Case "enCours" : Return Choose3(lang, "En cours", "In progress", "En curso")
            Case "aRemettreCourt" : Return Choose3(lang, "À produire", "To file", "Por presentar")
            Case "partiel" : Return Choose3(lang, "déjà remis : {0}", "already remitted: {0}", "ya remitido: {0}")
            Case "exTotal" : Return Choose3(lang, "Total de l’exercice", "Fiscal year total", "Total del ejercicio")
            Case "exTotaux" : Return Choose3(lang, "Remis : {0} · À remettre : {1}", "Remitted: {0} · To remit: {1}", "Remitido: {0} · Por remitir: {1}")
            Case "exNote" : Return Choose3(lang, "Une ligne par période de remise de l’exercice, selon la fréquence de 60secPaie. « En cours » : la période n’est pas terminée. Remettre ouvre la boîte sur cette période (toutes les paies non remises jusqu’à sa fin).", "One row per remittance period of the fiscal year, according to the 60secPaie frequency. ""In progress"": the period is not over. Remit opens the box on that period (all unremitted pays up to its end).", "Una fila por período de remesa del ejercicio, según la frecuencia de 60secPaie. «En curso»: el período no ha terminado. Remitir abre el cuadro en ese período (todas las nóminas no remitidas hasta su fin).")
        End Select
        Return key
    End Function

End Class
