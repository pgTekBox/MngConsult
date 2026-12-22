<%@ Page Language="VB" AutoEventWireup="false" MasterPageFile="~/Site.Master"
    CodeBehind="wbfTaxeCodes.aspx.vb" Inherits="MngConsul.wbfTaxeCodes" %>

<asp:Content ID="cTitle" ContentPlaceHolderID="TitleContent" runat="server">
    <asp:Literal ID="litTitrePage" runat="server" /> — 60Sec-AI
</asp:Content>

<asp:Content ID="cHead" ContentPlaceHolderID="HeadContent" runat="server">
<style>
    .tc-page { padding: 16px }
    .tc-head { display: flex; align-items: center; gap: 14px; margin-bottom: 6px }
    .tc-head .ico { width: 46px; height: 46px; border-radius: 13px; background: linear-gradient(135deg, rgba(37,99,235,.14), rgba(16,185,129,.10));
                    border: 1px solid #D5DDE8; display: flex; align-items: center; justify-content: center; font-size: 20px; font-weight: 800; color: #1B4F9C }
    .tc-head h1 { font-size: 21px; font-weight: 800; margin: 0; color: #0E1F3D }
    .tc-head .sub { font-size: 13px; color: #44536E; margin-top: 2px }
    .tc-lede { font-size: 13.5px; color: #44536E; margin: 0 0 14px; max-width: 980px; line-height: 1.6 }

    .tc-repere { display: flex; gap: 22px; flex-wrap: wrap; align-items: center; background: #fff; border: 1px solid #D5DDE8;
                 border-radius: 12px; padding: 12px 16px; margin-bottom: 14px }
    .tc-repere .l { font-size: 11px; text-transform: uppercase; letter-spacing: .3px; color: #44536E; font-weight: 700 }
    .tc-repere .v { font-size: 17px; font-weight: 800; color: #0E1F3D }
    .tc-repere .mi .v { color: #b45309 }
    .tc-repere .esp { flex: 1 }

    .tc-grille { display: grid; grid-template-columns: minmax(0, 0.85fr) minmax(0, 1.15fr); gap: 16px; align-items: start }

    table.tc { width: 100%; border-collapse: collapse; font-size: 13px; background: #fff; border: 1px solid #D5DDE8; border-radius: 12px; overflow: hidden }
    table.tc th { text-align: left; font-size: 11px; text-transform: uppercase; letter-spacing: .3px; color: #44536E; background: #f8fafc;
                  border-bottom: 1px solid #D5DDE8; padding: 8px 10px; font-weight: 700; white-space: nowrap }
    table.tc td { border-bottom: 1px solid #f1f5f9; padding: 8px 10px; color: #0E1F3D; vertical-align: top }
    table.tc td.n, table.tc th.n { text-align: right; white-space: nowrap; font-variant-numeric: tabular-nums }
    table.tc tr.choisi td { background: #EEF3FB }
    table.tc tr.inactif td { color: #8391A8 }
    table.tc a.code { color: #1B4F9C; font-weight: 700; text-decoration: none }
    table.tc a.code:hover { text-decoration: underline }
    table.tc .fil { display: block; color: #5B6B85; font-size: 12px; font-weight: 400 }

    .etiq { display: inline-block; font-size: 11px; font-weight: 700; padding: 2px 7px; border-radius: 6px; white-space: nowrap; margin: 0 3px 2px 0 }
    .etiq.ok { background: #d1fae5; color: #065f46 }
    .etiq.act { background: #fef3c7; color: #92400e }
    .etiq.gris { background: #f1f5f9; color: #44536E }
    .etiq.bleu { background: #e0e7ff; color: #3730a3 }

    .carte { background: #fff; border: 1px solid #D5DDE8; border-radius: 12px; padding: 14px 16px; margin-bottom: 14px }
    .carte h2 { font-size: 15px; font-weight: 800; margin: 0 0 4px; color: #0E1F3D }
    .carte h3 { font-size: 13.5px; font-weight: 800; margin: 0; color: #0E1F3D }
    .carte .aide { font-size: 12.5px; color: #44536E; margin: 0 0 10px; line-height: 1.55 }
    .compo { border: 1px solid #E3E9F2; border-radius: 10px; padding: 10px 12px; margin: 10px 0 }
    .compo .tete { display: flex; gap: 10px; align-items: center; flex-wrap: wrap; margin-bottom: 6px }
    .compo .tete .esp { flex: 1 }
    .compo .param { font-size: 12px; color: #44536E; margin-bottom: 8px }
    table.hist { width: 100%; border-collapse: collapse; font-size: 12.5px; margin-bottom: 8px }
    table.hist th { text-align: left; font-size: 10.5px; text-transform: uppercase; color: #5B6B85; border-bottom: 1px solid #E3E9F2; padding: 4px 6px }
    table.hist td { border-bottom: 1px solid #f1f5f9; padding: 5px 6px }
    table.hist td.n { text-align: right; font-weight: 700; font-variant-numeric: tabular-nums }
    table.hist tr.vig td { background: #F1FBF5 }

    .champs { display: flex; gap: 10px; flex-wrap: wrap; align-items: flex-end }
    .champ label { display: block; font-size: 10.5px; text-transform: uppercase; letter-spacing: .3px; color: #44536E; font-weight: 700; margin-bottom: 3px }
    .champ input[type=text], .champ input[type=date], .champ select { padding: 6px 8px; border: 1px solid #cbd5e1; border-radius: 8px; font-size: 13px; background: #fff }
    .champ input.pct { width: 80px; text-align: right }
    .champ input.cpt { width: 80px }
    .champ input.org { width: 70px }
    .champ input.nom { width: 240px }
    .champ.large { flex: 1 1 240px }
    .champ.large input { width: 100%; box-sizing: border-box }
    .champ input.note { width: 200px }
    .champ.coche { display: flex; align-items: center; gap: 6px; font-size: 13px; padding-bottom: 6px }

    .btn { display: inline-block; padding: 7px 13px; border-radius: 9px; border: 1px solid #cbd5e1; background: #fff; color: #0E1F3D;
           font-size: 13px; font-weight: 600; cursor: pointer; text-decoration: none }
    .btn:hover { background: #f8fafc }
    .btn.primaire { background: #1B4F9C; border-color: #1B4F9C; color: #fff }
    .btn.primaire:hover { background: #143A73 }
    .btn.danger { color: #b91c1c; border-color: #fecaca }
    .btn.petit { padding: 3px 9px; font-size: 12px; border-radius: 7px }

    .msg { border-radius: 10px; padding: 10px 14px; font-size: 13.5px; margin: 0 0 14px; line-height: 1.55 }
    .msg.ok { background: #ecfdf5; border: 1px solid #a7f3d0; color: #065f46 }
    .msg.err { background: #fef2f2; border: 1px solid #fecaca; color: #991b1b }
    .rien { border: 1px dashed #cbd5e1; border-radius: 12px; padding: 22px; text-align: center; color: #44536E; font-size: 13.5px; background: #fff; line-height: 1.7 }
    /* T560 : crayon / poubelle et fenêtre de modification */
    table.tc th.act, table.tc td.act { width: 64px; text-align: right; white-space: nowrap }
    .ico-btn { display: inline-flex; align-items: center; justify-content: center; width: 28px; height: 28px; border-radius: 8px; border: 1px solid transparent;
               background: transparent; color: #1B4F9C; cursor: pointer; padding: 0; vertical-align: middle }
    .ico-btn:hover { background: #EEF3FB; border-color: #D5DDE8 }
    .ico-btn.rouge { color: #b91c1c }
    .ico-btn.rouge:hover { background: #fef2f2; border-color: #fecaca }
    .ico-btn.vide { cursor: default }
    .ico-btn.vide:hover { background: transparent; border-color: transparent }
    .tete-code { display: flex; align-items: center; gap: 8px }
    .tete-code h2 { margin: 0 }
    .tete-code .esp { flex: 1 }
    .fil-code { margin-top: 4px }
    .tc-fond { display: none; position: fixed; inset: 0; background: rgba(14,31,61,.45); z-index: 5000; align-items: flex-start; justify-content: center; padding-top: 4vh }
    .tc-fond.ouvert { display: flex }
    .tc-fen { background: #f8fafc; border-radius: 14px; width: min(1000px, 95vw); max-height: 90vh; overflow-y: auto; box-shadow: 0 20px 50px rgba(14,31,61,.25); padding: 16px 18px }
    .tc-fen .carte { margin-bottom: 12px }
    .tc-aide { background: #EEF3FB; border: 1px solid #D5DDE8; border-radius: 12px; margin-bottom: 12px }
    .tc-aide summary { cursor: pointer; padding: 10px 14px; font-weight: 800; font-size: 13.5px; color: #1B4F9C; list-style: revert }
    .tc-aide-corps { padding: 0 16px 12px; font-size: 13px; color: #24324D; line-height: 1.6 }
    .tc-aide-corps h4 { font-size: 13px; font-weight: 800; color: #0E1F3D; margin: 12px 0 4px }
    .tc-aide-corps p { margin: 0 0 6px }
    .tc-aide-corps ul { margin: 0 0 6px; padding-left: 20px }
    .tc-aide-corps li { margin-bottom: 4px }
    .tc-fen .champs > .esp { flex: 1 }
    .tc-fen-tete { position: sticky; top: -16px; background: #f8fafc; z-index: 2; padding: 4px 0 8px }
    table.tc .desc-code { display: block; color: #44536E; font-size: 12px; margin: 1px 0 3px }
    .tc-fen-tete { display: flex; gap: 10px; align-items: center; justify-content: space-between; margin-bottom: 10px }
    .tc-fen-tete h2 { font-size: 16px; font-weight: 800; margin: 0; color: #0E1F3D }
    .tc-fen-pied { display: flex; justify-content: flex-end; gap: 8px; margin-top: 16px; border-top: 1px solid #f1f5f9; padding-top: 12px }
    .tc-fen .champ.large { flex: 1 1 100% }
</style>
</asp:Content>

<asp:Content ID="cMain" ContentPlaceHolderID="MainContent" runat="server">
<div class="tc-page">
    <div class="tc-head">
        <div class="ico" aria-hidden="true">%</div>
        <div>
            <h1><asp:Literal ID="litTitre" runat="server" /></h1>
            <div class="sub"><asp:Literal ID="litSous" runat="server" /></div>
        </div>
    </div>
    <p class="tc-lede"><asp:Literal ID="litLede" runat="server" /></p>

    <asp:Literal ID="litMsg" runat="server" />
    <asp:Literal ID="litContenu" runat="server" />
</div>
<script>
    // La fenêtre d'un code (ouverte par son nom, son crayon ou « + Nouveau code ») : rendue par le
    // serveur. Fermer = la cacher et retirer ?ouvrir / ?nouveau de l'adresse (un rechargement ne la rouvre pas).
    // Une boÃ®te de confirmation (appPopup.js) ou de message est ouverte : Ãchap la ferme elle, pas la fenÃªtre.
    function tcDialogueOuvert() {
        return ['mcConfOverlay', 'mcMsgOverlay'].some(function (id) { var o = document.getElementById(id); return o && getComputedStyle(o).display !== 'none'; });
    }
    function tcFermer() {
        var f = document.getElementById('tcFond');
        if (f) f.classList.remove('ouvert');
        var u = new URL(window.location.href);
        u.searchParams.delete('ouvrir'); u.searchParams.delete('nouveau');
        history.replaceState(null, '', u.pathname + u.search);
    }
    document.addEventListener('keydown', function (e) {
        var f = document.getElementById('tcFond');
        if (e.key === 'Escape' && f && f.classList.contains('ouvert') && !tcDialogueOuvert()) tcFermer();
    });
    document.addEventListener('DOMContentLoaded', function () {
        var f = document.getElementById('tcFond');
        if (!f) return;
        if (new URL(window.location.href).searchParams.get('nouveau') === '1') { var n = document.getElementById('tcNom'); if (n) n.focus(); }
        // Entrée dans un champ = le bouton de son bloc (enregistrer le code, la composante, ajouter le taux…),
        // jamais le premier bouton de la page.
        f.addEventListener('keydown', function (e) {
            if (e.key !== 'Enter' || e.target.tagName !== 'INPUT') return;
            e.preventDefault();
            var bloc = e.target.closest('[data-entree]');
            if (!bloc) return;
            var b = f.querySelector("button[name='act'][value='" + bloc.getAttribute('data-entree') + "']");
            if (b) b.click();
        });
    });
</script>
</asp:Content>
