Imports System.Data
Imports System.Data.SqlClient
Imports BCrypt.Net

Public Class wbfLogin
    Inherits clsData

    ''' <summary>
    ''' Vrai quand la page s'ouvre en fenêtre par-dessus le tableau de bord
    ''' (Default.aspx l'affiche dans un iframe avec ?popup=1).
    ''' </summary>
    Protected ReadOnly Property EnFenetre As Boolean
        Get
            Return Request.QueryString("popup") = "1"
        End Get
    End Property

    Protected Sub Page_Load(sender As Object, e As EventArgs) Handles Me.Load
        ApplyLocalization()

        ' Si déjà connecté, rediriger vers la page d'accueil
        If Not IsPostBack AndAlso Not UserId = 0 Then
            Aller("~/Default.aspx")
        End If

        ' Courriel déjà saisi sur la page d'accueil (?email=) : on le reprend.
        If Not IsPostBack Then
            Dim em As String = If(Request.QueryString("email"), "").Trim()
            If em <> "" AndAlso em.Length <= 256 Then
                tbEmail.Text = em
                tbPassword.Attributes("autofocus") = "autofocus"
                tbEmail.Attributes.Remove("autofocus")
            End If
        End If
    End Sub

    ''' <summary>
    ''' Redirige. En fenêtre, c'est la page entière (le tableau de bord autour du
    ''' cadre) qui change d'adresse, pas seulement le contenu de l'iframe.
    ''' </summary>
    Private Sub Aller(url As String)
        If Not EnFenetre Then
            Response.Redirect(url)
            Return
        End If
        Dim cible As String = ResolveUrl(url)
        Response.Clear()
        Response.ContentType = "text/html"
        Response.Write("<!DOCTYPE html><html><head><meta charset=""utf-8"" /></head><body><script>" &
                       "window.top.location.replace(" & HttpUtility.JavaScriptStringEncode(cible, True) & ");" &
                       "</script></body></html>")
        Response.End()
    End Sub

    ''' <summary>
    ''' Liens FR · EN · ES du sélecteur de langue : rechargent la page avec ?lang=
    ''' (mémorisé en session par CurrentLang) en gardant les autres paramètres
    ''' (popup=1 quand la page est en fenêtre, email). La langue courante est « on ».
    ''' </summary>
    Protected Function LiensLangues() As String
        Dim autres As New System.Text.StringBuilder()
        For Each k As String In Request.QueryString.AllKeys
            If k Is Nothing OrElse String.Equals(k, "lang", StringComparison.OrdinalIgnoreCase) Then Continue For
            autres.Append("&").Append(HttpUtility.UrlEncode(k)).Append("=").Append(HttpUtility.UrlEncode(Request.QueryString(k)))
        Next
        Dim sb As New System.Text.StringBuilder()
        For Each lg As String In New String() {"fr", "en", "es"}
            sb.Append("<a href=""wbfLogin.aspx?lang=").Append(lg).Append(HttpUtility.HtmlAttributeEncode(autres.ToString())).Append("""")
            sb.Append(" hreflang=""").Append(lg).Append(""" lang=""").Append(lg).Append("""")
            If lg = CurrentLang Then sb.Append(" class=""on"" aria-current=""true""")
            sb.Append(">").Append(lg.ToUpperInvariant()).Append("</a>")
        Next
        Return sb.ToString()
    End Function

    ''' <summary>
    ''' Applique la langue courante aux contrôles serveur (titre, bouton, champs).
    ''' Les textes statiques (titres, libellés, pied de page) sont localisés
    ''' directement dans le markup via &lt;%= L("clé") %&gt;.
    ''' </summary>
    Private Sub ApplyLocalization()
        Page.Title = L("pageTitle")
        btnLogin.Text = L("login")
        tbEmail.Attributes("placeholder") = L("emailPh")
        tbPassword.Attributes("placeholder") = "••••••••"
    End Sub

    ''' <summary>
    ''' Traductions de l'interface de connexion (fr/en/es).
    ''' </summary>
    Protected Function L(key As String) As String
        Dim lang As String = CurrentLang
        Select Case key
            Case "pageTitle"
                Return Choose3(lang, "Connexion — 60Sec-AI", "Sign in — 60Sec-AI", "Iniciar sesión — 60Sec-AI")
            Case "langLabel"
                Return Choose3(lang, "Langue", "Language", "Idioma")
            Case "welcome"
                Return Choose3(lang, "Bienvenue", "Welcome", "Bienvenido")
            Case "subtitle"
                Return Choose3(lang, "Connectez-vous à votre espace 60Sec-AI", "Sign in to your 60Sec-AI workspace", "Inicie sesión en su espacio 60Sec-AI")
            Case "email"
                Return Choose3(lang, "Courriel", "Email", "Correo electrónico")
            Case "emailPh"
                Return Choose3(lang, "vous@exemple.com", "you@example.com", "usted@ejemplo.com")
            Case "password"
                Return Choose3(lang, "Mot de passe", "Password", "Contraseña")
            Case "remember"
                Return Choose3(lang, "Se souvenir de moi", "Remember me", "Recordarme")
            Case "forgot"
                Return Choose3(lang, "Mot de passe oublié ?", "Forgot password?", "¿Contraseña olvidada?")
            Case "login"
                Return Choose3(lang, "Se connecter", "Sign in", "Iniciar sesión")
            Case "footer"
                Return Choose3(lang, "© 2026 60Sec-AI — Tous droits réservés", "© 2026 60Sec-AI — All rights reserved", "© 2026 60Sec-AI — Todos los derechos reservados")
            Case "secure"
                Return Choose3(lang, "Connexion sécurisée", "Secure sign-in", "Conexión segura")
            Case "showPwd"
                Return Choose3(lang, "Afficher le mot de passe", "Show password", "Mostrar la contraseña")
            Case "hidePwd"
                Return Choose3(lang, "Masquer le mot de passe", "Hide password", "Ocultar la contraseña")
            Case "errEmpty"
                Return Choose3(lang, "Veuillez entrer votre courriel et votre mot de passe.", "Please enter your email and password.", "Por favor, introduzca su correo electrónico y contraseña.")
            Case "errInvalid"
                Return Choose3(lang, "Courriel ou mot de passe incorrect.", "Incorrect email or password.", "Correo electrónico o contraseña incorrectos.")
            Case Else
                Return ""
        End Select
    End Function

    Private Shared Function Choose3(lang As String, fr As String, en As String, es As String) As String
        Select Case lang
            Case "en" : Return en
            Case "es" : Return es
            Case Else : Return fr
        End Select
    End Function

    Protected Sub btnLogin_Click(sender As Object, e As EventArgs) Handles btnLogin.Click

        Dim email As String = If(tbEmail.Text, "").Trim().ToLower()
        Dim password As String = If(tbPassword.Text, "")

        ' Validation basique
        If String.IsNullOrEmpty(email) OrElse String.IsNullOrEmpty(password) Then
            ShowError(L("errEmpty"))
            Return
        End If

        ' Récupérer l'utilisateur
        Dim userRow As DataRow = GetUserByEmail(email)
        If userRow Is Nothing Then
            ShowError(L("errInvalid"))
            Return
        End If



        ' Vérifier le mot de passe avec bcrypt
        Dim hash As String = userRow("PasswordHash").ToString()
        Dim isValid As Boolean = False
        Try
            isValid = BCrypt.Net.BCrypt.Verify(password, hash)
        Catch
            isValid = False
        End Try

        If Not isValid Then
            ShowError(L("errInvalid"))
            Return
        End If

        ' === Login OK ===

        ' Vérifier qu'il est actif
        If Not CBool(userRow("IsActive")) Then
            Aller("~/wbfRegister.aspx?ac=" & userRow("ActivationToken").ToString() & "&lang=" & CurrentLang)
            Return
        End If

        UserId = userRow("Id")

        ' « Se souvenir de moi » : cookie de connexion persistant (7 jours).
        If cbRemember.Checked Then
            clsRememberMe.Issue(Context, CInt(userRow("Id")))
        End If

        ' Un comptable membre d'un cabinet entre directement dans son portail : il
        ' n'a pas de compagnie maison « réelle » (son accès aux dossiers passe par le
        ' périmètre du cabinet), donc on ne pointe aucune compagnie ici et on saute
        ' la vérification d'abonnement (propre au propriétaire d'une compagnie).
        If EstMembreCabinet(email) Then
            Company = Guid.Empty
            EnPortailComptable = True
            UpdateLastLogin(CInt(userRow("Id")))
            Aller("~/wbfCabJournee.aspx")
            Return
        End If

        'Verifier s'il a un abonnement actif (pour le rediriger vers la page de paiement s'il n'en a pas)
        Dim pa As New Collection
        pa.Add(New SqlParameter("@CompanyGUID", CType(userRow("CompanyGUID"), Guid)))
        Dim dsa As DataSet = ExecuteSQLds("s0313GetSubscriptionForPaiement", pa)
        If dsa.Tables(0).Rows.Count = 1 Then
            Aller("~/LandingPage.aspx?paiement=1&lang=" & CurrentLang)
            Return
        End If

        ' Note : après l'inscription, wbfPaymentSuccess mène au tableau de bord (Default),
        ' qui intègre la boîte de bienvenue/onboarding.
        ' À la connexion, l'utilisateur va aussi directement au tableau de bord.




        Company = CType(userRow("CompanyGUID"), Guid)
        'email = userRow("Email").ToString()


        ' Mettre à jour la dernière connexion
        UpdateLastLogin(userId)

        ' Un comptable (propriétaire d'une compagnie mais pas membre d'un cabinet)
        ' démarre lui aussi dans le portail : le sélecteur de l'en-tête se positionne
        ' alors sur « Portail comptable ». Il garde sa compagnie et peut la choisir
        ' dans le sélecteur au besoin.
        If Not IsDBNull(userRow("IsAccountant")) AndAlso CBool(userRow("IsAccountant")) Then
            EnPortailComptable = True
            Aller("~/wbfCabJournee.aspx")
            Return
        End If

        ' Redirection
        ' (« //site » ou « /\site » mèneraient hors du site : refusés.)
        Dim returnUrl As String = Request.QueryString("ReturnUrl")
        If Not String.IsNullOrEmpty(returnUrl) AndAlso returnUrl.StartsWith("/") AndAlso
           Not returnUrl.StartsWith("//") AndAlso Not returnUrl.StartsWith("/\") Then
            Aller(returnUrl)
        Else
            Aller("~/Default.aspx")
        End If
    End Sub

    ''' <summary>Vrai si cet utilisateur (par courriel) est membre actif d'un cabinet (s0919).</summary>
    Private Function EstMembreCabinet(email As String) As Boolean
        Try
            Dim p As New Collection
            p.Add(New SqlParameter("@UserId", email))
            Dim ds As DataSet = ExecuteSQLds("s0919GetUserCabinet", p)
            Return ds IsNot Nothing AndAlso ds.Tables.Count > 0 AndAlso ds.Tables(0).Rows.Count > 0
        Catch
            Return False
        End Try
    End Function

    Private Function GetUserByEmail(email As String) As DataRow
        Try


            Dim p As New Collection
            p.Add(New SqlParameter("@Email", email))


            Dim ds As DataSet = ExecuteSQLds("s0200GetUserByEmail", p)
            If ds.Tables(0).Rows.Count > 0 Then Return ds.Tables(0).Rows(0)


        Catch ex As Exception
            ' Ne pas révéler les détails au user
            System.Diagnostics.Debug.WriteLine("Login error: " & ex.Message)
        End Try
        Return Nothing
    End Function

    Private Sub UpdateLastLogin(userId As Integer)
        Try

            Dim p As New Collection
            p.Add(New SqlParameter("@UserId", userId))


            ExecuteSQL("s0201UpdateLastLogin", p)

        Catch
            ' Non-bloquant
        End Try
    End Sub

    Private Sub ShowError(msg As String)
        pnlError.Visible = True
        litError.Text = msg
    End Sub

End Class
