<%@ Page Language="VB" AutoEventWireup="false" MasterPageFile="~/Site.Master"
    CodeBehind="ImportationDonnees.aspx.vb" Inherits="MngConsul.ImportationDonnees" %>

<asp:Content ID="cTitle" ContentPlaceHolderID="TitleContent" runat="server">
    Importation des données — 60Sec-AI
</asp:Content>

<asp:Content ID="cHead" ContentPlaceHolderID="HeadContent" runat="server">
<link rel="preconnect" href="https://fonts.googleapis.com" />
<link rel="preconnect" href="https://fonts.gstatic.com" crossorigin="anonymous" />
<link rel="stylesheet" href="https://fonts.googleapis.com/css2?family=Nunito:wght@400;600;700;800;900&amp;display=swap" />
<style>
/* Importation 2 — charte 60secondes (maquette « Importation des données » du 16 nov. 2026).
   Tout est sous #imp2 : rien ne déborde sur le reste de l'ERP. */
#imp2{
  --page:#F2F5F9; --card:#fff; --text:#0E1F3D; --muted:#44536E; --line:#D5DDE8; --line2:#AEBBCD;
  --primary:#1B4F9C; --primary-dark:#143A73; --soft:#E8EDF5; --soft2:#E3EBF7; --cyan:#06b6d4; --navy:#0E1F3D;
  --ok:#1E9E5A; --ok-soft:#E1F6E9; --act-soft:#FFF6C2; --bad:#C62E2E; --bad-soft:#FDE8E8;
  --radius:16px; --shadow:0 1px 3px rgba(14,31,61,.08); --ring:0 0 0 4px rgba(27,79,156,.18);
  font-family:Nunito,system-ui,-apple-system,"Segoe UI",Roboto,Arial,sans-serif;
  color:var(--text); font-size:14px; line-height:1.45;
  display:flex; flex-direction:column; gap:10px; max-width:1800px; margin:0 auto;
}
#imp2 *{box-sizing:border-box}
#imp2 [hidden]{display:none!important}
#imp2 button{font:inherit;color:inherit}
#imp2 h1,#imp2 h2,#imp2 h3{margin:0;font-weight:800}

/* barre du haut */
#imp2 .top{display:flex;align-items:center;justify-content:space-between;gap:10px 18px;flex-wrap:wrap}
#imp2 .ttl{display:flex;align-items:center;gap:12px}
#imp2 .ttl .logo{width:40px;height:40px;flex:none}
#imp2 .ttl h1{font-size:1.55rem;letter-spacing:-.01em;line-height:1.1;color:var(--text)}
#imp2 .ttl p{margin:1px 0 0;color:var(--muted);font-size:.86rem;font-weight:600}
#imp2 .ctrls{display:flex;gap:8px;flex-wrap:wrap;align-items:center}
#imp2 .btn{border:0;border-radius:12px;padding:9px 16px;background:var(--primary);color:#fff;font-weight:800;cursor:pointer;display:inline-flex;align-items:center;gap:7px;transition:background .15s,box-shadow .15s;white-space:nowrap}
#imp2 .btn:hover{background:var(--primary-dark)}
#imp2 .btn.ghost{background:var(--card);color:var(--text);border:1px solid var(--line)}
#imp2 .btn.ghost:hover{background:var(--soft)}
#imp2 .btn.ghost.danger{color:var(--bad);border-color:#f0b4b4}
#imp2 .btn.ghost.danger:hover{background:var(--bad-soft)}
#imp2 .btn:focus-visible,#imp2 .tile:focus-visible,#imp2 .link:focus-visible{outline:none;box-shadow:var(--ring)}
#imp2 .link{background:none;border:0;padding:0;color:var(--primary);font-weight:700;cursor:pointer;text-decoration:underline;text-underline-offset:2px}
#imp2 .syschip{display:flex;align-items:center;gap:8px;background:var(--card);border:1px solid var(--line);border-radius:12px;padding:4px 10px 4px 5px;font-weight:700;font-size:.86rem}
#imp2 .glyph{width:30px;height:30px;border-radius:9px;display:grid;place-items:center;color:#fff;font-weight:900;font-size:.78rem;flex:none;letter-spacing:-.02em}

/* bande marine */
#imp2 .stage{background:radial-gradient(120% 170% at 35% 0%,#1d3d70,var(--navy) 70%);color:#EAF1F8;border-radius:20px;padding:12px 18px;display:flex;flex-direction:column;gap:10px;overflow:hidden}
#imp2 .bridge{display:grid;grid-template-columns:minmax(0,230px) minmax(0,1fr) auto minmax(0,330px);gap:14px;align-items:center}
#imp2 .end{display:flex;align-items:center;gap:10px;min-width:0}
#imp2 .end .glyph{width:46px;height:46px;border-radius:13px;font-size:1rem;position:relative;box-shadow:0 0 0 3px rgba(255,255,255,.08)}
#imp2 .end .live{position:absolute;right:-4px;top:-4px;width:13px;height:13px;border-radius:50%;background:#8ea4bb;border:2px solid var(--navy)}
#imp2 .end .live.on{background:#4ADE80;box-shadow:0 0 0 3px rgba(74,222,128,.25)}
#imp2 .lbl{font-size:.64rem;text-transform:uppercase;letter-spacing:.1em;color:#9fb3c9;font-weight:800}
#imp2 .end .nm{font-weight:800;font-size:1.02rem;line-height:1.15;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
#imp2 .end .via{font-size:.72rem;color:#9fb3c9;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
#imp2 .end .txt{min-width:0}
#imp2 .flow{position:relative;height:72px;min-width:0}
#imp2 .flow canvas{position:absolute;inset:0;width:100%;height:100%}
#imp2 .chip{position:absolute;left:50%;top:50%;transform:translate(-50%,-50%);display:flex;gap:8px;align-items:center;font-size:.8rem;font-weight:700;background:rgba(9,20,40,.82);border:1px solid #2b4a74;border-radius:99px;padding:5px 13px;white-space:nowrap;max-width:100%;overflow:hidden}
#imp2 .chip .dot{width:8px;height:8px;border-radius:50%;background:var(--chip,#4ADE80);flex:none}
#imp2 .ring{position:relative;width:72px;height:72px;flex:none}
#imp2 .ring svg{width:100%;height:100%;transform:rotate(-90deg)}
#imp2 .ring .trk{fill:none;stroke:#28466e;stroke-width:9}
#imp2 .ring .val{fill:none;stroke:var(--cyan);stroke-width:9;stroke-linecap:round;transition:stroke-dashoffset .6s}
#imp2 .ring .pct{position:absolute;inset:0;display:grid;place-items:center;font-weight:900;font-size:1.05rem}
#imp2 .stats{display:grid;grid-template-columns:1fr 1fr;gap:6px 14px;border-left:1px solid #2b4a74;padding-left:16px}
#imp2 .stats div{display:flex;flex-direction:column;min-width:0}
#imp2 .stats b{font-weight:800;font-size:1.05rem;white-space:nowrap}
#imp2 .stats span{font-size:.68rem;color:#9fb3c9;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
#imp2 .stats b.save{color:#86EFAC}
#imp2 .steps{list-style:none;margin:0;padding:10px 0 0;display:grid;grid-template-columns:repeat(7,minmax(0,1fr));border-top:1px solid #2b4a74}
#imp2 .steps li{display:flex;align-items:center;gap:8px;font-size:.8rem;font-weight:700;color:#8ea4bb;min-width:0;padding-right:8px}
#imp2 .steps li:not(:last-child)::after{content:"";flex:1;height:2px;background:#2b4a74;min-width:10px;border-radius:2px}
#imp2 .steps li.done::after{background:#4ADE80}
#imp2 .steps .b{width:23px;height:23px;border-radius:50%;display:grid;place-items:center;border:2px solid #2b4a74;font-size:.7rem;flex:none;background:var(--navy)}
#imp2 .steps .l{white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
#imp2 .steps li.run{color:#fff}
#imp2 .steps li.run .b{border-color:var(--cyan);color:var(--cyan);box-shadow:0 0 0 4px rgba(6,182,212,.2)}
#imp2 .steps li.done{color:#EAF1F8}
#imp2 .steps li.done .b{background:#4ADE80;border-color:#4ADE80;color:#0B3B22}

/* 60 parle */
#imp2 .narr{background:var(--card);border:1px solid var(--line);border-radius:var(--radius);padding:7px 12px;display:flex;gap:12px;align-items:center;min-width:0;box-shadow:var(--shadow)}
#imp2 .who60{display:flex;flex-direction:column;align-items:center;flex:none}
#imp2 .who60 small{font-size:.66rem;font-weight:900;color:var(--muted)}
#imp2 .narr .txt{display:flex;flex-direction:column;min-width:0;flex:1}
#imp2 .narr .step{font-size:.66rem;text-transform:uppercase;letter-spacing:.08em;font-weight:900;color:var(--primary)}
#imp2 .narr p{margin:0;font-size:.92rem;font-weight:600;overflow:hidden;text-overflow:ellipsis;white-space:nowrap}
#imp2 .pill{flex:none;font-size:.74rem;font-weight:800;padding:5px 11px;border-radius:99px;white-space:nowrap;background:var(--soft);color:var(--muted)}
#imp2 .pill.ok{background:var(--ok-soft);color:var(--ok)}
#imp2 .pill.bad{background:var(--bad-soft);color:var(--bad)}
#imp2 .av-inline{display:block}
#imp2 .av-blink{animation:imp2avb 4.5s infinite;transform-box:fill-box;transform-origin:center}
#imp2 .av-spin{animation:imp2avs 1.1s linear infinite;transform-box:fill-box;transform-origin:center}
@keyframes imp2avb{0%,93%,100%{transform:scaleY(1)}96%{transform:scaleY(.12)}}
@keyframes imp2avs{to{transform:rotate(360deg)}}

/* zone principale */
#imp2 .panel{min-height:470px;background:var(--card);border:1px solid var(--line);border-radius:20px;box-shadow:var(--shadow);padding:18px 20px}
#imp2 .panel h2{font-size:1.25rem;color:var(--text)}
#imp2 .panel .lead{color:var(--muted);margin:4px 0 14px;font-weight:600}
#imp2 .tiles{display:grid;grid-template-columns:repeat(4,minmax(0,1fr));gap:10px}
#imp2 .tile{display:flex;gap:12px;align-items:flex-start;text-align:left;background:var(--card);border:1.5px solid var(--line);border-radius:16px;padding:12px;cursor:pointer;transition:border-color .15s,box-shadow .15s,transform .15s}
#imp2 .tile:hover{border-color:var(--primary);box-shadow:0 6px 18px -10px rgba(27,79,156,.5);transform:translateY(-1px)}
#imp2 .tile.choisi{border-color:var(--primary);background:var(--soft2)}
#imp2 .tile .glyph{width:40px;height:40px;border-radius:12px;font-size:.92rem}
#imp2 .tile b{display:block;font-size:.98rem;line-height:1.2}
#imp2 .tile .how{display:block;font-size:.76rem;color:var(--muted);margin-top:2px;font-weight:600}
#imp2 .badge{display:inline-flex;align-items:center;gap:5px;font-size:.68rem;font-weight:800;padding:2px 8px;border-radius:99px;margin-top:6px}
#imp2 .badge.live{background:var(--ok-soft);color:var(--ok)}
#imp2 .badge.live::before{content:"";width:6px;height:6px;border-radius:50%;background:var(--ok)}
#imp2 .badge.file{background:var(--soft2);color:var(--primary)}
#imp2 .tile.inactif{cursor:not-allowed;opacity:.55;filter:grayscale(1);background:var(--soft2)}
#imp2 .tile.inactif:hover{border-color:var(--line);box-shadow:none;transform:none}
#imp2 .badge.bientot{background:var(--soft2);color:var(--muted);border:1px solid var(--line)}
/* données déjà en préparation (étapes 1 et 2) */
#imp2 .prep{display:flex;gap:14px;align-items:center;justify-content:space-between;flex-wrap:wrap;border:1px solid var(--ok);background:var(--ok-soft);border-radius:14px;padding:12px 16px;margin:0 0 14px}
#imp2 .prep b{display:block;font-weight:800}
#imp2 .prep span{font-size:.86rem;color:var(--muted);font-weight:600}
#imp2 .prep .btn{flex:none}
#imp2 .prep .prep-etat{list-style:none;margin:8px 0 0;padding:0;display:grid;gap:3px}
#imp2 .prep .prep-etat li{font-size:.86rem;font-weight:600;color:var(--text);padding-left:20px;position:relative}
#imp2 .prep .prep-etat li b{display:inline;font-weight:800}
#imp2 .prep .prep-etat li::before{position:absolute;left:0;top:0;font-weight:900}
#imp2 .prep .prep-etat li.ok::before{content:"\2713";color:var(--ok)}
#imp2 .prep .prep-etat li.warn::before{content:"!";color:#b45309;left:5px}
#imp2 .note{font-size:.76rem;color:var(--muted);margin:12px 0 0;font-weight:600}
#imp2 .suite{display:flex;gap:16px;align-items:center;border:1px solid var(--line);border-radius:16px;padding:16px;background:var(--page);margin-top:6px}
#imp2 .suite .glyph{width:52px;height:52px;border-radius:14px;font-size:1.05rem}
#imp2 .suite b{display:block;font-size:1.05rem}
#imp2 .suite span{color:var(--muted);font-weight:600;font-size:.86rem}

/* étape 2 : relier la source */
#imp2 .conn{display:grid;grid-template-columns:minmax(0,1.25fr) minmax(0,1fr);gap:22px}
#imp2 .conn ol{margin:10px 0 0;padding:0;list-style:none;counter-reset:s;display:flex;flex-direction:column;gap:10px}
#imp2 .conn ol li{counter-increment:s;display:grid;grid-template-columns:30px 1fr;gap:10px;align-items:start}
#imp2 .conn ol li::before{content:counter(s);width:28px;height:28px;border-radius:50%;background:var(--soft2);color:var(--primary);font-weight:900;display:grid;place-items:center}
#imp2 .conn ol li b{display:block}
#imp2 .conn ol li span span{color:var(--muted);font-size:.86rem;font-weight:600}
#imp2 .box{border:1px solid var(--line);border-radius:16px;padding:14px;display:flex;flex-direction:column;gap:12px;background:var(--page)}
#imp2 .field{display:flex;flex-direction:column;gap:4px}
#imp2 .field label{font-size:.72rem;font-weight:900;text-transform:uppercase;letter-spacing:.06em;color:var(--muted)}
#imp2 .field input,#imp2 .field select{border:1px solid var(--line);border-radius:10px;padding:8px 10px;background:var(--card);font:inherit;font-weight:600;color:var(--text)}
#imp2 .field input:focus,#imp2 .field select:focus{outline:none;box-shadow:var(--ring)}
#imp2 .exo-date{position:relative;display:flex;gap:6px;align-items:stretch}
#imp2 .exo-date input[type=text]{flex:1;min-width:0}
#imp2 .exo-date input.invalide{border-color:#d33}
#imp2 .exo-date input:disabled{background:#f1f4f9;color:#44536E}
#imp2 .exo-qbo{display:flex;gap:8px;align-items:flex-start;margin:8px 0 2px;font-size:.85rem;font-weight:600;color:#0E1F3D;cursor:pointer}
#imp2 .exo-qbo input{margin-top:2px}
#imp2 .carte .lienExo{color:#B4232A}
#imp2 .exo-date .exo-natif{position:absolute;left:0;bottom:0;width:1px;height:1px;padding:0;border:0;opacity:0;pointer-events:none}
#imp2 .exo-cal{display:inline-flex;align-items:center;justify-content:center;border:1px solid var(--line);border-radius:10px;background:var(--card);color:var(--text);padding:0 10px;cursor:pointer}
#imp2 .exo-cal:hover{border-color:var(--text)}
#imp2 .field small{font-size:.74rem;color:var(--muted);font-weight:600}
#imp2 .box .btn{justify-content:flex-start}
#imp2 .box .link{align-self:center}
#imp2 .btn[disabled]{opacity:.55;cursor:default}
#imp2 .vault{border:1px solid var(--line);border-radius:12px;overflow:hidden;margin:4px 0 10px}
#imp2 .vault[hidden]{display:none}
#imp2 .vault iframe{display:block;width:100%;height:620px;border:0}
#imp2 .vault-ong{padding:16px 18px;display:flex;gap:14px;align-items:flex-start;background:var(--soft)}
#imp2 .vault-ong p{margin:0 0 12px;line-height:1.5}
#imp2 .vault-ico{flex:none;width:40px;height:40px;border-radius:12px;background:var(--primary);color:#fff;display:inline-flex;align-items:center;justify-content:center}
#imp2 .vault-ico svg{width:20px;height:20px}
#imp2 .vault-choix{display:flex;flex-direction:column;gap:10px}
#imp2 .vault-opt{display:grid;grid-template-columns:300px minmax(0,1fr);gap:14px;align-items:center}
#imp2 .vault-opt .btn{width:100%;justify-content:center;white-space:normal;text-align:center}
#imp2 .vault-opt span{font-size:12.5px;line-height:1.45;color:var(--muted,#44536E)}
#imp2 .dateauto{margin:0 0 10px;font-size:.85rem;color:var(--muted)}
#imp2 .dateauto[hidden],#imp2 #i2DateBloc[hidden]{display:none}
#imp2 .safe{display:flex;gap:8px;align-items:flex-start;font-size:.8rem;color:var(--muted);font-weight:600}
#imp2 .safe svg{flex:none;color:var(--ok);margin-top:1px}
#imp2 .recap{display:grid;grid-template-columns:auto 1fr;gap:4px 14px;font-size:.88rem;margin:12px 0 0}
#imp2 .recap dt{color:var(--muted);font-weight:700}
#imp2 .recap dd{margin:0;font-weight:800}
#imp2 .pill.act{background:var(--act-soft);color:#7a5c00}
#imp2 .pill.run{background:#DDF6FA;color:#0b6b7d}

