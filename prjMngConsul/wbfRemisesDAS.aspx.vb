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
    End Sub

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

    ''' <summary>Message gardé en session, puis retour à la page (une actualisation ne renvoie rien).</summary>
    Private Sub Retour(niveau As String, message As String)
        Session(CleMessage) = niveau & "|" & message
        Response.Redirect(Request.Url.AbsolutePath, False)
        Context.ApplicationInstance.CompleteRequest()
    End Sub

    Private Sub AfficherMessage()
        Dim m As String = Convert.ToString(Session(CleMessage))
        Session.Remove(CleMessage)
        If String.IsNullOrEmpty(m) Then Return
        Dim i As Integer = m.IndexOf("|"c)
        If i < 0 Then Return
        litStatut.Text = "<div class=""rg-msg " & If(m.Substring(0, i) = "ok", "ok", "err") & """>" & Server.HtmlEncode(m.Substring(i + 1)) & "</div>"
    End Sub

    ' ---------- Affichage ----------

    Private Sub Afficher()
        Dim p As New Collection
        p.Add(New SqlParameter("@CompanyGUID", Company))
        Dim ds As DataSet = ExecuteSQLds("s1118GetRemisesDasPaie", p)
        If ds Is Nothing OrElse ds.Tables.Count < 4 OrElse ds.Tables(0).Rows.Count = 0 Then
            litContenu.Text = "<div class=""rg-msg info"">" & Server.HtmlEncode(L("sansPaie")) & "</div>"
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
                    {"url", url}, {"lien", lien}, {"aide", L(If(g = "F", "aideARC", "aideRQ"))}}
            End If
        Next
        sb.Append("</div>")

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
                End If
                sb.Append("</td></tr>")
            Next
            sb.Append("</tbody></table>")
        End If
        sb.Append("<p class=""rg-note"">").Append(Server.HtmlEncode(L("note"))).Append("</p></div>")
        litContenu.Text = sb.ToString()

        Dim libelles As New Dictionary(Of String, String) From {
            {"periode", L("bPeriode")}, {"total", L("bTotal")}, {"date", L("bDate")}, {"ref", L("bRef")},
            {"refPh", L("bRefPh")}, {"confirmer", L("bConfirmer")}, {"annuler", L("bAnnuler")}}
        litDonnees.Text = "<script>window.RG_D=" & JsonConvert.SerializeObject(donnees).Replace("</", "<\/") &
                          ";window.RG_L=" & JsonConvert.SerializeObject(libelles).Replace("</", "<\/") & ";</script>"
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
        sb.Append("<span class=""rg-pill ").Append(If(retard, "rt", If(enCours, "an", "af"))).Append(""">")
        sb.Append(Server.HtmlEncode(L(If(retard, "enRetard", If(enCours, "enCours", "aRemettreCourt"))))).Append("</span> <b>").Append(Server.HtmlEncode(Montant(reste))).Append("</b>")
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
            lignes.Add(New With {.libelle = Txt(r("Libelle")), .montant = Montant(Dcm(r("Montant")))})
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
            .total = Montant(total), .lignes = lignes}
    End Function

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
            Case "bPeriode" : Return Choose3(lang, "Remettre les paies", "Remit the pays", "Remitir las nóminas")
            Case "bTotal" : Return Choose3(lang, "TOTAL À REMETTRE", "TOTAL TO REMIT", "TOTAL A REMITIR")
            Case "bDate" : Return Choose3(lang, "Date du paiement", "Payment date", "Fecha del pago")
            Case "bRef" : Return Choose3(lang, "Référence", "Reference", "Referencia")
            Case "bRefPh" : Return Choose3(lang, "N° de confirmation, …", "Confirmation no., …", "N.º de confirmación, …")
            Case "bConfirmer" : Return Choose3(lang, "Confirmer la remise", "Confirm the remittance", "Confirmar la remesa")
            Case "bAnnuler" : Return Choose3(lang, "Annuler", "Cancel", "Cancelar")
            Case "msgRemis" : Return Choose3(lang, "Remise au {0} enregistrée.", "Remittance to {0} recorded.", "Remesa a {0} registrada.")
            Case "msgRien" : Return Choose3(lang, "Rien à remettre pour cette période : aucune paie n’a été enregistrée.", "Nothing to remit for this period: no pay was recorded.", "Nada que remitir para este período: no se registró ninguna nómina.")
            Case "msgAnnule" : Return Choose3(lang, "Remise annulée : ses paies sont de nouveau à remettre.", "Remittance cancelled: its pays are to remit again.", "Remesa anulada: sus nóminas vuelven a estar por remitir.")
            Case "msgSaisie" : Return Choose3(lang, "Saisie invalide.", "Invalid entry.", "Entrada no válida.")
            Case "msgErreur" : Return Choose3(lang, "Erreur : ", "Error: ", "Error: ")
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
            Case "aRemettreCourt" : Return Choose3(lang, "À remettre", "To remit", "Por remitir")
            Case "partiel" : Return Choose3(lang, "déjà remis : {0}", "already remitted: {0}", "ya remitido: {0}")
            Case "exTotal" : Return Choose3(lang, "Total de l’exercice", "Fiscal year total", "Total del ejercicio")
            Case "exTotaux" : Return Choose3(lang, "Remis : {0} · À remettre : {1}", "Remitted: {0} · To remit: {1}", "Remitido: {0} · Por remitir: {1}")
            Case "exNote" : Return Choose3(lang, "Une ligne par période de remise de l’exercice, selon la fréquence de 60secPaie. « En cours » : la période n’est pas terminée. Remettre ouvre la boîte sur cette période (toutes les paies non remises jusqu’à sa fin).", "One row per remittance period of the fiscal year, according to the 60secPaie frequency. ""In progress"": the period is not over. Remit opens the box on that period (all unremitted pays up to its end).", "Una fila por período de remesa del ejercicio, según la frecuencia de 60secPaie. «En curso»: el período no ha terminado. Remitir abre el cuadro en ese período (todas las nóminas no remitidas hasta su fin).")
        End Select
        Return key
    End Function

End Class
