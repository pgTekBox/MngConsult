''' <summary>
''' Contexte de la requête. Les utilisateurs et les compagnies sont ceux de MngConsul :
'''   - utilisateur : dbo.T015User, identifié par son courriel (nom du témoin d'authentification) ;
'''   - compagnies accessibles : procédure s0210GetUserCompanies de MngConsul (un utilisateur normal a sa compagnie,
'''     un comptable a toutes celles dont il est le ComptableGUID) ;
'''   - compagnie courante : Session("Company"), même clé que dans MngConsul.
''' 60secPaie lit ces objets et n'y écrit jamais.
''' </summary>
Public NotInheritable Class Contexte

    Private Sub New()
    End Sub

    Private Shared ReadOnly Property Ctx As HttpContext
        Get
            Return HttpContext.Current
        End Get
    End Property

    Public Shared ReadOnly Property Utilisateur As String
        Get
            Dim u = Ctx.User
            Return If(u Is Nothing OrElse Not u.Identity.IsAuthenticated, "", u.Identity.Name)
        End Get
    End Property

    ''' <summary>Compte MngConsul de l'utilisateur connecté, relu à chaque requête : une désactivation prend effet immédiatement.</summary>
    Public Shared ReadOnly Property Compte As DataRow
        Get
            If Not Ctx.Items.Contains("Compte") Then
                Ctx.Items("Compte") = If(Utilisateur.Length = 0, Nothing, ServiceConnexion.CompteActif(Utilisateur))
            End If
            Return DirectCast(Ctx.Items("Compte"), DataRow)
        End Get
    End Property

    Public Shared ReadOnly Property EstAdmin As Boolean
        Get
            Return Compte IsNot Nothing AndAlso Compte.Bln("EstAdmin")
        End Get
    End Property

    ''' <summary>Compagnies de MngConsul auxquelles l'utilisateur a accès (colonnes CompanyGUID, Name).</summary>
    Public Shared ReadOnly Property Compagnies As DataTable
        Get
            If Not Ctx.Items.Contains("Compagnies") Then
                Ctx.Items("Compagnies") = If(Utilisateur.Length = 0, New DataTable(), ServiceConnexion.CompagniesDe(Utilisateur))
            End If
            Return DirectCast(Ctx.Items("Compagnies"), DataTable)
        End Get
    End Property

    ''' <summary>Compagnie courante (T010Company.CompanyGUID). Toujours revalidée contre les compagnies accessibles.</summary>
    Public Shared ReadOnly Property CompanyGuid As Guid
        Get
            If Ctx.Items.Contains("CompanyGuid") Then Return DirectCast(Ctx.Items("CompanyGuid"), Guid)

            Dim choisie As Guid = Guid.Empty
            If Ctx.Session IsNot Nothing AndAlso TypeOf Ctx.Session("Company") Is Guid Then choisie = DirectCast(Ctx.Session("Company"), Guid)

            Dim resultat As Guid = Guid.Empty
            For Each c As DataRow In Compagnies.Rows
                Dim g = DirectCast(c("CompanyGUID"), Guid)
                If resultat = Guid.Empty Then resultat = g          ' par défaut : la première
                If g = choisie Then resultat = g : Exit For
            Next
            Ctx.Items("CompanyGuid") = resultat
            If Ctx.Session IsNot Nothing Then Ctx.Session("Company") = resultat
            Return resultat
        End Get
    End Property

    ''' <summary>Change de compagnie ; refusé si l'utilisateur n'y a pas accès.</summary>
    Public Shared Function ChangerCompagnie(nouvelle As Guid) As Boolean
        If Not Compagnies.Rows.Cast(Of DataRow)().Any(Function(c) DirectCast(c("CompanyGUID"), Guid) = nouvelle) Then Return False
        Ctx.Session("Company") = nouvelle
        Ctx.Items.Remove("CompanyGuid")
        Ctx.Items.Remove("CompagnieId")
        Ctx.Items.Remove("Province")
        Return True
    End Function

    Public Shared ReadOnly Property NomCompagnie As String
        Get
            Dim g = CompanyGuid
            For Each c As DataRow In Compagnies.Rows
                If DirectCast(c("CompanyGUID"), Guid) = g Then Return c.Txt("Name")
            Next
            Return ""
        End Get
    End Property

    ''' <summary>Identifiant des paramètres de paie (paie.Compagnie) de la compagnie courante ; 0 tant que la paie n'y est pas configurée.</summary>
    Public Shared ReadOnly Property CompagnieId As Integer
        Get
            If Ctx.Items("CompagnieId") Is Nothing Then
                Dim g = CompanyGuid
                Ctx.Items("CompagnieId") = If(g = Guid.Empty, 0, Db.ScalaireEntier("paie.spCompagnie_IdParGuid", Db.P("@g", g)))
            End If
            Return CInt(Ctx.Items("CompagnieId"))
        End Get
    End Property

    Public Shared Sub OublierCompagnie()
        Ctx.Items.Remove("CompagnieId")
        Ctx.Items.Remove("Province")
    End Sub

    ''' <summary>
    ''' Province d'emploi de la compagnie courante (paie.Compagnie.Province) : elle décide des
    ''' retenues calculées, des remises et des feuillets. Le Québec tant que la paie n'est pas configurée.
    ''' </summary>
    Public Shared ReadOnly Property Province As Paie60Sec.Calcul.Province
        Get
            If Ctx.Items("Province") Is Nothing Then
                Dim code = If(CompagnieId = 0, "", Convert.ToString(Db.Scalaire("paie.spCompagnie_Province", Db.P("@c", CompagnieId))))
                Ctx.Items("Province") = If(Paie60Sec.Calcul.Provinces.EstGeree(code), Paie60Sec.Calcul.Provinces.DeCode(code), Paie60Sec.Calcul.Province.Quebec)
            End If
            Return DirectCast(Ctx.Items("Province"), Paie60Sec.Calcul.Province)
        End Get
    End Property

    Public Shared ReadOnly Property EnOntario As Boolean
        Get
            Return Province = Paie60Sec.Calcul.Province.Ontario
        End Get
    End Property

    ''' <summary>
    ''' Vrai pour toute province ou territoire autre que le Québec : RPC au lieu du RRQ, ni RQAP ni CNT,
    ''' tout l'impôt remis au Receveur général, T4 sans Relevé 1.
    ''' </summary>
    Public Shared ReadOnly Property HorsQuebec As Boolean
        Get
            Return Province <> Paie60Sec.Calcul.Province.Quebec
        End Get
    End Property

    ''' <summary>Les noms des retenues et cotisations dans la province de la compagnie courante (RRQ ou RPC, FSS ou ISE…).</summary>
    Public Shared ReadOnly Property Libelles As Paie60Sec.Calcul.LibellesProvince
        Get
            Return Paie60Sec.Calcul.LibellesProvince.Pour(Province)
        End Get
    End Property

    ''' <summary>Nom et coordonnées de la compagnie courante, tels que définis dans MngConsul (paramètres LEGAL_NAME, ADDR1...).</summary>
    Public Shared Function IdentiteCompagnie() As DataRow
        Return Db.Ligne("paie.spCompagnie_Identite", Db.P("@g", CompanyGuid))
    End Function

    ''' <summary>Recopie le nom et l'adresse de MngConsul dans paie.Compagnie (utilisés par les talons, rapports et fichiers).</summary>
    Public Shared Sub SynchroniserCompagnie()
        If CompagnieId = 0 Then Return
        Dim i = IdentiteCompagnie()
        Db.Exec("paie.spCompagnie_Synchroniser",
                Db.P("@n", If(i.Txt("Nom").Length = 0, "(sans nom)", i.Txt("Nom"))), Db.P("@a1", i.Txt("Adresse1")), Db.P("@a2", i.Txt("Adresse2")),
                Db.P("@v", i.Txt("Ville")), Db.P("@cp", Gauche(i.Txt("CodePostal"), 10)), Db.P("@t", Gauche(i.Txt("Telephone"), 30)),
                Db.P("@c", i.Txt("Courriel")), Db.P("@id", CompagnieId))
    End Sub

    Private Shared Function Gauche(texte As String, longueur As Integer) As String
        Return If(texte.Length > longueur, texte.Substring(0, longueur), texte)
    End Function

    Private Shared _adresseErp As String
    Private Shared _adresseErpLue As Date = Date.MinValue

    ''' <summary>
    ''' Adresse de 60Sec (l'ERP), terminée par « / », pour le lien « Retour à 60Sec » de l'en-tête.
    ''' L'appSetting « UrlErp » (développement, retiré par Web.Release.config) prime sur le paramètre
    ''' global URL_ERP de MngConsul (script T508, dbo.s0000GetParameter), relu toutes les 10 minutes.
    ''' "" si aucune adresse http(s) valide : le lien est alors caché.
    ''' </summary>
    Public Shared ReadOnly Property AdresseErp As String
        Get
            Dim url = Convert.ToString(System.Configuration.ConfigurationManager.AppSettings("UrlErp")).Trim()
            If url.Length = 0 Then
                If _adresseErp Is Nothing OrElse Date.UtcNow - _adresseErpLue > TimeSpan.FromMinutes(10) Then
                    Try
                        _adresseErp = Convert.ToString(Db.Scalaire("dbo.s0000GetParameter", Db.P("@Parameter", "URL_ERP"))).Trim()
                    Catch
                        _adresseErp = ""      ' le gabarit se dessine sur chaque page : jamais d'erreur ici
                    End Try
                    _adresseErpLue = Date.UtcNow
                End If
                url = _adresseErp
            End If
            If Not (url.StartsWith("https://", StringComparison.OrdinalIgnoreCase) OrElse url.StartsWith("http://", StringComparison.OrdinalIgnoreCase)) Then Return ""
            Return If(url.EndsWith("/"), url, url & "/")
        End Get
    End Property

    Public Shared Sub Journaliser(description As String, Optional lien As String = Nothing)
        Db.Exec("paie.spJournalActivite_Inserer",
                Db.P("@u", If(Utilisateur.Length = 0, "système", Utilisateur)), Db.P("@d", description), Db.P("@l", lien),
                Db.P("@c", If(CompagnieId = 0, Nothing, CObj(CompagnieId))))
    End Sub

End Class
