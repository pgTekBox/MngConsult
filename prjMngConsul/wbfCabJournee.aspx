<%@ Page Title="Ma journée — Portail comptable" Language="vb" AutoEventWireup="false" MasterPageFile="~/Site.Master"
    CodeBehind="wbfCabJournee.aspx.vb" Inherits="MngConsul.wbfCabJournee" %>

<asp:Content ID="cTitle" ContentPlaceHolderID="TitleContent" runat="server">
    <asp:Literal ID="litTitre" runat="server" />
</asp:Content>

<asp:Content ID="cHead" ContentPlaceHolderID="HeadContent" runat="server">
<link rel="preconnect" href="https://fonts.googleapis.com">
<link rel="stylesheet" href="https://fonts.googleapis.com/css2?family=Nunito:wght@400;600;700;800&display=swap">
<link rel="stylesheet" href="css/cabMessages.css?v=2026122402">
<style>
/* ---- « Ma journée » (maquette v2) : tout est confiné sous #mj pour ne pas
      déteindre sur le reste du portail (Site.Master). ---- */
#mj{
  --encre:#0E1F3D; --encre2:#44536E; --encre3:#6A7891;
  --fond:#F2F5F9; --filet:#E3E9F1; --bord:#D5DDE8; --champ:#F7F9FC; --pastille:#E8EDF5;
  --choisi:#E3EBF7; --marine:#1B4F9C; --marine-fonce:#143A73; --nuit:#0E1F3D; --or:#D9A03C;
  --rouge:#B3261E; --rouge-pale:#FDECEC; --ambre:#9A5B00; --ambre-pale:#FFF4DF; --vert:#1E6B3A; --vert-pale:#E6F4EA;
  color:var(--encre);font-size:15px;
  font-family:Nunito,system-ui,-apple-system,"Segoe UI",Roboto,Arial,sans-serif;
}
#mj *{box-sizing:border-box}
#mj button,#mj select,#mj textarea,#mj input{font:inherit;color:inherit}
#mj a{color:inherit}
#mj h1{font-size:30px;font-weight:800;margin:0}
#mj .chapeau{color:var(--encre2);font-size:16px;margin:6px 0 18px}
#mj .btn{background:var(--marine);color:#fff;border:0;border-radius:999px;height:44px;padding:0 20px;font-weight:800;cursor:pointer;white-space:nowrap}
#mj .btn:hover{background:var(--marine-fonce)}
#mj .btn-ghost{border:1px solid var(--bord);background:#fff;border-radius:999px;padding:7px 12px;font-weight:700;cursor:pointer}
#mj a.btn-ghost{text-decoration:none;color:inherit;display:inline-flex;align-items:center}
#mj a.btn-ghost[hidden]{display:none}
#mj .dt-ouvrir{display:block;font-size:12px;font-weight:700;color:#1B4F9C;margin-top:2px}
#mj .btn-ghost:hover{border-color:var(--marine)}
#mj .lien{background:none;border:0;color:var(--encre2);font-weight:800;font-size:14px;cursor:pointer;padding:4px 6px;border-radius:8px}
#mj .lien:hover{background:var(--fond);color:var(--encre)}

#mj .mj-demo{display:flex;gap:8px;align-items:center;background:var(--ambre-pale);color:var(--ambre);border-radius:12px;padding:10px 14px;font-weight:700;font-size:13.5px;margin-bottom:14px}
#mj .mj-demo svg{width:18px;height:18px;flex:none}

#mj .mj-tete{display:flex;align-items:flex-end;gap:16px;flex-wrap:wrap;margin-bottom:14px}
#mj .mj-tete .chapeau{margin:4px 0 0}
#mj .mj-vue{margin-left:auto;display:flex;align-items:center;gap:10px;font-size:12px;letter-spacing:.08em;font-weight:800;color:var(--encre3);text-transform:uppercase}
#mj .mj-vue select{border:1px solid var(--bord);background:#fff;border-radius:12px;height:42px;padding:0 12px;font-weight:800;font-size:15px;color:var(--encre);letter-spacing:0;text-transform:none;min-width:230px}
#mj .mj-vue em{font-style:normal;background:var(--pastille);color:var(--encre2);border-radius:999px;padding:1px 7px;font-size:11px;letter-spacing:.04em}

#mj .mj-tuiles{display:grid;grid-template-columns:repeat(4,1fr);gap:12px;margin-bottom:16px}
#mj .mj-tuile{display:block;text-align:left;text-decoration:none;background:#fff;border:1px solid var(--filet);border-radius:18px;padding:14px 16px;cursor:pointer;color:var(--encre)}
#mj .mj-tuile:hover{border-color:var(--marine)}
#mj .mj-tuile[aria-pressed=true]{outline:3px solid var(--marine);outline-offset:-1px}
#mj .mj-tuile small{display:block;font-size:12px;letter-spacing:.06em;font-weight:800;color:var(--encre3);text-transform:uppercase}
#mj .mj-tuile b{display:block;font-size:30px;font-weight:800;line-height:1.1;margin-top:2px}
#mj .mj-tuile span{color:var(--encre2);font-size:13.5px}
#mj .mj-tuile.rouge{border-left:6px solid var(--rouge)}#mj .mj-tuile.rouge b{color:var(--rouge)}
#mj .mj-tuile.ambre{border-left:6px solid var(--or)}#mj .mj-tuile.ambre b{color:var(--ambre)}
#mj .mj-tuile.nuit{background:var(--nuit);border-color:var(--nuit);color:#fff}
#mj .mj-tuile.nuit small{color:var(--or)}#mj .mj-tuile.nuit span{color:#C9D3E3}

#mj .mj-grille{display:grid;grid-template-columns:1fr;gap:16px;align-items:start}
#mj .mj-bandeau{display:flex;align-items:stretch;background:#fff;border:1px solid var(--filet);border-radius:20px;padding:14px 22px;gap:0}
#mj .bd-titre{padding-right:22px;border-right:1px solid var(--filet);display:flex;flex-direction:column;justify-content:center}
#mj .bd-titre h1{margin:0;font-size:24px;line-height:1.15}#mj .bd-titre p{margin:4px 0 0;color:var(--encre2);font-size:14px}
#mj .bd-col{background:none;border:0;border-right:1px solid var(--filet);padding:4px 18px;display:flex;flex-direction:column;justify-content:center;gap:6px;text-align:left;cursor:pointer;color:var(--encre);text-decoration:none;font:inherit}
#mj .bd-col:hover b{color:var(--marine);text-decoration:underline}
#mj .bd-col b{font-size:14.5px;font-weight:800}#mj .bd-col[hidden]{display:none}
#mj .bd-pas{display:flex;gap:6px;min-height:24px}#mj .bd-pas .bx-pas{font-style:normal}#mj .bd-pas .bx-pas:empty{display:none}
#mj .bd-esp{flex:1;border-right:1px solid var(--filet)}
#mj .bd-msg{border-right:1px solid var(--filet)}
#mj .bd-leg{padding-left:18px;display:flex;flex-direction:column;justify-content:center;gap:6px;color:var(--encre2);font-size:13px}
#mj .bd-leg i{display:inline-block;width:10px;height:10px;border-radius:3px;margin-right:8px;vertical-align:-1px}#mj .bd-leg i.r{background:#D7263D}#mj .bd-leg i.j{background:#F2B705}
#mj .mj-box,#mj .mj-cm{scroll-margin-top:96px}
#mj .mj-box.a60{margin-top:16px;scroll-margin-top:96px}
#mj table.a6-tab .a6-t{font-weight:800}#mj table.a6-tab .a6-cli{font-weight:700;white-space:nowrap}#mj table.a6-tab .a6-ty{color:var(--encre2)}
#mj .mj-file{background:#fff;border:1px solid var(--filet);border-radius:20px;overflow:hidden}
#mj .mj-file-tete{display:flex;align-items:center;gap:10px 14px;flex-wrap:wrap;padding:16px 18px 6px}
#mj .mj-file-tete h2,#mj .mj-carte h2,#mj .mj-sec-tete h2{margin:0;font-size:18px;font-weight:800}
#mj .mj-puces{display:flex;gap:6px;flex-wrap:wrap;margin-left:auto}
#mj .mj-puce{border:1px solid var(--bord);background:#fff;border-radius:999px;padding:5px 11px;font-weight:800;font-size:13px;cursor:pointer}
#mj .mj-puce i{font-style:normal;color:var(--encre3);margin-left:4px}
#mj .mj-puce[aria-pressed=true]{background:var(--nuit);border-color:var(--nuit);color:#fff}
#mj .mj-puce[aria-pressed=true] i{color:#C9D3E3}
#mj .mj-regle{margin:0;padding:0 18px 10px;color:var(--encre3);font-size:13px}
#mj .mj-filtre-actif{margin:0 18px 10px;background:var(--choisi);color:var(--marine-fonce);border-radius:10px;padding:7px 12px;font-weight:800;font-size:13.5px;display:flex;justify-content:space-between;align-items:center;gap:10px}
#mj .mj-filtre-actif[hidden]{display:none}
#mj .mj-filtre-actif button{background:none;border:0;color:var(--marine-fonce);font-weight:800;cursor:pointer;text-decoration:underline}

