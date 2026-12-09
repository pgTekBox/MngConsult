<%@ Page Title="Employés" Language="vb" AutoEventWireup="false" MasterPageFile="~/Site.Master"
    CodeBehind="wbfCabTechniciens.aspx.vb" Inherits="MngConsul.wbfCabTechniciens" %>

<asp:Content ID="cTitle" ContentPlaceHolderID="TitleContent" runat="server">
    Employés — Portail comptable
</asp:Content>

<asp:Content ID="cHead" ContentPlaceHolderID="HeadContent" runat="server">
<style>
    /* Comptables et techniciens du cabinet (T379/T380) — confiné sous #tec */
    #tec { color: #0E1F3D }
    #tec .boite { background: #fff; border-radius: 24px; padding: 20px 24px; margin-bottom: 16px }
    #tec .tete { display: flex; align-items: center; gap: 14px }
    #tec .tete .ico { width: 46px; height: 46px; border-radius: 50%; flex: 0 0 46px; background: #E8EDF5; color: #1B4F9C; display: flex; align-items: center; justify-content: center }
    #tec .tete h1 { font-size: 21px; font-weight: 800; margin: 0 }
    #tec .tete .sous { font-size: 13px; color: #44536E; margin-top: 2px }
    #tec .kpis { display: grid; grid-template-columns: repeat(5, minmax(0, 1fr)); gap: 12px; margin-bottom: 16px }
    #tec .kpi { background: #fff; border-radius: 22px; padding: 14px 16px }
    #tec .kpi .lab { font-size: 13px; font-weight: 700; color: #44536E }
    #tec .kpi .val { font-size: 24px; font-weight: 800 }
    #tec .kpi.rouge .val { color: #A3261C }
    #tec h2 { font-size: 16px; font-weight: 800; margin: 0 0 10px }
    #tec .frm { display: grid; grid-template-columns: repeat(5, minmax(0, 1fr)) auto; gap: 10px 12px; align-items: end }
    #tec .frm label { display: block; font-weight: 700; font-size: 12.5px; margin-bottom: 5px }
    #tec .frm input, #tec select { width: 100%; height: 40px; padding: 0 10px; border: 1px solid #D5DDE8; border-radius: 12px; font: inherit; font-size: 14px; background: #fff; color: #0E1F3D; box-sizing: border-box }
    #tec .btn { height: 40px; padding: 0 16px; border: 0; border-radius: 999px; background: #1B4F9C; color: #fff; font: inherit; font-weight: 800; font-size: 13.5px; cursor: pointer; white-space: nowrap }
    #tec .btn:hover { background: #143A73 }
    #tec .btn.sec { background: #E3EBF7; color: #143A73 }
    #tec .tete .imprimer { margin-left: auto; display: inline-flex; align-items: center; gap: 8px }
    #tec .btn.danger { background: #fff; color: #A3261C; border: 1px solid #E8B4AE }
    #tec .btn:disabled { opacity: .55; cursor: default }
    #tec .msg { margin-top: 12px; padding: 10px 14px; border-radius: 12px; font-size: 13.5px; font-weight: 700 }
    #tec .msg.ok { background: #E3F3EA; color: #0F5A3A }
    #tec .msg.err { background: #FDECEA; color: #A3261C }
    #tec .lien { display: flex; gap: 8px; margin-top: 8px }
    #tec .lien input { flex: 1; height: 36px; padding: 0 10px; border: 1px solid #D5DDE8; border-radius: 10px; font-size: 13px; background: #F7F9FC }
    #tec .carte { display: grid; grid-template-columns: 44px minmax(0, 1.4fr) minmax(0, 1fr) minmax(0, 1.6fr) auto; gap: 14px; align-items: center; padding: 14px; border-radius: 16px; background: #F2F5F9; margin-bottom: 8px }
    #tec .av { width: 44px; height: 44px; border-radius: 50%; background: #E3EBF7; color: #143A73; font-weight: 800; display: flex; align-items: center; justify-content: center }
    #tec .nm { font-weight: 800 }
    #tec .em, #tec .pt { font-size: 12.5px; color: #5B6B86 }
    #tec .tag { display: inline-block; font-size: 11.5px; font-weight: 800; padding: 2px 8px; border-radius: 999px; background: #FBF1DC; color: #7A5200; margin-left: 6px }
    #tec .lab2 { font-size: 11.5px; font-weight: 800; color: #5B6B86; text-transform: uppercase; letter-spacing: .03em; margin-bottom: 3px }
    #tec .doss { font-size: 13px; overflow: hidden; text-overflow: ellipsis; white-space: nowrap }
    #tec .charge { font-size: 12.5px; color: #44536E; margin-top: 3px }
    #tec .charge b.r { color: #A3261C }
    #tec .acts { display: flex; gap: 8px }
    #tec .tag.moi { background: #E3EBF7; color: #143A73 }
    #tec h2 .nb { font-weight: 700; color: #5B6B86; font-size: 14px; margin-left: 4px }
    #tec .vide { padding: 14px 4px; color: #44536E; font-weight: 700 }
    #tec .fond { position: fixed; inset: 0; background: rgba(14,31,61,.45); display: none; align-items: flex-start; justify-content: center; padding: 8vh 16px; z-index: 10000; overflow: auto }
    #tec .fond.ouvert { display: flex }
    #tec .fen { width: 100%; max-width: 560px; background: #fff; border-radius: 22px; padding: 20px 22px }
    #tec .fen h3 { margin: 0 0 12px; font-size: 18px; font-weight: 800 }
    #tec .fen .ligne { display: flex; align-items: center; gap: 10px; padding: 8px 4px; border-top: 1px solid #E3E9F1; font-size: 14px; cursor: pointer }
    #tec .fen .ligne input { width: 18px; height: 18px }
    #tec .fen .ligne span.autre { margin-left: auto; font-size: 12px; color: #7A5200 }
    #tec .fen { max-width: 760px }
    #tec .fen .dos { border-top: 1px solid #E3E9F1 }
    #tec .fen .dos .ligne { border-top: 0 }
    #tec .fen .ligne label.nomd { display: flex; align-items: center; gap: 10px; cursor: pointer; flex: 1; min-width: 0 }
    #tec .fen .actbtn { margin-left: 8px; border: 1px solid #D5DDE8; background: #fff; color: #143A73; border-radius: 999px; padding: 4px 10px; font: inherit; font-size: 12px; font-weight: 700; cursor: pointer; white-space: nowrap }
    #tec .fen .actbtn:hover { background: #E3EBF7 }
    #tec .fen .actions { display: grid; grid-template-columns: repeat(2, minmax(0, 1fr)); gap: 4px 12px; padding: 4px 4px 10px 32px }
    #tec .fen .actions label.act { display: flex; align-items: center; gap: 8px; font-size: 13px; cursor: pointer }
    #tec .fen .actions label.act input { width: 16px; height: 16px }
    #tec .fen .actions[hidden], #tec .fen .actbtn[hidden] { display: none }
    #tec .fen .actions label.act { justify-content: space-between }
    #tec .fen .actions label.act select { width: auto; min-width: 150px; flex: 0 0 auto; height: 30px; padding: 0 8px; font-size: 12.5px; border-radius: 8px }
    #tec .fen .actions select[data-niv="aucun"] { background: #FDECEA; color: #A3261C }
    #tec .fen .actions select[data-niv="restreint"] { background: #FBF1DC; color: #7A5200 }
    #tec .fen .actions select[data-niv="complet"] { background: #E3F3EA; color: #0F5A3A }
    #tec .fen > .aide, #tec #tecFenCorps > .aide { font-size: 12px; color: #5B6B86; margin-bottom: 8px }
    #tec .fen .pied { display: flex; justify-content: flex-end; gap: 8px; margin-top: 14px }
    #tec .crayon { width: 40px; height: 40px; border-radius: 50%; border: 1px solid #D5DDE8; background: #fff; color: #1B4F9C; cursor: pointer; display: inline-flex; align-items: center; justify-content: center }
    #tec .crayon:hover { background: #E3EBF7 }
    #tec .lienguide { border: 0; background: none; padding: 0; color: #1B4F9C; font-weight: 700; text-decoration: underline; cursor: pointer; font-size: 12px }
    #tec .guide { background: #F4F7FB; border: 1px solid #DCE3EC; border-radius: 12px; padding: 10px 12px; margin: 0 0 10px; font-size: 12.5px; color: #24324A; max-height: 46vh; overflow: auto }
    #tec .guide .gtitre { font-weight: 800; margin-bottom: 4px }
    #tec .guide .gniv { margin: 0 0 10px; padding-left: 18px }
    #tec .guide .gniv li { margin: 2px 0 }
    #tec .guide .gtab { width: 100%; border-collapse: collapse }
    #tec .guide .gtab th { text-align: left; font-size: 11px; text-transform: uppercase; letter-spacing: .03em; color: #44536E; padding: 4px 6px; border-bottom: 1px solid #DCE3EC }
    #tec .guide .gtab td { vertical-align: top; padding: 6px; border-bottom: 1px solid #E8EDF3 }
    #tec .guide .gtab td:first-child { white-space: nowrap }
    #tec .guide .gnote { margin-top: 8px; color: #5B6B86 }
    #tec .guide .gchamps { margin: 0; padding-left: 18px }
    #tec .guide .gchamps li { margin: 4px 0 }
    #tecEdCorps .lienguide { margin-bottom: 4px }
    #tecEdCorps .guide { margin-top: 6px }
    #tecEdCorps .niveauAide { background: #EEF3FA; border-radius: 10px; padding: 8px 10px; font-size: 12.5px; color: #24324A }
    #tec .act .qi { display: inline-flex; width: 15px; height: 15px; border-radius: 50%; background: #E3EBF7; color: #1B4F9C; font-size: 10px; font-style: normal; font-weight: 800; align-items: center; justify-content: center; cursor: help; vertical-align: 1px }
    #tec .crayon.retirer { color: #A3261C; border-color: #E8B4AE }
    #tec .crayon.retirer:hover { background: #FDECEA }
    #tecEdCorps .retrait { border-top: 1px solid #E3E9F1; padding-top: 12px }
    #tecEdCorps .retrait .btn.danger { background: #fff; color: #A3261C; border: 1px solid #E8B4AE }
    #tec .carte.off { opacity: .6 }
    /* Groupes par rôle : administrateurs, superviseurs, autres employés */
    #tec .grp { display: flex; align-items: baseline; gap: 10px; margin: 18px 0 8px; padding-bottom: 6px; border-bottom: 2px solid #E3E9F1 }
    #tec .grp:first-of-type { margin-top: 4px }
    #tec .grp .gt { font-size: 14.5px; font-weight: 800 }
    #tec .grp .gt .nb { font-weight: 700; color: #5B6B86; margin-left: 4px }
    #tec .grp .ga { font-size: 12.5px; color: #5B6B86 }
    #tec .grp.admin { border-color: #1B4F9C } #tec .grp.admin .gt { color: #143A73 }
    #tec .grp.sup { border-color: #2E8B57 } #tec .grp.sup .gt { color: #0F5A3A }
    #tec .grp.autre { border-color: #B8C3D3 } #tec .grp.autre .gt { color: #44536E }
    #tec .carte.g-admin { border-left: 5px solid #1B4F9C; background: #EEF3FA }
    #tec .carte.g-sup { border-left: 5px solid #2E8B57; background: #EEF7F1 }
    #tec .carte.g-autre { border-left: 5px solid #B8C3D3 }
    #tec .carte.g-admin .av { background: #1B4F9C; color: #fff }
    #tec .carte.g-sup .av { background: #2E8B57; color: #fff }
    #tec .rolePuce { display: inline-block; font-size: 12px; font-weight: 800; padding: 2px 9px; border-radius: 999px }
    #tec .rolePuce.admin { background: #DCE7F7; color: #143A73 }
    #tec .rolePuce.sup { background: #DDF1E4; color: #0F5A3A }
    #tec .rolePuce.autre { background: #E8EDF3; color: #44536E }
    #tec .tag.off { background: #ECEFF3; color: #44536E }
    #tec .tag.sansrecup { margin-left: 0; background: #FDECEA; color: #A3261C }
    #tec .fen .grille { display: grid; grid-template-columns: 1fr 1fr; gap: 12px 14px }
    #tec .fen .grille .large { grid-column: 1 / -1 }
    #tec .fen .grille label { display: block; font-weight: 700; font-size: 12.5px; margin-bottom: 5px }
    #tec .fen .grille input[type=text], #tec .fen .grille input[type=email] { width: 100%; height: 40px; padding: 0 10px; border: 1px solid #D5DDE8; border-radius: 12px; font: inherit; font-size: 14px; box-sizing: border-box }
    #tec .fen .grille input:disabled, #tec select:disabled { background: #F2F5F9; color: #7A879C }
    #tec .fen .grille label.coche { display: flex; align-items: center; gap: 8px; font-size: 14px; cursor: pointer }
    #tec .fen .grille label.coche input { width: 18px; height: 18px }
    #tec .fen .aide { font-size: 12px; color: #5B6B86; margin-top: 4px }
    #tec .fen .aide.alerte { color: #8A4B00; font-weight: 700 }
    #tec .fen .grille .mdp { border-top: 1px solid #E3E9F1; padding-top: 12px }
    #tec .invtete { display: flex; align-items: center; justify-content: space-between; gap: 12px }
    #tec .invtete h2 { margin: 0 }
