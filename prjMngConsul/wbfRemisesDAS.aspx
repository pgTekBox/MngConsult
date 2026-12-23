<%@ Page Title="" Language="vb" AutoEventWireup="false"
    MasterPageFile="~/Site.Master" CodeBehind="wbfRemisesDAS.aspx.vb"
    Inherits="MngConsul.wbfRemisesDAS" %>

<asp:Content ID="cTitle" ContentPlaceHolderID="TitleContent" runat="server"><asp:Literal ID="litTitre" runat="server" /></asp:Content>

<asp:Content ID="ContentMain" ContentPlaceHolderID="MainContent" runat="server">
    <link rel="stylesheet" href="css/remisesGouv.css?v=2026121712" />

    <div class="rg-page">
        <div class="rg-tete">
            <h1><asp:Literal ID="litH1" runat="server" /></h1>
            <p><asp:Literal ID="litSous" runat="server" /></p>
        </div>

        <asp:Literal ID="litStatut" runat="server" />
        <asp:Literal ID="litContenu" runat="server" />
    </div>

    <%-- La boîte « Remettre » : lignes de la remise, total, lien Mon dossier, date et référence.
         La confirmation passe par les champs cachés et btnEnregistrer ; l'annulation par btnAnnulerRemise. --%>
    <div id="rgVoile" class="rm-voile" hidden>
        <div class="rm-boite" role="dialog" aria-modal="true" aria-labelledby="rgTitre">
            <div class="rm-tete"><span id="rgTitre"></span><button type="button" class="rm-x" onclick="rgFermer()" aria-label="Fermer">✕</button></div>
            <div class="rm-corps" id="rgCorps"></div>
            <div class="rm-pied">
                <button type="button" class="rm-b sec" id="rgAnnuler" onclick="rgFermer()"></button>
                <button type="button" class="rm-b" id="rgOk" onclick="rgConfirmer()"></button>
            </div>
        </div>
    </div>
    <asp:HiddenField ID="hfGouv" runat="server" ClientIDMode="Static" />
    <asp:HiddenField ID="hfFin" runat="server" ClientIDMode="Static" />
    <asp:HiddenField ID="hfDate" runat="server" ClientIDMode="Static" />
    <asp:HiddenField ID="hfRef" runat="server" ClientIDMode="Static" />
    <asp:HiddenField ID="hfRemiseId" runat="server" ClientIDMode="Static" />
    <asp:Button ID="btnEnregistrer" runat="server" ClientIDMode="Static" Style="display:none" CausesValidation="false" />
    <asp:Button ID="btnAnnulerRemise" runat="server" ClientIDMode="Static" Style="display:none" CausesValidation="false" />
    <%-- (T514) « Transmettre » une période (simulation par courriel) : hfGouv + hfFin, puis ce bouton --%>
    <asp:Button ID="btnTransmettreDas" runat="server" ClientIDMode="Static" Style="display:none" CausesValidation="false" />
    <asp:Button ID="btnReinitDas" runat="server" ClientIDMode="Static" Style="display:none" CausesValidation="false" />
    <%-- (T527) Réception d'un remboursement d'excédent de DAS : la boîte, les champs cachés et les boutons --%>
    <div id="rdVoile" class="rm-voile" hidden>
        <div class="rm-boite" role="dialog" aria-modal="true" aria-labelledby="rdTitre">
            <div class="rm-tete"><span id="rdTitre"></span><button type="button" class="rm-x" onclick="rdFermer()" aria-label="Fermer">✕</button></div>
            <div class="rm-corps" id="rdCorps"></div>
            <div class="rm-pied">
                <button type="button" class="rm-b sec" id="rdAnnuler" onclick="rdFermer()"></button>
                <button type="button" class="rm-b" id="rdOk" onclick="rdConfirmer()"></button>
            </div>
        </div>
    </div>
    <asp:HiddenField ID="hfRbGouv" runat="server" ClientIDMode="Static" />
    <asp:HiddenField ID="hfRbMontant" runat="server" ClientIDMode="Static" />
    <asp:HiddenField ID="hfRbDate" runat="server" ClientIDMode="Static" />
    <asp:HiddenField ID="hfRbRef" runat="server" ClientIDMode="Static" />
    <asp:HiddenField ID="hfRbReleve" runat="server" ClientIDMode="Static" />
    <asp:HiddenField ID="hfRbId" runat="server" ClientIDMode="Static" />
    <asp:Button ID="btnRecevoirRemb" runat="server" ClientIDMode="Static" Style="display:none" CausesValidation="false" />
    <asp:Button ID="btnAnnulerRemb" runat="server" ClientIDMode="Static" Style="display:none" CausesValidation="false" />
    <asp:Literal ID="litDonnees" runat="server" />

    <script>
        function rgEsc(s) { return String(s == null ? '' : s).replace(/[&<>"']/g, function (c) { return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]; }); }
        var rgCourant = null;
        // Ouvre la boîte de remise d'un gouvernement (F = fédéral, Q = Québec).
        // fin (facultatif, aaaa-mm-jj) : la période à choisir d'emblée (bouton d'une ligne de la liste de l'exercice).
        function rgRemettre(g, fin) {
            var d = (window.RG_D || {})[g], L = window.RG_L || {};
            if (!d || !d.periodes || !d.periodes.length) { return; }
            rgCourant = g;
            rgOng = 1;
            var auj = new Date(); auj.setMinutes(auj.getMinutes() - auj.getTimezoneOffset());
            var opts = d.periodes.map(function (p, i) { return '<option value="' + i + '">' + rgEsc(p.libelle) + '</option>'; }).join('');
            document.getElementById('rgTitre').textContent = d.titre;
            document.getElementById('rgCorps').innerHTML =
                '<label class="rg-champ">' + rgEsc(L.periode) + '<select id="rgPer" onchange="rgPeindre()">' + opts + '</select></label>' +
                '<div id="rgDetail"></div>' +
                (d.url ? '<div class="rm-lien"><a href="' + rgEsc(d.url) + '" target="_blank" rel="noopener noreferrer">' + rgEsc(d.lien) +
                    ' <span aria-hidden="true">↗</span></a><span>' + rgEsc(d.aide) + '</span></div>' : '') +
                '<div class="rm-champs"><label>' + rgEsc(L.date) + '<input type="date" id="rgDate" value="' + auj.toISOString().slice(0, 10) + '"></label>' +
                '<label>' + rgEsc(L.ref) + '<input type="text" id="rgRef" maxlength="60" oninput="this.dataset.touche=1" placeholder="' + rgEsc(L.refPh) + '"></label></div>';
            document.getElementById('rgAnnuler').textContent = L.annuler || '';
            document.getElementById('rgOk').textContent = L.confirmer || '';
            document.getElementById('rgOk').disabled = false;
            if (fin) {
                for (var i = 0; i < d.periodes.length; i++) { if (d.periodes[i].fin === fin) { document.getElementById('rgPer').value = String(i); break; } }
            }
            rgPeindre();
            document.getElementById('rgVoile').hidden = false;
        }
        function rgPeindre() {
            var d = window.RG_D[rgCourant], L = window.RG_L || {};
            var p = d.periodes[+document.getElementById('rgPer').value || 0];
            var cp = function (v) { return '<button type="button" class="rg-cp" data-v="' + rgEsc(v) + '" onclick="rgCopier(this)">' + rgEsc(L.copier) + '</button>'; };
            var lig = p.lignes.map(function (x) { return '<tr><td>' + rgEsc(x.libelle) + '</td><td class="n">' + rgEsc(x.montant) + '</td><td class="c">' + cp(x.brut) + '</td></tr>'; }).join('');
            var pai = (p.paies || []).map(function (x) {
                return '<tr><td>' + rgEsc(x.date) + '</td><td>' + rgEsc(x.periode) + '</td><td class="n">' + rgEsc(x.nb) + '</td><td class="n">' + rgEsc(x.brut) + '</td><td class="n">' + rgEsc(x.montant) + '</td></tr>';
            }).join('');
            var total = '<div class="rm-total"><span>' + rgEsc(L.total) + '</span><b>' + rgEsc(p.total) + '</b></div>';
            // Trois onglets, comme la fenêtre du rapport de taxe : détail (+ transmission), lignes, paies
            document.getElementById('rgDetail').innerHTML =
                '<div class="rg-onglets" role="tablist">' + [1, 2, 3, 4].map(function (n) {
                    return '<button type="button" class="rg-onglet" data-o="' + n + '" role="tab" onclick="rgOnglet(' + n + ')">' + rgEsc(L['o' + n]) + '</button>';
                }).join('') + '</div>' +
                '<div class="rg-panneau" data-o="1"><p class="rg-echeance' + (p.retard && !p.trans ? ' retard' : '') + '">' +
                    (p.trans ? '<span class="rg-pill tr" title="' + rgEsc(L.transmisTitre) + '">' + rgEsc(L.transmis) + '</span> ' : '') + rgEsc(p.echeance) + ' · ' + rgEsc(p.nbPaies) + '</p>' + rgDetecte(p) + total + rgTrans(p) + '</div>' +
                '<div class="rg-panneau" data-o="2"><p class="rg-aide">' + rgEsc(L.lignesAide) + '</p><table class="rm-mt">' + lig +
                    '<tr class="tot"><td>' + rgEsc(L.total) + '</td><td class="n">' + rgEsc(p.total) + '</td><td class="c">' + cp(p.brutTotal) + '</td></tr></table></div>' +
                '<div class="rg-panneau" data-o="3">' + (pai ? '<table class="rm-mt rg-paies"><thead><tr><th>' + rgEsc(L.pDate) + '</th><th>' + rgEsc(L.pPeriode) + '</th><th class="n">' + rgEsc(L.pEmp) +
                    '</th><th class="n">' + rgEsc(L.pBrut) + '</th><th class="n">' + rgEsc(L.pMontant) + '</th></tr></thead><tbody>' + pai + '</tbody></table>' : '<p class="rg-aide">' + rgEsc(L.pVide) + '</p>') + '</div>' +
                '<div class="rg-panneau" data-o="4">' + rgPayer(d, p, cp) + '</div>';
            rgOnglet();
            // (T514) Transmise : le numéro de confirmation est la référence proposée
            var ref = document.getElementById('rgRef');
            if (ref && !ref.dataset.touche) { ref.value = p.trans ? p.trans.conf : ''; }
        }
        // 4e onglet « Comment payer » : ce qu'il faut (montant, numéro, code de paiement), les façons de payer (serveur), puis Confirmer.
        // (T532) « Payer par votre banque en ligne » : le montant en tête et des étapes numérotées (comme le rapport
        // de taxes), chaque valeur avec « Copier » ; les autres façons de payer (serveur) restent dessous, repliées.
        function rgPayer(d, p, cp) {
            var L = window.RG_L || {}, F = rgCourant === 'F';
            var val = function (v, c, manque) { return '<div class="pr-val' + (manque ? ' manque' : '') + '"><span>' + rgEsc(v) + '</span>' + (c ? cp(c) : '') + '</div>'; };
            var n = 0;
            var etape = function (fait, titre, corps) { n++; return '<li' + (fait ? ' class="fait"' : '') + '><span class="pr-n"></span><div><b>' + rgEsc(titre) + '</b>' + corps + '</div></li>'; };
            var h = '<div class="pr-boite"><div class="pr-tete"><div><h4>' + rgEsc(L.pbTitre) + '</h4><p>' + rgEsc(p.libelle) + ' · ' + rgEsc(p.echeance) + '</p></div>' +
                '<div class="pr-mt du"><span>' + rgEsc(L.cpMontant) + '</span><b>' + rgEsc(p.total) + '</b></div></div><ol class="pr-etapes">';
            h += etape(false, L.pbE1, '<p>' + rgEsc(L.pbE1t) + '</p>' + val(F ? L.pbPayeeF : L.pbPayeeQ));
            h += etape(false, F ? L.pbE2F : L.pbE2Q, '<p>' + rgEsc(L.pbE2t) + '</p>' +
                (d.numero ? val(d.numero, d.numero) : val(L.cpManque, '', true)));
            h += etape(false, L.pbE3, '<p>' + rgEsc(L.pbE3t) + '</p>' + val(p.total, p.brutTotal) +
                (d.url ? '<p>' + rgEsc(L.pbAussi) + ' <a href="' + rgEsc(d.url) + '" target="_blank" rel="noopener noreferrer">' + rgEsc(d.lien) + '</a>.</p>' : ''));
            h += etape(!!p.trans, L.pbE4, '<p>' + rgEsc(L.pbE4t) + '</p>' + (p.trans ? val(L.confNo + ' : ' + p.trans.conf, p.trans.conf) + (p.trans.code ? val(L.code + ' : ' + p.trans.code, p.trans.code) : '') : ''));
            h += etape(false, L.pbE5, '<p>' + rgEsc(L.cpFiniTxt) + '</p>');
            h += '</ol></div>';
            if (d.facons) { h += '<details class="pr-autres"><summary>' + rgEsc(L.pbAutres) + '</summary>' + d.facons + '</details>'; }
            return h;
        }
        // (T522) Paiement détecté dans le relevé bancaire (Plaid) : « Utiliser ce paiement » remplit la date et la référence.
        function rgDetecte(p) {
            var L = window.RG_L || {}, x = p.detecte;
            if (!x) { return ''; }
            return '<div class="rg-detect"><h4>' + rgEsc(L.detTitre) + '</h4><div class="ln"><span class="k">' + rgEsc(x.date) + '</span><span class="v">' + rgEsc(x.desc) +
                '</span><b>' + rgEsc(x.montant) + '</b></div><p>' + rgEsc(L.detTexte) + '</p><button type="button" class="rg-detect-b" onclick="rgUtiliserDetecte()">' + rgEsc(L.detBouton) + '</button></div>';
        }
        function rgUtiliserDetecte() {
            var d = window.RG_D[rgCourant], p = d.periodes[+document.getElementById('rgPer').value || 0], x = p.detecte;
            if (!x) { return; }
            document.getElementById('rgDate').value = x.date;
            var r = document.getElementById('rgRef'); r.value = x.ref; r.dataset.touche = 1;
            document.getElementById('rgOk').focus();
        }
        // Onglets de la boîte : l'onglet choisi reste ouvert quand on change de période.
        var rgOng = 1;
        function rgOnglet(n) {
            if (n) { rgOng = n; }
            document.querySelectorAll('#rgDetail .rg-onglet').forEach(function (b) { b.classList.toggle('on', +b.getAttribute('data-o') === rgOng); });
            document.querySelectorAll('#rgDetail .rg-panneau').forEach(function (p) { p.classList.toggle('on', +p.getAttribute('data-o') === rgOng); });
        }
        function rgCopier(b) {
            var v = b.getAttribute('data-v'), L = window.RG_L || {}, t = b.textContent;
            var fini = function () { b.textContent = L.copie || t; setTimeout(function () { b.textContent = t; }, 1200); };
            if (navigator.clipboard && window.isSecureContext) { navigator.clipboard.writeText(v).then(fini, fini); return; }
            var a = document.createElement('textarea'); a.value = v; a.style.position = 'fixed'; a.style.opacity = '0'; document.body.appendChild(a); a.select();
            try { document.execCommand('copy'); } catch (e) { } document.body.removeChild(a); fini();
        }
        // (T514) La transmission de la période (simulation) : faite (numéro, code) ou bouton Transmettre.
        function rgTrans(p) {
            var L = window.RG_L || {};
            var h = '<div class="rg-trans' + (p.trans ? ' fait' : '') + '"><h4>' + rgEsc(L.transTitre) + '</h4>';
            if (p.trans) {
                h += '<p>' + rgEsc(p.trans.le) + '</p>' +
                    '<div class="ln"><span class="k">' + rgEsc(L.confNo) + '</span><b>' + rgEsc(p.trans.conf) + '</b></div>' +
                    '<div class="ln"><span class="k">' + rgEsc(L.code) + '</span><b>' + rgEsc(p.trans.code) + '</b></div>' +
                    '<div class="rg-reinit-zone"><button type="button" class="rg-reinit" title="' + rgEsc(L.reinitTitre) + '" onclick="rgReinitPeriode()">' + rgEsc(L.reinit) + '</button></div>';
            } else {
                h += '<p>' + rgEsc(L.transAide) + '</p><button type="button" class="rm-b" onclick="rgTransmettre()">' + rgEsc(L.transmettre) + '</button>';
            }
            return h + '</div>';
        }
        function rgTransmettre() {
            var d = window.RG_D[rgCourant], L = window.RG_L || {};
            var p = d.periodes[+document.getElementById('rgPer').value || 0];
            var msg = String(L.transConf || '').replace('{0}', p.libelle).replace('{1}', L.dest || '');
            appConfirm(msg).then(function (ok) {
                if (!ok) { return; }
                document.getElementById('hfGouv').value = rgCourant;
                document.getElementById('hfFin').value = p.fin;
                document.getElementById('btnTransmettreDas').click();
            });
        }
        // (T518) Reinitialiser pour un test : la transmission de la periode (et la remise, si remiseId).
        function rgReinit(remiseId, g, fin, msg) {
            appConfirm(msg).then(function (ok) {
                if (!ok) { return; }
                document.getElementById('hfRemiseId').value = remiseId || '';
                document.getElementById('hfGouv').value = g;
                document.getElementById('hfFin').value = fin;
                document.getElementById('btnReinitDas').click();
            });
        }
        function rgReinitPeriode() {
            var d = window.RG_D[rgCourant], L = window.RG_L || {};
            var p = d.periodes[+document.getElementById('rgPer').value || 0];
            rgReinit(0, rgCourant, (p.trans && p.trans.fin) || p.fin, L.reinitConf);
        }
        function rgFermer() { document.getElementById('rgVoile').hidden = true; }
        function rgConfirmer() {
            var d = window.RG_D[rgCourant];
            var p = d.periodes[+document.getElementById('rgPer').value || 0];
            var dt = document.getElementById('rgDate').value;
            if (!dt) { document.getElementById('rgDate').focus(); return; }
            document.getElementById('hfGouv').value = rgCourant;
            document.getElementById('hfFin').value = p.fin;
            document.getElementById('hfDate').value = dt;
            document.getElementById('hfRef').value = document.getElementById('rgRef').value;
            document.getElementById('rgOk').disabled = true;
            document.getElementById('btnEnregistrer').click();
        }
        // Annuler une remise de l'historique, après confirmation.
        function rgAnnulerRemise(id, msg) {
            appConfirm(msg).then(function (ok) {
                if (!ok) { return; }
                document.getElementById('hfRemiseId').value = id;
                document.getElementById('btnAnnulerRemise').click();
            });
        }
        document.addEventListener('keydown', function (e) {
            var v = document.getElementById('rgVoile');
            if (e.key === 'Escape' && v && !v.hidden) { rgFermer(); }
            if (e.key === 'Escape') { rgDocFermer(); }
        });
        // (T527) La boîte « Confirmer la réception du remboursement » (excédent de DAS) : gouvernement,
        // montant (celui de l'avis), date et référence ; d = { g, montant, date, ref, releveId } ; libellés : window.RD_L.
        function rdRemb(d) {
            var L = window.RD_L || {};
            d = d || {};
            var auj = new Date(); auj.setMinutes(auj.getMinutes() - auj.getTimezoneOffset());
            document.getElementById('hfRbReleve').value = d.releveId || '';
            document.getElementById('rdTitre').textContent = L.titre || '';
            var opt = function (v, t) { return '<option value="' + v + '"' + (d.g === v ? ' selected' : '') + '>' + rgEsc(t) + '</option>'; };
            document.getElementById('rdCorps').innerHTML =
                '<p class="rm-intro">' + rgEsc(L.intro) + '</p><ul class="rm-li"><li>' + rgEsc(L.li1) + '</li><li>' + rgEsc(L.li2) + '</li></ul>' +
                '<div class="rm-champs"><label style="grid-column:1/-1">' + rgEsc(L.gouv) + '<select id="rdGouv">' + opt('Q', L.gQ) + opt('F', L.gF) + '</select></label>' +
                '<label>' + rgEsc(L.montant) + '<input type="number" id="rdMontant" min="0.01" step="0.01" value="' + rgEsc(d.montant || '') + '"></label>' +
                '<label>' + rgEsc(L.date) + '<input type="date" id="rdDate" value="' + rgEsc(d.date || auj.toISOString().slice(0, 10)) + '"></label>' +
                '<label style="grid-column:1/-1">' + rgEsc(L.ref) + '<input type="text" id="rdRef" maxlength="200" value="' + rgEsc(d.ref || '') + '"></label></div>';
            document.getElementById('rdAnnuler').textContent = L.annuler || '';
            document.getElementById('rdOk').textContent = L.confirmer || '';
            document.getElementById('rdOk').disabled = false;
            document.getElementById('rdVoile').hidden = false;
            document.getElementById('rdMontant').focus();
        }
        function rdFermer() { document.getElementById('rdVoile').hidden = true; }
        function rdConfirmer() {
            var m = document.getElementById('rdMontant'), dt = document.getElementById('rdDate');
            if (!(parseFloat(m.value) > 0)) { m.focus(); return; }
            if (!dt.value) { dt.focus(); return; }
            document.getElementById('hfRbGouv').value = document.getElementById('rdGouv').value;
            document.getElementById('hfRbMontant').value = m.value;
            document.getElementById('hfRbDate').value = dt.value;
            document.getElementById('hfRbRef').value = document.getElementById('rdRef').value;
            document.getElementById('rdOk').disabled = true;
            document.getElementById('btnRecevoirRemb').click();
        }
        function rdAnnulerRemb(id, msg) {
            appConfirm(msg).then(function (ok) {
                if (!ok) { return; }
                document.getElementById('hfRbId').value = id;
                document.getElementById('btnAnnulerRemb').click();
            });
        }
        document.addEventListener('keydown', function (e) { var v = document.getElementById('rdVoile'); if (e.key === 'Escape' && v && !v.hidden) { rdFermer(); } });
        // Fenêtre de documentation des remises
        function rgDocOuvrir() { var v = document.getElementById('rgDoc'); if (v) { v.hidden = false; } }
        function rgDocFermer() { var v = document.getElementById('rgDoc'); if (v) { v.hidden = true; } }
        document.addEventListener('click', function (e) { if (e.target && e.target.id === 'rgDoc') { rgDocFermer(); } });
    </script>
</asp:Content>
