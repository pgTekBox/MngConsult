<%@ Page Title="" Language="vb" AutoEventWireup="false"
    MasterPageFile="~/Site.Master" CodeBehind="wbfCNESST.aspx.vb"
    Inherits="MngConsul.wbfCNESST" %>

<asp:Content ID="cTitle" ContentPlaceHolderID="TitleContent" runat="server"><asp:Literal ID="litTitre" runat="server" /></asp:Content>

<asp:Content ID="ContentMain" ContentPlaceHolderID="MainContent" runat="server">
    <link rel="stylesheet" href="css/remisesGouv.css?v=2026121104" />

    <div class="rg-page">
        <div class="rg-tete">
            <h1><asp:Literal ID="litH1" runat="server" /></h1>
            <p><asp:Literal ID="litSous" runat="server" /></p>
        </div>
        <asp:Literal ID="litContenu" runat="server" />
    </div>
    <script>
        // Fenêtre de documentation de la Déclaration des salaires
        function dsaDocOuvrir() { var v = document.getElementById('dsaDoc'); if (v) { v.hidden = false; } }
        function dsaDocFermer() { var v = document.getElementById('dsaDoc'); if (v) { v.hidden = true; } }
        document.addEventListener('keydown', function (e) { if (e.key === 'Escape') { dsaDocFermer(); } });
        document.addEventListener('click', function (e) { if (e.target && e.target.id === 'dsaDoc') { dsaDocFermer(); } });
    </script>
</asp:Content>
