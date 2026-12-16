<%@ Control Language="VB" AutoEventWireup="false" CodeBehind="LeftMenu.ascx.vb" Inherits="prjSec60Admin.LeftMenu" %>

<div class="app-shell" id="appShell" runat="server">

    <!-- Topbar -->
    <header class="topbar">
        <button type="button" class="hamburger" id="btnMenu" aria-label="Ouvrir le menu" aria-controls="appSidebar" aria-expanded="false">
            <svg width="22" height="22" viewBox="0 0 24 24" fill="none" aria-hidden="true">
                <path d="M4 6h16M4 12h16M4 18h16" stroke="currentColor" stroke-width="2" stroke-linecap="round" />
            </svg>
        </button>

        <div class="brand">
            <span class="brand-dot" aria-hidden="true"></span>
            <span class="brand-title">
                <asp:Literal runat="server" ID="litAppName" Text="Sec60Admin"></asp:Literal></span>
            <span class="brand-sub">Console</span>
        </div>

        <%-- Toujours visible en haut à droite : version, administrateur connecté et déconnexion.
             (À gauche, la version passait sous le menu fixe.) --%>
        <div class="topbar-user">
            <%-- Version de l'admin, augmentée à chaque compilation (AssemblyInfo : 1.0.*) --%>
            <span class="brand-ver" title="Version de la console et date de sa compilation"><asp:Literal runat="server" ID="litVersion" /></span>
            <span class="tu-email" title="Administrateur connecté">👤 <asp:Literal runat="server" ID="litAdminEmailHaut" /></span>
            <a class="tu-logout" href="~/wbfLogout.aspx" runat="server" title="Se déconnecter de la console">
                <span aria-hidden="true">🚪</span> Déconnexion
            </a>
        </div>
    </header>

    <!-- Backdrop mobile -->
    <button type="button" class="backdrop" id="menuBackdrop" aria-label="Fermer le menu" tabindex="-1"></button>

    <!-- Sidebar -->
    <aside class="sidebar" id="appSidebar" aria-label="Navigation principale">
        <div class="sidebar-inner">

            <a class="nav-item" href="~/Default.aspx" runat="server" data-navlink>
                <span class="nav-ico" aria-hidden="true">🏠</span>
                <span class="nav-txt">Tableau de bord</span>
            </a>

            <a class="nav-item" href="~/wbfClaudePrompts.aspx" runat="server" data-navlink>
                <span class="nav-ico" aria-hidden="true">🤖</span>
                <span class="nav-txt">Demandes à Claude</span>
            </a>

            <!-- Sous-menu Courriel (accordion, ouvert par défaut) -->
            <div class="nav-group" data-accordion>
                <button type="button" class="nav-parent" aria-expanded="true">
                    <span class="nav-ico" aria-hidden="true">✉️</span>
                    <span class="nav-txt">Courriel</span>
                    <span class="nav-meta">
                        <span class="chev" aria-hidden="true">
                            <svg width="18" height="18" viewBox="0 0 24 24" fill="none">
                                <path d="M9 18l6-6-6-6" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" />
                            </svg>
                        </span>
                    </span>
                </button>

                <div class="nav-children">
                    <a class="nav-child" href="~/wbfMail.aspx" runat="server" data-navlink>
                        <span class="dot" aria-hidden="true"></span>
                        Courriel
                    </a>
                    <a class="nav-child" href="~/wbfMailAccounts.aspx" runat="server" data-navlink>
                        <span class="dot" aria-hidden="true"></span>
                        Comptes de courriel
                    </a>
                </div>
            </div>

            <!-- Sous-menu Sécurité (accordion, ouvert par défaut) -->
            <div class="nav-group" data-accordion>
                <button type="button" class="nav-parent" aria-expanded="true">
                    <span class="nav-ico" aria-hidden="true">🔐</span>
                    <span class="nav-txt">Sécurité</span>
                    <span class="nav-meta">
                        <span class="chev" aria-hidden="true">
                            <svg width="18" height="18" viewBox="0 0 24 24" fill="none">
                                <path d="M9 18l6-6-6-6" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" />
                            </svg>
                        </span>
                    </span>
                </button>

                <div class="nav-children">
                    <a class="nav-child" href="~/wbfUsers.aspx" runat="server" data-navlink>
                        <span class="dot" aria-hidden="true"></span>
                        Utilisateurs
                    </a>
                    <a class="nav-child" href="~/wbfAdmins.aspx" runat="server" data-navlink>
                        <span class="dot" aria-hidden="true"></span>
                        Administrateurs
                    </a>
                </div>
            </div>

            <!-- Sous-menu Abonnements (accordion) -->
            <div class="nav-group" data-accordion>
                <button type="button" class="nav-parent" aria-expanded="true">
                    <span class="nav-ico" aria-hidden="true">💳</span>
                    <span class="nav-txt">Abonnements</span>
                    <span class="nav-meta">
                        <span class="chev" aria-hidden="true">
                            <svg width="18" height="18" viewBox="0 0 24 24" fill="none">
                                <path d="M9 18l6-6-6-6" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" />
                            </svg>
                        </span>
                    </span>
                </button>

                <div class="nav-children">
                    <a class="nav-child" href="~/wbfPlans.aspx" runat="server" data-navlink>
                        <span class="dot" aria-hidden="true"></span>
                        Forfaits
                    </a>
                    <a class="nav-child" href="~/wbfLanding.aspx" runat="server" data-navlink>
                        <span class="dot" aria-hidden="true"></span>
                        LandingPage
                    </a>
                    <a class="nav-child" href="~/wbfReservations.aspx" runat="server" data-navlink>
                        <span class="dot" aria-hidden="true"></span>
                        Réservations
                    </a>
                    <a class="nav-child" href="~/wbfCompanies.aspx" runat="server" data-navlink>
                        <span class="dot" aria-hidden="true"></span>
                        Compagnies
                    </a>
                    <a class="nav-child" href="~/wbfCabinetsPortail.aspx" runat="server" data-navlink>
                        <span class="dot" aria-hidden="true"></span>
                        Gestion des cabinets
                    </a>
                    <a class="nav-child" href="~/wbfCabinets.aspx" runat="server" data-navlink>
                        <span class="dot" aria-hidden="true"></span>
                        Cabinets certifiés
                    </a>
                    <a class="nav-child" href="~/wbfMetiers.aspx" runat="server" data-navlink>
                        <span class="dot" aria-hidden="true"></span>
                        Métiers
                    </a>
                    <a class="nav-child" href="~/wbfFamillesMetier.aspx" runat="server" data-navlink>
                        <span class="dot" aria-hidden="true"></span>
                        Familles de métiers
                    </a>
                    <a class="nav-child" href="~/wbfSecteursActivite.aspx" runat="server" data-navlink>
                        <span class="dot" aria-hidden="true"></span>
                        Secteurs d'activité
                    </a>
                    <a class="nav-child" href="~/wbfStripeWebhookDiagnostic.aspx" runat="server" data-navlink>
                        <span class="dot" aria-hidden="true"></span>
                        Webhooks Stripe
                    </a>
                    <a class="nav-child" href="~/wbfSquareWebhookDiagnostic.aspx" runat="server" data-navlink>
                        <span class="dot" aria-hidden="true"></span>
                        Webhooks Square
                    </a>
                    <a class="nav-child" href="~/wbfPlaidDiagnostic.aspx" runat="server" data-navlink>
                        <span class="dot" aria-hidden="true"></span>
                        Connexions Plaid
                    </a>
                    <a class="nav-child" href="~/wbfApideckLog.aspx" runat="server" data-navlink>
                        <span class="dot" aria-hidden="true"></span>
                        Journal Apideck
                    </a>
                    <a class="nav-child" href="~/wbfTransmissionsGouv.aspx" runat="server" data-navlink>
                        <span class="dot" aria-hidden="true"></span>
                        Transmissions au gouvernement
                    </a>
                </div>
            </div>

            <!-- Sous-menu Paie : ce que 60secPaie ne laisse pas à ses utilisateurs,
                 parce que cela vaut pour toutes les compagnies : les taux de l'année. -->
            <div class="nav-group" data-accordion>
                <button type="button" class="nav-parent" aria-expanded="true">
                    <span class="nav-ico" aria-hidden="true">🧾</span>
                    <span class="nav-txt">Paie</span>
                    <span class="nav-meta">
                        <span class="chev" aria-hidden="true">
                            <svg width="18" height="18" viewBox="0 0 24 24" fill="none">
                                <path d="M9 18l6-6-6-6" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" />
                            </svg>
                        </span>
                    </span>
                </button>

                <div class="nav-children">
                    <a class="nav-child" href="~/wbfPaieAnnees.aspx" runat="server" data-navlink>
                        <span class="dot" aria-hidden="true"></span>
                        Taux de l'année
                    </a>
                    <a class="nav-child" href="~/wbfPaieFormulaires.aspx" runat="server" data-navlink>
                        <span class="dot" aria-hidden="true"></span>
                        Formulaires T4 et Relevé 1
                    </a>
                </div>
            </div>

            <!-- Sous-menu Tâches : venu de l'ERP, ces pages pilotent des
                 traitements de fond et non le travail quotidien. Elles sont
                 cadrées sur la compagnie courante de la console. -->
            <div class="nav-group" data-accordion>
                <button type="button" class="nav-parent" aria-expanded="false">
                    <span class="nav-ico" aria-hidden="true">⏱️</span>
                    <span class="nav-txt">Tâches</span>
                    <span class="nav-meta">
                        <span class="chev" aria-hidden="true">
                            <svg width="18" height="18" viewBox="0 0 24 24" fill="none">
                                <path d="M9 18l6-6-6-6" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" />
                            </svg>
                        </span>
                    </span>
                </button>

                <div class="nav-children">
                    <a class="nav-child" href="~/wbfJobs.aspx" runat="server" data-navlink>
                        <span class="dot" aria-hidden="true"></span>
                        Tâches
                    </a>
                    <a class="nav-child" href="~/wbfJobSchedule.aspx" runat="server" data-navlink>
                        <span class="dot" aria-hidden="true"></span>
                        Calendrier des tâches
                    </a>
                    <a class="nav-child" href="~/wbfJobMonitoring.aspx" runat="server" data-navlink>
                        <span class="dot" aria-hidden="true"></span>
                        Suivi des tâches
                    </a>
                    <a class="nav-child" href="~/wbfJobExecution.aspx" runat="server" data-navlink>
                        <span class="dot" aria-hidden="true"></span>
                        Exécution des tâches
                    </a>
                    <a class="nav-child" href="~/wbfJobDashboard.aspx" runat="server" data-navlink>
                        <span class="dot" aria-hidden="true"></span>
                        Tableau des tâches
                    </a>
                </div>
            </div>

            <!-- Footer -->
            <div class="sidebar-footer">
                <a class="nav-item subtle" href="~/wbfSettingsOpenAiPrompts.aspx" runat="server" data-navlink>
                    <span class="nav-ico" aria-hidden="true">🤖</span>
                    <span class="nav-txt">Prompts OpenAI</span>
                </a>
                <a class="nav-item subtle" href="~/wbfPlanComptableDefaut.aspx" runat="server" data-navlink>
                    <span class="nav-ico" aria-hidden="true">📒</span>
                    <span class="nav-txt">Plan comptable par défaut</span>
                </a>
                <a class="nav-item subtle" href="~/wbfDemoReset.aspx" runat="server" data-navlink>
                    <span class="nav-ico" aria-hidden="true">🔄</span>
                    <span class="nav-txt">Réinitialiser la démo</span>
                </a>
                <a class="nav-item subtle" href="~/Aide.html" runat="server" target="_blank" rel="noopener" title="Guide de la console (nouvel onglet)">
                    <span class="nav-ico" aria-hidden="true">❔</span>
                    <span class="nav-txt">Aide</span>
                </a>
                <a class="nav-item subtle" href="~/About.aspx" runat="server" data-navlink>
                    <span class="nav-ico" aria-hidden="true">ℹ️</span>
                    <span class="nav-txt">À propos</span>
                </a>
                <a class="nav-item subtle" href="~/Contact.aspx" runat="server" data-navlink>
                    <span class="nav-ico" aria-hidden="true">✉️</span>
                    <span class="nav-txt">Contact</span>
                </a>

                <div class="signed-in">
                    <span class="si-ico" aria-hidden="true">👤</span>
                    <span class="si-email"><asp:Literal runat="server" ID="litAdminEmail" /></span>
                </div>
                <a class="nav-item subtle" href="~/wbfLogout.aspx" runat="server" data-navlink>
                    <span class="nav-ico" aria-hidden="true">🚪</span>
                    <span class="nav-txt">Déconnexion</span>
                </a>
            </div>

        </div>
    </aside>

