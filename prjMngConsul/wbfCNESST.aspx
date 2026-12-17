<%@ Page Title="" Language="vb" AutoEventWireup="false"
    MasterPageFile="~/Site.Master" CodeBehind="wbfCNESST.aspx.vb"
    Inherits="MngConsul.wbfCNESST" %>

<asp:Content ID="cTitle" ContentPlaceHolderID="TitleContent" runat="server"><asp:Literal ID="litTitre" runat="server" /></asp:Content>

<asp:Content ID="ContentMain" ContentPlaceHolderID="MainContent" runat="server">
    <link rel="stylesheet" href="css/remisesGouv.css?v=2026121702" />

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
