Imports System.Globalization
Imports System.Text

Public Class wbfEtatResultats
    Inherits clsData

    ''' <summary>Nombre maximum de périodes ajoutées à côté de la période principale.</summary>
    Private Const MaxPeriodesAjoutees As Integer = 6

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
            ' Par défaut : exercice courant (1er janvier au aujourd'hui)
            dpDateDebut.SelectedDate = New DateTime(DateTime.Now.Year, 1, 1)
            dpDateFin.SelectedDate = DateTime.Now
            DatesExerciceParDefaut(dpDateDebut, dpDateFin, False)   ' T454 : début de l'exercice courant (pas forcément le 1er janvier)
            hfPeriodes.Value = LirePeriodesMemorisees()               ' T455 : les périodes ajoutées lors de la dernière visite
            chkEcart.Checked = (PeriodesRapportMemorisees(CleEcart) = "1")
            BuildReport()
        End If
    End Sub

    ' T454 : la liste des exercices, choisie selon les dates affichées (après le clic « Générer »).
    Private Sub Page_PreRender_Exercice(sender As Object, e As EventArgs) Handles Me.PreRender
        litExercice.Text = SelecteurExercice(dpDateDebut, dpDateFin, btnGenerate)
    End Sub

    Protected Sub btnGenerate_Click(sender As Object, e As EventArgs) Handles btnGenerate.Click
        BuildReport()
    End Sub

    ' La case « Afficher l'écart » : mémorisée, puis le rapport est refait.
    Private Const CleEcart As String = "ETAT_RESULTATS_ECART"

    Protected Sub chkEcart_CheckedChanged(sender As Object, e As EventArgs) Handles chkEcart.CheckedChanged
        MemoriserPeriodesRapport(CleEcart, If(chkEcart.Checked, "1", ""))
        BuildReport()
    End Sub

    ''' <summary>Une période du rapport (une colonne de montants).</summary>
    Private Class Periode
        Public Debut As Date
        Public Fin As Date
        Public Soldes As New Dictionary(Of Integer, Decimal)
        Public Ecart As Boolean   ' colonne calculée : dernière période − première
    End Class

    ''' <summary>La période principale (Du / Au), puis les périodes ajoutées
    ''' (champ caché hfPeriodes : « aaaa-mm-jj|aaaa-mm-jj;… », écrit par la page).
    ''' Une période invalide (date vide ou fin avant début) est ignorée.</summary>
    Private Function LirePeriodes() As List(Of Periode)
        Dim l As New List(Of Periode)
        Dim dateDebut As DateTime = If(dpDateDebut.SelectedDate.HasValue, dpDateDebut.SelectedDate.Value, New DateTime(DateTime.Now.Year, 1, 1))
        Dim dateFin As DateTime = If(dpDateFin.SelectedDate.HasValue, dpDateFin.SelectedDate.Value, DateTime.Now)
        l.Add(New Periode With {.Debut = dateDebut.Date, .Fin = dateFin.Date})

        Dim propres As New List(Of String)
        For Each morceau As String In If(hfPeriodes.Value, "").Split(";"c)
            Dim d = morceau.Split("|"c)
            If d.Length <> 2 Then Continue For
            Dim dd As Date, df As Date
            If Not Date.TryParseExact(d(0).Trim(), "yyyy-MM-dd", CultureInfo.InvariantCulture, DateTimeStyles.None, dd) Then Continue For
            If Not Date.TryParseExact(d(1).Trim(), "yyyy-MM-dd", CultureInfo.InvariantCulture, DateTimeStyles.None, df) Then Continue For
            If df < dd OrElse propres.Count >= MaxPeriodesAjoutees Then Continue For
            l.Add(New Periode With {.Debut = dd, .Fin = df})
            propres.Add(dd.ToString("yyyy-MM-dd", CultureInfo.InvariantCulture) & "|" & df.ToString("yyyy-MM-dd", CultureInfo.InvariantCulture))
        Next
        hfPeriodes.Value = String.Join(";", propres)   ' la page redessine les périodes retenues
        Return l
    End Function

    ' ── T455 : les périodes ajoutées, mémorisées par usager et par compagnie ──
    Private Const CleRapport As String = "ETAT_RESULTATS_PERIODES"

    Private Function LirePeriodesMemorisees() As String
        Try
            Dim p As New Collection
            p.Add(New SqlClient.SqlParameter("@UserId", UserId))
            p.Add(New SqlClient.SqlParameter("@CompanyGUID", Company))
            p.Add(New SqlClient.SqlParameter("@Rapport", CleRapport))
            Dim ds As DataSet = ExecuteSQLds("s1087GetPreferenceRapport", p)
            If ds Is Nothing OrElse ds.Tables.Count = 0 OrElse ds.Tables(0).Rows.Count = 0 Then Return ""
            Return Convert.ToString(ds.Tables(0).Rows(0)("Valeur"))
        Catch
            Return ""
        End Try
    End Function

    Private Sub MemoriserPeriodes(valeur As String)
        Try
            Dim p As New Collection
            p.Add(New SqlClient.SqlParameter("@UserId", UserId))
            p.Add(New SqlClient.SqlParameter("@CompanyGUID", Company))
            p.Add(New SqlClient.SqlParameter("@Rapport", CleRapport))
            p.Add(New SqlClient.SqlParameter("@Valeur", If(valeur, "")))
            ExecuteSQLds("s1088SavePreferenceRapport", p)
        Catch
            ' Une préférence non enregistrée n'empêche pas le rapport.
        End Try
    End Sub

    Private Sub BuildReport()

        Dim periodes As List(Of Periode) = LirePeriodes()
        Dim dateDebut As Date = periodes(0).Debut, dateFin As Date = periodes(0).Fin
        If IsPostBack Then MemoriserPeriodes(hfPeriodes.Value)   ' T455 : retrouvées à la prochaine visite

        lblPeriodeDebut.Text = dateDebut.ToString("yyyy-MM-dd")
        lblPeriodeFin.Text = dateFin.ToString("yyyy-MM-dd")

        ' Les soldes par compte, une fois par période (s0085 rend tous les comptes
        ' de résultat de la compagnie à chaque appel : la première sert de plan).
        Dim dt As DataTable = Nothing
        For Each per As Periode In periodes
            Dim p As New Collection
            p.Add(New SqlClient.SqlParameter("@CompanyGUID", Company))
            p.Add(New SqlClient.SqlParameter("@DateDebut", per.Debut))
            p.Add(New SqlClient.SqlParameter("@DateFin", per.Fin))
            Dim ds As DataSet = ExecuteSQLds("s0085GetEtatResultats", p)
            If ds Is Nothing OrElse ds.Tables.Count = 0 Then Continue For
            For Each r As DataRow In ds.Tables(0).Rows
                per.Soldes(CInt(r("Id"))) = If(IsDBNull(r("Solde")), 0D, CDec(r("Solde")))
            Next
            If dt Is Nothing Then dt = ds.Tables(0)
        Next

        If dt Is Nothing Then
            litReport.Text = "<p style='padding:20px; color:#64748b;'>Aucune donnée pour cette période.</p>"
            Return
        End If

        ' « Afficher l'écart » avec deux périodes ou plus : une colonne de plus,
        ' compte par compte (dernière − première) ; les totaux s'en déduisent.
        If chkEcart.Checked AndAlso periodes.Count >= 2 Then
            Dim premiere As Periode = periodes(0), derniere As Periode = periodes(periodes.Count - 1)
            Dim ec As New Periode With {.Ecart = True, .Debut = derniere.Debut, .Fin = derniere.Fin}
            For Each id As Integer In premiere.Soldes.Keys.Union(derniere.Soldes.Keys)
                Dim a As Decimal = 0D, b As Decimal = 0D
                premiere.Soldes.TryGetValue(id, a)
                derniere.Soldes.TryGetValue(id, b)
                ec.Soldes(id) = b - a
            Next
            periodes.Add(ec)
        End If

        Dim n As Integer = periodes.Count
        Dim sb As New StringBuilder()
        sb.AppendLine("<table class=""er-table" & If(n > 1, " er-multi", "") & """>")

        ' Plusieurs périodes : une colonne chacune, avec ses dates en tête.
        If n > 1 Then
            sb.AppendLine("<tr class=""er-cols""><td colspan=""2""></td>")
            For Each per As Periode In periodes
                If per.Ecart Then
                    sb.AppendLine("  <td class=""er-amount col-ecart"">Écart<br><span>dernière − première</span></td>")
                Else
                    sb.AppendFormat("  <td class=""er-amount"">{0}<br><span>au {1}</span></td>", per.Debut.ToString("yyyy-MM-dd"), per.Fin.ToString("yyyy-MM-dd")).AppendLine()
                End If
            Next
            sb.AppendLine("</tr>")
        End If

        ' ══════════════════════════════════════════
        ' REVENUS (classe REV)
        ' ══════════════════════════════════════════
        Dim totalRevenus As Decimal() = RenderSection(sb, dt, periodes, "REV", "Revenus")
        RenderTotalRow(sb, "Total des revenus", totalRevenus)
        RenderSpacer(sb, n)

        ' ══════════════════════════════════════════
        ' COÛT DES VENTES (classe CDV)
        ' ══════════════════════════════════════════
        Dim totalCDV As Decimal() = RenderSection(sb, dt, periodes, "CDV", "Coût des ventes")
        RenderTotalRow(sb, "Total du coût des ventes", totalCDV)
        RenderSpacer(sb, n)

        ' ══════════════════════════════════════════
        ' BÉNÉFICE BRUT
        ' ══════════════════════════════════════════
        Dim beneficeBrut As Decimal() = Moins(totalRevenus, totalCDV)
        RenderCalcRow(sb, "Bénéfice brut", beneficeBrut)
        RenderSpacer(sb, n)

        ' ══════════════════════════════════════════
        ' CHARGES D'EXPLOITATION (classe CHG-EXP)
        ' ══════════════════════════════════════════
        Dim totalCharges As Decimal() = RenderSection(sb, dt, periodes, "CHG-EXP", "Charges d'exploitation")
        RenderTotalRow(sb, "Total des charges d'exploitation", totalCharges)
        RenderSpacer(sb, n)

        ' ══════════════════════════════════════════
        ' BÉNÉFICE AVANT IMPÔTS (BAII)
        ' ══════════════════════════════════════════
        Dim baii As Decimal() = Moins(beneficeBrut, totalCharges)
        RenderCalcRow(sb, "Bénéfice avant impôts et éléments extraordinaires", baii)
        RenderSpacer(sb, n)

        ' ══════════════════════════════════════════
        ' IMPÔTS ET ÉLÉMENTS EXTRAORDINAIRES (classe IMP-EXT)
        ' ══════════════════════════════════════════
        Dim totalImpots As Decimal() = RenderSection(sb, dt, periodes, "IMP-EXT", "Impôts et éléments extraordinaires")
        RenderTotalRow(sb, "Total des impôts et éléments extraordinaires", totalImpots)
        RenderSpacer(sb, n)

        ' ══════════════════════════════════════════
        ' BÉNÉFICE NET
        ' ══════════════════════════════════════════
        Dim beneficeNet As Decimal() = Moins(baii, totalImpots)
        RenderNetRow(sb, "Bénéfice net", beneficeNet)

        sb.AppendLine("</table>")

        litReport.Text = sb.ToString()
        lblInfo.Text = String.Format("Période : {0} au {1}", dateDebut.ToString("yyyy-MM-dd"), dateFin.ToString("yyyy-MM-dd"))
    End Sub

    Private Shared Function Moins(a As Decimal(), b As Decimal()) As Decimal()
        Dim r(a.Length - 1) As Decimal
        For i As Integer = 0 To a.Length - 1 : r(i) = a(i) - b(i) : Next
        Return r
    End Function

    ' ── Rendu d'une section complète (classe + sous-classes + comptes), un total par période ──

    Private Function RenderSection(sb As StringBuilder, dt As DataTable, periodes As List(Of Periode), classeParentCode As String, sectionTitle As String) As Decimal()
        Dim n As Integer = periodes.Count
        Dim total(n - 1) As Decimal

        ' En-tête de section
        sb.AppendLine("<tr class=""er-section"">")
        sb.AppendFormat("  <td colspan=""2"">{0}</td>", sectionTitle).AppendLine()
        sb.AppendLine(CellulesVides(n))
        sb.AppendLine("</tr>")

        ' Grouper par sous-classe
        Dim sousClasses = (From r In dt.AsEnumerable()
                           Where r("ClasseParentCode").ToString() = classeParentCode
                           Group r By scId = CInt(r("ClasseId")),
                                       scNom = r("SousClasseDescription").ToString()
                           Into grp = Group
                           Order By grp.First()("ClasseOrdre")
                           Select New With {.Id = scId, .Nom = scNom, .Comptes = grp}).ToList()

        For Each sc In sousClasses

            ' En-tête sous-classe
            sb.AppendLine("<tr class=""er-sub-header"">")
            sb.AppendFormat("  <td colspan=""2"">{0}</td>", sc.Nom).AppendLine()
            sb.AppendLine(CellulesVides(n))
            sb.AppendLine("</tr>")

            Dim subTotal(n - 1) As Decimal

            ' Comptes
            For Each row In sc.Comptes
                Dim id As Integer = CInt(row("Id"))
                sb.AppendLine("<tr class=""er-line"">")
                sb.AppendFormat("  <td class=""account-num"">{0}</td>", row("Numero").ToString()).AppendLine()
                sb.AppendFormat("  <td class=""account-name"">{0}</td>", row("Nom").ToString()).AppendLine()
                For i As Integer = 0 To n - 1
                    Dim solde As Decimal = 0D
                    periodes(i).Soldes.TryGetValue(id, solde)
                    subTotal(i) += solde
                    sb.AppendFormat("  <td class=""er-amount {0}"">{1}</td>", GetAmountClass(solde), FormatMontant(solde)).AppendLine()
                Next
                sb.AppendLine("</tr>")
            Next

            ' Sous-total de sous-classe
            sb.AppendLine("<tr class=""er-sub-total"">")
            sb.AppendLine("  <td></td>")
            sb.AppendFormat("  <td>Total — {0}</td>", sc.Nom).AppendLine()
            sb.AppendLine(CellulesMontants(subTotal, True))
            sb.AppendLine("</tr>")

            For i As Integer = 0 To n - 1 : total(i) += subTotal(i) : Next
        Next

        Return total
    End Function

    ' ── Lignes spéciales ──

    Private Sub RenderTotalRow(sb As StringBuilder, label As String, montants As Decimal())
        RenderLigne(sb, "er-total", label, montants, True)
    End Sub

    Private Sub RenderCalcRow(sb As StringBuilder, label As String, montants As Decimal())
        RenderLigne(sb, "er-calc", label, montants, True)
    End Sub

    Private Sub RenderNetRow(sb As StringBuilder, label As String, montants As Decimal())
        RenderLigne(sb, "er-net", label, montants, False)
    End Sub

    Private Sub RenderLigne(sb As StringBuilder, cls As String, label As String, montants As Decimal(), couleur As Boolean)
        sb.AppendFormat("<tr class=""{0}"">", cls).AppendLine()
        sb.AppendLine("  <td></td>")
        sb.AppendFormat("  <td>{0}</td>", label).AppendLine()
        sb.AppendLine(CellulesMontants(montants, couleur))
        sb.AppendLine("</tr>")
    End Sub

    Private Sub RenderSpacer(sb As StringBuilder, n As Integer)
        sb.AppendFormat("<tr class=""er-spacer""><td colspan=""{0}""></td></tr>", 2 + n).AppendLine()
    End Sub

    Private Function CellulesMontants(montants As Decimal(), couleur As Boolean) As String
        Dim sb As New StringBuilder()
        For Each m As Decimal In montants
            If couleur Then
                sb.AppendFormat("  <td class=""er-amount {0}"">{1}</td>", GetAmountClass(m), FormatMontant(m))
            Else
                sb.AppendFormat("  <td class=""er-amount"">{0}</td>", FormatMontant(m))
            End If
        Next
        Return sb.ToString()
    End Function

    Private Shared Function CellulesVides(n As Integer) As String
        Dim sb As New StringBuilder()
        For i As Integer = 1 To n : sb.Append("  <td></td>") : Next
        Return sb.ToString()
    End Function

    ' ── Formatage ──

    Private Function FormatMontant(montant As Decimal) As String
        If montant = 0 Then Return "—"
        If montant < 0 Then
            Return "(" & Math.Abs(montant).ToString("N2") & " $)"
        End If
        Return montant.ToString("N2") & " $"
    End Function

    Private Function GetAmountClass(montant As Decimal) As String
        If montant > 0 Then Return "amt-positive"
        If montant < 0 Then Return "amt-negative"
        Return "amt-zero"
    End Function

End Class
