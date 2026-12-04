Imports System.Text

Public Class wbfBilan
    Inherits clsData

    ''' <summary>T455 : clé des dates ajoutées mémorisées (par usager et compagnie).</summary>
    Private Const CleRapport As String = "BILAN_DATES"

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
            dpDateBilan.SelectedDate = DateTime.Now
            hfPeriodes.Value = PeriodesRapportMemorisees(CleRapport)   ' T455 : les dates de la dernière visite
            BuildReport()
        End If
    End Sub

    ' T454 : la liste des exercices, choisie selon les dates affichées (après le clic « Générer »).
    Private Sub Page_PreRender_Exercice(sender As Object, e As EventArgs) Handles Me.PreRender
        litExercice.Text = SelecteurExercice(Nothing, dpDateBilan, btnGenerate)
        litPeriodes.Text = InterfacePeriodes(hfPeriodes, btnGenerate, Nothing, dpDateBilan, True, "anneePrec")
    End Sub

    Protected Sub btnGenerate_Click(sender As Object, e As EventArgs) Handles btnGenerate.Click
        BuildReport()
    End Sub

    ''' <summary>Une colonne du bilan : sa date, ses soldes par compte, son bénéfice net.</summary>
    Private Class Colonne
        Public DateBilan As Date
        Public Soldes As New Dictionary(Of Integer, Decimal)
        Public BeneficeNet As Decimal
        Public Variation As Boolean   ' colonne calculée : dernière date − première
    End Class

    Private Sub BuildReport()

        Dim dateBilan As DateTime = If(dpDateBilan.SelectedDate.HasValue, dpDateBilan.SelectedDate.Value, DateTime.Now)
        lblDateBilan.Text = dateBilan.ToString("yyyy-MM-dd")

        ' La date principale, puis les dates ajoutées (T455), mémorisées au besoin.
        Dim cols As New List(Of Colonne)
        cols.Add(New Colonne With {.DateBilan = dateBilan.Date})
        For Each per As PeriodeRapport In LirePeriodesAjoutees(hfPeriodes, True)
            cols.Add(New Colonne With {.DateBilan = per.Fin})
        Next
        If IsPostBack Then MemoriserPeriodesRapport(CleRapport, hfPeriodes.Value)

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

        ' Deux dates ou plus : la colonne Variation (dernière − première), calculée
        ' compte par compte ; les totaux s'en déduisent d'eux-mêmes.
        Dim nDates As Integer = cols.Count
        If nDates >= 2 Then
            Dim premiere As Colonne = cols(0), derniere As Colonne = cols(nDates - 1)
            Dim varCol As New Colonne With {.Variation = True, .DateBilan = derniere.DateBilan,
                                            .BeneficeNet = derniere.BeneficeNet - premiere.BeneficeNet}
            For Each kv In premiere.Soldes
                Dim fin As Decimal = 0D
                derniere.Soldes.TryGetValue(kv.Key, fin)
                varCol.Soldes(kv.Key) = fin - kv.Value
            Next
            cols.Add(varCol)
        End If

        Dim n As Integer = cols.Count
        Dim beneficeNet As Decimal() = cols.Select(Function(c) c.BeneficeNet).ToArray()
        Dim avecBN As Boolean = beneficeNet.Any(Function(b) b <> 0)

        Dim sb As New StringBuilder()
        sb.AppendLine("<table class=""bi-table" & If(n > 1, " bi-multi", "") & """>")

        ' Plusieurs dates : une colonne chacune, sa date en tête.
        If n > 1 Then
            sb.AppendLine("<tr class=""bi-cols""><td colspan=""2""></td>")
            For Each c As Colonne In cols
                If c.Variation Then
                    sb.AppendFormat("  <td class=""bi-amount col-ecart"">Variation<br><span>{0} → {1}</span></td>", cols(0).DateBilan.ToString("yyyy-MM-dd"), c.DateBilan.ToString("yyyy-MM-dd")).AppendLine()
                Else
                    sb.AppendFormat("  <td class=""bi-amount"">Au<br><span>{0}</span></td>", c.DateBilan.ToString("yyyy-MM-dd")).AppendLine()
                End If
            Next
            sb.AppendLine("</tr>")
        End If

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
        For i As Integer = 0 To nDates - 1   ' la colonne Variation n'a pas à s'équilibrer seule
            Dim ecart As Decimal = totalActif(i) - totalPassifCP(i)
            If Math.Abs(ecart) >= 0.01D Then
                ecarts.Add(If(n > 1, "au " & cols(i).DateBilan.ToString("yyyy-MM-dd") & " : ", "") & FormatMontant(ecart))
            End If
        Next
        Dim checkClass As String = If(ecarts.Count = 0, "bi-check-ok", "bi-check-err")
        Dim checkMsg As String
        If ecarts.Count = 0 Then
            checkMsg = If(n > 1, "✓ Le bilan est en équilibre à chaque date", "✓ Le bilan est en équilibre")
        Else
            checkMsg = "✗ Écart de " & String.Join(" · ", ecarts) & " — Le bilan n'est pas en équilibre"
        End If

        sb.AppendFormat("<tr class=""bi-spacer""><td colspan=""{0}""></td></tr>", 2 + n).AppendLine()
        sb.AppendFormat("<tr class=""bi-check {0}""><td colspan=""{1}"">{2}</td></tr>", checkClass, 2 + n, checkMsg).AppendLine()

        If avecBN Then
            Dim montantNote As String = If(n = 1, " (" & FormatMontant(beneficeNet(0)) & ")", "")
            If nDates >= 2 Then montantNote &= ". La colonne Variation est la différence entre la dernière et la première date"
            sb.AppendFormat("<tr class=""bi-spacer""><td colspan=""{0}""></td></tr>", 2 + n).AppendLine()
            sb.AppendFormat("<tr><td colspan=""{0}"" style=""font-size:12px; color:#64748b; padding:8px 14px; font-style:italic;"">Note : Le bénéfice net de l'exercice{1} est calculé automatiquement à partir des comptes de résultats et intégré aux capitaux propres.</td></tr>", 2 + n, montantNote).AppendLine()
        End If

        sb.AppendLine("</table>")

        litReport.Text = sb.ToString()
        lblInfo.Text = "Au " & dateBilan.ToString("yyyy-MM-dd")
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
                    sb.AppendFormat("  <td class=""bi-amount {0}"">{1}</td>", GetAmountClass(solde), FormatMontant(solde)).AppendLine()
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
