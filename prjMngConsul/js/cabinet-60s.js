/* =====================================================================
   60secondes · Mon cabinet comptable (CabinetsCertifies.aspx) — couche de présentation v1 (2026-10-20)
   Côté navigateur seulement. Ne touche ni au filtrage d'origine (#cabRecherche), ni aux liens des cartes.
   Ajoute :
     1. Mon cabinet     — le cabinet choisi, l'accès aux données (clé COMPTABLE lue en lecture seule
                          dans wbfsetting.aspx) et les garde-fous.
     2. Qui fait quoi   — la page QuiFaitQuoi.aspx (répartition action par action) dans un cadre.
     3. Cabinets certifiés — les cartes d'origine, avec « Choisir ce cabinet ».
   Enregistrement : l'état est enregistré par compagnie sur le serveur (MonCabinet.ashx → T323MonCabinet),
   lu à l'ouverture et réécrit à chaque changement. Il reste publié par l'événement « s60:mon-cabinet »
   et l'objet window.S60MonCabinet { lire(), ecrire(etat) }.
   ===================================================================== */
(function () {
  'use strict';
  var page = document.querySelector('#divMain .cab-page');
  if (!page || page.getAttribute('data-s60c')) return;
  page.setAttribute('data-s60c', '1');

  /* Clé du navigateur : l'onglet ouvert (session) et l'ancien état local, repris une fois sur le serveur. */
  var CLE = 's60-mon-cabinet-v1' + (page.getAttribute('data-cie') ? '-' + page.getAttribute('data-cie') : '');
  function $(s, r) { return (r || document).querySelector(s); }
  function $$(s, r) { return Array.prototype.slice.call((r || document).querySelectorAll(s)); }
  function esc(s) { return String(s == null ? '' : s).replace(/[&<>"']/g, function (c) { return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]; }); }
  function ic(n) { return '<i class="ic ic-' + n + '" aria-hidden="true"></i>'; }

  /* ---------- Langue (data-lang) : le français est la clé ---------- */
  var LG = page.getAttribute('data-lang') || 'fr', DICO = {
    'Seul un administrateur peut choisir ou retirer le cabinet.': ['Only an administrator can choose or remove the firm.', 'Solo un administrador puede elegir o retirar el despacho.'],
    'Enregistrement impossible pour l\'instant. Réessayez.': ['Cannot save right now. Please try again.', 'No se puede guardar por ahora. Inténtelo de nuevo.'],
    'Lecture impossible pour l\'instant. Rechargez la page.': ['Cannot load right now. Reload the page.', 'No se puede leer por ahora. Recargue la página.'],
    'Votre cabinet, ce qu\'il fait au nom de votre entreprise et ce que vous gardez.': ['Your firm, what it does on behalf of your business and what you keep.', 'Su despacho, lo que hace en nombre de su empresa y lo que usted conserva.'],
    'Cabinets certifiés 60secondes': ['60secondes certified firms', 'Despachos certificados 60secondes'],
    'Cabinets certifiés ': ['Certified firms ', 'Despachos certificados '],
    'Voir les cabinets certifiés': ['View certified firms', 'Ver los despachos certificados'],
    'Votre comptable n\'est pas dans la liste ?': ['Is your accountant not on the list?', '¿Su contador no está en la lista?'],
    'Invitez-le : il pourra travailler dans votre dossier et devenir certifié.': ['Invite them: they can work in your file and become certified.', 'Invítelo: podrá trabajar en su expediente y certificarse.'],
    'Inviter mon comptable': ['Invite my accountant', 'Invitar a mi contador'],
    'Cabinet changé. Votre répartition est conservée.': ['Firm changed. Your split is kept.', 'Despacho cambiado. Su reparto se conserva.'],
    ' est maintenant votre cabinet.': [' is now your firm.', ' es ahora su despacho.'],
    'Choisir ce cabinet': ['Choose this firm', 'Elegir este despacho'],
    'Consultation seulement : seul un administrateur de votre compagnie peut choisir ou retirer le cabinet.': ['View only: only an administrator of your company can choose or remove the firm.', 'Solo consulta: solo un administrador de su compañía puede elegir o retirar el despacho.'],
    'Vous n\'avez pas encore de cabinet comptable': ['You do not have an accounting firm yet', 'Aún no tiene un despacho contable'],
    'Choisissez un cabinet certifié ou invitez votre propre comptable. Vous décidez ensuite, activité par activité, ce qu\'il fait au nom de votre entreprise.': ['Choose a certified firm or invite your own accountant. You then decide, activity by activity, what they do on behalf of your business.', 'Elija un despacho certificado o invite a su propio contador. Luego decide, actividad por actividad, lo que hace en nombre de su empresa.'],
    'Écrire': ['Write', 'Escribir'],
    'Site web': ['Website', 'Sitio web'],
    'Voir la répartition': ['View the split', 'Ver el reparto'],
    'Action par action : ce que vous faites, ce que fait votre cabinet, ce que vous partagez et ce que 60secondes fait seul.': ['Action by action: what you do, what your firm does, what you share and what 60secondes does on its own.', 'Acción por acción: lo que hace usted, lo que hace su despacho, lo que comparten y lo que 60secondes hace solo.'],
    'Changer de cabinet': ['Change firm', 'Cambiar de despacho'],
    'Confirmer : retirer ': ['Confirm: remove ', 'Confirmar: retirar '],
    'Retirer ce cabinet': ['Remove this firm', 'Retirar este despacho'],
    'Vérification…': ['Checking…', 'Verificando…'],
    'Impossible de lire vos paramètres pour l\'instant.': ['Your settings cannot be read right now.', 'No se pueden leer sus parámetros por ahora.'],
    'Clé créée (••••': ['Key created (••••', 'Clave creada (••••'],
    '). Le cabinet consulte vos données sans être un utilisateur de votre compte.': ['). The firm views your data without being a user of your account.', '). El despacho consulta sus datos sin ser un usuario de su cuenta.'],
    'Aucune clé pour l\'instant. Créez-la dans Paramètres › Comptable, puis donnez-la à votre cabinet.': ['No key yet. Create it in Settings › Accountant, then give it to your firm.', 'Aún no hay clave. Créela en Parámetros › Contador y entréguela a su despacho.'],
    'Accès et garde-fous': ['Access and safeguards', 'Acceso y salvaguardas'],
    'Ce qui protège votre entreprise quand le cabinet agit en son nom.': ['What protects your business when the firm acts on its behalf.', 'Lo que protege a su empresa cuando el despacho actúa en su nombre.'],
    'Clé comptable': ['Accountant key', 'Clave del contador'],
    'Ouvrir Paramètres › Comptable': ['Open Settings › Accountant', 'Abrir Parámetros › Contador'],
    'Vous gardez le contrôle': ['You stay in control', 'Usted mantiene el control'],
    'Vous pouvez changer la répartition ou retirer votre cabinet en tout temps. Les honoraires, s\'il y en a, relèvent du cabinet.': ['You can change the split or remove your firm at any time. Fees, if any, are the firm\'s own.', 'Puede cambiar el reparto o retirar su despacho en todo momento. Los honorarios, si los hay, corresponden al despacho.'],
    'Invitation : travailler dans mon dossier 60secondes': ['Invitation: work in my 60secondes file', 'Invitación: trabajar en mi expediente 60secondes'],
    'Bonjour,\n\nJ\'utilise 60secondes pour la comptabilité de mon entreprise. J\'aimerais que vous puissiez y travailler directement (tenue de livres, taxes, paie, fin d\'exercice) et, si vous le souhaitez, devenir cabinet certifié.\n\nVous pouvez commencer ici : https://www.60sec.ca\n\nMerci !': ['Hello,\n\nI use 60secondes for my business accounting. I would like you to be able to work in it directly (bookkeeping, taxes, payroll, year-end) and, if you wish, become a certified firm.\n\nYou can start here: https://www.60sec.ca\n\nThank you!', 'Hola:\n\nUtilizo 60secondes para la contabilidad de mi empresa. Me gustaría que pudiera trabajar en ella directamente (contabilidad, impuestos, nómina, cierre de ejercicio) y, si lo desea, convertirse en despacho certificado.\n\nPuede empezar aquí: https://www.60sec.ca\n\n¡Gracias!'],
    ' n\'est plus votre cabinet.': [' is no longer your firm.', ' ya no es su despacho.'],
    'Annuaire': ['Directory', 'Directorio'],
    'Mon cabinet comptable': ['My accounting firm', 'Mi despacho contable'],
    'Mon cabinet': ['My firm', 'Mi despacho'],
    'Qui fait quoi': ['Who does what', 'Quién hace qué'],
    'Votre cabinet': ['Your firm', 'Su despacho']
  };
  function L(s) { var d = LG === 'fr' ? null : DICO[s]; return d ? d[LG === 'en' ? 0 : 1] : s; }

  /* ---------- État ---------- */
  function vierge() { return { cabinet: null, rep: {}, plafonds: {}, envoye: '', maj: '' }; }
  function normal(v) { v = v && typeof v === 'object' ? v : vierge(); if (!v.rep || typeof v.rep !== 'object') v.rep = {}; if (!v.plafonds || typeof v.plafonds !== 'object') v.plafonds = {}; if (v.cabinet === undefined) v.cabinet = null; return v; }
  var S = vierge();
  /* Seuls les administrateurs modifient (le serveur refuse les autres) ; faux tant que le serveur n'a pas répondu. */
  var modifiable = false, charge = false;
  function lectureSeule() { if (modifiable) return false; avis(L('Seul un administrateur peut choisir ou retirer le cabinet.')); return true; }
  var URL_ETAT = 'MonCabinet.ashx', tEnvoi = null;
  function envoyer() {
    tEnvoi = null;
    fetch(URL_ETAT, { method: 'POST', credentials: 'same-origin', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(S) })
      .then(function (r) { if (!r.ok) throw new Error(r.status); actualiserQfq(); })
      .catch(function () { avis(L('Enregistrement impossible pour l\'instant. Réessayez.')); });
  }
  function sauver() {
    if (!modifiable) return;
    S.maj = new Date().toISOString();
    clearTimeout(tEnvoi); tEnvoi = setTimeout(envoyer, 400);
    try { document.dispatchEvent(new CustomEvent('s60:mon-cabinet', { detail: JSON.parse(JSON.stringify(S)) })); } catch (e) {}
  }
  /* Lecture à l'ouverture. Un ancien état gardé dans ce navigateur est repris une seule fois, si le serveur n'a encore rien. */
  function charger() {
    fetch(URL_ETAT, { credentials: 'same-origin', cache: 'no-store' }).then(function (r) { if (!r.ok) throw new Error(r.status); return r.json(); }).then(function (d) {
      var local = null; try { local = JSON.parse(localStorage.getItem(CLE) || 'null'); } catch (e) {}
      modifiable = !!(d && d.modifiable); charge = true;
      if (d && d.etat) S = normal(d.etat);
      else if (local && typeof local === 'object' && (local.cabinet || (local.rep && Object.keys(local.rep).length)) && modifiable) { S = normal(local); sauver(); }
      if (modifiable) { try { localStorage.removeItem(CLE); } catch (e) {} }
      page.removeAttribute('aria-busy'); toutRendre();
    }).catch(function () { page.removeAttribute('aria-busy'); avis(L('Lecture impossible pour l\'instant. Rechargez la page.')); });
  }
  window.S60MonCabinet = { lire: function () { return JSON.parse(JSON.stringify(S)); }, ecrire: function (e) { S = normal(e); sauver(); toutRendre(); } };

  /* ---------- Avis ---------- */
  var avisEl = document.createElement('div'); avisEl.className = 's60c-avis'; avisEl.setAttribute('role', 'status'); avisEl.hidden = true; document.body.appendChild(avisEl);
  var tAvis; function avis(t) { avisEl.textContent = t; avisEl.hidden = false; clearTimeout(tAvis); tAvis = setTimeout(function () { avisEl.hidden = true; }, 3000); }

  /* ---------- Structure : en-tête + onglets ---------- */
  var tete = $('.boite:not(.cab-associe)', page), h1 = $('.cab-head h1', page), sous = $('.cab-head .sub', page);
  var lede = $('.cab-lede', page), outils = $('.cab-outils', page), liste = $('#cabListe', page), videListe = $('#cabVide', page);
  if (h1) h1.textContent = L('Mon cabinet comptable');
  if (sous) sous.textContent = L('Votre cabinet, ce qu\'il fait au nom de votre entreprise et ce que vous gardez.');

  var nbCab = liste ? $$('.cab-carte', liste).length : 0;
  var nav = document.createElement('div'); nav.className = 's60c-onglets'; nav.setAttribute('role', 'tablist');
  nav.innerHTML = '<button type="button" role="tab" data-v="moncab" id="s60c-t-moncab" aria-controls="s60c-v-moncab">' + ic('handshake') + L('Mon cabinet') + '</button>' +
    '<button type="button" role="tab" data-v="qfq" id="s60c-t-qfq" aria-controls="s60c-v-qfq">' + ic('users') + L('Qui fait quoi') + '</button>' +
    '<button type="button" role="tab" data-v="annuaire" id="s60c-t-annuaire" aria-controls="s60c-v-annuaire">' + ic('search') + L('Cabinets certifiés ') + '<span class="n">' + nbCab + '</span></button>';
  tete.appendChild(nav);

  function vue(id) { var d = document.createElement('div'); d.className = 's60c-vue'; d.id = 's60c-v-' + id; d.setAttribute('role', 'tabpanel'); d.setAttribute('aria-labelledby', 's60c-t-' + id); return d; }
  var vMon = vue('moncab'), vQfq = vue('qfq'), vAnn = vue('annuaire');
  tete.parentNode.insertBefore(vMon, tete.nextSibling);
  vMon.parentNode.insertBefore(vQfq, vMon.nextSibling);
  vQfq.parentNode.insertBefore(vAnn, vQfq.nextSibling);
  /* L'annuaire d'origine (texte, recherche, cartes, message vide) passe dans son onglet ; les écouteurs suivent. */
  var boiteAnn = document.createElement('div'); boiteAnn.className = 's60c-boite';
  boiteAnn.innerHTML = '<div class="s60c-etiq">' + L('Annuaire') + '</div><h2 style="margin:2px 0 10px">' + L('Cabinets certifiés 60secondes') + '</h2>';
  if (lede) boiteAnn.appendChild(lede);
  if (outils) boiteAnn.appendChild(outils);
  vAnn.appendChild(boiteAnn);
  if (liste) vAnn.appendChild(liste);
  if (videListe) vAnn.appendChild(videListe);
  var inviter = document.createElement('div'); inviter.className = 's60c-inviter';
  inviter.innerHTML = '<div class="t"><b>' + L('Votre comptable n\'est pas dans la liste ?') + '</b>' + L('Invitez-le : il pourra travailler dans votre dossier et devenir certifié.') + '</div>' +
    '<a class="s60c-btn" data-s60c="inviter" href="#">' + ic('mail') + L('Inviter mon comptable') + '</a>';
  vAnn.appendChild(inviter);

  var courante = '';
  function montrer(id, focus) {
    courante = id;
    $$('button[role=tab]', nav).forEach(function (b) { var on = b.getAttribute('data-v') === id; b.setAttribute('aria-selected', on ? 'true' : 'false'); b.tabIndex = on ? 0 : -1; if (on && focus) b.focus(); if (on && b.scrollIntoView && nav.scrollWidth > nav.clientWidth) nav.scrollLeft = b.offsetLeft - 16; });
    [vMon, vQfq, vAnn].forEach(function (v) { v.hidden = v.id !== 's60c-v-' + id; });
    if (id === 'qfq') chargerQfq();
    try { sessionStorage.setItem(CLE + '-onglet', id); } catch (e) {}
  }
  nav.addEventListener('click', function (e) { var b = e.target.closest('button[role=tab]'); if (b) montrer(b.getAttribute('data-v')); });
  nav.addEventListener('keydown', function (e) {
    if (e.key !== 'ArrowRight' && e.key !== 'ArrowLeft') return;
    var ids = ['moncab', 'qfq', 'annuaire'], i = ids.indexOf(courante);
    montrer(ids[(i + (e.key === 'ArrowRight' ? 1 : 2)) % 3], true); e.preventDefault();
  });

  /* ---------- Cartes de l'annuaire : lire les données et ajouter « Choisir » ---------- */
  function lireCarte(c) {
    var mail = $('.cab-actions a[href^="mailto:"]', c), site = $('.cab-actions a.sec', c), tel = $('.cab-actions .tel', c);
    return {
      nom: ($('h2', c) || {}).textContent || '', resp: ($('.cab-resp', c) || {}).textContent || '',
      init: ($('.cab-av', c) || {}).textContent || '', cert: (($('.cab-cert', c) || {}).textContent || '').trim(),
      lieu: (($('.cab-badges .lieu', c) || {}).textContent || '').trim(), langues: (($('.cab-badges .lang', c) || {}).textContent || '').trim(),
      courriel: mail ? mail.getAttribute('href').replace(/^mailto:/, '') : '', site: site ? site.getAttribute('href') : '',
      tel: tel ? tel.textContent.replace(/^T[ée]l\.?\s*/, '').trim() : ''
    };
  }
  var CARTES = liste ? $$('.cab-carte', liste) : [];
  CARTES.forEach(function (c) {
    var b = document.createElement('button'); b.type = 'button'; b.className = 's60c-choisir';
    b.addEventListener('click', function () {
      if (lectureSeule()) return;
      var d = lireCarte(c); if (S.cabinet && S.cabinet.nom === d.nom) return;
      var avant = S.cabinet; S.cabinet = d; S.envoye = ''; sauver(); toutRendre(); montrer('moncab');
      avis(avant ? L('Cabinet changé. Votre répartition est conservée.') : d.nom + L(' est maintenant votre cabinet.'));
    });
    var act = $('.cab-actions', c); if (act) act.appendChild(b);
  });
  function rendreCartes() {
    CARTES.forEach(function (c) {
      var on = !!(S.cabinet && S.cabinet.nom === ($('h2', c) || {}).textContent);
      c.classList.toggle('s60c-choisi', on);
      var b = $('.s60c-choisir', c); b.classList.toggle('on', on);
      b.innerHTML = on ? ic('check-circle') + L('Votre cabinet') : ic('plus') + L('Choisir ce cabinet');
      b.setAttribute('aria-pressed', on ? 'true' : 'false');
    });
  }

  /* ---------- ' + L('Clé comptable') + ' (Paramètres › Comptable), lecture seule ---------- */
  var cle = { etat: 'lecture', val: '' };
  function lireCle() {
    if (window.__s60CleApercu != null) { cle = { etat: 'ok', val: window.__s60CleApercu }; rendreMon(); return; }
    fetch('wbfSetting', { credentials: 'same-origin' }).then(function (r) { return r.text(); }).then(function (h) {
      var d = new DOMParser().parseFromString(h, 'text/html');
      var cache = Array.prototype.filter.call(d.querySelectorAll('input[type=hidden]'), function (i) { return i.value === 'COMPTABLE' && /hidShortName/.test(i.name); })[0];
      var champ = cache && cache.closest('.field') && cache.closest('.field').querySelector('input.riTextBox, input[type=text]');
      cle = champ ? { etat: 'ok', val: champ.value || '' } : { etat: 'inconnu', val: '' };
      rendreMon();
    }).catch(function () { cle = { etat: 'inconnu', val: '' }; rendreMon(); });
  }

  /* ---------- Vue 1 : Mon cabinet ---------- */
  var retraitArme = false;
  function rendreMon() {
    var cab = S.cabinet, h = '';
    if (charge && !modifiable) h += '<p class="s60c-lecture">' + ic('lock') + L('Consultation seulement : seul un administrateur de votre compagnie peut choisir ou retirer le cabinet.') + '</p>';
    /* Associé au serveur (encadré du haut) : ne pas dire « pas encore de cabinet ». */
    if (!cab && page.getAttribute('data-associe')) {
      /* rien : le cabinet est déjà montré */
    } else if (!cab) {
      h += '<section class="s60c-boite"><div class="s60c-vide"><div class="ill">' + ic('handshake') + '</div><div class="t">' +
        '<h2>' + L('Vous n\'avez pas encore de cabinet comptable') + '</h2><p class="aide">' + L('Choisissez un cabinet certifié ou invitez votre propre comptable. Vous décidez ensuite, activité par activité, ce qu\'il fait au nom de votre entreprise.') + '</p></div>' +
        '<div class="s60c-actions"><button type="button" class="s60c-btn p" data-s60c="voir-ann">' + ic('search') + L('Voir les cabinets certifiés') + '</button>' +
        '<a class="s60c-btn" data-s60c="inviter" href="#">' + ic('mail') + L('Inviter mon comptable') + '</a></div></div></section>';
    } else {
      h += '<section class="s60c-boite"><div class="s60c-moncab"><div class="av" aria-hidden="true">' + esc(cab.init) + '</div><div class="t">' +
        '<div class="s60c-etiq">' + L('Votre cabinet') + '</div><h2>' + esc(cab.nom) + '</h2><div class="resp">' + esc(cab.resp) + (cab.lieu ? ' · ' + esc(cab.lieu) : '') + (cab.tel ? ' · Tél. ' + esc(cab.tel) : '') + '</div>' +
        '<div class="s60c-puces">' + (cab.cert ? '<span class="s60c-puce ok">' + ic('check-circle') + esc(cab.cert) + '</span>' : '') + (cab.langues ? '<span class="s60c-puce">' + esc(cab.langues) + '</span>' : '') + '</div></div>' +
        '<div class="s60c-actions">' + (cab.courriel ? '<a class="s60c-btn p" href="mailto:' + esc(cab.courriel) + '">' + ic('mail') + L('Écrire') + '</a>' : '') +
        (cab.site ? '<a class="s60c-btn" href="' + esc(cab.site) + '" target="_blank" rel="noopener">' + ic('globe') + L('Site web') + '</a>' : '') + '</div></div>' +
        '<hr class="s60c-sep"><div style="display:flex;justify-content:space-between;align-items:baseline;gap:10px;flex-wrap:wrap"><h2>' + L('Qui fait quoi') + '</h2><button type="button" class="s60c-btn lien" data-s60c="voir-qfq">' + L('Voir la répartition') + '</button></div>' +
        '<p class="aide">' + L('Action par action : ce que vous faites, ce que fait votre cabinet, ce que vous partagez et ce que 60secondes fait seul.') + '</p>' +
        '<div class="s60c-actions" style="margin-top:16px"><button type="button" class="s60c-btn" data-s60c="voir-ann">' + ic('refresh') + L('Changer de cabinet') + '</button>' +
        '<button type="button" class="s60c-btn lien" data-s60c="retirer">' + (retraitArme ? L('Confirmer : retirer ') + esc(cab.nom) : L('Retirer ce cabinet')) + '</button></div></section>';
    }
    /* ' + L('Accès et garde-fous') + ' */
    var cleTxt = cle.etat === 'lecture' ? L('Vérification…') : cle.etat === 'inconnu' ? L('Impossible de lire vos paramètres pour l\'instant.') : cle.val ? L('Clé créée (••••') + esc(cle.val.slice(-4)) + L('). Le cabinet consulte vos données sans être un utilisateur de votre compte.') : L('Aucune clé pour l\'instant. Créez-la dans Paramètres › Comptable, puis donnez-la à votre cabinet.');
    h += '<section class="s60c-boite"><h2>' + L('Accès et garde-fous') + '</h2><p class="aide">' + L('Ce qui protège votre entreprise quand le cabinet agit en son nom.') + '</p><div class="s60c-garde">' +
      '<div class="' + (cle.val ? 'ok' : cle.etat === 'ok' ? 'warn' : '') + '">' + ic('key') + '<div><b>' + L('Clé comptable') + '</b><span>' + cleTxt + '</span>' + (cle.etat === 'ok' ? '<a class="s60c-btn lien" href="wbfSetting" target="_top">' + L('Ouvrir Paramètres › Comptable') + '</a>' : '') + '</div></div>' +
      '<div>' + ic('lock') + '<div><b>' + L('Vous gardez le contrôle') + '</b><span>' + L('Vous pouvez changer la répartition ou retirer votre cabinet en tout temps. Les honoraires, s\'il y en a, relèvent du cabinet.') + '</span></div></div>' +
      '</div></section>';
    vMon.innerHTML = h;
  }
  /* ---------- Vue 2 : Qui fait quoi ----------
     La page QuiFaitQuoi.aspx (répartition action par action, inventaire 60secondes) dans un cadre.
     Chargée à la première ouverture de l'onglet ; rechargée si le cabinet choisi change (elle l'affiche). */
  var cadreQfq = null, cabQfq = null;
  function rendreQfq() {
    if (!cadreQfq) {
      vQfq.innerHTML = '<iframe class="s60c-qfq-cadre" title="Qui fait quoi"></iframe>';
      cadreQfq = $('iframe', vQfq);
    }
  }
  /* Après l'enregistrement : si le cabinet a changé, la page relit son contexte au serveur. */
  function actualiserQfq() {
    var nom = S.cabinet ? S.cabinet.nom : '';
    if (cadreQfq && cadreQfq.getAttribute('src') && cabQfq !== nom) { cabQfq = nom; cadreQfq.contentWindow.location.reload(); }
  }
  function chargerQfq() { if (cadreQfq && !cadreQfq.getAttribute('src')) { cabQfq = S.cabinet ? S.cabinet.nom : ''; cadreQfq.setAttribute('src', 'QuiFaitQuoi'); } }
  function mailInvitation() {
    return 'mailto:?subject=' + encodeURIComponent(L('Invitation : travailler dans mon dossier 60secondes')) +
      '&body=' + encodeURIComponent(L('Bonjour,\n\nJ\'utilise 60secondes pour la comptabilité de mon entreprise. J\'aimerais que vous puissiez y travailler directement (tenue de livres, taxes, paie, fin d\'exercice) et, si vous le souhaitez, devenir cabinet certifié.\n\nVous pouvez commencer ici : https://www.60sec.ca\n\nMerci !'));
  }
  /* ---------- Événements ---------- */
  page.addEventListener('click', function (e) {
    var b = e.target.closest('[data-s60c]'); if (!b) return;
    var k = b.getAttribute('data-s60c');
    if (k === 'voir-ann') { montrer('annuaire'); var champ = $('#cabRecherche'); if (champ) champ.focus(); }
    else if (k === 'voir-qfq') montrer('qfq');
    else if (k === 'inviter') { b.setAttribute('href', mailInvitation()); }
    else if (k === 'retirer' && lectureSeule()) { return; }
    else if (k === 'retirer') {
      if (!retraitArme) { retraitArme = true; rendreMon(); var bt = $('[data-s60c="retirer"]', vMon); if (bt) bt.focus(); setTimeout(function () { if (retraitArme) { retraitArme = false; rendreMon(); } }, 6000); return; }
      retraitArme = false; var nom = S.cabinet && S.cabinet.nom; S.cabinet = null; S.envoye = ''; sauver(); toutRendre(); avis(nom + L(' n\'est plus votre cabinet.'));
    }
  });

  function toutRendre() { rendreMon(); rendreQfq(); rendreCartes(); droits(); }
  /* Lecture seule : les contrôles de modification sont désactivés (le serveur refuse de toute façon). */
  function droits() {
    page.classList.toggle('s60c-ro', charge && !modifiable);
    $$('.s60c-choisir, [data-s60c="retirer"]', page).forEach(function (el) { el.disabled = charge && !modifiable; });
  }
  page.setAttribute('aria-busy', 'true'); toutRendre(); lireCle(); charger();
  var dep = ''; try { dep = sessionStorage.getItem(CLE + '-onglet') || ''; } catch (e) {}
  montrer(dep || (S.cabinet ? 'moncab' : 'moncab'));
})();

