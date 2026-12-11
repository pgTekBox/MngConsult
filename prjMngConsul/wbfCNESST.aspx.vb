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
        Afficher()
    End Sub

    Private Sub Afficher()
        Dim annee As Integer
        If Not Integer.TryParse(Request.QueryString("a"), annee) OrElse annee < 2000 OrElse annee > 2100 Then annee = Date.Today.Year
        Dim p As New Collection
        p.Add(New SqlParameter("@CompanyGUID", Company))
        p.Add(New SqlParameter("@Annee", annee))
        Dim ds As DataSet = ExecuteSQLds("s1122GetCNESSTPaie", p)
        If ds Is Nothing OrElse ds.Tables.Count < 5 OrElse ds.Tables(0).Rows.Count = 0 Then
            litContenu.Text = "<div class=""rg-msg info"">" & Server.HtmlEncode(L("sansPaie")) & "</div>" & CarteDeclaration(annee)
            Return
        End If
        Dim cie As DataRow = ds.Tables(0).Rows(0)
        Dim mois As DataTable = ds.Tables(1), unites As DataTable = ds.Tables(2)
        Dim payes As Decimal = Dcm(ds.Tables(3).Rows(0)(0))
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

        ' Sommaire
        sb.Append("<div class=""rg-carte""><h2>").Append(Server.HtmlEncode(String.Format(L("sommaire"), annee))).Append("</h2><div class=""rg-kpi"">")
        sb.Append(Kpi(L("kTaux"), taux.ToString("0.00##", Culture()) & " $ / 100 $"))
        sb.Append(Kpi(L("kAssurable"), Montant(assurable)))
        sb.Append(Kpi(L("kCotisation"), Montant(cotisation)))
        sb.Append(Kpi(L("kPayes"), Montant(payes)))
        sb.Append("<div class=""ecart""><span>").Append(Server.HtmlEncode(L("kEcart"))).Append("</span><b>").Append(Server.HtmlEncode(Montant(cotisation - payes))).Append("</b></div>")
        sb.Append("</div><p class=""rg-note"">").Append(Server.HtmlEncode(L("noteVersements"))).Append(" <a class=""rg-lien"" href=""wbfRemisesDAS.aspx"">").Append(Server.HtmlEncode(L("lienRemises"))).Append("</a></p></div>")

        sb.Append(CarteDeclaration(annee))

        ' Par unité de classification
        sb.Append("<div class=""rg-grille""><div class=""rg-carte""><h2>").Append(Server.HtmlEncode(L("parUnite"))).Append("</h2>")
        If unites.Rows.Count = 0 Then
            sb.Append("<p class=""rg-vide"">").Append(Server.HtmlEncode(L("aucunePaie"))).Append("</p>")
        Else
            sb.Append("<table class=""rg-table""><thead><tr><th>").Append(Server.HtmlEncode(L("uUnite"))).Append("</th><th class=""n"">").Append(Server.HtmlEncode(L("uTaux")))
            sb.Append("</th><th class=""n"">").Append(Server.HtmlEncode(L("uEmployes"))).Append("</th><th class=""n"">").Append(Server.HtmlEncode(L("kAssurable")))
            sb.Append("</th><th class=""n"">").Append(Server.HtmlEncode(L("uCotisation"))).Append("</th></tr></thead><tbody>")
            For Each u As DataRow In unites.Rows
                Dim code As String = Txt(u("Code"))
                Dim nom As String = If(code = "", L("tauxCompagnie"), code & If(Txt(u("Description")) = "", "", " — " & Txt(u("Description"))))
                sb.Append("<tr><td>").Append(Server.HtmlEncode(nom)).Append("</td><td class=""n"">").Append(If(IsDBNull(u("Taux")), "", Dcm(u("Taux")).ToString("0.00##", Culture())))
                sb.Append("</td><td class=""n"">").Append(Convert.ToInt32(u("NbEmployes"))).Append("</td><td class=""n"">").Append(Server.HtmlEncode(Montant(Dcm(u("Assurable")))))
                sb.Append("</td><td class=""n"">").Append(Server.HtmlEncode(Montant(Dcm(u("Cotisation"))))).Append("</td></tr>")
            Next
            sb.Append("</tbody></table>")
        End If
        sb.Append("</div>")

        ' Par mois
        sb.Append("<div class=""rg-carte""><h2>").Append(Server.HtmlEncode(L("parMois"))).Append("</h2>")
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
        sb.Append("</div></div>")
        sb.Append("<p class=""rg-note"">").Append(Server.HtmlEncode(L("noteSource"))).Append("</p>")
        litContenu.Text = sb.ToString()
    End Sub

    ''' <summary>La Déclaration des salaires de l'année : échéance (15 mars suivant) et lien Mon espace CNESST.</summary>
    Private Function CarteDeclaration(annee As Integer) As String
        Dim ech As New Date(annee + 1, 3, 15)
        Dim url As String = ParametreUrl("URL_CNESST_ESPACE")
        Dim sb As New StringBuilder("<div class=""rg-carte""><h2>")
        sb.Append(Server.HtmlEncode(String.Format(L("dsa"), annee))).Append("</h2>")
        sb.Append("<p class=""rg-info").Append(If(ech < Date.Today, "", "")).Append(""">").Append(Server.HtmlEncode(String.Format(L("dsaEch"), DateLongue(ech)))).Append("</p>")
        sb.Append("<p class=""rg-info"">").Append(Server.HtmlEncode(L("dsaTexte"))).Append("</p>")
        If url <> "" Then
            sb.Append("<div class=""rg-actions""><a class=""rg-btn"" href=""").Append(Server.HtmlEncode(url)).Append(""" target=""_blank"" rel=""noopener noreferrer"">")
            sb.Append(Server.HtmlEncode(L("lienEspace"))).Append(" ↗</a></div>")
        End If
        sb.Append("</div>")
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
            Case "dsaTexte" : Return Choose3(lang, "Déclarez dans Mon espace CNESST le salaire assurable de l’année, par unité de classification (tableau ci-dessous). La CNESST établit ensuite la cotisation réelle et l’ajuste selon les versements périodiques.", "Report the year’s insurable earnings by classification unit (table below) in Mon espace CNESST. The CNESST then sets the actual premium and adjusts it against the periodic payments.", "Declare en Mon espace CNESST el salario asegurable del año, por unidad de clasificación (tabla abajo). La CNESST fija luego la cotización real y la ajusta según los pagos periódicos.")
            Case "lienEspace" : Return Choose3(lang, "Ouvrir Mon espace CNESST", "Open Mon espace CNESST", "Abrir Mon espace CNESST")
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
