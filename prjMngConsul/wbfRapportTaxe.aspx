<%@ Page Title="" Language="vb" AutoEventWireup="false"
    MasterPageFile="~/Site.Master" CodeBehind="wbfRapportTaxe.aspx.vb"
    Inherits="MngConsul.wbfRapportTaxe" %>

<%@ Register Assembly="Telerik.Web.UI" Namespace="Telerik.Web.UI" TagPrefix="telerik" %>

<asp:Content ID="cTitle" ContentPlaceHolderID="TitleContent" runat="server"><%= L("pageTitle") %></asp:Content>

<asp:Content ID="ContentMain" ContentPlaceHolderID="MainContent" runat="server">

    <style>
        .tax-page { max-width: 1100px; margin: 0 auto; padding: 12px; }
        .tax-page h2 { color: #0E1F3D; margin: 0 0 8px 0; }
        .tax-page .subtitle { color: #44536E; font-size: 13px; margin-bottom: 16px; }

        .tax-card {
            background: #fff;
            border: 1px solid #D5DDE8;
            border-radius: 8px;
            padding: 16px 20px;
            margin-bottom: 16px;
        }
        .tax-card h3 { margin: 0 0 12px 0; font-size: 16px; color: #0E1F3D; }

        /* (T493) Liste des rapports de taxes : un clic affiche le rapport et son détail */
        .rt-liste { width: 100%; border-collapse: collapse; font-size: 13.5px; }
        .rt-liste th { text-align: left; font-size: 11px; text-transform: uppercase; letter-spacing: .3px; color: #44536E;
                       border-bottom: 1px solid #D5DDE8; padding: 7px 8px; font-weight: 700; }
        .rt-liste th.num, .rt-liste td.num { text-align: right; font-variant-numeric: tabular-nums; white-space: nowrap; }
        .rt-liste td { border-bottom: 1px solid #EEF2F7; padding: 7px 8px; }
        .rt-liste tbody tr { cursor: pointer; }
        .rt-liste tbody tr:hover td { background: #F4F7FB; }
        .rt-liste tr.choisi td { background: #E8F0FC; font-weight: 600; }
        .rt-liste tr.choisi td:first-child { box-shadow: inset 3px 0 0 #1B4F9C; }
        .rt-liste tr.avenir td { color: #8A97AD; }
        /* (T528) Remboursements : dépôts non reliés et remboursements reçus, sous la liste */
        .rt-remb { margin-top: 18px; border-top: 1px solid #E3E9F2; padding-top: 14px; }
        .rt-remb h4 { margin: 0 0 4px; font-size: 14.5px; color: #0E1F3D; }
        .rt-remb .aide { margin: 0 0 10px; font-size: 12.5px; color: #5B6B85; }
        .rt-remb .dep { display: flex; align-items: center; gap: 10px; flex-wrap: wrap; padding: 8px 10px; margin-bottom: 6px;
                        background: #F0F7FF; border: 1px solid #CFE0F5; border-radius: 8px; font-size: 13px; }
        .rt-remb .dep b { font-variant-numeric: tabular-nums; }
        .rt-remb .dep select { font: inherit; font-size: 13px; padding: 4px 6px; border: 1px solid #C9D3E1; border-radius: 6px; max-width: 360px; }
        .rt-remb .dep .sans { color: #5B6B85; }
        .rt-remb table.rt-liste tbody tr { cursor: default; }
        .rt-pill-ok { display: inline-block; padding: 2px 8px; border-radius: 10px; font-size: 11.5px; font-weight: 700; background: #E6F4EA; color: #1E7B34; }
        .rt-remb .dep.dep-cible { outline: 2px solid #F59E0B; outline-offset: 2px; background: #FFF8E6; }
        .rm-recu { margin: 8px 0 0; padding: 8px 10px; background: #FFF8E6; border: 1px solid #F2DDA4; border-radius: 8px; font-size: 13px; }
        .rt-liste .retard { color: #B42318; font-weight: 700; }
        .rt-liste .neg { color: #0F7A3A; }
        .rt-liste button.rt-lien { all: unset; color: #143A73; font-weight: 700; cursor: pointer; }
        .rt-liste button.rt-lien:hover { text-decoration: underline; }
        .rt-note { font-size: 12px; color: #5B6B86; margin: 8px 0 0; }
        /* (T497) Boîte « Confirmer la remise » */
        .rm-voile { position: fixed; inset: 0; background: rgba(14,31,61,.45); z-index: 9000; display: flex; align-items: center; justify-content: center; }
        .rm-voile[hidden] { display: none; }
        .rm-boite { background: #fff; border-radius: 14px; width: min(520px, calc(100vw - 24px)); max-height: calc(100vh - 24px); display: flex; flex-direction: column;
                    box-shadow: 0 20px 50px rgba(14,31,61,.3); overflow: hidden; font-size: 14px; color: #0E1F3D; }
        .rm-tete { background: #1B4F9C; color: #fff; padding: 12px 18px; font-weight: 800; font-size: 16px; display: flex; justify-content: space-between; align-items: center; }
        .rm-x { all: unset; cursor: pointer; font-size: 16px; padding: 2px 6px; border-radius: 6px; }
        .rm-x:hover { background: rgba(255,255,255,.18); }
        .rm-corps { padding: 14px 18px; overflow: auto; }
        .rm-periode { font-weight: 800; font-size: 15px; margin-bottom: 8px; }
        .rm-periode span { display: block; font-weight: 600; font-size: 12.5px; color: #5B6B86; margin-top: 2px; }
        .rm-mt { width: 100%; border-collapse: collapse; }
        .rm-mt td { padding: 4px 0; }
        .rm-mt td.n { text-align: right; font-variant-numeric: tabular-nums; white-space: nowrap; }
        .rm-mt tr.rm-g td { padding-top: 10px; font-size: 11.5px; font-weight: 800; letter-spacing: .4px; text-transform: uppercase; color: #44536E; border-bottom: 1px solid #D5DDE8; }
        .rm-mt tr.moins td.n { color: #dc2626; }
        .rm-mt tr.net td { font-weight: 800; border-top: 1px solid #cbd5e1; }
        .rm-total { margin-top: 12px; background: #fef3c7; border: 1px solid #fbbf24; border-radius: 10px; padding: 10px 14px; display: flex; justify-content: space-between;
                    align-items: center; color: #92400e; font-weight: 700; }
        .rm-total b { font-size: 20px; font-variant-numeric: tabular-nums; }
        .rm-lien { margin-top: 10px; padding: 10px 14px; border: 1px solid #C9D3E1; border-radius: 10px; background: #F4F7FB; }
        .rm-lien a { font-weight: 800; color: #1B4F9C; text-decoration: none; }
        .rm-lien a:hover { text-decoration: underline; }
        .rm-lien > span { display: block; font-size: 12.5px; color: #5B6B86; margin-top: 3px; }
        .rm-intro { margin: 12px 0 4px; }
        .rm-li { margin: 0 0 10px; padding-left: 20px; font-size: 13px; color: #44536E; }
        .rm-champs { display: grid; grid-template-columns: 160px 1fr; gap: 10px; }
        .rm-champs label { display: flex; flex-direction: column; gap: 4px; font-size: 12.5px; font-weight: 700; color: #44536E; }
        .rm-champs input { font: inherit; font-size: 14px; padding: 7px 9px; border: 1px solid #C9D3E1; border-radius: 8px; color: #0E1F3D; }
        .rm-pied { padding: 12px 18px; border-top: 1px solid #E3E9F1; display: flex; justify-content: flex-end; gap: 10px; }
        .rm-b { font: inherit; font-weight: 800; border-radius: 999px; padding: 9px 20px; cursor: pointer; background: #1B4F9C; color: #fff; border: 1px solid #1B4F9C; }
        .rm-b.sec { background: #fff; color: #1B4F9C; border-color: #C9D3E1; }
        .rm-b:disabled { opacity: .6; cursor: wait; }
        .rt-liste td.act { white-space: nowrap; text-align: right; }
        .rt-btn { font: inherit; font-size: 12px; font-weight: 700; border-radius: 999px; padding: 4px 12px; cursor: pointer;
                  background: #1B4F9C; color: #fff; border: 1px solid #1B4F9C; }
        .rt-btn:hover { background: #143A73; }
        .rt-btn.annul { background: #fff; color: #B42318; border-color: #F1B8B2; }
        .rt-btn.annul:hover { background: #FDECEA; }
        .rt-vide { font-size: 13px; color: #5B6B86; }

        .tax-toolbar {
            display: flex; gap: 12px; align-items: center; flex-wrap: wrap;
        }

        /* Cartes TPS / TVQ */
        .tax-grid {
            display: grid;
            grid-template-columns: 1fr 1fr;
            gap: 16px;
            margin-bottom: 16px;
        }
        .tax-block {
            background: #f8fafc;
            border: 1px solid #D5DDE8;
            border-radius: 8px;
            padding: 14px 16px;
        }
        .tax-block h4 {
            margin: 0 0 10px 0; font-size: 14px; color: #44536E;
            border-bottom: 1px solid #D5DDE8; padding-bottom: 6px;
            text-transform: uppercase; letter-spacing: 0.5px;
        }
        .tax-line {
            display: flex; justify-content: space-between; padding: 4px 0;
            font-size: 14px; color: #0E1F3D;
        }
        .tax-line .lbl { color: #44536E; }
        .tax-line .val { font-weight: 500; font-variant-numeric: tabular-nums; }
        .tax-line.minus .val { color: #dc2626; }
        .tax-line.total {
            border-top: 1px solid #cbd5e1; padding-top: 8px; margin-top: 4px;
            font-weight: 600; font-size: 15px;
        }
        .tax-line.total .val { color: #0E1F3D; }

        /* Total à remettre */
        .total-remise {
            background: #fef3c7; border: 1px solid #fbbf24;
            border-radius: 8px; padding: 16px 20px;
            display: flex; justify-content: space-between; align-items: center;
            margin-bottom: 16px;
        }
        .total-remise .lbl { font-size: 15px; color: #92400e; font-weight: 600; }
        .total-remise .val {
            font-size: 22px; font-weight: 700; color: #92400e;
            font-variant-numeric: tabular-nums;
        }

        /* Pill statut */
        .status-pill {
            display: inline-block; padding: 4px 12px; border-radius: 999px;
            font-size: 12px; font-weight: 600; margin-left: 8px;
            vertical-align: middle;
        }
        .status-pill.brouillon { background: #e0e7ff; color: #3730a3; }
        .status-pill.finalise  { background: #D5DDE8; color: #143A73; }
        .status-pill.paye      { background: #dcfce7; color: #166534; }

        /* Tableau de détail */
        .detail-table { width: 100%; border-collapse: collapse; font-size: 13px; }
        .detail-table th, .detail-table td {
            padding: 6px 10px; border-bottom: 1px solid #D5DDE8; text-align: left;
        }
        .detail-table th { background: #f1f5f9; color: #44536E; font-weight: 600; }
        /* Date et Pièce une fois par pièce (rowspan) ; une ligne par compte de taxe à droite. */
        .detail-table td.piece-groupe { vertical-align: top; background: #fff; white-space: nowrap; }
        .detail-table tr.piece-debut td { border-top: 2px solid #C7D2E0; }
        .detail-note { margin: -4px 0 10px; padding: 8px 12px; border-radius: 10px; background: #E8EEF8; color: #143A73; font-size: 13px; font-weight: 600; }
        .detail-note.ecart { background: #FBF1DC; color: #7A5200; }
        .detail-table .lien-piece { color: #1B4F9C; font-weight: 700; text-decoration: none; cursor: pointer; background: none; border: 0; padding: 0; font: inherit; }
        .detail-table .lien-piece:hover { text-decoration: underline; }
        .detail-table td.num { text-align: right; font-variant-numeric: tabular-nums; }
        .detail-table .cat-tps-vte { color: #16a34a; }
        .detail-table .cat-tps-ach { color: #dc2626; }
        .detail-table .cat-tvq-vte { color: #16a34a; }
        .detail-table .cat-tvq-ach { color: #dc2626; }

        /* Action bar */
        .action-bar {
            display: flex; gap: 12px; justify-content: flex-end;
            padding-top: 16px; border-top: 1px solid #D5DDE8; margin-top: 16px;
        }

        /* Période button group */
        .period-nav { display: flex; gap: 6px; align-items: center; }
        .period-label {
            padding: 6px 16px; background: #f1f5f9; border-radius: 6px;
            font-weight: 600; color: #0E1F3D; min-width: 200px; text-align: center;
        }
        /* ── La signature du gabarit « Portail du client » : la tête sur le fond, des cartes arrondies. ── */
        .fc-tete { display: flex; flex-wrap: wrap; align-items: flex-end; gap: 12px; margin-bottom: 16px }
        .fc-tete .txt { flex: 1 1 260px }
        .fc-rubrique { font-size: 14px; font-weight: 800; color: #1B4F9C; text-transform: uppercase; letter-spacing: .06em }
        .fc-tete h1 { margin: 2px 0 0; font-size: 30px; font-weight: 800; line-height: 1.15; color: #0E1F3D }
        .fc-tete p { margin: 4px 0 0; font-size: 17px; color: #44536E }
        .tax-page { max-width: none; padding: 0 }
        .tax-card { border: 0; border-radius: 24px; padding: 18px 20px }
        .tax-card h3 { font-size: 19px; font-weight: 800 }
        .tax-block { border: 0; border-radius: 18px; background: #F2F5F9 }
        .tax-block h4 { border-bottom-color: #D5DDE8; font-weight: 800 }
        .tax-line .val { font-weight: 700 }
        .tax-line.minus .val { color: #A3261C }
        .total-remise { border: 0; border-radius: 18px; background: #FBF1DC }
        .total-remise .lbl, .total-remise .val { color: #7A5200 }
        .period-label { border-radius: 14px; background: #E8EDF5; font-weight: 800; padding: 8px 16px; line-height: 1.35; text-align: left; display: inline-block }
        .status-pill { font-weight: 800; font-size: 13px }
        .status-pill.brouillon { background: #FBF1DC; color: #7A5200 }
        .status-pill.finalise { background: #E3EBF7; color: #143A73 }
        .status-pill.paye { background: #E3F3EA; color: #0F5A3A }
        .status-pill.transmis { background: #E3EBF7; color: #1B4F9C }
        .detail-table th { background: transparent; color: #5B6B86; font-weight: 800; border-bottom: 1px solid #E3E9F1 }
        .detail-table td { border-bottom-color: #E3E9F1 }
        .action-bar { border-top-color: #E3E9F1 }
        .action-note { flex: 1 1 260px; font-size: 13px; color: #44536E; }
        .period-deadline { display: block; margin-top: 2px; font-size: 13px; font-weight: 600; color: #44536E; }
        .period-deadline.retard { color: #A3261C; }
        .period-deadline.fait { color: #0F5A3A; }
        /* (T513) La déclaration ligne par ligne */
        .dl-intro { margin: -4px 0 12px; font-size: 13.5px; color: #44536E; line-height: 1.5 }
        .dl-table { width: 100%; border-collapse: collapse; font-size: 14px }
        .dl-table td { padding: 7px 8px; border-bottom: 1px solid #E3E9F1; vertical-align: middle }
        .dl-table td.no { width: 64px; font-weight: 800; color: #1B4F9C; font-variant-numeric: tabular-nums }
        .dl-table td.mt { text-align: right; font-weight: 700; font-variant-numeric: tabular-nums; white-space: nowrap }
        .dl-table td.cp { width: 96px; text-align: right }
        .dl-table tr.calc td { color: #5B6B86 }
        .dl-table tr.calc td.mt { font-weight: 600 }
        .dl-table tr.sect td { padding-top: 14px; border-bottom: 0; font-size: 12.5px; font-weight: 800; color: #44536E; text-transform: uppercase; letter-spacing: .05em }
        .dl-table tr.solde td { border-top: 2px solid #D5DDE8; border-bottom: 0; font-weight: 800 }
        .dl-cp { font: inherit; font-size: 12px; font-weight: 700; border-radius: 999px; padding: 3px 12px; cursor: pointer; background: #fff; color: #1B4F9C; border: 1px solid #C9D3E1 }
        .dl-cp:hover { background: #F4F7FB }
        .dl-cp.ok { background: #E3F3EA; color: #0F5A3A; border-color: #9BD3B3 }
        .dl-note { margin-top: 10px; font-size: 12.5px; color: #5B6B86; line-height: 1.5 }
        .dl-detect { margin: 0 0 14px; padding: 14px 16px; border-radius: 18px; background: #E3F3EA; border: 1px solid #B7DFC6 }
        .dl-detect h4 { margin: 0 0 8px; font-size: 14px; font-weight: 800; color: #0F5A3A }
        .dl-detect .ln { display: flex; gap: 12px; align-items: baseline; font-size: 14px; color: #0E1F3D }
        .dl-detect .ln .k { color: #44536E; white-space: nowrap }
        .dl-detect .ln .v { flex: 1; overflow-wrap: anywhere }
        .dl-detect .dl-note { margin: 8px 0 10px }
        .dl-detect-b { font: inherit; font-weight: 800; font-size: 14px; border: 0; border-radius: 999px; padding: 9px 18px; cursor: pointer; background: #0F5A3A; color: #fff }
        .dl-detect-b:hover { background: #0B4A2F }
        .dl-paie { margin-top: 16px; padding: 14px 16px; border-radius: 18px; background: #F2F5F9 }
        .dl-paie h4 { margin: 0 0 8px; font-size: 14px; font-weight: 800; color: #0E1F3D }
        .dl-paie .ln { display: flex; gap: 10px; align-items: center; padding: 4px 0; font-size: 14px }
        .dl-paie .ln .k { flex: 0 0 190px; color: #44536E }
        .dl-paie .ln .v { flex: 1; font-weight: 700; color: #0E1F3D }
        .dl-paie .ln .v.manque { font-weight: 600; color: #A3261C }
        .dl-paie a { font-weight: 800; color: #1B4F9C; text-decoration: none }
        .dl-paie a:hover { text-decoration: underline }
        /* (T530) « Produire la déclaration et obtenir le remboursement » : étapes numérotées */
        .pr-boite { margin-top: 16px; border: 1px solid #D6E2F3; border-radius: 18px; background: #fff; overflow: hidden }
        .pr-tete { display: flex; justify-content: space-between; align-items: center; gap: 16px; padding: 16px 20px; background: linear-gradient(135deg, #EAF2FD, #F6F9FE); border-bottom: 1px solid #E3EBF6 }
        .pr-tete h4 { margin: 0; font-size: 15.5px; font-weight: 800; color: #0E1F3D }
        .pr-tete p { margin: 3px 0 0; font-size: 12.5px; color: #5B6B85 }
        .pr-mt { text-align: right; white-space: nowrap }
        .pr-mt span { display: block; font-size: 11px; font-weight: 700; text-transform: uppercase; letter-spacing: .4px; color: #1E7B34 }
        .pr-mt b { font-size: 22px; font-weight: 800; color: #1E7B34; font-variant-numeric: tabular-nums }
        .pr-etapes { list-style: none; margin: 0; padding: 8px 20px 14px; counter-reset: pr }
        .pr-etapes > li { position: relative; display: flex; gap: 14px; padding: 12px 0; counter-increment: pr }
        .pr-etapes > li + li { border-top: 1px dashed #E3E9F2 }
        .pr-etapes > li:not(:last-child)::after { content: ""; position: absolute; left: 14px; top: 44px; bottom: -12px; width: 2px; background: #E3E9F2 }
        .pr-n { flex: 0 0 30px; height: 30px; border-radius: 50%; background: #1B4F9C; color: #fff; font-weight: 800; font-size: 13.5px; display: flex; align-items: center; justify-content: center; position: relative; z-index: 1 }
        .pr-n::before { content: counter(pr) }
        .pr-etapes > li.fait .pr-n { background: #1E7B34 }
        .pr-etapes > li.fait .pr-n::before { content: "✓" }
        .pr-etapes > li > div { flex: 1; min-width: 0 }
        .pr-etapes b { display: block; font-size: 14px; color: #0E1F3D; margin: 4px 0 2px }
        .pr-etapes p { margin: 2px 0; font-size: 13.5px; color: #44536E; line-height: 1.5 }
        .pr-lien { display: inline-block; margin-top: 6px; font-weight: 800; font-size: 13px; color: #1B4F9C; text-decoration: none; border: 1px solid #C9D3E1; border-radius: 999px; padding: 5px 13px; background: #fff }
        .pr-lien:hover { background: #F4F7FB }
        .pr-conf { display: flex; flex-wrap: wrap; align-items: center; gap: 8px; margin: 8px 0 4px; padding: 10px 12px; background: #F6F9FE; border: 1px solid #DCE6F4; border-radius: 12px }
        .pr-conf label { font-size: 12.5px; font-weight: 700; color: #44536E }
        .pr-conf input { flex: 1; min-width: 180px; font: inherit; font-size: 14px; padding: 7px 10px; border: 1px solid #C9D3E1; border-radius: 8px; color: #0E1F3D }
        .pr-conf input:focus { outline: none; border-color: #1B4F9C; box-shadow: 0 0 0 3px rgba(27, 79, 156, .15) }
        .pr-b { font: inherit; font-size: 13px; font-weight: 800; border: 1px solid #1B4F9C; background: #1B4F9C; color: #fff; border-radius: 999px; padding: 7px 15px; cursor: pointer }
        .pr-b:hover { background: #163F7D }
        .pr-b.sec { background: #fff; color: #1B4F9C; border-color: #C9D3E1 }
        .pr-b.sec:hover { background: #F4F7FB }
        .pr-mt.du span, .pr-mt.du b { color: #1B4F9C }
        .pr-val { display: flex; align-items: center; gap: 10px; margin: 6px 0 2px; padding: 7px 12px; background: #F6F9FE; border: 1px solid #DCE6F4; border-radius: 10px; font-size: 14px; font-weight: 700; color: #0E1F3D; width: fit-content; max-width: 100% }
        .pr-val.manque { color: #A3261C; background: #FDF2F1; border-color: #F3C7C2 }
        .pr-etapes p a { font-weight: 800; color: #1B4F9C; text-decoration: none }
        .pr-etapes p a:hover { text-decoration: underline }
        .pr-ok { color: #1E7B34 !important; font-weight: 700 }
        .pr-attente { color: #8A97AD !important; font-style: italic }
        .dl-dossier { margin: -6px 0 12px }
        .dl-dossier a { display: inline-block; font-weight: 800; font-size: 13.5px; color: #1B4F9C; text-decoration: none; border: 1px solid #C9D3E1; border-radius: 999px; padding: 6px 14px; background: #fff }
        .dl-dossier a:hover { background: #F4F7FB }
        /* (T514) Transmission au gouvernement (simulation) */
        /* Onglets de la fenêtre du rapport */
        .rt-onglets { display: flex; gap: 6px; margin: 0 0 14px; border-bottom: 2px solid #E3E9F2 }
        .rt-onglet { font: inherit; font-weight: 700; font-size: 14px; color: #5B6B86; background: transparent; border: 0; border-bottom: 3px solid transparent;
                     margin-bottom: -2px; padding: 10px 16px; cursor: pointer; border-radius: 10px 10px 0 0 }
        .rt-onglet:hover { color: #1B4F9C; background: #F4F7FB }
        .rt-onglet.on { color: #1B4F9C; border-bottom-color: #1B4F9C }
        .rt-panneau { display: none }
        .rt-panneau.on { display: block }
        .cp .cp-etat { margin: 0 0 12px; padding: 10px 14px; border-radius: 12px; font-weight: 700; font-size: 14px }
        .cp .cp-etat.ok { background: #E3F3EA; color: #0F5A3A }
        .cp .cp-titre { margin: 18px 0 8px; font-size: 14px; font-weight: 800; color: #0E1F3D }
        .cp .cp-facon { display: flex; gap: 12px; padding: 10px 0; border-bottom: 1px solid #E3E9F1 }
        .cp .cp-facon:last-of-type { border-bottom: 0 }
        .cp .cp-no { flex: 0 0 26px; height: 26px; border-radius: 50%; background: #E3EBF7; color: #143A73; font-weight: 800; font-size: 13px; display: flex; align-items: center; justify-content: center }
        .cp .cp-facon b { font-size: 14.5px; color: #0E1F3D }
        .cp .cp-facon p { margin: 2px 0 0; font-size: 13.5px; color: #44536E; line-height: 1.5 }
        .cp .cp-facon a { font-weight: 800; color: #1B4F9C; text-decoration: none; white-space: nowrap }
        .cp .cp-p { margin: 0; font-size: 13.5px; color: #44536E; line-height: 1.5 }
        .rt-vide { color: #5B6B86; font-size: 14px }
        .dl-trans { margin-top: 16px; padding: 14px 16px; border-radius: 18px; background: #EEF3FB }
        .dl-trans.fait { background: #E3F3EA }
        .dl-trans h4 { margin: 0 0 6px; font-size: 14px; font-weight: 800; color: #0E1F3D }
        .dl-trans .dl-note { margin: 0 0 8px }
        .dl-trans .ln { display: flex; gap: 10px; align-items: center; padding: 4px 0; font-size: 14px }
        .dl-trans .ln .k { flex: 0 0 190px; color: #44536E }
        .dl-trans .ln .v { flex: 1; font-weight: 800; color: #0E1F3D; font-variant-numeric: tabular-nums }
        .dl-sim { display: inline-block; margin-left: 6px; padding: 2px 8px; border-radius: 999px; background: #FBF1DC; color: #7A5200; font-size: 11px; font-weight: 800; letter-spacing: .05em; vertical-align: middle }
        .dl-btn { font: inherit; font-weight: 800; border-radius: 999px; padding: 8px 18px; cursor: pointer; background: #1B4F9C; color: #fff; border: 1px solid #1B4F9C }
        .dl-btn:hover { background: #143A73 }
        .dl-reinit-zone { text-align: right; margin-top: 6px }
        .dl-reinit { font: inherit; font-size: 10.5px; padding: 1px 7px; border-radius: 6px; cursor: pointer; background: transparent; color: #94A3B8; border: 1px dashed #CBD5E1 }
        .dl-reinit:hover { color: #B91C1C; border-color: #B91C1C }

    </style>

    <telerik:RadAjaxManager ID="RadAjaxManager1" runat="server">
        <AjaxSettings>
            <telerik:AjaxSetting AjaxControlID="btnAnnulerRemiseRapport">
                <UpdatedControls>
                    <telerik:AjaxUpdatedControl ControlID="pnlListe" LoadingPanelID="ralp" />
                    <telerik:AjaxUpdatedControl ControlID="phStatus" />
                </UpdatedControls>
            </telerik:AjaxSetting>
            <telerik:AjaxSetting AjaxControlID="btnRafraichirListe">
                <UpdatedControls>
                    <telerik:AjaxUpdatedControl ControlID="pnlListe" />
                </UpdatedControls>
            </telerik:AjaxSetting>
            <telerik:AjaxSetting AjaxControlID="btnChoisirRapport">
                <UpdatedControls>
                    <telerik:AjaxUpdatedControl ControlID="phReport" LoadingPanelID="ralp" />
                    <telerik:AjaxUpdatedControl ControlID="lblPeriode" />
                    <telerik:AjaxUpdatedControl ControlID="phStatus" />
                    <telerik:AjaxUpdatedControl ControlID="pnlListe" />
                </UpdatedControls>
            </telerik:AjaxSetting>
            <telerik:AjaxSetting AjaxControlID="btnPrev">
                <UpdatedControls>
                    <telerik:AjaxUpdatedControl ControlID="pnlListe" />
                    <telerik:AjaxUpdatedControl ControlID="phReport" LoadingPanelID="ralp" />
                    <telerik:AjaxUpdatedControl ControlID="lblPeriode" />
                    <telerik:AjaxUpdatedControl ControlID="phStatus" />
                </UpdatedControls>
            </telerik:AjaxSetting>
            <telerik:AjaxSetting AjaxControlID="btnNext">
                <UpdatedControls>
                    <telerik:AjaxUpdatedControl ControlID="pnlListe" />
                    <telerik:AjaxUpdatedControl ControlID="phReport" LoadingPanelID="ralp" />
                    <telerik:AjaxUpdatedControl ControlID="lblPeriode" />
                    <telerik:AjaxUpdatedControl ControlID="phStatus" />
                </UpdatedControls>
            </telerik:AjaxSetting>
            <telerik:AjaxSetting AjaxControlID="btnRecalcul">
                <UpdatedControls>
                    <telerik:AjaxUpdatedControl ControlID="pnlListe" />
                    <telerik:AjaxUpdatedControl ControlID="phReport" LoadingPanelID="ralp" />
                    <telerik:AjaxUpdatedControl ControlID="phStatus" />
                </UpdatedControls>
            </telerik:AjaxSetting>
            <telerik:AjaxSetting AjaxControlID="btnProduite">
                <UpdatedControls>
                    <telerik:AjaxUpdatedControl ControlID="pnlListe" />
                    <telerik:AjaxUpdatedControl ControlID="phReport" LoadingPanelID="ralp" />
                    <telerik:AjaxUpdatedControl ControlID="lblPeriode" />
                    <telerik:AjaxUpdatedControl ControlID="phStatus" />
                </UpdatedControls>
            </telerik:AjaxSetting>
            <telerik:AjaxSetting AjaxControlID="btnRemettre">
                <UpdatedControls>
                    <telerik:AjaxUpdatedControl ControlID="phReport" LoadingPanelID="ralp" />
                    <telerik:AjaxUpdatedControl ControlID="phStatus" />
                </UpdatedControls>
            </telerik:AjaxSetting>
        </AjaxSettings>
    </telerik:RadAjaxManager>

    <telerik:RadAjaxLoadingPanel ID="ralp" runat="server" Skin="Bootstrap" />

    <%-- (T493) Dans la fenêtre ouverte depuis la liste (?popup=1) : ni menu, ni en-tête, ni liste --%>
    <asp:Literal ID="litPopupCss" runat="server" />
    <div class="tax-page">

        <div class="fc-tete">
            <div class="txt">
                <div class="fc-rubrique"><asp:Literal ID="litRubrique" runat="server" /></div>
                <h1><asp:Literal ID="litH2Title" runat="server" /></h1>
                <p><asp:Literal ID="litSubtitle" runat="server" /> <asp:Literal ID="litFreqInfo" runat="server" /></p>
            </div>
            <%-- Bouton de la documentation « Pourquoi et comment remettre ? » --%>
            <asp:Literal ID="litDocBouton" runat="server" />
        </div>

        <asp:PlaceHolder ID="phStatus" runat="server" Visible="false">
            <div id="divStatus" runat="server" class="tax-card" style="border-left: 4px solid;">
                <asp:Literal ID="litStatus" runat="server" />
            </div>
        </asp:PlaceHolder>

        <!-- (T493) Liste des rapports de taxes : un clic sur une ligne affiche ce rapport et son détail -->
        <asp:PlaceHolder ID="phListe" runat="server">
        <div class="tax-card rt-carte">
            <h3><asp:Literal ID="litListeTitre" runat="server" /></h3>
            <asp:Panel ID="pnlListe" runat="server">
                <asp:Literal ID="litListe" runat="server" />
            </asp:Panel>
            <asp:HiddenField ID="hfDateRapport" runat="server" ClientIDMode="Static" />
            <%-- (T496) Le rapport visé par les boutons Remettre / Annuler la remise de la liste --%>
            <asp:HiddenField ID="hfRapportId" runat="server" ClientIDMode="Static" />
            <asp:Button ID="btnAnnulerRemiseRapport" runat="server" Style="display:none"
                OnClick="btnAnnulerRemiseRapport_Click" CausesValidation="false" />
            <asp:Button ID="btnChoisirRapport" runat="server" Style="display:none"
                OnClick="btnChoisirRapport_Click" CausesValidation="false" />
            <asp:Button ID="btnRafraichirListe" runat="server" Style="display:none"
                OnClick="btnRafraichirListe_Click" CausesValidation="false" />
        </div>
        </asp:PlaceHolder>
        <%-- Le rapport choisi dans la liste s'ouvre dans cette fenêtre (wbfRapportTaxe?date=…&popup=1) --%>
        <telerik:RadWindow ID="rwRapport" runat="server"
            Modal="true"
            VisibleOnPageLoad="false"
            Behaviors="Close,Move,Resize,Maximize"
            DestroyOnClose="false" ReloadOnShow="true"
            OnClientClose="rapportTaxeFerme"
            ClientIDMode="Static">
        </telerik:RadWindow>
        <telerik:RadCodeBlock ID="rcbListe" runat="server">
            <script type="text/javascript">
                // Un rapport de la liste : son détail dans une fenêtre par-dessus la page.
                function choisirRapportTaxe(d, titre) {
                    var w = $find('rwRapport');
                    if (!w || !d) { return; }
                    w.set_title(titre || '');
                    w.set_width(Math.min(window.innerWidth - 20, 1150));
                    w.set_height(Math.min(window.innerHeight - 20, 820));
                    w.setUrl('wbfRapportTaxe.aspx?popup=1&date=' + encodeURIComponent(d));
                    w.show();
                    w.center();
                }
                // (T496/T497) Remettre depuis la liste : la boîte de confirmation, avec les montants de la ligne.
                function remettreRapportTaxe(d) { ouvrirRemise(d); }
                // (T496) Annuler la remise (ou la production) d'un rapport de la liste, après confirmation.
                function annulerRemiseTaxe(id, msg) {
                    appConfirm(msg).then(function (ok) {
                        if (!ok) { return; }
                        document.getElementById('hfRapportId').value = id;
                        document.getElementById('<%= btnAnnulerRemiseRapport.ClientID %>').click();
                    });
                }
                // Bouton Imprimer : « liste » = le tableau des rapports de l'exercice (sans la colonne des boutons) ;
                // « rapport » = le rapport de la fenêtre (sommaire, déclaration ligne par ligne, détail des écritures).
                // Le contenu affiché est copié dans une page d'impression qui reprend les styles de l'écran.
                var LNG_RT_IMPR = {
                    titre: <%= HttpUtility.JavaScriptStringEncode(L("imprTitre"), True) %>,
                    compagnie: <%= HttpUtility.JavaScriptStringEncode(CompanyName, True) %>,
                    imprimeLe: <%= HttpUtility.JavaScriptStringEncode(L("imprLe"), True) %>,
                    vide: <%= HttpUtility.JavaScriptStringEncode(L("imprVide"), True) %>,
                    bloque: <%= HttpUtility.JavaScriptStringEncode(L("imprBloque"), True) %>
                };
                function rtImprimer(quoi) {
                    function esc(s) { return String(s == null ? '' : s).replace(/[&<>"]/g, function (c) { return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]; }); }
                    function nettoyer(el) {
                        // Les boutons ne s'impriment pas ; un lien-bouton (période de la liste) devient du texte.
                        Array.prototype.slice.call(el.querySelectorAll('button')).forEach(function (b) {
                            if (b.classList.contains('rt-lien')) { var s = document.createElement('span'); s.textContent = b.textContent; b.parentNode.replaceChild(s, b); }
                            else { b.parentNode.removeChild(b); }
                        });
                        Array.prototype.slice.call(el.querySelectorAll('input, select, textarea, script')).forEach(function (e) { e.parentNode.removeChild(e); });
                        return el;
                    }
                    var contenu = '', sous = '';
                    if (quoi === 'liste') {
                        var t = document.querySelector('.rt-carte .rt-liste');
                        if (!t) { showAppMessage(LNG_RT_IMPR.vide); return; }
                        var c = t.cloneNode(true);
                        Array.prototype.slice.call(c.querySelectorAll('tr')).forEach(function (tr) { var d = tr.lastElementChild; if (d && (d.classList.contains('act') || d.tagName === 'TH')) { tr.removeChild(d); } });
                        contenu = '<div class="tax-card rt-carte">' + nettoyer(c).outerHTML + '</div>';
                        var h3 = document.querySelector('.rt-carte h3'); sous = h3 ? h3.textContent.trim() : '';
                    } else {
                        ['1', '2', '3'].forEach(function (n) {
                            var p = document.querySelector('.rt-panneau[data-o="' + n + '"]');
                            if (p) { var k = nettoyer(p.cloneNode(true)); k.classList.add('on'); contenu += k.outerHTML; }
                        });
                        if (!contenu) { showAppMessage(LNG_RT_IMPR.vide); return; }
                        var per = document.getElementById('<%= lblPeriode.ClientID %>'); sous = per ? per.textContent.trim() : '';
                    }
                    var w = window.open('', '_blank');
                    if (!w) { showAppMessage(LNG_RT_IMPR.bloque); return; }
                    var styles = Array.prototype.map.call(document.querySelectorAll('link[rel="stylesheet"], style'), function (e) { return e.outerHTML; }).join('');
                    var page = '<!DOCTYPE html><html><head><meta charset="utf-8"><base href="' + esc(location.href) + '"><title>' + esc(LNG_RT_IMPR.titre) + '</title>' + styles
                        + '<style>body{background:#fff!important;margin:18px;font-family:Segoe UI,Arial,sans-serif;color:#0E1F3D}'
                        + '.rt-panneau{display:block!important}.tax-card{box-shadow:none!important;margin-bottom:12px}'
                        + 'h1.rt-impr{font-size:20px;margin:0 0 4px}p.rt-impr-sous{color:#44536E;margin:0 0 14px}p.rt-impr-pied{margin-top:14px;color:#44536E;font-size:11px}'
                        + '*{-webkit-print-color-adjust:exact;print-color-adjust:exact}</style></head><body>'
                        + '<h1 class="rt-impr">' + esc(LNG_RT_IMPR.titre) + (LNG_RT_IMPR.compagnie ? ' — ' + esc(LNG_RT_IMPR.compagnie) : '') + '</h1>'
                        + (sous ? '<p class="rt-impr-sous">' + esc(sous) + '</p>' : '')
                        + '<div class="tax-page">' + contenu + '</div>'
                        + '<p class="rt-impr-pied">' + esc(LNG_RT_IMPR.imprimeLe) + ' ' + esc(new Date().toLocaleString()) + '</p></body></html>';
                    w.document.open(); w.document.write(page); w.document.close();
                    w.focus();
                    setTimeout(function () { w.print(); }, 500);
                }
                // Fenêtre fermée : le rapport a pu être recalculé, remis ou produit → la page se relit (AJAX).
                function rapportTaxeFerme() { rafraichirListeTaxes(); }
                // Appelée aussi par la fenêtre après une transmission, une remise, une production ou une réinitialisation.
                function rafraichirListeTaxes() {
                    // (identifiant réel, pas « Static » : sinon l'envoi AJAX ne retrouve pas le bouton et Telerik plante)
                    var b = document.getElementById('<%= btnRafraichirListe.ClientID %>');
                    if (b) { b.click(); }
                }
            </script>
        </telerik:RadCodeBlock>

        <%-- Le rapport d'une période : seulement dans la fenêtre (?popup=1) ; la page
             principale n'affiche que la liste de l'exercice en cours. --%>
        <div class="rt-rapport">
        <!-- Navigation période -->
        <div class="tax-card">
            <div class="tax-toolbar">
                <div class="period-nav">
                    <telerik:RadButton ID="btnPrev" runat="server" Text="‹ Précédent"
                        Skin="Bootstrap" OnClick="btnPrev_Click" />
                    <asp:Label ID="lblPeriode" runat="server" CssClass="period-label" Text="Période" />
                    <telerik:RadButton ID="btnNext" runat="server" Text="Suivant ›"
                        Skin="Bootstrap" OnClick="btnNext_Click" />
                </div>

                <span style="display:flex;gap:8px;align-items:center">
                <button type="button" class="tax-doc-btn" onclick="rtImprimer('rapport')"><asp:Literal ID="litBtnImprimerRapport" runat="server" /></button>
                <telerik:RadButton ID="btnRecalcul" runat="server" Text="Recalculer"
                    Skin="Bootstrap" OnClick="btnRecalcul_Click"
                    Icon-PrimaryIconCssClass="rbRefresh" />
                </span>
            </div>
        </div>

        <asp:PlaceHolder ID="phReport" runat="server">

            <%-- Onglets de la fenêtre : 1 = détail du rapport (+ transmission), 2 = déclaration
                 ligne par ligne (+ paiement), 3 = détail des écritures. L'onglet choisi est gardé
                 dans hfOnglet, qui survit aux envois partiels (RadAjax) de la fenêtre. --%>
            <asp:HiddenField ID="hfOnglet" runat="server" ClientIDMode="Static" Value="1" />
            <div class="rt-onglets" role="tablist">
                <button type="button" class="rt-onglet" data-o="1" role="tab" onclick="rtOnglet(1)"><asp:Literal ID="litOnglet1" runat="server" /></button>
                <button type="button" class="rt-onglet" data-o="2" role="tab" onclick="rtOnglet(2)"><asp:Literal ID="litOnglet2" runat="server" /></button>
                <button type="button" class="rt-onglet" data-o="3" role="tab" onclick="rtOnglet(3)"><asp:Literal ID="litOnglet3" runat="server" /></button>
                <button type="button" class="rt-onglet" data-o="4" role="tab" onclick="rtOnglet(4)"><asp:Literal ID="litOnglet4" runat="server" /></button>
            </div>

            <div class="rt-panneau" data-o="1" role="tabpanel">
            <!-- Bloc TPS / TVQ -->
            <div class="tax-card">
                <h3>
                    <asp:Literal ID="litDetailTitre" runat="server" />
                    <asp:Literal ID="litStatutPill" runat="server" />
                </h3>

                <div class="tax-grid">
                    <!-- TPS -->
                    <div class="tax-block">
                        <h4><asp:Literal ID="litTPSTitre" runat="server" /></h4>
                        <div class="tax-line">
                            <span class="lbl"><asp:Literal ID="litTPSPercueLbl" runat="server" /></span>
                            <span class="val"><asp:Literal ID="litTPSPercue" runat="server" /></span>
                        </div>
                        <div class="tax-line minus">
                            <span class="lbl"><asp:Literal ID="litTPSPayeeLbl" runat="server" /></span>
                            <span class="val">(<asp:Literal ID="litTPSPayee" runat="server" />)</span>
                        </div>
                        <div class="tax-line total">
                            <span><asp:Literal ID="litTPSNetteLbl" runat="server" /></span>
                            <span class="val"><asp:Literal ID="litTPSNette" runat="server" /></span>
                        </div>
                    </div>

                    <%-- (T503) 2e taxe : TVQ, TVP ou TVD ; cachée quand la province n'en a pas --%>

                    <asp:PlaceHolder ID="phBlocTvq" runat="server">
                    <div class="tax-block">
                        <h4><asp:Literal ID="litTVQTitre" runat="server" /></h4>
                        <div class="tax-line">
                            <span class="lbl"><asp:Literal ID="litTVQPercueLbl" runat="server" /></span>
                            <span class="val"><asp:Literal ID="litTVQPercue" runat="server" /></span>
                        </div>
                        <div class="tax-line minus">
                            <span class="lbl"><asp:Literal ID="litTVQPayeeLbl" runat="server" /></span>
                            <span class="val">(<asp:Literal ID="litTVQPayee" runat="server" />)</span>
                        </div>
                        <div class="tax-line total">
                            <span><asp:Literal ID="litTVQNetteLbl" runat="server" /></span>
                            <span class="val"><asp:Literal ID="litTVQNette" runat="server" /></span>
                        </div>
                    </div>


                    </asp:PlaceHolder>
                </div>

                <!-- Total à remettre -->
                <div class="total-remise">
                    <span class="lbl"><asp:Literal ID="litTotalLbl" runat="server" /></span>
                    <span class="val"><asp:Literal ID="litTotal" runat="server" /></span>
                </div>

                <!-- Date de paiement (si payé) -->
                <asp:Panel ID="pnlPaye" runat="server" Visible="false"
                    style="background:#f0fdf4;border:1px solid #86efac;border-radius:8px;padding:12px 16px;">
                    <strong><asp:Literal ID="litRemiseFaiteLbl" runat="server" /> <asp:Literal ID="litDatePaiement" runat="server" /></strong>
                    <asp:Literal ID="litRefSepLbl" runat="server" /> <asp:Literal ID="litReference" runat="server" />
                </asp:Panel>

                <%-- (T514) La transmission au gouvernement (simulation) --%>
                <asp:Literal ID="litTransmission" runat="server" />
            </div>
            </div>

            <div class="rt-panneau" data-o="2" role="tabpanel">
            <%-- (T513) La déclaration ligne par ligne + les renseignements de paiement --%>
            <asp:Literal ID="litDeclaration" runat="server" />
            </div>

            <div class="rt-panneau" data-o="4" role="tabpanel">
            <%-- Les façons de payer Revenu Québec ou l'ARC --%>
            <asp:Literal ID="litPayer" runat="server" />
            </div>

            <div class="rt-panneau" data-o="3" role="tabpanel">
            <asp:Literal ID="litSansDetail" runat="server" />
            <!-- Détail des écritures -->
            <asp:PlaceHolder ID="phDetail" runat="server" Visible="false">
                <div class="tax-card">
                    <h3><asp:Literal ID="litDetailEcrituresTitre" runat="server" /></h3>
                    <asp:Literal ID="litDetailNote" runat="server" />
                    <table class="detail-table">
                        <thead>
                            <tr>
                                <th><asp:Literal ID="litColDate" runat="server" /></th>
                                <th><asp:Literal ID="litColPiece" runat="server" /></th>
                                <th><asp:Literal ID="litColLibelle" runat="server" /></th>
                                <th><asp:Literal ID="litColCompte" runat="server" /></th>
                                <th><asp:Literal ID="litColCategorie" runat="server" /></th>
                                <th class="num"><asp:Literal ID="litColDebit" runat="server" /></th>
                                <th class="num"><asp:Literal ID="litColCredit" runat="server" /></th>
                            </tr>
                        </thead>
                        <tbody>
                            <asp:Repeater ID="rpDetail" runat="server">
                                <ItemTemplate>
                                    <tr class="<%# ClassePiece(Container.DataItem) %>">
                                        <%# CellulesPiece(Container.DataItem) %>
                                        <td><%# Eval("LibelleLigne") %></td>
                                        <td><strong><%# Eval("Compte") %></strong> <%# Eval("NomCompte") %></td>
                                        <td><%# Eval("Categorie") %></td>
                                        <td class="num"><%# IIf(Convert.ToDecimal(Eval("MontantDebit")) > 0, String.Format("{0:N2}", Eval("MontantDebit")), "") %></td>
                                        <td class="num"><%# IIf(Convert.ToDecimal(Eval("MontantCredit")) > 0, String.Format("{0:N2}", Eval("MontantCredit")), "") %></td>
                                    </tr>
                                </ItemTemplate>
                            </asp:Repeater>
                        </tbody>
                    </table>
                </div>
            </asp:PlaceHolder>
            </div>

            <%-- (T497) Les montants du rapport affiché, pour la boîte « Confirmer la remise » --%>
            <asp:HiddenField ID="hfRemiseJson" runat="server" ClientIDMode="Static" />
            <!-- Action bar -->
            <div class="tax-card">
                <div class="action-bar">
                    <telerik:RadButton ID="btnRemettre" runat="server"
                        Text="Marquer comme remis" Skin="Bootstrap"
                        OnClick="btnRemettre_Click"
                        Icon-PrimaryIconCssClass="rbCheck"
                        OnClientClicking="confirmRemise" />
                    <%-- Rien à remettre (remboursement ou solde nul) : la déclaration se marque produite (s0994, T375). --%>
                    <telerik:RadButton ID="btnProduite" runat="server"
                        Skin="Bootstrap" Visible="false"
                        OnClick="btnProduite_Click"
                        Icon-PrimaryIconCssClass="rbCheck"
                        OnClientClicking="confirmProduite" />
                    <asp:Literal ID="litActionNote" runat="server" />
                </div>
            </div>

        </asp:PlaceHolder>
        </div><%-- /rt-rapport --%>

    </div>

    <%-- (T497) Boîte « Confirmer la remise » : tous les montants de la remise, la date du
         paiement et la référence ; ouverte par ouvrirRemise(données) depuis la liste (bouton
         Remettre) ou depuis la fenêtre d'un rapport (Marquer comme remis). La confirmation
         passe par les champs cachés et btnRemiseOk (btnConfirmerRemise_Click). --%>
    <div id="rmVoile" class="rm-voile" hidden>
        <div class="rm-boite" role="dialog" aria-modal="true" aria-labelledby="rmTitre">
            <div class="rm-tete"><span id="rmTitre"></span><button type="button" class="rm-x" onclick="fermerRemise()" aria-label="Fermer">✕</button></div>
            <div class="rm-corps" id="rmCorps"></div>
            <div class="rm-pied">
                <button type="button" class="rm-b sec" id="rmAnnuler" onclick="fermerRemise()"></button>
                <button type="button" class="rm-b" id="rmOk" onclick="confirmerRemise()"></button>
            </div>
        </div>
    </div>
    <asp:HiddenField ID="hfRemiseDate" runat="server" ClientIDMode="Static" />
    <asp:HiddenField ID="hfRemiseRef" runat="server" ClientIDMode="Static" />
    <asp:HiddenField ID="hfReleveId" runat="server" ClientIDMode="Static" />
    <%-- (T530) Numéro de confirmation de la déclaration (étape 3 du bloc « Produire la déclaration ») --%>
    <asp:HiddenField ID="hfNoConfirmation" runat="server" ClientIDMode="Static" />
    <asp:Button ID="btnConfirmation" runat="server" ClientIDMode="Static" Style="display:none" CausesValidation="false" />
    <%-- (T528) Montant réellement reçu (dépôt du relevé) quand il diffère du rapport --%>
    <asp:HiddenField ID="hfMontantRecu" runat="server" ClientIDMode="Static" />
    <%-- (T514) « Transmettre à … » (simulation) : confirmé par dlTransmettre ; envoi complet de la page,
         comme btnRemiseOk (un envoi Ajax échouait en silence). --%>
    <asp:Button ID="btnTransmettre" runat="server" ClientIDMode="Static" Style="display:none" CausesValidation="false" />
    <asp:Button ID="btnReinitTest" runat="server" ClientIDMode="Static" Style="display:none" CausesValidation="false" />
    <asp:Button ID="btnRemiseOk" runat="server" ClientIDMode="Static" Style="display:none"
        OnClick="btnConfirmerRemise_Click" CausesValidation="false" />
    <asp:Literal ID="litRemiseLib" runat="server" />
    <%-- Fenêtre de documentation des remises de TPS/TVQ --%>
    <asp:Literal ID="litDoc" runat="server" />

    <%-- La facture d'une pièce du détail (lien sur le numéro de pièce, T373). --%>
    <telerik:RadWindow ID="rwFacture" runat="server"
        Modal="true"
        VisibleOnPageLoad="false"
        Behaviors="Close,Move,Resize"
        DestroyOnClose="false" ReloadOnShow="true"
        ClientIDMode="Static">
    </telerik:RadWindow>

    <script type="text/javascript">
        // Ouvre la facture (client : wbfInvoiceEdit, fournisseur : wbfSupplierInvoinceEdit)
        // dans la fenêtre, à la même taille que dans les listes de factures.
        function ouvrirFacture(id, page, titre) {
            var w = $find('rwFacture');
            if (!w || !id) { return; }
            w.set_title(titre);
            w.set_width(Math.min(window.innerWidth - 20, 1100));
            w.set_height(Math.min(window.innerHeight - 20, 720));
            w.setUrl(page + '?Id=' + id);
            w.show();
            w.center();
        }
        // Déclaration en remboursement ou à solde nul : confirmation, puis s0994 côté serveur.
        function confirmProduite(sender, args) {
            appConfirmRad(sender, args, sender.get_commandArgument());
        }
        // « Marquer comme remis » de la fenêtre d'un rapport : la boîte, avec les montants du rapport affiché.
        function confirmRemise(sender, args) {
            args.set_cancel(true);
            var h = document.getElementById('hfRemiseJson');
            var d = null; try { d = JSON.parse(h && h.value || 'null'); } catch (e) { }
            if (d) { ouvrirRemise(d); }
        }
        function rmEsc(s) { return String(s == null ? '' : s).replace(/[&<>"']/g, function (c) { return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]; }); }
        // (T497) La boîte « Confirmer la remise » : période, montants TPS / TVQ, total, date et référence.
        function ouvrirRemise(d) {
            var L = window.REM_L || {};
            // (T525) Rapport en remboursement : « Confirmer la réception » (libellés REMB_L par-dessus REM_L)
            if (d.remb && window.REMB_L) { L = Object.assign({}, L, window.REMB_L); }
            var hid = document.getElementById('hfRapportId'); if (hid) { hid.value = d.id || ''; }
            var hrel = document.getElementById('hfReleveId'); if (hrel) { hrel.value = d.releveId || ''; }
            var hmr = document.getElementById('hfMontantRecu'); if (hmr) { hmr.value = d.montantRecu || ''; }
            var lig = function (lib, val, cls) { return '<tr' + (cls ? ' class="' + cls + '"' : '') + '><td>' + rmEsc(lib) + '</td><td class="n">' + rmEsc(val) + '</td></tr>'; };
            var bloc = function (titre, perc, libA, paye, aj, libN, net) {
                return '<tr class="rm-g"><td colspan="2">' + rmEsc(titre) + '</td></tr>' + lig(L.percue, perc) + lig(libA, '(' + paye + ')', 'moins') +
                    (aj ? lig(L.ajust, aj) : '') + lig(libN, net, 'net');
            };
            var auj = new Date(); auj.setMinutes(auj.getMinutes() - auj.getTimezoneOffset());
            document.getElementById('rmTitre').textContent = L.titre || '';
            document.getElementById('rmCorps').innerHTML =
                '<div class="rm-periode">' + rmEsc(d.periode) + (d.limite ? '<span>' + rmEsc(d.limite) + '</span>' : '') + '</div>' +
                '<table class="rm-mt">' + bloc(L.tps, d.tpsP, L.cti, d.tpsA, d.ctiAj, L.tpsN, d.tpsN) + (L.t2 === '0' ? '' : bloc(L.tvq, d.tvqP, L.rti, d.tvqA, d.rtiAj, L.tvqN, d.tvqN)) + '</table>' +
                '<div class="rm-total"><span>' + rmEsc(L.total) + '</span><b>' + rmEsc(d.total) + '</b></div>' +
                (d.recuTxt ? '<p class="rm-recu">' + rmEsc(d.recuTxt) + '</p>' : '') +
                (L.lienUrl ? '<div class="rm-lien"><a href="' + rmEsc(L.lienUrl) + '" target="_blank" rel="noopener noreferrer">' + rmEsc(L.lienTxt) +
                    ' <span aria-hidden="true">↗</span></a><span>' + rmEsc(L.lienAide) + '</span></div>' : '') +
                '<p class="rm-intro">' + rmEsc(L.intro) + '</p><ul class="rm-li"><li>' + rmEsc(L.li1) + '</li><li>' + rmEsc(L.li2) + '</li></ul>' +
                '<div class="rm-champs"><label>' + rmEsc(L.date) + '<input type="date" id="rmDate" value="' + (d.date || auj.toISOString().slice(0, 10)) + '"></label>' +
                '<label>' + rmEsc(L.ref) + '<input type="text" id="rmRef" maxlength="200" value="' + rmEsc(d.ref || '') + '" placeholder="' + rmEsc(L.refPh) + '"></label></div>';
            document.getElementById('rmAnnuler').textContent = L.annuler || '';
            document.getElementById('rmOk').textContent = L.confirmer || '';
            document.getElementById('rmVoile').hidden = false;
            document.getElementById('rmDate').focus();
        }
        // (T522) « Paiement détecté » dans le relevé : la boîte, avec la date et la référence du retrait.
        function rtPaiementDetecte(releveId, date, ref) {
            var h = document.getElementById('hfRemiseJson');
            var d = null; try { d = JSON.parse(h && h.value || 'null'); } catch (e) { }
            if (!d) { return; }
            d.releveId = releveId; d.date = date; d.ref = ref;
            ouvrirRemise(d);
        }
        // (T528) Un dépôt de Revenu Québec / de l'ARC non relié : la boîte « Confirmer la réception » du rapport
        // choisi dans la liste déroulante, avec la date et le montant du dépôt.
        function rtDepotRecu(btn, releveId, date, montant, recuTxt) {
            var sel = btn.parentNode.querySelector('select');
            var o = sel && sel.options[sel.selectedIndex];
            var d = null; try { d = JSON.parse(o && o.getAttribute('data-d') || 'null'); } catch (e) { }
            if (!d) { return; }
            d.releveId = releveId; d.date = date; d.montantRecu = montant;
            if (recuTxt && Math.abs(parseFloat(o.getAttribute('data-m')) - parseFloat(montant)) >= 0.005) { d.recuTxt = recuTxt; }
            ouvrirRemise(d);
        }
        // (T530) Étape 3 : le numéro de confirmation, avec « Marquer comme produite » (après confirmation) ou seul.
        function prConfirmation(produire, msg) {
            var v = (document.getElementById('prNoConf') || {}).value || '';
            var go = function () { document.getElementById('hfNoConfirmation').value = v.trim(); document.getElementById('btnConfirmation').click(); };
            if (!produire) { go(); return; }
            appConfirm(msg).then(function (ok) { if (ok) { go(); } });
        }
        function fermerRemise() { document.getElementById('rmVoile').hidden = true; }
        function confirmerRemise() {
            var dt = document.getElementById('rmDate').value;
            if (!dt) { document.getElementById('rmDate').focus(); return; }
            document.getElementById('hfRemiseDate').value = dt;
            document.getElementById('hfRemiseRef').value = document.getElementById('rmRef').value;
            document.getElementById('rmOk').disabled = true;
            document.getElementById('btnRemiseOk').click();
        }
        // Fenêtre de documentation
        // (T513) Copier un montant ou un numéro de la déclaration (le bouton dit « Copié » un instant).
        function dlCopier(b) {
            var v = b.getAttribute('data-v') || '';
            var fini = function () { var t = b.textContent; b.classList.add('ok'); b.textContent = b.getAttribute('data-ok') || t; setTimeout(function () { b.classList.remove('ok'); b.textContent = t; }, 1400); };
            if (navigator.clipboard && navigator.clipboard.writeText) { navigator.clipboard.writeText(v).then(fini, function () { dlCopierVieux(v); fini(); }); }
            else { dlCopierVieux(v); fini(); }
        }
        // (T514) Transmettre la déclaration (simulation), après confirmation.
        // Onglets de la fenêtre du rapport (l'onglet choisi est gardé dans hfOnglet)
        function rtOnglet(n) {
            var h = document.getElementById('hfOnglet');
            n = String(n || (h && h.value) || '1');
            if (!document.querySelector('.rt-panneau[data-o="' + n + '"]')) { n = '1'; }
            if (h) { h.value = n; }
            document.querySelectorAll('.rt-onglet').forEach(function (b) { b.classList.toggle('on', b.getAttribute('data-o') === n); b.setAttribute('aria-selected', b.getAttribute('data-o') === n); });
            document.querySelectorAll('.rt-panneau').forEach(function (p) { p.classList.toggle('on', p.getAttribute('data-o') === n); });
        }
        document.addEventListener('DOMContentLoaded', function () { rtOnglet(); });
        if (window.Sys && Sys.Application) { Sys.Application.add_load(function () { rtOnglet(); }); }
        function dlTransmettre(msg) {
            appConfirm(msg).then(function (ok) { if (ok) { var b = document.getElementById('btnTransmettre'); if (b) { b.click(); } } });
        }
        function dlReinit(msg) {
            appConfirm(msg).then(function (ok) { if (ok) { var b = document.getElementById('btnReinitTest'); if (b) { b.click(); } } });
        }
        function dlCopierVieux(v) {
            var t = document.createElement('textarea'); t.value = v; t.setAttribute('readonly', ''); t.style.position = 'fixed'; t.style.opacity = '0';
            document.body.appendChild(t); t.select(); try { document.execCommand('copy'); } catch (e) { } document.body.removeChild(t);
        }
        function taxDocOuvrir() { var v = document.getElementById('taxDoc'); if (v) { v.hidden = false; } }
        function taxDocFermer() { var v = document.getElementById('taxDoc'); if (v) { v.hidden = true; } }
        document.addEventListener('click', function (e) { if (e.target && e.target.id === 'taxDoc') { taxDocFermer(); } });
        document.addEventListener('keydown', function (e) {
            if (e.key === 'Escape') { taxDocFermer(); }
            var v = document.getElementById('rmVoile');
            if (e.key === 'Escape' && v && !v.hidden) { fermerRemise(); }
        });
    </script>

</asp:Content>