</div>

<style>
    :root {
        --bg: #f6f7fb;
        --card: #ffffff;
        --text: #0f172a;
        --muted: #64748b;
        --border: #e5e7eb;
        --shadow: 0 10px 30px rgba(15, 23, 42, .08);
        --primary: #2563eb;
        --primary-weak: #eff6ff;
        --ring: 0 0 0 4px rgba(37, 99, 235, .18);
        --sidebarW: 280px;
        --radius: 16px;
        --font: system-ui,-apple-system,"Segoe UI",Roboto,Arial,sans-serif;
    }

    .app-shell {
        background: var(--bg);
        color: var(--text);
        font-family: var(--font);
    }

    /* Topbar */
    .topbar {
        position: sticky;
        top: 0;
        z-index: 30;
        display: flex;
        align-items: center;
        justify-content: space-between;
        gap: 14px;
        padding: 12px 16px;
        border-bottom: 1px solid var(--border);
        background: rgba(255,255,255,.85);
        backdrop-filter: blur(10px);
    }

    /* La barre du haut reste à l'écran quand on fait défiler la page (avant : collante
       seulement dans .app-shell, elle disparaissait) ; un espace de même hauteur la remplace
       dans le flux pour que le contenu ne passe pas dessous. */
    .topbar {
        position: fixed;
        left: 0;
        right: 0;
    }
    .app-shell::before {
        content: "";
        display: block;
        height: 60px;
    }

    /* Administrateur connecté + Déconnexion, à droite de la barre du haut */
    .topbar-user {
        display: flex;
        align-items: center;
        gap: 12px;
        margin-left: auto;
        min-width: 0;
    }
    .tu-email {
        font-size: 13px;
        color: var(--muted);
        font-weight: 600;
        white-space: nowrap;
        overflow: hidden;
        text-overflow: ellipsis;
        max-width: 260px;
    }
    .tu-logout {
        display: inline-flex;
        align-items: center;
        gap: 6px;
        padding: 8px 14px;
        border-radius: 10px;
        border: 1px solid rgba(220,38,38,.30);
        background: rgba(220,38,38,.06);
        color: #b91c1c;
        font-size: 13px;
        font-weight: 800;
        text-decoration: none;
        white-space: nowrap;
    }
    .tu-logout:hover { background: rgba(220,38,38,.12); }
    .tu-logout:focus { outline: none; box-shadow: var(--ring); }

    .hamburger {
        width: 44px;
        height: 44px;
        display: none;
        align-items: center;
        justify-content: center;
        border: 1px solid var(--border);
        background: #fff;
        border-radius: 12px;
        color: var(--text);
        cursor: pointer;
        box-shadow: 0 2px 10px rgba(2,6,23,.06);
    }

        .hamburger:focus {
            outline: none;
            box-shadow: var(--ring);
        }

    .brand {
        display: flex;
        align-items: baseline;
        gap: 10px;
        min-width: 180px;
        margin-right: auto;
    }

    .brand-dot {
        width: 10px;
        height: 10px;
        border-radius: 999px;
        background: var(--primary);
        box-shadow: 0 0 0 6px rgba(37,99,235,.12);
        display: inline-block;
    }

    .brand-title {
        font-weight: 800;
        letter-spacing: .2px;
    }

    .brand-ver {
        font-size: 11px;
        color: var(--muted);
        font-weight: 600;
        padding: 2px 8px;
        border: 1px solid var(--border);
        border-radius: 999px;
        background: #fff;
        white-space: nowrap;
    }

    .brand-sub {
        font-size: 12px;
        color: var(--muted);
        font-weight: 600;
    }

    /* Sidebar */
    .sidebar {
        position: fixed;
        top: 0;
        left: 0;
        height: 100%;
        width: var(--sidebarW);
        background: #fff;
        border-right: 1px solid var(--border);
        box-shadow: 0 10px 40px rgba(2,6,23,.08);
        z-index: 40;
    }

    .sidebar-inner {
        height: 100%;
        display: flex;
        flex-direction: column;
        padding: 14px 12px 12px;
        padding-top: 68px;
        gap: 6px;
    }

    /* Items */
    .nav-item, .nav-parent {
        width: 100%;
        display: flex;
        align-items: center;
        gap: 10px;
        padding: 10px 12px;
        border-radius: 12px;
        text-decoration: none;
        color: var(--text);
        border: 1px solid transparent;
        background: transparent;
        cursor: pointer;
        font: inherit;
    }

        .nav-item:hover, .nav-parent:hover {
            background: #f8fafc;
            border-color: #eef2f7;
        }

        .nav-item:focus, .nav-parent:focus {
            outline: none;
            box-shadow: var(--ring);
        }

    .nav-ico {
        width: 24px;
        text-align: center;
    }

    .nav-txt {
        font-weight: 800;
        font-size: 14px;
    }

    .nav-meta {
        margin-left: auto;
        display: flex;
        align-items: center;
        gap: 10px;
    }

    .chev {
        display: flex;
        align-items: center;
        justify-content: center;
        width: 26px;
        height: 26px;
        border-radius: 10px;
        color: var(--muted);
    }

    /* Accordion */
    .nav-group {
        padding: 2px 0;
    }

    .nav-children {
        display: block;
        padding: 2px 6px 8px 42px;
    }

    .nav-child {
        display: flex;
        align-items: center;
        gap: 10px;
        padding: 8px 10px;
        border-radius: 10px;
        color: var(--muted);
        text-decoration: none;
        font-weight: 700;
        font-size: 13px;
        border: 1px solid transparent;
    }

        .nav-child:hover {
            background: #f8fafc;
            color: var(--text);
            border-color: #eef2f7;
        }

    .dot {
        width: 7px;
        height: 7px;
        border-radius: 999px;
        background: #cbd5e1;
        box-shadow: 0 0 0 4px rgba(203,213,225,.35);
    }

    /* Closed state */
    .nav-parent[aria-expanded="false"] + .nav-children {
        display: none;
    }

    .nav-parent[aria-expanded="true"] .chev svg {
        transform: rotate(90deg);
    }

    .nav-parent .chev svg {
        transition: transform .18s ease;
    }

    /* Footer */
    .sidebar-footer {
        margin-top: auto;
        padding: 6px;
        border-top: 1px dashed #e9eef5;
    }

    .subtle {
        color: #0f172a;
    }

    .signed-in {
        display: flex;
        align-items: center;
        gap: 8px;
        padding: 8px 12px 2px;
        font-size: 12px;
        color: var(--muted);
        overflow: hidden;
    }

    .si-email {
        font-weight: 700;
        white-space: nowrap;
        overflow: hidden;
        text-overflow: ellipsis;
    }

    /* Backdrop */
    .backdrop {
        display: none;
        position: fixed;
        inset: 0;
        background: rgba(2, 6, 23, .42);
        z-index: 35;
        border: none;
    }

    /* =========================
             MOBILE — sidebar coulissante
         ========================= */
    @media (max-width: 768px) {

        .hamburger {
            display: flex;
        }

        .sidebar {
            transform: translateX(-110%);
            transition: transform .22s ease;
        }

        .app-shell.menu-open .sidebar {
            transform: translateX(0);
        }

        .app-shell.menu-open .backdrop {
            display: block;
        }

        .topbar {
            position: fixed;
            top: 0;
            left: 0;
            right: 0;
            z-index: 50;
            height: 64px;
        }
    }

    @media (prefers-reduced-motion: reduce) {
        .sidebar, .nav-parent .chev svg {
            transition: none;
        }
    }
