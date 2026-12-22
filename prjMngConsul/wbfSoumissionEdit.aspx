<%@ Page Language="vb" AutoEventWireup="false" CodeBehind="wbfSoumissionEdit.aspx.vb" Inherits="MngConsul.wbfSoumissionEdit" %>
<!DOCTYPE html>
<html xmlns="http://www.w3.org/1999/xhtml" lang="<%= CurrentLang %>">
<head runat="server">
    <title>Soumission</title>
    <meta name="viewport" content="width=device-width, initial-scale=1" />
    <link rel="preconnect" href="https://fonts.googleapis.com" />
    <link rel="stylesheet" href="https://fonts.googleapis.com/css2?family=Nunito:wght@400;600;700;800&display=swap" />
    <script src="js/appPopup.js?v=2026111704"></script>
    <style>
    /* Fiche de soumission (fenêtre de Revenus › Soumissions), signature « Portail du client ». */
    * { box-sizing: border-box }
    body { margin: 0; background: #F2F5F9; font-family: Nunito, "Segoe UI", sans-serif; color: #0E1F3D; font-size: 15px }
    .se-page { padding: 18px 22px 96px }
    .se-tete { display: flex; flex-wrap: wrap; align-items: flex-end; gap: 10px; margin-bottom: 14px }
    .se-tete .txt { flex: 1 1 260px }
    .se-rub { font-size: 13px; font-weight: 800; color: #1B4F9C; text-transform: uppercase; letter-spacing: .06em }
    .se-tete h1 { margin: 2px 0 0; font-size: 26px; font-weight: 800 }
    .se-statut { padding: 5px 12px; border-radius: 999px; font-size: 13px; font-weight: 800 }
    .se-statut.OUVERTE { background: #E8EDF5; color: #143A73 }
    .se-statut.EXPIREE { background: #FBF1DC; color: #7A5200 }
    .se-statut.ACCEPTEE, .se-statut.FACTUREE { background: #E3F3EA; color: #0F5A3A }
    .se-statut.REFUSEE { background: #FDECEA; color: #A3261C }
    .se-statut.ANNULEE { background: #E3E9F1; color: #5B6B86 }
    .se-bandeau { margin: 0 0 12px; padding: 10px 14px; border-radius: 12px; background: #E3F3EA; color: #0F5A3A; font-weight: 700 }
    .se-bandeau.gris { background: #E3E9F1; color: #44536E }
    .se-bandeau.err { background: #FDECEA; color: #A3261C }
    .se-carte { background: #fff; border-radius: 20px; padding: 16px 18px; margin-bottom: 12px }
    .se-carte h2 { margin: 0 0 10px; font-size: 17px; font-weight: 800 }
    .se-grille { display: grid; grid-template-columns: 2fr 1fr 1fr 1fr; gap: 12px }
    .se-grille .large { grid-column: span 2 }
    .se-envoi { font-size: 12px; color: #44536E }
    .se-champ { display: flex; flex-direction: column; gap: 4px }
    .se-champ label { font-size: 13px; font-weight: 700; color: #44536E }
    .se-champ input, .se-champ select, .se-champ textarea, .se-l input, .se-l select, .se-l textarea {
        min-height: 40px; padding: 8px 10px; border: 1px solid #AEBBCD; border-radius: 10px; font: inherit; color: #0E1F3D; background: #fff; width: 100% }
    .se-champ textarea { min-height: 64px; resize: vertical }
    input:disabled, select:disabled, textarea:disabled { background: #F7F9FC; color: #44536E }

    .se-lignes { width: 100%; border-collapse: collapse }
    .se-lignes th { text-align: left; font-size: 13px; color: #44536E; font-weight: 700; padding: 6px; border-bottom: 1px solid #DCE3EC }
    .se-lignes td { padding: 6px; vertical-align: top; border-bottom: 1px solid #EEF2F6 }
    .se-lignes td:first-child { width: 52%; min-width: 260px }
    .se-lignes .n { text-align: right; width: 110px }
    .se-lignes .tx { width: 70px; text-align: center }
    .se-lignes.avec-codes .tx { width: 165px }
    .se-lignes .tx select { width: 155px }
    .se-lignes .x { width: 44px }
    .se-l textarea { min-height: 40px; resize: vertical; margin-top: 6px }
    .se-l input.n { text-align: right }
    .se-l .mt { padding-top: 16px; font-weight: 800; text-align: right; white-space: nowrap }
    .se-l input[type=checkbox] { width: 20px; height: 20px; min-height: 0; margin-top: 10px }
    .se-suppr { width: 36px; height: 36px; margin-top: 2px; border: 1px solid #E8B4AE; border-radius: 50%; background: #fff; color: #A3261C; font-weight: 800; cursor: pointer }
    .se-ajout { margin-top: 10px; min-height: 38px; padding: 0 14px; border: 1px dashed #1B4F9C; border-radius: 999px; background: #fff; color: #1B4F9C; font: inherit; font-weight: 800; cursor: pointer }
    .se-totaux { margin-left: auto; margin-top: 12px; width: 300px }
    .se-totaux div { display: flex; justify-content: space-between; padding: 3px 0; color: #44536E; font-weight: 700 }
    .se-totaux div.tot { color: #0E1F3D; font-size: 18px; font-weight: 800; border-top: 1px solid #DCE3EC; padding-top: 6px; margin-top: 4px }

    .se-barre { position: fixed; left: 0; right: 0; bottom: 0; display: flex; flex-wrap: wrap; gap: 8px; align-items: center; padding: 12px 22px; background: #fff; border-top: 1px solid #DCE3EC }
    .se-barre .esp { flex: 1 }
    .se-btn, input.se-btn { min-height: 42px; padding: 0 16px; border: 1px solid #AEBBCD; border-radius: 999px; background: #fff; color: #0E1F3D; font: inherit; font-weight: 700; font-size: 14px; cursor: pointer }
    .se-btn:hover { background: #F2F5F9 }
    input.se-btn.primaire { border-color: #1B4F9C; background: #1B4F9C; color: #fff; font-weight: 800 }
    input.se-btn.primaire:hover { background: #143A73 }
    input.se-btn.vert { border-color: #0F5A3A; background: #0F5A3A; color: #fff; font-weight: 800 }
    input.se-btn.danger { color: #A3261C; border-color: #E8B4AE }
    </style>
</head>
<body>
<form id="form1" runat="server">
    <div class="se-page">
        <div class="se-tete">
            <div class="txt">
                <div class="se-rub"><asp:Literal ID="litRub" runat="server" /></div>
                <h1><asp:Literal ID="litTitre" runat="server" /></h1>
            </div>
            <asp:Literal ID="litStatut" runat="server" />
        </div>
        <asp:Literal ID="litBandeau" runat="server" />

        <section class="se-carte">
            <div class="se-grille">
                <div class="se-champ"><label for="ddlClient"><asp:Literal ID="litLblClient" runat="server" /></label>
                    <asp:DropDownList ID="ddlClient" runat="server" ClientIDMode="Static" /></div>
                <div class="se-champ"><label for="tbNumero"><asp:Literal ID="litLblNumero" runat="server" /></label>
                    <asp:TextBox ID="tbNumero" runat="server" ClientIDMode="Static" MaxLength="50" /></div>
                <div class="se-champ"><label for="tbDate"><asp:Literal ID="litLblDate" runat="server" /></label>
                    <asp:TextBox ID="tbDate" runat="server" ClientIDMode="Static" TextMode="Date" /></div>
                <div class="se-champ"><label for="tbExpiration"><asp:Literal ID="litLblExp" runat="server" /></label>
                    <asp:TextBox ID="tbExpiration" runat="server" ClientIDMode="Static" TextMode="Date" /></div>
                <div class="se-champ large"><label for="tbCourriel"><asp:Literal ID="litLblCourriel" runat="server" /></label>
                    <asp:TextBox ID="tbCourriel" runat="server" ClientIDMode="Static" MaxLength="250" autocomplete="off" inputmode="email" />
                    <asp:Literal ID="litEnvoi" runat="server" /></div>
            </div>
        </section>

        <section class="se-carte">
            <h2><asp:Literal ID="litLblLignes" runat="server" /></h2>
            <table class="se-lignes">
                <thead><tr>
                    <th><asp:Literal ID="litColArticle" runat="server" /></th>
                    <th class="n"><asp:Literal ID="litColQte" runat="server" /></th>
                    <th class="n"><asp:Literal ID="litColPrix" runat="server" /></th>
                    <th class="tx"><asp:Literal ID="litColTx" runat="server" /></th>
                    <th class="n"><asp:Literal ID="litColMontant" runat="server" /></th>
                    <th class="x"></th>
                </tr></thead>
                <tbody id="lignes"></tbody>
            </table>
            <button type="button" id="btnAjout" class="se-ajout" onclick="ajouterLigne()"><asp:Literal ID="litAjout" runat="server" /></button>
            <div class="se-totaux">
                <div><span><asp:Literal ID="litSousTotal" runat="server" /></span><span id="totSous"></span></div>
                <div><span id="nomT1"><asp:Literal ID="litNomT1" runat="server" Text="TPS" /></span><span id="totTps"></span></div>
                <%-- (T503/T504) 2e taxe (TVQ, TVP, TVD) : cachée quand elle ne s applique pas au client --%>
                <asp:Panel ID="pnlTvq" runat="server" ClientIDMode="Static"><span id="nomT2"><asp:Literal ID="litNomT2" runat="server" Text="TVQ" /></span><span id="totTvq"></span></asp:Panel>
                <div class="tot"><span><asp:Literal ID="litTotal" runat="server" /></span><span id="totTotal"></span></div>
            </div>
        </section>

        <section class="se-carte">
            <div class="se-champ"><label for="tbNote"><asp:Literal ID="litLblNote" runat="server" /></label>
                <asp:TextBox ID="tbNote" runat="server" ClientIDMode="Static" TextMode="MultiLine" /></div>
        </section>
    </div>

    <asp:HiddenField ID="hidLignes" runat="server" ClientIDMode="Static" />

    <div class="se-barre">
        <asp:Button ID="btnSave" runat="server" CssClass="se-btn primaire" OnClientClick="serialiser();" />
        <asp:Button ID="btnEnvoyer" runat="server" CssClass="se-btn" />
        <asp:Button ID="btnConvertir" runat="server" CssClass="se-btn vert" />
        <asp:Button ID="btnAccepter" runat="server" CssClass="se-btn" OnClientClick="serialiser();" />
        <asp:Button ID="btnRefuser" runat="server" CssClass="se-btn" OnClientClick="serialiser();" />
        <asp:Button ID="btnRouvrir" runat="server" CssClass="se-btn" />
        <asp:Button ID="btnAnnuler" runat="server" CssClass="se-btn danger" />
        <span class="esp"></span>
        <asp:Literal ID="litBtnFacture" runat="server" />
        <button type="button" class="se-btn" onclick="fermer(null)"><asp:Literal ID="litFermer" runat="server" /></button>
    </div>

    <script type="text/javascript">
        <asp:Literal ID="litDonnees" runat="server" />
        // DONNEES : { lignes:[{p,n,d,q,u,t}], produits:[{id,nom,desc,prix,tx}], tps, tvq, lecture, lang, txt:{…} }
        var fmt = new Intl.NumberFormat(DONNEES.lang === 'en' ? 'en-CA' : (DONNEES.lang === 'es' ? 'es-ES' : 'fr-CA'), { style: 'currency', currency: 'CAD' });
        function nb(v) { var x = parseFloat(String(v || '').replace(/\s/g, '').replace(',', '.')); return isNaN(x) ? 0 : x; }
        function r2(x) { return Math.round((x + Number.EPSILON) * 100) / 100; }
        function esc(s) { return String(s == null ? '' : s).replace(/[&<>"]/g, function (c) { return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]; }); }

        // L'option vide porte le nom d'origine d'un article importé sans produit correspondant.
        function optionsProduits(sel, vide) {
            var h = '<option value="">' + esc(vide || DONNEES.txt.sansProduit) + '</option>';
            DONNEES.produits.forEach(function (p) {
                h += '<option value="' + p.id + '"' + (String(p.id) === String(sel) ? ' selected' : '') + '>' + esc(p.nom) + '</option>';
            });
            return h;
        }
        function ligneHtml(l) {
            var dis = DONNEES.lecture ? ' disabled' : '';
            var connu = l.p && DONNEES.produits.some(function (p) { return String(p.id) === String(l.p); });
            var prod = '<select class="p"' + dis + ' onchange="choisirProduit(this)">' + optionsProduits(connu ? l.p : '', connu ? '' : l.n) + '</select>';
            return '<tr class="se-l" data-n="' + esc(l.n || '') + '">' +
                '<td>' + prod + '<textarea class="d" rows="2"' + dis + ' placeholder="' + esc(DONNEES.txt.desc) + '" oninput="calculer()">' + esc(l.d || '') + '</textarea></td>' +
                '<td><input class="q n" inputmode="decimal"' + dis + ' value="' + esc(l.q == null ? 1 : l.q) + '" oninput="calculer()" /></td>' +
                '<td><input class="u n" inputmode="decimal"' + dis + ' value="' + esc(l.u == null ? 0 : l.u) + '" oninput="calculer()" /></td>' +
                '<td class="tx">' + celluleTaxe(l, dis) + '</td>' +
                '<td class="mt"></td>' +
                '<td>' + (DONNEES.lecture ? '' : '<button type="button" class="se-suppr" title="' + esc(DONNEES.txt.suppr) + '" onclick="supprimer(this)">×</button>') + '</td></tr>';
        }
        // T555 : avec des codes de taxe, chaque ligne choisit son code (sinon la case « taxable »).
        function avecCodes() { return (DONNEES.codes || []).length > 0; }
        function codeDe(id) { return (DONNEES.codes || []).find(function (c) { return String(c.id) === String(id); }); }
        // Le code proposé : taxable → celui qui porte les taxes de la province du client ; sinon Exonéré.
        function codeDefaut(taxable) {
            var cs = DONNEES.codes || [], c;
            if (taxable) {
                c = cs.find(function (x) { return x.statut === 'TAXABLE' && x.nb > 0 && Math.abs(x.t1 - DONNEES.tps) < 1e-6 && Math.abs(x.t2 - DONNEES.tvq) < 1e-6; })
                    || cs.find(function (x) { return x.statut === 'TAXABLE' && x.defaut; });
            } else {
                c = cs.find(function (x) { return x.statut === 'EXEMPT' && x.defaut; }) || cs.find(function (x) { return x.statut === 'EXEMPT'; });
            }
            return c ? c.id : (cs[0] ? cs[0].id : '');
        }
        function celluleTaxe(l, dis) {
            if (!avecCodes())
                return '<input class="t" type="checkbox"' + dis + (l.t === 0 || l.t === false ? '' : ' checked') + ' onchange="calculer()" title="' + esc(DONNEES.txt.taxable) + '" />';
            var sel = (l.c && codeDe(l.c)) ? l.c : codeDefaut(!(l.t === 0 || l.t === false));
            return '<select class="c"' + dis + ' onchange="calculer()">' + DONNEES.codes.map(function (c) {
                return '<option value="' + c.id + '"' + (String(c.id) === String(sel) ? ' selected' : '') + '>' + esc(c.nom) + '</option>';
            }).join('') + '</select>';
        }
        function afficher() {
            var tb = document.getElementById('lignes');
            tb.innerHTML = DONNEES.lignes.map(ligneHtml).join('');
            if (avecCodes()) tb.closest('table').classList.add('avec-codes');
            if (!DONNEES.lignes.length && !DONNEES.lecture) ajouterLigne();
            document.getElementById('btnAjout').style.display = DONNEES.lecture ? 'none' : '';
            calculer();
        }
        function ajouterLigne() {
            document.getElementById('lignes').insertAdjacentHTML('beforeend', ligneHtml({ q: 1, u: 0, t: 1 }));
            calculer();
        }
        function supprimer(b) { b.closest('tr').remove(); calculer(); }
        function choisirProduit(sel) {
            var tr = sel.closest('tr'), p = DONNEES.produits.find(function (x) { return String(x.id) === sel.value; });
            if (!p) return;
            tr.setAttribute('data-n', p.nom);
            var d = tr.querySelector('.d'); if (!d.value.trim()) d.value = p.desc || p.nom;
            tr.querySelector('.u').value = p.prix;
            if (tr.querySelector('.t')) tr.querySelector('.t').checked = p.tx;
            if (tr.querySelector('.c')) tr.querySelector('.c').value = codeDefaut(p.tx);
            calculer();
        }
        function calculer() {
            var sous = 0, tps = 0, tvq = 0;
            document.querySelectorAll('#lignes tr').forEach(function (tr) {
                var m = r2(nb(tr.querySelector('.q').value) * nb(tr.querySelector('.u').value));
                tr.querySelector('.mt').textContent = fmt.format(m);
                sous += m;
                var sc = tr.querySelector('.c'), cd = sc ? codeDe(sc.value) : null;
                if (cd) { tps += r2(m * cd.t1); tvq += r2(m * cd.t2); }
                else if (tr.querySelector('.t') && tr.querySelector('.t').checked) { tps += r2(m * DONNEES.tps); tvq += r2(m * DONNEES.tvq); }
            });
            document.getElementById('totSous').textContent = fmt.format(sous);
            document.getElementById('totTps').textContent = fmt.format(tps);
            document.getElementById('totTvq').textContent = fmt.format(tvq);
            document.getElementById('totTotal').textContent = fmt.format(sous + tps + tvq);
        }
        // Les lignes partent au serveur en JSON (s1096SaveSoumission).
        function ligneTaxable(tr) {
            var sc = tr.querySelector('.c');
            if (sc) { var cd = codeDe(sc.value); return !!cd && cd.statut === 'TAXABLE'; }
            return tr.querySelector('.t').checked;
        }
        function serialiser() {
            var a = [], o = 0;
            document.querySelectorAll('#lignes tr').forEach(function (tr) {
                var sel = tr.querySelector('.p');
                a.push({ o: ++o, p: sel.value ? parseInt(sel.value, 10) : null, n: tr.getAttribute('data-n') || '',
                         d: tr.querySelector('.d').value, q: nb(tr.querySelector('.q').value),
                         u: nb(tr.querySelector('.u').value), t: ligneTaxable(tr) ? 1 : 0,
                         c: tr.querySelector('.c') ? parseInt(tr.querySelector('.c').value, 10) || null : null });
            });
            document.getElementById('hidLignes').value = JSON.stringify(a);
        }
        function GetRadWindow() {
            if (window.radWindow) return window.radWindow;
            if (window.frameElement && window.frameElement.radWindow) return window.frameElement.radWindow;
            return null;
        }
        // Fermer la fenêtre ; l'argument dit à la liste quoi faire (recharger, ouvrir la facture).
        function fermer(arg) {
            var w = GetRadWindow();
            if (w) { w.close(arg); } else { window.location.href = 'wbfSoumissions.aspx'; }
        }
        function ouvrirFacture(id, titre) { fermer({ facture: id, titre: titre }); }
        // T504 : les taxes suivent la province du client choisi

        function taxesClient() {

            var dd = document.getElementById('ddlClient'), t = dd ? (DONNEES.taxes || {})[dd.value] : null;

            if (t) {

                var ancien = avecCodes() ? String(codeDefaut(true)) : null;
                DONNEES.tps = t.t1; DONNEES.tvq = t.t2;
                // T555 : les lignes au code proposé pour l'ancien client prennent celui du nouveau
                if (ancien !== null) document.querySelectorAll('#lignes select.c').forEach(function (s) { if (s.value === ancien) s.value = codeDefaut(true); });

                document.getElementById('nomT1').textContent = t.c1;

                document.getElementById('nomT2').textContent = t.c2;

            }

            var p = document.getElementById('pnlTvq');

            if (p) p.style.display = DONNEES.tvq > 0 ? '' : 'none';

            calculer();

        }

        afficher();

        taxesClient();

        (function () { var dd = document.getElementById('ddlClient'); if (dd) dd.addEventListener('change', taxesClient); })();
        if (DONNEES.message) { showAppMessage(DONNEES.message, DONNEES.messageTitre); }

        // Changer de client propose son courriel, sauf si l'adresse a été tapée à la main.
        (function () {
            var dd = document.getElementById('ddlClient'), tb = document.getElementById('tbCourriel');
            if (!dd || !tb) return;
            var courriels = DONNEES.courriels || {};
            dd.addEventListener('change', function () {
                var auto = (tb.value.trim() === '' || tb.getAttribute('data-auto') === tb.value);
                if (!auto) return;
                tb.value = courriels[dd.value] || '';
                tb.setAttribute('data-auto', tb.value);
            });
            if (tb.value === (courriels[dd.value] || '')) tb.setAttribute('data-auto', tb.value);
        })();
        if (DONNEES.fermerAvec) { fermer(DONNEES.fermerAvec); }
    </script>
</form>
</body>
</html>
