/*
  ====================================================================
  60secondes — page « Qui fait quoi » (fichier unique, autonome)
  Contient : la page, les styles, le script et les données de l'inventaire
  (v5.2, 20 oct. 2026 : 3 profils, 201 métiers, 655 activités).
  Seule dépendance externe : la police Nunito (Google Fonts), avec repli système.
  ====================================================================

  CONTEXTE FOURNI PAR LA PLATEFORME (non saisi sur la page, seulement affiché)
  La page lit, dans cet ordre, le premier qui existe :

  1) Un objet global défini AVANT ce script, par exemple dans la page .aspx :
       <script> (balise d'ouverture)
         window.QFQ_CONTEXTE = {
           entreprise: "INFORMATIQUE MG",
           profil:     "Cie 1-4",            // "TA" | "Cie 0" | "Cie 1-4"
           metier:     "Électricien",        // nom exact du métier (liste dans DATA.M)
           cabinet:    { nom: "Cabinet X", certifie: true },   // ou null si aucun cabinet
           choix:      [ { id: "ALL-S-05", moi: true, cabinet: true } ],  // choix déjà enregistrés (facultatif)
           urlEnregistrer: "/api/qui-fait-quoi"   // facultatif : POST JSON à l'enregistrement
         };
       (puis la balise de fermeture du script)
  2) Des attributs sur <body> : data-entreprise, data-profil, data-metier,
     data-cabinet (nom), data-cabinet-certifie ("true"/"false").
  3) L'adresse : ?entreprise=...&profil=Cie%201-4&metier=%C3%89lectricien&cabinet=...&certifie=1

  ENREGISTREMENT
   - événement document « qfq:enregistrer » (detail = profil, métier, cabinet, actions) ;
   - window.QuiFaitQuoi.choix() retourne le même contenu ;
   - si urlEnregistrer est fourni : envoi POST application/json.

  RÈGLES
   - Activités du profil ET du métier (socle + famille + métier), regroupées en blocs
     qui s'ouvrent tous de la même façon ; un seul ouvert à la fois ; « Bloc suivant ».
   - Point de départ : toujours la proposition de 60 (partagée si le cabinet peut agir,
     conseiller ou selon les droits ; sinon « Moi »).
   - Deux choix par action : Moi (vert) / Mon cabinet (orange) ; les deux = partagée.
   - Niveau A = « 60secondes » (noir, fixe). « Phase 2 » et « Hors 60secondes » sans choix.
   - Métier exonéré : les lignes du socle sur les taxes de vente ne s'affichent pas.
   - Sans cabinet : tout revient au client.
*/

var BLOCS = [
 {k:"agenda", t:"Mon agenda", d:"Disponibilités, rendez-vous, annulations", ico:"M8 3v3M16 3v3M4 8h16M5 5h14a1 1 0 0 1 1 1v13a1 1 0 0 1-1 1H5a1 1 0 0 1-1-1V6a1 1 0 0 1 1-1z"},
 {k:"ventes", t:"Ma facturation", d:"Soumissions, factures, encaissements, relances", ico:"M6 3h9l4 4v14H6zM14 3v5h5M9 13h7M9 17h7"},
 {k:"depenses", t:"Mes dépenses", d:"Reçus, fournisseurs et leurs paiements", ico:"M6 3h12v18l-3-2-3 2-3-2-3 2zM9 8h6M9 12h6"},
 {k:"argent", t:"Mon argent", d:"Banque, réserves, ce que je peux me verser, mes décisions", ico:"M3 10l9-6 9 6M5 10v9M19 10v9M9 10v9M15 10v9M3 21h18"},
 {k:"taxes", t:"Mes taxes", d:"TPS, TVQ : inscription, déclarations, remises", ico:"M19 5L5 19M7 8a1 1 0 1 0 0-2 1 1 0 0 0 0 2zM17 18a1 1 0 1 0 0-2 1 1 0 0 0 0 2z"},
 {k:"impots", t:"Mes impôts", d:"Acomptes, déclarations de revenus, avis du gouvernement", ico:"M4 4h16v16H4zM8 9h8M8 13h8M8 17h5"},
 {k:"societe", t:"Ma société", d:"Rémunération, dividendes, registre, résolutions", ico:"M3 21h18M5 21V8l7-5 7 5v13M9 21v-6h6v6"},
 {k:"employes", t:"Mes employés et la paie", d:"Embauche, horaires, paie, relevés, santé-sécurité", ico:"M8 11a3 3 0 1 0 0-6 3 3 0 0 0 0 6zM2 20c0-3 3-5 6-5s6 2 6 5M17 11a3 3 0 1 0 0-6M22 20c0-2-2-4-4-4.5"},
 {k:"metier", t:"Mon métier", d:"", ico:"M12 3l8 4v5c0 5-3.5 8-8 9-4.5-1-8-4-8-9V7z", met:true}
];
var DOM2BLOC = {"1":"agenda","2":"ventes","3":"depenses","4":"argent","5":"taxes","6":"impots","7":"argent","8":"societe","9":"employes"};
function blocDe(a){ var d=a.d.charAt(0); if(a.c==="S") return DOM2BLOC[d]; if(d==="1") return "agenda"; if(d==="9") return "employes"; return "metier"; }
/* Langue : les données restent en français (clés de la logique, du serveur et de l'envoi) ;
   seul l'affichage est traduit (QFQ_I18N, à la fin de ce fichier). Un texte absent reste en français. */
var LANGUE = ((window.QFQ_CONTEXTE && window.QFQ_CONTEXTE.lang) || "fr").toLowerCase();
var I_LANGUE = LANGUE==="en" ? 0 : LANGUE==="es" ? 1 : -1;
function L(fr){
  var t = I_LANGUE>=0 && window.QFQ_I18N && Object.prototype.hasOwnProperty.call(QFQ_I18N, fr) ? QFQ_I18N[fr][I_LANGUE] : fr, args=arguments;
  return String(t).replace(/\{(\d)\}/g, function(m,i){ return args[+i+1]===undefined ? m : args[+i+1]; });
}
/* Textes fixes de la page (QuiFaitQuoi.aspx) */
function traduirePage(){
  if(I_LANGUE<0) return;
  document.documentElement.lang = LANGUE;
  document.title = L(document.title);
  var w=document.createTreeWalker(document.body, NodeFilter.SHOW_TEXT), t;
  while((t=w.nextNode())){
    if(/^(SCRIPT|STYLE)$/.test(t.parentNode.nodeName)) continue;
    var s=t.nodeValue.trim(); if(s && L(s)!==s) t.nodeValue=t.nodeValue.replace(s, function(){ return L(s); });
  }
  Array.prototype.forEach.call(document.querySelectorAll("[aria-label]"), function(x){ x.setAttribute("aria-label", L(x.getAttribute("aria-label"))); });
}
var NIV = {A:"Fait par 60", B:"À approuver", C:"À faire", D:"À décider"};
var NOM_PROFIL = {"TA":"Travailleur autonome","Cie 0":"Société sans employé","Cie 1-4":"Société avec employés"};

