/* (T566) Portail comptable — « Messages internes » entre les employés du cabinet.
   La boîte #cm est construite ici ; les données viennent de la page hôte
   (POST op=msglist / msgsend / msgclasse, réponse JSON ; procs s1184-s1186).
   Visibilité décidée par le serveur : employé = ses messages, superviseur = + ceux
   des membres qu'il supervise, administrateur = tous. */
(function () {
  'use strict';
  var BOITE = document.getElementById('cm');
  if (!BOITE) return;
  var LG = (window.CM_LANG || 'fr').toLowerCase();
  if (LG !== 'en' && LG !== 'es') LG = 'fr';
  var LOC = { fr: 'fr-CA', en: 'en-CA', es: 'es' }[LG];

  // ---- Traductions (clé = texte français) : [anglais, espagnol] ----
  var I18N = {
    'Messages internes': ['Internal messages', 'Mensajes internos'],
    'Regroupé par': ['Grouped by', 'Agrupado por'],
    'Date': ['Date', 'Fecha'],
    'Employé': ['Employee', 'Empleado'],
    'Couleur': ['Colour', 'Color'],
    'Aucun': ['None', 'Ninguno'],
    'Toutes les couleurs': ['All colours', 'Todos los colores'],
    'Rouge': ['Red', 'Rojo'], 'Jaune': ['Yellow', 'Amarillo'], 'Bleu': ['Blue', 'Azul'], 'Noir': ['Black', 'Negro'],
    'Retour à faire seulement': ['Reply pending only', 'Solo respuesta pendiente'],
    'Messages classés': ['Filed messages', 'Mensajes archivados'],
    'Période': ['Period', 'Periodo'],
    '7 jours': ['7 days', '7 días'], '1 mois': ['1 month', '1 mes'], '3 mois': ['3 months', '3 meses'], '12 mois': ['12 months', '12 meses'],
    'Message': ['Message', 'Mensaje'],
    'Statut': ['Status', 'Estado'],
    'Retour par': ['Reply by', 'Respuesta de'],
    'Action': ['Action', 'Acción'],
    'Agir': ['Act', 'Actuar'],
    'Replier': ['Collapse', 'Contraer'], 'Déplier': ['Expand', 'Expandir'],
    "Aujourd'hui": ['Today', 'Hoy'], 'Hier': ['Yesterday', 'Ayer'],
    'Les 7 derniers jours': ['Last 7 days', 'Últimos 7 días'],
    'Les 30 derniers jours': ['Last 30 days', 'Últimos 30 días'],
    'Plus ancien': ['Older', 'Más antiguos'],
    '{0} message': ['{0} message', '{0} mensaje'],
    '{0} messages': ['{0} messages', '{0} mensajes'],
    'De': ['From', 'De'], 'À': ['To', 'Para'],
    'Retour': ['Reply', 'Respuesta'],
    'Retour urgent à faire': ['Urgent reply needed', 'Respuesta urgente pendiente'],
    'Retour à faire': ['Reply needed', 'Respuesta pendiente'],
    'Retour à faire, moins urgent': ['Reply needed, less urgent', 'Respuesta pendiente, menos urgente'],
    'Retour non urgent': ['Non-urgent reply', 'Respuesta no urgente'],
    'Retour à faire, non urgent': ['Reply needed, not urgent', 'Respuesta pendiente, no urgente'],
    'Réglé': ['Settled', 'Resuelto'],
    'Tout est réglé': ['All settled', 'Todo resuelto'],
    'Retour fait': ['Replied', 'Respondido'],
    'Classé': ['Filed', 'Archivado'],
    'Aucun message avec ces filtres.': ['No message matches these filters.', 'Ningún mensaje con estos filtros.'],
    'Aucun message pour l\'instant. Écrivez à un collègue avec « + Message ».': ['No messages yet. Write to a colleague with “+ Message”.', 'Aún no hay mensajes. Escriba a un colega con « + Mensaje ».'],
    'Retours urgents à faire': ['Urgent replies needed', 'Respuestas urgentes pendientes'],
    'Retours à faire, moins urgents': ['Replies needed, less urgent', 'Respuestas pendientes, menos urgentes'],
    'Échange avec {0}': ['Exchange with {0}', 'Intercambio con {0}'],
    'Échange entre {0} et {1}': ['Exchange between {0} and {1}', 'Intercambio entre {0} y {1}'],
    '{0} par {1}': ['{0} by {1}', '{0} por {1}'],
    'Envoi': ['Sent', 'Envío'],
    'Retour de {0}': ['Reply from {0}', 'Respuesta de {0}'],
    'Écrire le message': ['Write the message', 'Escribir el mensaje'],
    'Couleur du retour': ['Reply colour', 'Color de la respuesta'],
    'Couleur du message': ['Message colour', 'Color del mensaje'],
    'Classer le message': ['File the message', 'Archivar el mensaje'],
    'Remettre dans la liste': ['Put back in the list', 'Devolver a la lista'],
    'Fermer': ['Close', 'Cerrar'],
    'Envoyer le retour': ['Send the reply', 'Enviar la respuesta'],
    'Envoyer': ['Send', 'Enviar'],
    'Nouveau message': ['New message', 'Nuevo mensaje'],
    'De {0}, à un employé du cabinet': ['From {0}, to a firm employee', 'De {0}, a un empleado del despacho'],
    'Votre message': ['Your message', 'Su mensaje'],
    'Vous voyez cet échange comme {0} ; seules les deux personnes peuvent y répondre.': ['You see this exchange as {0}; only the two people can reply.', 'Ve este intercambio como {0}; solo las dos personas pueden responder.'],
    'administrateur': ['administrator', 'administrador'],
    'superviseur': ['supervisor', 'supervisor'],
    'Aucun autre employé dans le cabinet.': ['No other employee in the firm.', 'Ningún otro empleado en el despacho.'],
    'Le message n\'a pas pu être envoyé.': ['The message could not be sent.', 'No se pudo enviar el mensaje.'],
    'L\'opération n\'a pas pu être faite.': ['The operation could not be completed.', 'No se pudo realizar la operación.'],
    'Imprimer': ['Print', 'Imprimir'],
    'Rien à imprimer : aucun message avec ces filtres.': ['Nothing to print: no message matches these filters.', 'Nada que imprimir: ningún mensaje con estos filtros.'],
    'La fenêtre d’impression a été bloquée par le navigateur. Autorisez les fenêtres surgissantes pour ce site, puis réessayez.': ['The print window was blocked by the browser. Allow pop-ups for this site, then try again.', 'El navegador bloqueó la ventana de impresión. Permita las ventanas emergentes para este sitio y vuelva a intentarlo.'],
    'Imprimé le {0}': ['Printed on {0}', 'Impreso el {0}'],
    'Moi': ['Me', 'Yo']
  };
  function tr(s) {
    var v = Array.prototype.slice.call(arguments, 1), r = s;
    if (LG !== 'fr' && I18N[s]) r = I18N[s][LG === 'en' ? 0 : 1];
    return r.replace(/\{(\d)\}/g, function (m, i) { return v[i] != null ? v[i] : m; });
  }
  function esc(s) { return String(s == null ? '' : s).replace(/[&<>"']/g, function (c) { return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]; }); }
  function msg(t) { if (window.showAppMessage) window.showAppMessage(t); }

  var COUL = {
    rouge: { n: 'Rouge', st: 'Retour urgent à faire', ex: 'Retour urgent à faire', o: 0 },
    jaune: { n: 'Jaune', st: 'Retour à faire', ex: 'Retour à faire, moins urgent', o: 1 },
    bleu: { n: 'Bleu', st: 'Retour non urgent', ex: 'Retour à faire, non urgent', o: 2 },
    noir: { n: 'Noir', st: 'Réglé', ex: 'Tout est réglé', o: 3 }
  };
  var PER = { '7': 7, '1': 31, '3': 92, '12': 366 };
  var F = { grp: 'date', coul: 'toutes', per: '12', pli: false };
  // Ouverture de la boîte mémorisée dans le navigateur
  try { F.pli = localStorage.getItem('mj.pli.cm') === '1'; } catch (e) { }
  var D = null;          // { me, admin, sup, mem:[], msgs:[] }
  var FILS = [];         // fils : { r: racine, l: [messages dans l'ordre], der, cl }
  var NOMS = {};

  var SVG_IN = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.6" stroke-linecap="round" stroke-linejoin="round"><path d="M17 7L7 17M7 9v8h8"/></svg>';
  var SVG_OUT = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.6" stroke-linecap="round" stroke-linejoin="round"><path d="M7 17L17 7M9 7h8v8"/></svg>';
  var SVG_ENTRE = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round"><path d="M4 9h14l-3-3M20 15H6l3 3"/></svg>';
  var SVG_X = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.4" stroke-linecap="round"><path d="M6 6l12 12M18 6L6 18"/></svg>';
  var SVG_PLI = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><path d="M6 15l6-6 6 6"/></svg>';

  function poster(op, donnees) {
    var corps = 'op=' + op;
    for (var k in donnees) if (donnees.hasOwnProperty(k)) corps += '&' + k + '=' + encodeURIComponent(donnees[k]);
    return fetch(location.pathname, { method: 'POST', credentials: 'same-origin', headers: { 'Content-Type': 'application/x-www-form-urlencoded' }, body: corps })
      .then(function (r) { return r.json(); });
  }

  // ---- Dates ----
  function dt(s) { var p = s.split(/[-T:]/); return new Date(+p[0], p[1] - 1, +p[2], +p[3] || 0, +p[4] || 0, +p[5] || 0); }
  function jour0(d) { return new Date(d.getFullYear(), d.getMonth(), d.getDate()); }
  function ecartJours(d) { return Math.round((jour0(new Date()) - jour0(d)) / 86400000); }
  function dateLib(d) {
    var s = d.toLocaleDateString(LOC, { day: 'numeric', month: 'short', year: 'numeric' });
    return s;
  }
  function heureLib(d) {
    if (LG === 'fr') return d.getHours() + ' h ' + ('0' + d.getMinutes()).slice(-2);
    return d.toLocaleTimeString(LOC, { hour: 'numeric', minute: '2-digit' });
  }

  // ---- Données → fils ----
  function preparer() {
    NOMS = {};
    D.mem.forEach(function (m) { NOMS[m.id] = m.nom; });
    var parId = {}, fils = [];
    D.msgs.forEach(function (m) { m.d = dt(m.t); });
    D.msgs.forEach(function (m) { if (!m.p) { parId[m.id] = { r: m, l: [m], cl: m.cl }; fils.push(parId[m.id]); } });
    D.msgs.forEach(function (m) { if (m.p && parId[m.p]) parId[m.p].l.push(m); });
    fils.forEach(function (f) {
      f.l.sort(function (a, b) { return a.d - b.d || a.id - b.id; });
      f.der = f.l[f.l.length - 1];
      f.ouvert = f.der.c !== 'noir';
    });
    fils.sort(function (a, b) { return b.der.d - a.der.d; });
    FILS = fils;
  }
  function nom(id, repli) { return NOMS[id] || repli || ''; }
  function autre(f) {
    var r = f.r;
    if (r.de === D.me) return r.a;
    if (r.a === D.me) return r.de;
    return '';
  }
  function statut(m, f) {
    if (m !== f.der) return tr('Retour fait');
    return tr(COUL[m.c] ? COUL[m.c].st : 'Réglé');
  }

  function filtres() {
    var lim = PER[F.per] || 366;
    return FILS.filter(function (f) {
      if (ecartJours(f.der.d) > lim) return false;
      if (F.coul === 'classes') return f.cl;
      if (f.cl) return false;
      if (F.coul === 'afaire') return f.ouvert;
      if (F.coul !== 'toutes') return f.der.c === F.coul;
      return true;
    });
  }
  function groupe(f) {
    if (F.grp === 'aucun') return { k: '', o: 0, lib: '' };
    if (F.grp === 'coul') { var c = COUL[f.der.c] || COUL.noir; return { k: f.der.c, o: c.o, lib: tr(c.n) }; }
    if (F.grp === 'emp') {
      var a = autre(f);
      if (a) return { k: a, o: 0, lib: nom(a) };
      var k = [f.r.de, f.r.a].sort().join('|');
      return { k: k, o: 0, lib: nom(f.r.de, f.r.deNom) + ' ↔ ' + nom(f.r.a, f.r.aNom) };
    }
    var j = ecartJours(f.der.d);
    if (j <= 0) return { k: 'a', o: 0, lib: tr("Aujourd'hui") };
    if (j === 1) return { k: 'h', o: 1, lib: tr('Hier') };
    if (j <= 7) return { k: 's', o: 2, lib: tr('Les 7 derniers jours') };
    if (j <= 30) return { k: 'm', o: 3, lib: tr('Les 30 derniers jours') };
    return { k: 'v', o: 4, lib: tr('Plus ancien') };
  }

  // ---- Rendu de la boîte ----
  function construire() {
    BOITE.innerHTML =
      '<div class="cm-tete"><h2 id="cm-h">' + tr('Messages internes') + '</h2>' +
      '<span class="cm-pas r" id="cm-nr" title="' + esc(tr('Retours urgents à faire')) + '"></span>' +
      '<span class="cm-pas j" id="cm-nj" title="' + esc(tr('Retours à faire, moins urgents')) + '"></span>' +
      '<label class="cm-dd"><span>' + tr('Regroupé par') + '</span><select id="cm-grp" aria-label="' + esc(tr('Regroupé par')) + '">' +
        '<option value="date">' + tr('Date') + '</option><option value="emp">' + tr('Employé') + '</option><option value="coul">' + tr('Couleur') + '</option><option value="aucun">' + tr('Aucun') + '</option></select></label>' +
      '<label class="cm-dd"><select id="cm-coul" aria-label="' + esc(tr('Couleur')) + '">' +
        '<option value="toutes">' + tr('Toutes les couleurs') + '</option><option value="rouge">' + tr('Rouge') + '</option><option value="jaune">' + tr('Jaune') + '</option>' +
        '<option value="bleu">' + tr('Bleu') + '</option><option value="noir">' + tr('Noir') + '</option><option value="afaire">' + tr('Retour à faire seulement') + '</option>' +
        '<option value="classes">' + tr('Messages classés') + '</option></select></label>' +
      '<label class="cm-dd"><span>' + tr('Période') + '</span><select id="cm-per" aria-label="' + esc(tr('Période')) + '">' +
        '<option value="7">' + tr('7 jours') + '</option><option value="1">' + tr('1 mois') + '</option><option value="3">' + tr('3 mois') + '</option><option value="12" selected>' + tr('12 mois') + '</option></select></label>' +
      '<button type="button" class="cm-nouv" id="cm-nouv"><span aria-hidden="true">+</span> ' + tr('Message') + '</button>' +
      '<span class="cm-nb" id="cm-nb"></span>' +
      '<button type="button" class="cm-impr" id="cm-impr" title="' + esc(tr('Imprimer')) + '">🖨 ' + tr('Imprimer') + '</button>' +
      '<button type="button" class="cm-pli" id="cm-pli" aria-expanded="' + (F.pli ? 'false' : 'true') + '" aria-label="' + esc(tr(F.pli ? 'Déplier' : 'Replier')) + '">' + SVG_PLI + '</button></div>' +
      '<div class="cm-corps" id="cm-corps"' + (F.pli ? ' hidden' : '') + '></div>';
    BOITE.setAttribute('aria-labelledby', 'cm-h');
    document.getElementById('cm-grp').addEventListener('change', function () { F.grp = this.value; rendre(); });
    document.getElementById('cm-coul').addEventListener('change', function () { F.coul = this.value; rendre(); });
    document.getElementById('cm-per').addEventListener('change', function () { F.per = this.value; rendre(); });
    document.getElementById('cm-nouv').addEventListener('click', ouvrirNouveau);
    document.getElementById('cm-impr').addEventListener('click', imprimer);
    document.getElementById('cm-pli').addEventListener('click', function () {
      F.pli = !F.pli;
      try { localStorage.setItem('mj.pli.cm', F.pli ? '1' : '0'); } catch (e) { }
      this.setAttribute('aria-expanded', F.pli ? 'false' : 'true');
      this.setAttribute('aria-label', tr(F.pli ? 'Déplier' : 'Replier'));
      document.getElementById('cm-corps').hidden = F.pli;
    });
    document.getElementById('cm-corps').addEventListener('click', function (e) {
      var b = e.target.closest('[data-fil]');
      if (b) ouvrirFil(+b.getAttribute('data-fil'));
    });
  }

  function ligne(m, f, sous) {
    var entrant = m.a === D.me, sortant = m.de === D.me;
    var sens = sortant ? '<span class="cm-f sort">' + SVG_OUT + '</span>' : (entrant ? '<span class="cm-f">' + SVG_IN + '</span>' : '<span class="cm-f">' + SVG_ENTRE + '</span>');
    var emp = sortant ? '<span>' + tr('À') + '</span> <b>' + esc(nom(m.a, m.aNom)) + '</b>'
            : entrant ? '<span>' + tr('De') + '</span> <b>' + esc(nom(m.de, m.deNom)) + '</b>'
            : '<b>' + esc(nom(m.de, m.deNom)) + '</b> <span>→</span> <b>' + esc(nom(m.a, m.aNom)) + '</b>';
    var ouvert = m === f.der && m.c !== 'noir';
    return '<tr' + (sous ? ' class="cm-sous"' : '') + '>' +
      '<td class="cm-ret">' + (sous ? '↳' : '') + '</td>' +
      '<td class="cm-pt"><i class="cm-c ' + esc(m.c) + '"></i></td>' +
      '<td class="cm-sens">' + sens + '</td>' +
      '<td class="cm-emp">' + emp + '</td>' +
      '<td class="cm-tx" title="' + esc(m.tx) + '">' + (sous ? '<em>' + tr('Retour') + ' ·</em>' : '') + esc(m.tx) + '</td>' +
      '<td class="cm-d">' + esc(dateLib(m.d)) + '</td>' +
      '<td class="cm-h">' + esc(heureLib(m.d)) + '</td>' +
      '<td class="cm-st">' + esc(f.cl && m === f.der ? tr('Classé') : statut(m, f)) + '</td>' +
      '<td class="cm-rp">' + (ouvert ? esc(nom(m.a, m.aNom)) : '') + '</td>' +
      '<td class="cm-ac"><button type="button" class="cm-agir" data-fil="' + f.r.id + '">' + tr('Agir') + '</button></td></tr>';
  }

  function rendre() {
    var ouverts = FILS.filter(function (f) { return !f.cl && f.ouvert && ecartJours(f.der.d) <= (PER[F.per] || 366); });
    document.getElementById('cm-nr').textContent = ouverts.filter(function (f) { return f.der.c === 'rouge'; }).length || '';
    document.getElementById('cm-nj').textContent = ouverts.filter(function (f) { return f.der.c === 'jaune'; }).length || '';
    var liste = filtres();
    var nb = 0;
    liste.forEach(function (f) { nb += f.l.length; });
    document.getElementById('cm-nb').textContent = nb;
    var corps = document.getElementById('cm-corps');
    if (!FILS.length) { corps.innerHTML = '<div class="cm-vide">' + esc(tr('Aucun message pour l\'instant. Écrivez à un collègue avec « + Message ».')) + '</div>'; return; }
    if (!liste.length) { corps.innerHTML = '<div class="cm-vide">' + esc(tr('Aucun message avec ces filtres.')) + '</div>'; return; }
    // Groupes dans l'ordre (date : du plus récent ; couleur : rouge → noir ; employé : premier vu)
    var gr = [], idx = {};
    liste.forEach(function (f) {
      var g = groupe(f);
      if (!(g.k in idx)) { idx[g.k] = gr.length; gr.push({ g: g, f: [] }); }
      gr[idx[g.k]].f.push(f);
    });
    if (F.grp !== 'emp') gr.sort(function (a, b) { return a.g.o - b.g.o; });
    var h = '<table><thead><tr><th></th><th></th><th></th><th>' + tr('Employé') + '</th><th>' + tr('Message') + '</th><th>' + tr('Date') + '</th><th></th><th>' + tr('Statut') + '</th><th>' + tr('Retour par') + '</th><th class="cm-ac">' + tr('Action') + '</th></tr></thead><tbody>';
    gr.forEach(function (x) {
      if (F.grp !== 'aucun') {
        var n = 0; x.f.forEach(function (f) { n += f.l.length; });
        h += '<tr class="cm-g"><td colspan="10">' + esc(x.g.lib) + '<small>' + esc(tr(n > 1 ? '{0} messages' : '{0} message', n)) + '</small></td></tr>';
      }
      x.f.forEach(function (f) { f.l.forEach(function (m, i) { h += ligne(m, f, i > 0); }); });
    });
    corps.innerHTML = h + '</tbody></table>';
  }

  // ---- Imprimer : les messages affichés (filtres et regroupement en cours), sans boutons ----
  function imprimer() {
    var liste = filtres();
    if (!liste.length) { msg(tr('Rien à imprimer : aucun message avec ces filtres.')); return; }
    var sel = function (id) { var e = document.getElementById(id); return e.options[e.selectedIndex].text; };
    var nb = 0; liste.forEach(function (f) { nb += f.l.length; });
    var titre = tr('Messages internes');
    var sous = tr('Regroupé par') + ' ' + sel('cm-grp') + ' · ' + sel('cm-coul') + ' · ' + tr('Période') + ' ' + sel('cm-per') + ' · ' + tr(nb > 1 ? '{0} messages' : '{0} message', nb);
    var gr = [], idx = {};
    liste.forEach(function (f) { var g = groupe(f); if (!(g.k in idx)) { idx[g.k] = gr.length; gr.push({ g: g, f: [] }); } gr[idx[g.k]].f.push(f); });
    if (F.grp !== 'emp') gr.sort(function (a, b) { return a.g.o - b.g.o; });
    var lig = function (m, f, sousL) {
      var emp = m.de === D.me ? tr('À') + ' ' + nom(m.a, m.aNom) : m.a === D.me ? tr('De') + ' ' + nom(m.de, m.deNom) : nom(m.de, m.deNom) + ' → ' + nom(m.a, m.aNom);
      var ouvert = m === f.der && m.c !== 'noir';
      return '<tr class="' + (sousL ? 'r' : 'm') + '"><td>' + (sousL ? '↳ ' : '') + '<i class="p ' + esc(m.c) + '"></i></td><td>' + esc(emp) + '</td><td class="tx">' + (sousL ? '<em>' + tr('Retour') + ' · </em>' : '') + esc(m.tx) + '</td>' +
        '<td class="d">' + esc(dateLib(m.d)) + '</td><td class="d">' + esc(heureLib(m.d)) + '</td><td>' + esc(f.cl && m === f.der ? tr('Classé') : statut(m, f)) + '</td><td>' + (ouvert ? esc(nom(m.a, m.aNom)) : '') + '</td></tr>';
    };
    var corps = gr.map(function (x) {
      var n = 0; x.f.forEach(function (f) { n += f.l.length; });
      return (F.grp !== 'aucun' ? '<tr class="g"><td colspan="7">' + esc(x.g.lib) + ' <small>' + esc(tr(n > 1 ? '{0} messages' : '{0} message', n)) + '</small></td></tr>' : '') +
        x.f.map(function (f) { return f.l.map(function (m, i) { return lig(m, f, i > 0); }).join(''); }).join('');
    }).join('');
    var w = window.open('', '_blank');
    if (!w) { msg(tr('La fenêtre d’impression a été bloquée par le navigateur. Autorisez les fenêtres surgissantes pour ce site, puis réessayez.')); return; }
    var html = '<!DOCTYPE html><html lang="' + LG + '"><head><meta charset="utf-8"><title>' + esc(titre) + '</title><style>' +
      'body{font-family:Inter,"Segoe UI",Arial,sans-serif;color:#0E1F3D;margin:24px;font-size:12px}h1{font-size:20px;margin:0 0 4px}.sous{color:#44536E;margin:0 0 14px}' +
      'table{width:100%;border-collapse:collapse}th{font-size:11px;color:#44536E;text-align:left;padding:5px 6px;border-bottom:1.5px solid #0E1F3D}' +
      'td{padding:5px 6px;vertical-align:top}tr.m td{border-top:1px solid #E3E9F1}tr.r td{padding-top:1px}td.tx{white-space:normal}td.tx em{font-style:normal;color:#44536E}.d{white-space:nowrap}' +
      'tr.g td{font-weight:800;padding-top:10px;background:#F2F5F9}tr.g small{font-weight:600;color:#44536E}' +
      'i.p{display:inline-block;width:8px;height:8px;border-radius:50%;background:#0E1F3D}i.rouge{background:#D7263D}i.jaune{background:#F2B705}i.bleu{background:#4A90D9}' +
      '.pied{margin-top:16px;color:#6A7891;font-size:11px}@media print{body{margin:0}tr{page-break-inside:avoid}}</style></head><body>' +
      '<h1>' + esc(titre) + '</h1><p class="sous">' + esc(sous) + '</p><table><thead><tr><th></th><th>' + tr('Employé') + '</th><th>' + tr('Message') + '</th><th>' + tr('Date') + '</th><th></th><th>' + tr('Statut') + '</th><th>' + tr('Retour par') + '</th></tr></thead><tbody>' + corps + '</tbody></table>' +
      '<p class="pied">' + esc(tr('Imprimé le {0}', new Date().toLocaleString(LOC, { day: 'numeric', month: 'long', year: 'numeric', hour: '2-digit', minute: '2-digit' }))) + '</p>' +
      '<script>window.onload=function(){window.focus();window.print();}<\/script></body></html>';
    w.document.open(); w.document.write(html); w.document.close();
  }

  // ---- Fenêtres ----
  var POP = null;
  function fermerPop() { if (POP) { POP.remove(); POP = null; document.removeEventListener('keydown', echap); } }
  function echap(e) { if (e.key === 'Escape') fermerPop(); }
  function ouvrirPop(html) {
    fermerPop();
    POP = document.createElement('div');
    POP.className = 'cm-pop';
    POP.setAttribute('role', 'dialog');
    POP.setAttribute('aria-modal', 'true');
    POP.innerHTML = '<div class="cm-fen">' + html + '</div>';
    POP.addEventListener('mousedown', function (e) { if (e.target === POP) fermerPop(); });
    document.body.appendChild(POP);
    document.addEventListener('keydown', echap);
    POP.querySelectorAll('[data-fermer]').forEach(function (b) { b.addEventListener('click', fermerPop); });
    return POP;
  }
  function choixCouleurs() {
    return '<div class="cm-coul" role="group">' + ['rouge', 'jaune', 'bleu', 'noir'].map(function (c) {
      return '<button type="button" data-c="' + c + '" aria-pressed="false"><i class="cm-c ' + c + '"></i><span><b>' + tr(COUL[c].n) + '</b><span>' + tr(COUL[c].ex) + '</span></span></button>';
    }).join('') + '</div>';
  }
  // Formulaire commun : texte + couleur (+ destinataire) → active le bouton d'envoi
  function brancherFormulaire(pop, avecDest, envoyer) {
    var tx = pop.querySelector('textarea'), btn = pop.querySelector('[data-envoyer]');
    var etat = { c: '', a: '' };
    function maj() { btn.disabled = !(tx.value.trim() && etat.c && (!avecDest || etat.a)); }
    pop.querySelectorAll('.cm-coul button').forEach(function (b) {
      b.addEventListener('click', function () {
        etat.c = b.getAttribute('data-c');
        pop.querySelectorAll('.cm-coul button').forEach(function (o) { o.setAttribute('aria-pressed', o === b ? 'true' : 'false'); });
        maj();
      });
    });
    pop.querySelectorAll('.cm-dest button').forEach(function (b) {
      b.addEventListener('click', function () {
        etat.a = b.getAttribute('data-a');
        pop.querySelectorAll('.cm-dest button').forEach(function (o) { o.setAttribute('aria-pressed', o === b ? 'true' : 'false'); });
        maj();
      });
    });
    tx.addEventListener('input', maj);
    btn.addEventListener('click', function () {
      if (btn.disabled) return;
      btn.disabled = true;
      envoyer(tx.value.trim(), etat.c, etat.a).then(function (r) {
        if (r && r.ok) { fermerPop(); charger(); }
        else { btn.disabled = false; msg(tr('Le message n\'a pas pu être envoyé.')); }
      }, function () { btn.disabled = false; msg(tr('Le message n\'a pas pu être envoyé.')); });
    });
    maj();
    if (!avecDest) setTimeout(function () { tx.focus(); }, 30);
  }

  function ouvrirFil(id) {
    var f = null;
    FILS.forEach(function (x) { if (x.r.id === id) f = x; });
    if (!f) return;
    var a = autre(f), partie = !!a;
    var titre = partie ? tr('Échange avec {0}', esc(nom(a))) : tr('Échange entre {0} et {1}', esc(nom(f.r.de, f.r.deNom)), esc(nom(f.r.a, f.r.aNom)));
    var sous = f.cl ? tr('Classé') : (f.ouvert ? tr('{0} par {1}', tr(COUL[f.der.c].st), esc(nom(f.der.a, f.der.aNom))) : tr('Réglé'));
    var fil = f.l.map(function (m, i) {
      var sort = m.de === D.me;
      return '<div class="cm-bulle' + (sort ? ' moi' : '') + '"><span class="cm-f' + (sort ? ' sort' : '') + '">' + (sort ? SVG_OUT : SVG_IN) + '</span><div>' +
        '<div class="cm-bulle-m"><i class="cm-c ' + esc(m.c) + '"></i>' + esc(tr(i ? 'Retour' : 'Envoi')) + ' · ' + esc(nom(m.de, m.deNom)) + ' · ' + esc(dateLib(m.d)) + ', ' + esc(heureLib(m.d)) + '</div>' +
        '<p>' + esc(m.tx) + '</p></div></div>';
    }).join('');
    var h = '<div class="cm-fen-tete"><div><h2>' + titre + '</h2><div class="cm-sous">' + sous + '</div></div>' +
      '<button type="button" class="cm-x" data-fermer aria-label="' + esc(tr('Fermer')) + '">' + SVG_X + '</button></div>' +
      '<div class="cm-fil">' + fil + '</div>';
    if (partie) {
      h += '<label class="cm-lbl" for="cm-rtx">' + tr('Retour de {0}', esc(nom(D.me))) + '</label>' +
        '<textarea id="cm-rtx" maxlength="2000" placeholder="' + esc(tr('Écrire le message')) + '"></textarea>' +
        '<div class="cm-lbl">' + tr('Couleur du retour') + '</div>' + choixCouleurs();
    } else {
      h += '<p class="cm-lect">' + esc(tr('Vous voyez cet échange comme {0} ; seules les deux personnes peuvent y répondre.', tr(D.admin ? 'administrateur' : 'superviseur'))) + '</p>';
    }
    h += '<div class="cm-pied"><button type="button" class="cm-b" id="cm-classer">' + tr(f.cl ? 'Remettre dans la liste' : 'Classer le message') + '</button><span class="cm-esp"></span>' +
      '<button type="button" class="cm-b" data-fermer>' + tr('Fermer') + '</button>' +
      (partie ? '<button type="button" class="cm-b p" data-envoyer disabled>' + tr('Envoyer le retour') + '</button>' : '') + '</div>';
    var pop = ouvrirPop(h);
    pop.setAttribute('aria-label', titre.replace(/<[^>]+>/g, ''));
    if (partie) brancherFormulaire(pop, false, function (tx, c) { return poster('msgsend', { p: f.r.id, tx: tx, c: c }); });
    pop.querySelector('#cm-classer').addEventListener('click', function () {
      var b = this; b.disabled = true;
      poster('msgclasse', { id: f.r.id, v: f.cl ? 0 : 1 }).then(function (r) {
        if (r && r.ok) { fermerPop(); charger(); }
        else { b.disabled = false; msg(tr('L\'opération n\'a pas pu être faite.')); }
      }, function () { b.disabled = false; msg(tr('L\'opération n\'a pas pu être faite.')); });
    });
  }

  function ouvrirNouveau() {
    var autres = D.mem.filter(function (m) { return m.id !== D.me; });
    var h = '<div class="cm-fen-tete"><div><h2>' + tr('Nouveau message') + '</h2><div class="cm-sous">' + tr('De {0}, à un employé du cabinet', esc(nom(D.me))) + '</div></div>' +
      '<button type="button" class="cm-x" data-fermer aria-label="' + esc(tr('Fermer')) + '">' + SVG_X + '</button></div>' +
      '<div class="cm-lbl">' + tr('À') + '</div>' +
      (autres.length ? '<div class="cm-dest" role="group">' + autres.map(function (m) {
        return '<button type="button" data-a="' + esc(m.id) + '" aria-pressed="false"><span class="cm-ini">' + esc(m.ini) + '</span>' + esc(m.nom) + '</button>';
      }).join('') + '</div>' : '<p class="cm-lect">' + tr('Aucun autre employé dans le cabinet.') + '</p>') +
      '<label class="cm-lbl" for="cm-ntx">' + tr('Votre message') + '</label>' +
      '<textarea id="cm-ntx" maxlength="2000" placeholder="' + esc(tr('Écrire le message')) + '"></textarea>' +
      '<div class="cm-lbl">' + tr('Couleur du message') + '</div>' + choixCouleurs() +
      '<div class="cm-pied"><span class="cm-esp"></span><button type="button" class="cm-b" data-fermer>' + tr('Fermer') + '</button>' +
      '<button type="button" class="cm-b p" data-envoyer disabled>' + tr('Envoyer') + '</button></div>';
    var pop = ouvrirPop(h);
    pop.setAttribute('aria-label', tr('Nouveau message'));
    brancherFormulaire(pop, true, function (tx, c, a) { return poster('msgsend', { a: a, tx: tx, c: c }); });
  }

  // ---- Chargement ----
  var construit = false;
  function charger() {
    return poster('msglist', {}).then(function (r) {
      if (!r || !r.ok) { BOITE.hidden = true; return; }
      D = r;
      preparer();
      if (!construit) { construire(); construit = true; }
      BOITE.hidden = false;
      rendre();
    }, function () { BOITE.hidden = true; });
  }
  window.cmRecharger = charger;
  charger();
})();
