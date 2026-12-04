<%@ Page Title="" Language="vb" AutoEventWireup="false" MasterPageFile="~/Site.Master" CodeBehind="wbfEtatResultats.aspx.vb" Inherits="MngConsul.wbfEtatResultats" %>

<asp:Content ID="cTitle" ContentPlaceHolderID="TitleContent" runat="server">
    État des résultats — 60Sec-AI
</asp:Content>

<asp:Content ID="cHead" ContentPlaceHolderID="HeadContent" runat="server">
    <style>

        /* ═══════════════════════════════════════
           TOOLBAR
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

        .filter-period {
            display: flex;
            gap: 8px;
            align-items: center;
            flex-wrap: wrap;
            padding: 10px 16px;
            border-bottom: 1px solid var(--mc-stroke);
            font-size: 13px;
        }

        .filter-period label {
            font-weight: 700;
            color: var(--mc-muted);
            font-size: 12px;
        }

        .filter-period .RadPicker,
        .filter-period .RadPicker_Metro {
            display: inline-block;
        }

        .filter-period .riTextBox {
            padding: 8px 10px !important;
            border-radius: 10px !important;
            border: 1px solid var(--mc-stroke) !important;
            font-size: 13px;
            width: 130px !important;
        }

        /* ═══════════════════════════════════════
           RAPPORT
        ═══════════════════════════════════════ */
        .report-body { padding: 20px; }

        .report-header {
            text-align: center;
            margin-bottom: 28px;
            padding-bottom: 16px;
            border-bottom: 2px solid #0E1F3D;
        }

        .report-header h1 {
            font-size: 22px; font-weight: 900; margin: 0 0 4px;
            letter-spacing: -.02em;
        }

        .report-header .company-name {
            font-size: 16px; font-weight: 700; color: #334155; margin-bottom: 2px;
        }

        .report-header .report-date {
            font-size: 12px; color: #44536E;
        }

        /* ── Tableau principal ── */
        .er-table {
            width: 100%;
            border-collapse: collapse;
            font-size: 14px;
        }

        .er-table td {
            padding: 7px 14px;
            vertical-align: top;
        }

        /* Ligne de section (Revenus, CDV, etc.) */
        .er-section {
            background: linear-gradient(135deg, #1e293b, #334155);
            color: #fff;
            font-weight: 800;
            font-size: 14px;
        }

        .er-section td {
            padding: 10px 14px;
        }

        /* Ligne de sous-classe */
        .er-sub-header td {
            font-weight: 700;
            color: #334155;
            background: #f1f5f9;
            font-size: 13px;
            padding: 6px 14px 6px 28px;
            border-bottom: 1px solid #D5DDE8;
        }

        /* Ligne de compte normal */
        .er-line td {
            border-bottom: 1px solid #f1f5f9;
            font-size: 13px;
        }

        .er-line:hover td { background: #f8fafc; }

        .er-line .account-name { padding-left: 44px; }

        .er-line .account-num {
            font-family: 'Consolas', 'Courier New', monospace;
            color: #44536E;
            font-size: 12px;
            width: 70px;
            padding-left: 44px;
        }

        .er-amount {
            text-align: right;
            font-family: 'Consolas', 'Courier New', monospace;
            font-weight: 600;
            width: 140px;
            white-space: nowrap;
        }

        /* Sous-total de sous-classe */
        .er-sub-total td {
            font-weight: 700;
            font-size: 13px;
            padding: 6px 14px 6px 28px;
            border-top: 1px solid #cbd5e1;
            border-bottom: 1px solid #D5DDE8;
            color: #334155;
        }

        .er-sub-total .er-amount {
            font-weight: 800;
        }

        /* Total de section */
        .er-total td {
            font-weight: 800;
            font-size: 14px;
            padding: 10px 14px;
            border-top: 2px solid #334155;
            border-bottom: 2px solid #334155;
            background: #f8fafc;
            color: #0E1F3D;
        }

        .er-total .er-amount {
            font-weight: 900;
            font-size: 15px;
        }

        /* Ligne de calcul intermédiaire (bénéfice brut, BAII, etc.) */
        .er-calc td {
            font-weight: 800;
            font-size: 14px;
            padding: 12px 14px;
            background: linear-gradient(135deg, rgba(37,99,235,.06), rgba(6,182,212,.04));
            border-top: 1px solid rgba(37,99,235,.15);
            border-bottom: 1px solid rgba(37,99,235,.15);
            color: #143A73;
        }

        .er-calc .er-amount {
            font-weight: 900;
            font-size: 15px;
            color: #143A73;
        }

        /* Ligne de résultat net */
        .er-net td {
            font-weight: 900;
            font-size: 16px;
            padding: 14px;
            background: linear-gradient(135deg, #1e293b, #334155);
            color: #fff;
        }

        .er-net .er-amount {
            font-size: 18px;
            font-weight: 900;
        }

        /* Positif / Négatif */
        .amt-positive { color: #15803d; }
        .amt-negative { color: #dc2626; }
        .amt-zero { color: #94a3b8; }

        /* Ligne vide (espaceur) */
        .er-spacer td {
            padding: 6px;
            border: none;
        }

        /* ═══════════════════════════════════════
           IMPRESSION
        ═══════════════════════════════════════ */
        /* Plusieurs périodes : les dates en tête de chaque colonne, la liste des périodes ajoutées */
        .er-cols td { font-size: 12px; font-weight: 800; color: #5B6B86; border-bottom: 1px solid var(--mc-stroke, #D5DDE8); }
        .er-cols td span { font-weight: 600; }
        .er-multi .er-amount { width: 120px; }
        .er-periodes { flex-basis: 100%; display: flex; flex-direction: column; gap: 8px; }
        .er-per { display: flex; align-items: center; gap: 8px; flex-wrap: wrap; }
        .er-per-lab { font-size: 13px; font-weight: 800; color: #0E1F3D; min-width: 80px; }
        .er-per input[type=date] { min-height: 40px; padding: 0 10px; border: 1px solid #AEBBCD; border-radius: 12px; font: inherit; }
        .er-retirer { width: 32px; height: 32px; border: 1px solid #D5DDE8; border-radius: 50%; background: #fff; color: #A3261C; cursor: pointer; font-weight: 800; }
        .filter-period .btn.ghost { background: #fff !important; color: #1B4F9C !important; }
        .filter-period .btn.ghost:hover { background: #EEF3FA !important; }
        .filter-period .btn.ghost:disabled { opacity: .5; cursor: default; }

        @media print {

            .mc-app > *:not(.mc-shell),
            .mc-sidebar,
            .report-toolbar,
            .report-actions,
            .filter-period,
            .fab-add,
            .app-header,
            .topbar,
            .sidebar {
                display: none !important;
            }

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

            .report-body { padding: 0 !important; }
            .report-header { border-bottom-color: #000 !important; }

            .er-section {
                background: #1e293b !important;
                color: #fff !important;
                -webkit-print-color-adjust: exact !important;
                print-color-adjust: exact !important;
            }

            .er-net {
                background: #1e293b !important;
                color: #fff !important;
                -webkit-print-color-adjust: exact !important;
                print-color-adjust: exact !important;
            }

            .er-sub-header td {
                background: #f1f5f9 !important;
                -webkit-print-color-adjust: exact !important;
                print-color-adjust: exact !important;
            }

            .er-calc td {
                background: #E3EBF7 !important;
                -webkit-print-color-adjust: exact !important;
                print-color-adjust: exact !important;
            }

            .er-table td { padding: 4px 10px; }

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
    <link rel="stylesheet" href="css/rapports-60s.css?v=2026120403" />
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

    <%-- Filtres de période --%>
    <div class="filter-period">
        <%-- T454 : un clic sur un exercice remplit ses dates et relance le rapport --%>
        <asp:Literal ID="litExercice" runat="server" />
        <label>Du :</label>
        <telerik:RadDatePicker ID="dpDateDebut" runat="server" RenderMode="Lightweight"
            Width="150px" DateInput-DateFormat="yyyy-MM-dd" />
        <label>Au :</label>
        <telerik:RadDatePicker ID="dpDateFin" runat="server" RenderMode="Lightweight"
            Width="150px" DateInput-DateFormat="yyyy-MM-dd" />
        <asp:Button ID="btnGenerate" runat="server" CssClass="btn" Text="Générer" />
        <%-- Écart : dernière période − première, quand il y en a deux ou plus (choix mémorisé) --%>
        <asp:CheckBox ID="chkEcart" runat="server" AutoPostBack="true" CssClass="chk-ecart" Text="Afficher l'écart"
            ToolTip="Ajoute une colonne Écart : la dernière période moins la première (deux périodes ou plus)" />        <%-- Périodes ajoutées : une colonne de montants chacune, à côté de la période principale --%>
        <button type="button" class="btn ghost er-ajout" onclick="erAjouterPeriode()">+ Ajouter une période</button>
        <asp:HiddenField ID="hfPeriodes" runat="server" />
        <div class="er-periodes" id="erPeriodes"></div>
    </div>
    <script>
        /* Les périodes ajoutées vivent dans le champ caché hfPeriodes
           (« aaaa-mm-jj|aaaa-mm-jj;… ») ; le serveur ajoute une colonne par période. */
        (function () {
            var MAX = 6;
            function hf() { return document.getElementById('<%= hfPeriodes.ClientID %>'); }
            function lire() { var v = hf().value; return v ? v.split(';').map(function (x) { return x.split('|'); }) : []; }
            function ecrire(l) { hf().value = l.map(function (p) { return p.join('|'); }).join(';'); }
            function generer() { var b = document.getElementById('<%= btnGenerate.ClientID %>'); if (b) b.click(); }
            function iso(d) { return d.getFullYear() + '-' + ('0' + (d.getMonth() + 1)).slice(-2) + '-' + ('0' + d.getDate()).slice(-2); }
            function dessiner() {
                var l = lire(), h = '';
                l.forEach(function (p, i) {
                    h += '<div class="er-per"><span class="er-per-lab">Période ' + (i + 2) + ' :</span>' +
                        '<label>Du</label><input type="date" data-i="' + i + '" data-c="0" value="' + p[0] + '">' +
                        '<label>au</label><input type="date" data-i="' + i + '" data-c="1" value="' + p[1] + '">' +
                        '<button type="button" class="er-retirer" data-i="' + i + '" title="Retirer cette période" aria-label="Retirer cette période">✕</button></div>';
                });
                var z = document.getElementById('erPeriodes');
                z.innerHTML = h;
                z.style.display = l.length ? '' : 'none';
                var aj = document.querySelector('.er-ajout');
                if (aj) aj.disabled = l.length >= MAX;
            }
            /* Nouvelle période : le mois de la date de fin de la période principale. */
            window.erAjouterPeriode = function () {
                var l = lire(); if (l.length >= MAX) return;
                var pf = $find('<%= dpDateFin.ClientID %>'), f = (pf && pf.get_selectedDate()) || new Date();
                l.push([iso(new Date(f.getFullYear(), f.getMonth(), 1)), iso(new Date(f.getFullYear(), f.getMonth() + 1, 0))]);
                ecrire(l); dessiner(); generer();
            };
            document.addEventListener('change', function (e) {
                var c = e.target; if (!c.matches || !c.matches('#erPeriodes input[type=date]')) return;
                var l = lire(); l[+c.getAttribute('data-i')][+c.getAttribute('data-c')] = c.value; ecrire(l);
            });
            document.addEventListener('click', function (e) {
                var b = e.target.closest ? e.target.closest('.er-retirer') : null; if (!b) return;
                var l = lire(); l.splice(+b.getAttribute('data-i'), 1); ecrire(l); dessiner(); generer();
            });
            if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', dessiner); else dessiner();
        })();
    </script>

    <div class="report-body">

        <%-- En-tête du rapport --%>
        <div class="report-header">
            <div class="company-name"><asp:Label ID="lblCompanyName" runat="server" Text="Mon entreprise" /></div>
            <h1>État des résultats</h1>
            <div class="report-meta">
                <asp:Label ID="lblInfo" runat="server" CssClass="report-info" Visible="false" />
                <div class="report-date">
                    Période du <asp:Label ID="lblPeriodeDebut" runat="server" /> au <asp:Label ID="lblPeriodeFin" runat="server" />
                </div>
            </div>
        </div>

        <%-- Contenu généré dynamiquement --%>
        <asp:Literal ID="litReport" runat="server" />

    </div>

    <script src="js/rapports-60s.js?v=2026120403"></script>
</asp:Content>
