Imports System.Configuration
Imports System.Data
Imports System.Data.SqlClient
Imports System.Text
Imports System.Web

''' <summary>
''' Inscription d'un client par son cabinet (T426) : ce qui suit le paiement. Appelé par
''' le webhook Stripe et par la page de retour ; s1053 ne change l'état qu'une fois, donc
''' un seul courriel d'invitation part, quel que soit celui des deux qui arrive d'abord.
''' </summary>
Public Class clsInscriptionClient

    ''' <summary>Clés de la metadata Stripe, en plus de MngConsul_UserId (le client).</summary>
    Public Const CleInscription As String = "MngConsul_InscriptionId"
    Public Const ClePayeur As String = "MngConsul_PayeurUserId"

    ''' <summary>Nombre lu dans la metadata Stripe, 0 si absent.</summary>
    Public Shared Function Lire(metadata As Dictionary(Of String, String), cle As String) As Integer
        Dim v As String = Nothing, n As Integer = 0
        If metadata IsNot Nothing AndAlso metadata.TryGetValue(cle, v) Then Integer.TryParse(v, n)
        Return n
    End Function

    ''' <summary>
    ''' Paiement confirmé : rattache la compagnie au cabinet et invite le client (une fois).
    ''' Rend la ligne de l'inscription, ou Nothing si elle n'existe pas pour ce payeur.
    ''' </summary>
    Public Shared Function Confirmer(inscriptionId As Integer, payeurId As Integer) As DataRow
        Dim r As DataRow = Ligne("s1053ConfirmerInscriptionClient",
                                 New SqlParameter("@Id", inscriptionId), New SqlParameter("@PayeurUserId", payeurId))
        ' Un échec d'envoi ne doit pas faire rejouer l'événement Stripe : la page permet de renvoyer.
        If r IsNot Nothing AndAlso CBool(r("Change")) Then
            Try
                Inviter(inscriptionId, r("Token").ToString())
            Catch ex As Exception
                System.Diagnostics.Debug.WriteLine("Invitation du client non envoyée : " & ex.Message)
            End Try
        End If
        Return r
    End Function

    ''' <summary>Nouveau lien d'invitation ; "" si le compte est déjà actif ou hors du cabinet, sinon le courriel.</summary>
    Public Shared Function Renvoyer(userEmail As String, inscriptionId As Integer) As String
        Dim r As DataRow = Ligne("s1054RenvoyerInvitationClient",
                                 New SqlParameter("@UserId", userEmail), New SqlParameter("@Id", inscriptionId))
        If r Is Nothing Then Return ""
        Inviter(inscriptionId, r("Token").ToString())
        Return r("Email").ToString()
    End Function

    ''' <summary>
    ''' Le seul courriel que reçoit le client : valider son courriel et choisir son mot de
    ''' passe (un même lien). Il explique que c'est son cabinet qui a créé le compte, et
    ''' donne les coordonnées du cabinet, le forfait, ce qui est payé et les étapes.
    ''' </summary>
    Private Shared Sub Inviter(id As Integer, jeton As String)
        Dim r As DataRow = Ligne("s1056GetInscriptionCourriel", New SqlParameter("@Id", id))
        If r Is Nothing Then Return
        Dim req As HttpRequest = HttpContext.Current.Request
        Dim racine As String = req.Url.GetLeftPart(UriPartial.Authority) & VirtualPathUtility.ToAbsolute("~/")
        Dim lang As String = r("Langue").ToString()
        Dim plan As DataRow = Ligne("s0631GetPlanByCode", New SqlParameter("@Code", r("PlanCode")),
                                    New SqlParameter("@BillingCycle", "monthly"), New SqlParameter("@Lang", lang))
        Dim html As String = CourrielHtml(r, plan, jeton, racine)
        Dim sujet As String = String.Format(Dire(lang, "{0} a créé votre compte 60secondes : validez votre courriel",
                                                 "{0} created your 60secondes account: validate your email",
                                                 "{0} creó su cuenta 60secondes: valide su correo"), Txt(r, "CabinetNom"))

        Using cn As New SqlConnection(ConfigurationManager.AppSettings("ConnectionStringMail"))
            Using cmd As New SqlCommand("s0610InsertOutboundMail", cn) With {.CommandType = CommandType.StoredProcedure}
                cmd.Parameters.AddWithValue("@To", r("Email").ToString())
                cmd.Parameters.AddWithValue("@Subject", sujet.Replace(vbCr, " ").Replace(vbLf, " "))
                cmd.Parameters.AddWithValue("@HTMLBody", html)
                cmd.Parameters.AddWithValue("@TextBody", DBNull.Value)
                cn.Open()
                cmd.ExecuteNonQuery()
            End Using
        End Using
    End Sub

    Private Shared Function Dire(lang As String, fr As String, en As String, es As String) As String
        Return If(lang = "en", en, If(lang = "es", es, fr))
    End Function

    Private Shared Function Txt(r As DataRow, col As String) As String
        If r Is Nothing OrElse Not r.Table.Columns.Contains(col) OrElse IsDBNull(r(col)) Then Return ""
        Return r(col).ToString().Trim()
    End Function

    ''' <summary>Le courriel complet. Ligne de s1056, forfait de s0631, adresse du site finissant par « / ».</summary>
    Public Shared Function CourrielHtml(r As DataRow, plan As DataRow, jeton As String, racine As String) As String
        Dim lang As String = r("Langue").ToString()
        Dim T = Function(fr As String, en As String, es As String) Dire(lang, fr, en, es)
        Dim E = Function(s As String) HttpUtility.HtmlEncode(s)
        Dim cabinet As String = Txt(r, "CabinetNom")
        Dim entreprise As String = Txt(r, "Entreprise")
        Dim par As String = Txt(r, "ParNom")
        Dim lien As String = racine & "wbfCabInvitation.aspx?token=" & jeton & "&lang=" & lang

        Dim bloc As New StringBuilder()
        Dim encadrer = Sub(titre As String, lignes As List(Of String()))
                           If lignes.Count = 0 Then Return
                           bloc.Append("<table role=""presentation"" width=""100%"" cellpadding=""0"" cellspacing=""0"" border=""0"" style=""margin:8px 0 16px;background:#F6F8FC;border:1px solid #E3E8F0;border-radius:14px;""><tr><td style=""padding:14px 20px;"">")
                           bloc.Append("<div style=""font:800 11px Arial,Helvetica,sans-serif;letter-spacing:.08em;text-transform:uppercase;color:#5B6B82;margin-bottom:6px;"">").Append(E(titre)).Append("</div>")
                           bloc.Append("<table role=""presentation"" width=""100%"" cellpadding=""0"" cellspacing=""0"" border=""0"">")
                           For Each l As String() In lignes
                               bloc.Append("<tr><td width=""38%"" style=""padding:6px 12px 6px 0;border-top:1px solid #E3E8F0;font:13px Arial,Helvetica,sans-serif;color:#5B6B82;vertical-align:top;"">").Append(E(l(0)))
                               bloc.Append("</td><td style=""padding:6px 0;border-top:1px solid #E3E8F0;font:700 13px Arial,Helvetica,sans-serif;color:#0E1F3D;vertical-align:top;word-break:break-word;"">").Append(E(l(1))).Append("</td></tr>")
                           Next
                           bloc.Append("</table></td></tr></table>")
                       End Sub
        Dim ajouter = Sub(lst As List(Of String()), libelle As String, valeur As String)
                          If valeur <> "" Then lst.Add(New String() {libelle, valeur})
                      End Sub

        ' --- Qui a créé le compte ---
        Dim cab As New List(Of String())
        ajouter(cab, T("Cabinet", "Firm", "Despacho"), cabinet)
        ajouter(cab, T("Compte créé par", "Account created by", "Cuenta creada por"), par)
        ajouter(cab, T("Date", "Date", "Fecha"), clsAbonnementResume.DateLongue(Date.SpecifyKind(Convert.ToDateTime(r("CreatedUtc")), DateTimeKind.Utc).ToLocalTime(), lang))
        If Txt(r, "Responsable") <> par Then ajouter(cab, T("Responsable du cabinet", "Firm contact", "Responsable del despacho"), Txt(r, "Responsable"))
        ajouter(cab, T("Courriel", "Email", "Correo"), Txt(r, "CabinetCourriel"))
        ajouter(cab, T("Téléphone", "Phone", "Teléfono"), Txt(r, "CabinetTelephone"))
        ajouter(cab, T("Site web", "Website", "Sitio web"), Txt(r, "CabinetSite"))
        ajouter(cab, T("Ville", "City", "Ciudad"), Txt(r, "CabinetVille") & If(Txt(r, "CabinetVille") <> "" AndAlso Txt(r, "CabinetProvince") <> "", ", " & Txt(r, "CabinetProvince"), ""))
        encadrer(T("Qui a créé votre compte", "Who created your account", "Quién creó su cuenta"), cab)

        ' --- Le compte ---
        Dim compte As New List(Of String())
        ajouter(compte, T("Entreprise", "Business", "Empresa"), entreprise)
        ajouter(compte, T("Votre nom", "Your name", "Su nombre"), (Txt(r, "FirstName") & " " & Txt(r, "LastName")).Trim())
        ajouter(compte, T("Courriel de connexion", "Sign-in email", "Correo de acceso"), Txt(r, "Email"))
        ajouter(compte, T("Votre rôle", "Your role", "Su función"), T("Administrateur de l'entreprise", "Business administrator", "Administrador de la empresa"))
        ajouter(compte, T("Forfait", "Plan", "Plan"), If(Txt(plan, "Name") <> "", Txt(plan, "Name"), Txt(r, "PlanCode")))
        ajouter(compte, T("Paiement", "Payment", "Pago"), T("Par votre cabinet : vous n'avez rien à payer et aucune carte ne vous sera demandée.",
                                                            "By your firm: you have nothing to pay and no card will be requested.",
                                                            "A cargo de su despacho: usted no tiene nada que pagar y no se le pedirá ninguna tarjeta."))
        ajouter(compte, T("Page de connexion", "Sign-in page", "Página de acceso"), racine & "wbfLogin.aspx")
        encadrer(T("Votre compte", "Your account", "Su cuenta"), compte)

        ' --- Ce que le forfait comprend ---
        Dim fonctions As New List(Of String)
        For Each f As String In Txt(plan, "Features").Split({vbCr, vbLf}, StringSplitOptions.RemoveEmptyEntries)
            If f.Trim() <> "" Then fonctions.Add(f.Trim())
        Next
        Dim liste = Sub(titre As String, lignes As List(Of String), puce As Func(Of Integer, String))
                        If lignes.Count = 0 Then Return
                        bloc.Append("<div style=""font:800 11px Arial,Helvetica,sans-serif;letter-spacing:.08em;text-transform:uppercase;color:#5B6B82;margin:14px 0 6px;"">").Append(E(titre)).Append("</div>")
                        For i As Integer = 0 To lignes.Count - 1
                            bloc.Append("<div style=""font:14px/1.5 Arial,Helvetica,sans-serif;color:#33415C;padding:3px 0;""><strong style=""color:#1B4F9C;"">").Append(puce(i)).Append("</strong>&nbsp; ").Append(E(lignes(i))).Append("</div>")
                        Next
                    End Sub
        liste(T("Inclus dans votre forfait", "Included in your plan", "Incluido en su plan"), fonctions, Function(i) "&#10003;")

        ' --- La suite ---
        liste(T("Les prochaines étapes", "Next steps", "Próximos pasos"), New List(Of String) From {
            T("Cliquez sur le bouton ci-dessous : il valide votre courriel et vous demande de choisir votre mot de passe (8 caractères ou plus).",
              "Click the button below: it validates your email and asks you to choose your password (8 characters or more).",
              "Haga clic en el botón de abajo: valida su correo y le pide elegir su contraseña (8 caracteres o más)."),
            T("Connectez-vous avec votre courriel et ce mot de passe.", "Sign in with your email and that password.", "Inicie sesión con su correo y esa contraseña."),
            T("Complétez les renseignements de votre entreprise. Votre cabinet travaille avec vous dans le même dossier.",
              "Complete your business information. Your firm works with you in the same file.",
              "Complete los datos de su empresa. Su despacho trabaja con usted en el mismo expediente.")}, Function(i) (i + 1).ToString() & ".")
        liste(T("Bon à savoir sur votre cabinet", "About your firm", "Sobre su despacho"), New List(Of String) From {
            T("Votre cabinet a accès aux données de votre entreprise dans 60secondes pour tenir votre comptabilité.",
              "Your firm has access to your business data in 60secondes to do your accounting.",
              "Su despacho tiene acceso a los datos de su empresa en 60secondes para llevar su contabilidad."),
            T("Il ne connaît pas votre mot de passe : vous seul le choisissez.",
              "It does not know your password: only you choose it.",
              "No conoce su contraseña: solo usted la elige."),
            T("Pour une question sur votre dossier ou votre abonnement, écrivez à votre cabinet (coordonnées ci-dessus).",
              "For any question about your file or subscription, contact your firm (details above).",
              "Para cualquier pregunta sobre su expediente o su suscripción, contacte a su despacho (datos arriba).")}, Function(i) "&bull;")
        bloc.Append("<div style=""font:14px/1.5 Arial,Helvetica,sans-serif;color:#33415C;margin:14px 0 6px;"">")
        bloc.Append(E(T("Plus tard, pour changer votre mot de passe :", "Later, to change your password:", "Más adelante, para cambiar su contraseña:")))
        Dim oubli As String = racine & "wbfForgotPassword.aspx?lang=" & lang
        bloc.Append(" <a href=""").Append(E(oubli)).Append(""" style=""color:#1B4F9C;word-break:break-all;"">").Append(E(oubli)).Append("</a></div>")

        Dim validite As String = T("Ce lien est personnel, valide 7 jours et utilisable une seule fois. S'il est expiré, demandez à votre cabinet de vous le renvoyer.",
                                   "This link is personal, valid for 7 days and can be used only once. If it has expired, ask your firm to resend it.",
                                   "Este enlace es personal, válido durante 7 días y de un solo uso. Si caducó, pida a su despacho que se lo reenvíe.")
        If Not IsDBNull(r("ActivationExpires")) Then
            Dim fin As Date = Convert.ToDateTime(r("ActivationExpires"))
            validite = String.Format(T("Ce lien est personnel, utilisable une seule fois et valide jusqu'au {0}, {1}. S'il est expiré, demandez à votre cabinet de vous le renvoyer.",
                                       "This link is personal, can be used only once and is valid until {0}, {1}. If it has expired, ask your firm to resend it.",
                                       "Este enlace es personal, de un solo uso y válido hasta el {0}, {1}. Si caducó, pida a su despacho que se lo reenvíe."),
                                     clsAbonnementResume.DateLongue(fin, lang), fin.ToString(If(lang = "fr", "HH' h 'mm", "HH:mm"), System.Globalization.CultureInfo.InvariantCulture))
        End If

        Dim prenom As String = Txt(r, "FirstName")
        Return clsCourrielModele.Construire(lang,
            T("Validez votre courriel et choisissez votre mot de passe.", "Validate your email and choose your password.", "Valide su correo y elija su contraseña."),
            T("Validez votre courriel", "Validate your email", "Valide su correo"),
            If(prenom = "", T("Bonjour,", "Hello,", "Hola:"), String.Format(T("Bonjour {0},", "Hello {0},", "Hola {0}:"), prenom)),
            New List(Of String) From {
                String.Format(T("Vous recevez ce courriel parce que votre cabinet comptable, {0}, vient de créer un compte 60secondes pour {1}. Vous n'avez pas eu à vous inscrire : c'est votre cabinet qui l'a fait pour vous.",
                                "You are receiving this email because your accounting firm, {0}, has just created a 60secondes account for {1}. You did not have to register: your firm did it for you.",
                                "Recibe este correo porque su despacho contable, {0}, acaba de crear una cuenta 60secondes para {1}. No tuvo que inscribirse: su despacho lo hizo por usted."), cabinet, entreprise),
                T("60secondes est le logiciel de gestion et de comptabilité en ligne que votre cabinet utilise avec vous : factures, dépenses, taxes et documents au même endroit.",
                  "60secondes is the online management and accounting software your firm uses with you: invoices, expenses, taxes and documents in one place.",
                  "60secondes es el programa de gestión y contabilidad en línea que su despacho utiliza con usted: facturas, gastos, impuestos y documentos en un solo lugar."),
                T("Il reste une seule chose à faire : valider votre courriel et choisir votre mot de passe.",
                  "There is only one thing left to do: validate your email and choose your password.",
                  "Solo queda una cosa por hacer: validar su correo y elegir su contraseña.")},
            T("Valider et choisir mon mot de passe", "Validate and choose my password", "Validar y elegir mi contraseña"),
            lien, validite,
            String.Format(T("Vous ne connaissez pas {0} ? Ne cliquez sur aucun lien et ignorez ce courriel : sans validation, le compte reste inactif.",
                            "Don't know {0}? Do not click any link and ignore this email: without validation, the account stays inactive.",
                            "¿No conoce a {0}? No haga clic en ningún enlace e ignore este correo: sin validación, la cuenta queda inactiva."), cabinet),
            bloc.ToString())
    End Function

    Private Shared Function Ligne(proc As String, ParamArray params() As SqlParameter) As DataRow
        Using cn As New SqlConnection(ConfigurationManager.AppSettings("ConnectionString"))
            Using cmd As New SqlCommand(proc, cn) With {.CommandType = CommandType.StoredProcedure}
                cmd.Parameters.AddRange(params)
                Using da As New SqlDataAdapter(cmd)
                    Dim ds As New DataSet()
                    da.Fill(ds)
                    If ds.Tables.Count > 0 AndAlso ds.Tables(0).Rows.Count > 0 Then Return ds.Tables(0).Rows(0)
                End Using
            End Using
        End Using
        Return Nothing
    End Function

End Class
