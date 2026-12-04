Imports System.Text

Public Class wbfBeneficesNonRepartis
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
            ' L'exercice courant au complet (sans exercice : l'année civile).
            ' Les dates sont cachées : seule la liste « Exercice » les change.
            dpDateDebut.SelectedDate = New DateTime(DateTime.Now.Year, 1, 1)
            dpDateFin.SelectedDate = New DateTime(DateTime.Now.Year, 12, 31)
            DatesExerciceParDefaut(dpDateDebut, dpDateFin, True)
            BuildReport()
        End If
    End Sub

    ' T454 : la liste des exercices ; un choix remplit les dates cachées et relance le rapport.
    Private Sub Page_PreRender_Exercice(sender As Object, e As EventArgs) Handles Me.PreRender
        litExercice.Text = SelecteurExercice(dpDateDebut, dpDateFin, btnGenerate)
    End Sub

    Protected Sub btnGenerate_Click(sender As Object, e As EventArgs) Handles btnGenerate.Click
        BuildReport()
    End Sub

    ''' <summary>Une colonne : son titre, sa période et les montants de s0088.</summary>
    Private Class Colonne
        Public Titre As String
        Public Debut As Date
        Public Fin As Date
        Public Ligne As DataRow
    End Class

    Private _n As Integer = 1

    Private Sub BuildReport()

        ' L'exercice choisi (dates cachées, remplies par la liste « Exercice »).
        Dim exDebut As Date = If(dpDateDebut.SelectedDate.HasValue, dpDateDebut.SelectedDate.Value, New DateTime(DateTime.Now.Year, 1, 1)).Date
        Dim exFin As Date = If(dpDateFin.SelectedDate.HasValue, dpDateFin.SelectedDate.Value, New DateTime(DateTime.Now.Year, 12, 31)).Date
        If exFin < exDebut Then exFin = exDebut.AddYears(1).AddDays(-1)
        Dim titreEx As String = "Exercice"
        For Each r As DataRow In ExercicesCompagnie().Rows
            If CDate(r("DateDebut")).Date = exDebut Then titreEx = "Exercice " & Convert.ToString(r("Annee")) : Exit For
        Next

        lblPeriodeFin.Text = FormatDate(exFin)

        ' Le mois courant (pour un autre exercice que celui en cours : son dernier
        ' mois, ou son premier s'il n'est pas commencé) et le mois d'avant.
        Dim auj As Date = Date.Today
        Dim ref As Date = If(auj < exDebut, exDebut, If(auj > exFin, exFin, auj))
        Dim moisCourant As New Date(ref.Year, ref.Month, 1)

        ' Ordre des colonnes : mois précédent, mois courant, exercice au complet (dernière).
        Dim cols As New List(Of Colonne) From {
            New Colonne With {.Titre = "Mois précédent", .Debut = moisCourant.AddMonths(-1), .Fin = moisCourant.AddDays(-1)},
            New Colonne With {.Titre = "Mois courant", .Debut = moisCourant, .Fin = moisCourant.AddMonths(1).AddDays(-1)},
            New Colonne With {.Titre = titreEx, .Debut = exDebut, .Fin = exFin}
        }

        ' Récupérer les données, une fois par période
        For Each c As Colonne In cols
            Dim p As New Collection
            p.Add(New SqlClient.SqlParameter("@CompanyGUID", Company))
            p.Add(New SqlClient.SqlParameter("@DateDebut", c.Debut))
            p.Add(New SqlClient.SqlParameter("@DateFin", c.Fin))
            Dim ds As DataSet = ExecuteSQLds("s0088GetBeneficesNonRepartis", p)
            If ds IsNot Nothing AndAlso ds.Tables.Count > 0 AndAlso ds.Tables(0).Rows.Count > 0 Then c.Ligne = ds.Tables(0).Rows(0)
        Next

        If cols(0).Ligne Is Nothing Then
            litReport.Text = "<p style='padding:20px; color:#64748b;'>Aucune donnée disponible.</p>"
            Return
        End If

        Dim n As Integer = cols.Count
        _n = n
        Dim multi As Boolean = n > 1

        ' Lire les montants (un par colonne)
        Dim V = Function(col As String) cols.Select(Function(c) GetVal(c.Ligne, col)).ToArray()
        Dim bnrOuverture As Decimal() = V("BNR_Ouverture")
        Dim beneficeNet As Decimal() = V("BeneficeNet")
        Dim dividendes As Decimal() = V("Dividendes")
        Dim retraits As Decimal() = V("Retraits")
        Dim correctionExAnt As Decimal() = V("CorrectionExerciceAnterieur")
        Dim ajustementAutre As Decimal() = V("AjustementAutre")
        Dim bnrSoldeReel As Decimal() = V("BNR_SoldeReel")

        ' Calculs
        Dim totalDistributions(n - 1) As Decimal, totalAjustements(n - 1) As Decimal
        Dim bnrAvantAjust(n - 1) As Decimal, bnrCloture(n - 1) As Decimal
        For i As Integer = 0 To n - 1
            totalDistributions(i) = dividendes(i) + retraits(i)
            totalAjustements(i) = correctionExAnt(i) + ajustementAutre(i)
            bnrAvantAjust(i) = bnrOuverture(i) + beneficeNet(i) - totalDistributions(i)
            bnrCloture(i) = bnrAvantAjust(i) + totalAjustements(i)
        Next

        ' Construire le HTML
        Dim sb As New StringBuilder()
        sb.AppendLine("<table class=""bnr-table" & If(multi, " bnr-multi", "") & """>")

        ' Plusieurs périodes : une colonne chacune, ses dates en tête.
        If multi Then
            sb.AppendLine("<tr class=""bnr-cols""><td></td>")
            For Each c As Colonne In cols
                sb.AppendFormat("  <td class=""bnr-amount"">{0}<br><span>{1} – {2}</span></td>", c.Titre, FormatDate(c.Debut), FormatDate(c.Fin)).AppendLine()
            Next
            sb.AppendLine("</tr>")
        End If

        ' ══════════════════════════════════════════
        ' BNR AU DÉBUT DE L'EXERCICE
        ' ══════════════════════════════════════════
        sb.AppendLine("<tr class=""bnr-open"">")
        If multi Then
            sb.AppendLine("  <td>Bénéfices non répartis au début de l'exercice</td>")
        Else
            sb.AppendFormat("  <td>Bénéfices non répartis au début de l'exercice ({0})</td>", FormatDate(exDebut)).AppendLine()
        End If
        sb.AppendLine(Cellules(bnrOuverture, False, AddressOf FormatMontant))
        sb.AppendLine("</tr>")

        RenderSpacer(sb)

        ' ══════════════════════════════════════════
        ' BÉNÉFICE NET DE L'EXERCICE
        ' ══════════════════════════════════════════
        If beneficeNet.All(Function(b) b >= 0) Then
            sb.AppendLine("<tr class=""bnr-add"">")
            sb.AppendLine("  <td class=""item-label"">Ajouter : Bénéfice net de l'exercice</td>")
        ElseIf beneficeNet.All(Function(b) b <= 0) Then
            sb.AppendLine("<tr class=""bnr-sub"">")
            sb.AppendLine("  <td class=""item-label"">Moins : Perte nette de l'exercice</td>")
        Else
            sb.AppendLine("<tr class=""bnr-line"">")
            sb.AppendLine("  <td class=""item-label"">Ajouter : Bénéfice net (perte nette) de l'exercice</td>")
        End If
        sb.AppendLine(Cellules(beneficeNet, False, AddressOf FormatMontant))
        sb.AppendLine("</tr>")

        RenderSpacer(sb)

        ' ══════════════════════════════════════════
        ' DISTRIBUTIONS
        ' ══════════════════════════════════════════
        If dividendes.Any(Function(x) x <> 0) OrElse retraits.Any(Function(x) x <> 0) Then

            sb.AppendLine("<tr class=""bnr-sub"">")
            sb.AppendLine("  <td class=""item-label"">Moins : Distributions aux propriétaires / actionnaires</td>")
            sb.AppendLine(CellulesVides())
            sb.AppendLine("</tr>")

            If dividendes.Any(Function(x) x <> 0) Then
                sb.AppendLine("<tr class=""bnr-detail"">")
                sb.AppendLine("  <td class=""item-label"">Dividendes déclarés</td>")
                sb.AppendLine(Cellules(dividendes, False, AddressOf FormatMontantNegatif))
                sb.AppendLine("</tr>")
            End If

            If retraits.Any(Function(x) x <> 0) Then
                sb.AppendLine("<tr class=""bnr-detail"">")
                sb.AppendLine("  <td class=""item-label"">Retraits du propriétaire</td>")
                sb.AppendLine(Cellules(retraits, False, AddressOf FormatMontantNegatif))
                sb.AppendLine("</tr>")
            End If

            ' Sous-total distributions
            sb.AppendLine("<tr class=""bnr-subtotal"">")
            sb.AppendLine("  <td>Total des distributions</td>")
            For Each m As Decimal In totalDistributions
                sb.AppendFormat("  <td class=""bnr-amount amt-negative"">{0}</td>", FormatMontantNegatif(m))
            Next
            sb.AppendLine()
            sb.AppendLine("</tr>")

            RenderSpacer(sb)
        End If

        ' ══════════════════════════════════════════
        ' SOUS-TOTAL AVANT AJUSTEMENTS
        ' ══════════════════════════════════════════
        sb.AppendLine("<tr class=""bnr-subtotal"">")
        sb.AppendLine("  <td>Bénéfices non répartis avant ajustements</td>")
        sb.AppendLine(Cellules(bnrAvantAjust, True, AddressOf FormatMontant))
        sb.AppendLine("</tr>")

        RenderSpacer(sb)

        ' ══════════════════════════════════════════
        ' AJUSTEMENTS (si applicables)
        ' ══════════════════════════════════════════
        If totalAjustements.Any(Function(x) x <> 0) Then

            sb.AppendLine("<tr class=""bnr-adj-header"">")
            sb.AppendFormat("  <td colspan=""{0}"">Ajustements</td>", 1 + n).AppendLine()
            sb.AppendLine("</tr>")

            If correctionExAnt.Any(Function(x) x <> 0) Then
                sb.AppendLine("<tr class=""bnr-line"">")
                sb.AppendLine("  <td class=""item-label"">Correction d'exercice antérieur</td>")
                sb.AppendLine(Cellules(correctionExAnt, True, AddressOf FormatMontant))
                sb.AppendLine("</tr>")
            End If

            If ajustementAutre.Any(Function(x) x <> 0) Then
                sb.AppendLine("<tr class=""bnr-line"">")
                sb.AppendLine("  <td class=""item-label"">Autres ajustements</td>")
                sb.AppendLine(Cellules(ajustementAutre, True, AddressOf FormatMontant))
                sb.AppendLine("</tr>")
            End If

            sb.AppendLine("<tr class=""bnr-subtotal"">")
            sb.AppendLine("  <td>Total des ajustements</td>")
            sb.AppendLine(Cellules(totalAjustements, True, AddressOf FormatMontant))
            sb.AppendLine("</tr>")

            RenderSpacer(sb)
        End If

        ' ══════════════════════════════════════════
        ' BNR À LA FIN DE L'EXERCICE
        ' ══════════════════════════════════════════
        sb.AppendLine("<tr class=""bnr-close"">")
        If multi Then
            sb.AppendLine("  <td>Bénéfices non répartis à la fin de l'exercice</td>")
        Else
            sb.AppendFormat("  <td>Bénéfices non répartis à la fin de l'exercice ({0})</td>", FormatDate(exFin)).AppendLine()
        End If
        sb.AppendLine(Cellules(bnrCloture, False, AddressOf FormatMontant))
        sb.AppendLine("</tr>")

        ' ══════════════════════════════════════════
        ' VÉRIFICATION (chaque période dont le compte BNR a un solde)
        ' ══════════════════════════════════════════
        If bnrSoldeReel.Any(Function(x) x <> 0) Then
            Dim ecarts As New List(Of String)
            For i As Integer = 0 To n - 1
                If bnrSoldeReel(i) = 0 Then Continue For
                Dim ecart As Decimal = bnrCloture(i) - bnrSoldeReel(i)
                If ecart <> 0 Then ecarts.Add(If(multi, "au " & FormatDate(cols(i).Fin) & " : ", "") & FormatMontant(ecart))
            Next
            Dim checkClass As String = If(ecarts.Count = 0, "bnr-check-ok", "bnr-check-err")
            Dim checkMsg As String
            If ecarts.Count = 0 Then
                checkMsg = "✓ Le solde calculé correspond au solde du compte 3300 Bénéfices non répartis"
            Else
                checkMsg = "✗ Écart de " & String.Join(" · ", ecarts) & " avec le solde du compte 3300 — Vérifier les écritures"
            End If

            sb.AppendFormat("<tr class=""bnr-spacer""><td colspan=""{0}""></td></tr>", 1 + n).AppendLine()
            sb.AppendFormat("<tr class=""bnr-check {0}""><td colspan=""{1}"">{2}</td></tr>", checkClass, 1 + n, checkMsg).AppendLine()
        End If

        ' ══════════════════════════════════════════
        ' ENCHAÎNEMENT : quand une période commence le lendemain de la fin d'une
        ' autre, son ouverture doit égaler la clôture de la précédente.
        ' ══════════════════════════════════════════
        If multi Then
            Dim paires As Integer = 0
            Dim ruptures As New List(Of String)
            For i As Integer = 0 To n - 1
                For j As Integer = 0 To n - 1
                    If i = j OrElse cols(j).Debut <> cols(i).Fin.AddDays(1) Then Continue For
                    paires += 1
                    Dim ecart As Decimal = bnrOuverture(j) - bnrCloture(i)
                    If ecart <> 0 Then
                        ruptures.Add(String.Format("clôture au {0} {1} ≠ ouverture au {2} {3} (écart {4})",
                                                   FormatDate(cols(i).Fin), FormatMontant(bnrCloture(i)),
                                                   FormatDate(cols(j).Debut), FormatMontant(bnrOuverture(j)),
                                                   FormatMontant(ecart)))
                    End If
                Next
            Next
            If paires > 0 Then
                Dim chkCls As String = If(ruptures.Count = 0, "bnr-check-ok", "bnr-check-err")
                Dim chkMsg As String = If(ruptures.Count = 0,
                    "✓ Enchaînement : l'ouverture de chaque période suivante égale la clôture de la précédente",
                    "✗ Enchaînement rompu : " & String.Join(" · ", ruptures) & " — Vérifier les écritures de clôture et les corrections d'exercice antérieur")
                sb.AppendFormat("<tr class=""bnr-spacer""><td colspan=""{0}""></td></tr>", 1 + n).AppendLine()
                sb.AppendFormat("<tr class=""bnr-check bnr-enchainement {0}""><td colspan=""{1}"">{2}</td></tr>", chkCls, 1 + n, chkMsg).AppendLine()
            End If
        End If

        sb.AppendLine("</table>")

        litReport.Text = sb.ToString()
        lblInfo.Text = String.Format("Exercice terminé le {0}", FormatDate(exFin))
    End Sub

    ' ── Helpers ──

    Private Function GetVal(row As DataRow, col As String) As Decimal
        If row Is Nothing Then Return 0D
        If Not row.Table.Columns.Contains(col) Then Return 0D
        If IsDBNull(row(col)) Then Return 0D
        Return CDec(row(col))
    End Function

    Private Function Cellules(montants As Decimal(), couleur As Boolean, fmt As Func(Of Decimal, String)) As String
        Dim sb As New StringBuilder()
        For Each m As Decimal In montants
            If couleur Then
                sb.AppendFormat("  <td class=""bnr-amount {0}"">{1}</td>", GetAmountClass(m), fmt(m))
            Else
                sb.AppendFormat("  <td class=""bnr-amount"">{0}</td>", fmt(m))
            End If
        Next
        Return sb.ToString()
    End Function

    Private Function CellulesVides() As String
        Dim sb As New StringBuilder()
        For i As Integer = 1 To _n : sb.Append("  <td></td>") : Next
        Return sb.ToString()
    End Function

    Private Sub RenderSpacer(sb As StringBuilder)
        sb.AppendFormat("<tr class=""bnr-spacer""><td colspan=""{0}""></td></tr>", 1 + _n).AppendLine()
    End Sub

    Private Function FormatMontant(montant As Decimal) As String
        If montant = 0 Then Return "—"
        If montant < 0 Then Return "(" & Math.Abs(montant).ToString("N2") & " $)"
        Return montant.ToString("N2") & " $"
    End Function

    Private Function FormatMontantNegatif(montant As Decimal) As String
        ' Affiche toujours entre parenthèses (convention pour les distributions)
        If montant = 0 Then Return "—"
        Return "(" & Math.Abs(montant).ToString("N2") & " $)"
    End Function

    Private Function GetAmountClass(montant As Decimal) As String
        If montant > 0 Then Return "amt-positive"
        If montant < 0 Then Return "amt-negative"
        Return "amt-zero"
    End Function

End Class
