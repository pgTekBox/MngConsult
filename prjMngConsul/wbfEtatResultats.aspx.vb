Imports System.Globalization
Imports System.Text

Public Class wbfEtatResultats
    Inherits clsData

    ''' <summary>Les dates du rapport s'écrivent « 2 sept. 2026 ».</summary>
    Private Shared ReadOnly CultureDates As CultureInfo = CultureInfo.GetCultureInfo("fr-CA")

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
            ' Les sélecteurs de dates sont cachés : seule la liste « Exercice » les change.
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
        ' Un autre exercice : on revient à son mois courant.
        Decalage = 0
        BuildReport()
    End Sub


    ''' <summary>Décalage en mois des colonnes « Mois précédent » et « Mois courant » (flèches ◀ ▶ de l'en-tête).</summary>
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

    ''' <summary>Une colonne du rapport : sa période, son titre et ses soldes.</summary>
    Private Class Periode
        Public Debut As Date
        Public Fin As Date
        Public Titre As String
        Public Soldes As New Dictionary(Of Integer, Decimal)
    End Class

    ''' <summary>Le libellé de l'exercice qui commence à cette date (« Exercice 2026 »).</summary>
    Private Function TitreExercice(debut As Date) As String
        For Each r As DataRow In ExercicesCompagnie().Rows
            If CDate(r("DateDebut")).Date = debut Then Return "Exercice " & Convert.ToString(r("Annee"))
        Next
        Return "Exercice"
    End Function

    Private Sub BuildReport()

        ' L'exercice choisi (dates cachées, remplies par la liste « Exercice »).
        Dim exDebut As Date = If(dpDateDebut.SelectedDate.HasValue, dpDateDebut.SelectedDate.Value, New DateTime(DateTime.Now.Year, 1, 1)).Date
        Dim exFin As Date = If(dpDateFin.SelectedDate.HasValue, dpDateFin.SelectedDate.Value, New DateTime(DateTime.Now.Year, 12, 31)).Date
        If exFin < exDebut Then exFin = exDebut.AddYears(1).AddDays(-1)

        ' Le mois courant (pour un autre exercice que celui en cours : son dernier
        ' mois, ou son premier s'il n'est pas commencé) et le mois d'avant.
        Dim auj As Date = Date.Today
        Dim ref As Date = If(auj < exDebut, exDebut, If(auj > exFin, exFin, auj))
        Dim moisCourant As New Date(ref.Year, ref.Month, 1)
        ' Les flèches ◀ ▶ déplacent les deux mois, sans sortir de l'exercice.
        Dim premierMois As New Date(exDebut.Year, exDebut.Month, 1)
        Dim dernierMois As New Date(exFin.Year, exFin.Month, 1)
        Dim choisi As Date = moisCourant.AddMonths(Decalage)
        If choisi < premierMois Then choisi = premierMois
        If choisi > dernierMois Then choisi = dernierMois
        Decalage = (choisi.Year - moisCourant.Year) * 12 + choisi.Month - moisCourant.Month
        Dim peutReculer As Boolean = choisi > premierMois, peutAvancer As Boolean = choisi < dernierMois
        moisCourant = choisi
        Dim moisPrecedent As Date = moisCourant.AddMonths(-1)

        ' Ordre des colonnes : mois précédent, mois courant, exercice au complet (dernière).
        Dim periodes As New List(Of Periode) From {
            New Periode With {.Titre = "Mois précédent", .Debut = moisPrecedent, .Fin = moisCourant.AddDays(-1)},
            New Periode With {.Titre = If(Decalage = 0, "Mois courant", "Mois choisi"), .Debut = moisCourant, .Fin = moisCourant.AddMonths(1).AddDays(-1)},
            New Periode With {.Titre = TitreExercice(exDebut), .Debut = exDebut, .Fin = exFin}
        }

        lblPeriodeDebut.Text = FormatDate(exDebut)
        lblPeriodeFin.Text = FormatDate(exFin)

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

        Dim n As Integer = periodes.Count
        Dim sb As New StringBuilder()
        sb.AppendLine("<table class=""er-table er-multi"">")

        ' Une colonne par période : son titre et ses dates en tête.
        sb.AppendLine("<tr class=""er-cols""><td colspan=""2""></td>")
        ' Les flèches : ◀ devant « Mois précédent », ▶ après le mois courant (ou choisi).
        For i As Integer = 0 To n - 1
            Dim per As Periode = periodes(i)
            Dim avant As String = "", apres As String = ""
            If i = 0 Then avant = String.Format("<button type=""button"" class=""er-nav"" title=""Reculer d'un mois"" onclick=""erMois(-1)""{0}>&#9664;</button>", If(peutReculer, "", " disabled"))
            If i = 1 Then apres = String.Format("<button type=""button"" class=""er-nav"" title=""Avancer d'un mois"" onclick=""erMois(1)""{0}>&#9654;</button>", If(peutAvancer, "", " disabled"))
            sb.AppendFormat("  <td class=""er-amount"">{3}{0}{4}<br><span>{1} – {2}</span></td>", per.Titre, FormatDate(per.Debut), FormatDate(per.Fin), avant, apres).AppendLine()
        Next
        sb.AppendLine("</tr>")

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
        lblInfo.Text = String.Format("Période : {0} au {1}", FormatDate(exDebut), FormatDate(exFin))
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
                    If solde = 0D Then
                        sb.AppendFormat("  <td class=""er-amount {0}"">{1}</td>", GetAmountClass(solde), FormatMontant(solde)).AppendLine()
                    Else
                        ' T457 : le montant ouvre le détail des écritures qui le forment.
                        Dim per As Periode = periodes(i)
                        sb.AppendFormat("  <td class=""er-amount {0}""><a href=""#"" class=""er-lien"" title=""Voir comment ce montant est construit"" onclick=""erDetail({2},'{3}','{4}','{5}');return false;"">{1}</a></td>",
                                        GetAmountClass(solde), FormatMontant(solde), id, per.Debut.ToString("yyyy-MM-dd"), per.Fin.ToString("yyyy-MM-dd"),
                                        HttpUtility.JavaScriptStringEncode(per.Titre)).AppendLine()
                    End If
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