</style>

<script>
    (function () {
        var shell = document.getElementById('<%= appShell.ClientID %>');
        var btn = document.getElementById('btnMenu');
        var backdrop = document.getElementById('menuBackdrop');

        if (!shell) return;

        // --- Mobile open/close ---
        function setMenuOpen(isOpen) {
            if (!btn || !backdrop) return;
            if (isOpen) {
                shell.classList.add('menu-open');
                btn.setAttribute('aria-expanded', 'true');
                document.body.style.overflow = 'hidden';
            } else {
                shell.classList.remove('menu-open');
                btn.setAttribute('aria-expanded', 'false');
                document.body.style.overflow = '';
            }
        }

        if (btn) {
            btn.addEventListener('click', function () {
                setMenuOpen(!shell.classList.contains('menu-open'));
            });
        }
        if (backdrop) {
            backdrop.addEventListener('click', function () { setMenuOpen(false); });
        }
        document.addEventListener('keydown', function (e) {
            if (e.key === 'Escape') setMenuOpen(false);
        });
        window.addEventListener('resize', function () {
            if (window.innerWidth > 820) setMenuOpen(false);
        });

        // --- Accordion behavior ---
        var groups = shell.querySelectorAll('[data-accordion] .nav-parent');
        groups.forEach(function (btnParent) {
            btnParent.addEventListener('click', function () {
                var isOpen = btnParent.getAttribute('aria-expanded') === 'true';
                btnParent.setAttribute('aria-expanded', isOpen ? 'false' : 'true');
            });
        });

        // --- Close mobile menu after click on any link ---
        var links = shell.querySelectorAll('[data-navlink]');
        links.forEach(function (a) {
            a.addEventListener('click', function () {
                if (window.innerWidth <= 820) {
                    setMenuOpen(false);
                }
            });
        });

    })();
</script>
