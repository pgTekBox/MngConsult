<%@ Page Title="" Language="vb" AutoEventWireup="false"
    MasterPageFile="~/Site.Master" CodeBehind="wbfRapportTaxe.aspx.vb"
    Inherits="MngConsul.wbfRapportTaxe" %>

<%@ Register Assembly="Telerik.Web.UI" Namespace="Telerik.Web.UI" TagPrefix="telerik" %>

<asp:Content ID="cTitle" ContentPlaceHolderID="TitleContent" runat="server"><%= L("pageTitle") %></asp:Content>

<asp:Content ID="ContentMain" ContentPlaceHolderID="MainContent" runat="server">

    <style>
        .tax-page { max-width: 1100px; margin: 0 auto; padding: 12px; }
        .tax-page h2 { color: #0E1F3D; margin: 0 0 8px 0; }
        .tax-page .subtitle { color: #44536E; font-size: 13px; margin-bottom: 16px; }

        .tax-card {
            background: #fff;
            border: 1px solid #D5DDE8;
            border-radius: 8px;
            padding: 16px 20px;
            margin-bottom: 16px;
        }
        .tax-card h3 { margin: 0 0 12px 0; font-size: 16px; color: #0E1F3D; }

        /* (T493) Liste des rapports de taxes : un clic affiche le rapport et son détail */
        .rt-liste { width: 100%; border-collapse: collapse; font-size: 13.5px; }
        .rt-liste th { text-align: left; font-size: 11px; text-transform: uppercase; letter-spacing: .3px; color: #44536E;
                       border-bottom: 1px solid #D5DDE8; padding: 7px 8px; font-weight: 700; }
        .rt-liste th.num, .rt-liste td.num { text-align: right; font-variant-numeric: tabular-nums; white-space: nowrap; }
        .rt-liste td { border-bottom: 1px solid #EEF2F7; padding: 7px 8px; }
        .rt-liste tbody tr { cursor: pointer; }
        .rt-liste tbody tr:hover td { background: #F4F7FB; }
        .rt-liste tr.choisi td { background: #E8F0FC; font-weight: 600; }
        .rt-liste tr.choisi td:first-child { box-shadow: inset 3px 0 0 #1B4F9C; }
        .rt-liste tr.avenir td { color: #8A97AD; }
        .rt-liste .retard { color: #B42318; font-weight: 700; }
        .rt-liste .neg { color: #0F7A3A; }
        .rt-liste button.rt-lien { all: unset; color: #143A73; font-weight: 700; cursor: pointer; }
        .rt-liste button.rt-lien:hover { text-decoration: underline; }
        .rt-note { font-size: 12px; color: #5B6B86; margin: 8px 0 0; }
        .rt-liste td.act { white-space: nowrap; text-align: right; }
        .rt-btn { font: inherit; font-size: 12px; font-weight: 700; border-radius: 999px; padding: 4px 12px; cursor: pointer;
                  background: #1B4F9C; color: #fff; border: 1px solid #1B4F9C; }
        .rt-btn:hover { background: #143A73; }
        .rt-btn.annul { background: #fff; color: #B42318; border-color: #F1B8B2; }
        .rt-btn.annul:hover { background: #FDECEA; }
        .rt-vide { font-size: 13px; color: #5B6B86; }

        .tax-toolbar {
            display: flex; gap: 12px; align-items: center; flex-wrap: wrap;
        }

        /* Cartes TPS / TVQ */
        .tax-grid {
            display: grid;
            grid-template-columns: 1fr 1fr;
            gap: 16px;
            margin-bottom: 16px;
        }
        .tax-block {
            background: #f8fafc;
            border: 1px solid #D5DDE8;
            border-radius: 8px;
            padding: 14px 16px;
        }
        .tax-block h4 {
            margin: 0 0 10px 0; font-size: 14px; color: #44536E;
            border-bottom: 1px solid #D5DDE8; padding-bottom: 6px;
            text-transform: uppercase; letter-spacing: 0.5px;
        }
        .tax-line {
            display: flex; justify-content: space-between; padding: 4px 0;
            font-size: 14px; color: #0E1F3D;
        }
        .tax-line .lbl { color: #44536E; }
        .tax-line .val { font-weight: 500; font-variant-numeric: tabular-nums; }
        .tax-line.minus .val { color: #dc2626; }
        .tax-line.total {
            border-top: 1px solid #cbd5e1; padding-top: 8px; margin-top: 4px;
            font-weight: 600; font-size: 15px;
        }
        .tax-line.total .val { color: #0E1F3D; }

        /* Total à remettre */
        .total-remise {
            background: #fef3c7; border: 1px solid #fbbf24;
            border-radius: 8px; padding: 16px 20px;
            display: flex; justify-content: space-between; align-items: center;
            margin-bottom: 16px;
        }
        .total-remise .lbl { font-size: 15px; color: #92400e; font-weight: 600; }
        .total-remise .val {
            font-size: 22px; font-weight: 700; color: #92400e;
            font-variant-numeric: tabular-nums;
        }

        /* Pill statut */
        .status-pill {
            display: inline-block; padding: 4px 12px; border-radius: 999px;
            font-size: 12px; font-weight: 600; margin-left: 8px;
            vertical-align: middle;
        }
        .status-pill.brouillon { background: #e0e7ff; color: #3730a3; }
        .status-pill.finalise  { background: #D5DDE8; color: #143A73; }
        .status-pill.paye      { background: #dcfce7; color: #166534; }

        /* Tableau de détail */
        .detail-table { width: 100%; border-collapse: collapse; font-size: 13px; }
        .detail-table th, .detail-table td {
            padding: 6px 10px; border-bottom: 1px solid #D5DDE8; text-align: left;
        }
        .detail-table th { background: #f1f5f9; color: #44536E; font-weight: 600; }
        /* Date et Pièce une fois par pièce (rowspan) ; une ligne par compte de taxe à droite. */
        .detail-table td.piece-groupe { vertical-align: top; background: #fff; white-space: nowrap; }
        .detail-table tr.piece-debut td { border-top: 2px solid #C7D2E0; }
        .detail-note { margin: -4px 0 10px; padding: 8px 12px; border-radius: 10px; background: #E8EEF8; color: #143A73; font-size: 13px; font-weight: 600; }
        .detail-note.ecart { background: #FBF1DC; color: #7A5200; }
        .detail-table .lien-piece { color: #1B4F9C; font-weight: 700; text-decoration: none; cursor: pointer; background: none; border: 0; padding: 0; font: inherit; }
        .detail-table .lien-piece:hover { text-decoration: underline; }
        .detail-table td.num { text-align: right; font-variant-numeric: tabular-nums; }
        .detail-table .cat-tps-vte { color: #16a34a; }
        .detail-table .cat-tps-ach { color: #dc2626; }
        .detail-table .cat-tvq-vte { color: #16a34a; }
        .detail-table .cat-tvq-ach { color: #dc2626; }

        /* Action bar */
        .action-bar {
            display: flex; gap: 12px; justify-content: flex-end;
            padding-top: 16px; border-top: 1px solid #D5DDE8; margin-top: 16px;
        }

        /* Période button group */
        .period-nav { display: flex; gap: 6px; align-items: center; }
        .period-label {
            padding: 6px 16px; background: #f1f5f9; border-radius: 6px;
            font-weight: 600; color: #0E1F3D; min-width: 200px; text-align: center;
        }
        /* ── La signature du gabarit « Portail du client » : la tête sur le fond, des cartes arrondies. ── */
        .fc-tete { display: flex; flex-wrap: wrap; align-items: flex-end; gap: 12px; margin-bottom: 16px }
        .fc-tete .txt { flex: 1 1 260px }
        .fc-rubrique { font-size: 14px; font-weight: 800; color: #1B4F9C; text-transform: uppercase; letter-spacing: .06em }
        .fc-tete h1 { margin: 2px 0 0; font-size: 30px; font-weight: 800; line-height: 1.15; color: #0E1F3D }
        .fc-tete p { margin: 4px 0 0; font-size: 17px; color: #44536E }
        .tax-page { max-width: none; padding: 0 }
        .tax-card { border: 0; border-radius: 24px; padding: 18px 20px }
        .tax-card h3 { font-size: 19px; font-weight: 800 }
        .tax-block { border: 0; border-radius: 18px; background: #F2F5F9 }
        .tax-block h4 { border-bottom-color: #D5DDE8; font-weight: 800 }
        .tax-line .val { font-weight: 700 }
        .tax-line.minus .val { color: #A3261C }
        .total-remise { border: 0; border-radius: 18px; background: #FBF1DC }
        .total-remise .lbl, .total-remise .val { color: #7A5200 }
        .period-label { border-radius: 999px; background: #E8EDF5; font-weight: 800 }
        .status-pill { font-weight: 800; font-size: 13px }
        .status-pill.brouillon { background: #FBF1DC; color: #7A5200 }
        .status-pill.finalise { background: #E3EBF7; color: #143A73 }
        .status-pill.paye { background: #E3F3EA; color: #0F5A3A }
        .detail-table th { background: transparent; color: #5B6B86; font-weight: 800; border-bottom: 1px solid #E3E9F1 }
        .detail-table td { border-bottom-color: #E3E9F1 }
        .action-bar { border-top-color: #E3E9F1 }
        .action-note { flex: 1 1 260px; font-size: 13px; color: #44536E; }
        .period-deadline { display: block; margin-top: 2px; font-size: 13px; font-weight: 600; color: #44536E; }
        .period-deadline.retard { color: #A3261C; }
        .period-deadline.fait { color: #0F5A3A; }

    </style>

    <telerik:RadAjaxManager ID="RadAjaxManager1" runat="server">
        <AjaxSettings>
            <telerik:AjaxSetting AjaxControlID="btnAnnulerRemiseRapport">
                <UpdatedControls>
                    <telerik:AjaxUpdatedControl ControlID="pnlListe" LoadingPanelID="ralp" />
                    <telerik:AjaxUpdatedControl ControlID="phStatus" />
                </UpdatedControls>
            </telerik:AjaxSetting>
            <telerik:AjaxSetting AjaxControlID="btnChoisirRapport">
                <UpdatedControls>
                    <telerik:AjaxUpdatedControl ControlID="phReport" LoadingPanelID="ralp" />
                    <telerik:AjaxUpdatedControl ControlID="lblPeriode" />
                    <telerik:AjaxUpdatedControl ControlID="phStatus" />
                    <telerik:AjaxUpdatedControl ControlID="pnlListe" />
                </UpdatedControls>
            </telerik:AjaxSetting>
            <telerik:AjaxSetting AjaxControlID="btnPrev">
                <UpdatedControls>
                    <telerik:AjaxUpdatedControl ControlID="pnlListe" />
                    <telerik:AjaxUpdatedControl ControlID="phReport" LoadingPanelID="ralp" />
                    <telerik:AjaxUpdatedControl ControlID="lblPeriode" />
                    <telerik:AjaxUpdatedControl ControlID="phStatus" />
                </UpdatedControls>
            </telerik:AjaxSetting>
            <telerik:AjaxSetting AjaxControlID="btnNext">
                <UpdatedControls>
                    <telerik:AjaxUpdatedControl ControlID="pnlListe" />
                    <telerik:AjaxUpdatedControl ControlID="phReport" LoadingPanelID="ralp" />
                    <telerik:AjaxUpdatedControl ControlID="lblPeriode" />
                    <telerik:AjaxUpdatedControl ControlID="phStatus" />
                </UpdatedControls>
            </telerik:AjaxSetting>
            <telerik:AjaxSetting AjaxControlID="btnRecalcul">
                <UpdatedControls>
                    <telerik:AjaxUpdatedControl ControlID="pnlListe" />
                    <telerik:AjaxUpdatedControl ControlID="phReport" LoadingPanelID="ralp" />
                    <telerik:AjaxUpdatedControl ControlID="phStatus" />
                </UpdatedControls>
            </telerik:AjaxSetting>
            <telerik:AjaxSetting AjaxControlID="btnProduite">
                <UpdatedControls>
                    <telerik:AjaxUpdatedControl ControlID="pnlListe" />
                    <telerik:AjaxUpdatedControl ControlID="phReport" LoadingPanelID="ralp" />
                    <telerik:AjaxUpdatedControl ControlID="lblPeriode" />
                    <telerik:AjaxUpdatedControl ControlID="phStatus" />
                </UpdatedControls>
            </telerik:AjaxSetting>
            <telerik:AjaxSetting AjaxControlID="btnRemettre">
                <UpdatedControls>
                    <telerik:AjaxUpdatedControl ControlID="phReport" LoadingPanelID="ralp" />
                    <telerik:AjaxUpdatedControl ControlID="phStatus" />
                </UpdatedControls>
            </telerik:AjaxSetting>
        </AjaxSettings>
    </telerik:RadAjaxManager>

    <telerik:RadAjaxLoadingPanel ID="ralp" runat="server" Skin="Bootstrap" />

    <%-- (T493) Dans la fenêtre ouverte depuis la liste (?popup=1) : ni menu, ni en-tête, ni liste --%>
    <asp:Literal ID="litPopupCss" runat="server" />
    <div class="tax-page">

        <div class="fc-tete">
            <div class="txt">
                <div class="fc-rubrique"><asp:Literal ID="litRubrique" runat="server" /></div>
                <h1><asp:Literal ID="litH2Title" runat="server" /></h1>
                <p><asp:Literal ID="litSubtitle" runat="server" /> <asp:Literal ID="litFreqInfo" runat="server" /></p>
            </div>
        </div>

        <asp:PlaceHolder ID="phStatus" runat="server" Visible="false">
            <div id="divStatus" runat="server" class="tax-card" style="border-left: 4px solid;">
                <asp:Literal ID="litStatus" runat="server" />
            </div>
        </asp:PlaceHolder>

        <!-- (T493) Liste des rapports de taxes : un clic sur une ligne affiche ce rapport et son détail -->
        <asp:PlaceHolder ID="phListe" runat="server">
        <div class="tax-card rt-carte">
            <h3><asp:Literal ID="litListeTitre" runat="server" /></h3>
            <asp:Panel ID="pnlListe" runat="server">
                <asp:Literal ID="litListe" runat="server" />
            </asp:Panel>
            <asp:HiddenField ID="hfDateRapport" runat="server" ClientIDMode="Static" />
            <%-- (T496) Le rapport visé par les boutons Remettre / Annuler la remise de la liste --%>
            <asp:HiddenField ID="hfRapportId" runat="server" ClientIDMode="Static" />
            <asp:Button ID="btnAnnulerRemiseRapport" runat="server" ClientIDMode="Static" Style="display:none"
                OnClick="btnAnnulerRemiseRapport_Click" CausesValidation="false" />
            <asp:Button ID="btnChoisirRapport" runat="server" ClientIDMode="Static" Style="display:none"
                OnClick="btnChoisirRapport_Click" CausesValidation="false" />
        </div>
        </asp:PlaceHolder>
        <%-- Le rapport choisi dans la liste s'ouvre dans cette fenêtre (wbfRapportTaxe?date=…&popup=1) --%>
        <telerik:RadWindow ID="rwRapport" runat="server"
            Modal="true"
            VisibleOnPageLoad="false"
            Behaviors="Close,Move,Resize,Maximize"
            DestroyOnClose="false" ReloadOnShow="true"
            OnClientClose="rapportTaxeFerme"
            ClientIDMode="Static">
        </telerik:RadWindow>
        <telerik:RadCodeBlock ID="rcbListe" runat="server">
            <script type="text/javascript">
                // Un rapport de la liste : son détail dans une fenêtre par-dessus la page.
                function choisirRapportTaxe(d, titre) {
                    var w = $find('rwRapport');
                    if (!w || !d) { return; }
                    w.set_title(titre || '');
                    w.set_width(Math.min(window.innerWidth - 20, 1150));
                    w.set_height(Math.min(window.innerHeight - 20, 820));
                    w.setUrl('wbfRapportTaxe.aspx?popup=1&date=' + encodeURIComponent(d));
                    w.show();
                    w.center();
                }
                // (T496) Remettre depuis la liste : la même boîte de confirmation (date, référence).
                function remettreRapportTaxe(id, titre) {
                    document.getElementById('hfRapportId').value = id;
                    var w = $find('winRemise');
                    if (!w) { return; }
                    if (titre) { w.set_title(titre); }
                    w.show();
                    w.center();
                }
                // (T496) Annuler la remise (ou la production) d'un rapport de la liste, après confirmation.
                function annulerRemiseTaxe(id, msg) {
                    appConfirm(msg).then(function (ok) {
                        if (!ok) { return; }
                        document.getElementById('hfRapportId').value = id;
                        document.getElementById('btnAnnulerRemiseRapport').click();
                    });
                }
                // Fenêtre fermée : le rapport a pu être recalculé, remis ou produit → la page se relit (AJAX).
                function rapportTaxeFerme() {
                    document.getElementById('hfDateRapport').value = '';
                    document.getElementById('btnChoisirRapport').click();
                }
            </script>
        </telerik:RadCodeBlock>

        <%-- Le rapport d'une période : seulement dans la fenêtre (?popup=1) ; la page
             principale n'affiche que la liste de l'exercice en cours. --%>
        <div class="rt-rapport">
        <!-- Navigation période -->
        <div class="tax-card">
            <div class="tax-toolbar">
                <div class="period-nav">
                    <telerik:RadButton ID="btnPrev" runat="server" Text="‹ Précédent"
                        Skin="Bootstrap" OnClick="btnPrev_Click" />
                    <asp:Label ID="lblPeriode" runat="server" CssClass="period-label" Text="Période" />
                    <telerik:RadButton ID="btnNext" runat="server" Text="Suivant ›"
                        Skin="Bootstrap" OnClick="btnNext_Click" />
                </div>

                <telerik:RadButton ID="btnRecalcul" runat="server" Text="Recalculer"
                    Skin="Bootstrap" OnClick="btnRecalcul_Click"
                    Icon-PrimaryIconCssClass="rbRefresh" />
            </div>
        </div>

        <asp:PlaceHolder ID="phReport" runat="server">

            <!-- Bloc TPS / TVQ -->
            <div class="tax-card">
                <h3>
                    <asp:Literal ID="litDetailTitre" runat="server" />
                    <asp:Literal ID="litStatutPill" runat="server" />
                </h3>

                <div class="tax-grid">
                    <!-- TPS -->
                    <div class="tax-block">
                        <h4><asp:Literal ID="litTPSTitre" runat="server" /></h4>
                        <div class="tax-line">
                            <span class="lbl"><asp:Literal ID="litTPSPercueLbl" runat="server" /></span>
                            <span class="val"><asp:Literal ID="litTPSPercue" runat="server" /></span>
                        </div>
                        <div class="tax-line minus">
                            <span class="lbl"><asp:Literal ID="litTPSPayeeLbl" runat="server" /></span>
                            <span class="val">(<asp:Literal ID="litTPSPayee" runat="server" />)</span>
                        </div>
                        <div class="tax-line total">
                            <span><asp:Literal ID="litTPSNetteLbl" runat="server" /></span>
                            <span class="val"><asp:Literal ID="litTPSNette" runat="server" /></span>
                        </div>
                    </div>

                    <!-- TVQ -->
                    <div class="tax-block">
                        <h4><asp:Literal ID="litTVQTitre" runat="server" /></h4>
                        <div class="tax-line">
                            <span class="lbl"><asp:Literal ID="litTVQPercueLbl" runat="server" /></span>
                            <span class="val"><asp:Literal ID="litTVQPercue" runat="server" /></span>
                        </div>
                        <div class="tax-line minus">
                            <span class="lbl"><asp:Literal ID="litTVQPayeeLbl" runat="server" /></span>
                            <span class="val">(<asp:Literal ID="litTVQPayee" runat="server" />)</span>
                        </div>
                        <div class="tax-line total">
                            <span><asp:Literal ID="litTVQNetteLbl" runat="server" /></span>
                            <span class="val"><asp:Literal ID="litTVQNette" runat="server" /></span>
                        </div>
                    </div>
                </div>

                <!-- Total à remettre -->
                <div class="total-remise">
                    <span class="lbl"><asp:Literal ID="litTotalLbl" runat="server" /></span>
                    <span class="val"><asp:Literal ID="litTotal" runat="server" /></span>
                </div>

                <!-- Date de paiement (si payé) -->
                <asp:Panel ID="pnlPaye" runat="server" Visible="false"
                    style="background:#f0fdf4;border:1px solid #86efac;border-radius:8px;padding:12px 16px;">
                    <strong><asp:Literal ID="litRemiseFaiteLbl" runat="server" /> <asp:Literal ID="litDatePaiement" runat="server" /></strong>
                    <asp:Literal ID="litRefSepLbl" runat="server" /> <asp:Literal ID="litReference" runat="server" />
                </asp:Panel>
            </div>

            <!-- Détail des écritures -->
            <asp:PlaceHolder ID="phDetail" runat="server" Visible="false">
                <div class="tax-card">
                    <h3><asp:Literal ID="litDetailEcrituresTitre" runat="server" /></h3>
                    <asp:Literal ID="litDetailNote" runat="server" />
                    <table class="detail-table">
                        <thead>
                            <tr>
                                <th><asp:Literal ID="litColDate" runat="server" /></th>
                                <th><asp:Literal ID="litColPiece" runat="server" /></th>
                                <th><asp:Literal ID="litColLibelle" runat="server" /></th>
                                <th><asp:Literal ID="litColCompte" runat="server" /></th>
                                <th><asp:Literal ID="litColCategorie" runat="server" /></th>
                                <th class="num"><asp:Literal ID="litColDebit" runat="server" /></th>
                                <th class="num"><asp:Literal ID="litColCredit" runat="server" /></th>
                            </tr>
                        </thead>
                        <tbody>
                            <asp:Repeater ID="rpDetail" runat="server">
                                <ItemTemplate>
                                    <tr class="<%# ClassePiece(Container.DataItem) %>">
                                        <%# CellulesPiece(Container.DataItem) %>
                                        <td><%# Eval("LibelleLigne") %></td>
                                        <td><strong><%# Eval("Compte") %></strong> <%# Eval("NomCompte") %></td>
                                        <td><%# Eval("Categorie") %></td>
                                        <td class="num"><%# IIf(Convert.ToDecimal(Eval("MontantDebit")) > 0, String.Format("{0:N2}", Eval("MontantDebit")), "") %></td>
                                        <td class="num"><%# IIf(Convert.ToDecimal(Eval("MontantCredit")) > 0, String.Format("{0:N2}", Eval("MontantCredit")), "") %></td>
                                    </tr>
                                </ItemTemplate>
                            </asp:Repeater>
                        </tbody>
                    </table>
                </div>
            </asp:PlaceHolder>

            <!-- Action bar -->
            <div class="tax-card">
                <div class="action-bar">
                    <telerik:RadButton ID="btnRemettre" runat="server"
                        Text="Marquer comme remis" Skin="Bootstrap"
                        OnClick="btnRemettre_Click"
                        Icon-PrimaryIconCssClass="rbCheck"
                        OnClientClicking="confirmRemise" />
                    <%-- Rien à remettre (remboursement ou solde nul) : la déclaration se marque produite (s0994, T375). --%>
                    <telerik:RadButton ID="btnProduite" runat="server"
                        Skin="Bootstrap" Visible="false"
                        OnClick="btnProduite_Click"
                        Icon-PrimaryIconCssClass="rbCheck"
                        OnClientClicking="confirmProduite" />
                    <asp:Literal ID="litActionNote" runat="server" />
                </div>
            </div>

        </asp:PlaceHolder>
        </div><%-- /rt-rapport --%>

    </div>

    <!-- Modale de confirmation de remise -->
    <telerik:RadWindow ID="winRemise"  runat="server" Title="Confirmer la remise"
        Width="450" Height="280" Modal="true" Behaviors="Close" VisibleStatusbar="false"
        Skin="Bootstrap" AutoSizeBehaviors="Default" ClientIDMode="Static">
        <ContentTemplate>
            <div style="padding:16px;">
                <p><asp:Literal ID="litWinIntro" runat="server" /></p>
                <ul style="font-size:13px;color:#44536E;">
                    <li><asp:Literal ID="litWinLi1" runat="server" /></li>
                    <li><asp:Literal ID="litWinLi2" runat="server" /></li>
                </ul>
                <table style="width:100%;margin-top:12px;">
                    <tr>
                        <td style="width:130px;padding:6px 0;"><asp:Literal ID="litWinDateLbl" runat="server" /></td>
                        <td><telerik:RadDatePicker ID="dpDatePaiement" runat="server" Skin="Bootstrap" Width="150px" /></td>
                    </tr>
                    <tr>
                        <td style="padding:6px 0;"><asp:Literal ID="litWinRefLbl" runat="server" /></td>
                        <td><telerik:RadTextBox ID="txtReference" runat="server" Skin="Bootstrap" Width="250px"
                                EmptyMessage="Numéro de chèque, confirmation, ..." /></td>
                    </tr>
                </table>
                <div style="margin-top:16px;text-align:right;">
                    <telerik:RadButton ID="btnConfirmerRemise" runat="server" Text="Confirmer" Skin="Bootstrap"
                        OnClick="btnConfirmerRemise_Click" />
                    <telerik:RadButton ID="btnAnnulerRemise" runat="server" Text="Annuler" Skin="Bootstrap"
                        AutoPostBack="false" OnClientClicked="closeRemiseDialog" />
                </div>
            </div>
        </ContentTemplate>
    </telerik:RadWindow>

    <%-- La facture d'une pièce du détail (lien sur le numéro de pièce, T373). --%>
    <telerik:RadWindow ID="rwFacture" runat="server"
        Modal="true"
        VisibleOnPageLoad="false"
        Behaviors="Close,Move,Resize"
        DestroyOnClose="false" ReloadOnShow="true"
        ClientIDMode="Static">
    </telerik:RadWindow>

    <script type="text/javascript">
        // Ouvre la facture (client : wbfInvoiceEdit, fournisseur : wbfSupplierInvoinceEdit)
        // dans la fenêtre, à la même taille que dans les listes de factures.
        function ouvrirFacture(id, page, titre) {
            var w = $find('rwFacture');
            if (!w || !id) { return; }
            w.set_title(titre);
            w.set_width(Math.min(window.innerWidth - 20, 1100));
            w.set_height(Math.min(window.innerHeight - 20, 720));
            w.setUrl(page + '?Id=' + id);
            w.show();
            w.center();
        }
        // Déclaration en remboursement ou à solde nul : confirmation, puis s0994 côté serveur.
        function confirmProduite(sender, args) {
            appConfirmRad(sender, args, sender.get_commandArgument());
        }
        function confirmRemise(sender, args) {
            args.set_cancel(true);
            var win = $find('winRemise');
            win.show();
        }
        function closeRemiseDialog(sender, args) {
            var win = $find('winRemise');
            win.close();
        }
    </script>

</asp:Content>
