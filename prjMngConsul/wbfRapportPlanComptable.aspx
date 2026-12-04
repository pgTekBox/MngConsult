<%@ Page Title="" Language="vb" AutoEventWireup="false" MasterPageFile="~/Site.Master" CodeBehind="wbfRapportPlanComptable.aspx.vb" Inherits="MngConsul.wbfRapportPlanComptable" %>

<asp:Content ID="cTitle" ContentPlaceHolderID="TitleContent" runat="server">
    Rapport — Plan comptable
</asp:Content>

<asp:Content ID="cHead" ContentPlaceHolderID="HeadContent" runat="server">
    <style>

        /* ═══════════════════════════════════════
           ÉCRAN — Mise en page normale
        ═══════════════════════════════════════ */

        .report-toolbar {
            display: flex;
            align-items: center;
            justify-content: space-between;
            gap: 12px;
            flex-wrap: wrap;
            padding: 14px 16px;
            border-bottom: 1px solid var(--mc-stroke);
            background: rgba(255,255,255,.75);
        }

        .report-title { font-weight: 900; font-size: 18px; }
        .report-sub { color: var(--mc-muted); font-size: 13px; margin-top: 4px; }

        .report-actions {
            display: flex;
            gap: 8px;
            align-items: center;
            flex-wrap: wrap;
        }

        .report-body {
            padding: 20px;
        }

        /* En-tête du rapport (visible surtout à l'impression) */
        .report-header {
            text-align: center;
            margin-bottom: 24px;
            padding-bottom: 16px;
            border-bottom: 2px solid #0E1F3D;
        }

        .report-header h1 {
            font-size: 22px;
            font-weight: 900;
            margin: 0 0 4px;
            letter-spacing: -.02em;
        }

        .report-header .company-name {
            font-size: 16px;
            font-weight: 700;
            color: #334155;
            margin-bottom: 2px;
        }

        .report-header .report-date {
            font-size: 12px;
            color: #44536E;
        }

        /* Classe principale (Niveau 1) */
        .classe-group {
            margin-bottom: 20px;
            break-inside: avoid;
        }

        .classe-header {
            display: grid;
            grid-template-columns: 1fr auto;
            gap: 12px;
            align-items: center;
            padding: 10px 14px;
            background: linear-gradient(135deg, #1e293b, #334155);
            color: #fff;
            border-radius: 10px 10px 0 0;
            font-weight: 800;
            font-size: 14px;
        }

        .classe-header .plage {
            font-family: 'Consolas', 'Courier New', monospace;
            font-size: 12px;
            opacity: .7;
        }

        .classe-header .badge-etat {
            display: inline-block;
            padding: 2px 10px;
            border-radius: 6px;
            font-size: 11px;
            font-weight: 700;
        }

        .badge-bilan   { background: rgba(37,99,235,.3); color: #bfdbfe; }
        .badge-resultat { background: rgba(22,163,74,.3);  color: #bbf7d0; }

        /* Sous-classe (Niveau 2) */
        .sous-classe-header {
            display: grid;
            grid-template-columns: 90px 1fr auto;
            gap: 12px;
            align-items: center;
            padding: 8px 14px;
            background: #f1f5f9;
            border-left: 3px solid #94a3b8;
            font-weight: 700;
            font-size: 13px;
            color: #334155;
        }

        .sous-classe-header .sc-code {
            font-family: 'Consolas', 'Courier New', monospace;
            font-size: 12px;
            color: #44536E;
        }

        .sous-classe-header .sc-plage {
            font-family: 'Consolas', 'Courier New', monospace;
            font-size: 11px;
            color: #94a3b8;
        }

        /* Tableau des comptes */
        .comptes-table {
            width: 100%;
            border-collapse: collapse;
            font-size: 13px;
        }

        .comptes-table th {
            padding: 6px 14px;
            text-align: left;
            font-size: 11px;
            font-weight: 700;
            color: #44536E;
            text-transform: uppercase;
            letter-spacing: .04em;
            background: #fafbfc;
            border-bottom: 1px solid #D5DDE8;
        }

        .comptes-table td {
            padding: 7px 14px;
            border-bottom: 1px solid #f1f5f9;
            vertical-align: top;
        }

        .comptes-table tr:last-child td {
            border-bottom: none;
        }

        .comptes-table tr:hover td {
            background: #f8fafc;
        }

        .comptes-table .col-numero {
            font-family: 'Consolas', 'Courier New', monospace;
            font-weight: 700;
            color: #334155;
            width: 80px;
        }

        .comptes-table .col-nom {
            font-weight: 600;
        }

        .comptes-table .col-desc {
            color: #94a3b8;
            font-size: 12px;
        }

        .comptes-table .col-type {
            width: 50px;
            text-align: center;
        }

        .comptes-table .col-sens {
            width: 50px;
            text-align: center;
        }

        .badge-sm {
            display: inline-block;
            padding: 2px 6px;
            border-radius: 4px;
            font-size: 10px;
            font-weight: 700;
        }

        .badge-d { background: #fef3c7; color: #92400e; }
        .badge-c { background: #e0e7ff; color: #3730a3; }

        .comptes-table .col-actif { width: 50px; text-align: center; }
        /* T456 : code IGRF (italique gris = proposé) et crayon d'édition */
        .comptes-table .col-igrf { width: 60px; text-align: center; font-family: Consolas, 'Courier New', monospace; font-weight: 700; color: #0E1F3D; }
        .comptes-table .col-igrf.igrf-propose { font-style: italic; font-weight: 400; color: #5B6B86; }
        .comptes-table .col-edit { width: 44px; text-align: center; }
        .pc-edit { width: 32px; height: 32px; border: 1px solid #D5DDE8; border-radius: 50%; background: #fff; color: #1B4F9C; cursor: pointer; font-size: 15px; line-height: 1; }
        .pc-edit:hover { background: #EEF3FA; border-color: #1B4F9C; }
        @media print { .no-print { display: none !important; } }

        .dot-actif {
            display: inline-block;
            width: 8px; height: 8px;
            border-radius: 50%;
        }
        .dot-oui { background: #22c55e; }
        .dot-non { background: #ef4444; }

        /* Compteur du groupe */
        .classe-footer {
            padding: 6px 14px;
            font-size: 12px;
            color: #44536E;
            background: #fafbfc;
            border-top: 1px solid #D5DDE8;
            border-radius: 0 0 10px 10px;
            text-align: right;
            font-weight: 600;
        }

        /* Sommaire */
        .summary-card {
            margin-top: 24px;
            border: 1px solid #D5DDE8;
            border-radius: 10px;
            overflow: hidden;
        }

        .summary-card .summary-head {
            padding: 10px 14px;
            background: #f8fafc;
            font-weight: 800;
            font-size: 14px;
            border-bottom: 1px solid #D5DDE8;
        }

        .summary-table {
            width: 100%;
            border-collapse: collapse;
            font-size: 13px;
        }

        .summary-table td {
            padding: 8px 14px;
            border-bottom: 1px solid #f1f5f9;
        }

        .summary-table tr:last-child td {
            border-bottom: none;
            font-weight: 800;
            border-top: 2px solid #0E1F3D;
        }

        .summary-table .num {
            text-align: right;
            font-family: 'Consolas', 'Courier New', monospace;
            font-weight: 700;
        }


        /* ═══════════════════════════════════════
           IMPRESSION — @media print
        ═══════════════════════════════════════ */
        @media print {

            /* Cacher tout ce qui n'est pas le rapport */
            .mc-app > *:not(.mc-shell),
            .mc-sidebar,
            .report-toolbar,
            .report-actions,
            .fab-add,
            .app-header,
            .topbar,
            .sidebar {
                display: none !important;
            }

            /* Reset du layout master */
            .mc-shell {
                display: block !important;
                padding: 0 !important;
            }

            .mc-maincol,
            .mc-card,
            .mc-mainwrap {
                background: #fff !important;
                border: none !important;
                box-shadow: none !important;
                border-radius: 0 !important;
                overflow: visible !important;
            }

            body {
                background: #fff !important;
                color: #000 !important;
                font-size: 11px !important;
                -webkit-print-color-adjust: exact !important;
                print-color-adjust: exact !important;
            }

            .report-body {
                padding: 0 !important;
            }

            .report-header {
                border-bottom-color: #000 !important;
            }

            .classe-group {
                break-inside: avoid;
                page-break-inside: avoid;
                margin-bottom: 14px;
            }

            .classe-header {
                background: #1e293b !important;
                color: #fff !important;
                -webkit-print-color-adjust: exact !important;
                print-color-adjust: exact !important;
                border-radius: 0 !important;
            }

            .sous-classe-header {
                background: #f1f5f9 !important;
                -webkit-print-color-adjust: exact !important;
                print-color-adjust: exact !important;
            }

            .comptes-table th {
                background: #fafbfc !important;
                -webkit-print-color-adjust: exact !important;
                print-color-adjust: exact !important;
            }

            .comptes-table td { padding: 4px 10px; }

            .summary-card { break-inside: avoid; page-break-inside: avoid; }

            @page {
                size: letter portrait;
                margin: 1.5cm;
            }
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
    <link rel="stylesheet" href="css/rapports-60s.css?v=2026102006" />
</asp:Content>

<asp:Content ID="cMain" ContentPlaceHolderID="MainContent" runat="server">

    <%-- Toolbar (masqué à l'impression) --%>
    <div class="report-toolbar">
        <div>
            <div class="fc-rubrique">Rapports</div>
        </div>
        <div class="report-actions">
            <asp:Button ID="btnFilterAll" runat="server" CssClass="btn" Text="Tous" CausesValidation="false" />
            <asp:Button ID="btnFilterBilan" runat="server" CssClass="btn" Text="Bilan" CausesValidation="false" />
            <asp:Button ID="btnFilterResultat" runat="server" CssClass="btn" Text="Résultats" CausesValidation="false" />
            <button type="button" class="btn primaire" onclick="window.print(); return false;">Imprimer / PDF</button>
        </div>
    </div>

    <div class="report-body">

        <%-- En-tête du rapport --%>
        <div class="report-header">
            <div class="company-name"><asp:Label ID="lblCompanyName" runat="server" Text="Mon entreprise" /></div>
            <h1>Plan comptable</h1>
            <div class="report-meta">
                <asp:Label ID="lblInfo" runat="server" CssClass="report-info" />
                <div class="report-date">Généré le <asp:Label ID="lblDate" runat="server" /></div>
            </div>
        </div>

        <%-- Contenu généré dynamiquement --%>
        <asp:PlaceHolder ID="phReport" runat="server" />

        <%-- Sommaire --%>
        <div class="summary-card">
            <div class="summary-head">Sommaire</div>
            <asp:Literal ID="litSummary" runat="server" />
        </div>

    </div>

    <%-- T456 : l'édition d'un compte (même fenêtre que Comptabilité › Plan comptable) ;
         à sa fermeture, le bouton caché refait le rapport. --%>
    <asp:Button ID="btnRafraichir" runat="server" ClientIDMode="Static" CausesValidation="false" Text="" style="display:none" />
    <telerik:RadWindow ID="rwCompte" runat="server"
        Modal="true"
        VisibleOnPageLoad="false"
        Behaviors="Close,Move,Resize"
        DestroyOnClose="false"
        ReloadOnShow="true"
        ClientIDMode="Static"
        Title="Modifier un compte"
        OnClientClose="rwCompte_OnClientClose">
    </telerik:RadWindow>
    <script src="js/RadWindows.js"></script>
    <script>
        function pcModifier(id) { openRadWindow(id, 'rwCompte', 'wbfPlanComptableEdit.aspx', 'Modifier un compte', 'Ajouter un compte'); }
        function rwCompte_OnClientClose() { var b = document.getElementById('btnRafraichir'); if (b) b.click(); }
    </script>

    <script src="js/rapports-60s.js?v=20261020"></script>
</asp:Content>
