<%@ Page Title="" Language="vb" AutoEventWireup="false"
    MasterPageFile="~/Site.Master" CodeBehind="wbfFermetureAnnee.aspx.vb"
    Inherits="MngConsul.wbfFermetureAnnee" %>

<%@ Register Assembly="Telerik.Web.UI" Namespace="Telerik.Web.UI" TagPrefix="telerik" %>

<asp:Content ID="ContentTitle" ContentPlaceHolderID="TitleContent" runat="server"><%= L("pageTitle") %></asp:Content>

<asp:Content ID="ContentMain" ContentPlaceHolderID="MainContent" runat="server">

    <style>
        .closure-page { max-width: 1100px; margin: 0 auto; padding: 12px; }
        .closure-page h2 { color: #0E1F3D; margin: 0 0 8px 0; }
        .closure-page .subtitle { color: #44536E; font-size: 13px; margin-bottom: 20px; }

        .closure-card {
            background: #fff;
            border: 1px solid #D5DDE8;
            border-radius: 8px;
            padding: 16px 20px;
            margin-bottom: 16px;
        }
        .closure-card h3 { margin: 0 0 12px 0; font-size: 16px; color: #0E1F3D; }

        .closure-toolbar {
            display: flex; gap: 12px; align-items: center; flex-wrap: wrap;
        }

        /* Aperçu financier */
        .preview-grid {
            display: grid;
            grid-template-columns: repeat(2, minmax(0, 1fr));
            gap: 8px 24px;
            font-size: 14px;
        }
        .preview-grid .lbl { color: #44536E; }
        .preview-grid .val { font-weight: 600; color: #0E1F3D; text-align: right; }
        .preview-grid .val.positive { color: #16a34a; }
        .preview-grid .val.negative { color: #dc2626; }

        /* Liste des problèmes */
        .problem-row {
            display: flex; gap: 10px; align-items: flex-start;
            padding: 10px 12px; border-left: 3px solid #94a3b8;
            background: #f8fafc; border-radius: 4px; margin-bottom: 8px;
        }
        .problem-row.bloquant  { border-color: #dc2626; background: #fef2f2; }
        .problem-row.warning   { border-color: #f59e0b; background: #fffbeb; }
        .problem-row.info      { border-color: #0ea5e9; background: #f0f9ff; }
        .problem-badge {
            font-size: 11px; font-weight: 700; padding: 2px 8px; border-radius: 999px;
            color: #fff; flex-shrink: 0; margin-top: 2px;
        }
        .problem-badge.bloquant { background: #dc2626; }
        .problem-badge.warning  { background: #f59e0b; }
        .problem-badge.info     { background: #0ea5e9; }
        .problem-text .titre { font-weight: 600; color: #0E1F3D; }
        .problem-text .detail { color: #44536E; font-size: 13px; margin-top: 2px; }
        .problem-nb {
            margin-left: auto; font-weight: 700; color: #0E1F3D;
            background: #fff; padding: 2px 10px; border-radius: 999px;
            border: 1px solid #cbd5e1; font-size: 12px;
        }

        /* Tableau preview écritures */
        .preview-table { width: 100%; border-collapse: collapse; font-size: 13px; }
        .preview-table th, .preview-table td {
            padding: 6px 10px; border-bottom: 1px solid #D5DDE8; text-align: left;
        }
        .preview-table th { background: #f1f5f9; color: #44536E; font-weight: 600; }
        .preview-table td.num { text-align: right; font-variant-numeric: tabular-nums; }

        /* Action bar */
        .action-bar {
            display: flex; gap: 12px; justify-content: flex-end;
            padding-top: 16px; border-top: 1px solid #D5DDE8; margin-top: 16px;
        }
        .status-pill {
            display: inline-block; padding: 4px 12px; border-radius: 999px;
            font-size: 12px; font-weight: 600; margin-left: 8px;
        }
        .status-pill.ok       { background: #dcfce7; color: #166534; }
        .status-pill.warning  { background: #fef3c7; color: #92400e; }
        .status-pill.bloque   { background: #fee2e2; color: #991b1b; }
        /* ── La signature du gabarit « Portail du client » : la tête sur le fond, des cartes arrondies. ── */
        .fc-tete { display: flex; flex-wrap: wrap; align-items: flex-end; gap: 12px; margin-bottom: 16px }
        .fc-tete .txt { flex: 1 1 260px }
        .fc-rubrique { font-size: 14px; font-weight: 800; color: #1B4F9C; text-transform: uppercase; letter-spacing: .06em }
        .fc-tete h1 { margin: 2px 0 0; font-size: 30px; font-weight: 800; line-height: 1.15; color: #0E1F3D }
        .fc-tete p { margin: 4px 0 0; font-size: 17px; color: #44536E }
        .closure-page { max-width: none; padding: 0 }
        .closure-card { border: 0; border-radius: 24px; padding: 18px 20px }
        .closure-card h3 { font-size: 19px; font-weight: 800 }
        .preview-grid .val { font-weight: 800 }
        .preview-grid .val.positive { color: #0F5A3A }
        .preview-grid .val.negative { color: #A3261C }
        .problem-row { border-radius: 14px; border-left-width: 4px }
        .problem-row.bloquant { background: #FDECEA; border-color: #A3261C }
        .problem-row.warning { background: #FBF1DC; border-color: #E3B341 }
        .problem-row.info { background: #E3EBF7; border-color: #1B4F9C }
        .problem-badge.bloquant { background: #A3261C }
        .problem-badge.warning { background: #7A5200 }
        .problem-badge.info { background: #1B4F9C }
        .status-pill { font-weight: 800; font-size: 13px }
        .status-pill.ok { background: #E3F3EA; color: #0F5A3A }
        .status-pill.warning { background: #FBF1DC; color: #7A5200 }
        .status-pill.bloque { background: #FDECEA; color: #A3261C }
        .preview-table th { background: transparent; color: #5B6B86; font-weight: 800; border-bottom: 1px solid #E3E9F1 }
        .preview-table td { border-bottom-color: #E3E9F1 }
        .action-bar { border-top-color: #E3E9F1 }

    </style>

    <telerik:RadAjaxManager ID="RadAjaxManager1" runat="server">
        <AjaxSettings>
            <telerik:AjaxSetting AjaxControlID="ddlExercice">
                <UpdatedControls>
                    <telerik:AjaxUpdatedControl ControlID="phPreview" />
                    <telerik:AjaxUpdatedControl ControlID="phStatus" />
                </UpdatedControls>
            </telerik:AjaxSetting>
            <telerik:AjaxSetting AjaxControlID="btnVerifier">
                <UpdatedControls>
                    <telerik:AjaxUpdatedControl ControlID="phPreview" LoadingPanelID="ralp" />
                    <telerik:AjaxUpdatedControl ControlID="phStatus" />
                </UpdatedControls>
            </telerik:AjaxSetting>
            <telerik:AjaxSetting AjaxControlID="btnFermer">
                <UpdatedControls>
                    <telerik:AjaxUpdatedControl ControlID="phPreview" LoadingPanelID="ralp" />
                    <telerik:AjaxUpdatedControl ControlID="phStatus" />
                    <telerik:AjaxUpdatedControl ControlID="ddlExercice" />
                </UpdatedControls>
            </telerik:AjaxSetting>
        </AjaxSettings>
    </telerik:RadAjaxManager>

    <telerik:RadAjaxLoadingPanel ID="ralp" runat="server" Skin="Bootstrap" />

    <div class="closure-page">

        <div class="fc-tete">
            <div class="txt">
                <div class="fc-rubrique"><asp:Literal ID="litRubrique" runat="server" /></div>
                <h1><asp:Literal ID="litH2Title" runat="server" /></h1>
                <p><asp:Literal ID="litSubtitle" runat="server" /></p>
            </div>
            <button type="button" class="fc-btn" onclick="faImprimer(); return false;" style="min-height:44px;padding:0 16px;border:1px solid #AEBBCD;border-radius:999px;background:#fff;color:#0E1F3D;font-weight:700;font-size:14px;font-family:inherit;cursor:pointer"><asp:Literal ID="litBtnImprimer" runat="server" /></button>
        </div>

        <asp:PlaceHolder ID="phStatus" runat="server" Visible="false">
            <div id="divStatus" runat="server" class="closure-card" style="border-left: 4px solid;">
                <asp:Literal ID="litStatus" runat="server" />
            </div>
        </asp:PlaceHolder>

        <!-- Étape 1 : sélection de l'exercice -->
        <div class="closure-card">
            <h3><asp:Literal ID="litH3Step1" runat="server" /></h3>
            <div class="closure-toolbar">
                <asp:Literal ID="litLblExercice" runat="server" />
                <telerik:RadComboBox ID="ddlExercice" runat="server" Width="180px"
                    AutoPostBack="true" Skin="Bootstrap"
                    OnSelectedIndexChanged="ddlExercice_SelectedIndexChanged" />

                <telerik:RadButton ID="btnVerifier" runat="server" Text="Vérifier" Skin="Bootstrap"
                    OnClick="btnVerifier_Click" Icon-PrimaryIconCssClass="rbRefresh" />
            </div>
        </div>

        <!-- Étape 2 : aperçu et confirmation -->
        <asp:PlaceHolder ID="phPreview" runat="server" Visible="false">

            <!-- Aperçu financier -->
            <div class="closure-card">
                <h3>
                    <asp:Literal ID="litH3Apercu" runat="server" />
                    <asp:Literal ID="litStatutPill" runat="server" />
                </h3>
                <div class="preview-grid">
                    <div class="lbl"><asp:Literal ID="litLblRevenus" runat="server" /></div>
                    <div class="val positive"><asp:Literal ID="litRevenus" runat="server" /></div>

                    <div class="lbl"><asp:Literal ID="litLblDepenses" runat="server" /></div>
                    <div class="val negative"><asp:Literal ID="litDepenses" runat="server" /></div>

                    <div class="lbl"><strong><asp:Literal ID="litLblBeneficeNet" runat="server" /></strong></div>
                    <div class="val"><asp:Literal ID="litBeneficeNet" runat="server" /></div>

                    <div class="lbl"><asp:Literal ID="litLblCompteBNR" runat="server" /></div>
                    <div class="val"><asp:Literal ID="litCompteBNR" runat="server" /></div>

                    <div class="lbl"><asp:Literal ID="litLblBNRAvant" runat="server" /></div>
                    <div class="val"><asp:Literal ID="litBNRAvant" runat="server" /></div>

                    <div class="lbl"><strong><asp:Literal ID="litLblBNRApres" runat="server" /></strong></div>
                    <div class="val"><asp:Literal ID="litBNRApres" runat="server" /></div>

                    <div class="lbl"><asp:Literal ID="litLblCompteBNE" runat="server" /></div>
                    <div class="val">
                        <asp:Literal ID="litCompteBNE" runat="server" /> /
                        <asp:Literal ID="litJournal" runat="server" />
                    </div>
                </div>
            </div>

            <!-- Problèmes détectés -->
            <asp:PlaceHolder ID="phProblemes" runat="server" Visible="false">
                <div class="closure-card">
                    <h3><asp:Literal ID="litH3Problemes" runat="server" /></h3>
                    <asp:Repeater ID="rpProblemes" runat="server">
                        <ItemTemplate>
                            <div class='problem-row <%# Eval("Severite").ToString().ToLower() %>'>
                                <span class='problem-badge <%# Eval("Severite").ToString().ToLower() %>'>
                                    <%# Eval("Severite") %>
                                </span>
                                <div class="problem-text">
                                    <div class="titre"><%# Eval("Titre") %></div>
                                    <div class="detail"><%# Eval("Detail") %></div>
                                </div>
                                <%# If(Convert.IsDBNull(Eval("Nombre")) OrElse Eval("Nombre") Is Nothing,
                                       "",
                                       String.Format("<div class='problem-nb'>{0}</div>", Eval("Nombre"))) %>
                            </div>
                        </ItemTemplate>
                    </asp:Repeater>
                </div>
            </asp:PlaceHolder>

            <!-- Détail des écritures qui seront créées -->
            <asp:PlaceHolder ID="phEcritures" runat="server" Visible="false">
                <div class="closure-card">
                    <h3><asp:Literal ID="litH3Ecritures" runat="server" /></h3>
                    <table class="preview-table">
                        <thead>
                            <tr>
                                <th><asp:Literal ID="litThCompte" runat="server" /></th>
                                <th><asp:Literal ID="litThNom" runat="server" /></th>
                                <th><asp:Literal ID="litThType" runat="server" /></th>
                                <th class="num"><asp:Literal ID="litThTotD" runat="server" /></th>
                                <th class="num"><asp:Literal ID="litThTotC" runat="server" /></th>
                                <th class="num"><asp:Literal ID="litThDebitClot" runat="server" /></th>
                                <th class="num"><asp:Literal ID="litThCreditClot" runat="server" /></th>
                            </tr>
                        </thead>
                        <tbody>
                            <asp:Repeater ID="rpEcritures" runat="server">
                                <ItemTemplate>
                                    <tr>
                                        <td><strong><%# Eval("Compte") %></strong></td>
                                        <td><%# Eval("Nom") %></td>
                                        <td><%# Eval("TypeBilan") %></td>
                                        <td class="num"><%# Eval("TotDebit", "{0:N2}") %></td>
                                        <td class="num"><%# Eval("TotCredit", "{0:N2}") %></td>
                                        <td class="num"><%# IIf(Convert.ToDecimal(Eval("DebitClotureCompte")) > 0, String.Format("{0:N2}", Eval("DebitClotureCompte")), "") %></td>
                                        <td class="num"><%# IIf(Convert.ToDecimal(Eval("CreditClotureCompte")) > 0, String.Format("{0:N2}", Eval("CreditClotureCompte")), "") %></td>
                                    </tr>
                                </ItemTemplate>
                            </asp:Repeater>
                        </tbody>
                    </table>
                </div>
            </asp:PlaceHolder>

            <!-- Action bar -->
            <div class="closure-card">
                <div class="action-bar">
                    <asp:Literal ID="litFermeHint" runat="server" />
                    <telerik:RadButton ID="btnFermer" runat="server" Text="Confirmer la fermeture" Skin="Bootstrap"
                        OnClick="btnFermer_Click" CssClass="btn-danger"
                        Icon-PrimaryIconCssClass="rbLock"
                        OnClientClicking="confirmCloture" />
                </div>
            </div>

        </asp:PlaceHolder>

    </div>

    <telerik:RadCodeBlock ID="rcbFermetureJs" runat="server">
    <script type="text/javascript">
        // Bouton Imprimer : l'exercice choisi, son aperçu, les problèmes détectés et les écritures de
        // clôture (le contenu affiché après « Vérifier »), sans les boutons ; styles de l'écran repris.
        var FA_IMPR = {
            titre: <%= HttpUtility.JavaScriptStringEncode(L("pageTitle"), True) %>,
            compagnie: <%= HttpUtility.JavaScriptStringEncode(CompanyName, True) %>,
            exercice: <%= HttpUtility.JavaScriptStringEncode(L("lblExercice"), True) %>,
            imprimeLe: <%= HttpUtility.JavaScriptStringEncode(L("imprLe"), True) %>,
            vide: <%= HttpUtility.JavaScriptStringEncode(L("imprVide"), True) %>,
            bloque: <%= HttpUtility.JavaScriptStringEncode(L("imprBloque"), True) %>
        };
        function faImprimer() {
            function esc(s) { return String(s == null ? '' : s).replace(/[&<>"]/g, function (c) { return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]; }); }
            var cartes = document.querySelectorAll('.closure-page .closure-card');
            if (cartes.length < 2) { showAppMessage(FA_IMPR.vide); return; }
            var contenu = '';
            Array.prototype.forEach.call(cartes, function (c, i) {
                if (i === 0 && c.querySelector('.closure-toolbar')) { return; }          // l'étape 1 (choix de l'exercice)
                if (c.querySelector('.action-bar')) { return; }                         // la barre « Confirmer la fermeture »
                var k = c.cloneNode(true);
                Array.prototype.slice.call(k.querySelectorAll('button, input, select, textarea, script, .RadButton')).forEach(function (e) { if (e.parentNode) { e.parentNode.removeChild(e); } });
                contenu += k.outerHTML;
            });
            if (!contenu) { showAppMessage(FA_IMPR.vide); return; }
            var w = window.open('', '_blank');
            if (!w) { showAppMessage(FA_IMPR.bloque); return; }
            var ex = document.getElementById('<%= ddlExercice.ClientID %>_Input');
            var styles = Array.prototype.map.call(document.querySelectorAll('link[rel="stylesheet"], style'), function (e) { return e.outerHTML; }).join('');
            var page = '<!DOCTYPE html><html><head><meta charset="utf-8"><base href="' + esc(location.href) + '"><title>' + esc(FA_IMPR.titre) + '</title>' + styles
                + '<style>body{background:#fff!important;margin:18px;font-family:Segoe UI,Arial,sans-serif;color:#0E1F3D}'
                + 'h1.fa-impr{font-size:20px;margin:0 0 4px}p.fa-impr-sous{color:#44536E;margin:0 0 14px}p.fa-impr-pied{margin-top:14px;color:#44536E;font-size:11px}'
                + '.closure-card{margin-bottom:12px}*{-webkit-print-color-adjust:exact;print-color-adjust:exact;box-shadow:none!important}</style></head><body>'
                + '<h1 class="fa-impr">' + esc(FA_IMPR.titre) + (FA_IMPR.compagnie ? ' — ' + esc(FA_IMPR.compagnie) : '') + '</h1>'
                + (ex && ex.value ? '<p class="fa-impr-sous">' + esc(FA_IMPR.exercice) + ' ' + esc(ex.value) + '</p>' : '')
                + '<div class="closure-page">' + contenu + '</div>'
                + '<p class="fa-impr-pied">' + esc(FA_IMPR.imprimeLe) + ' ' + esc(new Date().toLocaleString()) + '</p></body></html>';
            w.document.open(); w.document.write(page); w.document.close();
            w.focus();
            setTimeout(function () { w.print(); }, 500);
        }
        function confirmCloture(sender, args) {
            var msg = "<%= L("jsConfirm1") %>\n\n"
                + "<%= L("jsConfirm2") %>\n\n"
                + "<%= L("jsConfirm3") %>";
            appConfirmRad(sender, args, msg);
        }
    </script>
    </telerik:RadCodeBlock>

</asp:Content>
