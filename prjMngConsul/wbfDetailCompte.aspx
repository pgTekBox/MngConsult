<%@ Page Language="vb" AutoEventWireup="false" EnableViewState="false"
    CodeBehind="wbfDetailCompte.aspx.vb" Inherits="MngConsul.wbfDetailCompte" %>

<!DOCTYPE html>
<html lang="fr">
<head runat="server">
    <meta charset="utf-8" />
    <title>Détail du compte</title>
    <%-- T457 : comment un montant de l'état des résultats est construit (fenêtre ouverte depuis le rapport). --%>
    <style>
        html, body { margin: 0; }
        body { font-family: "Inter", system-ui, -apple-system, Segoe UI, Roboto, Arial, sans-serif; color: #0E1F3D; background: #F6F7FB; font-size: 13px; }
        .wrap { padding: 16px 18px 24px; }
        .tete { display: flex; justify-content: space-between; align-items: flex-start; gap: 16px; margin-bottom: 12px; }
        .compte { font-size: 17px; font-weight: 800; }
        .compte .num { color: #1B4F9C; margin-right: 6px; }
        .sous { color: #44536E; font-size: 12px; margin-top: 2px; }
        .periode { background: #E3EBF7; color: #1B4F9C; border-radius: 999px; padding: 4px 12px; font-weight: 700; font-size: 12px; white-space: nowrap; }
        .formule { background: #fff; border: 1px solid #D5DDE8; border-radius: 12px; padding: 12px 14px; margin-bottom: 12px; display: flex; align-items: center; gap: 10px; flex-wrap: wrap; font-size: 14px; }
        .formule .bloc { text-align: center; }
        .formule .bloc .k { font-size: 11px; text-transform: uppercase; letter-spacing: .05em; color: #5B6B86; font-weight: 800; }
        .formule .bloc .v { font-weight: 800; font-variant-numeric: tabular-nums; }
        .formule .op { font-size: 18px; font-weight: 800; color: #5B6B86; }
        .formule .res .v { color: #1B4F9C; font-size: 16px; }
        .formule .note { flex-basis: 100%; color: #44536E; font-size: 12px; }
        table { width: 100%; border-collapse: collapse; background: #fff; border: 1px solid #D5DDE8; border-radius: 12px; overflow: hidden; }
        th { text-align: left; font-size: 11px; text-transform: uppercase; letter-spacing: .05em; color: #5B6B86; background: #EEF2F7; padding: 7px 10px; }
        td { padding: 6px 10px; border-top: 1px solid #EEF2F7; vertical-align: top; }
        td.m, th.m { text-align: right; white-space: nowrap; font-variant-numeric: tabular-nums; }
        td.d { white-space: nowrap; }
        tr.tot td { font-weight: 800; background: #F8FAFC; border-top: 2px solid #D5DDE8; }
        a.lien-piece { color: #1B4F9C; font-weight: 700; text-decoration: none; border-bottom: 1px dotted #1B4F9C; }
        a.lien-piece:hover { border-bottom-style: solid; }
        .genre { display: inline-block; font-size: 10px; font-weight: 700; text-transform: uppercase; letter-spacing: .04em; color: #6D28D9; background: #F3E8FF; border-radius: 999px; padding: 1px 7px; margin-left: 4px; }
        a.lien-ecr { color: #5B6B86; font-size: 11px; text-decoration: none; margin-left: 4px; white-space: nowrap; }
        a.lien-ecr:hover { color: #1B4F9C; text-decoration: underline; }
        .vide { padding: 24px; text-align: center; color: #5B6B86; background: #fff; border: 1px solid #D5DDE8; border-radius: 12px; }
    </style>
</head>
<body>
    <form id="form1" runat="server">
        <div class="wrap">
            <asp:Literal ID="litDetail" runat="server" />
        </div>
    </form>
    <script>
        // T459 : la pièce s'ouvre dans une seconde fenêtre du rapport (erPiece), sinon dans un onglet.
        function ouvrirPiece(url, titre) {
            try { if (window.parent && window.parent !== window && window.parent.erPiece) { window.parent.erPiece(url, titre); return false; } } catch (e) { }
            window.open(url, '_blank');
            return false;
        }
    </script>
</body>
</html>
