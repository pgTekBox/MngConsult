Imports System.Globalization
Imports System.Web.Script.Serialization

''' <summary>
''' Importation 2 — nouvelle page de reprise d'une comptabilité tenue ailleurs,
''' en étapes (maquette « Importation des données » du 16 nov. 2026). La page
''' d'origine, ImportationsAncienne.aspx (ex-Importations.aspx), reste intacte.
'''
''' Étape 1 : choisir le logiciel comptable source.
''' Étape 2 : relier la source — connexion Apideck (Vault) en lecture seule pour
'''           les logiciels en ligne, ou exports CSV à préparer ; date de début de la comptabilité
'''           et fréquence des taxes. QuickBooks Desktop (Web Connector) et Odoo
'''           (clé d'API) n'ont pas encore de connecteur : la page le dit.
''' Les choix sont gardés en session, par compagnie, en attendant les étapes
''' suivantes (plan comptable, balance, tiers et catalogue, factures et taxes,
''' contrôle).
'''
''' Rendu côté client : les données et les libellés (fr/en/es) sont injectés en
''' JSON ; les actions passent par un POST léger op=… qui répond en JSON.
''' </summary>
Public Class ImportationDonnees
    Inherits clsData

    Protected WithEvents litData As System.Web.UI.WebControls.Literal
    Protected WithEvents litLabels As System.Web.UI.WebControls.Literal

    ' Logiciels acceptés (clés de la maquette) et leur façon de se relier
    Private Shared ReadOnly Logiciels As String() = {"qbo", "qbd", "xero", "sagebca", "fresh", "wave", "zoho", "odoo", "sage50", "acomba", "autre"}
    Private Shared ReadOnly ParFichierSeulement As String() = {"sage50", "acomba", "autre"}
    Private Shared ReadOnly Frequences As String() = {"trimestre", "mois", "annee"}

    ''' <summary>Le service Apideck (Vault) de chaque logiciel lu en direct par OAuth.</summary>
    Private Shared ReadOnly ServicesApideck As New Dictionary(Of String, String) From {
        {"qbo", "quickbooks"}, {"xero", "xero"}, {"sagebca", "sage-business-cloud-accounting"},
        {"fresh", "freshbooks"}, {"wave", "wave"}, {"zoho", "zoho-books"}}

    Protected Sub Page_Load(sender As Object, e As EventArgs) Handles Me.Load
        ' L'adresse de la page est /ImportationDonnees : l'ancienne (/Importation2, /Importation2.aspx, voir RouteConfig) y redirige.
        If String.Equals(Request.HttpMethod, "GET", StringComparison.OrdinalIgnoreCase) AndAlso
           Not Request.Path.EndsWith("/ImportationDonnees", StringComparison.OrdinalIgnoreCase) Then
            Response.RedirectPermanent("~/ImportationDonnees" & Request.Url.Query, False)
            Context.ApplicationInstance.CompleteRequest()
            Return
        End If
        If Not isAuthenticated Then
            Response.Redirect("~/Default.aspx") : Return
        End If
        DirectCast(Master, SiteMaster).FondDePage = True

        If String.Equals(Request.HttpMethod, "POST", StringComparison.OrdinalIgnoreCase) Then
            Dim op As String = Convert.ToString(Request.Form("op"))
            If op <> "" Then
                Traiter(op) : Return
            End If
        End If

        litData.Text = Json(Etat())
        litLabels.Text = Json(Libelles())
    End Sub

#Region "État en session (par compagnie)"

    Private Function Cle(nom As String) As String
        Return "Imp2|" & nom & "|" & Company.ToString()
    End Function

    Private Property Logiciel As String
        Get
            Dim v As String = Convert.ToString(Session(Cle("logiciel")))
            Return If(Array.IndexOf(Logiciels, v) >= 0, v, Nothing)
        End Get
        Set(value As String)
            Session(Cle("logiciel")) = value
        End Set
    End Property

    ''' <summary>« direct » ou « fichier ».</summary>
    Private Property Mode As String
        Get
            If Logiciel IsNot Nothing AndAlso Array.IndexOf(ParFichierSeulement, Logiciel) >= 0 Then Return "fichier"
            Return If(Convert.ToString(Session(Cle("mode"))) = "fichier", "fichier", "direct")
        End Get
        Set(value As String)
            Session(Cle("mode")) = value
        End Set
    End Property

    Private Property Bascule As String
        Get
            Return Convert.ToString(Session(Cle("bascule")))
        End Get
        Set(value As String)
            Session(Cle("bascule")) = value
        End Set
    End Property

    Private Property Frequence As String
        Get
            Dim v As String = Convert.ToString(Session(Cle("freq")))
            Return If(Array.IndexOf(Frequences, v) >= 0, v, "trimestre")
        End Get
        Set(value As String)
            Session(Cle("freq")) = value
        End Set
    End Property

    ''' <summary>Étape 2 franchie : source reliée (direct) ou exports annoncés (fichier).</summary>
    Private Property Relie As Boolean
        Get
            Return Session(Cle("relie")) IsNot Nothing AndAlso CBool(Session(Cle("relie")))
        End Get
        Set(value As Boolean)
            Session(Cle("relie")) = value
        End Set
    End Property

    ''' <summary>Étape 2 franchie avec les données déjà en préparation, sans relier la source.</summary>
    Private Property ViaPreparation As Boolean
        Get
            Return Session(Cle("viaPrep")) IsNot Nothing AndAlso CBool(Session(Cle("viaPrep")))
        End Get
        Set(value As Boolean)
            Session(Cle("viaPrep")) = value
        End Set
    End Property

    ''' <summary>
    ''' (T577) Case « Prendre la date de début d'exercice de QuickBooks » cochée : la
    ''' date est le 1er du mois de début d'exercice de la source. Quand la source n'a
    ''' pas encore été lue, elle l'est au début de l'extraction.
    ''' </summary>
    Private Property ExerciceSource As Boolean
        Get
            Return Session(Cle("exoSource")) IsNot Nothing AndAlso CBool(Session(Cle("exoSource")))
        End Get
        Set(value As Boolean)
            Session(Cle("exoSource")) = value
        End Set
    End Property

    Private Sub ToutOublier()
        For Each n As String In {"logiciel", "mode", "bascule", "freq", "relie", "viaPrep", "exoSource"}
            Session.Remove(Cle(n))
        Next
    End Sub

    Private Function Etat() As Object
        Return New With {.logiciel = Logiciel, .mode = Mode, .bascule = Bascule, .freq = Frequence, .relie = Relie,
                         .viaPrep = ViaPreparation, .prep = Preparation(),
                         .reinit = Reinitialisable(), .compagnie = CompanyName, .debutLivres = DebutLivres(), .dateProposee = DateProposee(),
                         .exercice = DebutExercice(), .exerciceProposee = DebutExerciceProposee(),
                         .exerciceSource = DebutExerciceSource(), .exoSource = ExerciceSource}
    End Function

    ''' <summary>
    ''' (T577) Le début d'exercice de la source : le 1er de son mois de début
    ''' d'exercice (fiche de la société, s1030), le dernier passé. "" tant que la
    ''' fiche de la société n'a pas été lue.
    ''' </summary>
    Private Function DebutExerciceSource() As String
        Try
            Dim v As DataRow = Rang0(Table(Lire("s1030VerifierDateBascule", New SqlClient.SqlParameter("@Date", Date.Today)), 0))
            If v Is Nothing OrElse IsDBNull(v("DebutLivres")) OrElse IsDBNull(v("MoisExercice")) Then Return ""
            Dim m As Integer = Convert.ToInt32(v("MoisExercice"))
            If m < 1 OrElse m > 12 Then Return ""
            Dim d As New Date(Date.Today.Year, m, 1)
            If d > Date.Today Then d = d.AddYears(-1)
            Return d.ToString("yyyy-MM-dd")
        Catch
            Return ""
        End Try
    End Function

    ''' <summary>(T577) Mémorise la date de début de l'exercice (T407) et l'inscrit dans les paramètres (FISCAL_YEAR_START / FISCAL_YEAR_END).</summary>
    Private Sub EnregistrerDebutExercice(d As Date)
        Try
            Lire("s1034SaveDebutExercice", New SqlClient.SqlParameter("@DebutExercice", d), New SqlClient.SqlParameter("@UserId", UserId))
        Catch
        End Try
    End Sub

    ''' <summary>
    ''' Le début des livres chez la source (dernière fiche en préparation, s1030) :
    ''' c'est la date de début de la comptabilité proposée à l'étape 2. "" si inconnu.
    ''' </summary>
    ''' <summary>
    ''' La date de début de la comptabilité PROPOSÉE (s1030) : la clôture des livres de
    ''' la source + 1 jour, sinon le début de l'exercice en cours, jamais avant le
    ''' début des livres. "" si la source n'a pas encore été lue.
    ''' </summary>
    Private Function DateProposee() As String
        Try
            Dim v As DataRow = Rang0(Table(Lire("s1030VerifierDateBascule", New SqlClient.SqlParameter("@Date", Date.Today)), 0))
            If v Is Nothing OrElse IsDBNull(v("DateProposee")) OrElse IsDBNull(v("DebutLivres")) Then Return ""
            Return Convert.ToDateTime(v("DateProposee")).ToString("yyyy-MM-dd")
        Catch
            Return ""
        End Try
    End Function
    ''' <summary>
    ''' La date d'arrêt du moteur (balance, grand livre, taxes, rapprochement…) :
    ''' la VEILLE de la date de début de la comptabilité. Les soldes d'ouverture sont
    ''' ceux de la fin de la veille ; les opérations du premier jour arrivent comme
    ''' opérations, pas dans la balance (sinon elles compteraient deux fois).
    ''' </summary>
    Private Shared Function Veille(dateDebut As String) As Date?
        Dim d As Date? = ApideckExtraction.LireDate(dateDebut)
        If Not d.HasValue Then Return Nothing
        Return d.Value.AddDays(-1)
    End Function

    ''' <summary>La date de début de l'exercice mémorisée pour la compagnie (T411) ; "" si jamais saisie.</summary>
    Private Function DebutExercice() As String
        Try
            Dim r As DataRow = Rang0(Table(Lire("s1033GetDebutExercice"), 0))
            If r Is Nothing OrElse IsDBNull(r("DebutExercice")) Then Return ""
            Return Convert.ToDateTime(r("DebutExercice")).ToString("yyyy-MM-dd")
        Catch
            Return ""
        End Try
    End Function

    ''' <summary>
    ''' Ce qu'on propose dans le champ quand rien n'est mémorisé : le 1er du mois de
    ''' début d'exercice lu dans QuickBooks (le dernier passé). QuickBooks n'a pas de
    ''' jour : la personne corrige au besoin.
    ''' </summary>
    Private Function DebutExerciceProposee() As String
        Dim memo As String = DebutExercice()
        If memo <> "" Then Return memo
        Try
            Dim v As DataRow = Rang0(Table(Lire("s1030VerifierDateBascule", New SqlClient.SqlParameter("@Date", Date.Today)), 0))
            If v Is Nothing OrElse IsDBNull(v("MoisExercice")) Then Return ""
            Dim m As Integer = Convert.ToInt32(v("MoisExercice"))
            If m < 1 OrElse m > 12 Then Return ""
            Dim d As New Date(Date.Today.Year, m, 1)
            If d > Date.Today Then d = d.AddYears(-1)
            Return d.ToString("yyyy-MM-dd")
        Catch
            Return ""
        End Try
    End Function

    Private Function DebutLivres() As String
        Try
            Dim v As DataRow = Rang0(Table(Lire("s1030VerifierDateBascule", New SqlClient.SqlParameter("@Date", Date.Today)), 0))
            If v Is Nothing OrElse IsDBNull(v("DebutLivres")) Then Return ""
            Return Convert.ToDateTime(v("DebutLivres")).ToString("yyyy-MM-dd")
        Catch
            Return ""
        End Try
    End Function

    ''' <summary>
    ''' OUTIL DE TEST. Le bouton « Réinitialiser » n'est offert qu'aux compagnies
    ''' listées dans Web.config : &lt;add key="Importation2.Reinitialisables"
    ''' value="GUID;GUID" /&gt;. Sans la clé, personne ne le voit.
    ''' </summary>
    Private Function Reinitialisable() As Boolean
        Dim liste As String = If(System.Configuration.ConfigurationManager.AppSettings("Importation2.Reinitialisables"), "")
        For Each g As String In liste.Split({";"c, ","c}, StringSplitOptions.RemoveEmptyEntries)
            Dim guid As Guid
            If System.Guid.TryParse(g.Trim(), guid) AndAlso guid = Company Then Return True
        Next
        Return False
    End Function

    ''' <summary>
    ''' Efface factures, écritures, tiers et produits, ramène le plan comptable au
    ''' plan par défaut et remet la préparation « à faire » (s1026, T402).
    ''' </summary>
    Private Function Reinitialiser() As Object
        If Not Reinitialisable() Then
            Return New With {.ok = False, .erreur = T("La réinitialisation n'est pas permise pour cette compagnie.", "Reset is not allowed for this company.", "El reinicio no está permitido para esta compañía.")}
        End If
        Dim p As New Collection
        p.Add(New SqlClient.SqlParameter("@CompanyGUID", Company))
        p.Add(New SqlClient.SqlParameter("@Confirmation", "REINITIALISER"))
        Dim ds As DataSet = ExecuteSQLds("s1026ReinitialiserReprise", p)
        AnnulerApprobation()
        ' Départ neuf : les propositions sûres se relieront à la prochaine arrivée au tableau.
        Session.Remove(Cle("lienSurs"))

        Dim lignes As New List(Of Object)
        Dim bilanReinit As DataTable = If(ds Is Nothing OrElse ds.Tables.Count = 0, Nothing, ds.Tables(ds.Tables.Count - 1))
        If bilanReinit IsNot Nothing Then
            For Each r As DataRow In bilanReinit.Rows
                lignes.Add(New With {.quoi = Convert.ToString(r("Quoi")), .nb = Convert.ToInt32(r("Nb"))})
            Next
        End If
        Return New With {.ok = True, .lignes = lignes, .etat = Etat()}
    End Function

    ''' <summary>Ce qu'une extraction précédente a laissé en préparation (staging.ConnecteurDonnee).</summary>
    Public Class DonneesEnPreparation
        Public Property nb As Integer
        Public Property ressources As Integer
        Public Property derniere As String
        Public Property service As String
        ''' <summary>La clé du logiciel (« qbo »…), ou Nothing si le service n'est pas reconnu.</summary>
        Public Property logiciel As String
        ''' <summary>Statut de la lecture (s1024, T512) : TERMINE, PARTIEL, ECHEC, INTERROMPUE, EN_COURS.</summary>
        Public Property lecture As String
        Public Property demandees As Integer
        Public Property echecs As Integer
        ''' <summary>Contrôle de la reprise approuvé (étape 7, s1082) : l'importation est complétée.</summary>
        Public Property approuve As Boolean
        Public Property approuvePar As String
        Public Property approuveLe As String
    End Class

    ''' <summary>Nothing quand rien n'attend. Une erreur de lecture ne bloque jamais la page.</summary>
    Private Function Preparation() As DonneesEnPreparation
        Try
            Dim p As New Collection
            p.Add(New SqlClient.SqlParameter("@CompanyGUID", Company))
            Dim ds As DataSet = ExecuteSQLds("s1024GetPreparationConnecteur", p)
            If ds.Tables.Count = 0 OrElse ds.Tables(0).Rows.Count = 0 Then Return Nothing

            Dim r As DataRow = ds.Tables(0).Rows(0)
            Dim nb As Integer = If(IsDBNull(r("NbEnregistrements")), 0, CInt(r("NbEnregistrements")))
            If nb <= 0 Then Return Nothing

            Dim service As String = If(IsDBNull(r("Service")), "", CStr(r("Service")))
            Dim cle As String = Nothing
            For Each kv As KeyValuePair(Of String, String) In ServicesApideck
                If String.Equals(kv.Value, service, StringComparison.OrdinalIgnoreCase) Then cle = kv.Key : Exit For
            Next

            Dim prep As New DonneesEnPreparation With {
                .nb = nb,
                .ressources = If(IsDBNull(r("NbRessources")), 0, CInt(r("NbRessources"))),
                .derniere = If(IsDBNull(r("Derniere")), "", CDate(r("Derniere")).ToString("yyyy-MM-dd")),
                .service = service,
                .logiciel = cle,
                .lecture = If(IsDBNull(r("LectureStatut")), "", CStr(r("LectureStatut"))),
                .demandees = If(IsDBNull(r("LectureDemandees")), 0, CInt(r("LectureDemandees"))),
                .echecs = If(IsDBNull(r("LectureEchecs")), 0, CInt(r("LectureEchecs")))}

            ' L'importation est complétée quand le contrôle de la reprise (étape 7) est approuvé.
            Try
                Dim a As DataRow = Rang0(Table(Lire("s1082GetApprobationControle"), 0))
                If a IsNot Nothing AndAlso Not IsDBNull(a("ApprouveLe")) Then
                    prep.approuve = True
                    prep.approuvePar = If(IsDBNull(a("ApprouveParNom")), "", CStr(a("ApprouveParNom")))
                    prep.approuveLe = CDate(a("ApprouveLe")).ToString("yyyy-MM-dd")
                End If
            Catch
            End Try
            Return prep
        Catch
            Return Nothing
        End Try
    End Function

#End Region

#Region "Actions (POST op=…)"

    Private Sub Traiter(op As String)
        Dim res As Object
        Try
            Select Case op
                Case "source" : res = ChoisirLogiciel(Convert.ToString(Request.Form("logiciel")).Trim().ToLowerInvariant())
                Case "mode" : res = ChoisirMode(Convert.ToString(Request.Form("mode")))
                Case "reglages" : res = Reglages()
                Case "connexion" : res = Connecter()
                Case "etatConnexion" : res = EtatConnexion()
                Case "extraire" : res = Extraire()
                Case "fichiers" : res = PasserAuxFichiers()
                Case "continuerPrep" : res = ContinuerAvecPreparation()
                Case "tableau" : res = New With {.ok = True, .tableau = Tableau()}
                Case "conserve" : res = Conserve()
                Case "creerFiches" : res = CreerFiches(Convert.ToString(Request.Form("type")))
                Case "creerTiers" : CreerFiches("Client") : res = CreerFiches("Fournisseur")
                Case "inscrireFiche" : res = New With {.ok = True, .message = String.Format(T("{0} champs de la fiche inscrits dans 60secondes.", "{0} profile fields recorded in 60secondes.", "{0} campos de la ficha registrados en 60secondes."), InscrireFicheCompagnie()), .tableau = Tableau()}
                Case "verserTaxes" : res = New With {.ok = True, .message = String.Format(T("{0} codes de taxe versés dans 60secondes.", "{0} tax codes brought into 60secondes.", "{0} códigos de impuesto traídos a 60secondes."), VerserTaxes()), .tableau = Tableau()}
                Case "creerFactures" : res = CreerFactures()
                Case "comptabiliser" : res = ComptabiliserRestes()
                Case "nonCompta" : res = ListeNonComptabilises()
                Case "corrigerExercice" : res = CorrigerExercice()
                Case "donnees" : res = DonneesCarte(Convert.ToString(Request.Form("k")))
                Case "reprendreRegl" : res = ReprendreReglements()
                Case "creerOuverture" : res = CreerOuverture()
                Case "reinitialiser" : res = Reinitialiser()
                Case "retour" : Relie = False : ViaPreparation = False : res = New With {.ok = True, .etat = Etat()}
                Case "vider" : ToutOublier() : res = New With {.ok = True}
                Case "controle" : res = Controle()
                Case "comptes" : res = ControleComptes()
                Case "rapportsQbo" : res = RapportsQbo(If(Request.Form("g"), ""))
                Case "pieceSource" : res = PieceSource(If(Request.Form("id"), ""))
                Case "tiersSource" : res = TiersSource(If(Request.Form("id"), ""))
                Case "elementSource" : res = ElementSource(If(Request.Form("k"), ""), If(Request.Form("id"), ""))
                Case "detailPlan" : res = DetailSoldePlan(If(Request.Form("g"), ""), If(Request.Form("d"), ""))
                Case "approuver" : res = ApprouverControle()
                Case "desapprouver" : AnnulerApprobation() : res = New With {.ok = True}
                Case Else : res = New With {.ok = False, .erreur = T("Action inconnue.", "Unknown action.", "Acción desconocida.")}
            End Select
        Catch ex As Exception
            res = New With {.ok = False, .erreur = T("L'action n'a pas pu être faite : ", "The action could not be done: ", "No se pudo realizar la acción: ") & ex.Message}
        End Try
        Response.Clear()
        Response.ContentType = "application/json; charset=utf-8"
        Response.Write(Json(res))
        Context.ApplicationInstance.CompleteRequest()
        Response.End()
    End Sub

    Private Function SansLogiciel() As Object
        Return New With {.ok = False, .erreur = T("Choisissez d'abord le logiciel.", "Choose the software first.", "Elija primero el software.")}
    End Function

    Private Function ChoisirLogiciel(k As String) As Object
        If Array.IndexOf(Logiciels, k) < 0 Then Return New With {.ok = False, .erreur = T("Logiciel inconnu.", "Unknown software.", "Software desconocido.")}
        ' Pour l'instant, seul QuickBooks Online s'importe (les autres cartes sont grisées).
        If k <> "qbo" Then Return New With {.ok = False, .erreur = T("Pour l'instant, seul QuickBooks Online s'importe.", "For now, only QuickBooks Online can be imported.", "Por ahora, solo se importa QuickBooks Online.")}
        Logiciel = k
        Mode = If(Array.IndexOf(ParFichierSeulement, k) >= 0, "fichier", "direct")
        Relie = False
        ViaPreparation = False
        Return New With {.ok = True, .etat = Etat()}
    End Function

    Private Function ChoisirMode(m As String) As Object
        If Logiciel Is Nothing Then Return SansLogiciel()
        ' Pour l'instant, pas d'import par fichiers : QuickBooks Online se lit en direct.
        Mode = "direct"
        Relie = False
        ViaPreparation = False
        Return New With {.ok = True, .etat = Etat()}
    End Function

    ''' <summary>
    ''' Continuer avec les données déjà en préparation, sans relier la source :
    ''' l'extraction a déjà eu lieu. La date de début de la comptabilité, si elle est saisie
    ''' (étape 2), est retenue ; sinon elle se donne plus tard.
    ''' </summary>
    Private Function ContinuerAvecPreparation() As Object
        Dim prep As DonneesEnPreparation = Preparation()
        If prep Is Nothing Then
            Return New With {.ok = False, .erreur = T("Aucune donnée n'attend en préparation.", "No data is waiting in preparation.", "No hay datos esperando en preparación.")}
        End If

        ' Étape 1 : aucune date n'est envoyée — Request.Form rend Nothing.
        If If(Request.Form("exercice"), "").Trim() <> "" OrElse If(Request.Form("exerciceQbo"), "") = "1" Then
            Dim err As String = ""
            If Not LireReglages(err) Then Return New With {.ok = False, .erreur = err}
        End If

        If prep.logiciel IsNot Nothing Then Logiciel = prep.logiciel
        If Logiciel Is Nothing Then Logiciel = "qbo"
        Mode = "direct"
        Relie = True
        ViaPreparation = True
        Return New With {.ok = True, .etat = Etat()}
    End Function

    ''' <summary>Date de début de la comptabilité (AAAA-MM-JJ, obligatoire) et fréquence des taxes.</summary>
    Private Function LireReglages(ByRef erreur As String, Optional permettreVide As Boolean = False) As Boolean
        Dim d As String = If(Request.Form("bascule"), "").Trim()
        Dim f As String = If(Request.Form("freq"), "").Trim()
        Dim dt As Date

        ' La date de début de l'exercice : QuickBooks n'en a pas (seulement un mois),
        ' on la demande et on la mémorise pour la compagnie (T411).
        Dim ex As String = If(Request.Form("exercice"), "").Trim()
        ' (T577) La case « Prendre la date de QuickBooks » : le 1er du mois de début
        ' d'exercice de la source. Pas encore lue : elle le sera à l'extraction.
        ExerciceSource = (If(Request.Form("exerciceQbo"), "") = "1")
        If ExerciceSource Then
            ex = DebutExerciceSource()
            If ex = "" Then
                Bascule = ""
                If Array.IndexOf(Frequences, f) >= 0 Then Frequence = f
                Return True
            End If
        End If
        If ex = "" Then ex = DebutExercice()
        Dim dex As Date
        If Not Date.TryParseExact(ex, "yyyy-MM-dd", CultureInfo.InvariantCulture, DateTimeStyles.None, dex) Then
            erreur = T("Indiquez la date de début de l'exercice. QuickBooks n'a pas de date de début d'exercice, seulement le premier mois : précisez le jour exact.",
                       "Enter the fiscal year start date. QuickBooks has no fiscal year start date, only the first month: give the exact day.",
                       "Indique la fecha de inicio del ejercicio. QuickBooks no tiene fecha de inicio del ejercicio, solo el primer mes: precise el día exacto.")
            Return False
        End If
        If dex < New Date(1990, 1, 1) OrElse dex > Date.Today.AddYears(1) Then
            erreur = T("La date de début de l'exercice semble incorrecte.", "The fiscal year start date looks wrong.", "La fecha de inicio del ejercicio parece incorrecta.")
            Return False
        End If
        EnregistrerDebutExercice(dex)
        ' La date de début de la comptabilité n'est plus demandée : c'est le début de
        ' l'exercice. La balance de vérification est arrêtée à la veille (Extraire).
        Bascule = dex.ToString("yyyy-MM-dd")
        If Array.IndexOf(Frequences, f) >= 0 Then Frequence = f
        Return True
    End Function

    Private Function Reglages() As Object
        Dim err As String = ""
        If Not LireReglages(err) Then Return New With {.ok = False, .erreur = err}
        Return New With {.ok = True}
    End Function

    ''' <summary>
    ''' Relier la source en direct. Logiciels en ligne : session Vault d'Apideck
    ''' (la page où l'usager entre ses identifiants chez l'éditeur ; nous ne les
    ''' voyons jamais) — même consommateur que l'écran ImportApideck : le
    ''' CompanyGUID. QuickBooks Desktop et Odoo : pas encore de connecteur.
    ''' </summary>
    Private Function Connecter() As Object
        Dim err As String = ""
        If Logiciel Is Nothing Then Return SansLogiciel()
        If Not LireReglages(err, permettreVide:=True) Then Return New With {.ok = False, .erreur = err}

        If Logiciel = "qbd" Then
            Return New With {.ok = False, .erreur = T("La liaison QuickBooks Desktop (Web Connector) n'est pas encore offerte. En attendant, choisissez « Je préfère déposer des fichiers ».",
                                                    "The QuickBooks Desktop link (Web Connector) is not available yet. In the meantime, choose ""I'd rather drop files"".",
                                                    "La conexión QuickBooks Desktop (Web Connector) aún no está disponible. Mientras tanto, elija «Prefiero depositar archivos».")}
        End If
        If Logiciel = "odoo" Then
            Return New With {.ok = False, .erreur = T("La liaison Odoo par clé d'API n'est pas encore offerte. En attendant, choisissez « Je préfère déposer des fichiers ». Votre clé n'a pas été conservée.",
                                                    "The Odoo API-key link is not available yet. In the meantime, choose ""I'd rather drop files"". Your key was not kept.",
                                                    "La conexión Odoo por clave de API aún no está disponible. Mientras tanto, elija «Prefiero depositar archivos». Su clave no se conservó.")}
        End If
        If Not ServicesApideck.ContainsKey(Logiciel) Then
            Return New With {.ok = False, .erreur = T("Ce logiciel se reprend par fichiers.", "This software is migrated by files.", "Este software se migra por archivos.")}
        End If
        If Not clsApideck.IsConfigured() Then
            Return New With {.ok = False, .erreur = T("La connexion en direct n'est pas configurée sur ce serveur. Choisissez « Je préfère déposer des fichiers ».",
                                                    "Live connection is not configured on this server. Choose ""I'd rather drop files"".",
                                                    "La conexión en directo no está configurada en este servidor. Elija «Prefiero depositar archivos».")}
        End If

        Dim api As New clsApideck(Company.ToString())
        Dim url As String
        Try
            ' Chaque import repart du début : on délie la source reliée la fois
            ' précédente, pour que la connexion redemande le dossier à lire
            ' (changer de dossier QuickBooks sans passer par Apideck).
            If api.IsConnected(ServicesApideck(Logiciel)) Then api.DeleteConnection(ServicesApideck(Logiciel))
            Relie = False
            ' Droit à la connexion de l'éditeur, sans les écrans de Vault ; à
            ' défaut, la session Vault habituelle.
            Dim retour As String = Request.Url.GetLeftPart(UriPartial.Authority) & ResolveUrl("~/ApideckRetour.html")
            url = api.AuthorizeUrl(ServicesApideck(Logiciel), retour)
            If String.IsNullOrEmpty(url) Then url = api.CreateVaultSession(CompanyName)
        Catch ex As ApideckHttpException When ex.CodeHttp = 402 OrElse ex.CodeHttp = 401 OrElse ex.CodeHttp = 403
            ' Forfait Apideck expiré ou clé refusée : un message pour l'entrepreneur, pas le texte technique
            Return New With {.ok = False, .erreur = T("La connexion en direct est momentanément indisponible (abonnement du service de connexion à renouveler). Choisissez « Je préfère déposer des fichiers » pour continuer.",
                                                    "Live connection is temporarily unavailable (the connection service subscription must be renewed). Choose ""I'd rather drop files"" to continue.",
                                                    "La conexión en directo no está disponible por el momento (la suscripción del servicio de conexión debe renovarse). Elija «Prefiero depositar archivos» para continuar."),
                          .code = ex.CodeHttp}
        End Try
        If String.IsNullOrEmpty(url) Then
            Return New With {.ok = False, .erreur = T("Apideck n'a pas rendu d'adresse de connexion.", "Apideck returned no connection address.", "Apideck no devolvió una dirección de conexión.")}
        End If
        Return New With {.ok = True, .url = url, .direct = False}
    End Function

    ''' <summary>Sondé par la page pendant que l'usager autorise la lecture chez l'éditeur.</summary>
    Private Function EtatConnexion() As Object
        If Logiciel Is Nothing OrElse Not ServicesApideck.ContainsKey(Logiciel) Then Return New With {.ok = True, .statut = "attente"}
        Dim api As New clsApideck(Company.ToString())
        Dim relieChez As Boolean
        Try
            relieChez = api.IsConnected(ServicesApideck(Logiciel))
        Catch ex As ApideckHttpException When ex.CodeHttp = 402 OrElse ex.CodeHttp = 401 OrElse ex.CodeHttp = 403
            Return New With {.ok = False, .erreur = T("La connexion en direct est momentanément indisponible (abonnement du service de connexion à renouveler). Choisissez « Je préfère déposer des fichiers » pour continuer.",
                                                    "Live connection is temporarily unavailable (the connection service subscription must be renewed). Choose ""I'd rather drop files"" to continue.",
                                                    "La conexión en directo no está disponible por el momento (la suscripción del servicio de conexión debe renovarse). Elija «Prefiero depositar archivos» para continuar."),
                          .code = ex.CodeHttp}
        End Try
        If relieChez Then
            Relie = True
            Return New With {.ok = True, .statut = "connecte", .etat = Etat()}
        End If
        Return New With {.ok = True, .statut = "attente"}
    End Function

    ''' <summary>
    ''' La source reliée, on lit ses données : toutes les ressources du catalogue,
    ''' sur un fil de fond (le même moteur que l'écran Import Apideck), arrêtées à
    ''' la date de début de la comptabilité, taxes par mois / trimestre / année. La page suit
    ''' l'avancement par ApideckEtat.ashx?run=N. Les automatismes du tableau
    ''' (comptes sûrs, fiche, tiers…) repartent sur les données fraîches.
    ''' </summary>
    Private Function Extraire() As Object
        If Logiciel Is Nothing OrElse Not ServicesApideck.ContainsKey(Logiciel) Then
            Return New With {.ok = False, .erreur = T("Aucune source en direct n'est reliée.", "No live source is linked.", "Ninguna fuente en directo está vinculada.")}
        End If
        ' Chaque import repart d'une comptabilité vide : les données de la source
        ' prennent la place des anciennes (T412). Seulement avec l'accord donné à
        ' l'écran (reinit=1) ; sans lui, on n'extrait pas par-dessus l'existant.
        If Convert.ToString(Request.Form("reinit")) <> "1" Then
            Return New With {.ok = False, .erreur = T("L'import efface d'abord toute la comptabilité : confirmez-le pour continuer.", "The import first erases all the accounting: confirm it to continue.", "La importación borra primero toda la contabilidad: confírmelo para continuar.")}
        End If
        Dim pR As New Collection
        pR.Add(New SqlClient.SqlParameter("@CompanyGUID", Company))
        pR.Add(New SqlClient.SqlParameter("@Confirmation", "IMPORTER"))
        ExecuteSQLds("s1035ReinitialiserAvantImport", pR)
        AnnulerApprobation()
        Session.Remove(Cle("lienSurs"))

        ' La date de début est celle de l'exercice, mémorisée (T411). La balance est
        ' arrêtée à sa veille. À défaut seulement (aucune date mémorisée), on lit la
        ' fiche de la société chez la source pour en proposer une.
        ' (T577) Case « Prendre la date de QuickBooks » : la fiche est lue d'abord,
        ' et sa date de début d'exercice est mémorisée et inscrite aux paramètres.
        If ExerciceSource Then
            Try
                Dim fiche As New ApideckExtraction(Me)
                fiche.Importer(ApideckExtraction.Choisir("company-info"))
            Catch
            End Try
            Dim exS As String = DebutExerciceSource()
            Dim dS As Date
            If Not Date.TryParseExact(exS, "yyyy-MM-dd", CultureInfo.InvariantCulture, DateTimeStyles.None, dS) Then
                Return New With {.ok = False, .erreur = T("La source n'a pas donné le mois de début de son exercice. Décochez la case et indiquez la date de début de l'exercice.", "The source did not give the first month of its fiscal year. Uncheck the box and enter the fiscal year start date.", "El origen no dio el primer mes de su ejercicio. Desmarque la casilla e indique la fecha de inicio del ejercicio.")}
            End If
            EnregistrerDebutExercice(dS)
            Bascule = exS
        End If
        If String.IsNullOrEmpty(Bascule) Then Bascule = DebutExercice()
        If String.IsNullOrEmpty(Bascule) Then
            Try
                Dim fiche As New ApideckExtraction(Me)
                fiche.Importer(ApideckExtraction.Choisir("company-info"))
            Catch
            End Try
            Bascule = DateProposee()
        End If

        Dim mois As Integer = If(Frequence = "mois", 1, If(Frequence = "annee", 12, 3))
        Dim moteur As New ApideckExtraction(Me) With {
            .DateArret = Veille(Bascule),
            .DebutExercice = ApideckExtraction.LireDate(DebutExercice()),
            .MoisParPeriode = mois
        }
        Dim runId As Integer = moteur.LancerEnFond(ApideckExtraction.Catalogue)
        Session.Remove(Cle("lienSurs"))
        Return New With {.ok = True, .run = runId}
    End Function

    ''' <summary>Mode fichier : les réglages sont retenus, on passe au dépôt des exports.</summary>
    Private Function PasserAuxFichiers() As Object
        Dim err As String = ""
        If Logiciel Is Nothing Then Return SansLogiciel()
        If Not LireReglages(err) Then Return New With {.ok = False, .erreur = err}
        Mode = "fichier"
        Relie = True
        Return New With {.ok = True, .etat = Etat()}
    End Function

#End Region

#Region "Étape 3 : le tableau des imports"

    ' Chaque carte lit les procédures des écrans d'import existants : rien n'est
    ' recalculé ici, et les boutons appellent les mêmes procédures de création.
    '   1 Plan comptable        s0758 + s0766       → AssocierCompte.aspx?popup=1 (décider), puis AppliquerPlanComptable.aspx (créer)
    '   2 Balance               s0770 + s0771       → s1025 (écriture d'ouverture validée)
    '   3-5 Clients, fournisseurs, produits  s0772 + s0773 → s0774
    '   6 Factures              s0782               → s0785 (brouillons)
    '   7 Taxes                 s0871               → ValiderTaxes.aspx

    Private Function Lire(proc As String, ParamArray extra As SqlClient.SqlParameter()) As DataSet
        Dim p As New Collection
        p.Add(New SqlClient.SqlParameter("@CompanyGUID", Company))
        For Each x As SqlClient.SqlParameter In extra
            p.Add(x)
        Next
        Return ExecuteSQLds(proc, p)
    End Function

    Private Shared Function Table(ds As DataSet, i As Integer) As DataTable
        If ds Is Nothing OrElse ds.Tables.Count <= i Then Return Nothing
        Return ds.Tables(i)
    End Function

    Private Shared Function Rang0(t As DataTable) As DataRow
        If t Is Nothing OrElse t.Rows.Count = 0 Then Return Nothing
        Return t.Rows(0)
    End Function

    Private Shared Function Ent(r As DataRow, col As String) As Integer
        If r Is Nothing OrElse Not r.Table.Columns.Contains(col) OrElse IsDBNull(r(col)) Then Return 0
        Return Convert.ToInt32(r(col))
    End Function

    Private Shared Function Dec(r As DataRow, col As String) As Decimal
        If r Is Nothing OrElse Not r.Table.Columns.Contains(col) OrElse IsDBNull(r(col)) Then Return 0D
        Return Convert.ToDecimal(r(col))
    End Function

    Private Shared Function Txt(r As DataRow, col As String) As String
        If r Is Nothing OrElse Not r.Table.Columns.Contains(col) OrElse IsDBNull(r(col)) Then Return ""
        Return Convert.ToString(r(col))
    End Function

    ''' <summary>T545 : l'imputation d'un paiement vise une écriture de journal de la source.</summary>
    Private Shared Function EstEcritureJournal(r As DataRow) As Boolean
        Return String.Equals(Txt(r, "DocumentType"), "journal_entry", StringComparison.OrdinalIgnoreCase)
    End Function

    Private Function Montant(m As Decimal) As String
        Dim c As CultureInfo = If(CurrentLang = "en", CultureInfo.GetCultureInfo("en-CA"), CultureInfo.GetCultureInfo("fr-CA"))
        Return m.ToString("N2", c) & " $"
    End Function

    ''' <summary>Une ligne de la liste de contrôle d'une carte : ok, mid (en cours) ou todo.</summary>
    Private Shared Function Point(texte As String, etat As String) As Object
        Return New With {.t = texte, .e = etat}
    End Function

    Private Shared Function Puce(texte As String, cls As String) As Object
        Return New With {.t = texte, .c = cls}
    End Function

    Private Shared Function EtatDe(fait As Boolean, enCours As Boolean) As String
        Return If(fait, "ok", If(enCours, "mid", "todo"))
    End Function

    ''' <summary>Le fichier d'import le plus récent d'un type, et ses compteurs (s0772 → s0773).</summary>
    Private Function FichierImport(typeImport As String, ByRef fichierId As Integer) As DataRow
        fichierId = 0
        Dim f As DataRow = Rang0(Table(Lire("s0772GetImportFichiers", New SqlClient.SqlParameter("@TypeImport", typeImport)), 0))
        If f Is Nothing Then Return Nothing
        fichierId = Ent(f, "Id")
        Return Rang0(Table(Lire("s0773GetImportLignes", New SqlClient.SqlParameter("@ImportFileId", fichierId)), 0))
    End Function

    ''' <summary>
    ''' À l'arrivée au tableau, une fois par session (et de nouveau après
    ''' Réinitialiser), tout ce qui ne demande aucune décision :
    '''   · lier les comptes dont la proposition est sûre — même numéro, même nom,
    '''     alias QuickBooks (s0760) ; il ne reste à décider un par un que les autres ;
    '''   · créer les nouveaux clients et fournisseurs (s0774) : ils ne dépendent
    '''     d'aucun compte, et les factures en ont besoin pour trouver leur tiers ;
    '''   · répartir TPS et TVQ des factures en préparation selon les codes et taux
    '''     de taxe rapatriés (s0794).
    ''' Les produits attendent : leurs comptes de vente et d'achat doivent d'abord
    ''' exister au plan. Une fois par session, pour qu'une liaison défaite à la main
    ''' ne revienne pas à chaque rechargement du tableau.
    ''' Chaque étape est indépendante : un échec n'empêche pas les autres.
    ''' </summary>
    ''' <summary>
    ''' Les taxes et les paramètres de la compagnie remplacés par ceux de la source
    ''' (s1036, T414). Sans effet quand rien n'a changé ; un échec n'arrête rien.
    ''' </summary>
    Private Sub AppliquerParametresSource()
        Try
            Lire("s1036AppliquerParametresSource", New SqlClient.SqlParameter("@Frequence", Frequence))
        Catch
        End Try
    End Sub

    ''' <summary>(T547) Inscrit dans les paramètres de la compagnie chaque champ de la fiche lu dans la source (s1166).</summary>
    Private Function InscrireFicheCompagnie() As Integer
        Try
            Return Ent(Rang0(Table(Lire("s1166InscrireSocieteImport", New SqlClient.SqlParameter("@UserId", UserId)), 0)), "NbInscrits")
        Catch
            Return 0
        End Try
    End Function

    ''' <summary>Étape 9 : les codes de taxe de QuickBooks versés dans T553 (s1174). La préparation est seulement lue.</summary>
    Private Function VerserTaxes() As Integer
        Try
            Return Ent(Rang0(Table(Lire("s1174VerserTaxesImport", New SqlClient.SqlParameter("@UserId", UserId)), 0)), "NbVerses")
        Catch
            Return 0
        End Try
    End Function

    ''' <summary>T554 : relie les lignes des factures reprises à leur code de taxe (s1179 ;
    ''' seulement les lignes sans code, la préparation est seulement lue).</summary>
    Private Sub AssignerCodesTaxe()
        Try
            Lire("s1179AssignerCodesTaxeImport")
            Lire("s1180AssignerCodesTaxeSoumissions")   ' T555 : les soumissions reprises aussi
        Catch
        End Try
    End Sub

    Private Sub ArriveeAuTableau()
        ' La fiche de la compagnie : chaque champ que QuickBooks donne s'inscrit ici,
        ' qu'il soit vide ou différent (T547, s1166). La préparation n'est pas touchée.
        InscrireFicheCompagnie()
        ' Les codes de taxe de QuickBooks, avec leurs composantes et leurs taux datés (T553).
        VerserTaxes()
        ' T554 : chaque ligne de facture reprise prend son code de taxe de QuickBooks.
        AssignerCodesTaxe()
        ' Les taxes et les paramètres viennent de la source (T414) : taux, numéros
        ' d'inscription, fin d'exercice, fréquence de déclaration.
        AppliquerParametresSource()
        Try
            Lire("s0760AccepterPropositions", New SqlClient.SqlParameter("@UserId", UserId))
        Catch
        End Try
        For Each typeImport As String In {"Client", "Fournisseur"}
            Try
                Dim fid As Integer = 0
                Dim r As DataRow = FichierImport(typeImport, fid)
                If fid > 0 AndAlso Ent(r, "Nouveaux") > 0 Then
                    Lire("s0774AppliquerImportFichier", New SqlClient.SqlParameter("@ImportFileId", fid))
                End If
            Catch
            End Try
        Next
        Try
            Lire("s1037ClasserTaxesSansTaux")
        Catch
        End Try
        Try
            Lire("s0794RepartirTaxesImport")
        Catch
        End Try
    End Sub

    Private Function Tableau() As Object
        Dim cartes As New List(Of Object)
        Dim nomSrc As String = NomSource()

        ' En arrivant au tableau, ce qui ne demande aucune décision se fait tout seul.
        If Session(Cle("lienSurs")) Is Nothing Then
            Session(Cle("lienSurs")) = True
            ArriveeAuTableau()
        End If
        ' À chaque affichage : une nouvelle extraction remet les tiers déjà créés
        ' « en attente » ; on les rattache aux fiches existantes, pour que leurs
        ' factures retrouvent leur tiers avant d'être créées (T408). Sans effet
        ' quand il n'y a rien à rattacher.
        Try
            Lire("s1031RattacherTiersExistants")
        Catch
        End Try

        ' ---- 1 : plan comptable et correspondance, une seule carte ---------------
        Dim st As DataRow = Nothing, resteACreer As Integer = 0, dejaCrees As Integer = 0
        Try
            st = Rang0(Table(Lire("s0758StatsCorrespondance"), 0))
            Dim app As DataSet = Lire("s0766GetAAppliquer")
            Dim t0 As DataTable = Table(app, 0)
            resteACreer = If(t0 Is Nothing, 0, t0.Rows.Count)
            dejaCrees = Ent(Rang0(Table(app, 1)), "DejaCrees")
        Catch
        End Try
        Dim total As Integer = Ent(st, "Total"), decides As Integer = Ent(st, "Decides"), aDecider As Integer = Ent(st, "ADecider")
        Dim lies As Integer = Ent(st, "Lies"), aCreer As Integer = Ent(st, "ACreer"), ignores As Integer = Ent(st, "Ignores")
        Dim planFait As Boolean = total > 0 AndAlso aDecider = 0 AndAlso resteACreer = 0

        ' Le plan terminé (tout décidé, tout créé), les comptes de vente et d'achat
        ' des produits existent : les nouveaux produits se créent d'eux-mêmes.
        ' Après la fenêtre « Créer un compte », le tableau se recharge et passe ici.
        If planFait Then
            ' Le plan décidé, le compte des bénéfices non répartis de la source est connu ici.
            AppliquerParametresSource()
            Try
                Dim fid As Integer = 0
                Dim rp As DataRow = FichierImport("Produit", fid)
                If fid > 0 AndAlso Ent(rp, "Nouveaux") > 0 Then
                    Lire("s0774AppliquerImportFichier", New SqlClient.SqlParameter("@ImportFileId", fid))
                End If
            Catch
            End Try
            ' Puis, les produits créés, les factures clients et fournisseurs se créent
            ' d'elles-mêmes et se comptabilisent : chaque ligne trouve son compte et son produit.
            Try
                Dim fid2 As Integer = 0
                Dim rp2 As DataRow = FichierImport("Produit", fid2)
                If fid2 = 0 OrElse Ent(rp2, "Nouveaux") = 0 Then CreerFacturesPretes()
            Catch
            End Try
        End If

        ' Une seule carte : lire le plan, décider chaque compte un par un (60
        ' propose, vous décidez), puis créer au plan les comptes marqués « Créer ».
        ' Associés, importés et à décider ont leurs propres chiffres (.chiffres) :
        ' les pastilles ne gardent que le reste.
        Dim p1 As New List(Of Object)
        If resteACreer > 0 Then p1.Add(Puce(resteACreer & " " & T("à créer", "to create", "por crear"), "act"))
        If ignores > 0 Then p1.Add(Puce(ignores & " " & T("ignorés", "ignored", "ignoradas"), ""))

        ' Le bouton suit l'étape : décider tant qu'il reste des comptes à décider,
        ' puis créer ceux marqués « Créer » (leur classe se choisit à l'écran dédié).
        Dim bouton1 As Object
        If aDecider > 0 OrElse resteACreer = 0 Then
            bouton1 = New With {.t = T("Décider un par un", "Decide one by one", "Decidir una por una"), .op = "fenetre", .url = "AssocierCompte.aspx?popup=1", .actif = aDecider > 0}
        Else
            bouton1 = New With {.t = String.Format(T("Créer {0} comptes", "Create {0} accounts", "Crear {0} cuentas"), resteACreer), .op = "fenetre", .url = "CreerCompte.aspx?popup=1", .actif = True}
        End If

        cartes.Add(New With {
            .k = "plan", .no = 2, .ico = "plan", .titre = T("Plan comptable", "Chart of accounts", "Plan contable"),
            .src = nomSrc & " · " & T("60 propose, vous décidez", "60 suggests, you decide", "60 propone, usted decide"),
            .etat = If(total = 0, "vide", If(planFait, "fait", If(aDecider > 0, "decider", "afaire"))),
            .liste = New Object() {
                Point(T("Lire et contrôler : doublons, lignes invalides, déjà au plan", "Read and check: duplicates, invalid lines, already in the chart", "Leer y controlar: duplicados, líneas inválidas, ya en el plan"), EtatDe(total > 0, False)),
                Point(T("Correspondance par numéro, par nom en quatre langues et par IA", "Matching by number, by name in four languages and by AI", "Correspondencia por número, por nombre en cuatro idiomas y por IA"), EtatDe(total > 0, False)),
                Point(T("Décider un par un : la recommandation de 60, l'enjeu, puis Associer · Plus tard · Demander au cabinet", "Decide one by one: 60's recommendation, what's at stake, then Match · Later · Ask the firm", "Decidir una por una: la recomendación de 60, lo que está en juego, luego Asociar · Más tarde · Preguntar al despacho"), EtatDe(total > 0 AndAlso aDecider = 0, decides > 0)),
                Point(T("Créer au plan les comptes marqués « Créer »", "Create the accounts marked ""Create""", "Crear en el plan las cuentas marcadas «Crear»"), EtatDe(total > 0 AndAlso aDecider = 0 AndAlso resteACreer = 0, dejaCrees > 0))},
            .puces = p1, .n = decides, .unite = String.Format(T("sur {0} décidés", "of {0} decided", "de {0} decididas"), total), .extra = "",
            .chiffres = New Object() {
                New With {.n = lies, .t = T("déjà associés", "already matched", "ya asociadas"), .c = "ok"},
                New With {.n = total, .t = T("importés", "imported", "importadas"), .c = ""},
                New With {.n = aDecider, .t = T("à décider", "to decide", "por decidir"), .c = If(aDecider > 0, "dec", "ok")}},
            .bouton = bouton1,
            .voir = "CorrespondanceComptes.aspx",
            .pct = If(total = 0, 0, CInt(100 * Math.Max(0, decides - resteACreer) / Math.Max(1, total))),
            .dit = If(aDecider > 0,
                      String.Format(T("{0} comptes liés d'eux-mêmes. {1} comptes attendent votre décision : cliquez sur « Décider un par un ».", "{0} accounts linked by themselves. {1} accounts await your decision: click ""Decide one by one"".", "{0} cuentas vinculadas solas. {1} cuentas esperan su decisión: haga clic en «Decidir una por una»."), lies, aDecider),
                      String.Format(T("{0} comptes à créer : choisissez leur classe.", "{0} accounts to create: choose their class.", "{0} cuentas por crear: elija su clase."), resteACreer))})

        ' ---- 2 : balance de vérification ---------------------------------------
        Dim nbBal As Integer = 0, debit As Decimal = 0D, credit As Decimal = 0D, erreurs As Integer = 0, aVerifier As Integer = 0
        Dim balControle As Boolean = False, balFin As String = ""
        Try
            Dim bal As DataTable = Table(Lire("s0770GetBalanceVerification"), 0)
            If bal IsNot Nothing Then
                nbBal = bal.Rows.Count
                If nbBal > 0 Then balControle = Not BalanceDOuverture(bal, balFin)
                For Each r As DataRow In bal.Rows
                    debit += Dec(r, "Debit") : credit += Dec(r, "Credit")
                Next
            End If
            If nbBal > 0 Then
                Dim ctl As DataRow = Rang0(Table(Lire("s0771ControleBalancePlan"), 0))
                erreurs = Ent(ctl, "Erreurs") : aVerifier = Ent(ctl, "AVerifier")
            End If
        Catch
        End Try
        Dim equilibree As Boolean = nbBal > 0 AndAlso Math.Abs(debit - credit) < 0.005D

        ' Soldes d'ouverture (s1025, vérification seulement) : VIDE | BLOQUE | PRET | CREE | EXISTE
        ' Depuis T439, l'extraction lit aussi la balance à la VEILLE de la date de
        ' début (staging.BalanceOuverture) : s1025 en tire l'ouverture même quand
        ' la balance de vérification n'est qu'un contrôle (SourceBalance = OUVERTURE).
        Dim ouv As DataRow = Nothing, ouvStatut As String = "", ouvBloquees As Integer = 0, ouvDispo As Boolean = False
        If nbBal > 0 Then
            Try
                Dim dsO As DataSet = SoldesOuverture(False)
                ouv = Rang0(Table(dsO, dsO.Tables.Count - 1))
                ouvDispo = Not balControle OrElse Txt(ouv, "SourceBalance") = "OUVERTURE"
                If ouvDispo Then
                    ouvStatut = Txt(ouv, "Statut") : ouvBloquees = Ent(ouv, "NbBloquees")
                Else
                    ouv = Nothing
                End If
            Catch
            End Try
        End If
        ' Tout balance (s1025 dit PRET) et le plan est terminé : l'écriture
        ' d'ouverture se crée d'elle-même, en brouillon, puis on relit son état.
        ' T562 : A_REFAIRE = l'ouverture déjà passée ne concorde plus avec la
        ' balance d'ouverture de la source (nouvel import) : elle est refaite.
        If (ouvStatut = "PRET" OrElse ouvStatut = "A_REFAIRE") AndAlso planFait Then
            Try
                SoldesOuverture(True)
                Dim dsO2 As DataSet = SoldesOuverture(False)
                ouv = Rang0(Table(dsO2, dsO2.Tables.Count - 1))
                ouvStatut = Txt(ouv, "Statut") : ouvBloquees = Ent(ouv, "NbBloquees")
            Catch
            End Try
        End If
        ' DIFFERE (T562) : l'ouverture existe mais ne concorde plus, et quelque chose
        ' s'y rattache : elle reste, à corriger par une écriture d'ajustement.
        Dim ouvFaite As Boolean = ouvStatut = "EXISTE" OrElse ouvStatut = "DIFFERE"
        ' Prête seulement une fois le plan comptable terminé : chaque solde doit
        ' tomber sur le compte DÉCIDÉ, pas sur une proposition en attente.
        Dim ouvPrete As Boolean = ouvStatut = "PRET" AndAlso planFait
        Dim msgPlan As String = T("Les soldes d'ouverture attendent la fin du plan comptable : chaque solde doit tomber sur le compte décidé.", "Opening balances wait for the chart of accounts to be finished: each balance must land on the decided account.", "Los saldos de apertura esperan a que termine el plan contable: cada saldo debe caer en la cuenta decidida.")

        Dim p3 As New List(Of Object)
        If nbBal > 0 Then p3.Add(If(equilibree, Puce(T("Équilibrée", "Balanced", "Equilibrada"), "ok"), Puce(T("Déséquilibrée", "Unbalanced", "Desequilibrada"), "bad")))
        If erreurs > 0 Then p3.Add(Puce(erreurs & " " & T("erreurs", "errors", "errores"), "bad"))
        If aVerifier > 0 Then p3.Add(Puce(aVerifier & " " & T("à vérifier", "to check", "por verificar"), "act"))
        If nbBal > 0 AndAlso erreurs = 0 Then p3.Add(Puce(T("Concorde avec le plan", "Matches the chart", "Concuerda con el plan"), "ok"))
        If ouvFaite Then p3.Add(Puce(String.Format(T("Ouverture {0}", "Opening {0}", "Apertura {0}"), Txt(ouv, "EcritureStatut").ToLowerInvariant()), "ok"))
        If ouvDispo AndAlso balControle Then p3.Add(Puce(T("Ouverture lue à la veille", "Opening read at the day before", "Apertura leída la víspera"), "ok"))
        If ouvBloquees > 0 Then p3.Add(Puce(ouvBloquees & " " & T("sans compte", "without account", "sin cuenta"), "dec"))
        If ouvStatut = "DIFFERE" Then p3.Add(Puce(T("Ouverture à ajuster", "Opening to adjust", "Apertura por ajustar"), "bad"))

        ' Ce que dit 60 et l'info-bulle du bouton : le message de s1025 quand il bloque.
        Dim dit3 As String
        If balControle AndAlso Not ouvDispo Then
            p3.Add(Puce(T("Contrôle", "Control", "Control"), ""))
            dit3 = String.Format(T("La balance va du début de l'exercice au {0} : elle sert de contrôle. Les opérations de l'exercice sont reprises une à une (factures, dépenses…), pas en soldes d'ouverture, sinon elles compteraient deux fois.",
                                   "The trial balance runs from the start of the fiscal year to {0}: it serves as a control. The year's transactions are brought over one by one (invoices, expenses…), not as opening balances, otherwise they would count twice.",
                                   "La balanza va del inicio del ejercicio al {0}: sirve de control. Las operaciones del ejercicio se retoman una a una (facturas, gastos…), no como saldos de apertura, si no contarían dos veces."), balFin)
        ElseIf erreurs > 0 Then
            dit3 = String.Format(T("La balance a {0} erreurs à corriger face au plan comptable.", "The trial balance has {0} errors against the chart of accounts.", "La balanza tiene {0} errores frente al plan contable."), erreurs)
        ElseIf Not equilibree Then
            dit3 = T("La balance n'est pas équilibrée : vérifiez l'export.", "The trial balance does not balance: check the export.", "La balanza no está equilibrada: verifique la exportación.")
        ElseIf ouvPrete Then
            dit3 = T("La balance est prête : créez l'écriture d'ouverture, validée au Journal général.", "The trial balance is ready: create the opening entry, validated in the General journal.", "La balanza está lista: cree el asiento de apertura, validado en el Diario general.")
        ElseIf Not ouvFaite AndAlso Not planFait Then
            dit3 = msgPlan
        Else
            dit3 = Txt(ouv, "Message")
        End If

        cartes.Add(New With {
            .k = "balance", .no = 5, .ico = "balance", .titre = T("Balance de vérification", "Trial balance", "Balanza de comprobación"), .src = nomSrc,
            .etat = If(nbBal = 0, "vide", If(ouvFaite OrElse (balControle AndAlso Not ouvDispo AndAlso equilibree), "fait", "afaire")),
            .liste = New Object() {
                Point(T("Lire l'export, écarter titres, total et pied de page", "Read the export, drop titles, total and footer", "Leer la exportación, descartar títulos, total y pie"), EtatDe(nbBal > 0, False)),
                Point(T("Contrôler l'équilibre et le total", "Check the balance and the total", "Controlar el equilibrio y el total"), EtatDe(equilibree, nbBal > 0)),
                Point(T("Confronter chaque ligne au plan comptable", "Compare each line with the chart of accounts", "Confrontar cada línea con el plan contable"), EtatDe(nbBal > 0 AndAlso erreurs = 0 AndAlso ouvBloquees = 0, nbBal > 0)),
                Point(T("Créer et valider les soldes d'ouverture au Journal général", "Create and validate the opening balances in the General journal", "Crear y validar los saldos de apertura en el Diario general"), EtatDe(ouvFaite, ouvPrete))},
            .puces = p3, .n = nbBal, .unite = T("lignes", "lines", "líneas"), .extra = If(nbBal > 0, " · " & Montant(debit), ""),
            .bouton = If(ouvFaite,
                New With {.t = T("Voir l'écriture", "See the entry", "Ver el asiento"), .op = "page", .url = "wbfJournalEntryEdit.aspx?Id=" & Ent(ouv, "EcritureId"), .actif = True, .info = Txt(ouv, "Message")},
                New With {.t = T("Créer les soldes d'ouverture", "Create opening balances", "Crear los saldos de apertura"), .op = "creerOuverture", .url = "", .actif = ouvPrete, .cache = balControle AndAlso Not ouvDispo, .info = If(ouvPrete, "", If(planFait, Txt(ouv, "Message"), msgPlan))}),
            .voir = "ImportBalanceVerification.aspx",
            .lienEcr = If(ouvFaite AndAlso Ent(ouv, "EcritureId") > 0,
                New With {.t = T("Voir l'écriture OUV-REPRISE", "See the OUV-REPRISE entry", "Ver el asiento OUV-REPRISE"), .url = "wbfJournalEntryEdit.aspx?Id=" & Ent(ouv, "EcritureId")},
                Nothing),
            .pct = If(nbBal = 0, 0, If(ouvFaite, 100, If(ouvPrete, 75, 40))),
            .dit = dit3})

        ' ---- 3, 4, 5 : clients, fournisseurs, produits ------------------------
        Dim fichesCreees As Integer = 0, produitsAFaire As Integer = 0
        Dim cliLignes As Integer = 0, cliNouveaux As Integer = 0, cliCrees As Integer = 0, cliErr As Integer = 0
        Dim fouLignes As Integer = 0, fouNouveaux As Integer = 0, fouCrees As Integer = 0, fouErr As Integer = 0
        For Each def As String() In {
                New String() {"clients", "2", "Client", "client", T("Clients", "Customers", "Clientes"), "ImportClients.aspx"},
                New String() {"fournisseurs", "3", "Fournisseur", "fournisseur", T("Fournisseurs", "Suppliers", "Proveedores"), "ImportFournisseurs.aspx"},
                New String() {"produits", "3", "Produit", "produit", T("Produits et services", "Products and services", "Productos y servicios"), "ImportProduits.aspx"}}
            Dim fid As Integer = 0, r As DataRow = Nothing
            Try
                r = FichierImport(def(2), fid)
            Catch
            End Try
            Dim lignes As Integer = Ent(r, "Lignes"), nouveaux As Integer = Ent(r, "Nouveaux"), existants As Integer = Ent(r, "Existants")
            Dim doublons As Integer = Ent(r, "Doublons"), crees As Integer = Ent(r, "Crees"), errs As Integer = Ent(r, "Erreurs")
            fichesCreees += crees
            If def(0) = "produits" Then produitsAFaire = nouveaux
            ' Clients et fournisseurs n'ont plus leur propre carte : leurs chiffres
            ' vont dans la carte 1, avec la fiche de la compagnie.
            If def(0) = "clients" Then
                cliLignes = lignes : cliNouveaux = nouveaux : cliCrees = crees : cliErr = errs
                Continue For
            ElseIf def(0) = "fournisseurs" Then
                fouLignes = lignes : fouNouveaux = nouveaux : fouCrees = crees : fouErr = errs
                Continue For
            End If
            Dim fait As Boolean = lignes > 0 AndAlso nouveaux = 0
            Dim pp As New List(Of Object)
            If nouveaux > 0 Then pp.Add(Puce(nouveaux & " " & T("nouveaux", "new", "nuevos"), "ok"))
            If crees > 0 Then pp.Add(Puce(crees & " " & T("créés", "created", "creados"), "ok"))
            If existants > 0 Then pp.Add(Puce(existants & " " & T("déjà là", "already there", "ya existen"), ""))
            If doublons > 0 Then pp.Add(Puce(doublons & " " & T("répété", "repeated", "repetido") & If(doublons > 1, "s", ""), "act"))
            If errs > 0 Then pp.Add(Puce(errs & " " & T("erreurs", "errors", "errores"), "bad"))
            Dim nomBouton As String
            Select Case def(0)
                Case "clients" : nomBouton = T("Créer {0} clients", "Create {0} customers", "Crear {0} clientes")
                Case "fournisseurs" : nomBouton = T("Créer {0} fournisseurs", "Create {0} suppliers", "Crear {0} proveedores")
                Case Else : nomBouton = T("Créer {0} produits", "Create {0} products", "Crear {0} productos")
            End Select
            Dim liste As Object()
            If def(0) = "produits" Then
                liste = New Object() {
                    Point(T("Reprendre nom, description, prix de vente et taxabilité", "Bring name, description, sale price and taxability", "Retomar nombre, descripción, precio de venta e imponibilidad"), EtatDe(lignes > 0, False)),
                    Point(T("N'en créer aucun en double", "Create none twice", "No crear ninguno en duplicado"), EtatDe(lignes > 0, False)),
                    Point(T("Créer les nouveaux produits et services", "Create the new products and services", "Crear los nuevos productos y servicios"), EtatDe(fait, crees > 0))}
            Else
                liste = New Object() {
                    Point(T("Lire l'export et découper l'adresse", "Read the export and split the address", "Leer la exportación y separar la dirección"), EtatDe(lignes > 0, False)),
                    Point(T("Signaler ce qui existe déjà et ce qui se répète", "Flag what already exists and what repeats", "Señalar lo que ya existe y lo que se repite"), EtatDe(lignes > 0, False)),
                    Point(If(def(0) = "clients", T("Créer les nouveaux clients et leur adresse", "Create the new customers and their address", "Crear los nuevos clientes y su dirección"),
                                                 T("Créer les nouveaux fournisseurs et leur adresse", "Create the new suppliers and their address", "Crear los nuevos proveedores y su dirección")), EtatDe(fait, crees > 0))}
            End If
            cartes.Add(New With {
                .k = def(0), .no = CInt(def(1)), .ico = def(0), .titre = def(4), .src = nomSrc,
                .etat = If(lignes = 0, "vide", If(fait, "fait", "afaire")),
                .liste = liste, .puces = pp, .n = lignes, .unite = UniteFiches(def(0)), .extra = "",
                .bouton = New With {.t = String.Format(nomBouton, nouveaux), .op = "creerFiches", .type = def(2), .actif = nouveaux > 0 AndAlso (def(0) <> "produits" OrElse planFait), .cache = nouveaux = 0},
                .voir = def(5),
                .pct = If(lignes = 0, 0, CInt(100 * (lignes - nouveaux) / lignes)),
                .dit = If(def(0) = "produits" AndAlso nouveaux > 0 AndAlso Not planFait,
                          T("Les produits attendent la fin du plan comptable : leurs comptes de vente et d'achat doivent d'abord exister. Ils se créeront d'eux-mêmes.", "Products wait for the chart of accounts to be finished: their sales and purchase accounts must exist first. They will be created automatically.", "Los productos esperan a que termine el plan contable: sus cuentas de venta y compra deben existir primero. Se crearán solos."),
                          String.Format(T("{0} nouvelles fiches prêtes à créer.", "{0} new records ready to create.", "{0} fichas nuevas listas para crear."), nouveaux))})
        Next

        ' ---- 6 : factures ------------------------------------------------------
        Dim nbDoc As Integer = 0, prets As Integer = 0, sansTiers As Integer = 0, aCorriger As Integer = 0, docCrees As Integer = 0, ouvertes As Integer = 0, deja As Integer = 0
        Dim desequil As Integer = 0
        Dim exDesequil As DataRow = Nothing      ' un exemple pour l'aide
        Dim raisons As New Dictionary(Of String, Integer)
        ' Les pièces que la source donne sans aucun client ni fournisseur (dépenses
        ' payées directement, frais bancaires…) : aucun tiers à créer ne les
        ' débloquera. Elles ne retiennent pas la carte.
        Dim sansPayeur As Integer = 0
        Try
            Dim docs As DataTable = Table(Lire("s0782GetDocumentsImport"), 0)
            If docs IsNot Nothing Then
                nbDoc = docs.Rows.Count
                For Each r As DataRow In docs.Rows
                    Dim statut As String = Txt(r, "Statut")
                    Dim cree As Boolean = Not IsDBNull(r("DocumentId"))
                    If Dec(r, "Solde") > 0D Then ouvertes += 1
                    ' Ce qui retient une pièce, pour l'aide de la carte (T536).
                    Dim raison As String = Txt(r, "Anomalie").Trim()
                    If raison <> "" AndAlso Not cree AndAlso statut <> "OK" AndAlso statut <> "EXISTE" AndAlso statut <> "DOUBLON_FICHIER" Then
                        Dim nbRaison As Integer = 0
                        raisons.TryGetValue(raison, nbRaison)
                        raisons(raison) = nbRaison + 1
                    End If
                    If cree Then
                        docCrees += 1
                    ElseIf statut = "OK" AndAlso Not IsDBNull(r("PartyGUID")) AndAlso Not PieceBalance(r) Then
                        aCorriger += 1      ' s0785 ne la créera pas : sous-total + taxes ne donnent pas le total
                        desequil += 1
                        If exDesequil Is Nothing Then exDesequil = r
                    ElseIf statut = "OK" AndAlso Not IsDBNull(r("PartyGUID")) Then
                        prets += 1
                    ElseIf statut = "OK" AndAlso Txt(r, "TiersExterneId").Trim() = "" AndAlso Txt(r, "TiersNom").Trim() = "" Then
                        sansPayeur += 1
                    ElseIf statut = "OK" Then
                        sansTiers += 1
                    ElseIf statut = "EXISTE" OrElse statut = "DOUBLON_FICHIER" Then
                        deja += 1
                    Else
                        aCorriger += 1
                    End If
                Next
            End If
        Catch
        End Try
        Dim nonCompta As Integer = If(docCrees > 0, NbNonComptabilisees(), 0)
        Dim corrPuce As String = ""
        Dim corrExo As Object = If(nonCompta > 0, CorrectionExercice(corrPuce), Nothing)
        Dim p7 As New List(Of Object)
        If prets > 0 Then p7.Add(Puce(prets & " " & T("prêtes", "ready", "listas"), "ok"))
        If docCrees - nonCompta > 0 Then p7.Add(Puce((docCrees - nonCompta) & " " & T("comptabilisées", "posted", "contabilizadas"), "ok"))
        If nonCompta > 0 Then p7.Add(Puce(nonCompta & " " & T("non comptabilisées : raison dans « Comprendre cette étape »", "not posted: reason in ""Understand this step""", "no contabilizadas: motivo en «Entender este paso»"), "act"))
        If corrPuce <> "" Then p7.Add(Puce(corrPuce, "act"))
        If ouvertes > 0 Then p7.Add(Puce(ouvertes & " " & T("ouvertes", "open", "abiertas"), ""))
        If _apresFin > 0 Then p7.Add(Puce(_apresFin & " " & String.Format(T("après la fin d'exercice ({0}) : laissées en brouillon", "after the fiscal year end ({0}): left as drafts", "posteriores al cierre del ejercicio ({0}): dejadas en borrador"), FinExerciceLisible()), ""))
        If _avantDebut > 0 Then p7.Add(Puce(_avantDebut & " " & String.Format(T("avant le début de l'exercice ({0}) : déjà dans les soldes d'ouverture", "before the fiscal year start ({0}): already in the opening balances", "anteriores al inicio del ejercicio ({0}): ya en los saldos de apertura"), JourLisible(_debutExercice)), ""))
        If aCorriger > 0 Then p7.Add(Puce(aCorriger & " " & T("à corriger", "to fix", "por corregir"), "act"))
        If sansTiers > 0 Then p7.Add(Puce(sansTiers & " " & T("sans tiers : créez les tiers d'abord", "no party: create parties first", "sin tercero: cree los terceros primero"), "act"))
        If sansPayeur > 0 Then p7.Add(Puce(sansPayeur & " " & T("dépenses sans fournisseur dans la source : non reprises en factures", "expenses with no supplier in the source: not brought over as invoices", "gastos sin proveedor en el origen: no se retoman como facturas"), ""))
        cartes.Add(New With {
            .k = "factures", .no = 4, .ico = "factures", .titre = T("Factures clients et fournisseurs", "Customer and supplier invoices", "Facturas de clientes y proveedores"), .src = nomSrc,
            .etat = If(nbDoc - sansPayeur = 0, "vide", If(prets = 0 AndAlso sansTiers = 0 AndAlso aCorriger = 0 AndAlso nonCompta = 0, "fait", "afaire")),
            .liste = New Object() {
                Point(T("Un verdict par facture : nouvelle ou à corriger", "One verdict per invoice: new or to fix", "Un veredicto por factura: nueva o por corregir"), EtatDe(nbDoc > 0, False)),
                Point(T("Trier ouvertes et fermées", "Sort open and closed", "Ordenar abiertas y cerradas"), EtatDe(nbDoc > 0, False)),
                Point(T("Rapprocher le tiers que la source n'a pas retrouvé", "Match the party the source didn't find", "Conciliar el tercero que el origen no encontró"), EtatDe(nbDoc > 0 AndAlso sansTiers = 0, sansTiers > 0)),
                Point(T("Répartir TPS et TVQ, puis créer et comptabiliser", "Split GST and QST, then create and post", "Repartir TPS y TVQ, luego crear y contabilizar"), EtatDe(nbDoc > 0 AndAlso prets = 0 AndAlso sansTiers = 0 AndAlso aCorriger = 0 AndAlso nonCompta = 0, docCrees > 0))},
            .aide = AideFactures(prets, nonCompta, aCorriger, desequil, sansTiers, planFait AndAlso produitsAFaire = 0, raisons, exDesequil),
            .puces = p7, .n = nbDoc, .unite = T("factures lues", "invoices read", "facturas leídas"), .extra = "",
            .nonCompta = nonCompta, .voirNonCompta = String.Format(T("Voir les {0} documents non comptabilisés", "See the {0} documents not posted", "Ver los {0} documentos no contabilizados"), nonCompta),
            .corrExo = corrExo,
            .bouton = If(prets = 0 AndAlso nonCompta > 0,
                         New With {.t = String.Format(T("Comptabiliser {0}", "Post {0}", "Contabilizar {0}"), nonCompta), .op = "comptabiliser", .actif = True},
                         New With {.t = String.Format(T("Créer et comptabiliser {0}", "Create and post {0}", "Crear y contabilizar {0}"), prets), .op = "creerFactures", .actif = prets > 0 AndAlso planFait AndAlso produitsAFaire = 0}),
            .voir = "ValiderFactures.aspx",
            .pct = If(nbDoc - sansPayeur <= 0, 0, CInt(100 * (docCrees + deja) / (nbDoc - sansPayeur))),
            .dit = If(prets > 0 AndAlso Not (planFait AndAlso produitsAFaire = 0),
                      T("Les factures attendent la fin du plan comptable et la création des produits : chaque ligne doit trouver son compte et son produit. Elles se créeront ensuite d'elles-mêmes et seront comptabilisées.", "Invoices wait for the chart of accounts to be finished and the products to be created: each line must find its account and product. They will then be created automatically and posted.", "Las facturas esperan a que termine el plan contable y se creen los productos: cada línea debe encontrar su cuenta y su producto. Luego se crearán solas y se contabilizarán."),
                  If(prets > 0, String.Format(T("{0} factures sont prêtes à créer et comptabiliser.", "{0} invoices are ready to create and post.", "{0} facturas están listas para crear y contabilizar."), prets),
                  If(nonCompta > 0, String.Format(T("{0} factures créées ne sont pas encore comptabilisées : la raison est dans la carte, sous « Comprendre cette étape ». Corrigez-la, puis cliquez sur « Comptabiliser ».", "{0} created invoices are not posted yet: the reason is in the card, under ""Understand this step"". Fix it, then click ""Post"".", "{0} facturas creadas aún no están contabilizadas: el motivo está en la tarjeta, en «Entender este paso». Corríjalo y luego haga clic en «Contabilizar»."), nonCompta),
                  If(sansTiers = 0, T("Les factures sont créées. Les dépenses que la source donne sans fournisseur ne deviennent pas des factures.", "Invoices are created. Expenses the source gives with no supplier do not become invoices.", "Las facturas están creadas. Los gastos que el origen da sin proveedor no se convierten en facturas.") &
                                        If(_apresFin > 0, " " & String.Format(T("{0} factures datées après la fin d'exercice ({1}) restent en brouillon : elles seront comptabilisées dans l'exercice suivant.", "{0} invoices dated after the fiscal year end ({1}) stay as drafts: they will be posted in the next fiscal year.", "{0} facturas con fecha posterior al cierre del ejercicio ({1}) quedan en borrador: se contabilizarán en el ejercicio siguiente."), _apresFin, FinExerciceLisible()), ""),
                      T("Créez d'abord les clients et les fournisseurs : certaines factures n'ont pas encore de tiers.", "Create customers and suppliers first: some invoices have no party yet.", "Cree primero los clientes y proveedores: algunas facturas aún no tienen tercero.")))))})

        ' ---- 7 : taxes ---------------------------------------------------------
        Dim tx As DataRow = Nothing
        ' Les codes à 0 % (Détaxé, Exonéré, Hors champ, Redressement) se classent
        ' d'après leur nom (T416) : sans eux, la carte ne se terminait jamais.
        Try
            Lire("s1037ClasserTaxesSansTaux")
        Catch
        End Try
        Try
            tx = Rang0(Table(Lire("s0871GetTaxesImportEcran"), 0))
        Catch
        End Try
        Dim inconnus As Integer = Ent(tx, "NbCodesInconnus")
        ' (T553) L'état se lit dans les codes de taxe de 60secondes : versés, à verser, à compléter.
        Dim et9 As DataRow = Nothing
        Try
            et9 = Rang0(Table(Lire("s1177GetEtatTaxesCodes"), 0))
        Catch
        End Try
        Dim nbSrc As Integer = Ent(et9, "NbSource"), aVerser As Integer = Ent(et9, "NbAVerser"), nbCodes As Integer = Ent(et9, "NbCodes"), aCompleter As Integer = Ent(et9, "NbACompleter")
        Dim p8 As New List(Of Object)
        If nbCodes > 0 Then p8.Add(Puce(nbCodes & " " & T("codes dans 60secondes", "codes in 60secondes", "códigos en 60secondes"), "ok"))
        If aVerser > 0 Then p8.Add(Puce(aVerser & " " & T("à verser", "to bring over", "por traer"), "act"))
        If aCompleter > 0 Then p8.Add(Puce(aCompleter & " " & T("à compléter", "to complete", "por completar"), "act"))
        If inconnus > 0 Then p8.Add(Puce(inconnus & " " & T("codes inconnus", "unknown codes", "códigos desconocidos"), "bad"))
        cartes.Add(New With {
            .k = "taxes", .no = 9, .ico = "taxes", .titre = T("Codes et taux de taxe", "Tax codes and rates", "Códigos y tasas de impuesto"), .src = nomSrc,
            .etat = If(nbSrc = 0, "vide", If(aVerser = 0 AndAlso aCompleter = 0, "fait", "afaire")),
            .liste = New Object() {
                Point(T("Lire chaque code et ses composantes", "Read each code and its components", "Leer cada código y sus componentes"), EtatDe(nbSrc > 0, False)),
                Point(T("Verser les codes dans 60secondes, avec leurs taux datés", "Bring the codes into 60secondes, with their dated rates", "Traer los códigos a 60secondes, con sus tasas fechadas"), EtatDe(nbSrc > 0 AndAlso aVerser = 0, aVerser > 0)),
                Point(T("Compléter les codes taxables sans taux (repas, frais de représentation…)", "Complete the taxable codes without a rate (meals, entertainment…)", "Completar los códigos gravables sin tasa (comidas, representación…)"), EtatDe(nbSrc > 0 AndAlso aVerser = 0 AndAlso aCompleter = 0, aCompleter > 0)),
                Point(T("Ajouter un nouveau taux avec sa date effective quand il change", "Add a new rate with its effective date when it changes", "Agregar una nueva tasa con su fecha efectiva cuando cambia"), EtatDe(nbCodes > 0, False))},
            .puces = p8, .n = nbSrc, .unite = T("codes de taxe", "tax codes", "códigos de impuesto"), .extra = "",
            .bouton = If(aVerser > 0,
                         CObj(New With {.t = String.Format(T("Verser {0} codes", "Bring over {0} codes", "Traer {0} códigos"), aVerser), .op = "verserTaxes", .actif = True}),
                         CObj(New With {.t = T("Gérer les codes et taux", "Manage codes and rates", "Gestionar códigos y tasas"), .op = "page", .url = "wbfTaxeCodes.aspx", .actif = aCompleter > 0})),
            .voir = "wbfTaxeCodes.aspx",
            .pct = If(nbSrc = 0, 0, CInt(100 * (nbSrc - aVerser) / nbSrc)),
            .dit = If(aVerser > 0, String.Format(T("{0} codes de taxe de la source ne sont pas encore dans 60secondes.", "{0} source tax codes are not in 60secondes yet.", "{0} códigos de impuesto del origen aún no están en 60secondes."), aVerser),
                      If(aCompleter > 0, String.Format(T("{0} codes taxables n'ont aucun taux : QuickBooks n'en donne pas les composantes. Complétez-les dans « Codes et taux de taxe ».", "{0} taxable codes have no rate: QuickBooks does not give their components. Complete them in ""Tax codes and rates"".", "{0} códigos gravables no tienen tasa: QuickBooks no da sus componentes. Complételos en «Códigos y tasas de impuesto»."), aCompleter),
                         T("Les codes de taxe sont dans 60secondes, avec leurs taux datés.", "The tax codes are in 60secondes, with their dated rates.", "Los códigos de impuesto están en 60secondes, con sus tasas fechadas.")))})


        ' ---- 8 : encaissements et décaissements (s0826, lecture) ---------------
        ' Les paiements de la source et leurs imputations aux factures : acomptes
        ' (argent qui ne règle encore rien), imputations vers une facture non reprise.
        Dim regl As DataTable = Nothing, imputations As DataTable = Nothing
        Try
            Dim dsR As DataSet = Lire("s0826GetReglementsImport")
            regl = Table(dsR, 0) : imputations = Table(dsR, 2)
        Catch
        End Try
        ' Une imputation vers un document qui n'est pas en préparation (total NULL) :
        ' le paiement règle une facture qu'on ne reprend pas.
        ' T545 : une imputation à une écriture de journal n'en est pas une : l'écriture
        ' est reprise avec les autres opérations du grand livre (s1075).
        Dim nbSansFacture As Integer = 0
        If imputations IsNot Nothing AndAlso imputations.Columns.Contains("DocumentTotal") Then
            For Each r As DataRow In imputations.Rows
                If IsDBNull(r("DocumentTotal")) AndAlso Not EstEcritureJournal(r) Then nbSansFacture += 1
            Next
        End If
        Dim nbEnc As Integer = 0, nbDec As Integer = 0, totEnc As Decimal = 0D, totDec As Decimal = 0D
        Dim nbAcomptes As Integer = 0, totAcomptes As Decimal = 0D, nbAnoRegl As Integer = 0, nbImput As Integer = 0
        If regl IsNot Nothing Then
            For Each r As DataRow In regl.Rows
                If Txt(r, "Sens") = "Encaissement" Then
                    nbEnc += Ent(r, "NbMouvements") : totEnc += Dec(r, "Total")
                Else
                    nbDec += Ent(r, "NbMouvements") : totDec += Dec(r, "Total")
                End If
                nbAcomptes += Ent(r, "NbAcomptes") : totAcomptes += Dec(r, "TotalAcomptes")
                nbAnoRegl += Ent(r, "NbAnomalies") : nbImput += Ent(r, "NbImputations")
            Next
        End If
        nbAnoRegl += nbSansFacture
        Dim nbRegl As Integer = nbEnc + nbDec
        ' T441 : les paiements inscrits au grand livre, et ceux qui attendent encore.
        Dim nbInscrits As Integer = 0, nbAInscrire As Integer = 0
        If nbRegl > 0 Then
            Try
                Dim dsBil As DataSet = ApideckExtraction.ReprendreReglementsImport(Company, UserId, True)
                Dim bil As DataRow = Rang0(Table(dsBil, dsBil.Tables.Count - 1))
                nbInscrits = Ent(bil, "NbDejaRepris") : nbAInscrire = Ent(bil, "NbRestants")
            Catch
            End Try
        End If
        ' T442 : les autres opérations du grand livre de la source, et les dépenses
        ' dont le compte payeur reste à reporter.
        Dim nbOpsInscrites As Integer = 0, nbOpsAInscrire As Integer = 0
        Try
            Dim dsOps As DataSet = ApideckExtraction.ReprendreOperationsImport(Company, UserId, True)
            Dim bilO As DataRow = Rang0(Table(dsOps, dsOps.Tables.Count - 1))
            nbOpsInscrites = Ent(bilO, "NbDejaReprises")
            nbOpsAInscrire = Ent(bilO, "NbRestants") + Ent(bilO, "NbDepensesACorriger")
        Catch
        End Try
        Dim nbTout As Integer = nbAInscrire + nbOpsAInscrire
        Dim pR As New List(Of Object)
        If nbEnc > 0 Then pR.Add(Puce(nbEnc & " " & T("encaissements", "receipts", "cobros") & " · " & Montant(totEnc), "ok"))
        If nbDec > 0 Then pR.Add(Puce(nbDec & " " & T("décaissements", "disbursements", "pagos") & " · " & Montant(totDec), "ok"))
        If nbAcomptes > 0 Then pR.Add(Puce(nbAcomptes & " " & T("acomptes", "deposits", "anticipos") & " · " & Montant(totAcomptes), "act"))
        If nbAnoRegl > 0 Then pR.Add(Puce(nbAnoRegl & " " & T("anomalies", "issues", "anomalías"), "bad"))
        If nbInscrits > 0 Then pR.Add(Puce(nbInscrits & " " & T("au grand livre", "in the ledger", "en el libro mayor"), "ok"))
        If nbAInscrire > 0 Then pR.Add(Puce(nbAInscrire & " " & T("à inscrire", "to record", "por registrar"), "act"))
        If nbOpsInscrites > 0 Then pR.Add(Puce(nbOpsInscrites & " " & T("autres opérations", "other operations", "otras operaciones"), "ok"))
        If nbOpsAInscrire > 0 Then pR.Add(Puce(nbOpsAInscrire & " " & T("opérations à inscrire", "operations to record", "operaciones por registrar"), "act"))
        cartes.Add(New With {
            .k = "reglements", .no = 7, .ico = "reglements", .titre = T("Encaissements et décaissements", "Receipts and disbursements", "Cobros y pagos"), .src = nomSrc,
            .etat = If(nbRegl = 0 AndAlso nbOpsInscrites + nbOpsAInscrire = 0, "vide", If(nbAnoRegl = 0 AndAlso nbTout = 0, "fait", "afaire")),
            .liste = New Object() {
                Point(T("Lire les paiements reçus et les paiements faits", "Read the payments received and made", "Leer los pagos recibidos y hechos"), EtatDe(nbRegl > 0, False)),
                Point(T("Relier chaque paiement à ses factures", "Link each payment to its invoices", "Vincular cada pago a sus facturas"), EtatDe(nbRegl > 0, False)),
                Point(T("Repérer les acomptes : l'argent qui ne règle encore aucune facture", "Spot deposits: money that settles no invoice yet", "Detectar los anticipos: dinero que aún no salda ninguna factura"), EtatDe(nbRegl > 0, nbAcomptes > 0)),
                Point(T("Signaler les paiements vers une facture non reprise", "Flag payments to an invoice not brought in", "Señalar los pagos hacia una factura no importada"), EtatDe(nbRegl > 0 AndAlso nbAnoRegl = 0, nbAnoRegl > 0)),
                Point(T("Inscrire les paiements au grand livre, imputés à leurs factures", "Record the payments in the general ledger, applied to their invoices", "Registrar los pagos en el libro mayor, imputados a sus facturas"), EtatDe(nbInscrits > 0 AndAlso nbAInscrire = 0, nbAInscrire > 0)),
                Point(T("Inscrire les dépôts, virements, écritures de journal et paiements de cartes et de taxes", "Record the deposits, transfers, journal entries and card and tax payments", "Registrar los depósitos, transferencias, asientos de diario y pagos de tarjetas e impuestos"), EtatDe(nbOpsInscrites > 0 AndAlso nbOpsAInscrire = 0, nbOpsAInscrire > 0))},
            .puces = pR, .n = nbRegl, .unite = T("paiements", "payments", "pagos"), .extra = "",
            .bouton = If(nbTout > 0,
                         CObj(New With {.t = If(nbAInscrire > 0,
                                                String.Format(T("Inscrire {0} paiements", "Record {0} payments", "Registrar {0} pagos"), nbAInscrire),
                                                String.Format(T("Inscrire {0} opérations", "Record {0} operations", "Registrar {0} operaciones"), nbOpsAInscrire)),
                                        .op = "reprendreRegl", .actif = True}),
                         CObj(New With {.t = T("Vérifier les paiements", "Check the payments", "Verificar los pagos"), .op = "page", .url = "ValiderReglements.aspx", .actif = nbRegl > 0})),
            .voir = "ValiderReglements.aspx",
            .pct = If(nbRegl = 0 AndAlso nbOpsInscrites + nbOpsAInscrire = 0, 0, If(nbAnoRegl = 0 AndAlso nbTout = 0, 100, 60)),
            .dit = If(nbTout > 0,
                      String.Format(T("{0} paiements et {1} autres opérations attendent d'être inscrits au grand livre.", "{0} payments and {1} other operations are waiting to be recorded in the general ledger.", "{0} pagos y {1} otras operaciones esperan ser registrados en el libro mayor."), nbAInscrire, nbOpsAInscrire),
                   If(nbAnoRegl > 0,
                      String.Format(T("{0} paiements ont une anomalie à vérifier.", "{0} payments have an issue to check.", "{0} pagos tienen una anomalía por verificar."), nbAnoRegl),
                      String.Format(T("{0} paiements lus, {1} imputations aux factures, {2} au grand livre.", "{0} payments read, {1} applications to invoices, {2} in the general ledger.", "{0} pagos leídos, {1} imputaciones a facturas, {2} en el libro mayor."), nbRegl, nbImput, nbInscrits)))})

        ' ---- 9 : rapprochement bancaire (s0828, lecture) ----------------------
        ' Les opérations pas encore pointées à la bascule : chèques émis et dépôts
        ' faits avant, compensés après. Le premier rapprochement en dépend.
        Dim rap As DataRow = Nothing
        Try
            rap = Rang0(Table(Lire("s0828GetOperationsRapprochement"), 0))
        Catch
        End Try
        Dim nbOps As Integer = Ent(rap, "NbOperations"), nbNonPointees As Integer = Ent(rap, "NbNonPointees")
        Dim montantNP As Decimal = Dec(rap, "MontantNonPointe"), nbComptesRap As Integer = Ent(rap, "NbComptes")
        Dim pB As New List(Of Object)
        If nbNonPointees > 0 Then pB.Add(Puce(nbNonPointees & " " & T("non pointées", "uncleared", "no punteadas") & " · " & Montant(montantNP), "act"))
        If nbComptesRap > 0 Then pB.Add(Puce(nbComptesRap & " " & T("comptes", "accounts", "cuentas"), ""))
        If nbOps > 0 AndAlso nbNonPointees = 0 Then pB.Add(Puce(T("Tout est pointé", "Everything cleared", "Todo punteado"), "ok"))
        cartes.Add(New With {
            .k = "rapprochement", .no = 8, .ico = "rapprochement", .titre = T("Rapprochement bancaire", "Bank reconciliation", "Conciliación bancaria"), .src = nomSrc,
            .etat = If(nbOps = 0, "vide", "fait"),
            .liste = New Object() {
                Point(T("Lire l'état de pointage de chaque opération", "Read the cleared status of each transaction", "Leer el estado de punteo de cada operación"), EtatDe(nbOps > 0, False)),
                Point(T("Garder les chèques et dépôts en circulation à la bascule", "Keep the cheques and deposits outstanding at switch-over", "Conservar los cheques y depósitos en tránsito al cambio"), EtatDe(nbOps > 0, False)),
                Point(T("Les présenter au premier rapprochement dans 60secondes", "Present them at the first reconciliation in 60secondes", "Presentarlos en la primera conciliación en 60secondes"), EtatDe(False, nbNonPointees > 0))},
            .puces = pB, .n = nbOps, .unite = T("opérations", "transactions", "operaciones"), .extra = "",
            .bouton = New With {.t = String.Format(T("Voir les {0} opérations", "See the {0} transactions", "Ver las {0} operaciones"), nbNonPointees), .op = "page", .url = "ValiderNonRapprochees.aspx", .actif = nbNonPointees > 0},
            .voir = "ValiderNonRapprochees.aspx",
            .pct = If(nbOps = 0, 0, 100),
            .dit = If(nbNonPointees > 0,
                      String.Format(T("{0} opérations n'étaient pas pointées à la bascule ({1}) : elles attendront le premier rapprochement.", "{0} transactions were not cleared at switch-over ({1}): they will wait for the first reconciliation.", "{0} operaciones no estaban punteadas al cambio ({1}): esperarán la primera conciliación."), nbNonPointees, Montant(montantNP)),
                      T("Tout était pointé à la bascule.", "Everything was cleared at switch-over.", "Todo estaba punteado al cambio."))})

        ' ---- 7 : comptes bancaires (s0825, lecture) -----------------------------
        Dim cb As DataRow = Nothing
        Try
            cb = Rang0(Table(Lire("s0825GetComptesBancaires"), 0))
        Catch
        End Try
        Dim nbCB As Integer = Ent(cb, "NbComptes"), nbCBActifs As Integer = Ent(cb, "NbActifs"), nbCartes As Integer = Ent(cb, "NbCartes")
        Dim pCB As New List(Of Object)
        If nbCBActifs > 0 Then pCB.Add(Puce(nbCBActifs & " " & T("actifs", "active", "activas"), "ok"))
        If nbCartes > 0 Then pCB.Add(Puce(nbCartes & " " & T("cartes de crédit", "credit cards", "tarjetas de crédito"), ""))
        If nbCB - nbCBActifs > 0 Then pCB.Add(Puce((nbCB - nbCBActifs) & " " & T("inactifs", "inactive", "inactivas"), ""))
        cartes.Add(New With {
            .k = "comptesbanque", .no = 6, .ico = "comptesbanque", .titre = T("Comptes bancaires", "Bank accounts", "Cuentas bancarias"), .src = nomSrc,
            .etat = If(nbCB = 0, "vide", "fait"),
            .liste = New Object() {
                Point(T("Lire les comptes de banque et de carte de crédit", "Read the bank and credit card accounts", "Leer las cuentas bancarias y de tarjeta de crédito"), EtatDe(nbCB > 0, False)),
                Point(T("Relever le solde de chaque compte à la date d'arrêté", "Note each account's balance at the cut-off date", "Anotar el saldo de cada cuenta a la fecha de corte"), EtatDe(nbCB > 0, False)),
                Point(T("Les confronter aux soldes de la balance", "Compare them with the trial balance", "Compararlos con la balanza"), EtatDe(nbCB > 0, False))},
            .puces = pCB, .n = nbCB, .unite = T("comptes", "accounts", "cuentas"), .extra = If(nbCB > 0, " · " & Montant(Dec(cb, "TotalSoldes")), ""),
            .bouton = New With {.t = T("Voir les soldes", "See the balances", "Ver los saldos"), .op = "page", .url = "ValiderSoldesBancaires.aspx", .actif = nbCB > 0},
            .voir = "ValiderSoldesBancaires.aspx",
            .pct = If(nbCB = 0, 0, 100),
            .dit = String.Format(T("{0} comptes bancaires et cartes de crédit lus.", "{0} bank accounts and credit cards read.", "{0} cuentas bancarias y tarjetas de crédito leídas."), nbCB)})

        ' ---- 11 : rapports de taxes déclarées (s0823, lecture) -----------------
        Dim rt As DataRow = Nothing
        Try
            rt = Rang0(Table(Lire("s0823GetRapportTaxes"), 0))
        Catch
        End Try
        Dim nbPeriodes As Integer = Ent(rt, "NbPeriodes"), nbAgences As Integer = Ent(rt, "NbAgences"), nbLignesRT As Integer = Ent(rt, "NbLignes")
        Dim pRT As New List(Of Object)
        If nbPeriodes > 0 Then pRT.Add(Puce(nbPeriodes & " " & T("périodes", "periods", "períodos"), "ok"))
        If nbAgences > 0 Then pRT.Add(Puce(nbAgences & " " & T("agences", "agencies", "agencias"), ""))
        If nbPeriodes > 0 Then pRT.Add(Puce(Txt(rt, "PeriodeDebut") & " → " & Txt(rt, "PeriodeFin"), ""))
        cartes.Add(New With {
            .k = "rapportstaxes", .no = 10, .ico = "rapportstaxes", .titre = T("Rapports de taxes", "Tax reports", "Informes de impuestos"), .src = nomSrc,
            .etat = If(nbPeriodes = 0, "vide", "fait"),
            .liste = New Object() {
                Point(T("Lire les déclarations de TPS et TVQ par période", "Read the GST and QST returns by period", "Leer las declaraciones de TPS y TVQ por período"), EtatDe(nbPeriodes > 0, False)),
                Point(T("Garder chaque ligne de la déclaration (101 à 217)", "Keep each line of the return (101 to 217)", "Conservar cada línea de la declaración (101 a 217)"), EtatDe(nbPeriodes > 0, False)),
                Point(T("Partir du bon solde à la première déclaration dans 60secondes", "Start from the right balance at the first return in 60secondes", "Partir del saldo correcto en la primera declaración en 60secondes"), EtatDe(False, nbPeriodes > 0))},
            .puces = pRT, .n = nbLignesRT, .unite = T("lignes de déclaration", "return lines", "líneas de declaración"), .extra = "",
            .bouton = New With {.t = T("Voir les déclarations", "See the returns", "Ver las declaraciones"), .op = "page", .url = "ValiderRapportTaxes.aspx", .actif = nbPeriodes > 0},
            .voir = "ValiderRapportTaxes.aspx",
            .pct = If(nbPeriodes = 0, 0, 100),
            .dit = String.Format(T("{0} périodes de déclaration de taxes lues.", "{0} tax return periods read.", "{0} períodos de declaración leídos."), nbPeriodes)})

        ' ---- 12 : paie (s0830, lecture) -----------------------------------------
        Dim pa As DataRow = Nothing
        Try
            pa = Rang0(Table(Lire("s0830GetPaie"), 0))
        Catch
        End Try
        Dim nbEmp As Integer = Ent(pa, "NbEmployes"), nbPaies As Integer = Ent(pa, "NbPaies"), nbAnoPaie As Integer = Ent(pa, "NbAnomalies")
        Dim pPaie As New List(Of Object)
        If nbEmp > 0 Then pPaie.Add(Puce(nbEmp & " " & T("employés", "employees", "empleados"), "ok"))
        If nbPaies > 0 Then pPaie.Add(Puce(nbPaies & " " & T("paies", "pays", "pagas") & " · " & T("brut", "gross", "bruto") & " " & Montant(Dec(pa, "TotalBrut")), ""))
        If nbAnoPaie > 0 Then pPaie.Add(Puce(nbAnoPaie & " " & T("anomalies", "issues", "anomalías"), "bad"))
        cartes.Add(New With {
            .k = "paie", .no = 11, .ico = "paie", .titre = T("Paie", "Payroll", "Nómina"), .src = nomSrc,
            .etat = If(nbEmp = 0 AndAlso nbPaies = 0, "vide", If(nbAnoPaie = 0, "fait", "afaire")),
            .liste = New Object() {
                Point(T("Lire les employés : poste, taux, vacances, dépôt direct", "Read the employees: position, rate, vacation, direct deposit", "Leer los empleados: puesto, tasa, vacaciones, depósito directo"), EtatDe(nbEmp > 0, False)),
                Point(T("Lire les paies et leurs retenues (impôts, RRQ, AE, RQAP)", "Read the pays and their deductions (taxes, QPP, EI, QPIP)", "Leer las pagas y sus retenciones (impuestos, RRQ, AE, RQAP)"), EtatDe(nbPaies > 0, False)),
                Point(T("Garder le cumul de l'année pour les feuillets", "Keep the year-to-date for the slips", "Conservar el acumulado del año para los comprobantes"), EtatDe(nbPaies > 0 AndAlso nbAnoPaie = 0, False)),
                Point(T("Signaler les paies dont le net ne balance pas", "Flag pays whose net does not balance", "Señalar las pagas cuyo neto no cuadra"), EtatDe(nbPaies > 0 AndAlso nbAnoPaie = 0, nbAnoPaie > 0))},
            .puces = pPaie, .n = nbPaies, .unite = T("paies", "pays", "pagas"), .extra = "",
            .bouton = New With {.t = T("Vérifier la paie", "Check the payroll", "Verificar la nómina"), .op = "page", .url = "ValiderPaie.aspx", .actif = nbEmp > 0 OrElse nbPaies > 0},
            .voir = "ValiderPaie.aspx",
            .pct = If(nbPaies = 0, 0, If(nbAnoPaie = 0, 100, 60)),
            .dit = If(nbAnoPaie > 0,
                      String.Format(T("{0} paies ont une anomalie à vérifier.", "{0} pays have an issue to check.", "{0} pagas tienen una anomalía por verificar."), nbAnoPaie),
                      String.Format(T("{0} employés et {1} paies lus.", "{0} employees and {1} pays read.", "{0} empleados y {1} pagas leídos."), nbEmp, nbPaies))})

        ' ---- 13 : fiche de la compagnie (T547 : l'état se lit dans 60secondes, s1165) ---
        Dim nbChamps As Integer = 0, nbDiff As Integer = 0, nbApp As Integer = 0
        Try
            Dim soc As DataTable = Table(Lire("s1165GetDonneesImportCarte", New SqlClient.SqlParameter("@Carte", "tiers")), 0)
            If soc IsNot Nothing Then
                For Each r As DataRow In soc.Rows
                    If Txt(r, "GroupeCode") <> "COMPAGNIE" Then Continue For
                    nbChamps += 1
                    Select Case Txt(r, "Etat")
                        Case "INSCRIT_FICHE" : nbApp += 1
                        Case "A_INSCRIRE" : nbDiff += 1
                    End Select
                Next
            End If
        Catch
        End Try
        ' ---- 1 : compagnie, clients et fournisseurs — une seule carte ------------
        ' Les trois se font d'eux-mêmes à l'arrivée au tableau (ArriveeAuTableau) :
        ' la fiche reprend les champs que QuickBooks donne autrement, les nouveaux
        ' clients et fournisseurs sont créés. La carte montre les trois chiffres.
        Dim fichesAFaire As Integer = cliNouveaux + fouNouveaux
        Dim errTiers As Integer = cliErr + fouErr
        Dim pS As New List(Of Object)
        If nbDiff > 0 Then pS.Add(Puce(nbDiff & " " & T("champs à inscrire", "fields to record", "campos por registrar"), "act"))
        If nbApp > 0 Then pS.Add(Puce(nbApp & " " & T("champs inscrits", "fields recorded", "campos registrados"), "ok"))
        If fichesAFaire > 0 Then pS.Add(Puce(fichesAFaire & " " & T("fiches à créer", "records to create", "fichas por crear"), "act"))
        If errTiers > 0 Then pS.Add(Puce(errTiers & " " & T("erreurs", "errors", "errores"), "bad"))
        Dim videTiers As Boolean = nbChamps = 0 AndAlso cliLignes = 0 AndAlso fouLignes = 0
        Dim faitTiers As Boolean = nbDiff = 0 AndAlso fichesAFaire = 0
        Dim boutonTiers As Object
        If fichesAFaire > 0 Then
            boutonTiers = New With {.t = String.Format(T("Créer {0} fiches", "Create {0} records", "Crear {0} fichas"), fichesAFaire), .op = "creerTiers", .url = "", .actif = True, .cache = False}
        Else
            boutonTiers = New With {.t = String.Format(T("Inscrire {0} champs", "Record {0} fields", "Registrar {0} campos"), nbDiff), .op = "inscrireFiche", .url = "", .actif = nbDiff > 0, .cache = nbDiff = 0}
        End If
        cartes.Add(New With {
            .k = "tiers", .no = 1, .ico = "tiers", .titre = T("Compagnie, clients et fournisseurs", "Company, customers and suppliers", "Compañía, clientes y proveedores"), .src = nomSrc,
            .etat = If(videTiers, "vide", If(faitTiers, "fait", "afaire")),
            .liste = New Object() {
                Point(T("Inscrire tous les champs de la fiche de la compagnie : nom, adresse, téléphone, courriel, devise…", "Record every company profile field: name, address, phone, email, currency…", "Registrar todos los campos de la ficha de la compañía: nombre, dirección, teléfono, correo, moneda…"), EtatDe(nbChamps > 0 AndAlso nbDiff = 0, nbDiff > 0)),
                Point(T("Créer les nouveaux clients et leur adresse", "Create the new customers and their address", "Crear los nuevos clientes y su dirección"), EtatDe(cliLignes > 0 AndAlso cliNouveaux = 0, cliCrees > 0)),
                Point(T("Créer les nouveaux fournisseurs et leur adresse", "Create the new suppliers and their address", "Crear los nuevos proveedores y su dirección"), EtatDe(fouLignes > 0 AndAlso fouNouveaux = 0, fouCrees > 0)),
                Point(T("N'en créer aucun en double", "Create none twice", "No crear ninguno en duplicado"), EtatDe(cliLignes + fouLignes > 0, False))},
            .puces = pS, .n = cliLignes + fouLignes, .unite = T("fiches", "records", "fichas"), .extra = "",
            .chiffres = New Object() {
                New With {.n = nbChamps, .t = T("champs de la fiche", "profile fields", "campos de la ficha"), .c = If(nbDiff = 0, "ok", "dec")},
                New With {.n = cliLignes, .t = T("clients", "customers", "clientes"), .c = If(cliNouveaux = 0, "ok", "dec")},
                New With {.n = fouLignes, .t = T("fournisseurs", "suppliers", "proveedores"), .c = If(fouNouveaux = 0, "ok", "dec")}},
            .bouton = boutonTiers,
            .voir = "ImportClients.aspx",
            .pct = If(videTiers, 0, If(faitTiers, 100, 60)),
            .dit = If(faitTiers,
                      String.Format(T("Fiche de la compagnie à jour, {0} clients et {1} fournisseurs repris.", "Company profile up to date, {0} customers and {1} suppliers brought in.", "Ficha de la compañía al día, {0} clientes y {1} proveedores importados."), cliLignes, fouLignes),
                      String.Format(T("{0} champs de la fiche et {1} fiches restent à reprendre.", "{0} profile fields and {1} records remain to bring in.", "Quedan {0} campos de la ficha y {1} fichas por importar."), nbDiff, fichesAFaire))})

        ' L'ordre affiché suit le numéro : 1 Compagnie, clients et fournisseurs,
        ' 2 Plan comptable, 3 Produits, 4 Factures, 5 Balance, 6 Comptes bancaires,
        ' 7 Encaissements et décaissements, 8 Rapprochement bancaire, 9 Codes et taux
        ' de taxe, 10 Rapports de taxes, 11 Paie (le calcul, lui, garde son ordre :
        ' le plan doit être lu avant les produits, les factures et la balance).
        Dim ordonnees As List(Of Object) = cartes.OrderBy(Function(c) CInt(c.GetType().GetProperty("no").GetValue(c))).ToList()

        Dim prep As DonneesEnPreparation = Preparation()
        Return New With {
            .cartes = ordonnees,
            .comptesDecides = decides, .comptesTotal = total, .aDecider = aDecider,
            .fichesCreees = fichesCreees, .facturesBrouillon = docCrees,
            .balanceEquilibree = equilibree, .balanceTotal = If(nbBal > 0, Montant(debit), ""),
            .ressources = If(prep Is Nothing, 0, prep.ressources), .enregistrements = If(prep Is Nothing, 0, prep.nb),
            .bascule = Bascule, .basculeSource = Not String.IsNullOrEmpty(Bascule) AndAlso Bascule = DateProposee()}
    End Function

    Private Function NomSource() As String
        Dim nom As String
        Select Case Logiciel
            Case "qbo" : nom = "QuickBooks Online"
            Case "xero" : nom = "Xero"
            Case "sagebca" : nom = "Sage"
            Case "fresh" : nom = "FreshBooks"
            Case "wave" : nom = "Wave"
            Case "zoho" : nom = "Zoho Books"
            Case Else : nom = T("Votre logiciel", "Your software", "Su software")
        End Select
        Return nom & ", " & If(Mode = "fichier", T("par fichiers", "by files", "por archivos"), T("en direct", "live", "en directo"))
    End Function

    ''' <summary>Ce que compte une carte de fiches : « 172 clients », « 138 fournisseurs », « 214 produits ».</summary>
    Private Function UniteFiches(k As String) As String
        Select Case k
            Case "clients" : Return T("clients", "customers", "clientes")
            Case "fournisseurs" : Return T("fournisseurs", "suppliers", "proveedores")
            Case Else : Return T("produits et services", "products and services", "productos y servicios")
        End Select
    End Function

    ''' <summary>Le plan comptable est-il terminé : tout décidé (s0758), plus rien à créer (s0766) ?</summary>
    Private Function PlanTermine() As Boolean
        Try
            Dim st As DataRow = Rang0(Table(Lire("s0758StatsCorrespondance"), 0))
            Dim t0 As DataTable = Table(Lire("s0766GetAAppliquer"), 0)
            Return Ent(st, "Total") > 0 AndAlso Ent(st, "ADecider") = 0 AndAlso (t0 Is Nothing OrElse t0.Rows.Count = 0)
        Catch
            Return False
        End Try
    End Function

    ''' <summary>Cartes 1, 2 et 5 : crée les nouvelles fiches du dernier fichier (s0774, comme ImportDonnees.ascx).</summary>
    Private Function CreerFiches(typeImport As String) As Object
        If Array.IndexOf({"Client", "Fournisseur", "Produit"}, typeImport) < 0 Then
            Return New With {.ok = False, .erreur = T("Type inconnu.", "Unknown type.", "Tipo desconocido.")}
        End If
        If typeImport = "Produit" AndAlso Not PlanTermine() Then
            Return New With {.ok = False, .erreur = T("Terminez d'abord le plan comptable : les comptes de vente et d'achat des produits doivent exister.", "Finish the chart of accounts first: the products' sales and purchase accounts must exist.", "Termine primero el plan contable: las cuentas de venta y compra de los productos deben existir.")}
        End If
        Dim fid As Integer = 0
        FichierImport(typeImport, fid)
        If fid = 0 Then Return New With {.ok = False, .erreur = T("Rien en préparation pour ce type.", "Nothing in preparation for this type.", "Nada en preparación para este tipo.")}

        Dim r As DataRow = Rang0(Table(Lire("s0774AppliquerImportFichier", New SqlClient.SqlParameter("@ImportFileId", fid)), 0))
        Dim msg As String = String.Format(T("{0} créés, {1} écartés, {2} erreurs.", "{0} created, {1} skipped, {2} errors.", "{0} creados, {1} descartados, {2} errores."),
                                          Ent(r, "Migrated"), Ent(r, "Skipped"), Ent(r, "Errors"))
        Return New With {.ok = True, .message = msg, .tableau = Tableau()}
    End Function

    ''' <summary>
    ''' Carte 4 : l'écriture d'ouverture tirée de la balance (s1025, T401), au
    ''' journal OD, datée de la date de début de la comptabilité, en brouillon. Le dernier jeu de
    ''' résultats est le statut ; l'avant-dernier, les lignes qui bloquent.
    ''' </summary>
    Private Function SoldesOuverture(creer As Boolean) As DataSet
        Dim d As Date
        Dim bascule As Object = DBNull.Value
        If Date.TryParseExact(Bascule, "yyyy-MM-dd", CultureInfo.InvariantCulture, DateTimeStyles.None, d) Then bascule = d
        Return Lire("s1025SoldesOuverture",
                    New SqlClient.SqlParameter("@DateBascule", bascule),
                    New SqlClient.SqlParameter("@UserId", UserId),
                    New SqlClient.SqlParameter("@Creer", creer))
    End Function

    ''' <summary>
    ''' Vrai si la balance en préparation est une balance d'OUVERTURE : arrêtée avant
    ''' la date de début (le « … au AAAA-MM-JJ » de son nom). Arrêtée à la date de
    ''' début ou après — du début de l'exercice à aujourd'hui —, c'est un contrôle :
    ''' en tirer des soldes d'ouverture compterait deux fois les opérations reprises.
    ''' </summary>
    Private Function BalanceDOuverture(bal As DataTable, ByRef fin As String) As Boolean
        fin = ""
        For Each r As DataRow In bal.Rows
            Dim m = System.Text.RegularExpressions.Regex.Match(Txt(r, "NomFichier"), "au (\d{4}-\d{2}-\d{2})\s*$")
            If m.Success Then fin = m.Groups(1).Value : Exit For
        Next
        Dim dFin As Date, dDebut As Date
        If fin = "" OrElse Not Date.TryParseExact(fin, "yyyy-MM-dd", CultureInfo.InvariantCulture, DateTimeStyles.None, dFin) Then Return True
        If Not Date.TryParseExact(Bascule, "yyyy-MM-dd", CultureInfo.InvariantCulture, DateTimeStyles.None, dDebut) Then
            If Not Date.TryParseExact(DebutExercice(), "yyyy-MM-dd", CultureInfo.InvariantCulture, DateTimeStyles.None, dDebut) Then Return True
        End If
        Return dFin < dDebut
    End Function

    Private Function CreerOuverture() As Object
        Dim balO As DataTable = Nothing, finO As String = ""
        Try
            balO = Table(Lire("s0770GetBalanceVerification"), 0)
        Catch
        End Try
        Dim sourceOuv As Boolean = False
        Try
            Dim dsV As DataSet = SoldesOuverture(False)
            sourceOuv = Txt(Rang0(Table(dsV, dsV.Tables.Count - 1)), "SourceBalance") = "OUVERTURE"
        Catch
        End Try
        If Not sourceOuv AndAlso balO IsNot Nothing AndAlso balO.Rows.Count > 0 AndAlso Not BalanceDOuverture(balO, finO) Then
            Return New With {.ok = False, .erreur = String.Format(T("La balance va jusqu'au {0} : c'est un contrôle, pas une balance d'ouverture. Les opérations de l'exercice sont reprises une à une.", "The trial balance runs to {0}: it is a control, not an opening balance. The year's transactions are brought over one by one.", "La balanza va hasta el {0}: es un control, no una balanza de apertura. Las operaciones del ejercicio se retoman una a una."), finO)}
        End If
        If Not PlanTermine() Then
            Return New With {.ok = False, .erreur = T("Terminez d'abord le plan comptable : chaque solde d'ouverture doit tomber sur le compte décidé.", "Finish the chart of accounts first: each opening balance must land on the decided account.", "Termine primero el plan contable: cada saldo de apertura debe caer en la cuenta decidida.")}
        End If
        Dim ds As DataSet = SoldesOuverture(True)
        Dim r As DataRow = Rang0(Table(ds, ds.Tables.Count - 1))
        Dim statut As String = Txt(r, "Statut")
        If statut <> "CREE" AndAlso statut <> "REFAITE" Then
            Return New With {.ok = False, .erreur = If(Txt(r, "Message") <> "", Txt(r, "Message"), T("L'écriture d'ouverture n'a pas pu être créée.", "The opening entry could not be created.", "No se pudo crear el asiento de apertura."))}
        End If
        Return New With {.ok = True, .message = Txt(r, "Message"), .tableau = Tableau()}
    End Function

    ''' <summary>Carte 6 : crée en brouillon les factures prêtes (s0785, comme ValiderFactures.aspx).</summary>
    ''' <summary>
    ''' Crée en brouillon (s0785) toutes les factures prêtes : nouvelles, statut OK,
    ''' tiers retrouvé. Les tiers sont d'abord résolus (s0855), pour que les clients
    ''' et fournisseurs créés depuis le dernier passage comptent. Nothing si aucune.
    ''' </summary>
    Private Function CreerFacturesPretes() As DataRow
        ' TPS et TVQ d'abord (s0794, où le total de taxes de la source fait foi
        ' quand elle est cohérente — T409), puis tiers, comptes et produits.
        ' Les pièces écartées comme doublons sur leur seul numéro (avant T439) : une
        ' dépense QuickBooks porte souvent le libellé d'une autre (T442).
        Try
            Lire("s1076RouvrirFauxDoublonsImport")
        Catch
        End Try
        Try
            Lire("s0794RepartirTaxesImport")
        Catch
        End Try
        Lire("s0855ResoudreDocumentsImport")
        ' Les pièces fournisseur sans aucun fournisseur dans la source vont à
        ' « Fournisseurs divers » (T410) — après s0855, qui remettrait leur tiers à vide.
        Try
            Lire("s1032AttribuerFournisseurDivers")
        Catch
        End Try
        Dim ids As New List(Of String)
        Dim docs As DataTable = Table(Lire("s0782GetDocumentsImport"), 0)
        If docs IsNot Nothing Then
            For Each r As DataRow In docs.Rows
                If IsDBNull(r("DocumentId")) AndAlso Txt(r, "Statut") = "OK" AndAlso Not IsDBNull(r("PartyGUID")) Then ids.Add(Txt(r, "Id"))
            Next
        End If
        If ids.Count = 0 Then Return Nothing
        Dim rCrees As DataRow = Rang0(Table(Lire("s0785CreerDocumentsDepuisImport",
                                New SqlClient.SqlParameter("@Ids", String.Join(",", ids)),
                                New SqlClient.SqlParameter("@UserId", UserId)), 0))
        AssignerCodesTaxe()   ' T554 : avant la comptabilisation (part non récupérable des codes)
        ' Une facture reprise n'est pas un brouillon : elle entre aussitôt au grand
        ' livre (demande du 2026-12-02). Celles qui échouent gardent leur raison.
        Comptabiliser()
        Return rCrees
    End Function

    ''' <summary>Le bilan de la dernière comptabilisation (s1072) : NbComptabilises, NbEchecs.</summary>
    Private _compta As DataRow
    ''' <summary>Les refus de la dernière comptabilisation : DocumentId, Numero, Motif.</summary>
    Private _refus As DataTable

    Private Sub Comptabiliser()
        Dim ds As DataSet = ApideckExtraction.ComptabiliserImport(Company, UserId)
        _compta = Rang0(Table(ds, ds.Tables.Count - 1))
        _refus = Table(ds, ds.Tables.Count - 2)
        ' Les factures au grand livre, leurs paiements suivent (T441) : sans eux,
        ' les comptes clients et fournisseurs garderaient tout ce qui a été réglé.
        Try
            InscrireReglements()
        Catch
        End Try
    End Sub

    ''' <summary>Le bilan de la dernière reprise des paiements (s1074) : NbCrees, NbEchecs…</summary>
    Private _regl As DataRow
    ''' <summary>Les refus de la dernière reprise des paiements : PaiementId, Reference, Motif.</summary>
    Private _reglRefus As DataTable

    ''' <summary>Le bilan de la dernière reprise des autres opérations (s1075).</summary>
    Private _ops As DataRow
    ''' <summary>Les refus de la dernière reprise des opérations : Operation, Motif.</summary>
    Private _opsRefus As DataTable

    ''' <summary>
    ''' Les paiements (s1074), puis les autres opérations du grand livre de la
    ''' source et le compte payeur des dépenses (s1075, T442).
    ''' </summary>
    Private Sub InscrireReglements()
        Dim ds As DataSet = ApideckExtraction.ReprendreReglementsImport(Company, UserId)
        _regl = Rang0(Table(ds, ds.Tables.Count - 1))
        _reglRefus = Table(ds, ds.Tables.Count - 2)
        Dim dsO As DataSet = ApideckExtraction.ReprendreOperationsImport(Company, UserId)
        _ops = Rang0(Table(dsO, dsO.Tables.Count - 1))
        _opsRefus = Table(dsO, dsO.Tables.Count - 2)
    End Sub

    ''' <summary>La phrase du bilan des paiements inscrits, avec le premier motif de refus.</summary>
    Private Function PhraseReglements() As String
        Return (PhrasePaiements() & " " & PhraseOperations()).Trim()
    End Function

    ''' <summary>La phrase du bilan des autres opérations, avec le premier motif de refus.</summary>
    Private Function PhraseOperations() As String
        If _ops Is Nothing Then Return ""
        Dim faits As Integer = Ent(_ops, "NbCrees"), ko As Integer = Ent(_ops, "NbEchecs"), dep As Integer = Ent(_ops, "NbDepensesCorrigees")
        Dim phrase As String = ""
        If faits > 0 Then phrase = String.Format(T("{0} autres opérations inscrites (dépôts, virements, écritures de journal…).", "{0} other operations recorded (deposits, transfers, journal entries…).", "{0} otras operaciones registradas (depósitos, transferencias, asientos de diario…)."), faits)
        If dep > 0 Then phrase &= " " & String.Format(T("{0} dépenses portées à leur compte payeur.", "{0} expenses moved to their paying account.", "{0} gastos llevados a su cuenta pagadora."), dep)
        If ko > 0 Then
            phrase &= " " & String.Format(T("{0} opérations non inscrites", "{0} operations not recorded", "{0} operaciones no registradas"), ko)
            If _opsRefus IsNot Nothing AndAlso _opsRefus.Rows.Count > 0 Then
                phrase &= String.Format(T(" — par exemple {0} : {1}", " — for example {0}: {1}", " — por ejemplo {0}: {1}"), Txt(_opsRefus.Rows(0), "Operation"), Txt(_opsRefus.Rows(0), "Motif"))
            End If
            phrase &= "."
        End If
        Return phrase.Trim()
    End Function

    ''' <summary>La phrase du bilan des paiements inscrits, avec le premier motif de refus.</summary>
    Private Function PhrasePaiements() As String
        If _regl Is Nothing Then Return ""
        Dim faits As Integer = Ent(_regl, "NbCrees"), ko As Integer = Ent(_regl, "NbEchecs")
        If faits = 0 AndAlso ko = 0 Then Return ""
        Dim phrase As String = String.Format(T("{0} paiements inscrits au grand livre.", "{0} payments recorded in the general ledger.", "{0} pagos registrados en el libro mayor."), faits)
        If ko > 0 Then
            phrase &= " " & String.Format(T("{0} non inscrits", "{0} not recorded", "{0} no registrados"), ko)
            If _reglRefus IsNot Nothing AndAlso _reglRefus.Rows.Count > 0 Then
                phrase &= String.Format(T(" — par exemple {0} : {1}", " — for example {0}: {1}", " — por ejemplo {0}: {1}"), Txt(_reglRefus.Rows(0), "Reference"), Txt(_reglRefus.Rows(0), "Motif"))
            End If
            phrase &= "."
        End If
        Return phrase
    End Function

    Private Function ReprendreReglements() As Object
        InscrireReglements()
        Return New With {.ok = True, .message = PhraseReglements(), .tableau = Tableau()}
    End Function

    ''' <summary>Les factures de la reprise encore non comptabilisées (s1072 @Compter).</summary>
    ''' <summary>
    ''' Les documents laissés en brouillon parce qu'ils sont datés après la fin de
    ''' l'exercice (T446), et cette fin ; lus avec <see cref="NbNonComptabilisees"/>.
    ''' </summary>
    Private _apresFin As Integer
    Private _finExercice As Date?
    ''' <summary>Les documents d'avant le début de l'exercice (T536), déjà dans les soldes d'ouverture, et ce début.</summary>
    Private _avantDebut As Integer
    Private _debutExercice As Date?

    ''' <summary>Sous-total + TPS + TVQ = total, au cent : la condition de s0785 pour créer la pièce.</summary>
    Private Shared Function PieceBalance(r As DataRow) As Boolean
        If IsDBNull(r("Total")) Then Return True
        Dim total As Decimal = Dec(r, "Total")
        Dim sousTotal As Decimal = If(IsDBNull(r("SousTotal")), total, Dec(r, "SousTotal"))
        Return Math.Abs(sousTotal + Dec(r, "TPS") + Dec(r, "TVQ") - total) <= 0.01D
    End Function

    Private Function JourLisible(d As Date?) As String
        If Not d.HasValue Then Return ""
        Dim jour As String = d.Value.ToString("d MMMM yyyy", CultureInfo.GetCultureInfo(If(CurrentLang = "en", "en-CA", If(CurrentLang = "es", "es-ES", "fr-CA"))))
        If d.Value.Day = 1 AndAlso CurrentLang <> "en" AndAlso CurrentLang <> "es" Then jour = "1er" & jour.Substring(1)
        Return jour
    End Function

    ''' <summary>
    ''' L'aide de la carte 4 (T536) : ce qui reste à faire en ce moment, puis ce que
    ''' fait chaque opération et ce que veulent dire les pastilles.
    ''' </summary>
    Private Function AideFactures(prets As Integer, nonCompta As Integer, aCorriger As Integer, desequil As Integer, sansTiers As Integer,
                                  pretACreer As Boolean, raisons As Dictionary(Of String, Integer), exDesequil As DataRow) As Object
        Dim reste As New List(Of String)
        If prets > 0 AndAlso Not pretACreer Then
            reste.Add(String.Format(T("{0} factures attendent la fin du plan comptable (carte 2) et la création des produits.", "{0} invoices wait for the chart of accounts (card 2) and the products to be finished.", "{0} facturas esperan el fin del plan contable (tarjeta 2) y la creación de los productos."), prets))
        ElseIf prets > 0 Then
            reste.Add(String.Format(T("{0} factures sont prêtes : cliquez sur « Créer et comptabiliser ».", "{0} invoices are ready: click ""Create and post"".", "{0} facturas están listas: haga clic en «Crear y contabilizar»."), prets))
        End If
        If nonCompta > 0 Then reste.Add(String.Format(T("{0} factures sont créées mais pas encore au grand livre. Voyez l'exemple ci-dessous, puis cliquez sur « Comptabiliser ».", "{0} invoices are created but not in the general ledger yet. See the example below, then click ""Post"".", "{0} facturas están creadas pero aún no en el libro mayor. Vea el ejemplo de abajo y haga clic en «Contabilizar»."), nonCompta))
        If sansTiers > 0 Then reste.Add(String.Format(T("{0} factures n'ont pas encore de client ou de fournisseur : créez-les d'abord.", "{0} invoices have no customer or supplier yet: create them first.", "{0} facturas aún no tienen cliente o proveedor: créelos primero."), sansTiers))
        If desequil > 0 Then reste.Add(String.Format(T("{0} factures ne balancent pas : sous-total + TPS + TVQ ne donnent pas le total. Corrigez-les dans QuickBooks, puis relancez l'extraction.", "{0} invoices do not balance: subtotal + GST + QST do not give the total. Fix them in QuickBooks, then run the extraction again.", "{0} facturas no cuadran: subtotal + TPS + TVQ no dan el total. Corríjalas en QuickBooks y vuelva a lanzar la extracción."), desequil))
        If aCorriger - desequil > 0 Then reste.Add(String.Format(T("{0} factures sont à corriger dans la source.", "{0} invoices must be fixed in the source.", "{0} facturas deben corregirse en el origen."), aCorriger - desequil))
        If aCorriger > desequil Then
            For Each k In raisons.OrderByDescending(Function(x) x.Value).Take(4)
                reste.Add("• " & k.Value & " × " & k.Key)
            Next
        End If
        Return New With {
            .titre = T("Comprendre cette étape", "Understand this step", "Entender este paso"),
            .resteTitre = T("Ce qui reste à faire", "What is left to do", "Lo que queda por hacer"),
            .reste = reste,
            .exTitre = T("Pourquoi une facture attend : un exemple", "Why an invoice is waiting: an example", "Por qué espera una factura: un ejemplo"),
            .exPourquoi = T("Pourquoi :", "Why:", "Por qué:"),
            .exFaire = T("Quoi faire :", "What to do:", "Qué hacer:"),
            .exemples = ExemplesFactures(nonCompta, exDesequil),
            .points = New Object() {
                New With {.t = T("Répartir TPS et TVQ", "Split GST and QST", "Repartir TPS y TVQ"),
                          .d = T("QuickBooks donne souvent un seul montant de taxes. 60secondes le sépare en TPS (5 %) et TVQ (9,975 %) d'après le code de taxe de chaque ligne. Une dépense saisie taxes incluses est ramenée à son montant hors taxes.", "QuickBooks often gives a single tax amount. 60secondes splits it into GST (5%) and QST (9.975%) from each line's tax code. An expense entered tax included is brought back to its amount before tax.", "QuickBooks suele dar un solo importe de impuestos. 60secondes lo separa en TPS (5 %) y TVQ (9,975 %) según el código de cada línea. Un gasto con impuestos incluidos vuelve a su importe sin impuestos.")},
                New With {.t = T("Créer", "Create", "Crear"),
                          .d = T("Chaque facture, crédit ou dépense de QuickBooks devient un document dans 60secondes, avec son client ou son fournisseur et ses lignes.", "Each QuickBooks invoice, credit or expense becomes a document in 60secondes, with its customer or supplier and its lines.", "Cada factura, crédito o gasto de QuickBooks se convierte en un documento en 60secondes, con su cliente o proveedor y sus líneas.")},
                New With {.t = T("Comptabiliser", "Post", "Contabilizar"),
                          .d = T("L'écriture du document entre au grand livre, aux comptes que vous avez liés ou créés. Ses paiements suivent. Un compte marqué « Ignorer » ne reçoit rien : la facture qui l'utilise attend que vous le liiez ou le créiez.", "The document's entry goes to the general ledger, in the accounts you linked or created. Its payments follow. An account marked ""Ignore"" receives nothing: an invoice that uses it waits until you link or create it.", "El asiento del documento entra en el libro mayor, en las cuentas que vinculó o creó. Sus pagos siguen. Una cuenta marcada «Ignorar» no recibe nada: la factura que la usa espera a que la vincule o la cree.")},
                New With {.t = T("Factures hors de l'exercice", "Invoices outside the fiscal year", "Facturas fuera del ejercicio"),
                          .d = T("Avant le début : elles sont déjà comptées dans les soldes d'ouverture. Après la fin : elles attendent l'exercice suivant. Dans les deux cas, elles restent en brouillon et n'empêchent pas de terminer l'étape.", "Before the start: they are already counted in the opening balances. After the end: they wait for the next fiscal year. Either way, they stay as drafts and do not keep the step from finishing.", "Antes del inicio: ya están en los saldos de apertura. Después del fin: esperan el ejercicio siguiente. En ambos casos quedan en borrador y no impiden terminar el paso.")}}}
    End Function

    ''' <summary>
    ''' Les exemples de l'aide de la carte 4 (T539) : une vraie facture par cause, avec
    ''' ce qui la retient aujourd'hui (s1163) et quoi faire. Trois causes au plus, et toujours celles qui sont prêtes.
    ''' </summary>
    Private Function ExemplesFactures(nonCompta As Integer, exDesequil As DataRow) As List(Of Object)
        Dim liste As New List(Of Object)
        Try
            Dim causes As DataTable = If(nonCompta > 0, Table(Lire("s1163GetFacturesRetenues"), 0), Nothing)
            If causes IsNot Nothing Then
                For Each r As DataRow In causes.Rows
                    If liste.Count >= 3 AndAlso Txt(r, "Cause") <> "PRETE" Then Continue For
                    Dim x As String() = RaisonRetenue(r)
                    liste.Add(Exemple(r, "Jour", Ent(r, "Nb"), x(0), x(1), x(2) = "1"))
                Next
            End If
            If exDesequil IsNot Nothing AndAlso liste.Count < 3 Then
                liste.Add(Exemple(exDesequil, "DateDocument", 0,
                    String.Format(T("Ses montants ne balancent pas : {0} + TPS {1} + TVQ {2} ne donnent pas {3}.", "Its amounts do not balance: {0} + GST {1} + QST {2} do not give {3}.", "Sus importes no cuadran: {0} + TPS {1} + TVQ {2} no dan {3}."),
                                  Montant(If(IsDBNull(exDesequil("SousTotal")), Dec(exDesequil, "Total"), Dec(exDesequil, "SousTotal"))), Montant(Dec(exDesequil, "TPS")), Montant(Dec(exDesequil, "TVQ")), Montant(Dec(exDesequil, "Total"))),
                    T("Corrigez-la dans QuickBooks, puis relancez l'extraction.", "Fix it in QuickBooks, then run the extraction again.", "Corríjala en QuickBooks y vuelva a lanzar la extracción."), False))
            End If
        Catch ex As Exception
            System.Diagnostics.Trace.TraceError("Exemples de l'aide des factures : " & ex.ToString())
        End Try
        Return liste
    End Function

    Private Function Exemple(r As DataRow, colDate As String, nb As Integer, pourquoi As String, faire As String, versComptes As Boolean) As Object
        Dim genre As String = GenreDocument(Ent(r, "DocumentTypeId"))
        Dim morceaux As New List(Of String)
        If Txt(r, "TiersNom").Trim() <> "" Then morceaux.Add(Txt(r, "TiersNom").Trim())
        If Not IsDBNull(r(colDate)) Then morceaux.Add(JourLisible(Convert.ToDateTime(r(colDate))))
        If Not IsDBNull(r("Total")) Then morceaux.Add(Montant(Dec(r, "Total")))
        Return New With {
            .t = genre & If(Txt(r, "Numero").Trim() = "", "", " " & String.Format(T("« {0} »", """{0}""", "«{0}»"), Txt(r, "Numero").Trim())),
            .d = String.Join(" · ", morceaux),
            .nb = If(nb > 1, String.Format(T("{0} factures dans ce cas", "{0} invoices in this case", "{0} facturas en este caso"), nb), ""),
            .pourquoi = pourquoi, .faire = faire,
            .url = If(versComptes, "CorrespondanceComptes.aspx", ""),
            .lien = T("Ouvrir la correspondance des comptes", "Open the account matching", "Abrir la correspondencia de cuentas")}
    End Function

    ''' <summary>(T541) Pourquoi un document de la reprise reste non comptabilisé (cause de s1163), quoi faire, et si le lien vers la correspondance des comptes aide : {pourquoi, faire, "1"/"0"}.</summary>
    Private Function RaisonRetenue(r As DataRow) As String()
        Dim detail As String = Txt(r, "Detail").Trim()
        Dim pourquoi As String, faire As String, versComptes As Boolean = False
        Select Case Txt(r, "Cause")
            Case "IGNORE", "COMPTE"
                If Txt(r, "Cause") = "IGNORE" Then
                    pourquoi = String.Format(T("Une ligne de {0} vise le compte « {1} » de QuickBooks, marqué « Ignorer » : elle n'a nulle part où aller au grand livre.", "A {0} line uses the QuickBooks account ""{1}"", marked ""Ignore"": it has nowhere to go in the general ledger.", "Una línea de {0} usa la cuenta «{1}» de QuickBooks, marcada «Ignorar»: no tiene destino en el libro mayor."), Montant(Dec(r, "MontantLigne")), detail)
                Else
                    pourquoi = String.Format(T("Une ligne de {0} vise le compte « {1} » de QuickBooks, qui n'est encore lié à aucun compte de 60secondes.", "A {0} line uses the QuickBooks account ""{1}"", not linked to any 60secondes account yet.", "Una línea de {0} usa la cuenta «{1}» de QuickBooks, aún no vinculada a ninguna cuenta de 60secondes."), Montant(Dec(r, "MontantLigne")), detail)
                End If
                faire = T("Liez ce compte à un compte de 60secondes, ou créez-le. Revenez ici, puis cliquez sur « Comptabiliser ».", "Link this account to a 60secondes account, or create it. Come back here, then click ""Post"".", "Vincule esta cuenta a una de 60secondes, o créela. Vuelva aquí y haga clic en «Contabilizar».")
                versComptes = True
            Case "SANS_COMPTE"
                pourquoi = String.Format(T("Une ligne de {0} n'a aucun compte dans QuickBooks.", "A {0} line has no account in QuickBooks.", "Una línea de {0} no tiene ninguna cuenta en QuickBooks."), Montant(Dec(r, "MontantLigne")))
                faire = T("Donnez un compte à cette ligne dans QuickBooks, puis relancez l'extraction.", "Give this line an account in QuickBooks, then run the extraction again.", "Asigne una cuenta a esta línea en QuickBooks y vuelva a lanzar la extracción.")
            Case "PERIODE"
                Dim debut As Date
                If Date.TryParseExact(detail, "yyyy-MM-dd", CultureInfo.InvariantCulture, DateTimeStyles.None, debut) AndAlso Convert.ToDateTime(r("Jour")) < debut Then
                    pourquoi = String.Format(T("Sa date précède votre exercice, qui commence le {0}. La reprise, elle, commence le {1}.", "Its date is before your fiscal year, which starts on {0}. The migration itself starts on {1}.", "Su fecha es anterior a su ejercicio, que empieza el {0}. La migración, en cambio, empieza el {1}."), JourLisible(debut), JourLisible(_debutExercice))
                    faire = String.Format(T("Si votre exercice commence bien le {0}, cliquez sur « Prendre le {0} comme début de l'exercice » dans la carte : l'import est refait avec cette date, et la facture est alors déjà comptée dans les soldes d'ouverture. Rien n'est changé dans la source. Sinon, corrigez l'exercice.", "If your fiscal year does start on {0}, click ""Use {0} as the fiscal year start"" in the card: the import is run again with that date, and the invoice is then already counted in the opening balances. Nothing is changed in the source. Otherwise, correct the fiscal year.", "Si su ejercicio empieza realmente el {0}, haga clic en «Tomar el {0} como inicio del ejercicio» en la tarjeta: la importación se repite con esa fecha, y la factura ya queda contada en los saldos de apertura. No se cambia nada en el origen. Si no, corrija el ejercicio."), JourLisible(debut))
                Else
                    pourquoi = T("Aucune période comptable ouverte ne couvre sa date.", "No open accounting period covers its date.", "Ningún período contable abierto cubre su fecha.")
                    faire = T("Ouvrez la période de ce mois, puis cliquez sur « Comptabiliser ».", "Open that month's period, then click ""Post"".", "Abra el período de ese mes y haga clic en «Contabilizar».")
                End If
            Case "PRETE"
                pourquoi = T("Plus rien ne la retient : il reste seulement à la mettre au grand livre.", "Nothing holds it back any more: it only remains to post it to the general ledger.", "Ya nada la retiene: solo falta pasarla al libro mayor.")
                faire = T("Cliquez sur « Comptabiliser » dans la carte.", "Click ""Post"" in the card.", "Haga clic en «Contabilizar» en la tarjeta.")
            Case Else
                If detail.Contains("débit et crédit") Then
                    pourquoi = T("Au dernier essai, son écriture ne balançait pas : le débit et le crédit diffèrent, souvent d'un cent à cause de l'arrondi des taxes.", "On the last try, its entry did not balance: debit and credit differ, often by a cent because of tax rounding.", "En el último intento, su asiento no cuadraba: el débito y el crédito difieren, a menudo por un centavo debido al redondeo de los impuestos.")
                ElseIf detail.Contains("Total TTC = 0") Then
                    pourquoi = T("Son total est de 0 $ : une ligne de la pièce (souvent un remboursement sur la carte de crédit) annule son montant. La comptabilisation refusait ces pièces ; elle les accepte maintenant, sans ligne fournisseur ou client.", "Its total is $0: one of its lines (often a refund on the credit card) cancels its amount. Posting used to refuse such documents; it now accepts them, with no supplier or customer line.", "Su total es de 0 $: una de sus líneas (a menudo un reembolso en la tarjeta de crédito) anula su importe. La contabilización rechazaba estos documentos; ahora los acepta, sin línea de proveedor o cliente.")
                    faire = T("Cliquez de nouveau sur « Comptabiliser » dans la carte.", "Click ""Post"" in the card again.", "Haga clic de nuevo en «Contabilizar» en la tarjeta.")
                    Return New String() {pourquoi, faire, "0"}
                Else
                    pourquoi = T("Au dernier essai : ", "On the last try: ", "En el último intento: ") & detail
                End If
                faire = T("Cliquez de nouveau sur « Comptabiliser ». Si elle est encore refusée, vérifiez ses montants et ses taxes dans QuickBooks.", "Click ""Post"" again. If it is refused again, check its amounts and taxes in QuickBooks.", "Haga clic de nuevo en «Contabilizar». Si vuelve a rechazarse, verifique sus importes e impuestos en QuickBooks.")
        End Select
        Return New String() {pourquoi, faire, If(versComptes, "1", "0")}
    End Function

    Private Function GenreDocument(typeId As Integer) As String
        Select Case typeId
            Case 1 : Return T("Facture client", "Customer invoice", "Factura de cliente")
            Case 2 : Return T("Facture fournisseur", "Supplier invoice", "Factura de proveedor")
            Case 3 : Return T("Crédit client", "Customer credit", "Crédito de cliente")
            Case 4 : Return T("Crédit fournisseur", "Supplier credit", "Crédito de proveedor")
            Case Else : Return T("Dépense", "Expense", "Gasto")
        End Select
    End Function

    ''' <summary>
    ''' (T541) Tous les documents de la reprise encore non comptabilisés (s1163 @Tous = 1),
    ''' pour la fenêtre « Voir les documents non comptabilisés » de la carte 4 : genre,
    ''' numéro, tiers, date, montant, raison et quoi faire, lien vers la pièce.
    ''' </summary>
    Private Function ListeNonComptabilises() As Object
        NbNonComptabilisees()   ' lit le début d'exercice (_debutExercice), utilisé par la raison « PERIODE »
        Dim docs As New List(Of Object)
        Dim tb As DataTable = Table(Lire("s1163GetFacturesRetenues", New SqlClient.SqlParameter("@Tous", True)), 0)
        If tb IsNot Nothing Then
            For Each r As DataRow In tb.Rows
                Dim x As String() = RaisonRetenue(r)
                Dim typeId As Integer = Ent(r, "DocumentTypeId")
                Dim client As Boolean = (typeId = 1 OrElse typeId = 3)
                docs.Add(New With {
                    .genre = GenreDocument(typeId),
                    .no = Txt(r, "Numero").Trim(),
                    .tiers = Txt(r, "TiersNom").Trim(),
                    .jour = If(IsDBNull(r("Jour")), "", JourLisible(Convert.ToDateTime(r("Jour")))),
                    .montant = If(IsDBNull(r("Total")), "", Montant(Dec(r, "Total"))),
                    .pourquoi = x(0), .faire = x(1),
                    .comptes = (x(2) = "1"),
                    .url = If(client, "wbfInvoiceEdit.aspx?Id=", "wbfSupplierInvoinceEdit.aspx?Id=") & Ent(r, "DocumentId")})
            Next
        End If
        Return New With {.ok = True, .docs = docs,
            .titre = String.Format(T("{0} documents non comptabilisés", "{0} documents not posted", "{0} documentos no contabilizados"), docs.Count),
            .sous = T("Factures et crédits de la reprise créés dans 60secondes, mais pas encore au grand livre.", "Migrated invoices and credits created in 60secondes but not yet in the general ledger.", "Facturas y créditos de la migración creados en 60secondes, pero aún no en el libro mayor."),
            .colDoc = T("Document", "Document", "Documento"), .colTiers = T("Tiers", "Party", "Tercero"), .colDate = T("Date", "Date", "Fecha"),
            .colMontant = T("Montant", "Amount", "Importe"), .colRaison = T("Pourquoi, et quoi faire", "Why, and what to do", "Por qué, y qué hacer"),
            .ouvrir = T("Ouvrir", "Open", "Abrir"), .lienComptes = T("Correspondance des comptes", "Account matching", "Correspondencia de cuentas"),
            .vide = T("Tous les documents de la reprise sont comptabilisés.", "All migrated documents are posted.", "Todos los documentos de la migración están contabilizados."),
            .fermer = T("Fermer", "Close", "Cerrar")}
    End Function

    ''' <summary>
    ''' (T546) « Voir les données importées » d'une carte : chaque élément lu dans la
    ''' source (s1165, lecture seule) et son état dans 60secondes, pour un popup
    ''' imprimable. k = la clé de la carte (tiers, plan, produits, factures…).
    ''' </summary>
    Private Function DonneesCarte(k As String) As Object
        k = If(k, "").Trim().ToLowerInvariant()
        Dim tb As DataTable = Table(Lire("s1165GetDonneesImportCarte", New SqlClient.SqlParameter("@Carte", k)), 0)
        Dim lignes As New List(Of Object)
        Dim compte As New Dictionary(Of String, Integer)
        Dim ordre As New List(Of String)
        Dim avecDate As Boolean = False, avecMontant As Boolean = False, avecGroupe As Boolean = False
        If tb IsNot Nothing Then
            For Each r As DataRow In tb.Rows
                Dim et As String = Txt(r, "Etat")
                Dim e As String() = EtatDonnee(et)
                If Not compte.ContainsKey(e(0)) Then compte(e(0)) = 0 : ordre.Add(e(0))
                compte(e(0)) += 1
                Dim g As String = If(Txt(r, "GroupeCode") <> "", GroupeDonnee(Txt(r, "GroupeCode")), Txt(r, "GroupeTexte"))
                If g <> "" Then avecGroupe = True
                Dim jour As String = If(IsDBNull(r("DateEl")), "", Convert.ToDateTime(r("DateEl")).ToString("yyyy-MM-dd"))
                If jour <> "" Then avecDate = True
                Dim m As String = If(IsDBNull(r("Montant")), "", Montant(Dec(r, "Montant")))
                If m <> "" Then avecMontant = True
                Dim note As String = Txt(r, "Note").Trim()
                If note <> "" AndAlso (et = "LIE" OrElse et = "CREE" OrElse et = "SANS_COMPTE") AndAlso (k = "plan" OrElse k = "balance" OrElse k = "comptesbanque") Then
                    note = T("Compte 60secondes : ", "60secondes account: ", "Cuenta 60secondes: ") & note
                ElseIf note <> "" AndAlso k = "tiers" AndAlso Txt(r, "GroupeCode") = "COMPAGNIE" Then
                    note = T("Dans 60secondes : ", "In 60secondes: ", "En 60secondes: ") & note
                End If
                Dim url As String = ""
                If Ent(r, "RefId") > 0 AndAlso k = "factures" Then
                    Dim gc As String = Txt(r, "GroupeCode")
                    url = If(gc = "DOC1" OrElse gc = "DOC3", "wbfInvoiceEdit.aspx?Id=", "wbfSupplierInvoinceEdit.aspx?Id=") & Ent(r, "RefId")
                ElseIf k = "tiers" AndAlso Txt(r, "GroupeCode") = "COMPAGNIE" Then
                    url = "wbfSetting.aspx"   ' Paramètres › Entreprise
                ElseIf Ent(r, "RefId") > 0 AndAlso k = "tiers" Then
                    url = If(Txt(r, "GroupeCode") = "CLIENT", "wbfCustomerEdit.aspx?Id=", "wbfSupplierEdit.aspx?Id=") & Ent(r, "RefId")
                ElseIf Ent(r, "RefId") > 0 AndAlso k = "plan" Then
                    url = "wbfPlanComptableEdit.aspx?Id=" & Ent(r, "RefId")
                ElseIf Ent(r, "RefId") > 0 AndAlso k = "produits" Then
                    url = "wbfProductEdit.aspx?Id=" & Ent(r, "RefId")
                ElseIf Ent(r, "RefId") > 0 AndAlso k = "taxes" Then
                    url = "wbfTaxeCodes.aspx?Id=" & Ent(r, "RefId")
                End If
                ' Étape 2 : le lien va sur le compte 60secondes (dans la note), pas sur le compte QuickBooks.
                Dim nl As String = ""
                If k = "plan" AndAlso url <> "" AndAlso Txt(r, "Note").Trim() <> "" Then
                    nl = Txt(r, "Note").Trim()
                    note = T("Compte 60secondes : ", "60secondes account: ", "Cuenta 60secondes: ")
                End If
                lignes.Add(New With {.g = g, .e = Txt(r, "Element").Trim(), .d = Txt(r, "Detail").Trim(), .j = jour, .m = m,
                                     .et = e(0), .c = e(1), .n = note, .nl = nl, .u = url, .sid = If(tb.Columns.Contains("SrcId") AndAlso Not IsDBNull(r("SrcId")), CInt(r("SrcId")), 0)})
            Next
        End If
        Dim sommaire As New List(Of Object)
        For Each x As String In ordre
            sommaire.Add(New With {.t = compte(x) & " · " & x, .c = EtatDonnee(EtatCodeDe(x))(1)})
        Next
        Return New With {.ok = True, .lignes = lignes, .resume = sommaire,
            .avecDate = avecDate, .avecMontant = avecMontant, .avecGroupe = avecGroupe,
            .titre = T("Données importées", "Imported data", "Datos importados"),
            .sous = String.Format(T("{0} élément(s) lus dans {1}, et leur état dans 60secondes", "{0} item(s) read from {1}, and their status in 60secondes", "{0} elemento(s) leídos de {1}, y su estado en 60secondes"),
                                  lignes.Count, NomSource().Split(","c)(0).Trim()),
            .colGroupe = T("Catégorie", "Category", "Categoría"), .colElement = T("Élément", "Item", "Elemento"),
            .colDate = T("Date", "Date", "Fecha"), .colMontant = T("Montant", "Amount", "Importe"), .colEtat = T("État", "Status", "Estado"),
            .ouvrir = T("Ouvrir", "Open", "Abrir"), .imprimer = T("Imprimer", "Print", "Imprimir"),
            .vide = T("Aucune donnée de la source pour cette carte.", "No source data for this card.", "Ningún dato de la fuente para esta tarjeta."),
            .fermer = T("Fermer", "Close", "Cerrar"), .imprimeLe = String.Format(T("Imprimé le {0}", "Printed on {0}", "Impreso el {0}"), JourLisible(Date.Today))}
    End Function

    ' Le libellé traduit → son code, pour retrouver la classe d'une pastille du résumé.
    Private _etatsVus As New Dictionary(Of String, String)

    Private Function EtatCodeDe(libelle As String) As String
        Dim code As String = ""
        _etatsVus.TryGetValue(libelle, code)
        Return code
    End Function

    ''' <summary>(T546) Le libellé d'un état (s1165) et sa classe : ok, act, bad ou rien.</summary>
    Private Function EtatDonnee(code As String) As String()
        Dim r As String()
        Select Case code
            Case "CREE" : r = {T("Créé dans 60secondes", "Created in 60secondes", "Creado en 60secondes"), "ok"}
            Case "LIE" : r = {T("Associé à un compte", "Matched to an account", "Asociado a una cuenta"), "ok"}
            Case "EXISTE" : r = {T("Déjà dans 60secondes", "Already in 60secondes", "Ya en 60secondes"), "ok"}
            Case "IDENTIQUE" : r = {T("Identique", "Same", "Idéntico"), "ok"}
            Case "APPLIQUE" : r = {T("Repris", "Brought over", "Retomado"), "ok"}
            Case "COMPTABILISE" : r = {T("Comptabilisé", "Posted", "Contabilizado"), "ok"}
            Case "INSCRIT" : r = {T("Au grand livre", "In the ledger", "En el libro mayor"), "ok"}
            Case "POINTE" : r = {T("Pointé", "Cleared", "Punteado"), "ok"}
            Case "RAPPROCHE" : r = {T("Rapproché", "Reconciled", "Conciliado"), "ok"}
            Case "COMPENSE" : r = {T("Compensé (pointé, pas encore rapproché)", "Cleared (not yet reconciled)", "Compensado (aún no conciliado)"), "ok"}
            Case "RECONNUE" : r = {T("Reconnu", "Recognized", "Reconocido"), "ok"}
            Case "A_CREER" : r = {T("À créer", "To create", "Por crear"), "act"}
            Case "A_DECIDER" : r = {T("À décider", "To decide", "Por decidir"), "act"}
            Case "INSCRIT_FICHE" : r = {T("Inscrit dans 60secondes", "Recorded in 60secondes", "Registrado en 60secondes"), "ok"}
            Case "TAXE_VERSEE" : r = {T("Versé dans 60secondes", "In 60secondes", "Traído a 60secondes"), "ok"}
            Case "TAXE_A_COMPLETER" : r = {T("À compléter : aucun taux", "To complete: no rate", "Por completar: ninguna tasa"), "act"}
            Case "TAXE_INACTIVE" : r = {T("Versé, inactif", "Brought over, inactive", "Traído, inactivo"), ""}
            Case "A_VERSER" : r = {T("À verser", "To bring over", "Por traer"), "act"}
            Case "SANS_CHAMP" : r = {T("Non repris : inutile dans 60secondes", "Not brought over: not needed in 60secondes", "No retomado: innecesario en 60secondes"), ""}
            Case "A_INSCRIRE" : r = {T("À inscrire", "To record", "Por registrar"), "act"}
            Case "A_VERIFIER" : r = {T("À vérifier", "To check", "Por verificar"), "act"}
            Case "NON_COMPTA" : r = {T("Non comptabilisé", "Not posted", "No contabilizado"), "act"}
            Case "NON_POINTE" : r = {T("Non pointé (premier rapprochement)", "Uncleared (first reconciliation)", "No punteado (primera conciliación)"), "act"}
            Case "ABSENT_ICI" : r = {T("Absent de 60secondes", "Missing from 60secondes", "Ausente de 60secondes"), "act"}
            Case "SANS_COMPTE" : r = {T("Sans compte", "No account", "Sin cuenta"), "bad"}
            Case "ERREUR" : r = {T("Erreur", "Error", "Error"), "bad"}
            Case "IGNORE" : r = {T("Ignoré", "Ignored", "Ignorado"), ""}
            Case "ABSENT_SOURCE" : r = {T("Vide dans la source", "Empty in the source", "Vacío en la fuente"), ""}
            Case "AVANT_EXERCICE" : r = {T("Avant l'exercice : dans les soldes d'ouverture", "Before the fiscal year: in the opening balances", "Antes del ejercicio: en los saldos de apertura"), ""}
            Case "APRES_EXERCICE" : r = {T("Après l'exercice : en brouillon", "After the fiscal year: draft", "Después del ejercicio: en borrador"), ""}
            Case "ZERO" : r = {T("0 $ : rien à inscrire", "$0: nothing to record", "0 $: nada que registrar"), ""}
            Case "LU" : r = {T("Lu (contrôle)", "Read (control)", "Leído (control)"), ""}
            Case "DETAIL" : r = {T("Ligne de détail d’une écriture", "Detail line of an entry", "Línea de detalle de un asiento"), ""}
            Case Else : r = {If(code = "", T("Lu", "Read", "Leído"), code), ""}
        End Select
        _etatsVus(r(0)) = code
        Return r
    End Function

    ''' <summary>(T546) Le nom d'une catégorie de s1165 (GroupeCode).</summary>
    Private Function GroupeDonnee(code As String) As String
        Select Case code
            Case "COMPAGNIE" : Return T("Compagnie", "Company", "Compañía")
            Case "CLIENT" : Return T("Client", "Customer", "Cliente")
            Case "FOURNISSEUR" : Return T("Fournisseur", "Supplier", "Proveedor")
            Case "BALANCE" : Return T("Balance de vérification", "Trial balance", "Balanza de comprobación")
            Case "OUVERTURE" : Return T("Soldes d'ouverture", "Opening balances", "Saldos de apertura")
            Case "ENCAISSEMENT" : Return T("Encaissement", "Receipt", "Cobro")
            Case "DECAISSEMENT" : Return T("Décaissement", "Disbursement", "Pago")
            Case "OPERATION" : Return T("Opération du grand livre", "General ledger operation", "Operación del libro mayor")
            Case "EMPLOYE" : Return T("Employé", "Employee", "Empleado")
            Case "PAIE" : Return T("Paie", "Pay", "Nómina")
            Case "SANS_COMPTE_RAP" : Return T("Sans compte dans le rapport", "No account in the report", "Sin cuenta en el informe")
            Case Else
                If code.StartsWith("DOC") Then
                    Dim id As Integer = 0
                    Integer.TryParse(code.Substring(3), id)
                    Select Case id
                        Case 6 : Return T("Dépense", "Expense", "Gasto")
                        Case 7 : Return T("Reçu de vente", "Sales receipt", "Recibo de venta")
                        Case Else : Return GenreDocument(id)
                    End Select
                End If
                Return code
        End Select
    End Function

    ''' <summary>
    ''' (T577) La date de début de l'exercice à prendre quand des documents de la
    ''' reprise tombent avant l'exercice ouvert dans 60secondes (s1197) : celle de la
    ''' source (1er de son mois de début d'exercice), sinon le début de l'exercice
    ''' ouvert. Nothing quand rien n'est à corriger.
    ''' </summary>
    Private Function DateCorrectionExercice(ByRef debutImport As Date, ByRef nb As Integer) As Date?
        nb = 0
        Try
            Dim r As DataRow = Rang0(Table(Lire("s1197GetCorrectionExercice"), 0))
            If r Is Nothing OrElse IsDBNull(r("DebutImport")) OrElse IsDBNull(r("DebutOuvert")) Then Return Nothing
            nb = Ent(r, "NbAvantOuvert")
            If nb = 0 Then Return Nothing
            debutImport = Convert.ToDateTime(r("DebutImport")).Date
            Dim cible As Date = Convert.ToDateTime(r("DebutOuvert")).Date
            Dim src As Date
            If Date.TryParseExact(DebutExerciceSource(), "yyyy-MM-dd", CultureInfo.InvariantCulture, DateTimeStyles.None, src) Then cible = src
            If cible <= debutImport Then Return Nothing
            Return cible
        Catch
            Return Nothing
        End Try
    End Function

    ''' <summary>(T577) Ce que la carte 4 propose pour corriger la date de début de l'exercice ; Nothing sans objet.</summary>
    Private Function CorrectionExercice(ByRef puce As String) As Object
        puce = ""
        Dim debut As Date, nb As Integer
        Dim cible As Date? = DateCorrectionExercice(debut, nb)
        If Not cible.HasValue Then Return Nothing
        Dim n As String = NomSource()
        puce = String.Format(T("{0} datés avant l'exercice ({1}) : aucune période ne les reçoit", "{0} dated before the fiscal year ({1}): no period takes them", "{0} con fecha anterior al ejercicio ({1}): ningún período los recibe"), nb, JourLisible(cible))
        Return New With {
            .nb = nb,
            .t = String.Format(T("Prendre le {0} comme début de l'exercice", "Use {0} as the fiscal year start", "Tomar el {0} como inicio del ejercicio"), JourLisible(cible)),
            .titre = T("Corriger la date de début de l'exercice", "Correct the fiscal year start date", "Corregir la fecha de inicio del ejercicio"),
            .msg = String.Format(T("L'exercice commence le {0} (d'après {4} et l'exercice de 60secondes), mais l'import est parti du {1}. Les {2} documents datés entre les deux n'ont aucune période dans 60secondes : ils ne peuvent pas être comptabilisés.{5}{5}La correction prend le {0} comme date de début de l'exercice (inscrite aussi dans les paramètres) et refait l'import : la balance d'ouverture est lue au {3}, et ces documents y sont déjà comptés. Rien n'est changé dans {4}.",
                                   "The fiscal year starts on {0} (according to {4} and the 60secondes fiscal year), but the import started on {1}. The {2} documents dated in between have no period in 60secondes: they cannot be posted.{5}{5}The correction uses {0} as the fiscal year start date (also recorded in the settings) and runs the import again: the opening balance is read at {3}, and these documents are already counted in it. Nothing is changed in {4}.",
                                   "El ejercicio empieza el {0} (según {4} y el ejercicio de 60secondes), pero la importación partió del {1}. Los {2} documentos fechados entre ambos no tienen período en 60secondes: no pueden contabilizarse.{5}{5}La corrección toma el {0} como fecha de inicio del ejercicio (registrada también en los parámetros) y repite la importación: el saldo de apertura se lee al {3}, y esos documentos ya están incluidos. No se cambia nada en {4}."),
                                 JourLisible(cible), JourLisible(debut), nb, JourLisible(cible.Value.AddDays(-1)), n, vbLf),
            .ok = T("Corriger et refaire l'import", "Correct and import again", "Corregir e importar de nuevo")}
    End Function

    ''' <summary>
    ''' (T577) « Prendre le … comme début de l'exercice » : la date est recalculée ici
    ''' (jamais prise du navigateur), mémorisée et inscrite aux paramètres. La page
    ''' relance ensuite l'extraction, avec l'accord d'effacement.
    ''' </summary>
    Private Function CorrigerExercice() As Object
        Dim debut As Date, nb As Integer
        Dim cible As Date? = DateCorrectionExercice(debut, nb)
        If Not cible.HasValue Then
            Return New With {.ok = False, .erreur = T("La date de début de l'exercice n'a plus besoin d'être corrigée.", "The fiscal year start date no longer needs to be corrected.", "La fecha de inicio del ejercicio ya no necesita corregirse.")}
        End If
        EnregistrerDebutExercice(cible.Value)
        ExerciceSource = False
        Bascule = cible.Value.ToString("yyyy-MM-dd")
        Return New With {.ok = True, .etat = Etat()}
    End Function

    Private Function NbNonComptabilisees() As Integer
        Try
            Dim ds As DataSet = ApideckExtraction.ComptabiliserImport(Company, UserId, True)
            Dim r As DataRow = Rang0(Table(ds, ds.Tables.Count - 1))
            If r IsNot Nothing AndAlso r.Table.Columns.Contains("NbApresFin") Then
                _apresFin = Ent(r, "NbApresFin")
                _finExercice = If(IsDBNull(r("FinExercice")), CType(Nothing, Date?), Convert.ToDateTime(r("FinExercice")))
                If r.Table.Columns.Contains("NbAvantDebut") Then
                    _avantDebut = Ent(r, "NbAvantDebut")
                    _debutExercice = If(IsDBNull(r("DebutExercice")), CType(Nothing, Date?), Convert.ToDateTime(r("DebutExercice")))
                End If
            End If
            Return Ent(r, "NbRestants")
        Catch
            Return 0
        End Try
    End Function

    ''' <summary>
    ''' Ce que l'import ne touche pas, avec les vraies valeurs de la compagnie (s1077,
    ''' T448) : exercices, journaux (et leurs écritures qui seront effacées),
    ''' paramètres de courriel et de PDF, numérotation des factures et son compteur.
    ''' Pour l'aide « Conservé » de la fenêtre « L'import remplace toute la comptabilité ».
    ''' </summary>
    Private Function Conserve() As Object
        Dim ds As DataSet = Lire("s1077GetConserveImport")
        Dim cult = Globalization.CultureInfo.GetCultureInfo(If(CurrentLang = "en", "en-CA", If(CurrentLang = "es", "es-ES", "fr-CA")))
        Dim jour = Function(r As DataRow, col As String) As String
                       If r Is Nothing OrElse IsDBNull(r(col)) Then Return ""
                       Return Convert.ToDateTime(r(col)).ToString("d MMMM yyyy", cult)
                   End Function
        Dim exercices As New List(Of Object)
        Dim tEx As DataTable = Table(ds, 0)
        If tEx IsNot Nothing Then
            For Each r As DataRow In tEx.Rows
                exercices.Add(New With {.annee = Txt(r, "Annee"), .debut = jour(r, "Debut"), .fin = jour(r, "Fin"), .statut = Txt(r, "Statut").ToUpperInvariant()})
            Next
        End If
        Dim journaux As New List(Of Object)
        Dim tJo As DataTable = Table(ds, 1)
        If tJo IsNot Nothing Then
            For Each r As DataRow In tJo.Rows
                journaux.Add(New With {.code = Txt(r, "Code"), .libelle = Txt(r, "Libelle"), .type = Txt(r, "Type").ToUpperInvariant(),
                                       .actif = Not IsDBNull(r("Actif")) AndAlso Convert.ToBoolean(r("Actif")), .nb = Ent(r, "NbEcritures")})
            Next
        End If
        Dim prm As New Dictionary(Of String, String)(StringComparer.OrdinalIgnoreCase)
        Dim tPa As DataTable = Table(ds, 2)
        If tPa IsNot Nothing Then
            For Each r As DataRow In tPa.Rows
                Dim v As String = Txt(r, "sVal")
                If v = "" AndAlso Not IsDBNull(r("iVal")) Then v = Convert.ToString(r("iVal"))
                prm(Txt(r, "ShortName")) = v
            Next
        End If
        Dim P = Function(k As String, defaut As String) As String
                    Dim v As String = Nothing
                    If prm.TryGetValue(k, v) AndAlso v <> "" Then Return v
                    Return defaut
                End Function
        Dim oui = Function(k As String) As Boolean
                      Return P(k, "0") = "1" OrElse P(k, "").Equals("true", StringComparison.OrdinalIgnoreCase)
                  End Function

        ' La numérotation : gabarit à jetons {PREFIXE} {AAAA} {MM} {NUMERO} (s0695).
        Dim fmt As String = P("INV_NUM_FORMAT", "{PREFIXE}-{AAAA}-{NUMERO}")
        Dim prefixe As String = P("INV_NUM_PREFIX", "")
        Dim chiffres As Integer = 4, debut As Integer = 1
        Integer.TryParse(P("INV_NUM_DIGITS", "4"), chiffres)
        Integer.TryParse(P("INV_NUM_START", "1"), debut)
        Dim reset As Boolean = oui("INV_NUM_RESET_YEARLY")
        Dim dernier As Integer = -1
        Dim tCp As DataTable = Table(ds, 3)
        If tCp IsNot Nothing Then
            For Each r As DataRow In tCp.Rows
                Dim annee As Integer = Ent(r, "Annee")
                If (reset AndAlso annee = Date.Today.Year) OrElse (Not reset AndAlso annee = 0) Then dernier = Ent(r, "DernierNumero")
            Next
        End If
        Dim prochain As Integer = If(dernier >= 0, Math.Max(dernier + 1, debut), debut)
        Dim ex As String = fmt
        If prefixe = "" Then ex = ex.Replace("{PREFIXE}-", "").Replace("{PREFIXE} ", "")
        ex = ex.Replace("{PREFIXE}", prefixe).Replace("{AAAA}", Date.Today.ToString("yyyy")).Replace("{MM}", Date.Today.ToString("MM")) _
               .Replace("{NUMERO}", prochain.ToString().PadLeft(Math.Max(1, chiffres), "0"c))

        Return New With {.ok = True, .exercices = exercices, .journaux = journaux,
            .courriel = New With {.de = P("MAIL_FROM_EMAIL", ""), .signature = P("MAIL_SIGNATURE", "")},
            .pdf = New With {.modele = P("INV_MODELE", "MODERNE"), .conditions = P("PDF_PAYMENT_TERMS", ""), .notes = P("PDF_NOTES", ""),
                             .tampon = oui("PDF_PAID_STAMP"), .envoi = oui("PDF_EMAIL_AFTER_PAY")},
            .num = New With {.format = fmt, .prefixe = prefixe, .chiffres = chiffres, .debut = debut, .reset = reset,
                             .brouillon = P("INV_DRAFT_PREFIX", ""), .dernier = dernier, .exemple = ex}}
    End Function

    ''' <summary>La fin d'exercice en toutes lettres, dans la langue de l'utilisateur.</summary>
    Private Function FinExerciceLisible() As String
        If Not _finExercice.HasValue Then Return ""
        Dim cult As String = If(CurrentLang = "en", "en-CA", If(CurrentLang = "es", "es-ES", "fr-CA"))
        Return _finExercice.Value.ToString("d MMMM yyyy", Globalization.CultureInfo.GetCultureInfo(cult))
    End Function

    ''' <summary>La phrase du bilan de comptabilisation, avec le premier motif de refus.</summary>
    Private Function PhraseComptabilisation() As String
        If _compta Is Nothing Then Return ""
        Dim phrase As String = String.Format(T("{0} comptabilisées.", "{0} posted.", "{0} contabilizadas."), Ent(_compta, "NbComptabilises"))
        Dim ko As Integer = Ent(_compta, "NbEchecs")
        If ko > 0 Then
            phrase &= " " & String.Format(T("{0} non comptabilisées", "{0} not posted", "{0} no contabilizadas"), ko)
            If _refus IsNot Nothing AndAlso _refus.Rows.Count > 0 Then
                phrase &= String.Format(T(" — par exemple {0} : {1}", " — for example {0}: {1}", " — por ejemplo {0}: {1}"), Txt(_refus.Rows(0), "Numero"), Txt(_refus.Rows(0), "Motif"))
            End If
            phrase &= "."
        End If
        Return phrase
    End Function

    Private Function ComptabiliserRestes() As Object
        Comptabiliser()
        Return New With {.ok = True, .message = (PhraseComptabilisation() & " " & PhraseReglements()).Trim(), .tableau = Tableau()}
    End Function

    Private Function CreerFactures() As Object
        ' Chaque ligne doit trouver son compte (plan terminé) et son produit (produits créés).
        If Not PlanTermine() Then
            Return New With {.ok = False, .erreur = T("Terminez d'abord le plan comptable : chaque ligne de facture doit trouver son compte.", "Finish the chart of accounts first: each invoice line must find its account.", "Termine primero el plan contable: cada línea de factura debe encontrar su cuenta.")}
        End If
        Dim fidProd As Integer = 0
        Dim rp As DataRow = FichierImport("Produit", fidProd)
        If fidProd > 0 AndAlso Ent(rp, "Nouveaux") > 0 Then
            Return New With {.ok = False, .erreur = T("Créez d'abord les produits : chaque ligne de facture doit trouver son produit.", "Create the products first: each invoice line must find its product.", "Cree primero los productos: cada línea de factura debe encontrar su producto.")}
        End If
        Dim r0 As DataRow = CreerFacturesPretes()
        If r0 Is Nothing Then Return New With {.ok = False, .erreur = T("Aucune facture n'est prête.", "No invoice is ready.", "Ninguna factura está lista.")}
        Dim msg As String = String.Format(T("{0} factures créées, {4} {1} sans tiers, {2} écartées, {3} déséquilibrées.",
                                            "{0} invoices created, {4} {1} without party, {2} skipped, {3} unbalanced.",
                                            "{0} facturas creadas, {4} {1} sin tercero, {2} descartadas, {3} desequilibradas."),
                                          Ent(r0, "NbCrees"), Ent(r0, "NbSansTiers"), Ent(r0, "NbEcartes"), Ent(r0, "NbDesequilibres"), PhraseComptabilisation())
        Return New With {.ok = True, .message = msg, .tableau = Tableau()}
    End Function

#End Region

    Private Shared Function Json(o As Object) As String
        Return New JavaScriptSerializer().Serialize(o)
    End Function

    ' ===== Étape 7 : le contrôle de la reprise (T449, lecture seule) ==========
    ''' <summary>
    ''' Le contrôle final : ce que la source contient, face à ce que 60secondes a
    ''' repris. Six vérifications (plan comptable, balance face au grand livre,
    ''' factures, fiches, taxes, paiements), chacune « ok », « ecart »,
    ''' « attention » ou « vide », avec sa phrase ; puis le détail des écarts de la
    ''' balance (s1078) et des pièces à regarder (s1079). Rien n'est écrit.
    ''' </summary>
    ''' <summary>Contrôle de la reprise : tous les comptes de la source face à leur compte
    ''' de 60secondes, à la date de la balance (s1080). Lecture seule.</summary>
    ''' <summary>L'approbation du contrôle (s1082), ou Nothing.</summary>
    Private Function LireApprobation() As Object
        Dim r As DataRow = Nothing
        Try
            r = Rang0(Table(Lire("s1082GetApprobationControle"), 0))
        Catch
        End Try
        If r Is Nothing Then Return Nothing
        Return New With {.par = Txt(r, "ApprouveParNom"), .le = Convert.ToDateTime(r("ApprouveLe")).ToString("yyyy-MM-dd HH:mm"),
                         .nb = Ent(r, "NbARegarder")}
    End Function

    ''' <summary>Approuve le contrôle comme fait (s1081) : le contrôle est refait pour
    ''' noter combien de vérifications restaient à regarder.</summary>
    Private Function ApprouverControle() As Object
        Dim nb As Integer = 0
        Try
            Dim c As Object = Controle()
            nb = CInt(c.GetType().GetProperty("aRegarder").GetValue(c))
        Catch
        End Try
        Lire("s1081SaveApprobationControle", New SqlClient.SqlParameter("@UserId", UserId), New SqlClient.SqlParameter("@NbARegarder", nb))
        Return New With {.ok = True, .approbation = LireApprobation()}
    End Function

    Private Sub AnnulerApprobation()
        Try
            Lire("s1083AnnulerApprobationControle")
        Catch
        End Try
    End Sub

    Private Function ControleComptes() As Object
        Dim balFin As String = ""
        Try
            Dim bal As DataTable = Table(Lire("s0770GetBalanceVerification"), 0)
            If bal IsNot Nothing AndAlso bal.Rows.Count > 0 Then BalanceDOuverture(bal, balFin)
        Catch
        End Try
        Dim dFin As Date
        If Not Date.TryParseExact(balFin, "yyyy-MM-dd", CultureInfo.InvariantCulture, DateTimeStyles.None, dFin) Then dFin = Date.Today
        Dim tc As DataTable = Table(Lire("s1080ControleRepriseComptes", New SqlClient.SqlParameter("@DateFin", dFin)), 0)
        Dim comptes As New List(Of Object)
        Dim mt = Function(r As DataRow, col As String) As String
                     Return If(IsDBNull(r(col)), "", Montant(Dec(r, col)))
                 End Function
        If tc IsNot Nothing Then
            For Each r As DataRow In tc.Rows
                Dim action As String = ""
                Select Case Txt(r, "Action").ToUpperInvariant()
                    Case "LIER" : action = T("Lié", "Linked", "Vinculada")
                    Case "CREER" : action = T("Créé", "Created", "Creada")
                    Case "IGNORER" : action = T("Ignoré", "Ignored", "Ignorada")
                    Case "" : action = If(Txt(r, "Genre") = "LIE", T("Non décidé", "Not decided", "No decidida"), "")
                    Case Else : action = Txt(r, "Action")
                End Select
                comptes.Add(New With {
                    .genre = Txt(r, "Genre"), .cs = Txt(r, "CompteSource"), .ns = Txt(r, "NomSource"), .type = Txt(r, "TypeSource"),
                    .action = action, .c60 = Txt(r, "Compte60"), .n60 = Txt(r, "Nom60"),
                    .source = mt(r, "Source"), .groupe = mt(r, "SourceGroupe"), .soixante = mt(r, "Soixante"),
                    .ecart = mt(r, "Ecart"), .aEcart = Math.Abs(Dec(r, "Ecart")) >= 0.01D, .nb = Ent(r, "NbGroupe"),
                    .vs = Dec(r, "Source"), .v60 = Dec(r, "Soixante"), .ve = Dec(r, "Ecart")})
            Next
        End If
        Return New With {.ok = True, .dateFin = dFin.ToString("yyyy-MM-dd"), .logiciel = NomSource().Split(","c)(0), .comptes = comptes,
                         .culture = If(CurrentLang = "en", "en-CA", "fr-CA")}
    End Function

    ''' <summary>
    ''' (T571) Une pièce telle que la source l'a donnée : l'entête et les lignes lues
    ''' (staging) et la réponse brute de la source (s1193, lecture seule).
    ''' </summary>
    Private Function PieceSource(idTexte As String) As Object
        Dim id As Integer
        If Not Integer.TryParse(idTexte, id) OrElse id <= 0 Then Return New With {.ok = False, .erreur = T("Pièce inconnue.", "Unknown document.", "Documento desconocido.")}
        Dim ds As DataSet = Lire("s1193GetPieceImportSource", New SqlClient.SqlParameter("@Id", id))
        Dim h As DataRow = Rang0(Table(ds, 0))
        If h Is Nothing Then Return New With {.ok = False, .erreur = T("Pièce introuvable dans les données importées.", "Document not found in the imported data.", "Documento no encontrado en los datos importados.")}
        Dim jour = Function(col As String) As String
                       Return If(IsDBNull(h(col)), "", CDate(h(col)).ToString("yyyy-MM-dd"))
                   End Function
        Dim mt = Function(col As String) As String
                     Return If(IsDBNull(h(col)), "", Montant(Dec(h, col)))
                 End Function
        Dim brut As String = "", ressource As String = "", typeSrc As String = ""
        Dim rj As DataRow = Rang0(Table(ds, 2))
        If rj IsNot Nothing Then
            ressource = Txt(rj, "Ressource")
            brut = Txt(rj, "Json")
            Try
                Dim tok As Newtonsoft.Json.Linq.JToken = Newtonsoft.Json.Linq.JToken.Parse(brut)
                If tok.Type = Newtonsoft.Json.Linq.JTokenType.Object AndAlso tok("type") IsNot Nothing Then typeSrc = tok("type").ToString()
                brut = tok.ToString(Newtonsoft.Json.Formatting.Indented)
            Catch
            End Try
        End If
        Dim champs As New List(Of Object)
        Dim ajouter = Sub(t As String, v As String)
                          If v <> "" Then champs.Add(New With {.t = t, .v = v})
                      End Sub
        ajouter(T("Type de pièce", "Document type", "Tipo de documento"), NomTypePiece(Ent(h, "DocumentTypeId")))
        ajouter(T("Type dans la source", "Type in the source", "Tipo en el origen"), typeSrc)
        ajouter(T("Identifiant dans la source", "Source identifier", "Identificador en el origen"), Txt(h, "ExterneId"))
        ajouter(T("Numéro", "Number", "Número"), Txt(h, "Numero"))
        ajouter(T("Date", "Date", "Fecha"), jour("DateDocument"))
        ajouter(T("Échéance", "Due date", "Vencimiento"), jour("DateEcheance"))
        ajouter(T("Client ou fournisseur", "Customer or supplier", "Cliente o proveedor"), Txt(h, "TiersNom"))
        ajouter(T("Devise", "Currency", "Moneda"), Txt(h, "Devise"))
        ajouter(T("Sous-total", "Subtotal", "Subtotal"), mt("SousTotal"))
        ajouter("TPS", mt("TPS"))
        ajouter("TVQ", mt("TVQ"))
        ajouter(T("Total des taxes", "Total taxes", "Total de impuestos"), mt("TotalTaxes"))
        ajouter(T("Total", "Total", "Total"), mt("Total"))
        ajouter(T("Solde ouvert", "Open balance", "Saldo abierto"), mt("Solde"))
        ajouter(T("Statut dans la source", "Status in the source", "Estado en el origen"), Txt(h, "StatutSource"))
        ajouter(T("Statut de la préparation", "Preparation status", "Estado de la preparación"), Txt(h, "Statut"))
        ajouter(T("Anomalie", "Anomaly", "Anomalía"), Txt(h, "Anomalie"))
        Dim lignes As New List(Of Object)
        Dim tl As DataTable = Table(ds, 1)
        If tl IsNot Nothing Then
            For Each l As DataRow In tl.Rows
                Dim cpt As String = Txt(l, "CompteNom")
                If Txt(l, "CompteSource") <> "" Then cpt = Txt(l, "CompteSource") & " — " & cpt
                lignes.Add(New With {.no = Ent(l, "LigneNo"), .desc = If(Txt(l, "ProduitNom") <> "", Txt(l, "ProduitNom") & " · ", "") & Txt(l, "Description"),
                                     .qte = If(IsDBNull(l("Quantite")), "", Dec(l, "Quantite").ToString("0.##", CultureInfo.InvariantCulture)),
                                     .mt = If(IsDBNull(l("Montant")), "", Montant(Dec(l, "Montant"))),
                                     .tx = Txt(l, "TaxeCode"), .tps = If(IsDBNull(l("TPS")), "", Montant(Dec(l, "TPS"))), .tvq = If(IsDBNull(l("TVQ")), "", Montant(Dec(l, "TVQ"))),
                                     .cpt = cpt, .c60 = Txt(l, "CompteCible")})
            Next
        End If
        Dim docId As Integer = Ent(h, "DocumentId")
        Dim url As String = ""
        If docId > 0 Then url = If(Ent(h, "DocumentTypeId") = 1 OrElse Ent(h, "DocumentTypeId") = 3, "wbfInvoiceEdit.aspx?Id=", "wbfSupplierInvoinceEdit.aspx?Id=") & docId
        Return New With {.ok = True, .logiciel = NomSource().Split(","c)(0), .champs = champs, .lignes = lignes, .brut = brut, .ressource = ressource,
                         .url = url, .titre = If(Txt(h, "Numero") <> "", Txt(h, "Numero"), Txt(h, "TiersNom"))}
    End Function

    ''' <summary>
    ''' Le détail du solde au plan comptable d'un compte clients (CC) ou fournisseurs (CF)
    ''' de la source : ses pièces ouvertes lues à l'extraction (s1192, lecture seule), avec
    ''' celles datées après la fin de la balance de vérification.
    ''' </summary>
    Private Function DetailSoldePlan(g As String, d As String) As Object
        g = g.ToUpperInvariant()
        If g <> "CC" AndAlso g <> "CF" AndAlso g <> "TX" Then Return New With {.ok = False, .erreur = T("Compte inconnu.", "Unknown account.", "Cuenta desconocida.")}
        Dim dFin As Date
        If Not Date.TryParseExact(d, "yyyy-MM-dd", CultureInfo.InvariantCulture, DateTimeStyles.None, dFin) Then dFin = Date.Today
        Dim tDoc As DataTable = Table(Lire("s1192GetDetailSoldePlan", New SqlClient.SqlParameter("@Genre", g), New SqlClient.SqlParameter("@DateFin", dFin)), 0)
        Dim pieces As New List(Of Object)
        Dim tot As Decimal = 0, totApres As Decimal = 0, nbApres As Integer = 0
        If tDoc IsNot Nothing Then
            For Each r As DataRow In tDoc.Rows
                Dim sg As Decimal = Dec(r, "SoldeSigne"), apres As Boolean = Not IsDBNull(r("Apres")) AndAlso CBool(r("Apres"))
                tot += sg
                If apres Then totApres += sg : nbApres += 1
                pieces.Add(New With {.type = NomTypePiece(Ent(r, "DocumentTypeId")), .no = Txt(r, "Numero"),
                                     .dt = If(IsDBNull(r("DateDocument")), "", CDate(r("DateDocument")).ToString("yyyy-MM-dd")),
                                     .ech = If(IsDBNull(r("DateEcheance")), "", CDate(r("DateEcheance")).ToString("yyyy-MM-dd")),
                                     .tiers = Txt(r, "TiersNom"), .total = Montant(Dec(r, "Total")), .solde = Montant(sg), .apres = apres})
            Next
        End If
        Return New With {.ok = True, .logiciel = NomSource().Split(","c)(0), .dateFin = dFin.ToString("yyyy-MM-dd"), .pieces = pieces, .genre = g,
                         .vTot = tot, .tot = Montant(tot), .nbApres = nbApres, .vApres = totApres, .totApres = Montant(totApres),
                         .avant = Montant(tot - totApres), .vAvant = tot - totApres,
                         .culture = If(CurrentLang = "en", "en-CA", "fr-CA")}
    End Function

    ''' <summary>
    ''' (T572) Une fiche de client ou de fournisseur telle que la source l'a donnée : la
    ''' fiche lue (staging) et la réponse brute de la source (s1194, lecture seule).
    ''' </summary>
    Private Function TiersSource(idTexte As String) As Object
        Dim id As Integer
        If Not Integer.TryParse(idTexte, id) OrElse id <= 0 Then Return New With {.ok = False, .erreur = T("Fiche inconnue.", "Unknown record.", "Ficha desconocida.")}
        Dim ds As DataSet = Lire("s1194GetTiersImportSource", New SqlClient.SqlParameter("@Id", id))
        Dim h As DataRow = Rang0(Table(ds, 0))
        If h Is Nothing Then Return New With {.ok = False, .erreur = T("Fiche introuvable dans les données importées.", "Record not found in the imported data.", "Ficha no encontrada en los datos importados.")}
        Dim client As Boolean = Txt(h, "TypeImport") = "Client"
        Dim brut As String = "", ressource As String = ""
        Dim rj As DataRow = Rang0(Table(ds, 1))
        If rj IsNot Nothing Then
            ressource = Txt(rj, "Ressource")
            brut = Txt(rj, "Json")
            Try
                brut = Newtonsoft.Json.Linq.JToken.Parse(brut).ToString(Newtonsoft.Json.Formatting.Indented)
            Catch
            End Try
        End If
        Dim champs As New List(Of Object)
        Dim ajouter = Sub(t As String, v As String)
                          If v IsNot Nothing AndAlso v.Trim() <> "" Then champs.Add(New With {.t = t, .v = v.Trim()})
                      End Sub
        Dim jour = Function(col As String) As String
                       Return If(IsDBNull(h(col)), "", CDate(h(col)).ToString("yyyy-MM-dd"))
                   End Function
        ajouter(T("Genre", "Kind", "Tipo"), If(client, T("Client", "Customer", "Cliente"), T("Fournisseur", "Supplier", "Proveedor")))
        ajouter(T("Identifiant dans la source", "Source identifier", "Identificador en el origen"), Txt(h, "SourceId"))
        ajouter(T("Nom affiché", "Display name", "Nombre mostrado"), Txt(h, "DisplayName"))
        ajouter(T("Nom", "Name", "Nombre"), Txt(h, "Name"))
        ajouter(T("Entreprise", "Company", "Empresa"), Txt(h, "CompanyName"))
        ajouter(T("Personne", "Person", "Persona"), String.Join(" ", {Txt(h, "FirstName"), Txt(h, "LastName")}.Where(Function(x) x.Trim() <> "")))
        ajouter(T("Courriel", "Email", "Correo"), Txt(h, "Email"))
        ajouter(T("Téléphone", "Phone", "Teléfono"), Txt(h, "Phone"))
        ajouter(T("Cellulaire", "Mobile", "Móvil"), Txt(h, "Mobile"))
        ajouter(T("Télécopieur", "Fax", "Fax"), Txt(h, "Fax"))
        ajouter(T("Site Web", "Website", "Sitio web"), Txt(h, "WebSite"))
        ajouter(T("Adresse", "Address", "Dirección"), String.Join(", ", {Txt(h, "Address1"), Txt(h, "Address2"), Txt(h, "City"), Txt(h, "Province"), Txt(h, "PostalCode"), Txt(h, "Country")}.Where(Function(x) x.Trim() <> "")))
        ajouter(T("No de TPS", "GST number", "N.º de TPS"), Txt(h, "TPS"))
        ajouter(T("No de TVQ", "QST number", "N.º de TVQ"), Txt(h, "TVQ"))
        ajouter(T("Devise", "Currency", "Moneda"), Txt(h, "Currency"))
        ajouter(T("Modalités", "Terms", "Condiciones"), Txt(h, "Terms"))
        ajouter(T("Mode de paiement", "Payment method", "Forma de pago"), Txt(h, "PaymentMethod"))
        ajouter(T("Taxe", "Tax", "Impuesto"), Txt(h, "TaxRateName"))
        ajouter(T("Solde dans la source", "Balance in the source", "Saldo en el origen"), If(IsDBNull(h("Balance")), "", Montant(Dec(h, "Balance"))))
        ajouter(T("Statut dans la source", "Status in the source", "Estado en el origen"), Txt(h, "SourceStatus"))
        ajouter(T("Créée dans la source", "Created in the source", "Creada en el origen"), jour("SourceCreated"))
        ajouter(T("Modifiée dans la source", "Updated in the source", "Modificada en el origen"), jour("SourceUpdated"))
        ajouter(T("Statut de la préparation", "Preparation status", "Estado de la preparación"), Txt(h, "Status"))
        ajouter(T("Erreur", "Error", "Error"), Txt(h, "ErrorMessage"))
        ajouter(T("Note", "Note", "Nota"), Txt(h, "Note"))
        Dim url As String = ""
        If Ent(h, "MigratedToPartyId") > 0 Then url = If(client, "wbfCustomerEdit.aspx?Id=", "wbfSupplierEdit.aspx?Id=") & Ent(h, "MigratedToPartyId")
        Dim logiciel As String = NomSource().Split(","c)(0)
        Return New With {.ok = True, .logiciel = logiciel, .champs = champs, .lignes = New List(Of Object), .brut = brut, .ressource = ressource, .url = url,
                         .entete = String.Format(T("{0} : la fiche importée", "{0}: the imported record", "{0}: la ficha importada"), logiciel),
                         .titre = If(Txt(h, "DisplayName") <> "", Txt(h, "DisplayName"), Txt(h, "Name"))}
    End Function

    ''' <summary>
    ''' (T573) Un compte du plan comptable (k = plan) ou un produit (k = produits) tel que
    ''' la source l'a donné : l'élément lu (préparation) et la réponse brute (s1195).
    ''' </summary>
    Private Function ElementSource(k As String, idTexte As String) As Object
        k = k.Trim().ToLowerInvariant()
        Dim id As Integer
        If (k <> "plan" AndAlso k <> "produits" AndAlso k <> "balance") OrElse Not Integer.TryParse(idTexte, id) OrElse id <= 0 Then Return New With {.ok = False, .erreur = T("Élément inconnu.", "Unknown item.", "Elemento desconocido.")}
        Dim ds As DataSet = Lire("s1195GetElementImportSource", New SqlClient.SqlParameter("@Carte", k), New SqlClient.SqlParameter("@Id", id))
        Dim h As DataRow = Rang0(Table(ds, 0))
        If h Is Nothing Then Return New With {.ok = False, .erreur = T("Élément introuvable dans les données importées.", "Item not found in the imported data.", "Elemento no encontrado en los datos importados.")}
        Dim brut As String = "", ressource As String = ""
        Dim rj As DataRow = Rang0(Table(ds, 1))
        If rj IsNot Nothing Then
            ressource = Txt(rj, "Ressource")
            brut = Txt(rj, "Json")
            Try
                brut = Newtonsoft.Json.Linq.JToken.Parse(brut).ToString(Newtonsoft.Json.Formatting.Indented)
            Catch
            End Try
        End If
        ' (T574) Balance : la ligne de la balance, puis le compte de la source (ledger-accounts).
        Dim rc As DataRow = If(k = "balance", Rang0(Table(ds, 2)), Nothing)
        If rc IsNot Nothing Then
            Dim cj As String = Txt(rc, "Json")
            Try
                cj = Newtonsoft.Json.Linq.JToken.Parse(cj).ToString(Newtonsoft.Json.Formatting.Indented)
            Catch
            End Try
            ressource = If(ressource <> "", ressource & " + ", "") & Txt(rc, "Ressource")
            brut = If(brut <> "", brut & vbLf & vbLf, "") & cj
        End If
        Dim champs As New List(Of Object)
        Dim ajouter = Sub(libelle As String, v As String)
                          If v IsNot Nothing AndAlso v.Trim() <> "" Then champs.Add(New With {.t = libelle, .v = v.Trim()})
                      End Sub
        Dim mt = Function(col As String) As String
                     Return If(IsDBNull(h(col)), "", Montant(Dec(h, col)))
                 End Function
        Dim oui = Function(col As String) As String
                      If IsDBNull(h(col)) Then Return ""
                      Return If(CBool(h(col)), T("Oui", "Yes", "Sí"), T("Non", "No", "No"))
                  End Function
        Dim jour = Function(col As String) As String
                       Return If(IsDBNull(h(col)), "", CDate(h(col)).ToString("yyyy-MM-dd"))
                   End Function
        Dim cpt = Function(code As String, nom As String) As String
                      Return String.Join(" ", {Txt(h, code), Txt(h, nom)}.Where(Function(x) x.Trim() <> ""))
                  End Function
        Dim url As String = "", titre As String, entete As String
        Dim logiciel As String = NomSource().Split(","c)(0)
        If k = "balance" Then
            ajouter(T("Numéro dans la source", "Number in the source", "Número en el origen"), Txt(h, "Compte"))
            ajouter(T("Compte", "Account", "Cuenta"), Txt(h, "Description"))
            ajouter(T("Débit", "Debit", "Débito"), mt("Debit"))
            ajouter(T("Crédit", "Credit", "Crédito"), mt("Credit"))
            ajouter(T("Compte 60secondes", "60secondes account", "Cuenta 60secondes"), If(Txt(h, "Compte60Nom") <> "", Txt(h, "Compte60Nom"), Txt(h, "Compte60")))
            ajouter(T("Fichier", "File", "Archivo"), Txt(h, "NomFichier"))
            ajouter(T("Lu le", "Read on", "Leído el"), jour("Created"))
            If Ent(h, "RefId") > 0 Then url = "wbfPlanComptableEdit.aspx?Id=" & Ent(h, "RefId")
            titre = (Txt(h, "Compte") & " " & Txt(h, "Description")).Trim()
            entete = String.Format(T("{0} : la ligne de la balance de vérification", "{0}: the trial balance line", "{0}: la línea de la balanza de comprobación"), logiciel)
        ElseIf k = "plan" Then
            ajouter(T("Numéro dans la source", "Number in the source", "Número en el origen"), Txt(h, "CompteSource"))
            ajouter(T("Nom", "Name", "Nombre"), Txt(h, "NomSource"))
            If Txt(h, "NomComplet") <> Txt(h, "NomSource") Then ajouter(T("Nom complet", "Full name", "Nombre completo"), Txt(h, "NomComplet"))
            ajouter(T("Type", "Type", "Tipo"), Txt(h, "TypeSource"))
            ajouter(T("Sous-type", "Subtype", "Subtipo"), Txt(h, "SousTypeSource"))
            ajouter(T("Description", "Description", "Descripción"), Txt(h, "DescriptionSource"))
            ajouter(T("Solde dans la source", "Balance in the source", "Saldo en el origen"), Txt(h, "SoldeSource"))
            ajouter(T("Sens", "Side", "Sentido"), Txt(h, "SensSource"))
            ajouter(T("Sous-compte", "Sub-account", "Subcuenta"), oui("SousCompte"))
            ajouter(T("Décision", "Decision", "Decisión"), Txt(h, "Action"))
            ajouter(T("Compte 60secondes", "60secondes account", "Cuenta 60secondes"), Txt(h, "Compte60"))
            ajouter(T("Statut de la préparation", "Preparation status", "Estado de la preparación"), Txt(h, "Statut"))
            ajouter(T("Anomalie", "Anomaly", "Anomalía"), Txt(h, "Anomalie"))
            If Ent(h, "RefId") > 0 Then url = "wbfPlanComptableEdit.aspx?Id=" & Ent(h, "RefId")
            titre = (Txt(h, "CompteSource") & " " & If(Txt(h, "NomComplet") <> "", Txt(h, "NomComplet"), Txt(h, "NomSource"))).Trim()
            entete = String.Format(T("{0} : le compte importé", "{0}: the imported account", "{0}: la cuenta importada"), logiciel)
        Else
            ajouter(T("Identifiant dans la source", "Source identifier", "Identificador en el origen"), Txt(h, "SourceId"))
            ajouter(T("Nom", "Name", "Nombre"), Txt(h, "Name"))
            ajouter(T("Code", "Code", "Código"), Txt(h, "Code"))
            ajouter(T("Description", "Description", "Descripción"), Txt(h, "Description"))
            ajouter(T("Type", "Type", "Tipo"), Txt(h, "ItemType"))
            ajouter(T("Catégorie", "Category", "Categoría"), Txt(h, "Category"))
            ajouter(T("Prix de vente", "Sales price", "Precio de venta"), mt("Price"))
            ajouter(T("Prix d'achat", "Purchase price", "Precio de compra"), mt("PurchasePrice"))
            ajouter(T("Unité", "Unit", "Unidad"), Txt(h, "Unit"))
            ajouter(T("Taxable", "Taxable", "Gravable"), oui("Taxable"))
            ajouter(T("Taxe de vente", "Sales tax", "Impuesto de venta"), Txt(h, "SalesTaxRateName"))
            ajouter(T("Taxe d'achat", "Purchase tax", "Impuesto de compra"), Txt(h, "PurchaseTaxRateName"))
            ajouter(T("Compte de revenus", "Income account", "Cuenta de ingresos"), cpt("IncomeAccountCode", "IncomeAccountName"))
            ajouter(T("Compte de dépenses", "Expense account", "Cuenta de gastos"), cpt("ExpenseAccountCode", "ExpenseAccountName"))
            ajouter(T("Compte d'actif", "Asset account", "Cuenta de activo"), cpt("AssetAccountCode", "AssetAccountName"))
            ajouter(T("Quantité", "Quantity", "Cantidad"), If(IsDBNull(h("Quantity")), "", Dec(h, "Quantity").ToString("0.##", CultureInfo.InvariantCulture)))
            ajouter(T("Devise", "Currency", "Moneda"), Txt(h, "Currency"))
            ajouter(T("Actif", "Active", "Activo"), oui("Active"))
            ajouter(T("Créé dans la source", "Created in the source", "Creado en el origen"), jour("SourceCreated"))
            ajouter(T("Modifié dans la source", "Updated in the source", "Modificado en el origen"), jour("SourceUpdated"))
            ajouter(T("Statut de la préparation", "Preparation status", "Estado de la preparación"), Txt(h, "Status"))
            ajouter(T("Erreur", "Error", "Error"), Txt(h, "ErrorMessage"))
            If Ent(h, "MigratedToProductId") > 0 Then url = "wbfProductEdit.aspx?Id=" & Ent(h, "MigratedToProductId")
            titre = Txt(h, "Name")
            entete = String.Format(T("{0} : le produit importé", "{0}: the imported product", "{0}: el producto importado"), logiciel)
        End If
        Return New With {.ok = True, .logiciel = logiciel, .champs = champs, .lignes = New List(Of Object), .brut = brut, .ressource = ressource,
                         .url = url, .entete = entete, .titre = titre}
    End Function

    ''' <summary>
    ''' (T572) Un rapport (g = Bilan ou Resultats) tel que la source l'a produit, gardé à
    ''' l'extraction dans staging.RapportImport / RapportImportLigne (s0811), et le même
    ''' rapport de 60secondes pour la même période (s0086 / s0085). Lecture seule.
    ''' </summary>
    Private Function RapportsQbo(g As String) As Object
        Dim bilan As Boolean = Not String.Equals(g, "Resultats", StringComparison.OrdinalIgnoreCase)
        Dim genre As String = If(bilan, "Bilan", "Resultats")
        Dim ds As DataSet = Lire("s0811GetRapportImport")
        Dim tEnt As DataTable = Table(ds, 0), tLig As DataTable = Table(ds, 1)
        Dim rapport As Object = Nothing
        Dim dDebut As Date = New Date(Date.Today.Year, 1, 1), dFin As Date = Date.Today, trouve As Boolean = False
        If tEnt IsNot Nothing Then
            For Each r As DataRow In tEnt.Rows
                If Not String.Equals(Txt(r, "Genre"), genre, StringComparison.OrdinalIgnoreCase) Then Continue For
                Dim id As Integer = Ent(r, "Id")
                Dim lignes As New List(Of Object)
                If tLig IsNot Nothing Then
                    For Each l As DataRow In tLig.Select("RapportId = " & id, "Ordre")
                        lignes.Add(New With {.s = Txt(l, "Section"), .niv = Ent(l, "Niveau"), .lib = Txt(l, "Libelle"),
                                             .mt = If(IsDBNull(l("Montant")), "", Montant(Dec(l, "Montant"))),
                                             .tot = Not IsDBNull(l("EstTotal")) AndAlso CBool(l("EstTotal"))})
                    Next
                End If
                If Not IsDBNull(r("DateDebut")) Then dDebut = CDate(r("DateDebut")).Date
                If Not IsDBNull(r("DateFin")) Then dFin = CDate(r("DateFin")).Date
                trouve = True
                rapport = New With {.genre = Txt(r, "Genre"),
                                    .debut = If(IsDBNull(r("DateDebut")), "", CDate(r("DateDebut")).ToString("yyyy-MM-dd")),
                                    .fin = If(IsDBNull(r("DateFin")), "", CDate(r("DateFin")).ToString("yyyy-MM-dd")),
                                    .le = If(IsDBNull(r("Created")), "", CDate(r("Created")).ToString("yyyy-MM-dd HH:mm")),
                                    .lignes = lignes}
                Exit For
            Next
        End If
        ' Le même rapport dans 60secondes, à la même date (fin de la journée comprise).
        Dim finJour As Date = dFin.AddDays(1).AddSeconds(-1)
        Dim l60 As New List(Of Object)
        Try
            If bilan Then
                Dim d6 As DataSet = Lire("s0086GetBilan", New SqlClient.SqlParameter("@DateBilan", finJour))
                Dim dt As DataTable = Table(d6, 0)
                Dim bn As Decimal = 0
                Dim rb As DataRow = Rang0(Table(d6, 1))
                If rb IsNot Nothing AndAlso Not IsDBNull(rb("BeneficeNet")) Then bn = CDec(rb("BeneficeNet"))
                l60.Add(New With {.niv = 0, .lib = T("Actif", "Assets", "Activo"), .mt = "", .tot = False})
                Dim act As Decimal = Section60(l60, dt, "ACT-CT", T("Actif à court terme", "Current assets", "Activo corriente")) +
                                     Section60(l60, dt, "ACT-LT", T("Actif à long terme", "Long-term assets", "Activo no corriente"))
                l60.Add(New With {.niv = 0, .lib = T("Total de l'actif", "Total assets", "Total del activo"), .mt = Montant(act), .tot = True})
                l60.Add(New With {.niv = 0, .lib = T("Passif et capitaux propres", "Liabilities and equity", "Pasivo y patrimonio"), .mt = "", .tot = False})
                Dim pas As Decimal = Section60(l60, dt, "PAS-CT", T("Passif à court terme", "Current liabilities", "Pasivo corriente")) +
                                     Section60(l60, dt, "PAS-LT", T("Passif à long terme", "Long-term liabilities", "Pasivo no corriente"))
                l60.Add(New With {.niv = 1, .lib = T("Total du passif", "Total liabilities", "Total del pasivo"), .mt = Montant(pas), .tot = True})
                Dim cp As Decimal = Section60(l60, dt, "CP", T("Capitaux propres", "Equity", "Patrimonio"), bn)
                l60.Add(New With {.niv = 0, .lib = T("Total du passif et des capitaux propres", "Total liabilities and equity", "Total del pasivo y patrimonio"), .mt = Montant(pas + cp), .tot = True})
            Else
                Dim dt As DataTable = Table(Lire("s0085GetEtatResultats", New SqlClient.SqlParameter("@DateDebut", dDebut), New SqlClient.SqlParameter("@DateFin", finJour)), 0)
                Dim rev As Decimal = Section60(l60, dt, "REV", T("Revenus", "Revenue", "Ingresos"))
                Dim cdv As Decimal = Section60(l60, dt, "CDV", T("Coût des ventes", "Cost of sales", "Costo de ventas"))
                If cdv <> 0 Then l60.Add(New With {.niv = 0, .lib = T("Bénéfice brut", "Gross profit", "Beneficio bruto"), .mt = Montant(rev - cdv), .tot = True})
                Dim chg As Decimal = Section60(l60, dt, "CHG-EXP", T("Charges d'exploitation", "Operating expenses", "Gastos de explotación"))
                Dim imp As Decimal = Section60(l60, dt, "IMP-EXT", T("Impôts et éléments extraordinaires", "Taxes and extraordinary items", "Impuestos y partidas extraordinarias"))
                l60.Add(New With {.niv = 0, .lib = T("Bénéfice net", "Net income", "Beneficio neto"), .mt = Montant(rev - cdv - chg - imp), .tot = True})
            End If
        Catch
            l60.Clear()
        End Try
        Return New With {.ok = True, .logiciel = NomSource().Split(","c)(0), .genre = genre, .rapport = rapport, .trouve = trouve,
                         .debut = dDebut.ToString("yyyy-MM-dd"), .fin = dFin.ToString("yyyy-MM-dd"), .lignes60 = l60}
    End Function

    ''' <summary>
    ''' Une section d'un rapport de 60secondes (s0085 / s0086) au format des lignes de la
    ''' source : l'en-tête, ses sous-classes et leurs comptes non nuls, les totaux. Rend le
    ''' total de la section. beneficeNet (bilan, capitaux propres) s'ajoute à la section.
    ''' </summary>
    Private Function Section60(l60 As List(Of Object), dt As DataTable, code As String, titre As String, Optional beneficeNet As Decimal? = Nothing) As Decimal
        Dim total As Decimal = 0
        If dt Is Nothing Then Return 0
        Dim rangs = dt.Rows.Cast(Of DataRow)().Where(Function(r) Txt(r, "ClasseParentCode") = code AndAlso Dec(r, "Solde") <> 0).ToList()
        If rangs.Count = 0 AndAlso (Not beneficeNet.HasValue OrElse beneficeNet.Value = 0) Then Return 0
        l60.Add(New With {.niv = 1, .lib = titre, .mt = "", .tot = False})
        Dim sousClasses = rangs.Select(Function(r) Txt(r, "SousClasseDescription")).Distinct().ToList()
        For Each sc As String In sousClasses
            Dim sousTotal As Decimal = 0
            Dim scNom As String = sc
            Dim deLaSc = rangs.Where(Function(r) Txt(r, "SousClasseDescription") = scNom).ToList()
            If sousClasses.Count > 1 Then l60.Add(New With {.niv = 2, .lib = sc, .mt = "", .tot = False})
            For Each r As DataRow In deLaSc
                Dim s As Decimal = Dec(r, "Solde")
                sousTotal += s
                l60.Add(New With {.niv = If(sousClasses.Count > 1, 3, 2), .lib = (Txt(r, "Numero") & " " & Txt(r, "Nom")).Trim(), .mt = Montant(s), .tot = False})
            Next
            If sousClasses.Count > 1 Then l60.Add(New With {.niv = 2, .lib = String.Format(T("Total — {0}", "Total — {0}", "Total — {0}"), sc), .mt = Montant(sousTotal), .tot = True})
            total += sousTotal
        Next
        If beneficeNet.HasValue AndAlso beneficeNet.Value <> 0 Then
            l60.Add(New With {.niv = 2, .lib = If(beneficeNet.Value >= 0, T("Bénéfice net de l'exercice", "Net income for the year", "Beneficio neto del ejercicio"), T("Perte nette de l'exercice", "Net loss for the year", "Pérdida neta del ejercicio")),
                              .mt = Montant(beneficeNet.Value), .tot = False})
            total += beneficeNet.Value
        End If
        l60.Add(New With {.niv = 1, .lib = String.Format(T("Total — {0}", "Total — {0}", "Total — {0}"), titre), .mt = Montant(total), .tot = True})
        Return total
    End Function

    Private Function Controle() As Object
        Dim verifs As New List(Of Object)
        Dim ecartsBal As New List(Of Object), pieces As New List(Of Object), planBal As New List(Of Object)

        ' ---- 1. Plan comptable ------------------------------------------------
        Dim total As Integer = 0, aDecider As Integer = 0, resteACreer As Integer = 0, lies As Integer = 0
        Try
            Dim st As DataRow = Rang0(Table(Lire("s0758StatsCorrespondance"), 0))
            total = Ent(st, "Total") : aDecider = Ent(st, "ADecider") : lies = Ent(st, "Decides")
            Dim t0 As DataTable = Table(Lire("s0766GetAAppliquer"), 0)
            resteACreer = If(t0 Is Nothing, 0, t0.Rows.Count)
        Catch
        End Try
        verifs.Add(New With {
            .k = "plan", .titre = T("Plan comptable", "Chart of accounts", "Plan contable"),
            .etat = If(total = 0, "vide", If(aDecider = 0 AndAlso resteACreer = 0, "ok", "attention")),
            .texte = If(total = 0, T("Aucun plan comptable dans la source.", "No chart of accounts in the source.", "Ningún plan contable en el origen."),
                     If(aDecider = 0 AndAlso resteACreer = 0,
                        String.Format(T("Les {0} comptes de la source sont décidés : liés, créés ou ignorés.", "All {0} source accounts are decided: matched, created or ignored.", "Las {0} cuentas del origen están decididas: vinculadas, creadas o ignoradas."), total),
                        String.Format(T("{0} comptes restent à décider et {1} à créer au plan.", "{0} accounts are still to decide and {1} to create in the chart.", "Quedan {0} cuentas por decidir y {1} por crear en el plan."), aDecider, resteACreer)))})

        ' ---- 2. Balance de vérification face au grand livre -------------------
        Dim bal As DataTable = Nothing, balFin As String = "", controleMode As Boolean = False
        Try
            bal = Table(Lire("s0770GetBalanceVerification"), 0)
            If bal IsNot Nothing AndAlso bal.Rows.Count > 0 Then controleMode = Not BalanceDOuverture(bal, balFin)
        Catch
        End Try
        Dim nbBal As Integer = If(bal Is Nothing, 0, bal.Rows.Count)
        Dim dFin As Date
        If nbBal = 0 Then
            verifs.Add(New With {.k = "balance", .titre = T("Balance de vérification", "Trial balance", "Balanza de comprobación"), .etat = "vide",
                                 .texte = T("Aucune balance de vérification dans la source : rien à comparer au grand livre.", "No trial balance in the source: nothing to compare with the general ledger.", "Ninguna balanza de comprobación en el origen: nada que comparar con el libro mayor.")})
        ElseIf controleMode AndAlso Date.TryParseExact(balFin, "yyyy-MM-dd", CultureInfo.InvariantCulture, DateTimeStyles.None, dFin) Then
            Dim rs As DataSet = Nothing
            Try
                rs = Lire("s1078ControleRepriseBalance", New SqlClient.SqlParameter("@DateFin", dFin))
            Catch
            End Try
            Dim res As DataRow = Rang0(Table(rs, 1))
            Dim nbEcarts As Integer = Ent(res, "NbEcarts"), nbComptes As Integer = Ent(res, "NbComptes"), nbNonLies As Integer = Ent(res, "NbNonLies")
            Dim nonValidees As Integer = Ent(res, "NbEcrituresNonValidees")
            Dim tEcarts As DataTable = Table(rs, 0)
            If tEcarts IsNot Nothing Then
                For Each r As DataRow In tEcarts.Rows
                    ecartsBal.Add(New With {.compte = Txt(r, "Compte"), .nom = Txt(r, "Nom"), .source = Montant(Dec(r, "Source")),
                                            .soixante = Montant(Dec(r, "Soixante")), .ecart = Montant(Dec(r, "Ecart")), .nonLie = Txt(r, "NonLie") = "True",
                                            .vs = Dec(r, "Source"), .v60 = Dec(r, "Soixante"), .ve = Dec(r, "Ecart")})
                Next
            End If
            Dim phrase As String = String.Format(T("Au {0}, la balance de la source ({1} lignes, {2} de débits et de crédits) est comparée au grand livre de 60secondes, compte par compte ({3} comptes).",
                                                   "At {0}, the source trial balance ({1} lines, {2} of debits and credits) is compared with the 60secondes general ledger, account by account ({3} accounts).",
                                                   "Al {0}, la balanza del origen ({1} líneas, {2} de débitos y créditos) se compara con el libro mayor de 60secondes, cuenta por cuenta ({3} cuentas)."),
                                                 balFin, nbBal, Montant(Dec(res, "TotalDebitSource")), nbComptes)
            If nbEcarts = 0 Then
                phrase &= " " & T("Tous les soldes concordent.", "All balances match.", "Todos los saldos concuerdan.")
            Else
                phrase &= " " & String.Format(T("{0} comptes ont un écart (total des écarts : {1}).", "{0} accounts have a difference (total of differences: {1}).", "{0} cuentas tienen una diferencia (total de diferencias: {1})."), nbEcarts, Montant(Dec(res, "TotalEcarts")))
            End If
            If nbNonLies > 0 Then phrase &= " " & String.Format(T("{0} lignes de la balance ne tombent sur aucun compte de 60secondes.", "{0} trial balance lines land on no 60secondes account.", "{0} líneas de la balanza no caen en ninguna cuenta de 60secondes."), nbNonLies)
            If nonValidees > 0 Then phrase &= " " & String.Format(T("{0} écritures ne sont pas validées : elles ne comptent pas.", "{0} entries are not validated: they do not count.", "{0} asientos no están validados: no cuentan."), nonValidees)
            verifs.Add(New With {.k = "balance", .titre = T("Balance de vérification et grand livre", "Trial balance and general ledger", "Balanza de comprobación y libro mayor"),
                                 .etat = If(nbEcarts = 0 AndAlso nbNonLies = 0, "ok", "ecart"), .texte = phrase})
        Else
            ' La balance a servi aux soldes d'ouverture : on vérifie l'écriture.
            Dim statut As String = "", message As String = ""
            Try
                Dim dsO As DataSet = SoldesOuverture(False)
                Dim ouv As DataRow = Rang0(Table(dsO, dsO.Tables.Count - 1))
                statut = Txt(ouv, "Statut") : message = Txt(ouv, "Message")
            Catch
            End Try
            verifs.Add(New With {.k = "balance", .titre = T("Soldes d'ouverture", "Opening balances", "Saldos de apertura"),
                                 .etat = If(statut = "EXISTE", "ok", "attention"),
                                 .texte = If(statut = "EXISTE",
                                             T("La balance de la source a servi aux soldes d'ouverture : l'écriture OUV-REPRISE est au Journal général.", "The source trial balance was used for the opening balances: the OUV-REPRISE entry is in the General journal.", "La balanza del origen sirvió para los saldos de apertura: el asiento OUV-REPRISE está en el Diario general."),
                                             If(message <> "", message, T("Les soldes d'ouverture ne sont pas encore passés.", "The opening balances are not recorded yet.", "Los saldos de apertura aún no están registrados.")))})
        End If

        ' ---- 2 b. Dans la source : balance de vérification face au plan comptable
        ' (deux rapports de QuickBooks, s1084). Les revenus et dépenses n'ont pas de
        ' solde au plan : leur cumul à la balance est normal.
        If nbBal > 0 Then
            Dim dPB As Date
            If Not Date.TryParseExact(balFin, "yyyy-MM-dd", CultureInfo.InvariantCulture, DateTimeStyles.None, dPB) Then dPB = Date.Today
            Dim rsPB As DataSet = Nothing
            Try
                rsPB = Lire("s1084ControleReprisePlanBalance", New SqlClient.SqlParameter("@DateFin", dPB))
            Catch
            End Try
            Dim tPB As DataTable = Table(rsPB, 0)
            Dim resPB As DataRow = Rang0(Table(rsPB, 1))
            If tPB IsNot Nothing Then
                For Each r As DataRow In tPB.Rows
                    Dim motifPB As String = Txt(r, "Motif"), sensPB As Boolean = Txt(r, "Sens") = "True"
                    Dim libPB As String
                    Select Case motifPB
                        Case "OK" : libPB = T("Concorde", "Matches", "Concuerda")
                        Case "RESULTAT" : libPB = T("Revenu ou dépense : pas de solde au plan (normal)", "Revenue or expense: no balance in the chart (normal)", "Ingreso o gasto: sin saldo en el plan (normal)")
                        Case "ABSENT_PLAN" : libPB = T("Absent du plan comptable", "Missing from the chart of accounts", "Ausente del plan contable")
                        Case "ABSENT_BALANCE" : libPB = T("Absent de la balance", "Missing from the trial balance", "Ausente de la balanza")
                        Case Else : libPB = T("Écart", "Difference", "Diferencia")
                    End Select
                    If sensPB Then libPB &= " · " & T("solde de sens inhabituel", "unusual balance side", "saldo de sentido inusual")
                    Dim aPlan As Boolean = Not IsDBNull(r("SoldePlan")), aBal As Boolean = Not IsDBNull(r("SoldeBalance"))
                    planBal.Add(New With {
                        .compte = Txt(r, "Compte"), .nom = Txt(r, "Nom"), .type = Txt(r, "TypeNormalise"),
                        .source = If(aPlan, Montant(Dec(r, "SoldePlan")), ""), .soixante = If(aBal, Montant(Dec(r, "SoldeBalance")), ""),
                        .ecart = Montant(Dec(r, "Ecart")), .motif = libPB,
                        .normal = (motifPB = "OK" OrElse motifPB = "RESULTAT") AndAlso Not sensPB,
                        .aEcart = motifPB <> "OK" AndAlso motifPB <> "RESULTAT",
                        .det = If(aPlan, Txt(r, "Det"), ""), .dfin = dPB.ToString("yyyy-MM-dd"),
                        .vs = Dec(r, "SoldePlan"), .v60 = Dec(r, "SoldeBalance"), .ve = Dec(r, "Ecart")})
                Next
            End If
            Dim nbEcPB As Integer = Ent(resPB, "NbEcarts"), nbSensPB As Integer = Ent(resPB, "NbSens"), nbResPB As Integer = Ent(resPB, "NbResultat")
            Dim nbApres As Integer = Ent(resPB, "NbPiecesApres")
            Dim phrasePB As String = String.Format(T("Dans {0}, le solde de chaque compte du plan comptable comparé à la balance de vérification au {1} : {2} comptes concordent.",
                                                     "In {0}, each chart of accounts balance compared with the trial balance at {1}: {2} accounts match.",
                                                     "En {0}, el saldo de cada cuenta del plan contable comparado con la balanza al {1}: {2} cuentas concuerdan."),
                                                   NomSource().Split(","c)(0), dPB.ToString("yyyy-MM-dd"), Ent(resPB, "NbOk"))
            If nbResPB > 0 Then phrasePB &= " " & String.Format(T("{0} revenus et dépenses n'ont pas de solde au plan (normal : la balance en montre le cumul de l'exercice).", "{0} revenues and expenses have no balance in the chart (normal: the trial balance shows the year-to-date total).", "{0} ingresos y gastos no tienen saldo en el plan (normal: la balanza muestra el acumulado del ejercicio)."), nbResPB)
            If nbEcPB > 0 Then phrasePB &= " " & String.Format(T("{0} comptes diffèrent (total des écarts : {1}).", "{0} accounts differ (total of differences: {1}).", "{0} cuentas difieren (total de diferencias: {1})."), nbEcPB, Montant(Dec(resPB, "TotalEcarts")))
            If nbEcPB > 0 AndAlso nbApres > 0 Then phrasePB &= " " & String.Format(T("{0} pièces datées après le {1} ({2}) entrent au solde du plan mais pas à la balance : elles expliquent souvent l'écart des comptes clients, fournisseurs et taxes.", "{0} documents dated after {1} ({2}) count in the chart balance but not in the trial balance: they often explain the receivables, payables and tax differences.", "{0} documentos con fecha posterior al {1} ({2}) cuentan en el saldo del plan pero no en la balanza: suelen explicar la diferencia de cuentas por cobrar, por pagar e impuestos."), nbApres, dPB.ToString("yyyy-MM-dd"), Montant(Dec(resPB, "TotalPiecesApres")))
            If nbSensPB > 0 Then phrasePB &= " " & String.Format(T("{0} comptes ont un solde de sens inhabituel (normal pour un contre-compte, sinon à vérifier).", "{0} accounts have an unusual balance side (normal for a contra account, otherwise check it).", "{0} cuentas tienen un saldo de sentido inusual (normal para una contracuenta, si no, verifíquelo)."), nbSensPB)
            verifs.Add(New With {.k = "planbal", .titre = String.Format(T("{0} : balance de vérification et plan comptable", "{0}: trial balance and chart of accounts", "{0}: balanza de comprobación y plan contable"), NomSource().Split(","c)(0)),
                                 .etat = If(tPB Is Nothing OrElse tPB.Rows.Count = 0, "vide", If(nbEcPB = 0 AndAlso nbSensPB = 0, "ok", "attention")),
                                 .texte = phrasePB})
        End If

        ' ---- 3. Factures et autres pièces ---------------------------------------
        Dim nonComptaNormales As Integer = 0
        NbNonComptabilisees()   ' lit la fin d'exercice (_finExercice) et les pièces postérieures (_apresFin)
        Dim dsD As DataSet = Nothing
        Try
            dsD = Lire("s1079ControleRepriseDocuments")
        Catch
        End Try
        Dim parType As DataTable = Table(dsD, 0)
        Dim nbSrc As Integer = 0, nbNonRepris As Integer = 0, nbEcartM As Integer = 0, nbNonCompta As Integer = 0, nbSansTiers As Integer = 0
        Dim lignesDoc As New List(Of String)
        If parType IsNot Nothing Then
            For Each r As DataRow In parType.Rows
                nbSrc += Ent(r, "NbSource") : nbNonRepris += Ent(r, "NbNonRepris") : nbEcartM += Ent(r, "NbEcartMontant")
                nbNonCompta += Ent(r, "NbNonComptabilises") : nbSansTiers += Ent(r, "NbSansTiers")
                lignesDoc.Add(String.Format(T("{0} : {1} dans la source ({2}), {3} dans 60secondes ({4})", "{0}: {1} in the source ({2}), {3} in 60secondes ({4})", "{0}: {1} en el origen ({2}), {3} en 60secondes ({4})"),
                                            NomTypePiece(Ent(r, "DocumentTypeId")), Ent(r, "NbSource"), Montant(Dec(r, "TotalSource")), Ent(r, "NbRepris"), Montant(Dec(r, "TotalRepris"))))
            Next
        End If
        Dim det As DataTable = Table(dsD, 1)
        If det IsNot Nothing Then
            For Each r As DataRow In det.Rows
                Dim motif As String = Txt(r, "Motif")
                Dim apres As Boolean = False, avant As Boolean = False
                If motif = "NON_COMPTA" AndAlso _finExercice.HasValue AndAlso Not IsDBNull(r("DateDocument")) Then
                    apres = Convert.ToDateTime(r("DateDocument")).Date > _finExercice.Value.Date
                End If
                If motif = "NON_COMPTA" AndAlso _debutExercice.HasValue AndAlso Not IsDBNull(r("DateDocument")) Then
                    avant = Convert.ToDateTime(r("DateDocument")).Date < _debutExercice.Value.Date   ' T536
                End If
                If apres OrElse avant Then nonComptaNormales += 1
                Dim libMotif As String
                Select Case motif
                    Case "NON_REPRIS" : libMotif = T("Non reprise", "Not brought over", "No retomada") & If(Txt(r, "Anomalie") <> "", " : " & Txt(r, "Anomalie"), "")
                    Case "ECART" : libMotif = T("Montant différent", "Different amount", "Importe diferente")
                    Case Else : libMotif = If(avant, String.Format(T("Avant le début de l'exercice ({0}) : déjà dans les soldes d'ouverture, normal", "Before the fiscal year start ({0}): already in the opening balances, as expected", "Anterior al inicio del ejercicio ({0}): ya en los saldos de apertura, normal"), JourLisible(_debutExercice)), If(apres, String.Format(T("Après la fin d'exercice ({0}) : en brouillon, normal", "After the fiscal year end ({0}): draft, as expected", "Posterior al cierre del ejercicio ({0}): en borrador, normal"), FinExerciceLisible()),
                                              T("Non comptabilisée", "Not posted", "No contabilizada")))
                End Select
                pieces.Add(New With {.genre = NomTypePiece(Ent(r, "DocumentTypeId")), .numero = Txt(r, "Numero"),
                                     .dt = If(IsDBNull(r("DateDocument")), "", Convert.ToDateTime(r("DateDocument")).ToString("yyyy-MM-dd")),
                                     .tiers = Txt(r, "TiersNom"), .source = Montant(Dec(r, "TotalSource")),
                                     .soixante = If(IsDBNull(r("Total60")), "", Montant(Dec(r, "Total60"))), .motif = libMotif,
                                     .vs = Dec(r, "TotalSource"), .v60 = Dec(r, "Total60"),
                                     .grave = motif <> "NON_COMPTA" OrElse Not (apres OrElse avant)})
            Next
        End If
        Dim nonComptaVrais As Integer = Math.Max(0, nbNonCompta - nonComptaNormales)
        Dim texteDoc As String
        If nbSrc = 0 Then
            texteDoc = T("Aucune facture dans la source.", "No invoices in the source.", "Ninguna factura en el origen.")
        Else
            texteDoc = String.Join(" · ", lignesDoc) & "."
            If nbNonRepris > 0 Then texteDoc &= " " & String.Format(T("{0} pièces ne sont pas reprises.", "{0} documents are not brought over.", "{0} documentos no están retomados."), nbNonRepris)
            If nbEcartM > 0 Then texteDoc &= " " & String.Format(T("{0} pièces ont un montant différent de la source.", "{0} documents have an amount different from the source.", "{0} documentos tienen un importe diferente del origen."), nbEcartM)
            If nonComptaVrais > 0 Then texteDoc &= " " & String.Format(T("{0} pièces ne sont pas comptabilisées.", "{0} documents are not posted.", "{0} documentos no están contabilizados."), nonComptaVrais)
            If nonComptaNormales > 0 Then texteDoc &= " " & String.Format(T("{0} pièces datées hors de l'exercice (avant le début ou après la fin) restent en brouillon, comme prévu.", "{0} documents dated outside the fiscal year (before the start or after the end) stay as drafts, as expected.", "{0} documentos con fecha posterior al cierre quedan en borrador, como se esperaba."), nonComptaNormales)
            If nbSansTiers > 0 Then texteDoc &= " " & String.Format(T("{0} dépenses sans fournisseur dans la source ne deviennent pas des factures (normal).", "{0} expenses with no supplier in the source do not become invoices (as expected).", "{0} gastos sin proveedor en el origen no se convierten en facturas (normal)."), nbSansTiers)
        End If
        verifs.Add(New With {.k = "factures", .titre = T("Factures et autres pièces", "Invoices and other documents", "Facturas y otros documentos"),
                             .etat = If(nbSrc = 0, "vide", If(nbNonRepris > 0 OrElse nbEcartM > 0, "ecart", If(nonComptaVrais > 0, "attention", "ok"))),
                             .texte = texteDoc})

        ' ---- 4. Clients, fournisseurs, produits ---------------------------------
        Dim lignesF As New List(Of String), resteF As Integer = 0, errF As Integer = 0, totF As Integer = 0
        For Each def As String() In {
                New String() {"Client", T("Clients", "Customers", "Clientes")},
                New String() {"Fournisseur", T("Fournisseurs", "Suppliers", "Proveedores")},
                New String() {"Produit", T("Produits et services", "Products and services", "Productos y servicios")}}
            Dim fid As Integer = 0, r As DataRow = Nothing
            Try
                r = FichierImport(def(0), fid)
            Catch
            End Try
            Dim lignes As Integer = Ent(r, "Lignes")
            If lignes = 0 Then Continue For
            totF += lignes : resteF += Ent(r, "Nouveaux") : errF += Ent(r, "Erreurs")
            lignesF.Add(String.Format(T("{0} : {1} dans la source, {2} créés, {3} déjà là, {4} restants", "{0}: {1} in the source, {2} created, {3} already there, {4} remaining", "{0}: {1} en el origen, {2} creados, {3} ya existentes, {4} restantes"),
                                      def(1), lignes, Ent(r, "Crees"), Ent(r, "Existants"), Ent(r, "Nouveaux")))
        Next
        verifs.Add(New With {.k = "fiches", .titre = T("Clients, fournisseurs et produits", "Customers, suppliers and products", "Clientes, proveedores y productos"),
                             .etat = If(totF = 0, "vide", If(resteF = 0 AndAlso errF = 0, "ok", "attention")),
                             .texte = If(totF = 0, T("Aucune fiche dans la source.", "No records in the source.", "Ninguna ficha en el origen."),
                                         String.Join(" · ", lignesF) & "." & If(errF > 0, " " & String.Format(T("{0} lignes en erreur.", "{0} lines in error.", "{0} líneas con error."), errF), ""))})

        ' ---- 5. Taxes -----------------------------------------------------------
        Dim tx As DataRow = Nothing
        Try
            tx = Rang0(Table(Lire("s0871GetTaxesImportEcran"), 0))
        Catch
        End Try
        Dim inconnus As Integer = Ent(tx, "NbCodesInconnus")
        Dim et9b As DataRow = Nothing
        Try
            et9b = Rang0(Table(Lire("s1177GetEtatTaxesCodes"), 0))
        Catch
        End Try
        Dim nbSrcTx As Integer = Ent(et9b, "NbSource"), aVerserTx As Integer = Ent(et9b, "NbAVerser"), aCompleterTx As Integer = Ent(et9b, "NbACompleter")
        verifs.Add(New With {.k = "taxes", .titre = T("Codes et taux de taxe", "Tax codes and rates", "Códigos y tasas de impuesto"),
                             .etat = If(nbSrcTx = 0, "vide", If(aVerserTx = 0 AndAlso aCompleterTx = 0 AndAlso inconnus = 0, "ok", "attention")),
                             .texte = If(nbSrcTx = 0, T("Aucun code de taxe dans la source.", "No tax codes in the source.", "Ningún código de impuesto en el origen."),
                                         String.Format(T("{0} codes de taxe : {1} dans 60secondes, {2} à verser, {3} à compléter, {4} inconnus.", "{0} tax codes: {1} in 60secondes, {2} to bring over, {3} to complete, {4} unknown.", "{0} códigos de impuesto: {1} en 60secondes, {2} por traer, {3} por completar, {4} desconocidos."),
                                                       nbSrcTx, nbSrcTx - aVerserTx, aVerserTx, aCompleterTx, inconnus))})

        ' ---- 6. Paiements et autres opérations ---------------------------------
        Dim nbInscrits As Integer = 0, nbAInscrire As Integer = 0, opsInscrites As Integer = 0, opsAInscrire As Integer = 0
        Try
            Dim bil As DataSet = ApideckExtraction.ReprendreReglementsImport(Company, UserId, True)
            Dim rb As DataRow = Rang0(Table(bil, bil.Tables.Count - 1))
            nbInscrits = Ent(rb, "NbDejaRepris") : nbAInscrire = Ent(rb, "NbRestants")
        Catch
        End Try
        Try
            Dim bo As DataSet = ApideckExtraction.ReprendreOperationsImport(Company, UserId, True)
            Dim ro As DataRow = Rang0(Table(bo, bo.Tables.Count - 1))
            opsInscrites = Ent(ro, "NbDejaReprises") : opsAInscrire = Ent(ro, "NbRestants") + Ent(ro, "NbDepensesACorriger")
        Catch
        End Try
        Dim totP As Integer = nbInscrits + nbAInscrire + opsInscrites + opsAInscrire
        verifs.Add(New With {.k = "paiements", .titre = T("Paiements et autres opérations", "Payments and other operations", "Pagos y otras operaciones"),
                             .etat = If(totP = 0, "vide", If(nbAInscrire = 0 AndAlso opsAInscrire = 0, "ok", "attention")),
                             .texte = If(totP = 0, T("Aucun paiement ni opération dans la source.", "No payments or operations in the source.", "Ningún pago ni operación en el origen."),
                                         String.Format(T("Paiements : {0} au grand livre, {1} à inscrire. Autres opérations (dépôts, virements, écritures) : {2} au grand livre, {3} à inscrire.",
                                                         "Payments: {0} in the general ledger, {1} to record. Other operations (deposits, transfers, entries): {2} in the general ledger, {3} to record.",
                                                         "Pagos: {0} en el libro mayor, {1} por registrar. Otras operaciones (depósitos, transferencias, asientos): {2} en el libro mayor, {3} por registrar."),
                                                       nbInscrits, nbAInscrire, opsInscrites, opsAInscrire))})

        Dim aRegarder As Integer = 0
        For Each v As Object In verifs
            Dim e As String = CStr(v.GetType().GetProperty("etat").GetValue(v, Nothing))
            If e = "ecart" OrElse e = "attention" Then aRegarder += 1
        Next
        Return New With {.ok = True, .verifs = verifs, .ecartsBalance = ecartsBal, .pieces = pieces, .planBal = planBal, .aRegarder = aRegarder,
                         .quand = Date.Now.ToString("yyyy-MM-dd HH:mm"), .logiciel = NomSource().Split(","c)(0), .approbation = LireApprobation(),
                         .culture = If(CurrentLang = "en", "en-CA", "fr-CA")}
    End Function

    Private Function NomTypePiece(id As Integer) As String
        Select Case id
            Case 1 : Return T("Factures clients", "Customer invoices", "Facturas de clientes")
            Case 2 : Return T("Factures fournisseurs", "Supplier bills", "Facturas de proveedores")
            Case 3 : Return T("Avoirs clients", "Customer credit notes", "Notas de crédito de clientes")
            Case 4 : Return T("Avoirs fournisseurs", "Supplier credit notes", "Notas de crédito de proveedores")
            Case 6 : Return T("Dépenses", "Expenses", "Gastos")
            Case 7 : Return T("Reçus de vente", "Sales receipts", "Recibos de venta")
            Case Else : Return T("Autres pièces", "Other documents", "Otros documentos")
        End Select
    End Function

    Private Function T(fr As String, en As String, es As String) As String
        Select Case CurrentLang
            Case "en" : Return en
            Case "es" : Return es
            Case Else : Return fr
        End Select
    End Function

    ''' <summary>
    ''' Les ressources que lit l'extraction en direct, dans l'ordre du catalogue,
    ''' pour la fenêtre de lecture : clé, libellé et groupe dans la langue de
    ''' l'utilisateur (le catalogue n'a que le français).
    ''' </summary>
    Private Function RessourcesLecture() As Object
        Dim tr As New Dictionary(Of String, String()) From {
            {"company-info", {"Company information", "Información de la empresa"}},
            {"ledger-accounts", {"Chart of accounts", "Plan contable"}},
            {"tax-rates", {"Taxes", "Impuestos"}},
            {"payment-methods", {"Payment methods", "Formas de pago"}},
            {"terms", {"Payment terms", "Condiciones de pago"}},
            {"tracking-categories", {"Tracking categories", "Categorías de seguimiento"}},
            {"departments", {"Departments", "Departamentos"}},
            {"locations", {"Locations", "Ubicaciones"}},
            {"classes", {"Classes", "Clases"}},
            {"tax-agencies", {"Tax agencies", "Agencias tributarias"}},
            {"currencies", {"Currencies and exchange rates", "Monedas y tipos de cambio"}},
            {"employees-native", {"Employees", "Empleados"}},
            {"recurring-transactions", {"Recurring transactions", "Transacciones recurrentes"}},
            {"customers", {"Customers", "Clientes"}},
            {"suppliers", {"Suppliers", "Proveedores"}},
            {"invoice-items", {"Products and services", "Productos y servicios"}},
            {"invoices", {"Customer invoices", "Facturas de clientes"}},
            {"credit-notes", {"Credit notes", "Notas de crédito"}},
            {"sales-receipts", {"Sales receipts", "Recibos de venta"}},
            {"quotes", {"Estimates", "Presupuestos"}},
            {"payments", {"Customer payments", "Cobros"}},
            {"refunds", {"Refunds", "Reembolsos"}},
            {"bills", {"Supplier bills", "Facturas de proveedores"}},
            {"bill-credit-notes", {"Supplier credit notes", "Notas de crédito de proveedores"}},
            {"bill-payments", {"Bill payments", "Pagos a proveedores"}},
            {"purchase-orders", {"Purchase orders", "Órdenes de compra"}},
            {"expenses", {"Expenses", "Gastos"}},
            {"journal-entries", {"Journal entries", "Asientos de diario"}},
            {"general-ledger", {"General ledger", "Libro mayor"}},
            {"balance-sheet", {"Balance sheet", "Balance general"}},
            {"profit-and-loss", {"Profit and loss", "Estado de resultados"}},
            {"aged-debtors", {"Aged receivables", "Antigüedad de clientes"}},
            {"aged-creditors", {"Aged payables", "Antigüedad de proveedores"}},
            {"trial-balance", {"Trial balance", "Balanza de comprobación"}},
            {"tax-summary", {"Tax report", "Informe de impuestos"}},
            {"bank-accounts", {"Bank accounts and balances", "Cuentas y saldos bancarios"}},
            {"uncleared", {"Uncleared transactions", "Operaciones no conciliadas"}},
            {"das", {"Source deduction remittances", "Remesas de retenciones"}},
            {"inventory", {"Inventory", "Inventario"}},
            {"attachments", {"Attachments", "Archivos adjuntos"}},
            {"attachments-all", {"Attachments of all entities, with files", "Adjuntos de todas las entidades, con archivos"}},
            {"bank-movements", {"Bank deposits and transfers", "Depósitos y transferencias bancarias"}},
            {"budgets", {"Budgets", "Presupuestos anuales"}},
            {"time-activities", {"Timesheets", "Hojas de horas"}}
        }
        Dim court As New Dictionary(Of String, String()) From {
            {"Structure", {"Structure", "Structure", "Estructura"}},
            {"Tiers et articles", {"Tiers", "Parties", "Terceros"}},
            {"Ventes", {"Ventes", "Sales", "Ventas"}},
            {"Achats", {"Achats", "Purchases", "Compras"}},
            {"Grand livre", {"Grand livre", "Ledger", "Libro mayor"}},
            {"Contrôle", {"Contrôle", "Review", "Control"}}
        }
        Dim grp As New Dictionary(Of String, String()) From {
            {"Structure", {"Structure", "Estructura"}},
            {"Tiers et articles", {"Parties and items", "Terceros y artículos"}},
            {"Ventes", {"Sales", "Ventas"}},
            {"Achats", {"Purchases", "Compras"}},
            {"Grand livre", {"General ledger", "Libro mayor"}},
            {"Contrôle", {"Review", "Control"}}
        }
        Dim liste As New List(Of Object)
        For Each r As ApideckExtraction.Ressource In ApideckExtraction.Catalogue
            Dim l As String() = Nothing, g As String() = Nothing, c As String() = Nothing
            tr.TryGetValue(r.Cle, l) : grp.TryGetValue(r.Groupe, g) : court.TryGetValue(r.Groupe, c)
            liste.Add(New With {
                .cle = r.Cle,
                .l = If(l Is Nothing, r.Libelle, T(r.Libelle, l(0), l(1))),
                .g = If(g Is Nothing, r.Groupe, T(r.Groupe, g(0), g(1))),
                .c = If(c Is Nothing, r.Groupe, T(c(0), c(1), c(2)))
            })
        Next
        Return liste
    End Function

    Private Function Libelles() As Object
        Return New With {
            .titre = T("Importation des données", "Data import", "Importación de datos"),
            .sousTitre = T("Reprendre une comptabilité tenue ailleurs, dans 60secondes", "Bring accounting kept elsewhere into 60secondes", "Traer a 60secondes una contabilidad llevada en otro lugar"),
            .changer = T("Revenir à l'étape 1", "Back to step 1", "Volver al paso 1"),
            .changerTip = T("Revient à l'étape 1, le choix du logiciel, et oublie les choix faits dans l'assistant : logiciel, date de début de l'exercice, fréquence des taxes. Rien n'est effacé : la comptabilité, les données en préparation et la liaison avec QuickBooks restent telles quelles.", "Goes back to step 1, the software choice, and forgets the choices made in the wizard: software, fiscal year start date, tax frequency. Nothing is erased: the accounting, the prepared data and the QuickBooks link stay as they are.", "Vuelve al paso 1, la elección del software, y olvida las elecciones hechas en el asistente: software, fecha de inicio del ejercicio, frecuencia de impuestos. No se borra nada: la contabilidad, los datos en preparación y la conexión con QuickBooks quedan como están."),
            .origine = T("Origine", "Source", "Origen"),
            .aChoisir = T("À choisir", "To choose", "Por elegir"),
            .origineVia = T("Votre logiciel comptable actuel", "Your current accounting software", "Su software contable actual"),
            .viaDirect = T("En direct · non relié", "Live · not connected", "En directo · no conectado"),
            .viaRelie = T("En direct · relié", "Live · connected", "En directo · conectado"),
            .viaFichiers = T("Par fichiers CSV", "By CSV files", "Por archivos CSV"),
            .destination = T("Destination", "Destination", "Destino"),
            .destVia = T("Québec et Canada", "Québec and Canada", "Quebec y Canadá"),
            .enAttente = T("En attente", "Waiting", "En espera"),
            .fluxRelie = T("Source reliée", "Source connected", "Origen conectado"),
            .fluxFichiers = T("Fichiers à déposer", "Files to drop", "Archivos por depositar"),
            .stRes = T("ressources rapatriées", "resources brought back", "recursos recuperados"),
            .stImp = T("imports obligatoires", "required imports", "importaciones obligatorias"),
            .stEnr = T("enregistrements lus", "records read", "registros leídos"),
            .stSaisie = T("de saisie manuelle évitée*", "of manual entry avoided*", "de captura manual evitada*"),
            .e1 = T("Logiciel", "Software", "Software"),
            .e2 = T("Connexion", "Connection", "Conexión"),
            .e2Fichiers = T("Fichiers", "Files", "Archivos"),
            .e3 = T("Compagnie, clients et fournisseurs", "Company, customers and suppliers", "Compañía, clientes y proveedores"),
            .e4 = T("Plan comptable", "Chart of accounts", "Plan contable"),
            .e5 = T("Produits et factures", "Products and invoices", "Productos y facturas"),
            .e6 = T("Balance, banque, taxes et paie", "Balance, bank, taxes and payroll", "Balanza, banco, impuestos y nómina"),
            .e7 = T("Contrôle", "Review", "Control"),
            .bonjour = T("Bonjour", "Hello", "Hola"),
            .bonjourTexte = T("Je vais reprendre votre comptabilité dans 60secondes. Pour commencer, dites-moi d'où elle vient.", "I will bring your accounting into 60secondes. To start, tell me where it comes from.", "Voy a traer su contabilidad a 60secondes. Para empezar, dígame de dónde viene."),
            .etapeNsur7 = T("Étape {0} sur 7", "Step {0} of 7", "Paso {0} de 7"),
            .question = T("Quel logiciel comptable quittez-vous ?", "Which accounting software are you leaving?", "¿Qué software contable deja?"),
            .lead = T("60 choisit la bonne connexion : lecture en direct quand le logiciel le permet, sinon les exports à déposer, écran par écran.", "60 picks the right connection: live reading when the software allows it, otherwise exports to drop, screen by screen.", "60 elige la conexión adecuada: lectura en directo cuando el software lo permite; si no, exportaciones para depositar, pantalla por pantalla."),
            .noteAutre = T("Pour l'instant, seule l'importation depuis QuickBooks Online est offerte. Les autres logiciels arrivent bientôt.", "For now, only importing from QuickBooks Online is available. The other software is coming soon.", "Por ahora, solo se ofrece la importación desde QuickBooks Online. Los demás programas llegarán pronto."),
            .bientot = T("Bientôt", "Coming soon", "Próximamente"),
            .bientotTip = T("Pas encore offert : pour l'instant, seul QuickBooks Online s'importe.", "Not available yet: for now, only QuickBooks Online can be imported.", "Aún no disponible: por ahora, solo se importa QuickBooks Online."),
            .enDirect = T("En direct", "Live", "En directo"),
            .parFichier = T("Par fichier", "By file", "Por archivo"),
            .sageEnLigne = T("Sage Comptabilité (en ligne)", "Sage Accounting (online)", "Sage Contabilidad (en línea)"),
            .sage50 = T("Sage 50 (Canada)", "Sage 50 (Canada)", "Sage 50 (Canadá)"),
            .autre = T("Autre logiciel ou Excel", "Other software or Excel", "Otro software o Excel"),
            .ligne_qbo = T("Connexion Intuit, lecture seule", "Intuit connection, read-only", "Conexión Intuit, solo lectura"),
            .ligne_qbd = T("Web Connector sur le poste QuickBooks", "Web Connector on the QuickBooks computer", "Web Connector en el equipo de QuickBooks"),
            .ligne_xero = T("Connexion Xero, lecture seule", "Xero connection, read-only", "Conexión Xero, solo lectura"),
            .ligne_sagebca = T("Connexion Sage, lecture seule", "Sage connection, read-only", "Conexión Sage, solo lectura"),
            .ligne_fresh = T("Connexion FreshBooks, lecture seule", "FreshBooks connection, read-only", "Conexión FreshBooks, solo lectura"),
            .ligne_wave = T("Connexion Wave, lecture seule", "Wave connection, read-only", "Conexión Wave, solo lectura"),
            .ligne_zoho = T("Connexion Zoho, lecture seule", "Zoho connection, read-only", "Conexión Zoho, solo lectura"),
            .ligne_odoo = T("Adresse de l'instance et clé d'API", "Instance address and API key", "Dirección de la instancia y clave de API"),
            .ligne_sage50 = T("Exports CSV, un par écran", "CSV exports, one per screen", "Exportaciones CSV, una por pantalla"),
            .ligne_acomba = T("Exports CSV, un par écran", "CSV exports, one per screen", "Exportaciones CSV, una por pantalla"),
            .ligne_autre = T("Exports CSV, colonnes reconnues", "CSV exports, columns recognized", "Exportaciones CSV, columnas reconocidas"),
            .enregistrement = T("J'enregistre votre choix…", "Saving your choice…", "Guardo su elección…"),
            .erreur = T("Erreur", "Error", "Error"),
            .erreurTexte = T("L'action n'a pas pu être faite. Réessayez.", "The action could not be done. Try again.", "No se pudo realizar la acción. Inténtelo de nuevo."),
            .aCompleter = T("À compléter", "To complete", "Por completar"),
            .etape2Connexion = T("Étape 2 · Connexion", "Step 2 · Connection", "Paso 2 · Conexión"),
            .etape2Fichiers = T("Étape 2 · Fichiers", "Step 2 · Files", "Paso 2 · Archivos"),
            .relierTitre = T("Relier {n}", "Connect {n}", "Conectar {n}"),
            .relierLead = T("Lecture en direct : aucun fichier à exporter.", "Live reading: no file to export.", "Lectura en directo: ningún archivo que exportar."),
            .exportsTitre = T("Les exports à préparer depuis {n}", "The exports to prepare from {n}", "Las exportaciones que preparar desde {n}"),
            .exportsLead = T("Vous déposerez un export par écran, dans l'ordre. Le plan comptable d'abord.", "You will drop one export per screen, in order. The chart of accounts first.", "Depositará una exportación por pantalla, en orden. El plan contable primero."),
            .oa1 = T("Vous vous connectez chez {w}", "You sign in at {w}", "Usted se conecta en {w}"),
            .oa1d = T("Une fenêtre {w} s'ouvre ; vous y entrez vos identifiants, jamais dans 60secondes.", "A {w} window opens; you enter your credentials there, never in 60secondes.", "Se abre una ventana de {w}; allí ingresa sus credenciales, nunca en 60secondes."),
            .oa2 = T("Vous autorisez la lecture seule", "You allow read-only access", "Usted autoriza la solo lectura"),
            .oa2d = T("60secondes lit ; il n'écrit rien dans {n}. La liaison se fait une fois par compagnie.", "60secondes reads; it writes nothing in {n}. The link is made once per company.", "60secondes lee; no escribe nada en {n}. La conexión se hace una vez por compañía."),
            .oa3 = T("60 rapatrie tout en préparation", "60 brings everything into preparation", "60 trae todo a preparación"),
            .oa3d = T("Plan, balance, tiers, articles, factures, taxes. Rien n'entre dans vos livres sans votre accord.", "Chart, balance, parties, items, invoices, taxes. Nothing enters your books without your approval.", "Plan, balanza, terceros, artículos, facturas, impuestos. Nada entra en sus libros sin su acuerdo."),
            .qb1 = T("Téléchargez le fichier de liaison (.qwc)", "Download the link file (.qwc)", "Descargue el archivo de conexión (.qwc)"),
            .qb1d = T("Sur le poste où QuickBooks Desktop est installé.", "On the computer where QuickBooks Desktop is installed.", "En el equipo donde está instalado QuickBooks Desktop."),
            .qb2 = T("Ouvrez-le dans QuickBooks Web Connector", "Open it in QuickBooks Web Connector", "Ábralo en QuickBooks Web Connector"),
            .qb2d = T("Fichier ▸ Mise à jour des applications Web ▸ Ajouter une application, puis acceptez l'accès en lecture.", "File ▸ Update Web Services ▸ Add an application, then accept read access.", "Archivo ▸ Actualizar servicios web ▸ Agregar una aplicación y acepte el acceso de lectura."),
            .qb3 = T("Entrez le mot de passe de liaison", "Enter the link password", "Ingrese la contraseña de conexión"),
            .qb3d = T("Celui affiché ici. Il ne sert qu'à cette liaison.", "The one shown here. It is used only for this link.", "La que se muestra aquí. Solo sirve para esta conexión."),
            .qb4 = T("Cochez 60secondes et cliquez sur « Mettre à jour la sélection »", "Check 60secondes and click ""Update Selected""", "Marque 60secondes y haga clic en «Actualizar selección»"),
            .qb4d = T("QuickBooks doit rester ouvert sur la compagnie pendant la lecture.", "QuickBooks must stay open on the company during the reading.", "QuickBooks debe permanecer abierto en la compañía durante la lectura."),
            .od1 = T("Dans Odoo, créez une clé d'API", "In Odoo, create an API key", "En Odoo, cree una clave de API"),
            .od1d = T("Mon profil ▸ Sécurité du compte ▸ Nouvelle clé d'API. Nommez-la, par exemple « 60secondes ».", "My profile ▸ Account security ▸ New API key. Name it, for example ""60secondes"".", "Mi perfil ▸ Seguridad de la cuenta ▸ Nueva clave de API. Nómbrela, por ejemplo «60secondes»."),
            .od2 = T("Indiquez l'adresse de votre Odoo et la base", "Enter your Odoo address and database", "Indique la dirección de su Odoo y la base"),
            .od2d = T("L'adresse commence par https://.", "The address starts with https://.", "La dirección empieza por https://."),
            .od3 = T("60 vérifie la liaison et lit en préparation", "60 checks the link and reads into preparation", "60 verifica la conexión y lee en preparación"),
            .od3d = T("Plan, balance, partenaires, articles, factures et taxes.", "Chart, balance, partners, items, invoices and taxes.", "Plan, balanza, socios, artículos, facturas e impuestos."),
            .date = T("Date de début de la comptabilité", "Accounting start date", "Fecha de inicio de la contabilidad"),
            .dateAide = T("Le premier jour de la comptabilité dans 60secondes : proposée d'après le début des livres dans QuickBooks. La balance est lue à cette date.", "The first day of the accounting in 60secondes: suggested from the start of the books in QuickBooks. The trial balance is read at this date.", "El primer día de la contabilidad en 60secondes: propuesta según el inicio de los libros en QuickBooks. La balanza se lee en esta fecha."),
            .dateLue = T("Date de début de la comptabilité : le {0}, proposée d'après {w} (clôture des livres, sinon début de l'exercice en cours, jamais avant le début des livres).", "Accounting start date: {0}, suggested from {w} (books close date, otherwise start of the current fiscal year, never before the start of the books).", "Fecha de inicio de la contabilidad: el {0}, propuesta según {w} (cierre de los libros, si no inicio del ejercicio en curso, nunca antes del inicio de los libros)."),
            .dateALire = T("Date de début de la comptabilité : elle sera proposée d'après {w} (clôture des livres, sinon début de l'exercice en cours).", "Accounting start date: it will be suggested from {w} (books close date, otherwise start of the current fiscal year).", "Fecha de inicio de la contabilidad: se propondrá según {w} (cierre de los libros, si no inicio del ejercicio en curso)."),
            .dateManuelle = T("Choisir une date manuellement", "Choose a date manually", "Elegir una fecha manualmente"),
            .exercice = T("Date de début de l'exercice", "Fiscal year start date", "Fecha de inicio del ejercicio"),
            .exerciceCalendrier = T("Choisir dans le calendrier", "Pick from the calendar", "Elegir en el calendario"),
            .exerciceQbo = T("Prendre la date de début d'exercice de {n}", "Use the fiscal year start date from {n}", "Tomar la fecha de inicio del ejercicio de {n}"),
            .exerciceQboAide = T("Le 1er du mois de début d'exercice choisi dans {n} (exercice en cours). La date est inscrite dans les paramètres de la compagnie.", "The 1st of the fiscal year's first month chosen in {n} (current fiscal year). The date is recorded in the company settings.", "El día 1 del primer mes del ejercicio elegido en {n} (ejercicio en curso). La fecha se registra en los parámetros de la compañía."),
            .exerciceQboALire = T("La date sera lue dans {n} au début de l'import : le 1er du mois de début d'exercice. Elle est inscrite dans les paramètres de la compagnie.", "The date will be read from {n} when the import starts: the 1st of the fiscal year's first month. It is recorded in the company settings.", "La fecha se leerá en {n} al comenzar la importación: el día 1 del primer mes del ejercicio. Se registra en los parámetros de la compañía."),
            .exerciceQboLue = T("lue dans {n}", "read from {n}", "leída en {n}"),
            .importEffaceTitre = T("L'import remplace toute la comptabilité", "The import replaces all the accounting", "La importación reemplaza toda la contabilidad"),
            .importEffaceOk = T("Effacer et importer", "Erase and import", "Borrar e importar"),
            .efSous = T("Chaque import repart d'une comptabilité vide : les données de {n} prennent la place de celles de {0}.", "Each import starts from empty accounting: the data from {n} takes the place of {0}'s.", "Cada importación parte de una contabilidad vacía: los datos de {n} ocupan el lugar de los de {0}."),
            .efEfface = T("Effacé", "Erased", "Borrado"),
            .efEffaceListe = New String() {T("Factures clients et fournisseurs", "Customer and supplier invoices", "Facturas de clientes y proveedores"), T("Règlements", "Payments", "Pagos"), T("Écritures de journal", "Journal entries", "Asientos"), T("Clients et fournisseurs", "Customers and suppliers", "Clientes y proveedores"), T("Produits et services", "Products and services", "Productos y servicios"), T("Rendez-vous", "Appointments", "Citas"), T("Reçus numérisés", "Scanned receipts", "Recibos digitalizados"), T("Plan comptable : retour au plan par défaut", "Chart of accounts: back to the default one", "Plan contable: vuelve al plan por defecto"), T("Toutes les données en préparation : ce qui a été lu de QuickBooks ou déposé en fichiers, et les décisions de comptes", "All the prepared data: what was read from QuickBooks or dropped as files, and the account decisions", "Todos los datos en preparación: lo leído de QuickBooks o depositado en archivos, y las decisiones de cuentas")},
            .efRemplace = T("Remplacé par {n}", "Replaced by {n}", "Reemplazado por {n}"),
            .efRemplaceListe = New String() {T("Toutes les données comptables lues", "All the accounting data read", "Todos los datos contables leídos"), T("Taux de TPS et de TVQ", "GST and QST rates", "Tasas de TPS y TVQ"), T("Numéros TPS et TVQ", "GST and QST numbers", "Números TPS y TVQ"), T("Fin d'exercice", "Fiscal year end", "Fin del ejercicio"), T("Fréquence de déclaration", "Filing frequency", "Frecuencia de declaración")},
            .efGarde = T("Conservé", "Kept", "Conservado"),
            .efGardeListe = New String() {T("Les exercices : leurs dates et leur statut", "The fiscal years: their dates and status", "Los ejercicios: sus fechas y su estado"), T("La liste des journaux (ventes, achats, général…)", "The list of journals (sales, purchases, general…)", "La lista de diarios (ventas, compras, general…)"), T("Paramètres de courriel et de PDF", "Email and PDF settings", "Parámetros de correo y PDF"), T("Format de numérotation des documents", "Document numbering format", "Formato de numeración de documentos")},
            .efGardeSous = T("La structure seulement : les écritures, factures et autres données qui s'y rattachent sont effacées.", "The structure only: the entries, invoices and other data attached to it are erased.", "Solo la estructura: los asientos, facturas y demás datos vinculados se borran."),
            .efCompris = T("Je comprends que la comptabilité de {0} sera effacée et remplacée.", "I understand that {0}'s accounting will be erased and replaced.", "Entiendo que la contabilidad de {0} será borrada y reemplazada."),
            .efNote = T("Rien n'est effacé tant que vous n'avez pas confirmé. Votre accès à {n} reste en lecture seule.", "Nothing is erased until you confirm. Your access to {n} stays read-only.", "No se borra nada hasta que confirme. Su acceso a {n} sigue siendo de solo lectura."),
            .efAdminTitre = T("Important : un utilisateur administrateur de QuickBooks", "Important: a QuickBooks administrator user", "Importante: un usuario administrador de QuickBooks"),
            .efAdmin = T("Pour autoriser la lecture, connectez-vous à {n} avec un utilisateur qui a les droits d'administrateur. Créez dans QuickBooks un nouvel utilisateur avec les droits d'administrateur : Paramètres ⚙ ▸ Gérer les utilisateurs ▸ Ajouter un utilisateur, type Administrateur en lecture seule. Utilisez ensuite ce nouvel utilisateur pour vous connecter à QuickBooks lors de la connexion et de l'importation des données. 60 n'y fait que lire : rien n'est modifié dans QuickBooks.", "To allow reading, sign in to {n} with a user who has administrator rights. Create a new user with administrator rights in QuickBooks: Settings ⚙ ▸ Manage users ▸ Add user, read-only Admin type. Then use this new user to sign in to QuickBooks when connecting and importing the data. 60 only reads: nothing is changed in QuickBooks.", "Para autorizar la lectura, conéctese a {n} con un usuario que tenga derechos de administrador. Cree en QuickBooks un nuevo usuario con derechos de administrador: Configuración ⚙ ▸ Administrar usuarios ▸ Agregar usuario, tipo Administrador de solo lectura. Luego use este nuevo usuario para conectarse a QuickBooks al conectar e importar los datos. 60 solo lee: no se modifica nada en QuickBooks."),
            .efAnnuler = T("Annuler", "Cancel", "Cancelar"),
            .efSource = T("La source", "The source", "El origen"),
            .cfOuvrir = T("En savoir plus", "Learn more", "Saber más"),
            .cfFermer = T("Fermer", "Close", "Cerrar"),
            .cfRetour = T("J'ai compris, revenir à la confirmation", "Got it, back to the confirmation", "Entendido, volver a la confirmación"),
            .cfSousTitre = T("Les réglages actuels de {0}, que l'import ne touche pas, et pourquoi.", "{0}'s current settings, which the import leaves alone, and why.", "La configuración actual de {0}, que la importación no toca, y por qué."),
            .cfTitre = T("Ce qui est conservé, en détail", "What is kept, in detail", "Lo que se conserva, en detalle"),
            .cfChargement = T("Lecture des réglages de la compagnie…", "Reading the company's settings…", "Leyendo la configuración de la compañía…"),
            .cfErreur = T("Les réglages de la compagnie n'ont pas pu être lus.", "The company's settings could not be read.", "No se pudo leer la configuración de la compañía."),
            .cfPourquoi = T("Pourquoi c'est conservé", "Why it is kept", "Por qué se conserva"),
            .cfExTitre = T("Les exercices", "The fiscal years", "Los ejercicios"),
            .cfExQuoi = T("Un exercice est l'année financière de la compagnie : sa date de début, sa date de fin et son statut (ouvert ou fermé). 60secondes range chaque écriture dans un exercice et une période.", "A fiscal year is the company's financial year: its start date, end date and status (open or closed). 60secondes files every entry in a fiscal year and a period.", "Un ejercicio es el año financiero de la compañía: su fecha de inicio, su fecha de fin y su estado (abierto o cerrado). 60secondes coloca cada asiento en un ejercicio y un período."),
            .cfExPourquoi = T("QuickBooks n'a pas de date de début d'exercice : on n'y choisit que le mois où commence l'année financière (janvier, avril…), et l'exercice commence toujours le 1er de ce mois. Un exercice ne peut donc pas y commencer le 17 janvier, par exemple. Dans 60secondes, c'est vous qui décidez de la date exacte, au jour près (à l'étape de connexion de l'import) ; elle est mémorisée pour la compagnie. QuickBooks n'a donc rien à mettre à la place de vos exercices. Et les données importées ont besoin d'un exercice ouvert pour être comptabilisées : l'effacer bloquerait l'import. Un exercice fermé reste fermé ; seules les écritures qu'il contient sont effacées.",
                                  "QuickBooks has no fiscal year start date: you only pick the month the financial year starts (January, April…), and the fiscal year always starts on the 1st of that month. A fiscal year cannot start on January 17 there, for example. In 60secondes, you decide the exact date, to the day (at the import's connection step); it is remembered for the company. So QuickBooks has nothing to put in place of your fiscal years. And the imported data needs an open fiscal year to be posted: erasing it would block the import. A closed fiscal year stays closed; only the entries it holds are erased.",
                                  "QuickBooks no tiene fecha de inicio del ejercicio: allí solo se elige el mes en que empieza el año financiero (enero, abril…), y el ejercicio siempre empieza el día 1 de ese mes. Un ejercicio no puede pues empezar allí el 17 de enero, por ejemplo. En 60secondes, usted decide la fecha exacta, al día (en el paso de conexión de la importación); se memoriza para la compañía. QuickBooks no tiene pues nada que poner en lugar de sus ejercicios. Y los datos importados necesitan un ejercicio abierto para contabilizarse: borrarlo bloquearía la importación. Un ejercicio cerrado sigue cerrado; solo se borran los asientos que contiene."),
            .cfExVide = T("Aucun exercice pour cette compagnie : il faudra en ouvrir un pour comptabiliser les données importées.", "No fiscal year for this company: one will have to be opened to post the imported data.", "Ningún ejercicio para esta compañía: habrá que abrir uno para contabilizar los datos importados."),
            .cfExDu = T("du {0} au {1}", "from {0} to {1}", "del {0} al {1}"),
            .cfOuvert = T("Ouvert", "Open", "Abierto"),
            .cfFerme = T("Fermé", "Closed", "Cerrado"),
            .cfJoTitre = T("La liste des journaux", "The list of journals", "La lista de diarios"),
            .cfJoQuoi = T("Un journal regroupe les écritures d'une même nature. Chaque document comptabilisé y inscrit son écriture.", "A journal groups entries of the same kind. Every posted document writes its entry in one.", "Un diario agrupa los asientos de la misma naturaleza. Cada documento contabilizado inscribe allí su asiento."),
            .cfJoPourquoi = T("QuickBooks n'a pas de journaux : chaque pièce importée est inscrite dans le journal de son type (une facture client dans le journal des ventes, par exemple). Les journaux doivent donc exister avant l'import pour recevoir ces écritures. On garde leur liste (code, nom, type) ; toutes les écritures qu'ils contiennent aujourd'hui sont effacées.", "QuickBooks has no journals: each imported document is written in the journal of its type (a customer invoice in the sales journal, for example). The journals must therefore exist before the import to receive these entries. Their list (code, name, type) is kept; all the entries they hold today are erased.", "QuickBooks no tiene diarios: cada documento importado se inscribe en el diario de su tipo (una factura de cliente en el diario de ventas, por ejemplo). Los diarios deben pues existir antes de la importación para recibir esos asientos. Se conserva su lista (código, nombre, tipo); todos los asientos que contienen hoy se borran."),
            .cfJoCode = T("Code", "Code", "Código"),
            .cfJoNom = T("Journal", "Journal", "Diario"),
            .cfJoSert = T("Reçoit", "Receives", "Recibe"),
            .cfJoEffacees = T("Écritures effacées", "Entries erased", "Asientos borrados"),
            .cfJoInactif = T("inactif", "inactive", "inactivo"),
            .cfJoVide = T("Aucun journal pour cette compagnie.", "No journal for this company.", "Ningún diario para esta compañía."),
            .cfJoUsage = New With {
                .VENTE = T("Factures clients et notes de crédit clients", "Customer invoices and credit notes", "Facturas y notas de crédito de clientes"),
                .ACHAT = T("Factures fournisseurs, dépenses et notes de crédit fournisseurs", "Supplier bills, expenses and supplier credit notes", "Facturas de proveedores, gastos y notas de crédito de proveedores"),
                .BANQUE = T("Encaissements, décaissements et mouvements bancaires", "Receipts, disbursements and bank movements", "Cobros, pagos y movimientos bancarios"),
                .CAISSE = T("Mouvements d'argent comptant", "Cash movements", "Movimientos de efectivo"),
                .OD = T("Écriture d'ouverture de la reprise et écritures de journal", "The migration's opening entry and journal entries", "Asiento de apertura de la migración y asientos de diario"),
                .PAIE = T("Paies et retenues", "Pays and deductions", "Nóminas y retenciones"),
                .INV = T("Ajustements d'inventaire", "Inventory adjustments", "Ajustes de inventario")},
            .cfCoTitre = T("Paramètres de courriel et de PDF", "Email and PDF settings", "Parámetros de correo y PDF"),
            .cfCoQuoi = T("Les réglages de vos envois et de la présentation de vos factures en PDF dans 60secondes.", "The settings of your emails and of how your PDF invoices look in 60secondes.", "La configuración de sus envíos y de la presentación de sus facturas en PDF en 60secondes."),
            .cfCoPourquoi = T("QuickBooks ne fournit aucun de ces réglages : les effacer les viderait sans rien mettre à la place, et vos prochains envois partiraient sans adresse ni mise en page. Ils ne contiennent aucune donnée comptable.", "QuickBooks provides none of these settings: erasing them would empty them with nothing in their place, and your next emails would go out with no address or layout. They hold no accounting data.", "QuickBooks no proporciona ninguno de estos parámetros: borrarlos los vaciaría sin nada en su lugar, y sus próximos envíos saldrían sin dirección ni diseño. No contienen ningún dato contable."),
            .cfCoDe = T("Adresse d'expédition", "Sender address", "Dirección de envío"),
            .cfCoSignature = T("Signature des courriels", "Email signature", "Firma de los correos"),
            .cfCoModele = T("Modèle PDF", "PDF template", "Plantilla PDF"),
            .cfCoConditions = T("Conditions de paiement (bas de facture)", "Payment terms (invoice footer)", "Condiciones de pago (pie de factura)"),
            .cfCoNotes = T("Mentions et notes (bas de facture)", "Notes (invoice footer)", "Menciones y notas (pie de factura)"),
            .cfCoTampon = T("Tampon « PAYÉ » sur une facture payée", """PAID"" stamp on a paid invoice", "Sello «PAGADO» en una factura pagada"),
            .cfCoEnvoi = T("Envoi du PDF après paiement", "Send the PDF after payment", "Envío del PDF tras el pago"),
            .cfNonDefini = T("non défini", "not set", "no definido"),
            .cfOui = T("Oui", "Yes", "Sí"),
            .cfNon = T("Non", "No", "No"),
            .cfNuTitre = T("Format de numérotation des documents", "Document numbering format", "Formato de numeración de documentos"),
            .cfNuQuoi = T("La façon dont 60secondes numérote vos nouvelles factures clients : un gabarit (préfixe, année, mois, numéro) et un compteur.", "How 60secondes numbers your new customer invoices: a template (prefix, year, month, number) and a counter.", "La forma en que 60secondes numera sus nuevas facturas de clientes: una plantilla (prefijo, año, mes, número) y un contador."),
            .cfNuPourquoi = T("Les factures importées gardent leur numéro de QuickBooks : le format ne s'applique qu'aux factures que vous créerez ensuite dans 60secondes. Leur numéro officiel est donné à la comptabilisation (un brouillon porte un numéro provisoire). Le compteur n'est pas remis à zéro, pour ne jamais redonner un numéro déjà utilisé.", "Imported invoices keep their QuickBooks number: the format only applies to the invoices you create afterwards in 60secondes. Their official number is given when posted (a draft has a temporary number). The counter is not reset, so a number already used is never given again.", "Las facturas importadas conservan su número de QuickBooks: el formato solo se aplica a las facturas que cree después en 60secondes. Su número oficial se da al contabilizar (un borrador tiene un número provisional). El contador no se reinicia, para no volver a dar nunca un número ya usado."),
            .cfNuFormat = T("Gabarit", "Template", "Plantilla"),
            .cfNuPrefixe = T("Préfixe", "Prefix", "Prefijo"),
            .cfNuChiffres = T("Nombre de chiffres", "Number of digits", "Número de cifras"),
            .cfNuDebut = T("Premier numéro", "First number", "Primer número"),
            .cfNuReset = T("Compteur remis à zéro chaque année", "Counter reset every year", "Contador reiniciado cada año"),
            .cfNuBrouillon = T("Préfixe des brouillons", "Draft prefix", "Prefijo de borradores"),
            .cfNuDernier = T("Dernier numéro donné", "Last number given", "Último número dado"),
            .cfNuAucun = T("aucun pour l'instant", "none yet", "ninguno por ahora"),
            .cfNuProchain = T("Prochaine facture créée dans 60secondes", "Next invoice created in 60secondes", "Próxima factura creada en 60secondes"),
            .efCible = T("Remplace dans 60secondes", "Replaces in 60secondes", "Reemplaza en 60secondes"),
            .importEfface = T("Avant d'importer depuis {n}, toute la comptabilité de {0} est effacée : factures, règlements, écritures, clients, fournisseurs, produits et rendez-vous ; le plan comptable revient au plan par défaut. Toutes les données en préparation sont aussi effacées. Les données de {n} prennent leur place. Les taxes et les paramètres (taux, numéros TPS et TVQ, fin d'exercice, fréquence de déclaration) sont remplacés par ceux de {n}. L'exercice, les journaux et les autres paramètres (courriel, PDF, numérotation) restent. Continuer ?",
                              "Before importing from {n}, all of {0}'s accounting is erased: invoices, payments, entries, customers, suppliers, products and appointments; the chart of accounts goes back to the default one. All the prepared data is erased too. The data from {n} takes its place. Taxes and settings (rates, GST and QST numbers, fiscal year end, filing frequency) are replaced by those of {n}. The fiscal year, journals and other settings (email, PDF, numbering) stay. Continue?",
                              "Antes de importar desde {n}, se borra toda la contabilidad de {0}: facturas, pagos, asientos, clientes, proveedores, productos y citas; el plan contable vuelve al plan por defecto. También se borran todos los datos en preparación. Los datos de {n} ocupan su lugar. Los impuestos y los parámetros (tasas, números TPS y TVQ, fin del ejercicio, frecuencia de declaración) se reemplazan por los de {n}. El ejercicio, los diarios y los demás parámetros (correo, PDF, numeración) se mantienen. ¿Continuar?"),
            .exerciceAide = T("QuickBooks n'a pas de date de début d'exercice : on n'y choisit que le premier mois (Paramètres › Compte et paramètres › Avancé). Indiquez le jour exact où commence votre exercice ; il est mémorisé pour cette compagnie.",
                              "QuickBooks has no fiscal year start date: you only pick the first month there (Settings › Account and settings › Advanced). Enter the exact day your fiscal year starts; it is remembered for this company.",
                              "QuickBooks no tiene fecha de inicio del ejercicio: allí solo se elige el primer mes (Configuración › Cuenta y configuración › Avanzado). Indique el día exacto en que comienza su ejercicio; se memoriza para esta compañía."),
            .dateSource = T("proposée d'après {w}", "suggested from {w}", "propuesta según {w}"),
            .dateChoisie = T("choisie à la main", "chosen manually", "elegida manualmente"),
            .taxes = T("Taxes déclarées", "Taxes filed", "Impuestos declarados"),
            .trimestre = T("par trimestre", "quarterly", "por trimestre"),
            .mois = T("par mois", "monthly", "por mes"),
            .annee = T("par année", "yearly", "por año"),
            .seConnecter = T("Se connecter à {w}", "Sign in to {w}", "Conectarse a {w}"),
            .vaultOuvert = T("La connexion {w} est ouverte dans une petite fenêtre : autorisez la lecture. Elle se fermera d'elle-même et la suite démarrera ici.", "The {w} sign-in is open in a small window: authorize read access. It will close on its own and the next step will start here.", "La conexión de {w} está abierta en una ventana pequeña: autorice la lectura. Se cerrará sola y lo siguiente empezará aquí."),
            .vaultBloque = T("Votre navigateur a bloqué la fenêtre de connexion {w}. Cliquez sur le bouton ci-dessous pour l'ouvrir.", "Your browser blocked the {w} sign-in window. Click the button below to open it.", "Su navegador bloqueó la ventana de conexión de {w}. Haga clic en el botón de abajo para abrirla."),
            .vaultRemontrer = T("Afficher la fenêtre {w}", "Show the {w} window", "Mostrar la ventana de {w}"),
            .vaultRemontrerAide = T("La fenêtre de connexion est cachée derrière cette page ? Ce bouton la ramène devant, sans perdre ce que vous y avez déjà tapé.", "Is the sign-in window hidden behind this page? This button brings it back to the front, without losing what you already typed in it.", "¿La ventana de conexión está oculta detrás de esta página? Este botón la trae al frente, sin perder lo que ya escribió en ella."),
            .vaultRelancer = T("Rouvrir la connexion {n}", "Reopen the {n} sign-in", "Reabrir la conexión de {n}"),
            .vaultRelancerAide = T("Fenêtre fermée trop tôt, bloquée par le navigateur, ou plus de 5 minutes d'attente ? Ce bouton ouvre une nouvelle fenêtre de connexion : la connexion chez {w} recommence au début, sans redemander l'accord d'effacement.", "Window closed too soon, blocked by the browser, or more than 5 minutes of waiting? This button opens a new sign-in window: the {w} sign-in starts over, without asking again to erase.", "¿Ventana cerrada demasiado pronto, bloqueada por el navegador o más de 5 minutos de espera? Este botón abre una nueva ventana de conexión: la conexión en {w} vuelve a empezar, sin volver a pedir el acuerdo de borrado."),
            .vaultChargement = T("Préparation de la connexion sécurisée…", "Preparing the secure connection…", "Preparando la conexión segura…"),
            .securiteOauth = T("Connexion chiffrée par Apideck. Vous pouvez retirer l'accès en tout temps chez {w}.", "Connection encrypted by Apideck. You can remove access at any time at {w}.", "Conexión cifrada por Apideck. Puede retirar el acceso en cualquier momento en {w}."),
            .preparerLiaison = T("Préparer la liaison", "Prepare the link", "Preparar la conexión"),
            .securiteQbd = T("Le Web Connector parle à Apideck en lecture seule ; rien n'est modifié dans QuickBooks.", "The Web Connector talks to Apideck read-only; nothing is changed in QuickBooks.", "El Web Connector habla con Apideck en solo lectura; no se modifica nada en QuickBooks."),
            .adresseOdoo = T("Adresse d'Odoo", "Odoo address", "Dirección de Odoo"),
            .base = T("Base de données", "Database", "Base de datos"),
            .utilisateur = T("Utilisateur", "User", "Usuario"),
            .cleApi = T("Clé d'API", "API key", "Clave de API"),
            .verifier = T("Vérifier et se connecter", "Check and connect", "Verificar y conectarse"),
            .securiteOdoo = T("La clé ne donne que les droits de l'utilisateur Odoo choisi ; révocable dans Odoo en tout temps.", "The key only grants the chosen Odoo user's rights; revocable in Odoo at any time.", "La clave solo da los derechos del usuario de Odoo elegido; revocable en Odoo en cualquier momento."),
            .odooManque = T("Il manque un renseignement : l'adresse doit commencer par https://, et la base, l'utilisateur et la clé sont requis.", "Something is missing: the address must start with https://, and the database, user and key are required.", "Falta un dato: la dirección debe empezar por https://, y la base, el usuario y la clave son obligatorios."),
            .accepte = T("Ce que 60 accepte", "What 60 accepts", "Lo que 60 acepta"),
            .accepteAide = T("Fichiers CSV ou texte, 10 Mo au plus. Séparateur et encodage (UTF-8 ou Windows-1252) détectés seuls. Les lignes de titre, de total et de pied de page sont écartées.", "CSV or text files, 10 MB max. Separator and encoding (UTF-8 or Windows-1252) detected automatically. Title, total and footer lines are set aside.", "Archivos CSV o de texto, 10 MB como máximo. Separador y codificación (UTF-8 o Windows-1252) detectados solos. Se descartan las líneas de título, total y pie de página."),
            .passerFichiers = T("Passer au dépôt des fichiers", "Go to file drop", "Pasar al depósito de archivos"),
            .securiteFichiers = T("Vos fichiers sont lus, contrôlés, puis déposés en préparation. Rien n'entre dans vos livres sans votre accord.", "Your files are read, checked, then placed in preparation. Nothing enters your books without your approval.", "Sus archivos se leen, se controlan y luego se depositan en preparación. Nada entra en sus libros sin su acuerdo."),
            .preferFichiers = T("Je préfère déposer des fichiers", "I'd rather drop files", "Prefiero depositar archivos"),
            .preferDirect = T("Revenir à la lecture en direct", "Back to live reading", "Volver a la lectura en directo"),
            .ditOauth = T("Je lis {n} en direct. Choisissez la date de début de la comptabilité, puis connectez-vous chez {w}.", "I read {n} live. Choose the accounting start date, then sign in at {w}.", "Leo {n} en directo. Elija la fecha de inicio de la contabilidad y luego conéctese en {w}."),
            .ditQbd = T("QuickBooks Desktop est installé sur un poste : on passe par son Web Connector.", "QuickBooks Desktop is installed on a computer: we go through its Web Connector.", "QuickBooks Desktop está instalado en un equipo: pasamos por su Web Connector."),
            .ditOdoo = T("Odoo se relie par une clé d'API.", "Odoo connects with an API key.", "Odoo se conecta con una clave de API."),
            .ditFichiers = T("{n} n'a pas de lecture en direct. Préparez les exports listés ; je les lirai un à un.", "{n} has no live reading. Prepare the listed exports; I will read them one by one.", "{n} no tiene lectura en directo. Prepare las exportaciones de la lista; las leeré una por una."),
            .ditFichiersChoix = T("D'accord, on passe par les fichiers : préparez les exports listés ; je les lirai un à un.", "All right, we go with files: prepare the listed exports; I will read them one by one.", "De acuerdo, pasamos por archivos: prepare las exportaciones de la lista; las leeré una por una."),
            .extraction = T("Lecture des données de {n}", "Reading the {n} data", "Lectura de los datos de {n}"),
            .extractionProgres = T("{0} ressources lues sur {1}. {2}", "{0} of {1} resources read. {2}", "{0} recursos leídos de {1}. {2}"),
            .extractionFin = T("Lecture terminée : {0} enregistrements, {1} ressources en échec.", "Reading finished: {0} records, {1} resources failed.", "Lectura terminada: {0} registros, {1} recursos con error."),
            .lecRessources = RessourcesLecture(),
            .pretTitre = T("Tout est prêt !", "Everything is ready!", "¡Todo está listo!"),
            .pretTexte = T("La reprise de {0} est terminée : toutes les données sont importées et comptabilisées, et tout est en ordre. Vous pouvez maintenant commencer à travailler avec 60secondes.", "The migration of {0} is complete: all the data is imported and posted, and everything is in order. You can now start working with 60secondes.", "La migración de {0} ha terminado: todos los datos están importados y contabilizados, y todo está en orden. Ya puede empezar a trabajar con 60secondes."),
            .pretImports = T("imports terminés", "imports completed", "importaciones terminadas"),
            .pretEnreg = T("enregistrements repris", "records brought over", "registros retomados"),
            .pretBouton = T("Commençons", "Let's start", "Empecemos"),
            .comptaTitre = T("60 comptabilise vos données", "60 is posting your data", "60 contabiliza sus datos"),
            .comptaSous = T("Le plan comptable est terminé : les produits, puis les factures clients et fournisseurs se créent et entrent au grand livre avec leurs paiements. Cette fenêtre se ferme d'elle-même une fois le travail fini.", "The chart of accounts is complete: products, then customer and supplier invoices are created and posted to the general ledger with their payments. This window closes by itself once the work is done.", "El plan contable está terminado: los productos y luego las facturas de clientes y proveedores se crean y entran en el libro mayor con sus pagos. Esta ventana se cierra sola una vez terminado el trabajo."),
            .comptaNePas = T("Ne fermez pas la page.", "Do not close the page.", "No cierre la página."),
            .lecSous = T("60 lit votre comptabilité, une ressource après l'autre.", "60 reads your books, one resource after another.", "60 lee su contabilidad, un recurso tras otro."),
            .lecCadenas = T("Lecture seule — rien n'est modifié dans {n}", "Read-only — nothing is changed in {n}", "Solo lectura — no se modifica nada en {n}"),
            .lecSur = T("sur {0}", "of {0}", "de {0}"),
            .lecOu = T("{g} · ressource {0} sur {1}", "{g} · resource {0} of {1}", "{g} · recurso {0} de {1}"),
            .lecSurN = T("{0} sur {1}", "{0} of {1}", "{0} de {1}"),
            .lecDocs = T("document {0} sur {1}", "document {0} of {1}", "documento {0} de {1}"),
            .lecEnCours = T("Lecture en cours", "Now reading", "Leyendo"),
            .lecDemarre = T("Connexion à la source…", "Connecting to the source…", "Conectando con la fuente…"),
            .lecALire = T("à lire", "to read", "por leer"),
            .lecLecture = T("lecture…", "reading…", "leyendo…"),
            .lecEnr = T("{0} enr.", "{0} rec.", "{0} reg."),
            .lecEchec = T("échec — survolez", "failed — hover", "error — pase el ratón"),
            .lecSaute = T("non lue", "not read", "no leído"),
            .lecEnrLus = T("enregistrements lus", "records read", "registros leídos"),
            .lecEchecs = T("échec(s)", "failure(s)", "error(es)"),
            .lecEcoule = T("écoulé", "elapsed", "transcurrido"),
            .lecNote = T("Vous pouvez laisser la fenêtre ouverte : 60 continue seul.", "You can leave the window open: 60 carries on by itself.", "Puede dejar la ventana abierta: 60 continúa solo."),
            .lecTerminee = T("Lecture terminée", "Reading finished", "Lectura terminada"),
            .lecTotal = T("{0} enregistrements lus", "{0} records read", "{0} registros leídos"),
            .lecContinuer = T("Continuer", "Continue", "Continuar"),
            .lecSucces = T("Lecture terminée avec succès", "Reading completed successfully", "Lectura terminada con éxito"),
            .lecSuccesKo = T("Lecture terminée : {0} ressource(s) en échec", "Reading finished: {0} resource(s) failed", "Lectura terminada: {0} recurso(s) con error"),
            .lecSuccesSous = T("Toutes les données de {n} sont lues et rangées en préparation : rien n'est encore écrit dans votre comptabilité.", "All the {n} data has been read and stored in preparation: nothing is written to your books yet.", "Todos los datos de {n} se leyeron y se guardaron en preparación: aún no se escribe nada en su contabilidad."),
            .lecSuccesKoSous = T("Les autres ressources sont lues. Une ressource en échec est en rouge dans le détail (sa raison au survol) ; relancez la lecture plus tard pour la reprendre.", "The other resources were read. A failed resource is shown in red in the detail (hover for the reason); run the reading again later to pick it up.", "Los demás recursos se leyeron. Un recurso con error aparece en rojo en el detalle (pase el ratón para ver el motivo); vuelva a lanzar la lectura más tarde para retomarlo."),
            .lecRessLues = T("ressources lues", "resources read", "recursos leídos"),
            .lecVoirDetail = T("Voir le détail", "See the detail", "Ver el detalle"),
            .lecSuite = T("Prochaine étape : le plan comptable", "Next step: the chart of accounts", "Próximo paso: el plan contable"),
            .lecSuiteTexte = T("60 a déjà lié les comptes sûrs (même numéro, même nom). Décidez les autres un par un : 60 propose, vous choisissez. Tout le reste de la migration en dépend.", "60 has already linked the sure accounts (same number, same name). Decide the others one by one: 60 suggests, you choose. The rest of the migration depends on it.", "60 ya vinculó las cuentas seguras (mismo número, mismo nombre). Decida las demás una por una: 60 propone, usted elige. El resto de la migración depende de ello."),
            .lecDecider = T("Continuer : décider les comptes", "Continue: decide the accounts", "Continuar: decidir las cuentas"),
            .lecAuTableau = T("Retour au tableau", "Back to the board", "Volver al tablero"),
            .ouTitre = T("Vous êtes rendu ici : décider les comptes", "You are here: deciding the accounts", "Usted está aquí: decidir las cuentas"),
            .ouDecider = T("Décider un par un", "Decide one by one", "Decidir una por una"),
            .ouPlusTard = T("Plus tard", "Later", "Más tarde"),
            .ouFermer = T("Fermer", "Close", "Cerrar"),
            .ouIci = T("Vous êtes ici", "You are here", "Usted está aquí"),
            .ouEtat = T("{0} comptes décidés sur {1} ; il en reste {2} à décider.", "{0} of {1} accounts decided; {2} left to decide.", "{0} cuentas decididas de {1}; quedan {2} por decidir."),
            .ouSuite = T("Pour continuer : « Décider un par un » dans la carte Plan comptable.", "To continue: ""Decide one by one"" in the Chart of accounts card.", "Para continuar: «Decidir una por una» en la tarjeta Plan contable."),
            .attenteAutorisation = T("En attente de votre autorisation dans la fenêtre {w}…", "Waiting for your authorization in the {w} window…", "Esperando su autorización en la ventana de {w}…"),
            .pasRecu = T("Je n'ai pas reçu l'autorisation. Recommencez quand vous serez prêt.", "I did not receive the authorization. Start again when you are ready.", "No recibí la autorización. Vuelva a empezar cuando esté listo."),
            .connexion = T("Connexion", "Connection", "Conexión"),
            .relieOk = T("Source reliée", "Source connected", "Origen conectado"),
            .relieTexte = T("{n} est relié en lecture seule. Prochaine étape : le plan comptable.", "{n} is connected read-only. Next step: the chart of accounts.", "{n} está conectado en solo lectura. Próximo paso: el plan contable."),
            .fichiersOk = T("Fichiers", "Files", "Archivos"),
            .t3Voir = T("Voir le détail", "See the details", "Ver el detalle"),
            .t3Vide = T("Rien en préparation", "Nothing in preparation", "Nada en preparación"),
            .t3Fait = T("Terminé", "Done", "Terminado"),
            .t3Charge = T("Lecture du tableau…", "Loading the board…", "Cargando el tablero…"),
            .t3Travail = T("60 s'en occupe…", "60 is on it…", "60 se encarga…"),
            .t3ToutFait = T("Tous les imports sont faits. Prochaine étape : le contrôle.", "All imports are done. Next step: the review.", "Todas las importaciones están hechas. Próximo paso: el control."),
            .t3Ordre = T("Suivez l'ordre des numéros : chaque import s'appuie sur les précédents.", "Follow the numbers: each import builds on the previous ones.", "Siga el orden de los números: cada importación se apoya en las anteriores."),
            .t3Lecture = T("Lecture terminée", "Reading done", "Lectura terminada"),
            .t3EnCours = T("Reprise en cours · {0} compte(s) à décider", "Migration in progress · {0} account(s) to decide", "Migración en curso · {0} cuenta(s) por decidir"),
            .t3EnCoursSans = T("Reprise en cours", "Migration in progress", "Migración en curso"),
            .t3Equilibree = T("Équilibrée · {0}", "Balanced · {0}", "Equilibrada · {0}"),
            .t3Desequilibree = T("Déséquilibrée", "Unbalanced", "Desequilibrada"),
            .t3Fermer = T("Fermer ✕", "Close ✕", "Cerrar ✕"),
            .t3Deplacer = T("Déplacer", "Move", "Mover"),
            .reinit = T("Réinitialiser {0}", "Reset {0}", "Reiniciar {0}"),
            .reinitTip = T("Outil de test : efface la comptabilité de cette compagnie pour rejouer la reprise", "Test tool: clears this company's accounting to replay the migration", "Herramienta de prueba: borra la contabilidad de esta compañía para repetir la migración"),
            .reinitConfirme = T("Outil de test. Pour {0}, seront EFFACÉS : toutes les factures et tous les documents, les règlements, toutes les écritures, tous les rendez-vous, tous les clients et fournisseurs, tous les produits, tous les reçus, et toutes les décisions de correspondance des comptes. Le plan comptable revient au plan par défaut. La préparation est gardée et redevient « à faire ». C'est irréversible.",
                                "Test tool. For {0}, these will be DELETED: all invoices and documents, payments, all journal entries, all appointments, all customers and suppliers, all products, all receipts, and all account matching decisions. The chart of accounts returns to the default chart. The preparation is kept and becomes ""to do"" again. This cannot be undone.",
                                "Herramienta de prueba. Para {0}, se BORRARÁN: todas las facturas y documentos, los pagos, todos los asientos, todas las citas, todos los clientes y proveedores, todos los productos, todos los recibos y todas las decisiones de correspondencia de cuentas. El plan contable vuelve al plan por defecto. La preparación se conserva y vuelve a «por hacer». Es irreversible."),
            .reinitOk = T("Réinitialisation faite", "Reset done", "Reinicio hecho"),
            .reinitTexte = T("{0} est vidée : la reprise peut repartir des données en préparation.", "{0} is cleared: the migration can start again from the prepared data.", "{0} está vacía: la migración puede repetirse con los datos en preparación."),
            .t3Recharger = T("Actualiser", "Refresh", "Actualizar"),
            .prepTitre = T("Des données sont déjà en préparation", "Data is already in preparation", "Ya hay datos en preparación"),
            .prepTexte = T("{nb} enregistrements ({r} types) extraits de {n} le {d} attendent d'être validés. Vous pouvez continuer avec eux, sans relier {n} de nouveau.",
                           "{nb} records ({r} types) extracted from {n} on {d} are waiting to be validated. You can continue with them, without connecting {n} again.",
                           "{nb} registros ({r} tipos) extraídos de {n} el {d} esperan validación. Puede continuar con ellos, sin volver a conectar {n}."),
            .prepContinuer = T("Continuer avec ces données", "Continue with this data", "Continuar con estos datos"),
            .prepTravail = T("60 prépare vos données", "60 is preparing your data", "60 prepara sus datos"),
            .prepTravailSous = T("60 relit les données déjà extraites, relie les comptes et met les cartes à jour. Cette fenêtre se ferme d'elle-même une fois le travail fini.", "60 is reading the extracted data again, linking the accounts and updating the cards. This window closes by itself when the work is done.", "60 vuelve a leer los datos ya extraídos, vincula las cuentas y actualiza las tarjetas. Esta ventana se cierra sola al terminar el trabajo."),
            .prepLecture = T("Lecture", "Reading", "Lectura"),
            .prepAvancement = T("Avancement", "Progress", "Avance"),
            .prepLectureOk = T("complète : les {d} ressources ont été lues.", "complete: all {d} resources were read.", "completa: se leyeron los {d} recursos."),
            .prepLectureOkSans = T("complète.", "complete.", "completa."),
            .prepLecturePartiel = T("partielle : {e} ressource(s) sur {d} en échec. Refaites l'import pour les relire.", "partial: {e} of {d} resource(s) failed. Run the import again to read them.", "parcial: {e} de {d} recurso(s) fallaron. Repita la importación para leerlos."),
            .prepLectureEchec = T("en échec. Refaites l'import.", "failed. Run the import again.", "fallida. Repita la importación."),
            .prepLectureInterrompue = T("interrompue : le serveur s'est arrêté pendant la lecture. Refaites l'import.", "interrupted: the server stopped during the reading. Run the import again.", "interrumpida: el servidor se detuvo durante la lectura. Repita la importación."),
            .prepLectureEnCours = T("pas terminée (en cours, ou abandonnée). Si rien ne bouge, refaites l'import.", "not finished (in progress, or abandoned). If nothing moves, run the import again.", "sin terminar (en curso o abandonada). Si nada avanza, repita la importación."),
            .prepComplete = T("importation complétée à 100 % : contrôle approuvé par {p} le {d}.", "import 100% complete: review approved by {p} on {d}.", "importación completada al 100 %: control aprobado por {p} el {d}."),
            .prepIncomplete = T("importation pas terminée : le contrôle de la reprise (étape 7) n'est pas encore approuvé.", "import not finished: the migration review (step 7) is not approved yet.", "importación sin terminar: el control de la migración (paso 7) aún no está aprobado."),
            .prepOk = T("Données en préparation", "Data in preparation", "Datos en preparación"),
            .prepOkTexte = T("On continue avec les données de {n} déjà extraites, sans nouvelle connexion. Prochaine étape : le plan comptable.",
                             "Continuing with the {n} data already extracted, without a new connection. Next step: the chart of accounts.",
                             "Se continúa con los datos de {n} ya extraídos, sin nueva conexión. Próximo paso: el plan contable."),
            .viaPrep = T("Données déjà en préparation", "Data already in preparation", "Datos ya en preparación"),
            .fichiersTexte = T("Réglages retenus. Prochaine étape : déposer le plan comptable.", "Settings kept. Next step: drop the chart of accounts.", "Ajustes guardados. Próximo paso: depositar el plan contable."),
            .e3Titre = T("Étape 3 — Plan comptable", "Step 3 — Chart of accounts", "Paso 3 — Plan contable"),
            .e3LeadDirect = T("{n} est relié. 60 rapatriera le plan comptable, puis vous aidera à associer chaque compte.", "{n} is connected. 60 will bring back the chart of accounts, then help you match each account.", "{n} está conectado. 60 traerá el plan contable y luego le ayudará a asociar cada cuenta."),
            .e3LeadFichiers = T("Vous déposerez d'abord l'export du plan comptable de {n} ; 60 vous aidera ensuite à associer chaque compte.", "You will first drop the chart of accounts export from {n}; 60 will then help you match each account.", "Primero depositará la exportación del plan contable de {n}; luego 60 le ayudará a asociar cada cuenta."),
            .aVenir = T("Cette étape arrive bientôt. Vos réglages sont gardés.", "This step is coming soon. Your settings are kept.", "Este paso llegará pronto. Sus ajustes se conservan."),
            .modifierReglages = T("Revenir à l'étape 2", "Back to step 2", "Volver al paso 2"),
            .exp_plan = T("la liste des comptes (plan comptable)", "the list of accounts (chart of accounts)", "la lista de cuentas (plan contable)"),
            .exp_bal = T("la balance de vérification arrêtée à la date de début de la comptabilité", "the trial balance struck at the accounting start date", "la balanza de comprobación cerrada en la fecha de inicio de la contabilidad"),
            .exp_clients = T("la liste des clients", "the list of customers", "la lista de clientes"),
            .exp_fourn = T("la liste des fournisseurs", "the list of suppliers", "la lista de proveedores"),
            .exp_prod = T("la liste des produits et services", "the list of products and services", "la lista de productos y servicios"),
            .exp_fv = T("la liste des factures clients et fournisseurs, avec le solde dû", "the list of customer and supplier invoices, with the balance due", "la lista de facturas de clientes y proveedores, con el saldo pendiente"),
            .nom_plan = T("Plan comptable", "Chart of accounts", "Plan contable"),
            .nom_bal = T("Balance de vérification", "Trial balance", "Balanza de comprobación"),
            .nom_clients = T("Clients", "Customers", "Clientes"),
            .nom_fourn = T("Fournisseurs", "Suppliers", "Proveedores"),
            .nom_prod = T("Produits et services", "Products and services", "Productos y servicios"),
            .nom_fv = T("Factures clients et fournisseurs", "Customer and supplier invoices", "Facturas de clientes y proveedores"),
            .exporterGenerique = T("Dans {n}, exportez {r} en CSV (un .xlsx s'enregistre d'abord en CSV).", "In {n}, export {r} as CSV (save an .xlsx as CSV first).", "En {n}, exporte {r} en CSV (un .xlsx se guarda primero en CSV)."),
            .exporterChemin = T("Dans {n} : {c}, puis enregistrez en CSV UTF-8.", "In {n}: {c}, then save as CSV UTF-8.", "En {n}: {c}, luego guarde en CSV UTF-8."),
            .finTitre = T("Contrôle final en attente", "Final review pending", "Control final pendiente"),
            .finSous = T("Le bilan se remplit au fil des imports.", "The summary fills in as the imports go.", "El balance se completa con las importaciones."),
            .faComptes = T("comptes décidés", "accounts decided", "cuentas decididas"),
            .faFiches = T("fiches créées", "records created", "fichas creadas"),
            .faFactures = T("factures comptabilisées", "posted invoices", "facturas contabilizadas"),
            .faBalance = T("balance au {0}", "balance at {0}", "balanza al {0}"),
            .fine = T("Rien n'entre au grand livre sans votre accord : tout attend en préparation, les comptes ne sont créés qu'à votre demande, et les factures reprises sont comptabilisées telles qu'elles sont dans la source. Vos fichiers sont lus et contrôlés avant d'être déposés en préparation. * Saisie manuelle estimée à 45 s par enregistrement.",
                      "Nothing enters the general ledger without your approval: everything waits in preparation, accounts are created only when you ask, and imported invoices are posted as they are in the source. Your files are read and checked before being placed in preparation. * Manual entry estimated at 45 s per record.",
                      "Nada entra en el libro mayor sin su acuerdo: todo espera en preparación, las cuentas solo se crean cuando usted lo pide, y las facturas retomadas se contabilizan tal como están en el origen. Sus archivos se leen y controlan antes de depositarse en preparación. * Captura manual estimada en 45 s por registro."),
            .ctlTitre = T("Contrôle de la reprise", "Migration review", "Control de la migración"),
            .ctlSous = T("La source face à 60secondes, en lecture seule", "The source against 60secondes, read-only", "El origen frente a 60secondes, solo lectura"),
            .ctlEnCours = T("60 compare la source et 60secondes…", "60 is comparing the source and 60secondes…", "60 compara el origen y 60secondes…"),
            .ctlRelancer = T("Relancer le contrôle", "Run the review again", "Volver a controlar"),
            .ctlErreur = T("Le contrôle n'a pas pu se faire. Réessayez.", "The review could not run. Try again.", "El control no se pudo hacer. Vuelva a intentarlo."),
            .ctlTousOk = T("Tout concorde : la comptabilité de 60secondes reprend fidèlement la source.", "Everything matches: the 60secondes books faithfully reflect the source.", "Todo concuerda: la contabilidad de 60secondes retoma fielmente el origen."),
            .ctlARegarder = T("{0} contrôle(s) à regarder ci-dessous.", "{0} check(s) to look at below.", "{0} control(es) por revisar abajo."),
            .ctlE_ok = T("Concorde", "Matches", "Concuerda"),
            .ctlE_ecart = T("Écart", "Difference", "Diferencia"),
            .ctlE_attention = T("À terminer", "To finish", "Por terminar"),
            .ctlE_vide = T("Rien dans la source", "Nothing in the source", "Nada en el origen"),
            .ctlDetBalance = T("Écarts de la balance, compte par compte ({0})", "Trial balance differences, account by account ({0})", "Diferencias de la balanza, cuenta por cuenta ({0})"),
            .ctlDetPieces = T("Pièces à regarder ({0})", "Documents to look at ({0})", "Documentos por revisar ({0})"),
            .ctlCompte = T("Compte", "Account", "Cuenta"),
            .ctlNom = T("Nom", "Name", "Nombre"),
            .ctlSource = T("Source", "Source", "Origen"),
            .ctl60 = "60secondes",
            .ctlEcart = T("Écart", "Difference", "Diferencia"),
            .ctlNonLie = T("non lié", "not linked", "no vinculada"),
            .ctlNoteBalance = T("Soldes nets, débit positif et crédit négatif. Un écart sur deux comptes qui s'annulent vient souvent d'un compte de la source réparti autrement dans 60secondes (ex. TPS et TVQ séparées).",
                                "Net balances, debit positive and credit negative. A difference on two accounts that cancel out often comes from a source account split differently in 60secondes (e.g. GST and QST kept separate).",
                                "Saldos netos, débito positivo y crédito negativo. Una diferencia en dos cuentas que se anulan suele venir de una cuenta del origen repartida de otra forma en 60secondes (p. ej. TPS y TVQ separadas)."),
            .ctlType = T("Type", "Type", "Tipo"),
            .ctlNumero = T("Numéro", "Number", "Número"),
            .ctlDate = T("Date", "Date", "Fecha"),
            .ctlTiers = T("Tiers", "Party", "Tercero"),
            .ctlMotif = T("Motif", "Reason", "Motivo"),
            .ctlVoirEcarts = T("Voir les écarts ({0})", "See the differences ({0})", "Ver las diferencias ({0})"),
            .ctlVoirPieces = T("Voir les pièces à regarder ({0})", "See the documents to look at ({0})", "Ver los documentos por revisar ({0})"),
            .ctlFenBalance = T("La balance de la source face au grand livre de 60secondes, à la même date.", "The source trial balance against the 60secondes general ledger, at the same date.", "La balanza del origen frente al libro mayor de 60secondes, a la misma fecha."),
            .ctlFenPieces = T("Les pièces de la source non reprises, de montant différent ou non comptabilisées.", "Source documents not brought over, with a different amount or not posted.", "Documentos del origen no retomados, de importe diferente o no contabilizados."),
            .ctlNotePieces = T("Les lignes en gris sont normales : par exemple une facture datée après la fin de l'exercice, laissée en brouillon.", "Greyed rows are normal: for example an invoice dated after the fiscal year end, left as a draft.", "Las filas en gris son normales: por ejemplo una factura con fecha posterior al fin del ejercicio, dejada en borrador."),
            .ctlFermer = T("Fermer", "Close", "Cerrar"),
            .ctlVoirComptes = T("Voir tous les comptes de la source et de 60secondes", "See all the source and 60secondes accounts", "Ver todas las cuentas del origen y de 60secondes"),
            .ctlComptesTitre = T("Tous les comptes : {0} ↔ 60secondes", "All accounts: {0} ↔ 60secondes", "Todas las cuentas: {0} ↔ 60secondes"),
            .ctlComptesSous = T("Chaque compte de la source, la décision prise et son compte de 60secondes, avec les soldes au {0}.", "Each source account, the decision made and its 60secondes account, with the balances at {0}.", "Cada cuenta del origen, la decisión tomada y su cuenta de 60secondes, con los saldos al {0}."),
            .ctlComptesCharge = T("60 lit les comptes…", "60 is reading the accounts…", "60 lee las cuentas…"),
            .ctlComptesFiltre = T("Seulement les écarts", "Differences only", "Solo las diferencias"),
            .ctlComptesNote = T("Quand plusieurs comptes de la source vont au même compte de 60secondes, l'écart se lit sur le groupe : il n'est affiché qu'une fois, sur la première ligne.", "When several source accounts go to the same 60secondes account, the difference is read on the group: it is shown once, on the first row.", "Cuando varias cuentas del origen van a la misma cuenta de 60secondes, la diferencia se lee sobre el grupo: se muestra una sola vez, en la primera fila."),
            .ctlDecision = T("Décision", "Decision", "Decisión"),
            .ctlCompte60 = T("Compte 60secondes", "60secondes account", "Cuenta 60secondes"),
            .ctlNonLieLigne = T("Ligne de la balance sans compte du plan", "Trial balance line without a chart account", "Línea de la balanza sin cuenta del plan"),
            .ctlSoixanteSeul = T("Seulement dans 60secondes", "Only in 60secondes", "Solo en 60secondes"),
            .ctlInclure = T("Compter ce montant dans le total", "Count this amount in the total", "Contar este importe en el total"),
            .ctlTotalCoches = T("Total des montants cochés", "Total of the checked amounts", "Total de los importes marcados"),
            .ctlNoteCoches = T("La case à côté de chaque montant le compte dans le total du bas ; décochez-la pour l'en retirer.", "The box next to each amount counts it in the total at the bottom; uncheck it to leave it out.", "La casilla junto a cada importe lo cuenta en el total de abajo; desmárquela para quitarlo."),
            .ctlToutDecocher = T("Tout décocher", "Uncheck all", "Desmarcar todo"),
            .ctlToutCocher = T("Tout cocher", "Check all", "Marcar todo"),
            .ctlApprouver = T("Approuver le contrôle comme fait", "Approve the review as done", "Aprobar el control como hecho"),
            .ctlDesapprouver = T("Retirer l'approbation", "Withdraw the approval", "Retirar la aprobación"),
            .ctlApprouve = T("Contrôle approuvé comme fait par {0} le {1}.", "Review approved as done by {0} on {1}.", "Control aprobado como hecho por {0} el {1}."),
            .ctlApprouveReste = T("{0} contrôle(s) restaient à regarder.", "{0} check(s) were still to look at.", "{0} control(es) quedaban por revisar."),
            .ctlApprouveCourt = T("Approuvé", "Approved", "Aprobado"),
            .c12Approuve = T("Approuvé par {0} le {1}", "Approved by {0} on {1}", "Aprobado por {0} el {1}"),
            .ctlVoirPlanBal = T("Voir la comparaison ({0} comptes)", "See the comparison ({0} accounts)", "Ver la comparación ({0} cuentas)"),
            .ctlPlanBalTitre = T("{0} : balance de vérification et plan comptable", "{0}: trial balance and chart of accounts", "{0}: balanza de comprobación y plan contable"),
            .ctlPlanBalSous = T("Le solde de chaque compte au plan comptable de la source, face à la balance de vérification de la même source.", "Each account's balance in the source chart of accounts, against the trial balance of the same source.", "El saldo de cada cuenta en el plan contable del origen, frente a la balanza de comprobación del mismo origen."),
            .ctlPlanQbo = T("Plan comptable", "Chart of accounts", "Plan contable"),
            .ctlBalQbo = T("Balance de vérification", "Trial balance", "Balanza de comprobación"),
            .ctlNotePlanBal = T("Soldes nets, débit positif et crédit négatif ; écart = balance − plan. Les lignes en gris sont normales.", "Net balances, debit positive and credit negative; difference = trial balance − chart. Greyed rows are normal.", "Saldos netos, débito positivo y crédito negativo; diferencia = balanza − plan. Las filas en gris son normales."),
            .ctlNature = T("Nature", "Type", "Naturaleza"),
            .c12Titre = T("Contrôle", "Review", "Control"),
            .c12Src = T("La source face à 60secondes", "The source against 60secondes", "El origen frente a 60secondes"),
            .psVoir = T("Voir dans {0}", "See in {0}", "Ver en {0}"),
            .psTitre = T("{0} : la pièce importée", "{0}: the imported document", "{0}: el documento importado"),
            .psSous = T("{0} — telle que lue à l'extraction. Lecture seule.", "{0} — as read at extraction. Read-only.", "{0} — tal como se leyó en la extracción. Solo lectura."),
            .psLignes = T("Lignes", "Lines", "Líneas"),
            .psDesc = T("Description", "Description", "Descripción"),
            .psQte = T("Qté", "Qty", "Cant."),
            .psMontant = T("Montant", "Amount", "Importe"),
            .psCodeTaxe = T("Code de taxe", "Tax code", "Código de impuesto"),
            .psCompte = T("Compte dans la source", "Account in the source", "Cuenta en el origen"),
            .psCompte60 = T("Compte 60secondes", "60secondes account", "Cuenta 60secondes"),
            .psBrut = T("Réponse brute de la source ({0})", "Raw source response ({0})", "Respuesta bruta del origen ({0})"),
            .psSansBrut = T("La réponse brute de la source n'est plus disponible pour cette pièce.", "The raw source response is no longer available for this document.", "La respuesta bruta del origen ya no está disponible para este documento."),
            .psOuvrir60 = T("Ouvrir dans 60secondes", "Open in 60secondes", "Abrir en 60secondes"),
            .pdTaxes = T("Taxes", "Taxes", "Impuestos"),
            .pdTxSous = T("Les pièces de {0} datées après le {1} qui portent des taxes : le solde au plan comptable les compte, la balance de vérification non.", "The {0} documents dated after {1} that carry taxes: the chart of accounts balance counts them, the trial balance does not.", "Los documentos de {0} con fecha posterior al {1} que llevan impuestos: el saldo en el plan contable los cuenta, la balanza no."),
            .pdTxSom = T("Taxes des pièces datées après le {0}", "Taxes of documents dated after {0}", "Impuestos de documentos con fecha posterior al {0}"),
            .pdTxBalPlus = T("Balance + taxes des pièces après le {0}", "Trial balance + taxes of documents after {0}", "Balanza + impuestos de documentos posteriores al {0}"),
            .pdTxAucune = T("Aucune pièce avec des taxes datée après le {0} : l'écart vient d'ailleurs (paiement de taxes, écriture de journal, ajustement).", "No document with taxes dated after {0}: the difference comes from elsewhere (tax payment, journal entry, adjustment).", "Ningún documento con impuestos posterior al {0}: la diferencia viene de otro lado (pago de impuestos, asiento, ajuste)."),
            .pdTxNote = T("Lecture seule. Vente : la taxe est un crédit (−) au compte ; achat : un débit (+). Un écart restant vient souvent d'un paiement de taxes ou d'une écriture de journal datée après la balance.", "Read-only. Sale: the tax is a credit (−) to the account; purchase: a debit (+). A remaining difference often comes from a tax payment or a journal entry dated after the trial balance.", "Solo lectura. Venta: el impuesto es un crédito (−) en la cuenta; compra: un débito (+). Una diferencia restante suele venir de un pago de impuestos o de un asiento posterior a la balanza."),
            .pdTitre = T("{0} : détail du solde au plan comptable", "{0}: detail of the chart of accounts balance", "{0}: detalle del saldo en el plan contable"),
            .pdSous = T("Les pièces ouvertes de {0} lues à l'extraction ; la balance de vérification s'arrête au {1}.", "The open documents of {0} read at extraction; the trial balance stops at {1}.", "Los documentos abiertos de {0} leídos en la extracción; la balanza se detiene al {1}."),
            .pdVoir = T("Voir le détail du solde", "See the balance detail", "Ver el detalle del saldo"),
            .pdEcheance = T("Échéance", "Due", "Vencimiento"),
            .pdTotal = T("Total", "Total", "Total"),
            .pdSolde = T("Solde ouvert", "Open balance", "Saldo abierto"),
            .pdApres = T("après le {0}", "after {0}", "después del {0}"),
            .pdSomPieces = T("Total des pièces ouvertes", "Total of open documents", "Total de documentos abiertos"),
            .pdSomApres = T("dont {0} pièce(s) datée(s) après le {1} : pas dans la balance", "of which {0} document(s) dated after {1}: not in the trial balance", "de los cuales {0} documento(s) con fecha posterior al {1}: no en la balanza"),
            .pdSomAvant = T("Pièces ouvertes au {0}", "Open documents at {0}", "Documentos abiertos al {0}"),
            .pdPlan = T("Solde au plan comptable", "Chart of accounts balance", "Saldo en el plan contable"),
            .pdBal = T("Solde à la balance de vérification", "Trial balance balance", "Saldo en la balanza"),
            .pdResteP = T("Écart non expliqué avec le plan", "Unexplained difference with the chart", "Diferencia no explicada con el plan"),
            .pdResteB = T("Écart non expliqué avec la balance", "Unexplained difference with the trial balance", "Diferencia no explicada con la balanza"),
            .pdAucune = T("Aucune pièce ouverte dans les données importées.", "No open document in the imported data.", "Ningún documento abierto en los datos importados."),
            .pdNote = T("Lecture seule. Le solde au plan comptable compte toutes les pièces ouvertes, même datées après la fin de la balance de vérification ; un petit écart restant vient souvent d'un paiement non appliqué ou d'un arrondi dans la source.", "Read-only. The chart of accounts balance counts every open document, even those dated after the end of the trial balance; a small remaining difference often comes from an unapplied payment or a rounding in the source.", "Solo lectura. El saldo en el plan contable cuenta todos los documentos abiertos, incluso con fecha posterior al fin de la balanza; una pequeña diferencia restante suele venir de un pago no aplicado o de un redondeo en el origen."),
            .qboLienRes = T("État des résultats : {0} et 60secondes", "Income statement: {0} and 60secondes", "Estado de resultados: {0} y 60secondes"),
            .qboLienBil = T("Bilan : {0} et 60secondes", "Balance sheet: {0} and 60secondes", "Balance general: {0} y 60secondes"),
            .qboTitreG = T("{0} : {1} et 60secondes", "{0}: {1} and 60secondes", "{0}: {1} y 60secondes"),
            .qboSousRes = T("Du {0} au {1}, côte à côte.", "From {0} to {1}, side by side.", "Del {0} al {1}, lado a lado."),
            .qboSousBil = T("Au {0}, côte à côte.", "As of {0}, side by side.", "Al {0}, lado a lado."),
            .qboExtrait = T("extrait le {0}", "extracted on {0}", "extraído el {0}"),
            .qbo60Vide = T("Aucun montant dans 60secondes pour cette période.", "No amount in 60secondes for this period.", "Ningún importe en 60secondes para este período."),
            .qboBilan = T("Bilan", "Balance sheet", "Balance general"),
            .qboResultats = T("État des résultats", "Income statement", "Estado de resultados"),
            .qboAucun = T("Aucun rapport importé : refaites l'extraction de la source.", "No report imported: run the source extraction again.", "Ningún informe importado: vuelva a hacer la extracción del origen."),
            .qboAucunGenre = T("Ce rapport n'a pas été importé.", "This report was not imported.", "Este informe no fue importado."),
            .qboNote = T("Lecture seule. À gauche, le rapport tel que {0} l'a produit à l'extraction ; à droite, le même rapport calculé dans 60secondes à la même date, avec les écritures validées.", "Read-only. On the left, the report as {0} produced it at extraction; on the right, the same report computed in 60secondes for the same date, from posted entries.", "Solo lectura. A la izquierda, el informe tal como {0} lo produjo en la extracción; a la derecha, el mismo informe calculado en 60secondes a la misma fecha, con los asientos validados."),
            .c12Voir = T("Voir le contrôle", "See the review", "Ver el control"),
            .voirDonnees = T("Voir les données importées", "See the imported data", "Ver los datos importados"),
            .filtrer = T("Filtrer la liste…", "Filter the list…", "Filtrar la lista…"),
            .donChargement = T("Chargement des données importées…", "Loading the imported data…", "Cargando los datos importados…"),
            .popupBloque = T("Le navigateur a bloqué la fenêtre d’impression : autorisez les fenêtres pour ce site.", "The browser blocked the print window: allow pop-ups for this site.", "El navegador bloqueó la ventana de impresión: permita las ventanas emergentes para este sitio."),
            .c12Attente = T("Le contrôle se fait quand les 11 cartes sont faites.", "The review runs once the 11 cards are done.", "El control se hace cuando las 11 tarjetas están hechas."),
            .c12Unite = T("sur {0} concordent", "of {0} match", "de {0} concuerdan"),
            .c12Ok = T("{0} concordent", "{0} match", "{0} concuerdan"),
            .c12Ecarts = T("{0} écart(s)", "{0} difference(s)", "{0} diferencia(s)"),
            .c12ATerminer = T("{0} à terminer", "{0} to finish", "{0} por terminar"),
            .c12Vides = T("{0} sans données", "{0} without data", "{0} sin datos"),
            .lang = CurrentLang
        }
    End Function
End Class
