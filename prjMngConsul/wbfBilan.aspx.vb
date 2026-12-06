Imports System.Globalization
Imports System.Text

Public Class wbfBilan
    Inherits clsData

    ''' <summary>Les dates du rapport s'écrivent « 2 sept. 2026 ».</summary>
    Private Shared ReadOnly CultureDates As Globalization.CultureInfo = Globalization.CultureInfo.GetCultureInfo("fr-CA")

    Private Shared Function FormatDate(d As Date) As String
        Return d.ToString("d MMM yyyy", CultureDates)
    End Function

    Protected Sub Page_Load(ByVal sender As Object, ByVal e As System.EventArgs) Handles Me.Load
        If Not isAuthenticated Then
            Response.Redirect("~/Default.aspx")
            Return
        End If

        ' Les boîtes posent sur le fond de la page, comme dans le gabarit.
        DirectCast(Master, SiteMaster).FondDePage = True

        ' Nom de l'entreprise dans l'en-tête du rapport (« Mon entreprise » si inconnu).
        If Not String.IsNullOrWhiteSpace(CompanyName) Then lblCompanyName.Text = Server.HtmlEncode(CompanyName)

        If Not IsPostBack Then
            ' La fin de l'exercice courant (sans exercice : le 31 décembre). La date est
            ' cachée : seule la liste « Exercice » la change.
            dpDateBilan.SelectedDate = New DateTime(DateTime.Now.Year, 12, 31)
            DatesExerciceParDefaut(Nothing, dpDateBilan, True)
            BuildReport()
        End If
    End Sub

    ' T454 : la liste des exercices ; un choix remplit la date cachée et relance le rapport.
    Private Sub Page_PreRender_Exercice(sender As Object, e As EventArgs) Handles Me.PreRender
        litExercice.Text = SelecteurExercice(Nothing, dpDateBilan, btnGenerate)
    End Sub

    Protected Sub btnGenerate_Click(sender As Object, e As EventArgs) Handles btnGenerate.Click
        ' Un autre exercice : on revient au mois précédent.
        Decalage = 0
        BuildReport()
    End Sub

    ''' <summary>Décalage en mois de la colonne « Mois précédent » (flèches ◀ ▶ de l'en-tête).</summary>
    Private Property Decalage As Integer
        Get
            Return If(ViewState("Decalage") Is Nothing, 0, CInt(ViewState("Decalage")))
        End Get
        Set(value As Integer)
            ViewState("Decalage") = value
        End Set
    End Property

    Protected Sub btnMoisPrec_Click(sender As Object, e As EventArgs) Handles btnMoisPrec.Click
        Decalage -= 1
        BuildReport()
    End Sub

    Protected Sub btnMoisSuiv_Click(sender As Object, e As EventArgs) Handles btnMoisSuiv.Click
        Decalage += 1
        BuildReport()
    End Sub

    ''' <summary>Le mois par défaut de la colonne (le mois précédent), gardé pour la liste des mois.</summary>
    Private Property MoisDefaut As Date
        Get
            Return If(ViewState("MoisDefaut") Is Nothing, New Date(Date.Today.Year, Date.Today.Month, 1).AddMonths(-1), CDate(ViewState("MoisDefaut")))
        End Get
        Set(value As Date)
            ViewState("MoisDefaut") = value
        End Set
    End Property

    ''' <summary>Un mois choisi dans la liste du haut (valeur aaaa-mm).</summary>
    Protected Sub btnMoisChoisi_Click(sender As Object, e As EventArgs) Handles btnMoisChoisi.Click
        Dim m As Date
        If Date.TryParseExact(hidMois.Value & "-01", "yyyy-MM-dd", CultureInfo.InvariantCulture, DateTimeStyles.None, m) Then
            Dim d As Date = MoisDefaut
            Decalage = (m.Year - d.Year) * 12 + m.Month - d.Month
        End If
        BuildReport()
    End Sub

    ''' <summary>Le HTML du choix du mois (barre du haut, à côté de l'exercice), bâti par BuildReport.</summary>
    Private MoisHtml As String = ""

    Private Sub Page_PreRender_Mois(sender As Object, e As EventArgs) Handles Me.PreRender
        litMois.Text = MoisHtml
    End Sub

    Private Function T3(fr As String, en As String, es As String) As String
        Return If(CurrentLang = "en", en, If(CurrentLang = "es", es, fr))
    End Function

    ''' <summary>Le début de l'exercice affiché (le détail d'un solde part de là, T458).</summary>
    Private mExDebut As Date
    Private mPeutReculer As Boolean, mPeutAvancer As Boolean

    ''' <summary>Une colonne du bilan : son titre, sa date, ses soldes par compte, son bénéfice net.</summary>
    Private Class Colonne
        Public Titre As String
        Public DateBilan As Date
        Public Soldes As New Dictionary(Of Integer, Decimal)
        Public BeneficeNet As Decimal
    End Class

    Private Sub BuildReport()

        ' L'exercice choisi : sa fin (date cachée) et son début (liste des exercices).
        Dim exFin As Date = If(dpDateBilan.SelectedDate.HasValue, dpDateBilan.SelectedDate.Value, New DateTime(DateTime.Now.Year, 12, 31)).Date
        Dim exDebut As Date = exFin.AddYears(-1).AddDays(1)
        Dim titreEx As String = "Exercice"
        For Each r As DataRow In ExercicesCompagnie().Rows
            If CDate(r("DateFin")).Date = exFin Then
                exDebut = CDate(r("DateDebut")).Date
                titreEx = "Exercice " & Convert.ToString(r("Annee"))
                Exit For
            End If
        Next
        lblDateBilan.Text = FormatDate(exFin)

        ' Le mois courant (pour un autre exercice que celui en cours : son dernier
        ' mois, ou son premier s'il n'est pas commencé) et le mois d'avant.
        Dim auj As Date = Date.Today
        Dim ref As Date = If(auj < exDebut, exDebut, If(auj > exFin, exFin, auj))
        Dim moisCourant As New Date(ref.Year, ref.Month, 1)
        mExDebut = exDebut

        ' Les flèches ◀ ▶ déplacent la colonne d'un mois, de la veille de l'exercice
        ' (soldes d'ouverture) à son dernier mois.
        Dim borneBasse As Date = New Date(exDebut.Year, exDebut.Month, 1).AddMonths(-1)
        Dim borneHaute As New Date(exFin.Year, exFin.Month, 1)
        Dim defaut As Date = moisCourant.AddMonths(-1)
        Dim choisi As Date = defaut.AddMonths(Decalage)
        If choisi < borneBasse Then choisi = borneBasse
        If choisi > borneHaute Then choisi = borneHaute
        Decalage = (choisi.Year - defaut.Year) * 12 + choisi.Month - defaut.Month
        mPeutReculer = choisi > borneBasse
        mPeutAvancer = choisi < borneHaute
        MoisDefaut = defaut

        ' Le choix du mois, dans la barre du haut : ◀ liste des mois (solde à la fin du mois) ▶.
        Dim cult As CultureInfo = CultureInfo.GetCultureInfo(If(CurrentLang = "en", "en-CA", If(CurrentLang = "es", "es-ES", "fr-CA")))
        Dim hm As New StringBuilder()
        hm.Append("<span class=""er-mois""><label for=""selMois"">").Append(Server.HtmlEncode(T3("Mois :", "Month:", "Mes:"))).Append("</label>")
        hm.AppendFormat("<button type=""button"" class=""er-nav"" title=""{0}"" onclick=""erMois(-1)""{1}>&#9664;</button>", Server.HtmlEncode(T3("Mois précédent", "Previous month", "Mes anterior")), If(mPeutReculer, "", " disabled"))
        hm.Append("<select id=""selMois"" onchange=""erChoisirMois(this)"">")
        Dim m As Date = borneBasse
        While m <= borneHaute
            Dim nom As String = m.ToString("MMMM yyyy", cult)
            nom = Char.ToUpper(nom(0)) & nom.Substring(1)
            hm.Append("<option value=""").Append(m.ToString("yyyy-MM", CultureInfo.InvariantCulture)).Append("""").Append(If(m = choisi, " selected", "")).Append(">").Append(Server.HtmlEncode(nom)).Append("</option>")
            m = m.AddMonths(1)
        End While
        hm.Append("</select>")
        hm.AppendFormat("<button type=""button"" class=""er-nav"" title=""{0}"" onclick=""erMois(1)""{1}>&#9654;</button></span>", Server.HtmlEncode(T3("Mois suivant", "Next month", "Mes siguiente")), If(mPeutAvancer, "", " disabled"))
        MoisHtml = hm.ToString()

        ' Ordre des colonnes : fin du mois précédent (ou choisi), puis fin de l'exercice.
        Dim cols As New List(Of Colonne) From {
            New Colonne With {.Titre = If(Decalage = 0, "Mois précédent", "Mois choisi"), .DateBilan = choisi.AddMonths(1).AddDays(-1)},
            New Colonne With {.Titre = titreEx, .DateBilan = exFin}
        }

        ' La proc retourne 2 resultsets :
        '   Table 0 = comptes du bilan
        '   Table 1 = bénéfice net de l'exercice (1 ligne, 1 colonne)
        Dim dt As DataTable = Nothing
        For Each c As Colonne In cols
            Dim p As New Collection
            p.Add(New SqlClient.SqlParameter("@CompanyGUID", Company))
            p.Add(New SqlClient.SqlParameter("@DateBilan", c.DateBilan))
            Dim ds As DataSet = ExecuteSQLds("s0086GetBilan", p)
            If ds Is Nothing OrElse ds.Tables.Count = 0 Then Continue For
            For Each r As DataRow In ds.Tables(0).Rows
                c.Soldes(CInt(r("Id"))) = If(IsDBNull(r("Solde")), 0D, CDec(r("Solde")))
            Next
            If ds.Tables.Count > 1 AndAlso ds.Tables(1).Rows.Count > 0 AndAlso Not IsDBNull(ds.Tables(1).Rows(0)("BeneficeNet")) Then
                c.BeneficeNet = CDec(ds.Tables(1).Rows(0)("BeneficeNet"))
            End If
            If dt Is Nothing Then dt = ds.Tables(0)
        Next

        If dt Is Nothing Then
            litReport.Text = "<p style='padding:20px; color:#64748b;'>Aucune donnée disponible.</p>"
            Return
        End If

        Dim n As Integer = cols.Count
        Dim beneficeNet As Decimal() = cols.Select(Function(c) c.BeneficeNet).ToArray()
        Dim avecBN As Boolean = beneficeNet.Any(Function(b) b <> 0)

        Dim sb As New StringBuilder()
        sb.AppendLine("<table class=""bi-table bi-multi"">")

        ' Une colonne par date : son titre et sa date en tête.
        sb.AppendLine("<tr class=""bi-cols""><td colspan=""2""></td>")
        ' (Le choix du mois est dans la barre du haut, à côté de l'exercice.)
        For i As Integer = 0 To n - 1
            Dim c As Colonne = cols(i)
            sb.AppendFormat("  <td class=""bi-amount"">{0}<br><span>au {1}</span></td>", c.Titre, FormatDate(c.DateBilan)).AppendLine()
        Next
        sb.AppendLine("</tr>")

        ' ══════════════════════════════════════════
        ' ACTIF
        ' ══════════════════════════════════════════
        RenderSectionHeader(sb, "ACTIF", n)

        Dim totalActifCT As Decimal() = RenderClasse(sb, dt, cols, "ACT-CT", "Actif à court terme", "1000 – 1499")
        RenderTotalRow(sb, "Total de l'actif à court terme", totalActifCT)
        RenderSpacer(sb, n)

        Dim totalActifLT As Decimal() = RenderClasse(sb, dt, cols, "ACT-LT", "Actif à long terme", "1500 – 1999")
        RenderTotalRow(sb, "Total de l'actif à long terme", totalActifLT)
        RenderSpacer(sb, n)

        Dim totalActif As Decimal() = Plus(totalActifCT, totalActifLT)
        RenderGrandTotal(sb, "TOTAL DE L'ACTIF", totalActif)

        sb.AppendFormat("<tr class=""bi-divider""><td colspan=""{0}""><hr/></td></tr>", 2 + n).AppendLine()

        ' ══════════════════════════════════════════
        ' PASSIF
        ' ══════════════════════════════════════════
        RenderSectionHeader(sb, "PASSIF", n)

        Dim totalPassifCT As Decimal() = RenderClasse(sb, dt, cols, "PAS-CT", "Passif à court terme", "2000 – 2499")
        RenderTotalRow(sb, "Total du passif à court terme", totalPassifCT)
        RenderSpacer(sb, n)

        Dim totalPassifLT As Decimal() = RenderClasse(sb, dt, cols, "PAS-LT", "Passif à long terme", "2500 – 2999")
        RenderTotalRow(sb, "Total du passif à long terme", totalPassifLT)
        RenderSpacer(sb, n)

        Dim totalPassif As Decimal() = Plus(totalPassifCT, totalPassifLT)
        RenderGrandTotal(sb, "TOTAL DU PASSIF", totalPassif)
        RenderSpacer(sb, n)

        ' ══════════════════════════════════════════
        ' CAPITAUX PROPRES
        ' ══════════════════════════════════════════
        RenderSectionHeader(sb, "CAPITAUX PROPRES", n)

        ' Comptes de capitaux propres du bilan (3000-3999)
        Dim totalCP As Decimal() = RenderClasse(sb, dt, cols, "CP", "Capitaux propres", "3000 – 3999")

        ' ── Bénéfice net de l'exercice courant ──
        ' Calculé à partir des comptes de résultats (revenus − charges)
        ' Intégré ici pour équilibrer le bilan
        If avecBN Then
            sb.AppendLine("<tr class=""bi-sub-header"">")
            sb.AppendLine("  <td colspan=""2"">Résultat de l'exercice courant</td>")
            sb.AppendLine(CellulesVides(n))
            sb.AppendLine("</tr>")

            Dim labelBN As String
            If beneficeNet.All(Function(b) b >= 0) Then
                labelBN = "Bénéfice net de l'exercice"
            ElseIf beneficeNet.All(Function(b) b <= 0) Then
                labelBN = "Perte nette de l'exercice"
            Else
                labelBN = "Bénéfice net (perte nette) de l'exercice"
            End If

            sb.AppendLine("<tr class=""bi-line"">")
            sb.AppendLine("  <td class=""account-num"" style=""color:#2563eb; font-style:italic;"">—</td>")
            sb.AppendFormat("  <td class=""account-name"" style=""color:#2563eb; font-style:italic;"">{0}</td>", labelBN).AppendLine()
            For Each b As Decimal In beneficeNet
                sb.AppendFormat("  <td class=""bi-amount {0}"" style=""font-style:italic;"">{1}</td>", GetAmountClass(b), FormatMontant(b)).AppendLine()
            Next
            sb.AppendLine("</tr>")

            sb.AppendLine("<tr class=""bi-sub-total"">")
            sb.AppendLine("  <td></td>")
            sb.AppendLine("  <td>Total — Résultat de l'exercice</td>")
            sb.AppendLine(CellulesMontants(beneficeNet, True))
            sb.AppendLine("</tr>")
        End If

        RenderSpacer(sb, n)

        ' Total CP incluant le bénéfice net
        Dim totalCPAvecBN As Decimal() = Plus(totalCP, beneficeNet)
        RenderGrandTotal(sb, "TOTAL DES CAPITAUX PROPRES", totalCPAvecBN)
        RenderSpacer(sb, n)

        ' ══════════════════════════════════════════
        ' TOTAL PASSIF + CAPITAUX PROPRES
        ' ══════════════════════════════════════════
        Dim totalPassifCP As Decimal() = Plus(totalPassif, totalCPAvecBN)
        RenderGrandTotal(sb, "TOTAL DU PASSIF ET DES CAPITAUX PROPRES", totalPassifCP)

        ' ══════════════════════════════════════════
        ' VÉRIFICATION (chaque date)
        ' ══════════════════════════════════════════
        Dim ecarts As New List(Of String)
        For i As Integer = 0 To n - 1
            Dim ecart As Decimal = totalActif(i) - totalPassifCP(i)
            If Math.Abs(ecart) >= 0.01D Then
                ecarts.Add("au " & FormatDate(cols(i).DateBilan) & " : " & FormatMontant(ecart))
            End If
        Next
        Dim checkClass As String = If(ecarts.Count = 0, "bi-check-ok", "bi-check-err")
        Dim checkMsg As String
        If ecarts.Count = 0 Then
            checkMsg = "✓ Le bilan est en équilibre à chaque date"
        Else
            checkMsg = "✗ Écart de " & String.Join(" · ", ecarts) & " — Le bilan n'est pas en équilibre"
        End If

        sb.AppendFormat("<tr class=""bi-spacer""><td colspan=""{0}""></td></tr>", 2 + n).AppendLine()
        sb.AppendFormat("<tr class=""bi-check {0}""><td colspan=""{1}"">{2}</td></tr>", checkClass, 2 + n, checkMsg).AppendLine()

        If avecBN Then
            Dim montantNote As String = ""
            sb.AppendFormat("<tr class=""bi-spacer""><td colspan=""{0}""></td></tr>", 2 + n).AppendLine()
            sb.AppendFormat("<tr><td colspan=""{0}"" style=""font-size:12px; color:#64748b; padding:8px 14px; font-style:italic;"">Note : Le bénéfice net de l'exercice{1} est calculé automatiquement à partir des comptes de résultats et intégré aux capitaux propres.</td></tr>", 2 + n, montantNote).AppendLine()
        End If

        sb.AppendLine("</table>")

        litReport.Text = sb.ToString()
        lblInfo.Text = "Au " & FormatDate(exFin)
    End Sub

    Private Shared Function Plus(a As Decimal(), b As Decimal()) As Decimal()
        Dim r(a.Length - 1) As Decimal
        For i As Integer = 0 To a.Length - 1 : r(i) = a(i) + b(i) : Next
        Return r
    End Function

    ' ── Rendu d'une classe complète, un total par date ──

    Private Function RenderClasse(sb As StringBuilder, dt As DataTable, cols As List(Of Colonne), classeParentCode As String, titre As String, plage As String) As Decimal()
        Dim n As Integer = cols.Count

        sb.AppendLine("<tr class=""bi-classe"">")
        sb.AppendFormat("  <td colspan=""2"">{0} <span class=""plage"">({1})</span></td>", titre, plage).AppendLine()
        sb.AppendLine(CellulesVides(n))
        sb.AppendLine("</tr>")

        Dim totalClasse(n - 1) As Decimal

        Dim sousClasses = (From r In dt.AsEnumerable()
                           Where r("ClasseParentCode").ToString() = classeParentCode
                           Group r By scId = CInt(r("ClasseId")),
                                       scNom = r("SousClasseDescription").ToString()
                           Into grp = Group
                           Order By grp.First()("ClasseOrdre")
                           Select New With {.Id = scId, .Nom = scNom, .Comptes = grp}).ToList()

        For Each sc In sousClasses
            sb.AppendLine("<tr class=""bi-sub-header"">")
            sb.AppendFormat("  <td colspan=""2"">{0}</td>", sc.Nom).AppendLine()
            sb.AppendLine(CellulesVides(n))
            sb.AppendLine("</tr>")

            Dim subTotal(n - 1) As Decimal

            For Each row In sc.Comptes
                Dim id As Integer = CInt(row("Id"))
                sb.AppendLine("<tr class=""bi-line"">")
                sb.AppendFormat("  <td class=""account-num"">{0}</td>", row("Numero").ToString()).AppendLine()
                sb.AppendFormat("  <td class=""account-name"">{0}</td>", row("Nom").ToString()).AppendLine()
                For i As Integer = 0 To n - 1
                    Dim solde As Decimal = 0D
                    cols(i).Soldes.TryGetValue(id, solde)
                    subTotal(i) += solde
                    If solde = 0D Then
                        sb.AppendFormat("  <td class=""bi-amount {0}"">{1}</td>", GetAmountClass(solde), FormatMontant(solde)).AppendLine()
                    Else
                        ' T458 : le solde ouvre son détail — solde reporté au début de
                        ' l'exercice, puis les écritures jusqu'à la date de la colonne.
                        Dim dCol As Date = cols(i).DateBilan
                        Dim du As Date = If(mExDebut <= dCol, mExDebut, New Date(dCol.Year, dCol.Month, 1))
                        sb.AppendFormat("  <td class=""bi-amount {0}""><a href=""#"" class=""er-lien"" title=""Voir comment ce solde est construit"" onclick=""erDetail({2},'{3}','{4}','{5}');return false;"">{1}</a></td>",
                                        GetAmountClass(solde), FormatMontant(solde), id, du.ToString("yyyy-MM-dd"), dCol.ToString("yyyy-MM-dd"),
                                        HttpUtility.JavaScriptStringEncode(cols(i).Titre)).AppendLine()
                    End If
                Next
                sb.AppendLine("</tr>")
            Next

            sb.AppendLine("<tr class=""bi-sub-total"">")
            sb.AppendLine("  <td></td>")
            sb.AppendFormat("  <td>Total — {0}</td>", sc.Nom).AppendLine()
            sb.AppendLine(CellulesMontants(subTotal, True))
            sb.AppendLine("</tr>")

            For i As Integer = 0 To n - 1 : totalClasse(i) += subTotal(i) : Next
        Next

        Return totalClasse
    End Function

    Private Sub RenderSectionHeader(sb As StringBuilder, titre As String, n As Integer)
        sb.AppendLine("<tr class=""bi-section"">")
        sb.AppendFormat("  <td colspan=""{0}"">{1}</td>", 2 + n, titre).AppendLine()
        sb.AppendLine("</tr>")
    End Sub

    Private Sub RenderTotalRow(sb As StringBuilder, label As String, montants As Decimal())
        sb.AppendLine("<tr class=""bi-total"">")
        sb.AppendLine("  <td></td>")
        sb.AppendFormat("  <td>{0}</td>", label).AppendLine()
        sb.AppendLine(CellulesMontants(montants, True))
        sb.AppendLine("</tr>")
    End Sub

    Private Sub RenderGrandTotal(sb As StringBuilder, label As String, montants As Decimal())
        sb.AppendLine("<tr class=""bi-grand-total"">")
        sb.AppendLine("  <td></td>")
        sb.AppendFormat("  <td>{0}</td>", label).AppendLine()
        sb.AppendLine(CellulesMontants(montants, False))
        sb.AppendLine("</tr>")
    End Sub

    Private Sub RenderSpacer(sb As StringBuilder, n As Integer)
        sb.AppendFormat("<tr class=""bi-spacer""><td colspan=""{0}""></td></tr>", 2 + n).AppendLine()
    End Sub

    Private Function CellulesMontants(montants As Decimal(), couleur As Boolean) As String
        Dim sb As New StringBuilder()
        For Each m As Decimal In montants
            If couleur Then
                sb.AppendFormat("  <td class=""bi-amount {0}"">{1}</td>", GetAmountClass(m), FormatMontant(m))
            Else
                sb.AppendFormat("  <td class=""bi-amount"">{0}</td>", FormatMontant(m))
            End If
        Next
        Return sb.ToString()
    End Function

    Private Shared Function CellulesVides(n As Integer) As String
        Dim sb As New StringBuilder()
        For i As Integer = 1 To n : sb.Append("  <td></td>") : Next
        Return sb.ToString()
    End Function

    Private Function FormatMontant(montant As Decimal) As String
        If montant = 0 Then Return "—"
        If montant < 0 Then Return "(" & Math.Abs(montant).ToString("N2") & " $)"
        Return montant.ToString("N2") & " $"
    End Function

    Private Function GetAmountClass(montant As Decimal) As String
        If montant > 0 Then Return "amt-positive"
        If montant < 0 Then Return "amt-negative"
        Return "amt-zero"
    End Function

End Class
