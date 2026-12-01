<%@ Page Title="Inviter un client" Language="vb" AutoEventWireup="false" MasterPageFile="~/Site.Master"
    CodeBehind="wbfCabInviterClient.aspx.vb" Inherits="MngConsul.wbfCabInviterClient" %>

<asp:Content ID="cTitle" ContentPlaceHolderID="TitleContent" runat="server">
    <asp:Literal ID="litTitre" runat="server" />
</asp:Content>

<asp:Content ID="cHead" ContentPlaceHolderID="HeadContent" runat="server">
<style>
    /* « Inviter un client » (T426) — confiné sous #insc */
    #insc { color: #0E1F3D; max-width: 1080px }
    #insc .boite { background: #fff; border-radius: 24px; padding: 24px 28px; margin-bottom: 16px }
    #insc h1 { font-size: 26px; font-weight: 800; margin: 0 }
    #insc h2 { font-size: 17px; font-weight: 800; margin: 22px 0 10px }
    #insc .boite > h2:first-child { margin-top: 0 }
    #insc .sous { color: #44536E; margin: 6px 0 0; font-size: 15.5px }
    #insc .grille { display: grid; grid-template-columns: 1fr 1fr; gap: 14px }
    #insc .champ label { display: block; font-weight: 700; font-size: 13px; margin-bottom: 5px }
    #insc .champ input { width: 100%; height: 44px; padding: 0 12px; border: 1px solid #D5DDE8; border-radius: 12px; font: inherit; box-sizing: border-box; color: #0E1F3D; background: #fff }
    #insc .plans { display: grid; grid-template-columns: repeat(auto-fit, minmax(220px, 1fr)); gap: 12px }
    #insc .plan { display: block; position: relative; border: 2px solid #E3E9F1; border-radius: 18px; padding: 16px 16px 16px 46px; cursor: pointer }
    #insc .plan input { position: absolute; left: 16px; top: 18px; width: 18px; height: 18px; accent-color: #1B4F9C }
    #insc .plan:has(input:checked) { border-color: #1B4F9C; background: #F2F6FC }
    #insc .plan b { display: block; font-size: 16px }
    #insc .plan .prix { font-weight: 800; color: #143A73; margin-top: 4px }
    #insc .plan small { display: block; color: #44536E; margin-top: 4px; line-height: 1.35 }
    #insc .pied { display: flex; align-items: center; gap: 16px; margin-top: 22px; flex-wrap: wrap }
    #insc .pied span { color: #44536E; font-size: 14px; flex: 1; min-width: 260px }
    #insc .btn { min-height: 44px; padding: 0 20px; border: 0; border-radius: 999px; background: #1B4F9C; color: #fff; font: inherit; font-weight: 800; cursor: pointer }
    #insc .btn:hover { background: #143A73 }
    #insc .btn.sec { background: #E3EBF7; color: #143A73; min-height: 38px }
    #insc .msg { padding: 12px 16px; border-radius: 14px; font-weight: 700; margin-bottom: 16px }
    #insc .msg.ok { background: #E3F3EA; color: #0F5A3A }
    #insc .msg.err { background: #FDECEA; color: #A3261C }
    #insc .ligne { display: grid; grid-template-columns: minmax(0, 1fr) auto auto; gap: 14px; align-items: center; padding: 12px 0; border-top: 1px solid #E3E9F1 }
    #insc .ligne small { display: block; color: #44536E }
    #insc .tag { border-radius: 999px; padding: 4px 11px; font-size: 12.5px; font-weight: 800; white-space: nowrap }
    #insc .tag.attente { background: #FFF4DF; color: #8A4B00 }
    #insc .tag.invite { background: #E3EBF7; color: #143A73 }
    #insc .tag.expire { background: #FDECEA; color: #A3261C }
    #insc .tag.actif { background: #E3F3EA; color: #0F5A3A }
</style>
</asp:Content>

<asp:Content ID="cMain" ContentPlaceHolderID="MainContent" runat="server">
<div id="insc">
    <asp:Literal ID="litMsg" runat="server" EnableViewState="false" />
    <asp:Panel ID="pnlForm" runat="server" CssClass="boite" DefaultButton="btnInviter">
        <h1><asp:Literal ID="litH1" runat="server" /></h1>
        <p class="sous"><asp:Literal ID="litSous" runat="server" /></p>
        <div class="champ" style="max-width:520px;margin-top:20px"><label for="txtEmail"><asp:Literal ID="litEmail" runat="server" /></label><asp:TextBox ID="txtEmail" runat="server" ClientIDMode="Static" MaxLength="200" autocomplete="off" /></div>
        <div class="pied">
            <span><asp:Literal ID="litNote" runat="server" /></span>
            <asp:Button ID="btnInviter" runat="server" CssClass="btn" CausesValidation="false" />
        </div>
    </asp:Panel>

    <asp:Panel ID="pnlListe" runat="server" CssClass="boite" Visible="false">
        <h2><asp:Literal ID="litHListe" runat="server" /></h2>
        <asp:Repeater ID="rptListe" runat="server">
            <ItemTemplate>
                <div class="ligne">
                    <div><b><%# Enc(Eval("Email")) %></b><small><%# Detail(Eval("Entreprise"), Eval("EnvoyeUtc")) %></small></div>
                    <%# Etat(Eval("Statut"), Eval("Expiree")) %>
                    <div>
                        <asp:HiddenField ID="hfEmail" runat="server" Value='<%# Eval("Email") %>' />
                        <asp:Button ID="btnRenvoyer" runat="server" CssClass="btn sec" CausesValidation="false" CommandName="Renvoyer" CommandArgument='<%# Eval("Id") %>'
                            Text='<%# T("Renvoyer", "Resend", "Reenviar") %>' Visible='<%# Eval("Statut").ToString() = "envoyee" %>' />
                        <asp:Button ID="btnAnnuler" runat="server" CssClass="btn sec" CausesValidation="false" CommandName="Annuler" CommandArgument='<%# Eval("Id") %>'
                            Text='<%# T("Annuler", "Cancel", "Anular") %>' Visible='<%# Eval("Statut").ToString() = "envoyee" %>' />
                    </div>
                </div>
            </ItemTemplate>
        </asp:Repeater>
    </asp:Panel>
</div>
</asp:Content>
