<%@ Page Language="vb" AutoEventWireup="false" EnableViewState="true" ValidateRequest="false"
    CodeBehind="wbfCabinetPortailEdit.aspx.vb" Inherits="prjSec60Admin.wbfCabinetPortailEdit" %>

<!DOCTYPE html>
<html lang="fr">
<head runat="server">
    <meta charset="utf-8" />
    <meta name="viewport" content="width=device-width, initial-scale=1" />
    <title>Cabinet — Gestion</title>
    <style>
        :root {
            --font: "Inter", system-ui, -apple-system, Segoe UI, Roboto, Arial, sans-serif;
            --bg: #f6f7fb; --card: #fff;
            --text: #0f172a; --muted: #64748b;
            --line: #e2e8f0; --primary: #2563eb;
            --danger: #dc2626; --ok: #16a34a;
            --shadow: 0 12px 28px rgba(15,23,42,.08);
            --radius: 16px;
        }
        html, body { height: 100%; margin: 0; }
        body {
            font-family: var(--font); color: var(--text);
            background: radial-gradient(1200px 600px at 20% 0%, #eef2ff 0%, transparent 45%),
                        radial-gradient(1200px 600px at 80% 0%, #ecfeff 0%, transparent 45%),
                        var(--bg);
        }
        .wrap { margin: 16px auto; padding: 0 16px 20px; }
        .top {
            display: flex; align-items: center; justify-content: space-between;
            gap: 12px; flex-wrap: wrap; margin-bottom: 14px;
        }
        .title { font-size: 20px; font-weight: 900; }
        .sub { font-size: 13px; color: var(--muted); margin-top: 3px; }
        .bar { display: flex; gap: 8px; align-items: center; flex-wrap: wrap; }

        .card {
            background: var(--card);
            border: 1px solid rgba(226,232,240,.9);
            border-radius: var(--radius);
            box-shadow: var(--shadow);
            overflow: hidden; margin-bottom: 14px;
        }
        .cardHead {
            padding: 14px 16px; border-bottom: 1px solid var(--line);
            display: flex; justify-content: space-between;
            align-items: center; gap: 10px; flex-wrap: wrap;
        }
        .cardHead .h { font-weight: 900; }
        .cardBody { padding: 16px; }

        .grid  { display: grid; grid-template-columns: 1fr 1fr; gap: 12px; }
        .grid3 { display: grid; grid-template-columns: 1fr 1fr 1fr; gap: 12px; }
        .grid1 { display: grid; grid-template-columns: 1fr;     gap: 12px; }
        .mt12  { margin-top: 12px; }

        @media (max-width: 600px) { .grid, .grid3 { grid-template-columns: 1fr; } }

        .field label {
            display: block; font-size: 12px; color: #334155;
            margin-bottom: 6px; font-weight: 700;
        }
        .field .rtbLike { width: 100%; }
        .field .rtbLike .riTextBox,
        .field .rtbLike input.riTextBox {
            width: 100% !important; box-sizing: border-box;
            padding: 10px 12px !important;
            border: 1px solid var(--line) !important;
            border-radius: 12px !important;
            outline: none; background: #fff !important;
            font-family: var(--font); color: var(--text);
        }
        .field .rtbLike .riTextBox:focus,
        .field .rtbLike .riFocused .riTextBox {
            border-color: rgba(37,99,235,.5) !important;
            box-shadow: 0 0 0 4px rgba(37,99,235,.12) !important;
        }

        /* champs natifs (select, date, textarea) stylés comme les RadTextBox */
        .inp, .ta, .sel {
            width: 100%; box-sizing: border-box;
            padding: 10px 12px;
            border: 1px solid var(--line);
            border-radius: 12px;
            outline: none; background: #fff;
            font-family: var(--font); color: var(--text); font-size: 14px;
        }
        .ta { min-height: 90px; resize: vertical; }
        .inp:focus, .ta:focus, .sel:focus {
            border-color: rgba(37,99,235,.5);
            box-shadow: 0 0 0 4px rgba(37,99,235,.12);
        }

        .checks { display: flex; gap: 18px; flex-wrap: wrap; padding: 6px 0; }
        .check {
            display: inline-flex; align-items: center; gap: 8px;
            font-size: 14px; font-weight: 600; color: var(--text);
        }
        .check.tall { margin-top: 24px; }

        .btn {
            cursor: pointer; border: 1px solid var(--line);
            border-radius: 12px !important; padding: 10px 12px;
            background: linear-gradient(135deg, rgba(37,99,235,.14), rgba(6,182,212,.10));
            color: var(--text); font-weight: 800; font-family: var(--font);
        }
        .btn.primary {
            border-color: rgba(37,99,235,.4);
            background: rgba(37,99,235,.08); color: #1d4ed8;
        }
        .btn.danger {
            border-color: rgba(220,38,38,.35);
            background: rgba(220,38,38,.08); color: var(--danger);
        }

        .msg {
            margin: 0 0 14px; padding: 10px 12px;
            border-radius: 12px; font-weight: 700;
            font-size: 13px; border: 1px solid var(--line);
            background: #fff;
        }
        .msg.bad { border-color: rgba(220,38,38,.35); background: rgba(220,38,38,.08); color: var(--danger); }
        .msg.ok { border-color: rgba(22,163,74,.35); background: rgba(22,163,74,.08); color: var(--ok); }

        .hint { font-size: 11px; color: var(--muted); margin-top: 4px; }
        .tb { width: 100%; border-collapse: collapse; font-size: 14px; }
        .tb th { text-align: left; font-size: 12px; color: var(--muted); padding: 4px 8px; }
        .tb td { padding: 8px; border-top: 1px solid var(--line); vertical-align: middle; }
        .tag { border-radius: 8px; padding: 3px 9px; font-size: 12px; font-weight: 800; white-space: nowrap; }
        .tag.ok { background: rgba(22,163,74,.10); color: var(--ok); }
        .tag.att { background: rgba(245,158,11,.14); color: #92400e; }
        .tag.bad { background: rgba(220,38,38,.08); color: var(--danger); }
        .lien { font-weight: 400; margin-top: 6px; word-break: break-all; user-select: all; color: var(--text); }
    </style>
</head>

<body>
    <form id="form1" runat="server">
        <div class="wrap">
            <div class="top">
                <div>
                    <div class="title"><asp:Literal ID="litTitle" runat="server" /></div>
                    <div class="sub"><asp:Literal ID="litSub" runat="server" /></div>
                </div>
                <div class="bar">
                    <asp:Button ID="btnSupprimer" runat="server" Text="Supprimer" CssClass="btn danger" Visible="false" CausesValidation="false" />
                    <button type="button" class="btn" onclick="closeWin();">← Fermer</button>
                    <asp:Button ID="btnSave" runat="server" Text="Enregistrer" CssClass="btn primary" />
                </div>
            </div>

            <asp:Panel ID="pnlMsg" runat="server" Visible="false" EnableViewState="false"><asp:Literal ID="litMsg" runat="server" /></asp:Panel>
            <asp:Panel ID="pnlSuppr" runat="server" Visible="false" CssClass="msg bad" DefaultButton="btnSupprOui">
                <asp:Literal ID="litSuppr" runat="server" />
                <div class="field mt12">
                    <label>Pour confirmer, tapez le nom du cabinet</label>
                    <asp:TextBox ID="txtSupprNom" runat="server" CssClass="inp" MaxLength="150" autocomplete="off" />
                </div>
                <div class="bar mt12">
                    <asp:Button ID="btnSupprOui" runat="server" Text="Supprimer ce cabinet" CssClass="btn danger" CausesValidation="false" />
                    <asp:Button ID="btnSupprNon" runat="server" Text="Non, garder" CssClass="btn" CausesValidation="false" />
                </div>
            </asp:Panel>
            <asp:HiddenField ID="hfId" runat="server" Value="0" />

            <div class="card">
                <div class="cardHead"><div class="h">Le cabinet</div></div>
                <div class="cardBody">
                    <div class="field"><label>Nom du cabinet *</label><asp:TextBox ID="txtNom" runat="server" CssClass="inp" MaxLength="150" /></div>

                    <asp:Panel ID="pnlNouveau" runat="server">
                        <div class="grid mt12">
                            <div class="field"><label>Prénom de l'administrateur</label><asp:TextBox ID="txtPrenom" runat="server" CssClass="inp" MaxLength="100" /></div>
                            <div class="field"><label>Nom de l'administrateur</label><asp:TextBox ID="txtNomFamille" runat="server" CssClass="inp" MaxLength="100" /></div>
                        </div>
                        <div class="field mt12"><label>Courriel de l'administrateur *</label><asp:TextBox ID="txtEmailAdmin" runat="server" CssClass="inp" MaxLength="200" />
                            <div class="hint">La personne reçoit un lien valide 7 jours pour choisir son mot de passe. L'inscription est gratuite.</div></div>
                    </asp:Panel>
                </div>
            </div>

            <asp:Panel ID="pnlFiche" runat="server">
                <div class="card">
                    <div class="cardHead"><div class="h">Coordonnées</div></div>
                    <div class="cardBody">
                        <div class="grid3">
                            <div class="field"><label>Responsable</label><asp:TextBox ID="txtResponsable" runat="server" CssClass="inp" MaxLength="150" /></div>
                            <div class="field"><label>Ville</label><asp:TextBox ID="txtVille" runat="server" CssClass="inp" MaxLength="100" /></div>
                            <div class="field"><label>Province</label>
                                <asp:DropDownList ID="ddlProvince" runat="server" CssClass="sel">
                                    <asp:ListItem Text="—" Value="" />
                                    <asp:ListItem Text="Québec" Value="QC" />
                                    <asp:ListItem Text="Ontario" Value="ON" />
                                    <asp:ListItem Text="Nouveau-Brunswick" Value="NB" />
                                    <asp:ListItem Text="Nouvelle-Écosse" Value="NS" />
                                    <asp:ListItem Text="Île-du-Prince-Édouard" Value="PE" />
                                    <asp:ListItem Text="Terre-Neuve-et-Labrador" Value="NL" />
                                    <asp:ListItem Text="Manitoba" Value="MB" />
                                    <asp:ListItem Text="Saskatchewan" Value="SK" />
                                    <asp:ListItem Text="Alberta" Value="AB" />
                                    <asp:ListItem Text="Colombie-Britannique" Value="BC" />
                                </asp:DropDownList></div>
                        </div>
                        <div class="grid3 mt12">
                            <div class="field"><label>Courriel</label><asp:TextBox ID="txtCourriel" runat="server" CssClass="inp" MaxLength="200" /></div>
                            <div class="field"><label>Téléphone</label><asp:TextBox ID="txtTelephone" runat="server" CssClass="inp" MaxLength="40" /></div>
                            <div class="field"><label>Site web</label><asp:TextBox ID="txtSiteWeb" runat="server" CssClass="inp" MaxLength="250" /></div>
                        </div>
                        <div class="field mt12"><label>Description (500 caractères)</label><asp:TextBox ID="txtDescription" runat="server" TextMode="MultiLine" CssClass="ta" MaxLength="500" /></div>
                    </div>
                </div>

                <div class="card">
                    <div class="cardHead"><div class="h">Statut</div></div>
                    <div class="cardBody">
                        <div class="checks">
                            <label class="check"><asp:CheckBox ID="cbActive" runat="server" /><span>Cabinet actif</span></label>
                            <label class="check"><asp:CheckBox ID="cbAccepte" runat="server" /><span>Accepte de nouveaux clients</span></label>
                            <label class="check"><asp:CheckBox ID="cbPublique" runat="server" /><span>Publié dans l'annuaire des cabinets certifiés</span></label>
                        </div>
                        <div class="hint">Un cabinet inactif n'a plus accès aux dossiers dans le portail comptable et disparaît de l'annuaire. Rien n'est supprimé ; la réactivation redonne l'accès.</div>
                    </div>
                </div>

                <div class="card">
                    <div class="cardHead"><div class="h">Membres</div></div>
                    <div class="cardBody">
                        <asp:Repeater ID="rptMembres" runat="server">
                            <HeaderTemplate><table class="tb"><tr><th>Personne</th><th>Rôle</th><th>État</th><th></th></tr></HeaderTemplate>
                            <ItemTemplate>
                                <tr>
                                    <td><b><%# H(Eval("Nom")) %></b><div class="hint"><%# H(Eval("Email")) %></div></td>
                                    <td><%# RoleLib(Eval("Role"), Eval("RoleNom")) %></td>
                                    <td><%# Etat(Eval("IsActive"), Eval("LastLoginOn"), Eval("ActivationExpires"), Eval("ActivatedOn")) %></td>
                                    <td><asp:Button ID="btnRenvoyer" runat="server" CssClass="btn" Text="Renvoyer l'invitation" CommandName="Renvoyer" CommandArgument='<%# Eval("MembreId") %>' Visible='<%# Not CBool(Eval("IsActive")) AndAlso TypeOf Eval("ActivatedOn") Is System.DBNull %>' CausesValidation="false" /></td>
                                </tr>
                            </ItemTemplate>
                            <FooterTemplate></table></FooterTemplate>
                        </asp:Repeater>
                    </div>
                </div>

                <div class="card">
                    <div class="cardHead"><div class="h">Clients</div></div>
                    <div class="cardBody">
                        <asp:Literal ID="litAucunClient" runat="server" Text="&lt;span class='hint'&gt;Aucun client pour l'instant.&lt;/span&gt;" />
                        <asp:Repeater ID="rptClients" runat="server">
                            <HeaderTemplate><table class="tb"></HeaderTemplate>
                            <ItemTemplate><tr><td><b><%# H(Eval("Nom")) %></b></td><td><%# H(Eval("Responsable")) %></td></tr></ItemTemplate>
                            <FooterTemplate></table></FooterTemplate>
                        </asp:Repeater>
                    </div>
                </div>
            </asp:Panel>
        </div>

        <script type="text/javascript">
            function closeWin() {
                var w = window.radWindow || (window.frameElement && window.frameElement.radWindow);
                if (w) w.close();
                return false;
            }
        </script>
    </form>
</body>
</html>
