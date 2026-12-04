Imports System.Text

Public Class wbfFluxTresorerie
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

    ''' <summary>Une colonne : son titre, sa période, ses flux (Code → Montant) et son encaisse.</summary>
    Private Class Colonne
        Public Titre As String
        Public Debut As Date
        Public Fin As Date
        Public Flux As DataTable
        Public EncaisseDebut As Decimal
    End Class

    Private _cols As List(Of Colonne)

    Private Sub BuildReport()

        ' L'exercice choisi (dates cachées, remplies par la liste « Exercice »).
        Dim exDebut As Date = If(dpDateDebut.SelectedDate.HasValue, dpDateDebut.SelectedDate.Value, New DateTime(DateTime.Now.Year, 1, 1)).Date
        Dim exFin As Date = If(dpDateFin.SelectedDate.HasValue, dpDateFin.SelectedDate.Value, New DateTime(DateTime.Now.Year, 12, 31)).Date
        If exFin < exDebut Then exFin = exDebut.AddYears(1).AddDays(-1)
        Dim titreEx As String = "Exercice"
        For Each r As DataRow In ExercicesCompagnie().Rows
            If CDate(r("DateDebut")).Date = exDebut Then titreEx = "Exercice " & Convert.ToString(r("Annee")) : Exit For
        Next

        lblPeriodeDebut.Text = FormatDate(exDebut)
        lblPeriodeFin.Text = FormatDate(exFin)

        ' Le mois courant (pour un autre exercice que celui en cours : son dernier
        ' mois, ou son premier s'il n'est pas commencé) et le mois d'avant.
        Dim auj As Date = Date.Today
        Dim ref As Date = If(auj < exDebut, exDebut, If(auj > exFin, exFin, auj))
        Dim moisCourant As New Date(ref.Year, ref.Month, 1)

        ' Ordre des colonnes : mois précédent, mois courant, exercice au complet (dernière).
        _cols = New List(Of Colonne) From {
            New Colonne With {.Titre = "Mois précédent", .Debut = moisCourant.AddMonths(-1), .Fin = moisCourant.AddDays(-1)},
            New Colonne With {.Titre = "Mois courant", .Debut = moisCourant, .Fin = moisCourant.AddMonths(1).AddDays(-1)},
            New Colonne With {.Titre = titreEx, .Debut = exDebut, .Fin = exFin}
        }

        ' Table 0 : Données des flux
        ' Table 1 : Encaisse début et fin (2 lignes)
        Dim auMoinsUne As Boolean = False
        For Each c As Colonne In _cols
            Dim p As New Collection
            p.Add(New SqlClient.SqlParameter("@CompanyGUID", Company))
            p.Add(New SqlClient.SqlParameter("@DateDebut", c.Debut))
            p.Add(New SqlClient.SqlParameter("@DateFin", c.Fin))
            Dim ds As DataSet = ExecuteSQLds("s0087GetFluxTresorerie", p)
            If ds Is Nothing OrElse ds.Tables.Count = 0 Then Continue For
            c.Flux = ds.Tables(0)
            auMoinsUne = True
            If ds.Tables.Count > 1 AndAlso ds.Tables(1).Rows.Count >= 2 Then
                c.EncaisseDebut = If(IsDBNull(ds.Tables(1).Rows(0)("Solde")), 0D, CDec(ds.Tables(1).Rows(0)("Solde")))
            End If
        Next

        If Not auMoinsUne Then
            litReport.Text = "<p style='padding:20px; color:#64748b;'>Aucune donnée pour cette période.</p>"
            Return
        End If

        Dim sb As New StringBuilder()
        sb.AppendLine("<table class=""ft-table ft-multi"">")

        ' Une colonne par période : son titre et ses dates en tête.
        sb.AppendLine("<tr class=""ft-cols""><td colspan=""2""></td>")
        For Each c As Colonne In _cols
            sb.AppendFormat("  <td class=""ft-amount"">{0}<br><span>{1} – {2}</span></td>", c.Titre, FormatDate(c.Debut), FormatDate(c.Fin)).AppendLine()
        Next
        sb.AppendLine("</tr>")

        ' ══════════════════════════════════════════
        ' A. ACTIVITÉS D'EXPLOITATION
        ' ══════════════════════════════════════════
        RenderSectionHeader(sb, "Activités d'exploitation", "ico-exploit")

        ' Bénéfice net
        Dim beneficeNet As Decimal() = GetMontant("BeneficeNet")
        RenderLine(sb, "", "Bénéfice net", beneficeNet)
        RenderSpacer(sb)

        ' Ajustements pour éléments sans effet sur la trésorerie
        RenderSubHeader(sb, "Ajustements pour éléments sans effet sur la trésorerie")
        Dim amortissement As Decimal() = GetMontant("Amortissement")
        Dim creancesDouteuses As Decimal() = GetMontant("CreancesDouteuses")
        Dim gainDispActif As Decimal() = GetMontant("GainPerteDispositionActif")
        Dim impotsDifferes As Decimal() = GetMontant("ImpotsDifferes")

        RenderLine(sb, "", "Amortissement", amortissement)
        RenderLine(sb, "", "Créances douteuses", creancesDouteuses)
        RenderLine(sb, "", "Gain/Perte sur disposition d'actifs", gainDispActif)
        RenderLine(sb, "", "Impôts différés", impotsDifferes)

        Dim totalAjustements As Decimal() = Somme(amortissement, creancesDouteuses, gainDispActif, impotsDifferes)
        RenderSubTotal(sb, "Total des ajustements", totalAjustements)
        RenderSpacer(sb)

        ' Variation du fonds de roulement
        RenderSubHeader(sb, "Variation des éléments du fonds de roulement")
        Dim varClients As Decimal() = GetMontant("VarComptesClients")
        Dim varStocks As Decimal() = GetMontant("VarStocks")
        Dim varFraisPayes As Decimal() = GetMontant("VarFraisPayesAvance")
        Dim varTaxesRecevoir As Decimal() = GetMontant("VarTaxesRecevoir")
        Dim varFournisseurs As Decimal() = GetMontant("VarComptesFournisseurs")
        Dim varChargesPayer As Decimal() = GetMontant("VarChargesAPayer")
        Dim varTaxesPayer As Decimal() = GetMontant("VarTaxesAPayer")
        Dim varRetenuesSal As Decimal() = GetMontant("VarRetenuesSalariales")
        Dim varRevenusRep As Decimal() = GetMontant("VarRevenusReportes")

        RenderLine(sb, "", "Comptes clients", varClients)
        RenderLine(sb, "", "Stocks", varStocks)
        RenderLine(sb, "", "Frais payés d'avance", varFraisPayes)
        RenderLine(sb, "", "Taxes à recevoir", varTaxesRecevoir)
        RenderLine(sb, "", "Comptes fournisseurs", varFournisseurs)
        RenderLine(sb, "", "Charges à payer", varChargesPayer)
        RenderLine(sb, "", "Taxes à payer", varTaxesPayer)
        RenderLine(sb, "", "Retenues salariales", varRetenuesSal)
        RenderLine(sb, "", "Revenus reportés", varRevenusRep)

        Dim totalVarFR As Decimal() = Somme(varClients, varStocks, varFraisPayes, varTaxesRecevoir,
                                            varFournisseurs, varChargesPayer, varTaxesPayer,
                                            varRetenuesSal, varRevenusRep)
        RenderSubTotal(sb, "Variation nette du fonds de roulement", totalVarFR)

        ' Total exploitation
        Dim totalExploit As Decimal() = Somme(beneficeNet, totalAjustements, totalVarFR)
        RenderTotalRow(sb, "Flux de trésorerie liés aux activités d'exploitation", totalExploit)
        RenderSpacer(sb)

        ' ══════════════════════════════════════════
        ' B. ACTIVITÉS D'INVESTISSEMENT
        ' ══════════════════════════════════════════
        RenderSectionHeader(sb, "Activités d'investissement", "ico-invest")

        Dim acqImmoCorpo As Decimal() = GetMontant("AcquisitionImmoCorpo")
        Dim dispImmoCorpo As Decimal() = GetMontant("DispositionImmoCorpo")
        Dim acqImmoIncorpo As Decimal() = GetMontant("AcquisitionImmoIncorpo")
        Dim acqPlacements As Decimal() = GetMontant("AcquisitionPlacements")
        Dim dispPlacements As Decimal() = GetMontant("DispositionPlacements")

        RenderLine(sb, "", "Acquisition d'immobilisations corporelles", acqImmoCorpo)
        RenderLine(sb, "", "Disposition d'immobilisations corporelles", dispImmoCorpo)
        RenderLine(sb, "", "Acquisition d'immobilisations incorporelles", acqImmoIncorpo)
        RenderLine(sb, "", "Acquisition de placements", acqPlacements)
        RenderLine(sb, "", "Disposition de placements", dispPlacements)

        Dim totalInvest As Decimal() = Somme(acqImmoCorpo, dispImmoCorpo, acqImmoIncorpo, acqPlacements, dispPlacements)
        RenderTotalRow(sb, "Flux de trésorerie liés aux activités d'investissement", totalInvest)
        RenderSpacer(sb)

        ' ══════════════════════════════════════════
        ' C. ACTIVITÉS DE FINANCEMENT
        ' ══════════════════════════════════════════
        RenderSectionHeader(sb, "Activités de financement", "ico-finance")

        Dim empruntsNouveaux As Decimal() = GetMontant("EmpruntsNouveaux")
        Dim remboursEmprunts As Decimal() = GetMontant("RemboursementEmprunts")
        Dim emissionActions As Decimal() = GetMontant("EmissionActions")
        Dim dividendesVerses As Decimal() = GetMontant("DividendesVerses")
        Dim apportsProprio As Decimal() = GetMontant("ApportsProprietaire")
        Dim retraitsProprio As Decimal() = GetMontant("RetraitsProprietaire")

        RenderLine(sb, "", "Nouveaux emprunts", empruntsNouveaux)
        RenderLine(sb, "", "Remboursement d'emprunts", remboursEmprunts)
        RenderLine(sb, "", "Émission d'actions", emissionActions)
        RenderLine(sb, "", "Dividendes versés", dividendesVerses)
        RenderLine(sb, "", "Apports du propriétaire", apportsProprio)
        RenderLine(sb, "", "Retraits du propriétaire", retraitsProprio)

        Dim totalFinance As Decimal() = Somme(empruntsNouveaux, remboursEmprunts, emissionActions,
                                              dividendesVerses, apportsProprio, retraitsProprio)
        RenderTotalRow(sb, "Flux de trésorerie liés aux activités de financement", totalFinance)
        RenderSpacer(sb)

        ' ══════════════════════════════════════════
        ' VARIATION NETTE DE TRÉSORERIE
        ' ══════════════════════════════════════════
        Dim variationNette As Decimal() = Somme(totalExploit, totalInvest, totalFinance)
        RenderCalcRow(sb, "Variation nette de la trésorerie", variationNette)
        RenderSpacer(sb)

        ' ══════════════════════════════════════════
        ' ENCAISSE
        ' ══════════════════════════════════════════
        Dim encaisseDebut As Decimal() = _cols.Select(Function(c) c.EncaisseDebut).ToArray()
        RenderEncaisseRow(sb, "Trésorerie au début de la période", encaisseDebut)
        RenderEncaisseFinRow(sb, "Trésorerie à la fin de la période", Somme(encaisseDebut, variationNette))

        sb.AppendLine("</table>")

        litReport.Text = sb.ToString()
        lblInfo.Text = String.Format("Période : {0} au {1}", FormatDate(exDebut), FormatDate(exFin))
    End Sub

    ' ── Helpers de lecture ──

    ''' <summary>Le montant d'un code de flux dans chaque colonne.</summary>
    Private Function GetMontant(code As String) As Decimal()
        Dim r(_cols.Count - 1) As Decimal
        For i As Integer = 0 To _cols.Count - 1
            Dim dt As DataTable = _cols(i).Flux
            If dt Is Nothing Then Continue For
            Dim rows = dt.Select("Code = '" & code & "'")
            If rows.Length > 0 AndAlso Not IsDBNull(rows(0)("Montant")) Then r(i) = CDec(rows(0)("Montant"))
        Next
        Return r
    End Function

    Private Shared Function Somme(ParamArray montants As Decimal()()) As Decimal()
        Dim r(montants(0).Length - 1) As Decimal
        For Each m As Decimal() In montants
            For i As Integer = 0 To r.Length - 1 : r(i) += m(i) : Next
        Next
        Return r
    End Function

    ' ── Rendu HTML ──

    Private ReadOnly Property NbCols As Integer
        Get
            Return If(_cols Is Nothing, 1, _cols.Count)
        End Get
    End Property

    Private Function CellulesVides() As String
        Dim sb As New StringBuilder()
        For i As Integer = 1 To NbCols : sb.Append("  <td></td>") : Next
        Return sb.ToString()
    End Function

    Private Function CellulesMontants(montants As Decimal(), couleur As Boolean) As String
        Dim sb As New StringBuilder()
        For Each m As Decimal In montants
            If couleur Then
                sb.AppendFormat("  <td class=""ft-amount {0}"">{1}</td>", GetAmountClass(m), FormatMontant(m))
            Else
                sb.AppendFormat("  <td class=""ft-amount"">{0}</td>", FormatMontant(m))
            End If
        Next
        Return sb.ToString()
    End Function

    Private Sub RenderSectionHeader(sb As StringBuilder, titre As String, icoClass As String)
        sb.AppendLine("<tr class=""ft-section"">")
        sb.AppendFormat("  <td colspan=""2""><span class=""ft-section-icon {0}""></span>{1}</td>", icoClass, titre).AppendLine()
        sb.AppendLine(CellulesVides())
        sb.AppendLine("</tr>")
    End Sub

    Private Sub RenderSubHeader(sb As StringBuilder, titre As String)
        sb.AppendLine("<tr class=""ft-sub-header"">")
        sb.AppendFormat("  <td colspan=""2"">{0}</td>", titre).AppendLine()
        sb.AppendLine(CellulesVides())
        sb.AppendLine("</tr>")
    End Sub

    Private Sub RenderLine(sb As StringBuilder, numero As String, nom As String, montants As Decimal())
        RenderLigne(sb, "ft-line", numero, nom, montants, True, "item-num", "item-name")
    End Sub

    Private Sub RenderSubTotal(sb As StringBuilder, label As String, montants As Decimal())
        RenderLigne(sb, "ft-sub-total", "", label, montants, True, "", "")
    End Sub

    Private Sub RenderTotalRow(sb As StringBuilder, label As String, montants As Decimal())
        RenderLigne(sb, "ft-total", "", label, montants, True, "", "")
    End Sub

    Private Sub RenderCalcRow(sb As StringBuilder, label As String, montants As Decimal())
        RenderLigne(sb, "ft-calc", "", label, montants, True, "", "")
    End Sub

    Private Sub RenderEncaisseRow(sb As StringBuilder, label As String, montants As Decimal())
        RenderLigne(sb, "ft-encaisse", "", label, montants, False, "", "")
    End Sub

    Private Sub RenderEncaisseFinRow(sb As StringBuilder, label As String, montants As Decimal())
        RenderLigne(sb, "ft-encaisse-fin", "", label, montants, False, "", "")
    End Sub

    Private Sub RenderLigne(sb As StringBuilder, cls As String, numero As String, nom As String, montants As Decimal(), couleur As Boolean, clsNum As String, clsNom As String)
        sb.AppendFormat("<tr class=""{0}"">", cls).AppendLine()
        If clsNum <> "" Then
            sb.AppendFormat("  <td class=""{0}"">{1}</td>", clsNum, numero).AppendLine()
            sb.AppendFormat("  <td class=""{0}"">{1}</td>", clsNom, nom).AppendLine()
        Else
            sb.AppendLine("  <td></td>")
            sb.AppendFormat("  <td>{0}</td>", nom).AppendLine()
        End If
        sb.AppendLine(CellulesMontants(montants, couleur))
        sb.AppendLine("</tr>")
    End Sub

    Private Sub RenderSpacer(sb As StringBuilder)
        sb.AppendFormat("<tr class=""ft-spacer""><td colspan=""{0}""></td></tr>", 2 + NbCols).AppendLine()
    End Sub

    ' ── Formatage ──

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
