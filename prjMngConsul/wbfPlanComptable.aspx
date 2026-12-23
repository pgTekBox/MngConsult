<%@ Page Title="" Language="vb" AutoEventWireup="false" MasterPageFile="~/Site.Master" CodeBehind="wbfPlanComptable.aspx.vb" Inherits="MngConsul.wbfPlanComptable" %>

<asp:Content ID="cTitle" ContentPlaceHolderID="TitleContent" runat="server">
    <%= L("pageTitle") %>
</asp:Content>

<asp:Content ID="cHead" ContentPlaceHolderID="HeadContent" runat="server">
    <link href='css/listvew.css?v=<%=DateTime.Now.Ticks %>' rel="stylesheet" />
    <script src="js/viewport.js"></script>
    <style>
    /* ── Ventes › Factures clients : la signature du gabarit « Portail du client ».
       Le titre pose sur le fond de la page (FondDePage), puis quatre indicateurs
       cliquables, la carte « recherche et filtres », et la carte de la liste. ── */
    .fc-tete { display: flex; flex-wrap: wrap; align-items: flex-end; gap: 12px; margin-bottom: 16px }
    .fc-tete .txt { flex: 1 1 260px }
    .fc-rubrique { font-size: 14px; font-weight: 800; color: #1B4F9C; text-transform: uppercase; letter-spacing: .06em }
    .fc-tete h1 { margin: 2px 0 0; font-size: 30px; font-weight: 800; line-height: 1.15; color: #0E1F3D }
    .fc-tete p { margin: 4px 0 0; font-size: 17px; color: #44536E }
    .fc-tete .btns { display: flex; flex-wrap: wrap; gap: 8px }
    .fc-btn, input.fc-btn { min-height: 44px; padding: 0 16px; border: 1px solid #AEBBCD; border-radius: 999px; background: #fff; color: #0E1F3D; font-weight: 700; font-size: 14px; font-family: inherit; cursor: pointer }
    .fc-btn:hover, input.fc-btn:hover { background: #F2F5F9 }
    .fc-btn.primaire, input.fc-btn.primaire { padding: 0 20px; border-color: #1B4F9C; background: #1B4F9C; color: #fff; font-weight: 800 }
    .fc-btn.primaire:hover, input.fc-btn.primaire:hover { background: #143A73 }

    .fc-kpis { display: grid; grid-template-columns: repeat(auto-fit, minmax(170px, 1fr)); gap: 12px; margin-bottom: 16px }
    .fc-kpi { padding: 14px 16px; border-radius: 22px; text-align: left; display: flex; flex-direction: column; gap: 2px; border: 2px solid transparent; background: #fff; color: #0E1F3D; cursor: pointer; font-family: inherit }
    .fc-kpi:hover { border-color: #D5DDE8 }
    .fc-kpi.on { border-color: #1B4F9C }
    .fc-kpi .lab { display: flex; align-items: center; gap: 8px; font-weight: 700; color: #44536E; font-size: 14px }
    .fc-kpi .lab i { width: 10px; height: 10px; border-radius: 50%; flex: none }
    .fc-kpi .val { font-size: 24px; font-weight: 800; line-height: 1.15 }
    .fc-kpi .sub { font-size: 14px; color: #44536E }

    .fc-filtres { padding: 16px 18px; border-radius: 24px; background: #fff; display: flex; flex-direction: column; gap: 10px; margin-bottom: 16px }
    .fc-recherche { display: flex; align-items: center; gap: 8px; min-height: 44px; padding: 0 6px 0 14px; border: 1px solid #AEBBCD; border-radius: 999px; background: #fff; width: 100%; max-width: 520px; box-sizing: border-box }
    .fc-recherche:focus-within { border-color: #1B4F9C; box-shadow: 0 0 0 4px rgba(27,79,156,.14) }
    .fc-recherche svg { flex: none }
    .fc-recherche input[type=text] { border: 0 !important; outline: none; flex: 1 1 auto; min-width: 0; background: transparent !important; color: #0E1F3D; font: inherit; font-size: 15px; padding: 0 !important; box-shadow: none !important; width: auto !important; border-radius: 0; max-width: none !important }
    .fc-recherche .btn-icon { width: 34px; height: 34px; border: 0; background-color: transparent !important; border-radius: 50% }
    .fc-recherche .btn-icon-search { margin-left: auto }
    .fc-recherche .btn-icon:hover { background-color: #F2F5F9 !important }
    .fc-groupes { display: flex; flex-wrap: wrap; gap: 10px 24px; align-items: flex-end }
    .fc-groupe { display: flex; flex-direction: column; gap: 6px; font-size: 13px; font-weight: 800; color: #5B6B86 }
    .fc-chips { display: flex; flex-wrap: wrap; gap: 6px }
    .fc-chip { display: inline-flex; align-items: center; gap: 6px; min-height: 36px; padding: 0 12px; border: 1px solid #AEBBCD; border-radius: 999px; background: #fff; color: #0E1F3D; font-weight: 700; font-size: 13px; font-family: inherit; cursor: pointer }
    .fc-chip i { width: 8px; height: 8px; border-radius: 50%; flex: none }
    .fc-chip b { font-weight: 700; color: #5B6B86 }
    .fc-chip:hover { background: #F2F5F9 }
    .fc-chip.on { background: #0E1F3D; border-color: #0E1F3D; color: #fff }
    .fc-chip.on b { color: #AEBBCD }

    /* La liste : une carte blanche ; en-tête gris-bleu sans fond, lignes à filet doux. */
    .fc-liste.full-grid { height: auto; min-height: 0 }
    .fc-liste .list-shell { height: auto; padding: 6px 12px 12px; border-radius: 24px; background: #fff }
    .fc-liste .list-shell > * { flex: none; display: block }
    .fc-liste .listview-list-body { overflow: visible }
    .fc-liste .listview-list-head, .fc-liste .listview-row {
        display: grid; grid-template-columns: 96px 118px minmax(0, 2fr) 120px 112px 104px 132px 210px;
        gap: 10px; align-items: center; padding: 10px 6px; box-sizing: border-box;
    }
    .fc-liste .listview-list-head { position: static; background: transparent; border: 0; font-size: 14px; font-weight: 800; color: #5B6B86; z-index: auto }
    .fc-liste .listview-row { border: 0; border-top: 1px solid #E3E9F1; background: #fff; font-size: 15px }
    .fc-liste .listview-row:hover { background: #FAFCFF }
    .fc-liste .sort-link, .fc-liste .sort-link:hover, .fc-liste .sort-link:visited { color: inherit; text-decoration: none; cursor: pointer; font-weight: inherit }
    .fc-liste .sort-link:hover { text-decoration: underline }
    .fc-liste .adroite { text-align: right }
    .fc-liste .c-num { white-space: nowrap }
    .fc-liste .lien { font-weight: 800 }
    .fc-liste .c-ech { display: flex; flex-direction: column; line-height: 1.3 }
    .fc-liste .c-ech b { font-weight: 700 }
    .fc-liste .c-ech span { font-size: 13px; color: #44536E }
    .fc-liste .c-client { min-width: 0 }
    .fc-liste .c-client > div:first-child { font-weight: 800 }
    .fc-liste .cust-email { font-size: 13px; color: #44536E; margin-top: 0 }
    .fc-pay { display: inline-block; padding: 3px 10px; border-radius: 999px; font-size: 13px; font-weight: 800; white-space: nowrap }
    .fc-liste .c-reste { text-align: right; font-weight: 800 }
    .fc-liste .c-reste.retard { color: #A3261C }
    .fc-liste .c-reste span { display: block; font-size: 12px; font-weight: 600; color: #44536E }
    .fc-liste .c-total { text-align: right; font-weight: 700 }
    .fc-etat { display: inline-flex; align-items: center; gap: 6px; font-size: 14px; font-weight: 700 }
    .fc-etat svg { flex: none }
    .fc-liste .listview-actions { display: flex; justify-content: flex-end; gap: 4px; flex-wrap: nowrap }
    .fc-liste .listview-actions .btn-icon { width: 40px; height: 40px; border: 0; border-radius: 10px; background-color: transparent !important; background-size: 22px 22px !important }
    .fc-liste .listview-actions .btn-icon:hover { background-color: #F2F5F9 !important }
    .fc-liste .listview-actions .btn-icon-invoice-send { background-size: 26px 26px !important }
    .fc-liste .empty-state { padding: 20px 6px; color: #44536E; font-weight: 700 }
    .fc-pied { padding: 12px 6px 0; color: #44536E; font-size: 14px }
    /* Les colonnes : numéro, nom, classe, type, sens, état, actions. */
    .fc-liste .listview-list { min-width: 820px }
    .fc-liste .listview-list-head, .fc-liste .listview-row { grid-template-columns: 96px minmax(0, 2fr) 120px 110px 110px 70px 100px }
    /* T472 : les groupes, comme dans l'ancien rapport — la classe (bandeau foncé) puis la sous-classe. */
    .pc-classe { display: grid; grid-template-columns: 1fr auto auto; gap: 12px; align-items: center; margin-top: 18px; padding: 10px 14px; background: linear-gradient(135deg, #1e293b, #334155); color: #fff; border-radius: 12px; font-weight: 800; font-size: 15px }
    .listview-list-body > .pc-classe:first-child { margin-top: 6px }
    .pc-classe .plage { font-family: Consolas, 'Courier New', monospace; font-size: 13px; font-weight: 600; opacity: .7; margin-left: 6px }
    .pc-classe .badge { padding: 2px 10px; border-radius: 6px; font-size: 12px; font-weight: 700 }
    .pc-classe .badge.bilan { background: rgba(37,99,235,.3); color: #bfdbfe }
    .pc-classe .badge.resultat { background: rgba(22,163,74,.3); color: #bbf7d0 }
    .pc-classe .nb { font-size: 13px; font-weight: 600; opacity: .8 }
    .pc-sc { display: grid; grid-template-columns: 96px 1fr auto; gap: 10px; align-items: center; margin-top: 6px; padding: 8px 6px 8px 12px; background: #F1F5F9; border-left: 3px solid #94A3B8; font-weight: 700; font-size: 14px; color: #334155 }
    .pc-sc .sc-code { font-family: Consolas, 'Courier New', monospace; font-size: 13px; color: #44536E }
    .pc-sc .sc-plage { font-family: Consolas, 'Courier New', monospace; font-size: 12px; color: #94A3B8 }
    .fc-liste .c-igrf { font-family: Consolas, 'Courier New', monospace; font-weight: 700; color: #0E1F3D }
    .fc-liste .c-igrf.propose { font-style: italic; font-weight: 400; color: #5B6B86 }
    .fc-liste .c-num { font-family: Consolas, 'Courier New', monospace; font-weight: 700; color: #0E1F3D }
    .fc-liste .c-nom { display: flex; flex-direction: column; min-width: 0 }
    .fc-liste .c-nom b { font-weight: 800; color: #0E1F3D }
    .fc-liste .c-nom span { font-size: 13px; color: #44536E; font-family: Consolas, 'Courier New', monospace }
    .fc-liste .c-classe { font-size: 14px; color: #44536E; min-width: 0 }
    .fc-etat .pt { width: 10px; height: 10px; border-radius: 50%; display: inline-block }
    .fc-filtres { flex-direction: row; flex-wrap: wrap; align-items: flex-end }
    .fc-filtres .fc-recherche { flex: 1 1 320px }
    .fc-pills { display: flex; flex-wrap: wrap; gap: 4px; padding: 4px; background: #E8EDF5; border-radius: 999px }
    .fc-pill, input.fc-pill { min-height: 36px; padding: 0 12px; border: 0; border-radius: 999px; font-weight: 700; font-size: 14px; font-family: inherit; background: transparent; color: #0E1F3D; cursor: pointer }
    .fc-pill:hover, input.fc-pill:hover { background: rgba(255,255,255,.6) }
    .fc-pill.on, input.fc-pill.on { background: #fff; box-shadow: 0 1px 2px rgba(14,31,61,.12) }
    </style>
</asp:Content>

<asp:Content ID="cMain" ContentPlaceHolderID="MainContent" runat="server">
    <telerik:RadAjaxLoadingPanel ID="RadAjaxLoadingPanel1" runat="server" Skin="Metro"></telerik:RadAjaxLoadingPanel>
    <telerik:RadWindowManager ID="rwmPlanComptable" runat="server" EnableShadow="true">
    </telerik:RadWindowManager>

    <telerik:RadAjaxPanel ID="RAP1" runat="server" LoadingPanelID="RadAjaxLoadingPanel1">

        <%-- Le titre pose sur le fond de la page, comme dans le gabarit : la rubrique,
             le titre, le sous-titre, et à droite le bouton d'ajout en pastille bleue. --%>
        <div class="fc-tete">
            <div class="txt">
                <div class="fc-rubrique"><asp:Literal ID="litRubrique" runat="server" /></div>
                <h1><asp:Literal ID="litPageTitle" runat="server" /></h1>
                <p><asp:Literal ID="litSousTitre" runat="server" /></p>
            </div>
            <div class="btns">
                <button type="button" class="fc-btn" onclick="imprimerPlan(); return false;"><asp:Literal ID="litBtnImprimer" runat="server" /></button>
                <asp:Button ID="btnAdd" runat="server"
                    CssClass="fc-btn primaire"
                    Text="+ Ajouter un compte"
                    CausesValidation="false"
                    OnClientClick="openRadWindow(0, 'rwCompte', 'wbfPlanComptableEdit.aspx', L_EDIT_COMPTE, L_ADD_COMPTE); return false;" />
            </div>
        </div>

        <%-- Les quatre indicateurs : comptes actifs, bilan et résultats (un clic pose le
             filtre, un second l'enlève), inactifs. --%>
        <div class="fc-kpis"><asp:Literal ID="litKpis" runat="server" /></div>

        <%-- Un indicateur cliqué : fcChip() pose « groupe|valeur » dans hfChip et clique
             le bouton caché, qui renvoie au serveur (btnChip_Click). --%>
        <asp:HiddenField ID="hfChip" runat="server" ClientIDMode="Static" />
        <asp:Button ID="btnChip" runat="server" ClientIDMode="Static" CausesValidation="false" Text="" style="display:none" />

        <section class="fc-filtres">
            <asp:Panel ID="pnlRecherche" runat="server" CssClass="fc-recherche" DefaultButton="btnSearch">
                <svg aria-hidden="true" width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="#44536E" stroke-width="2.2" stroke-linecap="round"><circle cx="11" cy="11" r="7"></circle><path d="M20 20l-4-4"></path></svg>
                <asp:TextBox ID="tbSearch" runat="server" CssClass="input txttbsearch" />
                <asp:Button ID="btnSearch" runat="server" CssClass="btn btn-icon btn-icon-search" Text="" />
                <asp:Button ID="btnClear" runat="server" CssClass="btn btn-icon btn-icon-clear" Text="" CausesValidation="false" />
            </asp:Panel>
            <%-- Les pastilles Tous / Bilan / Résultats (filtre côté serveur, s0048 @Filtre). --%>
            <div class="fc-groupe"><asp:Literal ID="litAfficher" runat="server" /><div class="fc-pills" role="group">
                <asp:Button ID="btnFilterAll" runat="server" CssClass="fc-pill on" Text="Tous" CausesValidation="false" />
                <asp:Button ID="btnFilterBilan" runat="server" CssClass="fc-pill" Text="Bilan" CausesValidation="false" />
                <asp:Button ID="btnFilterResultat" runat="server" CssClass="fc-pill" Text="Résultats" CausesValidation="false" />
            </div></div>
        </section>

        <div class="fc-liste full-grid">
            <div class="list-shell">

                <telerik:RadListView ID="rlvComptes" runat="server"
                    DataKeyNames="Id"
                    ItemPlaceholderID="itemPlaceholder"
                    RenderItemWrapper="false"
                    ClientIDMode="Static">

                    <LayoutTemplate>
                        <div class="listview-list">
                            <div class="listview-list-head">
                                <div><asp:Literal ID="litColNumero" runat="server" /></div>
                                <div><asp:Literal ID="litColNom" runat="server" /></div>
                                <div class="col-type"><asp:Literal ID="litColType" runat="server" /></div>
                                <div class="col-sens"><asp:Literal ID="litColSens" runat="server" /></div>
                                <div class="col-plage"><asp:Literal ID="litColActif" runat="server" /></div>
                                <div class="col-igrf"><asp:Literal ID="litColIgrf" runat="server" /></div>
                                <div class="adroite"><asp:Literal ID="litColAction" runat="server" /></div>
                            </div>

                            <div class="listview-list-body">
                                <asp:PlaceHolder ID="itemPlaceholder" runat="server"></asp:PlaceHolder>
                            </div>
                        </div>
                    </LayoutTemplate>

                    <ItemTemplate>
                        <%# EnteteGroupe(Container.DataItem) %>
                        <div class="listview-row">
                            <%-- Le numéro, le nom et le code de sous-classe, la classe, le type et le sens en
                                 pastilles, l'état, puis les actions. --%>
                            <div class="c-num"><%# Server.HtmlEncode(Convert.ToString(Eval("Numero"))) %></div>
                            <div class="c-nom"><%# NomCell(Eval("Nom"), Eval("ClasseCode")) %></div>
                            <div class="col-type"><%# TypePill(Eval("GroupeEtatFinancier")) %></div>
                            <div class="col-sens"><%# SensPill(Eval("Sens")) %></div>
                            <div class="col-plage"><%# ActifCell(Eval("Actif")) %></div>
                            <div class="col-igrf"><%# IgrfCell(Eval("CodeIGRF"), Eval("IGRFPropose")) %></div>

                            <div class="listview-actions">
                                <asp:Button ID="btnEdit" runat="server"
                                    CssClass="btn btn-icon btn-icon-edit"
                                    Text=""
                                    OnClientClick='<%# "openRadWindow(" & Eval("Id") & ", ""rwCompte"", ""wbfPlanComptableEdit.aspx"", L_EDIT_COMPTE, L_ADD_COMPTE); return false;" %>' />
                                <asp:Button ID="btnDelete" runat="server"
                                    CssClass="btn btn-icon btn-icon-delete"
                                    Text=""
                                    CommandName="DeleteCompte"
                                    CommandArgument='<%# Eval("Id") %>'
                                    ToolTip='<%# L("deleteTip") %>'
                                    OnClientClick='<%# ConfirmSuppression(Eval("Numero"), Eval("Nom")) %>' />
                            </div>
                        </div>
                    </ItemTemplate>

                    <EmptyDataTemplate>
                        <div class="listview-empty">
                            <asp:Literal ID="litEmpty" runat="server" />
                        </div>
                    </EmptyDataTemplate>
                </telerik:RadListView>

                <div class="fc-pied"><asp:Literal ID="litPied" runat="server" /></div>

            </div>
        </div>

        <%-- FAB mobile --%>
        <button id="fabAdd" runat="server" type="button" class="fab-add" onclick="openRadWindow(0, 'rwCompte', 'wbfPlanComptableEdit.aspx', L_EDIT_COMPTE, L_ADD_COMPTE); return false;" title="">+</button>

    </telerik:RadAjaxPanel>

    <telerik:RadWindow ID="rwCompte" runat="server"
        Modal="true"
        VisibleOnPageLoad="false"
        Behaviors="Close,Move,Resize"
        DestroyOnClose="false"
        ReloadOnShow="true"
        ClientIDMode="Static"
        Title="Ajouter / Modifier un compte"
        OnClientClose="rwCompte_OnClientClose">
    </telerik:RadWindow>

    <script src="js/RadWindows.js"></script>

    <%-- RadCodeBlock obligatoire : blocs de rendu serveur enfants directs de
         MainContent, que le RadAjaxPanel modifie au rendu. --%>
    <telerik:RadCodeBlock ID="rcbPlanJs" runat="server">
    <script type="text/javascript">
        // Un indicateur ou une puce de filtre : « groupe|valeur » dans le champ caché,
        // puis le bouton caché renvoie au serveur (btnChip_Click) par le RadAjaxPanel.
        function fcChip(g, v) {
            document.getElementById("hfChip").value = g + "|" + v;
            document.getElementById("btnChip").click();
        }

        var L_ADD_COMPTE = "<%= L("addCompteWin") %>";
        var L_EDIT_COMPTE = "<%= L("editCompteWin") %>";
        function rwCompte_OnClientClose(sender, args) {
            __doPostBack("rlvComptes", "Rebind");
        }

        // Bouton Imprimer : la liste telle qu'elle est affichée (pastille et recherche
        // comprises — rien n'est paginé), avec ses bandeaux de classe et de sous-classe.
        var LNG_PC_IMPR = {
            titre: <%= HttpUtility.JavaScriptStringEncode(L("pageTitleShort"), True) %>,
            compagnie: <%= HttpUtility.JavaScriptStringEncode(CompanyName, True) %>,
            numero: <%= HttpUtility.JavaScriptStringEncode(L("colNumero"), True) %>,
            nom: <%= HttpUtility.JavaScriptStringEncode(L("colNom"), True) %>,
            type: <%= HttpUtility.JavaScriptStringEncode(L("colType"), True) %>,
            sens: <%= HttpUtility.JavaScriptStringEncode(L("colSens"), True) %>,
            actif: <%= HttpUtility.JavaScriptStringEncode(L("colActif"), True) %>,
            afficher: <%= HttpUtility.JavaScriptStringEncode(L("afficher"), True) %>,
            recherche: <%= HttpUtility.JavaScriptStringEncode(L("imprRecherche"), True) %>,
            comptes: <%= HttpUtility.JavaScriptStringEncode(L("compteCount"), True) %>,
            imprimeLe: <%= HttpUtility.JavaScriptStringEncode(L("imprLe"), True) %>,
            vide: <%= HttpUtility.JavaScriptStringEncode(L("empty"), True) %>,
            bloque: <%= HttpUtility.JavaScriptStringEncode(L("imprBloque"), True) %>
        };
        function imprimerPlan() {
            function esc(s) { return String(s == null ? '' : s).replace(/[&<>"]/g, function (c) { return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]; }); }
            function txt(el, sel) { var e = sel ? el.querySelector(sel) : el; return e ? (e.textContent || '').replace(/\s+/g, ' ').trim() : ''; }
            var corps = document.querySelector('.listview-list-body');
            var n = 0, html = '';
            if (corps) {
                Array.prototype.forEach.call(corps.children, function (el) {
                    if (el.classList.contains('pc-classe')) {
                        var tete = el.firstElementChild, plage = tete ? tete.querySelector('.plage') : null;
                        var nomCl = tete ? (tete.firstChild && tete.firstChild.nodeType === 3 ? tete.firstChild.nodeValue.trim() : txt(tete)) : '';
                        html += '<tr class="cl"><td colspan="6">' + esc(nomCl) + (plage ? ' <span class="pl">' + esc(txt(plage)) + '</span>' : '') + '<span class="r">' + esc(txt(el, '.badge')) + '</span></td></tr>';
                    } else if (el.classList.contains('pc-sc')) {
                        html += '<tr class="sc"><td colspan="6"><strong>' + esc(txt(el, '.sc-code')) + '</strong> ' + esc(txt(el.children[1])) + '<span class="r">' + esc(txt(el, '.sc-plage')) + '</span></td></tr>';
                    } else if (el.classList.contains('listview-row')) {
                        n++;
                        var nom = el.querySelector('.c-nom b');
                        html += '<tr><td class="nw">' + esc(txt(el, '.c-num')) + '</td><td>' + esc(nom ? txt(nom) : txt(el, '.c-nom')) + '</td><td>' + esc(txt(el, '.col-type'))
                            + '</td><td>' + esc(txt(el, '.col-sens')) + '</td><td>' + esc(txt(el, '.col-plage')) + '</td><td>' + esc(txt(el, '.col-igrf').replace(/^—$/, '')) + '</td></tr>';
                    }
                });
            }
            if (!n) { showAppMessage(LNG_PC_IMPR.vide); return; }
            var w = window.open('', '_blank');
            if (!w) { showAppMessage(LNG_PC_IMPR.bloque); return; }
            var filtres = [];
            var pastille = document.querySelector('.fc-pills .fc-pill.on');
            if (pastille) { filtres.push(LNG_PC_IMPR.afficher + ' : ' + (pastille.value || txt(pastille))); }
            var rech = document.getElementById('<%= tbSearch.ClientID %>');
            if (rech && rech.value.trim()) { filtres.push(LNG_PC_IMPR.recherche + ' : « ' + rech.value.trim() + ' »'); }
            var page = '<!DOCTYPE html><html><head><meta charset="utf-8"><title>' + esc(LNG_PC_IMPR.titre) + '</title><style>'
                + 'body{font-family:Segoe UI,Arial,sans-serif;color:#0E1F3D;margin:24px;font-size:12px}'
                + 'h1{font-size:20px;margin:0 0 4px}.sous{color:#44536E;margin:0 0 14px}'
                + 'table{width:100%;border-collapse:collapse}th,td{padding:4px 6px;border-bottom:1px solid #E3E9F1;text-align:left;vertical-align:top}'
                + 'th{background:#F2F5F9;font-size:11px}thead{display:table-header-group}tr{page-break-inside:avoid}.nw{white-space:nowrap}'
                + 'tr.cl td{background:#0E1F3D;color:#fff;font-weight:800;padding:6px}tr.sc td{background:#EEF2F7;color:#44536E;font-size:11px}'
                + '.r{float:right;font-weight:600}.pl{font-weight:400;opacity:.8}.pied{margin-top:14px;color:#44536E;font-size:11px}'
                + '@media print{tr.cl td,tr.sc td,th{-webkit-print-color-adjust:exact;print-color-adjust:exact}}</style></head><body>'
                + '<h1>' + esc(LNG_PC_IMPR.titre) + (LNG_PC_IMPR.compagnie ? ' — ' + esc(LNG_PC_IMPR.compagnie) : '') + '</h1>'
                + '<p class="sous">' + esc(filtres.join(' · ')) + (filtres.length ? ' · ' : '') + n + ' ' + esc(LNG_PC_IMPR.comptes) + '</p>'
                + '<table><thead><tr><th>' + esc(LNG_PC_IMPR.numero) + '</th><th>' + esc(LNG_PC_IMPR.nom) + '</th><th>' + esc(LNG_PC_IMPR.type) + '</th><th>' + esc(LNG_PC_IMPR.sens)
                + '</th><th>' + esc(LNG_PC_IMPR.actif) + '</th><th>IGRF</th></tr></thead><tbody>' + html + '</tbody></table>'
                + '<p class="pied">' + esc(LNG_PC_IMPR.imprimeLe) + ' ' + esc(new Date().toLocaleString()) + '</p></body></html>';
            w.document.open(); w.document.write(page); w.document.close();
            w.focus();
            setTimeout(function () { w.print(); }, 300);
        }
    </script>
    </telerik:RadCodeBlock>
</asp:Content>
