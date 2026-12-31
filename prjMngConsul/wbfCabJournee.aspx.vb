Imports System.Data
Imports System.Data.SqlClient
Imports System.Text
Imports System.Web.Script.Serialization

''' <summary>
''' « Ma journée » du Portail comptable (maquette v2) : l'écran d'accueil du cabinet.
''' Liste d'actions priorisée (échéances gouvernementales, argent, client qui
''' attend, signalements de 60, reste), charge de l'équipe, « 60 a fait
''' aujourd'hui », échéances des 30 prochains jours, et une fenêtre de détail.
'''
''' Source réelle : les **tâches réelles** du périmètre du cabinet (T339, proc
''' s0956GetJourneeTaches), les **membres réels** (s0922), le journal (s0961, pour
''' « 60 a fait ») et les demandes entrantes (s0939, pour la tuile). Chaque tâche
''' non « fait » devient une action ; le bloc et la priorité sont déduits du titre.
''' « Faire » (ou « Faire en lot ») marque la/les tâche(s) « fait » via s0944
''' (POST léger op=done, annulation op=undo), inscrit au journal du dossier.
''' Le détail d'une action réelle est simplifié (pas d'étapes/pièces/autorisation,
''' absentes des tâches libres) : titre, échéance, responsable, description.
'''
''' Un membre d'un cabinet qui n'a aucune tâche à faire voit un **accueil vide**
''' (premiers pas d'un nouveau cabinet, ou « rien à faire »). Le repli illustratif ne
''' reste que pour un comptable sans cabinet. Réservé aux comptables (IsAccountant).
''' </summary>
Public Class wbfCabJournee
    Inherits clsData

    Protected WithEvents litData As System.Web.UI.WebControls.Literal
    Protected WithEvents litVide As System.Web.UI.WebControls.Literal
    Protected WithEvents litTitre As System.Web.UI.WebControls.Literal
    Protected WithEvents litLang As System.Web.UI.WebControls.Literal
    Protected WithEvents litLangCm As System.Web.UI.WebControls.Literal
    Protected WithEvents phJournee As System.Web.UI.WebControls.PlaceHolder

    Protected Sub Page_Load(sender As Object, e As EventArgs) Handles Me.Load
        If Not isAuthenticated OrElse Not IsAccountant Then
            Response.Redirect("~/Default.aspx") : Return
        End If
        EnPortailComptable = True
        DirectCast(Master, SiteMaster).FondDePage = True

        ' Actions réelles « Faire » / « Annuler » : POST léger, réponse JSON.
        If String.Equals(Request.HttpMethod, "POST", StringComparison.OrdinalIgnoreCase) Then
            Dim op As String = If(Request.Form("op"), "")
            If op = "done" OrElse op = "undo" Then
                TraiterStatut(op) : Return
            End If
            If op.StartsWith("msg") Then
                TraiterMessages(op) : Return
            End If
            If op.StartsWith("act") Then
                TraiterActivites(op) : Return
            End If
        End If

        Page.Title = Txt("Ma journée — Portail comptable", "My day — Accountant portal", "Mi día — Portal del contador")
        litTitre.Text = Page.Title
        litLang.Text = If(CurrentLang = "en" OrElse CurrentLang = "es", CurrentLang, "fr")
        litLangCm.Text = litLang.Text
        If Not IsPostBack Then Charger()
    End Sub

    Private Function RoleCabinet() As String
        Try
            Dim p As New Collection
            p.Add(New SqlParameter("@UserId", UserEmail))
            Dim ds As DataSet = ExecuteSQLds("s0919GetUserCabinet", p)
            If ds IsNot Nothing AndAlso ds.Tables.Count > 0 AndAlso ds.Tables(0).Rows.Count > 0 Then
                Return Convert.ToString(ds.Tables(0).Rows(0)("Role")).Trim().ToLowerInvariant()
            End If
        Catch
        End Try
        Return ""
    End Function

    ''' <summary>Marque les tâches « fait » (op=done) ou les remet « à faire » (op=undo).</summary>
    Private Sub TraiterStatut(op As String)
        Dim statut As String = If(op = "undo", "afaire", "fait")
        Dim n As Integer = 0
        For Each raw As String In If(Request.Form("ids"), "").Split(","c)
            Dim id As Integer
            If Integer.TryParse(raw.Trim(), id) Then
                Try
                    Dim p As New Collection
                    p.Add(New SqlParameter("@UserId", UserEmail))
                    p.Add(New SqlParameter("@Id", id))
                    p.Add(New SqlParameter("@Statut", statut))
                    Dim outErr As New SqlParameter("@ErrorCode", SqlDbType.Int) With {.Direction = ParameterDirection.Output}
                    p.Add(outErr)
                    ExecuteSQL("s0944SetStatutTache", p)
                    If Not (outErr.Value Is Nothing OrElse IsDBNull(outErr.Value)) AndAlso CInt(outErr.Value) = 0 Then n += 1
                Catch
                End Try
            End If
        Next
        Response.Clear()
        Response.ContentType = "application/json"
        Response.Write("{""ok"":true,""n"":" & n & "}")
        Response.End()
    End Sub

    ''' <summary>
    ''' (T566) Messages internes du cabinet (POST léger, réponse JSON) :
    ''' msglist = contexte + membres + messages visibles (s1184) ;
    ''' msgsend = nouveau message ou retour dans un fil (s1185) ;
    ''' msgclasse = classer / remettre un fil dans la liste (s1186).
    ''' </summary>
    Private Sub TraiterMessages(op As String)
        Dim js As New JavaScriptSerializer() With {.MaxJsonLength = 16 * 1024 * 1024}
        Dim rep As New Dictionary(Of String, Object)()
        Try
            Select Case op
                Case "msglist"
                    Dim p As New Collection
                    p.Add(New SqlParameter("@UserId", UserEmail))
                    Dim ds As DataSet = ExecuteSQLds("s1184ListMessagesInternes", p)
                    Dim ctx As DataRow = ds.Tables(0).Rows(0)
                    rep("ok") = Not IsDBNull(ctx("MeGUID"))
                    rep("me") = If(IsDBNull(ctx("MeGUID")), "", Convert.ToString(ctx("MeGUID")).ToLowerInvariant())
                    rep("admin") = Convert.ToBoolean(ctx("EstAdmin"))
                    rep("sup") = Convert.ToBoolean(ctx("EstSuperviseur"))
                    Dim mem As New List(Of Object)()
                    For Each r As DataRow In ds.Tables(1).Rows
                        Dim nom As String = Col(r, "Nom")
                        If nom = "" Then nom = Col(r, "Email").Split("@"c)(0)
                        mem.Add(New With {.id = Convert.ToString(r("UserGUID")).ToLowerInvariant(), .nom = nom, .ini = Initiales(nom)})
                    Next
                    rep("mem") = mem
                    Dim msgs As New List(Of Object)()
                    For Each r As DataRow In ds.Tables(2).Rows
                        msgs.Add(New With {
                            .id = Convert.ToInt32(r("Id")),
                            .p = If(IsDBNull(r("ParentId")), 0, Convert.ToInt32(r("ParentId"))),
                            .de = Convert.ToString(r("DeUserGUID")).ToLowerInvariant(),
                            .a = Convert.ToString(r("AUserGUID")).ToLowerInvariant(),
                            .deNom = Col(r, "DeNom"), .aNom = Col(r, "ANom"),
                            .tx = Convert.ToString(r("Texte")),
                            .c = Col(r, "Couleur"),
                            .t = DateTime.SpecifyKind(CDate(r("CreatedUtc")), DateTimeKind.Utc).ToLocalTime().ToString("yyyy-MM-ddTHH:mm:ss"),
                            .cl = Not IsDBNull(r("ClasseUtc"))})
                    Next
                    rep("msgs") = msgs
                Case "msgsend"
                    Dim p As New Collection
                    p.Add(New SqlParameter("@UserId", UserEmail))
                    Dim dest As Guid
                    p.Add(New SqlParameter("@AUserGUID", SqlDbType.UniqueIdentifier) With {.Value = If(Guid.TryParse(Convert.ToString(Request.Form("a")), dest), CObj(dest), DBNull.Value)})
                    p.Add(New SqlParameter("@Texte", SqlDbType.NVarChar, 2000) With {.Value = Left(Convert.ToString(Request.Form("tx")), 2000)})
                    p.Add(New SqlParameter("@Couleur", SqlDbType.VarChar, 10) With {.Value = Convert.ToString(Request.Form("c"))})
                    Dim parent As Integer
                    p.Add(New SqlParameter("@ParentId", SqlDbType.Int) With {.Value = If(Integer.TryParse(Convert.ToString(Request.Form("p")), parent) AndAlso parent > 0, CObj(parent), DBNull.Value)})
                    Dim outId As New SqlParameter("@Id", SqlDbType.Int) With {.Direction = ParameterDirection.Output}
                    Dim outErr As New SqlParameter("@ErrorCode", SqlDbType.Int) With {.Direction = ParameterDirection.Output}
                    p.Add(outId) : p.Add(outErr)
                    ExecuteSQL("s1185SaveMessageInterne", p)
                    Dim err As Integer = If(outErr.Value Is Nothing OrElse IsDBNull(outErr.Value), -1, CInt(outErr.Value))
                    rep("ok") = (err = 0)
                    rep("err") = err
                Case "msgclasse"
                    Dim id As Integer
                    Integer.TryParse(Convert.ToString(Request.Form("id")), id)
                    Dim p As New Collection
                    p.Add(New SqlParameter("@UserId", UserEmail))
                    p.Add(New SqlParameter("@Id", id))
                    p.Add(New SqlParameter("@Classer", Convert.ToString(Request.Form("v")) <> "0"))
                    Dim outErr As New SqlParameter("@ErrorCode", SqlDbType.Int) With {.Direction = ParameterDirection.Output}
                    p.Add(outErr)
                    ExecuteSQL("s1186ClasserMessageInterne", p)
                    Dim err As Integer = If(outErr.Value Is Nothing OrElse IsDBNull(outErr.Value), -1, CInt(outErr.Value))
                    rep("ok") = (err = 0)
                    rep("err") = err
                Case Else
                    rep("ok") = False
            End Select
        Catch
            rep("ok") = False
            rep("err") = -1
        End Try
        Response.Clear()
        Response.ContentType = "application/json"
        Response.Write(js.Serialize(rep))
        Response.End()
    End Sub

    ''' <summary>Texte d'une colonne facultative (vide si absente ou NULL).</summary>
    Private Shared Function Col(r As DataRow, nom As String) As String
        If Not r.Table.Columns.Contains(nom) OrElse IsDBNull(r(nom)) Then Return ""
        Return Convert.ToString(r(nom)).Trim()
    End Function

    ''' <summary>(T575) Libellé du mode d'un règlement (T140Reglement.TypeReglement).</summary>
    Private Function ModeReglement(code As String) As String
        Select Case code.ToUpperInvariant()
            Case "VIREMENT" : Return Txt("Virement", "Transfer", "Transferencia")
            Case "CHEQUE" : Return Txt("Chèque", "Cheque", "Cheque")
            Case "CARTE" : Return Txt("Carte", "Card", "Tarjeta")
            Case "COMPTANT" : Return Txt("Comptant", "Cash", "Efectivo")
            Case Else : Return code
        End Select
    End Function

    Private Shared Function Initiales(nom As String) As String
        Dim sb As New StringBuilder()
        For Each mot As String In If(nom, "").Split(New Char() {" "c, "-"c}, StringSplitOptions.RemoveEmptyEntries)
            If mot.Length > 0 AndAlso Char.IsLetter(mot(0)) Then sb.Append(Char.ToUpperInvariant(mot(0)))
            If sb.Length = 2 Then Exit For
        Next
        If sb.Length = 0 Then sb.Append("?"c)
        Return sb.ToString()
    End Function

    Private Shared Function Slug(s As String) As String
        Dim sb As New StringBuilder()
        For Each ch As Char In If(s, "").Normalize(NormalizationForm.FormD)
            If Globalization.CharUnicodeInfo.GetUnicodeCategory(ch) = Globalization.UnicodeCategory.NonSpacingMark Then Continue For
            If Char.IsLetterOrDigit(ch) Then sb.Append(Char.ToLowerInvariant(ch)) Else sb.Append("_"c)
        Next
        Dim r As String = sb.ToString().Trim("_"c)
        Return If(r = "", "act", r)
    End Function

    Private Shared Function Contient(t As String, ParamArray mots() As String) As Boolean
        For Each m As String In mots
            If t.Contains(m) Then Return True
        Next
        Return False
    End Function

    ''' <summary>Type de priorité déduit du titre : gouv / argent / attend / signal / autre.</summary>
    Private Shared Function DeriveType(titre As String) As String
        Dim t As String = If(titre, "").ToLowerInvariant()
        If Contient(t, "tps", "tvq", "taxe", "remise", "t2", "co-17", "cotisation", "gouvern", "déclaration", "declaration", "acompte provisionnel") Then Return "gouv"
        If Contient(t, "liquidit", "seuil", "signal", "alerte", "avertir", "manque") Then Return "signal"
        If Contient(t, "relanc", "document", "question", "échange", "echange", "pièce", "piece", "manquant", "réponse", "reponse") Then Return "attend"
        If Contient(t, "paie", "facture", "paiement", "acompte", "remettre") Then Return "argent"
        Return "autre"
    End Function

    ''' <summary>Bloc déduit du titre (mêmes familles que la maquette).</summary>
    Private Shared Function DeriveBloc(titre As String) As String
        Dim t As String = If(titre, "").ToLowerInvariant()
        If Contient(t, "tps", "tvq", "taxe", "seuil") Then Return "Taxes de vente"
        If Contient(t, "paie", "relevé d'emploi", "releve d'emploi") Then Return "Paie"
        If Contient(t, "facture", "paiement", "remise", "fournisseur") Then Return "Paiements"
        If Contient(t, "t2", "co-17", "états financiers", "etats financiers", "fin d'exercice", "fin d'année", "fin d'annee") Then Return "Fin d'année"
        If Contient(t, "question", "échange", "echange", "message") Then Return "Échanges"
        If Contient(t, "liquidit", "signal", "alerte", "manque") Then Return "Signalé par 60"
        If Contient(t, "concil", "classer", "document", "pièce", "piece", "fermer", "relevé", "releve", "manquant", "dépense", "depense") Then Return "Fin de mois"
        Return "Autres"
    End Function

    Private Function Txt(fr As String, en As String, es As String) As String
        Select Case CurrentLang
            Case "en" : Return en
            Case "es" : Return es
            Case Else : Return fr
        End Select
    End Function

    ''' <summary>Nombre de dossiers de la personne (s0920) ; -1 si la lecture échoue.</summary>
    Private Function NombreDossiers() As Integer
        Try
            Dim p As New Collection
            p.Add(New SqlParameter("@UserId", UserEmail))
            Dim ds As DataSet = ExecuteSQLds("s0920ListCabinetDossiers", p)
            If ds IsNot Nothing AndAlso ds.Tables.Count > 0 Then Return ds.Tables(0).Rows.Count
        Catch
        End Try
        Return -1
    End Function

    ''' <summary>
    ''' Aucune tâche : jamais de clients fictifs pour un vrai cabinet. Sans dossier, les
    ''' premiers pas (administrateur) ; avec des dossiers, « rien à faire ».
    ''' </summary>
    Private Sub AfficherVide(role As String, echec As Boolean)
        Dim patron As Boolean = (role = "admin" OrElse role = "solo")
        Dim n As Integer = NombreDossiers()
        Dim sb As New StringBuilder()
        sb.Append("<div id=""mj""><div class=""mj-tete""><div><h1>").Append(Txt("Ma journée", "My day", "Mi día")).Append("</h1></div></div><section class=""mj-vide"">")
        If echec OrElse n < 0 Then
            sb.Append("<h2>").Append(Txt("Vos tâches n'ont pas pu être lues", "Your tasks could not be loaded", "No se pudieron cargar sus tareas")).Append("</h2><p>")
            sb.Append(Txt("Rechargez la page dans quelques instants.", "Reload the page in a moment.", "Recargue la página en unos instantes.")).Append("</p>")
        ElseIf n = 0 AndAlso patron Then
            sb.Append("<h2>").Append(Txt("Bienvenue dans votre portail", "Welcome to your portal", "Bienvenido a su portal")).Append("</h2><p>")
            sb.Append(Txt("Vos tâches apparaîtront ici dès que vous aurez des dossiers clients. Pour commencer :",
                          "Your tasks will appear here as soon as you have client files. To get started:",
                          "Sus tareas aparecerán aquí en cuanto tenga expedientes de clientes. Para empezar:")).Append("</p><ol>")
            Etape(sb, Txt("Complétez votre profil", "Complete your profile", "Complete su perfil"),
                  Txt("Coordonnées, services offerts et visibilité du cabinet.", "Contact details, services offered and firm visibility.", "Datos de contacto, servicios ofrecidos y visibilidad del despacho."),
                  "wbfCabProfil.aspx", Txt("Profil du cabinet", "Firm profile", "Perfil del despacho"))
            Etape(sb, Txt("Invitez vos employés", "Invite your staff", "Invite a sus empleados"),
                  Txt("Chacun reçoit une invitation et son rôle.", "Each person gets an invitation and a role.", "Cada uno recibe una invitación y su rol."),
                  "wbfCabTechniciens.aspx", Txt("Inviter", "Invite", "Invitar"))
            Etape(sb, Txt("Acceptez vos clients", "Accept your clients", "Acepte a sus clientes"),
                  Txt("Les demandes des entreprises arrivent dans « Clients non associés ».", "Requests from businesses arrive in &ldquo;Unassigned clients&rdquo;.", "Las solicitudes de las empresas llegan a « Clientes sin asignar »."),
                  "wbfCabDemandes.aspx", Txt("Voir les demandes", "View requests", "Ver las solicitudes"))
            Etape(sb, Txt("Inscrivez un client", "Register a client", "Inscriba a un cliente"),
                  Txt("Créez son compte, choisissez son forfait et payez son abonnement.", "Create their account, choose their plan and pay for their subscription.", "Cree su cuenta, elija su plan y pague su suscripción."),
                  "wbfCabInscrireClient.aspx", Txt("Inscrire un client", "Register a client", "Inscribir un cliente"))
            Etape(sb, Txt("Invitez un client", "Invite a client", "Invite a un cliente"),
                  Txt("Envoyez-lui une invitation : il s'inscrit et paie lui-même son abonnement.", "Send them an invitation: they sign up and pay for their own subscription.", "Envíele una invitación: se inscribe y paga su propia suscripción."),
                  "wbfCabInviterClient.aspx", Txt("Inviter un client", "Invite a client", "Invitar a un cliente"))
            sb.Append("</ol>")
        ElseIf n = 0 Then
            sb.Append("<h2>").Append(Txt("Aucun dossier pour l'instant", "No files yet", "Ningún expediente por ahora")).Append("</h2><p>")
            sb.Append(Txt("Vos tâches apparaîtront ici dès que l'administrateur du cabinet vous aura confié un dossier.",
                          "Your tasks will appear here once the firm's administrator assigns you a file.",
                          "Sus tareas aparecerán aquí cuando el administrador del despacho le asigne un expediente.")).Append("</p>")
        Else
            sb.Append("<h2>").Append(Txt("Rien à faire aujourd'hui", "Nothing to do today", "Nada que hacer hoy")).Append("</h2><p>")
            sb.Append(Txt("Aucune tâche n'est ouverte dans vos dossiers.", "No task is open in your files.", "No hay ninguna tarea abierta en sus expedientes.")).Append("</p>")
            sb.Append("<a class=""btn"" href=""wbfCabDossiers.aspx"">").Append(Txt("Tous les dossiers", "All files", "Todos los expedientes")).Append("</a>")
        End If
        sb.Append("</section><section id=""cm"" hidden></section></div>")
        litVide.Text = sb.ToString()
        litVide.Visible = True
        phJournee.Visible = False
    End Sub

    Private Shared Sub Etape(sb As StringBuilder, titre As String, texte As String, url As String, bouton As String)
        sb.Append("<li><b>").Append(titre).Append("</b><p>").Append(texte).Append("</p><a class=""btn"" href=""").Append(url).Append(""">").Append(bouton).Append("</a></li>")
    End Sub

    Private Sub Charger()
        SynchroniserFacturesRetard()
        Dim dt As DataTable = LireTaches()
        Dim aFaire As Integer = 0
        If dt IsNot Nothing Then
            For Each r As DataRow In dt.Rows
                If Convert.ToString(r("Statut")).Trim().ToLowerInvariant() <> "fait" Then aFaire += 1
            Next
        End If

        If aFaire = 0 Then
            Dim role As String = RoleCabinet()
            If role <> "" Then
                AfficherVide(role, dt Is Nothing)
                Return
            End If
            litData.Text = "null"   ' repli illustratif (script)
            Return
        End If

        ' --- Membres réels (s0922) ---
        Dim pers As New List(Of Object)()
        Dim idParGuid As New Dictionary(Of String, String)(StringComparer.OrdinalIgnoreCase)
        Dim moi As String = ""
        Dim premierGuid As String = ""
        Dim estPatron As Boolean = (RoleCabinet() = "admin" OrElse RoleCabinet() = "solo")
        Try
            Dim p As New Collection
            p.Add(New SqlParameter("@UserId", UserEmail))
            Dim ds As DataSet = ExecuteSQLds("s0922ListCabinetMembres", p)
            If ds IsNot Nothing AndAlso ds.Tables.Count > 0 Then
                For Each r As DataRow In ds.Tables(0).Rows
                    Dim g As String = Convert.ToString(r("UserGUID")).ToLowerInvariant()
                    Dim fn As String = Convert.ToString(r("FirstName")).Trim()
                    Dim ln As String = Convert.ToString(r("LastName")).Trim()
                    Dim nom As String = (fn & " " & ln).Trim()
                    If nom = "" Then nom = Convert.ToString(r("Email")).Split("@"c)(0)
                    Dim estMoi As Boolean = Convert.ToBoolean(r("IsMe"))
                    If estMoi Then moi = g
                    If premierGuid = "" Then premierGuid = g
                    pers.Add(New With {.id = g, .nom = nom, .role = "", .patron = (estMoi AndAlso estPatron), .cap = 8})
                    idParGuid(g) = g
                Next
            End If
        Catch
        End Try
        If moi = "" Then moi = premierGuid

        ' --- Tâches → actions + instances ---
        Dim actions As New Dictionary(Of String, Object)()
        Dim clients As New List(Of Object)()
        Dim idxDossier As New Dictionary(Of String, Integer)(StringComparer.OrdinalIgnoreCase)
        Dim tx As New List(Of Object)()
        Dim besoinNone As Boolean = False

        For Each r As DataRow In dt.Rows
            If Convert.ToString(r("Statut")).Trim().ToLowerInvariant() = "fait" Then Continue For
            Dim titre As String = Convert.ToString(r("Titre")).Trim()
            If titre = "" Then titre = Txt("Tâche", "Task", "Tarea")
            Dim cle As String = Slug(titre)
            ' Factures en retard : encaissements (clients, ordre 0) d'abord, décaissements (fournisseurs, ordre 2) ensuite
            Dim source As String = If(r.Table.Columns.Contains("Source") AndAlso Not IsDBNull(r("Source")), Convert.ToString(r("Source")), "")
            If Not actions.ContainsKey(cle) Then
                actions(cle) = New With {
                    .ordre = If(source = "FACT_RETARD", 0, If(source = "FACT_FOURN_RETARD", 2, 1)),
                    .t = titre, .bloc = DeriveBloc(titre), .type = DeriveType(titre),
                    .verbe = "Faire", .s60 = 0, .lot = 1,
                    .pq = "", .droit = "", .auto = "", .et = New Object() {}, .pcs = New String() {}, .dit = "", .prep = New Object() {}}
            End If

            Dim dossier As String = Convert.ToString(r("DossierNom")).Trim()
            If dossier = "" Then dossier = Txt("Dossier", "File", "Expediente")
            ' (T484) Une facture en retard reste rattachée à son dossier (le client du cabinet) :
            ' l'écran la regroupe par client et montre numéro, tiers, montant et dates (.f).
            Dim fac As Object = Nothing
            If (source = "FACT_RETARD" OrElse source = "FACT_FOURN_RETARD") AndAlso r.Table.Columns.Contains("FacNumero") AndAlso Not IsDBNull(r("FacNumero")) Then
                fac = New With {
                    .n = Convert.ToString(r("FacNumero")),
                    .tiers = If(IsDBNull(r("FacTiers")), "", Convert.ToString(r("FacTiers"))),
                    .d = If(IsDBNull(r("FacDate")), "", CDate(r("FacDate")).ToString("yyyy-MM-dd")),
                    .e = If(IsDBNull(r("FacEcheance")), "", CDate(r("FacEcheance")).ToString("yyyy-MM-dd")),
                    .m = If(IsDBNull(r("FacMontant")), 0D, Convert.ToDecimal(r("FacMontant"))),
                    .recu = If(r.Table.Columns.Contains("FacRecu") AndAlso Not IsDBNull(r("FacRecu")), Convert.ToDecimal(r("FacRecu")), 0D),
                    .courriel = Col(r, "FacCourriel"),
                    .contact = Col(r, "FacContact"),
                    .tel = Col(r, "FacTel"),
                    .rel = If(r.Table.Columns.Contains("DernierRelance") AndAlso Not IsDBNull(r("DernierRelance")), CDate(r("DernierRelance")).ToString("yyyy-MM-dd"), ""),
                    .relT = If(r.Table.Columns.Contains("DernierRelance") AndAlso Not IsDBNull(r("DernierRelance")), CDate(r("DernierRelance")).ToString("yyyy-MM-ddTHH:mm:ss"), ""),
                    .relCanal = Col(r, "DernierRelanceCanal"),
                    .stripe = Col(r, "FacStripe"),
                    .stripeLe = If(r.Table.Columns.Contains("FacStripeLe") AndAlso Not IsDBNull(r("FacStripeLe")), CDate(r("FacStripeLe")).ToString("yyyy-MM-ddTHH:mm:ss"), ""),
                    .stripeDem = (r.Table.Columns.Contains("FacStripeDemande") AndAlso Not IsDBNull(r("FacStripeDemande"))),
                    .client = (source = "FACT_RETARD"),
                    .qui = Col(r, "Responsabilite"),
                    .respNom = Col(r, "AssignedNom"),
                    .g = Convert.ToString(r("CompanyGUID")),
                    .doc = If(IsDBNull(r("DocumentId")), 0, Convert.ToInt32(r("DocumentId"))),
                    .enc = If(r.Table.Columns.Contains("FacPartyId") AndAlso Not IsDBNull(r("FacPartyId")),
                              ResolveUrl("~/wbfCabDossiers.aspx") & "?enter=" & Convert.ToString(r("CompanyGUID")) &
                              If(source = "FACT_RETARD", "&encaisser=", "&payer=") & Convert.ToInt32(r("FacPartyId")), "")}
            End If
            Dim ci As Integer
            If Not idxDossier.TryGetValue(dossier, ci) Then
                ci = clients.Count
                idxDossier(dossier) = ci
                clients.Add(New With {.i = ci, .nom = dossier, .metier = "", .p = moi})
            End If

            Dim jours As Integer = 9999   ' sans échéance (échLib : « Sans échéance »)
            If Not IsDBNull(r("Jours")) Then jours = Convert.ToInt32(r("Jours"))
            Dim resp As String = If(IsDBNull(r("AssignedUserGUID")), "", Convert.ToString(r("AssignedUserGUID")).ToLowerInvariant())
            If resp = "" OrElse Not idParGuid.ContainsKey(resp) Then
                resp = "none" : besoinNone = True
            End If
            Dim desc As String = If(IsDBNull(r("Description")), "", Convert.ToString(r("Description")).Trim())

            ' Lien « Ouvrir la facture » : entre dans le dossier (accès vérifié) puis ouvre la facture
            Dim lien As String = ""
            If (source = "FACT_RETARD" OrElse source = "FACT_FOURN_RETARD") AndAlso r.Table.Columns.Contains("DocumentId") AndAlso Not IsDBNull(r("DocumentId")) AndAlso Not IsDBNull(r("CompanyGUID")) Then
                lien = ResolveUrl("~/wbfCabDossiers.aspx") & "?enter=" & Convert.ToString(r("CompanyGUID")) &
                       "&doc=" & Convert.ToInt32(r("DocumentId")) & "&sens=" & If(source = "FACT_RETARD", "C", "F")
            ElseIf source = "TAXES" AndAlso r.Table.Columns.Contains("DocumentId") AndAlso Not IsDBNull(r("DocumentId")) AndAlso Not IsDBNull(r("CompanyGUID")) Then
                ' (T564) Déclaration de taxes à produire : DocumentId = -aaaammjj du début de période ;
                ' entre dans le dossier puis ouvre le rapport de taxes de cette période.
                lien = ResolveUrl("~/wbfCabDossiers.aspx") & "?enter=" & Convert.ToString(r("CompanyGUID")) &
                       "&taxe=" & (-Convert.ToInt32(r("DocumentId"))).ToString()
            End If
            tx.Add(New With {
                .lien = lien,
                .f = fac,
                .id = tx.Count + 1,
                .taskId = Convert.ToInt32(r("Id")),
                .c = ci, .a = cle, .j = jours, .resp = resp, .fait = False, .x = desc})
        Next
        If besoinNone Then pers.Add(New With {.id = "none", .nom = Txt("Non assigné", "Unassigned", "Sin asignar"), .role = "", .patron = False, .cap = 8})

        Dim today As Date = Date.Today
        Dim payload As New Dictionary(Of String, Object) From {
            {"reel", True},
            {"auj", New Integer() {today.Year, today.Month - 1, today.Day}},
            {"me", moi},
            {"patron", estPatron},
            {"pers", pers},
            {"cli", clients},
            {"a", actions},
            {"t", tx},
            {"n60", CompterJournalAuj(True)},
            {"nEq", CompterJournalAuj(False)},
            {"act", LireActivites()},
            {"a60", Lire60()},
            {"demandes", CompterDemandes()}
        }
        litData.Text = New JavaScriptSerializer() With {.MaxJsonLength = 16 * 1024 * 1024}.Serialize(payload)
    End Sub

    ''' <summary>
    ''' (T482) Tâche « Factures clients en retard » de chaque dossier du périmètre,
    ''' créée, mise à jour ou fermée par s1109 avant la lecture des tâches.
    ''' Un échec n'empêche jamais d'afficher la journée.
    ''' </summary>
    Private Sub SynchroniserFacturesRetard()
        Try
            Dim p As New Collection
            p.Add(New SqlParameter("@UserId", UserEmail))
            ExecuteSQL("s1109SyncTachesFacturesRetard", p)
        Catch
        End Try
    End Sub

    ''' <summary>Toutes les tâches du périmètre (s0956), ou Nothing.</summary>
    Private Function LireTaches() As DataTable
        Try
            Dim p As New Collection
            p.Add(New SqlParameter("@UserId", UserEmail))
            Dim ds As DataSet = ExecuteSQLds("s0956GetJourneeTaches", p)
            If ds IsNot Nothing AndAlso ds.Tables.Count > 0 Then Return AvecFacturesOuvertes(ds.Tables(0))
        Catch
        End Try
        Return Nothing
    End Function

    ''' <summary>
    ''' (T565) Encaissements / décaissements : les tâches « facture en retard » sont remplacées
    ''' par toutes les factures ouvertes des dossiers (échéance dans les 12 mois ou en retard,
    ''' s1183), avec la responsabilité « Qui fait quoi » du dossier.
    ''' </summary>
    Private Function AvecFacturesOuvertes(dt As DataTable) As DataTable
        Try
            Dim p As New Collection
            p.Add(New SqlParameter("@UserId", UserEmail))
            Dim ds As DataSet = ExecuteSQLds("s1183ListJourneeFactures", p)
            If ds Is Nothing OrElse ds.Tables.Count = 0 Then Return dt
            If dt.Columns.Contains("Source") Then
                For i As Integer = dt.Rows.Count - 1 To 0 Step -1
                    Dim s As String = If(IsDBNull(dt.Rows(i)("Source")), "", Convert.ToString(dt.Rows(i)("Source")))
                    If s = "FACT_RETARD" OrElse s = "FACT_FOURN_RETARD" Then dt.Rows.RemoveAt(i)
                Next
            End If
            dt.Merge(ds.Tables(0), False, MissingSchemaAction.Add)
        Catch
        End Try
        Return dt
    End Function

    ''' <summary>Nombre d'entrées de journal du cabinet datées d'aujourd'hui : celles de 60 (sans auteur) ou de l'équipe.</summary>
    Private Function CompterJournalAuj(par60 As Boolean) As Integer
        Try
            Dim p As New Collection
            p.Add(New SqlParameter("@UserId", UserEmail))
            Dim ds As DataSet = ExecuteSQLds("s0961GetCabinetJournal", p)
            If ds IsNot Nothing AndAlso ds.Tables.Count > 0 Then
                Dim n As Integer = 0
                For Each r As DataRow In ds.Tables(0).Rows
                    If Not IsDBNull(r("Utc")) AndAlso Convert.ToDateTime(r("Utc")).ToLocalTime().Date = Date.Today AndAlso (Convert.ToString(r("ParNom")).Trim() = "") = par60 Then n += 1
                Next
                Return n
            End If
        Catch
        End Try
        Return 0
    End Function

    ''' <summary>
    ''' (T568) « Activités de 60 » : les entrées du journal des dossiers faites par 60
    ''' (sans auteur) dans le périmètre du membre, des 12 derniers mois (s1191).
    ''' Chaque élément : id, t (heure locale), ty (famille), tx, cli, resp.
    ''' </summary>
    Private Function Lire60() As List(Of Object)
        Dim l As New List(Of Object)()
        Try
            Dim p As New Collection
            p.Add(New SqlParameter("@UserId", UserEmail))
            Dim ds As DataSet = ExecuteSQLds("s1191ListJournee60", p)
            If ds Is Nothing OrElse ds.Tables.Count = 0 Then Return l
            For Each r As DataRow In ds.Tables(0).Rows
                If IsDBNull(r("Utc")) Then Continue For
                l.Add(New With {
                    .id = CInt(r("Id")),
                    .t = DateTime.SpecifyKind(CDate(r("Utc")), DateTimeKind.Utc).ToLocalTime().ToString("yyyy-MM-ddTHH:mm:ss"),
                    .ty = Col(r, "Type"),
                    .tx = Col(r, "Texte"),
                    .cli = Col(r, "ClientNom"),
                    .resp = Col(r, "RespNom")
                })
            Next
        Catch
        End Try
        Return l
    End Function

    ''' <summary>
    ''' (T567) « Activités entre le comptable et son client » : les activités du périmètre
    ''' (hors factures), ouvertes ou terminées depuis 30 jours, avec leurs échanges (s1187).
    ''' Renvoie { l = activités, dos = dossiers du périmètre } ou Nothing.
    ''' </summary>
    Private Function LireActivites() As Dictionary(Of String, Object)
        Try
            Dim p As New Collection
            p.Add(New SqlParameter("@UserId", UserEmail))
            Dim ds As DataSet = ExecuteSQLds("s1187ListJourneeActivites", p)
            If ds Is Nothing OrElse ds.Tables.Count < 3 Then Return Nothing
            Dim echs As New Dictionary(Of Integer, List(Of Object))()
            For Each r As DataRow In ds.Tables(1).Rows
                Dim tid As Integer = Convert.ToInt32(r("TacheId"))
                If Not echs.ContainsKey(tid) Then echs(tid) = New List(Of Object)()
                echs(tid).Add(New With {
                    .id = Convert.ToInt32(r("Id")),
                    .t = DateTime.SpecifyKind(CDate(r("Utc")), DateTimeKind.Utc).ToLocalTime().ToString("yyyy-MM-ddTHH:mm:ss"),
                    .cli = (Col(r, "Expediteur") = "client"),
                    .tx = Convert.ToString(r("Texte")),
                    .c = Col(r, "Couleur"),
                    .par = Col(r, "ParNom")})
            Next
            Dim l As New List(Of Object)()
            For Each r As DataRow In ds.Tables(0).Rows
                Dim id As Integer = Convert.ToInt32(r("Id"))
                Dim titre As String = Col(r, "Titre")
                Dim source As String = Col(r, "Source")
                Dim lien As String = ""
                If source = "TAXES" AndAlso Not IsDBNull(r("DocumentId")) Then
                    lien = ResolveUrl("~/wbfCabDossiers.aspx") & "?enter=" & Col(r, "CompanyGUID") & "&taxe=" & (-Convert.ToInt32(r("DocumentId"))).ToString()
                End If
                l.Add(New With {
                    .id = id, .titre = titre, .desc = Col(r, "Description"),
                    .g = Col(r, "CompanyGUID").ToLowerInvariant(), .cli = Col(r, "DossierNom"),
                    .resp = Col(r, "AssignedUserGUID").ToLowerInvariant(), .respNom = Col(r, "AssignedNom"),
                    .ech = If(IsDBNull(r("Echeance")), "", CDate(r("Echeance")).ToString("yyyy-MM-dd")),
                    .j = If(IsDBNull(r("Jours")), 9999, Convert.ToInt32(r("Jours"))),
                    .st = Col(r, "Statut"), .att = Col(r, "Attente"), .qui = Col(r, "Responsabilite"),
                    .hf = Not IsDBNull(r("HorsForfait")) AndAlso Convert.ToBoolean(r("HorsForfait")),
                    .clientNom = Col(r, "ClientNom"),
                    .fait = (Col(r, "Statut") = "fait"),
                    .bloc = DeriveBloc(titre),
                    .lien = lien,
                    .e = If(echs.ContainsKey(id), echs(id), New List(Of Object)())})
            Next
            Dim dos As New List(Of Object)()
            For Each r As DataRow In ds.Tables(2).Rows
                dos.Add(New With {.g = Col(r, "CompanyGUID").ToLowerInvariant(), .nom = Col(r, "Nom")})
            Next
            Return New Dictionary(Of String, Object) From {{"l", l}, {"dos", dos}}
        Catch
            Return Nothing
        End Try
    End Function

    ''' <summary>
    ''' (T567) Actions de la boîte Activités (POST léger, réponse JSON) :
    ''' actlist = relire ; actadd = « + Activité » (s1188) ; actmsg = écrire au client
    ''' au sujet d'une activité (s1189, + courriel de notification) ; actetat = statut
    ''' d'attente / responsabilité (s1190). Terminer / rouvrir : op=done / undo (s0944).
    ''' </summary>
    Private Sub TraiterActivites(op As String)
        Dim rep As New Dictionary(Of String, Object)()
        Try
            Select Case op
                Case "actlist"
                    Dim d As Dictionary(Of String, Object) = LireActivites()
                    rep("ok") = d IsNot Nothing
                    If d IsNot Nothing Then rep("act") = d
                Case "actadd"
                    Dim p As New Collection
                    p.Add(New SqlParameter("@UserId", UserEmail))
                    Dim g As Guid
                    If Not Guid.TryParse(Convert.ToString(Request.Form("g")), g) Then Throw New ArgumentException("g")
                    p.Add(New SqlParameter("@CompanyGUID", g))
                    p.Add(New SqlParameter("@Titre", SqlDbType.NVarChar, 200) With {.Value = Left(Convert.ToString(Request.Form("titre")), 200)})
                    Dim desc As String = If(Request.Form("desc"), "").Trim()
                    p.Add(New SqlParameter("@Description", SqlDbType.NVarChar, -1) With {.Value = If(desc = "", CObj(DBNull.Value), desc)})
                    Dim resp As Guid
                    p.Add(New SqlParameter("@AssignedUserGUID", SqlDbType.UniqueIdentifier) With {.Value = If(Guid.TryParse(Convert.ToString(Request.Form("resp")), resp), CObj(resp), DBNull.Value)})
                    Dim ech As Date
                    p.Add(New SqlParameter("@Echeance", SqlDbType.Date) With {.Value = If(Date.TryParseExact(Convert.ToString(Request.Form("ech")), "yyyy-MM-dd", Globalization.CultureInfo.InvariantCulture, Globalization.DateTimeStyles.None, ech), CObj(ech), DBNull.Value)})
                    p.Add(New SqlParameter("@Responsabilite", SqlDbType.VarChar, 10) With {.Value = Convert.ToString(Request.Form("qui"))})
                    Dim att As String = Convert.ToString(Request.Form("att"))
                    p.Add(New SqlParameter("@Attente", SqlDbType.VarChar, 20) With {.Value = If(att = "", CObj(DBNull.Value), att)})
                    p.Add(New SqlParameter("@HorsForfait", Convert.ToString(Request.Form("hf")) = "1"))
                    Dim outId As New SqlParameter("@NewId", SqlDbType.Int) With {.Direction = ParameterDirection.Output}
                    Dim outErr As New SqlParameter("@ErrorCode", SqlDbType.Int) With {.Direction = ParameterDirection.Output}
                    p.Add(outId) : p.Add(outErr)
                    ExecuteSQL("s1188SaveJourneeActivite", p)
                    rep("ok") = Not (outErr.Value Is Nothing OrElse IsDBNull(outErr.Value)) AndAlso CInt(outErr.Value) = 0
                Case "actmsg"
                    Dim id As Integer
                    Integer.TryParse(Convert.ToString(Request.Form("id")), id)
                    Dim p As New Collection
                    p.Add(New SqlParameter("@UserId", UserEmail))
                    p.Add(New SqlParameter("@TacheId", id))
                    p.Add(New SqlParameter("@Texte", SqlDbType.NVarChar, 2000) With {.Value = Left(Convert.ToString(Request.Form("tx")), 2000)})
                    Dim c As String = Convert.ToString(Request.Form("c"))
                    p.Add(New SqlParameter("@Couleur", SqlDbType.VarChar, 10) With {.Value = If(c = "", CObj(DBNull.Value), c)})
                    Dim outMail As New SqlParameter("@ClientEmail", SqlDbType.NVarChar, 200) With {.Direction = ParameterDirection.Output}
                    Dim outErr As New SqlParameter("@ErrorCode", SqlDbType.Int) With {.Direction = ParameterDirection.Output}
                    p.Add(outMail) : p.Add(outErr)
                    ExecuteSQL("s1189AddActiviteEchange", p)
                    Dim ok As Boolean = Not (outErr.Value Is Nothing OrElse IsDBNull(outErr.Value)) AndAlso CInt(outErr.Value) = 0
                    rep("ok") = ok
                    ' Notification courriel au client (best-effort), comme la fiche client.
                    If ok Then
                        Try
                            Dim email As String = If(outMail.Value Is Nothing OrElse IsDBNull(outMail.Value), "", Convert.ToString(outMail.Value))
                            If email <> "" Then
                                Dim sujet As String = Txt("Votre comptable vous a écrit", "Your accountant wrote to you", "Su contador le ha escrito")
                                Dim corps As String = Txt("Vous avez un nouveau message de votre cabinet comptable dans 60Sec-AI. Connectez-vous pour le lire et répondre.",
                                                          "You have a new message from your accounting firm in 60Sec-AI. Sign in to read and reply.",
                                                          "Tiene un nuevo mensaje de su despacho contable en 60Sec-AI. Inicie sesión para leer y responder.")
                                Dim pm As New Collection
                                pm.Add(New SqlParameter("@To", email))
                                pm.Add(New SqlParameter("@Subject", sujet))
                                pm.Add(New SqlParameter("@HTMLBody", "<p>" & Server.HtmlEncode(corps) & "</p>"))
                                pm.Add(New SqlParameter("@TextBody", corps))
                                ExecuteSQLMail("s0610InsertOutboundMail", pm)
                            End If
                        Catch
                        End Try
                    End If
                Case "actetat"
                    Dim id As Integer
                    Integer.TryParse(Convert.ToString(Request.Form("id")), id)
                    Dim p As New Collection
                    p.Add(New SqlParameter("@UserId", UserEmail))
                    p.Add(New SqlParameter("@Id", id))
                    Dim att As String = Convert.ToString(Request.Form("att"))
                    p.Add(New SqlParameter("@Attente", SqlDbType.VarChar, 20) With {.Value = If(att = "", CObj(DBNull.Value), att)})
                    Dim qui As String = Convert.ToString(Request.Form("qui"))
                    p.Add(New SqlParameter("@Responsabilite", SqlDbType.VarChar, 10) With {.Value = If(qui = "", CObj(DBNull.Value), qui)})
                    Dim outErr As New SqlParameter("@ErrorCode", SqlDbType.Int) With {.Direction = ParameterDirection.Output}
                    p.Add(outErr)
                    ExecuteSQL("s1190SetActiviteEtat", p)
                    rep("ok") = Not (outErr.Value Is Nothing OrElse IsDBNull(outErr.Value)) AndAlso CInt(outErr.Value) = 0
                Case "actrecus"
                    ' (T575) Les encaissements reçus pour une facture d'un dossier (s1196, lecture seule).
                    Dim g As Guid, doc As Integer
                    If Not Guid.TryParse(Convert.ToString(Request.Form("g")), g) OrElse Not Integer.TryParse(Convert.ToString(Request.Form("doc")), doc) Then Throw New ArgumentException("g/doc")
                    Dim p As New Collection
                    p.Add(New SqlParameter("@UserId", UserEmail))
                    p.Add(New SqlParameter("@CompanyGUID", g))
                    p.Add(New SqlParameter("@DocumentId", doc))
                    Dim ds As DataSet = ExecuteSQLds("s1196ListFactureEncaissements", p)
                    Dim l As New List(Of Object)()
                    If ds IsNot Nothing AndAlso ds.Tables.Count > 0 Then
                        For Each r As DataRow In ds.Tables(0).Rows
                            l.Add(New With {
                                .d = If(IsDBNull(r("DateReglement")), "", CDate(r("DateReglement")).ToString("yyyy-MM-dd")),
                                .ty = ModeReglement(Col(r, "TypeReglement")),
                                .ref = Col(r, "Reference"),
                                .m = If(IsDBNull(r("MontantImpute")), 0D, Convert.ToDecimal(r("MontantImpute"))),
                                .mt = If(IsDBNull(r("MontantReglement")), 0D, Convert.ToDecimal(r("MontantReglement")))})
                        Next
                    End If
                    rep("ok") = True
                    rep("l") = l
                Case Else
                    rep("ok") = False
            End Select
        Catch
            rep("ok") = False
        End Try
        Response.Clear()
        Response.ContentType = "application/json"
        Response.Write(New JavaScriptSerializer() With {.MaxJsonLength = 16 * 1024 * 1024}.Serialize(rep))
        Response.End()
    End Sub

    ''' <summary>Nombre de demandes de clients en attente (s0939), pour la tuile.</summary>
    Private Function CompterDemandes() As Integer
        Try
            Dim p As New Collection
            p.Add(New SqlParameter("@UserId", UserEmail))
            Dim ds As DataSet = ExecuteSQLds("s0939ListDemandesCabinet", p)
            If ds IsNot Nothing AndAlso ds.Tables.Count > 0 Then Return ds.Tables(0).Rows.Count
        Catch
        End Try
        Return 0
    End Function

End Class