</style>
</asp:Content>

<asp:Content ID="cMain" ContentPlaceHolderID="MainContent" runat="server">
<div id="tec">
    <section class="boite">
        <div class="tete">
            <div class="ico"><svg aria-hidden="true" width="22" height="22" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><circle cx="9" cy="8" r="3.5"/><path d="M2.5 20c.8-3.6 3.4-5.5 6.5-5.5s5.7 1.9 6.5 5.5"/><path d="M17 11l1.5 1.5L22 9"/></svg></div>
            <div><h1 id="tecTitre"></h1><div class="sous" id="tecSous"></div></div>
            <button type="button" class="btn sec imprimer" id="tecImprimer" onclick="tecLancerImpression(0)" data-lecture="1"></button>
        </div>
    </section>
    <div class="kpis" id="tecKpis"></div>
    <section class="boite" id="tecInvite" hidden></section>
    <section class="boite" id="tecListe"></section>

    <div class="fond" id="tecFond" onclick="if (event.target === this) tecFermer();">
        <div class="fen" role="dialog" aria-modal="true">
            <h3 id="tecFenTitre"></h3>
            <div id="tecFenCorps"></div>
            <div id="tecFenMsg"></div>
            <div class="pied">
                <button type="button" class="btn sec" id="tecFenFermer" onclick="tecFermer()"></button>
                <button type="button" class="btn" id="tecFenOk" onclick="tecEnregistrerDossiers()"></button>
            </div>
        </div>
    </div>


    <div class="fond" id="tecNouv" onclick="if (event.target === this) tecNvFermer();">
        <div class="fen" role="dialog" aria-modal="true" aria-labelledby="tecNvTitre">
            <h3 id="tecNvTitre"></h3>
            <div id="tecNvCorps"></div>
            <div id="tecNvMsg"></div>
            <div class="pied">
                <button type="button" class="btn sec" id="tecNvFermerBtn" onclick="tecNvFermer()"></button>
                <button type="button" class="btn" id="tecNvOk" onclick="tecInviter()"></button>
            </div>
        </div>
    </div>
    <div class="fond" id="tecEdit" onclick="if (event.target === this) tecEdFermer();">
        <div class="fen" role="dialog" aria-modal="true" aria-labelledby="tecEdTitre">
            <h3 id="tecEdTitre"></h3>
            <div id="tecEdCorps"></div>
            <div id="tecEdMsg"></div>
            <div class="pied">
                <button type="button" class="btn sec" id="tecEdFermerBtn" onclick="tecEdFermer()"></button>
                <button type="button" class="btn" id="tecEdOk" onclick="tecEdEnregistrer()"></button>
            </div>
        </div>
    </div>