/* étape 3 : le tableau des imports */
#imp2 .panel.board{background:transparent;border:0;box-shadow:none;padding:0;min-height:0}
#imp2 .cartes{display:grid;grid-template-columns:repeat(4,minmax(0,1fr));gap:10px}
#imp2 .carte{background:var(--card);border:1px solid var(--line);border-radius:var(--radius);box-shadow:var(--shadow);padding:12px 12px 0;display:flex;flex-direction:column;min-height:300px;overflow:hidden}
#imp2 .carte.suivante{border-color:#7c6ad8;box-shadow:0 0 0 2px rgba(124,106,216,.22)}
#imp2 .carte .hd{display:flex;align-items:center;gap:8px}
#imp2 .carte .ico{width:28px;height:28px;border-radius:8px;display:grid;place-items:center;background:var(--soft2);color:var(--primary);flex:none}
#imp2 .carte .no{font-weight:800;font-size:.82rem;color:var(--muted)}
#imp2 .carte .rond{margin-left:auto;width:22px;height:22px;border-radius:50%;border:2px solid var(--primary);display:grid;place-items:center;font-size:.72rem;font-weight:900;flex:none}
#imp2 .carte .rond.fait{background:var(--ok);border-color:var(--ok);color:#fff}
#imp2 .carte .rond.decider{background:#6d5bd0;border-color:#6d5bd0;color:#fff}
#imp2 .carte h3{font-size:1rem;margin:8px 0 1px}
#imp2 .carte .src{font-size:.76rem;color:var(--muted);font-weight:600}
#imp2 .carte ul{list-style:none;margin:8px 0 0;padding:0;display:flex;flex-direction:column;gap:3px}
#imp2 .carte li{display:flex;gap:6px;align-items:flex-start;font-size:.76rem;font-weight:600;line-height:1.3}
#imp2 .carte li::before{content:"";flex:none;width:12px;height:12px;border-radius:50%;margin-top:1px;border:1.5px solid var(--line2)}
#imp2 .carte li.ok::before{background:var(--ok) url("data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 12 12'%3E%3Cpath d='M3 6.2l2 2 4-4.4' fill='none' stroke='%23fff' stroke-width='1.8' stroke-linecap='round'/%3E%3C/svg%3E") center/100% no-repeat;border-color:var(--ok)}
#imp2 .carte li.mid::before{background:#E9A800;border-color:#E9A800}
#imp2 .carte li.todo{color:var(--muted)}
#imp2 .carte .sp{flex:1;min-height:10px}
#imp2 .carte .aideC{display:inline-flex;align-items:center;gap:6px;min-width:0;padding:4px 9px;text-align:left;line-height:1.2;border:1px solid #c9bff3;border-radius:9px;background:#F4F1FD;color:#5340b8;font:inherit;font-size:.76rem;font-weight:800;cursor:pointer}
#imp2 .carte .aideC:hover{background:#ECE8FB}
#imp2 .carte .aideC:focus-visible{outline:2px solid #6d5bd0;outline-offset:1px}
#imp2 .carte .aideC i{flex:none;width:16px;height:16px;border-radius:50%;background:#6d5bd0;color:#fff;display:grid;place-items:center;font-style:normal;font-size:.68rem}
#imp2 .carte .puces{display:flex;flex-wrap:wrap;gap:4px;margin-bottom:8px}
#imp2 .carte .puces span{font-size:.68rem;font-weight:800;padding:2px 7px;border-radius:7px;background:var(--soft);color:var(--muted)}
#imp2 .carte .puces .ok{background:var(--ok-soft);color:var(--ok)}
#imp2 .carte .puces .act{background:var(--act-soft);color:#7a5c00}
#imp2 .carte .puces .bad{background:var(--bad-soft);color:var(--bad)}
#imp2 .carte .puces .dec{background:#ECE8FB;color:#5340b8}
/* T541 : lien « Voir les N documents non comptabilisés » de la carte 4 et sa fenêtre */
#imp2 .carte .lienNC{align-self:flex-start;margin:0 0 8px;padding:0;border:0;background:none;color:#1B4F9C;font:inherit;font-size:.76rem;font-weight:800;text-decoration:underline;cursor:pointer}
#imp2 .fenCtl.aide.nc .fen{width:min(1100px,100%)}
#imp2 .carte .lienDon{align-self:flex-start;margin:0 0 8px;padding:0;border:0;background:none;color:#1B4F9C;font:inherit;font-size:.76rem;font-weight:800;text-decoration:underline;cursor:pointer}
#imp2 .carte .lienEcr{align-self:flex-start;margin:0 0 8px;color:#1B4F9C;font-size:.76rem;font-weight:800;text-decoration:underline}
#imp2 .fenCtl.don .lienCat{color:#1B4F9C;font-weight:700;text-decoration:underline}
#imp2 .fenCtl.aide.don.attente .fen{width:min(380px,100%)}
#imp2 .donAttente{display:flex;flex-direction:column;align-items:center;gap:10px;padding:30px 22px;text-align:center}
#imp2 .donAttente .rond{width:40px;height:40px;border-radius:50%;border:4px solid #DCE6F5;border-top-color:#1B4F9C;animation:imp2comptaTourne .8s linear infinite}
#imp2 .donAttente small{color:var(--muted)}
#imp2 .fenCtl.aide.don .fen{width:min(1200px,100%)}
#imp2 .fenCtl .donRes{display:flex;flex-wrap:wrap;gap:6px;margin:0 0 10px}
#imp2 .fenCtl .donRes span,#imp2 .fenCtl .ncTab .et{display:inline-block;font-size:.74rem;font-weight:800;border-radius:8px;padding:2px 8px;background:#EEF1F6;color:#4A5873;white-space:nowrap}
#imp2 .fenCtl .donRes span.ok,#imp2 .fenCtl .ncTab .et.ok{background:var(--ok-soft,#E6F6EC);color:var(--ok,#1E7B45)}
#imp2 .fenCtl .donRes span.act,#imp2 .fenCtl .ncTab .et.act{background:var(--act-soft,#FFF4D6);color:#7a5c00}
#imp2 .fenCtl .donRes span.bad,#imp2 .fenCtl .ncTab .et.bad{background:var(--bad-soft,#FDECEC);color:var(--bad,#B42318)}
#imp2 .fenCtl .donFiltre{margin:0 0 10px;width:min(360px,100%);padding:7px 10px;border:1px solid var(--line);border-radius:10px;font:inherit;font-size:.85rem}
#imp2 .fenCtl.don .ncTab td:nth-child(5){min-width:0}
#imp2 .fenCtl .ncTab{width:100%;border-collapse:collapse;font-size:.82rem}
#imp2 .fenCtl .ncTab td:nth-child(5){min-width:340px}
#imp2 .fenCtl .ncTab th{position:sticky;top:0;background:#F4F7FB;color:#1B4F9C;text-align:left;padding:7px 9px;border-bottom:1px solid var(--line);font-weight:800}
#imp2 .fenCtl .ncTab td{padding:8px 9px;border-bottom:1px solid var(--line);vertical-align:top}
#imp2 .fenCtl .ncTab td.m{text-align:right;white-space:nowrap}
#imp2 .fenCtl .ncTab th,#imp2 .fenCtl .ncTab td:nth-child(1),#imp2 .fenCtl .ncTab td:nth-child(3){white-space:nowrap}
#imp2 .fenCtl .ncTab td:nth-child(2){min-width:110px}
#imp2 .fenCtl .ncTab .g{display:block;color:var(--muted);font-size:.74rem}
#imp2 .fenCtl .ncTab .f{margin-top:3px;color:#24324D}
#imp2 .fenCtl .ncTab a{color:#1B4F9C;font-weight:700}
#imp2 .carte .pied{display:flex;align-items:center;justify-content:space-between;gap:8px;margin-bottom:10px}
#imp2 .carte .compte b{font-size:1.25rem;font-weight:900}
#imp2 .carte .compte span{font-size:.76rem;color:var(--muted);font-weight:600;margin-left:4px}
#imp2 .carte .pied.haut{margin-bottom:8px;justify-content:flex-end}
#imp2 .carte .chiffres{display:grid;grid-template-columns:repeat(3,minmax(0,1fr));gap:6px;margin-bottom:10px}
#imp2 .carte .chiffres div{border:1px solid var(--line);border-radius:10px;padding:5px 8px;display:flex;flex-direction:column;min-width:0}
#imp2 .carte .chiffres b{font-size:1.15rem;font-weight:900;line-height:1.1}
#imp2 .carte .chiffres span{font-size:.68rem;color:var(--muted);font-weight:700;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
#imp2 .carte .chiffres .ok b{color:var(--ok)}
#imp2 .carte .chiffres .dec{border-color:#c9bff3;background:#F4F1FD}
#imp2 .carte .chiffres .dec b{color:#5340b8}
#imp2 .carte .btn{padding:6px 11px;font-size:.8rem;border-radius:9px;background:var(--ok)}
#imp2 .carte .btn:hover{background:#17804a}
#imp2 .carte .btn.dec{background:#6d5bd0}
#imp2 .carte .btn.dec:hover{background:#5340b8}
#imp2 .carte .btn[disabled]{background:#9fd3b6}
/* étape 7 : le contrôle de la reprise */
#imp2 .ctl{margin-top:14px;background:var(--card);border:1px solid var(--line);border-radius:var(--radius);box-shadow:var(--shadow);padding:16px 18px}
#imp2 .ctl.tout-ok{border-color:var(--ok)}
#imp2 .ctl-hd{display:flex;align-items:flex-start;justify-content:space-between;gap:12px}
#imp2 .ctl-hd h3{margin:0;font-size:1.1rem}
#imp2 .ctl .sub{margin:2px 0 0;color:var(--muted);font-size:.85rem}
#imp2 .ctl-verdict{margin:12px 0 8px;font-weight:800}
#imp2 .ctl.tout-ok .ctl-verdict{color:var(--ok)}
#imp2 .ctl-liste{list-style:none;margin:0;padding:0;display:grid;grid-template-columns:repeat(2,minmax(0,1fr));gap:8px}
#imp2 .ctl-liste li{display:flex;gap:10px;border:1px solid var(--line);border-radius:12px;padding:10px 12px;background:var(--card)}
#imp2 .ctl-liste li p{margin:3px 0 0;font-size:.84rem;line-height:1.45;color:var(--text)}
#imp2 .ctl-ico{flex:none;width:24px;height:24px;border-radius:50%;display:grid;place-items:center;font-weight:900;font-size:.8rem;color:#fff;background:var(--muted)}
#imp2 .ctl-liste li.ok .ctl-ico{background:var(--ok)}
#imp2 .ctl-liste li.ecart{border-color:#f0b4b4;background:var(--bad-soft)}
#imp2 .ctl-liste li.ecart .ctl-ico{background:var(--bad)}
#imp2 .ctl-liste li.attention{border-color:#f2d26b;background:var(--act-soft)}
#imp2 .ctl-liste li.attention .ctl-ico{background:#c99a00}
#imp2 .ctl-liste li.vide{opacity:.75}
#imp2 .ctl-etat{font-size:.72rem;font-weight:800;color:var(--muted);text-transform:uppercase;letter-spacing:.03em;margin-left:4px}
#imp2 .ctl-liste li.clic{cursor:pointer;transition:box-shadow .15s,transform .15s}
#imp2 .ctl-liste li.clic:hover,#imp2 .ctl-liste li.clic:focus-visible{box-shadow:var(--ring);outline:0;transform:translateY(-1px)}
#imp2 .ctl-voir{display:inline-block;margin-top:5px;font-size:.8rem;font-weight:800;color:var(--primary)}
#imp2 .fenCtl{position:fixed;inset:0;background:rgba(14,31,61,.45);display:flex;align-items:center;justify-content:center;padding:16px;z-index:2200;animation:imp2lecFinVoile .2s ease}
#imp2 .fenCtl .fen{width:min(980px,100%);max-height:calc(100vh - 32px);display:flex;flex-direction:column;background:#fff;border-radius:22px;overflow:hidden;box-shadow:0 30px 80px rgba(14,31,61,.5);animation:imp2lecFinCarte .3s cubic-bezier(.2,.9,.3,1.2)}
#imp2 .fenCtl .tete{flex-shrink:0;display:flex;align-items:center;gap:14px;padding:18px 22px;background:linear-gradient(135deg,var(--soft2) 0%,#fff 70%);border-bottom:1px solid var(--line)}
#imp2 .fenCtl .tete .ico{width:44px;height:44px;border-radius:13px;background:var(--primary);color:#fff;display:flex;align-items:center;justify-content:center;font-size:22px;font-weight:900;flex-shrink:0}
#imp2 .fenCtl.ecart .tete{background:linear-gradient(135deg,var(--bad-soft) 0%,#fff 70%);border-bottom-color:#f0b4b4}
#imp2 .fenCtl.ecart .tete .ico{background:var(--bad)}
#imp2 .fenCtl .tete h2{margin:0;font-size:19px;font-weight:800;color:var(--text)}
#imp2 .fenCtl .tete p{margin:2px 0 0;font-size:12.5px;color:var(--muted)}
#imp2 .fenCtl .tete .x{margin-left:auto;align-self:flex-start;width:34px;height:34px;border-radius:50%;border:1px solid var(--line);background:#fff;color:var(--muted);font-size:18px;cursor:pointer;flex-shrink:0}
#imp2 .fenCtl .corps{flex:1;min-height:0;overflow:auto;padding:12px 22px 16px}
#imp2 .fenCtl .pied{flex-shrink:0;display:flex;justify-content:space-between;align-items:center;gap:10px;padding:12px 22px;border-top:1px solid var(--line)}
#imp2 .fenCtl .pied .gauche{display:flex;gap:10px;align-items:center}
#imp2 .fenCtl.large .fen{width:min(1280px,100%)}
#imp2 .fenCtl.aide .fen{width:min(680px,100%)}
#imp2 .fenCtl.aide .corps{padding:18px 22px;font-size:14px;line-height:1.55;color:var(--text);overflow-wrap:anywhere}
#imp2 .fenCtl.aide h3{margin:0 0 6px;font-size:14.5px;font-weight:800;color:var(--text)}
#imp2 .fenCtl.aide .reste{background:#F4F1FD;border:1px solid #c9bff3;border-radius:12px;padding:12px 14px;margin-bottom:18px}
#imp2 .fenCtl.aide .reste p{margin:6px 0 0}
#imp2 .fenCtl.aide .ex{background:#FFFBEA;border:1px solid #F2C94C;border-radius:12px;padding:12px 14px;margin-bottom:18px}
#imp2 .fenCtl.aide .ex p{margin:5px 0 0}
#imp2 .fenCtl.aide .ex .cas+.cas{margin-top:12px;padding-top:10px;border-top:1px solid #F2DFA0}
#imp2 .fenCtl.aide .ex .doc{display:flex;flex-wrap:wrap;gap:4px 10px;align-items:center;justify-content:space-between}
#imp2 .fenCtl.aide .ex .doc span{font-size:12px;font-weight:800;color:#7a5c00;background:var(--act-soft);border-radius:7px;padding:2px 8px}
#imp2 .fenCtl.aide .ex .det{margin-top:1px;font-size:12.5px;color:var(--muted)}
#imp2 .fenCtl.aide .ex a{color:var(--primary);font-weight:800}
#imp2 .fenCtl.aide .pt{margin:0 0 14px}
#imp2 .fenCtl.aide .pt p{margin:0}
#imp2 .fenCtl.aide .pied{justify-content:flex-end}
#imp2 .fenCtl .ctl-verdict{margin:6px 0 12px}
#imp2 .fenCtl .ctl-verdict.ok{color:var(--ok)}
#imp2 .ctl-charge{margin:18px 0;color:var(--muted)}
#imp2 .ctl-appr{margin:4px 0 10px;padding:8px 12px;border-radius:10px;background:var(--ok-soft);color:#14663b;font-weight:800;border:1px solid #b5e5c7}
#imp2 .ctl-filtre{display:flex;align-items:center;gap:6px;font-weight:700;font-size:.85rem;cursor:pointer}
#imp2 .ctl-tab tr.grp-suite td{border-top-style:dashed}
#imp2 .ctl-tab tr.avec-ecart td{background:#fff7f7}
#imp2 .fenCtl .ctl-tab th{top:-12px}
#imp2 .ctl-mt{display:inline-flex;align-items:center;gap:6px;cursor:pointer}
#imp2 .ctl-mt input{margin:0;accent-color:var(--primary);cursor:pointer}
#imp2 .ctl-tab tfoot th{position:sticky;bottom:-16px;background:var(--soft);border-top:2px solid var(--line2);padding:7px 8px;font-weight:800;text-align:left}
#imp2 .ctl-tab tfoot th.n{text-align:right;white-space:nowrap;padding-right:27px}
#imp2 .ctl-tab tfoot th.e{color:var(--bad)}
#imp2 .ctl-tab{margin:0}
#imp2 .lienSrc{display:block;margin-top:3px;padding:0;border:0;background:none;color:#1B4F9C;font:inherit;font-size:.74rem;font-weight:800;text-decoration:underline;cursor:pointer}
#imp2 .ps-champs{display:grid;grid-template-columns:repeat(auto-fill,minmax(220px,1fr));gap:8px 18px;margin:0 0 14px}
#imp2 .ps-champs dt{font-size:.72rem;color:var(--muted,#5B6B85);font-weight:700}
#imp2 .ps-champs dd{margin:0;font-weight:800;word-break:break-word}
#imp2 .ps-h{margin:6px 0;font-size:.92rem}
#imp2 .ps-brut{margin-top:14px}
#imp2 .ps-brut summary{cursor:pointer;font-weight:800;color:#1B4F9C}
#imp2 .ps-brut pre{max-height:340px;overflow:auto;background:#0E1F3D;color:#E6EDF7;padding:10px 12px;border-radius:8px;font-size:.74rem;white-space:pre-wrap}
#imp2 .ctl-lienMt{padding:0;border:0;background:none;color:#1B4F9C;font:inherit;font-weight:800;text-decoration:underline;cursor:pointer}
#imp2 .ctl-tab tbody.pd-som th{background:var(--soft);text-align:left;padding:6px 8px;font-weight:800;position:static}
#imp2 .ctl-tab tbody.pd-som th.n{text-align:right;white-space:nowrap}
#imp2 .ctl-tab tbody.pd-som tr.e th{color:var(--bad)}
#imp2 .qbo-cols{display:grid;grid-template-columns:1fr 1fr;gap:20px;align-items:start}
#imp2 .qbo-cols h3{margin:0 0 6px;font-size:.95rem}
#imp2 .qbo-cols td.n{text-align:right;white-space:nowrap}
#imp2 .qbo-cols tr.tot td{font-weight:800}
#imp2 .qbo-cols tr.niv0 td{border-top:2px solid var(--line2);background:var(--soft)}
#imp2 .ctl-tab table{width:100%;border-collapse:collapse;font-size:.82rem}
#imp2 .ctl-tab th{position:sticky;top:0;background:var(--soft);text-align:left;padding:6px 8px;font-weight:800}
#imp2 .ctl-tab td{padding:5px 8px;border-top:1px solid var(--line)}
#imp2 .ctl-tab .n{text-align:right;white-space:nowrap}
#imp2 .ctl-tab td.e{font-weight:800;color:var(--bad)}
#imp2 .ctl-tab tr.normal td{color:var(--muted)}
#imp2 .ctl-tag{font-size:.7rem;font-weight:800;background:var(--bad-soft);color:var(--bad);border-radius:999px;padding:1px 7px}
#imp2 .ctl-note{margin:8px 0 0;font-size:.78rem;color:var(--muted)}
#imp2 .carte .barre3{height:5px;margin:0 -12px;background:var(--soft)}
#imp2 .carte .barre3 i{display:block;height:100%;background:var(--primary);transition:width .5s}
#imp2 .carte.fait .barre3 i{background:var(--ok)}
#imp2 .carte.vide{opacity:.7}
#imp2 .t3date{margin:0 0 10px;font-size:.88rem;color:var(--muted)}
#imp2 .t3date b{color:var(--ink,#0E1F3D);font-weight:800}
#imp2 .t3note{display:flex;justify-content:space-between;align-items:center;gap:10px;flex-wrap:wrap;margin-top:8px}
#imp2 .fen3{position:fixed;inset:0;background:rgba(14,31,61,.45);display:flex;align-items:center;justify-content:center;z-index:2000;padding:16px}
#imp2 .fen3 .boite{background:#fff;border-radius:18px;width:min(960px,100%);height:min(1000px,100%);display:flex;flex-direction:column;overflow:hidden;box-shadow:0 20px 60px rgba(14,31,61,.35);position:relative}
#imp2 .fen3 .barre{display:flex;justify-content:space-between;align-items:center;gap:10px;padding:8px 10px;border-bottom:1px solid var(--line);cursor:move;user-select:none;touch-action:none}
#imp2 .fen3 .barre .poignee{font-size:12.5px;color:var(--ink-2,#44536E);display:flex;align-items:center;gap:6px}
#imp2 .fen3.glisse iframe{pointer-events:none}
#imp2 .fen3 iframe{flex:1;border:0;width:100%}

/* fenêtre de lecture (version B) : anneau, fil des étapes, projecteur sur la
   ressource en cours, grille de toutes les ressources, compteurs en direct */
