<%@ Page Title="T4 et Relevés 1" Language="VB" MasterPageFile="~/Site.Master" AutoEventWireup="false" CodeBehind="Feuillets.aspx.vb" Inherits="Paie60Sec.Web.PageFeuillets" %>
<asp:Content ContentPlaceHolderID="Contenu" runat="server">
    <h1>Rapports</h1>
    <%= SousMenuRapports("feuillets") %>

    <div class="barre">
        <div>
            <h2><%: If(AvecQuebec, "Feuillets T4 et Relevés 1 de l'année", "Feuillets T4 de l'année") %>
                <asp:DropDownList ID="ddlAnnee" runat="server" AutoPostBack="true" Width="110" /></h2>
            <p class="sous-titre">Montants calculés à partir des paies confirmées et des cumulatifs de départ.</p>
        </div>
        <div class="actions sans-impression">
            <asp:Button ID="btnCsv" runat="server" Text="Exporter en CSV" CssClass="secondaire" />
            <a href="javascript:window.print()" class="bouton secondaire">Imprimer</a>
            <button type="button" class="bouton secondaire" onclick="fdDocOuvrir()">Pourquoi et comment produire les feuillets ?</button>
        </div>
    </div>

    <asp:Panel ID="pnlFeuillets" runat="server" CssClass="carte sans-impression">
        <h2>Feuillets en PDF et par courriel</h2>
        <p>Les boutons du haut réunissent tous les employés de l'année : les T4 en un document, les Relevés 1 en un autre, dans la copie choisie
           (NAS complet : téléchargement journalisé). Dans le tableau, chaque ligne a ses propres boutons « T4 », « Relevé 1 » et « Courriel ».
           La copie de l'employé part par courriel, en PDF, aux employés qui reçoivent leur talon par courriel. Les copies du gouvernement réunissent
           les T4 (copie 1) et le Sommaire T4 pour l'ARC, puis les Relevés 1 (copie 1) et le Sommaire 1 pour Revenu Québec.</p>
        <p class="note"><asp:Literal ID="litFormulaires" runat="server" /></p>
        <asp:Literal ID="litInstructions" runat="server" />
        <div class="actions">
            <label>Copie à télécharger
                <asp:DropDownList ID="ddlCopie" runat="server" AutoPostBack="true">
                    <asp:ListItem Text="Employeur" Value="employeur" />
                    <asp:ListItem Text="Employé" Value="employe" />
                </asp:DropDownList></label>
            <asp:Button ID="btnPdfT4" runat="server" Text="Télécharger tous les T4" CssClass="secondaire" />
            <asp:Button ID="btnPdfR1" runat="server" Text="Télécharger tous les Relevés 1" CssClass="secondaire" />
            <asp:Button ID="btnPdfGouv" runat="server" Text="Télécharger les copies du gouvernement" CssClass="secondaire" />
        </div>
        <div class="actions">
            <asp:Button ID="btnCourriels" runat="server" Text="Envoyer les feuillets par courriel" CssClass="secondaire"
                OnClientClick="return confirmerPuis(this, 'Envoyer les feuillets T4 et Relevé 1 par courriel aux employés qui reçoivent leur talon par courriel ?');" />
            <asp:CheckBox ID="chkRenvoyer" runat="server" Text="renvoyer aussi les feuillets déjà envoyés" />
        </div>
        <asp:HiddenField ID="hidEmploye" runat="server" />
        <asp:Button ID="btnCourrielUn" runat="server" Text="Envoyer" Style="display:none" />
    </asp:Panel>

    <asp:Panel ID="pnlContenu" runat="server">
        <% If AvecQuebec Then %>
        <div class="avertissement sans-impression">
            60secPaie calcule les montants de chaque case ; il ne transmet pas les feuillets. Saisissez-les dans <strong>Formulaires Web</strong> (ARC)
            et dans <strong>Mon dossier pour les entreprises</strong> (Revenu Québec), au plus tard le dernier jour de février.
            Vérifiez les cases avec les guides RC4120 (T4) et RL-1.G (Relevé 1) de l'année.
        </div>
        <% Else %>
        <div class="avertissement sans-impression">
            60secPaie calcule les montants de chaque case ; il ne transmet pas les feuillets. Saisissez-les dans <strong>Formulaires Web</strong> (ARC),
            au plus tard le dernier jour de février. Vérifiez les cases avec le guide RC4120 (T4) de l'année.
            Hors Québec, la case 22 réunit l'impôt fédéral et l'impôt de la province ou du territoire ; il n'y a pas de relevé provincial.
        </div>
        <% End If %>
        <div class="carte table-defilante"><asp:Literal ID="litTableau" runat="server" /></div>
        <asp:Literal ID="litSommaire" runat="server" />
    </asp:Panel>
    <asp:Label ID="lblAucun" runat="server" CssClass="note" Visible="false">Aucune paie confirmée pour l'instant, ni cumulatifs de départ, ni formulaire officiel téléversé.</asp:Label>
    <%-- Fenêtre « Pourquoi et comment produire les feuillets ? » (textes traduits au rendu, Langues\traductions.txt) --%>
    <div id="fdDoc" class="msg-voile sans-impression" hidden="hidden" onclick="if (event.target === this) fdDocFermer();">
        <div class="msg-boite doc-boite" role="dialog" aria-modal="true" aria-labelledby="fdDocTitre">
            <div class="doc-tete"><h2 id="fdDocTitre">Pourquoi et comment produire les feuillets ?</h2><button type="button" class="doc-x" onclick="fdDocFermer()" aria-label="Fermer">✕</button></div>
            <div class="doc-corps">
                <p class="doc-intro">Le T4 (ARC) et le Relevé 1 (Revenu Québec) déclarent, pour chaque employé, le revenu d'emploi de l'année et toutes les retenues faites sur ses paies. L'employé s'en sert pour produire ses déclarations de revenus, et les gouvernements les comparent avec les remises que vous avez faites.</p>
                <h3>1. Pour l'employé</h3>
                <p>Sans ses feuillets, l'employé ne peut pas produire correctement ses déclarations de revenus : ils donnent son revenu, l'impôt déjà retenu et ses cotisations (RRQ, assurance-emploi, RQAP), qui ouvrent droit à des crédits. Il doit les recevoir au plus tard le dernier jour de février, sur papier ou par voie électronique s'il y a consenti.</p>
                <h3>2. Pour les gouvernements</h3>
                <p>L'ARC et Revenu Québec rapprochent les feuillets de l'année avec les retenues que vous avez remises. Le Sommaire T4 et le Sommaire 1 totalisent les feuillets, les comparent aux remises faites et font apparaître un solde dû ou un paiement en trop.</p>
                <h3>3. Deux feuillets, deux gouvernements</h3>
                <p>Le T4 couvre l'impôt fédéral, le RPC ou le RRQ, l'assurance-emploi et le RQAP ; le Relevé 1 couvre l'impôt du Québec, le RRQ et le RQAP, avec ses propres cases (A, B, C, E, H…). Hors Québec, il n'y a pas de relevé provincial : la case 22 du T4 réunit l'impôt fédéral et l'impôt provincial.</p>
                <h3>4. Échéance et transmission</h3>
                <p>Les feuillets et les sommaires se produisent au plus tard le dernier jour de février de l'année suivante. Au-delà de 5 feuillets, l'ARC exige la transmission électronique ; Formulaires Web (ARC) et Mon dossier pour les entreprises (Revenu Québec) permettent de les saisir en ligne.</p>
                <h3>5. En cas de retard ou d'erreur</h3>
                <p>Une production en retard entraîne une pénalité par feuillet, plus des intérêts sur un solde dû. Une erreur découverte après l'envoi se corrige par un feuillet modifié (T4 modifié, Relevé 1 portant le code A), jamais par un second feuillet en double.</p>
                <h3>6. Ce que cette page fait pour vous</h3>
                <p>Elle calcule les montants de chaque case à partir des paies confirmées et des cumulatifs de départ, produit les T4 et Relevés 1 en PDF (copie de l'employeur, de l'employé, ou du gouvernement avec les sommaires) et envoie la copie de l'employé par courriel. Elle ne transmet rien aux gouvernements : la saisie ou l'envoi se fait dans leurs services en ligne.</p>
                <h3>Marche à suivre</h3>
                <ol>
                    <li>Confirmez toutes les paies de l'année et faites la remise de décembre.</li>
                    <li>Choisissez l'année et vérifiez les cases de chaque employé avec les guides RC4120 (T4) et RL-1.G (Relevé 1).</li>
                    <li>Saisissez ou transmettez les feuillets et les sommaires dans Formulaires Web (ARC) et dans Mon dossier pour les entreprises (Revenu Québec).</li>
                    <li>Remettez à chaque employé sa copie : bouton « Envoyer les feuillets par courriel », ou impression de la copie de l'employé.</li>
                    <li>Payez le solde dû indiqué par les sommaires, s'il y en a un, et conservez les feuillets et les registres de paie pendant six ans.</li>
                </ol>
            </div>
            <div class="msg-actions"><button type="button" class="bouton" onclick="fdDocFermer()">Fermer</button></div>
        </div>
    </div>
    <script type="text/javascript">
        function fdDocOuvrir() { document.getElementById('fdDoc').removeAttribute('hidden'); }
        function fdDocFermer() { document.getElementById('fdDoc').setAttribute('hidden', 'hidden'); }
        document.addEventListener('keydown', function (e) { if (e.key === 'Escape') { fdDocFermer(); } });
    </script>
</asp:Content>