</div>

<script type="text/javascript">
    var TEC = <asp:Literal ID="litData" runat="server" />;
    var TL = <asp:Literal ID="litLabels" runat="server" />;
    var tecMembre = 0;

    function tEsc(s) { return String(s == null ? '' : s).replace(/[&<>"']/g, function (c) { return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]; }); }
    function tFmt(s, a) { return String(s).replace('{0}', a); }
    function tInit(nom) { var p = String(nom || '?').split(/[\s-]+/).filter(Boolean); return ((p[0] || '?')[0] + (p.length > 1 ? p[p.length - 1][0] : '')).toUpperCase(); }
    async function tPost(data) {
        var body = Object.keys(data).map(function (k) { return k + '=' + encodeURIComponent(data[k]); }).join('&');
        var r = await fetch(location.pathname, { method: 'POST', headers: { 'Content-Type': 'application/x-www-form-urlencoded' }, body: body, credentials: 'same-origin' });
        try { return await r.json(); } catch (e) { return { ok: false, erreur: TL.erreur }; }
    }
    // Superviseurs possibles (T392 : tout le monde), sans l'employé lui-même
    function tSupOptions(sel, exclu) {
        return '<option value="">' + tEsc(TL.aucunSup) + '</option>' + TEC.sups.filter(function (s) { return s.id !== exclu; }).map(function (s) {
            return '<option value="' + s.id + '"' + (s.id === sel ? ' selected' : '') + '>' + tEsc(s.nom) + '</option>';
        }).join('');
    }

    function tRoleNom(r) { return r === 'admin' ? TL.rAdmin : r === 'solo' ? TL.rSolo : r === 'technicien' ? TL.rTech : TL.rEmploye; }
    // Les rôles du cabinet (T382) : value = Id du rôle, data-acces = niveau d'accès
    function tRoleOptions(selId) {
        return TEC.roles.map(function (o) {
            return '<option value="' + o.id + '" data-acces="' + o.acces + '"' + (o.id === selId ? ' selected' : '') + '>' + tEsc(o.nom) + '</option>';
        }).join('');
    }
    function tAcces(idSel) { var s = document.getElementById(idSel), o = s && s.options[s.selectedIndex]; return o ? (o.getAttribute('data-acces') || o.value) : ''; }
    function tRoleDefaut() { var r = TEC.roles.find(function (x) { return x.acces !== 'admin'; }) || TEC.roles[0]; return r ? r.id : 0; }
    function tMembre(id) { return TEC.membres.find(function (t) { return t.id === id; }); }

    // Groupe d'un membre : administrateurs (admin, solo), superviseurs (employé), autres (accès restreint)
    function tGroupe(x) { return (x.role === 'admin' || x.role === 'solo') ? 'admin' : x.role === 'technicien' ? 'autre' : 'sup'; }
    function tCarte(x) {
        var tech = x.role === 'technicien';
        var second = tech
            ? '<div class="lab2" style="margin-top:8px">' + tEsc(TL.superviseur) + '</div><div>' + tEsc(x.supNom || '—') + '</div>' +
              (x.nbTechs ? '<div class="lab2" style="margin-top:8px">' + tEsc(TL.supervise) + '</div><div>' + x.nbTechs + '</div>' : '')
            : '<div class="lab2" style="margin-top:8px">' + tEsc(TL.supervise) + '</div><div>' + x.nbTechs + '</div>';
        var grp = tGroupe(x);
        return '<div class="carte g-' + grp + (x.inactif ? ' off' : '') + '"><div class="av">' + tEsc(tInit(x.nom)) + '</div>' +
             '<div><div class="nm">' + tEsc(x.nom) + (x.moi ? '<span class="tag moi">' + tEsc(TL.moi) + '</span>' : '') +
             (x.attente ? '<span class="tag">' + tEsc(TL.attente) + '</span>' : '') +
             (x.inactif ? '<span class="tag off">' + tEsc(TL.inactif) + '</span>' : '') + '</div>' +
             '<div class="em">' + tEsc(x.email) + '</div>' +
             '<div class="pt">' + (x.recup ? tEsc(TL.recupLab) + ' : ' + tEsc(x.recup) : '<span class="tag sansrecup">' + tEsc(TL.sansRecup) + '</span>') + '</div>' +
             '<div class="pt">' + tEsc(TL.connexion) + ' : ' + tEsc(x.connexion || TL.jamais) + '</div></div>' +
             '<div><div class="lab2">' + tEsc(TL.role) + '</div><div><span class="rolePuce ' + grp + '">' + tEsc(x.role === 'solo' ? TL.rSolo : (x.roleNom || tRoleNom(x.role))) + '</span></div>' + second + '</div>' +
             '<div><div class="lab2">' + tEsc(TL.dossiers) + ' (' + x.nbDossiers + ')</div>' +
             '<div class="doss" title="' + tEsc(x.dossiers) + '">' + tEsc(x.dossiers || TL.aucunDossier) + '</div>' +
             '<div class="charge">' + x.taches + ' ' + tEsc(TL.taches) + (x.retard ? ' · <b class="r">' + x.retard + ' ' + tEsc(TL.retard) + '</b>' : '') + '</div></div>' +
             '<div class="acts">' + '<button type="button" class="crayon" data-lecture="1" title="' + tEsc(TL.imprimerUn) + '" aria-label="' + tEsc(TL.imprimerUn) + '" onclick="tecLancerImpression(' + x.id + ')">' +
                '<svg width="17" height="17" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M6 9V3h12v6"/><rect x="3" y="9" width="18" height="8" rx="2"/><path d="M6 14h12v7H6z"/></svg></button>' + (TEC.gerer
                ? '<button type="button" class="btn sec" onclick="tecDossiers(' + x.id + ')">' + tEsc(TL.gererDossiers) + '</button>' +
                  '<button type="button" class="crayon" title="' + tEsc(TL.modifier) + '" aria-label="' + tEsc(TL.modifier) + '" onclick="tecModifier(' + x.id + ')">' +
                  '<svg width="17" height="17" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M12 20h9"/><path d="M16.5 3.5a2.1 2.1 0 0 1 3 3L7 19l-4 1 1-4Z"/></svg></button>' +
                  (x.moi ? '' : '<button type="button" class="crayon retirer" title="' + tEsc(TL.retirerTitre) + '" aria-label="' + tEsc(TL.retirerTitre) + '" onclick="tecRetirer(' + x.id + ')">' +
                  '<svg width="17" height="17" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M16 21v-2a4 4 0 0 0-4-4H6a4 4 0 0 0-4 4v2"/><circle cx="9" cy="7" r="4"/><path d="M17 11h6"/></svg></button>')
                : '') + '</div></div>';
    }

    // Impression directe : le rapport est chargé dans un cadre caché de la page,
    // puis le dialogue d'impression du navigateur s'ouvre (pas de nouvel onglet).
    var tecImpEnCours = false;
    function tecLancerImpression(id) {   // pas « tecImprimer » : c'est l'id du bouton (le <form> le masquerait dans onclick)
        if (tecImpEnCours) return;
        tecImpEnCours = true;
        var ancien = document.getElementById('tecCadreImp');
        if (ancien) ancien.parentNode.removeChild(ancien);
        var f = document.createElement('iframe');
        f.id = 'tecCadreImp';
        f.setAttribute('aria-hidden', 'true');
        f.style.cssText = 'position:fixed;right:0;bottom:0;width:0;height:0;border:0;visibility:hidden';
        f.onload = function () {
            try {
                f.contentWindow.focus();
                f.contentWindow.print();
            } catch (e) {
                window.open(f.src.replace('&cadre=1', ''), '_blank');   // repli : la page du rapport
            }
            tecImpEnCours = false;
        };
        f.src = 'wbfCabTechniciens.aspx?imprimer=1&cadre=1' + (id ? '&id=' + id : '');
        document.body.appendChild(f);
    }

    // Fenêtre « Modifier le membre »
    var tecEditId = 0;
    function tecModifier(id) {
        var x = tMembre(id); if (!x) return;
        tecEditId = id;
        var solo = x.role === 'solo';
        // Seul administrateur actif du cabinet : il ne peut ni changer de niveau ni être désactivé (T384)
        var dernierAdmin = (x.role === 'admin' || solo) && !x.attente && !x.inactif &&
            TEC.membres.filter(function (m) { return (m.role === 'admin' || m.role === 'solo') && !m.attente && !m.inactif; }).length <= 1;
        document.getElementById('tecEdTitre').textContent = tFmt(TL.modifierTitre, x.nom);
        document.getElementById('tecEdFermerBtn').textContent = TL.fermer;
        document.getElementById('tecEdOk').textContent = TL.enregistrer;
        document.getElementById('tecEdCorps').innerHTML =
            '<button type="button" class="lienguide" id="tecEdGuideBtn" onclick="tecEdGuide()">' + tEsc(TL.edGuideLien) + '</button>' +
            '<div class="guide" id="tecEdGuide" hidden>' + tecEdGuideHtml() + '</div>' +
            '<div class="grille">' +
            '<div><label for="tecEdPrenom">' + tEsc(TL.prenom) + '</label><input type="text" id="tecEdPrenom" value="' + tEsc(x.prenom) + '" /></div>' +
            '<div><label for="tecEdNom">' + tEsc(TL.nom) + '</label><input type="text" id="tecEdNom" value="' + tEsc(x.nomFam) + '" /></div>' +
            '<div class="large"><label for="tecEdEmail">' + tEsc(TL.courriel) + '</label><input type="email" id="tecEdEmail" value="' + tEsc(x.email) + '"' + (x.moi ? ' disabled' : '') + ' />' +
                (x.moi ? '<div class="aide">' + tEsc(TL.emailMoi) + '</div>' : '') + '</div>' +
            '<div class="large"><label for="tecEdRecup">' + tEsc(TL.courrielPerso) + ' *</label><input type="email" id="tecEdRecup" value="' + tEsc(x.recup) + '" />' +
                '<div class="aide">' + tEsc(TL.courrielPersoAide) + '</div></div>' +
            '<div><label for="tecEdRole">' + tEsc(TL.role) + '</label>' + (solo
                ? '<select id="tecEdRole" disabled><option value="solo">' + tEsc(TL.rSolo) + '</option></select>'
                : '<select id="tecEdRole" onchange="tecEdRoleChange()">' + tRoleOptions(x.roleId) + '</select>') +
                (dernierAdmin ? '<div class="aide alerte">' + tEsc(TL.dernierAdmin) + '</div>' : '') + '</div>' +
            '<div><label for="tecEdSup">' + tEsc(TL.superviseur) + '</label><select id="tecEdSup">' + tSupOptions(x.sup, x.guid) + '</select>' +
                '<div class="aide" id="tecEdSupAide"></div></div>' +
            '<div class="large"><div class="niveauAide" id="tecEdNiveau"></div></div>' +
            '<div class="large"><label class="coche"><input type="checkbox" id="tecEdActif"' + (!x.inactif && !x.attente ? ' checked' : '') +
                (x.attente || x.moi || dernierAdmin ? ' disabled' : '') + ' /> ' + tEsc(TL.actif) + '</label>' +
                '<div class="aide">' + tEsc(x.attente ? TL.actifAttente : TL.actifAide) + '</div></div>' +
            '<div class="large mdp"><label>' + tEsc(TL.mdp) + '</label>' +
                '<button type="button" class="btn sec" id="tecEdMdp" onclick="tecEdMotDePasse()"' + (x.inactif ? ' disabled' : '') + '>' + tEsc(TL.mdpEnvoyer) + '</button>' +
                '<div class="aide">' + tEsc(x.attente ? TL.mdpAideAttente : TL.mdpAide) + '</div><div id="tecEdMdpMsg"></div></div>' +
            (x.moi || dernierAdmin ? '' : '<div class="large retrait"><button type="button" class="btn danger" onclick="tecRetirer(' + x.id + ')">' + tEsc(TL.retirerTitre) + '</button>' +
                '<div class="aide">' + tEsc(TL.retirerAide) + '</div></div>') +
            '</div>';
        document.getElementById('tecEdMsg').innerHTML = '';
        if (dernierAdmin) Array.prototype.forEach.call(document.querySelectorAll('#tecEdRole option'), function (o) { if (o.getAttribute('data-acces') !== 'admin') o.disabled = true; });
        tecEdRoleChange();
        document.getElementById('tecEdit').classList.add('ouvert');
        document.getElementById('tecEdPrenom').focus();
    }
    function tecEdRoleChange() {
        var s = document.getElementById('tecEdSup'), a = tAcces('tecEdRole');
        s.disabled = a !== 'technicien';
        var n = document.getElementById('tecEdNiveau');
        if (n) n.textContent = (a === 'admin' || a === 'solo') ? TL.edNivAdmin : a === 'technicien' ? TL.edNivTech : TL.edNivSup;
        var sa = document.getElementById('tecEdSupAide');
        if (sa) sa.textContent = a === 'technicien' ? TL.edSupAide : TL.edSupInactif;
    }
    // Aide de la fenêtre Modifier : guide dépliable, champ par champ.
    function tecEdGuideHtml() {
        var ch = [[TL.edGNom, TL.edGNomT], [TL.edGCourriel, TL.edGCourrielT], [TL.edGRecup, TL.edGRecupT], [TL.edGRole, TL.edGRoleT],
                  [TL.edGSup, TL.edGSupT], [TL.edGActif, TL.edGActifT], [TL.edGMdp, TL.edGMdpT], [TL.edGRetirer, TL.edGRetirerT], [TL.edGDossiers, TL.edGDossiersT]];
        return '<ul class="gchamps">' + ch.map(function (c) { return '<li><b>' + tEsc(c[0]) + '</b> — ' + tEsc(c[1]) + '</li>'; }).join('') + '</ul>';
    }
    function tecEdGuide() {
        var g = document.getElementById('tecEdGuide'), b = document.getElementById('tecEdGuideBtn');
        g.hidden = !g.hidden;
        b.textContent = g.hidden ? TL.edGuideLien : TL.guideMasquer;
    }
    async function tecEdEnregistrer() {
        var b = document.getElementById('tecEdOk'); b.disabled = true;
        var d = await tPost({ op: 'modifier', id: tecEditId,
            prenom: document.getElementById('tecEdPrenom').value, nom: document.getElementById('tecEdNom').value,
            email: document.getElementById('tecEdEmail').value, recup: document.getElementById('tecEdRecup').value, roleId: document.getElementById('tecEdRole').value,
            sup: document.getElementById('tecEdSup').value, actif: document.getElementById('tecEdActif').checked ? '1' : '0' });
        b.disabled = false;
        if (!d.ok) { document.getElementById('tecEdMsg').innerHTML = '<div class="msg err">' + tEsc(d.erreur) + '</div>'; return; }
        location.reload();
    }
    function tecEdFermer() { document.getElementById('tecEdit').classList.remove('ouvert'); }
    async function tecEdMotDePasse() {
        var x = tMembre(tecEditId); if (!x) return;
        var m = document.getElementById('tecEdMdpMsg'); m.innerHTML = '';
        // Le lien part au courriel de récupération : celui de la fenêtre (même pas encore enregistré)
        var champ = document.getElementById('tecEdRecup');
        var recup = (champ && champ.value.trim()) || x.recup || '';
        if (!recup) { m.innerHTML = '<div class="msg err">' + tEsc(TL.mdpSansRecup) + '</div>'; if (champ) champ.focus(); return; }
        if (!(await appConfirm(tFmt(TL.mdpConf, recup)))) return;
        var b = document.getElementById('tecEdMdp');
        b.disabled = true;
        var d = await tPost({ op: 'motdepasse', id: tecEditId, recup: recup });
        b.disabled = false;
        if (!d.ok) { m.innerHTML = '<div class="msg err">' + tEsc(d.erreur) + '</div>'; return; }
        m.innerHTML = '<div class="msg ok">' + tEsc(d.message) + '<div class="lien"><input type="text" readonly value="' + tEsc(d.lien) + '" onclick="this.select()" />' +
            '<button type="button" class="btn sec" onclick="navigator.clipboard.writeText(this.previousSibling.value)">' + tEsc(TL.copier) + '</button></div></div>';
    }

    function tecPeindre() {
        document.getElementById('tecTitre').textContent = TL.titre;
        document.getElementById('tecImprimer').textContent = '🖨 ' + TL.imprimer;
        document.getElementById('tecImprimer').title = TL.imprimerTip;
        document.getElementById('tecSous').textContent = TL.sous;
        // Tout le monde est un employé : une seule liste, triée par nom (le rôle reste affiché sur la fiche)
        var tous = TEC.membres.slice().sort(function (a, b) { return String(a.nom).localeCompare(String(b.nom), 'fr', { sensitivity: 'base' }); });
        var att = tous.filter(function (x) { return x.attente; }).length;
        var tac = tous.reduce(function (s, x) { return s + x.taches; }, 0);
        var ret = tous.reduce(function (s, x) { return s + x.retard; }, 0);
        var sansRecup = tous.filter(function (x) { return !x.recup; }).length;
        document.getElementById('tecKpis').innerHTML =
            [[TL.kEmployes, tous.length, ''], [TL.kAttente, att, ''], [TL.kTaches, tac, ''], [TL.kRetard, ret, ret > 0 ? 'rouge' : ''], [TL.kSansRecup, sansRecup, sansRecup > 0 ? 'rouge' : '']]
            .map(function (k) { return '<div class="kpi ' + k[2] + '"><div class="lab">' + tEsc(k[0]) + '</div><div class="val">' + k[1] + '</div></div>'; }).join('');

        var inv = document.getElementById('tecInvite');
        if (TEC.gerer) {
            inv.hidden = false;
            inv.innerHTML = '<div class="invtete"><div><h2>' + tEsc(TL.inviter) + '</h2><div class="pt">' + tEsc(TL.nouvSous) + '</div></div>' +
                '<button type="button" class="btn" onclick="tecNouveau()">+ ' + tEsc(TL.nouveau) + '</button></div><div id="tecInvMsg"></div>';
        }

        // En haut les administrateurs, puis les superviseurs, puis les autres employés (chaque groupe trié par nom)
        var groupes = [['admin', TL.grpAdmin, TL.grpAdminAide], ['sup', TL.grpSup, TL.grpSupAide], ['autre', TL.grpAutres, TL.grpAutresAide]];
        document.getElementById('tecListe').innerHTML =
            '<h2>' + tEsc(TL.secEmployes) + '<span class="nb">(' + tous.length + ')</span></h2>' +
            (tous.length ? groupes.map(function (g) {
                var m = tous.filter(function (x) { return tGroupe(x) === g[0]; });
                if (!m.length) return '';
                return '<div class="grp ' + g[0] + '"><span class="gt">' + tEsc(g[1]) + '<span class="nb">(' + m.length + ')</span></span><span class="ga">' + tEsc(g[2]) + '</span></div>' +
                    m.map(tCarte).join('');
            }).join('') : '<div class="vide">' + tEsc(TL.videEmployes) + '</div>');
    }

    // Fenêtre « Nouveau membre » : courriel par défaut prenom.nom@60sec.ca (T383)
    var tecCourrielManuel = false, tecSuggTimer = null;
    function tecNouveau() {
        tecCourrielManuel = false;
        document.getElementById('tecNvTitre').textContent = TL.nouveau;
        document.getElementById('tecNvFermerBtn').textContent = TL.fermer;
        document.getElementById('tecNvOk').textContent = TL.envoyer;
        document.getElementById('tecNvCorps').innerHTML =
            '<div class="grille">' +
            '<div><label for="tecPrenom">' + tEsc(TL.prenom) + '</label><input type="text" id="tecPrenom" oninput="tecSuggerer()" /></div>' +
            '<div><label for="tecNom">' + tEsc(TL.nom) + '</label><input type="text" id="tecNom" oninput="tecSuggerer()" /></div>' +
            '<div class="large"><label for="tecEmail">' + tEsc(TL.courriel60) + '</label><input type="email" id="tecEmail" oninput="tecCourrielManuel = true; tecBoiteEtat()" />' +
                '<div class="aide">' + tEsc(TL.courriel60Aide) + '</div></div>' +
            '<div class="large"><label class="coche"><input type="checkbox" id="tecBoite" checked /> ' + tEsc(TL.creerBoite) + '</label>' +
                '<div class="aide">' + tEsc(TL.creerBoiteAide) + '</div></div>' +
            '<div class="large"><label for="tecPerso">' + tEsc(TL.courrielPerso) + ' *</label><input type="email" id="tecPerso" />' +
                '<div class="aide">' + tEsc(TL.courrielPersoAide) + '</div></div>' +
            '<div><label for="tecRoleInv">' + tEsc(TL.role) + '</label><select id="tecRoleInv" onchange="tecRoleInvChange()">' + tRoleOptions(tRoleDefaut()) + '</select></div>' +
            '<div><label for="tecSup">' + tEsc(TL.superviseur) + '</label><select id="tecSup" disabled>' + tSupOptions('') + '</select></div>' +
            '</div>';
        document.getElementById('tecNvMsg').innerHTML = '';
        document.getElementById('tecNouv').classList.add('ouvert');
        document.getElementById('tecPrenom').focus();
    }
    function tecSuggerer() {
        if (tecCourrielManuel) return;
        clearTimeout(tecSuggTimer);
        tecSuggTimer = setTimeout(async function () {
            var pr = document.getElementById('tecPrenom').value.trim(), nm = document.getElementById('tecNom').value.trim();
            if (!pr && !nm) { document.getElementById('tecEmail').value = ''; return; }
            var d = await tPost({ op: 'suggerer', prenom: pr, nom: nm });
            if (d.ok && !tecCourrielManuel) { document.getElementById('tecEmail').value = d.email; tecBoiteEtat(); }
        }, 300);
    }
    function tecBoiteEtat() {
        var e = document.getElementById('tecEmail').value.trim().toLowerCase(), c = document.getElementById('tecBoite');
        var est = /@60sec\.ca$/.test(e);
        c.disabled = !est; if (!est) c.checked = false;
    }
    function tecNvFermer() { document.getElementById('tecNouv').classList.remove('ouvert'); }

    function tecRoleInvChange() {
        var s = document.getElementById('tecSup');
        s.disabled = tAcces('tecRoleInv') !== 'technicien';
        if (s.disabled) s.value = '';
    }

    async function tecInviter() {
        var b = document.getElementById('tecNvOk'), m = document.getElementById('tecNvMsg');
        b.disabled = true; m.innerHTML = '';
        var d = await tPost({ op: 'invite', prenom: document.getElementById('tecPrenom').value, nom: document.getElementById('tecNom').value,
                              email: document.getElementById('tecEmail').value, emailPerso: document.getElementById('tecPerso').value,
                              boite: document.getElementById('tecBoite').checked ? '1' : '0',
                              roleId: document.getElementById('tecRoleInv').value, sup: document.getElementById('tecSup').value });
        b.disabled = false;
        if (!d.ok) { m.innerHTML = '<div class="msg err">' + tEsc(d.erreur) + '</div>'; return; }
        try { sessionStorage.setItem('tecLien', JSON.stringify({ lien: d.lien, dest: d.dest, boite: d.boite })); } catch (e) { }
        location.reload();
    }

    async function tecRole(id, sel) {
        var x = tMembre(id);
        if (!x) return;
        if (!(await appConfirm(tFmt(TL.confRole, x.nom)))) { sel.value = x.role; return; }
        sel.disabled = true;
        var d = await tPost({ op: 'role', id: id, role: sel.value });
        sel.disabled = false;
        if (!d.ok) { showAppMessage(d.erreur); sel.value = x.role; return; }
        location.reload();
    }

    async function tecSup(id, sel) {
        sel.disabled = true;
        var d = await tPost({ op: 'sup', id: id, sup: sel.value });
        sel.disabled = false;
        if (!d.ok) { showAppMessage(d.erreur); return; }
        var x = tMembre(id); if (x) x.sup = sel.value;
    }

    async function tecRetirer(id) {
        var x = tMembre(id);
        if (!x || !(await appConfirm(tFmt(TL.confRetirer, x.nom), { danger: true }))) return;
        var d = await tPost({ op: 'retirer', id: id });
        if (!d.ok) { showAppMessage(d.erreur); return; }
        showAppMessage(d.message, null, function () { location.reload(); });
    }

    // « Gérer les dossiers » : dossiers confiés + niveau d'accès par action (T393/T394).
    // Les niveaux viennent du catalogue T338 (Aucun / Restreint / Complet, extensible).
    var tecCatalogue = [], tecNiveauxCat = [], tecActionsInit = {};
    function tecLireNiveaux(guid) {
        return Array.prototype.map.call(document.querySelectorAll('#act-' + guid + ' select'), function (s) {
            return s.getAttribute('data-action') + ':' + s.value;
        });
    }
    function tecResumeActions(guid) {
        var sels = document.querySelectorAll('#act-' + guid + ' select');
        var compte = {};
        Array.prototype.forEach.call(sels, function (s) { compte[s.value] = (compte[s.value] || 0) + 1; });
        if ((compte['complet'] || 0) === sels.length) return TL.actionsToutes;
        return tecNiveauxCat.filter(function (n) { return compte[n.code]; })
                            .map(function (n) { return compte[n.code] + ' × ' + n.nom; }).join(' · ');
    }
    function tecMajResume(guid) {
        var r = document.getElementById('res-' + guid); if (r) r.textContent = tecResumeActions(guid);
        Array.prototype.forEach.call(document.querySelectorAll('#act-' + guid + ' select'), function (s) { s.setAttribute('data-niv', s.value); });
    }
    function tecBasculerActions(guid) {
        var z = document.getElementById('act-' + guid); if (z) z.hidden = !z.hidden;
    }
    function tecMajLigne(cb) {
        var b = document.getElementById('btn-' + cb.value); if (b) b.hidden = !cb.checked;
        var z = document.getElementById('act-' + cb.value); if (z && !cb.checked) z.hidden = true;
    }

    async function tecDossiers(id) {
        tecMembre = id;
        var x = tMembre(id);
        document.getElementById('tecFenTitre').textContent = tFmt(TL.dossiersDe, x ? x.nom : '');
        document.getElementById('tecFenFermer').textContent = TL.fermer;
        document.getElementById('tecFenOk').textContent = TL.enregistrer;
        document.getElementById('tecFenMsg').innerHTML = '';
        document.getElementById('tecFenCorps').innerHTML = '<div class="vide">' + tEsc(TL.chargement) + '</div>';
        document.getElementById('tecFond').classList.add('ouvert');
        var d = await tPost({ op: 'dossiers', id: id });
        if (!d.ok) { document.getElementById('tecFenMsg').innerHTML = '<div class="msg err">' + tEsc(d.erreur) + '</div>'; return; }
        tecCatalogue = d.catalogue || []; tecNiveauxCat = d.niveauxCat || []; tecActionsInit = {};
        var noms = {}; tecCatalogue.forEach(function (c) { noms[c.code] = c.nom; });
        // Un administrateur du cabinet n'est jamais restreint
        var limitable = !x || x.role !== 'admin';
        document.getElementById('tecFenCorps').innerHTML = (limitable ? '<div class="aide">' + tEsc(TL.actionsAide) +
                ' <button type="button" class="lienguide" id="tecGuideBtn" onclick="tecGuide()">' + tEsc(TL.guideLien) + '</button></div>' +
                '<div class="guide" id="tecGuide" hidden>' + TL.guideAcces + '</div>' : '') +
            (d.dossiers.map(function (o) {
                tecActionsInit[o.id] = o.niveaux.map(function (v) { return v.a + ':' + v.n; }).join(',');
                var lignes = o.niveaux.map(function (v) {
                    var opts = tecNiveauxCat.map(function (n) {
                        return '<option value="' + n.code + '"' + (n.code === v.n ? ' selected' : '') + '>' + tEsc(n.nom) + '</option>';
                    }).join('');
                    var bulle = (TL.guideBulles || {})[v.a] || '';
                    return '<label class="act"><span' + (bulle ? ' title="' + tEsc(bulle) + '"' : '') + '>' + tEsc(noms[v.a] || v.a) + (bulle ? ' <i class="qi">?</i>' : '') + '</span>' +
                           '<select data-action="' + v.a + '" data-niv="' + v.n + '" onchange="tecMajResume(\'' + o.id + '\')">' + opts + '</select></label>';
                }).join('');
                return '<div class="dos"><div class="ligne"><label class="nomd"><input type="checkbox" value="' + o.id + '"' + (o.confie ? ' checked' : '') +
                       ' onchange="tecMajLigne(this)" /><span>' + tEsc(o.nom) + '</span></label>' +
                       (o.autre ? '<span class="autre">' + tEsc(tFmt(TL.dejaA, o.autre)) + '</span>' : '') +
                       (limitable ? '<button type="button" class="actbtn" id="btn-' + o.id + '"' + (o.confie ? '' : ' hidden') +
                                    ' onclick="tecBasculerActions(\'' + o.id + '\')"><span id="res-' + o.id + '"></span> ▾</button>' : '') +
                       '</div>' + (limitable ? '<div class="actions" id="act-' + o.id + '" hidden>' + lignes + '</div>' : '') + '</div>';
            }).join('') || '<div class="vide">' + tEsc(TL.aucunDossier) + '</div>');
        if (limitable) d.dossiers.forEach(function (o) { tecMajResume(o.id); });
    }

    function tecGuide() {
        var g = document.getElementById('tecGuide'), b = document.getElementById('tecGuideBtn');
        if (!g) return;
        g.hidden = !g.hidden;
        if (b) b.textContent = g.hidden ? TL.guideLien : TL.guideMasquer;
    }

    async function tecEnregistrerDossiers() {
        var ids = Array.prototype.map.call(document.querySelectorAll('#tecFenCorps .nomd input:checked'), function (c) { return c.value; });
        var b = document.getElementById('tecFenOk'); b.disabled = true;
        var d = await tPost({ op: 'assign', id: tecMembre, guids: ids.join(',') });
        if (d.ok) {
            // Le niveau des actions des dossiers confiés qui ont changé
            for (var i = 0; i < ids.length && d.ok; i++) {
                var niv = tecLireNiveaux(ids[i]);
                if (!niv.length || niv.join(',') === tecActionsInit[ids[i]]) continue;
                var toutComplet = niv.every(function (v) { return /:complet$/.test(v); });
                d = await tPost({ op: 'actions', id: tecMembre, guid: ids[i], actions: toutComplet ? '*' : niv.join(',') });
            }
        }
        b.disabled = false;
        if (!d.ok) { document.getElementById('tecFenMsg').innerHTML = '<div class="msg err">' + tEsc(d.erreur) + '</div>'; return; }
        location.reload();
    }

    function tecFermer() { document.getElementById('tecFond').classList.remove('ouvert'); }
    document.addEventListener('keydown', function (e) { if (e.key === 'Escape') { tecFermer(); tecEdFermer(); tecNvFermer(); } });

    tecPeindre();
    // Après une invitation : à qui elle est partie, la boîte créée, le lien d'activation copiable.
    (function () {
        var info = null; try { info = JSON.parse(sessionStorage.getItem('tecLien') || 'null'); sessionStorage.removeItem('tecLien'); } catch (e) { }
        var m = document.getElementById('tecInvMsg');
        if (!info || !m) return;
        var txt = tFmt(TL.invEnvoyee, info.dest) + (info.boite ? ' ' + tFmt(TL.boiteCreee, info.boite) : '');
        m.innerHTML = '<div class="msg ok">' + tEsc(txt) + ' ' + tEsc(TL.invOk) + '<div class="lien"><input type="text" readonly value="' + tEsc(info.lien) + '" onclick="this.select()" />' +
            '<button type="button" class="btn sec" onclick="navigator.clipboard.writeText(this.previousSibling.value)">' + tEsc(TL.copier) + '</button></div></div>';
    })();
</script>
</asp:Content>
