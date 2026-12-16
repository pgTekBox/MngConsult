<%@ Page Title="Transmissions au gouvernement" Language="vb" AutoEventWireup="false" MasterPageFile="~/Site.Master"
    CodeBehind="wbfTransmissionsGouv.aspx.vb" Inherits="prjSec60Admin.wbfTransmissionsGouv" %>

<asp:Content ID="cHead" ContentPlaceHolderID="HeadContent" runat="server">
<style>
    #tg{--encre:#0E1F3D;--encre2:#44536E;--encre3:#6A7891;--fond:#F2F5F9;--filet:#E3E9F1;--bord:#D5DDE8;--marine:#1B4F9C;--marine-fonce:#143A73;--vert:#1E6B3A;--vert-pale:#E6F4EA;--rouge:#A3261C;--rouge-pale:#FDE8E8;--ambre:#9A5B00;--ambre-pale:#FFF4DF;--pastille:#E8EDF5}
    #tg{color:var(--encre);font-size:15px}
    #tg *{box-sizing:border-box}
    #tg .tg-tete{display:flex;align-items:center;gap:12px;flex-wrap:wrap;margin-bottom:14px}
    #tg h1{font-size:24px;font-weight:800;margin:0}
    #tg .tg-sous{color:var(--encre2);font-size:14px;margin:2px 0 0}
    #tg .tg-filtres{display:inline-flex;background:var(--pastille);border-radius:12px;padding:3px;gap:2px}
    #tg .tg-filtres a{border-radius:9px;padding:7px 13px;font-weight:800;color:var(--encre2);text-decoration:none;font-size:13.5px}
    #tg .tg-filtres a.on{background:#fff;color:var(--encre);box-shadow:0 1px 3px rgba(14,31,61,.18)}
    #tg .tg-barre{display:flex;gap:10px;flex-wrap:wrap;align-items:center;margin:0 0 14px}
    #tg .tg-cherche{display:inline-flex;gap:6px;margin-left:auto}
    #tg .tg-cherche input{border:1px solid var(--bord);border-radius:10px;padding:8px 10px;font:inherit;font-size:14px;width:260px}
    #tg .tg-btn{border:0;border-radius:999px;padding:8px 16px;font-weight:800;font-size:13.5px;cursor:pointer;text-decoration:none;display:inline-block;font-family:inherit}
    #tg .tg-btn.ok{background:var(--marine);color:#fff}
    #tg .tg-btn.ok:hover{background:var(--marine-fonce)}
    #tg .tg-btn.sec{background:#fff;color:var(--encre);border:1px solid var(--bord)}
    #tg .tg-btn.danger{background:#fff;color:var(--rouge);border:1px solid #E8B4AE}
    #tg .tg-kpis{display:grid;grid-template-columns:repeat(6,minmax(0,1fr));gap:10px;margin-bottom:12px}
    #tg .tg-kpi{background:#fff;border:1px solid var(--filet);border-radius:14px;padding:10px 12px}
    #tg .tg-kpi span{display:block;font-size:12px;color:var(--encre3);font-weight:700;text-transform:uppercase;letter-spacing:.04em}
    #tg .tg-kpi b{display:block;font-size:20px;font-weight:800;margin-top:2px}
    #tg .tg-kpi b.rouge{color:var(--rouge)}
    #tg .tg-kpi small{font-size:12.5px;color:var(--encre2);font-weight:600}
    #tg .tg-codes{display:flex;gap:6px;flex-wrap:wrap;margin-bottom:14px;font-size:13px;color:var(--encre2)}
    #tg .st{display:inline-block;min-width:44px;text-align:center;border-radius:999px;padding:2px 9px;font-weight:800;font-size:12.5px}
    #tg .st.ok{background:var(--vert-pale);color:var(--vert)}
    #tg .st.err{background:var(--rouge-pale);color:var(--rouge)}
    #tg .st.zero{background:var(--ambre-pale);color:var(--ambre)}
    #tg .tg-liste{background:#fff;border:1px solid var(--filet);border-radius:16px;overflow:hidden}
    #tg details{border-top:1px solid var(--filet)}
    #tg details:first-child{border-top:0}
    #tg summary{list-style:none;display:grid;grid-template-columns:150px 90px 70px minmax(0,1fr) 110px 120px 200px 220px;gap:10px;align-items:center;padding:9px 14px;cursor:pointer;font-size:13.5px}
    #tg summary::-webkit-details-marker{display:none}
    #tg summary:hover{background:var(--fond)}
    #tg details[open] summary{background:#F7F9FC}
    #tg .ch{font-family:Consolas,ui-monospace,monospace;font-size:12.5px;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
    #tg .ch b{font-family:inherit;color:var(--marine-fonce);margin-right:6px}
    #tg .cie,#tg .qui{white-space:nowrap;overflow:hidden;text-overflow:ellipsis;color:var(--encre2)}
    #tg .num{text-align:right;color:var(--encre2);font-variant-numeric:tabular-nums}
    #tg .dt{color:var(--encre3);font-variant-numeric:tabular-nums}
    #tg .tg-entete{display:grid;grid-template-columns:150px 90px 70px minmax(0,1fr) 110px 120px 200px 220px;gap:10px;padding:8px 14px;background:var(--fond);font-size:11.5px;font-weight:800;text-transform:uppercase;letter-spacing:.05em;color:var(--encre3)}
    #tg .tg-detail{padding:4px 14px 14px;display:flex;flex-direction:column;gap:8px;background:#F7F9FC}
    #tg .tg-detail h4{margin:4px 0 2px;font-size:11.5px;text-transform:uppercase;letter-spacing:.06em;color:var(--encre3)}
    #tg .tg-detail pre{margin:0;white-space:pre-wrap;word-break:break-word;background:#fff;border:1px solid var(--filet);border-radius:10px;padding:8px 10px;font-size:12.5px;max-height:260px;overflow:auto}
    #tg .tg-detail pre.erreur{border-color:#F1C4BF;background:#FFF8F7;color:var(--rouge)}
    #tg .tg-detail .meta{font-size:13px;color:var(--encre2)}
    #tg .tg-vide{background:#fff;border:1px dashed var(--bord);border-radius:16px;padding:30px;text-align:center;color:var(--encre2)}
    #tg .tg-msg{background:var(--vert-pale);color:var(--vert);border-radius:10px;padding:8px 12px;font-weight:700;margin-bottom:12px}
    #tg .tg-pied{font-size:12.5px;color:var(--encre3);margin-top:10px}
