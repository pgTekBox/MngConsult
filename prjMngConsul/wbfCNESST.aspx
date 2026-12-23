<%@ Page Title="" Language="vb" AutoEventWireup="false"
    MasterPageFile="~/Site.Master" CodeBehind="wbfCNESST.aspx.vb"
    Inherits="MngConsul.wbfCNESST" %>

<asp:Content ID="cTitle" ContentPlaceHolderID="TitleContent" runat="server"><asp:Literal ID="litTitre" runat="server" /></asp:Content>

<asp:Content ID="ContentMain" ContentPlaceHolderID="MainContent" runat="server">
    <link rel="stylesheet" href="css/remisesGouv.css?v=2026121712" />

    <div class="rg-page">
        <div class="rg-tete">
            <h1><asp:Literal ID="litH1" runat="server" /></h1>
            <p><asp:Literal ID="litSous" runat="server" /></p>
        </div>
        <asp:Literal ID="litStatut" runat="server" />
        <asp:Literal ID="litContenu" runat="server" />
    </div>
    <%-- (T519) Transmission de la Déclaration des salaires (simulation) et réinitialisation pour les tests --%>
    <asp:HiddenField ID="hfAnnee" runat="server" ClientIDMode="Static" />
    <asp:Button ID="btnTransmettreDsa" runat="server" ClientIDMode="Static" Style="display:none" CausesValidation="false" />
    <asp:Button ID="btnReinitDsa" runat="server" ClientIDMode="Static" Style="display:none" CausesValidation="false" />
    <%-- (T531) Déclaration produite dans Mon espace CNESST : numéro de confirmation --%>
    <asp:HiddenField ID="hfNoConfirmation" runat="server" ClientIDMode="Static" />
    <asp:Button ID="btnProduite" runat="server" ClientIDMode="Static" Style="display:none" CausesValidation="false" />
    <asp:Button ID="btnAnnulerProduite" runat="server" ClientIDMode="Static" Style="display:none" CausesValidation="false" />
    <%-- (T526) Réception d'un remboursement de la CNESST : la boîte, les champs cachés et les boutons --%>
    <div id="cnRbVoile" class="rm-voile" hidden>
        <div class="rm-boite" role="dialog" aria-modal="true" aria-labelledby="cnRbTitre">
            <div class="rm-tete"><span id="cnRbTitre"></span><button type="button" class="rm-x" onclick="cnRembFermer()" aria-label="Fermer">✕</button></div>
            <div class="rm-corps" id="cnRbCorps"></div>
            <div class="rm-pied">
                <button type="button" class="rm-b sec" id="cnRbAnnuler" onclick="cnRembFermer()"></button>
                <button type="button" class="rm-b" id="cnRbOk" onclick="cnRembConfirmer()"></button>
            </div>
        </div>
    </div>
    <asp:HiddenField ID="hfRbMontant" runat="server" ClientIDMode="Static" />
    <asp:HiddenField ID="hfRbDate" runat="server" ClientIDMode="Static" />
    <asp:HiddenField ID="hfRbRef" runat="server" ClientIDMode="Static" />
    <asp:HiddenField ID="hfRbReleve" runat="server" ClientIDMode="Static" />
    <asp:Button ID="btnRecevoirRemb" runat="server" ClientIDMode="Static" Style="display:none" CausesValidation="false" />
    <asp:Button ID="btnAnnulerRemb" runat="server" ClientIDMode="Static" Style="display:none" CausesValidation="false" />
    <script>
        // Onglets de la page (comme le rapport de taxe et les Remises DAS) ; l'onglet choisi est gardé
        // pour la session du navigateur, donc après un changement d'année ou une transmission.
        function cnOnglet(n) {
            try { n = String(n || sessionStorage.getItem('cnesstOnglet') || '1'); } catch (e) { n = String(n || '1'); }
            if (!document.querySelector('.rg-panneau.cn[data-o="' + n + '"]')) { n = '1'; }
            try { sessionStorage.setItem('cnesstOnglet', n); } catch (e) { }
            document.querySelectorAll('.rg-onglets.cn .rg-onglet').forEach(function (b) { b.classList.toggle('on', b.getAttribute('data-o') === n); });
            document.querySelectorAll('.rg-panneau.cn').forEach(function (p) { p.classList.toggle('on', p.getAttribute('data-o') === n); });
        }
        document.addEventListener('DOMContentLoaded', function () { cnOnglet(); });
        function cnCopier(b) {
            var v = b.getAttribute('data-v'), t = b.textContent;
            var fini = function () { b.textContent = b.getAttribute('data-ok') || t; setTimeout(function () { b.textContent = t; }, 1200); };
            if (navigator.clipboard && window.isSecureContext) { navigator.clipboard.writeText(v).then(fini, fini); return; }
            var a = document.createElement('textarea'); a.value = v; a.style.position = 'fixed'; a.style.opacity = '0'; document.body.appendChild(a); a.select();
            try { document.execCommand('copy'); } catch (e) { } document.body.removeChild(a); fini();
        }
        // (T519) Transmettre / réinitialiser (test) la Déclaration des salaires, après confirmation
        function dsaEnvoyer(annee, msg, bouton) {
            appConfirm(msg).then(function (ok) {
                if (!ok) { return; }
                document.getElementById('hfAnnee').value = annee;
                document.getElementById(bouton).click();
            });
        }
        // (T531) Étape 3 : le numéro de confirmation, avec « Marquer comme produite » (après confirmation) ou seul.
        function prConfirmation(annee, produire, msg) {
            var v = (document.getElementById('prNoConf') || {}).value || '';
            var go = function () {
                document.getElementById('hfAnnee').value = annee;
                document.getElementById('hfNoConfirmation').value = v.trim();
                document.getElementById('btnProduite').click();
            };
            if (!produire) { go(); return; }
            appConfirm(msg).then(function (ok) { if (ok) { go(); } });
        }
        function dsaReinit(annee, msg) { dsaEnvoyer(annee, msg, 'btnReinitDsa'); }
        // (T526) La boîte « Confirmer la réception du remboursement » : montant (celui de l'avis de cotisation),
        // date et référence ; d = { annee, montant, date, ref, releveId, txt } (txt : les libellés).
        function rbEsc(s) { return String(s == null ? '' : s).replace(/[&<>"']/g, function (c) { return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]; }); }
        function cnRemb(d) {
            var L = d.txt || {};
            var auj = new Date(); auj.setMinutes(auj.getMinutes() - auj.getTimezoneOffset());
            document.getElementById('hfAnnee').value = d.annee;
            document.getElementById('hfRbReleve').value = d.releveId || '';
            document.getElementById('cnRbTitre').textContent = L.titre || '';
            document.getElementById('cnRbCorps').innerHTML =
                '<p class="rm-intro">' + rbEsc(L.intro) + '</p><ul class="rm-li"><li>' + rbEsc(L.li1) + '</li><li>' + rbEsc(L.li2) + '</li></ul>' +
                '<div class="rm-champs"><label>' + rbEsc(L.montant) + '<input type="number" id="cnRbMontant" min="0.01" step="0.01" value="' + rbEsc(d.montant || '') + '"></label>' +
                '<label>' + rbEsc(L.date) + '<input type="date" id="cnRbDate" value="' + rbEsc(d.date || auj.toISOString().slice(0, 10)) + '"></label>' +
                '<label style="grid-column:1/-1">' + rbEsc(L.ref) + '<input type="text" id="cnRbRef" maxlength="200" value="' + rbEsc(d.ref || '') + '"></label></div>';
            document.getElementById('cnRbAnnuler').textContent = L.annuler || '';
            document.getElementById('cnRbOk').textContent = L.confirmer || '';
            document.getElementById('cnRbOk').disabled = false;
            document.getElementById('cnRbVoile').hidden = false;
            document.getElementById('cnRbMontant').focus();
        }
        function cnRembFermer() { document.getElementById('cnRbVoile').hidden = true; }
        function cnRembConfirmer() {
            var m = document.getElementById('cnRbMontant'), dt = document.getElementById('cnRbDate');
            if (!(parseFloat(m.value) > 0)) { m.focus(); return; }
            if (!dt.value) { dt.focus(); return; }
            document.getElementById('hfRbMontant').value = m.value;
            document.getElementById('hfRbDate').value = dt.value;
            document.getElementById('hfRbRef').value = document.getElementById('cnRbRef').value;
            document.getElementById('cnRbOk').disabled = true;
            document.getElementById('btnRecevoirRemb').click();
        }
        // (T529) Un dépôt de la CNESST à relier : la boîte de réception, pour l'année choisie dans la liste.
        function cnDepotRecu(btn, d) {
            var sel = btn.parentNode.querySelector('select');
            if (!sel || !sel.value || sel.options[sel.selectedIndex].disabled) { if (sel) { sel.focus(); } return; }
            d.annee = parseInt(sel.value, 10);
            cnRemb(d);
        }
        function cnRembAnnuler(annee, msg) { dsaEnvoyer(annee, msg, 'btnAnnulerRemb'); }
        document.addEventListener('keydown', function (e) { var v = document.getElementById('cnRbVoile'); if (e.key === 'Escape' && v && !v.hidden) { cnRembFermer(); } });
        // Fenêtre de documentation de la Déclaration des salaires
        // Bouton Imprimer : la page telle qu'elle est affichée, avec les onglets Détail de la cotisation,
        // Déclaration ligne par ligne et Détail des paies dépliés l'un sous l'autre ; « Comment payer »,
        // les boutons et les champs ne s'impriment pas. Les styles de l'écran sont repris.
        var CN_IMPR = {
            titre: <%= HttpUtility.JavaScriptStringEncode(L("titre"), True) %>,
            compagnie: <%= HttpUtility.JavaScriptStringEncode(CompanyName, True) %>,
            imprimeLe: <%= HttpUtility.JavaScriptStringEncode(L("imprLe"), True) %>,
            bloque: <%= HttpUtility.JavaScriptStringEncode(L("imprBloque"), True) %>
        };
        function cnImprimer() {
            var src = document.querySelector('.rg-page');
            if (!src) { return; }
            var c = src.cloneNode(true);
            Array.prototype.slice.call(c.querySelectorAll('.rg-tete, .rg-onglets, .rg-panneau[data-o="4"], button, input, select, textarea, script, .rg-barre-doc, #dsaDoc, .rg-reinit-zone, .rm-voile'))
                .forEach(function (e) { if (e.parentNode) { e.parentNode.removeChild(e); } });
            Array.prototype.slice.call(c.querySelectorAll('details')).forEach(function (d) { d.setAttribute('open', ''); });
            Array.prototype.slice.call(c.querySelectorAll('.rg-panneau')).forEach(function (p) { p.classList.add('on'); });
            var w = window.open('', '_blank');
            if (!w) { showAppMessage(CN_IMPR.bloque); return; }
            var styles = Array.prototype.map.call(document.querySelectorAll('link[rel="stylesheet"], style'), function (e) { return e.outerHTML; }).join('');
            var page = '<!DOCTYPE html><html><head><meta charset="utf-8"><base href="' + rbEsc(location.href) + '"><title>' + rbEsc(CN_IMPR.titre) + '</title>' + styles
                + '<style>body{background:#fff!important;margin:18px;font-family:Segoe UI,Arial,sans-serif;color:#0E1F3D}'
                + '.rg-panneau{display:block!important;margin-bottom:14px}.rg-page{max-width:none!important;padding:0!important}'
                + 'h1.cn-impr{font-size:20px;margin:0 0 14px}p.cn-impr-pied{margin-top:14px;color:#44536E;font-size:11px}'
                + '*{-webkit-print-color-adjust:exact;print-color-adjust:exact;box-shadow:none!important}</style></head><body>'
                + '<h1 class="cn-impr">' + rbEsc(CN_IMPR.titre) + (CN_IMPR.compagnie ? ' — ' + rbEsc(CN_IMPR.compagnie) : '') + '</h1>'
                + c.outerHTML
                + '<p class="cn-impr-pied">' + rbEsc(CN_IMPR.imprimeLe) + ' ' + rbEsc(new Date().toLocaleString()) + '</p></body></html>';
            w.document.open(); w.document.write(page); w.document.close();
            w.focus();
            setTimeout(function () { w.print(); }, 500);
        }
        function dsaDocOuvrir() { var v = document.getElementById('dsaDoc'); if (v) { v.hidden = false; } }
        function dsaDocFermer() { var v = document.getElementById('dsaDoc'); if (v) { v.hidden = true; } }
        document.addEventListener('keydown', function (e) { if (e.key === 'Escape') { dsaDocFermer(); } });
        document.addEventListener('click', function (e) { if (e.target && e.target.id === 'dsaDoc') { dsaDocFermer(); } });
    </script>
</asp:Content>
