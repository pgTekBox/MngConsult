<%@ Page Title="Soumissions" Language="vb" AutoEventWireup="false" MasterPageFile="~/Site.Master"
    MaintainScrollPositionOnPostback="true" CodeBehind="wbfSoumissions.aspx.vb" Inherits="MngConsul.wbfSoumissions" %>
<%@ Register Src="~/Controls/ucPagination.ascx" TagPrefix="pg" TagName="Pagination" %>
<%@ Register Src="~/Controls/PdfViewer.ascx" TagPrefix="uc1" TagName="PdfViewer" %>

<asp:Content ID="cTitle" ContentPlaceHolderID="TitleContent" runat="server">
    Soumissions — 60Sec-AI
</asp:Content>

<asp:Content ID="cHead" ContentPlaceHolderID="HeadContent" runat="server">
    <link href='css/listvew.css?v=<%=DateTime.Now.Ticks %>' rel="stylesheet" />
    <style>
    /* ── Revenus › Soumissions : même signature que Encaissements (gabarit « Portail du client »).
       Titre sur le fond de la page, quatre indicateurs, puis la carte « Vos soumissions » :
       puces de statut, recherche, une ligne par soumission qui se déplie sur ses lignes. ── */
    .fc-tete { display: flex; flex-wrap: wrap; align-items: flex-end; gap: 12px; margin-bottom: 16px }
    .fc-tete .txt { flex: 1 1 260px }
    .fc-rubrique { font-size: 14px; font-weight: 800; color: #1B4F9C; text-transform: uppercase; letter-spacing: .06em }
    .fc-tete h1 { margin: 2px 0 0; font-size: 30px; font-weight: 800; line-height: 1.15; color: #0E1F3D }
    .fc-tete p { margin: 4px 0 0; font-size: 17px; color: #44536E }
    .fc-btn, input.fc-btn { min-height: 44px; padding: 0 16px; border: 1px solid #AEBBCD; border-radius: 999px; background: #fff; color: #0E1F3D; font-weight: 700; font-size: 14px; font-family: inherit; cursor: pointer }
    .fc-btn.primaire, input.fc-btn.primaire { padding: 0 20px; border-color: #1B4F9C; background: #1B4F9C; color: #fff; font-weight: 800 }
    .fc-btn.primaire:hover, input.fc-btn.primaire:hover { background: #143A73 }

    .fc-kpis { display: grid; grid-template-columns: repeat(auto-fit, minmax(170px, 1fr)); gap: 12px; margin-bottom: 16px }
    .fc-kpi { padding: 14px 16px; border-radius: 22px; display: flex; flex-direction: column; gap: 2px; background: #fff; color: #0E1F3D }
    .fc-kpi .lab { font-weight: 700; color: #44536E; font-size: 14px }
    .fc-kpi .val { font-size: 24px; font-weight: 800; line-height: 1.15 }
    .fc-kpi .sub { font-size: 14px; color: #44536E }

    .sm-carte { padding: 16px 18px; border-radius: 24px; background: #fff; display: flex; flex-direction: column }
    .sm-carte h2 { margin: 0 0 6px; font-size: 19px; font-weight: 800; color: #0E1F3D }
    .sm-outils { display: flex; flex-wrap: wrap; align-items: center; gap: 10px; margin: 4px 0 8px }
    .fc-chips { display: flex; flex-wrap: wrap; gap: 6px }
    .fc-chip { display: inline-flex; align-items: center; gap: 6px; min-height: 36px; padding: 0 12px; border: 1px solid #AEBBCD; border-radius: 999px; background: #fff; color: #0E1F3D; font-weight: 700; font-size: 13px; font-family: inherit; cursor: pointer }
    .fc-chip b { font-weight: 700; color: #5B6B86 }
    .fc-chip:hover { background: #F2F5F9 }
    .fc-chip.on { background: #0E1F3D; border-color: #0E1F3D; color: #fff }
    .fc-chip.on b { color: #AEBBCD }
    .fc-recherche { flex: 1 1 260px; display: flex; align-items: center; gap: 8px; min-height: 44px; padding: 0 6px 0 14px; border: 1px solid #AEBBCD; border-radius: 999px; background: #fff; width: 100%; max-width: 520px; box-sizing: border-box }
    .fc-recherche:focus-within { border-color: #1B4F9C; box-shadow: 0 0 0 4px rgba(27,79,156,.14) }
    .fc-recherche svg { flex: none }
    .fc-recherche input[type=text] { border: 0 !important; outline: none; flex: 1 1 auto; min-width: 0; background: transparent !important; color: #0E1F3D; font: inherit; font-size: 15px; padding: 0 !important; box-shadow: none !important; width: auto !important; border-radius: 0; max-width: none !important }
    .fc-recherche .btn-icon { width: 34px; height: 34px; border: 0; background-color: transparent !important; border-radius: 50% }
    .fc-recherche .btn-icon-search { margin-left: auto }
    .fc-recherche .btn-icon:hover { background-color: #F2F5F9 !important }

    .sm-ligne { border-top: 1px solid #E3E9F1 }
    .sm-ligne > summary { list-style: none; display: flex; flex-wrap: wrap; align-items: center; gap: 6px 14px; padding: 12px 0; cursor: pointer }
    .sm-ligne > summary::-webkit-details-marker { display: none }
    .sm-ligne > summary:hover { background: #F7F9FC }
    .sm-chev { width: 18px; height: 18px; flex: none; color: #5B6B86; transition: transform .15s }
    .sm-ligne[open] .sm-chev { transform: rotate(90deg) }
    .sm-num { min-width: 70px; font-weight: 800; color: #1B4F9C; display: flex; flex-direction: column; align-items: flex-start }
    /* Symbole PDF sous le numéro (comme les factures clients) */
    .sm-pdf { display: block; margin: 5px 0 0; padding: 0; border: 0; background: none; cursor: pointer; line-height: 0 }
    .sm-pdf svg { display: block; transition: transform .12s }
    .sm-pdf:hover svg { transform: translateY(-1px) scale(1.08) }
    .sm-qui { flex: 1 1 220px; display: flex; flex-direction: column; min-width: 0 }
    .sm-qui b { font-weight: 800; color: #0E1F3D }
    .sm-qui span { font-size: 14px; color: #44536E; white-space: nowrap; overflow: hidden; text-overflow: ellipsis }
    .sm-dates { font-size: 14px; color: #44536E; flex: 0 1 230px }
    .sm-montant { min-width: 110px; text-align: right; font-weight: 800; color: #0E1F3D }
    .sm-statut { padding: 3px 10px; border-radius: 999px; font-size: 13px; font-weight: 800; white-space: nowrap; min-width: 84px; text-align: center }
    .sm-statut.OUVERTE { background: #E8EDF5; color: #143A73 }
    .sm-statut.EXPIREE { background: #FBF1DC; color: #7A5200 }
    .sm-statut.ACCEPTEE, .sm-statut.FACTUREE { background: #E3F3EA; color: #0F5A3A }
    .sm-statut.REFUSEE { background: #FDECEA; color: #A3261C }
    .sm-statut.ANNULEE { background: #F2F5F9; color: #5B6B86 }
    .sm-ligne.ANNULEE .sm-montant { text-decoration: line-through; color: #8A97AB }
    .sm-fact { display: inline-flex; align-items: center; min-height: 32px; padding: 0 12px; border: 1px solid #AEBBCD; border-radius: 999px; background: #fff; color: #0E1F3D; font: inherit; font-size: 13px; font-weight: 700; cursor: pointer }
    .sm-fact:hover { background: #F2F5F9 }

    .sm-detail { margin: 0 0 14px 32px; padding: 10px 14px; border-radius: 14px; background: #F7F9FC }
    .sm-detail table { width: 100%; border-collapse: collapse; font-size: 14px; color: #0E1F3D }
    .sm-detail th { text-align: left; font-size: 13px; color: #44536E; font-weight: 700; padding: 6px 8px; border-bottom: 1px solid #DCE3EC }
    .sm-detail td { padding: 8px; vertical-align: top; border-bottom: 1px solid #E8EDF3 }
    .sm-detail td.n, .sm-detail th.n { text-align: right; white-space: nowrap }
    .sm-detail .prod { font-weight: 700 }
    .sm-detail .desc { white-space: pre-line; color: #44536E }
    .sm-detail tfoot td { border: 0; padding: 4px 8px; font-weight: 700 }
    .sm-detail tfoot tr.tot td { font-weight: 800; font-size: 15px }
    .sm-origine { margin-top: 8px; font-size: 13px; color: #5B6B86 }

    .sm-vide { padding: 20px 6px; color: #44536E; font-weight: 700 }
    .fc-pied { padding: 12px 0 0; color: #44536E; font-size: 14px }
    </style>
</asp:Content>

<asp:Content ID="cMain" ContentPlaceHolderID="MainContent" runat="server">
    <telerik:RadAjaxLoadingPanel ID="RadAjaxLoadingPanel1" runat="server" Skin="Metro"></telerik:RadAjaxLoadingPanel>
    <%-- Le RadWindowManager reste HORS de la zone rechargée (même règle que les factures). --%>
    <telerik:RadWindowManager ID="rwmSoumissions" runat="server" EnableShadow="true"></telerik:RadWindowManager>
    <uc1:PdfViewer runat="server" ID="PdfViewer" />
    <telerik:RadAjaxManager ID="Ram1" runat="server">
        <AjaxSettings>
            <telerik:AjaxSetting AjaxControlID="Ram1">
                <UpdatedControls>
                    <telerik:AjaxUpdatedControl ControlID="pnlPage" LoadingPanelID="RadAjaxLoadingPanel1" />
                </UpdatedControls>
            </telerik:AjaxSetting>
            <telerik:AjaxSetting AjaxControlID="pgListe">
                <UpdatedControls>
                    <telerik:AjaxUpdatedControl ControlID="pnlPage" LoadingPanelID="RadAjaxLoadingPanel1" />
                </UpdatedControls>
            </telerik:AjaxSetting>
            <telerik:AjaxSetting AjaxControlID="btnSearch">
                <UpdatedControls>
                    <telerik:AjaxUpdatedControl ControlID="pnlPage" LoadingPanelID="RadAjaxLoadingPanel1" />
                </UpdatedControls>
            </telerik:AjaxSetting>
            <telerik:AjaxSetting AjaxControlID="btnClear">
                <UpdatedControls>
                    <telerik:AjaxUpdatedControl ControlID="pnlPage" LoadingPanelID="RadAjaxLoadingPanel1" />
                </UpdatedControls>
            </telerik:AjaxSetting>
        </AjaxSettings>
    </telerik:RadAjaxManager>

    <asp:Panel ID="pnlPage" runat="server">

        <div class="fc-tete">
            <div class="txt">
                <div class="fc-rubrique"><asp:Literal ID="litRubrique" runat="server" /></div>
                <h1><asp:Literal ID="litTitre" runat="server" /></h1>
                <p><asp:Literal ID="litSousTitre" runat="server" /></p>
            </div>
            <asp:Button ID="btnNouveau" runat="server" CssClass="fc-btn primaire" CausesValidation="false"
                OnClientClick="ouvrirSoumission(null, 0); return false;" />
        </div>

        <%-- Les indicateurs : ouvertes, expirées, facturées, taux de conversion. --%>
        <div class="fc-kpis"><asp:Literal ID="litKpis" runat="server" /></div>

        <section class="sm-carte">
            <h2><asp:Literal ID="litTitreListe" runat="server" /></h2>
            <div class="sm-outils">
                <div class="fc-chips"><asp:Literal ID="litChips" runat="server" /></div>
                <asp:Panel ID="pnlRecherche" runat="server" CssClass="fc-recherche" DefaultButton="btnSearch">
                    <svg aria-hidden="true" width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="#44536E" stroke-width="2.2" stroke-linecap="round"><circle cx="11" cy="11" r="7"></circle><path d="M20 20l-4-4"></path></svg>
                    <asp:TextBox ID="tbSearch" runat="server" CssClass="input txttbsearch" />
                    <asp:Button ID="btnSearch" runat="server" CssClass="btn btn-icon btn-icon-search" Text="" />
                    <asp:Button ID="btnClear" runat="server" CssClass="btn btn-icon btn-icon-clear" Text="" CausesValidation="false" />
                </asp:Panel>
            </div>
            <asp:Literal ID="litLignes" runat="server" />
            <pg:Pagination ID="pgListe" runat="server" Cle="SOUMISSIONS_TAILLE_PAGE" />
        </section>

    </asp:Panel>

    <%-- La fiche d'une soumission (création, modification, statut, conversion en facture). --%>
    <telerik:RadWindow ID="rwSoumission" runat="server"
        Modal="true"
        VisibleOnPageLoad="false"
        Behaviors="Close,Move,Resize"
        DestroyOnClose="false"
        OnClientClose="rwSoumission_OnClose"
        ClientIDMode="Static">
    </telerik:RadWindow>

    <%-- La facture tirée d'une soumission s'ouvre dans la fiche facture habituelle. --%>
    <telerik:RadWindow ID="rwFacture" runat="server"
        Modal="true"
        VisibleOnPageLoad="false"
        Behaviors="Close,Move,Resize"
        DestroyOnClose="false"
        OnClientClose="rwFacture_OnClose"
        ClientIDMode="Static">
    </telerik:RadWindow>

    <telerik:RadCodeBlock ID="rcbLang" runat="server">
        <script type="text/javascript">
            // L id client réel du gestionnaire Ajax (un ClientIDMode="Static" ferait un envoi complet).
            var RAM_ID = "<%= Ram1.ClientID %>";
            var L_SOUMISSION = "<%= L("winSoumission") %>";
            var L_NOUVELLE = "<%= L("winNouvelle") %>";
        </script>
    </telerik:RadCodeBlock>

    <script type="text/javascript">
        // Une puce de statut : le serveur recharge la liste filtrée.
        function choisirStatut(statut) {
            var am = $find(RAM_ID);
            if (am) { am.ajaxRequest("statut:" + statut); }
        }
        // La facture tirée de la soumission, dans la fiche facture.
        function ouvrirPdf(ev, id, titre) {
            if (ev) { ev.preventDefault(); ev.stopPropagation(); }
            openPdfOverlay('ModelePdf.ashx?soumission=' + id, titre);
        }
        function ouvrirFacture(ev, id, titre) {
            if (ev) { ev.preventDefault(); ev.stopPropagation(); }
            var w = $find("rwFacture");
            if (!w) { return; }
            w.set_title(titre);
            w.set_width(Math.min(window.innerWidth - 20, 1200));
            w.set_height(Math.min(window.innerHeight - 20, 860));
            w.setUrl("wbfInvoiceEdit.aspx?Id=" + id);
            w.show();
            w.center();
        }
        function rwFacture_OnClose(sender, args) {
            sender.setUrl("about:blank");
        }
        // La fiche d'une soumission (0 = nouvelle).
        function ouvrirSoumission(ev, id, numero) {
            if (ev) { ev.preventDefault(); ev.stopPropagation(); }
            var w = $find("rwSoumission");
            if (!w) { return; }
            w.set_title(id ? L_SOUMISSION + " " + (numero || "") : L_NOUVELLE);
            w.set_width(Math.min(window.innerWidth - 20, 1100));
            w.set_height(Math.min(window.innerHeight - 20, 860));
            w.setUrl("wbfSoumissionEdit.aspx?Id=" + id);
            w.show();
            w.center();
        }
        // À la fermeture : la liste se recharge ; après une conversion, la facture créée s'ouvre.
        function rwSoumission_OnClose(sender, args) {
            sender.setUrl("about:blank");
            var arg = args.get_argument();
            var am = $find(RAM_ID);
            if (am) { am.ajaxRequest("refresh"); }
            if (arg && arg.facture) { setTimeout(function () { ouvrirFacture(null, arg.facture, arg.titre); }, 50); }
        }
    </script>
</asp:Content>