</style>
</asp:Content>

<asp:Content ID="cMain" ContentPlaceHolderID="MainContent" runat="server">
<div id="tg">
    <div class="tg-tete">
        <div>
            <h1>Transmissions au gouvernement</h1>
            <p class="tg-sous">Les déclarations de taxes (Rapport de taxe) , les remises DAS et les Déclarations des salaires CNESST transmises depuis l'ERP. En attendant les autorisations de Revenu Québec, de l'ARC et de la CNESST, c'est une <strong>simulation</strong> : chaque transmission part par courriel (paramètres TRANSMISSION_COURRIEL_TAXE / _DAS / _CNESST) et reçoit un numéro de confirmation et un code de paiement fictifs (SIM-).</p>
        </div>
    </div>

    <div class="tg-barre">
        <div class="tg-filtres">
            <asp:HyperLink ID="lnkTous" runat="server" Text="Toutes" />
            <asp:HyperLink ID="lnkTaxe" runat="server" Text="Taxes" />
            <asp:HyperLink ID="lnkDas" runat="server" Text="DAS" />
            <asp:HyperLink ID="lnkCnesst" runat="server" Text="CNESST" />
        </div>
        <div class="tg-filtres">
            <asp:HyperLink ID="lnkJ30" runat="server" Text="30 jours" />
            <asp:HyperLink ID="lnkJ90" runat="server" Text="90 jours" />
            <asp:HyperLink ID="lnkJ0" runat="server" Text="Toutes les dates" />
        </div>
    </div>

    <div class="tg-kpis">
        <div class="tg-kpi"><span>Transmissions</span><b><asp:Literal ID="litNb" runat="server" /></b></div>
        <div class="tg-kpi"><span>Taxes</span><b><asp:Literal ID="litNbTaxe" runat="server" /></b></div>
        <div class="tg-kpi"><span>DAS</span><b><asp:Literal ID="litNbDas" runat="server" /></b></div>
        <div class="tg-kpi"><span>CNESST</span><b><asp:Literal ID="litNbCnesst" runat="server" /></b></div>
        <div class="tg-kpi"><span>Montant total</span><b><asp:Literal ID="litTotal" runat="server" /></b></div>
        <div class="tg-kpi"><span>Compagnies</span><b><asp:Literal ID="litCies" runat="server" /></b></div>
        <div class="tg-kpi"><span>Sans courriel</span><b><asp:Literal ID="litSansCourriel" runat="server" /></b><small>courriel non mis en file</small></div>
    </div>

    <asp:Panel ID="pnlListe" runat="server" CssClass="tg-liste">
        <div class="tg-entete"><span>Transmise le</span><span>Type</span><span>Org.</span><span>Compagnie</span><span>Période</span><span class="num">Montant</span><span>Confirmation</span><span>Code de paiement</span></div>
        <asp:Literal ID="litListe" runat="server" />
    </asp:Panel>
    <asp:Panel ID="pnlVide" runat="server" CssClass="tg-vide" Visible="false">Aucune transmission pour ces filtres.</asp:Panel>
    <p class="tg-pied">Cliquez sur une ligne pour voir qui l'a transmise, le courriel et le contenu transmis (JSON). Au plus 500 lignes.</p>
</div>
</asp:Content>
