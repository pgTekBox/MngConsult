<%@ Page Title="" Language="vb" AutoEventWireup="false" MasterPageFile="~/Site.Master" CodeBehind="wbfBalanceVerification.aspx.vb" Inherits="MngConsul.wbfBalanceVerification" %>

<asp:Content ID="cTitle" ContentPlaceHolderID="TitleContent" runat="server">
    Balance de vérification — 60Sec-AI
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
        .report-body { padding: 20px; }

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
        .bv-table {
            width: 100%; border-collapse: collapse; font-size: 13px;
        }

        .bv-table th {
            padding: 10px 14px; text-align: left; font-size: 12px;
            font-weight: 800; color: #fff; text-transform: uppercase;
            letter-spacing: .04em;
            background: linear-gradient(135deg, #1e293b, #334155);
        }

        .bv-table th.col-amount {
            text-align: right; width: 130px;
        }

        .bv-table td {
            padding: 7px 14px; border-bottom: 1px solid #f1f5f9; vertical-align: top;
        }

        .bv-table tr:hover td { background: #f8fafc; }

        /* Numéro de compte */
        .bv-table .col-num {
            font-family: 'Consolas', 'Courier New', monospace;
            font-weight: 700; color: #334155; width: 80px;
        }

        /* Nom du compte */
        .bv-table .col-nom { font-weight: 500; }

        /* Classe */
        .bv-table .col-classe {
            font-size: 12px; color: #44536E;
        }

        /* Montants */
        .bv-table .col-debit,
        .bv-table .col-credit {
            text-align: right; width: 130px;
            font-family: 'Consolas', 'Courier New', monospace;
            font-weight: 600; white-space: nowrap;
        }

        .bv-table .col-debit { color: #0E1F3D; }
        .bv-table .col-credit { color: #0E1F3D; }

        .has-value { color: #0E1F3D !important; }
        .no-value { color: #cbd5e1 !important; }

        /* Ligne de section (classe parente) */
        .bv-section td {
            font-weight: 800; font-size: 13px; padding: 10px 14px;
            background: #f1f5f9; color: #334155;
            border-bottom: 1px solid #D5DDE8;
            border-top: 1px solid #D5DDE8;
        }

        /* Sous-total de section */
        .bv-sub-total td {
            font-weight: 700; font-size: 13px; padding: 8px 14px;
            border-top: 1px solid #cbd5e1;
            background: #fafbfc; color: #334155;
        }

        .bv-sub-total .col-debit,
        .bv-sub-total .col-credit {
            font-weight: 800;
        }

        /* Ligne du grand total */
        .bv-grand-total td {
            font-weight: 900; font-size: 15px; padding: 12px 14px;
            background: linear-gradient(135deg, #1e293b, #334155); color: #fff;
            border: none;
        }

        .bv-grand-total .col-debit,
        .bv-grand-total .col-credit {
            font-weight: 900; font-size: 16px; color: #fff;
        }

        /* Vérification d'équilibre */
        .bv-check td {
            font-weight: 700; font-size: 13px; padding: 12px 14px;
            text-align: center; border-top: 3px double #0E1F3D;
        }

        .bv-check-ok { color: #15803d; background: #f0fdf4; }
        .bv-check-err { color: #dc2626; background: #fef2f2; }

        /* Espaceur */
        .bv-spacer td { padding: 4px; border: none; }

        /* Stats en haut */
        .bv-stats {
            display: flex; gap: 20px; flex-wrap: wrap;
            margin-bottom: 20px;
        }

        .bv-stat {
            padding: 12px 18px; background: #fff;
            border: 1px solid #D5DDE8; border-radius: 12px;
            box-shadow: 0 2px 8px rgba(15,23,42,.04);
            min-width: 140px;
        }

        .bv-stat-label {
            font-size: 11px; font-weight: 700; color: #44536E;
            text-transform: uppercase; letter-spacing: .04em;
        }

        .bv-stat-value {
            font-size: 20px; font-weight: 900; color: #0E1F3D;
            margin-top: 4px; font-family: 'Consolas', 'Courier New', monospace;
        }

        .bv-stat-value.balanced { color: #15803d; }
        .bv-stat-value.unbalanced { color: #dc2626; }

        /* Options d'affichage */
        .bv-options {
            display: flex; gap: 12px; align-items: center; flex-wrap: wrap;
            margin-bottom: 16px; font-size: 13px;
        }

        .bv-options label {
            display: flex; align-items: center; gap: 6px;
            font-weight: 600; color: #334155; cursor: pointer;
        }

        .bv-options input[type="checkbox"] {
            width: 16px; height: 16px; accent-color: #1B4F9C;
        }

        /* ═══════════════════════════════════════
           IMPRESSION
        ═══════════════════════════════════════ */
        @media print {
            .mc-app > *:not(.mc-shell),
            .mc-sidebar, .report-toolbar, .report-actions,
            .filter-period, .fab-add, .app-header, .topbar,
            .sidebar, .bv-options {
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
                font-size: 10px !important;
                -webkit-print-color-adjust: exact !important;
                print-color-adjust: exact !important;
            }

            .report-body { padding: 0 !important; }
            .report-header { border-bottom-color: #000 !important; }

            .bv-table th {
                background: #1e293b !important; color: #fff !important;
                -webkit-print-color-adjust: exact !important;
                print-color-adjust: exact !important;
            }

            .bv-grand-total td {
                background: #1e293b !important; color: #fff !important;
                -webkit-print-color-adjust: exact !important;
                print-color-adjust: exact !important;
            }

            .bv-section td, .bv-sub-total td {
                -webkit-print-color-adjust: exact !important;
                print-color-adjust: exact !important;
            }

            .bv-table td { padding: 4px 10px; }
            .bv-stats { display: none; }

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
    <link rel="stylesheet" href="css/rapports-60s.css?v=2026120501" />
</asp:Content>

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

    <%-- Date --%>
    <div class="filter-period">
        <%-- T454 : un clic sur un exercice remplit ses dates et relance le rapport --%>
        <asp:Literal ID="litExercice" runat="server" />
        <label>En date du :</label>
        <telerik:RadDatePicker ID="dpDate" runat="server" RenderMode="Lightweight"
            Width="150px" Culture="fr-CA" DateInput-DateFormat="d MMM yyyy" DateInput-DisplayDateFormat="d MMM yyyy" />
        <asp:Button ID="btnGenerate" runat="server" CssClass="btn" Text="Générer" />
        <asp:CheckBox ID="chkHideZero" runat="server" Text="" AutoPostBack="true"
            OnCheckedChanged="chkHideZero_CheckedChanged" />
        <label for="<%= chkHideZero.ClientID %>" style="font-weight:600; color:#334155; cursor:pointer; font-size:13px;">
            Masquer les comptes à solde zéro
        </label>
    </div>

    <div class="report-body">

        <%-- En-tête --%>
        <div class="report-header">
            <div class="company-name"><asp:Label ID="lblCompanyName" runat="server" Text="Mon entreprise" /></div>
            <h1>Balance de vérification</h1>
            <div class="report-meta">
                <asp:Label ID="lblInfo" runat="server" CssClass="report-info" />
                <div class="report-date">Au <asp:Label ID="lblDate" runat="server" /></div>
            </div>
        </div>

        <%-- Stats rapides --%>
        <div class="bv-stats">
            <div class="bv-stat">
                <div class="bv-stat-label">Total débits</div>
                <div class="bv-stat-value"><asp:Label ID="lblTotalDebit" runat="server" Text="—" /></div>
            </div>
            <div class="bv-stat">
                <div class="bv-stat-label">Total crédits</div>
                <div class="bv-stat-value"><asp:Label ID="lblTotalCredit" runat="server" Text="—" /></div>
            </div>
            <div class="bv-stat">
                <div class="bv-stat-label">Écart</div>
                <div class="bv-stat-value"><asp:Label ID="lblEcart" runat="server" Text="—" /></div>
            </div>
            <div class="bv-stat">
                <div class="bv-stat-label">Comptes</div>
                <div class="bv-stat-value"><asp:Label ID="lblNbComptes" runat="server" Text="—" /></div>
            </div>
        </div>

        <%-- Contenu --%>
        <asp:Literal ID="litReport" runat="server" />

    </div>

    <%-- T458 : le détail d'un compte (solde reporté au début de l'exercice + écritures jusqu'à la date). --%>
    <telerik:RadWindow ID="rwDetail" runat="server" ClientIDMode="Static" Modal="true" VisibleOnPageLoad="false"
        Behaviors="Close,Move,Resize,Maximize" DestroyOnClose="false" ReloadOnShow="true" Title="Détail du compte" />
    <script>
        function erDetail(id, du, au) {
            var w = $find('rwDetail'); if (!w) return;
            w.setUrl('wbfDetailCompte.aspx?o=1&c=' + id + '&du=' + du + '&au=' + au + '&t=' + encodeURIComponent('Balance de vérification'));
            w.set_width(Math.min(window.innerWidth - 40, 920)); w.set_height(Math.min(window.innerHeight - 40, 620));
            w.show(); w.center();
        }
    </script>
    <%-- T459 : une pièce (facture, écriture) ouverte depuis la fenêtre de détail. --%>
    <telerik:RadWindow ID="rwPiece" runat="server" ClientIDMode="Static" Modal="true" VisibleOnPageLoad="false"
        Behaviors="Close,Move,Resize,Maximize" DestroyOnClose="false" ReloadOnShow="true" Title="Pièce" />
    <script src="js/rapports-60s.js?v=2026120501"></script>
</asp:Content>
