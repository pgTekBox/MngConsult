Imports System.Configuration
Imports System.Data
Imports System.Data.SqlClient
Imports System.Text
Imports System.Web

''' <summary>
''' Invitation d'un client par son cabinet (T428) : le client s'inscrit et paie lui-même ;
''' au paiement, sa compagnie devient un dossier du cabinet. Lectures par jeton (pages
''' publiques), lien à l'inscription, association au paiement, et les deux courriels.
''' </summary>
Public Class clsInvitationClient

    ''' <summary>L'invitation encore valable de ce jeton, ou Nothing (jeton faux, expiré, déjà utilisé).</summary>
    Public Shared Function Lire(jeton As String) As DataRow
        Dim g As Guid
        If Not Guid.TryParse(If(jeton, ""), g) Then Return Nothing
        Try
            Return Ligne("s1059GetInvitationClient", New SqlParameter("@Jeton", g))
        Catch ex As Exception
            System.Diagnostics.Debug.WriteLine("Invitation : " & ex.Message)
            Return Nothing
        End Try
    End Function

    ''' <summary>À l'inscription : relie le nouvel usager à son invitation. Ne fait jamais échouer l'inscription.</summary>
    Public Shared Sub Lier(newUserId As Integer, jeton As String)
        Try
            Dim g As Guid
            Dim p As Object = DBNull.Value
            If Guid.TryParse(If(jeton, ""), g) Then p = g
            Ligne("s1062LierInvitation", New SqlParameter("@NewUserId", newUserId),
                  New SqlParameter("@Jeton", SqlDbType.UniqueIdentifier) With {.Value = p})
        Catch ex As Exception
            System.Diagnostics.Debug.WriteLine("Invitation non reliée : " & ex.Message)
        End Try
    End Sub

    ''' <summary>
    ''' Au paiement (webhook Stripe et page de retour) : associe la compagnie au cabinet et
    ''' avertit la personne qui a invité. Une seule fois, quel que soit l'ordre des deux.
    ''' </summary>
    Public Shared Function Associer(clientUserId As Integer) As Boolean
        Try
            Dim r As DataRow = Ligne("s1063AssocierInvitation", New SqlParameter("@ClientUserId", clientUserId))
            If r Is Nothing Then Return False
            Try
                Envoyer(r("ClientCompte").ToString(),
                        String.Format(Dire(r("Langue").ToString(), "Votre entreprise est associée à {0}", "Your business is linked to {0}", "Su empresa está asociada a {0}"), Txt(r, "CabinetNom")),
                        CourrielAssocie(r, Racine()))
            Catch ex As Exception
                System.Diagnostics.Debug.WriteLine("Courriel au client associé : " & ex.Message)
            End Try
            Dim lang As String = r("Langue").ToString()
            Dim entreprise As String = r("Entreprise").ToString()
            Dim prenom As String = Txt(r, "ParPrenom")
            Dim titre As String = Dire(lang, "Votre client a accepté", "Your client has accepted", "Su cliente ha aceptado")
            Dim html As String = clsCourrielModele.Construire(lang, titre, titre, Bonjour(lang, prenom),
                New List(Of String) From {
                    String.Format(Dire(lang, "{0} ({1}) a accepté votre invitation. Son abonnement est actif.",
                                       "{0} ({1}) accepted your invitation. Their subscription is active.",
                                       "{0} ({1}) aceptó su invitación. Su suscripción está activa."), entreprise, r("ClientEmail")),
                    String.Format(Dire(lang, "Cette entreprise est maintenant un dossier de votre cabinet, {0}.",
                                       "This business is now a file of your firm, {0}.",
                                       "Esta empresa es ahora un expediente de su despacho, {0}."), r("CabinetNom"))},
                Dire(lang, "Voir mes dossiers", "View my files", "Ver mis expedientes"), Racine() & "wbfCabDossiers.aspx?lang=" & lang, "", "")
            Envoyer(r("ParEmail").ToString(), titre & " : " & entreprise, html)
            Return True
        Catch ex As Exception
            System.Diagnostics.Debug.WriteLine("Association du client invité : " & ex.Message)
            Return False
        End Try
    End Function

    '' <summary>
    '' Le client qui a déjà un compte accepte. "" = plus valable ; "associe" = fait ;
    '' "paiement" = accepté, l'association se fera au paiement de son abonnement.
    '' </summary>
    Public Shared Function Accepter(jeton As String) As String
        Dim g As Guid
        If Not Guid.TryParse(If(jeton, ""), g) Then Return ""
        Dim r As DataRow = Ligne("s1064AccepterInvitation", New SqlParameter("@Jeton", g))
        If r Is Nothing Then Return ""
        If Not CBool(r("PaiementOk")) Then Return "paiement"
        Associer(CInt(r("ClientUserId")))
        Return "associe"
    End Function

    '' <summary>Confirmation au client : son entreprise est associée au cabinet. Ligne de s1063.</summary>
    Public Shared Function CourrielAssocie(r As DataRow, racine As String) As String
        Dim lang As String = r("Langue").ToString()
        Dim cabinet As String = Txt(r, "CabinetNom")
        Dim coord As String = String.Join(" · ", New String() {Txt(r, "CabinetCourriel"), Txt(r, "CabinetTelephone")}.Where(Function(s) s <> ""))
        Dim titre As String = Dire(lang, "Invitation acceptée", "Invitation accepted", "Invitación aceptada")
        Return clsCourrielModele.Construire(lang, titre, titre, Bonjour(lang, Txt(r, "ClientPrenom")),
            New List(Of String) From {
                String.Format(Dire(lang, "Vous avez accepté l'invitation de {0}. {1} est maintenant associée à ce cabinet.",
                                   "You accepted the invitation from {0}. {1} is now linked to this firm.",
                                   "Aceptó la invitación de {0}. {1} está ahora asociada a este despacho."), cabinet, Txt(r, "Entreprise")),
                Dire(lang, "Votre cabinet a accès aux données de votre entreprise dans 60secondes pour tenir votre comptabilité. Votre mot de passe reste connu de vous seul.",
                     "Your firm has access to your business data in 60secondes to do your accounting. Only you know your password.",
                     "Su despacho tiene acceso a los datos de su empresa en 60secondes para llevar su contabilidad. Solo usted conoce su contraseña."),
                If(coord = "", "", String.Format(Dire(lang, "Pour joindre votre cabinet : {0}", "To reach your firm: {0}", "Para contactar con su despacho: {0}"), coord))},
            Dire(lang, "Ouvrir 60secondes", "Open 60secondes", "Abrir 60secondes"), racine & "wbfLogin.aspx?lang=" & lang, "", "")
    End Function

    ''' <summary>Avertit le cabinet qu'un client s'est dissocié (T431). Un échec d'envoi ne bloque rien.</summary>
    Public Shared Sub AvertirDissociation(courriel As String, entreprise As String, parCourriel As String, cabinet As String, lang As String)
        If String.IsNullOrWhiteSpace(courriel) Then Return
        Try
            Dim titre As String = Dire(lang, "Un client s'est dissocié de votre cabinet", "A client has unlinked from your firm", "Un cliente se desvinculó de su despacho")
            Envoyer(courriel, titre & " : " & entreprise, clsCourrielModele.Construire(lang, titre, titre, Bonjour(lang, ""),
                New List(Of String) From {
                    String.Format(Dire(lang, "{0} ({1}) s'est dissociée de {2}. Vous n'avez plus accès à son dossier ; ses données restent chez elle.",
                                       "{0} ({1}) has unlinked from {2}. You no longer have access to its file; its data stays with the business.",
                                       "{0} ({1}) se desvinculó de {2}. Ya no tiene acceso a su expediente; sus datos permanecen en la empresa."), entreprise, parCourriel, cabinet),
                    Dire(lang, "Si votre cabinet paie l'abonnement de ce client, voyez avec le soutien 60secondes pour l'arrêter.",
                         "If your firm pays for this client's subscription, contact 60secondes support to stop it.",
                         "Si su despacho paga la suscripción de este cliente, contacte al soporte de 60secondes para detenerla.")},
                Dire(lang, "Voir mes dossiers", "View my files", "Ver mis expedientes"), Racine() & "wbfCabDossiers.aspx?lang=" & lang, "", ""))
        Catch ex As Exception
            System.Diagnostics.Debug.WriteLine("Avis de dissociation : " & ex.Message)
        End Try
    End Sub

    ''' <summary>Confirmation de « Se dissocier » côté cabinet (liste et fiche) ; {nom} = le client.</summary>
    Public Shared Function QuestionDissocier(lang As String) As String
        Return Dire(lang, "Dissocier votre cabinet de {nom} ?" & vbLf & vbLf & "Le cabinet n'aura plus accès à ce dossier et le client sera averti par courriel. La compagnie et ses données restent. Si le cabinet paie l'abonnement de ce client, il continue d'être facturé : demandez au soutien 60secondes de l'arrêter.", "Unlink your firm from {nom}?" & vbLf & vbLf & "The firm will no longer have access to this file and the client will be notified by email. The business and its data remain. If the firm pays for this client's subscription, it continues to be billed: ask 60secondes support to stop it.", "¿Desvincular su despacho de {nom}?" & vbLf & vbLf & "El despacho ya no tendrá acceso a este expediente y se avisará al cliente por correo. La empresa y sus datos se conservan. Si el despacho paga la suscripción de este cliente, se seguirá facturando: pida al soporte de 60secondes que la detenga.")
    End Function

    Public Shared Function EchecDissocier(lang As String) As String
        Return Dire(lang, "La dissociation n'a pas pu être faite. Rechargez la page et réessayez.", "The unlinking could not be done. Reload the page and try again.", "No se pudo desvincular. Recargue la página e inténtelo de nuevo.")
    End Function

    ''' <summary>Avertit le client que son cabinet a mis fin au lien (s1071). Un échec d'envoi ne bloque rien.</summary>
    Public Shared Sub AvertirRetrait(courriel As String, prenom As String, entreprise As String, cabinet As String, lang As String)
        If String.IsNullOrWhiteSpace(courriel) Then Return
        Try
            Dim titre As String = Dire(lang, "Votre cabinet s'est dissocié de votre entreprise", "Your firm has unlinked from your business", "Su despacho se desvinculó de su empresa")
            Envoyer(courriel, titre, clsCourrielModele.Construire(lang, titre, titre, Bonjour(lang, prenom),
                New List(Of String) From {
                    String.Format(Dire(lang, "{0} n'est plus le cabinet de {1} et n'a plus accès à ses données.",
                                       "{0} is no longer the firm of {1} and no longer has access to its data.",
                                       "{0} ya no es el despacho de {1} y ya no tiene acceso a sus datos."), cabinet, entreprise),
                    Dire(lang, "Votre compte et vos données restent dans 60secondes. Si le cabinet payait votre abonnement, voyez avec lui pour la suite.",
                         "Your account and your data remain in 60secondes. If the firm paid for your subscription, check with them about what comes next.",
                         "Su cuenta y sus datos permanecen en 60secondes. Si el despacho pagaba su suscripción, consulte con él los siguientes pasos.")},
                Dire(lang, "Ouvrir 60secondes", "Open 60secondes", "Abrir 60secondes"), Racine() & "wbfLogin.aspx?lang=" & lang, "", ""))
        Catch ex As Exception
            System.Diagnostics.Debug.WriteLine("Avis de retrait : " & ex.Message)
        End Try
    End Sub

    ''' <summary>Envoie (ou renvoie) l'invitation. Faux si elle n'est plus valable.</summary>
    Public Shared Function Inviter(id As Integer) As Boolean
        Dim r As DataRow = Ligne("s1059GetInvitationClient", New SqlParameter("@Id", id))
        If r Is Nothing Then Return False
        Dim lang As String = r("Langue").ToString()
        Envoyer(r("Email").ToString(),
                String.Format(Dire(lang, "{0} vous invite sur 60secondes", "{0} invites you to 60secondes", "{0} le invita a 60secondes"), Txt(r, "CabinetNom")),
                CourrielHtml(r, Racine()))
        Return True
    End Function

    ''' <summary>Le courriel d'invitation. Ligne de s1059, adresse du site finissant par « / ».</summary>
    Public Shared Function CourrielHtml(r As DataRow, racine As String) As String
        Dim lang As String = r("Langue").ToString()
        Dim T = Function(fr As String, en As String, es As String) Dire(lang, fr, en, es)
        Dim E = Function(s As String) HttpUtility.HtmlEncode(s)
        Dim cabinet As String = Txt(r, "CabinetNom")
        Dim fin As Date = Date.SpecifyKind(Convert.ToDateTime(r("ExpireUtc")), DateTimeKind.Utc).ToLocalTime()

        Dim bloc As New StringBuilder()
        Dim info = Sub(libelle As String, valeur As String)
                       If valeur = "" Then Return
                       bloc.Append("<tr><td width=""38%"" style=""padding:6px 12px 6px 0;border-top:1px solid #E3E8F0;font:13px Arial,Helvetica,sans-serif;color:#5B6B82;vertical-align:top;"">").Append(E(libelle))
                       bloc.Append("</td><td style=""padding:6px 0;border-top:1px solid #E3E8F0;font:700 13px Arial,Helvetica,sans-serif;color:#0E1F3D;word-break:break-word;"">").Append(E(valeur)).Append("</td></tr>")
                   End Sub
        Dim titrer = Sub(s As String) bloc.Append("<div style=""font:800 11px Arial,Helvetica,sans-serif;letter-spacing:.08em;text-transform:uppercase;color:#5B6B82;margin:10px 0 6px;"">").Append(E(s)).Append("</div>")

        titrer(T("Qui vous invite", "Who is inviting you", "Quién le invita"))
        bloc.Append("<table role=""presentation"" width=""100%"" cellpadding=""0"" cellspacing=""0"" border=""0"">")
        info(T("Cabinet", "Firm", "Despacho"), cabinet)
        info(T("Invité par", "Invited by", "Invitado por"), Txt(r, "ParNom"))
        If Txt(r, "Responsable") <> Txt(r, "ParNom") Then info(T("Responsable du cabinet", "Firm contact", "Responsable del despacho"), Txt(r, "Responsable"))
        info(T("Courriel", "Email", "Correo"), Txt(r, "CabinetCourriel"))
        info(T("Téléphone", "Phone", "Teléfono"), Txt(r, "CabinetTelephone"))
        info(T("Site web", "Website", "Sitio web"), Txt(r, "CabinetSite"))
        info(T("Ville", "City", "Ciudad"), Txt(r, "CabinetVille") & If(Txt(r, "CabinetVille") <> "" AndAlso Txt(r, "CabinetProvince") <> "", ", " & Txt(r, "CabinetProvince"), ""))
        bloc.Append("</table>")

        titrer(T("Comment ça marche", "How it works", "Cómo funciona"))
        Dim i As Integer = 0
        Dim existant As Boolean = r.Table.Columns.Contains("ExistantUserId") AndAlso Not IsDBNull(r("ExistantUserId"))
        Dim etapes As String() = If(existant, New String() {
            T("Cliquez sur « Accepter l'invitation ».", "Click ""Accept the invitation"".", "Haga clic en «Aceptar la invitación»."),
            String.Format(T("Confirmez que {0} devient le cabinet de {1}. Votre compte, votre mot de passe et votre abonnement ne changent pas.",
                            "Confirm that {0} becomes the firm of {1}. Your account, password and subscription do not change.",
                            "Confirme que {0} pasa a ser el despacho de {1}. Su cuenta, su contraseña y su suscripción no cambian."), cabinet, Txt(r, "Entreprise")),
            T("Le cabinet aura accès aux données de votre entreprise pour tenir votre comptabilité.", "The firm will have access to your business data to do your accounting.", "El despacho tendrá acceso a los datos de su empresa para llevar su contabilidad.")},
          New String() {
            T("Cliquez sur le bouton et choisissez votre forfait.", "Click the button and choose your plan.", "Haga clic en el botón y elija su plan."),
            T("Créez votre compte et validez votre courriel.", "Create your account and validate your email.", "Cree su cuenta y valide su correo."),
            T("Payez votre abonnement de façon sécurisée avec Stripe. L'essai gratuit du forfait s'applique.", "Pay for your subscription securely with Stripe. The plan's free trial applies.", "Pague su suscripción de forma segura con Stripe. Se aplica la prueba gratuita del plan."),
            String.Format(T("Votre entreprise est alors associée à {0}, qui aura accès à ses données pour tenir votre comptabilité.",
                            "Your business is then linked to {0}, which will have access to its data to do your accounting.",
                            "Su empresa queda entonces asociada a {0}, que tendrá acceso a sus datos para llevar su contabilidad."), cabinet)})
        For Each s As String In etapes
            i += 1
            bloc.Append("<div style=""font:14px/1.5 Arial,Helvetica,sans-serif;color:#33415C;padding:3px 0;""><strong style=""color:#1B4F9C;"">").Append(i).Append(".</strong>&nbsp; ").Append(E(s)).Append("</div>")
        Next

        Dim titre As String = String.Format(T("{0} vous invite sur 60secondes", "{0} invites you to 60secondes", "{0} le invita a 60secondes"), cabinet)
        Return clsCourrielModele.Construire(lang, titre, titre, Bonjour(lang, ""),
            New List(Of String) From {
                String.Format(T("Votre cabinet comptable, {0}, vous invite à utiliser 60secondes, le logiciel de gestion et de comptabilité en ligne : factures, dépenses, taxes et documents au même endroit, partagés avec votre cabinet.",
                                "Your accounting firm, {0}, invites you to use 60secondes, the online management and accounting software: invoices, expenses, taxes and documents in one place, shared with your firm.",
                                "Su despacho contable, {0}, le invita a utilizar 60secondes, el programa de gestión y contabilidad en línea: facturas, gastos, impuestos y documentos en un solo lugar, compartidos con su despacho."), cabinet)},
            T("Accepter l'invitation", "Accept the invitation", "Aceptar la invitación"),
            racine & "wbfInvitationClient.aspx?i=" & r("Jeton").ToString() & "&lang=" & lang,
            String.Format(T("Cette invitation est valide jusqu'au {0}. Rien ne change tant que vous ne l'avez pas acceptée.",
                            "This invitation is valid until {0}. Nothing changes until you accept it.",
                            "Esta invitación es válida hasta el {0}. Nada cambia hasta que la acepte."), clsAbonnementResume.DateLongue(fin, lang)),
            String.Format(T("Vous ne connaissez pas {0} ? Ignorez ce courriel.", "Don't know {0}? Ignore this email.", "¿No conoce a {0}? Ignore este correo."), cabinet),
            bloc.ToString())
    End Function

    ' ------------------------------------------------------------------
    Public Shared Function Dire(lang As String, fr As String, en As String, es As String) As String
        Return If(lang = "en", en, If(lang = "es", es, fr))
    End Function

    Private Shared Function Bonjour(lang As String, prenom As String) As String
        If prenom = "" Then Return Dire(lang, "Bonjour,", "Hello,", "Hola:")
        Return String.Format(Dire(lang, "Bonjour {0},", "Hello {0},", "Hola {0}:"), prenom)
    End Function

    Private Shared Function Txt(r As DataRow, col As String) As String
        If IsDBNull(r(col)) Then Return ""
        Return r(col).ToString().Trim()
    End Function

    Private Shared Function Racine() As String
        Return HttpContext.Current.Request.Url.GetLeftPart(UriPartial.Authority) & VirtualPathUtility.ToAbsolute("~/")
    End Function

    Private Shared Sub Envoyer(courriel As String, sujet As String, html As String)
        Using cn As New SqlConnection(ConfigurationManager.AppSettings("ConnectionStringMail"))
            Using cmd As New SqlCommand("s0610InsertOutboundMail", cn) With {.CommandType = CommandType.StoredProcedure}
                cmd.Parameters.AddWithValue("@To", courriel)
                cmd.Parameters.AddWithValue("@Subject", sujet.Replace(vbCr, " ").Replace(vbLf, " "))
                cmd.Parameters.AddWithValue("@HTMLBody", html)
                cmd.Parameters.AddWithValue("@TextBody", DBNull.Value)
                cn.Open()
                cmd.ExecuteNonQuery()
            End Using
        End Using
    End Sub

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
