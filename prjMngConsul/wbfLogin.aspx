<%@ Page Language="vb" AutoEventWireup="false"
    CodeBehind="wbfLogin.aspx.vb" Inherits="MngConsul.wbfLogin" %>

<!DOCTYPE html>
<html lang="<%= CurrentLang %>" class="<%= If(EnFenetre, "en-fenetre", "") %>">
<head runat="server">
    <meta charset="utf-8" />
    <meta name="viewport" content="width=device-width, initial-scale=1" />
    <title>Connexion — 60Sec-AI</title>
    <style>
        :root {
            --font: "Inter", system-ui, -apple-system, Segoe UI, Roboto, Arial, sans-serif;
            --primary: #1B4F9C;
            --primary-2: #2563eb;
            --secondary: #06b6d4;
            --text: #0E1F3D;
            --muted: #5B6B85;
            --line: #DCE3EE;
            --field: #F7F9FC;
            --danger: #dc2626;
            --shadow: 0 24px 60px rgba(15,23,42,.16), 0 2px 6px rgba(15,23,42,.05);
        }
        * { box-sizing: border-box; }
        html, body { margin: 0; height: 100%; }
        body {
            font-family: var(--font);
            color: var(--text);
            min-height: 100vh;
            display: flex;
            align-items: center;
            justify-content: center;
            padding: 20px;
            background:
                radial-gradient(800px 500px at 20% 10%, #e6edff 0%, transparent 60%),
                radial-gradient(800px 500px at 80% 90%, #e0f9fd 0%, transparent 60%),
                #f4f6fb;
        }

        /* ---- Carte ---- */
        .login-card {
            position: relative;
            width: 430px;
            max-width: 100%;
            background: #fff;
            border-radius: 22px;
            box-shadow: var(--shadow);
            overflow: hidden;
        }
        /* Filet de couleur en haut et halo doux derrière le logo */
        .login-card::before {
            content: ""; position: absolute; left: 0; right: 0; top: 0; height: 4px;
            background: linear-gradient(90deg, var(--primary), var(--secondary));
        }
        .login-card::after {
            content: ""; position: absolute; left: 50%; top: -120px; width: 380px; height: 240px;
            transform: translateX(-50%); pointer-events: none;
            background: radial-gradient(closest-side, rgba(37,99,235,.10), rgba(6,182,212,.06) 55%, transparent);
        }

        .login-header {
            position: relative; z-index: 1;
            padding: 34px 36px 6px;
            text-align: center;
        }
        .login-brand {
            display: inline-flex;
            align-items: center;
            gap: 10px;
            margin-bottom: 22px;
            text-decoration: none;
        }
        .login-brand:hover { opacity: .85; }
        .login-brand img {
            width: 42px; height: 42px; display: block;
            border-radius: 12px;
            box-shadow: 0 8px 18px rgba(37,99,235,.28);
        }
        .login-brand .brand-name {
            font-size: 24px; font-weight: 800; letter-spacing: -0.02em; color: var(--text);
        }
        .login-title {
            font-size: 26px; font-weight: 800; letter-spacing: -0.02em;
            margin: 0 0 6px;
        }
        .login-sub { color: var(--muted); font-size: 14.5px; margin: 0; }

        .login-body { position: relative; z-index: 1; padding: 26px 36px 30px; }

        /* ---- Champs ---- */
        .field { margin-bottom: 16px; }
        .field label {
            display: block; font-size: 13px; font-weight: 700; color: #334155; margin-bottom: 7px;
        }
        .saisie { position: relative; }
        .saisie .ico {
            position: absolute; left: 14px; top: 50%; transform: translateY(-50%);
            width: 18px; height: 18px; color: #8A98AF; pointer-events: none;
            transition: color .15s;
        }
        .saisie:focus-within .ico { color: var(--primary); }
        .field input[type="text"],
        .field input[type="email"],
        .field input[type="password"] {
            width: 100%;
            height: 48px;
            padding: 0 14px 0 44px;
            border: 1px solid var(--line);
            border-radius: 12px;
            font-size: 15px;
            font-family: var(--font);
            color: var(--text);
            outline: none;
            background: var(--field);
            transition: border-color .15s, box-shadow .15s, background .15s;
        }
        .field input::placeholder { color: #9AA6B8; }
        .field input:hover { border-color: #C5D0E0; }
        .field input:focus {
            background: #fff;
            border-color: var(--primary-2);
            box-shadow: 0 0 0 4px rgba(37,99,235,.13);
        }
        .saisie-mdp input { padding-right: 48px !important; }
        .voir-mdp {
            position: absolute; right: 6px; top: 50%; transform: translateY(-50%);
            width: 36px; height: 36px; border: 0; border-radius: 9px;
            background: transparent; color: #8A98AF; cursor: pointer;
            display: inline-flex; align-items: center; justify-content: center;
        }
        .voir-mdp:hover { background: #EEF2F8; color: var(--primary); }
        .voir-mdp:focus-visible { outline: 2px solid var(--primary-2); outline-offset: 1px; }
        .voir-mdp svg { width: 18px; height: 18px; }
        .voir-mdp .cache { display: none; }
        .voir-mdp.visible .montre { display: none; }
        .voir-mdp.visible .cache { display: block; }

        /* ---- Se souvenir de moi / mot de passe oublié ---- */
        .check-row {
            display: flex; align-items: center; justify-content: space-between; gap: 12px;
            flex-wrap: wrap;
            margin: 4px 0 22px; font-size: 13.5px;
        }
        .check-row label {
            display: inline-flex; align-items: center; gap: 8px; cursor: pointer; color: var(--muted);
        }
        .check-row input[type="checkbox"] {
            width: 17px; height: 17px; margin: 0; accent-color: var(--primary-2); cursor: pointer;
        }
        .check-row a { color: var(--primary-2); font-weight: 600; text-decoration: none; }
        .check-row a:hover { text-decoration: underline; }

        /* ---- Bouton ---- */
        .btn-login {
            width: 100%;
            height: 50px;
            background: linear-gradient(135deg, var(--primary) 0%, var(--primary-2) 55%, var(--secondary) 100%);
            background-size: 160% 100%;
            background-position: 0 0;
            color: #fff;
            border: none;
            border-radius: 12px;
            font-size: 15.5px;
            font-weight: 800;
            letter-spacing: .01em;
            cursor: pointer;
            font-family: var(--font);
            box-shadow: 0 10px 22px rgba(37,99,235,.25);
            transition: transform .12s, box-shadow .15s, background-position .3s;
        }
        .btn-login:hover {
            transform: translateY(-1px);
            background-position: 100% 0;
            box-shadow: 0 14px 28px rgba(37,99,235,.32);
        }
        .btn-login:active { transform: translateY(0); }
        .btn-login:focus-visible { outline: 3px solid rgba(37,99,235,.35); outline-offset: 2px; }
        /* Pendant l'envoi : bouton atténué, pas de deuxième clic */
        .btn-login.envoi { opacity: .75; pointer-events: none; cursor: progress; }

        /* ---- Message d'erreur ---- */
        .login-error {
            display: flex; align-items: flex-start; gap: 10px;
            padding: 11px 14px;
            background: #FEF2F2;
            border: 1px solid #FECACA;
            color: #B91C1C;
            border-radius: 12px;
            font-size: 13.5px;
            font-weight: 600;
            margin-bottom: 18px;
        }
        .login-error::before {
            content: "!"; flex: 0 0 20px; height: 20px; border-radius: 50%;
            background: var(--danger); color: #fff; font-size: 13px; font-weight: 800;
            display: inline-flex; align-items: center; justify-content: center; margin-top: 0;
        }

        /* ---- Pied : connexion sécurisée + langue ---- */
        .login-footer {
            display: flex; align-items: center; justify-content: space-between; gap: 10px;
            padding: 14px 20px 14px 24px;
            font-size: 12.5px;
            color: var(--muted);
            background: #F8FAFD;
            border-top: 1px solid #EDF1F7;
        }
        .securise { display: inline-flex; align-items: center; gap: 7px; }
        .securise svg { width: 15px; height: 15px; color: #16a34a; flex: 0 0 auto; }
        .lang-switch {
            display: inline-flex; gap: 2px; padding: 3px; border-radius: 999px;
            background: #fff; border: 1px solid var(--line);
        }
        .lang-switch a {
            padding: 4px 10px; border-radius: 999px; font-size: 11.5px; font-weight: 800;
            color: var(--muted); text-decoration: none; letter-spacing: .04em;
        }
        .lang-switch a:hover { background: #F1F5F9; color: var(--text); }
        .lang-switch a.on { background: var(--primary); color: #fff; }
        .copyright { text-align: center; font-size: 11.5px; color: #94A3B8; margin: 14px 0 0; }

        /* En fenêtre (cadre du tableau de bord ou de la page d'accueil) : seule la carte,
           sans fond ni ombre ; le cadre porte l'arrondi et l'ombre. */
        html.en-fenetre, html.en-fenetre body { height: auto; min-height: 0; background: #fff; overflow: hidden; }
        html.en-fenetre body { display: block; padding: 0; }
        html.en-fenetre .login-card { width: 100%; border-radius: 0; box-shadow: none; }
        html.en-fenetre .copyright { display: none; }

        @media (max-width: 420px) {
            .login-header { padding: 30px 22px 4px; }
            .login-body { padding: 22px 22px 26px; }
            .login-footer { padding: 12px 16px; }
        }
    </style>
    <script src="js/appPopup.js?v=2026111704"></script>
</head>
<body>
    <form id="form1" runat="server">
        <div>
        <div class="login-card">

            <div class="login-header">
                <a class="login-brand" href="LandingPage.aspx?lang=<%= CurrentLang %>" target="<%= If(EnFenetre, "_top", "_self") %>">
                    <img src="Images/logo.svg" alt="" />
                    <span class="brand-name">60Sec-AI</span>
                </a>
                <h1 class="login-title"><%= L("welcome") %></h1>
                <p class="login-sub"><%= L("subtitle") %></p>
            </div>

            <div class="login-body">

                <asp:Panel ID="pnlError" runat="server" Visible="false" CssClass="login-error" role="alert">
                    <span><asp:Literal ID="litError" runat="server" /></span>
                </asp:Panel>

                <div class="field">
                    <label for="<%= tbEmail.ClientID %>"><%= L("email") %></label>
                    <div class="saisie">
                        <svg class="ico" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><rect x="3" y="5" width="18" height="14" rx="2"/><path d="m3 7 9 6 9-6"/></svg>
                        <asp:TextBox ID="tbEmail" runat="server" TextMode="Email"
                            autofocus="autofocus" autocomplete="username" />
                    </div>
                </div>

                <div class="field">
                    <label for="<%= tbPassword.ClientID %>"><%= L("password") %></label>
                    <div class="saisie saisie-mdp">
                        <svg class="ico" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><rect x="4" y="11" width="16" height="10" rx="2"/><path d="M8 11V7a4 4 0 0 1 8 0v4"/></svg>
                        <asp:TextBox ID="tbPassword" runat="server" TextMode="Password" autocomplete="current-password" />
                        <button type="button" class="voir-mdp" id="voirMdp"
                            aria-label="<%= L("showPwd") %>" title="<%= L("showPwd") %>"
                            data-voir="<%= L("showPwd") %>" data-cacher="<%= L("hidePwd") %>">
                            <svg class="montre" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M2 12s3.5-7 10-7 10 7 10 7-3.5 7-10 7S2 12 2 12z"/><circle cx="12" cy="12" r="3"/></svg>
                            <svg class="cache" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M3 3l18 18"/><path d="M10.6 5.1A10.4 10.4 0 0 1 12 5c6.5 0 10 7 10 7a17.6 17.6 0 0 1-3.2 4.2M6.6 6.6C3.8 8.4 2 12 2 12s3.5 7 10 7a9.7 9.7 0 0 0 5.4-1.6"/><path d="M9.9 9.9a3 3 0 0 0 4.2 4.2"/></svg>
                        </button>
                    </div>
                </div>

                <div class="check-row">
                    <label>
                        <asp:CheckBox ID="cbRemember" runat="server" />
                        <span><%= L("remember") %></span>
                    </label>
                    <a href="wbfForgotPassword.aspx?lang=<%= CurrentLang %>" target="<%= If(EnFenetre, "_top", "_self") %>"><%= L("forgot") %></a>
                </div>

                <asp:Button ID="btnLogin" runat="server"
                    Text="Se connecter" CssClass="btn-login" />
            </div>

            <div class="login-footer">
                <span class="securise">
                    <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M12 3 4 6v6c0 5 3.4 8.4 8 9 4.6-.6 8-4 8-9V6z"/><path d="m9 12 2 2 4-4"/></svg>
                    <%= L("secure") %>
                </span>
                <%-- Langue de la page : FR · EN · ES (garde les autres paramètres : popup, email) --%>
                <nav class="lang-switch" aria-label="<%= L("langLabel") %>"><%= LiensLangues() %></nav>
            </div>
        </div>
        <p class="copyright"><%= L("footer") %></p>
        </div>
    </form>
    <script>
        (function () {
            // Afficher / masquer le mot de passe
            var btn = document.getElementById('voirMdp');
            var mdp = document.getElementById('<%= tbPassword.ClientID %>');
            if (btn && mdp) {
                btn.addEventListener('click', function () {
                    var montrer = mdp.type === 'password';
                    mdp.type = montrer ? 'text' : 'password';
                    btn.classList.toggle('visible', montrer);
                    var t = montrer ? btn.getAttribute('data-cacher') : btn.getAttribute('data-voir');
                    btn.setAttribute('aria-label', t); btn.title = t;
                    mdp.focus();
                });
            }
            // Pendant l'envoi : le bouton s'atténue (pas de double clic). Ajouté après le clic,
            // pour ne pas bloquer l'envoi lui-même.
            var envoi = document.getElementById('<%= btnLogin.ClientID %>');
            if (envoi) {
                envoi.addEventListener('click', function () {
                    if (envoi.form && envoi.form.checkValidity && !envoi.form.checkValidity()) return;
                    setTimeout(function () { envoi.classList.add('envoi'); }, 0);
                });
            }
        })();
    </script>
</body>
</html>
