Imports System.Data
Imports System.Data.SqlClient
Imports System.Text
Imports System.Web.Script.Serialization

''' <summary>
''' « Activités de l'Avatar 60 » du Portail comptable : le journal de ce qui a été
''' fait pour les clients du cabinet, selon les droits convenus. Calqué sur la
''' maquette d'Yves (tuiles, filtres, liste groupée par jour, fenêtre de détail).
'''
''' Source réelle : le **journal des dossiers** du périmètre du cabinet
''' (T340DossierJournal, proc s0961GetCabinetJournal), rassemblé pour tous les
''' dossiers. Chaque ligne de journal devient une activité (dossier, horodatage,
''' texte, auteur). Les familles / résultats sont déduits du type d'entrée.
'''
''' Si le journal est vide, un membre d'un cabinet voit un encadré vide ; le repli
''' illustratif ne reste que pour un comptable sans cabinet. Tout le rendu + l'interactivité vivent côté client à partir du
''' JSON injecté. Réservé aux comptables (IsAccountant).
''' </summary>
Public Class wbfCabAvatar60
    Inherits clsData

    Protected WithEvents litData As System.Web.UI.WebControls.Literal
    Protected WithEvents litVide As System.Web.UI.WebControls.Literal
    Protected WithEvents litTitre As System.Web.UI.WebControls.Literal
    Protected WithEvents litLang As System.Web.UI.WebControls.Literal
    Protected WithEvents phContenu As System.Web.UI.WebControls.PlaceHolder

    Protected Sub Page_Load(sender As Object, e As EventArgs) Handles Me.Load
        If Not isAuthenticated OrElse Not IsAccountant Then
            Response.Redirect("~/Default.aspx") : Return
        End If
        EnPortailComptable = True
        DirectCast(Master, SiteMaster).FondDePage = True

        Page.Title = Txt("Activités de l'Avatar 60 — Portail comptable", "Avatar 60 activity — Accountant portal", "Actividad del Avatar 60 — Portal del contador")
        litTitre.Text = Page.Title
        litLang.Text = If(CurrentLang = "en" OrElse CurrentLang = "es", CurrentLang, "fr")
        If Not IsPostBack Then Charger()
    End Sub

    ''' <summary>Famille + résultat + libellé déduits du type d'entrée de journal.</summary>
    Private Function Mapper(typ As String, texte As String, ByRef fam As String, ByRef res As String) As String
        ' Seul le code après la flèche compte : un titre peut contenir « débloquer ».
        Dim t As String = StatutDe(texte)
        Select Case If(typ, "").Trim().ToLowerInvariant()
            Case "statut"
                fam = "livres"
                If t = "bloque" Then
                    res = "arrete"
                ElseIf t = "encours" OrElse t = "afaire" Then
                    res = "avalider"
                Else
                    res = "fait"
                End If
                Return Txt("Mise à jour d'une tâche", "Task update", "Actualización de una tarea")
            Case "echange"
                fam = "echanges" : res = "fait"
                Return Txt("Échange avec le client", "Exchange with the client", "Intercambio con el cliente")
            Case "tache"
                fam = "echanges" : res = "fait"
                Return Txt("Tâche du dossier", "File task", "Tarea del expediente")
            Case Else
                fam = "echanges" : res = "fait"
                Return Txt("Note au dossier", "Note on file", "Nota en el expediente")
        End Select
    End Function

    ''' <summary>Code de statut d'une entrée « titre » → code (s0944), sinon "".</summary>
    Private Shared Function StatutDe(texte As String) As String
        Dim i As Integer = If(texte, "").LastIndexOf("→"c)
        Return If(i < 0, "", texte.Substring(i + 1).Trim().ToLowerInvariant())
    End Function

    ''' <summary>Le texte du journal, avec le code de statut écrit en clair.</summary>
    Private Function TexteLisible(typ As String, texte As String) As String
        If Not String.Equals(If(typ, "").Trim(), "statut", StringComparison.OrdinalIgnoreCase) Then Return texte
        Dim libelle As String
        Select Case StatutDe(texte)
            Case "fait" : libelle = Txt("fait", "done", "hecho")
            Case "encours" : libelle = Txt("en cours", "in progress", "en curso")
            Case "afaire" : libelle = Txt("à faire", "to do", "por hacer")
            Case "bloque" : libelle = Txt("bloqué", "blocked", "bloqueado")
            Case Else : Return texte
        End Select
        Return texte.Substring(0, texte.LastIndexOf("→"c) + 1) & " " & libelle
    End Function

    ''' <summary>Vrai si l'utilisateur est membre actif d'un cabinet (s0919).</summary>
    Private Function EstMembreCabinet() As Boolean
        Try
            Dim p As New Collection
            p.Add(New SqlParameter("@UserId", UserEmail))
            Dim ds As DataSet = ExecuteSQLds("s0919GetUserCabinet", p)
            Return ds IsNot Nothing AndAlso ds.Tables.Count > 0 AndAlso ds.Tables(0).Rows.Count > 0
        Catch
            Return False
        End Try
    End Function

    Private Function Txt(fr As String, en As String, es As String) As String
        Select Case CurrentLang
            Case "en" : Return en
            Case "es" : Return es
            Case Else : Return fr
        End Select
    End Function

    ''' <summary>Rien à montrer : un encadré vide, jamais de clients fictifs pour un vrai cabinet.</summary>
    Private Sub AfficherVide(echec As Boolean)
        Dim titre As String = If(echec, Txt("Les activités n'ont pas pu être lues", "The activity could not be loaded", "No se pudo cargar la actividad"), Txt("Aucune activité pour l'instant", "No activity yet", "Ninguna actividad por ahora"))
        Dim texte As String = If(echec,
            Txt("Rechargez la page dans quelques instants.", "Reload the page in a moment.", "Recargue la página en unos instantes."),
            Txt("Ce que 60 fera dans les dossiers de vos clients apparaîtra ici.", "What 60 does in your clients' files will appear here.", "Lo que 60 haga en los expedientes de sus clientes aparecerá aquí."))
        litVide.Text = "<div class=""a60""><h1>" & Txt("Activités de l'Avatar 60", "Avatar 60 activity", "Actividad del Avatar 60") & "</h1><div class=""vide"" style=""margin-top:18px;max-width:980px""><b>" &
            titre & "</b><p style=""margin:8px 0 0"">" & texte & "</p></div></div>"
        litVide.Visible = True
        phContenu.Visible = False
    End Sub

    Private Sub Charger()
        Dim dt As DataTable = LireJournal()
        If dt Is Nothing OrElse dt.Rows.Count = 0 Then
            If EstMembreCabinet() Then AfficherVide(dt Is Nothing) : Return
            ' Comptable sans cabinet : le repli illustratif du script prend le relais.
            litData.Text = "null"
            Return
        End If

        Dim today As Date = Date.Today
        Dim clients As New List(Of Object)()
        Dim indexParDossier As New Dictionary(Of String, Integer)(StringComparer.OrdinalIgnoreCase)
        Dim data As New List(Of Object)()

        For Each r As DataRow In dt.Rows
            Dim dossier As String = Convert.ToString(r("DossierNom")).Trim()
            If dossier = "" Then dossier = Txt("Dossier", "File", "Expediente")
            Dim c As Integer
            If Not indexParDossier.TryGetValue(Convert.ToString(r("CompanyGUID")).Trim(), c) Then
                c = clients.Count
                indexParDossier(Convert.ToString(r("CompanyGUID")).Trim()) = c
                clients.Add(New With {.nom = dossier, .metier = "", .profil = "", .g = Convert.ToString(r("CompanyGUID")).Trim()})
            End If

            Dim utc As Date = Convert.ToDateTime(r("Utc"))
            Dim loc As Date = utc.ToLocalTime()
            Dim jours As Integer = CInt((today - loc.Date).TotalDays)
            If jours < 0 Then jours = 0
            Dim h As String = loc.ToString("HH:mm")

            Dim typ As String = Convert.ToString(r("Type"))
            Dim texte As String = Convert.ToString(r("Texte")).Trim()
            Dim par As String = Convert.ToString(r("ParNom")).Trim()
            Dim fam As String = "echanges", res As String = "fait"
            Dim act As String = Mapper(typ, texte, fam, res)
            texte = TexteLisible(typ, texte)

            Dim etapes As New List(Of String())()
            etapes.Add(New String() {h, texte})

            Dim don As New List(Of String())()
            don.Add(New String() {Txt("Dossier", "File", "Expediente"), dossier})
            don.Add(New String() {Txt("Type", "Type", "Tipo"), act})
            don.Add(New String() {Txt("Par", "By", "Por"), If(par = "", "60", par)})

            data.Add(New With {
                .j = jours,
                .h = h,
                .c = c,
                .fam = fam,
                .act = act,
                .resume = texte,
                .res = res,
                .val = If(par = "", "60", "cabinet"),
                .par = par,
                .mt = "",
                .etapes = etapes,
                .don = don,
                .pcs = New List(Of String)(),
                .regle = Txt("Entrée réelle inscrite au journal du dossier, horodatée et conservée.", "Actual entry recorded in the file log, time-stamped and kept.", "Entrada real inscrita en el diario del expediente, con fecha y hora, y conservada.")})
        Next

        Dim payload As New Dictionary(Of String, Object) From {
            {"reel", True},
            {"auj", New Integer() {today.Year, today.Month - 1, today.Day}},
            {"clients", clients},
            {"data", data}}
        litData.Text = New JavaScriptSerializer() With {.MaxJsonLength = 8 * 1024 * 1024}.Serialize(payload)
    End Sub

    ''' <summary>Le journal de tout le périmètre du cabinet (s0961), ou Nothing.</summary>
    Private Function LireJournal() As DataTable
        Try
            Dim p As New Collection
            p.Add(New SqlParameter("@UserId", UserEmail))
            Dim ds As DataSet = ExecuteSQLds("s0961GetCabinetJournal", p)
            If ds IsNot Nothing AndAlso ds.Tables.Count > 0 Then Return ds.Tables(0)
        Catch
        End Try
        Return Nothing
    End Function

End Class
