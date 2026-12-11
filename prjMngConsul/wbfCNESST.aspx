<%@ Page Title="" Language="vb" AutoEventWireup="false"
    MasterPageFile="~/Site.Master" CodeBehind="wbfCNESST.aspx.vb"
    Inherits="MngConsul.wbfCNESST" %>

<asp:Content ID="cTitle" ContentPlaceHolderID="TitleContent" runat="server"><asp:Literal ID="litTitre" runat="server" /></asp:Content>

<asp:Content ID="ContentMain" ContentPlaceHolderID="MainContent" runat="server">
    <link rel="stylesheet" href="css/remisesGouv.css?v=2026121101" />

    <div class="rg-page">
        <div class="rg-tete">
            <h1><asp:Literal ID="litH1" runat="server" /></h1>
            <p><asp:Literal ID="litSous" runat="server" /></p>
        </div>
        <asp:Literal ID="litContenu" runat="server" />
    </div>
</asp:Content>
