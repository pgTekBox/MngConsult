Imports System.Text

Public Class wbfCapitauxPropres
    Inherits clsData

    ' ═════════════════════════════════════════════════════════════════════
    ' État des variations des capitaux propres.
    ' Trois colonnes fixes, comme les autres états : mois précédent, mois courant,
    ' exercice au complet. Pour chaque colonne :
    '   capitaux propres au début  = comptes de la section CP + résultat cumulé (s0086 la veille)
    '   + capital-actions émis, apports (variation des sous-classes CP-ACT, CP-APP)
    '   + bénéfice net de la période (s0085)
    '   + retraits et dividendes (variation de CP-RET, négative)
    '   + autres variations (le reste : corrections, surplus, écritures de clôture)
    '   = capitaux propres à la fin (s0086 au dernier jour), le total du bilan.
    ' ═════════════════════════════════════════════════════════════════════

    Private Shared ReadOnly CultureDates As Globalization.CultureInfo = Globalization.CultureInfo.GetCultureInfo("fr-CA")

    Private Shared Function FormatDate(d As Date) As String
        Return d.ToString("d MMM yyyy", CultureDates)
    End Function

    Private Class Colonne
        Public Titre As String
        Public Debut As Date
        Public Fin As Date
        Public Ouverture As Decimal
        Public Cloture As Decimal
        Public Actions As Decimal
        Public Apports As Decimal
        Public BeneficeNet As Decimal
        Public Retraits As Decimal
        Public ReadOnly Property Autres As Decimal
            Get
                Return Cloture - Ouverture - Actions - Apports - BeneficeNet - Retraits
            End Get
        End Property
    End Class

    Protected Sub Page_Load(sender As Object, e As EventArgs) Handles Me.Load
        If Not isAuthenticated Then
            Response.Redirect("~/Default.aspx")
            Return
        End If
        DirectCast(Master, SiteMaster).FondDePage = True
        If Not String.IsNullOrWhiteSpace(CompanyName) Then lblCompanyName.Text = Server.HtmlEncode(CompanyName)
        If Not IsPostBack Then
            dpDateDebut.SelectedDate = New DateTime(DateTime.Now.Year, 1, 1)
            dpDateFin.SelectedDate = New DateTime(DateTime.Now.Year, 12, 31)
            DatesExerciceParDefaut(dpDateDebut, dpDateFin, True)
            Construire()
        End If
    End Sub

    Protected Sub Page_PreRender(sender As Object, e As EventArgs) Handles Me.PreRender
        litExercice.Text = SelecteurExercice(dpDateDebut, dpDateFin, btnGenerate)
    End Sub

    Protected Sub btnGenerate_Click(sender As Object, e As EventArgs) Handles btnGenerate.Click
        Construire()
    End Sub

    ''' <summary>Les capitaux propres à une date, par sous-classe (clé « * » = total, résultat cumulé compris).</summary>
    Private Function CapitauxA(d As Date) As Dictionary(Of String, Decimal)
        Dim r As New Dictionary(Of String, Decimal)(StringComparer.OrdinalIgnoreCase)
        r("*") = 0D
        Dim p As New Collection
        p.Add(New SqlClient.SqlParameter("@CompanyGUID", Company))
        p.Add(New SqlClient.SqlParameter("@DateBilan", d))
        Dim ds As DataSet = ExecuteSQLds("s0086GetBilan", p)
        If ds Is Nothing OrElse ds.Tables.Count = 0 Then Return r
        For Each row As DataRow In ds.Tables(0).Rows
            If Convert.ToString(row("ClasseParentCode")) <> "CP" Then Continue For
            Dim solde As Decimal = If(IsDBNull(row("Solde")), 0D, CDec(row("Solde")))
            Dim sc As String = Convert.ToString(row("SousClasseCode"))
            Dim v As Decimal = 0D
            r.TryGetValue(sc, v)
            r(sc) = v + solde
            r("*") += solde
        Next
        If ds.Tables.Count > 1 AndAlso ds.Tables(1).Rows.Count > 0 AndAlso Not IsDBNull(ds.Tables(1).Rows(0)("BeneficeNet")) Then
            r("*") += CDec(ds.Tables(1).Rows(0)("BeneficeNet"))
        End If
        Return r
    End Function

    ''' <summary>Le bénéfice net d'une période (revenus − coût des ventes − charges − impôts).</summary>
    Private Function BeneficeNet(debut As Date, fin As Date) As Decimal
        Dim p As New Collection
        p.Add(New SqlClient.SqlParameter("@CompanyGUID", Company))
        p.Add(New SqlClient.SqlParameter("@DateDebut", debut))
        p.Add(New SqlClient.SqlParameter("@DateFin", fin))
        Dim ds As DataSet = ExecuteSQLds("s0085GetEtatResultats", p)
        If ds Is Nothing OrElse ds.Tables.Count = 0 Then Return 0D
        Dim bn As Decimal = 0D
        For Each row As DataRow In ds.Tables(0).Rows
            Dim s As Decimal = If(IsDBNull(row("Solde")), 0D, CDec(row("Solde")))
            Select Case Convert.ToString(row("ClasseParentCode"))
                Case "REV" : bn += s
                Case "CDV", "CHG-EXP", "IMP-EXT" : bn -= s
            End Select
        Next
        Return bn
    End Function

    Private Shared Function Delta(a As Dictionary(Of String, Decimal), b As Dictionary(Of String, Decimal), cle As String) As Decimal
        Dim x As Decimal = 0D, y As Decimal = 0D
        a.TryGetValue(cle, x)
        b.TryGetValue(cle, y)
        Return y - x
    End Function

    Private Sub Construire()
        Dim exDebut As Date = If(dpDateDebut.SelectedDate.HasValue, dpDateDebut.SelectedDate.Value, New DateTime(DateTime.Now.Year, 1, 1)).Date
        Dim exFin As Date = If(dpDateFin.SelectedDate.HasValue, dpDateFin.SelectedDate.Value, New DateTime(DateTime.Now.Year, 12, 31)).Date
        If exFin < exDebut Then exFin = exDebut.AddYears(1).AddDays(-1)
        Dim titreEx As String = "Exercice"
        For Each r As DataRow In ExercicesCompagnie().Rows
            If CDate(r("DateDebut")).Date = exDebut Then titreEx = "Exercice " & Convert.ToString(r("Annee")) : Exit For
        Next
        lblPeriodeFin.Text = FormatDate(exFin)

        Dim auj As Date = Date.Today
        Dim ref As Date = If(auj < exDebut, exDebut, If(auj > exFin, exFin, auj))
        Dim moisCourant As New Date(ref.Year, ref.Month, 1)

        Dim cols As New List(Of Colonne) From {
            New Colonne With {.Titre = "Mois précédent", .Debut = moisCourant.AddMonths(-1), .Fin = moisCourant.AddDays(-1)},
            New Colonne With {.Titre = "Mois courant", .Debut = moisCourant, .Fin = moisCourant.AddMonths(1).AddDays(-1)},
            New Colonne With {.Titre = titreEx, .Debut = exDebut, .Fin = exFin}
        }
        For Each c As Colonne In cols
            Dim a = CapitauxA(c.Debut.AddDays(-1)), b = CapitauxA(c.Fin)
            c.Ouverture = a("*")
            c.Cloture = b("*")
            c.Actions = Delta(a, b, "CP-ACT")
            c.Apports = Delta(a, b, "CP-APP")
            c.Retraits = Delta(a, b, "CP-RET")
            c.BeneficeNet = BeneficeNet(c.Debut, c.Fin)
        Next

        Dim n As Integer = cols.Count
        Dim sb As New StringBuilder()
        sb.AppendLine("<table class=""bnr-table bnr-multi"">")
        sb.AppendLine("<tr class=""bnr-cols""><td></td>")
        For Each c As Colonne In cols
            sb.AppendFormat("  <td class=""bnr-amount"">{0}<br><span>{1} – {2}</span></td>", c.Titre, FormatDate(c.Debut), FormatDate(c.Fin)).AppendLine()
        Next
        sb.AppendLine("</tr>")

        Ligne(sb, "bnr-open", "Capitaux propres au début de la période", cols.Select(Function(c) c.Ouverture), False)
        Espace(sb, n)
        Ligne(sb, "bnr-line", "Émission de capital-actions", cols.Select(Function(c) c.Actions), True, True)
        Ligne(sb, "bnr-line", "Apports du propriétaire ou des associés", cols.Select(Function(c) c.Apports), True, True)
        Ligne(sb, "bnr-line", "Bénéfice net (perte nette) de la période", cols.Select(Function(c) c.BeneficeNet), True)
        Ligne(sb, "bnr-line", "Retraits et dividendes", cols.Select(Function(c) c.Retraits), True, True)
        Ligne(sb, "bnr-line", "Autres variations (corrections, surplus, clôture)", cols.Select(Function(c) c.Autres), True, True)
        Espace(sb, n)
        Ligne(sb, "bnr-subtotal", "Variation des capitaux propres", cols.Select(Function(c) c.Cloture - c.Ouverture), True)
        Espace(sb, n)
        Ligne(sb, "bnr-close", "Capitaux propres à la fin de la période", cols.Select(Function(c) c.Cloture), False)
        sb.AppendFormat("<tr class=""bnr-spacer""><td colspan=""{0}""></td></tr>", 1 + n).AppendLine()
        sb.AppendFormat("<tr><td colspan=""{0}"" style=""font-size:12px; color:#64748b; padding:8px 14px; font-style:italic;"">Note : la fin de chaque colonne correspond au total des capitaux propres du bilan à cette date, bénéfice net non encore clôturé compris. « Autres variations » regroupe ce qui ne relève pas des lignes précédentes, dont les écritures de clôture qui virent le résultat aux bénéfices non répartis.</td></tr>", 1 + n).AppendLine()
        sb.AppendLine("</table>")
        litReport.Text = sb.ToString()
    End Sub

    ''' <summary>Une ligne de montants ; siNonNul : la ligne est omise si elle est nulle partout.</summary>
    Private Sub Ligne(sb As StringBuilder, cls As String, libelle As String, montants As IEnumerable(Of Decimal), couleur As Boolean, Optional siNonNul As Boolean = False)
        Dim m As Decimal() = montants.ToArray()
        If siNonNul AndAlso m.All(Function(x) x = 0D) Then Return
        sb.AppendFormat("<tr class=""{0}"">", cls).AppendLine()
        sb.AppendFormat("  <td class=""item-label"">{0}</td>", Server.HtmlEncode(libelle)).AppendLine()
        For Each x As Decimal In m
            If couleur Then
                sb.AppendFormat("  <td class=""bnr-amount {0}"">{1}</td>", If(x > 0, "amt-positive", If(x < 0, "amt-negative", "amt-zero")), FormatMontant(x))
            Else
                sb.AppendFormat("  <td class=""bnr-amount"">{0}</td>", FormatMontant(x))
            End If
        Next
        sb.AppendLine().AppendLine("</tr>")
    End Sub

    Private Shared Sub Espace(sb As StringBuilder, n As Integer)
        sb.AppendFormat("<tr class=""bnr-spacer""><td colspan=""{0}""></td></tr>", 1 + n).AppendLine()
    End Sub

    Private Shared Function FormatMontant(montant As Decimal) As String
        If montant = 0 Then Return "—"
        If montant < 0 Then Return "(" & Math.Abs(montant).ToString("N2") & " $)"
        Return montant.ToString("N2") & " $"
    End Function

End Class
