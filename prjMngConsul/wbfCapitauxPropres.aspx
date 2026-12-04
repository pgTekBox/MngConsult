<%@ Page Title="" Language="vb" AutoEventWireup="true" MasterPageFile="~/Site.Master" Inherits="MngConsul.clsData" %>
<%@ Import Namespace="System.Data" %>
<%@ Import Namespace="System.Text" %>
<%@ Import Namespace="System.Linq" %>
<%@ Import Namespace="System.Collections.Generic" %>
<%@ Import Namespace="MngConsul" %>

<asp:Content ID="cTitle" ContentPlaceHolderID="TitleContent" runat="server">
    Capitaux propres — 60Sec-AI
</asp:Content>

<asp:Content ID="cHead" ContentPlaceHolderID="HeadContent" runat="server">
    <style>

        /* ═══════════════════════════════════════
           TOOLBAR
        ═══════════════════════════════════════ */
        .report-toolbar {
            display: flex; align-items: center; justify-content: space-between;
            gap: 12px; flex-wrap: wrap; padding: 14px 16px;
            border-bottom: 1px solid var(--mc-stroke); background: rgba(255,255,255,.75);
        }

        .report-title { font-weight: 900; font-size: 18px; }
        .report-sub { color: var(--mc-muted); font-size: 13px; margin-top: 4px; }

        .report-actions {
            display: flex; gap: 8px; align-items: center; flex-wrap: wrap;
        }

        .filter-period {
            display: flex; gap: 8px; align-items: center; flex-wrap: wrap;
            padding: 10px 16px; border-bottom: 1px solid var(--mc-stroke); font-size: 13px;
        }

        .filter-period label { font-weight: 700; color: var(--mc-muted); font-size: 12px; }

        .filter-period .riTextBox {
            padding: 8px 10px !important; border-radius: 10px !important;
            border: 1px solid var(--mc-stroke) !important; font-size: 13px; width: 130px !important;
        }

        /* ═══════════════════════════════════════
           RAPPORT
        ═══════════════════════════════════════ */
        .report-body { padding: 20px; max-width: 700px; margin: 0 auto; }

        .report-header {
            text-align: center; margin-bottom: 28px; padding-bottom: 16px;
            border-bottom: 2px solid #0E1F3D;
        }

        .report-header h1 {
            font-size: 22px; font-weight: 900; margin: 0 0 4px; letter-spacing: -.02em;
        }

        .report-header .company-name {
            font-size: 16px; font-weight: 700; color: #334155; margin-bottom: 2px;
        }

        .report-header .report-date { font-size: 12px; color: #44536E; }

        /* ── Tableau ── */
        .bnr-table {
            width: 100%; border-collapse: collapse; font-size: 14px;
        }

        .bnr-table td { padding: 10px 16px; vertical-align: top; }

        /* Ligne d'ouverture */
        .bnr-open td {
            font-weight: 800; font-size: 15px; padding: 14px 16px;
            background: linear-gradient(135deg, #1e293b, #334155); color: #fff;
        }

        .bnr-open .bnr-amount { font-size: 17px; font-weight: 900; }

        /* Ligne normale */
        .bnr-line td {
            border-bottom: 1px solid #f1f5f9; font-size: 14px;
        }

        .bnr-line:hover td { background: #f8fafc; }

        .bnr-line .item-label { padding-left: 24px; }

        .bnr-amount {
            text-align: right;
            font-family: 'Consolas', 'Courier New', monospace;
            font-weight: 600; width: 160px; white-space: nowrap;
        }

        /* Sous-ligne (détail) */
        .bnr-detail td {
            border-bottom: 1px solid #f8fafc; font-size: 13px; color: #44536E;
        }

        .bnr-detail .item-label { padding-left: 48px; }
        .bnr-detail .bnr-amount { font-weight: 500; color: #44536E; }

        /* Ligne d'addition (bénéfice net, etc.) */
        .bnr-add td {
            font-weight: 700; font-size: 14px;
            border-bottom: 1px solid #D5DDE8;
            color: #15803d;
        }

        .bnr-add .item-label { padding-left: 24px; }
        .bnr-add .bnr-amount { color: #15803d; font-weight: 700; }

        /* Ligne de soustraction (dividendes, retraits) */
        .bnr-sub td {
            font-weight: 700; font-size: 14px;
            border-bottom: 1px solid #D5DDE8;
            color: #dc2626;
        }

        .bnr-sub .item-label { padding-left: 24px; }
        .bnr-sub .bnr-amount { color: #dc2626; font-weight: 700; }

        /* Sous-total intermédiaire */
        .bnr-subtotal td {
            font-weight: 800; font-size: 14px; padding: 10px 16px;
            border-top: 1px solid #cbd5e1; border-bottom: 1px solid #cbd5e1;
            background: #f8fafc; color: #0E1F3D;
        }

        .bnr-subtotal .bnr-amount { font-weight: 800; font-size: 15px; }

        /* Séparateur */
        .bnr-spacer td { padding: 6px; border: none; }

        /* Ajustements */
        .bnr-adj-header td {
            font-weight: 700; color: #334155; background: #f1f5f9;
            font-size: 13px; padding: 8px 16px;
            border-bottom: 1px solid #D5DDE8;
        }

        /* Ligne de clôture */
        .bnr-close td {
            font-weight: 900; font-size: 16px; padding: 16px;
            background: linear-gradient(135deg, #1e293b, #334155); color: #fff;
        }

        .bnr-close .bnr-amount { font-size: 20px; font-weight: 900; }

        /* Vérification */
        .bnr-check td {
            font-weight: 700; font-size: 12px; padding: 10px 16px;
            text-align: center; border-top: 3px double #0E1F3D;
        }

        .bnr-check-ok { color: #15803d; background: #f0fdf4; }
        .bnr-check-err { color: #dc2626; background: #fef2f2; }

        /* Couleurs montants */
        .amt-positive { color: #15803d; }
        .amt-negative { color: #dc2626; }
        .amt-zero { color: #94a3b8; }

        /* ═══════════════════════════════════════
           IMPRESSION
        ═══════════════════════════════════════ */
        @media print {
            .mc-app > *:not(.mc-shell),
            .mc-sidebar, .report-toolbar, .report-actions,
            .filter-period, .fab-add, .app-header, .topbar, .sidebar {
                display: none !important;
            }

            .mc-shell { display: block !important; padding: 0 !important; }

            .mc-maincol, .mc-card, .mc-mainwrap {
                background: #fff !important; border: none !important;
                box-shadow: none !important; border-radius: 0 !important;
                overflow: visible !important;
            }

            body {
                background: #fff !important; color: #000 !important;
                font-size: 11px !important;
                -webkit-print-color-adjust: exact !important;
                print-color-adjust: exact !important;
            }

            .report-body { padding: 0 !important; max-width: 100%; }
            .report-header { border-bottom-color: #000 !important; }

            .bnr-open td, .bnr-close td {
                background: #1e293b !important; color: #fff !important;
                -webkit-print-color-adjust: exact !important;
                print-color-adjust: exact !important;
            }

            .bnr-adj-header td, .bnr-subtotal td {
                -webkit-print-color-adjust: exact !important;
                print-color-adjust: exact !important;
            }

            .bnr-table td { padding: 6px 12px; }

            @page { size: letter portrait; margin: 1.5cm; }
        }

        /* ═══════════════════════════════════════
           La signature du gabarit « Portail du client » : le titre pose sur le
           fond (rubrique Rapports, titre, sous-titre, pastilles à droite), la
           période et le rapport lui-même en cartes blanches arrondies.
        ═══════════════════════════════════════ */
        .report-toolbar { padding: 0; border: 0; background: transparent; align-items: flex-end; margin-bottom: 16px }
        .report-toolbar > div:first-child { flex: 1 1 260px }
        .fc-rubrique { font-size: 14px; font-weight: 800; color: #1B4F9C; text-transform: uppercase; letter-spacing: .06em }
        .report-title { font-size: 30px; font-weight: 800; line-height: 1.15; color: #0E1F3D; margin-top: 2px }
        .report-sub { font-size: 17px; color: #44536E; margin-top: 4px }
        .report-actions .btn, .report-actions input.btn { min-height: 44px; padding: 0 16px; border: 1px solid #AEBBCD !important; border-radius: 999px; background: #fff !important; color: #0E1F3D !important; font-weight: 700; font-size: 14px; font-family: inherit; cursor: pointer }
        .report-actions .btn:hover, .report-actions input.btn:hover { background: #F2F5F9 !important }
        .report-actions .btn.primaire { padding: 0 20px; border-color: #1B4F9C !important; background: #1B4F9C !important; color: #fff !important; font-weight: 800 }
        .report-actions .btn.primaire:hover { background: #143A73 !important }
        .filter-period { padding: 16px 18px; border: 0; border-radius: 24px; background: #fff; margin-bottom: 16px; gap: 10px 12px; align-items: center }
        .filter-period label { font-size: 13px; font-weight: 800; color: #5B6B86 }
        .filter-period .riTextBox { min-height: 40px; padding: 0 12px !important; border-radius: 12px !important; border-color: #AEBBCD !important }
        .filter-period .btn, .filter-period input.btn { min-height: 40px; padding: 0 18px; border: 1px solid #1B4F9C !important; border-radius: 999px; background: #1B4F9C !important; color: #fff !important; font-weight: 800; font-size: 14px; font-family: inherit; cursor: pointer }
        .filter-period .btn:hover, .filter-period input.btn:hover { background: #143A73 !important }
        .report-body { background: #fff; border-radius: 24px; padding: 24px 28px }
        @media print { .report-body { border-radius: 0; padding: 0 !important } .fc-rubrique { display: none } }

    </style>
    <link rel="stylesheet" href="css/rapports-60s.css?v=2026120407" />
</asp:Content>

<script runat="server">
    ' ═════════════════════════════════════════════════════════════════════
    ' État des variations des capitaux propres (code en ligne : la page n'a pas
    ' de fichier .vb, elle est compilée par ASP.NET au premier appel).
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

    Protected Sub Page_Load(sender As Object, e As EventArgs)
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

    Protected Sub Page_PreRender(sender As Object, e As EventArgs)
        litExercice.Text = SelecteurExercice(dpDateDebut, dpDateFin, btnGenerate)
    End Sub

    Protected Sub btnGenerate_Click(sender As Object, e As EventArgs)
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
</script>

<asp:Content ID="cMain" ContentPlaceHolderID="MainContent" runat="server">

    <%-- Toolbar --%>
    <div class="report-toolbar">
        <div>
            <div class="fc-rubrique">Rapports</div>
        </div>
        <div class="report-actions">
            <button type="button" class="btn primaire" onclick="window.print(); return false;">Imprimer / PDF</button>
        </div>
    </div>

    <%-- Colonnes fixes : mois précédent, mois courant, puis l'exercice au complet.
         Aucune date à saisir : la liste « Exercice » remplit les dates cachées et relance le rapport. --%>
    <div class="filter-period">
        <asp:Literal ID="litExercice" runat="server" />
        <div style="display:none">
            <telerik:RadDatePicker ID="dpDateDebut" runat="server" RenderMode="Lightweight"
                Width="150px" DateInput-DateFormat="yyyy-MM-dd" />
            <telerik:RadDatePicker ID="dpDateFin" runat="server" RenderMode="Lightweight"
                Width="150px" DateInput-DateFormat="yyyy-MM-dd" />
            <asp:Button ID="btnGenerate" runat="server" CssClass="btn" Text="Générer" OnClick="btnGenerate_Click" />
        </div>
    </div>

    <div class="report-body">

        <%-- En-tête --%>
        <div class="report-header">
            <div class="company-name"><asp:Label ID="lblCompanyName" runat="server" Text="Mon entreprise" /></div>
            <h1>État des variations des capitaux propres</h1>
            <div class="report-meta">
                <asp:Label ID="lblInfo" runat="server" CssClass="report-info" Visible="false" />
                <div class="report-date">
                    Pour l'exercice terminé le <asp:Label ID="lblPeriodeFin" runat="server" />
                </div>
            </div>
        </div>

        <%-- Contenu --%>
        <asp:Literal ID="litReport" runat="server" />

    </div>

    <script src="js/rapports-60s.js?v=2026120407"></script>
</asp:Content>