/* Popup « 60 comptabilise vos données » : après le plan comptable, pendant que le tableau se relit (création + comptabilisation). */
#imp2 .fenCompta{position:fixed;inset:0;background:rgba(14,31,61,.55);backdrop-filter:blur(2px);display:flex;align-items:center;justify-content:center;padding:16px;z-index:2000;cursor:progress}
#imp2 .fenCompta .fen{width:min(460px,100%);background:#fff;border-radius:22px;overflow:hidden;box-shadow:0 30px 80px rgba(14,31,61,.45);text-align:center}
#imp2 .fenCompta .tete{background:radial-gradient(120% 140% at 0% 0%,#24589f 0%,var(--navy) 60%);color:#fff;padding:26px 24px 20px}
#imp2 .fenCompta .roue{width:58px;height:58px;margin:0 auto 14px;border-radius:50%;border:5px solid rgba(255,255,255,.25);border-top-color:#FACC15;animation:imp2comptaTourne 1s linear infinite}
#imp2 .fenCompta h2{margin:0;font-size:19px;font-weight:800}
#imp2 .fenCompta .corps{padding:18px 24px 20px;font-size:13.5px;color:#44536E;line-height:1.6}
#imp2 .fenCompta .corps b{display:block;margin-top:10px;color:#0E1F3D;font-size:12.5px}
#imp2 .fenCompta .temps{margin-top:4px;font-size:12px;color:#64748b;font-variant-numeric:tabular-nums}
@keyframes imp2comptaTourne{to{transform:rotate(360deg)}}
/* Popup de fin de lecture : par-dessus la fenêtre de lecture, le bilan (enregistrements lus, temps écoulé, ressources). */
#imp2 .fenLec .lecFin{position:absolute;inset:0;background:rgba(14,31,61,.45);display:flex;align-items:center;justify-content:center;padding:16px;z-index:5;animation:imp2lecFinVoile .25s ease}
#imp2 .fenLec .lecFin .carteFin{width:min(440px,100%);background:#fff;border-radius:22px;padding:26px 26px 22px;text-align:center;box-shadow:0 30px 80px rgba(14,31,61,.45);animation:imp2lecFinCarte .35s cubic-bezier(.2,.9,.3,1.2)}
#imp2 .fenLec .lecFin .coche{width:66px;height:66px;margin:0 auto 12px;border-radius:50%;background:#dcfce7;color:#16a34a;display:flex;align-items:center;justify-content:center;font-size:34px;font-weight:900}
#imp2 .fenLec .lecFin.ko .coche{background:#fef3c7;color:#d97706}
#imp2 .fenOu{position:fixed;inset:0;z-index:9000;background:rgba(14,31,61,.35);display:flex;align-items:center;justify-content:center;padding:16px;animation:imp2lecFinVoile .25s ease;cursor:pointer}
#imp2 .fenOu.part{opacity:0;transition:opacity .35s ease}
#imp2 .fenOu .carteOu{width:min(460px,100%);background:#fff;border-radius:22px;padding:22px 24px 0;box-shadow:0 30px 80px rgba(14,31,61,.45);overflow:hidden;animation:imp2lecFinCarte .35s cubic-bezier(.2,.9,.3,1.2);cursor:default}
#imp2 .fenOu .teteOu{position:relative;display:flex;align-items:center;gap:12px;margin:-22px -24px 12px;padding:18px 24px 10px;cursor:move;user-select:none;touch-action:none}
#imp2 .fenOu .teteOu .poigneeOu{position:absolute;top:8px;right:14px;font-size:16px;color:#c4b5fd;line-height:1}
#imp2 .fenOu .teteOu:hover .poigneeOu{color:#7c3aed}
#imp2 .fenOu.glisse{cursor:move}
#imp2 .fenOu .teteOu .av{flex:none}
#imp2 .fenOu .teteOu small{display:block;font-size:11px;font-weight:800;letter-spacing:.06em;text-transform:uppercase;color:#7c3aed}
#imp2 .fenOu .teteOu h3{margin:2px 0 0;font-size:18px;font-weight:800;color:#0E1F3D}
#imp2 .fenOu ol{list-style:none;margin:0 0 12px;padding:0;display:grid;gap:4px}
#imp2 .fenOu li{display:flex;align-items:center;gap:10px;font-size:13px;color:#94a3b8;padding:5px 8px;border-radius:10px}
#imp2 .fenOu li .b{width:22px;height:22px;flex:none;border-radius:50%;display:flex;align-items:center;justify-content:center;font-size:11px;font-weight:800;background:#f1f5f9;color:#94a3b8}
#imp2 .fenOu li.fait{color:#334155}
#imp2 .fenOu li.fait .b{background:#dcfce7;color:#16a34a}
#imp2 .fenOu li.ici{background:#f5f3ff;color:#0E1F3D;font-weight:800;box-shadow:inset 0 0 0 1.5px #c4b5fd}
#imp2 .fenOu li.ici .b{background:#7c3aed;color:#fff}
#imp2 .fenOu li.ici em{margin-left:auto;font-style:normal;font-size:11px;font-weight:800;color:#7c3aed}
#imp2 .fenOu .etatOu{font-size:13px;color:#334155;line-height:1.5;margin:0 0 6px}
#imp2 .fenOu .etatOu b{color:#0E1F3D}
#imp2 .fenOu .suiteOu{font-size:13px;font-weight:700;color:#7c3aed;margin:0 0 4px}
#imp2 .fenOu .piedOu{display:flex;justify-content:flex-end;gap:10px;margin:14px -24px 0;padding:14px 24px;border-top:1px solid #ede9fe;background:#faf9ff}
#imp2 .fenOu .piedOu .decider{background:#7c3aed}
#imp2 .fenOu .piedOu .decider:hover{background:#6d28d9}
#imp2 .fenPret{position:fixed;inset:0;z-index:9000;background:rgba(14,31,61,.45);display:flex;align-items:center;justify-content:center;padding:16px;animation:imp2lecFinVoile .25s ease}
#imp2 .fenPret .cartePret{width:min(460px,100%);background:#fff;border-radius:22px;padding:0 26px 22px;text-align:center;box-shadow:0 30px 80px rgba(14,31,61,.45);animation:imp2lecFinCarte .35s cubic-bezier(.2,.9,.3,1.2)}
#imp2 .fenPret .tetePret{position:relative;margin:0 -26px;padding:24px 26px 4px;cursor:move;user-select:none;touch-action:none}
#imp2 .fenPret .tetePret .poigneePret{position:absolute;top:10px;right:14px;font-size:16px;color:#bbf7d0;line-height:1}
#imp2 .fenPret .tetePret:hover .poigneePret{color:#16a34a}
#imp2 .fenPret .coche{width:72px;height:72px;margin:0 auto 12px;border-radius:50%;background:#dcfce7;color:#16a34a;display:flex;align-items:center;justify-content:center;font-size:38px;font-weight:900;box-shadow:0 0 0 8px #f0fdf4}
#imp2 .fenPret h3{margin:0 0 8px;font-size:21px;font-weight:800;color:#0E1F3D}
#imp2 .fenPret p{margin:0 0 14px;font-size:14px;line-height:1.55;color:#334155}
#imp2 .fenPret .chiffresPret{display:flex;justify-content:center;gap:10px;margin:0 0 18px}
#imp2 .fenPret .chiffresPret div{flex:1;background:#f0fdf4;border-radius:14px;padding:10px 8px}
#imp2 .fenPret .chiffresPret b{display:block;font-size:20px;font-weight:900;color:#16a34a}
#imp2 .fenPret .chiffresPret span{font-size:12px;color:#44536E}
#imp2 .fenPret .commencons{width:100%;justify-content:center;padding:13px 16px;font-size:16px;background:#16a34a}
#imp2 .fenPret .commencons:hover{background:#15803d}
#imp2 .fenLec .lecFin h3{margin:0 0 6px;font-size:19px;font-weight:800;color:#0E1F3D}
#imp2 .fenLec .lecFin p{margin:0 0 16px;font-size:13px;color:#44536E;line-height:1.55}
#imp2 .fenLec .lecFin .chiffresFin{display:grid;grid-template-columns:repeat(3,1fr);gap:8px;margin-bottom:18px}
#imp2 .fenLec .lecFin .chiffresFin div{background:#f1f5f9;border-radius:12px;padding:10px 6px}
#imp2 .fenLec .lecFin .chiffresFin b{display:block;font-size:20px;font-weight:800;color:#0E1F3D;font-variant-numeric:tabular-nums}
#imp2 .fenLec .lecFin .chiffresFin span{font-size:11.5px;color:#44536E}
#imp2 .fenLec .lecFin .boutons{display:flex;gap:10px;justify-content:center;flex-wrap:wrap}
#imp2 .fenLec .lecFin .suite{display:flex;gap:12px;align-items:flex-start;text-align:left;background:#E8EDF5;border:1px solid #c7d4e8;border-radius:14px;padding:12px 14px;margin:0 0 16px}
#imp2 .fenLec .lecFin .suite .num{flex-shrink:0;width:30px;height:30px;border-radius:50%;background:#1B4F9C;color:#fff;display:flex;align-items:center;justify-content:center;font-weight:900}
#imp2 .fenLec .lecFin .suite b{display:block;font-size:14px;color:#0E1F3D;margin-bottom:2px}
#imp2 .fenLec .lecFin .suite span{font-size:12.5px;color:#44536E;line-height:1.5}
#imp2 .fenLec .lecFin .lien{background:none;border:0;color:#1B4F9C;font-weight:700;cursor:pointer;font-size:12.5px;margin-top:10px;text-decoration:underline}
#imp2 .fenLec .lecFin .carteFin{width:min(560px,100%)}
@keyframes imp2lecFinVoile{from{opacity:0}}
@keyframes imp2lecFinCarte{from{opacity:0;transform:scale(.9) translateY(10px)}}
/* Confirmation « L'import remplace toute la comptabilité » : source → compagnie, puis Effacé / Remplacé / Conservé. */
#imp2 .fenEf{position:fixed;inset:0;background:rgba(14,31,61,.55);backdrop-filter:blur(2px);display:flex;align-items:center;justify-content:center;padding:16px;z-index:2100;animation:imp2lecFinVoile .2s ease}
#imp2 .fenEf .fen{width:min(760px,100%);max-height:calc(100vh - 32px);overflow:hidden;display:flex;flex-direction:column;background:#fff;border-radius:22px;box-shadow:0 30px 80px rgba(14,31,61,.45);animation:imp2lecFinCarte .3s cubic-bezier(.2,.9,.3,1.2)}
#imp2 .fenEf .tete{position:relative;padding:24px 26px 20px;background:linear-gradient(135deg,#fff5f5 0%,#fff 60%);border-bottom:1px solid #f3d4d4}
#imp2 .fenEf .tete .alerte{width:48px;height:48px;border-radius:14px;background:#C62E2E;color:#fff;display:flex;align-items:center;justify-content:center;font-size:24px;font-weight:900;box-shadow:0 8px 20px rgba(198,46,46,.3);margin-bottom:12px}
#imp2 .fenEf h2{margin:0 0 4px;font-size:21px;font-weight:800;color:#0E1F3D}
#imp2 .fenEf .tete p{margin:0;font-size:13.5px;color:#44536E;line-height:1.5}
#imp2 .fenEf .flux{display:flex;align-items:center;justify-content:center;gap:14px;margin:18px 0 0}
#imp2 .fenEf .bout{display:flex;align-items:center;gap:10px;background:#fff;border:1px solid #D5DDE8;border-radius:14px;padding:9px 14px;min-width:0;box-shadow:0 1px 3px rgba(14,31,61,.06)}
#imp2 .fenEf .bout .g{width:32px;height:32px;border-radius:9px;color:#fff;font-weight:900;font-size:13px;display:flex;align-items:center;justify-content:center;flex-shrink:0;text-transform:uppercase}
#imp2 .fenEf .bout b{display:block;font-size:13.5px;color:#0E1F3D;white-space:nowrap;overflow:hidden;text-overflow:ellipsis;max-width:220px}
#imp2 .fenEf .bout small{font-size:11px;color:#44536E;text-transform:uppercase;letter-spacing:.05em;font-weight:800}
#imp2 .fenEf .fleche{font-size:22px;color:#C62E2E;font-weight:900;animation:imp2efFleche 1.4s ease-in-out infinite}
@keyframes imp2efFleche{50%{transform:translateX(5px)}}
#imp2 .fenEf .admin{display:flex;gap:12px;align-items:flex-start;margin:18px 26px 0;padding:14px 16px;border-radius:14px;background:#EAF3FF;border:1px solid #b9d6fb;border-left:5px solid #2F6FD6}
#imp2 .fenEf .admin .ic{flex-shrink:0;width:32px;height:32px;border-radius:10px;background:#2F6FD6;color:#fff;display:flex;align-items:center;justify-content:center}
#imp2 .fenEf .admin b{display:block;font-size:13.5px;color:#0B3F80;margin-bottom:3px}
#imp2 .fenEf .admin p{margin:0;font-size:12.5px;line-height:1.5;color:#0E1F3D}
#imp2 .fenEf .cols{display:grid;grid-template-columns:repeat(3,1fr);gap:12px;padding:20px 26px 4px}
#imp2 .fenEf .col{border-radius:16px;padding:14px 14px 12px;border:1px solid}
#imp2 .fenEf .col h3{display:flex;align-items:center;gap:8px;margin:0 0 10px;font-size:13px;font-weight:900;text-transform:uppercase;letter-spacing:.05em}
#imp2 .fenEf .col h3 i{font-style:normal;width:22px;height:22px;border-radius:50%;display:flex;align-items:center;justify-content:center;color:#fff;font-size:12px}
#imp2 .fenEf .col ul{list-style:none;margin:0;padding:0;display:flex;flex-direction:column;gap:6px}
#imp2 .fenEf .col li{font-size:12.5px;line-height:1.35;color:#0E1F3D;display:flex;gap:7px}
#imp2 .fenEf .col li:before{content:'';flex-shrink:0;width:6px;height:6px;border-radius:50%;margin-top:6px;background:currentColor;opacity:.55}
#imp2 .fenEf .col.efface{background:#FDE8E8;border-color:#f5c2c2;color:#C62E2E}
#imp2 .fenEf .col.efface h3 i{background:#C62E2E}
#imp2 .fenEf .col.remplace{background:#FFF6C2;border-color:#f3e08a;color:#92600a}
#imp2 .fenEf .col.remplace h3 i{background:#d97706}
#imp2 .fenEf .col.garde{background:#E1F6E9;border-color:#b5e5c7;color:#1E9E5A}
#imp2 .fenEf .col.garde h3 i{background:#1E9E5A}
#imp2 .fenEf .col li{color:#0E1F3D}
#imp2 .fenEf .col .sous{margin:10px 0 0;padding-top:8px;border-top:1px dashed #b5e5c7;font-size:11.5px;line-height:1.45;color:#44536E;font-style:italic}
/* Le contenu défile ; le pied (case « Je comprends » et boutons) reste toujours visible. */
#imp2 .fenEf .defile{flex:1;min-height:0;overflow:auto;padding-bottom:16px}
#imp2 .fenEf .bas{flex-shrink:0;padding:14px 26px 18px;border-top:1px solid #D5DDE8;background:#fff;box-shadow:0 -8px 20px rgba(14,31,61,.06)}
#imp2 .fenEf .bas .note{margin:8px 0 0}
#imp2 .fenEf .actions{margin-top:12px}
/* Aide « Conservé » : bouton dans la colonne verte, panneau détaillé sous les colonnes. */
/* « En savoir plus » en évidence : bouton vert plein, sur toute la largeur de la colonne. */
#imp2 .fenEf .col .plus{margin:0 0 12px;width:100%;display:flex;align-items:center;justify-content:center;gap:8px;background:#1E9E5A;border:0;color:#fff;border-radius:12px;padding:10px 12px;font-size:13.5px;font-weight:800;cursor:pointer;font-family:inherit;box-shadow:0 6px 16px rgba(30,158,90,.32);animation:imp2cfAppel 2.4s ease-in-out 3}
#imp2 .fenEf .col .plus:hover{background:#178049;transform:translateY(-1px)}
#imp2 .fenEf .col .plus .i{width:22px;height:22px;border-radius:50%;background:#fff;color:#1E9E5A;display:flex;align-items:center;justify-content:center;font-weight:900;font-size:13px;font-style:normal}
@keyframes imp2cfAppel{50%{box-shadow:0 6px 16px rgba(30,158,90,.32),0 0 0 6px rgba(30,158,90,.18)}}
/* Popup « Ce qui est conservé, en détail » : en-tête, corps qui défile, pied fixe. */
#imp2 .fenCf{position:fixed;inset:0;background:rgba(14,31,61,.45);display:flex;align-items:center;justify-content:center;padding:16px;z-index:2200;animation:imp2lecFinVoile .2s ease}
#imp2 .fenCf .fen{width:min(820px,100%);max-height:calc(100vh - 32px);display:flex;flex-direction:column;background:#fff;border-radius:22px;overflow:hidden;box-shadow:0 30px 80px rgba(14,31,61,.5);animation:imp2lecFinCarte .3s cubic-bezier(.2,.9,.3,1.2)}
#imp2 .fenCf .tete{flex-shrink:0;display:flex;align-items:center;gap:14px;padding:18px 22px;background:linear-gradient(135deg,#E1F6E9 0%,#fff 70%);border-bottom:1px solid #b5e5c7}
#imp2 .fenCf .tete .ico{width:44px;height:44px;border-radius:13px;background:#1E9E5A;color:#fff;display:flex;align-items:center;justify-content:center;font-size:22px;font-weight:900;flex-shrink:0;box-shadow:0 8px 18px rgba(30,158,90,.3)}
#imp2 .fenCf .tete h2{margin:0;font-size:19px;font-weight:800;color:#0E1F3D}
#imp2 .fenCf .tete p{margin:2px 0 0;font-size:12.5px;color:#44536E}
#imp2 .fenCf .tete .x{margin-left:auto;align-self:flex-start;width:34px;height:34px;border-radius:50%;border:1px solid #D5DDE8;background:#fff;color:#44536E;font-size:18px;cursor:pointer;flex-shrink:0}
#imp2 .fenCf .tete .x:hover{background:#f1f5f9}
#imp2 .fenCf .efDet{flex:1;min-height:0;overflow:auto;margin:0;border:0;border-radius:0;background:#f7fcf9;padding:6px 22px 18px}
#imp2 .fenCf .pied{flex-shrink:0;display:flex;justify-content:flex-end;gap:10px;padding:12px 22px;border-top:1px solid #D5DDE8;background:#fff;box-shadow:0 -8px 20px rgba(14,31,61,.06)}
#imp2 .efDet .charge{font-size:13px;color:#44536E}
#imp2 .efDet .sec{background:#fff;border:1px solid #D5DDE8;border-radius:12px;padding:12px 14px;margin-top:10px}
#imp2 .efDet .sec h4{margin:0 0 4px;font-size:13.5px;font-weight:800;color:#0E1F3D;display:flex;align-items:center;gap:8px}
#imp2 .efDet .sec h4 .n{width:22px;height:22px;border-radius:50%;background:#1E9E5A;color:#fff;font-size:11.5px;display:flex;align-items:center;justify-content:center;flex-shrink:0}
#imp2 .efDet .quoi{margin:0 0 8px;font-size:12.5px;color:#44536E;line-height:1.5}
#imp2 .efDet .pourquoi{margin:8px 0 0;padding:8px 10px;border-left:3px solid #1E9E5A;background:#f3fbf6;border-radius:0 8px 8px 0;font-size:12.5px;color:#0E1F3D;line-height:1.5}
#imp2 .efDet .pourquoi b{display:block;font-size:11px;text-transform:uppercase;letter-spacing:.05em;color:#1E9E5A;margin-bottom:2px}
#imp2 .efDet table{width:100%;border-collapse:collapse;font-size:12.5px}
#imp2 .efDet th{text-align:left;font-size:10.5px;text-transform:uppercase;letter-spacing:.05em;color:#44536E;font-weight:800;padding:5px 8px;border-bottom:1px solid #D5DDE8}
#imp2 .efDet td{padding:6px 8px;border-bottom:1px solid #eef2f7;color:#0E1F3D;vertical-align:top}
#imp2 .efDet tr:last-child td{border-bottom:0}
#imp2 .efDet td.code{font-weight:900;font-family:ui-monospace,Consolas,monospace;color:#1B4F9C;white-space:nowrap}
#imp2 .efDet td.nb{text-align:right;font-variant-numeric:tabular-nums;white-space:nowrap}
#imp2 .efDet td.nb.rouge{color:#C62E2E;font-weight:800}
#imp2 .efDet td.val{font-weight:700}
#imp2 .efDet td.val i{font-weight:400;color:#8592a6}
#imp2 .efDet .etat{display:inline-block;font-size:11px;font-weight:800;padding:2px 8px;border-radius:999px;background:#E1F6E9;color:#1E9E5A}
#imp2 .efDet .etat.ferme{background:#eef2f7;color:#44536E}
#imp2 .efDet .exemple{display:inline-block;font-family:ui-monospace,Consolas,monospace;font-weight:900;font-size:14px;background:#E8EDF5;color:#1B4F9C;padding:3px 10px;border-radius:8px}
#imp2 .efDet .muet{color:#8592a6;font-style:italic}
#imp2 .fenEf .compris{display:flex;gap:10px;align-items:flex-start;padding:12px 14px;border:1px solid #D5DDE8;border-radius:12px;cursor:pointer;font-size:13.5px;color:#0E1F3D;font-weight:700;line-height:1.45;transition:border-color .15s,background .15s}
#imp2 .fenEf .compris:hover{border-color:#AEBBCD}
#imp2 .fenEf .compris.coche{border-color:#C62E2E;background:#fff8f8}
#imp2 .fenEf .compris input{width:18px;height:18px;margin:1px 0 0;accent-color:#C62E2E;flex-shrink:0;cursor:pointer}
#imp2 .fenEf .note{margin:10px 0 0;font-size:12px;color:#44536E;display:flex;gap:6px;align-items:center}
#imp2 .fenEf .actions{display:flex;justify-content:flex-end;gap:10px;margin-top:16px}
/* Fenêtre « L'import remplace toute la comptabilité » : large et sans défilement */
#imp2 .fenEf .fen{width:min(1180px,100%);max-height:none;overflow:visible}
#imp2 .fenEf .defile{overflow:visible;padding-bottom:14px}
#imp2 .fenEf .tete{display:grid;grid-template-columns:auto minmax(0,1fr) auto;grid-template-areas:"a t f" "a p f";column-gap:16px;align-items:center;padding:18px 24px;border-radius:22px 22px 0 0}
#imp2 .fenEf .tete .alerte{grid-area:a;margin:0}
#imp2 .fenEf .tete h2{grid-area:t;align-self:end}
#imp2 .fenEf .tete > p{grid-area:p;align-self:start}
#imp2 .fenEf .tete .flux{grid-area:f;margin:0}
#imp2 .fenEf .admin{margin:14px 24px 0;padding:10px 14px}
#imp2 .fenEf .cols{padding:14px 24px 0}
#imp2 .fenEf .bas{display:grid;grid-template-columns:minmax(0,1fr) auto;grid-template-areas:"c act" "n act";column-gap:18px;align-items:center;padding:12px 24px 14px;border-radius:0 0 22px 22px;box-shadow:none}
#imp2 .fenEf .bas .compris{grid-area:c}
#imp2 .fenEf .bas .note{grid-area:n;margin:6px 0 0}
#imp2 .fenEf .bas .actions{grid-area:act;margin:0}
#imp2 .fenEf .btn.danger{background:#C62E2E}
#imp2 .fenEf .btn.danger:hover:not(:disabled){background:#a32222}
#imp2 .fenEf .btn.danger:disabled{background:#e5b3b3;cursor:not-allowed}
#imp2 .fenLec{position:fixed;inset:0;background:rgba(14,31,61,.55);backdrop-filter:blur(2px);display:flex;align-items:center;justify-content:center;padding:16px;z-index:2000}
#imp2 .fenLec .fen{width:min(780px,100%);max-height:min(900px,100%);background:#fff;border-radius:22px;overflow:hidden;display:flex;flex-direction:column;box-shadow:0 30px 80px rgba(14,31,61,.45);position:relative}
#imp2 .fenLec .tete,#imp2 .fenLec .projecteur,#imp2 .fenLec .pied{flex-shrink:0}
#imp2 .fenLec .tete{background:radial-gradient(120% 140% at 0% 0%,#24589f 0%,var(--navy) 60%);color:#fff;padding:20px 24px 18px}
#imp2 .fenLec .haut{display:flex;align-items:center;gap:18px}
#imp2 .fenLec .anneau{position:relative;width:84px;height:84px;flex:none}
#imp2 .fenLec .anneau svg{transform:rotate(-90deg);display:block}
#imp2 .fenLec .anneau .fondA{stroke:rgba(255,255,255,.16)}
#imp2 .fenLec .anneau .arc{stroke:var(--cyan);stroke-linecap:round;transition:stroke-dashoffset .7s ease,stroke .4s}
#imp2 .fenLec .anneau.fini .arc{stroke:#4ADE80}
#imp2 .fenLec .anneau .chiffre{position:absolute;inset:0;display:flex;flex-direction:column;align-items:center;justify-content:center;line-height:1}
#imp2 .fenLec .anneau .chiffre b{font-size:1.45rem;font-weight:900}
#imp2 .fenLec .anneau .chiffre small{font-size:.68rem;opacity:.75;margin-top:3px;font-weight:700}
#imp2 .fenLec .titre h2{font-size:1.25rem;font-weight:900;color:#fff}
#imp2 .fenLec .titre p{margin:4px 0 0;font-size:.86rem;opacity:.8}
#imp2 .fenLec .titre .cadenas{display:inline-flex;align-items:center;gap:6px;margin-top:8px;font-size:.74rem;font-weight:800;background:rgba(255,255,255,.12);padding:4px 10px;border-radius:99px}
#imp2 .fenLec .fil{display:flex;align-items:center;margin-top:18px}
#imp2 .fenLec .etape{flex:1;display:flex;flex-direction:column;align-items:center;gap:6px;position:relative;min-width:0}
#imp2 .fenLec .etape::before{content:"";position:absolute;top:13px;left:-50%;right:50%;height:3px;background:rgba(255,255,255,.18)}
#imp2 .fenLec .etape:first-child::before{display:none}
#imp2 .fenLec .etape.fait::before,#imp2 .fenLec .etape.encours::before{background:var(--cyan)}
#imp2 .fenLec .pastille{position:relative;z-index:1;width:28px;height:28px;border-radius:50%;display:flex;align-items:center;justify-content:center;font-size:.8rem;font-weight:900;background:rgba(255,255,255,.14);color:rgba(255,255,255,.7);border:2px solid rgba(255,255,255,.25)}
#imp2 .fenLec .etape.fait .pastille{background:var(--cyan);border-color:var(--cyan);color:var(--navy)}
#imp2 .fenLec .etape.encours .pastille{background:#F2C94C;border-color:#F2C94C;color:var(--navy);animation:imp2lecPouls 1.6s infinite}
#imp2 .fenLec .etape.ko .pastille{background:#fff;border-color:#fff;color:var(--bad)}
#imp2 .fenLec .etape span{font-size:.72rem;font-weight:800;opacity:.65;white-space:nowrap;overflow:hidden;text-overflow:ellipsis;max-width:100%}
#imp2 .fenLec .etape.fait span,#imp2 .fenLec .etape.encours span{opacity:1}
#imp2 .fenLec .etape small{font-size:.66rem;opacity:.6;font-weight:700}
#imp2 .fenLec .projecteur{margin:18px 22px 6px;border-radius:18px;padding:16px 18px;display:flex;gap:16px;align-items:center;background:linear-gradient(135deg,#FFFBEA,var(--act-soft));border:2px solid #F2C94C;position:relative;overflow:hidden}
#imp2 .fenLec .projecteur::after{content:"";position:absolute;top:0;bottom:0;width:40%;left:-40%;background:linear-gradient(90deg,transparent,rgba(255,255,255,.75),transparent);animation:imp2lecBalaye 2.2s infinite;pointer-events:none}
#imp2 .fenLec .projecteur.fini{background:linear-gradient(135deg,#F2FBF5,var(--ok-soft));border-color:var(--ok)}
#imp2 .fenLec .projecteur.fini.ko{background:linear-gradient(135deg,#FFF7F7,var(--bad-soft));border-color:var(--bad)}
#imp2 .fenLec .projecteur.fini::after{display:none}
#imp2 .fenLec .projecteur .av{flex:none}
#imp2 .fenLec .projecteur .quoi{flex:1;min-width:0;position:relative;z-index:1}
#imp2 .fenLec .projecteur .etiq{font-size:.7rem;font-weight:900;letter-spacing:.08em;text-transform:uppercase;color:#8A6A00}
#imp2 .fenLec .projecteur.fini .etiq{color:var(--ok)}
#imp2 .fenLec .projecteur.fini.ko .etiq{color:var(--bad)}
#imp2 .fenLec .projecteur .nom{font-size:1.45rem;font-weight:900;margin:2px 0;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
#imp2 .fenLec .projecteur .ou{font-size:.84rem;color:var(--muted);font-weight:700}
#imp2 .fenLec .projecteur .jauge{margin-top:10px;height:6px;border-radius:99px;background:rgba(14,31,61,.1);overflow:hidden;position:relative}
#imp2 .fenLec .projecteur .jauge i{position:absolute;top:0;bottom:0;left:0;width:0;background:var(--primary);border-radius:99px;transition:width .4s}
#imp2 .fenLec .projecteur .jauge.indet i{width:30%!important;animation:imp2lecIndet 1.3s ease-in-out infinite}
#imp2 .fenLec .projecteur .doc{font-size:.78rem;font-weight:800;color:var(--primary);margin-top:5px}
#imp2 .fenLec .corps{flex:1;min-height:160px;overflow:auto;padding:8px 22px 12px}
#imp2 .fenLec .bloc{margin-top:12px;transition:opacity .4s}
#imp2 .fenLec .bloc.loin{opacity:.55}
#imp2 .fenLec .bloc h4{margin:0 0 6px;font-size:.7rem;font-weight:900;letter-spacing:.07em;text-transform:uppercase;color:var(--muted);display:flex;gap:8px;align-items:center}
#imp2 .fenLec .bloc h4 em{font-style:normal;font-weight:800;opacity:.8;letter-spacing:0;text-transform:none}
#imp2 .fenLec .tuiles{display:grid;grid-template-columns:repeat(auto-fill,minmax(150px,1fr));gap:6px}
#imp2 .fenLec .tuile{border-radius:10px;padding:7px 9px;border:1px solid var(--line);background:#fff;min-width:0;min-height:52px;display:flex;flex-direction:column;justify-content:space-between;position:relative;transition:background-color .15s,border-color .15s,transform .2s,box-shadow .2s}
#imp2 .fenLec .tuile .n{display:-webkit-box;-webkit-line-clamp:2;-webkit-box-orient:vertical;overflow:hidden;font-size:.78rem;font-weight:800;line-height:1.2}
#imp2 .fenLec .tuile .c{display:block;font-size:.7rem;font-weight:700;color:var(--muted);margin-top:1px}
#imp2 .fenLec .tuile.att{color:#9AA7BA;background:#FAFBFD;border-style:dashed}
#imp2 .fenLec .tuile.att .c{color:#B7C1D0}
#imp2 .fenLec .tuile.ok{background:var(--ok-soft);border-color:#BFE8CF}
#imp2 .fenLec .tuile.ok .c{color:var(--ok)}
#imp2 .fenLec .tuile.ok .c::before{content:"✓ ";font-weight:900}
#imp2 .fenLec .tuile.ko{background:var(--bad-soft);border-color:#F3B9B9;color:var(--bad)}
#imp2 .fenLec .tuile.ko .c{color:var(--bad)}
#imp2 .fenLec .tuile.ko .c::before{content:"! ";font-weight:900}
#imp2 .fenLec .tuile.run{background:var(--act-soft);border:2px solid #F2C94C;transform:scale(1.04);box-shadow:0 6px 18px rgba(242,201,76,.45);z-index:1}
#imp2 .fenLec .tuile.run .c{color:#8A6A00}
#imp2 .fenLec .tuile.saut{opacity:.5;text-decoration:line-through}
#imp2 .fenLec .pied{display:flex;align-items:center;gap:18px;padding:12px 22px;border-top:1px solid var(--line);background:#FBFCFE}
#imp2 .fenLec .compteur{display:flex;flex-direction:column;line-height:1.1}
#imp2 .fenLec .compteur b{font-size:1.05rem;font-weight:900}
#imp2 .fenLec .compteur span{font-size:.7rem;color:var(--muted);font-weight:700}
#imp2 .fenLec .compteur.ko b{color:var(--bad)}
#imp2 .fenLec .pied .espace{flex:1}
#imp2 .fenLec .pied .note{font-size:.78rem;color:var(--muted);font-weight:700}
@keyframes imp2lecPouls{0%{box-shadow:0 0 0 0 rgba(242,201,76,.7)}70%{box-shadow:0 0 0 10px rgba(242,201,76,0)}100%{box-shadow:0 0 0 0 rgba(242,201,76,0)}}
@keyframes imp2lecBalaye{to{left:110%}}
@keyframes imp2lecIndet{0%{left:-30%}100%{left:100%}}
@media (max-width:1300px){#imp2 .cartes{grid-template-columns:repeat(2,minmax(0,1fr))}}
@media (max-width:700px){#imp2 .cartes{grid-template-columns:minmax(0,1fr)}}

/* bilan */
#imp2 .final{background:var(--card);border:1.5px solid var(--line);border-radius:var(--radius);padding:8px 14px;display:flex;flex-wrap:wrap;gap:8px 18px;align-items:center;box-shadow:var(--shadow)}
#imp2 .final .hd{display:flex;align-items:center;gap:10px;flex:1;min-width:260px}
#imp2 .final h3{font-size:1rem;line-height:1.2;color:var(--text)}
#imp2 .final .sub{margin:0;color:var(--muted);font-size:.76rem;font-weight:600}
#imp2 .facts{display:flex;gap:8px;flex-wrap:wrap}
#imp2 .fact{border:1px solid var(--line);border-radius:12px;padding:4px 11px;display:flex;flex-direction:column;min-width:118px}
#imp2 .fact b{font-weight:900;font-size:.9rem;white-space:nowrap}
#imp2 .fact span{font-size:.66rem;color:var(--muted);font-weight:700}
#imp2 .fine{font-size:.68rem;color:var(--muted);margin:0;flex-basis:100%;font-weight:600}
@media (prefers-reduced-motion:reduce){#imp2 *{transition:none!important;animation:none!important}}
</style>
</asp:Content>

<asp:Content ID="cMain" ContentPlaceHolderID="MainContent" runat="server">
<div id="imp2">
  <header class="top">
    <div class="ttl">
      <span class="logo" id="i2Logo"></span>
      <div><h1><span id="i2Titre"></span></h1><p id="i2SousTitre"></p></div>
    </div>
    <div class="ctrls">
      <div class="syschip" id="i2Chip" hidden><span class="glyph" id="i2ChipG"></span><span id="i2ChipN"></span><button class="link" type="button" id="i2Changer"></button></div>
      <button class="btn ghost danger" type="button" id="i2Reinit" hidden></button>
    </div>
  </header>

  <section class="stage">
    <div class="bridge">
      <div class="end"><div class="glyph" id="i2SrcG" style="background:#3a5a86"><span id="i2SrcGT">?</span><span class="live" id="i2Live"></span></div><div class="txt"><div class="lbl" id="i2LblOrigine"></div><div class="nm" id="i2SrcN"></div><div class="via" id="i2SrcVia"></div></div></div>
      <div class="flow"><canvas id="i2Flow" aria-hidden="true"></canvas><div class="chip" id="i2FlowChip"><span class="dot"></span><span id="i2FlowT"></span></div></div>
      <div class="end"><div class="ring"><svg viewBox="0 0 120 120"><circle class="trk" cx="60" cy="60" r="50"/><circle class="val" cx="60" cy="60" r="50" stroke-dasharray="314.16" stroke-dashoffset="314.16"/></svg><div class="pct">0/11</div></div><div class="txt"><div class="lbl" id="i2LblDest"></div><div class="nm">60secondes</div><div class="via" id="i2DestVia"></div></div></div>
      <div class="chiffresFin">
        <div><b>—</b><span id="i2StRes"></span></div>
        <div><b>0/11</b><span id="i2StImp"></span></div>
        <div><b>0</b><span id="i2StEnr"></span></div>
        <div><b class="save">0 h</b><span id="i2StSaisie"></span></div>
      </div>
    </div>
    <ol class="steps" id="i2Etapes"></ol>
  </section>

  <div class="narr" aria-live="polite">
    <div class="who60"><span id="i2NarrAv"></span><small>60</small></div>
    <div class="txt"><span class="step" id="i2NarrEtape"></span><p id="i2NarrTexte"></p></div>
    <span class="pill" id="i2NarrPill"></span>
  </div>

  <main class="panel" id="i2Main"></main>

  <section class="final">
    <div class="hd"><span id="i2FinAv"></span><div><h3 id="i2FinTitre"></h3><p class="sub" id="i2FinSous"></p></div></div>
    <div class="facts">
      <div class="fact"><b>—</b><span id="i2FaComptes"></span></div>
      <div class="fact"><b>—</b><span id="i2FaFiches"></span></div>
      <div class="fact"><b>—</b><span id="i2FaFactures"></span></div>
      <div class="fact"><b>—</b><span id="i2FaBalance"></span></div>
    </div>
    <p class="fine" id="i2Fine"></p>
  </section>
</div>

<script>
var IMP2 = <asp:Literal ID="litData" runat="server" />;
var IMP2L = <asp:Literal ID="litLabels" runat="server" />;
</script>
<script>
(function () {
  var L = IMP2L, S = { sys: IMP2.logiciel || null, mode: IMP2.mode || 'direct', bascule: IMP2.bascule || '', freq: IMP2.freq || 'trimestre', relie: !!IMP2.relie, viaPrep: !!IMP2.viaPrep, prep: IMP2.prep || null, debutLivres: IMP2.debutLivres || '', dateProposee: IMP2.dateProposee || '', exercice: IMP2.exercice || '', exerciceProposee: IMP2.exerciceProposee || '', exerciceSource: IMP2.exerciceSource || '', exoSource: !!IMP2.exoSource };
  function $(id) { return document.getElementById(id); }
  function esc(s) { return String(s == null ? '' : s).replace(/[&<>"]/g, function (c) { return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]; }); }
  function f(txt, v) { return String(txt).replace(/\{(\w+)\}/g, function (m, k) { return v && v[k] != null ? v[k] : m; }); }

  /* logiciels d'origine (couleurs et sigles de la maquette) ; how : oauth | agent | apikey | file */
  var SYS = [
    { k: 'qbo', n: 'QuickBooks Online', g: 'qb', col: '#2CA01C', how: 'oauth', who: 'Intuit' },
    { k: 'qbd', n: 'QuickBooks Desktop', g: 'qbd', col: '#1d7f16', how: 'agent' },
    { k: 'xero', n: 'Xero', g: 'X', col: '#13B5EA', how: 'oauth', who: 'Xero' },
    { k: 'sagebca', n: L.sageEnLigne, g: 'S', col: '#00A651', how: 'oauth', who: 'Sage' },
    { k: 'fresh', n: 'FreshBooks', g: 'F', col: '#0075DD', how: 'oauth', who: 'FreshBooks' },
    { k: 'wave', n: 'Wave', g: 'W', col: '#1C4DA1', how: 'oauth', who: 'Wave' },
    { k: 'zoho', n: 'Zoho Books', g: 'Z', col: '#D7262D', how: 'oauth', who: 'Zoho' },
    { k: 'odoo', n: 'Odoo', g: 'O', col: '#714B67', how: 'apikey' },
    { k: 'sage50', n: L.sage50, g: 'S50', col: '#007E45', how: 'file' },
    { k: 'acomba', n: 'Acomba', g: 'Ac', col: '#B5121B', how: 'file' },
    { k: 'autre', n: L.autre, g: '…', col: '#44536E', how: 'file' }
  ];
  // Pour l'instant, seul QuickBooks Online s'importe : les autres cartes sont grisées.
  SYS.forEach(function (s) { s.line = L['ligne_' + s.k]; s.live = s.how !== 'file'; s.actif = s.k === 'qbo'; });
  /* L'aide « Conservé » : les vraies valeurs de la compagnie (op=conserve, s1077),
     chaque élément expliqué — ce que c'est, ce qui reste, et pourquoi l'import n'y
     touche pas. */
  /* Le popup du détail, par-dessus la fenêtre de confirmation ; son pied garde le
     bouton de retour toujours visible. Échap, ✕, clic à côté ou le bouton le ferment. */
  function ouvrirConserve(nomC, retour) {
    var v = document.createElement('div');
    v.className = 'fenCf';
    v.innerHTML = '<div class="fen" role="dialog" aria-modal="true" aria-labelledby="cfTitre">' +
      '<div class="tete"><div class="ico" aria-hidden="true">i</div><div><h2 id="cfTitre">' + esc(L.cfTitre) + '</h2><p>' + esc(f(L.cfSousTitre, { 0: nomC })) + '</p></div>' +
      '<button type="button" class="x" aria-label="' + esc(L.cfFermer) + '">✕</button></div>' +
      '<div class="efDet"></div>' +
      '<div class="pied"><button type="button" class="btn retour">' + esc(L.cfRetour) + '</button></div></div>';
    var fermer = function () { document.removeEventListener('keydown', clavier, true); v.remove(); if (retour) retour.focus(); };
    var clavier = function (e) { if (e.key === 'Escape') { e.stopPropagation(); fermer(); } };
    v.querySelector('.x').addEventListener('click', fermer);
    v.querySelector('.retour').addEventListener('click', fermer);
    v.addEventListener('click', function (e) { if (e.target === v) fermer(); });
    document.addEventListener('keydown', clavier, true);
    $('imp2').appendChild(v);
    detailConserve(v.querySelector('.efDet'));
    v.querySelector('.retour').focus();
  }

  function detailConserve(det) {
    det.innerHTML = '<p class="charge">' + esc(L.cfChargement) + '</p>';
    var pq = function (t) { return '<p class="pourquoi"><b>' + esc(L.cfPourquoi) + '</b>' + esc(t) + '</p>'; };
    var val = function (v) { return v ? esc(v) : '<i>' + esc(L.cfNonDefini) + '</i>'; };
    var ouiNon = function (b) { return esc(b ? L.cfOui : L.cfNon); };
    var ligne = function (l, v) { return '<tr><td>' + esc(l) + '</td><td class="val">' + v + '</td></tr>'; };
    poster('conserve').then(function (j) {
      if (!j || !j.ok) { det.querySelector('.charge').textContent = L.cfErreur; return; }
      var h = '';
      // 1. Les exercices
      h += '<div class="sec"><h4><span class="n">1</span>' + esc(L.cfExTitre) + '</h4><p class="quoi">' + esc(L.cfExQuoi) + '</p>';
      h += (j.exercices || []).length
        ? '<table><tbody>' + j.exercices.map(function (e) {
            var ferme = e.statut !== 'OUVERT';
            return '<tr><td class="code">' + esc(e.annee) + '</td><td>' + esc(f(L.cfExDu, { 0: e.debut, 1: e.fin })) + '</td><td class="nb"><span class="etat' + (ferme ? ' ferme' : '') + '">' + esc(ferme ? L.cfFerme : L.cfOuvert) + '</span></td></tr>';
          }).join('') + '</tbody></table>'
        : '<p class="muet">' + esc(L.cfExVide) + '</p>';
      h += pq(L.cfExPourquoi) + '</div>';
      // 2. Les journaux
      h += '<div class="sec"><h4><span class="n">2</span>' + esc(L.cfJoTitre) + '</h4><p class="quoi">' + esc(L.cfJoQuoi) + '</p>';
      h += (j.journaux || []).length
        ? '<table><thead><tr><th>' + esc(L.cfJoCode) + '</th><th>' + esc(L.cfJoNom) + '</th><th>' + esc(L.cfJoSert) + '</th><th style="text-align:right">' + esc(L.cfJoEffacees) + '</th></tr></thead><tbody>' +
          j.journaux.map(function (x) {
            var usage = (L.cfJoUsage || {})[x.type] || '';
            return '<tr><td class="code">' + esc(x.code) + '</td><td>' + esc(x.libelle) + (x.actif ? '' : ' <span class="muet">(' + esc(L.cfJoInactif) + ')</span>') + '</td><td>' + (usage ? esc(usage) : '<span class="muet">—</span>') + '</td>' +
              '<td class="nb' + (x.nb > 0 ? ' rouge' : '') + '">' + Number(x.nb || 0).toLocaleString() + '</td></tr>';
          }).join('') + '</tbody></table>'
        : '<p class="muet">' + esc(L.cfJoVide) + '</p>';
      h += pq(L.cfJoPourquoi) + '</div>';
      // 3. Courriel et PDF
      var c = j.courriel || {}, p = j.pdf || {};
      h += '<div class="sec"><h4><span class="n">3</span>' + esc(L.cfCoTitre) + '</h4><p class="quoi">' + esc(L.cfCoQuoi) + '</p><table><tbody>' +
        ligne(L.cfCoDe, val(c.de)) + ligne(L.cfCoSignature, val(c.signature)) + ligne(L.cfCoModele, val(p.modele)) +
        ligne(L.cfCoConditions, val(p.conditions)) + ligne(L.cfCoNotes, val(p.notes)) +
        ligne(L.cfCoTampon, ouiNon(p.tampon)) + ligne(L.cfCoEnvoi, ouiNon(p.envoi)) + '</tbody></table>' + pq(L.cfCoPourquoi) + '</div>';
      // 4. La numérotation
      var n = j.num || {};
      h += '<div class="sec"><h4><span class="n">4</span>' + esc(L.cfNuTitre) + '</h4><p class="quoi">' + esc(L.cfNuQuoi) + '</p><table><tbody>' +
        ligne(L.cfNuFormat, '<code>' + esc(n.format) + '</code>') + ligne(L.cfNuPrefixe, val(n.prefixe)) +
        ligne(L.cfNuChiffres, esc(n.chiffres)) + ligne(L.cfNuDebut, esc(n.debut)) + ligne(L.cfNuReset, ouiNon(n.reset)) +
        ligne(L.cfNuBrouillon, val(n.brouillon)) +
        ligne(L.cfNuDernier, n.dernier >= 0 ? esc(n.dernier) : '<i>' + esc(L.cfNuAucun) + '</i>') +
        ligne(L.cfNuProchain, '<span class="exemple">' + esc(n.exemple) + '</span>') + '</tbody></table>' + pq(L.cfNuPourquoi) + '</div>';
      det.innerHTML = h;
    }).catch(function () { det.querySelector('.charge').textContent = L.cfErreur; });
  }

  /* « L'import remplace toute la comptabilité » : la source → la compagnie, ce qui
     est effacé, remplacé et conservé ; le bouton rouge ne s'active qu'une fois
     « Je comprends » coché. Résout true (Effacer et importer) ou false. */
  function confirmerEffacement(nomC, s) {
    return new Promise(function (fin) {
      var liste = function (a) { return '<ul>' + (a || []).map(function (x) { return '<li>' + esc(x) + '</li>'; }).join('') + '</ul>'; };
      var d = document.createElement('div');
      d.className = 'fenEf';
      d.innerHTML = '<div class="fen" role="alertdialog" aria-modal="true" aria-labelledby="efTitre"><div class="defile">' +
        '<div class="tete"><div class="alerte" aria-hidden="true">!</div>' +
          '<h2 id="efTitre">' + esc(L.importEffaceTitre) + '</h2><p>' + esc(f(L.efSous, { 0: nomC, n: s.n })) + '</p>' +
          '<div class="flux"><div class="bout"><span class="g" style="background:' + esc(s.col || '#1B4F9C') + '">' + esc(s.g || '?') + '</span><div><small>' + esc(L.efSource) + '</small><b>' + esc(s.n) + '</b></div></div>' +
          '<span class="fleche" aria-hidden="true">→</span>' +
          '<div class="bout"><span class="g" style="background:#0E1F3D">60</span><div><small>' + esc(L.efCible) + '</small><b>' + esc(nomC) + '</b></div></div></div></div>' +
        (S.sys === 'qbo' && how() === 'oauth' ? '<div class="admin" role="note"><span class="ic" aria-hidden="true"><svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><path d="M12 3l8 3v6c0 5-3.4 8.3-8 9-4.6-.7-8-4-8-9V6z"/><path d="M9.5 12.5l2 2 3.5-4"/></svg></span><div><b>' + esc(L.efAdminTitre) + '</b><p>' + esc(f(L.efAdmin, { n: s.n })) + '</p></div></div>' : '') +        '<div class="cols">' +
          '<div class="col efface"><h3><i>✕</i>' + esc(L.efEfface) + '</h3>' + liste(L.efEffaceListe) + '</div>' +
          '<div class="col remplace"><h3><i>⇄</i>' + esc(f(L.efRemplace, { n: s.n })) + '</h3>' + liste(L.efRemplaceListe) + '</div>' +
          '<div class="col garde"><h3><i>✓</i>' + esc(L.efGarde) + '</h3>' +
            '<button type="button" class="plus" aria-haspopup="dialog"><i class="i" aria-hidden="true">i</i>' + esc(L.cfOuvrir) + '</button>' +
            liste(L.efGardeListe) + '<p class="sous">' + esc(L.efGardeSous) + '</p></div></div></div>' +
        '<div class="bas"><label class="compris"><input type="checkbox" /><span>' + esc(f(L.efCompris, { 0: nomC })) + '</span></label>' +
          '<p class="note"><span aria-hidden="true">🔒</span>' + esc(f(L.efNote, { n: s.n })) + '</p>' +
          '<div class="actions"><button type="button" class="btn ghost non">' + esc(L.efAnnuler) + '</button>' +
          '<button type="button" class="btn danger oui" disabled>' + esc(L.importEffaceOk) + '</button></div></div></div>';
      var cb = d.querySelector('.compris input'), oui = d.querySelector('.oui');
      var fermer = function (r) { document.removeEventListener('keydown', clavier); d.remove(); document.body.style.overflow = ''; fin(r); };
      // Échap ferme le popup du détail s'il est ouvert, sinon cette fenêtre.
      var clavier = function (e) { if (e.key === 'Escape' && !document.querySelector('#imp2 .fenCf')) fermer(false); };
      cb.addEventListener('change', function () { oui.disabled = !cb.checked; d.querySelector('.compris').classList.toggle('coche', cb.checked); });
      var plus = d.querySelector('.col .plus');
      plus.addEventListener('click', function () { ouvrirConserve(nomC, plus); });
      oui.addEventListener('click', function () { if (cb.checked) fermer(true); });
      d.querySelector('.non').addEventListener('click', function () { fermer(false); });
      d.addEventListener('click', function (e) { if (e.target === d) fermer(false); });
      document.addEventListener('keydown', clavier);
      $('imp2').appendChild(d);
      document.body.style.overflow = 'hidden';
      d.querySelector('.non').focus();
    });
  }

  function sysObj() { for (var i = 0; i < SYS.length; i++) if (SYS[i].k === S.sys) return SYS[i]; return null; }
  function how() { var s = sysObj(); return !s ? null : (S.mode === 'fichier' ? 'file' : s.how); }

  /* chemins d'export connus (menus en français) ; sinon une consigne générale */
  var EXP = {
    qbo: { plan: 'Comptabilité ▸ Plan comptable ▸ Exécuter le rapport ▸ Exporter vers Excel', bal: "Rapports ▸ Balance de vérification ▸ période jusqu'à la date de début de la comptabilité ▸ Exporter vers Excel", clients: 'Ventes ▸ Clients ▸ icône Exporter vers Excel', fourn: 'Dépenses ▸ Fournisseurs ▸ icône Exporter vers Excel', prod: 'Ventes ▸ Produits et services ▸ icône Exporter vers Excel', fv: 'Rapports ▸ Liste des transactions (factures et factures fournisseurs) ▸ Exporter vers Excel' },
    xero: { plan: 'Comptabilité ▸ Plan comptable ▸ Exporter', bal: 'Rapports ▸ Balance de vérification ▸ Exporter ▸ Excel' }
  };
  var MODS = ['plan', 'bal', 'clients', 'fourn', 'prod', 'fv'];
  function consigneExport(s, k) {
    if (L.lang === 'fr' && EXP[s.k] && EXP[s.k][k]) return f(L.exporterChemin, { n: s.n, c: EXP[s.k][k] });
    return f(L.exporterGenerique, { n: s.n, r: L['exp_' + k] });
  }

  /* 60 : dessin officiel de 60sec.ca (maquette) */
  var AV = (function () {
    var C = { sarcelle: ['#C8F7F1', '#3DDCCB', '#06524C'], bleu: ['#D2E9FF', '#5AAEFF', '#0B3F80', '#2F6FD6'], vert: ['#CFF7DF', '#4ADE80', '#0B5229', '#1E9E5A'], rouge: ['#FFC2C2', '#FF5E5E', '#7A0E0E', '#C62E2E'], jaune: ['#FFF6C2', '#FFDD33', '#524000', '#D9A300'], gris: ['#EEF2F6', '#B8C4D1', '#2E3B48'] };
    var X = { principal: { c: 'sarcelle', eye: 'blink', mouth: 'M99 166 q29 16 58 0' }, bonjour: { c: 'sarcelle', eye: 'happy', mouth: 'M97 164 q31 24 62 0' }, travail: { c: 'sarcelle', eye: 'spin', mouth: 'M106 168 q22 6 44 0' }, info: { c: 'bleu', eye: 'blink', mouth: 'M103 166 q25 12 50 0', bdg: 'i' }, regle: { c: 'vert', eye: 'happy', mouth: 'M97 164 q31 24 62 0', bdg: 'ok' }, probleme: { c: 'rouge', eye: 'blink', brow: 'M144 74 l30 -9', mouth: 'M103 178 q25 -14 50 0', bdg: 'x' }, action: { c: 'jaune', eye: 'blink', brow: 'M145 72 l30 -6', mouth: 'M102 166 q26 12 52 0', bdg: 'arrow' }, pause: { c: 'gris', eye: 'closed', mouth: 'M108 168 q20 4 40 0' } };
    var n = 0;
    return function (expr, size) {
      var e = X[expr] || X.principal, c = C[e.c], k = c[2], id = 'imp2av' + (n++);
      var eye = { blink: '<ellipse class="av-blink" cx="160" cy="110" rx="15" ry="25" fill="none" stroke="' + k + '" stroke-width="12"/>', happy: '<path d="M142 116 q18 -24 36 0" fill="none" stroke="' + k + '" stroke-width="12" stroke-linecap="round"/>', spin: '<ellipse class="av-spin" cx="160" cy="110" rx="21" ry="21" fill="none" stroke="' + k + '" stroke-width="12" stroke-dasharray="88 44" stroke-linecap="round"/>', closed: '<path d="M142 110 q18 10 36 0" fill="none" stroke="' + k + '" stroke-width="12" stroke-linecap="round"/>' }[e.eye];
      if (e.brow) eye += '<path d="' + e.brow + '" stroke="' + k + '" stroke-width="9" stroke-linecap="round"/>';
      var ring = '<circle cx="224.5" cy="42" r="23" fill="' + (c[3] || '#1E9E5A') + '" stroke="#fff" stroke-width="4"/>';
      var b = { ok: ring + '<path d="M214 42 l7.5 7.5 l13 -15" fill="none" stroke="#fff" stroke-width="6" stroke-linecap="round" stroke-linejoin="round"/>', x: ring + '<path d="M216 33.5 l17 17 M233 33.5 l-17 17" stroke="#fff" stroke-width="6" stroke-linecap="round"/>', arrow: ring + '<path d="M214 42 h19 M226 34.5 l7.5 7.5 l-7.5 7.5" fill="none" stroke="#fff" stroke-width="5.5" stroke-linecap="round" stroke-linejoin="round"/>', i: ring + '<rect x="221.5" y="39" width="6" height="16" rx="3" fill="#fff"/><circle cx="224.5" cy="31.5" r="3.8" fill="#fff"/>' }[e.bdg] || '';
      return '<svg class="av-inline" xmlns="http://www.w3.org/2000/svg" viewBox="0 0 256 256" width="' + size + '" height="' + size + '" overflow="visible" role="img" aria-label="60"><defs><radialGradient id="' + id + '" cx=".38" cy=".3" r=".8"><stop offset="0" stop-color="' + c[0] + '"/><stop offset="1" stop-color="' + c[1] + '"/></radialGradient></defs><circle cx="128" cy="128" r="104" fill="url(#' + id + ')"/><ellipse cx="96" cy="62" rx="44" ry="20" fill="#fff" opacity=".45" transform="rotate(-20 96 62)"/><circle cx="128" cy="128" r="102" fill="none" stroke="#fff" stroke-opacity=".35" stroke-width="3"/><circle cx="96" cy="120" r="16" fill="none" stroke="' + k + '" stroke-width="12"/><path d="M80 120 C78 93 90 77 113 78" fill="none" stroke="' + k + '" stroke-width="12" stroke-linecap="round"/>' + eye + '<path d="' + e.mouth + '" fill="none" stroke="' + k + '" stroke-width="10" stroke-linecap="round"/>' + b + '</svg>';
    };
  })();

  /* libellés fixes */
  $('i2Logo').innerHTML = AV('principal', 40);
  $('i2Titre').textContent = L.titre;
  $('i2SousTitre').textContent = L.sousTitre;
  $('i2Changer').textContent = L.changer; $('i2Changer').title = L.changerTip;
  $('i2LblOrigine').textContent = L.origine; $('i2LblDest').textContent = L.destination; $('i2DestVia').textContent = L.destVia;
  $('i2StRes').textContent = L.stRes; $('i2StImp').textContent = L.stImp; $('i2StEnr').textContent = L.stEnr; $('i2StSaisie').textContent = L.stSaisie;
  $('i2FinAv').innerHTML = AV('pause', 32);
  $('i2FinTitre').textContent = L.finTitre; $('i2FinSous').textContent = L.finSous;
  $('i2FaComptes').textContent = L.faComptes; $('i2FaFiches').textContent = L.faFiches; $('i2FaFactures').textContent = L.faFactures;
  $('i2Fine').textContent = L.fine;
  function dateLisible(iso) {
    if (!iso) return '—';
    var p = iso.split('-'), d = new Date(+p[0], +p[1] - 1, +p[2]);
    try { return d.toLocaleDateString(L.lang === 'en' ? 'en-CA' : (L.lang === 'es' ? 'es-ES' : 'fr-CA'), { day: 'numeric', month: 'long', year: 'numeric' }); } catch (e) { return iso; }
  }
  function bilan() { $('i2FaBalance').textContent = f(L.faBalance, { 0: S.bascule ? dateLisible(S.bascule) : '—' }); }

  /* 60 parle */
  function dire(expr, etape, texte, pill, cls) {
    $('i2NarrAv').innerHTML = AV(expr, 40); $('i2NarrEtape').textContent = etape;
    $('i2NarrTexte').textContent = texte; $('i2NarrTexte').title = texte;
    var p = $('i2NarrPill'); p.textContent = pill || ''; p.className = 'pill ' + (cls || ''); p.hidden = !pill;
  }
  function etapeN(n) { return f(L.etapeNsur7, { 0: n }); }

  /* étapes */
  function etapes(courante, sous) {
    var noms = [L.e1, how() === 'file' ? L.e2Fichiers : L.e2, L.e3, L.e4, L.e5, L.e6, L.e7];
    $('i2Etapes').innerHTML = noms.map(function (n, i) {
      var cls = i + 1 < courante ? 'done' : (i + 1 === courante ? 'run' : '');
      var s = sous && sous[i + 1] ? ' <small style="opacity:.75">' + esc(sous[i + 1]) + '</small>' : '';
      return '<li class="' + cls + '"><span class="b">' + (i + 1 < courante ? '✓' : (i + 1)) + '</span><span class="l">' + esc(n) + s + '</span></li>';
    }).join('');
  }

  /* origine dans la bande marine */
  function origine() {
    var s = sysObj();
    if (!s) { $('i2SrcGT').textContent = '?'; $('i2SrcG').style.background = '#3a5a86'; $('i2SrcN').textContent = L.aChoisir; $('i2SrcVia').textContent = L.origineVia; $('i2Live').className = 'live'; puce(L.enAttente, '#4ADE80'); $('i2Chip').hidden = true; return; }
    $('i2SrcGT').textContent = s.g; $('i2SrcG').style.background = s.col; $('i2SrcN').textContent = s.n;
    var direct = how() !== 'file';
    $('i2SrcVia').textContent = !direct ? L.viaFichiers : (S.relie ? L.viaRelie : L.viaDirect);
    $('i2Live').className = 'live' + (direct && S.relie ? ' on' : '');
    if (S.relie) puce(direct ? L.fluxRelie : L.fluxFichiers, '#4ADE80'); else puce(L.enAttente, '#4ADE80');
    $('i2Chip').hidden = false; $('i2ChipG').textContent = s.g; $('i2ChipG').style.background = s.col; $('i2ChipN').textContent = s.n;
  }
  function puce(t, col) { $('i2FlowT').textContent = t; $('i2FlowChip').style.setProperty('--chip', col); }

  /* serveur : POST op=… (session, par compagnie) */
  function poster(op, donnees) {
    var corps = 'op=' + encodeURIComponent(op);
    for (var k in (donnees || {})) corps += '&' + k + '=' + encodeURIComponent(donnees[k]);
    return fetch(location.pathname, { method: 'POST', credentials: 'same-origin', headers: { 'Content-Type': 'application/x-www-form-urlencoded' }, body: corps })
      .then(function (r) { return r.json().catch(function () { return { ok: false }; }); });
  }
  function prendreEtat(e) { if (!e) return; S.sys = e.logiciel || null; S.mode = e.mode || 'direct'; S.bascule = e.bascule || ''; S.freq = e.freq || 'trimestre'; S.relie = !!e.relie; S.viaPrep = !!e.viaPrep; S.prep = e.prep || null; S.debutLivres = e.debutLivres || ''; S.dateProposee = e.dateProposee || ''; S.exercice = e.exercice || ''; S.exerciceProposee = e.exerciceProposee || ''; S.exerciceSource = e.exerciceSource || ''; S.exoSource = !!e.exoSource; }

  /* ===== Données déjà en préparation : continuer sans relier la source ===== */
  function nomLogiciel(k) { for (var i = 0; i < SYS.length; i++) if (SYS[i].k === k) return SYS[i].n; return k || 'QuickBooks'; }
  function bandeauPrep(k) {
    var p = S.prep; if (!p || !p.nb) return '';
    if (k && p.logiciel && k !== p.logiciel) return '';   // étape 2 : seulement pour le logiciel extrait
    var n = nomLogiciel(p.logiciel);
    // Deux lignes d'état : la lecture de la source est-elle complète, et
    // l'importation est-elle complétée (contrôle de l'étape 7 approuvé) ?
    var lec, lecOk = false;
    switch (p.lecture) {
      case 'TERMINE': lecOk = true; lec = p.demandees ? f(L.prepLectureOk, { d: p.demandees }) : L.prepLectureOkSans; break;
      case 'PARTIEL': lec = f(L.prepLecturePartiel, { e: p.echecs, d: p.demandees }); break;
      case 'ECHEC': lec = L.prepLectureEchec; break;
      case 'INTERROMPUE': lec = L.prepLectureInterrompue; break;
      default: lec = L.prepLectureEnCours;
    }
    var av = p.approuve ? f(L.prepComplete, { p: p.approuvePar || '—', d: dateLisible(p.approuveLe) }) : L.prepIncomplete;
    var etat = '<ul class="prep-etat">' +
      '<li class="' + (lecOk ? 'ok' : 'warn') + '"><b>' + esc(L.prepLecture) + ' :</b> ' + esc(lec) + '</li>' +
      '<li class="' + (p.approuve ? 'ok' : 'warn') + '"><b>' + esc(L.prepAvancement) + ' :</b> ' + esc(av) + '</li></ul>';
    return '<div class="prep"><div><b>' + esc(L.prepTitre) + '</b><span>' + esc(f(L.prepTexte, { nb: p.nb.toLocaleString(), r: p.ressources, n: n, d: dateLisible(p.derniere) })) + '</span>' + etat + '</div>' +
      '<button class="btn" type="button" id="i2Prep" data-lecture="1">' + esc(L.prepContinuer) + '</button></div>';
  }
  function brancherPrep() {
    var b = $('i2Prep'); if (!b) return;
    b.addEventListener('click', function () {
      var ex = $('i2Exercice'), fr = $('i2Freq'), qb = $('i2ExoQbo'), donnees = {};
      if (qb && qb.checked) { donnees.exerciceQbo = '1'; donnees.freq = fr ? fr.value : S.freq; }
      else if (ex && ex.value) { donnees.exercice = ex.value; donnees.freq = fr ? fr.value : S.freq; }
      b.disabled = true;
      comptaOuvrir(L.prepTravail, L.prepTravailSous);   // fermé par vueSuivante, une fois le tableau prêt
      poster('continuerPrep', donnees).then(function (j) {
        b.disabled = false;
        if (!j || !j.ok) { comptaFermer(); return erreur(j && j.erreur); }
        prendreEtat(j.etat); vueSuivante();
      }).catch(function () { b.disabled = false; comptaFermer(); erreur(); });
    });
  }
  function erreur(msg, etape) { dire('probleme', etape || L.erreur, msg || L.erreurTexte, L.erreur, 'bad'); }

  /* ===== Étape 1 : choisir le logiciel ===== */
  function vueChoix() {
    var tuiles = SYS.map(function (s) {
      if (!s.actif) return '<button class="tile inactif" type="button" disabled aria-disabled="true" title="' + esc(L.bientotTip) + '"><span class="glyph" style="background:' + s.col + '">' + esc(s.g) + '</span><span><b>' + esc(s.n) + '</b><span class="how">' + esc(s.line) + '</span><span class="badge bientot">' + esc(L.bientot) + '</span></span></button>';
      return '<button class="tile" type="button" data-sys="' + s.k + '" data-lecture="1"><span class="glyph" style="background:' + s.col + '">' + esc(s.g) + '</span><span><b>' + esc(s.n) + '</b><span class="how">' + esc(s.line) + '</span><span class="badge ' + (s.live ? 'live' : 'file') + '">' + esc(s.live ? L.enDirect : L.parFichier) + '</span></span></button>';
    }).join('');
    TAB = null; $('i2Main').className = 'panel';
    $('i2Main').innerHTML = bandeauPrep(null) + '<h2>' + esc(L.question) + '</h2><p class="lead">' + esc(L.lead) + '</p><div class="tiles">' + tuiles + '</div><p class="note">' + esc(L.noteAutre) + '</p>';
    brancherPrep();
    Array.prototype.forEach.call($('i2Main').querySelectorAll('[data-sys]'), function (b) { b.addEventListener('click', function () { choisir(b.getAttribute('data-sys')); }); });
    S.sys = null; origine(); etapes(1); flux(false); bilan();
    dire('bonjour', L.bonjour, L.bonjourTexte, etapeN(1), '');
  }
  function choisir(k) {
    dire('travail', L.bonjour, L.enregistrement, '', '');
    poster('source', { logiciel: k }).then(function (j) {
      if (!j || !j.ok) return erreur(j && j.erreur);
      prendreEtat(j.etat); vueConnexion();
    }).catch(function () { erreur(); });
  }

  /* ===== Étape 2 : la bonne connexion selon le logiciel ===== */
  var BOUCLIER = '<svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M12 3 4 6v6c0 5 3.5 8 8 9 4.5-1 8-4 8-9V6z"/><path d="m9 12 2 2 4-4"/></svg>';
  function sur(t) { return '<div class="safe">' + BOUCLIER + '<span>' + esc(t) + '</span></div>'; }
  function li(t, d) { return '<li><span><b>' + esc(t) + '</b><span>' + esc(d) + '</span></span></li>'; }

  // Date de début d'exercice de cette visite : par défaut le 1er janvier de l'année en cours.
  var EXO_SAISIE = new Date().getFullYear() + '-01-01';
  // (T577) « Prendre la date de début d'exercice de la source » : cochée d'office
  // pour une source en direct ; le choix de la visite est gardé (null = d'office).
  var EXO_QBO = null, VEXO = {};
  // Affichage court « 1 jan 2026 » (le champ date natif suit la langue du navigateur).
  var MOIS_COURTS = {
    fr: ['jan', 'fév', 'mar', 'avr', 'mai', 'juin', 'juil', 'août', 'sep', 'oct', 'nov', 'déc'],
    en: ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'],
    es: ['ene', 'feb', 'mar', 'abr', 'may', 'jun', 'jul', 'ago', 'sep', 'oct', 'nov', 'dic']
  };
  function dateCourte(iso) {
    if (!iso) return '';
    var p = iso.split('-');
    return (+p[2]) + ' ' + (MOIS_COURTS[L.lang] || MOIS_COURTS.fr)[+p[1] - 1] + ' ' + p[0];
  }
  function sansAccent(t) { return t.toLowerCase().normalize('NFD').replace(/[̀-ͯ.]/g, ''); }
  // « 1 jan 2026 », « 1 janvier 2026 », « 3 Mar 2026 », « 2026-01-01 » → AAAA-MM-JJ ; '' si illisible.
  function lireDateCourte(t) {
    t = (t || '').trim();
    var y, mo, d, m = t.match(/^(\d{4})-(\d{1,2})-(\d{1,2})$/);
    if (m) { y = +m[1]; mo = +m[2]; d = +m[3]; }
    else {
      m = sansAccent(t).match(/^(\d{1,2})\s*([a-z]+)\s*(\d{4})$/);
      if (!m) return '';
      d = +m[1]; y = +m[3]; mo = 0;
      ['fr', 'en', 'es'].some(function (lg) {
        return MOIS_COURTS[lg].some(function (a, i) {
          a = sansAccent(a);
          if (m[2] === a || m[2].indexOf(a) === 0) { mo = i + 1; return true; }
          return false;
        });
      });
      if (!mo) return '';
    }
    var dt = new Date(y, mo - 1, d);
    if (dt.getFullYear() !== y || dt.getMonth() !== mo - 1 || dt.getDate() !== d) return '';
    return y + '-' + (mo < 10 ? '0' : '') + mo + '-' + (d < 10 ? '0' : '') + d;
  }
  function brancherExercice() {
    var tx = $('i2ExerciceTxt'), nat = $('i2Exercice'), cal = $('i2ExerciceCal');
    if (!tx || !nat) return;
    function prendre(iso) { EXO_SAISIE = S.exercice = S.bascule = iso || ''; bilan(); }
    var qb = $('i2ExoQbo');
    function selonCase() {
      var oui = !!(qb && qb.checked);
      tx.disabled = cal.disabled = oui;
      $('i2ExoAide').hidden = oui; $('i2ExoQboAide').hidden = !oui;
      if (oui) {
        tx.classList.remove('invalide');
        tx.value = S.exerciceSource ? dateCourte(S.exerciceSource) : '';
        tx.placeholder = S.exerciceSource ? '' : f(L.exerciceQboLue, VEXO);
        nat.value = S.exerciceSource || '';
        S.exercice = S.bascule = S.exerciceSource || ''; bilan();
      } else {
        tx.placeholder = '1 jan ' + new Date().getFullYear();
        tx.value = dateCourte(EXO_SAISIE); nat.value = EXO_SAISIE; prendre(EXO_SAISIE);
      }
    }
    if (qb) { qb.addEventListener('change', function () { EXO_QBO = qb.checked; selonCase(); }); selonCase(); }
    tx.addEventListener('change', function () {
      var iso = lireDateCourte(tx.value);
      nat.value = iso;
      tx.classList.toggle('invalide', !iso && tx.value.trim() !== '');
      if (iso) tx.value = dateCourte(iso);
      prendre(iso);
    });
    nat.addEventListener('change', function () {
      tx.value = dateCourte(nat.value); tx.classList.remove('invalide'); prendre(nat.value);
    });
    cal.addEventListener('click', function () {
      try { nat.showPicker(); } catch (e) { nat.focus(); nat.click(); }
    });
  }
  function vueConnexion(ditChoix) {
    var s = sysObj(); if (!s) return vueChoix();
    var h = how(), v = { n: s.n, w: s.who || s.n };
    var freq = '<div class="field"><label for="i2Freq">' + esc(L.taxes) + '</label><select id="i2Freq" data-lecture="1"><option value="trimestre">' + esc(L.trimestre) + '</option><option value="mois">' + esc(L.mois) + '</option><option value="annee">' + esc(L.annee) + '</option></select></div>';
    // La date de début de l'exercice : QuickBooks n'en a pas (seulement un mois).
    // Le champ ne reprend jamais la date du dossier précédent : 1er janvier de l'année
    // en cours, ou la date saisie pendant cette visite (EXO_SAISIE). Affiché « 1 jan 2026 » ;
    // le champ date natif (caché) porte la valeur AAAA-MM-JJ et ouvre le calendrier.
    // (T577) La case « Prendre la date de début d'exercice de la source » (sources en direct).
    VEXO = v;
    var cocheQbo = h !== 'file' && (EXO_QBO === null ? true : EXO_QBO);
    var exoQbo = h === 'file' ? '' :
      '<label class="exo-qbo"><input type="checkbox" id="i2ExoQbo"' + (cocheQbo ? ' checked' : '') + ' data-lecture="1" /><span>' + esc(f(L.exerciceQbo, v)) + '</span></label>' +
      '<small id="i2ExoQboAide" hidden>' + esc(f(S.exerciceSource ? L.exerciceQboAide : L.exerciceQboALire, v)) + '</small>';
    var exo = '<div class="field"><label for="i2ExerciceTxt">' + esc(L.exercice) + '</label><div class="exo-date">' +
      '<input type="text" id="i2ExerciceTxt" value="' + esc(dateCourte(EXO_SAISIE)) + '" placeholder="1 jan ' + new Date().getFullYear() + '" autocomplete="off" spellcheck="false" data-lecture="1" />' +
      '<button type="button" class="exo-cal" id="i2ExerciceCal" title="' + esc(L.exerciceCalendrier) + '" aria-label="' + esc(L.exerciceCalendrier) + '" data-lecture="1">' +
      '<svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><rect x="3" y="4" width="18" height="18" rx="2"/><path d="M16 2v4M8 2v4M3 10h18"/></svg></button>' +
      '<input type="date" id="i2Exercice" class="exo-natif" value="' + esc(EXO_SAISIE) + '" tabindex="-1" aria-hidden="true" data-lecture="1" /></div>' +
      '<small id="i2ExoAide">' + esc(L.exerciceAide) + '</small>' + exoQbo + '</div>';
    // Pour l'instant, pas d'import par fichiers : le lien « Je préfère déposer des
    // fichiers » (et son retour « en direct ») n'est plus offert.
    var alt = '';
    var pas = '', boite = '', titre, lead, dit, expr = 'action';
    if (h === 'oauth') {
      pas = li(f(L.oa1, v), f(L.oa1d, v)) + li(L.oa2, f(L.oa2d, v)) + li(L.oa3, L.oa3d);
      boite = exo + freq + '<button class="btn" type="button" id="i2Go" data-lecture="1">' + esc(f(L.seConnecter, v)) + '</button>' +
        '<div class="vault" id="i2Vault" hidden></div>' + sur(f(L.securiteOauth, v)) + alt;
      dit = f(L.ditOauth, v);
    } else if (h === 'agent') {
      pas = li(L.qb1, L.qb1d) + li(L.qb2, L.qb2d) + li(L.qb3, L.qb3d) + li(L.qb4, L.qb4d);
      boite = exo + freq + '<button class="btn" type="button" id="i2Go" data-lecture="1">' + esc(L.preparerLiaison) + '</button>' + sur(L.securiteQbd) + alt;
      dit = L.ditQbd;
    } else if (h === 'apikey') {
      pas = li(L.od1, L.od1d) + li(L.od2, L.od2d) + li(L.od3, L.od3d);
      boite = '<div class="field"><label for="i2Url">' + esc(L.adresseOdoo) + '</label><input id="i2Url" placeholder="https://…" autocomplete="url" data-lecture="1" /></div>' +
        '<div class="field"><label for="i2Db">' + esc(L.base) + '</label><input id="i2Db" data-lecture="1" /></div>' +
        '<div class="field"><label for="i2User">' + esc(L.utilisateur) + '</label><input id="i2User" autocomplete="username" data-lecture="1" /></div>' +
        '<div class="field"><label for="i2Key">' + esc(L.cleApi) + '</label><input id="i2Key" type="password" autocomplete="off" data-lecture="1" /></div>' +
        exo + freq + '<button class="btn" type="button" id="i2Go" data-lecture="1">' + esc(L.verifier) + '</button>' + sur(L.securiteOdoo) + alt;
      dit = L.ditOdoo;
    } else {
      pas = MODS.map(function (k) { return li(L['nom_' + k], consigneExport(s, k)); }).join('');
      boite = exo + '<div class="field"><label>' + esc(L.accepte) + '</label><small>' + esc(L.accepteAide) + '</small></div><button class="btn" type="button" id="i2Go" data-lecture="1">' + esc(L.passerFichiers) + '</button>' + sur(L.securiteFichiers) + alt;
      dit = ditChoix ? L.ditFichiersChoix : f(L.ditFichiers, v); expr = 'info';
    }
    titre = h === 'file' ? f(L.exportsTitre, v) : f(L.relierTitre, v);
    lead = h === 'file' ? L.exportsLead : L.relierLead;
    TAB = null; $('i2Main').className = 'panel';
    $('i2Main').innerHTML = bandeauPrep(s.k) + '<div class="conn"><div><h2>' + esc(titre) + '</h2><p class="lead">' + esc(lead) + '</p><ol>' + pas + '</ol></div><div class="box">' + boite + '</div></div>';
    brancherPrep();
    var fr = $('i2Freq'); if (fr) fr.value = S.freq;
    if ($('i2Exercice')) S.exercice = S.bascule = EXO_SAISIE;   // le résumé suit le champ (la case le remplace au besoin)
    brancherExercice();
    $('i2Go').addEventListener('click', aller);
    var a = $('i2Alt'); if (a) a.addEventListener('click', basculerMode);
    S.relie = false; origine(); etapes(2); flux(false); bilan();
    dire(expr, h === 'file' ? L.etape2Fichiers : L.etape2Connexion, dit, etapeN(2), '');
  }
  function reglages() {
    var fr = $('i2Freq'); if (fr) S.freq = fr.value;
    // La date de début de l'exercice est obligatoire : QuickBooks n'en donne que le mois.
    var qb = $('i2ExoQbo');
    if (qb && qb.checked) {
      // (T577) La date de la source : connue, ou lue au début de l'import.
      S.exercice = S.bascule = S.exerciceSource || ''; bilan();
      return { freq: S.freq, exercice: '', exerciceQbo: '1' };
    }
    var ex = $('i2Exercice'); S.exercice = ex ? (ex.value || '') : S.exercice;
    S.bascule = S.exercice; bilan();
    if (!S.exercice) { dire('action', L.exercice, L.exerciceAide, L.aCompleter, 'act'); var tx = $('i2ExerciceTxt'); if (tx || ex) (tx || ex).focus(); return null; }
    return { freq: S.freq, exercice: S.exercice };
  }
  function basculerMode() {
    var vers = how() === 'file' ? 'direct' : 'fichier';
    poster('mode', { mode: vers }).then(function (j) {
      if (!j || !j.ok) return erreur(j && j.erreur);
      var b = S.bascule, fq = S.freq; prendreEtat(j.etat); if (!S.bascule) S.bascule = b; S.freq = fq || S.freq;
      vueConnexion(vers === 'fichier');
    }).catch(function () { erreur(); });
  }
  function occupe(on) { var g = $('i2Go'); if (g) g.disabled = !!on; }

  function aller() {
    var r = reglages(); if (!r) return;
    var s = sysObj(), h = how(), v = { n: s.n, w: s.who || s.n };
    if (h === 'file') {
      occupe(true);
      poster('fichiers', r).then(function (j) {
        occupe(false);
        if (!j || !j.ok) return erreur(j && j.erreur, L.etape2Fichiers);
        prendreEtat(j.etat); vueSuivante();
      }).catch(function () { occupe(false); erreur(); });
      return;
    }
    if (h === 'apikey') {
      var ok = /^https:\/\/[^\s/]+\.[^\s/]+/.test(($('i2Url').value || '').trim()) && $('i2Db').value.trim() && $('i2User').value.trim() && $('i2Key').value;
      if (!ok) return dire('probleme', L.etape2Connexion, L.odooManque, L.aCompleter, 'bad');
      $('i2Key').value = '';   // la clé n'est jamais envoyée tant que la liaison Odoo n'existe pas
    }
    // Chaque import repart d'une comptabilité vide (T412) : on le dit et on
    // demande l'accord AVANT d'aller chez la source. Sans accord, rien ne part.
    if (!S.reinitOk) {
      var nomC = IMP2.compagnie || '';
      confirmerEffacement(nomC, v).then(function (oui) { if (oui) { S.reinitOk = true; aller(); } });
      return;
    }
    // OAuth : la page de connexion s'ouvre dans une petite fenêtre centrée (Apideck
    // refuse le cadre). Elle est ouverte tout de suite, pendant le clic, pour que le
    // navigateur ne la bloque pas ; son adresse arrive ensuite. La boîte « Relier »
    // garde un bouton pour la remontrer. Quand la liaison est faite, on passe à la suite.
    if (h === 'oauth') ouvrirVault('');
    occupe(true);
    dire('travail', L.etape2Connexion, L.enregistrement, L.connexion, 'run');
    poster('connexion', r).then(function (j) {
      if (!j || !j.ok || (!j.url && !j.direct)) { fermerVault(); occupe(false); return erreur(j && j.erreur, L.etape2Connexion); }
      if (j.url && !j.direct) {
        // Apideck refuse d'être affiché dans un cadre (X-Frame-Options: SAMEORIGIN) :
        // la fenêtre ouverte au clic reçoit la page de connexion ; si le navigateur l'a
        // bloquée, le bouton de la boîte « Relier » l'ouvre d'un clic.
        VAULT.v = v;
        afficherVault(!!ouvrirVault(j.url));
      } else fermerVault();
      dire('travail', L.etape2Connexion, f(L.attenteAutorisation, v), L.connexion, 'run');
      flux(true); sonder(Date.now(), ++VAULT.gen);
    }).catch(function () { fermerVault(); occupe(false); erreur(); });
  }
  /* Fenêtre de connexion Apideck (Vault) : petite fenêtre centrée sur la page,
     réutilisée d'un clic à l'autre, fermée d'elle-même une fois la source reliée. */
  var VAULT = { url: '', fen: null, v: null, gen: 0 };
  function ouvrirVault(url) {
    if (url) VAULT.url = url;
    var w = 560, ht = 740;
    var x = (window.screenX != null ? window.screenX : window.screenLeft || 0) + Math.max(0, ((window.outerWidth || screen.width) - w) / 2);
    var y = (window.screenY != null ? window.screenY : window.screenTop || 0) + Math.max(0, ((window.outerHeight || screen.height) - ht) / 2);
    try {
      if (!VAULT.fen || VAULT.fen.closed) {
        VAULT.fen = window.open('about:blank', 'connexion60Vault',
          'popup=yes,width=' + w + ',height=' + ht + ',left=' + Math.round(x) + ',top=' + Math.round(y) + ',resizable=yes,scrollbars=yes');
        if (VAULT.fen && !VAULT.url) {
          // En attendant l'adresse de la connexion : un mot plutôt qu'une page blanche
          VAULT.fen.document.write('<!DOCTYPE html><meta charset="utf-8"><title>60Sec</title>' +
            '<body style="margin:0;height:100vh;display:flex;align-items:center;justify-content:center;font:15px system-ui,Segoe UI,Arial;color:#44536E;background:#f6f8fb">' +
            esc(L.vaultChargement) + '</body>');
          VAULT.fen.document.close();
        }
      }
      if (VAULT.fen && url) VAULT.fen.location.replace(url);
      if (VAULT.fen) VAULT.fen.focus();
    } catch (e) { VAULT.fen = null; }
    return VAULT.fen;
  }
  function afficherVault(ouverte) {
    var zone = $('i2Vault'); if (!zone) return;
    var v = VAULT.v || {};
    zone.innerHTML = '<div class="vault-ong"><span class="vault-ico" aria-hidden="true">' +
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><rect x="3" y="4" width="18" height="16" rx="2"/><path d="M3 9h18"/><rect x="9" y="12" width="6" height="5" rx="1"/><path d="M10.5 12v-1a1.5 1.5 0 0 1 3 0v1"/></svg></span>' +
      '<div><p>' + esc(f(ouverte ? L.vaultOuvert : L.vaultBloque, v)) + '</p>' +
      // Chaque bouton dit à quoi il sert : ramener la fenêtre cachée, ou repartir à neuf.
      '<div class="vault-choix">' +
        (ouverte ? '<div class="vault-opt"><button type="button" class="btn ghost" id="i2VaultBtn">' + esc(f(L.vaultRemontrer, v)) + '</button>' +
          '<span>' + esc(f(L.vaultRemontrerAide, v)) + '</span></div>' : '') +
        '<div class="vault-opt"><button type="button" class="btn" id="i2VaultNeuf">' + esc(f(L.vaultRelancer, v)) + '</button>' +
          '<span>' + esc(f(L.vaultRelancerAide, v)) + '</span></div></div></div></div>';
    zone.hidden = false;
    if ($('i2VaultBtn')) $('i2VaultBtn').addEventListener('click', function () { afficherVault(!!ouvrirVault('')); });
    $('i2VaultNeuf').addEventListener('click', relancerConnexion);
  }
  /* « Rouvrir la connexion » : fenêtre fermée trop tôt, ou délai de 5 minutes passé.
     Une connexion neuve (nouvelle adresse chez l'éditeur), l'attente repart de zéro. */
  function relancerConnexion() {
    VAULT.gen++;          // arrête l'attente en cours
    fermerVault();
    occupe(false); flux(false);
    aller();              // l'accord d'effacement déjà donné n'est pas redemandé
  }
  function fermerVault() {
    try { if (VAULT.fen && !VAULT.fen.closed) VAULT.fen.close(); } catch (e) { }
    VAULT.fen = null; VAULT.url = '';
  }
  /* La source reliée : on lit ses données (fil de fond), puis le tableau. */
  function extraire() {
    var s = sysObj() || {}, titre = f(L.extraction, { n: s.n || '' });
    fermerVault();
    var zone = $('i2Vault'); if (zone) { zone.innerHTML = ''; zone.hidden = true; }
    occupe(true); flux(true);
    dire('travail', titre, L.enregistrement, L.connexion, 'run');
    lecOuvrir(titre);
    poster('extraire', { reinit: S.reinitOk ? '1' : '' }).then(function (j) {
      S.reinitOk = false;
      if (!j || !j.ok || !j.run) { lecFermer(); occupe(false); flux(false); return erreur(j && j.erreur, titre); }
      suivreExtraction(j.run, titre);
    }).catch(function () { lecFermer(); occupe(false); flux(false); erreur(); });
  }
  function suivreExtraction(run, titre) {
    fetch('ApideckEtat.ashx?run=' + encodeURIComponent(run), { credentials: 'same-origin', cache: 'no-store' })
      .then(function (r) { return r.json(); })
      .then(function (e) {
        if (!e || e.erreur) { lecFermer(); occupe(false); flux(false); return erreur(e && e.erreur, titre); }
        if (e.statut === 'EN_COURS') {
          dire('travail', titre, f(L.extractionProgres, { 0: e.lues, 1: e.demandees, 2: e.progression || '' }), L.connexion, 'run');
          lecMaj(e, false);
          return setTimeout(function () { suivreExtraction(run, titre); }, 2000);
        }
        occupe(false); flux(false);
        vueSuivante();
        var fin = f(L.extractionFin, { 0: (e.total || 0).toLocaleString(), 1: e.echecs || 0 }) + (e.note ? ' ' + e.note : '');
        dire(e.echecs > 0 ? 'info' : 'regle', titre, fin, L.t3Fait, e.echecs > 0 ? '' : 'ok');
        lecMaj(e, true, fin);
      })
      .catch(function () { setTimeout(function () { suivreExtraction(run, titre); }, 3000); });
  }

  /* La fenêtre de lecture (version B) : par-dessus la page pendant l'extraction.
     En tête, l'anneau des ressources lues et le fil des six groupes ; au centre,
     le projecteur sur la ressource en cours (avec ses documents quand elle se lit
     document par document) ; dessous, une tuile par ressource : en cours (jaune,
     agrandie), lue (verte, avec son nombre d'enregistrements), en échec (rouge,
     raison au survol), à lire (pointillés) ; au pied, les compteurs en direct. */
  var LEC = null;
  function lecGroupes() {
    var g = [];
    (L.lecRessources || []).forEach(function (r) { if (!g.some(function (x) { return x.g === r.g; })) g.push({ g: r.g, c: r.c || r.g }); });
    return g;
  }
  function lecDuGroupe(g) { return (L.lecRessources || []).filter(function (r) { return r.g === g; }); }
  function lecOuvrir(titre) {
    lecFermer();
    var res = L.lecRessources || [], grs = lecGroupes(), n = (sysObj() || {}).n || '';
    var fil = grs.map(function (g, i) {
      return '<div class="etape" data-i="' + i + '"><div class="pastille">' + (i + 1) + '</div><span>' + esc(g.c) + '</span><small>0/' + lecDuGroupe(g.g).length + '</small></div>';
    }).join('');
    var corps = grs.map(function (g, i) {
      return '<div class="bloc" data-i="' + i + '"><h4>' + esc(g.g) + ' <em></em></h4><div class="tuiles">' +
        lecDuGroupe(g.g).map(function (r) {
          return '<div class="tuile att" data-cle="' + esc(r.cle) + '" title="' + esc(r.l) + '"><span class="n">' + esc(r.l) + '</span><span class="c">' + esc(L.lecALire) + '</span></div>';
        }).join('') + '</div></div>';
    }).join('');
    var v = document.createElement('div');
    v.className = 'fenLec';
    v.innerHTML = '<div class="fen" role="dialog" aria-modal="true" aria-labelledby="lecTitre">' +
      '<div class="tete"><div class="haut">' +
        '<div class="anneau"><svg width="84" height="84" viewBox="0 0 84 84" aria-hidden="true"><circle class="fondA" cx="42" cy="42" r="36" fill="none" stroke-width="8"/><circle class="arc" cx="42" cy="42" r="36" fill="none" stroke-width="8"/></svg>' +
        '<div class="chiffre"><b>0</b><small>' + esc(f(L.lecSur, { 0: res.length })) + '</small></div></div>' +
        '<div class="titre"><h2 id="lecTitre">' + esc(titre) + '</h2><p>' + esc(L.lecSous) + '</p><span class="cadenas">🔒 ' + esc(f(L.lecCadenas, { n: n })) + '</span></div>' +
      '</div><div class="fil">' + fil + '</div></div>' +
      '<div class="projecteur" aria-live="polite"><span class="av">' + AV('travail', 56) + '</span><div class="quoi">' +
        '<div class="etiq">' + esc(L.lecEnCours) + '</div><div class="nom">' + esc(L.lecDemarre) + '</div><div class="ou"></div>' +
        '<div class="jauge indet"><i></i></div><div class="doc"></div></div></div>' +
      '<div class="corps">' + corps + '</div>' +
      '<div class="pied">' +
        '<div class="compteur"><b class="kEnr">0</b><span>' + esc(L.lecEnrLus) + '</span></div>' +
        '<div class="compteur ko"><b class="kKo">0</b><span>' + esc(L.lecEchecs) + '</span></div>' +
        '<div class="compteur"><b class="kTemps">0 s</b><span>' + esc(L.lecEcoule) + '</span></div>' +
        '<div class="espace"></div><span class="note">' + esc(L.lecNote) + '</span>' +
        '<button type="button" class="btn" hidden>' + esc(L.lecContinuer) + '</button></div></div>';
    var circ = 2 * Math.PI * 36, arc = v.querySelector('.arc');
    arc.style.strokeDasharray = circ; arc.style.strokeDashoffset = circ;
    v.querySelector('.pied .btn').addEventListener('click', lecFermer);
    $('imp2').appendChild(v);
    LEC = { el: v, debut: Date.now(), circ: circ, fini: false };
    LEC.horloge = setInterval(lecTemps, 1000);
  }
  function lecTemps() {
    if (!LEC || LEC.fini) return;
    var s = Math.round((Date.now() - LEC.debut) / 1000);
    LEC.el.querySelector('.kTemps').textContent = s < 60 ? s + ' s' : Math.floor(s / 60) + ' min ' + (s % 60) + ' s';
  }
  function lecFermer() { if (LEC) { clearInterval(LEC.horloge); LEC.el.remove(); LEC = null; } }
  /* Le popup de fin : « terminée avec succès » (ou le nombre d'échecs), les
     enregistrements lus, le temps écoulé et les ressources lues. « Continuer »
     ferme tout ; « Voir le détail » laisse la fenêtre de lecture et son bilan. */
  function lecSucces(e, lues, total) {
    if (!LEC) return;
    var s = Math.round((Date.now() - LEC.debut) / 1000), duree = s < 60 ? s + ' s' : Math.floor(s / 60) + ' min ' + (s % 60) + ' s';
    var ko = (e.echecs || 0) > 0, n = (sysObj() || {}).n || '';
    var d = document.createElement('div');
    d.className = 'lecFin' + (ko ? ' ko' : '');
    d.innerHTML = '<div class="carteFin" role="alertdialog" aria-modal="true" aria-labelledby="lecFinTitre">' +
      '<div class="coche" aria-hidden="true">' + (ko ? '!' : '✓') + '</div>' +
      '<h3 id="lecFinTitre">' + esc(ko ? f(L.lecSuccesKo, { 0: e.echecs }) : L.lecSucces) + '</h3>' +
      '<p>' + esc(ko ? L.lecSuccesKoSous : f(L.lecSuccesSous, { n: n })) + '</p>' +
      '<div class="chiffresFin">' +
        '<div><b>' + Number(e.total || 0).toLocaleString() + '</b><span>' + esc(L.lecEnrLus) + '</span></div>' +
        '<div><b>' + esc(duree) + '</b><span>' + esc(L.lecEcoule) + '</span></div>' +
        '<div><b>' + lues + '/' + total + '</b><span>' + esc(L.lecRessLues) + '</span></div>' +
      '</div>' +
      '<div class="suite"><span class="num">2</span><div><b>' + esc(L.lecSuite) + '</b><span>' + esc(L.lecSuiteTexte) + '</span></div></div>' +
      '<div class="boutons"><button type="button" class="btn ghost tableau">' + esc(L.lecAuTableau) + '</button>' +
      '<button type="button" class="btn continuer">' + esc(L.lecDecider) + ' →</button></div>' +
      '<button type="button" class="lien voir">' + esc(L.lecVoirDetail) + '</button></div>';
    d.querySelector('.tableau').addEventListener('click', lecFermer);
    d.querySelector('.continuer').addEventListener('click', function () { lecFermer(); ouvrirPlanApresChargement(); });
    d.querySelector('.voir').addEventListener('click', function () { d.remove(); var b = LEC && LEC.el.querySelector('.pied .btn'); if (b) b.focus(); });
    LEC.el.querySelector('.fen').appendChild(d);
    d.querySelector('.continuer').focus();
  }
  function lecMaj(e, fini, texteFin) {
    if (!LEC) return;
    var v = LEC.el, res = L.lecRessources || [], faits = {}, cour = null, iCour = -1, enr = 0;
    (e.lignes || []).forEach(function (l) { faits[l.cle] = l; if (l.reussie) enr += Number(l.nb || 0); });
    Array.prototype.forEach.call(v.querySelectorAll('.tuile'), function (t) {
      var cle = t.getAttribute('data-cle'), l = faits[cle], c = t.querySelector('.c'), nom = t.querySelector('.n').textContent;
      if (l) {
        t.className = 'tuile ' + (l.reussie ? 'ok' : 'ko');
        c.textContent = l.reussie ? f(L.lecEnr, { 0: Number(l.nb || 0).toLocaleString() }) : L.lecEchec;
        t.title = nom + (l.erreur ? ' : ' + l.erreur : '');
      } else if (!fini && !cour) {
        res.forEach(function (r, i) { if (r.cle === cle) { cour = r; iCour = i; } });
        t.className = 'tuile run'; c.textContent = L.lecLecture;
      } else {
        t.className = 'tuile ' + (fini ? 'saut' : 'att'); c.textContent = fini ? L.lecSaute : L.lecALire;
      }
    });
    var lues = Object.keys(faits).length, total = res.length;
    v.querySelector('.anneau b').textContent = lues;
    v.querySelector('.arc').style.strokeDashoffset = LEC.circ * (1 - (fini ? 1 : lues / Math.max(total, 1)));
    v.querySelector('.kEnr').textContent = Number(fini && e.total ? e.total : enr).toLocaleString();
    v.querySelector('.kKo').textContent = e.echecs || 0;
    lecGroupes().forEach(function (g, i) {
      var liste = lecDuGroupe(g.g), lus = liste.filter(function (r) { return faits[r.cle]; });
      var ko = lus.some(function (r) { return !faits[r.cle].reussie; });
      var enCours = !!cour && cour.g === g.g, fait = lus.length === liste.length;
      var et = v.querySelector('.etape[data-i="' + i + '"]'), b = v.querySelector('.bloc[data-i="' + i + '"]');
      et.className = 'etape' + (fait ? ' fait' : '') + (enCours ? ' encours' : '') + (fait && ko ? ' ko' : '');
      et.querySelector('.pastille').textContent = fait ? (ko ? '!' : '✓') : (i + 1);
      et.querySelector('small').textContent = lus.length + '/' + liste.length;
      b.querySelector('h4 em').textContent = f(L.lecSurN, { 0: lus.length, 1: liste.length });
      b.className = 'bloc' + (!fini && cour && !enCours && !fait ? ' loin' : '');
    });
    var p = v.querySelector('.projecteur'), j = p.querySelector('.jauge');
    if (fini) {
      lecTemps(); LEC.fini = true;
      v.querySelector('.anneau').classList.add('fini');
      p.className = 'projecteur fini' + (e.echecs > 0 ? ' ko' : '');
      p.querySelector('.av').innerHTML = AV(e.echecs > 0 ? 'info' : 'regle', 56);
      p.querySelector('.etiq').textContent = L.lecTerminee;
      p.querySelector('.nom').textContent = f(L.lecTotal, { 0: Number(e.total || 0).toLocaleString() });
      p.querySelector('.ou').textContent = texteFin || '';
      j.className = 'jauge'; j.firstChild.style.width = '100%';
      p.querySelector('.doc').textContent = '';
      v.querySelector('.pied .note').hidden = true;
      var bt = v.querySelector('.pied .btn'); bt.hidden = false;
      lecSucces(e, lues, total);
      return;
    }
    if (!cour) return;
    p.querySelector('.nom').textContent = cour.l;
    p.querySelector('.ou').textContent = f(L.lecOu, { g: cour.g, 0: iCour + 1, 1: total });
    var st = e.sousTotal > 0;
    j.className = 'jauge' + (st ? '' : ' indet');
    j.firstChild.style.width = st ? Math.min(100, Math.round(e.sousFait * 100 / e.sousTotal)) + '%' : '';
    p.querySelector('.doc').textContent = st ? f(L.lecDocs, { 0: e.sousFait, 1: e.sousTotal }) : '';
    var tu = v.querySelector('.tuile.run'), corps = v.querySelector('.corps'), y = tu.offsetTop - corps.offsetTop;
    if (y < corps.scrollTop || y > corps.scrollTop + corps.clientHeight - 70) corps.scrollTo({ top: Math.max(0, y - corps.clientHeight / 3), behavior: 'smooth' });
  }
  // gen : chaque connexion relancée (« Rouvrir la connexion ») arrête l'attente précédente.
  function sonder(debut, gen) {
    if (gen !== VAULT.gen) return;
    if (Date.now() - debut > 300000) {
      occupe(false); flux(false);
      if (VAULT.v) afficherVault(true);   // le bouton « Rouvrir la connexion » reste offert
      return dire('pause', L.etape2Connexion, L.pasRecu, L.enAttente, '');
    }
    poster('etatConnexion').then(function (j) {
      if (gen !== VAULT.gen) return;
      if (j && j.ok && j.statut === 'connecte') { prendreEtat(j.etat); return extraire(); }
      if (j && !j.ok) { occupe(false); flux(false); return erreur(j.erreur, L.etape2Connexion); }
      setTimeout(function () { sonder(debut, gen); }, 2000);
    }).catch(function () { setTimeout(function () { sonder(debut, gen); }, 2000); });
  }

  /* ===== Étape 3 : le tableau des imports, une fois la source reliée ===== */
  var ICO = {
    plan: '<path d="M4 5h16M4 12h16M4 19h10"/><circle cx="18" cy="19" r="2"/>',
    lien: '<path d="M10 14a4 4 0 0 0 5.7 0l3-3a4 4 0 0 0-5.7-5.7l-1 1"/><path d="M14 10a4 4 0 0 0-5.7 0l-3 3a4 4 0 0 0 5.7 5.7l1-1"/>',
    balance: '<path d="M12 3v18M5 7h14M5 7l-3 7a3 3 0 0 0 6 0zM19 7l-3 7a3 3 0 0 0 6 0z"/>',
    clients: '<circle cx="12" cy="8" r="4"/><path d="M4 21a8 8 0 0 1 16 0"/>',
    fournisseurs: '<path d="M3 7h11v9H3zM14 10h4l3 3v3h-7z"/><circle cx="7" cy="18" r="2"/><circle cx="17" cy="18" r="2"/>',
    produits: '<path d="M12 3 3 8l9 5 9-5zM3 8v8l9 5 9-5V8"/>',
    factures: '<path d="M6 3h9l4 4v14H6z"/><path d="M9 11h7M9 15h7"/>',
    taxes: '<path d="M19 5 5 19"/><circle cx="7" cy="7" r="2.5"/><circle cx="17" cy="17" r="2.5"/>',
    reglements: '<path d="M7 7h13l-3-3M17 17H4l3 3"/>',
    rapprochement: '<path d="M3 10h18M5 10v8M9 10v8M15 10v8M19 10v8M3 21h18M12 3l9 5H3z"/>',
    comptesbanque: '<rect x="2" y="5" width="20" height="14" rx="2"/><path d="M2 10h20M6 15h4"/>',
    rapportstaxes: '<path d="M6 3h9l4 4v14H6z"/><path d="M9 17l6-6"/><circle cx="9.5" cy="11.5" r="1"/><circle cx="14.5" cy="16.5" r="1"/>',
    paie: '<circle cx="12" cy="12" r="9"/><path d="M15 9.5c-.5-1-1.6-1.5-3-1.5-1.7 0-3 .8-3 2s1.3 1.7 3 2 3 .8 3 2-1.3 2-3 2c-1.4 0-2.5-.5-3-1.5M12 6v2M12 16v2"/>',
    tiers: '<path d="M4 21V5l8-3v19M12 9h8v12M7 8h2M7 12h2M7 16h2M2 21h20"/><circle cx="17" cy="13" r="2"/><path d="M14 19a3 3 0 0 1 6 0"/>',
    controle: '<path d="M9 11l3 3 8-8"/><path d="M20 12v7a2 2 0 0 1-2 2H6a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2h9"/>',
    societe: '<path d="M4 21V5l8-3v19M12 9h8v12M7 8h2M7 12h2M7 16h2M15 13h2M15 17h2M2 21h20"/>'
  };
  var GROUPES = { 3: ['tiers'], 4: ['plan'], 5: ['produits', 'factures'], 6: ['balance', 'comptesbanque', 'reglements', 'rapprochement', 'taxes', 'rapportstaxes', 'paie'] };
  var TAB = null;

  /* Popup « 60 comptabilise vos données » : ouvert pendant que le tableau se relit
     après le plan comptable terminé (le serveur crée produits et factures et les
     comptabilise), fermé dès la réponse — au moins 0,8 s pour ne pas clignoter. */
  var COMPTA = null;
  function comptaOuvrir(titre, sous) {   // sans texte : « 60 comptabilise vos données »
    comptaFermer();
    var v = document.createElement('div');
    v.className = 'fenCompta';
    v.innerHTML = '<div class="fen" role="dialog" aria-modal="true" aria-labelledby="comptaTitre" aria-busy="true">' +
      '<div class="tete"><div class="roue" aria-hidden="true"></div><h2 id="comptaTitre">' + esc(titre || L.comptaTitre) + '</h2></div>' +
      '<div class="corps">' + esc(sous || L.comptaSous) + '<b>' + esc(L.comptaNePas) + '</b><div class="temps">0 s</div></div></div>';
    $('imp2').appendChild(v);
    var t0 = Date.now();
    COMPTA = { el: v, t0: t0, horloge: setInterval(function () { var s = Math.round((Date.now() - t0) / 1000); v.querySelector('.temps').textContent = (s >= 60 ? Math.floor(s / 60) + ' min ' : '') + (s % 60) + ' s'; }, 1000) };
  }
  function comptaFermer() {
    if (!COMPTA) return;
    var c = COMPTA; COMPTA = null;
    setTimeout(function () { clearInterval(c.horloge); if (c.el.parentNode) c.el.parentNode.removeChild(c.el); }, Math.max(0, 800 - (Date.now() - c.t0)));
  }

  /* La lecture finie, « Continuer : décider les comptes » : une fois le tableau
     relu (l'arrivée au tableau lie d'abord les comptes sûrs), ouvre l'écran de la
     carte « Plan comptable » — Décider un par un, ou Créer les comptes marqués. */
  var CHARGE = Promise.resolve();
  function ouvrirPlanApresChargement() {
    CHARGE.then(function () {
      var c = TAB && (TAB.cartes || []).filter(function (x) { return x.k === 'plan'; })[0];
      var b = c && c.bouton;
      if (b && b.op === 'fenetre' && b.actif && b.url) ouvrirFenetre(b.url);
    });
  }

  function vueSuivante(compta) {
    var s = sysObj(); if (!s) { comptaFermer(); return vueChoix(); }
    S.relie = true; origine(); flux(false); bilan();
    $('i2Main').className = 'panel board';
    if (!TAB) { etapes(3); dire('travail', etapeN(3), L.t3Charge, '', 'run'); }
    if (compta === true) comptaOuvrir();
    CHARGE = poster('tableau').then(function (j) {
      comptaFermer();
      if (!j || !j.ok) return erreur(j && j.erreur, etapeN(3));
      TAB = j.tableau; rendreTableau();
      if (compta === true) CTLP.then(function (c) { if (c && c.aRegarder > 0 && !c.approbation) ouvrirControle(); else toutPret(); });
    }).catch(function () { comptaFermer(); erreur(null, etapeN(3)); });
  }

  /* Après « 60 comptabilise vos données » : si toutes les cartes sont faites
     (ou n'ont rien à faire), un popup dit que tout est prêt ; « Commençons »
     mène au tableau de bord de l'application. */
  function toutPret() {
    var cartes = (TAB && TAB.cartes) || [];
    if (!cartes.length || cartes.some(function (c) { return c.etat !== 'fait' && c.etat !== 'vide'; })) return;
    if (document.querySelector('#imp2 .fenPret')) return;
    var v = document.createElement('div');
    v.className = 'fenPret';
    v.innerHTML = '<div class="cartePret" role="dialog" aria-modal="true" aria-labelledby="i2PretTitre">' +
      '<div class="tetePret" title="' + esc(L.t3Deplacer) + '"><span class="poigneePret" aria-hidden="true">⠿</span><div class="coche" aria-hidden="true">✓</div>' +
      '<h3 id="i2PretTitre">' + esc(L.pretTitre) + '</h3></div>' +
      '<p>' + esc(f(L.pretTexte, { 0: IMP2.compagnie || '' })) + '</p>' +
      '<div class="chiffresPret"><div><b>' + cartes.length + '/' + cartes.length + '</b><span>' + esc(L.pretImports) + '</span></div>' +
      '<div><b>' + (TAB.enregistrements || 0).toLocaleString() + '</b><span>' + esc(L.pretEnreg) + '</span></div></div>' +
      '<button type="button" class="btn commencons">' + esc(L.pretBouton) + ' →</button></div>';
    function echap(e) { if (e.key === 'Escape') { e.stopPropagation(); fermer(); } }
    function fermer() { document.removeEventListener('keydown', echap, true); if (v.parentNode) v.parentNode.removeChild(v); }
    v.querySelector('.commencons').addEventListener('click', function () { fermer(); location.href = 'Default.aspx'; });
    document.addEventListener('keydown', echap, true);
    $('imp2').appendChild(v);
    deplacable(v, v.querySelector('.cartePret'), v.querySelector('.tetePret'));
    v.querySelector('.commencons').focus();
  }

  /* L'aide d'une carte (c.aide), dans un popup : ce qui reste à faire, puis l'explication.
     Échap, ✕, clic à côté ou le bouton du bas le ferment. */
  function ouvrirAideCarte(c, retour) {
    var a = c.aide, v = document.createElement('div');
    v.className = 'fenCtl aide';
    v.innerHTML = '<div class="fen" role="dialog" aria-modal="true" aria-labelledby="acTitre">' +
      '<div class="tete"><div class="ico" aria-hidden="true">?</div><div><h2 id="acTitre">' + esc(a.titre) + '</h2><p>' + esc(c.no + '. ' + c.titre) + '</p></div>' +
      '<button type="button" class="x" aria-label="' + esc(L.cfFermer) + '">✕</button></div><div class="corps">' +
      (a.reste && a.reste.length ? '<div class="reste"><h3>' + esc(a.resteTitre) + '</h3>' + a.reste.map(function (p) { return '<p>' + esc(p) + '</p>'; }).join('') + '</div>' : '') +
      (a.exemples && a.exemples.length ? '<div class="ex"><h3>' + esc(a.exTitre) + '</h3>' + a.exemples.map(function (x) {
        return '<div class="cas"><p class="doc"><b>' + esc(x.t) + '</b>' + (x.nb ? '<span>' + esc(x.nb) + '</span>' : '') + '</p><p class="det">' + esc(x.d) + '</p>' +
          '<p><b>' + esc(a.exPourquoi) + '</b> ' + esc(x.pourquoi) + '</p><p><b>' + esc(a.exFaire) + '</b> ' + esc(x.faire) + '</p>' +
          (x.url ? '<p><a href="' + esc(x.url) + '">' + esc(x.lien) + ' →</a></p>' : '') + '</div>'; }).join('') + '</div>' : '') +
      (a.points || []).map(function (p) { return '<div class="pt"><h3>' + esc(p.t) + '</h3><p>' + esc(p.d) + '</p></div>'; }).join('') +
      '</div><div class="pied"><button type="button" class="btn fermerAide">' + esc(L.cfFermer) + '</button></div></div>';
    var fermer = function () { document.removeEventListener('keydown', clavier, true); v.remove(); if (retour) retour.focus(); };
    var clavier = function (e) { if (e.key === 'Escape') { e.stopPropagation(); fermer(); } };
    v.querySelector('.x').addEventListener('click', fermer);
    v.querySelector('.fermerAide').addEventListener('click', fermer);
    v.addEventListener('click', function (e) { if (e.target === v) fermer(); });
    document.addEventListener('keydown', clavier, true);
    $('imp2').appendChild(v);
    v.querySelector('.fermerAide').focus();
  }

  /* T541 : la liste des documents de la reprise encore non comptabilisés (op=nonCompta),
     dans un popup : document, tiers, date, montant, pourquoi et quoi faire, lien vers la pièce. */
  function ouvrirNonCompta(retour) {
    if (retour) retour.disabled = true;
    poster('nonCompta').then(function (j) {
      if (retour) retour.disabled = false;
      if (!j || !j.ok) { showAppMessage((j && j.erreur) || L.ctlErreur); return; }
      var v = document.createElement('div');
      v.className = 'fenCtl aide nc';
      var lignes = (j.docs || []).map(function (d) {
        return '<tr><td><b>' + esc(d.genre) + (d.no ? ' « ' + esc(d.no) + ' »' : '') + '</b>' +
          '<a class="g" href="' + esc(d.url) + '" target="_blank" rel="noopener">' + esc(j.ouvrir) + ' ↗</a></td>' +
          '<td>' + esc(d.tiers) + '</td><td>' + esc(d.jour) + '</td><td class="m">' + esc(d.montant) + '</td>' +
          '<td>' + esc(d.pourquoi) + '<div class="f"><b>→</b> ' + esc(d.faire) + '</div>' +
          (d.comptes ? '<div class="f"><a href="CorrespondanceComptes.aspx">' + esc(j.lienComptes) + ' →</a></div>' : '') + '</td></tr>';
      }).join('');
      v.innerHTML = '<div class="fen" role="dialog" aria-modal="true" aria-labelledby="ncTitre">' +
        '<div class="tete"><div class="ico" aria-hidden="true">!</div><div><h2 id="ncTitre">' + esc(j.titre) + '</h2><p>' + esc(j.sous) + '</p></div>' +
        '<button type="button" class="x" aria-label="' + esc(j.fermer) + '">✕</button></div><div class="corps">' +
        (lignes ? '<table class="ncTab"><thead><tr><th>' + esc(j.colDoc) + '</th><th>' + esc(j.colTiers) + '</th><th>' + esc(j.colDate) + '</th><th>' + esc(j.colMontant) + '</th><th>' + esc(j.colRaison) + '</th></tr></thead><tbody>' + lignes + '</tbody></table>'
                : '<p>' + esc(j.vide) + '</p>') +
        '</div><div class="pied"><button type="button" class="btn fermerAide">' + esc(j.fermer) + '</button></div></div>';
      var fermer = function () { document.removeEventListener('keydown', clavier, true); v.remove(); if (retour) retour.focus(); };
      var clavier = function (e) { if (e.key === 'Escape') { e.stopPropagation(); fermer(); } };
      v.querySelector('.x').addEventListener('click', fermer);
      v.querySelector('.fermerAide').addEventListener('click', fermer);
      // Un clic à côté ne ferme pas la liste : seuls ✕, Échap et « Fermer » la ferment.
      document.addEventListener('keydown', clavier, true);
      $('imp2').appendChild(v);
      v.querySelector('.fermerAide').focus();
    }).catch(function () { if (retour) retour.disabled = false; showAppMessage(L.ctlErreur); });
  }

  /* T546 : « Voir les données importées » d'une carte (op=donnees, s1165, lecture seule) :
     chaque élément lu dans la source et son état dans 60secondes, filtrable, imprimable. */
  var DON_K = { tiers: 1, plan: 1, produits: 1, factures: 1, balance: 1, comptesbanque: 1, reglements: 1, rapprochement: 1, taxes: 1, rapportstaxes: 1, paie: 1 };
  function ouvrirDonnees(c, retour) {
    if (!c) return;
    if (retour) retour.disabled = true;
    // Indicateur : la liste peut prendre quelques secondes (des milliers de lignes).
    var attente = document.createElement('div');
    attente.className = 'fenCtl aide nc don attente';
    attente.innerHTML = '<div class="fen" role="status" aria-live="polite"><div class="donAttente"><span class="rond" aria-hidden="true"></span>' +
      '<b>' + esc(L.donChargement) + '</b><small>' + esc(c.no + '. ' + c.titre) + '</small></div></div>';
    $('imp2').appendChild(attente);
    poster('donnees', { k: c.k }).then(function (j) {
      attente.remove();
      if (retour) retour.disabled = false;
      if (!j || !j.ok) { showAppMessage((j && j.erreur) || L.ctlErreur); return; }
      var titre = c.no + '. ' + c.titre;
      var tete = '<tr>' + (j.avecGroupe ? '<th>' + esc(j.colGroupe) + '</th>' : '') + '<th>' + esc(j.colElement) + '</th>' +
        (j.avecDate ? '<th>' + esc(j.colDate) + '</th>' : '') + (j.avecMontant ? '<th>' + esc(j.colMontant) + '</th>' : '') + '<th>' + esc(j.colEtat) + '</th></tr>';
      var lignes = (j.lignes || []).map(function (d) {
        var lienDoc = function (t) { return '<a class="lienCat" href="' + esc(d.u) + '" target="_blank" rel="noopener">' + esc(t) + '</a>'; };
        return '<tr>' + (j.avecGroupe ? '<td>' + (d.u ? lienDoc(d.g) : esc(d.g)) + '</td>' : '') +
          '<td><b>' + (d.u && !j.avecGroupe && !d.nl ? lienDoc(d.e) : esc(d.e)) + '</b>' + (d.d ? '<span class="g">' + esc(d.d) + '</span>' : '') +
          (d.sid ? '<button type="button" class="lienSrc" data-sid="' + d.sid + '">' + esc(f(L.psVoir, { 0: NOMSRC_QBO() })) + '</button>' : '') + '</td>' +
          (j.avecDate ? '<td>' + esc(d.j) + '</td>' : '') + (j.avecMontant ? '<td class="m">' + esc(d.m) + '</td>' : '') +
          '<td><span class="et ' + esc(d.c) + '">' + esc(d.et) + '</span>' + (d.n ? '<div class="f">' + esc(d.n) + (d.nl ? (d.u ? lienDoc(d.nl) : esc(d.nl)) : '') + '</div>' : '') + '</td></tr>';
      }).join('');
      var res = '<div class="donRes">' + (j.resume || []).map(function (x) { return '<span class="' + esc(x.c) + '">' + esc(x.t) + '</span>'; }).join('') + '</div>';
      var v = document.createElement('div');
      v.className = 'fenCtl aide nc don';
      v.innerHTML = '<div class="fen" role="dialog" aria-modal="true" aria-labelledby="donTitre">' +
        '<div class="tete"><div class="ico" aria-hidden="true">≡</div><div><h2 id="donTitre">' + esc(j.titre + ' — ' + titre) + '</h2><p>' + esc(j.sous) + '</p></div>' +
        '<button type="button" class="x" aria-label="' + esc(j.fermer) + '">✕</button></div><div class="corps">' +
        (lignes ? res + '<input type="search" class="donFiltre" placeholder="' + esc(L.filtrer) + '" aria-label="' + esc(L.filtrer) + '" />' +
                  '<table class="ncTab"><thead>' + tete + '</thead><tbody>' + lignes + '</tbody></table>'
                : '<p>' + esc(j.vide) + '</p>') +
        '</div><div class="pied"><button type="button" class="btn ghost imprimerDon"' + (lignes ? '' : ' disabled') + '>' + esc(j.imprimer) + '</button>' +
        '<button type="button" class="btn fermerAide">' + esc(j.fermer) + '</button></div></div>';
      var fermer = function () { document.removeEventListener('keydown', clavier, true); v.remove(); if (retour) retour.focus(); };
      var clavier = function (e) { if (e.key === 'Escape') { var tous = document.querySelectorAll('#imp2 .fenCtl'); if (tous[tous.length - 1] !== v) return; e.stopPropagation(); fermer(); } };
      v.querySelector('.x').addEventListener('click', fermer);
      v.querySelector('.fermerAide').addEventListener('click', fermer);
      // Un clic à côté ne ferme pas la liste : seuls ✕, Échap et « Fermer » la ferment.
      var filtre = v.querySelector('.donFiltre');
      if (filtre) filtre.addEventListener('input', function () {
        var q = filtre.value.trim().toLowerCase();
        Array.prototype.forEach.call(v.querySelectorAll('.ncTab tbody tr'), function (tr) { tr.style.display = !q || tr.textContent.toLowerCase().indexOf(q) >= 0 ? '' : 'none'; });
      });
      v.querySelector('.imprimerDon').addEventListener('click', function () { imprimerDonnees(v, j, titre); });
      v.querySelector('.corps').addEventListener('click', function (e) {
        var b = e.target.closest && e.target.closest('.lienSrc');
        if (b) ouvrirPieceSource(+b.getAttribute('data-sid'), b, c.k);
      });
      document.addEventListener('keydown', clavier, true);
      $('imp2').appendChild(v);
      v.querySelector('.fermerAide').focus();
    }).catch(function () { attente.remove(); if (retour) retour.disabled = false; showAppMessage(L.ctlErreur); });
  }
  /* L'impression : les lignes visibles (le filtre s'applique), dans une page à part. */
  function imprimerDonnees(v, j, titre) {
    var tab = v.querySelector('.ncTab').cloneNode(true);
    Array.prototype.forEach.call(tab.querySelectorAll('tbody tr'), function (tr) { if (tr.style.display === 'none') tr.parentNode.removeChild(tr); });
    Array.prototype.forEach.call(tab.querySelectorAll('.noImp'), function (a) { a.parentNode.removeChild(a); });
    var w = window.open('', '_blank');
    if (!w) { showAppMessage(L.popupBloque); return; }
    w.document.write('<!DOCTYPE html><html><head><meta charset="utf-8"><title>' + esc(j.titre + ' — ' + titre) + '</title><style>' +
      'body{font-family:Nunito,Segoe UI,Arial,sans-serif;color:#0E1F3D;margin:18px;font-size:11.5px}h1{font-size:17px;margin:0 0 2px}p.s{margin:0 0 10px;color:#5B6B85}' +
      '.r span{display:inline-block;margin:0 6px 6px 0;padding:2px 8px;border:1px solid #ccd;border-radius:8px;font-weight:700}' +
      'table{width:100%;border-collapse:collapse}th{text-align:left;background:#F4F7FB;border-bottom:1px solid #999;padding:5px 6px}' +
      'td{border-bottom:1px solid #ddd;padding:5px 6px;vertical-align:top}td.m{text-align:right;white-space:nowrap}.g{display:block;color:#5B6B85;font-size:10.5px}' +
      '.et{font-weight:800;white-space:nowrap}.et.ok{color:#1E7B45}.et.act{color:#7a5c00}.et.bad{color:#B42318}.f{color:#24324D;font-size:10.5px}' +
      'a{color:inherit;text-decoration:none}thead{display:table-header-group}tr{page-break-inside:avoid}</style></head><body>' +
      '<h1>' + esc(j.titre + ' — ' + titre) + '</h1><p class="s">' + esc(j.sous) + ' · ' + esc(j.imprimeLe) + '</p>' +
      '<div class="r">' + v.querySelector('.donRes').innerHTML + '</div>' + tab.outerHTML.replace(/<button[^>]*class="lienSrc"[^>]*>[\s\S]*?<\/button>/g, '') + '</body></html>');
    w.document.close();
    w.focus();
    setTimeout(function () { w.print(); }, 300);
  }

  function carteHtml(c, suivante) {
    var rond = c.etat === 'fait' ? '<span class="rond fait">✓</span>' : (c.etat === 'decider' ? '<span class="rond decider">?</span>' : '<span class="rond"></span>');
    var b = c.bouton || {}, pct = Math.max(0, Math.min(100, c.pct || 0));
    var bouton = (c.etat === 'vide' || b.cache || b.op === 'page') ? '' :   // les boutons « Voir… / Vérifier… » (page de détail) sont retirés
      '<button class="btn' + (b.op === 'fenetre' ? ' dec' : '') + '" type="button" data-k="' + esc(c.k) + '"' + (b.actif ? '' : ' disabled') + (b.info ? ' title="' + esc(b.info) + '"' : '') + ' data-lecture="1">' + esc(b.t) + '</button>';
    return '<article class="carte ' + esc(c.etat) + (suivante ? ' suivante' : '') + '">' +
      '<div class="hd"><span class="ico"><svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">' + (ICO[c.ico] || '') + '</svg></span>' +
      '<span class="no">' + c.no + '.</span>' + (c.etat === 'vide' || !c.aide ? '' : '<button class="aideC" type="button" data-aide="' + esc(c.k) + '" data-lecture="1"><i aria-hidden="true">?</i>' + esc(c.aide.titre) + '</button>') + rond + '</div>' +
      '<h3>' + esc(c.titre) + '</h3><div class="src">' + esc(c.src) + '</div>' +
      '<ul>' + (c.liste || []).map(function (p) { return '<li class="' + esc(p.e) + '">' + esc(p.t) + '</li>'; }).join('') + '</ul>' +
      '<div class="sp"></div>' +
      '<div class="puces">' + (c.etat === 'vide' ? '<span>' + esc(L.t3Vide) + '</span>' : (c.puces || []).map(function (p) { return '<span class="' + esc(p.c) + '">' + esc(p.t) + '</span>'; }).join('')) + '</div>' +
      (c.nonCompta > 0 && c.etat !== 'vide' ? '<button class="lienNC" type="button" data-lecture="1">' + esc(c.voirNonCompta) + '</button>' : '') +
      (c.corrExo && c.etat !== 'vide' ? '<button class="lienNC lienExo" type="button" data-exo="' + esc(c.k) + '" data-lecture="1">' + esc(c.corrExo.t) + '</button>' : '') +
      (c.etat !== 'vide' && DON_K[c.k] ? '<button class="lienDon" type="button" data-don="' + esc(c.k) + '" data-lecture="1">' + esc(L.voirDonnees) + '</button>' : '') +
      (c.liensQbo || []).map(function (q) { return '<button class="lienDon lienQbo" type="button" data-g="' + esc(q.g) + '" data-lecture="1">' + esc(q.t) + '</button>'; }).join('') +
      (c.lienEcr && c.lienEcr.url ? '<a class="lienEcr" href="' + esc(c.lienEcr.url) + '" target="_blank" rel="noopener" data-lecture="1">' + esc(c.lienEcr.t) + ' ↗</a>' : '') +
      (c.chiffres && c.etat !== 'vide'
        ? (bouton ? '<div class="pied haut">' + bouton + '</div>' : '') +
          '<div class="chiffres">' + c.chiffres.map(function (x) { return '<div class="' + esc(x.c) + '"><b>' + (x.n || 0).toLocaleString() + '</b><span>' + esc(x.t) + '</span></div>'; }).join('') + '</div>'
        : '<div class="pied"><div class="compte"><b>' + (c.n || 0).toLocaleString() + '</b><span>' + esc(c.unite) + esc(c.extra || '') + '</span></div>' + bouton + '</div>') +
      '<div class="barre3"><i style="width:' + pct + '%"></i></div></article>';
  }

  /* ===== Étape 7 : le contrôle de la reprise (op=controle, lecture seule) =====
     La carte 12 « Contrôle » en fait le sommaire ; « Voir le contrôle » ouvre le
     détail dans un popup. Les popups du contrôle ne se ferment que par ✕, Échap
     ou leur bouton (pas par un clic à côté). */
  var CTL_ICO = { ok: '✓', ecart: '!', attention: '•', vide: '–' };
  var CTL = null;          // null : pas lancé · 'charge' · { erreur } · le résultat
  var CTLP = Promise.resolve(null);
  var ETAPES = null;       // { c: étape en cours, sous } du dernier rendu du tableau
  function controler() {
    CTL = 'charge'; majCarte12(); majFenControle();
    CTLP = poster('controle').then(function (j) {
      CTL = (j && j.ok) ? j : { erreur: (j && j.erreur) || L.ctlErreur };
      return CTL;
    }).catch(function () { CTL = { erreur: L.ctlErreur }; return CTL; }).then(function (c) {
      majCarte12(); majFenControle();
      if (c && !c.erreur) direControle(c);
      return c && !c.erreur ? c : null;
    });
    return CTLP;
  }

  /* La carte 12 : le sommaire des contrôles. */
  function carte12() {
    var c = { k: 'controle', no: 12, ico: 'controle', titre: L.c12Titre, src: L.c12Src, etat: 'afaire', liste: [], puces: [], n: 0, unite: '', pct: 0,
              bouton: { t: L.c12Voir, op: 'controle', actif: false } };
    c.liensQbo = [{ g: 'Resultats', t: f(L.qboLienRes, { 0: NOMSRC_QBO() }) }, { g: 'Bilan', t: f(L.qboLienBil, { 0: NOMSRC_QBO() }) }];
    if (CTL === null) {
      c.liste = [{ t: L.c12Attente, e: 'todo' }];
      c.bouton.info = L.c12Attente;
    } else if (CTL === 'charge') {
      c.liste = [{ t: L.ctlEnCours, e: 'mid' }];
    } else if (CTL.erreur) {
      c.liste = [{ t: CTL.erreur, e: 'todo' }]; c.bouton.actif = true;
    } else {
      var v = CTL.verifs || [], nOk = 0, nEc = 0, nAt = 0, nVi = 0;
      v.forEach(function (x) { if (x.etat === 'ok') nOk++; else if (x.etat === 'ecart') nEc++; else if (x.etat === 'attention') nAt++; else nVi++; });
      c.liste = v.map(function (x) { return { t: x.titre + ' — ' + (L['ctlE_' + x.etat] || ''), e: x.etat === 'ok' ? 'ok' : (x.etat === 'vide' ? 'todo' : 'mid') }; });
      if (nOk) c.puces.push({ t: f(L.c12Ok, { 0: nOk }), c: 'ok' });
      if (nEc) c.puces.push({ t: f(L.c12Ecarts, { 0: nEc }), c: 'bad' });
      if (nAt) c.puces.push({ t: f(L.c12ATerminer, { 0: nAt }), c: 'act' });
      if (nVi) c.puces.push({ t: f(L.c12Vides, { 0: nVi }), c: '' });
      c.etat = (CTL.aRegarder > 0 && !CTL.approbation) ? 'afaire' : 'fait';
      c.n = nOk; c.unite = f(L.c12Unite, { 0: v.length });
      c.pct = CTL.approbation ? 100 : (v.length ? Math.round(100 * (nOk + nVi) / v.length) : 0);
      if (CTL.approbation) c.puces.unshift({ t: f(L.c12Approuve, { 0: CTL.approbation.par, 1: CTL.approbation.le }), c: 'ok' });
      c.bouton.actif = true;
    }
    return c;
  }
  function majCarte12() {
    // Le fil des étapes : le 7 « Contrôle » passe au crochet vert une fois le contrôle approuvé.
    // Rien à regarder : l'étape est faite d'elle-même, comme la carte 12 ; sinon il faut l'approbation.
    if (ETAPES && ETAPES.c === 7) etapes(CTL && CTL !== 'charge' && !CTL.erreur && (CTL.approbation || CTL.aRegarder === 0) ? 8 : 7, ETAPES.sous);
    var z = $('i2C12'); if (!z) return;
    z.innerHTML = carteHtml(carte12(), CTL && CTL !== 'charge' && !CTL.erreur && CTL.aRegarder > 0 && !CTL.approbation);
    var b = z.querySelector('.btn[data-k]');
    if (b) b.addEventListener('click', function () { if (CTL && CTL.erreur) controler(); ouvrirControle(); });
    Array.prototype.forEach.call(z.querySelectorAll('.lienQbo'), function (q) { q.addEventListener('click', function () { ouvrirRapportsQbo(q, q.getAttribute('data-g')); }); });
  }

  /* Un popup du contrôle (classe fenCtl) : ✕, Échap (le plus haut seulement) ou
     le bouton Fermer le ferment ; un clic à côté ne fait rien. */
  function fenControle(id, cls, ico, titre, sous, corps, piedGauche, retour) {
    var v = document.createElement('div');
    v.className = 'fenCtl' + (cls ? ' ' + cls : '');
    if (id) v.id = id;
    v.innerHTML = '<div class="fen" role="dialog" aria-modal="true">' +
      '<div class="tete"><div class="ico" aria-hidden="true">' + ico + '</div><div><h2>' + esc(titre) + '</h2><p class="st">' + esc(sous) + '</p></div>' +
      '<button type="button" class="x" aria-label="' + esc(L.ctlFermer) + '">✕</button></div>' +
      '<div class="corps">' + corps + '</div>' +
      '<div class="pied"><div class="gauche">' + (piedGauche || '') + '</div><button type="button" class="btn retour">' + esc(L.ctlFermer) + '</button></div></div>';
    var fermer = function () { document.removeEventListener('keydown', clavier, true); v.remove(); if (retour && retour.focus) retour.focus(); };
    var clavier = function (e) {
      if (e.key !== 'Escape') return;
      var tous = document.querySelectorAll('#imp2 .fenCtl');
      if (tous[tous.length - 1] !== v) return;   // seul le popup du dessus se ferme
      e.stopPropagation(); fermer();
    };
    v.querySelector('.x').addEventListener('click', fermer);
    v.querySelector('.retour').addEventListener('click', fermer);
    document.addEventListener('keydown', clavier, true);
    $('imp2').appendChild(v);
    v.querySelector('.retour').focus();
    return v;
  }

  /* Le popup du contrôle : le verdict et les six vérifications. */
  function ouvrirControle(retour) {
    if ($('i2FenCtl')) return;
    fenControle('i2FenCtl', '', '✓', L.ctlTitre, L.ctlSous, '', '<button class="btn ghost" type="button" id="i2CtlRelancer">' + esc(L.ctlRelancer) + '</button>' +
      '<button class="btn" type="button" id="i2CtlApprouver" hidden></button>', retour);
    $('i2CtlRelancer').addEventListener('click', controler);
    $('i2CtlApprouver').addEventListener('click', approuverControle);
    majFenControle();
  }
  /* « Approuver le contrôle comme fait » (op=approuver, s1081) ou retirer
     l'approbation (op=desapprouver, s1083). Un nouvel import la retire aussi. */
  function approuverControle() {
    if (!CTL || CTL === 'charge' || CTL.erreur) return;
    var b = $('i2CtlApprouver'), retirer = !!CTL.approbation;
    if (b) b.disabled = true;
    poster(retirer ? 'desapprouver' : 'approuver').then(function (j) {
      if (b) b.disabled = false;
      if (!j || !j.ok) return erreur(j && j.erreur, etapeN(7));
      CTL.approbation = retirer ? null : j.approbation;
      majCarte12(); majFenControle(); direControle(CTL);
    }).catch(function () { if (b) b.disabled = false; erreur(null, etapeN(7)); });
  }
  function texteApprobation(a) {
    return f(L.ctlApprouve, { 0: a.par, 1: a.le }) + (a.nb > 0 ? ' ' + f(L.ctlApprouveReste, { 0: a.nb }) : '');
  }
  function direControle(c) {
    if (c.approbation) dire('regle', etapeN(7), texteApprobation(c.approbation), L.ctlApprouveCourt, 'ok');
    else if (c.aRegarder > 0) dire('action', etapeN(7), f(L.ctlARegarder, { 0: c.aRegarder }), L.ctlTitre, 'act');
    else dire('regle', etapeN(7), L.ctlTousOk, L.ctlTitre, 'ok');
  }
  function majFenControle() {
    var v = $('i2FenCtl'); if (!v) return;
    var corps = v.querySelector('.corps'), st = v.querySelector('.st');
    var rel = $('i2CtlRelancer'); if (rel) rel.disabled = CTL === 'charge';
    var ap = $('i2CtlApprouver');
    if (ap) {
      var pret = CTL && CTL !== 'charge' && !CTL.erreur;
      ap.hidden = !pret;
      if (pret) { ap.textContent = CTL.approbation ? L.ctlDesapprouver : L.ctlApprouver; ap.className = 'btn' + (CTL.approbation ? ' ghost' : ''); }
    }
    v.classList.remove('ecart'); v.querySelector('.tete .ico').textContent = (CTL && CTL.aRegarder > 0 && !CTL.approbation) ? '!' : '✓';
    if (CTL === null || CTL === 'charge') { corps.innerHTML = '<p class="ctl-charge">' + esc(L.ctlEnCours) + '</p>'; st.textContent = L.ctlSous; return; }
    if (CTL.erreur) { corps.innerHTML = '<p class="ctl-charge">' + esc(CTL.erreur) + '</p>'; return; }
    var j = CTL;
    st.textContent = L.ctlSous + ' · ' + j.quand;
    if (j.aRegarder > 0 && !j.approbation) v.classList.add('ecart');
    var verdict = j.aRegarder > 0 ? f(L.ctlARegarder, { 0: j.aRegarder }) : L.ctlTousOk;
    corps.innerHTML = (j.approbation ? '<p class="ctl-appr">✓ ' + esc(texteApprobation(j.approbation)) + '</p>' : '') +
      '<p class="ctl-verdict' + (j.aRegarder > 0 ? '' : ' ok') + '">' + esc(verdict) + '</p><ul class="ctl-liste">' +
      (j.verifs || []).map(function (x) {
        var nb = x.k === 'balance' ? (j.ecartsBalance || []).length : (x.k === 'factures' ? (j.pieces || []).length : (x.k === 'planbal' ? (j.planBal || []).length : 0));
        var voir = nb ? '<span class="ctl-voir">' + esc(f(x.k === 'balance' ? L.ctlVoirEcarts : (x.k === 'planbal' ? L.ctlVoirPlanBal : L.ctlVoirPieces), { 0: nb })) + ' ›</span>' : '';
        return '<li class="' + esc(x.etat) + (nb ? ' clic" role="button" tabindex="0" data-det="' + esc(x.k) : '') + '"><span class="ctl-ico">' + (CTL_ICO[x.etat] || '') + '</span><div><b>' + esc(x.titre) +
          '</b> <span class="ctl-etat">' + esc(L['ctlE_' + x.etat] || '') + '</span><p>' + esc(x.texte) + '</p>' + voir + '</div></li>';
      }).join('') + '</ul>';
    Array.prototype.forEach.call(corps.querySelectorAll('li.clic'), function (li) {
      var ouvrir = function () { ouvrirDetailControle(li.getAttribute('data-det'), j, li); };
      li.addEventListener('click', ouvrir);
      li.addEventListener('keydown', function (e) { if (e.key === 'Enter' || e.key === ' ') { e.preventDefault(); ouvrir(); } });
    });
  }

  /* Les montants à cocher (popups des écarts et de tous les comptes) : une case à
     côté de chaque montant, cochée par défaut ; le pied additionne les montants
     cochés de chaque colonne ; « Tout décocher » / « Tout cocher » les bascule. */
  function fmtMontant(n, culture) {
    return (n || 0).toLocaleString(culture || 'fr-CA', { minimumFractionDigits: 2, maximumFractionDigits: 2 }) + ' $';
  }
  function celluleSomme(i, c, texte, coche, cls, lien) {
    if (!texte) return '<td class="n' + (cls || '') + '"></td>';
    var lib = lien ? '<button type="button" class="ctl-lienMt" data-pd="' + i + '" title="' + esc(L.pdVoir) + '">' + esc(texte) + '</button>' : '<span>' + esc(texte) + '</span>';
    return '<td class="n' + (cls || '') + '"><label class="ctl-mt">' + lib + '<input type="checkbox" class="ctl-som" data-i="' + i + '" data-c="' + c + '"' +
      (coche ? ' checked' : '') + ' aria-label="' + esc(L.ctlInclure) + '"></label></td>';
  }
  function piedSommes(colspan, sansEcart, apres) {
    return '<tfoot><tr><th colspan="' + colspan + '">' + esc(L.ctlTotalCoches) + '</th><th class="n tot-s"></th><th class="n tot-x"></th>' +
      (sansEcart ? '<th></th>' : '<th class="n tot-e"></th>') + (apres ? '<th colspan="' + apres + '"></th>' : '') + '</tr></tfoot>';
  }
  function majPiedSommes(corps, t, culture) {
    var p = corps.querySelector('tfoot'); if (!p) return;
    p.querySelector('.tot-s').textContent = fmtMontant(t.s, culture);
    p.querySelector('.tot-x').textContent = fmtMontant(t.x, culture);
    var te = p.querySelector('.tot-e');
    if (te) { te.textContent = fmtMontant(t.e, culture); te.classList.toggle('e', Math.abs(t.e) >= 0.005); }
  }
  /* Branche les cases d'un popup : lignes() rend les objets { r } affichés (r.coche),
     totaux() recalcule le pied ; le bouton bascule toutes les cases de rangs(). */
  function brancherSommes(v, corps, lignes, rangs, totaux) {
    var bt = v.querySelector('[data-tout]');
    var majBouton = function () {
      if (!bt) return;
      var une = rangs().some(function (r) { return r.coche.s || r.coche.x || r.coche.e; });
      bt.textContent = une ? L.ctlToutDecocher : L.ctlToutCocher;
      bt.setAttribute('data-tout', une ? '0' : '1');
    };
    corps.addEventListener('change', function (e) {
      var c = e.target;
      if (!c.classList || !c.classList.contains('ctl-som')) return;
      lignes()[+c.getAttribute('data-i')].r.coche[c.getAttribute('data-c')] = c.checked;
      totaux(); majBouton();
    });
    if (bt) bt.addEventListener('click', function () {
      var val = bt.getAttribute('data-tout') === '1';
      rangs().forEach(function (r) { r.coche = { s: val, x: val, e: val }; });
      Array.prototype.forEach.call(corps.querySelectorAll('input.ctl-som'), function (c) { c.checked = val; });
      totaux(); majBouton();
    });
    majBouton();
    return majBouton;
  }
  function boutonTout() { return '<button class="btn ghost" type="button" data-tout="0">' + esc(L.ctlToutDecocher) + '</button>'; }

  /* Le popup du détail d'une vérification : écarts de balance ou pièces à regarder. */
  function ouvrirDetailControle(k, j, retour) {
    var bal = k === 'balance', pb = k === 'planbal', h, nomSrc = j.logiciel || L.ctlSource;
    if (pb) {
      h = '';
    } else if (bal) {
      j.ecartsBalance.forEach(function (r) { r.coche = { s: true, x: true, e: true }; });
      h = '<div class="ctl-tab"><table><thead><tr><th>' +
        esc(L.ctlCompte) + '</th><th>' + esc(L.ctlNom) + '</th><th class="n">' + esc(nomSrc) + '</th><th class="n">' + esc(L.ctl60) + '</th><th class="n">' + esc(L.ctlEcart) + '</th></tr></thead><tbody>' +
        j.ecartsBalance.map(function (r, i) {
          return '<tr><td>' + esc(r.compte) + '</td><td>' + esc(r.nom) + (r.nonLie ? ' <span class="ctl-tag">' + esc(L.ctlNonLie) + '</span>' : '') + '</td>' +
            celluleSomme(i, 's', r.source, true) + celluleSomme(i, 'x', r.soixante, true) + celluleSomme(i, 'e', r.ecart, true, ' e') + '</tr>';
        }).join('') + '</tbody>' + piedSommes(2) + '</table></div><p class="ctl-note">' + esc(L.ctlNoteBalance) + ' ' + esc(L.ctlNoteCoches) + '</p>';
    } else {
      j.pieces.forEach(function (r) { r.coche = { s: true, x: true, e: false }; });
      h = '<div class="ctl-tab"><table><thead><tr><th>' +
        esc(L.ctlType) + '</th><th>' + esc(L.ctlNumero) + '</th><th>' + esc(L.ctlDate) + '</th><th>' + esc(L.ctlTiers) + '</th><th class="n">' + esc(nomSrc) + '</th><th class="n">' + esc(L.ctl60) + '</th><th>' + esc(L.ctlMotif) + '</th></tr></thead><tbody>' +
        j.pieces.map(function (r, i) {
          return '<tr' + (r.grave ? '' : ' class="normal"') + '><td>' + esc(r.genre) + '</td><td>' + esc(r.numero) + '</td><td>' + esc(r.dt) + '</td><td>' + esc(r.tiers) + '</td>' +
            celluleSomme(i, 's', r.source, true) + celluleSomme(i, 'x', r.soixante, true) + '<td>' + esc(r.motif) + '</td></tr>';
        }).join('') + '</tbody>' + piedSommes(4, true) + '</table></div><p class="ctl-note">' + esc(L.ctlNotePieces) + ' ' + esc(L.ctlNoteCoches) + '</p>';
    }
    if (pb) {
      // La source face à elle-même : le solde de chaque compte au plan comptable
      // et à la balance de vérification (s1084).
      j.planBal.forEach(function (r) { r.coche = { s: true, x: true, e: true }; });
      h = '<div class="ctl-tab"><table><thead><tr><th>' + esc(L.ctlCompte) + '</th><th>' + esc(L.ctlNature) + '</th><th class="n">' + esc(L.ctlPlanQbo) + '</th><th class="n">' + esc(L.ctlBalQbo) +
        '</th><th class="n">' + esc(L.ctlEcart) + '</th><th>' + esc(L.ctlMotif) + '</th></tr></thead><tbody>' +
        j.planBal.map(function (r, i) {
          return '<tr' + (r.normal ? ' class="normal"' : '') + '><td>' + (r.compte ? esc(r.compte) + ' — ' : '') + esc(r.nom) + '</td><td>' + esc(r.type) + '</td>' +
            celluleSomme(i, 's', r.source, true, '', !!r.det) + celluleSomme(i, 'x', r.soixante, true) + celluleSomme(i, 'e', r.ecart, true, r.aEcart ? ' e' : '') + '<td>' + esc(r.motif) + '</td></tr>';
        }).join('') + '</tbody>' + piedSommes(2, false, 1) + '</table></div><p class="ctl-note">' + esc(L.ctlNotePlanBal) + ' ' + esc(L.ctlNoteCoches) + '</p>';
    }
    var nb = bal ? j.ecartsBalance.length : (pb ? j.planBal.length : j.pieces.length);
    var v = pb
      ? fenControle('', 'large', '⇅', f(L.ctlPlanBalTitre, { 0: nomSrc }), L.ctlPlanBalSous, h, boutonTout(), retour)
      : fenControle('', bal ? 'ecart' : '', bal ? '!' : '≡', f(bal ? L.ctlDetBalance : L.ctlDetPieces, { 0: nb }), bal ? L.ctlFenBalance : L.ctlFenPieces, h,
          bal ? '<button class="btn ghost" type="button" data-comptes="1">' + esc(L.ctlVoirComptes) + '</button>' + boutonTout() : boutonTout(), retour);
    if (pb) v.querySelector('.corps').addEventListener('click', function (e) {
      var b = e.target.closest && e.target.closest('[data-pd]');
      if (b) { e.preventDefault(); ouvrirDetailPlan(j.planBal[+b.getAttribute('data-pd')], b); }
    });
    var bc = v.querySelector('[data-comptes]');
    if (bc) bc.addEventListener('click', function () { ouvrirComptes(bc); });
    var rangs = bal ? j.ecartsBalance : (pb ? j.planBal : j.pieces);
    var corps = v.querySelector('.corps');
    var lignes = function () { return rangs.map(function (r) { return { r: r }; }); };
    var totaux = function () {
      var t = { s: 0, x: 0, e: 0 };
      rangs.forEach(function (r) {
        if (r.coche.s && r.source) t.s += r.vs || 0;
        if (r.coche.x && r.soixante) t.x += r.v60 || 0;
        if (r.coche.e && r.ecart) t.e += r.ve || 0;
      });
      majPiedSommes(corps, t, j.culture);
    };
    brancherSommes(v, corps, lignes, function () { return rangs; }, totaux);
    totaux();
  }

  /* Le détail du solde au plan comptable d'un compte clients ou fournisseurs de la
     source : ses pièces ouvertes (op=detailPlan, s1192), lecture seule. */
  function ouvrirDetailPlan(r, retour) {
    if (!r || !r.det) return;
    var nomCpt = (r.compte ? r.compte + ' — ' : '') + r.nom;
    var v = fenControle('', 'large', '≡', f(L.pdTitre, { 0: nomCpt }), L.donChargement, '<p class="ctl-charge">' + esc(L.donChargement) + '</p>', '', retour);
    var corps = v.querySelector('.corps');
    poster('detailPlan', { g: r.det, d: r.dfin }).then(function (j) {
      if (!j || !j.ok) { corps.innerHTML = '<p class="ctl-charge">' + esc((j && j.erreur) || L.ctlErreur) + '</p>'; return; }
      var tx = j.genre === 'TX';
      v.querySelector('.st').textContent = f(tx ? L.pdTxSous : L.pdSous, { 0: j.logiciel || L.ctlSource, 1: j.dateFin });
      var m = function (n) { return fmtMontant(n, j.culture); };
      var lgn = function (t, mt, cls) { return '<tr class="' + (cls || '') + '"><th colspan="5">' + esc(t) + '</th><th class="n">' + esc(mt) + '</th></tr>'; };
      if (!(j.pieces || []).length) { corps.innerHTML = '<p class="ctl-charge">' + esc(tx ? f(L.pdTxAucune, { 0: j.dateFin }) : L.pdAucune) + '</p>'; return; }
      var resteP = (r.vs || 0) - j.vTot, resteB = (r.v60 || 0) - j.vAvant;
      // Taxes : balance + taxes des pièces après la fin de la balance = solde au plan.
      var resteTx = (r.vs || 0) - ((r.v60 || 0) + j.vTot);
      var somme = tx
        ? lgn(f(L.pdTxSom, { 0: j.dateFin }), j.tot) + lgn(L.pdBal, r.soixante || m(0)) +
          lgn(f(L.pdTxBalPlus, { 0: j.dateFin }), m((r.v60 || 0) + j.vTot)) + lgn(L.pdPlan, r.source) +
          (Math.abs(resteTx) >= 0.005 ? lgn(L.pdResteP, m(resteTx), 'e') : '')
        : lgn(L.pdSomPieces, j.tot) +
          (j.nbApres ? lgn(f(L.pdSomApres, { 0: j.nbApres, 1: j.dateFin }), m(-j.vApres)) : '') +
          lgn(f(L.pdSomAvant, { 0: j.dateFin }), j.avant) +
          lgn(L.pdPlan, r.source) + lgn(L.pdBal, r.soixante || m(0)) +
          (Math.abs(resteP) >= 0.005 ? lgn(L.pdResteP, m(resteP), 'e') : '') +
          (Math.abs(resteB) >= 0.005 ? lgn(L.pdResteB, m(resteB), 'e') : '');
      corps.innerHTML = '<div class="ctl-tab"><table><thead><tr><th>' + esc(L.ctlType) + '</th><th>' + esc(L.ctlNumero) + '</th><th>' + esc(L.ctlDate) + '</th><th>' + esc(L.pdEcheance) +
        '</th><th>' + esc(L.ctlTiers) + '</th><th class="n">' + esc(tx ? L.pdTaxes : L.pdSolde) + '</th></tr></thead><tbody>' +
        j.pieces.map(function (p) {
          return '<tr class="' + (p.apres ? 'avec-ecart' : '') + '"><td>' + esc(p.type) + '</td><td>' + esc(p.no) + '</td><td>' + esc(p.dt) +
            (p.apres ? ' <span class="ctl-tag">' + esc(f(L.pdApres, { 0: j.dateFin })) + '</span>' : '') + '</td><td>' + esc(p.ech) + '</td><td>' + esc(p.tiers) +
            '</td><td class="n" title="' + esc(L.pdTotal) + ' : ' + esc(p.total) + '">' + esc(p.solde) + '</td></tr>';
        }).join('') + '</tbody><tbody class="pd-som">' + somme +
        '</tbody></table></div><p class="ctl-note">' + esc(tx ? L.pdTxNote : L.pdNote) + '</p>';
    }).catch(function () { corps.innerHTML = '<p class="ctl-charge">' + esc(L.ctlErreur) + '</p>'; });
  }

  /* (T571) Une pièce telle que la source l'a donnée (op=pieceSource, s1193) : l'entête
     et les lignes lues, et la réponse brute de la source. Lecture seule. */
  function ouvrirPieceSource(id, retour, k) {
    // (T572) k = 'tiers' : une fiche de client ou de fournisseur (op=tiersSource, s1194).
    var v = fenControle('', 'large', '≡', f(L.psTitre, { 0: NOMSRC_QBO() }), L.donChargement, '<p class="ctl-charge">' + esc(L.donChargement) + '</p>', '', retour);
    var corps = v.querySelector('.corps');
    // (T573) k = 'plan' ou 'produits' : un compte ou un produit (op=elementSource, s1195).
    // (T574) k = 'balance' : une ligne de la balance de vérification (op=elementSource, s1195).
    var op = k === 'tiers' ? 'tiersSource' : (k === 'plan' || k === 'produits' || k === 'balance' ? 'elementSource' : 'pieceSource');
    poster(op, { id: id, k: k || '' }).then(function (j) {
      if (!j || !j.ok) { corps.innerHTML = '<p class="ctl-charge">' + esc((j && j.erreur) || L.ctlErreur) + '</p>'; return; }
      v.querySelector('h2').textContent = j.entete || f(L.psTitre, { 0: j.logiciel || NOMSRC_QBO() });
      v.querySelector('.st').textContent = f(L.psSous, { 0: j.titre });
      var g = v.querySelector('.pied .gauche');
      if (g && j.url) g.innerHTML = '<a class="btn ghost" href="' + esc(j.url) + '" target="_blank" rel="noopener">' + esc(L.psOuvrir60) + ' ↗</a>';
      corps.innerHTML = '<dl class="ps-champs">' + (j.champs || []).map(function (c) { return '<div><dt>' + esc(c.t) + '</dt><dd>' + esc(c.v) + '</dd></div>'; }).join('') + '</dl>' +
        ((j.lignes || []).length ? '<h3 class="ps-h">' + esc(L.psLignes) + '</h3><div class="ctl-tab"><table><thead><tr><th>#</th><th>' + esc(L.psDesc) + '</th><th class="n">' + esc(L.psQte) +
          '</th><th class="n">' + esc(L.psMontant) + '</th><th>' + esc(L.psCodeTaxe) + '</th><th class="n">TPS</th><th class="n">TVQ</th><th>' + esc(L.psCompte) + '</th><th>' + esc(L.psCompte60) + '</th></tr></thead><tbody>' +
          j.lignes.map(function (l) {
            return '<tr><td>' + esc(l.no) + '</td><td>' + esc(l.desc) + '</td><td class="n">' + esc(l.qte) + '</td><td class="n">' + esc(l.mt) + '</td><td>' + esc(l.tx) +
              '</td><td class="n">' + esc(l.tps) + '</td><td class="n">' + esc(l.tvq) + '</td><td>' + esc(l.cpt) + '</td><td>' + esc(l.c60) + '</td></tr>';
          }).join('') + '</tbody></table></div>' : '') +
        (j.brut ? '<details class="ps-brut"><summary>' + esc(f(L.psBrut, { 0: j.ressource })) + '</summary><pre>' + esc(j.brut) + '</pre></details>'
                : '<p class="ctl-note">' + esc(L.psSansBrut) + '</p>');
    }).catch(function () { corps.innerHTML = '<p class="ctl-charge">' + esc(L.ctlErreur) + '</p>'; });
  }

  /* (T572) Un rapport, g = Bilan ou Resultats : à gauche tel que la source l'a produit
     (op=rapportsQbo, s0811), à droite celui de 60secondes à la même date (s0086 / s0085). */
  function NOMSRC_QBO() { return (TAB && TAB.logiciel) || 'QuickBooks Online'; }
  function ouvrirRapportsQbo(retour, g) {
    var bilan = g !== 'Resultats', nom = bilan ? L.qboBilan : L.qboResultats;
    var v = fenControle('', 'large', '≡', f(L.qboTitreG, { 0: nom, 1: NOMSRC_QBO() }), L.donChargement, '<p class="ctl-charge">' + esc(L.donChargement) + '</p>', '', retour);
    var corps = v.querySelector('.corps');
    poster('rapportsQbo', { g: bilan ? 'Bilan' : 'Resultats' }).then(function (j) {
      if (!j || !j.ok) { corps.innerHTML = '<p class="ctl-charge">' + esc((j && j.erreur) || L.ctlErreur) + '</p>'; return; }
      var src = j.logiciel || NOMSRC_QBO();
      v.querySelector('h2').textContent = f(L.qboTitreG, { 0: nom, 1: src });
      v.querySelector('.st').textContent = bilan ? f(L.qboSousBil, { 0: j.fin }) : f(L.qboSousRes, { 0: j.debut, 1: j.fin });
      var tableau = function (titre, lignes, vide) {
        if (!lignes || !lignes.length) return '<div><h3>' + esc(titre) + '</h3><p class="ctl-charge">' + esc(vide) + '</p></div>';
        return '<div><h3>' + esc(titre) + '</h3><div class="ctl-tab"><table><tbody>' +
          lignes.map(function (l) {
            return '<tr class="niv' + (l.niv || 0) + (l.tot ? ' tot' : '') + '"><td style="padding-left:' + (8 + 16 * (l.niv || 0)) + 'px">' + esc(l.lib) + '</td><td class="n">' + esc(l.mt) + '</td></tr>';
          }).join('') + '</tbody></table></div></div>';
      };
      var r = j.rapport;
      corps.innerHTML = '<div class="qbo-cols">' +
        tableau(src + (r && r.le ? ' — ' + f(L.qboExtrait, { 0: r.le }) : ''), r && r.lignes, j.trouve ? L.qboAucunGenre : L.qboAucun) +
        tableau('60secondes', j.lignes60, L.qbo60Vide) + '</div>' +
        '<p class="ctl-note">' + esc(f(L.qboNote, { 0: src })) + '</p>';
    }).catch(function () { corps.innerHTML = '<p class="ctl-charge">' + esc(L.ctlErreur) + '</p>'; });
  }

  /* Tous les comptes de la source face à leur compte de 60secondes (op=comptes, s1080). */
  function ouvrirComptes(retour) {
    var v = fenControle('', 'large', '⇄', f(L.ctlComptesTitre, { 0: L.ctlSource }), L.ctlComptesCharge, '<p class="ctl-charge">' + esc(L.ctlComptesCharge) + '</p>',
      '<label class="ctl-filtre"><input type="checkbox"> ' + esc(L.ctlComptesFiltre) + '</label>' + boutonTout(), retour);
    var corps = v.querySelector('.corps'), filtre = v.querySelector('.ctl-filtre input');
    poster('comptes').then(function (j) {
      if (!j || !j.ok) { corps.innerHTML = '<p class="ctl-charge">' + esc((j && j.erreur) || L.ctlErreur) + '</p>'; return; }
      v.querySelector('h2').textContent = f(L.ctlComptesTitre, { 0: j.logiciel || L.ctlSource });
      v.querySelector('.st').textContent = f(L.ctlComptesSous, { 0: j.dateFin });
      // Les cases restent telles quelles quand le filtre redessine la liste.
      var nomSrc = j.logiciel || L.ctlSource, lignes = [];
      (j.comptes || []).forEach(function (r) { r.coche = { s: true, x: true, e: true }; });
      var totaux = function () {
        var t = { s: 0, x: 0, e: 0 };
        lignes.forEach(function (x) {
          var r = x.r;
          if (r.source && r.coche.s) t.s += r.vs || 0;
          if (x.premier && r.soixante && r.coche.x) t.x += r.v60 || 0;
          if (x.premier && r.ecart && r.coche.e) t.e += r.ve || 0;
        });
        majPiedSommes(corps, t, j.culture);
      };
      var majBouton = brancherSommes(v, corps, function () { return lignes; }, function () { return j.comptes || []; }, totaux);
      var dessiner = function () {
        var seul = filtre.checked, prec = null;
        lignes = (j.comptes || []).map(function (r) {
          // Un groupe = les comptes de la source qui vont au même compte de 60secondes :
          // son solde 60secondes et son écart ne s'affichent que sur la première ligne.
          var premier = !(r.genre === 'LIE' && r.c60 && r.c60 === prec);
          if (r.genre === 'LIE' && r.c60) prec = r.c60; else prec = null;
          return { r: r, premier: premier };
        }).filter(function (x) { return !seul || x.r.aEcart; });
        corps.innerHTML = '<div class="ctl-tab"><table><thead><tr><th>' + esc(L.ctlCompte) + ' — ' + esc(nomSrc) +
          '</th><th>' + esc(L.ctlDecision) + '</th><th>' + esc(L.ctlCompte60) + '</th><th class="n">' + esc(nomSrc) + '</th><th class="n">' + esc(L.ctl60) + '</th><th class="n">' + esc(L.ctlEcart) + '</th></tr></thead><tbody>' +
          lignes.map(function (x, i) {
            var r = x.r, tag = r.genre === 'NON_LIE' ? ' <span class="ctl-tag">' + esc(L.ctlNonLieLigne) + '</span>' : (r.genre === 'SOIXANTE_SEUL' ? ' <span class="ctl-tag">' + esc(L.ctlSoixanteSeul) + '</span>' : '');
            var c60 = r.c60 ? esc(r.c60) + ' — ' + esc(r.n60) : '';
            return '<tr class="' + (r.aEcart ? 'avec-ecart' : '') + (x.premier ? '' : ' grp-suite') + '"><td>' + (r.cs ? esc(r.cs) + ' — ' : '') + esc(r.ns) + tag + '</td><td>' + esc(r.action) + '</td><td>' + c60 + '</td>' +
              celluleSomme(i, 's', r.source, r.coche.s) + celluleSomme(i, 'x', x.premier ? r.soixante : '', r.coche.x) + celluleSomme(i, 'e', x.premier ? r.ecart : '', r.coche.e, r.aEcart ? ' e' : '') + '</tr>';
          }).join('') + '</tbody>' + piedSommes(3) + '</table></div>' +
          '<p class="ctl-note">' + esc(L.ctlComptesNote) + ' ' + esc(L.ctlNoteCoches) + '</p>';
        totaux(); majBouton();
      };
      filtre.addEventListener('change', dessiner);
      dessiner();
    }).catch(function () { corps.innerHTML = '<p class="ctl-charge">' + esc(L.ctlErreur) + '</p>'; });
  }

  function rendreTableau() {
    var t = TAB, cartes = t.cartes || [], parK = {};
    cartes.forEach(function (c) { parK[c.k] = c; });
    // Une carte vide (rien dans la source, ex. aucune paie) n'a rien à faire : elle compte comme faite.
    var faites = cartes.filter(function (c) { return c.etat === 'fait' || c.etat === 'vide'; }).length;
    var suivante = null;
    for (var i = 0; i < cartes.length; i++) if (cartes[i].etat !== 'fait' && cartes[i].etat !== 'vide') { suivante = cartes[i]; break; }

    // La date de début de la comptabilité retenue — lue dans la source, ou choisie à la main.
    var dateDebut = t.bascule
      ? '<div class="t3date">' + esc(L.exercice) + ' : <b>' + esc(t.bascule) + '</b></div>'
      : '';
    $('i2Main').innerHTML = dateDebut + '<div class="cartes">' + cartes.map(function (c) { return carteHtml(c, c === suivante); }).join('') +
      '<div id="i2C12" style="display:contents"></div></div>' +
      '<div class="t3note"><p class="note" style="margin:0">' + esc(L.t3Ordre) + ' <button class="link" type="button" id="i2Retour" data-lecture="1">' + esc(L.modifierReglages) + '</button></p>' +
      '<button class="btn ghost" type="button" id="i2Recharger">' + esc(L.t3Recharger) + '</button></div>';
    Array.prototype.forEach.call($('i2Main').querySelectorAll('.carte .btn[data-k]'), function (b) { b.addEventListener('click', function () { agir(parK[b.getAttribute('data-k')], b); }); });
    Array.prototype.forEach.call($('i2Main').querySelectorAll('.carte .aideC'), function (b) { b.addEventListener('click', function () { ouvrirAideCarte(parK[b.getAttribute('data-aide')], b); }); });
    Array.prototype.forEach.call($('i2Main').querySelectorAll('.carte .lienNC:not(.lienExo)'), function (b) { b.addEventListener('click', function () { ouvrirNonCompta(b); }); });
    Array.prototype.forEach.call($('i2Main').querySelectorAll('.carte .lienExo'), function (b) { b.addEventListener('click', function () { corrigerExercice(parK[b.getAttribute('data-exo')]); }); });
    Array.prototype.forEach.call($('i2Main').querySelectorAll('.carte .lienDon'), function (b) { b.addEventListener('click', function () { ouvrirDonnees(parK[b.getAttribute('data-don')], b); }); });
    $('i2Recharger').addEventListener('click', vueSuivante);
    $('i2Retour').addEventListener('click', function () {
      poster('retour').then(function (j) { if (j && j.ok) { TAB = null; $('i2Main').className = 'panel'; prendreEtat(j.etat); vueConnexion(); } else erreur(j && j.erreur); }).catch(function () { erreur(); });
    });

    /* fil des étapes : chaque groupe avec son compte de cartes faites */
    var sous = {}, courante = 7;
    for (var n = 3; n <= 6; n++) {
      var g = GROUPES[n].map(function (k) { return parK[k]; }).filter(Boolean);
      var ok = g.filter(function (c) { return c.etat === 'fait' || c.etat === 'vide'; }).length;
      sous[n] = ok + '/' + g.length;
      if (ok < g.length && courante === 7) courante = n;
    }
    ETAPES = { c: courante, sous: sous }; etapes(courante, sous);
    // Toutes les cartes faites : l'étape 7, le contrôle de la reprise (carte 12).
    if (courante === 7) controler(); else { CTL = null; CTLP = Promise.resolve(null); majCarte12(); }

    /* bande marine */
    var ring = document.querySelector('#imp2 .ring .val');
    if (ring) ring.setAttribute('stroke-dashoffset', String(314.16 * (1 - faites / Math.max(1, cartes.length))));
    var pctEl = document.querySelector('#imp2 .ring .pct'); if (pctEl) pctEl.textContent = faites + '/' + cartes.length;
    $('i2StRes').previousElementSibling.textContent = t.ressources ? String(t.ressources) : '—';
    $('i2StImp').previousElementSibling.textContent = faites + '/' + cartes.length;
    $('i2StEnr').previousElementSibling.textContent = (t.enregistrements || 0).toLocaleString();
    $('i2StSaisie').previousElementSibling.textContent = ((t.enregistrements || 0) * 45 / 3600).toLocaleString(L.lang === 'en' ? 'en-CA' : 'fr-CA', { maximumFractionDigits: 1 }) + ' h';
    puce(L.t3Lecture, '#4ADE80');

    /* 60 parle : la prochaine carte */
    if (!suivante) dire('regle', etapeN(7), L.t3ToutFait, L.t3Fait, 'ok');
    else dire(suivante.etat === 'decider' ? 'action' : 'info', suivante.no + '. ' + suivante.titre, suivante.dit || L.t3Ordre,
      (suivante.puces && suivante.puces[0]) ? suivante.puces[0].t : '', suivante.etat === 'decider' ? 'act' : '');

    /* bilan du bas */
    $('i2FinTitre').textContent = t.aDecider > 0 ? f(L.t3EnCours, { 0: t.aDecider }) : L.t3EnCoursSans;
    var fa = document.querySelectorAll('#imp2 .fact b');
    fa[0].textContent = t.comptesTotal ? t.comptesDecides + '/' + t.comptesTotal : '—';
    fa[1].textContent = t.fichesCreees ? String(t.fichesCreees) : '—';
    fa[2].textContent = t.facturesBrouillon ? String(t.facturesBrouillon) : '—';
    fa[3].textContent = t.balanceTotal ? (t.balanceEquilibree ? f(L.t3Equilibree, { 0: t.balanceTotal }) : L.t3Desequilibree) : '—';
  }

  /* (T577) Carte 4 : des documents datés avant l'exercice ouvert n'ont aucune
     période. On prend la bonne date de début (celle de la source), on l'inscrit
     aux paramètres et on refait l'import ; rien n'est changé dans la source. */
  function corrigerExercice(c) {
    var x = c && c.corrExo; if (!x || !window.appConfirm) return;
    appConfirm(x.msg, { titre: x.titre, ok: x.ok }).then(function (oui) {
      if (!oui) return;
      var s = sysObj() || {};
      confirmerEffacement(IMP2.compagnie || '', { n: s.n || '', w: s.who || s.n || '', col: s.col, g: s.g }).then(function (oui2) {
        if (!oui2) return;
        dire('travail', c.no + '. ' + c.titre, L.t3Travail, '', 'run');
        poster('corrigerExercice').then(function (j) {
          if (!j || !j.ok) return erreur(j && j.erreur, c.no + '. ' + c.titre);
          prendreEtat(j.etat); S.reinitOk = true; TAB = null;
          $('i2Main').className = 'panel';
          extraire();
        }).catch(function () { erreur(); });
      });
    });
  }

  function agir(c, bouton) {
    if (!c || !c.bouton) return;
    var b = c.bouton;
    if (b.op === 'page') return ouvrirPage(b.url);
    if (b.op === 'fenetre') return ouvrirFenetre(b.url);
    if (b.op !== 'creerFiches' && b.op !== 'creerTiers' && b.op !== 'inscrireFiche' && b.op !== 'verserTaxes' && b.op !== 'creerFactures' && b.op !== 'creerOuverture' && b.op !== 'comptabiliser' && b.op !== 'reprendreRegl') return;
    bouton.disabled = true;
    dire('travail', c.no + '. ' + c.titre, L.t3Travail, '', 'run'); flux(true);
    poster(b.op, b.type ? { type: b.type } : {}).then(function (j) {
      flux(false);
      if (!j || !j.ok) { bouton.disabled = false; return erreur(j && j.erreur, c.no + '. ' + c.titre); }
      TAB = j.tableau; rendreTableau();
      dire('regle', c.no + '. ' + c.titre, j.message, L.t3Fait, 'ok');
    }).catch(function () { flux(false); bouton.disabled = false; erreur(); });
  }

  /* Les écrans détaillés s'ouvrent dans un onglet ; au retour, le tableau se relit. */
  function ouvrirPage(url) { if (url) window.open(url, '_blank'); }
  window.addEventListener('focus', function () { if (TAB && !document.querySelector('#imp2 .fen3')) vueSuivante(); });

  /* « Décider un par un » : AssocierCompte.aspx?popup=1 dans une fenêtre par-dessus.
     La page appelle window.parent.fermerFenetre() et pose window.parent.fenModifie. */
  /* Rend une fenêtre déplaçable en la tenant par sa barre (boutons exclus) ;
     elle reste à l'écran. Pendant le glissement, le voile porte .glisse, et
     juste après, data-glisse (le relâchement n'est pas un clic à côté). */
  function deplacable(v, boite, barre) {
    var dx = 0, dy = 0, x0 = 0, y0 = 0, actif = false;
    barre.addEventListener('pointerdown', function (e) {
      if (e.button !== 0 || e.target.closest('button')) return;
      actif = true; x0 = e.clientX - dx; y0 = e.clientY - dy;
      v.classList.add('glisse'); barre.setPointerCapture(e.pointerId); e.preventDefault();
    });
    barre.addEventListener('pointermove', function (e) {
      if (!actif) return;
      var r = boite.getBoundingClientRect(), nx = e.clientX - x0, ny = e.clientY - y0;
      var bx = r.left - dx, by = r.top - dy;  // position sans déplacement
      nx = Math.min(Math.max(nx, -bx - r.width + 80), window.innerWidth - bx - 80);
      ny = Math.min(Math.max(ny, -by), window.innerHeight - by - 40);
      dx = nx; dy = ny; boite.style.transform = 'translate(' + dx + 'px,' + dy + 'px)';
    });
    var fin = function (e) {
      if (!actif) return; actif = false; v.classList.remove('glisse');
      try { barre.releasePointerCapture(e.pointerId); } catch (x) { }
      v.dataset.glisse = '1'; setTimeout(function () { delete v.dataset.glisse; }, 0);
    };
    barre.addEventListener('pointerup', fin); barre.addEventListener('pointercancel', fin);
  }

  function ouvrirFenetre(url) {
    var v = document.createElement('div');
    v.className = 'fen3';
    v.innerHTML = '<div class="boite" role="dialog" aria-modal="true"><div class="barre"><span class="poignee" aria-hidden="true">⠿ ' + esc(L.t3Deplacer) + '</span><button class="btn ghost" type="button">' + esc(L.t3Fermer) + '</button></div><iframe src="' + esc(url) + '" title="' + esc(url) + '"></iframe></div>';
    // Un clic à côté ne ferme pas la fenêtre (on perdrait le fil) : Fermer ou Échap.
    v.querySelector('.barre button').addEventListener('click', function () { window.fermerFenetre(); });
    // La fenêtre se déplace en la tenant par sa barre ; l'iframe ne capte pas
    // la souris pendant le glissement (.glisse), et la fenêtre reste à l'écran.
    deplacable(v, v.querySelector('.boite'), v.querySelector('.barre'));
    // La fenêtre prend la hauteur de la page qu'elle montre (sans blanc en bas),
    // bornée à l'écran ; elle suit les changements (message, enjeu, page suivante).
    (function () {
      var boite = v.querySelector('.boite'), fr = v.querySelector('iframe'), barre = v.querySelector('.barre'), obs = null;
      var ajuster = function () {
        try {
          var d = fr.contentDocument; if (!d || !d.body) return;
          var p = d.querySelector('.asc-page');
          var h = p ? Math.ceil(p.getBoundingClientRect().bottom + (d.defaultView.pageYOffset || 0)) : d.documentElement.scrollHeight;
          var max = window.innerHeight - 32;
          boite.style.height = Math.min(max, h + barre.offsetHeight + 2) + 'px';
          // Ce qui déborde encore sous la page (marges du gabarit, arrondis) : on l'ajoute,
          // pour qu'aucune barre de défilement n'apparaisse tant que l'écran le permet.
          var de = d.documentElement, reste = de.scrollHeight - de.clientHeight;
          if (reste > 0) boite.style.height = Math.min(max, boite.offsetHeight + reste) + 'px';
        } catch (e) { }
      };
      fr.addEventListener('load', function () {
        if (obs) obs.disconnect();
        ajuster();
        try { var d = fr.contentDocument; var p = d.querySelector('.asc-page') || d.body;
              if (window.ResizeObserver) { obs = new ResizeObserver(ajuster); obs.observe(p); } } catch (e) { }
      });
      window.addEventListener('resize', ajuster);
    })();
    $('imp2').appendChild(v);
    document.body.style.overflow = 'hidden';
  }
  window.fenModifie = false;
  window.fenFini = false;   // posé par AssocierCompte / CreerCompte quand tout est décidé et créé
  window.fermerFenetre = function () {
    var v = document.querySelector('#imp2 .fen3'); if (v) v.parentNode.removeChild(v);
    document.body.style.overflow = '';
    window.fenModifie = false;
    var fini = window.fenFini; window.fenFini = false;
    vueSuivante(fini);
  };
  document.addEventListener('keydown', function (e) { if (e.key === 'Escape' && document.querySelector('#imp2 .fen3')) window.fermerFenetre(); });

  /* changer de logiciel / vider la préparation */
  function oublier(apres) {
    poster('vider').then(function (j) { if (!j || !j.ok) return erreur(j && j.erreur); S.bascule = ''; S.freq = 'trimestre'; S.relie = false; apres(); }).catch(function () { erreur(); });
  }
  $('i2Changer').addEventListener('click', function () { oublier(vueChoix); });

  /* OUTIL DE TEST : réinitialiser la compagnie (seulement si Web.config la liste) */
  (function () {
    var b = $('i2Reinit'); if (!IMP2.reinit) return;
    var nom = IMP2.compagnie || '';
    b.hidden = false; b.textContent = f(L.reinit, { 0: nom }); b.title = L.reinitTip;
    b.addEventListener('click', function () {
      var go = function () {
        b.disabled = true;
        dire('travail', f(L.reinit, { 0: nom }), L.t3Travail, '', 'run');
        poster('reinitialiser').then(function (j) {
          b.disabled = false;
          if (!j || !j.ok) return erreur(j && j.erreur, f(L.reinit, { 0: nom }));
          prendreEtat(j.etat);
          var detail = (j.lignes || []).map(function (l) { return l.quoi + ' : ' + l.nb; }).join('\n');
          if (sysObj() && S.relie) vueSuivante(); else if (sysObj()) vueConnexion(); else vueChoix();
          dire('regle', L.reinitOk, f(L.reinitTexte, { 0: nom }), L.reinitOk, 'ok');
          if (window.showAppMessage) showAppMessage(detail, L.reinitOk); else alert(detail);
        }).catch(function () { b.disabled = false; erreur(); });
      };
      if (window.appConfirm) appConfirm(f(L.reinitConfirme, { 0: nom }), { titre: f(L.reinit, { 0: nom }), ok: f(L.reinit, { 0: nom }), danger: true }).then(function (oui) { if (oui) go(); });
      else if (confirm(f(L.reinitConfirme, { 0: nom }))) go();
    });
  })();

  /* flux animé de la bande marine (maquette) */
  var cv = $('i2Flow'), ctx = cv.getContext('2d'), parts = [], coule = false, acc = 0, W = 0, H = 0, avant = performance.now();
  var calme = window.matchMedia && matchMedia('(prefers-reduced-motion: reduce)').matches;
  function taille() { var r = cv.getBoundingClientRect(), d = window.devicePixelRatio || 1; W = r.width; H = r.height; cv.width = W * d; cv.height = H * d; ctx.setTransform(d, 0, 0, d, 0, 0); }
  window.addEventListener('resize', taille);
  function voies() { return [-.34, -.12, .12, .34].map(function (o) { return { y0: H / 2 + o * H, y1: H / 2 + o * H * .3 }; }); }
  function pt(l, t) { var e = t * t * (3 - 2 * t); return { x: t * W, y: l.y0 + (l.y1 - l.y0) * e }; }
  function image(now) {
    var dt = Math.min(60, now - avant); avant = now; ctx.clearRect(0, 0, W, H); var V = voies();
    ctx.lineWidth = 1; ctx.strokeStyle = 'rgba(159,179,201,.18)';
    V.forEach(function (l) { ctx.beginPath(); for (var t = 0; t <= 1.001; t += .05) { var p = pt(l, t); if (t) ctx.lineTo(p.x, p.y); else ctx.moveTo(p.x, p.y); } ctx.stroke(); });
    if (coule && !calme) { acc += dt * .012; while (acc > 1) { acc--; parts.push({ l: V[(Math.random() * 4) | 0], t: 0, v: .0004 + Math.random() * .0004, s: 2 + Math.random() * 2, c: '#06b6d4' }); } }
    parts.forEach(function (p) { p.t += p.v * dt; }); parts = parts.filter(function (p) { return p.t < 1; });
    parts.forEach(function (p) { var q = pt(p.l, p.t); ctx.globalAlpha = Math.sin(Math.PI * p.t); ctx.fillStyle = p.c; ctx.fillRect(q.x - p.s, q.y - p.s * 1.3, p.s * 2, p.s * 2.6); });
    ctx.globalAlpha = 1; requestAnimationFrame(image);
  }
  function flux(on) { coule = on; }
  requestAnimationFrame(function (t) { taille(); image(t); });

  /* Au retour dans Importation 2, si l'étape en cours est « Décider un par un »,
     un popup dit où l'usager est rendu dans les étapes. Il reste ouvert jusqu'à ce
     qu'on le ferme ; « Décider un par un » n'y paraît que si le bouton de la carte
     est actif (des comptes attendent une décision). */
  function ouEnEtes() {
    var c = TAB && (TAB.cartes || []).filter(function (x) { return x.k === 'plan'; })[0];
    if (!c || c.etat !== 'decider' || document.querySelector('#imp2 .fen3, #imp2 .fenOu')) return;
    var ch = c.chiffres || [], total = ch[1] ? ch[1].n || 0 : 0, reste = ch[2] ? ch[2].n || 0 : 0;
    var noms = [L.e1, how() === 'file' ? L.e2Fichiers : L.e2, L.e3, L.e4, L.e5, L.e6, L.e7];
    var b = c.bouton || {}, peutDecider = b.op === 'fenetre' && b.actif && !!b.url;
    var v = document.createElement('div');
    v.className = 'fenOu';
    v.innerHTML = '<div class="carteOu" role="dialog" aria-modal="true" aria-labelledby="i2OuTitre">' +
      '<div class="teteOu" title="' + esc(L.t3Deplacer) + '"><span class="poigneeOu" aria-hidden="true">⠿</span><span class="av">' + AV('action', 44) + '</span><div><small>' + esc(f(L.etapeNsur7, { 0: 4 })) + '</small><h3 id="i2OuTitre">' + esc(L.ouTitre) + '</h3></div></div>' +
      '<ol>' + noms.map(function (n, i) {
        var cls = i < 3 ? 'fait' : (i === 3 ? 'ici' : '');
        return '<li class="' + cls + '"><span class="b">' + (i < 3 ? '✓' : (i + 1)) + '</span>' + esc(n) + (i === 3 ? '<em>' + esc(L.ouIci) + '</em>' : '') + '</li>';
      }).join('') + '</ol>' +
      '<p class="etatOu">' + f(L.ouEtat, { 0: '<b>' + (c.n || 0).toLocaleString() + '</b>', 1: '<b>' + total.toLocaleString() + '</b>', 2: '<b>' + reste.toLocaleString() + '</b>' }) + '</p>' +
      (peutDecider ? '' : '<p class="suiteOu">' + esc(L.ouSuite) + '</p>') +
      '<div class="piedOu"><button type="button" class="btn ghost fermer">' + esc(peutDecider ? L.ouPlusTard : L.ouFermer) + '</button>' +
      (peutDecider ? '<button type="button" class="btn decider">' + esc(b.t || L.ouDecider) + '</button>' : '') + '</div></div>';
    var fini = false;
    function fermer() {
      if (fini) return; fini = true;
      document.removeEventListener('keydown', echap, true);
      v.classList.add('part'); setTimeout(function () { if (v.parentNode) v.parentNode.removeChild(v); }, 350);
    }
    function echap(e) { if (e.key === 'Escape') { e.stopPropagation(); fermer(); } }
    v.addEventListener('click', function (e) { if (e.target === v && !v.dataset.glisse) fermer(); });
    v.querySelector('.fermer').addEventListener('click', fermer);
    deplacable(v, v.querySelector('.carteOu'), v.querySelector('.teteOu'));
    var dec = v.querySelector('.decider');
    if (dec) dec.addEventListener('click', function () { fermer(); ouvrirFenetre(b.url); });
    document.addEventListener('keydown', echap, true);
    $('imp2').appendChild(v);
    (dec || v.querySelector('.fermer')).focus();
  }

  /* démarrage : reprendre là où l'usager s'est arrêté */
  if (!sysObj()) vueChoix();
  else if (S.relie) { vueSuivante(); CHARGE.then(ouEnEtes); }
  else vueConnexion();
})();
</script>
</asp:Content>
