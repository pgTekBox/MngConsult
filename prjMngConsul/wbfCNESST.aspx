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
        function dsaTransmettre(annee, msg) { dsaEnvoyer(annee, msg, 'btnTransmettreDsa'); }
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
        function dsaDocOuvrir() { var v = document.getElementById('dsaDoc'); if (v) { v.hidden = false; } }
        function dsaDocFermer() { var v = document.getElementById('dsaDoc'); if (v) { v.hidden = true; } }
        document.addEventListener('keydown', function (e) { if (e.key === 'Escape') { dsaDocFermer(); } });
        document.addEventListener('click', function (e) { if (e.target && e.target.id === 'dsaDoc') { dsaDocFermer(); } });
    </script>
</asp:Content>
