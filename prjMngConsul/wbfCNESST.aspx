<%@ Page Title="" Language="vb" AutoEventWireup="false"
    MasterPageFile="~/Site.Master" CodeBehind="wbfCNESST.aspx.vb"
    Inherits="MngConsul.wbfCNESST" %>

<asp:Content ID="cTitle" ContentPlaceHolderID="TitleContent" runat="server"><asp:Literal ID="litTitre" runat="server" /></asp:Content>

<asp:Content ID="ContentMain" ContentPlaceHolderID="MainContent" runat="server">
    <link rel="stylesheet" href="css/remisesGouv.css?v=2026121707" />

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
        function dsaTransmettre(annee, msg) { dsaEnvoyer(annee, msg, 'btnTransmettreDsa'); }
        function dsaReinit(annee, msg) { dsaEnvoyer(annee, msg, 'btnReinitDsa'); }
        // Fenêtre de documentation de la Déclaration des salaires
        function dsaDocOuvrir() { var v = document.getElementById('dsaDoc'); if (v) { v.hidden = false; } }
        function dsaDocFermer() { var v = document.getElementById('dsaDoc'); if (v) { v.hidden = true; } }
        document.addEventListener('keydown', function (e) { if (e.key === 'Escape') { dsaDocFermer(); } });
        document.addEventListener('click', function (e) { if (e.target && e.target.id === 'dsaDoc') { dsaDocFermer(); } });
    </script>
</asp:Content>