#mj .rang{padding:6px 16px;background:var(--champ);border-top:1px solid var(--filet);border-bottom:1px solid var(--filet);font-size:12px;letter-spacing:.06em;font-weight:800;color:var(--encre3);text-transform:uppercase;display:flex;gap:8px;align-items:center}
#mj .rang .n{background:var(--nuit);color:#fff;border-radius:999px;min-width:20px;height:20px;display:grid;place-items:center;font-size:11px;letter-spacing:0}
#mj .ech{display:inline-block;border-radius:999px;padding:3px 10px;font-size:12.5px;font-weight:800;white-space:nowrap}
#mj .ech.rouge{background:var(--rouge-pale);color:var(--rouge)}#mj .ech.jaune{background:var(--ambre-pale);color:var(--ambre)}#mj .ech.vert{background:var(--vert-pale);color:var(--vert)}
#mj .btn-p{background:var(--marine);color:#fff;border:0;border-radius:999px;height:38px;padding:0 16px;font-weight:800;cursor:pointer;white-space:nowrap}
#mj .btn-p:hover{background:var(--marine-fonce)}
#mj .btn-lot{background:#DCE7F6;color:var(--marine-fonce);border:0;border-radius:999px;height:38px;padding:0 14px;font-weight:800;cursor:pointer;white-space:nowrap}
#mj .vide-file{padding:30px 18px;text-align:center;color:var(--encre2)}
/* Fenêtre de la facture (iframe) — sous les messages appPopup (z-index 999999) */
#mj .fac-pop{position:fixed;inset:0;z-index:99000;background:rgba(14,31,61,.5);display:flex;align-items:center;justify-content:center;padding:16px}
#mj .fac-pop[hidden]{display:none}
#mj .fac-pop-fen{background:#fff;border-radius:18px;width:min(1400px,96vw);height:92vh;display:flex;flex-direction:column;overflow:hidden;box-shadow:0 24px 70px rgba(14,31,61,.38)}
#mj .fac-pop-tete{display:flex;align-items:center;justify-content:space-between;gap:12px;padding:10px 16px;border-bottom:1px solid var(--filet);font-size:16px}
#mj .fac-pop-fen iframe{flex:1;width:100%;border:0}
#mj .mail-fen{width:min(720px,96vw);height:auto;max-height:94vh}
#mj .mail-fen .fac-pop-tete{padding:8px 14px;font-size:15px}
#mj .mail-meta{display:flex;flex-wrap:wrap;gap:2px 16px;padding:6px 14px;background:#F7F9FC;border-bottom:1px solid var(--filet);font-size:12.5px;color:var(--encre2)}
#mj .mail-meta b{color:var(--encre);margin-right:4px}
#mj .mail-meta .mail-obj{flex-basis:100%;overflow:hidden;text-overflow:ellipsis;white-space:nowrap}
#mj .mail-fen iframe{flex:none;display:block}
#mj .mail-pied{display:flex;justify-content:flex-end;gap:8px;padding:8px 14px;border-top:1px solid var(--filet);background:#fff}
#mj .mail-pied .btn-p{height:36px;padding:0 18px;border-radius:999px}
#mj .mail-pied .btn-p[disabled]{opacity:.6;cursor:default}
/* Boîtes Encaissements / Décaissements */
#mj .mj-box{border-top-width:5px}
#mj .mj-box.enc{border-top-color:#C0392B}
#mj .mj-box.dec{border-top-color:#C0392B}
#mj .mj-box-nb{font-size:13px;font-weight:700;color:var(--encre2)}
#mj .mj-box-tot{margin-left:auto;font-size:18px;font-weight:800;font-variant-numeric:tabular-nums}
#mj .mj-box.enc .mj-box-tot{color:#0F5A3A}
#mj .mj-box.dec .mj-box-tot{color:#A3261C}
/* (T565) Encaissements / décaissements : tableau regroupé (nouvelle maquette) */
#mj .mj-box{border-top-width:1px}#mj .mj-box.enc,#mj .mj-box.dec{border-top-color:var(--filet)}
#mj .bx-tete{display:flex;align-items:center;gap:10px 12px;flex-wrap:wrap;padding:18px 22px 10px}
#mj .bx-tete h2{margin:0 4px 0 0;font-size:19px;font-weight:800}
#mj .bx-pas{min-width:26px;height:24px;border-radius:8px;display:inline-grid;place-items:center;font-size:13px;font-weight:800;padding:0 7px}
#mj .bx-pas.r{background:#D7263D;color:#fff}#mj .bx-pas.j{background:#F2B705;color:var(--nuit)}
#mj .bx-pas:empty{display:none}
#mj .bx-dd{position:relative;display:inline-flex;align-items:center;gap:6px;border:1px solid var(--bord);border-radius:999px;height:42px;padding:0 12px 0 16px;background:#fff;font-size:14px;color:var(--encre2);cursor:pointer}
#mj .bx-dd:hover{border-color:var(--marine)}
#mj .bx-dd select{border:0;background:transparent;font:inherit;font-weight:700;color:var(--encre);cursor:pointer;padding:0 2px;height:38px}
#mj .bx-dd select:focus{outline:none}
#mj .bx-tete .rel-sel{margin-left:0;height:36px}
#mj .bx-tete .mj-box-tot{margin-left:auto;font-size:24px;color:var(--encre)!important}
#mj .bx-impr{border:1px solid var(--bord);background:#fff;border-radius:999px;height:42px;padding:0 14px;font-weight:700;font-size:14px;cursor:pointer;color:var(--encre)}
#mj .bx-impr:hover,#mj .bx-pli:hover{border-color:var(--marine)}
#mj .bx-pli{width:44px;height:44px;border-radius:50%;border:1px solid var(--bord);background:#fff;display:grid;place-items:center;cursor:pointer;color:var(--encre)}
#mj .bx-pli svg{width:18px;height:18px;transition:transform .15s}
#mj .bx-pli[aria-expanded=false] svg{transform:rotate(180deg)}
#mj .bx-corps{padding:0 22px 14px;overflow-x:auto}
#mj .bx-corps[hidden]{display:none}
#mj table.bx-t{width:100%;border-collapse:collapse;font-size:14px}
#mj table.bx-t th{font-size:13px;font-weight:700;color:var(--encre2);text-align:left;padding:8px 8px;white-space:nowrap}
#mj table.bx-t td{padding:9px 8px;border-top:1px solid var(--filet);vertical-align:middle;white-space:nowrap}
#mj table.bx-t .ck{width:26px;padding-left:2px;padding-right:0}
#mj table.bx-t .ck input{width:18px;height:18px;cursor:pointer;accent-color:var(--marine)}
#mj table.bx-t .ck input[disabled]{cursor:not-allowed;opacity:.4}
#mj table.bx-t .pt{width:24px;padding-right:0}
#mj table.bx-t .pt i{display:block;width:10px;height:10px;border-radius:50%;background:var(--nuit)}
#mj table.bx-t .pt i.rouge{background:#D7263D}#mj table.bx-t .pt i.jaune{background:#F2B705}
#mj table.bx-t .py{max-width:260px;overflow:hidden;text-overflow:ellipsis;font-weight:600}
#mj table.bx-t .no{font-family:ui-monospace,Consolas,monospace;font-size:13px;color:var(--encre2);letter-spacing:.03em}
#mj table.bx-t .d{font-weight:600}
#mj table.bx-t .rl{font-size:13px;color:var(--encre2)}
#mj table.bx-t .rl.ret{color:#A3261C}
#mj table.bx-t .r{text-align:right;font-variant-numeric:tabular-nums;font-weight:800}
#mj table.bx-t .gs{font-size:13px;color:var(--encre2);max-width:130px;overflow:hidden;text-overflow:ellipsis}
#mj table.bx-t .ac{text-align:right;width:84px}
#mj .bx-oeil{width:32px;height:32px;border-radius:50%;border:1px solid var(--bord);background:#fff;display:grid;place-items:center;cursor:pointer;color:var(--encre)}
#mj .bx-oeil:hover{border-color:var(--marine)}
#mj .bx-oeil[disabled]{opacity:.35;cursor:default}
#mj .bx-oeil svg{width:17px;height:17px}
#mj .bx-agir{background:var(--nuit);color:#fff;border:0;border-radius:999px;height:34px;padding:0 20px;font-weight:800;font-size:14px;cursor:pointer}
#mj .bx-agir:hover{background:var(--marine-fonce)}
#mj table.bx-t tr.bx-g td{font-weight:800;font-size:14.5px;padding-top:12px;color:var(--encre)}
#mj table.bx-t tr.bx-g small{font-weight:600;color:var(--encre2);font-size:13px;margin-left:8px}
#mj table.bx-t .lien-histo{border:0;background:none;padding:0;font:inherit;font-size:13px;color:var(--marine-fonce);cursor:pointer;text-decoration:underline dotted}
#mj .bx-vide{padding:18px 4px;color:var(--encre2)}
#mj .mj-box[hidden]{display:none}
/* (T567) Activités entre le comptable et son client */
#mj .bx-tete2{padding-top:0}
#mj .bx-nouv{display:inline-flex;align-items:center;gap:8px;background:var(--nuit);color:#fff;border:0;border-radius:999px;height:42px;padding:0 20px;font-weight:800;font-size:14.5px;cursor:pointer}
#mj .bx-nouv:hover{background:var(--marine-fonce)}
#mj .mj-box.act .mj-filtre-actif{margin:0 22px 8px}
#mj table.bx-t .pt i.bleu{background:#4A90D9}#mj table.bx-t .pt i.noir{background:var(--nuit)}
#mj table.ac-tab .ac-cli{font-weight:800;max-width:230px;overflow:hidden;text-overflow:ellipsis}
#mj table.ac-tab .ac-t{font-weight:800;max-width:330px;overflow:hidden;text-overflow:ellipsis}
#mj .ac-hf{display:inline-block;border:1.5px solid var(--nuit);border-radius:999px;padding:1px 9px;font-size:12px;font-weight:800;margin-left:6px;vertical-align:middle;white-space:nowrap}
#mj table.ac-tab tr.ac-sous td{border-top:0;padding-top:3px;padding-bottom:7px;font-size:14px}
#mj table.ac-tab tr.ac-sous .pt{white-space:nowrap}
#mj table.ac-tab tr.ac-sous .pt i{display:inline-block;vertical-align:middle;margin-left:6px}
#mj table.ac-tab tr.ac-sous .pt i:not([class]),#mj table.ac-tab tr.ac-sous .pt i[class=""]{background:#AEBBCD}
#mj .ac-ret{color:var(--encre3);font-size:15px}
#mj table.ac-tab tr.ac-sous .ac-cli{font-weight:600}
#mj table.ac-tab .ac-de{color:var(--encre2);font-weight:400}
#mj table.ac-tab .ac-tx{max-width:330px;overflow:hidden;text-overflow:ellipsis;padding-left:28px}
#mj table.ac-tab .cm-f{width:28px;height:28px;border-radius:50%;display:inline-grid;place-items:center;background:#E8EEF7;color:var(--marine);vertical-align:middle}
#mj table.ac-tab .cm-f.sort{background:var(--nuit);color:#fff}
#mj table.ac-tab .cm-f svg{width:14px;height:14px}
.cm-pop .ac-fen{width:min(720px,96vw)}
.cm-pop .ac-fen .cm-b{white-space:nowrap}.cm-pop .ac-fen .cm-pied{flex-wrap:wrap}
.cm-pop .ac-fen .ac-hf{display:inline-block;border:1.5px solid #0E1F3D;border-radius:999px;padding:1px 9px;font-size:12px;font-weight:800;vertical-align:middle}
.cm-pop .ac-desc{margin:0 0 10px;color:#44536E;font-size:14.5px;white-space:pre-wrap}
.cm-pop .ac-etat{display:flex;gap:12px;flex-wrap:wrap;align-items:flex-end;background:#F6F8FB;border-radius:14px;padding:10px 14px;margin-bottom:8px}
.cm-pop .ac-etat span{display:block;font-size:12px;font-weight:800;color:#6A7891;margin-bottom:3px}
.cm-pop .ac-etat select,.cm-pop .ac-form select,.cm-pop .ac-form input{border:1px solid #C9D5E6;border-radius:10px;height:38px;padding:0 10px;font:inherit;background:#fff;width:100%}
.cm-pop .ac-etat b{display:block;height:38px;line-height:38px}
.cm-pop .ac-form{display:grid;grid-template-columns:1fr 1fr;gap:10px 14px}
.cm-pop .ac-form label span{display:block;font-weight:800;font-size:14px;margin-bottom:5px}
.cm-pop .ac-form .ac-l2{grid-column:1 / -1}
.cm-pop .ac-form .ac-ck{display:flex;align-items:center;gap:8px;font-weight:700}
.cm-pop .ac-form .ac-ck input{width:18px;height:18px;accent-color:#1B4F9C}
.cm-pop a.ac-lien{display:inline-flex;align-items:center;text-decoration:none;color:#0E1F3D}
#mj .vide-file b{display:block;font-size:18px;color:var(--encre);margin-bottom:4px}

#mj .mj-cote{display:grid;grid-template-columns:minmax(0,1fr) 300px;gap:16px;align-items:stretch}
#mj .mj-carte{background:#fff;border:1px solid var(--filet);border-radius:20px;padding:16px 18px}
#mj .mj-carte h2{display:inline-block;margin-right:10px;margin-bottom:10px}
#mj #equipe{display:grid;grid-template-columns:repeat(5,minmax(0,1fr));gap:8px}
#mj .pers{width:100%;display:grid;grid-template-columns:36px minmax(0,1fr);gap:6px 10px;align-items:center;border:1px solid var(--filet);background:none;text-align:left;padding:10px;border-radius:14px;cursor:pointer;color:inherit;align-content:start}
#mj .pers:hover{background:var(--fond)}
#mj .pers[aria-pressed=true]{background:var(--choisi);border-color:var(--marine)}
#mj .pers .ini{width:36px;height:36px;border-radius:50%;background:#F2D9A6;color:var(--nuit);display:grid;place-items:center;font-weight:800;font-size:13px}
#mj .pers .ini.patron{background:var(--nuit);color:var(--or)}
#mj .pers b{font-size:14.5px;line-height:1.2}
#mj .pers .nb{grid-column:1 / -1;font-weight:800;font-size:13px;color:var(--encre2);white-space:nowrap}
#mj .pers .nb.trop{color:var(--rouge)}
#mj .pers .jauge{grid-column:1 / -1;height:8px;border-radius:999px;background:var(--pastille);overflow:hidden;display:flex}
#mj .pers .jauge i{display:block;height:100%}
#mj .pers .jauge .j1{background:var(--rouge)}#mj .pers .jauge .j2{background:var(--or)}#mj .pers .jauge .j3{background:#AEBBCD}
#mj .pers .abs{grid-column:1 / -1;font-size:12.5px;font-weight:800;color:var(--ambre)}
#mj .mj-aide{display:inline;margin:8px 0 0;font-size:12.5px;color:var(--encre3)}
#mj .mj-60{background:var(--nuit);border-color:var(--nuit);color:#fff}
#mj .mj-60-t{display:flex;align-items:center;gap:10px;margin-bottom:6px}
#mj .mj-60-t h2{margin:0;color:#fff}
#mj .mj-60 p{margin:0 0 8px;color:#C9D3E3;font-size:14px;line-height:1.45}
#mj .mj-60 p b{color:var(--or);font-size:18px}
#mj .lien-fl{color:var(--or);font-weight:800;text-decoration:none;font-size:14px}

#mj .ava60{display:inline-block;width:34px;height:34px;flex:none}
#mj .ava60.grand{width:56px;height:56px}
#mj .ava60.petit{width:26px;height:26px;margin-top:1px}
#mj .ava60 svg{width:100%;height:100%;display:block}

#mj .mj-ech{margin-top:18px;background:#fff;border:1px solid var(--filet);border-radius:20px;padding:16px 18px}
#mj .mj-sec-tete{display:flex;align-items:baseline;gap:10px;flex-wrap:wrap;margin-bottom:12px}
#mj .mj-sous{color:var(--encre3);font-weight:700;font-size:13.5px}
#mj .mj-sec-tete .lien{margin-left:auto;color:var(--marine-fonce)}
#mj .mj-bande{display:grid;grid-template-columns:repeat(5,1fr);gap:8px}
#mj .sem{background:var(--champ);border-radius:14px;padding:10px;min-height:110px}
#mj .sem h3{margin:0 0 8px;font-size:12px;letter-spacing:.06em;font-weight:800;color:var(--encre3);text-transform:uppercase}
#mj .sem.charge{background:var(--ambre-pale)}
#mj .sem.charge h3::after{content:" · " attr(data-charge);color:var(--ambre)}
#mj .jalon{display:flex;align-items:center;gap:8px;background:#fff;border:1px solid var(--filet);border-radius:10px;padding:6px 8px;margin-bottom:6px;font-size:13px}
#mj .jalon .d{font-weight:800;min-width:42px;color:var(--encre2)}
#mj .jalon .t{flex:1;font-weight:700;line-height:1.25}
#mj .jalon .c{background:var(--nuit);color:#fff;border-radius:999px;min-width:24px;height:22px;padding:0 6px;display:grid;place-items:center;font-weight:800;font-size:12px}

/* Ligne d'activité */
#mj .ligne-a{display:grid;grid-template-columns:118px minmax(0,1fr) 112px 170px 150px;gap:4px 14px;align-items:center;padding:9px 16px 9px 14px;border-bottom:1px solid var(--filet);border-left:5px solid transparent}
#mj .ligne-a:last-child{border-bottom:0}
#mj .ligne-a:hover{background:#F7FAFE}
#mj .ligne-a.rouge{border-left-color:var(--rouge)}#mj .ligne-a.jaune{border-left-color:var(--or)}#mj .ligne-a.vert{border-left-color:#3E9B62}
#mj .ld-ech{display:flex;align-items:center;gap:7px;font-weight:800;font-size:13.5px;line-height:1.2}
#mj .ld-ech .pt{width:9px;height:9px;border-radius:50%;flex:none}
#mj .ligne-a.rouge .ld-ech{color:var(--rouge)}#mj .ligne-a.rouge .pt{background:var(--rouge)}
#mj .ligne-a.jaune .ld-ech{color:var(--ambre)}#mj .ligne-a.jaune .pt{background:var(--or)}
#mj .ligne-a.vert .ld-ech{color:var(--vert)}#mj .ligne-a.vert .pt{background:#3E9B62}
#mj .ld-quoi{min-width:0;display:flex;flex-direction:column;gap:1px}
#mj .ld-quoi .l1{font-weight:800;font-size:15px;display:flex;align-items:center;gap:6px;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
#mj .ld-quoi .l2{font-size:13.5px;color:var(--encre2);white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
#mj .ld-quoi .l2 b{color:var(--encre)}
#mj .s60{flex:none;width:20px;height:20px;border-radius:50%;background:#111;color:var(--or);font-size:9.5px;font-weight:800;display:inline-grid;place-items:center}
#mj .ld-voir{border:0;background:none;color:var(--marine-fonce);font-weight:800;font-size:13px;cursor:pointer;text-decoration:underline;padding:0 2px}
#mj .ld-mt{text-align:right;font-weight:800;font-variant-numeric:tabular-nums;font-size:14.5px}
#mj .rs{display:flex;align-items:center;gap:6px;min-width:0}
#mj .ini2{width:26px;height:26px;border-radius:50%;background:#F2D9A6;color:var(--nuit);display:grid;place-items:center;font-weight:800;font-size:10.5px;flex:none}
#mj .ini2+.ini2{margin-left:-12px;box-shadow:0 0 0 2px #fff}
#mj .rs-n{font-size:13.5px;font-weight:700;color:var(--encre2);white-space:nowrap}
#mj .rs select{border:1px solid transparent;background:transparent;border-radius:8px;height:32px;padding:0 4px;font-weight:700;font-size:13.5px;color:var(--encre);min-width:0;flex:1;cursor:pointer}
#mj .rs select:hover,#mj .rs select:focus{border-color:var(--bord);background:#fff}
#mj .ld-act{display:flex;justify-content:flex-end}
#mj .ld-act .btn-p,#mj .ld-act .btn-lot{height:34px;padding:0 14px;font-size:14px;width:100%}
#mj .ld-clients{grid-column:2 / -1;display:flex;flex-wrap:wrap;gap:6px;padding:2px 0 4px}
#mj .ld-clients button{border:1px solid var(--bord);background:#fff;border-radius:999px;padding:4px 10px;font-size:13px;cursor:pointer;color:var(--encre2)}
#mj .ld-clients button b{color:var(--encre)}
#mj .ld-clients button:hover{border-color:var(--marine)}
/* Factures en retard : dépliant par client, puis ses factures */
#mj .ld-fac{grid-column:2 / -1;display:flex;flex-direction:column;gap:6px;padding:4px 0 6px}
#mj .fc{border:1px solid var(--bord);border-radius:12px;background:#fff;overflow:hidden}
#mj .fc-t{display:flex;align-items:center;gap:10px;width:100%;border:0;background:#F7F9FC;padding:8px 12px;font:inherit;font-size:13.5px;cursor:pointer;text-align:left;color:var(--encre)}
#mj .fc-t:hover{background:#EEF3FA}
#mj .fc-t .fl{font-size:11px;color:var(--encre2);width:12px;flex:none}
#mj .fc-t .fn{font-weight:800;flex:1;min-width:0;overflow:hidden;text-overflow:ellipsis;white-space:nowrap}
#mj .fc-t .fq{color:var(--encre2);font-size:12.5px;white-space:nowrap}
#mj .fc-t .fm{font-weight:800;font-variant-numeric:tabular-nums;white-space:nowrap}
#mj table.fc-l{width:100%;border-collapse:collapse;font-size:13px}
#mj table.fc-l th{font-size:11px;text-transform:uppercase;letter-spacing:.03em;color:var(--encre2);text-align:left;padding:6px 10px;border-top:1px solid var(--bord)}
#mj table.fc-l td{padding:6px 10px;border-top:1px solid var(--bord);vertical-align:middle}
#mj table.fc-l .r{text-align:right;font-variant-numeric:tabular-nums;white-space:nowrap}
#mj table.fc-l .ret{color:#A3261C;font-size:12px;font-weight:700}
#mj .histo-fen{width:min(620px,94vw);height:auto;max-height:80vh}
#mj .histo-l{padding:10px 16px 14px;overflow:auto}
#mj table.histo-t{width:100%;border-collapse:collapse;font-size:13px}
#mj table.histo-t th{font-size:11px;text-transform:uppercase;letter-spacing:.03em;color:var(--encre2);text-align:left;padding:6px 8px;border-bottom:1px solid var(--bord)}
#mj table.histo-t td{padding:7px 8px;border-bottom:1px solid var(--bord)}
#mj .histo-pied,#mj .histo-vide{font-size:12.5px;color:var(--encre2);margin:10px 0 0}
#mj table.fc-l th.ck,#mj table.fc-l td.ck{width:28px;padding-right:0}
#mj table.fc-l td.ck input,#mj table.fc-l th.ck input{width:16px;height:16px;cursor:pointer;accent-color:#1B4F9C}
#mj table.fc-l td.ck input[disabled]{cursor:not-allowed;opacity:.45}
#mj table.fc-l button.lien-histo{font-weight:600;color:#1B4F9C;padding:0;text-decoration:underline dotted}
#mj .mj-file-tete .rel-sel{margin-left:auto;height:32px;font-size:13px;padding:0 14px}
#mj .mj-file-tete .rel-sel[disabled]{opacity:.7;cursor:progress}
#mj table.fc-l .stp-oui{color:#0F7A3A;font-weight:800;font-size:12px;white-space:nowrap}
#mj table.fc-l .stp-non{color:#5B6B86;font-weight:700;font-size:12px}
#mj table.fc-l .stp-att{color:#635BFF;font-weight:700;font-size:12px;white-space:nowrap}
#mj table.fc-l .rel{font-size:12px;color:var(--encre2);white-space:nowrap}
#mj table.fc-l button.btn-rel{background:#1B4F9C;color:#fff;border-radius:999px;padding:3px 10px;text-decoration:none;margin-right:4px}
#mj table.fc-l button.btn-rel:hover{background:#143A73}
#mj table.fc-l button.btn-rel[disabled]{background:#AEBBCD;cursor:default}
#mj table.fc-l a,#mj table.fc-l button{font:inherit;font-size:12.5px;font-weight:700;color:var(--marine-fonce);background:none;border:0;cursor:pointer;padding:0 4px;text-decoration:underline}

/* Fenêtre de détail d'une activité */
#mj #d60{border:0;border-radius:22px;padding:0;color:var(--encre);width:min(900px,calc(100% - 24px));max-height:calc(100vh - 32px);box-shadow:0 24px 70px rgba(14,31,61,.38)}
#mj #d60::backdrop{background:rgba(14,31,61,.5)}
#mj #d60 [hidden]{display:none!important}
#mj #d60[open]{display:flex;flex-direction:column}
#mj .dt-tete{display:flex;gap:14px;align-items:flex-start;padding:18px 22px 14px;border-bottom:1px solid var(--filet)}
#mj .dt-id{flex:1;min-width:0}
#mj .dt-id small{font-size:12px;letter-spacing:.08em;font-weight:800;color:var(--encre3);text-transform:uppercase}
#mj .dt-id h2{margin:2px 0 8px;font-size:21px;line-height:1.25}
#mj .dt-meta{display:flex;gap:8px;flex-wrap:wrap;align-items:center}
#mj .dt-meta .ch{background:var(--fond);border-radius:999px;padding:4px 10px;font-size:13.5px;color:var(--encre2)}
#mj .dt-meta .ch b{color:var(--encre)}
#mj .d60-fermer{border:0;background:var(--fond);width:38px;height:38px;border-radius:50%;cursor:pointer;display:grid;place-items:center;flex:none}
#mj .d60-fermer svg{width:17px;height:17px}
#mj .dt-corps{padding:16px 22px;overflow:auto}
#mj .dt-pq{display:flex;gap:10px;align-items:baseline;flex-wrap:wrap;border-radius:12px;padding:10px 14px;font-size:14.5px;margin-bottom:12px}
#mj .dt-pq b{font-size:12px;letter-spacing:.06em;text-transform:uppercase}
#mj .dt-pq.rouge{background:var(--rouge-pale);color:#7A1A14}#mj .dt-pq.rouge b{color:var(--rouge)}
#mj .dt-pq.jaune{background:var(--ambre-pale);color:#5E3A00}#mj .dt-pq.jaune b{color:var(--ambre)}
#mj .dt-pq.vert{background:var(--vert-pale);color:#174F2C}#mj .dt-pq.vert b{color:var(--vert)}
#mj .dt-dit{display:flex;gap:10px;align-items:flex-start;margin:0 0 16px;font-weight:700;line-height:1.45}
#mj .dt-grille{display:grid;grid-template-columns:1.15fr 1fr;gap:20px}
#mj .dt-corps h3{margin:0 0 8px;font-size:12px;letter-spacing:.08em;font-weight:800;color:var(--encre3);text-transform:uppercase}
#mj .dt-corps .h3b{margin-top:16px}
#mj .dt-et{list-style:none;margin:0;padding:0;display:flex;flex-direction:column;gap:6px}
#mj .dt-et li{display:flex;align-items:center;gap:10px;border:1px solid var(--filet);border-radius:12px;padding:8px 10px;font-size:14.5px}
#mj .dt-et li.fait{background:var(--champ);color:var(--encre2)}
#mj .dt-et li.fait .tx{text-decoration:line-through;text-decoration-color:#AEBBCD}
#mj .dt-et li.ici{border:2px solid var(--marine);background:#F3F7FD;font-weight:800}
#mj .dt-et .tx{flex:1}
#mj .dt-et em{display:block;font-style:normal;font-size:12px;color:var(--marine);font-weight:800}
#mj .dt-et .q{min-width:54px;text-align:center;border-radius:999px;padding:3px 8px;font-size:12px;font-weight:800;color:#fff}
#mj .dt-et .q60{background:#111;color:var(--or)}#mj .dt-et .qcab{background:#C0632A}#mj .dt-et .qcli{background:#1E6B3A}
#mj .dt-et li.fait .q::after{content:" ✓"}
#mj .dt-don{display:grid;grid-template-columns:auto 1fr;gap:6px 14px;margin:0 0 14px;font-size:14.5px;background:var(--champ);border-radius:12px;padding:12px 14px}
#mj .dt-don dt{color:var(--encre3);font-weight:700}#mj .dt-don dd{margin:0;font-weight:800}
#mj .dt-pcs{list-style:none;margin:0 0 14px;padding:0;display:flex;flex-direction:column;gap:6px}
#mj .dt-pcs li{display:flex;align-items:center;gap:8px;border:1px solid var(--filet);border-radius:10px;padding:7px 10px;font-weight:700;font-size:14px;color:var(--marine-fonce)}
#mj .dt-pcs svg{width:16px;height:16px;flex:none}
#mj .dt-droit{border-left:4px solid #C0632A;background:#FBF1EA;border-radius:0 10px 10px 0;padding:8px 12px;font-size:14px;line-height:1.4}
#mj .dt-droit b{display:block;font-size:12px;letter-spacing:.06em;text-transform:uppercase;color:#C0632A}
#mj .dt-lot{width:100%;border-collapse:collapse;font-size:14px}
#mj .dt-lot th{font-size:11.5px;letter-spacing:.06em;color:var(--encre3);text-align:left;padding:6px 8px;border-bottom:1px solid var(--filet);text-transform:uppercase}
#mj .dt-lot td{padding:8px;border-bottom:1px solid var(--filet);vertical-align:middle}
#mj .dt-lot td b{display:block}#mj .dt-lot td small{color:var(--encre3)}
#mj .dt-lot .r{text-align:right;font-weight:800;white-space:nowrap}
#mj .dt-lot input{width:20px;height:20px;accent-color:var(--marine)}
#mj .dt-lot tr.exclu td{opacity:.45}#mj .dt-lot tr.exclu b{text-decoration:line-through}
#mj .d60-auto{display:flex;gap:10px;align-items:flex-start;background:#FFF8EA;border:1px solid #F1D9A6;border-radius:14px;padding:10px 12px;cursor:pointer;font-size:14px;line-height:1.4;margin-top:16px}
#mj .d60-auto input{width:20px;height:20px;accent-color:var(--marine);margin-top:1px;flex:none}
#mj .d60-auto b{display:block;color:var(--ambre);font-size:12px;letter-spacing:.06em;text-transform:uppercase}
#mj .d60-pied{display:flex;justify-content:flex-end;align-items:center;gap:10px;padding:12px 20px;border-top:1px solid var(--filet);background:var(--champ)}
#mj .dt-total{margin-right:auto;color:var(--encre2);font-size:14px}
#mj .dt-total b{color:var(--encre)}
#mj #d60-ok[disabled]{background:#AEBBCD;cursor:not-allowed}

#mj .toast{position:fixed;left:50%;bottom:24px;transform:translateX(-50%);background:var(--nuit);color:#fff;border-radius:999px;padding:12px 18px;font-weight:800;display:flex;gap:14px;align-items:center;box-shadow:0 8px 24px rgba(14,31,61,.25);z-index:60}
#mj .toast[hidden]{display:none}
#mj .toast button{background:none;border:0;color:var(--or);font-weight:800;cursor:pointer}

#mj button:focus-visible,#mj select:focus-visible,#mj a:focus-visible{outline:2px solid var(--marine);outline-offset:2px}

/* Vue d'une seule personne : on retire ce qui est de trop */
#mj.vue-perso .mj-equipe,#mj.vue-perso .mj-ech,#mj.vue-perso .mj-tuile.nuit,#mj.vue-perso .rs,#mj.vue-perso .mj-regle{display:none!important}
#mj.vue-perso .mj-tuiles{grid-template-columns:repeat(3,1fr)}
#mj.vue-perso .ligne-a{grid-template-columns:118px minmax(0,1fr) 112px 150px}
#mj .mj-perso{display:flex;flex-direction:column;gap:12px;justify-content:center}
#mj .mj-perso[hidden]{display:none}
#mj .pv-t{display:flex;align-items:center;gap:12px}
#mj .pv-t .ini{width:44px;height:44px;border-radius:50%;background:#F2D9A6;color:var(--nuit);display:grid;place-items:center;font-weight:800;font-size:15px;flex:none}
#mj .pv-t .ini.patron{background:var(--nuit);color:var(--or)}
#mj .pv-t h2{margin:0!important;font-size:18px}
#mj .pv-t small{display:block;color:var(--encre3);font-weight:700}
#mj .pv-retour{margin-left:auto;color:var(--marine-fonce)}
#mj .pv-note{margin:0;background:var(--choisi);color:var(--marine-fonce);border-radius:10px;padding:8px 12px;font-weight:800;font-size:13.5px}
#mj .pv-note.abs{background:var(--ambre-pale);color:var(--ambre)}
#mj .pv-note.trop{background:var(--rouge-pale);color:var(--rouge)}

@media (max-width:1180px){#mj .mj-cote{grid-template-columns:1fr}#mj #equipe{grid-template-columns:repeat(3,minmax(0,1fr))}#mj .mj-bande{grid-template-columns:repeat(3,1fr)}}
@media (max-width:1100px){
  #mj .ligne-a{grid-template-columns:104px minmax(0,1fr) 150px 140px}#mj .ld-mt{display:none}
  #mj.vue-perso .ligne-a{grid-template-columns:104px minmax(0,1fr) 140px}
}
@media (max-width:860px){
  #mj .mj-tuiles{grid-template-columns:1fr 1fr}
  #mj #equipe{grid-template-columns:1fr 1fr}
  #mj .mj-bande{grid-template-columns:repeat(auto-fit,minmax(150px,1fr))}
  #mj .sem{min-width:0}
  #mj .mj-vue{margin-left:0;width:100%}#mj .mj-vue select{flex:1;min-width:0}
  #mj .mj-puces{margin-left:0}
}
@media (max-width:760px){
  #mj .ligne-a{grid-template-columns:minmax(0,1fr) auto;gap:4px 10px}
  #mj .ld-ech{grid-column:1;grid-row:1}
  #mj .ld-quoi{grid-column:1 / -1;grid-row:2}
  #mj .ld-quoi .l1,#mj .ld-quoi .l2{white-space:normal}
  #mj .ld-mt{display:block;grid-column:2;grid-row:1}
  #mj .rs{grid-column:1;grid-row:3}
  #mj .ld-act{grid-column:2;grid-row:3}
  #mj .ld-act .btn-p,#mj .ld-act .btn-lot{width:auto}
  #mj .ld-clients{grid-column:1 / -1}
  #mj.vue-perso .ligne-a{grid-template-columns:minmax(0,1fr) auto}#mj.vue-perso .mj-tuiles{grid-template-columns:1fr 1fr}
  #mj .dt-grille{grid-template-columns:1fr}#mj .dt-tete,#mj .dt-corps{padding-left:16px;padding-right:16px}#mj .d60-pied{flex-wrap:wrap}#mj .dt-total{flex-basis:100%}
}
@media (max-width:520px){#mj #equipe{grid-template-columns:1fr}}
/* Accueil sans tâche (wbfCabJournee.aspx.vb, AfficherVide) */
#mj .mj-vide{background:#fff;border:1px solid var(--bord);border-radius:20px;padding:34px 32px;max-width:1240px}
#mj .mj-vide h2{font-size:22px;font-weight:800;margin:0 0 6px}
#mj .mj-vide>p{color:var(--encre2);font-size:16px;line-height:1.5;margin:0}
#mj .mj-vide ol{list-style:none;counter-reset:e;margin:24px 0 0;padding:0;display:grid;grid-template-columns:repeat(auto-fit,minmax(200px,1fr));gap:16px}
#mj .mj-vide li{counter-increment:e;background:var(--fond);border-radius:16px;padding:20px;display:flex;flex-direction:column;gap:8px}
#mj .mj-vide li::before{content:counter(e);width:30px;height:30px;border-radius:50%;background:var(--marine);color:#fff;font-weight:800;display:grid;place-items:center}
#mj .mj-vide li p{margin:0;color:var(--encre2);font-size:14.5px;line-height:1.45}
#mj .mj-vide a.btn{display:inline-flex;align-items:center;justify-content:center;text-decoration:none;color:#fff;margin-top:auto;white-space:normal;text-align:center;line-height:1.2}
#mj .mj-vide>a.btn{margin-top:20px}
</style>
</asp:Content>

<asp:Content ID="cMain" ContentPlaceHolderID="MainContent" runat="server">
<%-- Aucune tâche à faire : accueil vide (nouveau cabinet) ou « rien à faire » ; sinon la journée. --%>
<asp:Literal ID="litVide" runat="server" Visible="false" />
<asp:PlaceHolder ID="phJournee" runat="server">
<div id="mj">
  <div class="mj-demo">
    <svg aria-hidden="true" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><circle cx="12" cy="12" r="10"/><path d="M12 8v5M12 16h.01"/></svg>
    Données de démonstration — « Ma journée » n'est pas encore branchée sur vos vraies tâches.
  </div>

  <div class="mj-tete">
    <label class="mj-vue">Connecté comme <em>démo</em>
      <select id="f-qui" aria-label="Personne connectée (démo)"></select>
    </label>
  </div>

  <div class="mj-grille">
    <%-- Bandeau de la journée : pastilles de chaque boîte (rouge : 2 jours ou moins ; jaune : 3 à 7 jours) ; un clic mène à la boîte --%>
    <nav class="mj-bandeau" aria-label="Ma journée">
      <div class="bd-titre"><h1>Ma journée</h1><p id="mj-date"></p></div>
      <a class="bd-col bd-agenda" href="wbfAgenda.aspx"><b>Agenda</b></a>
      <button type="button" class="bd-col" data-bd="enc"><b>Encaissements</b><span class="bd-pas"><i class="bx-pas r" id="bd-r-enc"></i><i class="bx-pas j" id="bd-j-enc"></i></span></button>
      <button type="button" class="bd-col" data-bd="dec"><b>Décaissements</b><span class="bd-pas"><i class="bx-pas r" id="bd-r-dec"></i><i class="bx-pas j" id="bd-j-dec"></i></span></button>
      <button type="button" class="bd-col" data-bd="act"><b>Activités</b><span class="bd-pas"><i class="bx-pas r" id="bd-r-act"></i><i class="bx-pas j" id="bd-j-act"></i></span></button>
      <span class="bd-esp"></span>
      <button type="button" class="bd-col bd-msg" data-bd="cm"><b>Messages</b><span class="bd-pas"><i class="bx-pas r" id="bd-r-cm"></i><i class="bx-pas j" id="bd-j-cm"></i></span></button>
      <div class="bd-leg"><span><i class="r"></i>2 jours ou moins</span><span><i class="j"></i>de 3 à 7 jours</span></div>
    </nav>

    <%-- (T566) Messages internes entre les employés du cabinet (construite par js/cabMessages.js) --%>
    <section class="mj-cm" id="cm" hidden></section>
    <%-- Trois boîtes : 1) encaissements à recevoir, 2) décaissements à payer, 3) le reste, dans l'ordre.
         (T565) Boîtes 1 et 2 : toutes les factures ouvertes (échéance dans 12 mois ou en retard), en tableau
         regroupé (client, responsable, responsabilité), horizon d'échéance, total, Imprimer et repli. --%>
    <section class="mj-file mj-box enc" id="box-enc" aria-labelledby="h-enc" hidden>
      <div class="bx-tete"><h2 id="h-enc">Encaissements à recevoir</h2><span class="bx-pas r" id="nr-enc" title="Échéance dans 2 jours ou moins, ou en retard"></span><span class="bx-pas j" id="nj-enc" title="Échéance de 3 à 7 jours"></span>
        <label class="bx-dd"><span>Regroupé par</span><select data-grp="enc" aria-label="Regroupé par"><option value="client">Client</option><option value="resp">Responsable</option><option value="qui">Responsabilité</option><option value="aucun">Aucun</option></select></label>
        <label class="bx-dd"><span>Échéance</span><select data-hor="enc" aria-label="Échéance"><option value="retard">En retard seulement</option><option value="1">1 mois</option><option value="3">3 mois</option><option value="6">6 mois</option><option value="12" selected>12 mois</option></select></label>
        <button type="button" class="btn-p rel-sel" id="rel-sel" hidden>Relancer la sélection</button>
        <span class="mj-box-tot" id="tot-enc"></span>
        <button type="button" class="bx-impr" data-impr="enc" title="Imprimer">🖨 Imprimer</button>
        <button type="button" class="bx-pli" data-pli="enc" aria-expanded="true" aria-label="Replier"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><path d="M6 15l6-6 6 6"/></svg></button></div>
      <div id="file-enc" class="bx-corps"></div>
    </section>
    <section class="mj-file mj-box dec" id="box-dec" aria-labelledby="h-dec" hidden>
      <div class="bx-tete"><h2 id="h-dec">Décaissements à payer</h2><span class="bx-pas r" id="nr-dec" title="Échéance dans 2 jours ou moins, ou en retard"></span><span class="bx-pas j" id="nj-dec" title="Échéance de 3 à 7 jours"></span>
        <label class="bx-dd"><span>Regroupé par</span><select data-grp="dec" aria-label="Regroupé par"><option value="client">Client</option><option value="resp">Responsable</option><option value="qui">Responsabilité</option><option value="aucun">Aucun</option></select></label>
        <label class="bx-dd"><span>Échéance</span><select data-hor="dec" aria-label="Échéance"><option value="retard">En retard seulement</option><option value="1">1 mois</option><option value="3">3 mois</option><option value="6">6 mois</option><option value="12" selected>12 mois</option></select></label>
        <button type="button" class="btn-p rel-sel" id="rel-sel-dec" hidden>Envoyer la sélection</button>
        <span class="mj-box-tot" id="tot-dec"></span>
        <button type="button" class="bx-impr" data-impr="dec" title="Imprimer">🖨 Imprimer</button>
        <button type="button" class="bx-pli" data-pli="dec" aria-expanded="true" aria-label="Replier"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><path d="M6 15l6-6 6 6"/></svg></button></div>
      <div id="file-dec" class="bx-corps"></div>
    </section>
    <%-- (T567) Boîte 3 : activités entre le comptable et son client (tableau de la maquette) --%>
    <section class="mj-file mj-box act" id="box-act" aria-labelledby="h-file">
      <div class="bx-tete"><h2 id="h-file">Activités entre le comptable et son client</h2><span class="bx-pas r" id="nr-act" title="Échéance dans 2 jours ou moins, ou en retard"></span><span class="bx-pas j" id="nj-act" title="Échéance de 3 à 7 jours"></span>
        <span class="mj-box-tot" id="tot-act"></span>
        <button type="button" class="bx-impr" data-impr="act" title="Imprimer">🖨 Imprimer</button>
        <button type="button" class="bx-pli" data-pli="act" aria-expanded="true" aria-label="Replier"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><path d="M6 15l6-6 6 6"/></svg></button></div>
      <div class="bx-tete bx-tete2">
        <label class="bx-dd"><span>Regroupé par</span><select data-grp="act" aria-label="Regroupé par"><option value="qui">Responsabilité</option><option value="client">Client</option><option value="resp">Responsable</option><option value="type">Type</option><option value="aucun">Aucun</option></select></label>
        <label class="bx-dd"><select id="act-type" aria-label="Type"></select></label>
        <label class="bx-dd"><span>Échéance</span><select data-hor="act" aria-label="Échéance"><option value="retard">En retard seulement</option><option value="1">1 mois</option><option value="3">3 mois</option><option value="6">6 mois</option><option value="12" selected>12 mois</option></select></label>
        <button type="button" class="bx-nouv" data-actnew="1"><span aria-hidden="true">+</span> Activité</button>
      </div>
      <div id="mj-filtre-actif" class="mj-filtre-actif" hidden></div>
      <div id="file" class="bx-corps"></div>
    </section>
  </div>

  <%-- (T568) Activités de 60 : ce que 60 a fait seul pour les clients (journal des dossiers sans auteur) --%>
  <section class="mj-file mj-box a60" id="box-a60" aria-labelledby="h-a60">
    <div class="bx-tete"><h2 id="h-a60">Activités de 60</h2>
      <label class="bx-dd"><span>Regroupé par</span><select data-grp="a60" aria-label="Regroupé par"><option value="date">Date</option><option value="client">Client</option><option value="type">Type</option><option value="resp">Responsable</option><option value="aucun">Aucun</option></select></label>
      <label class="bx-dd"><select id="a60-type" aria-label="Type"></select></label>
      <label class="bx-dd"><span>Période</span><select data-hor="a60" aria-label="Période"><option value="7">7 jours</option><option value="1">1 mois</option><option value="3">3 mois</option><option value="12" selected>12 mois</option></select></label>
      <span class="mj-box-tot" id="tot-a60"></span>
      <button type="button" class="bx-pli" data-pli="a60" aria-expanded="true" aria-label="Replier"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><path d="M6 15l6-6 6 6"/></svg></button>
    </div>
    <div id="file-a60" class="bx-corps"></div>
  </section>

  <%-- Facture ouverte depuis Ma journée : affichée dans une fenêtre, sans quitter la page --%>
  <div class="fac-pop" id="fac-pop" hidden role="dialog" aria-modal="true" aria-labelledby="fac-pop-t">
    <div class="fac-pop-fen">
      <div class="fac-pop-tete"><b id="fac-pop-t">Facture</b><button type="button" class="btn-ghost" id="fac-pop-x">Fermer</button></div>
      <iframe id="fac-pop-f" title="Facture"></iframe>
    </div>
  </div>

  <%-- Confirmation d'une relance : la copie du courriel envoyé --%>
  <div class="fac-pop" id="mail-pop" hidden role="dialog" aria-modal="true" aria-labelledby="mail-pop-t">
    <div class="fac-pop-fen mail-fen">
      <div class="fac-pop-tete"><b id="mail-pop-t">Relance</b><button type="button" class="btn-ghost" id="mail-pop-x">Fermer</button></div>
      <div class="mail-meta" id="mail-pop-meta"></div>
      <iframe id="mail-pop-f" title="Aperçu du courriel" sandbox="allow-same-origin allow-popups allow-popups-to-escape-sandbox"></iframe>
      <div class="mail-pied"><button type="button" class="btn-ghost" id="mail-pop-ann">Annuler</button><button type="button" class="btn-p" id="mail-pop-env">Envoyer la relance</button></div>
    </div>
  </div>

  <div class="fac-pop" id="histo-pop" hidden role="dialog" aria-modal="true" aria-labelledby="histo-pop-t">
    <div class="fac-pop-fen histo-fen">
      <div class="fac-pop-tete"><b id="histo-pop-t">Relances</b><button type="button" class="btn-ghost" id="histo-pop-x">Fermer</button></div>
      <div class="histo-l" id="histo-pop-l"></div>
    </div>
  </div>

  <dialog id="d60" aria-labelledby="d60-titre">
    <div class="dt-tete">
      <span class="ava60 grand" id="d60-ava" aria-hidden="true"></span>
      <div class="dt-id">
        <small id="d60-bloc"></small>
        <h2 id="d60-titre"></h2>
        <div class="dt-meta" id="d60-meta"></div>
      </div>
      <button type="button" class="d60-fermer" id="d60-fermer" aria-label="Fermer"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.4"><path d="M6 6l12 12M18 6L6 18"/></svg></button>
    </div>
    <div class="dt-corps">
      <div class="dt-pq" id="d60-pq"><b>Pourquoi maintenant</b><span id="d60-pq-t"></span></div>
      <p class="dt-dit"><span class="ava60 petit" id="d60-ava2" aria-hidden="true"></span><span id="d60-dit"></span></p>
      <div class="dt-grille">
        <section>
          <h3 id="d60-g-t">Les étapes</h3>
          <div id="d60-gauche"></div>
        </section>
        <section>
          <h3>Ce que 60 a préparé</h3>
          <dl class="dt-don" id="d60-prep"></dl>
          <div id="d60-pcs-z"><h3>Pièces</h3><ul class="dt-pcs" id="d60-pcs"></ul></div>
          <div class="dt-droit"><b>Autorisation</b><span id="d60-droit"></span></div>
        </section>
      </div>
      <label class="d60-auto"><input type="checkbox" id="d60-auto"><span><b>Proposition de 60</b><span id="d60-auto-t"></span></span></label>
    </div>
    <div class="d60-pied">
      <span class="dt-total" id="d60-total"></span>
      <a class="btn-ghost" id="d60-lien" href="#" hidden>Ouvrir la facture</a>
      <button type="button" class="btn-p" id="d60-rel" hidden>Relancer</button>
      <button type="button" class="btn-ghost" id="d60-tard">Plus tard</button>
      <button type="button" class="btn" id="d60-ok"></button>
    </div>
  </dialog>

  <div class="toast" id="toast" role="status" hidden><span id="toast-tx"></span><button type="button" id="toast-annuler">Annuler</button></div>
</div>

<script src="js/cabJournee-i18n.js?v=2026122902"></script>
<script type="text/javascript">
(function(){
const MJ=document.getElementById('mj');
// Langue de la page ; tr('texte français avec {0}', valeur) lit js/cabJournee-i18n.js.
const LG='<asp:Literal ID="litLang" runat="server" />';
const LOC={fr:'fr-CA',en:'en-CA',es:'es'}[LG]||'fr-CA';
const tr=(s,...v)=>{let r=s;if(LG!=='fr'){const d=(window.MJ_I18N||{})[s];if(d)r=d[LG==='en'?0:1];}return r.replace(/\{(\d)\}/g,(m,i)=>v[i]!=null?v[i]:m)};
const argent=n=>{const s=n.toLocaleString(LOC,{minimumFractionDigits:2,maximumFractionDigits:2});return LG==='en'?'$'+s:s+' $'};
// Textes fixes de la page : nœuds de texte et attributs, une fois, avant le premier rendu.
if(LG!=='fr'){
  const w=document.createTreeWalker(MJ,NodeFilter.SHOW_TEXT);let n;
  while((n=w.nextNode())){const k=n.nodeValue.trim();if(k)n.nodeValue=n.nodeValue.replace(k,()=>tr(k));}
  MJ.querySelectorAll('[aria-label]').forEach(e=>e.setAttribute('aria-label',tr(e.getAttribute('aria-label'))));
  MJ.querySelectorAll('[title]').forEach(e=>e.setAttribute('title',tr(e.getAttribute('title'))));
}
// Données réelles injectées par le serveur (tâches/membres du cabinet), ou null.
var SRV = <asp:Literal ID="litData" runat="server" />;
const REEL = !!(SRV && SRV.reel);
let AUJ=new Date(2026,10,2); // démo
let PERS=[
  {id:'lb',nom:'Louise Bérubé',role:'Associée',patron:true,cap:6},
  {id:'lg',nom:'Léa Gagné',role:'Technicienne comptable',cap:8},
  {id:'lu',nom:'Luc Charbonneau',role:'Technicien comptable',cap:8},
  {id:'mt',nom:'Marie Tremblay',role:'Technicienne comptable',cap:8,abs:"Absente jusqu'au 4 novembre · Luc la remplace",remp:'lu'},
  {id:'sg',nom:'Sophie Gagnon',role:'Adjointe',cap:8}];
let CLI=[
 ['Marc Allard','électricien','lg'],['Annie Roy','photographe','sg'],['Luc Gendron','consultant TI','lb'],['Julie Fortin','designer','sg'],
 ['Pierre Ménard','menuisier','lu'],['Nathalie Bisson','nutritionniste','sg'],['Garage Lapointe','mécanique','lg'],['Boulangerie Côté','boulangerie','lu'],
 ['Sylvie Dion','massothérapeute','sg'],['Excavation Brodeur','excavation','lg'],['Clinique vétérinaire Sutton','vétérinaire','lb'],['Café du Mont','restaurant','mt'],
 ['Jean Ouellet','plombier','lu'],['Atelier Vachon','ébénisterie','mt'],['Karine Lefebvre','coiffeuse','sg'],['Toitures Gagnon','couvreur','lg'],
 ['Studio Lumen','vidéo','mt'],['Paysagement Roy','paysagiste','lu'],['Éric Fortier','traducteur','sg'],['Ferme Bélanger','agriculture','lb'],
 ['Gîte des Pins','hébergement','mt'],['Dre Caroline Morin','dentiste','lb'],['Transport Lussier','camionnage','lg'],['Martin Paquette','programmeur','sg'],
 ['Épicerie Tanguay','épicerie','lu'],['Isabelle Roy','physiothérapeute','sg'],['Rénovations Pelletier','rénovation','lg'],['Chocolaterie Brome','chocolaterie','mt'],
 ['Simon Lavoie','architecte','lb'],['Yoga Sutton','studio de yoga','sg']].map(([nom,metier,p],i)=>({i,nom,metier,p}));
let A={
 das:{t:'Déclencher la remise des retenues à la source',bloc:'Paiements',type:'gouv',verbe:'Déclencher',s60:1,lot:1,
   dit:c=>`J'ai calculé les retenues d'octobre de ${c}. Le solde bancaire couvre la remise.`,prep:(c,m)=>[['Période','Octobre 2026'],['À remettre',m],['Destinataires','Revenu Québec et ARC']],
   auto:"Déclencher automatiquement les prochaines remises de ce client, dans ses plafonds."},
 tps:{t:'Réviser et produire la déclaration TPS/TVQ',bloc:'Taxes de vente',type:'gouv',verbe:'Produire',s60:1,lot:1,
   dit:c=>`La déclaration de ${c} est prête. L'écart avec la période précédente est normal.`,prep:(c,m)=>[['Période','Juillet à septembre 2026'],['À remettre',m],['Transactions','214']],
   auto:"Vous avertir seulement si l'écart dépasse 15 % avec la période précédente."},
 paie:{t:'Valider la paie',bloc:'Paie',type:'argent',verbe:'Valider',s60:1,lot:1,
   dit:c=>`La paie de ${c} est calculée. Les heures viennent de l'application des employés.`,prep:(c,m)=>[['Employés','3'],['Net à verser',m],['Dépôt prévu','Jeudi']],
   auto:"Valider automatiquement quand rien ne change par rapport à la dernière paie."},
 fact:{t:'Approuver les factures fournisseurs',bloc:'Paiements',type:'argent',verbe:'Approuver',s60:1,lot:1,
   dit:c=>`J'ai lu et classé les factures de ${c}. Les montants respectent ses plafonds.`,prep:(c,m)=>[['Factures','4'],['Total',m],['Plus proche échéance','Jeudi']],
   auto:"Approuver automatiquement les factures récurrentes de moins de 500 $."},
 question:{t:'Répondre à la question du client',bloc:'Échanges',type:'attend',verbe:'Répondre',
   dit:c=>`${c} attend une réponse. J'ai préparé un brouillon à partir de son dossier.`,prep:(c,m,x)=>[['Question',x||'Une dépense peut-elle être déduite ?'],['Brouillon','Prêt, à réviser']],
   auto:"Répondre moi-même aux questions semblables, avec votre validation."},
 docs:{t:'Relancer pour les documents manquants',bloc:'Fin de mois',type:'attend',verbe:'Relancer',lot:1,
   dit:c=>`Il manque des documents à ${c} pour fermer septembre.`,prep:(c,m,x)=>[['Document',x||'Relevé de carte de crédit'],['Relances faites','1']],
   auto:"Relancer automatiquement chaque semaine jusqu'à réception."},
 liquid:{t:'Manque de liquidités prévu',bloc:'Signalé par 60',type:'signal',verbe:'Voir',
   dit:c=>`D'après mes prévisions, le compte de ${c} passera sous zéro. Le client est avisé.`,prep:(c,m,x)=>[['Point bas',x||'−640 $ le 12 novembre'],['Cause','Acompte et loyer la même semaine']],
   auto:"Proposer au client de reporter un paiement non urgent."},
 seuil:{t:'Seuil des taxes en vue : inscrire le client',bloc:'Taxes de vente',type:'signal',verbe:'Inscrire',
   dit:c=>`Les ventes de ${c} atteignent 91 % du seuil de 30 000 $ sur 4 trimestres.`,prep:()=>[['Ventes 4 trimestres','27 400 $'],['Dépassement prévu','Janvier 2027']],
   auto:"Préparer l'inscription pour que le client la signe en un geste."},
 concil:{t:"Approuver la conciliation bancaire d'octobre",bloc:'Fin de mois',type:'autre',verbe:'Approuver',s60:1,lot:1,
   dit:c=>`La banque de ${c} est conciliée. Il ne reste aucun écart.`,prep:()=>[['Mois','Octobre 2026'],['Écart','0,00 $']],
   auto:"Approuver automatiquement quand l'écart est nul."},
 classer:{t:"Régler les transactions que 60 n'a pas su classer",bloc:'Fin de mois',type:'autre',verbe:'Régler',s60:1,lot:1,
   dit:c=>`J'ai classé presque tout pour ${c}. Il reste quelques transactions incertaines.`,prep:()=>[['Incertaines','3'],['Total','501,95 $']],
   auto:"Apprendre de vos choix et ne plus vous demander ces cas."},
 t2:{t:'Vérifier et transmettre la T2 et la CO-17',bloc:"Fin d'année",type:'gouv',verbe:'Transmettre',s60:1,lot:1,
   dit:c=>`J'ai produit les déclarations de société de ${c} avec les livres fermés.`,prep:()=>[['Exercice','Clos le 31 juillet 2026'],['Impôt à payer','2 140,00 $']],
   auto:"Vous rappeler 30 jours avant chaque échéance de société."}};
const DET={
 das:{pq:'Une remise en retard entraîne une pénalité de 3 % à 10 % du montant.',pcs:['Sommaire des retenues d’octobre.pdf'],
   droit:'Le client vous autorise à déclencher ses remises, jusqu’à 10 000 $ par mois.',
   et:[['60','Retenues d’octobre calculées',1],['60','Solde bancaire vérifié : suffisant',1],['cab','Vérifier le montant et déclencher la remise',0],['60','Confirmer au client et inscrire au journal',0]]},
 tps:{pq:'Après l’échéance, des intérêts et une pénalité s’ajoutent au solde dû.',pcs:['Brouillon TPS-TVQ.pdf','Détail des taxes par mois.xlsx'],
   droit:'Vous révisez et produisez la déclaration ; le client la voit dans son application.',
   et:[['60','Taxes calculées sur 214 transactions',1],['60','Comparaison avec la période précédente : +6 %',1],['cab','Réviser et produire la déclaration',0],['cli','Voir la déclaration produite',0]]},
 paie:{pq:'Les employés doivent être payés jeudi ; le dépôt prend un jour ouvrable.',pcs:['Registre de paie.pdf'],
   droit:'60 calcule, vous validez ; le client déclenche la paie ou vous y autorise.',
   et:[['60','Heures reçues de l’application des employés',1],['60','Paie et retenues calculées',1],['cab','Valider la paie, employé par employé',0],['cli','Déclencher la paie, ou vous y autoriser',0]]},
 fact:{pq:'Payer à temps évite les frais de retard ; deux factures offrent un escompte de 2 %.',pcs:['Factures fournisseurs (4).pdf'],
   droit:'Le client approuve avec vous, dans ses plafonds : 2 500 $ par paiement, 10 000 $ par mois.',
   et:[['60','Factures lues, classées et taxes extraites',1],['60','Plafonds du client vérifiés',1],['cab','Approuver les factures',0],['cli','Déclencher les paiements, ou vous y autoriser',0]]},
 question:{pq:'Le client attend une réponse ; une réponse rapide garde sa confiance.',pcs:[],
   droit:'Échanges entre le client et votre cabinet, rattachés à son dossier.',
   et:[['cli','Question posée dans son application',1],['60','Brouillon de réponse préparé à partir du dossier',1],['cab','Réviser et envoyer la réponse',0]]},
 docs:{pq:'Sans ces documents, septembre ne peut pas être fermé.',pcs:[],
   droit:'Demandes de documents faites au nom de votre cabinet.',
   et:[['60','Document manquant repéré',1],['60','Première relance envoyée',1],['cab','Relancer le client',0],['cli','Déposer le document',0]]},
 liquid:{pq:'Agir avant la date du point bas évite un découvert et des frais.',pcs:['Prévision de trésorerie, 30 jours.pdf'],
   droit:'60 avertit ; le conseil revient à votre cabinet.',
   et:[['60','Prévision de trésorerie sur 30 jours',1],['60','Client avisé',1],['cab','Conseiller le client : reporter, financer ou ajuster',0]]},
 seuil:{pq:'Au-delà de 30 000 $, le client doit percevoir les taxes dès la vente suivante.',pcs:[],
   droit:'60 avertit ; l’inscription se fait par le client ou par votre cabinet.',
   et:[['60','Ventes des 4 derniers trimestres calculées',1],['cab','Préparer l’inscription aux taxes',0],['cli','Signer l’inscription',0]]},
 concil:{pq:'La conciliation approuvée permet de fermer octobre.',pcs:['Conciliation bancaire d’octobre.pdf'],
   droit:'Votre signature sur la fin de mois.',
   et:[['60','Banque importée et appariée',1],['60','Écart vérifié : 0,00 $',1],['cab','Approuver la conciliation',0]]},
 classer:{pq:'Ces transactions empêchent de fermer le mois.',pcs:[],
   droit:'Votre cabinet tranche ; 60 retient la règle.',
   et:[['60','Transactions classées, sauf 3',1],['cab','Choisir le bon compte pour les 3 transactions',0],['60','Retenir la règle pour la prochaine fois',0]]},
 t2:{pq:'Les déclarations de société doivent être produites 6 mois après la fin d’exercice.',pcs:['T2 2026.pdf','CO-17 2026.pdf','États financiers 2026.pdf'],
   droit:'La fiscalité reste chez vous ; la transmission se fait au choix du client.',
   et:[['60','Livres fermés et déclarations produites',1],['cab','Vérifier la T2 et la CO-17',0],['cli','Signer l’autorisation de transmission',0],['cab','Transmettre aux gouvernements',0]]}};
Object.keys(DET).forEach(k=>Object.assign(A[k],DET[k]));
const QUI={'60':['60','q60'],cab:['Vous','qcab'],cli:['Client','qcli']};
let AMT=['das','paie','fact','tps'];
const RANGS=['Encaissements à recevoir','Décaissements à payer','Échéance gouvernementale proche',"L'argent attend",'Le client attend une réponse','60 signale','Le reste, par échéance'];
let N=0; let T=[];
const add=(c,a,j,x)=>T.push({id:++N,c,a,j,x,resp:CLI[c].p==='mt'?'lu':CLI[c].p,fait:false});
[0,6,9,22].forEach(c=>add(c,'das',1)); add(2,'tps',2); add(21,'tps',2);
add(7,'paie',1); add(24,'paie',1); add(11,'paie',2); add(26,'paie',4);
add(9,'fact',3); add(15,'fact',3); add(4,'fact',5);
add(1,'question',0,'Peut-elle déduire son nouvel objectif photo ?'); add(18,'question',1,'Doit-il facturer la TPS à un client en France ?'); add(29,'question',2,'Comment payer ses professeurs à contrat ?');
add(3,'docs',4,'Relevé Visa de septembre'); add(16,'docs',6,'Factures de sous-traitants'); add(13,'docs',6,'Relevé de marge de crédit');
add(5,'liquid',10,'−640 $ le 12 novembre'); add(20,'liquid',6,'−1 280 $ le 8 novembre');
add(3,'seuil',14);
[12,17,19,25,28].forEach(c=>add(c,'concil',6)); add(7,'classer',5); add(27,'classer',5);
add(19,'t2',27);
const valeur=t=>t.f?(+t.f.m||0):((t.id*7919)%4800+350)+((t.id*37)%100)/100;
// Date « 2026-06-15 » affichée dans la langue de la page
const dateLib=s=>{if(!s)return '—';const p=s.split('-');return new Date(+p[0],+p[1]-1,+p[2]).toLocaleDateString(LOC,{day:'numeric',month:'short',year:'numeric'})};
// (T488) Sélection des factures clients à relancer + délai de 24 h entre deux relances d'une même facture.
const SEL=new Set();
const recent=x=>!!(x.f&&x.f.relT)&&(Date.now()-new Date(x.f.relT).getTime())<864e5;
const eligible=x=>!!(x.f&&x.f.courriel)&&!recent(x);
// Libellé du bouton d'envoi : relance (client) ou courriel de paiement (fournisseur)
const envLib=x=>tr(x.f.client?'Envoyer la relance':'Envoyer le courriel');
const eligTitre=x=>!x.f.courriel?tr(x.f.client?'Aucun courriel pour ce client':'Aucun courriel pour ce fournisseur'):recent(x)?tr('Déjà relancée il y a moins de 24 heures'):'';
const toutCoche=l=>{const e=l.filter(eligible);return e.length>0&&e.every(x=>SEL.has(x.id))};
const heureLib=s=>new Date(s).toLocaleString(LOC,{day:'numeric',month:'short',year:'numeric',hour:'2-digit',minute:'2-digit'});
const relLib=x=>x.f.relT?heureLib(x.f.relT):dateLib(x.f.rel);
function majSel(){
  [...SEL].forEach(id=>{const x=T.find(o=>o.id===id);if(!x||!eligible(x))SEL.delete(id)});
  const nb=c=>[...SEL].filter(id=>{const x=T.find(o=>o.id===id);return x&&!!x.f.client===c}).length;
  [['#rel-sel',true,'Relancer la sélection ({0})'],['#rel-sel-dec',false,'Envoyer la sélection ({0})']].forEach(([s,c,l])=>{
    const b=$(s); if(!b) return; const k=nb(c); b.hidden=k===0; if(!b.disabled) b.textContent=tr(l,k);
  });
}
// (T490) Réponse du fournisseur à « Voulez-vous être payé par Stripe ? »
const stripeTxt=x=>x.f.stripe==='OUI'?tr('Oui, par Stripe'):x.f.stripe==='NON'?tr('Non, un autre moyen'):x.f.stripeDem?tr('En attente de réponse'):tr('Pas encore demandé');
const stripeLib=x=>{const q=x.f.stripeLe?' title="'+esc(tr('Répondu le {0}',heureLib(x.f.stripeLe)))+'"':'';
  return x.f.stripe==='OUI'?`<span class="stp-oui"${q}>✓ ${tr('Oui')}</span>`:x.f.stripe==='NON'?`<span class="stp-non"${q}>${tr('Non')}</span>`:x.f.stripeDem?`<span class="stp-att">${tr('En attente')}</span>`:'—'};
// Factures en retard d'un groupe : un dépliant par client (dossier), puis ses factures
function facHtml(g,key){
  const parC=new Map(); g.forEach(x=>{if(!parC.has(x.c))parC.set(x.c,[]);parC.get(x.c).push(x)});
  const cs=[...parC.entries()].map(([c,l])=>({c,l:l.sort((a,b)=>(a.f.e||'').localeCompare(b.f.e||'')),tot:l.reduce((s,x)=>s+valeur(x),0)})).sort((a,b)=>b.tot-a.tot);
  return `<div class="ld-fac">${cs.map(o=>{const k=key+'|'+o.c, ouv=!!ouverts[k];
    return `<div class="fc"><button type="button" class="fc-t" data-voir="${esc(k)}" aria-expanded="${ouv}"><span class="fl">${ouv?'▼':'▶'}</span><span class="fn">${esc(CLI[o.c].nom)}</span><span class="fq">${tr(o.l.length>1?'{0} factures':'{0} facture',o.l.length)}</span><span class="fm">${argent(o.tot)}</span></button>${ouv?`<table class="fc-l"><thead><tr>${true?`<th class="ck"><input type="checkbox" data-tout="${esc(k)}" data-cli="${o.l[0].f.client?1:0}" aria-label="${esc(tr('Tout cocher'))}" ${toutCoche(o.l)?'checked':''}></th>`:''}<th>${tr('Numéro')}</th><th>${tr('Client / fournisseur')}</th><th class="r">${tr('Montant')}</th><th>${tr('Date de facturation')}</th><th>${tr('Échéance')}</th><th>${tr(o.l[0].f.client?'Dernière relance':'Dernier courriel')}</th>${o.l[0].f.client?'':`<th>${tr('Stripe ?')}</th>`}<th></th></tr></thead><tbody>${o.l.map(x=>`<tr>${true?`<td class="ck"><input type="checkbox" data-sel="${x.id}" ${SEL.has(x.id)?'checked':''} ${eligible(x)?'':'disabled'} title="${esc(eligTitre(x))}"></td>`:''}<td><b>${esc(x.f.n)}</b></td><td>${esc(x.f.tiers||'—')}</td><td class="r">${argent(valeur(x))}</td><td>${dateLib(x.f.d)}</td><td>${dateLib(x.f.e)} <span class="ret">${echLib(x.j)}</span></td><td class="rel">${x.f.rel?`<button type="button" class="lien-histo" data-histo="${x.id}" title="${esc(tr('Voir toutes les relances'))}">${relLib(x)}</button>`:tr('Jamais')}</td>${x.f.client?'':`<td class="stp">${stripeLib(x)}</td>`}<td class="r"><button type="button" class="btn-rel" data-relance="${x.id}" ${eligible(x)?'':'disabled title="'+esc(eligTitre(x))+'"'}>${tr(x.f.client?'Relancer':'Courriel')}</button>${x.lien?`<a href="${esc(x.lien)}">${tr('Ouvrir')}</a>`:''}<button type="button" data-ouvrir="${x.id}">${tr('Détail')}</button></td></tr>`).join('')}</tbody></table>`:''}</div>`}).join('')}</div>`;
}
const montant=t=>argent(valeur(t));

// Bascule sur les données réelles (tâches/membres du cabinet) si présentes.
if(REEL){
  AUJ=new Date(SRV.auj[0],SRV.auj[1],SRV.auj[2]);
  PERS=SRV.pers.map(p=>({id:p.id,nom:p.nom,role:p.role||'',patron:!!p.patron,cap:p.cap||8}));
  CLI=SRV.cli.map(c=>({i:c.i,nom:c.nom,metier:c.metier||'',p:c.p}));
  A=SRV.a; AMT=[];
  T=SRV.t.map(x=>({id:x.id,taskId:x.taskId,c:x.c,a:x.a,j:x.j,resp:x.resp,x:x.x,lien:x.lien||'',f:x.f||null,fait:false}));
  // Pas de bandeau ni de commutateur « connecté comme » en mode réel.
  const _d=MJ.querySelector('.mj-demo'); if(_d) _d.style.display='none';
  const _v=MJ.querySelector('.mj-vue'); if(_v) _v.style.display='none';
}else{
  // Démonstration : ses propres textes suivent la langue (ceux d'un vrai cabinet restent tels que saisis).
  PERS.forEach(p=>{p.role=tr(p.role);if(p.abs)p.abs=tr(p.abs);});
  CLI.forEach(c=>{c.metier=tr(c.metier);});
  T.forEach(t=>{if(t.x)t.x=tr(t.x);});
  Object.values(A).forEach(a=>{
    const dit=a.dit;
    a.t=tr(a.t); a.pq=tr(a.pq); a.droit=tr(a.droit); a.pcs=a.pcs.map(p=>tr(p)); a.et=a.et.map(e=>[e[0],tr(e[1]),e[2]]);
    a.autoN=tr(a.auto.replace('de ce client','de ces clients').replace('ses plafonds',a.auto.includes('de ce client')?'leurs plafonds':'ses plafonds')); a.auto=tr(a.auto);
    a.dit=c=>tr(dit('{0}'),c);
  });
}
// Les noms saisis par les utilisateurs sont insérés dans du HTML : échappés ici.
const nomH=p=>p?esc(p.nom):'—';
const prenomH=p=>p?esc(p.nom.split(' ')[0]):'—';

const rang=t=>{const a=A[t.a];return a.ordre===0?0:a.ordre===2?1:a.type==='gouv'&&t.j<=2?2:a.type==='argent'?3:a.type==='attend'?4:a.type==='signal'?5:6};
const coul=j=>j<=2?'rouge':j<=7?'jaune':'vert';
const echLib=j=>j>=9999?tr('Sans échéance'):j<-1?tr('En retard de {0} jours',-j):j<0?tr('En retard de 1 jour'):j===0?tr("Aujourd'hui"):j===1?tr('Demain'):tr('Dans {0} jours',j);
const ini=n=>n.replace(/^Dre? /,'').split(/\s+/).map(x=>x[0]).slice(0,2).join('').toUpperCase();
const P=id=>PERS.find(p=>p.id===id);
const esc=s=>String(s).replace(/[&<>"]/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;'}[c]));
const $=s=>MJ.querySelector(s),$$=s=>[...MJ.querySelectorAll(s)];
// Avatar 60 : même visuel que l'assistant mauve (bas de page) — visage à traits
// blancs, sans anneau doré. La couleur du disque indique la priorité (rouge =
// urgent, jaune = cette semaine, vert = à jour) ; violet = neutre (identique à
// l'assistant). Cf. le SVG de #iaBouton dans Site.Master.
const AVC={rouge:'#E35D55',jaune:'#F2C14E',vert:'#6CC28A',violet:'#5E35C9',blanc:'#FFFFFF'};
const ava=c=>`<svg viewBox="0 0 256 256"><circle cx="128" cy="128" r="104" fill="${AVC[c]||AVC.violet}"/><circle cx="96" cy="120" r="16" fill="none" stroke="#FFFFFF" stroke-width="12"/><path d="M80 120 C78 93 90 77 113 78" fill="none" stroke="#FFFFFF" stroke-width="12" stroke-linecap="round"/><ellipse cx="162" cy="106" rx="15" ry="25" fill="none" stroke="#FFFFFF" stroke-width="12" transform="rotate(12 160 110)"/><path d="M148 68 q16 -9 30 0" fill="none" stroke="#FFFFFF" stroke-width="9" stroke-linecap="round"/><path d="M108 170 q20 6 40 -6" fill="none" stroke="#FFFFFF" stroke-width="10" stroke-linecap="round"/></svg>`;

let U=REEL?SRV.me:'lb'; const F={qui:(REEL&&!SRV.patron)?(SRV.me):'tous',tuile:'',bloc:'tous'};
let ouverts={}, courant=null, dernier=null;

function visibles(sansBloc){return T.filter(t=>!t.fait&&(F.qui==='tous'||t.resp===F.qui)&&
  (F.tuile===''||(F.tuile==='urgent'&&t.j<=2)||(F.tuile==='semaine'&&t.j>2&&t.j<=7)||(F.tuile==='s60'&&A[t.a].s60))&&
  (sansBloc||F.bloc==='tous'||A[t.a].bloc===F.bloc))}

// (T565) Boîtes Encaissements / Décaissements : toutes les factures ouvertes (échéance dans
// 12 mois ou en retard), en tableau regroupé ; horizon et regroupement au choix ; repli ; Imprimer.
const BX={enc:{grp:'client',hor:'12',pli:false},dec:{grp:'client',hor:'12',pli:false}};
try{BX.enc.pli=localStorage.getItem('mj.pli.enc')==='1';BX.dec.pli=localStorage.getItem('mj.pli.dec')==='1'}catch(e){}
const HOR={retard:-1,'1':31,'3':92,'6':183,'12':366};
const quiLib=v=>tr(v==='cabinet'?'Cabinet':v==='moi+cabinet'?'Partagé':'Client');
const relJ=j=>j<-1?tr('{0} jours de retard',-j):j===-1?tr('1 jour de retard'):j===0?tr("aujourd'hui"):j===1?tr('demain'):tr('dans {0} jours',j);
const respLib=x=>P(x.resp)?P(x.resp).nom:(x.f.respNom||tr('Non assigné'));
const OEIL='<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M2 12s3.6-7 10-7 10 7 10 7-3.6 7-10 7S2 12 2 12z"/><circle cx="12" cy="12" r="3"/></svg>';
function bxListe(k){
  const cli=k==='enc', o=BX[k], max=HOR[o.hor];
  return T.filter(t=>!t.fait&&t.f&&!!t.f.client===cli&&(F.qui==='tous'||t.resp===F.qui)&&
    (F.tuile===''||(F.tuile==='urgent'&&t.j<=2)||(F.tuile==='semaine'&&t.j>2&&t.j<=7))&&
    (max<0?t.j<0:t.j<=max)).sort((a,b)=>a.j-b.j||(a.f.n||'').localeCompare(b.f.n||''));
}
function bxGroupes(k,l){
  const g=BX[k].grp; if(g==='aucun') return [{nom:'',l}];
  const cle=x=>g==='resp'?respLib(x):g==='qui'?quiLib(x.f.qui):CLI[x.c].nom;
  const m=new Map(); l.forEach(x=>{const c=cle(x);if(!m.has(c))m.set(c,[]);m.get(c).push(x)});
  return [...m.entries()].map(([nom,l])=>({nom,l}));   // l est trié par échéance : le groupe le plus en retard d'abord
}
function bxRendre(k){
  const cli=k==='enc', l=bxListe(k), tot=l.reduce((s,x)=>s+valeur(x),0);
  const tous=T.some(t=>!t.fait&&t.f&&!!t.f.client===cli);
  $('#box-'+k).hidden=!tous;
  $('#nr-'+k).textContent=l.filter(x=>x.j<=2).length||'';
  $('#nj-'+k).textContent=l.filter(x=>x.j>2&&x.j<=7).length||'';
  $('#tot-'+k).textContent=argent(tot);
  const pl=$(`[data-pli="${k}"]`); pl.setAttribute('aria-expanded',String(!BX[k].pli)); pl.setAttribute('aria-label',tr(BX[k].pli?'Déplier':'Replier'));
  const corps=$('#file-'+k); corps.hidden=BX[k].pli;
  if(!l.length){corps.innerHTML=`<div class="bx-vide">${tr('Aucune facture avec ces filtres.')}</div>`;return;}
  const ids=a=>a.filter(eligible).map(x=>x.id).join(',');
  const coche=a=>{const e=a.filter(eligible);return e.length>0&&e.every(x=>SEL.has(x.id))};
  const ligne=x=>`<tr><td class="ck"><input type="checkbox" data-sel="${x.id}" ${SEL.has(x.id)?'checked':''} ${eligible(x)?'':'disabled'} title="${esc(eligTitre(x))}" aria-label="${esc(tr('Facture')+' '+x.f.n)}"></td>`+
    `<td class="pt"><i class="${coul(x.j)==='vert'?'':coul(x.j)}"></i></td><td class="py" title="${esc(x.f.tiers||'')}">${esc(x.f.tiers||'—')}</td><td class="no">${esc(x.f.n)}</td>`+
    `<td><button type="button" class="bx-oeil" data-oeil="${x.id}" title="${esc(tr('Voir la facture'))}" aria-label="${esc(tr('Voir la facture'))}" ${x.lien?'':'disabled'}>${OEIL}</button></td>`+
    `<td class="d">${dateLib(x.f.d)}</td><td class="d">${dateLib(x.f.e)}</td><td class="rl ${x.j<0?'ret':''}">${relJ(x.j)}</td><td class="r">${argent(valeur(x))}</td>`+
    `<td>${quiLib(x.f.qui)}</td><td class="gs" title="${esc(respLib(x))}">${esc(respLib(x))}</td>`+
    `<td class="gs">${x.f.rel?`<button type="button" class="lien-histo" data-histo="${x.id}" title="${esc(tr('Voir toutes les relances'))}">${dateLib(x.f.rel)}</button>`:tr('Jamais')}</td>`+
    `<td class="ac"><button type="button" class="bx-agir" data-ouvrir="${x.id}">${tr('Agir')}</button></td></tr>`;
  const gs=bxGroupes(k,l);
  corps.innerHTML=`<table class="bx-t"><thead><tr><th class="ck"><input type="checkbox" data-gsel="${ids(l)}" ${coche(l)?'checked':''} ${ids(l)?'':'disabled'} aria-label="${esc(tr('Tout cocher'))}"></th><th class="pt"></th><th>${tr(cli?'Payeur':'Bénéficiaire')}</th><th>${tr('Facture')}</th><th></th><th>${tr('Date de facture')}</th><th>${tr("Date d'échéance")}</th><th></th><th class="r">${tr('Montant')}</th><th>${tr('Responsabilité')}</th><th>${tr('Responsable')}</th><th>${tr(cli?'Relance':'Courriel')}</th><th class="ac">${tr('Action')}</th></tr></thead><tbody>`+
    gs.map(g=>(g.nom?`<tr class="bx-g"><td class="ck"><input type="checkbox" data-gsel="${ids(g.l)}" ${coche(g.l)?'checked':''} ${ids(g.l)?'':'disabled'} aria-label="${esc(tr('Tout cocher'))}"></td><td colspan="7">${esc(g.nom)}<small>${tr(g.l.length>1?'{0} factures':'{0} facture',g.l.length)}</small></td><td class="r">${argent(g.l.reduce((s,x)=>s+valeur(x),0))}</td><td colspan="4"></td></tr>`:'')+g.l.map(ligne).join('')).join('')+
    `</tbody></table>`;
}
// Imprimer une boîte : les factures affichées (filtres et regroupement en cours), toutes dépliées, sans cases ni boutons.
function bxImprimer(k){
  const cli=k==='enc', l=bxListe(k);
  if(!l.length){showAppMessage(tr('Rien à imprimer : aucune facture avec ces filtres.'));return;}
  const titre=tr(cli?'Encaissements à recevoir':'Décaissements à payer');
  const hor=$(`[data-hor="${k}"]`), grp=$(`[data-grp="${k}"]`);
  const sous=`${tr('Regroupé par')} ${grp.options[grp.selectedIndex].text} · ${tr('Échéance')} ${hor.options[hor.selectedIndex].text}`+(F.qui!=='tous'&&P(F.qui)?' · '+P(F.qui).nom:'');
  const tot=l.reduce((s,x)=>s+valeur(x),0);
  const th=`<tr><th></th><th>${tr(cli?'Payeur':'Bénéficiaire')}</th><th>${tr('Facture')}</th><th>${tr('Date de facture')}</th><th>${tr("Date d'échéance")}</th><th></th><th class="r">${tr('Montant')}</th><th>${tr('Responsabilité')}</th><th>${tr('Responsable')}</th><th>${tr(cli?'Relance':'Courriel')}</th></tr>`;
  const ligne=x=>`<tr><td><i class="p ${coul(x.j)}"></i></td><td>${esc(x.f.tiers||'—')}</td><td class="no">${esc(x.f.n)}</td><td>${dateLib(x.f.d)}</td><td>${dateLib(x.f.e)}</td><td class="rl">${relJ(x.j)}</td><td class="r">${argent(valeur(x))}</td><td>${quiLib(x.f.qui)}</td><td>${esc(respLib(x))}</td><td>${x.f.rel?dateLib(x.f.rel):tr('Jamais')}</td></tr>`;
  const corps=bxGroupes(k,l).map(g=>(g.nom?`<tr class="g"><td colspan="6">${esc(g.nom)} <small>${tr(g.l.length>1?'{0} factures':'{0} facture',g.l.length)}</small></td><td class="r">${argent(g.l.reduce((s,x)=>s+valeur(x),0))}</td><td colspan="3"></td></tr>`:'')+g.l.map(ligne).join('')).join('');
  const w=window.open('','_blank');
  if(!w){showAppMessage(tr('La fenêtre d’impression a été bloquée par le navigateur. Autorisez les fenêtres surgissantes pour ce site, puis réessayez.'));return;}
  const html=`<!DOCTYPE html><html lang="${LG}"><head><meta charset="utf-8"><title>${esc(titre)}</title><style>
body{font-family:Inter,"Segoe UI",Arial,sans-serif;color:#0E1F3D;margin:24px;font-size:12px}
h1{font-size:20px;margin:0 0 4px}.sous{color:#44536E;margin:0 0 14px}
table{width:100%;border-collapse:collapse}th{font-size:11px;color:#44536E;text-align:left;padding:5px 6px;border-bottom:1.5px solid #0E1F3D}
td{padding:5px 6px;border-bottom:1px solid #E3E9F1;white-space:nowrap}.r{text-align:right;font-variant-numeric:tabular-nums;font-weight:700}
tr.g td{font-weight:800;padding-top:10px;background:#F2F5F9}tr.g small{font-weight:600;color:#44536E}.no{font-family:Consolas,monospace}.rl{color:#44536E}
i.p{display:inline-block;width:8px;height:8px;border-radius:50%;background:#0E1F3D}i.rouge{background:#D7263D}i.jaune{background:#F2B705}
tfoot td{font-weight:800;font-size:13px;border-top:1.5px solid #0E1F3D;border-bottom:0}.pied{margin-top:16px;color:#6A7891;font-size:11px}
@media print{body{margin:0}tr{page-break-inside:avoid}}</style></head><body>
<h1>${esc(titre)}</h1><p class="sous">${esc(sous)} · ${tr(l.length>1?'{0} factures':'{0} facture',l.length)}</p>
<table><thead>${th}</thead><tbody>${corps}</tbody><tfoot><tr><td colspan="6">${tr('Total')}</td><td class="r">${argent(tot)}</td><td colspan="3"></td></tr></tfoot></table>
<p class="pied">${esc(tr('Imprimé le {0}',new Date().toLocaleString(LOC,{day:'numeric',month:'long',year:'numeric',hour:'2-digit',minute:'2-digit'})))}</p>
<script>window.onload=function(){window.focus();window.print();}<\/script></body></html>`;
  w.document.open(); w.document.write(html); w.document.close();
}

// (T567) « Activités entre le comptable et son client » : tableau (maquette) des activités
// des dossiers (hors factures), échanges avec le client sous chaque activité, regroupement,
// type, horizon d'échéance, « + Activité » et fenêtre « Agir » (statut, message au client).
BX.act={grp:'qui',type:'tous',hor:'12',pli:false};
// Ouverture de la boîte mémorisée dans le navigateur
try{BX.act.pli=localStorage.getItem('mj.pli.act')==='1'}catch(e){}
let ACT=(REEL&&SRV.act)?SRV.act:{l:[],dos:[]};
const ATT={reviser:'À réviser',pieces:'Pièces attendues',signature:'Signature attendue',procuration:'Procurations',client:'En attente du client'};
const ATTCLI=['pieces','signature','procuration','client'];
const RET={rouge:'Retour urgent à faire',jaune:'Retour à faire',bleu:'Retour non urgent'};
const SV_IN='<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.6" stroke-linecap="round" stroke-linejoin="round"><path d="M17 7L7 17M7 9v8h8"/></svg>';
const SV_OUT='<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.6" stroke-linecap="round" stroke-linejoin="round"><path d="M7 17L17 7M9 7h8v8"/></svg>';
const SV_X='<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.4" stroke-linecap="round"><path d="M6 6l12 12M18 6L6 18"/></svg>';
const actCoul=a=>a.fait?'noir':a.j<=2?'rouge':a.j<=7?'jaune':'bleu';
const actDer=a=>a.e.length?a.e[a.e.length-1]:null;
const actQui=a=>{const d=actDer(a);return d&&d.cli&&(d.c||'jaune')!=='noir'?'cabinet':a.qui};
function actStatut(a){
  if(a.fait) return tr('Terminée');
  const d=actDer(a);
  if(d&&d.cli&&(d.c||'jaune')!=='noir') return tr(RET[d.c||'jaune']);
  if(a.att&&ATT[a.att]) return tr(ATT[a.att]);
  if(a.st==='encours') return tr('En cours');
  if(a.st==='bloque') return tr('Bloquée');
  return tr(a.qui==='client'?'En attente du client':'À faire');
}
const actResp=a=>actQui(a)==='client'?(a.clientNom||'—'):(P(a.resp)?P(a.resp).nom:(a.respNom||tr('Non assigné')));
const actRel=a=>a.fait?'':a.j>=9999?tr('Sans échéance'):relJ(a.j);
const hLib=s=>{const d=new Date(s);return LG==='fr'?d.getHours()+' h '+('0'+d.getMinutes()).slice(-2):d.toLocaleTimeString(LOC,{hour:'numeric',minute:'2-digit'})};
function actListe(){
  const o=BX.act, max=HOR[o.hor];
  return ACT.l.filter(a=>(F.qui==='tous'||a.resp===F.qui)&&(o.type==='tous'||a.bloc===o.type)&&
    (F.tuile===''||(!a.fait&&((F.tuile==='urgent'&&a.j<=2)||(F.tuile==='semaine'&&a.j>2&&a.j<=7))))&&
    (max<0?(!a.fait&&a.j<0):(a.fait||a.j<=max||a.j>=9999)))
    .sort((x,y)=>(x.fait-y.fait)||(x.j-y.j)||x.cli.localeCompare(y.cli));
}
function actGroupes(l){
  const g=BX.act.grp; if(g==='aucun') return [{nom:'',l}];
  const cle=a=>g==='qui'?(a.fait?[2,tr('Terminées')]:actQui(a)==='client'?[1,tr('À faire par le client')]:[0,tr('À faire par le cabinet')])
    :g==='client'?[0,a.cli]:g==='resp'?[0,actResp(a)]:[0,tr(a.bloc)];
  const m=new Map(); l.forEach(a=>{const [o,n]=cle(a);if(!m.has(n))m.set(n,{o,nom:n,l:[]});m.get(n).l.push(a)});
  const r=[...m.values()]; if(g==='qui') r.sort((x,y)=>x.o-y.o); return r;
}
function actRendre(){
  const box=$('#box-act'); if(!box) return;
  const l=actListe(), ouv=l.filter(a=>!a.fait);
  $('#nr-act').textContent=ouv.filter(a=>a.j<=2).length||'';
  $('#nj-act').textContent=ouv.filter(a=>a.j>2&&a.j<=7).length||'';
  $('#tot-act').textContent=l.length;
  const types=[...new Set(ACT.l.map(a=>a.bloc))].sort();
  if(BX.act.type!=='tous'&&!types.includes(BX.act.type)) BX.act.type='tous';
  $('#act-type').innerHTML=`<option value="tous">${tr('Tous les types')}</option>`+types.map(b=>`<option value="${esc(b)}" ${BX.act.type===b?'selected':''}>${esc(tr(b))}</option>`).join('');
  const pl=$('[data-pli="act"]'); pl.setAttribute('aria-expanded',String(!BX.act.pli)); pl.setAttribute('aria-label',tr(BX.act.pli?'Déplier':'Replier'));
  const corps=$('#file'); corps.hidden=BX.act.pli;
  if(!l.length){corps.innerHTML=`<div class="bx-vide">${tr(ACT.l.length?'Aucune activité avec ces filtres.':'Aucune activité pour l’instant. Créez-en une avec « + Activité ».')}</div>`;return;}
  const ligne=a=>`<tr><td class="pt"><i class="${actCoul(a)}"></i></td><td class="ac-cli" title="${esc(a.cli)}">${esc(a.cli)}</td>`+
    `<td class="ac-t" title="${esc(a.titre)}">${esc(a.titre)}${a.hf?` <span class="ac-hf">${tr('Hors forfait')}</span>`:''}</td>`+
    `<td class="d">${a.ech?dateLib(a.ech):'—'}</td><td class="rl ${!a.fait&&a.j<0?'ret':''}">${actRel(a)}</td>`+
    `<td class="rl">${esc(actStatut(a))}</td><td>${a.fait?'':quiLib(actQui(a))}</td><td class="gs" title="${esc(a.fait?'':actResp(a))}">${a.fait?'':esc(actResp(a))}</td>`+
    `<td class="ac"><button type="button" class="bx-agir" data-act="${a.id}">${tr('Agir')}</button></td></tr>`+
    a.e.map(e=>`<tr class="ac-sous"><td class="pt"><span class="ac-ret">↳</span><i class="${esc(e.c||'')}"></i></td>`+
      `<td class="ac-cli"><span class="cm-f${e.cli?'':' sort'}">${e.cli?SV_IN:SV_OUT}</span> <span class="ac-de">${tr(e.cli?'De':'À')}</span> ${esc(e.cli?(e.par||a.clientNom||tr('Client')):(a.clientNom||tr('Client')))}</td>`+
      `<td class="ac-tx" title="${esc(e.tx)}">${esc(e.tx)}</td><td class="d">${dateLib(e.t.slice(0,10))}</td><td class="rl">${hLib(e.t)}</td><td colspan="4"></td></tr>`).join('');
  corps.innerHTML=`<table class="bx-t ac-tab"><thead><tr><th class="pt"></th><th>${tr('Client')}</th><th>${tr('Activité')}</th><th>${tr('Échéance')}</th><th></th><th>${tr('Statut')}</th><th>${tr('Responsabilité')}</th><th>${tr('Responsable')}</th><th class="ac">${tr('Action')}</th></tr></thead><tbody>`+
    actGroupes(l).map(g=>(g.nom?`<tr class="bx-g"><td colspan="9">${esc(g.nom)}<small>${tr(g.l.length>1?'{0} activités':'{0} activité',g.l.length)}</small></td></tr>`:'')+g.l.map(ligne).join('')).join('')+`</tbody></table>`;
}
// Imprimer les activités affichées (filtres et regroupement en cours), avec leurs échanges, sans boutons.
function actImprimer(){
  const l=actListe();
  if(!l.length){showAppMessage(tr('Rien à imprimer : aucune activité avec ces filtres.'));return;}
  const titre=tr('Activités entre le comptable et son client');
  const sel=s=>{const e=$(s);return e.options[e.selectedIndex].text};
  const sous=`${tr('Regroupé par')} ${sel('[data-grp="act"]')} · ${sel('#act-type')} · ${tr('Échéance')} ${sel('[data-hor="act"]')}`+(F.qui!=='tous'&&P(F.qui)?' · '+P(F.qui).nom:'');
  const th=`<tr><th></th><th>${tr('Client')}</th><th>${tr('Activité')}</th><th>${tr('Échéance')}</th><th></th><th>${tr('Statut')}</th><th>${tr('Responsabilité')}</th><th>${tr('Responsable')}</th></tr>`;
  const ligne=a=>`<tr class="a"><td><i class="p ${actCoul(a)}"></i></td><td><b>${esc(a.cli)}</b></td><td><b>${esc(a.titre)}</b>${a.hf?` <span class="hf">${tr('Hors forfait')}</span>`:''}</td><td>${a.ech?dateLib(a.ech):'—'}</td><td class="rl">${actRel(a)}</td><td>${esc(actStatut(a))}</td><td>${a.fait?'':quiLib(actQui(a))}</td><td>${a.fait?'':esc(actResp(a))}</td></tr>`+
    a.e.map(e=>`<tr class="e"><td>↳</td><td>${tr(e.cli?'De':'À')} ${esc(e.cli?(e.par||a.clientNom||tr('Client')):(a.clientNom||tr('Client')))}</td><td colspan="2" class="tx">${esc(e.tx)}</td><td class="rl" colspan="4">${dateLib(e.t.slice(0,10))}, ${hLib(e.t)}</td></tr>`).join('');
  const corps=actGroupes(l).map(g=>(g.nom?`<tr class="g"><td colspan="8">${esc(g.nom)} <small>${tr(g.l.length>1?'{0} activités':'{0} activité',g.l.length)}</small></td></tr>`:'')+g.l.map(ligne).join('')).join('');
  const w=window.open('','_blank');
  if(!w){showAppMessage(tr('La fenêtre d’impression a été bloquée par le navigateur. Autorisez les fenêtres surgissantes pour ce site, puis réessayez.'));return;}
  const html=`<!DOCTYPE html><html lang="${LG}"><head><meta charset="utf-8"><title>${esc(titre)}</title><style>
body{font-family:Inter,"Segoe UI",Arial,sans-serif;color:#0E1F3D;margin:24px;font-size:12px}
h1{font-size:20px;margin:0 0 4px}.sous{color:#44536E;margin:0 0 14px}
table{width:100%;border-collapse:collapse}th{font-size:11px;color:#44536E;text-align:left;padding:5px 6px;border-bottom:1.5px solid #0E1F3D}
td{padding:5px 6px;vertical-align:top}tr.a td{border-top:1px solid #E3E9F1}tr.e td{color:#44536E;font-size:11px;padding-top:1px}tr.e td.tx{white-space:normal}
.rl{color:#44536E;white-space:nowrap}tr.g td{font-weight:800;padding-top:10px;background:#F2F5F9;border-top:0}tr.g small{font-weight:600;color:#44536E}
.hf{border:1px solid #0E1F3D;border-radius:9px;padding:0 6px;font-size:10px;font-weight:700}
i.p{display:inline-block;width:8px;height:8px;border-radius:50%;background:#0E1F3D}i.rouge{background:#D7263D}i.jaune{background:#F2B705}i.bleu{background:#4A90D9}
.pied{margin-top:16px;color:#6A7891;font-size:11px}@media print{body{margin:0}tr{page-break-inside:avoid}}</style></head><body>
<h1>${esc(titre)}</h1><p class="sous">${esc(sous)} · ${tr(l.length>1?'{0} activités':'{0} activité',l.length)}</p>
<table><thead>${th}</thead><tbody>${corps}</tbody></table>
<p class="pied">${esc(tr('Imprimé le {0}',new Date().toLocaleString(LOC,{day:'numeric',month:'long',year:'numeric',hour:'2-digit',minute:'2-digit'})))}</p>
<script>window.onload=function(){window.focus();window.print();}<\/script></body></html>`;
  w.document.open(); w.document.write(html); w.document.close();
}

function actPoster(op,d){
  let b='op='+op; Object.keys(d||{}).forEach(k=>{b+='&'+k+'='+encodeURIComponent(d[k]==null?'':d[k])});
  return fetch(location.pathname,{method:'POST',credentials:'same-origin',headers:{'Content-Type':'application/x-www-form-urlencoded'},body:b}).then(r=>r.json());
}
function actRecharger(){return actPoster('actlist',{}).then(r=>{if(r&&r.ok&&r.act){ACT=r.act;rendre();}})}
let APOP=null;
function aFermer(){if(APOP){APOP.remove();APOP=null;document.removeEventListener('keydown',aEchap)}}
function aEchap(e){if(e.key==='Escape')aFermer()}
function aOuvrir(html,titre){
  aFermer(); APOP=document.createElement('div'); APOP.className='cm-pop'; APOP.setAttribute('role','dialog'); APOP.setAttribute('aria-modal','true'); APOP.setAttribute('aria-label',titre);
  APOP.innerHTML=`<div class="cm-fen ac-fen">${html}</div>`;
  APOP.addEventListener('mousedown',e=>{if(e.target===APOP)aFermer()});
  APOP.querySelectorAll('[data-fermer]').forEach(b=>b.addEventListener('click',aFermer));
  document.body.appendChild(APOP); document.addEventListener('keydown',aEchap); return APOP;
}
const aErr=()=>showAppMessage(tr('L’opération n’a pas pu être faite.'));
const COULS=[['rouge','Rouge','Retour urgent à faire'],['jaune','Jaune','Retour à faire, moins urgent'],['bleu','Bleu','Retour à faire, non urgent'],['noir','Noir','Tout est réglé']];
const optAtt=v=>[['','À faire']].concat(Object.entries(ATT)).map(([k,l])=>`<option value="${k}" ${v===k?'selected':''}>${tr(l)}</option>`).join('');
function actAgir(id){
  const a=ACT.l.find(x=>x.id===id); if(!a) return;
  const cn=a.clientNom||a.cli;
  const fil=a.e.map(e=>`<div class="cm-bulle${e.cli?'':' moi'}"><span class="cm-f${e.cli?'':' sort'}">${e.cli?SV_IN:SV_OUT}</span><div><div class="cm-bulle-m">${e.c?`<i class="cm-c ${esc(e.c)}"></i>`:''}${esc(e.cli?tr('De {0}',e.par||cn):tr('À {0}',cn))} · ${dateLib(e.t.slice(0,10))}, ${hLib(e.t)}</div><p>${esc(e.tx)}</p></div></div>`).join('');
  const h=`<div class="cm-fen-tete"><div><h2>${esc(a.titre)}${a.hf?` <span class="ac-hf">${tr('Hors forfait')}</span>`:''}</h2><div class="cm-sous">${esc(a.cli)} · ${a.ech?dateLib(a.ech)+' ('+actRel(a)+')':tr('Sans échéance')} · ${esc(actStatut(a))}</div></div><button type="button" class="cm-x" data-fermer aria-label="${esc(tr('Fermer'))}">${SV_X}</button></div>`+
    (a.desc?`<p class="ac-desc">${esc(a.desc)}</p>`:'')+
    `<div class="ac-etat"><label><span>${tr('Statut')}</span><select id="ac-att" ${a.fait?'disabled':''}>${optAtt(a.att)}</select></label>`+
    `<label><span>${tr('Responsabilité')}</span><select id="ac-qui" ${a.fait?'disabled':''}><option value="cabinet" ${a.qui!=='client'?'selected':''}>${tr('Cabinet')}</option><option value="client" ${a.qui==='client'?'selected':''}>${tr('Client')}</option></select></label>`+
    `<div><span>${tr('Responsable')}</span><b>${esc(actResp(a))}</b></div></div>`+
    (fil?`<div class="cm-lbl">${tr('Échanges avec le client')}</div><div class="cm-fil">${fil}</div>`:'')+
    `<label class="cm-lbl" for="ac-tx">${tr('Message à {0}',esc(cn))}</label><textarea id="ac-tx" maxlength="2000" placeholder="${esc(tr('Écrire le message'))}"></textarea>`+
    `<div class="cm-lbl">${tr('Couleur du message')}</div><div class="cm-coul" role="group">${COULS.map(([c,n,x])=>`<button type="button" data-c="${c}" aria-pressed="false"><i class="cm-c ${c}"></i><span><b>${tr(n)}</b><span>${tr(x)}</span></span></button>`).join('')}</div>`+
    `<div class="cm-pied">${a.lien?`<a class="cm-b ac-lien" href="${esc(a.lien)}">${tr('Ouvrir le rapport de taxes')}</a>`:''}<button type="button" class="cm-b" id="ac-fait">${tr(a.fait?'Rouvrir':'Marquer terminée')}</button><span class="cm-esp"></span>`+
    `<button type="button" class="cm-b" data-fermer>${tr('Fermer')}</button><button type="button" class="cm-b p" id="ac-env" disabled>${tr('Envoyer au client')}</button></div>`;
  const pop=aOuvrir(h,a.titre); let coul='';
  const tx=pop.querySelector('#ac-tx'), env=pop.querySelector('#ac-env');
  tx.addEventListener('input',()=>{env.disabled=!tx.value.trim()});
  pop.querySelectorAll('.cm-coul button').forEach(b=>b.addEventListener('click',()=>{coul=coul===b.dataset.c?'':b.dataset.c;pop.querySelectorAll('.cm-coul button').forEach(o=>o.setAttribute('aria-pressed',String(o.dataset.c===coul)))}));
  env.addEventListener('click',()=>{env.disabled=true;actPoster('actmsg',{id:a.id,tx:tx.value.trim(),c:coul}).then(r=>{if(r&&r.ok){aFermer();actRecharger();toast(tr('Message envoyé au client.'),false);}else{env.disabled=false;aErr()}},()=>{env.disabled=false;aErr()})});
  const etat=()=>actPoster('actetat',{id:a.id,att:pop.querySelector('#ac-att').value,qui:pop.querySelector('#ac-qui').value}).then(r=>{if(r&&r.ok){a.att=pop.querySelector('#ac-att').value;a.qui=pop.querySelector('#ac-qui').value;rendre();pop.querySelector('.cm-sous').textContent=`${a.cli} · ${a.ech?dateLib(a.ech)+' ('+actRel(a)+')':tr('Sans échéance')} · ${actStatut(a)}`;pop.querySelector('.ac-etat b').textContent=actResp(a);}else aErr()},aErr);
  // Une attente côté client (pièces, signature, procurations, client) passe la responsabilité au client ; sinon au cabinet
  pop.querySelector('#ac-att').addEventListener('change',e=>{const v=e.target.value;pop.querySelector('#ac-qui').value=ATTCLI.includes(v)?'client':'cabinet';etat()});
  pop.querySelector('#ac-qui').addEventListener('change',etat);
  pop.querySelector('#ac-fait').addEventListener('click',e=>{e.currentTarget.disabled=true;const op=a.fait?'undo':'done';
    actPoster(op,{ids:a.id}).then(r=>{if(r&&r.ok){T.forEach(t=>{if(t.taskId===a.id)t.fait=(op==='done')});aFermer();actRecharger();toast(tr(op==='done'?'Activité terminée et inscrite au journal du client.':'Activité rouverte.'),false);}else aErr()},aErr)});
}
function actNouvelle(){
  if(!ACT.dos.length){showAppMessage(tr('Aucun dossier dans votre périmètre.'));return;}
  const membres=PERS.filter(p=>p.id!=='none');
  const h=`<div class="cm-fen-tete"><div><h2>${tr('Nouvelle activité')}</h2><div class="cm-sous">${tr('Une activité entre le cabinet et un client')}</div></div><button type="button" class="cm-x" data-fermer aria-label="${esc(tr('Fermer'))}">${SV_X}</button></div>`+
    `<div class="ac-form"><label class="ac-l2"><span>${tr('Client')}</span><select id="na-g"><option value="">${tr('Choisir un client')}</option>${ACT.dos.map(d=>`<option value="${esc(d.g)}">${esc(d.nom)}</option>`).join('')}</select></label>`+
    `<label class="ac-l2"><span>${tr('Activité')}</span><input id="na-t" maxlength="200" placeholder="${esc(tr('Ex. : Concilier le relevé bancaire de novembre'))}"></label>`+
    `<label><span>${tr('Échéance')}</span><input id="na-e" type="date"></label>`+
    `<label><span>${tr('Statut')}</span><select id="na-a">${optAtt('')}</select></label>`+
    `<label><span>${tr('Responsabilité')}</span><select id="na-q"><option value="cabinet">${tr('Cabinet')}</option><option value="client">${tr('Client')}</option></select></label>`+
    `<label><span>${tr('Responsable au cabinet')}</span><select id="na-r">${membres.map(p=>`<option value="${esc(p.id)}" ${p.id===SRV.me?'selected':''}>${esc(p.nom)}</option>`).join('')}</select></label>`+
    `<label class="ac-l2"><span>${tr('Description')}</span><textarea id="na-d" maxlength="2000"></textarea></label>`+
    `<label class="ac-ck ac-l2"><input type="checkbox" id="na-hf"> ${tr('Hors forfait (travail facturé en plus du forfait)')}</label></div>`+
    `<div class="cm-pied"><span class="cm-esp"></span><button type="button" class="cm-b" data-fermer>${tr('Fermer')}</button><button type="button" class="cm-b p" id="na-ok" disabled>${tr('Créer l’activité')}</button></div>`;
  const pop=aOuvrir(h,tr('Nouvelle activité')), q=s=>pop.querySelector(s), ok=q('#na-ok');
  const maj=()=>{ok.disabled=!(q('#na-g').value&&q('#na-t').value.trim())};
  q('#na-a').addEventListener('change',()=>{q('#na-q').value=ATTCLI.includes(q('#na-a').value)?'client':'cabinet'});
  q('#na-g').addEventListener('change',maj); q('#na-t').addEventListener('input',maj);
  ok.addEventListener('click',()=>{ok.disabled=true;
    actPoster('actadd',{g:q('#na-g').value,titre:q('#na-t').value.trim(),ech:q('#na-e').value,att:q('#na-a').value,qui:q('#na-q').value,resp:q('#na-r').value,desc:q('#na-d').value.trim(),hf:q('#na-hf').checked?1:0})
      .then(r=>{if(r&&r.ok){aFermer();actRecharger();toast(tr('Activité créée.'),false);}else{ok.disabled=false;aErr()}},()=>{ok.disabled=false;aErr()})});
}


// (T568) Activités de 60 : entrées du journal faites par 60, regroupées (date, client, type, responsable), filtre type, période.
BX.a60={grp:'date',type:'tous',hor:'12',pli:false};
try{BX.a60.pli=localStorage.getItem('mj.pli.a60')==='1'}catch(e){}
const A60=(REEL&&SRV.a60)?SRV.a60:[];
const TY60={depenses:'Dépenses',relances:'Relances',paiements:'Paiements',banque:'Banque',paie:'Paie',taxes:'Taxes',livres:'Livres',encaiss:'Encaissements'};
const a60Type=x=>TY60[x.ty]||(x.ty?x.ty.charAt(0).toUpperCase()+x.ty.slice(1):'Autre');
const a60Jours=x=>{const d=new Date(+x.t.slice(0,4),+x.t.slice(5,7)-1,+x.t.slice(8,10));return Math.round((new Date(AUJ.getFullYear(),AUJ.getMonth(),AUJ.getDate())-d)/864e5)};
function a60Liste(){
  const h=BX.a60.hor, lim=h==='7'?7:Math.round(+h*30.44);
  return A60.filter(x=>a60Jours(x)<=lim&&(BX.a60.type==='tous'||a60Type(x)===BX.a60.type));
}
function a60Groupes(l){
  const g=BX.a60.grp; if(g==='aucun') return [{nom:'',l}];
  const cle=x=>{if(g==='date'){const j=a60Jours(x);return j<=0?[0,tr("Aujourd'hui")]:j===1?[1,tr('Hier')]:j<=7?[2,tr('Les 7 derniers jours')]:[3,tr('Plus tôt')]}
    return [0,g==='client'?x.cli:g==='type'?tr(a60Type(x)):(x.resp||'—')]};
  const m=new Map(); l.forEach(x=>{const [o,n]=cle(x);if(!m.has(n))m.set(n,{o,nom:n,l:[]});m.get(n).l.push(x)});
  const r=[...m.values()]; r.sort((a,b)=>g==='date'?a.o-b.o:a.nom.localeCompare(b.nom)); return r;
}
function a60Rendre(){
  const box=$('#box-a60'); if(!box) return;
  const l=a60Liste();
  $('#tot-a60').textContent=l.length;
  const types=[...new Set(A60.map(a60Type))].sort();
  if(BX.a60.type!=='tous'&&!types.includes(BX.a60.type)) BX.a60.type='tous';
  $('#a60-type').innerHTML=`<option value="tous">${tr('Tous les types')}</option>`+types.map(t=>`<option value="${esc(t)}" ${BX.a60.type===t?'selected':''}>${esc(tr(t))}</option>`).join('');
  const pl=$('[data-pli="a60"]'); pl.setAttribute('aria-expanded',String(!BX.a60.pli)); pl.setAttribute('aria-label',tr(BX.a60.pli?'Déplier':'Replier'));
  const corps=$('#file-a60'); corps.hidden=BX.a60.pli;
  if(!l.length){corps.innerHTML=`<div class="bx-vide">${tr(A60.length?'Aucune activité de 60 avec ces filtres.':'Les activités que 60 fait seul pour vos clients (reçus classés, relances, paiements préparés, transactions importées…) apparaîtront ici.')}</div>`;return;}
  const ligne=x=>`<tr><td class="pt"><i class="noir"></i></td><td class="a6-t" title="${esc(x.tx)}">${esc(x.tx)}</td><td class="a6-cli">${esc(x.cli)}</td><td class="a6-ty">${esc(tr(a60Type(x)))}</td>`+
    `<td class="d">${dateLib(x.t.slice(0,10))}</td><td class="rl">${hLib(x.t)}</td><td class="gs">${esc(x.resp||'')}</td></tr>`;
  corps.innerHTML=`<table class="bx-t a6-tab"><thead><tr><th class="pt"></th><th>${tr('Activité de 60')}</th><th>${tr('Client')}</th><th>${tr('Type')}</th><th>${tr('Date')}</th><th></th><th>${tr('Responsable')}</th></tr></thead><tbody>`+
    a60Groupes(l).map(g=>(g.nom?`<tr class="bx-g"><td colspan="7">${esc(g.nom)}<small>${tr(g.l.length>1?'{0} activités 60':'{0} activité 60',g.l.length)}</small></td></tr>`:'')+g.l.map(ligne).join('')).join('')+`</tbody></table>`;
}


// Bandeau : recopie les pastilles de chaque boîte ; colonne masquée si sa boîte l'est.
function bdRendre(){
  [['enc','#nr-enc','#nj-enc','#box-enc'],['dec','#nr-dec','#nj-dec','#box-dec'],['act','#nr-act','#nj-act','#box-act'],['cm','#cm-nr','#cm-nj','#cm']].forEach(([k,r,j,b])=>{
    const col=MJ.querySelector(`[data-bd="${k}"]`), bx=$(b); if(!col) return;
    col.hidden=!bx||bx.hidden;
    $('#bd-r-'+k).textContent=($(r)&&$(r).textContent)||''; $('#bd-j-'+k).textContent=($(j)&&$(j).textContent)||'';
  });
}
// Clic sur une colonne : déplie la boîte si elle est repliée, puis la fait défiler sous les yeux.
function bdAller(k){
  if(k==='cm'){const p=$('#cm-pli'); if(p&&p.getAttribute('aria-expanded')==='false') p.click();}
  else if(BX[k]&&BX[k].pli){BX[k].pli=false; try{localStorage.setItem('mj.pli.'+k,'0')}catch(e){} rendre();}
  const bx=k==='cm'?$('#cm'):$('#box-'+k); if(bx) bx.scrollIntoView({behavior:'smooth',block:'start'});
}
// La boîte des messages se construit à part (js/cabMessages.js) : suivre ses pastilles.
new MutationObserver(bdRendre).observe($('#cm'),{childList:true,subtree:true,characterData:true,attributes:true,attributeFilter:['hidden']});


function rendre(){
  const base=T.filter(t=>!t.fait&&(F.qui==='tous'||t.resp===F.qui));
  const clientsOuverts=new Set(base.map(t=>t.c)).size;
  const _dj=AUJ.toLocaleDateString(LOC,{weekday:'long',day:'numeric',month:'long'});
  const _djc=_dj.charAt(0).toUpperCase()+_dj.slice(1);
  $('#mj-date').textContent=_djc;
  $('#f-qui').innerHTML=PERS.map(p=>`<option value="${p.id}" ${U===p.id?'selected':''}>${nomH(p)} · ${tr(p.patron?'associée':'employé')}${p.abs?' '+tr('(absente)'):''}</option>`).join('');
  const moi=P(U)||{patron:false}, patron=!!moi.patron;
  $$('[data-filtre]').forEach(b=>b.setAttribute('aria-pressed',String(F.tuile===b.dataset.filtre)));
  const fa=$('#mj-filtre-actif');
  fa.hidden=!F.tuile; if(F.tuile) fa.innerHTML=`<span>${tr('Filtre : {0}',tr(({urgent:'urgent',semaine:'cette semaine',s60:'préparé par 60'})[F.tuile]))}</span><button type="button" data-raz>${tr('Tout voir')}</button>`;

  bxRendre('enc'); bxRendre('dec');
  majSel();
  actRendre();

  a60Rendre();
  bdRendre();
}

let exclus=new Set();
function etapesHtml(a){
  const premier=a.et.findIndex(e=>!e[2]);
  return `<ol class="dt-et">${a.et.map((e,i)=>`<li class="${e[2]?'fait':i===premier?'ici':''}"><span class="q ${QUI[e[0]][1]}">${tr(QUI[e[0]][0])}</span><span class="tx">${esc(e[1])}${i===premier?'<em>'+tr('À faire maintenant')+'</em>':''}</span></li>`).join('')}</ol>`;
}
function majTotal(g,a){
  const inc=g.filter(x=>!exclus.has(x.id));
  if(g.length>1){
    const tot=AMT.includes(a.k)?inc.reduce((s,x)=>s+valeur(x),0):0;
    $('#d60-total').innerHTML=`${tr('<b>{0}</b> sur {1} inclus',inc.length,g.length)}${tot?` · <b>${argent(tot)}</b>`:''}`;
    $('#d60-ok').textContent=inc.length>1?tr('{0} pour les {1}',tr(a.verbe),inc.length):tr(inc.length===1?'{0} pour 1 client':'{0} pour 0',tr(a.verbe));
    $('#d60-ok').disabled=!inc.length;
  } else { $('#d60-total').textContent=''; $('#d60-ok').disabled=false; }
}
function ouvrir(ids){
  const g=ids.map(id=>T.find(t=>t.id===id)), t=g[0], a=A[t.a], j=Math.min(...g.map(x=>x.j)), c=coul(j);
  a.k=t.a; courant=ids; exclus=new Set();
  $('#d60-ava').innerHTML=ava(c); $('#d60-ava2').innerHTML=ava(c);
  $('#d60-bloc').textContent=tr(a.bloc)+(a.s60?' · '+tr('préparé par 60'):'');
  $('#d60-pq').className='dt-pq '+c; $('#d60-pq-t').textContent=a.pq||''; $('#d60-pq').style.display=a.pq?'':'none';
  $('#d60-pcs').innerHTML=(a.pcs||[]).map(n=>`<li><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><path d="M6 2h9l5 5v15H6zM14 2v6h6"/></svg>${esc(n)}</li>`).join('');
  $('#d60-pcs-z').hidden=!(a.pcs&&a.pcs.length);
  $('#d60-droit').textContent=a.droit||''; var _dr=$('.dt-droit'); if(_dr)_dr.style.display=a.droit?'':'none';
  if(g.length===1){
    const cn=CLI[t.c].nom;
    $('#d60-titre').textContent=a.t;
    $('#d60-meta').innerHTML=`<span class="ch"><b>${esc(cn)}</b>${CLI[t.c].metier?', '+esc(CLI[t.c].metier):''}</span><span class="ech ${c}">${echLib(t.j)}</span><span class="ch">${tr('Responsable :')} <b>${nomH(P(t.resp))}</b></span>`;
    const ditTxt=(typeof a.dit==='function')?a.dit(cn):(a.dit||t.x||''); $('#d60-dit').textContent=ditTxt; var _dd=$('.dt-dit'); if(_dd)_dd.style.display=ditTxt?'':'none';
    let prepA=(typeof a.prep==='function')?a.prep(cn,montant(t),t.x):(a.prep||[]);
    if(!prepA.length) prepA=[['Dossier',cn],['Échéance',echLib(t.j)],['Responsable',P(t.resp)?P(t.resp).nom:'—']];
    if(t.f) prepA=[['Dossier',cn],['Facture',t.f.n],[t.f.client?'Client':'Fournisseur',t.f.tiers||'—'],['Responsable chez le client',t.f.contact||'—'],['Courriel',t.f.courriel||'—'],['Téléphone',t.f.tel||'—'],['Montant',argent(valeur(t))],['Date de facturation',dateLib(t.f.d)],['Échéance',dateLib(t.f.e)+' · '+echLib(t.j)]].concat([[t.f.client?'Dernière relance':'Dernier courriel',t.f.rel?relLib(t):tr('Jamais')]]).concat(t.f.client?[]:[['Payé par Stripe ?',stripeTxt(t)]]).concat([['Responsable au cabinet',P(t.resp)?P(t.resp).nom:'—']]);
    $('#d60-prep').innerHTML=prepA.map(([k,v])=>`<dt>${esc(tr(k))}</dt><dd>${esc(REEL?v:tr(v))}</dd>`).join('');
    if(a.et&&a.et.length){$('#d60-g-t').textContent=tr('Les étapes');$('#d60-gauche').innerHTML=etapesHtml(a);}
    else{$('#d60-g-t').textContent=tr("Ce qu'il faut faire");$('#d60-gauche').innerHTML=`<p style="color:var(--encre2);line-height:1.5;margin:0">${esc(t.x||a.t)}</p>`;}
    $('#d60-ok').textContent=a.verbe==='Voir'?tr('Je m’en occupe'):tr('{0} maintenant',tr(a.verbe));
  } else {
    $('#d60-titre').textContent=tr('{0} : {1} clients',a.t,g.length);
    $('#d60-meta').innerHTML=`<span class="ech ${c}">${echLib(j)}</span><span class="ch">${tr('Traitement en lot')}</span><span class="ch">${tr('Responsables :')} <b>${[...new Set(g.map(x=>prenomH(P(x.resp))))].join(', ')}</b></span>`;
    $('#d60-dit').textContent=tr("J'ai tout préparé pour les {0} clients. Chaque action sera faite au nom de son client, avec ses propres chiffres, et inscrite à son journal. Décochez un client pour le garder pour plus tard.",g.length); var _dd2=$('.dt-dit'); if(_dd2)_dd2.style.display='';
    $('#d60-g-t').textContent=tr('Les clients du lot');
    $('#d60-gauche').innerHTML=`<table class="dt-lot"><thead><tr><th></th><th>${tr('Client')}</th>${(AMT.includes(t.a)||!!t.f)?'<th class="r">'+tr('Montant')+'</th>':''}<th>${tr('Échéance')}</th></tr></thead><tbody>${g.map(x=>`<tr data-tr="${x.id}"><td><input type="checkbox" checked data-inc="${x.id}" aria-label="${tr('Inclure {0}',esc(CLI[x.c].nom))}"></td><td><b>${esc(CLI[x.c].nom)}</b>${x.f?' · '+esc(tr('Facture')+' '+x.f.n)+' · '+esc(x.f.tiers):''}<small>${P(x.resp)?esc(P(x.resp).nom):''}</small></td>${(AMT.includes(t.a)||!!t.f)?`<td class="r">${montant(x)}</td>`:''}<td><span class="ech ${coul(x.j)}">${echLib(x.j)}</span></td></tr>`).join('')}</tbody></table>${a.et&&a.et.length?`<h3 class="h3b">${tr('Les étapes, pour chaque client')}</h3>${etapesHtml(a)}`:''}`;
    const prepL=(typeof a.prep==='function')?a.prep(CLI[t.c].nom,montant(t),t.x).filter(([k])=>!/montant|à remettre|net|total/i.test(k)):[];
    $('#d60-prep').innerHTML=prepL.map(([k,v])=>`<dt>${esc(tr(k))}</dt><dd>${esc(REEL?v:tr(v))}</dd>`).join('')||`<dt>${tr('Lot')}</dt><dd>${tr('Prêt')}</dd>`;
  }
  // Facture en retard : lien pour l'ouvrir dans son dossier (une seule) ; en lot, un lien par ligne
  const lien=$('#d60-lien');
  if(g.length===1&&t.lien){lien.href=t.lien;lien.dataset.titre=t.f?tr('Facture')+' '+t.f.n:'';lien.textContent=tr(t.f||!/taxe=/.test(t.lien)?'Ouvrir la facture':'Ouvrir le rapport de taxes');lien.hidden=false}else{lien.hidden=true}
  if(g.length>1){document.querySelectorAll('#d60-gauche tr[data-tr]').forEach(ligne=>{const x=T.find(o=>o.id===+ligne.dataset.tr);if(!x||!x.lien)return;
    const lnk=document.createElement('a');lnk.href=x.lien;lnk.className='dt-ouvrir';if(x.f)lnk.dataset.titre=tr('Facture')+' '+x.f.n;lnk.textContent=tr(x.f||!/taxe=/.test(x.lien)?'Ouvrir la facture':'Ouvrir le rapport de taxes');ligne.children[1].appendChild(lnk)});}
  // Facture en retard : pas de « Faire maintenant » ni « Plus tard » ; la relance remplace « Faire »
  const facD=g.every(x=>x.f);
  $('#d60-ok').hidden=facD; $('#d60-tard').hidden=facD;
  const rb=$('#d60-rel'); rb.hidden=!(facD&&g.length===1);
  if(!rb.hidden){rb.dataset.relance=t.id;rb.disabled=!eligible(t);rb.textContent=tr(t.f.client?'Relancer':'Courriel au fournisseur');}
  majTotal(g,a);
  var _au=$('.d60-auto'); if(_au)_au.style.display=a.auto?'':'none';
  $('#d60-auto').checked=false; $('#d60-auto-t').textContent=a.auto?(g.length>1?a.autoN||a.auto:a.auto):'';
  $('#d60').showModal();
}
$('#d60').addEventListener('change',e=>{const id=e.target.dataset.inc;if(!id)return;const n=+id;e.target.checked?exclus.delete(n):exclus.add(n);e.target.closest('tr').classList.toggle('exclu',!e.target.checked);const g=courant.map(x=>T.find(t=>t.id===x));majTotal(g,A[g[0].a])});
function toast(tx,annulable){$('#toast-tx').textContent=tx;$('#toast-annuler').hidden=!annulable;$('#toast').hidden=false;clearTimeout(toast.t);toast.t=setTimeout(()=>{$('#toast').hidden=true;dernier=null},10000)}
function poster(op,ids){if(!REEL||!ids||!ids.length)return;try{fetch(location.pathname,{method:'POST',headers:{'Content-Type':'application/x-www-form-urlencoded'},body:'op='+op+'&ids='+encodeURIComponent(ids.filter(Boolean).join(','))}).catch(()=>{});}catch(e){}}
$('#d60-ok').addEventListener('click',()=>{
  const g=courant.filter(id=>!exclus.has(id)).map(id=>T.find(t=>t.id===id)); if(!g.length) return;
  poster('done',g.map(x=>x.taskId));
  g.forEach(t=>t.fait=true); dernier=g.map(t=>t.id);
  const auto=$('#d60-auto').checked; $('#d60').close(); rendre();
  toast((g.length>1?tr('{0} actions faites et inscrites au journal de chaque client.',g.length):tr('Fait et inscrit au journal du client.'))+(auto?' '+tr('60 s’en chargera la prochaine fois.'):''),true);
});
$('#d60-tard').addEventListener('click',()=>$('#d60').close());
$('#d60-rel').addEventListener('click',e=>relancer(+e.currentTarget.dataset.relance,e.currentTarget));

// « Relancer » une facture client en retard : la fenêtre montre d'abord le courriel exact
// (RappelFacture.ashx canal « apercu », rien n'est envoyé) ; le bouton « Envoyer la relance »
// de cette fenêtre l'envoie (canal « courriel », dossier passé en « cg », accès vérifié côté
// serveur) et l'inscrit au journal des rappels (T206). Pas de boîte de confirmation séparée.
let relEnCours=null;
function rappelPoster(x,canal){
  return fetch('RappelFacture.ashx',{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({docId:x.f.doc,canal:canal,cg:x.f.g})}).then(r=>r.json());
}
function relancer(id,btn){
  const x=T.find(o=>o.id===id); if(!x||!x.f) return;
  if(!x.f.courriel){showAppMessage(eligTitre(x));return;}
  if(recent(x)){showAppMessage(tr('Cette facture a déjà été relancée le {0}. Prochaine relance possible le {1}.',heureLib(x.f.relT),heureLib(new Date(new Date(x.f.relT).getTime()+864e5))));return;}
  if(btn) btn.disabled=true;
  rappelPoster(x,x.f.client?'apercu':'apercuf').then(d=>{
    if(btn) btn.disabled=false;
    if(!d.ok||!d.copie){showAppMessage(d.erreur||tr('La relance n’a pas pu être préparée.'));return;}
    relEnCours=x; montrerCopie(d.copie,x);
  }).catch(()=>{if(btn) btn.disabled=false;showAppMessage(tr('La relance n’a pas pu être préparée.'));});
}
function relEnvoyer(){
  const x=relEnCours; if(!x) return;
  const b=$('#mail-pop-env'); b.disabled=true; b.textContent=tr('Envoi…');
  rappelPoster(x,x.f.client?'courriel':'fournisseur').then(d=>{
    b.disabled=false; b.textContent=envLib(x);
    if(!d.ok){showAppMessage(d.erreur||tr('La relance n’a pas pu être envoyée.'));return;}
    marquerRelance(x);
    copieFermer();
    if($('#d60').open&&courant&&courant.length===1&&courant[0]===x.id) ouvrir(courant);
    rendre();
    toast(d.simule?tr('Relance simulée (rien n’est parti) : {0}',d.email):d.paiement==='fournisseur'?tr('Courriel de paiement envoyé à {0}.',d.email):tr(d.paiement==='interac'?'Relance envoyée à {0}, avec instructions Interac et PDF.':'Relance envoyée à {0}, avec paiement par carte, Interac et PDF.',d.email),false);
    if(d.simule&&d.apercu) window.open(d.apercu,'_blank');
  }).catch(()=>{b.disabled=false;b.textContent=envLib(x);showAppMessage(tr('La relance n’a pas pu être envoyée.'));});
}

// Relance inscrite : date du jour + heure (délai de 24 h côté écran ; le serveur le vérifie aussi)
function marquerRelance(x){
  const n=new Date(),p=v=>String(v).padStart(2,'0');
  x.f.rel=n.getFullYear()+'-'+p(n.getMonth()+1)+'-'+p(n.getDate());
  x.f.relT=x.f.rel+'T'+p(n.getHours())+':'+p(n.getMinutes())+':'+p(n.getSeconds());
  x.f.relCanal='COURRIEL';
  if(!x.f.client) x.f.stripeDem=true;
}
// « Relancer la sélection » : un courriel par facture cochée, envoyés l'un après l'autre.
function relancerSel(cli){
  const l=[...SEL].map(id=>T.find(o=>o.id===id)).filter(x=>x&&eligible(x)&&!!x.f.client===cli); if(!l.length) return;
  const tot=l.reduce((s,x)=>s+valeur(x),0);
  appConfirm(cli?tr(l.length>1?'Envoyer une relance par courriel pour {0} factures ({1}) ?':'Envoyer une relance par courriel pour {0} facture ({1}) ?',l.length,argent(tot)):tr(l.length>1?'Envoyer un courriel de paiement aux fournisseurs pour {0} factures ({1}) ?':'Envoyer un courriel de paiement au fournisseur pour {0} facture ({1}) ?',l.length,argent(tot))).then(async ok=>{
    if(!ok) return;
    const b=$(cli?'#rel-sel':'#rel-sel-dec'); b.disabled=true;
    let envoyees=0; const refus=[];
    for(let i=0;i<l.length;i++){
      const x=l[i]; b.textContent=tr('Envoi {0} / {1}…',i+1,l.length);
      try{const d=await rappelPoster(x,cli?'courriel':'fournisseur'); if(d.ok){envoyees++;marquerRelance(x);} else refus.push(x.f.n+' — '+(d.erreur||tr('La relance n’a pas pu être envoyée.')));}
      catch(e){refus.push(x.f.n+' — '+tr('La relance n’a pas pu être envoyée.'));}
    }
    b.disabled=false; SEL.clear(); rendre();
    const fait=tr(cli?'{0} relance(s) envoyée(s).':'{0} courriel(s) de paiement envoyé(s).',envoyees);
    if(refus.length) showAppMessage(fait+'\n\n'+tr('Non envoyées :')+'\n'+refus.join('\n'),tr(cli?'Relances':'Courriels aux fournisseurs'));
    else toast(fait,false);
  });
}
$('#rel-sel').addEventListener('click',()=>relancerSel(true));
$('#rel-sel-dec').addEventListener('click',()=>relancerSel(false));
MJ.addEventListener('change',e=>{
  const c=e.target; if(c.type!=='checkbox') return;
  if(c.dataset.sel){const id=+c.dataset.sel; if(c.checked)SEL.add(id); else SEL.delete(id); rendre();}
  else if(c.dataset.gsel!==undefined){c.dataset.gsel.split(",").filter(Boolean).map(Number).forEach(id=>{if(c.checked)SEL.add(id); else SEL.delete(id)}); rendre();}
  else if(c.dataset.tout){
    const cl=+c.dataset.tout.split('|').pop();
    const cli=c.dataset.cli==='1';
    T.filter(x=>x.c===cl&&x.f&&!!x.f.client===cli&&eligible(x)).forEach(x=>{if(c.checked)SEL.add(x.id); else SEL.delete(x.id)});
    rendre();
  }
});
// Historique des relances d'une facture (clic sur la date de dernière relance)
function histoOuvrir(id){
  const x=T.find(o=>o.id===id); if(!x||!x.f) return;
  $('#histo-pop-t').textContent=tr('Relances — facture {0}',x.f.n);
  $('#histo-pop-l').innerHTML=`<p class="histo-vide">${esc(tr('Chargement…'))}</p>`;
  $('#histo-pop').hidden=false;
  rappelPoster(x,'historique').then(d=>{
    if(!d.ok){$('#histo-pop-l').innerHTML=`<p class="histo-vide">${esc(d.erreur||tr('Historique indisponible.'))}</p>`;return;}
    const r=d.relances||[];
    $('#histo-pop-l').innerHTML=r.length?`<table class="histo-t"><thead><tr><th>${esc(tr('Date et heure'))}</th><th>${esc(tr('Canal'))}</th><th>${esc(tr('Envoyée à'))}</th><th>${esc(tr('Par'))}</th></tr></thead><tbody>${r.map(v=>`<tr><td><b>${esc(heureLib(v.le))}</b></td><td>${esc(v.canal==='TEXTO'?tr('Texto'):tr('Courriel'))}</td><td>${esc(v.a||'—')}</td><td>${esc(v.par||'—')}</td></tr>`).join('')}</tbody></table><p class="histo-pied">${esc(tr(r.length>1?'{0} relances':'{0} relance',r.length))}${recent(x)?' · '+esc(tr('Prochaine relance possible : {0}',heureLib(new Date(new Date(x.f.relT).getTime()+864e5)))):''}</p>`:`<p class="histo-vide">${esc(tr('Aucune relance pour cette facture.'))}</p>`;
  }).catch(()=>{$('#histo-pop-l').innerHTML=`<p class="histo-vide">${esc(tr('Historique indisponible.'))}</p>`;});
}
function histoFermer(){$('#histo-pop').hidden=true}
$('#histo-pop-x').addEventListener('click',histoFermer);
$('#histo-pop').addEventListener('click',e=>{if(e.target===$('#histo-pop'))histoFermer()});
document.addEventListener('keydown',e=>{if(e.key==='Escape'&&!$('#histo-pop').hidden){e.preventDefault();histoFermer()}});

// « Ouvrir » une facture : la page de la facture s'ouvre dans une fenêtre (iframe), sans quitter
// Ma journée. Le lien passe par wbfCabDossiers?enter=…&doc=…&sens=… (accès vérifié) qui redirige
// vers la facture. Les pages de facture appellent window.parent.setInvoiceDirty/Clean et ferment
// par frameElement.radWindow.close() (closeWin) : fournis ici.
let facModifiee=false;
window.setInvoiceDirty=()=>{facModifiee=true};
window.setInvoiceClean=()=>{facModifiee=false};
function facOuvrir(href,titre){
  const d=$('#d60'); if(d.open) d.close();
  const f=$('#fac-pop-f'); facModifiee=false;
  f.radWindow={close:()=>facFermer(true)};
  $('#fac-pop-t').textContent=titre||tr('Facture');
  f.src=href; $('#fac-pop').hidden=false; document.body.style.overflow='hidden';
}
function facFermer(force){
  const fin=()=>{$('#fac-pop').hidden=true;$('#fac-pop-f').src='about:blank';document.body.style.overflow='';facModifiee=false};
  if(!force&&facModifiee&&window.appConfirm){appConfirm(tr('La facture a des modifications non enregistrées. Fermer quand même ?')).then(ok=>{if(ok)fin()});}
  else fin();
}
$('#fac-pop-x').addEventListener('click',()=>facFermer(false));
// Aperçu du courriel de relance avant l'envoi : en-têtes compacts + corps dans un cadre isolé
// (sans script), dont la hauteur suit le contenu ; « Envoyer la relance » en bas de la fenêtre.
function montrerCopie(cp,x){
  const d=$('#d60'); if(d.open) d.close();
  $('#mail-pop-t').textContent=tr(x.f.client?'Relance — facture {0}':'Courriel de paiement — facture {0}',x.f.n);
  $('#mail-pop-meta').innerHTML=
    `<span><b>${esc(tr('À'))}</b> ${esc(cp.a)}</span>`+(cp.repondreA?`<span><b>${esc(tr('Répondre à'))}</b> ${esc(cp.repondreA)}</span>`:'')+
    `<span>📎 ${cp.pieces&&cp.pieces.length?cp.pieces.map(p=>esc(p)).join(', '):esc(tr('Aucune pièce jointe'))}</span>`+
    `<span class="mail-obj"><b>${esc(tr('Objet'))}</b> ${esc(cp.sujet)}</span>`;
  const f=$('#mail-pop-f');
  f.style.height='120px';
  f.onload=()=>{try{const h=f.contentDocument.documentElement.scrollHeight;f.style.height=Math.min(h+4,window.innerHeight*0.92-130)+'px'}catch(e){f.style.height='60vh'}};
  f.srcdoc='<!DOCTYPE html><html><head><meta charset="utf-8"><base target="_blank"></head><body style="margin:0">'+cp.html+'</body></html>';
  const b=$('#mail-pop-env'); b.disabled=false; b.textContent=envLib(x);
  $('#mail-pop').hidden=false; document.body.style.overflow='hidden';
}
function copieFermer(){$('#mail-pop').hidden=true;$('#mail-pop-f').srcdoc='';document.body.style.overflow='';relEnCours=null}
$('#mail-pop-x').addEventListener('click',copieFermer);
$('#mail-pop-ann').addEventListener('click',copieFermer);
$('#mail-pop-env').addEventListener('click',relEnvoyer);
document.addEventListener('keydown',e=>{if(e.key==='Escape'&&!$('#mail-pop').hidden){e.preventDefault();copieFermer()}});
document.addEventListener('keydown',e=>{if(e.key==='Escape'&&!$('#fac-pop').hidden){e.preventDefault();facFermer(false)}});
document.addEventListener('click',e=>{
  const a=e.target.closest('a[href]'); if(!a||!MJ.contains(a)) return;
  const h=a.getAttribute('href')||''; if(!/wbfCabDossiers(\.aspx)?\?enter=.*&doc=/i.test(h)) return;
  if(e.ctrlKey||e.metaKey||e.shiftKey||e.button===1) return;   // nouvel onglet : laisser faire
  e.preventDefault();
  const tr_=a.closest('tr'), num=tr_&&tr_.querySelector('b');
  facOuvrir(h,a.dataset.titre||(num?tr('Facture')+' '+num.textContent:tr('Facture')));
});
$('#d60-fermer').addEventListener('click',()=>$('#d60').close());
$('#d60').addEventListener('click',e=>{if(e.target===$('#d60'))$('#d60').close()});
$('#toast-annuler').addEventListener('click',()=>{if(dernier){poster('undo',dernier.map(id=>{const tt=T.find(t=>t.id===id);return tt&&tt.taskId;}));dernier.forEach(id=>{const tt=T.find(t=>t.id===id);if(tt)tt.fait=false;});dernier=null;$('#toast').hidden=true;rendre()}});

MJ.addEventListener('click',e=>{
  const b=e.target.closest('button'); if(!b||b.closest('#d60')) return;
  if(b.dataset.bd){bdAller(b.dataset.bd)}
  else if(b.dataset.raz!==undefined){F.tuile='';rendre()}
  else if(b.dataset.bloc){F.bloc=b.dataset.bloc;rendre()}
  else if(b.dataset.pers&&P(U)&&P(U).patron){F.qui=F.qui===b.dataset.pers?'tous':b.dataset.pers;rendre()}
  else if(b.dataset.voir){ouverts[b.dataset.voir]=!ouverts[b.dataset.voir];rendre()}
  else if(b.dataset.oeil){const x=T.find(o=>o.id===+b.dataset.oeil); if(x&&x.lien) facOuvrir(x.lien,tr("Facture")+" "+x.f.n)}
  else if(b.dataset.impr){b.dataset.impr==='act'?actImprimer():bxImprimer(b.dataset.impr)}
  else if(b.dataset.pli){const k=b.dataset.pli; BX[k].pli=!BX[k].pli; try{localStorage.setItem('mj.pli.'+k,BX[k].pli?'1':'0')}catch(e){} rendre()}
  else if(b.dataset.histo){histoOuvrir(+b.dataset.histo)}
  else if(b.dataset.relance){relancer(+b.dataset.relance,b)}
  else if(b.dataset.lot){ouvrir(b.dataset.lot.split(',').map(Number))}
  else if(b.dataset.ouvrir){ouvrir([+b.dataset.ouvrir])}
  else if(b.dataset.act){actAgir(+b.dataset.act)}
  else if(b.dataset.actnew){actNouvelle()}
});
MJ.addEventListener('change',e=>{
  if(e.target.dataset.grp){BX[e.target.dataset.grp].grp=e.target.value;rendre();return}
  if(e.target.dataset.hor){BX[e.target.dataset.hor].hor=e.target.value;rendre();return}
  if(e.target.id==='act-type'){BX.act.type=e.target.value;rendre();return}
  if(e.target.id==='a60-type'){BX.a60.type=e.target.value;rendre();return}
  if(e.target.id==='f-qui'){U=e.target.value;F.qui=P(U).patron?'tous':U;F.tuile='';F.bloc='tous';rendre()}
  else if(e.target.dataset.resp){const t=T.find(x=>x.id==e.target.dataset.resp);t.resp=e.target.value;rendre();toast(tr('{0} : confiée à {1}.',A[t.a].t,P(t.resp).nom));dernier=null}
});
rendre();
})();
</script>
</asp:PlaceHolder>
<%-- (T566) Messages internes : aussi sur l'accueil vide (la boîte #cm y est écrite par le serveur) --%>
<script>window.CM_LANG='<asp:Literal ID="litLangCm" runat="server" />';</script>
<script src="js/cabMessages.js?v=2026122403"></script>
</asp:Content>
