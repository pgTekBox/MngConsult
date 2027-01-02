<%@ Page Title="Décider d'un compte du plan comptable" Language="vb" AutoEventWireup="false" MasterPageFile="~/Site.Master"
    CodeBehind="AssocierCompte.aspx.vb" Inherits="MngConsul.AssocierCompte" %>
<%@ Register Src="~/Controls/EtapesReprise.ascx" TagPrefix="uc" TagName="EtapesReprise" %>

<asp:Content ID="cTitle" ContentPlaceHolderID="TitleContent" runat="server">
    Décider d'un compte — 60Sec-AI
</asp:Content>

<asp:Content ID="cHead" ContentPlaceHolderID="HeadContent" runat="server">
<style>
    .asc-page { padding: 0 }
    /* Les boîtes posent sur le fond de la page (FondDePage), comme dans le gabarit */
    .boite { background: #fff; border-radius: 24px; padding: 20px 24px; margin-bottom: 16px }

    .asc-head { display: flex; align-items: center; gap: 14px; margin-bottom: 6px }
    .asc-head .ico {
        width: 46px; height: 46px; border-radius: 50%;
        background: var(--mc-soft, #E8EDF5); color: var(--mc-primary, #1B4F9C); border: 0;
        display: flex; align-items: center; justify-content: center; font-size: 21px;
    }
    .asc-head h1 { font-size: 21px; font-weight: 800; margin: 0; color: #0E1F3D }
    .asc-head .sub { font-size: 13px; color: #44536E; margin-top: 2px }
    .asc-head .sub a { color: #143A73; text-decoration: none }
    .asc-head .sub a:hover { text-decoration: underline }


    /* La carte : les deux colonnes, puis l'enjeu (le bloc « Le 60, votre assistant » a été retiré le 2026-10-15). */
    .asc-carte { background: #fff; border: 0; border-radius: 24px; overflow: hidden; margin-bottom: 16px }
    .asc-corps { padding: 18px 20px }
    .asc-corps h2 { font-size: 17px; font-weight: 800; margin: 0 0 14px; color: #0E1F3D }
    .asc-deux { display: grid; grid-template-columns: 1fr 44px 1.4fr; gap: 10px; align-items: start }
    .asc-fleche { display: flex; align-items: center; justify-content: center; height: 100%; min-height: 90px; font-size: 26px; color: #44536E }

    .asc-source { border: 1px solid #cbd5e1; border-radius: 12px; padding: 12px 14px; background: #fff }
    .asc-titre { font-size: 10.5px; font-weight: 800; letter-spacing: .06em; text-transform: uppercase; color: #44536E; margin-bottom: 6px }
    .asc-source .num { font-size: 13.5px; color: #334155 }
    .asc-source .nom { font-size: 15px; font-weight: 800; color: #0E1F3D; margin: 2px 0 4px }
    .asc-source .meta { font-size: 12.5px; color: #44536E; line-height: 1.55 }
    .asc-source .meta b { color: #334155 }

    .asc-choix { display: flex; flex-direction: column; gap: 8px }
    .asc-opt { display: block; border: 1px solid #cbd5e1; border-radius: 12px; padding: 10px 12px; background: #fff; cursor: pointer }
    .asc-opt:hover { border-color: #93c5fd }
    .asc-opt.active { border-color: #1B4F9C; background: #E3EBF7; box-shadow: 0 0 0 1px #1B4F9C inset }
    .asc-opt .ligne { display: flex; align-items: center; gap: 9px; font-size: 14.5px; color: #0E1F3D }
    .asc-opt .ligne input { margin: 0 }
    .asc-opt .ligne .num { color: #44536E }
    .asc-opt .ligne .nom { font-weight: 800 }
    .asc-opt .classes { margin: 3px 0 0 25px; font-size: 12px; color: #64748b }
    .asc-opt .reco { display: inline-block; margin: 5px 0 0 25px; font-size: 11.5px; font-weight: 800; padding: 2px 8px; border-radius: 6px; background: #dcfce7; color: #166534 }
    .asc-opt .raison { margin: 5px 0 0 25px; font-size: 12.5px; color: #44536E; line-height: 1.5 }
    .asc-opt .raison.mal { color: #b91c1c }

    .asc-enjeu { margin: 14px 0 0; display: flex; gap: 10px; align-items: flex-start; background: #fffbeb; border: 1px solid #fcd34d; border-radius: 10px; padding: 10px 14px; font-size: 13.5px; color: #78350f; line-height: 1.5 }
    .asc-enjeu[hidden] { display: none }
    .asc-enjeu .pic { font-size: 16px; line-height: 1.3 }

    .asc-actions { display: flex; justify-content: space-between; align-items: center; gap: 10px; padding: 14px 20px; border-top: 1px solid #D5DDE8; background: #fff }
    .asc-actions .droite { display: flex; gap: 10px }
    .asc-btn { padding: 10px 16px; border-radius: 9px; font-size: 13.5px; font-weight: 700; border: 1px solid #cbd5e1; cursor: pointer; font-family: inherit; background: #fff; color: #0E1F3D }
    .asc-btn:hover { background: #f1f5f9 }
    .asc-btn.primaire { background: #1B4F9C; color: #fff; border-color: #1B4F9C }
    .asc-btn.primaire:hover { background: #143A73 }

    /* Le message « fait » sous la boîte « Compte dans 60secondes » : 3 secondes, puis il s'efface. */
    .asc-fait { margin: 10px 0 0; display: flex; gap: 8px; align-items: flex-start; background: #dcfce7; border: 1px solid #86efac; border-radius: 10px; padding: 9px 12px; font-size: 13.5px; color: #166534; line-height: 1.5; transition: opacity .5s ease }
    .asc-fait.part { opacity: 0 }
    /* Pendant l'envoi : le curseur d'attente partout. */
    body.asc-attente, body.asc-attente * { cursor: progress !important }

    .asc-imprimer { display: flex; gap: 10px; flex-wrap: wrap; margin-top: 12px }
    .asc-imprimer .asc-btn:disabled { opacity: .55; cursor: progress }
    .asc-progres { display: inline-flex; align-items: center; gap: 6px; margin: 12px 0 0; padding: 6px 12px; border-radius: 999px; background: #E8EDF5; font-size: 12.5px; color: #143A73 }
    .asc-progres b { font-size: 14px; font-weight: 900 }
    /* Le petit « ? » qui ouvre l'explication d'une boîte */
    .asc-head h1 .asc-q { vertical-align: 4px; margin-left: 8px }
    .asc-q { display: inline-flex; align-items: center; justify-content: center; width: 20px; height: 20px; margin-left: 6px; vertical-align: 2px; border-radius: 50%; border: 0; background: #dbeafe; color: #1B4F9C; font: 800 12px/1 inherit; cursor: pointer }
    .asc-q:hover, .asc-q:focus-visible { background: #1B4F9C; color: #fff; outline: none }
    .asc-q.zero { background: #ccfbf1; color: #0d9488 }
    .asc-q.zero:hover, .asc-q.zero:focus-visible { background: #0d9488; color: #fff }
    /* Les actions en lot (lier les comptes proposés, ignorer ceux à 0 $) : chacune sa boîte.
       Vert par défaut (.zero) ; .lier les passe en bleu. */
    .asc-lot { display: flex; align-items: center; gap: 16px; margin: 0 0 14px; padding: 16px 18px; background: #fff; border-radius: 20px; box-shadow: 0 0 0 1px #d1fae5 inset; position: relative; overflow: hidden }
    .asc-lot::before { content: ""; position: absolute; left: 0; top: 0; bottom: 0; width: 5px; background: linear-gradient(#34d399, #0d9488) }
    .asc-lot .ico { width: 46px; height: 46px; flex: none; border-radius: 14px; background: linear-gradient(135deg, #ecfdf5, #ccfbf1); color: #0d9488; display: flex; align-items: center; justify-content: center }
    .asc-lot .txt { flex: 1; min-width: 0 }
    .asc-lot .txt b { display: block; font-size: 14.5px; font-weight: 800; color: #0E1F3D; margin-bottom: 2px }
    .asc-lot .txt span { font-size: 12.5px; color: #44536E; line-height: 1.5 }
    .asc-lot .nb { flex: none; text-align: center; padding: 0 6px }
    .asc-lot .nb strong { display: block; font-size: 24px; font-weight: 900; color: #0d9488; line-height: 1 }
    .asc-lot .nb small { font-size: 11px; color: #44536E }
    .asc-lot .asc-btn { flex: none; background: linear-gradient(135deg, #10b981, #0d9488); color: #fff; border: 0; border-radius: 12px; padding: 11px 18px; box-shadow: 0 6px 16px rgba(13,148,136,.28); transition: transform .15s, box-shadow .15s }
    .asc-lot .asc-btn:hover { background: linear-gradient(135deg, #059669, #0f766e); transform: translateY(-1px); box-shadow: 0 9px 20px rgba(13,148,136,.34) }
    /* Le bouton serveur de chaque lot reste caché : la fenêtre de choix l'actionne. */
    .asc-cache { display: none !important }
    /* Fenêtre de choix des comptes d'un lot : en-tête, liste qui défile, pied fixe. */
    .asc-lotfen { position: fixed; inset: 0; z-index: 9000; background: rgba(14,31,61,.45); display: flex; align-items: center; justify-content: center; padding: 16px; animation: ascLotVoile .2s ease }
    @keyframes ascLotVoile { from { opacity: 0 } }
    @keyframes ascLotBoite { from { opacity: 0; transform: translateY(12px) scale(.98) } }
    .asc-lotfen .fen { width: min(860px, 100%); max-height: calc(100vh - 32px); background: #fff; border-radius: 22px; box-shadow: 0 30px 80px rgba(14,31,61,.45); display: flex; flex-direction: column; overflow: hidden; animation: ascLotBoite .3s cubic-bezier(.2,.9,.3,1.2) }
    .asc-lotfen .tete { display: flex; align-items: flex-start; gap: 14px; padding: 18px 22px 12px; border-bottom: 1px solid #e2e8f0 }
    .asc-lotfen .tete .ico { width: 42px; height: 42px; flex: none; border-radius: 13px; display: flex; align-items: center; justify-content: center; background: linear-gradient(135deg, #eff6ff, #dbeafe); color: #1B4F9C }
    .asc-lotfen.zero .tete .ico { background: linear-gradient(135deg, #ecfdf5, #ccfbf1); color: #0d9488 }
    .asc-lotfen .tete h2 { margin: 0; font-size: 17px; font-weight: 800; color: #0E1F3D }
    .asc-lotfen .tete p { margin: 3px 0 0; font-size: 12.5px; color: #44536E; line-height: 1.5 }
    .asc-lotfen .tete .x { margin-left: auto; flex: none; width: 32px; height: 32px; border-radius: 50%; border: 0; background: #f1f5f9; color: #44536E; font-size: 15px; cursor: pointer }
    .asc-lotfen .tete .x:hover { background: #e2e8f0 }
    .asc-lotfen .outils { display: flex; align-items: center; gap: 8px; padding: 10px 22px; background: #f8fafc; border-bottom: 1px solid #e2e8f0; font-size: 12.5px; color: #44536E }
    .asc-lotfen .outils button { border: 1px solid #cbd5e1; background: #fff; border-radius: 8px; padding: 5px 10px; font: inherit; font-weight: 700; color: #0E1F3D; cursor: pointer }
    .asc-lotfen .outils button:hover { background: #f1f5f9 }
    .asc-lotfen .outils .compte { margin-left: auto; font-weight: 700 }
    .asc-lotfen .corps { flex: 1; min-height: 0; overflow: auto }
    .asc-lotfen table { width: 100%; border-collapse: collapse; font-size: 13px }
    .asc-lotfen th { position: sticky; top: 0; z-index: 1; background: #fff; text-align: left; font-size: 11px; font-weight: 800; letter-spacing: .04em; text-transform: uppercase; color: #64748b; padding: 9px 10px; border-bottom: 1px solid #e2e8f0 }
    .asc-lotfen td { padding: 9px 10px; border-bottom: 1px solid #f1f5f9; vertical-align: top; color: #0E1F3D }
    .asc-lotfen tr.ligne { cursor: pointer }
    .asc-lotfen tr.ligne:hover td { background: #f8fafc }
    .asc-lotfen tr.ligne.non td { color: #94a3b8 }
    .asc-lotfen td.cc { width: 34px; padding-left: 22px }
    .asc-lotfen td.cc input { width: 17px; height: 17px; accent-color: #1B4F9C; cursor: pointer }
    .asc-lotfen.zero td.cc input { accent-color: #0d9488 }
    .asc-lotfen .no { font-weight: 800; margin-right: 6px }
    .asc-lotfen .fl { color: #1B4F9C; font-weight: 800 }
    .asc-lotfen .cl { display: block; margin-top: 2px; font-size: 11.5px; color: #64748b }
    .asc-lotfen .pq { font-size: 12px; color: #44536E }
    .asc-lotfen .mt { white-space: nowrap; text-align: right }
    .asc-lotfen .cf { text-align: center; white-space: nowrap; padding-right: 22px }
    .asc-lotfen .pct { display: inline-block; min-width: 50px; padding: 3px 9px; border-radius: 999px; font-size: 12px; font-weight: 800 }
    .asc-lotfen .pct.haut { background: #dcfce7; color: #15803d }
    .asc-lotfen .pct.moyen { background: #fef3c7; color: #b45309 }
    .asc-lotfen .pct.bas { background: #fee2e2; color: #b91c1c }
    .asc-lotfen .pct.nd { background: #f1f5f9; color: #64748b }
    .asc-lotfen tr.ligne.non .pct { opacity: .5 }
    .asc-lotfen .pied { display: flex; justify-content: flex-end; gap: 10px; padding: 14px 22px; border-top: 1px solid #e2e8f0; background: #fff; box-shadow: 0 -6px 16px rgba(14,31,61,.06) }
    .asc-lotfen .pied .go { border: 0; color: #fff; background: linear-gradient(135deg, #3b82f6, #1B4F9C) }
    .asc-lotfen.zero .pied .go { background: linear-gradient(135deg, #10b981, #0d9488) }
    .asc-lotfen .pied .go:disabled { opacity: .45; cursor: not-allowed }
    .asc-lot.lier { box-shadow: 0 0 0 1px #dbeafe inset }
    .asc-lot.lier::before { background: linear-gradient(#60a5fa, #1B4F9C) }
    .asc-lot.lier .ico { background: linear-gradient(135deg, #eff6ff, #dbeafe); color: #1B4F9C }
    .asc-lot.lier .nb strong { color: #1B4F9C }
    .asc-lot.lier .asc-btn { background: linear-gradient(135deg, #3b82f6, #1B4F9C); box-shadow: 0 6px 16px rgba(27,79,156,.28) }
    .asc-lot.lier .asc-btn:hover { background: linear-gradient(135deg, #2563eb, #143A73); box-shadow: 0 9px 20px rgba(27,79,156,.34) }
    .asc-fin { background: #fff; border: 0; border-radius: 24px; padding: 22px 24px }
    .asc-fin h2 { font-size: 18px; font-weight: 800; margin: 0 0 8px; color: #0E1F3D }
    .asc-fin p { font-size: 13.5px; color: #44536E; margin: 0 0 12px; line-height: 1.6 }
    .asc-fin .liens { display: flex; gap: 10px; flex-wrap: wrap; align-items: center }
    .asc-fin a.asc-btn { text-decoration: none; display: inline-block }
</style>
<asp:Literal ID="litPopupCss" runat="server" />
</asp:Content>

<asp:Content ID="cMain" ContentPlaceHolderID="MainContent" runat="server">
<div class="asc-page">
    <uc:EtapesReprise ID="ucEtapes" runat="server" Etape="2" />

    <section class="boite">
    <div class="asc-head">
        <div class="ico"><i class="ic ic-handshake" aria-hidden="true"></i></div>
        <div>
            <h1>Décider d'un compte du plan comptable<button type="button" class="asc-q" aria-label="Comment fonctionne cette fenêtre" title="Comment fonctionne cette fenêtre"
                onclick="showAppMessage('Chaque compte de l’ancien logiciel encore « à décider » se présente ici avec son solde, les comptes de 60secondes qui lui ressemblent et ce que changerait une mauvaise association. Rien n’est écrit dans votre comptabilité : la décision se range en préparation, comme dans la grille.', 'Décider un par un')">?</button></h1>
            <div class="sub">Étape 2, un compte à la fois : l'assistant propose, vous décidez.
                <a href="CorrespondanceComptes.aspx" target="_top">Voir la grille complète</a></div>
        </div>
    </div>
    <asp:Literal ID="litProgres" runat="server" />
    <%-- Les deux listes se chargent à la demande (?imprimer=…) et s'impriment. --%>
    <div class="asc-imprimer">
        <button type="button" class="asc-btn" onclick="ascImprimer('tous', this)"><i class="ic ic-printer" aria-hidden="true"></i> Imprimer les comptes de QuickBooks</button>
        <button type="button" class="asc-btn" onclick="ascImprimer('zero', this)"><i class="ic ic-printer" aria-hidden="true"></i> Imprimer les comptes à 0 $</button>
    </div>
    </section>

    <asp:HiddenField ID="hfCle" runat="server" />
    <asp:HiddenField ID="hfLotCles" runat="server" ClientIDMode="Static" />

    <%-- Lier d'un coup chaque compte qui a une proposition (même numéro, même nom,
         alias QuickBooks, recommandation de l'IA, ou compte le plus proche de même
         nature). Visible seulement s'il y en a. --%>
    <asp:Panel ID="pnlLier" runat="server" CssClass="asc-lot lier" Visible="false">
        <span class="ico" aria-hidden="true"><svg width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M10 13a5 5 0 0 0 7.54.54l3-3a5 5 0 0 0-7.07-7.07l-1.72 1.71"/><path d="M14 11a5 5 0 0 0-7.54-.54l-3 3a5 5 0 0 0 7.07 7.07l1.71-1.71"/></svg></span>
        <div class="txt">
            <b>Lier d'un coup les comptes qui ont une proposition<button type="button" class="asc-q" aria-label="Comment 60 choisit le compte" title="Comment 60 choisit le compte"
                onclick="showAppMessage('Chacun est lié au compte que 60 met en tête : même numéro, même nom, alias QuickBooks, recommandation de l’IA, ou compte le plus proche de même nature. Ceux sans proposition restent à décider, et chaque liaison se change dans la grille.', 'Lier d’un coup')">?</button></b>
        </div>
        <div class="nb"><strong><asp:Literal ID="litNbLier" runat="server" /></strong><small>compte(s)</small></div>
        <button type="button" class="asc-btn" onclick="ascLot('lier')">Lier automatiquement…</button>
        <asp:Button ID="btnLierTout" runat="server" data-lot="lier" CssClass="asc-cache" Text="Lier" CausesValidation="false" />
        <asp:Literal ID="litLotLier" runat="server" />
    </asp:Panel>

    <%-- Ignorer d'un coup les comptes encore à décider dont le solde est 0 $ et dont
         aucune donnée importée ne se sert. Visible seulement s'il y en a. --%>
    <asp:Panel ID="pnlZero" runat="server" CssClass="asc-lot zero" Visible="false">
        <span class="ico" aria-hidden="true"><svg width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="m7 21-4.3-4.3c-1-1-1-2.5 0-3.4l9.6-9.6c1-1 2.5-1 3.4 0l5.6 5.6c1 1 1 2.5 0 3.4L13 21"/><path d="M22 21H7"/><path d="m5 11 9 9"/></svg></span>
        <div class="txt">
            <b>Faire le ménage des comptes à 0 $<button type="button" class="asc-q zero" aria-label="Quels comptes sont visés" title="Quels comptes sont visés"
                onclick="showAppMessage('Ces comptes n’ont aucun solde et aucune donnée importée (écriture, facture, produit) ne s’en sert : les ignorer ne change rien à votre comptabilité. Ils restent visibles dans la grille et vous pouvez revenir sur la décision.', 'Faire le ménage des comptes à 0 $')">?</button></b>
        </div>
        <div class="nb"><strong><asp:Literal ID="litNbZero" runat="server" /></strong><small>compte(s)</small></div>
        <button type="button" class="asc-btn" onclick="ascLot('zero')">Ignorer automatiquement…</button>
        <asp:Button ID="btnIgnorerZero" runat="server" data-lot="zero" CssClass="asc-cache" Text="Ignorer" CausesValidation="false" />
        <asp:Literal ID="litLotZero" runat="server" />
    </asp:Panel>

    <asp:Panel ID="pnlCarte" runat="server" CssClass="asc-carte">
        <asp:Literal ID="litCarte" runat="server" />
        <div class="asc-actions">
            <asp:Button ID="btnPlusTard" runat="server" CssClass="asc-btn" Text="Plus tard" CausesValidation="false" />
            <div class="droite">
                <asp:Button ID="btnCabinet" runat="server" CssClass="asc-btn" Text="Demander à mon cabinet certifié" CausesValidation="false"
                    OnClientClick="if (!appConfirmClic(this, 'Envoyer ce compte à votre cabinet certifié par courriel, avec le solde et les comptes proposés ? Le compte reste à décider ici.')) { return false; }" />
                <asp:Button ID="btnAssocier" runat="server" CssClass="asc-btn primaire asc-valider" Text="Confirmer mon choix"
                    OnClientClick="if (!ascVerifier()) { return false; }" />
            </div>
        </div>
    </asp:Panel>

    <asp:Panel ID="pnlFin" runat="server" CssClass="asc-fin" Visible="false">
        <asp:Literal ID="litFin" runat="server" />
        <div class="liens">
            <asp:Button ID="btnReprendre" runat="server" CssClass="asc-btn" Text="Reprendre les comptes reportés" CausesValidation="false" Visible="false" />
            <asp:HyperLink ID="hlCreer" runat="server" CssClass="asc-btn primaire" Visible="false" />            <asp:Button ID="btnFermer" runat="server" CssClass="asc-btn" Text="Fermer" Visible="false" CausesValidation="false" OnClientClick="ascFermer(); return false;" />
        </div>
    </asp:Panel>
</div>

<script type="text/javascript">
    // Le choix se lit dans le groupe de boutons radio « cible » ; l'enjeu suit le choix.
    // Choisir une boîte ne lance rien : c'est le bouton qui confirme.
    function ascChoisir(input) {
        var opts = document.querySelectorAll('.asc-opt');
        for (var i = 0; i < opts.length; i++) opts[i].classList.remove('active');
        var opt = input.closest('.asc-opt');
        if (opt) opt.classList.add('active');
        // Le bouton dit ce qui va se passer : lier à tel compte, créer, ou ignorer.
        var btn = document.querySelector('.asc-valider');
        if (btn) {
            var v = input.value;
            btn.value = v === 'CREER' ? 'Créer ce compte'
                      : v === 'IGNORER' ? 'Ignorer ce compte'
                      : 'Lier au compte ' + v;
        }
        var enjeu = document.getElementById('ascEnjeu');
        if (!enjeu) return;
        var texte = opt ? (opt.getAttribute('data-enjeu') || '') : '';
        if (texte) { document.getElementById('ascEnjeuTexte').innerHTML = texte; enjeu.removeAttribute('hidden'); }
        else { enjeu.setAttribute('hidden', 'hidden'); }
    }
    function ascVerifier() {
        var coche = document.querySelector('input[name="cible"]:checked');
        if (!coche) {
            if (window.showAppMessage) { showAppMessage('Choisissez un compte de 60secondes, ou « Créer un nouveau compte », avant d\'associer.', 'Attention'); }
            else { showAppMessage('Choisissez un compte de 60secondes, ou « Créer un nouveau compte », avant d\'associer.'); }
            return false;
        }
        ascAttente();
        return true;
    }
    // Le petit délai de l'envoi : curseur d'attente jusqu'au rechargement de la page.
    function ascAttente() { document.body.classList.add('asc-attente'); }
    // Le message « fait », sous la boîte « Compte dans 60secondes » (à défaut en haut du bilan de fin) : 3 s.
    function ascFait(texte) {
        var poser = function () {
            var ancre = document.querySelector('.asc-choix');
            var m = document.createElement('div');
            m.className = 'asc-fait';
            m.setAttribute('role', 'status');
            m.innerHTML = '<span aria-hidden="true">✓</span><div></div>';
            m.lastChild.textContent = texte;
            if (ancre) ancre.parentNode.insertBefore(m, ancre.nextSibling);
            else {
                var fin = document.querySelector('.asc-fin');
                if (!fin) return;
                fin.insertBefore(m, fin.firstChild);
            }
            setTimeout(function () { m.classList.add('part'); setTimeout(function () { if (m.parentNode) m.parentNode.removeChild(m); }, 500); }, 3000);
        };
        if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', poser); else poser();
    }
    /* « Lier automatiquement » / « Ignorer automatiquement » : une fenêtre liste les
       comptes visés, chacun avec sa case à cocher (tous cochés au départ). Le bouton
       du pied envoie les comptes cochés (hfLotCles, JSON) au bouton serveur du lot. */
    var ASC_LOT = {
        lier: { tpl: 'ascLotLier', btn: 'lier', titre: 'Lier automatiquement les comptes qui ont une proposition',
                sous: 'Chaque compte coché est lié au compte de 60secondes indiqué. La confiance : vert 80 % et plus, jaune 50 à 79 %, rouge sous 50 %. Décochez ceux que vous voulez décider vous-même ; chaque liaison se change ensuite dans la grille.',
                go: function (n) { return n ? 'Lier ' + n + ' compte' + (n > 1 ? 's' : '') : 'Aucun compte coché'; },
                ico: '<svg width="22" height="22" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M10 13a5 5 0 0 0 7.54.54l3-3a5 5 0 0 0-7.07-7.07l-1.72 1.71"/><path d="M14 11a5 5 0 0 0-7.54-.54l-3 3a5 5 0 0 0 7.07 7.07l1.71-1.71"/></svg>' },
        zero: { tpl: 'ascLotZero', btn: 'zero', titre: 'Ignorer automatiquement les comptes à 0 $',
                sous: 'Ces comptes n\'ont aucun solde et aucune donnée importée ne s\'en sert. Chaque compte coché sera ignoré (pas créé dans 60secondes) ; décochez ceux que vous voulez garder.',
                go: function (n) { return n ? 'Ignorer ' + n + ' compte' + (n > 1 ? 's' : '') : 'Aucun compte coché'; },
                ico: '<svg width="22" height="22" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="m7 21-4.3-4.3c-1-1-1-2.5 0-3.4l9.6-9.6c1-1 2.5-1 3.4 0l5.6 5.6c1 1 1 2.5 0 3.4L13 21"/><path d="M22 21H7"/><path d="m5 11 9 9"/></svg>' }
    };
    function ascLot(k) {
        var cfg = ASC_LOT[k], tpl = document.getElementById(cfg.tpl);
        if (!tpl || document.querySelector('.asc-lotfen')) return;
        var v = document.createElement('div');
        v.className = 'asc-lotfen ' + k;
        v.innerHTML = '<div class="fen" role="dialog" aria-modal="true" aria-labelledby="ascLotTitre">' +
            '<div class="tete"><span class="ico" aria-hidden="true">' + cfg.ico + '</span><div><h2 id="ascLotTitre"></h2><p></p></div>' +
            '<button type="button" class="x" aria-label="Fermer">✕</button></div>' +
            '<div class="outils"><button type="button" data-tout="1">Tout cocher</button><button type="button" data-tout="0">Tout décocher</button><span class="compte"></span></div>' +
            '<div class="corps"></div>' +
            '<div class="pied"><button type="button" class="asc-btn annuler">Annuler</button><button type="button" class="asc-btn go"></button></div></div>';
        v.querySelector('h2').textContent = cfg.titre;
        v.querySelector('.tete p').textContent = cfg.sous;
        v.querySelector('.corps').appendChild(tpl.content.cloneNode(true));
        var cases = v.querySelectorAll('.corps input[type=checkbox]'), go = v.querySelector('.go');
        function compter() {
            var n = 0;
            for (var i = 0; i < cases.length; i++) { var c = cases[i]; if (c.checked) n++; c.closest('tr').classList.toggle('non', !c.checked); }
            v.querySelector('.outils .compte').textContent = n + ' sur ' + cases.length + ' coché' + (n > 1 ? 's' : '');
            go.textContent = cfg.go(n); go.disabled = n === 0;
        }
        function fermer() { document.removeEventListener('keydown', echap, true); if (v.parentNode) v.parentNode.removeChild(v); }
        function echap(e) { if (e.key === 'Escape') { e.stopPropagation(); fermer(); } }
        v.addEventListener('change', compter);
        v.querySelector('.corps').addEventListener('click', function (e) {
            if (e.target.tagName === 'INPUT') return;
            var tr = e.target.closest('tr.ligne'); if (!tr) return;
            var c = tr.querySelector('input[type=checkbox]'); c.checked = !c.checked; compter();
        });
        Array.prototype.forEach.call(v.querySelectorAll('[data-tout]'), function (b) {
            b.addEventListener('click', function () { for (var i = 0; i < cases.length; i++) cases[i].checked = b.getAttribute('data-tout') === '1'; compter(); });
        });
        v.querySelector('.x').addEventListener('click', fermer);
        v.querySelector('.annuler').addEventListener('click', fermer);
        // Un clic à côté ne ferme pas la fenêtre : Annuler, ✕ ou Échap.
        go.addEventListener('click', function () {
            var cles = [];
            for (var i = 0; i < cases.length; i++) if (cases[i].checked) cles.push(cases[i].value);
            if (!cles.length) return;
            document.getElementById('hfLotCles').value = JSON.stringify(cles);
            go.disabled = true; ascAttente();
            document.querySelector('[data-lot="' + cfg.btn + '"]').click();
        });
        document.addEventListener('keydown', echap, true);
        document.body.appendChild(v);
        compter();
        go.focus();
    }
    // Imprimer une liste de comptes : elle se charge dans un cadre caché, puis la boîte d'impression s'ouvre.
    function ascImprimer(liste, bouton) {
        var ancien = document.getElementById('ascCadreImpression');
        if (ancien) ancien.parentNode.removeChild(ancien);
        var c = document.createElement('iframe');
        c.id = 'ascCadreImpression';
        c.title = 'Liste à imprimer';
        c.style.cssText = 'position:fixed;right:0;bottom:0;width:0;height:0;border:0;visibility:hidden';
        bouton.disabled = true;
        c.onload = function () {
            bouton.disabled = false;
            var b = null;
            try { b = c.contentDocument.body; } catch (e) { }
            var nb = b ? b.getAttribute('data-nb') : null;
            if (nb === null) { showAppMessage((b && b.getAttribute('data-erreur')) || 'La liste n\'a pas pu être préparée. Rechargez la page, puis réessayez.', 'Impression'); return; }
            if (nb === '0') { showAppMessage(liste === 'zero' ? 'Aucun compte n\'est à 0 $.' : 'Aucun compte n\'a encore été chargé.', 'Impression'); return; }
            c.contentWindow.focus();
            c.contentWindow.print();
        };
        c.src = 'AssocierCompte.aspx?imprimer=' + liste + '&t=' + Date.now();
        document.body.appendChild(c);
    }
    function ascFermer() {
        // Dans la fenêtre par-dessus la grille ou le centre d'importation : c'est le parent qui ferme et se rafraîchit.
        try { if (window.parent && window.parent !== window && window.parent.fermerFenetre) { window.parent.fermerFenetre(); return; } } catch (e) { }
        window.location.href = 'CorrespondanceComptes.aspx';
    }
    document.addEventListener('DOMContentLoaded', function () {
        var coche = document.querySelector('input[name="cible"]:checked');
        if (coche) ascChoisir(coche);
    });
</script>
</asp:Content>