var etat = { profil:null, metier:null, entreprise:"", cabinet:"aucun", cabNom:"", urlEnregistrer:null, resp:{}, ouvert:null, vus:{}, sauve:"{}", tout:false };
function normProfil(p){
  var s=String(p||"").toLowerCase().replace(/\s|_|-/g,"");
  if(s==="ta"||s==="travailleurautonome") return "TA";
  if(s==="cie0"||s==="societesansemploye"||s==="société sans employé") return "Cie 0";
  if(s==="cie14"||s==="cie1"||s==="societeavecemployes") return "Cie 1-4";
  return p;
}
function lireContexte(){
  var c=window.QFQ_CONTEXTE||null, b=document.body.dataset, q=new URLSearchParams(location.search);
  var src = c ? c : (b.profil ? {entreprise:b.entreprise, profil:b.profil, metier:b.metier,
                    cabinet: b.cabinet ? {nom:b.cabinet, certifie:b.cabinetCertifie==="true"} : null}
             : (q.get("profil") ? {entreprise:q.get("entreprise"), profil:q.get("profil"), metier:q.get("metier"),
                    cabinet: q.get("cabinet") ? {nom:q.get("cabinet"), certifie:q.get("certifie")==="1"||q.get("certifie")==="true"} : null}
             : null));
  if(!src){ /* démonstration seulement */
    src={entreprise:"[Nom de l'entreprise]", profil:"TA", metier:"Massothérapeute", cabinet:{nom:"[Nom du cabinet]", certifie:true}};
  }
  etat.entreprise = src.entreprise || "";
  etat.profil = normProfil(src.profil);
  etat.metier = src.metier || null;
  if(src.cabinet && src.cabinet.nom){ etat.cabNom=src.cabinet.nom; etat.cabinet = src.cabinet.certifie ? "certifie" : "invite"; }
  else { etat.cabNom=""; etat.cabinet="aucun"; }
  etat.urlEnregistrer = src.urlEnregistrer || null;
  etat.lecture = !!src.lectureSeule;      /* ERP : seuls les administrateurs modifient (le serveur refuse les autres) */
  (src.choix||[]).forEach(function(x){ if(x && x.id) etat.resp[x.id]={moi:!!x.moi, cab:!!(x.cabinet||x.cab)}; });
  etat.sauve = JSON.stringify(etat.resp);
}
var $ = function(id){ return document.getElementById(id); };
function esc(s){ return String(s).replace(/&/g,"&amp;").replace(/</g,"&lt;").replace(/>/g,"&gt;").replace(/"/g,"&quot;"); }
function combo(){ for (var i=0;i<DATA.M.length;i++){ var m=DATA.M[i]; if(m.p===etat.profil && m.m===etat.metier) return m; } return null; }

/* Règles par action : quels choix sont permis */
function regle(a){
  if (a.e==="Phase 2") return "p2";
  if (a.e==="Hors 60secondes") return "hors";
  if (a.n==="A") return "60";
  /* ERP : ce sont des paramètres de la compagnie, réglables en tout temps, même sans cabinet
     (ils s'appliquent dès qu'un cabinet est choisi). */
  return "libre";
}
/* Proposition de 60 : {moi, cab} */
function propose(a){
  var r=regle(a);
  if (r!=="libre") return {moi:true,cab:false};
  if (a.k==="Oui" || a.k==="Oui selon les droits" || a.k==="Oui (conseil)") return {moi:true,cab:true};
  return {moi:true,cab:false};
}
function choixDe(a){ var r=regle(a); if(r==="60"||r==="p2"||r==="hors") return null; if(r!=="libre") return {moi:true,cab:false}; return etat.resp[a.id] || propose(a); }
function statut(a){
  var r=regle(a); if(r==="60") return "60"; if(r==="p2"||r==="hors") return r;
  var c=choixDe(a); return c.moi&&c.cab ? "par" : c.cab ? "cab" : "moi";
}
function basculer(a,qui){
  var r=regle(a); if(r!=="libre") return;
  var c=Object.assign({}, choixDe(a)); c[qui]=!c[qui];
  if(!c.moi && !c.cab) return;           /* au moins un responsable */
  etat.resp[a.id]=c;
}
/* ERP : sans profil ou métier reconnu, ou sur demande (« Toutes les actions »), tous les
   paramètres « Qui fait quoi » : les actions où l'entreprise ou son cabinet a un rôle. */
function tousParametres(){
  return DATA.A.filter(function(a){ return !/^Choisir qui/.test(a.a) && a.n!=="A" && a.e!=="Phase 2" && a.e!=="Hors 60secondes"; });
}
function activites(){
  var c=combo(); if(!c || etat.tout) return tousParametres();
  var T={"Tous":1}; T[c.p]=1; T[c.g]=1; var exo=/^Exonéré/.test(c.t||"");
  return DATA.A.filter(function(a){
    if(!T[a.p]) return false;
    if(!(a.c==="S" || (a.c==="F" && a.f===c.f) || (a.c==="M" && a.m===c.m))) return false;
    if(/^Choisir qui/.test(a.a)) return false;
    if(exo && a.c==="S" && a.d==="5. Taxes de vente") return false;
    return true;
  });
}
function duo(attr, moi, cab, dMoi, dCab, label){
  return '<div class="duo" role="group" aria-label="'+esc(label)+'">'+
    '<button class="choix" '+attr+' data-qui="moi" aria-pressed="'+moi+'"'+(dMoi||etat.lecture?' disabled':'')+'>'+L("Moi")+'</button>'+
    '<button class="choix" '+attr+' data-qui="cab" aria-pressed="'+cab+'"'+(dCab||etat.lecture?' disabled':'')+'>'+L("Mon cabinet")+'</button></div>';
}
function cellule(a){
  var r=regle(a);
  if(r==="60") return '<span class="fixe">60secondes</span>';
  if(r==="p2") return '<span class="fixe p2">'+L("Phase 2")+'</span>';
  if(r==="hors") return '<span class="fixe p2">'+L("Hors 60secondes")+'</span>';
  var c=choixDe(a), id='data-id="'+esc(a.a.length?a.id:"")+'"';
  if(r==="libre") return duo(id, c.moi, c.cab, false, false, L(a.a));
  return duo(id, true, false, true, true, L(a.a));
}
function noteDe(a){
  var r=regle(a), c=choixDe(a);
  if(a.k==="Oui si autorisé" && c && c.cab) return '<span class="warn">'+L("Votre cabinet pourra déclencher ce paiement avec votre autorisation distincte : plafonds, bénéficiaires approuvés, échéance de 12 mois.")+'</span>';
  return '';
}
function dessiner(){
  var liste=activites(), c=combo(), n={"60":0,moi:0,par:0,cab:0};
  $("ctxEntreprise").textContent = etat.entreprise || "—";
  $("ctxProfil").textContent = L(NOM_PROFIL[etat.profil] || (etat.profil||"Profil inconnu"));
  $("ctxMetier").textContent = L(etat.metier || "Métier inconnu");
  $("cabNom").textContent = etat.cabinet==="aucun" ? L("Aucun cabinet") : etat.cabNom;
  /* ERP : profil et métier viennent de Paramètres › Entreprise ; sans eux, tous les paramètres s'affichent */
  var tous = !c || etat.tout, bandeau='';
  if(!c){
    var lienParam=' <a href="wbfSetting" target="_top">'+L("Ouvrir Paramètres › Entreprise")+'</a>';
    var msg = (!etat.profil || !etat.metier)
      ? L("Vous voyez tous les paramètres « Qui fait quoi » ({0} actions). Choisissez le profil et le métier de votre entreprise pour ne garder que ceux qui vous concernent.", liste.length)
      : L("Le métier « {1} » n'est pas prévu pour le profil « {2} » : vous voyez tous les paramètres « Qui fait quoi » ({0} actions). Vérifiez le profil et le métier.", liste.length, esc(L(etat.metier)), esc(L(NOM_PROFIL[etat.profil]||etat.profil)));
    bandeau='<div class="qfq-bandeau">'+msg+lienParam+'</div>';
  }
  liste.forEach(function(a){ var s=statut(a); if(n[s]!==undefined) n[s]++; });
  var cel=function(cls,nv,lab){ return '<span class="st '+cls+(nv?'':' zero')+'"><b>'+nv+'</b><span>'+lab+'</span></span>'; };
  $("resStats").innerHTML = cel("st-moi",n.moi,L("Moi"))+cel("st-par",n.par,L(n.par>1?"Partagées":"Partagée"))+cel("st-cab",n.cab,L("Cabinet"))+cel("st-60",n["60"],L("Par 60"));
  var nb=BLOCS.filter(function(b){return liste.some(function(a){return blocDe(a)===b.k;});});
  var revus=nb.filter(function(b){return etat.vus[b.k];}).length;
  $("resTot").innerHTML = L("{0} actions · {1} de {2} blocs revus", liste.length, revus, nb.length)+
    (c ? ' · <button type="button" class="voir-tout" data-tout>'+(etat.tout ? L("Mon profil et mon métier seulement") : L("Toutes les actions ({0})", tousParametres().length))+'</button>' : '');
  var diff=0, avant=JSON.parse(etat.sauve);
  Object.keys(etat.resp).forEach(function(k){ if(JSON.stringify(etat.resp[k])!==JSON.stringify(avant[k])) diff++; });
  Object.keys(avant).forEach(function(k){ if(!etat.resp[k]) diff++; });
  $("btnSave").disabled = diff===0 || etat.lecture;
  $("btnSave").textContent = etat.lecture ? L("Consultation seulement") : diff ? L("Enregistrer ({0})", diff) : L("Enregistré");
  $("btnSave").title = etat.lecture ? L("Seul un administrateur de votre compagnie peut modifier la répartition.") : "";
  $("cabEtat").innerHTML = etat.cabinet==="aucun" ? '<span style="color:#44536E">'+L("Aucun cabinet choisi : ces réglages s'appliqueront dès que vous en choisirez un.")+'</span>'
    : etat.cabinet==="certifie" ? '<svg aria-hidden="true" width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.6" stroke-linecap="round" stroke-linejoin="round"><path d="M5 12l5 5 9-10"/></svg>'+L("Cabinet certifié 60secondes")
    : '<span style="color:#7A5200">'+L("Cabinet invité, pas encore certifié")+'</span>';
  var G={}; liste.forEach(function(a){ var k=blocDe(a); (G[k]=G[k]||[]).push(a); });
  var rang={"60":1,"p2":2,"hors":3};
  var html="";
  var visibles=BLOCS.filter(function(b){return G[b.k]&&G[b.k].length;});
  visibles.forEach(function(b,ib){
    var g=G[b.k];
    var hum=g.filter(function(a){ return regle(a)!=="60" && regle(a)!=="p2" && regle(a)!=="hors"; });
    var aut=g.filter(function(a){ return !(regle(a)!=="60" && regle(a)!=="p2" && regle(a)!=="hors"); });
    var m={"60":0,moi:0,par:0,cab:0}; g.forEach(function(a){ var s=statut(a); if(m[s]!==undefined) m[s]++; });
    var ouvert=etat.ouvert===b.k;
    var libres=hum.filter(function(a){ return regle(a)==="libre"; });
    var desc=b.met ? (tous ? L("Tous les métiers · ordres, permis, organismes et règles propres à chacun") : L("{0} · ordres, permis, organismes et règles propres", L(c.m))) : L(b.d);
    var tot=g.length, pct=function(x){ return (100*x/tot).toFixed(1)+"%"; };
    var cell=function(cls,nv,lab){ return '<span class="st '+cls+(nv?'':' zero')+'"><b>'+nv+'</b><span>'+lab+'</span></span>'; };
    html+='<section class="bloc'+(ouvert?' ouvert':'')+'" id="s-'+b.k+'"><button class="bloc-btn" data-k="'+b.k+'" aria-expanded="'+ouvert+'" aria-controls="b-'+b.k+'">'+
      '<span class="bloc-ico'+(b.met?' met':'')+'"><svg aria-hidden="true" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><path d="'+b.ico+'"/></svg></span>'+
      '<span class="bloc-info"><span class="bloc-t">'+esc(L(b.t))+'</span><span class="bloc-d">'+esc(desc)+'</span>'+
        '<span class="bloc-meta"><span>'+L(tot>1?"{0} actions":"{0} action", tot)+'</span>'+
        (etat.vus[b.k]?'<span class="revu"><svg aria-hidden="true" width="13" height="13" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="3" stroke-linecap="round" stroke-linejoin="round"><path d="M5 12l5 5 9-10"/></svg>'+L("Revu")+'</span>':'<span class="arevoir">'+L("À revoir")+'</span>')+'</span>'+
        '<span class="barre" aria-hidden="true"><i class="b-moi" style="width:'+pct(m.moi)+'"></i><i class="b-par" style="width:'+pct(m.par)+'"></i><i class="b-cab" style="width:'+pct(m.cab)+'"></i><i class="b-60" style="width:'+pct(m["60"])+'"></i></span></span>'+
      '<span class="stats">'+cell("st-moi",m.moi,L("Moi"))+cell("st-par",m.par,L(m.par>1?"Partagées":"Partagée"))+cell("st-cab",m.cab,L("Cabinet"))+cell("st-60",m["60"],L("Par 60"))+'</span>'+
      '<svg class="chev" aria-hidden="true" width="22" height="22" viewBox="0 0 24 24" fill="none" stroke="#5B6B86" stroke-width="2.6" stroke-linecap="round" stroke-linejoin="round"><path d="M9 6l6 6-6 6"/></svg>'+
      '</button><div id="b-'+b.k+'"'+(ouvert?'':' hidden')+'>';
    if(libres.length>1){
      var tMoi=libres.every(function(a){return choixDe(a).moi;}), tCab=libres.every(function(a){return choixDe(a).cab;});
      html+='<div class="tout"><span class="tout-l">'+L("Tout le bloc")+'</span>'+duo('data-bloc="'+b.k+'"', tMoi, tCab, false, false, L("Tout le bloc")+" : "+L(b.t))+'</div>';
    }
    /* ERP : en vue « tous les paramètres », les actions propres à une famille ou à un métier sont regroupées sous leur nom */
    var dern='';
    if(tous) hum.sort(function(x,y){ var kx=x.c==="S"?"0":"1|"+L(x.f)+"|"+L(x.m), ky=y.c==="S"?"0":"1|"+L(y.f)+"|"+L(y.m); return kx.localeCompare(ky,LANGUE); });
    hum.forEach(function(a){ if(tous && a.c!=="S"){ var tg=L(a.f)+" · "+(a.m && a.m!=="Tous de la famille" && a.m!=="—" ? L(a.m) : L("toute la famille")); if(tg!==dern){ html+='<div class="sous">'+esc(tg)+'</div>'; dern=tg; } } html+='<div class="li"><span class="nom">'+esc(L(a.a))+'<span class="nv">'+L(NIV[a.n]||"")+'</span>'+noteDe(a)+'</span>'+cellule(a)+'</div>'; });
    if(aut.length){
      html+='<div class="sous">'+L("60 s'en occupe seul · {0}", aut.length)+'</div>';
      aut.forEach(function(a){ html+='<div class="li l60"><span class="nom">'+esc(L(a.a))+'</span>'+cellule(a)+'</div>'; });
    }
    var nx=visibles[ib+1];
    html+='<div class="suite"><button data-suivant="'+(nx?nx.k:"")+'">'+(nx?L("Bloc suivant : {0}", esc(L(nx.t))):L("Terminer et fermer"))+
      '<svg aria-hidden="true" width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.6" stroke-linecap="round" stroke-linejoin="round"><path d="'+(nx?'M9 6l6 6-6 6':'M5 12l5 5 9-10')+'"/></svg></button></div>';
    html+='</div></section>';
  });
  $("liste").innerHTML = bandeau + (html || '<div class="empty">'+L("Aucune action.")+'</div>');
}

/* Interactions */
$("liste").addEventListener("click",function(e){
  var b=e.target.closest(".bloc-btn");
  if(b){ ouvrir(etat.ouvert===b.dataset.k ? null : b.dataset.k); return; }
  var sv=e.target.closest("[data-suivant]");
  if(sv){ ouvrir(sv.dataset.suivant || null); if(!sv.dataset.suivant) window.scrollTo({top:0,behavior:"smooth"}); return; }
  var x=e.target.closest(".choix"); if(!x || x.disabled) return;
  var qui=x.dataset.qui, liste=activites();
  if(x.dataset.bloc){
    var k=x.dataset.bloc, libres=liste.filter(function(a){ return blocDe(a)===k && regle(a)==="libre"; });
    var tous=libres.every(function(a){ return choixDe(a)[qui]; });
    libres.forEach(function(a){
      var c=Object.assign({}, choixDe(a)); c[qui]=!tous;
      if(!c.moi && !c.cab) c[qui==="moi"?"cab":"moi"]=true;
      etat.resp[a.id]=c;
    });
  } else {
    var a=liste.filter(function(z){return z.id===x.dataset.id;})[0]; if(a) basculer(a,qui);
  }
  var y=window.scrollY; dessiner(); window.scrollTo(0,y);
});
$("resTot").addEventListener("click",function(e){ if(e.target.closest("[data-tout]")){ etat.tout=!etat.tout; etat.ouvert=null; dessiner(); } });
function ouvrir(k){
  if(etat.ouvert) etat.vus[etat.ouvert]=true;
  etat.ouvert=k; if(k) etat.vus[k]=true;
  dessiner();
  if(k){ var s=$("s-"+k); if(s) s.scrollIntoView({behavior:"smooth",block:"start"}); }
}
function hauteurBarre(){ document.documentElement.style.setProperty("--topH", document.querySelector(".top").offsetHeight+"px"); }
window.addEventListener("resize",hauteurBarre);
function aide(){ var b=$("bulle"), o=b.hidden; b.hidden=!o; $("btn60").setAttribute("aria-expanded",o); }
$("btn60").addEventListener("click",aide); $("btnAide").addEventListener("click",aide);
$("lang").addEventListener("change",function(e){ location.href=location.pathname+"?lang="+e.target.value.toLowerCase(); });
var minuteur; function montrer(t){ var x=$("toast"); x.textContent=t; x.hidden=false; clearTimeout(minuteur); minuteur=setTimeout(function(){x.hidden=true;},4200); }
function choix(){
  return { profil:etat.profil, metier:etat.metier, cabinet:etat.cabinet,
    activites: activites().map(function(a){ var c=choixDe(a), s=statut(a);
      return { id:a.id, bloc:blocDe(a), activite:a.a, statut:s, moi: c?c.moi:false, cabinet: c?c.cab:false, partagee: s==="par" }; }) };
}
$("btnSave").addEventListener("click",function(){
  if(etat.lecture) return;
  var p=choix(), envoye=JSON.stringify(etat.resp); document.dispatchEvent(new CustomEvent("qfq:enregistrer",{detail:p}));
  if(!etat.urlEnregistrer || !window.fetch){ etat.sauve=envoye; dessiner(); montrer(L("C'est enregistré : {0} actions réparties. Vous pourrez changer d'avis en tout temps.", p.activites.length)); return; }
  /* ERP : enregistré dans les paramètres de la compagnie ; « Enregistré » seulement quand le serveur l'a confirmé. */
  $("btnSave").disabled=true;
  fetch(etat.urlEnregistrer,{method:"POST",headers:{"Content-Type":"application/json"},credentials:"same-origin",body:JSON.stringify(p)})
    .then(function(r){ if(!r.ok) throw 0; etat.sauve=envoye; dessiner(); montrer(L("C'est enregistré : {0} actions réparties. Vous pourrez changer d'avis en tout temps.", p.activites.length)); })
    .catch(function(){ dessiner(); montrer(L("L'enregistrement n'a pas pu être envoyé. Réessayez dans un instant.")); });
});window.QuiFaitQuoi = { choix: choix };

/* « Qui fait quoi » en anglais et en espagnol : texte français => [anglais, espagnol].
   Utilisé à l'affichage seulement (L()) ; les données restent en français. */
window.QFQ_I18N = {
 "Mon agenda": ["My calendar", "Mi agenda"],
 "Disponibilités, rendez-vous, annulations": ["Availability, appointments, cancellations", "Disponibilidad, citas, anulaciones"],
 "Ma facturation": ["My billing", "Mi facturación"],
 "Soumissions, factures, encaissements, relances": ["Quotes, invoices, collections, reminders", "Presupuestos, facturas, cobros, recordatorios"],
 "Mes dépenses": ["My expenses", "Mis gastos"],
 "Reçus, fournisseurs et leurs paiements": ["Receipts, suppliers and their payments", "Recibos, proveedores y sus pagos"],
 "Mon argent": ["My money", "Mi dinero"],
 "Banque, réserves, ce que je peux me verser, mes décisions": ["Bank, reserves, what I can pay myself, my decisions", "Banco, reservas, lo que puedo pagarme, mis decisiones"],
 "Mes taxes": ["My sales taxes", "Mis impuestos sobre las ventas"],
 "TPS, TVQ : inscription, déclarations, remises": ["GST, QST: registration, returns, remittances", "TPS, TVQ: inscripción, declaraciones, remesas"],
 "Mes impôts": ["My income taxes", "Mis impuestos sobre la renta"],
 "Acomptes, déclarations de revenus, avis du gouvernement": ["Instalments, income tax returns, government notices", "Anticipos, declaraciones de renta, avisos del gobierno"],
 "Ma société": ["My corporation", "Mi sociedad"],
 "Rémunération, dividendes, registre, résolutions": ["Compensation, dividends, register, resolutions", "Remuneración, dividendos, registro, resoluciones"],
 "Mes employés et la paie": ["My employees and payroll", "Mis empleados y la nómina"],
 "Embauche, horaires, paie, relevés, santé-sécurité": ["Hiring, schedules, payroll, slips, health and safety", "Contratación, horarios, nómina, comprobantes, salud y seguridad"],
 "Mon métier": ["My trade", "Mi oficio"],
 "Fait par 60": ["Done by 60", "Hecho por 60"],
 "À approuver": ["To approve", "Por aprobar"],
 "À faire": ["To do", "Por hacer"],
 "À décider": ["To decide", "Por decidir"],
 "Travailleur autonome": ["Self-employed", "Trabajador autónomo"],
 "Société sans employé": ["Corporation without employees", "Sociedad sin empleados"],
 "Société avec employés": ["Corporation with employees", "Sociedad con empleados"],
 "Moi": ["Me", "Yo"],
 "Mon cabinet": ["My firm", "Mi despacho"],
 "Cabinet": ["Firm", "Despacho"],
 "Partagée": ["Shared", "Compartida"],
 "Partagées": ["Shared", "Compartidas"],
 "Par 60": ["By 60", "Por 60"],
 "Phase 2": ["Phase 2", "Fase 2"],
 "Hors 60secondes": ["Outside 60secondes", "Fuera de 60secondes"],
 "Votre cabinet pourra déclencher ce paiement avec votre autorisation distincte : plafonds, bénéficiaires approuvés, échéance de 12 mois.": ["Your firm will be able to trigger this payment with your separate authorization: limits, approved payees, 12-month expiry.", "Su despacho podrá iniciar este pago con su autorización aparte: topes, beneficiarios aprobados, vencimiento a 12 meses."],
 "Profil inconnu": ["Unknown profile", "Perfil desconocido"],
 "Métier inconnu": ["Unknown trade", "Oficio desconocido"],
 "Aucun cabinet": ["No firm", "Ningún despacho"],
 "Ouvrir Paramètres › Entreprise": ["Open Settings › Company", "Abrir Ajustes › Empresa"],
 "Vous voyez tous les paramètres « Qui fait quoi » ({0} actions). Choisissez le profil et le métier de votre entreprise pour ne garder que ceux qui vous concernent.": ["You are seeing all the “Who does what” settings ({0} actions). Choose your company’s profile and trade to keep only those that concern you.", "Está viendo todos los parámetros « Quién hace qué » ({0} acciones). Elija el perfil y el oficio de su empresa para conservar solo los que le conciernen."],
 "Le métier « {1} » n'est pas prévu pour le profil « {2} » : vous voyez tous les paramètres « Qui fait quoi » ({0} actions). Vérifiez le profil et le métier.": ["The trade “{1}” is not offered for the profile “{2}”: you are seeing all the “Who does what” settings ({0} actions). Check the profile and trade.", "El oficio « {1} » no está previsto para el perfil « {2} »: está viendo todos los parámetros « Quién hace qué » ({0} acciones). Verifique el perfil y el oficio."],
 "{0} actions · {1} de {2} blocs revus": ["{0} actions · {1} of {2} blocks reviewed", "{0} acciones · {1} de {2} bloques revisados"],
 "Mon profil et mon métier seulement": ["My profile and trade only", "Solo mi perfil y mi oficio"],
 "Toutes les actions ({0})": ["All actions ({0})", "Todas las acciones ({0})"],
 "Consultation seulement": ["View only", "Solo consulta"],
 "Enregistrer ({0})": ["Save ({0})", "Guardar ({0})"],
 "Enregistrer": ["Save", "Guardar"],
 "Enregistré": ["Saved", "Guardado"],
 "Seul un administrateur de votre compagnie peut modifier la répartition.": ["Only an administrator of your company can change the split.", "Solo un administrador de su empresa puede modificar el reparto."],
 "Aucun cabinet choisi : ces réglages s'appliqueront dès que vous en choisirez un.": ["No firm chosen: these settings will apply as soon as you choose one.", "Ningún despacho elegido: estos ajustes se aplicarán en cuanto elija uno."],
 "Cabinet certifié 60secondes": ["60secondes certified firm", "Despacho certificado 60secondes"],
 "Cabinet invité, pas encore certifié": ["Invited firm, not certified yet", "Despacho invitado, aún no certificado"],
 "Tous les métiers · ordres, permis, organismes et règles propres à chacun": ["All trades · orders, permits, bodies and rules specific to each", "Todos los oficios · colegios, permisos, organismos y reglas propias de cada uno"],
 "{0} · ordres, permis, organismes et règles propres": ["{0} · specific orders, permits, bodies and rules", "{0} · colegios, permisos, organismos y reglas propias"],
 "{0} action": ["{0} action", "{0} acción"],
 "{0} actions": ["{0} actions", "{0} acciones"],
 "Revu": ["Reviewed", "Revisado"],
 "À revoir": ["To review", "Por revisar"],
 "Tout le bloc": ["Whole block", "Todo el bloque"],
 "toute la famille": ["whole family", "toda la familia"],
 "60 s'en occupe seul · {0}": ["60 handles it alone · {0}", "60 se ocupa solo · {0}"],
 "Bloc suivant : {0}": ["Next block: {0}", "Bloque siguiente: {0}"],
 "Terminer et fermer": ["Finish and close", "Terminar y cerrar"],
 "Aucune action.": ["No actions.", "Ninguna acción."],
 "C'est enregistré : {0} actions réparties. Vous pourrez changer d'avis en tout temps.": ["Saved: {0} actions assigned. You can change your mind at any time.", "Guardado: {0} acciones repartidas. Podrá cambiar de opinión en todo momento."],
 "L'enregistrement n'a pas pu être envoyé. Réessayez dans un instant.": ["The changes could not be sent. Try again in a moment.", "No se pudo enviar el guardado. Reintente en un momento."],
 "Paramètres · convenus avec votre cabinet": ["Settings · agreed with your firm", "Ajustes · acordados con su despacho"],
 "Qui fait quoi": ["Who does what", "Quién hace qué"],
 "Qui fait quoi — 60secondes": ["Who does what — 60secondes", "Quién hace qué — 60secondes"],
 "60 propose déjà qui s'occupe de chaque action. Ouvrez un bloc et touchez « Moi », « Mon cabinet » ou les deux.": ["60 already proposes who handles each action. Open a block and tap “Me”, “My firm” or both.", "60 ya propone quién se ocupa de cada acción. Abra un bloque y toque « Yo », « Mi despacho » o los dos."],
 "vous": ["you", "usted"],
 "votre cabinet": ["your firm", "su despacho"],
 "les deux : partagée": ["both: shared", "los dos: compartida"],
 "fait seul par 60": ["done by 60 alone", "lo hace 60 solo"],
 "Résumé": ["Summary", "Resumen"],
 "60secondes — accueil": ["60secondes — home", "60secondes — inicio"],
 "Votre entreprise": ["Your company", "Su empresa"],
 "Langue": ["Language", "Idioma"],
 "Aide": ["Help", "Ayuda"],
 "Ouvrir 60, votre assistant": ["Open 60, your assistant", "Abrir 60, su asistente"],
 "60, votre assistant": ["60, your assistant", "60, su asistente"],
 "Je pars toujours de ma proposition. Touchez « Moi », « Mon cabinet » ou les deux : vert pour vous, orange pour votre cabinet ; les deux ensemble, c'est partagé. Le premier qui prend une action partagée la bloque pour l'autre, et tout est inscrit au journal.": ["I always start from my proposal. Tap “Me”, “My firm” or both: green for you, orange for your firm; both together means shared. The first to take a shared action locks it for the other, and everything is logged.", "Siempre parto de mi propuesta. Toque « Yo », « Mi despacho » o los dos: verde para usted, naranja para su despacho; los dos juntos, es compartida. El primero que toma una acción compartida la bloquea para el otro, y todo queda en el registro."],
 "Tenir la fiche client (coordonnées, historique, préférences)": ["Keep the client record (contact details, history, preferences)", "Llevar la ficha del cliente (datos, historial, preferencias)"],
 "Encaissement par carte (terminal Square)": ["Card payments (Square terminal)", "Cobro con tarjeta (terminal Square)"],
 "Encaissement comptant ou chèque": ["Cash or cheque payments", "Cobro en efectivo o cheque"],
 "Virement Interac reçu": ["Interac transfer received", "Transferencia Interac recibida"],
 "Soumission et facture à un client d'affaires": ["Quote and invoice to a business client", "Presupuesto y factura a un cliente empresarial"],
 "Relance des comptes clients impayés": ["Follow up on unpaid client accounts", "Seguimiento de cuentas de clientes impagadas"],
 "Rapprocher les dépôts du processeur de paiement (nets des frais)": ["Reconcile payment processor deposits (net of fees)", "Conciliar los depósitos del procesador de pagos (netos de comisiones)"],
 "Capter les reçus d'achat reçus par courriel": ["Capture purchase receipts received by email", "Capturar los recibos de compra recibidos por correo"],
 "Capter les reçus papier": ["Capture paper receipts", "Capturar los recibos en papel"],
 "Classer les dépenses (catégorie fiscale)": ["Classify expenses (tax category)", "Clasificar los gastos (categoría fiscal)"],
 "Payer les fournisseurs": ["Pay suppliers", "Pagar a los proveedores"],
 "Kilométrage d'affaires": ["Business mileage", "Kilometraje de negocios"],
 "Achat d'équipement : dépense ou immobilisation (DPA)": ["Equipment purchase: expense or fixed asset (CCA)", "Compra de equipo: gasto o inmovilizado (DPA)"],
 "Renouveler les assurances d'entreprise (responsabilité civile)": ["Renew business insurance (liability)", "Renovar los seguros de la empresa (responsabilidad civil)"],
 "Synchroniser les transactions bancaires": ["Synchronize bank transactions", "Sincronizar las transacciones bancarias"],
 "Conciliation bancaire": ["Bank reconciliation", "Conciliación bancaria"],
 "Mettre de côté l'impôt et les taxes": ["Set aside income tax and sales taxes", "Apartar el impuesto sobre la renta y los impuestos sobre las ventas"],
 "Savoir combien je peux me verser": ["Know how much I can pay myself", "Saber cuánto puedo pagarme"],
 "Surveiller le seuil de petit fournisseur (30 000 $ sur 4 trimestres)": ["Monitor the small supplier threshold ($30,000 over 4 quarters)", "Vigilar el umbral de pequeño proveedor (30 000 $ en 4 trimestres)"],
 "S'inscrire à la TPS/TVQ (obligatoire ou volontaire)": ["Register for GST/QST (mandatory or voluntary)", "Inscribirse en la TPS/TVQ (obligatorio o voluntario)"],
 "Choisir la méthode de calcul (régulière ou rapide)": ["Choose the calculation method (regular or quick)", "Elegir el método de cálculo (regular o rápido)"],
 "Percevoir les taxes sur les factures et reçus": ["Collect taxes on invoices and receipts", "Cobrar los impuestos en facturas y recibos"],
 "Préparer la déclaration TPS/TVQ": ["Prepare the GST/QST return", "Preparar la declaración TPS/TVQ"],
 "Transmettre la déclaration et remettre le solde": ["File the return and remit the balance", "Transmitir la declaración y remitir el saldo"],
 "Répondre à un avis de Revenu Québec ou de l'ARC": ["Respond to a notice from Revenu Québec or the CRA", "Responder a un aviso de Revenu Québec o de la ARC"],
 "Trancher les cas non élucidés remontés par 60": ["Settle unresolved cases raised by 60", "Resolver los casos dudosos señalados por 60"],
 "Suivre la santé financière": ["Monitor financial health", "Seguir la salud financiera"],
 "Fixer et réviser ses tarifs": ["Set and review rates", "Fijar y revisar las tarifas"],
 "Préparer un dossier pour la banque (prêt, marge)": ["Prepare a file for the bank (loan, line of credit)", "Preparar un expediente para el banco (préstamo, línea de crédito)"],
 "Conserver les pièces (6 ans) et les dossiers": ["Keep supporting documents (6 years) and files", "Conservar los comprobantes (6 años) y los expedientes"],
 "Migrer ses données d'un autre système": ["Migrate data from another system", "Migrar los datos desde otro sistema"],
 "Dépenses mixtes : bureau à domicile, cellulaire, véhicule": ["Mixed expenses: home office, cell phone, vehicle", "Gastos mixtos: oficina en casa, celular, vehículo"],
 "Séparer le personnel de l'affaires (compte unique fréquent)": ["Separate personal from business (single account is common)", "Separar lo personal de lo empresarial (cuenta única frecuente)"],
 "Acomptes provisionnels personnels (fédéral et Québec)": ["Personal tax instalments (federal and Quebec)", "Anticipos de impuestos personales (federal y Quebec)"],
 "Préparer l'état des résultats d'entreprise (TP-80 / T2125)": ["Prepare the statement of business income (TP-80 / T2125)", "Preparar el estado de resultados de la empresa (TP-80 / T2125)"],
 "Estimer les cotisations RRQ, RQAP et FSS du travailleur autonome": ["Estimate the self-employed worker's QPP, QPIP and HSF contributions", "Estimar las cotizaciones RRQ, RQAP y FSS del trabajador autónomo"],
 "Déclaration de revenus personnelle complète (fédéral et Québec)": ["Complete personal income tax return (federal and Quebec)", "Declaración de la renta personal completa (federal y Quebec)"],
 "Choisir la date de fin d'exercice": ["Choose the fiscal year-end date", "Elegir la fecha de cierre del ejercicio"],
 "Rémunération de l'actionnaire : salaire, dividende ou combinaison": ["Shareholder pay: salary, dividend or a combination", "Remuneración del accionista: salario, dividendo o combinación"],
 "Verser un salaire à l'actionnaire et remettre les DAS (s'il y a lieu)": ["Pay the shareholder a salary and remit source deductions (if applicable)", "Pagar un salario al accionista y remitir las retenciones (si procede)"],
 "Déclarer et verser un dividende": ["Declare and pay a dividend", "Declarar y pagar un dividendo"],
 "Feuillets de fin d'année de l'actionnaire (T4/RL-1 ou T5/RL-3)": ["Shareholder's year-end slips (T4/RL-1 or T5/RL-3)", "Comprobantes de fin de año del accionista (T4/RL-1 o T5/RL-3)"],
 "Tenir le compte de l'actionnaire (avances, prêts, remboursements)": ["Keep the shareholder account (advances, loans, repayments)", "Llevar la cuenta del accionista (anticipos, préstamos, reembolsos)"],
 "Dépenses personnelles payées par la société": ["Personal expenses paid by the corporation", "Gastos personales pagados por la sociedad"],
 "Rembourser à l'actionnaire ses dépenses (bureau à domicile, cellulaire, kilométrage)": ["Reimburse the shareholder's expenses (home office, cell phone, mileage)", "Reembolsar al accionista sus gastos (oficina en casa, celular, kilometraje)"],
 "Acomptes provisionnels de la société (fédéral et Québec)": ["Corporate tax instalments (federal and Quebec)", "Anticipos de impuestos de la sociedad (federal y Quebec)"],
 "États financiers annuels": ["Annual financial statements", "Estados financieros anuales"],
 "Déclarations de revenus de la société (T2 et CO-17)": ["Corporate income tax returns (T2 and CO-17)", "Declaraciones de renta de la sociedad (T2 y CO-17)"],
 "Payer le solde d'impôt de la société": ["Pay the corporation's tax balance", "Pagar el saldo de impuestos de la sociedad"],
 "Déclaration personnelle de l'actionnaire": ["Shareholder's personal return", "Declaración personal del accionista"],
 "Déclaration de mise à jour annuelle au Registraire des entreprises": ["Annual updating declaration to the Registraire des entreprises", "Declaración anual de actualización al Registraire des entreprises"],
 "Déclarer les bénéficiaires ultimes et tenir le registre interne": ["Declare ultimate beneficiaries and keep the internal register", "Declarar los beneficiarios finales y llevar el registro interno"],
 "Résolutions annuelles (approbation des états, nomination de l'administrateur, renonciation au vérificateur)": ["Annual resolutions (approving statements, appointing the director, waiving the auditor)", "Resoluciones anuales (aprobación de estados, nombramiento del administrador, renuncia al auditor)"],
 "Ouvrir les comptes d'employeur (Revenu Québec, ARC) et s'inscrire à la CNESST": ["Open employer accounts (Revenu Québec, CRA) and register with the CNESST", "Abrir las cuentas de empleador (Revenu Québec, ARC) e inscribirse en la CNESST"],
 "Embaucher : dossier de l'employé (NAS, formulaires TD1 et TP-1015.3, dépôt direct, contrat)": ["Hire: employee file (SIN, TD1 and TP-1015.3 forms, direct deposit, contract)", "Contratar: expediente del empleado (NAS, formularios TD1 y TP-1015.3, depósito directo, contrato)"],
 "Planifier les horaires selon les besoins et les disponibilités": ["Plan schedules based on needs and availability", "Planificar los horarios según las necesidades y la disponibilidad"],
 "Vérifier chaque jour que la journée prévue correspond au personnel disponible": ["Check each day that the plan matches available staff", "Verificar cada día que lo previsto corresponde al personal disponible"],
 "Traiter les retards, absences et questions envoyés par les employés": ["Handle lateness, absences and questions from employees", "Tratar los retrasos, ausencias y preguntas de los empleados"],
 "Approuver les feuilles de temps": ["Approve timesheets", "Aprobar las hojas de tiempo"],
 "Calculer la paie (heures supplémentaires, vacances, jours fériés, primes)": ["Calculate payroll (overtime, vacation, statutory holidays, bonuses)", "Calcular la nómina (horas extra, vacaciones, feriados, primas)"],
 "Déposer la paie": ["Deposit payroll", "Depositar la nómina"],
 "Talons de paie et communications aux employés": ["Pay stubs and communications to employees", "Talones de pago y comunicaciones a los empleados"],
 "Suivre les congés et vacances accumulés": ["Track accrued leave and vacation", "Seguir los permisos y vacaciones acumulados"],
 "Remettre les DAS, les cotisations de l'employeur et la prime CNESST": ["Remit source deductions, employer contributions and the CNESST premium", "Remitir las retenciones, las cotizaciones del empleador y la prima CNESST"],
 "Déclaration annuelle des salaires à la CNESST": ["Annual statement of wages to the CNESST", "Declaración anual de salarios a la CNESST"],
 "Relevés 1, T4 et sommaires de fin d'année": ["RL-1 and T4 slips and year-end summaries", "Comprobantes RL-1, T4 y resúmenes de fin de año"],
 "Relevé d'emploi (fin d'emploi ou arrêt de rémunération)": ["Record of employment (end of employment or interruption of earnings)", "Certificado de empleo (fin de empleo o interrupción de remuneración)"],
 "Fin d'emploi : préavis, indemnités et paie finale": ["Termination: notice, indemnities and final pay", "Fin de empleo: preaviso, indemnizaciones y pago final"],
 "Dépenses et avantages imposables des employés": ["Employee expenses and taxable benefits", "Gastos y beneficios imponibles de los empleados"],
 "Saisie de salaire ou avis de retenue (Revenu Québec, pension alimentaire)": ["Wage garnishment or withholding notice (Revenu Québec, support payments)", "Embargo de salario o aviso de retención (Revenu Québec, pensión alimenticia)"],
 "Santé et sécurité : plan d'action annuel et agent de liaison (moins de 20 travailleurs)": ["Health and safety: annual action plan and liaison officer (under 20 workers)", "Salud y seguridad: plan de acción anual y agente de enlace (menos de 20 trabajadores)"],
 "Déclarer un accident du travail à la CNESST": ["Report a workplace accident to the CNESST", "Declarar un accidente laboral a la CNESST"],
 "Équité salariale (10 salariés et plus en moyenne annuelle)": ["Pay equity (10 or more employees on annual average)", "Equidad salarial (10 empleados o más de promedio anual)"],
 "Tenir le registre et les dossiers des employés": ["Keep the employee register and files", "Llevar el registro y los expedientes de los empleados"],
 "Définir ses plages de disponibilité et ses types de services (durée, prix)": ["Define availability slots and service types (duration, price)", "Definir los horarios de disponibilidad y los tipos de servicio (duración, precio)"],
 "Publier les disponibilités sur le site de réservation": ["Publish availability on the booking site", "Publicar la disponibilidad en el sitio de reservas"],
 "Prise, déplacement et annulation de rendez-vous par la clientèle": ["Clients booking, moving and cancelling appointments", "Reserva, cambio y anulación de citas por la clientela"],
 "Rappels de rendez-vous": ["Appointment reminders", "Recordatorios de citas"],
 "Annulation tardive ou absence : frais selon la politique": ["Late cancellation or no-show: fees per policy", "Anulación tardía o ausencia: cargos según la política"],
 "Liste d'attente : combler un créneau libéré": ["Waiting list: fill a freed slot", "Lista de espera: ocupar un horario liberado"],
 "Cartes-cadeaux et forfaits prépayés": ["Gift cards and prepaid packages", "Tarjetas de regalo y paquetes prepagados"],
 "Vendre des produits au détail et suivre l'inventaire": ["Sell retail products and track inventory", "Vender productos al detalle y seguir el inventario"],
 "Pourboires reçus : capter et inclure au revenu": ["Tips received: record and include in income", "Propinas recibidas: registrar e incluir en los ingresos"],
 "Payer la location de chaise ou de local, ou le pourcentage au propriétaire du salon": ["Pay chair or space rental, or the salon owner's percentage", "Pagar el alquiler de silla o local, o el porcentaje al propietario del salón"],
 "Percevoir les loyers de chaise des travailleurs autonomes du salon": ["Collect chair rent from the salon's self-employed workers", "Cobrar el alquiler de silla a los autónomos del salón"],
 "Statut des personnes en location de chaise : salarié ou travailleur autonome": ["Status of chair renters: employee or self-employed", "Estatus de quienes alquilan silla: asalariado o autónomo"],
 "Répartir les rendez-vous entre les employés selon leurs compétences": ["Assign appointments to employees based on skills", "Repartir las citas entre los empleados según sus competencias"],
 "Rémunération à la commission ou au pourcentage des services rendus": ["Commission or percentage pay on services rendered", "Remuneración a comisión o porcentaje de los servicios prestados"],
 "Pourboires payés par carte et redistribués aux employés": ["Tips paid by card and redistributed to employees", "Propinas pagadas con tarjeta y redistribuidas a los empleados"],
 "Payer la cotisation annuelle à l'ordre et s'inscrire au tableau": ["Pay the annual dues to the order and register on the roll", "Pagar la cuota anual al colegio e inscribirse en el registro"],
 "Assurance responsabilité professionnelle obligatoire": ["Mandatory professional liability insurance", "Seguro obligatorio de responsabilidad profesional"],
 "Suivre la formation continue obligatoire de l'ordre": ["Track the order's mandatory continuing education", "Seguir la formación continua obligatoria del colegio"],
 "Formulaire d'admission et consentement (renseignements de santé, Loi 25)": ["Intake form and consent (health information, Law 25)", "Formulario de admisión y consentimiento (datos de salud, Ley 25)"],
 "Tenir le dossier client selon le règlement de l'ordre (contenu, signature, sécurité)": ["Keep the client file per the order's regulation (content, signature, security)", "Llevar el expediente del cliente según el reglamento del colegio (contenido, firma, seguridad)"],
 "Conserver puis détruire les dossiers selon le délai de l'ordre": ["Keep then destroy files per the order's time limit", "Conservar y luego destruir los expedientes según el plazo del colegio"],
 "Répondre à une demande d'accès ou de copie du dossier": ["Respond to a request for access to or a copy of the file", "Responder a una solicitud de acceso o copia del expediente"],
 "Loi 25 : responsable des renseignements personnels et registre des incidents": ["Law 25: privacy officer and incident register", "Ley 25: responsable de datos personales y registro de incidentes"],
 "Inspection professionnelle de l'ordre : produire les documents": ["Professional inspection by the order: produce documents", "Inspección profesional del colegio: presentar los documentos"],
 "Cessation ou interruption d'exercice : désigner un cessionnaire ou gardien des dossiers": ["Cessation or interruption of practice: designate a transferee or custodian of files", "Cese o interrupción del ejercicio: designar un cesionario o custodio de expedientes"],
 "Classer chaque service : exonéré, taxable ou détaxé": ["Classify each service: exempt, taxable or zero-rated", "Clasificar cada servicio: exento, gravado o de tasa cero"],
 "Exclure les services exonérés du seuil de petit fournisseur et décider de l'inscription": ["Exclude exempt services from the small supplier threshold and decide on registration", "Excluir los servicios exentos del umbral de pequeño proveedor y decidir la inscripción"],
 "Taxes payées sur les achats : coût non récupérable (pas de CTI/RTI)": ["Taxes paid on purchases: non-recoverable cost (no ITC/ITR)", "Impuestos pagados en compras: costo no recuperable (sin CTI/RTI)"],
 "Activités mixtes : répartir les crédits de taxe entre activités taxables et exonérées": ["Mixed activities: allocate tax credits between taxable and exempt activities", "Actividades mixtas: repartir los créditos fiscales entre actividades gravadas y exentas"],
 "Émettre le reçu pour les assureurs et le crédit d'impôt pour frais médicaux": ["Issue the receipt for insurers and the medical expense tax credit", "Emitir el recibo para aseguradoras y el crédito por gastos médicos"],
 "Facturation directe aux assureurs privés (télé-réclamation)": ["Direct billing to private insurers (e-claims)", "Facturación directa a aseguradoras privadas (reclamación electrónica)"],
 "S'inscrire comme fournisseur auprès des tiers payeurs (CNESST, SAAQ, IVAC)": ["Register as a provider with third-party payers (CNESST, SAAQ, IVAC)", "Inscribirse como proveedor ante terceros pagadores (CNESST, SAAQ, IVAC)"],
 "Facturer un tiers payeur public (CNESST, SAAQ, IVAC) selon ses tarifs": ["Bill a public third-party payer (CNESST, SAAQ, IVAC) at its rates", "Facturar a un tercero pagador público (CNESST, SAAQ, IVAC) según sus tarifas"],
 "Suivre les comptes à recevoir des tiers payeurs et la part du client": ["Track receivables from third-party payers and the client's share", "Seguir las cuentas por cobrar de terceros pagadores y la parte del cliente"],
 "Entente avec la clinique : loyer ou pourcentage des honoraires": ["Agreement with the clinic: rent or percentage of fees", "Acuerdo con la clínica: alquiler o porcentaje de honorarios"],
 "Exercer en société : vérifier les conditions de l'ordre (forme, actionnaires, administrateurs)": ["Practise through a corporation: check the order's conditions (form, shareholders, directors)", "Ejercer en sociedad: verificar las condiciones del colegio (forma, accionistas, administradores)"],
 "Déclarer la société à l'ordre et renouveler la déclaration annuelle": ["Declare the corporation to the order and renew the annual declaration", "Declarar la sociedad al colegio y renovar la declaración anual"],
 "Assurance responsabilité couvrant la société": ["Liability insurance covering the corporation", "Seguro de responsabilidad que cubra la sociedad"],
 "Vérifier l'inscription au tableau de l'ordre des professionnels employés": ["Check that employed professionals are on the order's roll", "Verificar la inscripción en el colegio de los profesionales empleados"],
 "Proposition et contrat de mandat (portée, livrables, conditions)": ["Proposal and engagement contract (scope, deliverables, terms)", "Propuesta y contrato de mandato (alcance, entregables, condiciones)"],
 "Facture d'acompte au démarrage": ["Deposit invoice at start", "Factura de anticipo al inicio"],
 "Facturation par jalons": ["Milestone billing", "Facturación por etapas"],
 "Suivre le temps facturable": ["Track billable time", "Seguir el tiempo facturable"],
 "Taxe d'un client hors Québec ou à l'étranger": ["Tax for a client outside Quebec or abroad", "Impuesto de un cliente fuera de Quebec o en el extranjero"],
 "Revenus en devises (clients américains)": ["Foreign currency income (American clients)", "Ingresos en divisas (clientes estadounidenses)"],
 "Revenus reçus par une plateforme de travail en ligne": ["Income received through an online work platform", "Ingresos recibidos por una plataforma de trabajo en línea"],
 "Refacturer les débours et frais de déplacement au client": ["Rebill disbursements and travel expenses to the client", "Refacturar los desembolsos y gastos de viaje al cliente"],
 "Rapprocher les feuillets T4A, RL ou T1204 reçus des clients": ["Reconcile T4A, RL or T1204 slips received from clients", "Conciliar los comprobantes T4A, RL o T1204 recibidos de clientes"],
 "Remettre au client américain le formulaire W-8BEN ou W-8BEN-E": ["Give the American client form W-8BEN or W-8BEN-E", "Entregar al cliente estadounidense el formulario W-8BEN o W-8BEN-E"],
 "Renouveler l'assurance erreurs et omissions exigée par certains clients": ["Renew the errors and omissions insurance required by some clients", "Renovar el seguro de errores y omisiones exigido por ciertos clientes"],
 "Obtenir l'attestation de Revenu Québec pour un contrat public de 25 000 $ et plus": ["Obtain the Revenu Québec attestation for a public contract of $25,000 or more", "Obtener el certificado de Revenu Québec para un contrato público de 25 000 $ o más"],
 "Évaluer le risque d'entreprise de prestation de services personnels": ["Assess the personal services business risk", "Evaluar el riesgo de empresa de prestación de servicios personales"],
 "Imputer le temps des employés aux mandats et le reporter sur les factures": ["Allocate employee time to engagements and carry it to invoices", "Imputar el tiempo de los empleados a los mandatos y trasladarlo a las facturas"],
 "Statut des collaborateurs : salarié ou travailleur autonome": ["Status of collaborators: employee or self-employed", "Estatus de los colaboradores: asalariado o autónomo"],
 "Payer l'assurance responsabilité professionnelle obligatoire": ["Pay the mandatory professional liability insurance", "Pagar el seguro obligatorio de responsabilidad profesional"],
 "Suivre les heures de formation continue obligatoire": ["Track mandatory continuing education hours", "Seguir las horas de formación continua obligatoria"],
 "Déclarer la formation continue à l'ordre": ["Report continuing education to the order", "Declarar la formación continua al colegio"],
 "Tenir et conserver les dossiers clients selon le règlement de l'ordre": ["Keep client files per the order's regulation", "Llevar y conservar los expedientes de clientes según el reglamento del colegio"],
 "Répondre à une inspection professionnelle": ["Respond to a professional inspection", "Responder a una inspección profesional"],
 "Émettre une note d'honoraires conforme au code de déontologie": ["Issue a fee statement compliant with the code of ethics", "Emitir una nota de honorarios conforme al código de ética"],
 "Gérer une demande de conciliation ou d'arbitrage de compte d'honoraires": ["Handle a request for conciliation or arbitration of a fee account", "Gestionar una solicitud de conciliación o arbitraje de honorarios"],
 "Exercer en société : déclaration à l'ordre et maintien des conditions": ["Practise through a corporation: declaration to the order and maintaining conditions", "Ejercer en sociedad: declaración al colegio y mantenimiento de las condiciones"],
 "Renouveler le certificat ou permis et payer les droits annuels (AMF ou OACIQ)": ["Renew the certificate or licence and pay annual fees (AMF or OACIQ)", "Renovar el certificado o permiso y pagar los derechos anuales (AMF u OACIQ)"],
 "Suivre les UFC de formation continue": ["Track continuing education units", "Seguir las unidades de formación continua"],
 "Confirmer la conformité de la formation continue en fin de période": ["Confirm continuing education compliance at period end", "Confirmar el cumplimiento de la formación continua al final del período"],
 "Rapprocher les commissions reçues de l'agence, du cabinet ou de l'assureur": ["Reconcile commissions received from the agency, firm or insurer", "Conciliar las comisiones recibidas de la agencia, del despacho o de la aseguradora"],
 "Rapprocher les feuillets T4A ou RL reçus avec les commissions comptabilisées": ["Reconcile T4A or RL slips received with recorded commissions", "Conciliar los comprobantes T4A o RL recibidos con las comisiones registradas"],
 "Classer les dépenses de marketing et de représentation (publicité, cadeaux, repas)": ["Classify marketing and entertainment expenses (advertising, gifts, meals)", "Clasificar los gastos de marketing y representación (publicidad, regalos, comidas)"],
 "Partager une commission ou verser une prime de référence": ["Share a commission or pay a referral bonus", "Compartir una comisión o pagar una prima por referencia"],
 "Tenir la comptabilité du compte en fidéicommis ou compte séparé (s'il y a lieu)": ["Keep the trust or separate account books (if applicable)", "Llevar la contabilidad de la cuenta en fideicomiso o separada (si procede)"],
 "Tenir le registre des plaintes et la politique de traitement": ["Keep the complaints register and handling policy", "Llevar el registro de quejas y la política de tratamiento"],
 "Ne pas réclamer de CTI sur les dépenses liées aux services exonérés": ["Do not claim ITCs on expenses related to exempt services", "No reclamar CTI sobre los gastos ligados a servicios exentos"],
 "Faire verser les commissions à la société et maintenir son inscription": ["Have commissions paid to the corporation and maintain its registration", "Hacer pagar las comisiones a la sociedad y mantener su inscripción"],
 "Soumission détaillée (main-d'œuvre, matériaux, délais)": ["Detailed quote (labour, materials, timelines)", "Presupuesto detallado (mano de obra, materiales, plazos)"],
 "Associer les achats de matériaux au client à refacturer": ["Link material purchases to the client to rebill", "Asociar las compras de materiales al cliente por refacturar"],
 "Refacturer les matériaux avec majoration": ["Rebill materials with markup", "Refacturar los materiales con recargo"],
 "Paiements progressifs et retenue contractuelle": ["Progress payments and contractual holdback", "Pagos progresivos y retención contractual"],
 "Protéger sa créance : dénonciation de contrat, hypothèque légale": ["Protect your claim: notice of contract, legal hypothec", "Proteger su crédito: denuncia de contrato, hipoteca legal"],
 "Attestation de Revenu Québec en sous-traitance (contrats de 25 000 $ et plus)": ["Revenu Québec attestation for subcontracting (contracts of $25,000 or more)", "Certificado de Revenu Québec en subcontratación (contratos de 25 000 $ o más)"],
 "Enregistrer l'entreprise à la CCQ": ["Register the business with the CCQ", "Registrar la empresa en la CCQ"],
 "Cautionnement de licence": ["Licence bond", "Fianza de licencia"],
 "Payer les droits annuels de maintien de la licence RBQ": ["Pay the annual fees to maintain the RBQ licence", "Pagar los derechos anuales de mantenimiento de la licencia RBQ"],
 "Suivre la formation continue obligatoire du répondant de la licence": ["Track the licence guarantor's mandatory continuing education", "Seguir la formación continua obligatoria del responsable de la licencia"],
 "Déterminer si un chantier est assujetti à la Loi R-20 (CCQ)": ["Determine whether a site is subject to Act R-20 (CCQ)", "Determinar si una obra está sujeta a la Ley R-20 (CCQ)"],
 "Vérifier la licence RBQ et l'enregistrement CCQ des sous-traitants": ["Check subcontractors' RBQ licence and CCQ registration", "Verificar la licencia RBQ y el registro CCQ de los subcontratistas"],
 "Obtenir l'attestation de conformité de la CNESST des sous-traitants": ["Obtain subcontractors' CNESST attestation of compliance", "Obtener el certificado de conformidad CNESST de los subcontratistas"],
 "Produire les feuillets T5018 (paiements aux sous-traitants)": ["Produce T5018 slips (payments to subcontractors)", "Producir los comprobantes T5018 (pagos a subcontratistas)"],
 "Obtenir les permis municipaux (construction, occupation du domaine public, conteneur)": ["Obtain municipal permits (construction, public domain occupancy, container)", "Obtener los permisos municipales (construcción, ocupación del dominio público, contenedor)"],
 "Assurance chantier et attestations d'assurance exigées par les donneurs d'ouvrage": ["Site insurance and certificates of insurance required by contractors", "Seguro de obra y certificados de seguro exigidos por los contratantes"],
 "Rapport à la CCQ pour l'actionnaire qui travaille sur les chantiers (s'il y a lieu)": ["CCQ report for a shareholder working on sites (if applicable)", "Informe a la CCQ del accionista que trabaja en obras (si procede)"],
 "Rapport mensuel à la CCQ pour les salariés (heures, cotisations, vacances)": ["Monthly CCQ report for employees (hours, contributions, vacation)", "Informe mensual a la CCQ de los empleados (horas, cotizaciones, vacaciones)"],
 "Appliquer les taux de salaire et avantages de la convention collective du secteur": ["Apply the sector collective agreement's wage rates and benefits", "Aplicar las tarifas salariales y beneficios del convenio colectivo del sector"],
 "Vérifier les certificats de compétence des salariés": ["Check employees' competency certificates", "Verificar los certificados de competencia de los empleados"],
 "Suivre les heures d'apprentissage des apprentis (carnet CCQ)": ["Track apprentices' training hours (CCQ booklet)", "Seguir las horas de aprendizaje de los aprendices (libreta CCQ)"],
 "Rédiger les contrats saisonniers et leur échéancier de paiement": ["Draft seasonal contracts and their payment schedule", "Redactar los contratos de temporada y su calendario de pagos"],
 "Prélever les versements récurrents selon l'entente": ["Collect recurring payments per the agreement", "Cobrar los pagos recurrentes según el acuerdo"],
 "Comptabiliser les paiements d'avance sur la saison": ["Record advance payments for the season", "Contabilizar los pagos anticipados de la temporada"],
 "Obtenir le permis de commerçant itinérant (contrats conclus au domicile)": ["Obtain the itinerant merchant permit (contracts signed at home)", "Obtener el permiso de comerciante itinerante (contratos a domicilio)"],
 "Planifier les tournées et répartir les visites récurrentes": ["Plan routes and assign recurring visits", "Planificar las rutas y repartir las visitas recurrentes"],
 "Suivre les coûts des équipements motorisés et du carburant": ["Track motorized equipment and fuel costs", "Seguir los costos de equipos motorizados y combustible"],
 "Remettre une attestation d'assurance responsabilité aux clients qui l'exigent": ["Provide a certificate of liability insurance to clients who require it", "Entregar un certificado de seguro de responsabilidad a los clientes que lo exijan"],
 "Factures et reçus annuels pour le crédit d'impôt pour maintien à domicile des aînés": ["Annual invoices and receipts for the home-support tax credit for seniors", "Facturas y recibos anuales para el crédito por mantenimiento a domicilio de mayores"],
 "Conserver de façon sécurisée les clés, codes d'accès et consignes des clients": ["Keep clients' keys, access codes and instructions secure", "Conservar de forma segura las llaves, códigos e instrucciones de los clientes"],
 "Prévoir la trésorerie hors saison": ["Plan off-season cash flow", "Prever la tesorería fuera de temporada"],
 "Payer le temps de déplacement entre clients": ["Pay travel time between clients", "Pagar el tiempo de desplazamiento entre clientes"],
 "Statut des aides : salarié ou sous-traitant": ["Status of helpers: employee or subcontractor", "Estatus de los ayudantes: asalariado o subcontratista"],
 "Importer les ventes de la caisse (point de vente autre que Square)": ["Import register sales (point of sale other than Square)", "Importar las ventas de la caja (punto de venta distinto de Square)"],
 "Importer les ventes et commandes des plateformes en ligne (Shopify, Etsy, Amazon, eBay)": ["Import sales and orders from online platforms (Shopify, Etsy, Amazon, eBay)", "Importar ventas y pedidos de plataformas en línea (Shopify, Etsy, Amazon, eBay)"],
 "Rapprocher les versements des plateformes en ligne nets des frais, retenues et réserves": ["Reconcile online platform payouts net of fees, holdbacks and reserves", "Conciliar los pagos de plataformas en línea netos de comisiones, retenciones y reservas"],
 "Retours, remboursements et notes de crédit": ["Returns, refunds and credit notes", "Devoluciones, reembolsos y notas de crédito"],
 "Fermeture de caisse : fonds de caisse, comptant et écarts": ["Cash closing: float, cash and discrepancies", "Cierre de caja: fondo, efectivo y diferencias"],
 "Commandes spéciales, mises de côté et acomptes des clients": ["Special orders, layaways and client deposits", "Pedidos especiales, apartados y anticipos de clientes"],
 "Cartes-cadeaux : émettre, suivre les soldes et constater la vente à l'utilisation": ["Gift cards: issue, track balances and recognize the sale when used", "Tarjetas de regalo: emitir, seguir saldos y reconocer la venta al usarse"],
 "Programme de fidélité (points, rabais futurs)": ["Loyalty program (points, future discounts)", "Programa de fidelidad (puntos, descuentos futuros)"],
 "Vente en consignation (biens d'un tiers vendus en boutique)": ["Consignment sales (third-party goods sold in store)", "Venta en consignación (bienes de terceros vendidos en tienda)"],
 "Enregistrer les factures fournisseurs au détail (quantités et coûts) et mettre à jour les stocks": ["Record supplier invoices in detail (quantities and costs) and update stock", "Registrar las facturas de proveedores en detalle (cantidades y costos) y actualizar existencias"],
 "Calculer le coût des marchandises vendues et la marge brute": ["Calculate cost of goods sold and gross margin", "Calcular el costo de ventas y el margen bruto"],
 "Choisir la méthode d'évaluation des stocks (coût moyen, premier entré premier sorti, moindre du coût et de la valeur)": ["Choose the inventory valuation method (average cost, FIFO, lower of cost and value)", "Elegir el método de valoración de existencias (costo medio, PEPS, menor entre costo y valor)"],
 "Inventaire physique de fin d'exercice (dénombrement)": ["Year-end physical inventory (count)", "Inventario físico de cierre (recuento)"],
 "Radier les pertes, vols, bris et marchandises désuètes": ["Write off losses, theft, breakage and obsolete goods", "Dar de baja pérdidas, robos, roturas y mercancías obsoletas"],
 "Réapprovisionner : seuils de commande et bons de commande": ["Restock: reorder points and purchase orders", "Reabastecer: puntos de pedido y órdenes de compra"],
 "Achats auprès de fournisseurs américains en USD": ["Purchases from American suppliers in USD", "Compras a proveedores estadounidenses en USD"],
 "Importations : payer les droits de douane et la TPS à l'importation (ASFC ou courtier)": ["Imports: pay customs duties and import GST (CBSA or broker)", "Importaciones: pagar aranceles y TPS de importación (ASFC o agente)"],
 "Payer les licences de musique d'ambiance (SOCAN, Ré:Sonne ou fournisseur licencié)": ["Pay background music licences (SOCAN, Re:Sound or licensed provider)", "Pagar las licencias de música ambiental (SOCAN, Ré:Sonne o proveedor autorizado)"],
 "Taxer les ventes livrées dans les autres provinces (TPS, TVH)": ["Tax sales delivered in other provinces (GST, HST)", "Gravar las ventas entregadas en otras provincias (TPS, TVH)"],
 "Surveiller les seuils d'inscription aux TVP de la Colombie-Britannique, de la Saskatchewan et du Manitoba": ["Monitor PST registration thresholds in British Columbia, Saskatchewan and Manitoba", "Vigilar los umbrales de inscripción a la TVP de Columbia Británica, Saskatchewan y Manitoba"],
 "S'inscrire, déclarer et remettre une TVP provinciale": ["Register for, file and remit a provincial sales tax", "Inscribirse, declarar y remitir una TVP provincial"],
 "Exclure de sa déclaration les taxes déjà perçues par une place de marché (Amazon, Etsy)": ["Exclude from the return taxes already collected by a marketplace (Amazon, Etsy)", "Excluir de la declaración los impuestos ya cobrados por un mercado en línea (Amazon, Etsy)"],
 "Ventes exportées hors Canada : détaxer et conserver la preuve d'exportation": ["Sales exported outside Canada: zero-rate and keep proof of export", "Ventas exportadas fuera de Canadá: tasa cero y conservar la prueba de exportación"],
 "Rapprocher les relevés de revenus transmis par les plateformes (ARC, Revenu Québec)": ["Reconcile income statements sent by platforms (CRA, Revenu Québec)", "Conciliar los informes de ingresos enviados por las plataformas (ARC, Revenu Québec)"],
 "Obtenir et renouveler le permis ou certificat d'occupation municipal (et permis d'enseigne)": ["Obtain and renew the municipal occupancy permit or certificate (and sign permit)", "Obtener y renovar el permiso o certificado de ocupación municipal (y permiso de rótulo)"],
 "Respecter l'affichage des prix et la politique d'exactitude des prix": ["Comply with price display and the price accuracy policy", "Respetar la exhibición de precios y la política de exactitud de precios"],
 "Suivre la rotation des stocks et les produits dormants": ["Track stock turnover and slow-moving products", "Seguir la rotación de existencias y los productos estancados"],
 "Rabais aux employés sur la marchandise": ["Employee discounts on merchandise", "Descuentos a empleados en la mercancía"],
 "Commissions des vendeurs sur les ventes": ["Salespeople's commissions", "Comisiones de los vendedores sobre las ventas"],
 "Écarts de caisse imputables à un employé": ["Cash discrepancies attributable to an employee", "Diferencias de caja imputables a un empleado"],
 "Facturation obligatoire : utiliser un SEV certifié relié au MEV-WEB et remettre une facture à chaque client": ["Mandatory billing: use a certified SRS connected to WEB-SRM and give every customer an invoice", "Facturación obligatoria: usar un SEV certificado conectado al MEV-WEB y entregar factura a cada cliente"],
 "Importer les ventes du système de caisse (ventes, taxes, pourboires, modes de paiement)": ["Import sales from the POS system (sales, taxes, tips, payment methods)", "Importar las ventas del sistema de caja (ventas, impuestos, propinas, modos de pago)"],
 "Fermeture de caisse quotidienne et dépôt du comptant": ["Daily cash closing and cash deposit", "Cierre de caja diario y depósito del efectivo"],
 "Rapprocher les versements des plateformes de livraison (Uber Eats, DoorDash, autres) nets des commissions": ["Reconcile delivery platform payouts (Uber Eats, DoorDash, others) net of commissions", "Conciliar los pagos de plataformas de entrega (Uber Eats, DoorDash, otras) netos de comisiones"],
 "Événements privés et réservations de groupe avec dépôt": ["Private events and group bookings with deposit", "Eventos privados y reservas de grupo con depósito"],
 "Cartes-cadeaux du restaurant": ["Restaurant gift cards", "Tarjetas de regalo del restaurante"],
 "Enregistrer les factures des fournisseurs alimentaires et suivre le coût des aliments": ["Record food supplier invoices and track food cost", "Registrar las facturas de proveedores de alimentos y seguir el costo de los alimentos"],
 "Inventaire des aliments et boissons (fin de mois et fin d'exercice)": ["Food and beverage inventory (month-end and year-end)", "Inventario de alimentos y bebidas (fin de mes y de ejercicio)"],
 "Noter les pertes et le gaspillage des denrées périssables": ["Record losses and waste of perishables", "Anotar las pérdidas y el desperdicio de perecederos"],
 "Payer les licences de musique (SOCAN, Ré:Sonne)": ["Pay music licences (SOCAN, Re:Sound)", "Pagar las licencias de música (SOCAN, Ré:Sonne)"],
 "Distinguer repas taxables et aliments de base détaxés (règle des 6 pâtisseries, plats pour emporter)": ["Distinguish taxable meals from zero-rated basic groceries (6-pastry rule, take-out)", "Distinguir comidas gravadas y alimentos básicos de tasa cero (regla de 6 pasteles, para llevar)"],
 "Distinguer pourboires volontaires (non taxables) et frais de service imposés (taxables)": ["Distinguish voluntary tips (non-taxable) from mandatory service charges (taxable)", "Distinguir propinas voluntarias (no gravadas) y cargos por servicio impuestos (gravados)"],
 "Obtenir et renouveler le permis alimentaire du MAPAQ": ["Obtain and renew the MAPAQ food permit", "Obtener y renovar el permiso alimentario del MAPAQ"],
 "Maintenir un titulaire de l'attestation de gestionnaire d'établissement alimentaire": ["Maintain a holder of the food establishment manager attestation", "Mantener un titular del certificado de gestor de establecimiento alimentario"],
 "Permis municipaux (occupation, terrasse, enseigne) et inspection incendie": ["Municipal permits (occupancy, terrace, sign) and fire inspection", "Permisos municipales (ocupación, terraza, rótulo) e inspección contra incendios"],
 "Suivre les ratios de rentabilité (coût des aliments, main-d'œuvre, facture moyenne)": ["Track profitability ratios (food cost, labour, average bill)", "Seguir los ratios de rentabilidad (costo de alimentos, mano de obra, ticket medio)"],
 "Recevoir la déclaration des pourboires de chaque employé (TP-1019.4)": ["Receive each employee's tip declaration (TP-1019.4)", "Recibir la declaración de propinas de cada empleado (TP-1019.4)"],
 "Attribuer des pourboires lorsque les montants déclarés sont inférieurs à 8 % des ventes": ["Allocate tips when reported amounts are below 8% of sales", "Atribuir propinas cuando lo declarado es inferior al 8 % de las ventas"],
 "Inclure les pourboires dans la paie (retenues, cotisations, vacances) et remettre ceux reçus par carte": ["Include tips in payroll (deductions, contributions, vacation) and pay out card tips", "Incluir las propinas en la nómina (retenciones, cotizaciones, vacaciones) y entregar las recibidas por tarjeta"],
 "Administrer la convention de partage des pourboires": ["Administer the tip-sharing agreement", "Administrar el convenio de reparto de propinas"],
 "Appliquer le salaire minimum des employés au pourboire": ["Apply the minimum wage for tipped employees", "Aplicar el salario mínimo de los empleados con propina"],
 "Repas fournis aux employés": ["Meals provided to employees", "Comidas proporcionadas a los empleados"],
 "Gérer les réservations et synchroniser les calendriers des plateformes (Airbnb, Booking, VRBO)": ["Manage bookings and sync platform calendars (Airbnb, Booking, VRBO)", "Gestionar las reservas y sincronizar los calendarios de plataformas (Airbnb, Booking, VRBO)"],
 "Dépôts de réservation, annulations et remboursements selon la politique": ["Booking deposits, cancellations and refunds per policy", "Depósitos de reserva, anulaciones y reembolsos según la política"],
 "Tenir le registre des clients hébergés": ["Keep the guest register", "Llevar el registro de huéspedes"],
 "Rapprocher les versements des plateformes nets des frais et des taxes qu'elles ont perçues": ["Reconcile platform payouts net of fees and taxes they collected", "Conciliar los pagos de plataformas netos de comisiones y de los impuestos que cobraron"],
 "Ventes complémentaires (ménage, petit-déjeuner, activités, location d'équipement)": ["Additional sales (cleaning, breakfast, activities, equipment rental)", "Ventas complementarias (limpieza, desayuno, actividades, alquiler de equipo)"],
 "Payer les commissions de plateformes facturées séparément (ex. Booking)": ["Pay platform commissions billed separately (e.g. Booking)", "Pagar las comisiones de plataformas facturadas aparte (p. ej. Booking)"],
 "Payer le ménage, l'entretien et la conciergerie sous-traités": ["Pay subcontracted cleaning, maintenance and concierge services", "Pagar la limpieza, el mantenimiento y la conserjería subcontratados"],
 "Taxes foncières et scolaires de l'immeuble": ["Property and school taxes on the building", "Impuestos prediales y escolares del inmueble"],
 "Séparer intérêts et capital du prêt hypothécaire": ["Separate mortgage interest and principal", "Separar intereses y capital del préstamo hipotecario"],
 "S'inscrire au fichier de la taxe sur l'hébergement": ["Register for the tax on lodging", "Inscribirse en el impuesto sobre el alojamiento"],
 "Percevoir la taxe sur l'hébergement sur les nuitées non perçues par une plateforme": ["Collect the lodging tax on nights not collected by a platform", "Cobrar el impuesto de alojamiento en las noches no cobradas por una plataforma"],
 "Déclarer et remettre la taxe sur l'hébergement": ["File and remit the lodging tax", "Declarar y remitir el impuesto de alojamiento"],
 "TPS/TVQ sur les séjours de courte durée et taxes perçues par les plateformes": ["GST/QST on short stays and taxes collected by platforms", "TPS/TVQ en estancias cortas e impuestos cobrados por las plataformas"],
 "Répartir les dépenses entre usage personnel et location": ["Split expenses between personal use and rental", "Repartir los gastos entre uso personal y alquiler"],
 "Déduire ou non la DPA sur l'immeuble": ["Deduct CCA on the building or not", "Deducir o no la DPA del inmueble"],
 "Enregistrer l'établissement auprès du ministère du Tourisme et renouveler l'enregistrement": ["Register the establishment with the Ministère du Tourisme and renew it", "Registrar el establecimiento en el Ministère du Tourisme y renovar el registro"],
 "Afficher le numéro d'enregistrement et sa date d'expiration sur chaque annonce et transmettre le certificat aux plateformes": ["Show the registration number and expiry date on each listing and send the certificate to platforms", "Mostrar el número de registro y su vencimiento en cada anuncio y enviar el certificado a las plataformas"],
 "Obtenir la confirmation de conformité au zonage municipal": ["Obtain confirmation of compliance with municipal zoning", "Obtener la confirmación de conformidad con la zonificación municipal"],
 "Suivre le taux d'occupation, le prix moyen par nuit et le revenu par unité": ["Track occupancy rate, average nightly price and income per unit", "Seguir la tasa de ocupación, el precio medio por noche y el ingreso por unidad"],
 "Revenu de location ou revenu d'entreprise selon les services offerts": ["Rental income or business income depending on services offered", "Ingreso por alquiler o de empresa según los servicios ofrecidos"],
 "Vérifier si la société exploite une entreprise de placement déterminé": ["Check whether the corporation runs a specified investment business", "Verificar si la sociedad explota una empresa de inversión determinada"],
 "Logement ou repas fournis à un employé": ["Housing or meals provided to an employee", "Alojamiento o comidas proporcionados a un empleado"],
 "Suivre les coûts du véhicule (carburant, entretien, pneus, réparations)": ["Track vehicle costs (fuel, maintenance, tires, repairs)", "Seguir los costos del vehículo (combustible, mantenimiento, neumáticos, reparaciones)"],
 "Véhicule : achat, location ou financement et amortissement (DPA)": ["Vehicle: purchase, lease or financing and depreciation (CCA)", "Vehículo: compra, arriendo o financiamiento y amortización (DPA)"],
 "Renouveler l'immatriculation SAAQ du véhicule": ["Renew the vehicle's SAAQ registration", "Renovar la matrícula SAAQ del vehículo"],
 "Renouveler l'assurance du véhicule commercial (et cargaison s'il y a lieu)": ["Renew commercial vehicle insurance (and cargo if applicable)", "Renovar el seguro del vehículo comercial (y carga si procede)"],
 "Rapprocher les relevés de paiements des plateformes ou des donneurs d'ouvrage": ["Reconcile payment statements from platforms or contractors", "Conciliar los estados de pago de plataformas o contratantes"],
 "Rapprocher le relevé annuel de la plateforme avec les revenus déclarés": ["Reconcile the platform's annual statement with reported income", "Conciliar el informe anual de la plataforma con los ingresos declarados"],
 "Conserver le registre des contraventions, constats et accidents": ["Keep the register of fines, offences and accidents", "Conservar el registro de multas, infracciones y accidentes"],
 "Répartir l'usage personnel et d'affaires du véhicule": ["Split personal and business use of the vehicle", "Repartir el uso personal y de negocios del vehículo"],
 "Vérifier le permis de conduire valide de chaque chauffeur employé": ["Check each employed driver's valid licence", "Verificar la licencia de conducir válida de cada chofer empleado"],
 "Paie des chauffeurs : heures de conduite, temps d'attente et frais de route": ["Drivers' pay: driving hours, waiting time and road expenses", "Nómina de choferes: horas de conducción, espera y gastos de ruta"],
 "Enregistrer l'exploitation agricole au MAPAQ et tenir le dossier à jour": ["Register the farm operation with MAPAQ and keep the file up to date", "Registrar la explotación agrícola en el MAPAQ y mantener el expediente al día"],
 "Payer la cotisation annuelle à l'UPA": ["Pay the annual UPA dues", "Pagar la cuota anual a la UPA"],
 "Crédit de taxes foncières agricoles : vérifier les conditions avant le 30 novembre": ["Farm property tax credit: check the conditions before November 30", "Crédito de impuestos prediales agrícolas: verificar las condiciones antes del 30 de noviembre"],
 "Rapprocher les paies des acheteurs et des offices nettes des prélèvements": ["Reconcile payments from buyers and marketing boards net of levies", "Conciliar los pagos de compradores y oficinas netos de deducciones"],
 "Distinguer les ventes détaxées et taxables": ["Distinguish zero-rated and taxable sales", "Distinguir las ventas de tasa cero y gravadas"],
 "Récupérer les taxes sur les intrants agricoles (CTI/RTI)": ["Recover taxes on farm inputs (ITC/ITR)", "Recuperar los impuestos sobre insumos agrícolas (CTI/RTI)"],
 "Choisir la comptabilité de caisse ou d'exercice": ["Choose cash or accrual accounting", "Elegir la contabilidad de caja o de devengo"],
 "Redressement d'inventaire (obligatoire ou facultatif) en comptabilité de caisse": ["Inventory adjustment (mandatory or optional) in cash accounting", "Ajuste de inventario (obligatorio u opcional) en contabilidad de caja"],
 "Agri-investissement et Agri-Québec : transmettre les données financières": ["AgriInvest and Agri-Québec: submit financial data", "Agri-investissement y Agri-Québec: transmitir los datos financieros"],
 "Agri-investissement et Agri-Québec : faire le dépôt et décider des retraits": ["AgriInvest and Agri-Québec: make the deposit and decide on withdrawals", "Agri-investissement y Agri-Québec: hacer el depósito y decidir los retiros"],
 "Adhérer à Agri-stabilité et payer les frais": ["Enrol in AgriStability and pay the fees", "Adherirse a Agri-stabilité y pagar las cuotas"],
 "Assurance récolte et autres protections de la FADQ": ["Crop insurance and other FADQ protections", "Seguro de cosecha y otras protecciones de la FADQ"],
 "Inclure les paiements de soutien (feuillet AGR-1) dans les revenus": ["Include support payments (AGR-1 slip) in income", "Incluir los pagos de apoyo (comprobante AGR-1) en los ingresos"],
 "Suivre le financement agricole (FADQ, Financement agricole Canada)": ["Track farm financing (FADQ, Farm Credit Canada)", "Seguir el financiamiento agrícola (FADQ, Financement agricole Canada)"],
 "Immatriculer les véhicules de ferme à tarif réduit": ["Register farm vehicles at the reduced rate", "Matricular los vehículos agrícolas a tarifa reducida"],
 "Carburant agricole coloré : conserver les preuves d'usage exempté": ["Coloured farm fuel: keep proof of exempt use", "Combustible agrícola coloreado: conservar las pruebas de uso exento"],
 "Transfert de la ferme à la relève (exonération des gains en capital agricoles, roulement)": ["Transfer of the farm to the next generation (farm capital gains exemption, rollover)", "Transferencia de la granja al relevo (exención de ganancias de capital agrícolas, traspaso)"],
 "Travailleurs étrangers temporaires agricoles : paie, logement et retenues permises": ["Temporary foreign farm workers: pay, housing and permitted deductions", "Trabajadores extranjeros temporales agrícolas: pago, alojamiento y retenciones permitidas"],
 "Paie saisonnière à la pièce ou au rendement": ["Seasonal piece-rate or output-based pay", "Nómina estacional por pieza o rendimiento"],
 "Inscriptions, sessions et frais payables par versements": ["Registrations, sessions and fees payable in instalments", "Inscripciones, sesiones y cuotas pagaderas a plazos"],
 "Remboursement ou crédit en cas d'abandon": ["Refund or credit on withdrawal", "Reembolso o crédito en caso de abandono"],
 "Tenir le registre des présences": ["Keep the attendance register", "Llevar el registro de asistencia"],
 "Fiche de l'enfant ou de l'élève (contacts d'urgence, allergies, autorisations)": ["Child or student record (emergency contacts, allergies, authorizations)", "Ficha del niño o alumno (contactos de emergencia, alergias, autorizaciones)"],
 "Distinguer les services exonérés et taxables": ["Distinguish exempt and taxable services", "Distinguir los servicios exentos y gravados"],
 "Vérification des antécédents judiciaires": ["Criminal background check", "Verificación de antecedentes penales"],
 "Vérifier les qualifications et les ratios du personnel": ["Check staff qualifications and ratios", "Verificar las calificaciones y los ratios del personal"],
 "Contrats et cachets selon l'entente collective applicable": ["Contracts and fees under the applicable collective agreement", "Contratos y cachés según el convenio colectivo aplicable"],
 "Rapprocher les cachets nets des cotisations retenues par le producteur": ["Reconcile fees net of dues withheld by the producer", "Conciliar los cachés netos de las cuotas retenidas por el productor"],
 "Encaisser les redevances des sociétés de gestion collective": ["Collect royalties from collective societies", "Cobrar las regalías de las sociedades de gestión colectiva"],
 "Bourses et subventions (CALQ, CAC, SODEC) : traitement fiscal": ["Grants and subsidies (CALQ, CCA, SODEC): tax treatment", "Becas y subvenciones (CALQ, CAC, SODEC): tratamiento fiscal"],
 "Rapports financiers aux organismes subventionnaires": ["Financial reports to funding bodies", "Informes financieros a los organismos subvencionadores"],
 "Frais de tournée et de déplacement (hébergement, repas, per diem)": ["Touring and travel expenses (lodging, meals, per diem)", "Gastos de gira y viaje (alojamiento, comidas, viáticos)"],
 "Dépenses de création (matériel, instruments, studio, formation)": ["Creation expenses (materials, instruments, studio, training)", "Gastos de creación (material, instrumentos, estudio, formación)"],
 "Commissions d'agent ou de gérant": ["Agent or manager commissions", "Comisiones de agente o representante"],
 "Cachets de non-résidents ou à l'étranger (retenues étrangères)": ["Non-resident or foreign fees (foreign withholding)", "Cachés de no residentes o en el extranjero (retenciones extranjeras)"],
 "Calculer la déduction pour droits d'auteur (Québec)": ["Calculate the copyright deduction (Quebec)", "Calcular la deducción por derechos de autor (Quebec)"],
 "Rente d'étalement pour artiste": ["Income-averaging annuity for artists", "Renta de distribución para artistas"],
 "Embaucher des artistes ou techniciens à la pige selon les ententes": ["Hire freelance artists or technicians under the agreements", "Contratar artistas o técnicos independientes según los convenios"],
 "Reçu de forfait d'accompagnement (prénatal, accouchement, postnatal)": ["Receipt for a support package (prenatal, birth, postnatal)", "Recibo de paquete de acompañamiento (prenatal, parto, posnatal)"],
 "Questionnaire d'aptitude à l'activité physique et consentement (Loi 25)": ["Physical activity readiness questionnaire and consent (Law 25)", "Cuestionario de aptitud física y consentimiento (Ley 25)"],
 "Fiche santé et consentement aux soins (contre-indications, Loi 25)": ["Health record and consent to care (contraindications, Law 25)", "Ficha de salud y consentimiento a los cuidados (contraindicaciones, Ley 25)"],
 "Émettre le reçu pour les assureurs": ["Issue the receipt for insurers", "Emitir el recibo para las aseguradoras"],
 "Renouveler l'adhésion à l'association et son assurance responsabilité": ["Renew association membership and its liability insurance", "Renovar la afiliación a la asociación y su seguro de responsabilidad"],
 "Suivre les heures de formation continue exigées par l'association": ["Track the continuing education hours required by the association", "Seguir las horas de formación continua exigidas por la asociación"],
 "Dépôt et frais de déplacement pour événements (mariages)": ["Deposit and travel fees for events (weddings)", "Depósito y gastos de viaje para eventos (bodas)"],
 "Formulaire d'admission et consentement (santé, Loi 25)": ["Intake form and consent (health, Law 25)", "Formulario de admisión y consentimiento (salud, Ley 25)"],
 "Évaluer les contre-indications et rédiger les notes de traitement": ["Assess contraindications and write treatment notes", "Evaluar las contraindicaciones y redactar las notas de tratamiento"],
 "Renouveler l'adhésion à l'association": ["Renew association membership", "Renovar la afiliación a la asociación"],
 "Suivre les heures de formation continue exigées": ["Track required continuing education hours", "Seguir las horas de formación continua exigidas"],
 "Vérifier l'adhésion à une association de chaque massothérapeute employé": ["Check each employed massage therapist's association membership", "Verificar la afiliación a una asociación de cada masajista empleado"],
 "Produits naturels vendus : vérifier le numéro de produit naturel (NPN)": ["Natural products sold: check the natural product number (NPN)", "Productos naturales vendidos: verificar el número de producto natural (NPN)"],
 "Autorisation de publication et droits d'utilisation des photos": ["Publication authorization and photo usage rights", "Autorización de publicación y derechos de uso de las fotos"],
 "Vente d'impressions et de produits (labo sous-traité) refacturés": ["Sale of prints and products (subcontracted lab) rebilled", "Venta de impresiones y productos (laboratorio subcontratado) refacturados"],
 "Déterminer si les cours sont taxables ou exonérés": ["Determine whether lessons are taxable or exempt", "Determinar si los cursos son gravados o exentos"],
 "Facturer la session (forfait de cours) et les frais d'examen ou de récital": ["Bill the session (lesson package) and exam or recital fees", "Facturar la sesión (paquete de cursos) y los gastos de examen o recital"],
 "Consentement écrit, preuve d'âge et autorisation parentale pour les mineurs": ["Written consent, proof of age and parental authorization for minors", "Consentimiento escrito, prueba de edad y autorización parental para menores"],
 "Tenir le registre de stérilisation et de traçabilité des aiguilles et du matériel": ["Keep the sterilization and needle/equipment traceability register", "Llevar el registro de esterilización y trazabilidad de agujas y material"],
 "Dépôt non remboursable pour réserver la séance et le dessin": ["Non-refundable deposit to book the session and design", "Depósito no reembolsable para reservar la sesión y el diseño"],
 "Permis municipal ou de garde d'animaux (si exigé)": ["Municipal or animal-keeping permit (if required)", "Permiso municipal o de custodia de animales (si se exige)"],
 "Fiche santé, consentement éclairé et suivi des séances (Loi 25)": ["Health record, informed consent and session follow-up (Law 25)", "Ficha de salud, consentimiento informado y seguimiento de sesiones (Ley 25)"],
 "Facturer la RAMQ (programme d'aides auditives) et vendre les appareils": ["Bill the RAMQ (hearing aid program) and sell devices", "Facturar a la RAMQ (programa de audífonos) y vender los aparatos"],
 "Cesser de percevoir la TPS/TVQ sur la psychothérapie ou le counseling thérapeutique (depuis le 20 juin 2024)": ["Stop collecting GST/QST on psychotherapy or counselling therapy (since June 20, 2024)", "Dejar de cobrar TPS/TVQ en psicoterapia o consejería terapéutica (desde el 20 de junio de 2024)"],
 "Facturer à la RAMQ les services dentaires assurés": ["Bill the RAMQ for insured dental services", "Facturar a la RAMQ los servicios dentales asegurados"],
 "Facturer le Régime canadien de soins dentaires": ["Bill the Canadian Dental Care Plan", "Facturar el Plan canadiense de atención dental"],
 "Factures du laboratoire dentaire associées au patient": ["Dental lab invoices linked to the patient", "Facturas del laboratorio dental asociadas al paciente"],
 "Déterminer le traitement fiscal des services et des appareils": ["Determine the tax treatment of services and devices", "Determinar el tratamiento fiscal de servicios y aparatos"],
 "Transmettre les demandes de paiement à la RAMQ": ["Submit payment claims to the RAMQ", "Transmitir las solicitudes de pago a la RAMQ"],
 "Concilier les états de compte de la RAMQ (paiements, refus, retenues)": ["Reconcile RAMQ statements of account (payments, refusals, withholdings)", "Conciliar los estados de cuenta de la RAMQ (pagos, rechazos, retenciones)"],
 "Choisir son statut à la RAMQ (participant, désengagé, non participant)": ["Choose RAMQ status (participating, withdrawn, non-participating)", "Elegir su estatus en la RAMQ (participante, retirado, no participante)"],
 "Facturer au patient seulement les frais permis": ["Bill patients only for permitted fees", "Facturar al paciente solo los cargos permitidos"],
 "Assurance responsabilité (ACPM) et remboursement partiel par la RAMQ": ["Liability insurance (CMPA) and partial reimbursement by the RAMQ", "Seguro de responsabilidad (ACPM) y reembolso parcial por la RAMQ"],
 "Faire verser la rémunération de la RAMQ à la société": ["Have RAMQ remuneration paid to the corporation", "Hacer pagar la remuneración de la RAMQ a la sociedad"],
 "Vendre lunettes et lentilles : inventaire et taxes": ["Sell glasses and lenses: inventory and taxes", "Vender gafas y lentes: inventario e impuestos"],
 "Facturer à la RAMQ les examens assurés": ["Bill the RAMQ for insured exams", "Facturar a la RAMQ los exámenes asegurados"],
 "Orthèses plantaires : laboratoire refacturé et traitement des taxes": ["Foot orthotics: rebilled lab and tax treatment", "Ortesis plantares: laboratorio refacturado y tratamiento de impuestos"],
 "Facturer les programmes d'aide aux employés (PAE)": ["Bill employee assistance programs (EAP)", "Facturar los programas de ayuda a empleados (PAE)"],
 "Facturer l'établissement selon l'entente de service": ["Bill the institution under the service agreement", "Facturar al establecimiento según el acuerdo de servicio"],
 "Vendre des banques d'heures prépayées et suivre le solde": ["Sell prepaid hour banks and track the balance", "Vender bancos de horas prepagadas y seguir el saldo"],
 "Demander le crédit d'impôt pour titres multimédias": ["Claim the multimedia tax credit", "Solicitar el crédito fiscal para títulos multimedia"],
 "Obtenir les procurations des clients (Revenu Québec et ARC)": ["Obtain client authorizations (Revenu Québec and CRA)", "Obtener los poderes de los clientes (Revenu Québec y ARC)"],
 "S'inscrire à la transmission électronique des déclarations (TED/IMPÔTNET)": ["Register to file returns electronically (EFILE/NetFile Québec)", "Inscribirse en la transmisión electrónica de declaraciones (TED/IMPÔTNET)"],
 "Respecter les limites de la comptabilité publique réservée aux CPA": ["Respect the limits of public accounting reserved for CPAs", "Respetar los límites de la contabilidad pública reservada a los CPA"],
 "Rapprocher les cachets versés par l'agence de conférenciers (net de sa commission)": ["Reconcile fees paid by the speakers' agency (net of its commission)", "Conciliar los honorarios pagados por la agencia de conferencistas (netos de comisión)"],
 "Conférence aux États-Unis : retenue et formulaires américains": ["Talk in the United States: withholding and American forms", "Conferencia en Estados Unidos: retención y formularios estadounidenses"],
 "Vendre ses livres sur place": ["Sell books on site", "Vender sus libros en el lugar"],
 "Facturer la firme de placement selon les feuilles de temps approuvées": ["Bill the placement firm based on approved timesheets", "Facturar a la firma de colocación según las hojas de tiempo aprobadas"],
 "Demander le crédit d'impôt CDAE (affaires électroniques)": ["Claim the e-business tax credit (CDAE)", "Solicitar el crédito fiscal CDAE (negocios electrónicos)"],
 "S'inscrire comme fournisseur aux systèmes d'appels d'offres publics (SEAO, Achats Canada)": ["Register as a supplier in public tendering systems (SEAO, CanadaBuys)", "Inscribirse como proveedor en los sistemas de licitaciones públicas (SEAO, AchatsCanada)"],
 "Facturer un mandat payé en partie par un programme d'aide du client": ["Bill an engagement partly paid by a client's assistance program", "Facturar un mandato pagado en parte por un programa de ayuda del cliente"],
 "Recevoir un dépôt du client pour l'achat de mobilier et matériaux": ["Receive a client deposit to buy furniture and materials", "Recibir un depósito del cliente para comprar muebles y materiales"],
 "Revendre le mobilier et les matériaux avec majoration (prix designer)": ["Resell furniture and materials with markup (designer price)", "Revender muebles y materiales con recargo (precio de diseñador)"],
 "Encaisser les commissions des fournisseurs": ["Collect supplier commissions", "Cobrar las comisiones de los proveedores"],
 "Refacturer chaque année l'hébergement, les noms de domaine et les licences de thèmes ou d'extensions": ["Rebill hosting, domain names and theme or plugin licences every year", "Refacturar cada año el alojamiento, los dominios y las licencias de temas o extensiones"],
 "Forfaits de maintenance mensuelle du site": ["Monthly website maintenance plans", "Planes de mantenimiento mensual del sitio"],
 "Facturer les abonnements et licences logicielles récurrents": ["Bill recurring software subscriptions and licences", "Facturar las suscripciones y licencias de software recurrentes"],
 "Rapprocher les versements des magasins d'applications (Apple, Google)": ["Reconcile app store payouts (Apple, Google)", "Conciliar los pagos de las tiendas de aplicaciones (Apple, Google)"],
 "Licences, hébergement et API revendus au client avec majoration": ["Licences, hosting and APIs resold to the client with markup", "Licencias, alojamiento y API revendidos al cliente con recargo"],
 "Préciser au contrat la propriété du code ou la licence accordée": ["Specify code ownership or licence in the contract", "Precisar en el contrato la propiedad del código o la licencia otorgada"],
 "Documenter les travaux admissibles au crédit RS&DE": ["Document work eligible for the SR&ED credit", "Documentar los trabajos admisibles al crédito RS&DE"],
 "Gérer les inscriptions et paiements des participants aux formations publiques": ["Manage participant registrations and payments for public training", "Gestionar las inscripciones y pagos de las formaciones públicas"],
 "Renouveler l'agrément de formateur (Commission des partenaires du marché du travail)": ["Renew trainer accreditation (Commission des partenaires du marché du travail)", "Renovar la acreditación de formador (Commission des partenaires du marché du travail)"],
 "Émettre les attestations de participation": ["Issue certificates of participation", "Emitir los certificados de participación"],
 "Payer les achats publicitaires pour le client (Meta, Google) et les refacturer": ["Pay ad purchases for the client (Meta, Google) and rebill them", "Pagar la publicidad del cliente (Meta, Google) y refacturarla"],
 "Préciser sur la facture les droits d'utilisation cédés ou licenciés": ["Specify on the invoice the usage rights assigned or licensed", "Precisar en la factura los derechos de uso cedidos o licenciados"],
 "Abonnements logiciels de création, polices et banques d'images (souvent en USD)": ["Creative software, fonts and image bank subscriptions (often in USD)", "Suscripciones de software creativo, fuentes y bancos de imágenes (a menudo en USD)"],
 "Impression ou production sous-traitée refacturée": ["Subcontracted printing or production rebilled", "Impresión o producción subcontratada refacturada"],
 "Céder à la société les droits d'auteur du graphiste actionnaire": ["Assign the shareholder designer's copyright to the corporation", "Ceder a la sociedad los derechos de autor del diseñador accionista"],
 "Facturer séparément la location de son équipement de montage": ["Bill the rental of editing equipment separately", "Facturar aparte el alquiler de su equipo de edición"],
 "Payer les cotisations syndicales ou d'association du secteur audiovisuel": ["Pay union or association dues in the audiovisual sector", "Pagar las cuotas sindicales o de asociación del sector audiovisual"],
 "Verser les dépôts aux salles et fournisseurs pour le client": ["Pay deposits to venues and suppliers for the client", "Pagar los depósitos a salas y proveedores por el cliente"],
 "Facturer l'événement : frais de gestion et coûts refacturés": ["Bill the event: management fees and rebilled costs", "Facturar el evento: gastos de gestión y costos refacturados"],
 "Encaisser les redevances des banques d'images": ["Collect image bank royalties", "Cobrar las regalías de los bancos de imágenes"],
 "Renouveler le certificat de pilote et l'immatriculation du drone (Transports Canada)": ["Renew the pilot certificate and drone registration (Transport Canada)", "Renovar el certificado de piloto y la matrícula del dron (Transports Canada)"],
 "Conserver les autorisations des personnes photographiées": ["Keep authorizations from people photographed", "Conservar las autorizaciones de las personas fotografiadas"],
 "Louer de l'équipement pour un mandat et le refacturer": ["Rent equipment for an assignment and rebill it", "Alquilar equipo para un mandato y refacturarlo"],
 "Facturer les honoraires de placement à l'embauche du candidat": ["Bill placement fees when the candidate is hired", "Facturar los honorarios de colocación al contratarse el candidato"],
 "Gérer la garantie de remplacement (crédit ou remboursement)": ["Manage the replacement guarantee (credit or refund)", "Gestionar la garantía de reemplazo (crédito o reembolso)"],
 "Renouveler le permis d'agence de la CNESST (placement de personnel ou recrutement de travailleurs étrangers temporaires)": ["Renew the CNESST agency licence (personnel placement or recruitment of temporary foreign workers)", "Renovar el permiso de agencia de la CNESST (colocación de personal o reclutamiento de trabajadores extranjeros temporales)"],
 "Encaisser et rapprocher les redevances de droits d'auteur (éditeurs, Copibec, droit de prêt public)": ["Collect and reconcile copyright royalties (publishers, Copibec, public lending right)", "Cobrar y conciliar las regalías de autor (editoriales, Copibec, derecho de préstamo público)"],
 "Demander la déduction pour droits d'auteur (Québec)": ["Claim the copyright deduction (Quebec)", "Solicitar la deducción por derechos de autor (Quebec)"],
 "Déclarer une bourse d'écriture ou de création (CALQ, Conseil des arts)": ["Report a writing or creation grant (CALQ, Canada Council)", "Declarar una beca de escritura o creación (CALQ, Conseil des arts)"],
 "Rapprocher les bons de commande des agences de traduction": ["Reconcile translation agencies' purchase orders", "Conciliar las órdenes de compra de las agencias de traducción"],
 "Tenir la comptabilité du fidéicommis (s'il administre des sommes pour autrui)": ["Keep trust accounting (if administering money for others)", "Llevar la contabilidad del fideicomiso (si administra sumas ajenas)"],
 "Facturer la part d'un service-conseil payée par un réseau Agriconseils": ["Bill the share of advisory services paid by an Agriconseils network", "Facturar la parte del servicio de asesoría pagada por una red Agriconseils"],
 "Renouveler le certificat de signature numérique et le sceau": ["Renew the digital signature certificate and seal", "Renovar el certificado de firma digital y el sello"],
 "Déclarer les honoraires au fonds d'assurance de l'ordre pour établir la prime": ["Report fees to the order's insurance fund to set the premium", "Declarar los honorarios al fondo de seguro del colegio para fijar la prima"],
 "Tenir le répertoire et l'index des minutes (greffe)": ["Keep the repertory and index of minutes (registry)", "Llevar el repertorio y el índice de minutas (archivo)"],
 "Refacturer les frais du cadastre et du registre foncier": ["Rebill cadastre and land register fees", "Refacturar los gastos del catastro y del registro de la propiedad"],
 "Tenir la comptabilité du compte en fidéicommis par client": ["Keep trust account books by client", "Llevar la contabilidad de la cuenta en fideicomiso por cliente"],
 "Concilier mensuellement le compte en fidéicommis": ["Reconcile the trust account monthly", "Conciliar mensualmente la cuenta en fideicomiso"],
 "Virer au compte général les honoraires facturés payables à même le fidéicommis": ["Transfer billed fees payable from trust to the general account", "Transferir a la cuenta general los honorarios facturados pagaderos del fideicomiso"],
 "Produire la déclaration annuelle sur le fidéicommis à l'ordre": ["File the annual trust declaration with the order", "Presentar la declaración anual del fideicomiso al colegio"],
 "Facturer les mandats d'aide juridique selon le tarif": ["Bill legal aid mandates at the tariff", "Facturar los mandatos de ayuda jurídica según la tarifa"],
 "Renouveler le permis de comptabilité publique": ["Renew the public accountancy permit", "Renovar el permiso de contabilidad pública"],
 "S'inscrire à la transmission électronique des déclarations des clients (TED/IMPÔTNET)": ["Register to e-file clients' returns (EFILE/NetFile Québec)", "Inscribirse en la transmisión electrónica de las declaraciones de clientes (TED/IMPÔTNET)"],
 "Tenir la comptabilité du fidéicommis (s'il y a lieu)": ["Keep trust accounting (if applicable)", "Llevar la contabilidad del fideicomiso (si procede)"],
 "Facturer selon le tarif d'honoraires réglementé": ["Bill at the regulated fee tariff", "Facturar según la tarifa de honorarios reglamentada"],
 "Tenir le répertoire et l'index des actes (greffe)": ["Keep the repertory and index of acts (registry)", "Llevar el repertorio y el índice de actas (archivo)"],
 "Payer et refacturer les droits de publicité et droits de mutation pour le client": ["Pay and rebill publication and transfer duties for the client", "Pagar y refacturar los derechos de publicidad y de transferencia por el cliente"],
 "Inscrire les testaments et mandats au registre de la Chambre": ["Record wills and mandates in the Chambre's register", "Inscribir los testamentos y mandatos en el registro de la Chambre"],
 "Suivre les commissions de renouvellement et les ajustements": ["Track renewal commissions and adjustments", "Seguir las comisiones de renovación y los ajustes"],
 "Suivre les avances sur commissions et les rétrofacturations": ["Track commission advances and chargebacks", "Seguir los anticipos de comisiones y las retrofacturaciones"],
 "Rapprocher les commissions de première année et de renouvellement versées par l'agent général": ["Reconcile first-year and renewal commissions paid by the general agent", "Conciliar las comisiones de primer año y renovación pagadas por el agente general"],
 "Rapprocher les commissions et primes de volume des prêteurs versées par le cabinet": ["Reconcile lender commissions and volume bonuses paid by the firm", "Conciliar las comisiones y primas de volumen de los prestamistas pagadas por el despacho"],
 "Facturer la commission à l'agence avec les taxes": ["Bill the commission to the agency with taxes", "Facturar la comisión a la agencia con impuestos"],
 "Payer les redevances et frais mensuels de l'agence": ["Pay the agency's monthly royalties and fees", "Pagar las regalías y gastos mensuales de la agencia"],
 "Associer les frais de mise en marché à chaque inscription": ["Link marketing costs to each listing", "Asociar los gastos de comercialización a cada inscripción"],
 "Facturer l'assureur par dossier de sinistre": ["Bill the insurer per claim file", "Facturar a la aseguradora por expediente de siniestro"],
 "Facturer les honoraires de planification séparément des commissions": ["Bill planning fees separately from commissions", "Facturar los honorarios de planificación aparte de las comisiones"],
 "Rapprocher les commissions de suivi récurrentes versées par le cabinet": ["Reconcile recurring trailing commissions paid by the firm", "Conciliar las comisiones de seguimiento recurrentes pagadas por el despacho"],
 "Suivre les coûts par machine (carburant, entretien, heures moteur)": ["Track costs per machine (fuel, maintenance, engine hours)", "Seguir los costos por máquina (combustible, mantenimiento, horas motor)"],
 "Achat ou location de machinerie lourde et amortissement (DPA)": ["Purchase or lease of heavy machinery and depreciation (CCA)", "Compra o arriendo de maquinaria pesada y amortización (DPA)"],
 "Carburant de la machinerie hors route (mazout coloré, taxe sur les carburants)": ["Off-road machinery fuel (coloured fuel oil, fuel tax)", "Combustible de maquinaria fuera de carretera (gasóleo coloreado, impuesto a combustibles)"],
 "Traçabilité des sols contaminés excavés (Traces Québec)": ["Traceability of excavated contaminated soil (Traces Québec)", "Trazabilidad de suelos contaminados excavados (Traces Québec)"],
 "Contrat de rénovation écrit avec le particulier (portée, prix, échéancier, licence)": ["Written renovation contract with the individual (scope, price, schedule, licence)", "Contrato de renovación escrito con el particular (alcance, precio, calendario, licencia)"],
 "Fournir au client les factures détaillées pour ses programmes de subvention ou crédits": ["Give the client detailed invoices for subsidy or credit programs", "Entregar al cliente facturas detalladas para sus programas de subvención o créditos"],
 "Maintenir l'accréditation auprès de la Garantie de construction résidentielle (GCR)": ["Maintain accreditation with the Garantie de construction résidentielle (GCR)", "Mantener la acreditación ante la Garantie de construction résidentielle (GCR)"],
 "Enregistrer chaque bâtiment ou unité à la GCR avant le début des travaux": ["Register each building or unit with the GCR before work begins", "Registrar cada edificio o unidad en la GCR antes del inicio de los trabajos"],
 "Remboursement de TPS/TVQ pour habitation neuve cédé par l'acheteur": ["New housing GST/QST rebate assigned by the buyer", "Reembolso de TPS/TVQ por vivienda nueva cedido por el comprador"],
 "Fourniture à soi-même d'un immeuble neuf loué (autocotisation des taxes)": ["Self-supply of a new rental building (self-assessment of taxes)", "Autosuministro de un inmueble nuevo alquilado (autoliquidación de impuestos)"],
 "Suivre les coûts de construction par unité en inventaire": ["Track construction costs per unit in inventory", "Seguir los costos de construcción por unidad en inventario"],
 "Conserver la preuve du certificat en halocarbures": ["Keep proof of the halocarbon certificate", "Conservar la prueba del certificado en halocarburos"],
 "Consigner les interventions sur les appareils (récupération et recharge de frigorigène)": ["Record work on units (refrigerant recovery and recharge)", "Consignar las intervenciones en los aparatos (recuperación y recarga de refrigerante)"],
 "Fournir au client les documents requis pour les subventions de thermopompes": ["Give the client the documents required for heat pump subsidies", "Entregar al cliente los documentos exigidos para subvenciones de bombas de calor"],
 "Vérifier le certificat en halocarbures de chaque technicien": ["Check each technician's halocarbon certificate", "Verificar el certificado en halocarburos de cada técnico"],
 "Obtenir puis maintenir le certificat d'inspecteur de la RBQ": ["Obtain and maintain the RBQ inspector certificate", "Obtener y mantener el certificado de inspector de la RBQ"],
 "Renouveler l'assurance responsabilité professionnelle (erreurs et omissions)": ["Renew professional liability insurance (errors and omissions)", "Renovar el seguro de responsabilidad profesional (errores y omisiones)"],
 "Conserver les rapports et conventions d'inspection": ["Keep inspection reports and agreements", "Conservar los informes y convenios de inspección"],
 "Renouveler le permis d'agence du Bureau de la sécurité privée": ["Renew the agency licence from the Bureau de la sécurité privée", "Renovar el permiso de agencia del Bureau de la sécurité privée"],
 "Facturer les contrats de télésurveillance récurrents": ["Bill recurring monitoring contracts", "Facturar los contratos de televigilancia recurrentes"],
 "Vérifier le permis d'agent BSP de chaque installateur": ["Check each installer's BSP agent licence", "Verificar el permiso de agente BSP de cada instalador"],
 "Payer la cotisation à la CMMTQ et maintenir la licence": ["Pay CMMTQ dues and maintain the licence", "Pagar la cuota a la CMMTQ y mantener la licencia"],
 "Renouveler le certificat de compétence (CCQ)": ["Renew the competency certificate (CCQ)", "Renovar el certificado de competencia (CCQ)"],
 "Maintenir la licence au nom de la société et son répondant": ["Maintain the licence in the corporation's name and its guarantor", "Mantener la licencia a nombre de la sociedad y su responsable"],
 "Vérifier que chaque employé est titulaire du certificat de tuyauteur ou d'apprenti": ["Check that each employee holds a pipefitter or apprentice certificate", "Verificar que cada empleado tenga el certificado de tubero o aprendiz"],
 "Maintenir la certification CWB de l'entreprise et des soudeurs": ["Maintain the CWB certification of the business and welders", "Mantener la certificación CWB de la empresa y los soldadores"],
 "Location des bouteilles de gaz et consommables": ["Gas cylinder rental and consumables", "Alquiler de cilindros de gas y consumibles"],
 "Renouveler les certificats de qualification gaz": ["Renew gas qualification certificates", "Renovar los certificados de calificación de gas"],
 "Payer la cotisation à la CMMTQ et maintenir les sous-catégories de licence": ["Pay CMMTQ dues and maintain licence subcategories", "Pagar la cuota a la CMMTQ y mantener las subcategorías de licencia"],
 "Suivre la validité des certificats gaz des employés": ["Track the validity of employees' gas certificates", "Seguir la validez de los certificados de gas de los empleados"],
 "Acompte à la commande de meubles sur mesure": ["Deposit on custom furniture orders", "Anticipo al encargar muebles a medida"],
 "Licence et adhésion à la CMEQ (cotisation, droits de maintien)": ["CMEQ licence and membership (dues, maintenance fees)", "Licencia y afiliación a la CMEQ (cuota, derechos de mantenimiento)"],
 "Transmettre la déclaration de travaux (DT)": ["Submit the declaration of work (DT)", "Transmitir la declaración de trabajos (DT)"],
 "Donner suite à un avis de correction de la RBQ": ["Act on an RBQ correction notice", "Dar seguimiento a un aviso de corrección de la RBQ"],
 "Déterminer si chaque client bénéficie d'un financement public (exonération)": ["Determine whether each client receives public funding (exemption)", "Determinar si cada cliente recibe financiamiento público (exención)"],
 "Sommes reçues par le Chèque emploi-service : salaire ou revenu d'entreprise": ["Amounts received through the service employment paycheque: salary or business income", "Sumas recibidas por el Chèque emploi-service: salario o ingreso de empresa"],
 "Vérification des antécédents judiciaires des employés": ["Employees' criminal background check", "Verificación de antecedentes penales de los empleados"],
 "S'enregistrer auprès des municipalités qui l'exigent": ["Register with municipalities that require it", "Registrarse en las municipalidades que lo exijan"],
 "Frais supplémentaires selon les précipitations prévues au contrat": ["Extra charges based on precipitation set in the contract", "Cargos adicionales según las precipitaciones previstas en el contrato"],
 "Attestation de Revenu Québec dans la sous-traitance d'entretien d'édifices publics": ["Revenu Québec attestation in public building maintenance subcontracting", "Certificado de Revenu Québec en la subcontratación de mantenimiento de edificios públicos"],
 "Appliquer les salaires et conditions du décret d'entretien d'édifices publics": ["Apply wages and conditions of the public building maintenance decree", "Aplicar los salarios y condiciones del decreto de mantenimiento de edificios públicos"],
 "Rapport et prélèvement au comité paritaire de l'entretien d'édifices publics": ["Report and levy to the building maintenance parity committee", "Informe y deducción al comité paritario de mantenimiento de edificios públicos"],
 "Renouveler le permis d'application de pesticides (entretien des espaces verts)": ["Renew the pesticide application permit (green spaces)", "Renovar el permiso de aplicación de pesticidas (espacios verdes)"],
 "Tenir le registre des achats et utilisations de pesticides": ["Keep the register of pesticide purchases and uses", "Llevar el registro de compras y usos de pesticidas"],
 "Permis municipaux d'application de pesticides": ["Municipal pesticide application permits", "Permisos municipales de aplicación de pesticidas"],
 "Renouveler le permis de gestion parasitaire (MELCCFP)": ["Renew the pest management permit (MELCCFP)", "Renovar el permiso de gestión de plagas (MELCCFP)"],
 "Vérifier le certificat d'applicateur de chaque technicien": ["Check each technician's applicator certificate", "Verificar el certificado de aplicador de cada técnico"],
 "Permis du MAPAQ pour la garde de 15 chats ou chiens et plus": ["MAPAQ permit to keep 15 or more cats or dogs", "Permiso del MAPAQ para tener 15 gatos o perros o más"],
 "Déterminer si un travail exige une licence RBQ": ["Determine whether a job requires an RBQ licence", "Determinar si un trabajo exige una licencia RBQ"],
 "Transmettre l'attestation de ramonage à la municipalité qui l'exige": ["Send the chimney sweeping attestation to municipalities that require it", "Transmitir el certificado de deshollinado a la municipalidad que lo exija"],
 "Facturer les réparations sous garantie au fabricant ou au plan de garantie prolongée": ["Bill warranty repairs to the manufacturer or extended warranty plan", "Facturar las reparaciones en garantía al fabricante o al plan de garantía extendida"],
 "Renouveler le permis d'agence de serrurerie (BSP)": ["Renew the locksmith agency licence (BSP)", "Renovar el permiso de agencia de cerrajería (BSP)"],
 "Vérifier le permis d'agent BSP de chaque serrurier employé": ["Check each employed locksmith's BSP agent licence", "Verificar el permiso de agente BSP de cada cerrajero empleado"],
 "Permis municipal d'abattage d'arbre": ["Municipal tree felling permit", "Permiso municipal de tala de árboles"],
 "Obtenir et renouveler le permis de vente d'animaux": ["Obtain and renew the permit to sell animals", "Obtener y renovar el permiso de venta de animales"],
 "Rapprocher les relevés des boutiques qui vendent ses pièces en consignation": ["Reconcile statements from shops selling pieces on consignment", "Conciliar los estados de las tiendas que venden sus piezas en consignación"],
 "Calculer le coût des matières dans chaque pièce": ["Calculate the material cost of each piece", "Calcular el costo de materiales de cada pieza"],
 "Programme de conformité CANAFE (opérations en espèces de 10 000 $ et plus)": ["FINTRAC compliance program (cash transactions of $10,000 or more)", "Programa de cumplimiento CANAFE (operaciones en efectivo de 10 000 $ o más)"],
 "Achats d'or et de bijoux auprès de particuliers": ["Gold and jewellery purchases from individuals", "Compras de oro y joyas a particulares"],
 "Vérifier que les produits achetés portent le timbre d'accise de vapotage": ["Check that purchased products bear the vaping excise stamp", "Verificar que los productos comprados lleven el timbre de impuesto de vapeo"],
 "Respecter les obligations provinciales de vente des produits de vapotage (avis, affichage)": ["Meet provincial obligations for selling vaping products (notice, signage)", "Cumplir las obligaciones provinciales de venta de productos de vapeo (aviso, carteles)"],
 "Abonnements, applications et frais de plateforme facturés en USD": ["Subscriptions, apps and platform fees billed in USD", "Suscripciones, aplicaciones y cargos de plataforma facturados en USD"],
 "Stocks gardés chez un tiers (Amazon FBA, entrepôt logistique)": ["Stock held by a third party (Amazon FBA, logistics warehouse)", "Existencias en poder de un tercero (Amazon FBA, almacén logístico)"],
 "Publier la politique de confidentialité et les conditions de vente du site": ["Publish the site's privacy policy and terms of sale", "Publicar la política de privacidad y las condiciones de venta del sitio"],
 "Rapprocher les relevés de commissions des fabricants": ["Reconcile manufacturers' commission statements", "Conciliar los estados de comisiones de los fabricantes"],
 "Taxer ou détaxer les commissions selon la résidence du mandant": ["Tax or zero-rate commissions based on the principal's residence", "Gravar o aplicar tasa cero a las comisiones según la residencia del mandante"],
 "S'inscrire comme vendeur au détail de produits du tabac et afficher le certificat": ["Register as a tobacco retailer and display the certificate", "Inscribirse como vendedor al detalle de tabaco y exhibir el certificado"],
 "Renouveler le permis d'épicerie (bière et vin) de la RACJ": ["Renew the RACJ grocery permit (beer and wine)", "Renovar el permiso de tienda (cerveza y vino) de la RACJ"],
 "Rapprocher les ventes de loterie, les lots payés et le prélèvement de Loto-Québec": ["Reconcile lottery sales, prizes paid and the Loto-Québec withdrawal", "Conciliar las ventas de lotería, los premios pagados y el débito de Loto-Québec"],
 "Rapprocher les remboursements de consigne et les crédits du système de récupération": ["Reconcile deposit refunds and recovery system credits", "Conciliar los reembolsos de depósito y los créditos del sistema de recuperación"],
 "Ventes de cartes prépayées et services pour compte de tiers": ["Prepaid card sales and services for third parties", "Ventas de tarjetas prepagadas y servicios por cuenta de terceros"],
 "Rapprocher les commandes transmises et reçues d'un réseau de transmission florale": ["Reconcile orders sent and received through a floral network", "Conciliar los pedidos enviados y recibidos de una red floral"],
 "Obtenir le numéro d'importateur (RM) et s'inscrire au portail GCRA de l'ASFC": ["Obtain the importer number (RM) and register on the CBSA CARM portal", "Obtener el número de importador (RM) e inscribirse en el portal GCRA de la ASFC"],
 "Classer les marchandises et justifier leur origine (ACEUM)": ["Classify goods and justify their origin (CUSMA)", "Clasificar las mercancías y justificar su origen (T-MEC)"],
 "Demander un remboursement de droits (drawback, erreur de classement)": ["Request a duty refund (drawback, classification error)", "Solicitar un reembolso de aranceles (drawback, error de clasificación)"],
 "Appliquer la TPS seulement sur les livres imprimés admissibles": ["Apply only GST on eligible printed books", "Aplicar solo la TPS a los libros impresos admisibles"],
 "Maintenir l'agrément de librairie": ["Maintain bookstore accreditation", "Mantener la acreditación de librería"],
 "Facturer les ventes aux collectivités (bibliothèques, écoles) selon les règles de prix": ["Bill sales to institutions (libraries, schools) under the pricing rules", "Facturar las ventas a instituciones (bibliotecas, escuelas) según las reglas de precio"],
 "Percevoir, déclarer et remettre les écofrais (peintures, électroniques, piles)": ["Collect, report and remit eco-fees (paint, electronics, batteries)", "Cobrar, declarar y remitir las ecotasas (pinturas, electrónicos, pilas)"],
 "Comptes clients des entrepreneurs (crédit commercial)": ["Contractors' accounts (trade credit)", "Cuentas de clientes contratistas (crédito comercial)"],
 "Documenter les achats faits auprès de particuliers": ["Document purchases made from individuals", "Documentar las compras hechas a particulares"],
 "Tenir le registre des biens d'occasion exigé par la ville (s'il y a lieu)": ["Keep the second-hand goods register required by the city (if applicable)", "Llevar el registro de bienes usados exigido por la ciudad (si procede)"],
 "Déterminer si l'entreprise de vente directe perçoit déjà les taxes sur le prix de détail suggéré": ["Determine whether the direct sales company already collects tax on the suggested retail price", "Determinar si la empresa de venta directa ya cobra los impuestos sobre el precio sugerido"],
 "Rapprocher les commissions et primes déclarées par l'entreprise de vente directe": ["Reconcile commissions and bonuses reported by the direct sales company", "Conciliar las comisiones y primas declaradas por la empresa de venta directa"],
 "Payer les droits de kiosque et de place": ["Pay booth and space fees", "Pagar los derechos de puesto y plaza"],
 "Obtenir le permis de marchand ou de kiosque de chaque ville": ["Obtain each city's merchant or booth permit", "Obtener el permiso de comerciante o puesto de cada ciudad"],
 "Renouveler le permis de bar de la RACJ": ["Renew the RACJ bar permit", "Renovar el permiso de bar de la RACJ"],
 "Rapprocher les revenus des appareils de loterie vidéo (Loto-Québec)": ["Reconcile video lottery terminal income (Loto-Québec)", "Conciliar los ingresos de los aparatos de videolotería (Loto-Québec)"],
 "Droits d'entrée et spectacles": ["Cover charges and shows", "Derechos de entrada y espectáculos"],
 "Appliquer la règle des 6 pâtisseries à chaque vente": ["Apply the 6-pastry rule to each sale", "Aplicar la regla de 6 pasteles a cada venta"],
 "Ventes en gros aux restaurants et épiceries": ["Wholesale to restaurants and grocery stores", "Ventas al por mayor a restaurantes y tiendas"],
 "Obtenir les permis municipaux de cuisine de rue et payer les emplacements": ["Obtain municipal street food permits and pay for spots", "Obtener los permisos municipales de cocina callejera y pagar los puestos"],
 "Dépenses du véhicule-cuisine (carburant, propane, entretien, immatriculation)": ["Food truck expenses (fuel, propane, maintenance, registration)", "Gastos del camión-cocina (combustible, propano, mantenimiento, matrícula)"],
 "Refacturer l'épicerie achetée pour le client": ["Rebill groceries bought for the client", "Refacturar los comestibles comprados para el cliente"],
 "Vérifier si un permis MAPAQ est requis selon le lieu de préparation": ["Check whether a MAPAQ permit is required based on where food is prepared", "Verificar si se requiere un permiso MAPAQ según el lugar de preparación"],
 "Renouveler le permis de production de la RACJ": ["Renew the RACJ production permit", "Renovar el permiso de producción de la RACJ"],
 "Déclarer et remettre la taxe spécifique sur les boissons alcoolisées": ["Report and remit the specific tax on alcoholic beverages", "Declarar y remitir el impuesto específico sobre bebidas alcohólicas"],
 "Déclarer et payer les droits d'accise fédéraux (licence de l'ARC)": ["Report and pay federal excise duties (CRA licence)", "Declarar y pagar los derechos de accisa federales (licencia de la ARC)"],
 "Obtenir la licence de l'ACIA pour vendre hors Québec": ["Obtain the CFIA licence to sell outside Quebec", "Obtener la licencia de la ACIA para vender fuera de Quebec"],
 "Calculer le coût de revient par lot de production": ["Calculate cost per production batch", "Calcular el costo por lote de producción"],
 "Abonnements et forfaits de repas prépayés": ["Prepaid meal subscriptions and packages", "Suscripciones y paquetes de comidas prepagados"],
 "Déterminer le traitement fiscal des repas vendus (taxables ou détaxés)": ["Determine the tax treatment of meals sold (taxable or zero-rated)", "Determinar el tratamiento fiscal de las comidas vendidas (gravadas o tasa cero)"],
 "Renouveler le permis d'alcool de la RACJ (restaurant pour vendre ou servir)": ["Renew the RACJ alcohol permit (restaurant, to sell or serve)", "Renovar el permiso de alcohol de la RACJ (restaurante, para vender o servir)"],
 "Acheter l'alcool auprès des fournisseurs autorisés (SAQ, brasseurs) et conserver les factures": ["Buy alcohol from authorized suppliers (SAQ, brewers) and keep the invoices", "Comprar el alcohol a proveedores autorizados (SAQ, cerveceros) y conservar las facturas"],
 "Vérifier qu'un permis de réunion couvre l'alcool servi aux événements": ["Check that a reunion permit covers alcohol served at events", "Verificar que un permiso de reunión cubra el alcohol servido en eventos"],
 "Facturer les frais de déplacement, de location d'équipement et de service": ["Bill travel, equipment rental and service fees", "Facturar los gastos de viaje, alquiler de equipo y servicio"],
 "Classer chaque produit selon son traitement fiscal (détaxé ou taxable)": ["Classify each product by tax treatment (zero-rated or taxable)", "Clasificar cada producto según su tratamiento fiscal (tasa cero o gravado)"],
 "Renouveler les permis RACJ et MAPAQ du restaurant ou bar": ["Renew the restaurant or bar's RACJ and MAPAQ permits", "Renovar los permisos RACJ y MAPAQ del restaurante o bar"],
 "Pourboires des employés (service aux tables, bagagistes)": ["Employee tips (table service, bellhops)", "Propinas de los empleados (servicio de mesa, botones)"],
 "Échantillonner l'eau potable et faire transmettre les résultats": ["Sample drinking water and have the results sent", "Muestrear el agua potable y hacer transmitir los resultados"],
 "Locations saisonnières de terrains (campeurs saisonniers)": ["Seasonal site rentals (seasonal campers)", "Alquileres de temporada de parcelas (campistas de temporada)"],
 "Vérifier si le service du petit-déjeuner exige un permis MAPAQ": ["Check whether serving breakfast requires a MAPAQ permit", "Verificar si servir el desayuno exige un permiso MAPAQ"],
 "Fournir les preuves de résidence principale à l'enregistrement": ["Provide proof of principal residence at registration", "Aportar las pruebas de residencia principal en el registro"],
 "Protéger l'exemption pour résidence principale": ["Protect the principal residence exemption", "Proteger la exención por residencia principal"],
 "Renouveler le permis de pourvoirie et produire les rapports exigés": ["Renew the outfitter permit and file required reports", "Renovar el permiso de pourvoirie y presentar los informes exigidos"],
 "Rapprocher les relevés du gestionnaire ou de la conciergerie": ["Reconcile statements from the manager or concierge service", "Conciliar los estados del gestor o de la conserjería"],
 "Maintenir le permis de transport par autobus et les tarifs déposés": ["Maintain the bus transport permit and filed rates", "Mantener el permiso de transporte por autobús y las tarifas depositadas"],
 "S'inscrire et tenir à jour le Registre des propriétaires et des exploitants de véhicules lourds (CTQ)": ["Register and keep up to date in the heavy vehicle owners and operators register (CTQ)", "Inscribirse y mantener al día el Registro de propietarios y explotadores de vehículos pesados (CTQ)"],
 "Déclaration trimestrielle de la taxe sur les carburants (IFTA)": ["Quarterly fuel tax return (IFTA)", "Declaración trimestral del impuesto a los combustibles (IFTA)"],
 "Immatriculation proportionnelle (IRP) : renouvellement et répartition des distances": ["Apportioned registration (IRP): renewal and distance allocation", "Matrícula proporcional (IRP): renovación y reparto de distancias"],
 "Conserver les registres d'heures de service (carnet ou DCE)": ["Keep hours-of-service records (logbook or ELD)", "Conservar los registros de horas de servicio (bitácora o DCE)"],
 "Vérification mécanique périodique obligatoire": ["Mandatory periodic mechanical inspection", "Verificación mecánica periódica obligatoria"],
 "Frais de repas en route (déduction propre au camionnage)": ["Meals on the road (trucking deduction)", "Gastos de comida en ruta (deducción propia del transporte)"],
 "Produire le relevé 1 pour les sommes versées à une société de camionnage sous-traitante": ["Produce the RL-1 slip for amounts paid to a subcontracting trucking corporation", "Producir el comprobante RL-1 por las sumas pagadas a una sociedad de transporte subcontratista"],
 "Évaluer le risque d'entreprise de prestation de services personnels (chauffeur incorporé)": ["Assess the personal services business risk (incorporated driver)", "Evaluar el riesgo de empresa de prestación de servicios personales (chofer incorporado)"],
 "S'inscrire à la TPS/TVQ avant la première course": ["Register for GST/QST before the first ride", "Inscribirse en la TPS/TVQ antes del primer viaje"],
 "Remettre une facture à la fin de chaque course (facturation obligatoire)": ["Give an invoice at the end of each ride (mandatory billing)", "Entregar una factura al final de cada viaje (facturación obligatoria)"],
 "Percevoir et remettre la redevance par course": ["Collect and remit the per-ride levy", "Cobrar y remitir el cargo por viaje"],
 "Frais d'intermédiaire de répartition (redevances au répartiteur)": ["Dispatch intermediary fees", "Gastos de intermediario de despacho"],
 "Maintenir l'autorisation du chauffeur et de l'automobile": ["Maintain the driver's and car's authorization", "Mantener la autorización del chofer y del automóvil"],
 "S'inscrire à la TPS/TVQ avant la première course (service simplifié)": ["Register for GST/QST before the first ride (simplified service)", "Inscribirse en la TPS/TVQ antes del primer viaje (servicio simplificado)"],
 "Déclaration annuelle TPS/TVQ (taxes déjà remises par le répondant)": ["Annual GST/QST return (taxes already remitted by the operator)", "Declaración anual TPS/TVQ (impuestos ya remitidos por el responsable)"],
 "Séparer les autres activités commerciales (ex. livraison) du régime du répondant": ["Separate other commercial activities (e.g. delivery) from the operator's regime", "Separar las otras actividades comerciales (p. ej. entrega) del régimen del responsable"],
 "Contrat de déménagement avec estimation et conditions": ["Moving contract with estimate and terms", "Contrato de mudanza con estimación y condiciones"],
 "Réclamations pour dommages ou pertes": ["Claims for damage or loss", "Reclamaciones por daños o pérdidas"],
 "Déterminer si la livraison oblige à s'inscrire (petit fournisseur)": ["Determine whether delivery requires registration (small supplier)", "Determinar si la entrega obliga a inscribirse (pequeño proveedor)"],
 "Dépenses du livreur à vélo (vélo, équipement, cellulaire)": ["Bike courier expenses (bike, equipment, cell phone)", "Gastos del repartidor en bicicleta (bicicleta, equipo, celular)"],
 "Appliquer les tarifs réglementés et facturer le remisage": ["Apply regulated rates and bill storage", "Aplicar las tarifas reglamentadas y facturar el depósito"],
 "Facturer les remorquages commandés par la police ou un assureur": ["Bill tows ordered by the police or an insurer", "Facturar los remolques pedidos por la policía o una aseguradora"],
 "Facturer l'organisme de transport adapté ou l'assureur selon le contrat": ["Bill the paratransit body or insurer under the contract", "Facturar al organismo de transporte adaptado o a la aseguradora según el contrato"],
 "Facturer le centre de services scolaire selon le contrat (circuits, jours)": ["Bill the school service centre under the contract (routes, days)", "Facturar al centro de servicios escolares según el contrato (rutas, días)"],
 "Vérification des antécédents judiciaires des chauffeurs": ["Drivers' criminal background check", "Verificación de antecedentes penales de los choferes"],
 "Vente de forfaits de cours prépayés": ["Sale of prepaid lesson packages", "Venta de paquetes de cursos prepagados"],
 "Maintenir la reconnaissance de l'école et les permis d'instructeurs": ["Maintain the school's recognition and instructors' licences", "Mantener el reconocimiento de la escuela y los permisos de instructores"],
 "Émettre les reçus de frais de scolarité (si formation admissible)": ["Issue tuition receipts (if the training is eligible)", "Emitir los recibos de matrícula (si la formación es admisible)"],
 "Ventes en vrac par l'agence de vente des PPAQ et paiements échelonnés": ["Bulk sales through the PPAQ sales agency and staggered payments", "Ventas a granel por la agencia de venta de los PPAQ y pagos escalonados"],
 "Gérer son contingent (entailles) et les demandes d'augmentation": ["Manage the quota (taps) and increase requests", "Gestionar su contingente (entalladuras) y las solicitudes de aumento"],
 "Location d'érablière en terre publique ou privée": ["Sugar bush rental on public or private land", "Alquiler de arceral en tierra pública o privada"],
 "Enregistrer ses ruches au MAPAQ": ["Register hives with MAPAQ", "Registrar sus colmenas en el MAPAQ"],
 "Facturer la location de ruches pour la pollinisation": ["Bill hive rental for pollination", "Facturar el alquiler de colmenas para la polinización"],
 "Percevoir les taxes sur les fleurs et plantes ornementales": ["Collect taxes on flowers and ornamental plants", "Cobrar los impuestos sobre flores y plantas ornamentales"],
 "Achat ou location de contingent": ["Purchase or rental of quota", "Compra o alquiler de contingente"],
 "Renouveler la certification biologique (frais et inspection)": ["Renew organic certification (fees and inspection)", "Renovar la certificación orgánica (gastos e inspección)"],
 "Ventes de grains avec contrats à terme ou entreposage": ["Grain sales with futures contracts or storage", "Ventas de granos con contratos a término o almacenamiento"],
 "Abonnements de paniers prépayés (revenu reporté)": ["Prepaid basket subscriptions (deferred revenue)", "Suscripciones de canastas prepagadas (ingreso diferido)"],
 "Ventes au kiosque, au marché public ou en autocueillette": ["Sales at the stand, public market or pick-your-own", "Ventas en el puesto, mercado público o autocosecha"],
 "Maintenir le permis MAPAQ pour la vente d'aliments transformés": ["Maintain the MAPAQ permit to sell processed food", "Mantener el permiso MAPAQ para vender alimentos transformados"],
 "Achat ou vente de quota de lait (traitement fiscal)": ["Purchase or sale of milk quota (tax treatment)", "Compra o venta de cuota lechera (tratamiento fiscal)"],
 "Rapprocher la paie de lait des Producteurs de lait du Québec": ["Reconcile the milk payment from Les Producteurs de lait du Québec", "Conciliar el pago de leche de Les Producteurs de lait du Québec"],
 "Maintenir le permis de production artisanale (RACJ)": ["Maintain the small-scale production permit (RACJ)", "Mantener el permiso de producción artesanal (RACJ)"],
 "Déclarer et remettre la taxe spécifique sur les boissons alcooliques": ["Report and remit the specific tax on alcoholic beverages", "Declarar y remitir el impuesto específico sobre bebidas alcohólicas"],
 "Droits d'accise fédéraux sur le vin ou l'alcool": ["Federal excise duties on wine or alcohol", "Derechos de accisa federales sobre el vino o el alcohol"],
 "Ventes par la SAQ et les épiceries (relevés de ventes)": ["Sales through the SAQ and grocery stores (sales statements)", "Ventas por la SAQ y las tiendas (estados de ventas)"],
 "Déclarer les mouvements d'animaux (traçabilité)": ["Report animal movements (traceability)", "Declarar los movimientos de animales (trazabilidad)"],
 "Produire les relevés 24 pour les frais de camp de jour": ["Produce RL-24 slips for day camp fees", "Producir los comprobantes RL-24 por gastos de campamento de día"],
 "Maintenir l'agrément d'organisme formateur (CPMT)": ["Maintain accreditation as a training body (CPMT)", "Mantener la acreditación de organismo formador (CPMT)"],
 "Remettre aux clients les attestations de formation (dépenses admissibles)": ["Give clients training certificates (eligible expenses)", "Entregar a los clientes los certificados de formación (gastos admisibles)"],
 "Renouveler le permis du ministère de la Famille": ["Renew the Ministère de la Famille permit", "Renovar el permiso del Ministère de la Famille"],
 "Produire les relevés 24 aux parents et à Revenu Québec": ["Give RL-24 slips to parents and Revenu Québec", "Entregar los comprobantes RL-24 a los padres y a Revenu Québec"],
 "Attestation des frais pour les versements anticipés du crédit des parents": ["Attestation of fees for advance payments of the parents' credit", "Certificado de gastos para los pagos anticipados del crédito de los padres"],
 "Transmettre la fiche d'assiduité mensuelle au bureau coordonnateur": ["Send the monthly attendance sheet to the coordinating office", "Transmitir la ficha de asistencia mensual a la oficina coordinadora"],
 "Rapprocher les subventions versées par le bureau coordonnateur": ["Reconcile subsidies paid by the coordinating office", "Conciliar las subvenciones pagadas por la oficina coordinadora"],
 "Percevoir la contribution des parents et les frais supplémentaires": ["Collect parents' contribution and extra fees", "Cobrar la contribución de los padres y los gastos adicionales"],
 "Intégrer le relevé 27 et le feuillet T4A des subventions": ["Include the RL-27 and T4A slips for subsidies", "Integrar el comprobante RL-27 y el T4A de las subvenciones"],
 "Produire les relevés 24 aux parents pour les frais admissibles": ["Give parents RL-24 slips for eligible fees", "Entregar a los padres los comprobantes RL-24 por los gastos admisibles"],
 "Calculer l'usage de la résidence (superficie × heures) et la part d'épicerie": ["Calculate use of the residence (area × hours) and the grocery share", "Calcular el uso de la residencia (superficie × horas) y la parte de comestibles"],
 "Payer une assistante ou une remplaçante": ["Pay an assistant or substitute", "Pagar a una asistente o suplente"],
 "Retrait préventif et congés : suivre les demandes au régime": ["Preventive withdrawal and leave: track plan applications", "Retiro preventivo y permisos: seguir las solicitudes al régimen"],
 "Remettre les relevés 24 ou reçus aux parents": ["Give parents RL-24 slips or receipts", "Entregar los comprobantes RL-24 o recibos a los padres"],
 "Respecter le nombre maximal d'enfants": ["Respect the maximum number of children", "Respetar el número máximo de niños"],
 "Spectacle de fin d'année : billetterie et costumes refacturés": ["Year-end show: ticketing and rebilled costumes", "Espectáculo de fin de año: taquilla y vestuario refacturados"],
 "Abonnements mensuels et cartes de cours prépayées": ["Monthly memberships and prepaid class cards", "Abonos mensuales y tarjetas de clases prepagadas"],
 "Documenter le lien avec le programme scolaire (exonération)": ["Document the link with the school curriculum (exemption)", "Documentar el vínculo con el programa escolar (exención)"],
 "Émettre les reçus de frais de scolarité (T2202) si l'établissement est reconnu": ["Issue tuition receipts (T2202) if the institution is recognized", "Emitir los recibos de matrícula (T2202) si el establecimiento es reconocido"],
 "Ventes en salon et en boutique hors Québec": ["Sales at shows and shops outside Quebec", "Ventas en ferias y tiendas fuera de Quebec"],
 "Inventaire de pièces et de matières premières": ["Inventory of pieces and raw materials", "Inventario de piezas y materias primas"],
 "Ventes en galerie en consignation (commissions, inventaire chez le galeriste)": ["Gallery consignment sales (commissions, inventory at the gallery)", "Ventas en galería en consignación (comisiones, inventario en la galería)"],
 "Facturer les droits d'exposition et de reproduction": ["Bill exhibition and reproduction rights", "Facturar los derechos de exposición y reproducción"],
 "Choisir d'évaluer l'inventaire d'œuvres à zéro": ["Choose to value the inventory of works at zero", "Elegir valorar en cero el inventario de obras"],
 "Redevances et avances de l'éditeur (relevés de droits)": ["Publisher royalties and advances (royalty statements)", "Regalías y anticipos de la editorial (estados de derechos)"],
 "Paiements du droit de prêt public et de Copibec": ["Public lending right and Copibec payments", "Pagos del derecho de préstamo público y de Copibec"],
 "Cotisation annuelle à l'UDA ou à l'ACTRA": ["Annual UDA or ACTRA dues", "Cuota anual a la UDA o a la ACTRA"],
 "Partage des recettes de billetterie avec le diffuseur": ["Box office revenue sharing with the presenter", "Reparto de los ingresos de taquilla con el difusor"],
 "Ventes de musique et de produits dérivés (spectacles, en ligne)": ["Sales of music and merchandise (shows, online)", "Ventas de música y productos derivados (espectáculos, en línea)"],
 "Contrats de la GMMQ : formulaires de contrat et cotisations": ["GMMQ contracts: contract forms and dues", "Contratos de la GMMQ: formularios de contrato y cuotas"],
 "Crédits d'impôt pour production (SODEC, BCPAC)": ["Production tax credits (SODEC, CAVCO)", "Créditos fiscales para producción (SODEC, BCPAC)"],
 "Statut : salarié du producteur ou travailleur autonome": ["Status: employee of the producer or self-employed", "Estatus: asalariado del productor o trabajador autónomo"],
 "Acériculteur": ["Maple syrup producer", "Productor de jarabe de arce"],
 "Acupunctrice ou acupuncteur": ["Acupuncturist", "Acupuntor o acupuntora"],
 "Adjoint virtuel": ["Virtual assistant", "Asistente virtual"],
 "Administrateur agréé (Adm.A.)": ["Chartered administrator (C.Adm.)", "Administrador certificado (Adm.A.)"],
 "Agent ou courtier en assurance de dommages": ["Damage insurance agent or broker", "Agente o corredor de seguros de daños"],
 "Agronome": ["Agronomist", "Agrónomo"],
 "Aide à domicile et soins aux aînés": ["Home help and elder care", "Ayuda a domicilio y cuidado de mayores"],
 "Animalerie": ["Pet store", "Tienda de mascotas"],
 "Animateur 3D ou concepteur multimédia": ["3D animator or multimedia designer", "Animador 3D o diseñador multimedia"],
 "Apiculteur": ["Beekeeper", "Apicultor"],
 "Architecte": ["Architect", "Arquitecto"],
 "Arpenteur-géomètre": ["Land surveyor", "Agrimensor"],
 "Artisan d'art": ["Craft artist", "Artesano de arte"],
 "Artisan vendeur (métiers d'art, produits faits main)": ["Craft seller (crafts, handmade products)", "Artesano vendedor (artesanía, productos hechos a mano)"],
 "Artiste en arts visuels": ["Visual artist", "Artista visual"],
 "Auberge ou petit hôtel": ["Inn or small hotel", "Posada u hotel pequeño"],
 "Audiologiste": ["Audiologist", "Audiólogo"],
 "Audioprothésiste": ["Hearing aid acoustician", "Audioprotesista"],
 "Auteur ou écrivain": ["Author or writer", "Autor o escritor"],
 "Autocariste ou transport nolisé": ["Coach operator or charter transport", "Transporte en autocar o chárter"],
 "Avocat": ["Lawyer", "Abogado"],
 "Bar ou brasserie": ["Bar or brasserie", "Bar o cervecería"],
 "Barbier": ["Barber", "Barbero"],
 "Bijouterie": ["Jewellery store", "Joyería"],
 "Boulangerie-pâtisserie": ["Bakery and pastry shop", "Panadería-pastelería"],
 "Boutique de produits de vapotage": ["Vape shop", "Tienda de vapeo"],
 "Boutique de vêtements et accessoires": ["Clothing and accessories store", "Tienda de ropa y accesorios"],
 "Boutique physique (commerce de détail général)": ["Physical store (general retail)", "Tienda física (comercio minorista general)"],
 "Briqueteur-maçon": ["Bricklayer", "Albañil"],
 "Café ou salon de thé": ["Café or tea room", "Café o salón de té"],
 "Camion de cuisine de rue": ["Food truck", "Camión de comida"],
 "Camionneur propriétaire-exploitant": ["Owner-operator trucker", "Camionero propietario"],
 "Camp de jour": ["Day camp", "Campamento de día"],
 "Camping": ["Campground", "Camping"],
 "Cantine ou casse-croûte saisonnier": ["Canteen or seasonal snack bar", "Cantina o puesto de comida de temporada"],
 "Carreleur": ["Tile setter", "Azulejero"],
 "Chalet locatif": ["Rental cottage", "Cabaña de alquiler"],
 "Chauffeur de taxi": ["Taxi driver", "Taxista"],
 "Chauffeur de transport rémunéré par application (VTC)": ["App-based paid transport driver (rideshare)", "Chofer de transporte por aplicación (VTC)"],
 "Chef à domicile": ["Private chef", "Chef a domicilio"],
 "Chimiste": ["Chemist", "Químico"],
 "Chiropraticienne ou chiropraticien": ["Chiropractor", "Quiropráctico o quiropráctica"],
 "Coach (vie, carrière, affaires)": ["Coach (life, career, business)", "Coach (vida, carrera, negocios)"],
 "Coach d'affaires ou de carrière": ["Business or career coach", "Coach de negocios o de carrera"],
 "Coiffeuse ou coiffeur": ["Hairdresser", "Peluquero o peluquera"],
 "Comédien": ["Actor", "Actor"],
 "Commerçant en ligne (Shopify, Etsy, Amazon, eBay)": ["Online merchant (Shopify, Etsy, Amazon, eBay)", "Comerciante en línea (Shopify, Etsy, Amazon, eBay)"],
 "Commis à la tenue de livres (non CPA)": ["Bookkeeper (non-CPA)", "Auxiliar contable (no CPA)"],
 "Comptable professionnel agréé (CPA)": ["Chartered professional accountant (CPA)", "Contador profesional certificado (CPA)"],
 "Conférencier": ["Speaker", "Conferencista"],
 "Conseiller d'orientation": ["Guidance counsellor", "Orientador"],
 "Conseiller en assurance et rentes collectives": ["Group insurance and annuity advisor", "Asesor en seguros y rentas colectivas"],
 "Conseiller en ressources humaines agréé (CRHA)": ["Certified human resources professional (CRHA)", "Asesor certificado en recursos humanos (CRHA)"],
 "Conseiller en sécurité financière (assurance de personnes)": ["Financial security advisor (insurance of persons)", "Asesor en seguridad financiera (seguro de personas)"],
 "Conseillère ou conseiller d'orientation": ["Guidance counsellor (order)", "Orientador u orientadora"],
 "Consultant en gestion": ["Management consultant", "Consultor en gestión"],
 "Consultant en TI": ["IT consultant", "Consultor en TI"],
 "Courtier hypothécaire": ["Mortgage broker", "Corredor hipotecario"],
 "Courtier immobilier": ["Real estate broker", "Corredor inmobiliario"],
 "Couvreur": ["Roofer", "Techador"],
 "Danseur ou chorégraphe": ["Dancer or choreographer", "Bailarín o coreógrafo"],
 "Déménageur": ["Mover", "Mudanzas"],
 "Déneigement": ["Snow removal", "Remoción de nieve"],
 "Dentiste (petit cabinet)": ["Dentist (small practice)", "Dentista (consultorio pequeño)"],
 "Denturologiste": ["Denturist", "Denturólogo"],
 "Dépanneur": ["Convenience store", "Tienda de conveniencia"],
 "Designer d'intérieur": ["Interior designer", "Diseñador de interiores"],
 "Designer web ou UX": ["Web or UX designer", "Diseñador web o UX"],
 "Développeur ou programmeur": ["Developer or programmer", "Desarrollador o programador"],
 "Diététiste-nutritionniste": ["Dietitian-nutritionist", "Dietista-nutricionista"],
 "Distributeur ou agent manufacturier": ["Distributor or manufacturer's agent", "Distribuidor o agente de fabricante"],
 "Doula": ["Doula", "Doula"],
 "Ébéniste": ["Cabinetmaker", "Ebanista"],
 "École de conduite": ["Driving school", "Escuela de manejo"],
 "École de langues": ["Language school", "Escuela de idiomas"],
 "Électricien": ["Electrician", "Electricista"],
 "Électrolyste ou technicienne en épilation laser": ["Electrologist or laser hair removal technician", "Electrolista o técnica en depilación láser"],
 "Éleveur bovin, porcin ou ovin": ["Cattle, hog or sheep farmer", "Ganadero bovino, porcino u ovino"],
 "Émondeur et arboriculteur": ["Tree trimmer and arborist", "Podador y arbolista"],
 "Entraîneuse ou entraîneur personnel": ["Personal trainer", "Entrenador o entrenadora personal"],
 "Entrepreneur en excavation et terrassement": ["Excavation and earthwork contractor", "Contratista de excavación y terraplenado"],
 "Entrepreneur en rénovation résidentielle": ["Residential renovation contractor", "Contratista de renovación residencial"],
 "Entrepreneur général en construction résidentielle neuve": ["General contractor in new residential construction", "Contratista general en construcción residencial nueva"],
 "Entretien de piscines et spas": ["Pool and spa maintenance", "Mantenimiento de piscinas y spas"],
 "Entretien ménager commercial": ["Commercial cleaning", "Limpieza comercial"],
 "Entretien ménager résidentiel": ["Residential cleaning", "Limpieza residencial"],
 "Entretien paysager et tonte": ["Landscaping and mowing", "Mantenimiento de jardines y césped"],
 "Épicerie fine": ["Fine grocery store", "Tienda gourmet"],
 "Ergothérapeute": ["Occupational therapist", "Terapeuta ocupacional"],
 "Esthéticienne ou esthéticien": ["Beautician", "Esteticista"],
 "Évaluateur agréé": ["Chartered appraiser", "Tasador certificado"],
 "Expert en sinistre indépendant": ["Independent claims adjuster", "Perito de siniestros independiente"],
 "Exterminateur (gestion parasitaire)": ["Exterminator (pest management)", "Exterminador (control de plagas)"],
 "Ferblantier": ["Tinsmith", "Hojalatero"],
 "Fleuriste": ["Florist", "Florista"],
 "Formateur": ["Trainer", "Formador"],
 "Formateur en entreprise": ["Corporate trainer", "Formador en empresa"],
 "Frigoriste (réfrigération et climatisation)": ["Refrigeration mechanic (refrigeration and air conditioning)", "Frigorista (refrigeración y climatización)"],
 "Garderie privée non subventionnée": ["Non-subsidized private daycare", "Guardería privada no subvencionada"],
 "Gardiennage et promenade d'animaux": ["Pet sitting and walking", "Cuidado y paseo de animales"],
 "Géologue": ["Geologist", "Geólogo"],
 "Gestionnaire de médias sociaux": ["Social media manager", "Gestor de redes sociales"],
 "Gîte (couette et café)": ["Bed and breakfast", "Alojamiento con desayuno"],
 "Graphiste": ["Graphic designer", "Diseñador gráfico"],
 "Homme ou femme à tout faire": ["Handyperson", "Persona de mantenimiento general"],
 "Horticulteur ornemental, serriculteur ou pépiniériste": ["Ornamental horticulturist, greenhouse or nursery grower", "Horticultor ornamental, invernaderista o viverista"],
 "Huissier de justice": ["Bailiff", "Alguacil judicial"],
 "Humoriste": ["Comedian", "Humorista"],
 "Hygiéniste dentaire en pratique autonome": ["Dental hygienist in independent practice", "Higienista dental en práctica autónoma"],
 "Importateur de produits (vente au détail ou en gros)": ["Product importer (retail or wholesale)", "Importador de productos (al detalle o al por mayor)"],
 "Infirmière ou infirmier en pratique privée": ["Nurse in private practice", "Enfermero o enfermera en práctica privada"],
 "Ingénieur": ["Engineer", "Ingeniero"],
 "Ingénieur forestier": ["Forest engineer", "Ingeniero forestal"],
 "Inhalothérapeute en pratique privée": ["Respiratory therapist in private practice", "Terapeuta respiratorio en práctica privada"],
 "Inspecteur en bâtiment": ["Building inspector", "Inspector de edificios"],
 "Installateur de systèmes d'alarme et de sécurité": ["Alarm and security systems installer", "Instalador de alarmas y sistemas de seguridad"],
 "Kinésiologue": ["Kinesiologist", "Kinesiólogo"],
 "Lavage de vitres": ["Window cleaning", "Limpieza de vidrios"],
 "Librairie": ["Bookstore", "Librería"],
 "Livreur sur plateforme (vélo ou auto)": ["Platform courier (bike or car)", "Repartidor de plataforma (bicicleta o auto)"],
 "Location de sa résidence principale (courte durée)": ["Rental of principal residence (short term)", "Alquiler de residencia principal (corta duración)"],
 "Maquilleuse ou maquilleur": ["Makeup artist", "Maquillador o maquilladora"],
 "Maraîcher": ["Market gardener", "Horticultor"],
 "Massothérapeute": ["Massage therapist", "Masajista terapeuta"],
 "Médecin (cabinet)": ["Physician (practice)", "Médico (consultorio)"],
 "Menuisier-charpentier": ["Carpenter-joiner", "Carpintero"],
 "Messager ou coursier": ["Messenger or courier", "Mensajero"],
 "Monteur vidéo": ["Video editor", "Editor de video"],
 "Musicien ou chanteur": ["Musician or singer", "Músico o cantante"],
 "Naturopathe": ["Naturopath", "Naturópata"],
 "Nettoyage de conduits de ventilation": ["Duct cleaning", "Limpieza de conductos de ventilación"],
 "Notaire": ["Notary", "Notario"],
 "Opticienne ou opticien d'ordonnances": ["Dispensing optician", "Óptico u óptica"],
 "Optométriste": ["Optometrist", "Optometrista"],
 "Organisateur d'événements": ["Event planner", "Organizador de eventos"],
 "Orthophoniste": ["Speech therapist", "Fonoaudiólogo"],
 "Orthothérapeute": ["Orthotherapist", "Ortoterapeuta"],
 "Ostéopathe": ["Osteopath", "Osteópata"],
 "Peintre en bâtiment": ["House painter", "Pintor de edificios"],
 "Photographe de portrait sur rendez-vous": ["Portrait photographer by appointment", "Fotógrafo de retratos con cita"],
 "Photographe ou vidéaste commercial": ["Commercial photographer or videographer", "Fotógrafo o videógrafo comercial"],
 "Physiothérapeute": ["Physiotherapist", "Fisioterapeuta"],
 "Planificateur financier": ["Financial planner", "Planificador financiero"],
 "Plâtrier et tireur de joints": ["Plasterer and drywall finisher", "Yesero y acabador de juntas"],
 "Plombier": ["Plumber", "Plomero"],
 "Podiatre": ["Podiatrist", "Podólogo"],
 "Poseur de revêtements souples": ["Soft floor covering installer", "Instalador de revestimientos flexibles"],
 "Pourvoirie": ["Outfitter", "Pourvoirie (caza y pesca)"],
 "Préparation de repas livrés ou prêts-à-manger": ["Delivered or ready-to-eat meals", "Comidas a domicilio o listas para comer"],
 "Producteur artisan de boissons alcoolisées (cidre, vin, hydromel, microbrasserie)": ["Craft alcoholic beverage producer (cider, wine, mead, microbrewery)", "Productor artesanal de bebidas alcohólicas (sidra, vino, hidromiel, microcervecería)"],
 "Producteur artisanal transformateur (confitures, charcuteries, mets préparés)": ["Artisan food processor (jams, charcuterie, prepared dishes)", "Productor artesanal transformador (mermeladas, embutidos, platos preparados)"],
 "Producteur avicole ou d'œufs": ["Poultry or egg producer", "Productor avícola o de huevos"],
 "Producteur biologique certifié": ["Certified organic producer", "Productor orgánico certificado"],
 "Producteur de grandes cultures": ["Field crop producer", "Productor de grandes cultivos"],
 "Producteur en circuit court (kiosque, marché, paniers)": ["Short-circuit producer (stand, market, baskets)", "Productor de circuito corto (puesto, mercado, canastas)"],
 "Producteur laitier": ["Dairy producer", "Productor lechero"],
 "Professeur de musique": ["Music teacher", "Profesor de música"],
 "Professeure ou professeur de musique (cours privés)": ["Music teacher (private lessons)", "Profesora o profesor de música (clases privadas)"],
 "Psychoéducatrice ou psychoéducateur": ["Psychoeducator", "Psicoeducador o psicoeducadora"],
 "Psychologue": ["Psychologist", "Psicólogo"],
 "Psychothérapeute (permis de l'OPQ)": ["Psychotherapist (OPQ permit)", "Psicoterapeuta (permiso de la OPQ)"],
 "Quincaillerie de quartier": ["Neighbourhood hardware store", "Ferretería de barrio"],
 "Ramoneur": ["Chimney sweep", "Deshollinador"],
 "Réalisateur ou cinéaste indépendant": ["Independent director or filmmaker", "Realizador o cineasta independiente"],
 "Recruteur ou chasseur de têtes": ["Recruiter or headhunter", "Reclutador o cazatalentos"],
 "Rédacteur ou concepteur-rédacteur": ["Copywriter", "Redactor publicitario"],
 "Remorqueur": ["Tow truck operator", "Operador de grúa"],
 "Réparateur d'électroménagers": ["Appliance repairer", "Reparador de electrodomésticos"],
 "Représentant en épargne collective": ["Mutual fund representative", "Representante en fondos mutuos"],
 "Représentant en plans de bourses d'études": ["Scholarship plan representative", "Representante en planes de becas de estudio"],
 "Résidence de tourisme (location à court terme d'un logement ou d'une maison)": ["Tourist residence (short-term rental of a dwelling or house)", "Residencia turística (alquiler a corto plazo de una vivienda o casa)"],
 "Responsable d'un service de garde éducatif en milieu familial reconnue (RSG)": ["Recognized home educational childcare provider (RSG)", "Responsable reconocida de guardería educativa familiar (RSG)"],
 "Restaurant": ["Restaurant", "Restaurante"],
 "Revendeur, friperie ou commerce de biens d'occasion": ["Reseller, thrift shop or second-hand store", "Revendedor, tienda de ropa usada o de segunda mano"],
 "Réviseur ou correcteur": ["Reviser or proofreader", "Revisor o corrector"],
 "Sage-femme": ["Midwife", "Partera"],
 "Serrurier": ["Locksmith", "Cerrajero"],
 "Service de garde en milieu familial non reconnu": ["Non-recognized home childcare", "Guardería familiar no reconocida"],
 "Sexologue": ["Sexologist", "Sexólogo"],
 "Soudeur": ["Welder", "Soldador"],
 "Spécialiste en marketing numérique": ["Digital marketing specialist", "Especialista en marketing digital"],
 "Studio de danse": ["Dance studio", "Estudio de danza"],
 "Studio de yoga ou de mise en forme": ["Yoga or fitness studio", "Estudio de yoga o acondicionamiento físico"],
 "Tatoueur ou perceur": ["Tattoo artist or piercer", "Tatuador o perforador"],
 "Technicien de scène ou de plateau": ["Stage or set technician", "Técnico de escena o de plató"],
 "Technicienne ou technicien en soins des ongles": ["Nail technician", "Técnico o técnica en uñas"],
 "Technologue professionnel": ["Professional technologist", "Tecnólogo profesional"],
 "Thérapeute en réadaptation physique": ["Physical rehabilitation therapist", "Terapeuta en rehabilitación física"],
 "Toiletteuse ou toiletteur animalier": ["Pet groomer", "Peluquero o peluquera canina"],
 "Tous": ["All", "Todos"],
 "Tous de la famille": ["All in the family", "Todos de la familia"],
 "Traducteur ou interprète non agréé": ["Non-certified translator or interpreter", "Traductor o intérprete no certificado"],
 "Traducteur, terminologue ou interprète agréé": ["Certified translator, terminologist or interpreter", "Traductor, terminólogo o intérprete certificado"],
 "Traiteur": ["Caterer", "Banquetero"],
 "Transporteur adapté ou médical": ["Adapted or medical transport operator", "Transportista adaptado o médico"],
 "Transporteur scolaire": ["School transport operator", "Transportista escolar"],
 "Travailleuse ou travailleur social": ["Social worker", "Trabajador o trabajadora social"],
 "Tuteur ou tutrice (aide scolaire)": ["Tutor (homework help)", "Tutor o tutora (apoyo escolar)"],
 "Tuyauteur en chauffage et installateur d'appareils au gaz": ["Heating pipefitter and gas appliance installer", "Tubero en calefacción e instalador de aparatos a gas"],
 "Urbaniste": ["Urban planner", "Urbanista"],
 "Vendeur en vente directe (réseau)": ["Direct seller (network)", "Vendedor en venta directa (red)"],
 "Vendeur sur les marchés publics, salons et kiosques": ["Seller at public markets, shows and booths", "Vendedor en mercados públicos, ferias y puestos"],
 "Vigneron ou producteur artisan d'alcool": ["Winemaker or craft alcohol producer", "Viticultor o productor artesanal de alcohol"],
 "Agriculture et production": ["Agriculture and production", "Agricultura y producción"],
 "Arts, culture et création": ["Arts, culture and creation", "Artes, cultura y creación"],
 "Commerce de détail et en ligne": ["Retail and online commerce", "Comercio minorista y en línea"],
 "Construction et métiers spécialisés": ["Construction and skilled trades", "Construcción y oficios especializados"],
 "Courtage et services financiers": ["Brokerage and financial services", "Corretaje y servicios financieros"],
 "Entretien et services à domicile": ["Maintenance and home services", "Mantenimiento y servicios a domicilio"],
 "Garde d'enfants et éducation": ["Childcare and education", "Cuidado infantil y educación"],
 "Hébergement touristique": ["Tourist accommodation", "Alojamiento turístico"],
 "Professions de la santé à ordre": ["Regulated health professions", "Profesiones de la salud reguladas"],
 "Professions libérales à ordre": ["Regulated liberal professions", "Profesiones liberales reguladas"],
 "Restauration et alimentation": ["Restaurants and food", "Restauración y alimentación"],
 "Services professionnels par projet": ["Project-based professional services", "Servicios profesionales por proyecto"],
 "Services sur rendez-vous": ["Appointment-based services", "Servicios con cita"],
 "Transport et livraison": ["Transport and delivery", "Transporte y entrega"]
};

traduirePage(); $("lang").value=I_LANGUE<0 ? "FR" : LANGUE.toUpperCase();
lireContexte(); hauteurBarre(); dessiner();
