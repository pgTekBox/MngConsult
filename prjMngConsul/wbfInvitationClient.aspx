<%@ Page Language="vb" AutoEventWireup="false" CodeBehind="wbfInvitationClient.aspx.vb" Inherits="MngConsul.wbfInvitationClient" %>

<!DOCTYPE html>
<html lang="<%= CurrentLang %>">
<head runat="server">
    <meta charset="utf-8" />
    <meta name="viewport" content="width=device-width, initial-scale=1" />
    <meta name="robots" content="noindex" />
    <meta name="referrer" content="no-referrer" />
    <title>60secondes</title>
    <style>
        body { margin: 0; background: #EEF2F8; color: #0E1F3D; font-family: Inter, system-ui, -apple-system, "Segoe UI", Roboto, Arial, sans-serif }
        .page { max-width: 980px; margin: 0 auto; padding: 24px 16px 48px }
        .haut { display: flex; justify-content: space-between; align-items: center; margin-bottom: 18px }
        .haut b { font-size: 20px }
        .langues a { color: #44536E; text-decoration: none; font-weight: 700; padding: 8px; font-size: 14px }
        .langues a.on { color: #1B4F9C; text-decoration: underline }
        .carte { background: #fff; border-radius: 24px; padding: 28px; margin-bottom: 16px }
        h1 { font-size: 28px; line-height: 1.2; margin: 0 0 10px }
        h2 { font-size: 19px; margin: 8px 4px 12px }
        p { color: #44536E; line-height: 1.55; margin: 0 0 10px }
        .qui { font-size: 14.5px; color: #44536E }
        .plans { display: grid; grid-template-columns: repeat(auto-fit, minmax(250px, 1fr)); gap: 14px }
        .plan { background: #fff; border-radius: 22px; padding: 22px; display: flex; flex-direction: column }
        .plan b { font-size: 18px } .plan .prix { font-size: 20px; font-weight: 800; color: #143A73; margin: 6px 0 }
        .plan small { color: #44536E; line-height: 1.4 } .plan ul { padding-left: 18px; color: #33415C; font-size: 14px; line-height: 1.5; flex: 1 }
        .btn { display: block; text-align: center; background: #1B4F9C; color: #fff; text-decoration: none; font-weight: 800; border-radius: 999px; padding: 13px 18px }
        .btn:hover { background: #143A73 }
        .note { font-size: 13.5px; margin: 16px 4px 0 }
    </style>
</head>
<body>
    <div class="page">
        <div class="haut"><b>60secondes</b><span class="langues"><%= LiensLangues() %></span></div>
        <%= Corps() %>
    </div>
</body>
</html>
