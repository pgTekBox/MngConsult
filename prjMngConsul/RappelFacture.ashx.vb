Imports System.Configuration
Imports System.Data
Imports System.Data.SqlClient
Imports System.Globalization
Imports System.IO
Imports System.Text
Imports System.Web
Imports System.Web.SessionState
Imports System.Web.Script.Serialization

''' <summary>
''' Les boutons d'une activité « Facture en retard » du tableau de bord (Default.aspx).
''' L'usager doit être authentifié (Session UserId) et avoir une compagnie en session
''' (Session Company) ; la facture est toujours lue bornée à cette compagnie (s0976).
'''
''' POST application/json { docId, canal } :
'''   canal = "texto"    → inscrit le rappel (T206, s0975) et renvoie { ok, tel, message } :
'''                        la page ouvre l'application de messagerie (lien sms:) avec le
'''                        texte prêt à envoyer ; aucun fournisseur SMS n'est branché.
'''   canal = "courriel" → dépose un courriel de rappel dans MailService (s0610, Reply-To =
'''                        courriel vérifié de la compagnie), inscrit le rappel et renvoie
'''                        { ok, email }.
'''   canal = "sync"     → relance tout de suite l'inscription des activités de la compagnie
'''                        (s0973), par exemple après l'enregistrement d'un paiement.
''' En cas d'erreur : { ok:false, erreur }.
'''
''' MODE SIMULÉ (par défaut, pour l'instant) : rien ne part. Le texto est renvoyé à la
''' page pour affichage (pas de lien sms:) ; le courriel est rangé en Session
''' (« FakeEmail ») pour l'aperçu wbfFakeEmail.aspx au lieu d'être déposé dans
''' MailService. Le rappel est quand même inscrit (T206, destinataire préfixé
''' « SIMULÉ : »). Web.config : RappelFactureSimule = "false" pour envoyer pour vrai.
''' Réponse simulée : { ok, simule:true, tel, message } ou { ok, simule:true, email, apercu }.
''' </summary>
Public Class RappelFactureHandler
    Implements IHttpHandler, IRequiresSessionState

    ''' <summary>Vrai tant que Web.config ne dit pas RappelFactureSimule = "false".</summary>
    Private Shared ReadOnly Property Simule As Boolean
        Get
            Return Not String.Equals(ConfigurationManager.AppSettings("RappelFactureSimule"), "false", StringComparison.OrdinalIgnoreCase)
        End Get
    End Property

    Private Const PrefixeSimule As String = "SIMULÉ : "

    Public ReadOnly Property IsReusable As Boolean Implements IHttpHandler.IsReusable
        Get
            Return False
        End Get
    End Property

    Private _lang As String = "fr"

    Public Sub ProcessRequest(context As HttpContext) Implements IHttpHandler.ProcessRequest
        context.Response.ContentType = "application/json; charset=utf-8"
        context.Response.Cache.SetCacheability(HttpCacheability.NoCache)
        Dim js As New JavaScriptSerializer()

        Try
            Dim l As String = Convert.ToString(context.Session("Lang"))
            If l = "en" OrElse l = "es" Then _lang = l
        Catch
        End Try

        ' Authentification : UserId en session (posé à la connexion).
        Dim userId As Integer = 0
        Try
            If context.Session IsNot Nothing AndAlso context.Session("UserId") IsNot Nothing Then
                userId = Convert.ToInt32(context.Session("UserId"))
            End If
        Catch
        End Try
        If userId = 0 Then
            Repondre(context, js, 403, New With {.ok = False, .erreur = T("Non authentifié.", "Not signed in.", "No autenticado.")})
            Return
        End If

        If context.Request.HttpMethod.ToUpperInvariant() <> "POST" Then
            Repondre(context, js, 405, New With {.ok = False, .erreur = "POST"})
            Return
        End If

        ' Compagnie de session : obligatoire (isolation par compagnie).
        Dim company As Guid = Guid.Empty
        Try
            If context.Session("Company") IsNot Nothing Then company = CType(context.Session("Company"), Guid)
        Catch
        End Try
        ' (la compagnie est exigée plus bas : en portail comptable, elle vient de « cg »)

        ' Corps JSON : { docId, canal [, cg] }
        Dim docId As Integer = 0
        Dim canal As String = ""
        Dim cgTexte As String = ""
        Try
            If context.Request.ContentLength > 10000 Then
                Repondre(context, js, 413, New With {.ok = False, .erreur = "413"})
                Return
            End If
            Dim brut As String
            Using lecteur As New StreamReader(context.Request.InputStream, Encoding.UTF8)
                brut = lecteur.ReadToEnd()
            End Using
            Dim d As Dictionary(Of String, Object) = TryCast(js.DeserializeObject(brut), Dictionary(Of String, Object))
            If d IsNot Nothing Then
                If d.ContainsKey("docId") AndAlso d("docId") IsNot Nothing Then Integer.TryParse(Convert.ToString(d("docId")), docId)
                If d.ContainsKey("canal") AndAlso d("canal") IsNot Nothing Then canal = Convert.ToString(d("canal")).Trim().ToLowerInvariant()
                If d.ContainsKey("cg") AndAlso d("cg") IsNot Nothing Then cgTexte = Convert.ToString(d("cg")).Trim()
            End If
        Catch
        End Try

        ' (T486) Portail comptable (Ma journée) : la facture d'un dossier du cabinet, passé en « cg ».
        ' L'accès au dossier est vérifié (s0211) et l'accès complet à « Revenus » dans ce dossier exigé.
        If cgTexte <> "" Then
            Dim cg As Guid
            Dim email As String = CourrielSession(context, userId)
            If Not Guid.TryParse(cgTexte, cg) OrElse email = "" OrElse Not AccesDossier(email, cg) Then
                Repondre(context, js, 403, New With {.ok = False, .erreur = T("Vous n'avez pas accès à ce dossier.", "You do not have access to this file.", "No tiene acceso a este expediente.")})
                Return
            End If
            If canal <> "sync" AndAlso canal <> "historique" Then
                ' Courriel au fournisseur : zone « Paiements » ; relance client : zone « Revenus »
                Dim zone As String = If(canal = "fournisseur" OrElse canal = "apercuf", "paiements", "revenus")
                Dim niveau As String = clsActionsDossier.NiveauDe(email, cg, zone)
                If niveau <> "complet" Then
                    Repondre(context, js, 403, New With {.ok = False, .lectureSeule = True, .erreur = clsActionsDossier.MessageRefus(niveau, zone, _lang)})
                    Return
                End If
            End If
            company = cg
        End If
        If company = Guid.Empty Then
            Repondre(context, js, 400, New With {.ok = False, .erreur = T("Aucune compagnie sélectionnée.", "No company selected.", "Ninguna empresa seleccionada.")})
            Return
        End If

        ' Actions permises dans le dossier (T393-T395) : un rappel écrit dans Revenus (« sync » ne fait que recalculer)
        If canal <> "sync" AndAlso canal <> "historique" AndAlso cgTexte = "" Then
            Dim refus As String = clsActionsDossier.RefusHandler(context, If(canal = "fournisseur" OrElse canal = "apercuf", "paiements", "revenus"))
            If refus <> "" Then Repondre(context, js, 403, New With {.ok = False, .lectureSeule = True, .erreur = refus}) : Return
        End If
        Try
            Select Case canal
                Case "sync"
                    Synchroniser(company)
                    Repondre(context, js, 200, New With {.ok = True})

                Case "historique"
                    ' (T488) Toutes les relances de la facture, date et heure (lecture seule)
                    Dim h As DataTable = LireRelances(company, docId)
                    Dim lignes As New List(Of Object)
                    For Each r As DataRow In h.Rows
                        lignes.Add(New With {.le = CDate(r("EnvoyeLe")).ToString("yyyy-MM-ddTHH:mm:ss"), .canal = Txt(r("Canal")),
                                             .a = Txt(r("Destinataire")), .par = Txt(r("Par"))})
                    Next
                    Repondre(context, js, 200, New With {.ok = True, .relances = lignes})

                Case "texto", "courriel", "apercu", "fournisseur", "apercuf"
                    If docId <= 0 Then
                        Repondre(context, js, 400, New With {.ok = False, .erreur = T("Facture invalide.", "Invalid invoice.", "Factura no válida.")})
                        Return
                    End If
                    Dim f As DataRow = LireFacture(company, docId)
                    If f Is Nothing Then
                        Repondre(context, js, 404, New With {.ok = False, .erreur = T("Facture introuvable.", "Invoice not found.", "Factura no encontrada.")})
                        Return
                    End If
                    If Dec(f("ResteAPayer")) <= 0.005D Then
                        Repondre(context, js, 200, New With {.ok = False, .erreur = T("Cette facture est déjà payée.", "This invoice is already paid.", "Esta factura ya está pagada.")})
                        Return
                    End If
                    ' (T488) Une seule relance par facture par 24 heures
                    Dim histo As DataTable = LireRelances(company, docId)
                    If histo.Rows.Count > 0 Then
                        Dim derniere As DateTime = CDate(histo.Rows(0)("EnvoyeLe"))
                        If derniere > DateTime.Now.AddHours(-24) Then
                            Dim prochaine As DateTime = derniere.AddHours(24)
                            Repondre(context, js, 200, New With {.ok = False, .delai = True, .prochaine = prochaine.ToString("yyyy-MM-ddTHH:mm:ss"),
                                .erreur = String.Format(T("Cette facture a déjà été relancée le {0}. Prochaine relance possible le {1}.",
                                                          "This invoice was already reminded on {0}. Next reminder possible on {1}.",
                                                          "Esta factura ya fue recordada el {0}. Próximo recordatorio posible el {1}."),
                                                        DateHeure(derniere), DateHeure(prochaine))})
                            Return
                        End If
                    End If
                    If canal = "texto" Then
                        Texto(context, js, company, userId, docId, f)
                    ElseIf canal = "fournisseur" OrElse canal = "apercuf" Then
                        ' Facture fournisseur : courriel de paiement (question Stripe), aperçu ou envoi
                        CourrielFournisseur(context, js, company, userId, docId, f, canal = "apercuf")
                    Else
                        ' « apercu » : le courriel tel qu'il partira, sans l'envoyer (confirmation à l'écran)
                        Courriel(context, js, company, userId, docId, f, canal = "apercu")
                    End If

                Case Else
                    Repondre(context, js, 400, New With {.ok = False, .erreur = T("Action inconnue.", "Unknown action.", "Acción desconocida.")})
            End Select
        Catch ex As Exception
            System.Diagnostics.Debug.WriteLine("RappelFacture : " & ex.Message)
            Repondre(context, js, 500, New With {.ok = False, .erreur = T("Le rappel n'a pas pu être envoyé.", "The reminder could not be sent.", "No se pudo enviar el recordatorio.")})
        End Try
    End Sub

    ' ---------------------------------------------------------------------
    ' Les canaux
    ' ---------------------------------------------------------------------

    ''' <summary>Texto : le message prêt à envoyer depuis l'application de messagerie.</summary>
    Private Sub Texto(context As HttpContext, js As JavaScriptSerializer, company As Guid, userId As Integer, docId As Integer, f As DataRow)
        Dim tel As String = NormaliserTel(Txt(f("Telephone")))
        If tel = "" Then
            Repondre(context, js, 200, New With {.ok = False, .erreur = T(
                "Aucun numéro de téléphone pour ce client. Ajoutez-le dans sa fiche ou sur la facture.",
                "No phone number for this customer. Add it to their record or to the invoice.",
                "No hay número de teléfono para este cliente. Agréguelo en su ficha o en la factura.")})
            Return
        End If

        Dim message As String = String.Format(T(
            "Bonjour {0}, petit rappel : la facture {1} de {2} est échue depuis le {3}. Merci de votre paiement !",
            "Hello {0}, a friendly reminder: invoice {1} for {2} was due on {3}. Thank you for your payment!",
            "Hola {0}, un recordatorio: la factura {1} de {2} venció el {3}. ¡Gracias por su pago!"),
            Txt(f("Client")), LireNumero(f), Montant(Dec(f("ResteAPayer"))), DateLongue(f("DueDate")))
        If Txt(f("CompanyName")) <> "" Then message &= " — " & Txt(f("CompanyName"))

        If Simule Then
            Inscrire(company, docId, "TEXTO", PrefixeSimule & tel, userId, Nothing)
            Repondre(context, js, 200, New With {.ok = True, .simule = True, .tel = tel, .message = message})
            Return
        End If

        Inscrire(company, docId, "TEXTO", tel, userId, Nothing)
        Repondre(context, js, 200, New With {.ok = True, .tel = tel, .message = message})
    End Sub

    ''' <summary>
    ''' Courriel de relance : déposé dans la file MailService (envoyé par SrvAI au prochain cycle).
    ''' Mise en page soignée (en-tête à la compagnie, résumé de la facture, solde dû), un moyen
    ''' de payer — bouton « Payer maintenant » (lien Square sur le solde, si la compagnie a
    ''' connecté Square), sinon les instructions de virement Interac vers l'adresse vérifiée de
    ''' la compagnie — et une copie PDF de la facture en pièce jointe.
    ''' </summary>
    Private Sub Courriel(context As HttpContext, js As JavaScriptSerializer, company As Guid, userId As Integer, docId As Integer, f As DataRow, Optional apercu As Boolean = False)
        Dim email As String = Txt(f("Email"))
        If email = "" OrElse Not email.Contains("@") Then
            Repondre(context, js, 200, New With {.ok = False, .erreur = T(
                "Aucune adresse courriel pour ce client. Ajoutez-la dans sa fiche ou sur la facture.",
                "No email address for this customer. Add it to their record or to the invoice.",
                "No hay correo electrónico para este cliente. Agréguelo en su ficha o en la factura.")})
            Return
        End If

        Dim numero As String = LireNumero(f)
        Dim compagnie As String = Txt(f("CompanyName"))
        Dim reste As Decimal = Dec(f("ResteAPayer"))
        Dim replyTo As String = CompanyMail.GetVerifiedReplyTo(ConnectionString, company)
        ' Courriel affiché pour le virement Interac : l'adresse vérifiée, sinon l'adresse d'envoi de la compagnie
        Dim courrielInterac As String = If(replyTo <> "", replyTo, LireCourrielInterac(company))

        ' La facture (PDF + date de facturation + GUID pour le lien de consultation)
        Dim inv As DataRow = LireFacturePdf(docId)
        Dim pdf As Byte() = Nothing
        Dim pdfNom As String = "Facture_" & numero.TrimStart("#"c) & ".pdf"
        Dim docGuid As String = ""
        Dim dateFacture As Object = Nothing
        If inv IsNot Nothing Then
            If Not IsDBNull(inv("PdfData")) Then pdf = CType(inv("PdfData"), Byte())
            If Not IsDBNull(inv("PdfFileName")) AndAlso Txt(inv("PdfFileName")) <> "" Then pdfNom = Txt(inv("PdfFileName"))
            docGuid = Txt(inv("DocumentGUID"))
        End If
        dateFacture = LireDateFacture(company, docId)

        ' Paiement par carte : lien Square réel si la compagnie est connectée à Square, sinon lien
        ' Square de TEST (compte sandbox de 60sec, cartes de test seulement). Interac est toujours offert.
        Dim lienPayer As String = ""
        Dim carteTest As Boolean = (JetonSquare(company) = "")
        ' En aperçu, aucun lien n'est créé chez Square : le bouton est montré s'il le sera à l'envoi.
        If apercu Then
            If reste > 0.005D AndAlso (Not carteTest OrElse clsSquare.TestDisponible()) Then lienPayer = "#"
        ElseIf Not Simule Then
            If carteTest Then
                lienPayer = LienSquareTest(company, numero, compagnie, email, reste, CourrielSession(context, userId))
            Else
                lienPayer = LienSquare(company, docId, numero, compagnie, email, reste, CourrielSession(context, userId))
            End If
        End If

        Dim enc = Function(s As String) HttpUtility.HtmlEncode(s)
        Dim sujet As String = String.Format(T("Rappel : facture {0} — solde de {1}", "Reminder: invoice {0} — balance of {1}", "Recordatorio: factura {0} — saldo de {1}"), numero, Montant(reste)) &
                              If(compagnie <> "", " · " & compagnie, "")
        Dim jours As Integer = 0
        If Not IsDBNull(f("DueDate")) Then jours = CInt((Date.Today - Convert.ToDateTime(f("DueDate")).Date).TotalDays)

        Dim c As New StringBuilder()
        c.Append("<div style=""background:#F2F5F9;padding:12px 8px;font-family:Segoe UI,Arial,sans-serif;color:#0E1F3D"">")
        c.Append("<table role=""presentation"" width=""100%"" cellpadding=""0"" cellspacing=""0"" style=""max-width:600px;margin:0 auto;background:#ffffff;border-radius:16px;overflow:hidden;border:1px solid #E3E9F1"">")
        ' En-tête : bande bleue avec le logo de la compagnie (image intégrée « cid: », réduite, sur une
        ' pastille blanche) à gauche du nom. Tableau imbriqué : rendu fiable dans Outlook/Gmail.
        Dim logo As Byte() = LogoCourriel(company)
        c.Append("<tr><td style=""background:#1B4F9C;padding:14px 24px;color:#ffffff"">")
        c.Append("<table role=""presentation"" cellpadding=""0"" cellspacing=""0"" style=""border-collapse:collapse""><tr>")
        If logo IsNot Nothing Then
            c.Append("<td style=""padding:0 16px 0 0;vertical-align:middle"">")
            c.Append("<div style=""background:#ffffff;border-radius:10px;padding:6px 10px;display:inline-block"">")
            c.Append("<img src=""").Append(MarqueLogo).Append(""" alt=""").Append(enc(compagnie)).Append(""" style=""display:block;max-width:150px;max-height:56px;height:auto;border:0"">")
            c.Append("</div></td>")
        End If
        c.Append("<td style=""vertical-align:middle;color:#ffffff"">")
        c.Append("<div style=""font-size:20px;font-weight:800"">").Append(enc(If(compagnie <> "", compagnie, T("Rappel de paiement", "Payment reminder", "Recordatorio de pago")))).Append("</div>")
        c.Append("<div style=""font-size:13px;opacity:.85;margin-top:4px"">").Append(enc(T("Rappel de paiement", "Payment reminder", "Recordatorio de pago"))).Append("</div>")
        c.Append("</td></tr></table>")
        c.Append("</td></tr>")
        ' Message
        c.Append("<tr><td style=""padding:16px 24px 4px;font-size:14.5px;line-height:1.45"">")
        c.Append("<p style=""margin:0 0 8px"">").Append(enc(String.Format(T("Bonjour {0},", "Hello {0},", "Hola {0}:"), Txt(f("Client"))))).Append("</p>")
        c.Append("<p style=""margin:0 0 8px"">").Append(enc(String.Format(T(
            "Sauf erreur de notre part, la facture {0} est échue depuis le {1} et son solde n'est pas encore réglé.",
            "Unless we are mistaken, invoice {0} was due on {1} and its balance has not been paid yet.",
            "Salvo error de nuestra parte, la factura {0} venció el {1} y su saldo aún no ha sido pagado."), numero, DateLongue(f("DueDate"))))).Append("</p>")
        c.Append("<p style=""margin:0"">").Append(enc(T(
            "Vous trouverez une copie de la facture en pièce jointe. Vous pouvez la régler dès maintenant :",
            "A copy of the invoice is attached. You can pay it right now:",
            "Encontrará una copia de la factura adjunta. Puede pagarla ahora mismo:"))).Append("</p>")
        c.Append("</td></tr>")
        ' Résumé
        c.Append("<tr><td style=""padding:10px 24px"">")
        c.Append("<table role=""presentation"" width=""100%"" cellpadding=""0"" cellspacing=""0"" style=""background:#F7F9FC;border:1px solid #E3E9F1;border-radius:12px;font-size:14px"">")
        LigneResume(c, T("Facture", "Invoice", "Factura"), enc(numero), False)
        If dateFacture IsNot Nothing Then LigneResume(c, T("Date de facturation", "Invoice date", "Fecha de facturación"), enc(DateLongue(dateFacture)), False)
        LigneResume(c, T("Échéance", "Due date", "Vencimiento"), enc(DateLongue(f("DueDate"))) &
                    If(jours > 0, " <span style=""color:#A3261C;font-weight:700"">(" & enc(String.Format(T("en retard de {0} jours", "{0} days overdue", "{0} días de retraso"), jours)) & ")</span>", ""), False)
        LigneResume(c, T("Solde dû", "Balance due", "Saldo pendiente"), "<span style=""font-size:20px;font-weight:800;color:#0E1F3D"">" & enc(Montant(reste)) & "</span>", True)
        c.Append("</table></td></tr>")
        ' Paiement
        c.Append("<tr><td style=""padding:4px 24px 6px;text-align:center"">")
        If lienPayer <> "" Then
            c.Append("<a href=""").Append(enc(lienPayer)).Append(""" style=""display:inline-block;background:#16A34A;color:#ffffff;text-decoration:none;font-weight:800;font-size:15px;padding:11px 26px;border-radius:999px"">")
            c.Append("&#128179; ").Append(enc(String.Format(T("Payer par carte de crédit — {0}", "Pay by credit card — {0}", "Pagar con tarjeta de crédito — {0}"), Montant(reste)))).Append("</a>")
            c.Append("<div style=""font-size:12px;color:#5B6B86;margin-top:6px"">").Append(enc(T("Paiement sécurisé par Square (Visa, Mastercard, Amex).", "Secure payment by Square (Visa, Mastercard, Amex).", "Pago seguro con Square (Visa, Mastercard, Amex)."))).Append("</div>")
            c.Append("<div style=""font-size:12px;color:#5B6B86;margin:10px 0 8px"">").Append(enc(T("— ou —", "— or —", "— o —"))).Append("</div>")
        End If
        c.Append("<div style=""text-align:left;background:#EEF7F1;border:1px solid #CDE8D6;border-radius:12px;padding:12px 16px;font-size:14px;line-height:1.5"">")
        c.Append("<strong>").Append(enc(T("Payer par virement Interac", "Pay by Interac e-Transfer", "Pagar por transferencia Interac"))).Append("</strong><br>")
        If courrielInterac <> "" Then
            c.Append(enc(T("Envoyez le montant à : ", "Send the amount to: ", "Envíe el importe a: "))).Append("<a href=""mailto:").Append(enc(courrielInterac)).Append(""" style=""color:#0E1F3D;font-weight:800"">").Append(enc(courrielInterac)).Append("</a><br>")
        End If
        c.Append(enc(String.Format(T("Indiquez le numéro de facture {0} dans le message du virement.", "Include invoice number {0} in the transfer message.", "Indique el número de factura {0} en el mensaje de la transferencia."), numero)))
        c.Append("</div>")
        If docGuid <> "" Then
            c.Append("<div style=""margin-top:14px""><a href=""https://60sec.ca/InvoicePdf.ashx?g=").Append(enc(docGuid)).Append(""" style=""color:#1B4F9C;font-weight:700;font-size:14px"">")
            c.Append(enc(T("Voir la facture en ligne", "View the invoice online", "Ver la factura en línea"))).Append("</a></div>")
        End If
        c.Append("</td></tr>")
        ' Pied
        c.Append("<tr><td style=""padding:12px 24px 16px;font-size:12.5px;color:#5B6B86;line-height:1.5;border-top:1px solid #E3E9F1"">")
        c.Append(enc(T("Si le paiement est déjà parti, merci d'ignorer ce message. Pour toute question, répondez simplement à ce courriel.",
                       "If the payment has already been sent, please disregard this message. For any question, simply reply to this email.",
                       "Si el pago ya fue enviado, ignore este mensaje. Para cualquier pregunta, simplemente responda a este correo.")))
        If compagnie <> "" Then c.Append("<br><br>").Append(enc(T("Merci,", "Thank you,", "Gracias,"))).Append("<br><strong style=""color:#0E1F3D"">").Append(enc(compagnie)).Append("</strong>")
        c.Append("</td></tr></table></div>")

        If apercu Then
            Dim htmlA As String = c.ToString()
            If logo IsNot Nothing Then htmlA = htmlA.Replace(MarqueLogo, "data:image/png;base64," & Convert.ToBase64String(logo))
            Dim piecesA As New List(Of String)
            If pdf IsNot Nothing AndAlso pdf.Length > 0 Then piecesA.Add(pdfNom)
            Repondre(context, js, 200, New With {.ok = True, .apercu = True, .email = email, .simule = Simule,
                                                 .copie = New With {.a = email, .repondreA = replyTo, .sujet = sujet, .html = htmlA, .pieces = piecesA}})
            Return
        End If

        If Simule Then
            ' Aperçu seulement : wbfFakeEmail.aspx affiche le dernier courriel simulé de la session.
            context.Session("FakeEmail") = New FakeEmailMessage With {
                .ToEmail = email,
                .Subject = sujet,
                .HtmlBody = If(logo Is Nothing, c.ToString(), c.ToString().Replace(MarqueLogo, "data:image/png;base64," & Convert.ToBase64String(logo)))
            }
            Inscrire(company, docId, "COURRIEL", PrefixeSimule & email, userId, Nothing)
            Repondre(context, js, 200, New With {.ok = True, .simule = True, .email = email, .apercu = "wbfFakeEmail.aspx"})
            Return
        End If

        Dim pm As New Collection
        pm.Add(New SqlParameter("@To", email))
        pm.Add(New SqlParameter("@Subject", sujet))
        pm.Add(New SqlParameter("@HTMLBody", c.ToString().Replace(MarqueLogo, "cid:" & CidLogo)))
        ' Reply-To = courriel vérifié de la compagnie (jamais en From : SPF)
        CompanyMail.AddReplyToParam(pm, ConnectionString, company)

        Dim mailId As Integer? = Nothing
        Using conn As New SqlConnection(ConfigurationManager.AppSettings("ConnectionStringMail"))
            Using cmd As New SqlCommand("s0610InsertOutboundMail", conn) With {.CommandType = CommandType.StoredProcedure}
                For Each p As SqlParameter In pm : cmd.Parameters.Add(p) : Next
                conn.Open()
                Dim v As Object = cmd.ExecuteScalar()
                If v IsNot Nothing AndAlso Not IsDBNull(v) Then mailId = Convert.ToInt32(v)
            End Using
            ' Copie PDF de la facture en pièce jointe
            If mailId.HasValue AndAlso pdf IsNot Nothing AndAlso pdf.Length > 0 Then
                Using cmd As New SqlCommand("s1579InsertAttachemnt_A", conn) With {.CommandType = CommandType.StoredProcedure}
                    cmd.Parameters.Add(New SqlParameter("@FileName", pdfNom))
                    cmd.Parameters.Add(New SqlParameter("@content", pdf))
                    cmd.Parameters.Add(New SqlParameter("@MailId", mailId.Value))
                    cmd.Parameters.Add(New SqlParameter("@ContentType", "application/pdf"))
                    cmd.Parameters.Add(New SqlParameter("@ContentId", ""))
                    cmd.ExecuteNonQuery()
                End Using
            End If
            ' Logo intégré au corps (ContentId → image en ligne, cf. SrvAI clsTaskMail)
            If mailId.HasValue AndAlso logo IsNot Nothing Then
                Using cmd As New SqlCommand("s1579InsertAttachemnt_A", conn) With {.CommandType = CommandType.StoredProcedure}
                    cmd.Parameters.Add(New SqlParameter("@FileName", "logo.png"))
                    cmd.Parameters.Add(New SqlParameter("@content", logo))
                    cmd.Parameters.Add(New SqlParameter("@MailId", mailId.Value))
                    cmd.Parameters.Add(New SqlParameter("@ContentType", "image/png"))
                    cmd.Parameters.Add(New SqlParameter("@ContentId", CidLogo))
                    cmd.ExecuteNonQuery()
                End Using
            End If
        End Using

        Inscrire(company, docId, "COURRIEL", email, userId, mailId)
        ' Copie du courriel pour la confirmation à l'écran (le logo en data: pour l'aperçu)
        Dim apercuHtml As String = c.ToString()
        If logo IsNot Nothing Then apercuHtml = apercuHtml.Replace(MarqueLogo, "data:image/png;base64," & Convert.ToBase64String(logo))
        Dim pieces As New List(Of String)
        If pdf IsNot Nothing AndAlso pdf.Length > 0 Then pieces.Add(pdfNom)
        Repondre(context, js, 200, New With {.ok = True, .email = email, .paiement = If(lienPayer = "", "interac", If(carteTest, "test", "square")), .pdf = (pdf IsNot Nothing),
                                             .copie = New With {.a = email, .repondreA = replyTo, .sujet = sujet, .html = apercuHtml, .pieces = pieces}})
    End Sub

    ''' <summary>
    ''' Courriel de paiement à un FOURNISSEUR (facture fournisseur en retard, Ma journée) : la compagnie
    ''' annonce le paiement de sa facture et lui demande s'il veut être payé par l'entremise de Stripe
    ''' (deux boutons de réponse par courriel). Inscrit au même journal que les relances (T206) :
    ''' historique et délai de 24 h identiques. Pas de pièce jointe (la facture est celle du fournisseur).
    ''' </summary>
    Private Sub CourrielFournisseur(context As HttpContext, js As JavaScriptSerializer, company As Guid, userId As Integer, docId As Integer, f As DataRow, apercu As Boolean)
        Dim email As String = Txt(f("Email"))
        If email = "" OrElse Not email.Contains("@") Then
            Repondre(context, js, 200, New With {.ok = False, .erreur = T(
                "Aucune adresse courriel pour ce fournisseur. Ajoutez-la dans sa fiche ou sur la facture.",
                "No email address for this supplier. Add it to their record or to the invoice.",
                "No hay correo electrónico para este proveedor. Agréguelo en su ficha o en la factura.")})
            Return
        End If

        Dim numero As String = LireNumero(f)
        Dim compagnie As String = Txt(f("CompanyName"))
        Dim reste As Decimal = Dec(f("ResteAPayer"))
        Dim replyTo As String = CompanyMail.GetVerifiedReplyTo(ConnectionString, company)
        Dim dateFacture As Object = LireDateFacture(company, docId)

        Dim enc = Function(s As String) HttpUtility.HtmlEncode(s)
        Dim sujet As String = String.Format(T("Paiement de votre facture {0} — {1}", "Payment of your invoice {0} — {1}", "Pago de su factura {0} — {1}"), numero, Montant(reste)) &
                              If(compagnie <> "", " · " & compagnie, "")

        Dim c As New StringBuilder()
        c.Append("<div style=""background:#F2F5F9;padding:12px 8px;font-family:Segoe UI,Arial,sans-serif;color:#0E1F3D"">")
        c.Append("<table role=""presentation"" width=""100%"" cellpadding=""0"" cellspacing=""0"" style=""max-width:600px;margin:0 auto;background:#ffffff;border-radius:16px;overflow:hidden;border:1px solid #E3E9F1"">")
        Dim logo As Byte() = LogoCourriel(company)
        c.Append("<tr><td style=""background:#1B4F9C;padding:14px 24px;color:#ffffff"">")
        c.Append("<table role=""presentation"" cellpadding=""0"" cellspacing=""0"" style=""border-collapse:collapse""><tr>")
        If logo IsNot Nothing Then
            c.Append("<td style=""padding:0 16px 0 0;vertical-align:middle"">")
            c.Append("<div style=""background:#ffffff;border-radius:10px;padding:6px 10px;display:inline-block"">")
            c.Append("<img src=""").Append(MarqueLogo).Append(""" alt=""").Append(enc(compagnie)).Append(""" style=""display:block;max-width:150px;max-height:56px;height:auto;border:0"">")
            c.Append("</div></td>")
        End If
        c.Append("<td style=""vertical-align:middle;color:#ffffff"">")
        c.Append("<div style=""font-size:20px;font-weight:800"">").Append(enc(If(compagnie <> "", compagnie, T("Paiement de facture", "Invoice payment", "Pago de factura")))).Append("</div>")
        c.Append("<div style=""font-size:13px;opacity:.85;margin-top:4px"">").Append(enc(T("Paiement de votre facture", "Payment of your invoice", "Pago de su factura"))).Append("</div>")
        c.Append("</td></tr></table>")
        c.Append("</td></tr>")
        ' Message
        c.Append("<tr><td style=""padding:16px 24px 4px;font-size:14.5px;line-height:1.45"">")
        c.Append("<p style=""margin:0 0 8px"">").Append(enc(String.Format(T("Bonjour {0},", "Hello {0},", "Hola {0}:"), Txt(f("Client"))))).Append("</p>")
        c.Append("<p style=""margin:0 0 8px"">").Append(enc(String.Format(T(
            "Nous préparons le paiement de votre facture {0}, échue le {1}. Voici ce que nous avons à notre dossier :",
            "We are preparing the payment of your invoice {0}, due on {1}. Here is what we have on file:",
            "Estamos preparando el pago de su factura {0}, vencida el {1}. Esto es lo que tenemos en nuestro expediente:"), numero, DateLongue(f("DueDate"))))).Append("</p>")
        c.Append("</td></tr>")
        ' Résumé
        c.Append("<tr><td style=""padding:10px 24px"">")
        c.Append("<table role=""presentation"" width=""100%"" cellpadding=""0"" cellspacing=""0"" style=""background:#F7F9FC;border:1px solid #E3E9F1;border-radius:12px;font-size:14px"">")
        LigneResume(c, T("Votre facture", "Your invoice", "Su factura"), enc(numero), False)
        If dateFacture IsNot Nothing Then LigneResume(c, T("Date de facturation", "Invoice date", "Fecha de facturación"), enc(DateLongue(dateFacture)), False)
        LigneResume(c, T("Échéance", "Due date", "Vencimiento"), enc(DateLongue(f("DueDate"))), False)
        LigneResume(c, T("Montant à vous payer", "Amount to be paid to you", "Importe a pagarle"), "<span style=""font-size:20px;font-weight:800;color:#0E1F3D"">" & enc(Montant(reste)) & "</span>", True)
        c.Append("</table></td></tr>")
        ' Question Stripe : deux boutons de réponse par courriel
        c.Append("<tr><td style=""padding:4px 24px 8px"">")
        c.Append("<div style=""background:#F4F1FF;border:1px solid #DDD5FB;border-radius:12px;padding:14px 16px;font-size:14px;line-height:1.5"">")
        c.Append("<strong style=""color:#3C2A8F"">").Append(enc(T("Voulez-vous être payé par l'entremise de Stripe ?", "Would you like to be paid through Stripe?", "¿Desea recibir el pago a través de Stripe?"))).Append("</strong><br>")
        c.Append(enc(T("Stripe dépose le paiement directement dans votre compte bancaire, de façon sécurisée, sans chèque ni virement à suivre.",
                       "Stripe deposits the payment directly into your bank account, securely, with no cheque or transfer to track.",
                       "Stripe deposita el pago directamente en su cuenta bancaria, de forma segura, sin cheque ni transferencia que seguir.")))
        c.Append("<div style=""margin-top:12px;text-align:center"">")
        ' (T490) Boutons de réponse : page publique ReponseFournisseur.ashx avec le jeton de cet envoi ;
        ' la réponse est enregistrée dans l'ERP (T490CourrielFournisseur). En aperçu, pas encore de jeton.
        Dim jeton As Guid = Guid.NewGuid()
        Dim baseReponse As String = "https://60sec.ca/ReponseFournisseur.ashx?t=" & jeton.ToString() & "&l=" & _lang & "&r="
        Dim lienOui As String = If(apercu, "#", baseReponse & "oui")
        Dim lienNon As String = If(apercu, "#", baseReponse & "non")
        If lienOui <> "" Then
            c.Append("<a href=""").Append(enc(lienOui)).Append(""" style=""display:inline-block;background:#635BFF;color:#ffffff;text-decoration:none;font-weight:800;font-size:14.5px;padding:10px 22px;border-radius:999px;margin:0 4px 6px"">")
            c.Append(enc(T("Oui, payez-moi par Stripe", "Yes, pay me through Stripe", "Sí, páguenme por Stripe"))).Append("</a>")
            c.Append("<a href=""").Append(enc(lienNon)).Append(""" style=""display:inline-block;background:#ffffff;color:#3C2A8F;text-decoration:none;font-weight:700;font-size:14.5px;padding:9px 20px;border-radius:999px;border:1px solid #C9BEF7;margin:0 4px 6px"">")
            c.Append(enc(T("Non, un autre moyen", "No, another method", "No, otro medio"))).Append("</a>")
        Else
            c.Append("<span style=""font-size:13px;color:#5B6B86"">").Append(enc(T("Répondez simplement « Oui » ou « Non » à ce courriel.", "Simply reply ""Yes"" or ""No"" to this email.", "Simplemente responda «Sí» o «No» a este correo."))).Append("</span>")
        End If
        c.Append("</div></div>")
        c.Append("</td></tr>")
        ' Pied
        c.Append("<tr><td style=""padding:12px 24px 16px;font-size:12.5px;color:#5B6B86;line-height:1.5;border-top:1px solid #E3E9F1"">")
        c.Append(enc(T("Si un détail de la facture ne correspond pas à vos dossiers, ou pour toute question, répondez simplement à ce courriel.",
                       "If any invoice detail does not match your records, or for any question, simply reply to this email.",
                       "Si algún dato de la factura no coincide con sus registros, o para cualquier pregunta, simplemente responda a este correo.")))
        If compagnie <> "" Then c.Append("<br><br>").Append(enc(T("Merci,", "Thank you,", "Gracias,"))).Append("<br><strong style=""color:#0E1F3D"">").Append(enc(compagnie)).Append("</strong>")
        c.Append("</td></tr></table></div>")

        Dim htmlData As String = c.ToString()
        If logo IsNot Nothing Then htmlData = htmlData.Replace(MarqueLogo, "data:image/png;base64," & Convert.ToBase64String(logo))
        Dim copie = New With {.a = email, .repondreA = replyTo, .sujet = sujet, .html = htmlData, .pieces = New List(Of String)}

        If apercu Then
            Repondre(context, js, 200, New With {.ok = True, .apercu = True, .email = email, .simule = Simule, .copie = copie})
            Return
        End If

        If Simule Then
            context.Session("FakeEmail") = New FakeEmailMessage With {.ToEmail = email, .Subject = sujet, .HtmlBody = htmlData}
            Inscrire(company, docId, "COURRIEL", PrefixeSimule & email, userId, Nothing)
            InscrireJeton(company, docId, jeton, PrefixeSimule & email, Nothing, userId)
            Repondre(context, js, 200, New With {.ok = True, .simule = True, .email = email, .apercu = "wbfFakeEmail.aspx"})
            Return
        End If

        Dim pm As New Collection
        pm.Add(New SqlParameter("@To", email))
        pm.Add(New SqlParameter("@Subject", sujet))
        pm.Add(New SqlParameter("@HTMLBody", c.ToString().Replace(MarqueLogo, "cid:" & CidLogo)))
        CompanyMail.AddReplyToParam(pm, ConnectionString, company)
        Dim mailId As Integer? = Nothing
        Using conn As New SqlConnection(ConfigurationManager.AppSettings("ConnectionStringMail"))
            Using cmd As New SqlCommand("s0610InsertOutboundMail", conn) With {.CommandType = CommandType.StoredProcedure}
                For Each p As SqlParameter In pm : cmd.Parameters.Add(p) : Next
                conn.Open()
                Dim v As Object = cmd.ExecuteScalar()
                If v IsNot Nothing AndAlso Not IsDBNull(v) Then mailId = Convert.ToInt32(v)
            End Using
            If mailId.HasValue AndAlso logo IsNot Nothing Then
                Using cmd As New SqlCommand("s1579InsertAttachemnt_A", conn) With {.CommandType = CommandType.StoredProcedure}
                    cmd.Parameters.Add(New SqlParameter("@FileName", "logo.png"))
                    cmd.Parameters.Add(New SqlParameter("@content", logo))
                    cmd.Parameters.Add(New SqlParameter("@MailId", mailId.Value))
                    cmd.Parameters.Add(New SqlParameter("@ContentType", "image/png"))
                    cmd.Parameters.Add(New SqlParameter("@ContentId", CidLogo))
                    cmd.ExecuteNonQuery()
                End Using
            End If
        End Using
        Inscrire(company, docId, "COURRIEL", email, userId, mailId)
        InscrireJeton(company, docId, jeton, email, mailId, userId)
        Repondre(context, js, 200, New With {.ok = True, .email = email, .paiement = "fournisseur", .copie = copie})
    End Sub

    ''' <summary>(T490) Inscrit l'envoi au fournisseur et son jeton de réponse (s1112InsertCourrielFournisseur).</summary>
    Private Shared Sub InscrireJeton(company As Guid, docId As Integer, jeton As Guid, destinataire As String, mailId As Integer?, userId As Integer)
        Using conn As New SqlConnection(ConnectionString)
            Using cmd As New SqlCommand("s1112InsertCourrielFournisseur", conn) With {.CommandType = CommandType.StoredProcedure}
                cmd.Parameters.Add(New SqlParameter("@CompanyGUID", company))
                cmd.Parameters.Add(New SqlParameter("@DocumentId", docId))
                cmd.Parameters.Add(New SqlParameter("@Jeton", jeton))
                cmd.Parameters.Add(New SqlParameter("@Destinataire", If(destinataire, CObj(DBNull.Value))))
                cmd.Parameters.Add(New SqlParameter("@MailId", If(mailId.HasValue, CObj(mailId.Value), DBNull.Value)))
                cmd.Parameters.Add(New SqlParameter("@UserId", userId))
                conn.Open()
                cmd.ExecuteNonQuery()
            End Using
        End Using
    End Sub

    ''' <summary>Jeton OAuth Square de la compagnie (jamais celui de secours de Web.config) ; "" si non connecté ou expiré.</summary>
    Private Shared Function JetonSquare(company As Guid) As String
        Try
            Using conn As New SqlConnection(ConnectionString)
                Using cmd As New SqlCommand("s0663GetCompanySquareAuth", conn) With {.CommandType = CommandType.StoredProcedure}
                    cmd.Parameters.Add(New SqlParameter("@CompanyGUID", company))
                    Dim dt As New DataTable()
                    Using da As New SqlDataAdapter(cmd) : da.Fill(dt) : End Using
                    If dt.Rows.Count = 0 OrElse IsDBNull(dt.Rows(0)("SquareAccessTokenEnc")) Then Return ""
                    Dim expire As Object = dt.Rows(0)("SquareTokenExpiresAt")
                    If Not IsDBNull(expire) AndAlso CDate(expire) <= DateTime.Now Then Return ""
                    Return If(clsCrypto.Decrypt(dt.Rows(0)("SquareAccessTokenEnc").ToString()), "")
                End Using
            End Using
        Catch
            Return ""
        End Try
    End Function

    Private Const MarqueLogo As String = "{{LOGO-COMPAGNIE}}"
    Private Const CidLogo As String = "logo-compagnie"

    ''' <summary>
    ''' Le logo de la compagnie (s0690) réduit pour un courriel : PNG d'au plus 320 × 120 px
    ''' (les logos enregistrés pèsent souvent près de 1 Mo). Nothing s'il n'y en a pas.
    ''' </summary>
    Private Shared Function LogoCourriel(company As Guid) As Byte()
        Try
            Dim brut As Byte() = Nothing
            Using conn As New SqlConnection(ConnectionString)
                Using cmd As New SqlCommand("s0690GetCompanyLogo", conn) With {.CommandType = CommandType.StoredProcedure}
                    cmd.Parameters.Add(New SqlParameter("@CompanyGUID", company))
                    conn.Open()
                    Using rd As SqlDataReader = cmd.ExecuteReader()
                        If rd.Read() AndAlso Not IsDBNull(rd("Logo")) Then brut = CType(rd("Logo"), Byte())
                    End Using
                End Using
            End Using
            If brut Is Nothing OrElse brut.Length = 0 Then Return Nothing
            Using ms As New MemoryStream(brut)
                Using img As System.Drawing.Image = System.Drawing.Image.FromStream(ms)
                    Dim ratio As Double = Math.Min(1.0, Math.Min(320.0 / img.Width, 120.0 / img.Height))
                    Dim w As Integer = Math.Max(1, CInt(Math.Round(img.Width * ratio)))
                    Dim h As Integer = Math.Max(1, CInt(Math.Round(img.Height * ratio)))
                    Using bmp As New System.Drawing.Bitmap(w, h)
                        Using g As System.Drawing.Graphics = System.Drawing.Graphics.FromImage(bmp)
                            g.InterpolationMode = System.Drawing.Drawing2D.InterpolationMode.HighQualityBicubic
                            g.SmoothingMode = System.Drawing.Drawing2D.SmoothingMode.HighQuality
                            g.PixelOffsetMode = System.Drawing.Drawing2D.PixelOffsetMode.HighQuality
                            g.Clear(System.Drawing.Color.White)
                            g.DrawImage(img, 0, 0, w, h)
                        End Using
                        Using sortie As New MemoryStream()
                            bmp.Save(sortie, System.Drawing.Imaging.ImageFormat.Png)
                            Return sortie.ToArray()
                        End Using
                    End Using
                End Using
            End Using
        Catch
            Return Nothing
        End Try
    End Function

    Private Shared Sub LigneResume(c As StringBuilder, libelle As String, valeurHtml As String, derniere As Boolean)
        Dim bord As String = If(derniere, "", "border-bottom:1px solid #E3E9F1;")
        c.Append("<tr><td style=""padding:7px 12px;color:#5B6B86;").Append(bord).Append(""">").Append(HttpUtility.HtmlEncode(libelle)).Append("</td>")
        c.Append("<td style=""padding:7px 12px;text-align:right;font-weight:700;").Append(bord).Append(""">").Append(valeurHtml).Append("</td></tr>")
    End Sub

    ''' <summary>La facture pour le courriel (PDF, nom du fichier, GUID) — s0696 ; le PDF est généré au besoin.</summary>
    Private Shared Function LireFacturePdf(docId As Integer) As DataRow
        Try
            Dim r As DataRow = LireS0696(docId)
            If r IsNot Nothing AndAlso IsDBNull(r("PdfData")) Then
                Dim gen As New clsGenerateInvoicePDF()
                gen.GenerateAndDownloadPdf(docId)
                r = LireS0696(docId)
            End If
            Return r
        Catch
            Return Nothing
        End Try
    End Function

    Private Shared Function LireS0696(docId As Integer) As DataRow
        Using conn As New SqlConnection(ConnectionString)
            Using cmd As New SqlCommand("s0696GetInvoiceForEmail", conn) With {.CommandType = CommandType.StoredProcedure}
                cmd.Parameters.Add(New SqlParameter("@InvoiceId", docId))
                Dim dt As New DataTable()
                Using da As New SqlDataAdapter(cmd) : da.Fill(dt) : End Using
                Return If(dt.Rows.Count > 0, dt.Rows(0), Nothing)
            End Using
        End Using
    End Function

    ''' <summary>Date de facturation (T060.DocumentDate) — s0038GetInvoiceById, bornée à la compagnie.</summary>
    Private Shared Function LireDateFacture(company As Guid, docId As Integer) As Object
        Try
            Using conn As New SqlConnection(ConnectionString)
                Using cmd As New SqlCommand("s0038GetInvoiceById", conn) With {.CommandType = CommandType.StoredProcedure}
                    cmd.Parameters.Add(New SqlParameter("@InvoiceId", docId))
                    cmd.Parameters.Add(New SqlParameter("@CompanyGUID", company))
                    Dim ds As New DataSet()
                    Using da As New SqlDataAdapter(cmd) : da.Fill(ds) : End Using
                    If ds.Tables.Count > 0 AndAlso ds.Tables(0).Rows.Count > 0 AndAlso ds.Tables(0).Columns.Contains("DocumentDate") Then
                        Dim v As Object = ds.Tables(0).Rows(0)("DocumentDate")
                        If Not IsDBNull(v) Then Return v
                    End If
                End Using
            End Using
        Catch
        End Try
        Return Nothing
    End Function

    ''' <summary>
    ''' Lien de paiement Square (page hébergée) sur le solde, si la compagnie a connecté SON compte
    ''' Square (jeton OAuth, jamais le jeton de secours de Web.config) ; la facture est estampillée
    ''' avec l'ordre Square (s0688) pour la réconciliation au retour du webhook. "" sinon.
    ''' </summary>
    Private Function LienSquare(company As Guid, docId As Integer, numero As String, compagnie As String,
                                acheteur As String, reste As Decimal, courrielUsager As String) As String
        Try
            If reste <= 0.005D Then Return ""
            Dim jeton As String = JetonSquare(company)
            If String.IsNullOrEmpty(jeton) Then Return ""

            Dim location As String = clsSquare.GetMainLocationId(jeton)
            Dim cents As Long = CLng(Math.Round(reste * 100D))
            Dim retour As String = clsSquare.PaymentRedirectUrl(_lang, reste, compagnie, company)
            Dim res As clsSquare.SquarePaymentLinkResult =
                clsSquare.CreatePaymentLink(jeton, location, cents, "Facture " & numero, "Facture client " & numero,
                                            compagnie, acheteur, courrielUsager, retour)
            If res Is Nothing OrElse String.IsNullOrEmpty(res.Url) Then Return ""

            If Not String.IsNullOrEmpty(res.OrderId) Then
                Using conn As New SqlConnection(ConnectionString)
                    Using cmd As New SqlCommand("s0688LinkDocumentToSquareOrder", conn) With {.CommandType = CommandType.StoredProcedure}
                        cmd.Parameters.Add(New SqlParameter("@CompanyGUID", company))
                        cmd.Parameters.Add(New SqlParameter("@DocumentId", docId))
                        cmd.Parameters.Add(New SqlParameter("@SquareOrderId", res.OrderId))
                        conn.Open()
                        cmd.ExecuteNonQuery()
                    End Using
                End Using
            End If
            Return res.Url
        Catch ex As Exception
            System.Diagnostics.Debug.WriteLine("RappelFacture LienSquare : " & ex.Message)
            Return ""
        End Try
    End Function

    ''' <summary>Lien de paiement par carte sur le compte Square de TEST de 60sec (aucun argent réel,
    ''' aucun rapprochement : la commande n'est pas liée à la facture). "" si indisponible.</summary>
    Private Function LienSquareTest(company As Guid, numero As String, compagnie As String,
                                    acheteur As String, reste As Decimal, courrielUsager As String) As String
        Try
            If reste <= 0.005D Then Return ""
            Dim cents As Long = CLng(Math.Round(reste * 100D))
            Dim retour As String = clsSquare.PaymentRedirectUrl(_lang, reste, compagnie, company)
            Dim res As clsSquare.SquarePaymentLinkResult =
                clsSquare.CreateTestPaymentLink(cents, "Facture " & numero, "Facture client " & numero & " (test)",
                                                compagnie, acheteur, courrielUsager, retour)
            If res Is Nothing OrElse String.IsNullOrEmpty(res.Url) Then Return ""
            Return res.Url
        Catch ex As Exception
            System.Diagnostics.Debug.WriteLine("RappelFacture LienSquareTest : " & ex.Message)
            Return ""
        End Try
    End Function

    ''' <summary>Courriel à afficher pour le virement Interac (s1110 : adresse d'envoi de la compagnie).</summary>
    Private Shared Function LireCourrielInterac(company As Guid) As String
        Try
            Using conn As New SqlConnection(ConnectionString)
                Using cmd As New SqlCommand("s1110GetCourrielInterac", conn) With {.CommandType = CommandType.StoredProcedure}
                    cmd.Parameters.Add(New SqlParameter("@CompanyGUID", company))
                    conn.Open()
                    Dim o As Object = cmd.ExecuteScalar()
                    Return If(o Is Nothing OrElse IsDBNull(o), "", o.ToString())
                End Using
            End Using
        Catch
            Return ""
        End Try
    End Function

    ''' <summary>Courriel de l'usager connecté (session, sinon relu par s0314GetUserByUserId).</summary>
    Private Shared Function CourrielSession(context As HttpContext, userId As Integer) As String
        Dim email As String = Convert.ToString(context.Session("UserEmail"))
        If email <> "" Then Return email
        Try
            Using conn As New SqlConnection(ConnectionString)
                Using cmd As New SqlCommand("s0314GetUserByUserId", conn) With {.CommandType = CommandType.StoredProcedure}
                    cmd.Parameters.AddWithValue("@Id", userId)
                    conn.Open()
                    Using rd As SqlDataReader = cmd.ExecuteReader()
                        If rd.Read() Then email = Convert.ToString(rd("Email"))
                    End Using
                End Using
            End Using
        Catch
        End Try
        Return If(email, "")
    End Function

    ''' <summary>Vrai si l'usager a accès à la compagnie (membre, ou dossier de son cabinet) — s0211.</summary>
    Private Shared Function AccesDossier(email As String, company As Guid) As Boolean
        Try
            Using conn As New SqlConnection(ConnectionString)
                Using cmd As New SqlCommand("s0211ValidateCompanyAccess", conn) With {.CommandType = CommandType.StoredProcedure}
                    cmd.Parameters.AddWithValue("@UserId", email)
                    cmd.Parameters.AddWithValue("@CompanyGUID", company)
                    Dim o As New SqlParameter("@HasAccess", SqlDbType.Bit) With {.Direction = ParameterDirection.Output}
                    cmd.Parameters.Add(o)
                    conn.Open()
                    cmd.ExecuteNonQuery()
                    Return o.Value IsNot Nothing AndAlso Not IsDBNull(o.Value) AndAlso CBool(o.Value)
                End Using
            End Using
        Catch
            Return False
        End Try
    End Function

    ' ---------------------------------------------------------------------
    ' Base de données
    ' ---------------------------------------------------------------------

    Private Shared ReadOnly Property ConnectionString As String
        Get
            Return ConfigurationManager.AppSettings("ConnectionString")
        End Get
    End Property

    Private Shared Function LireFacture(company As Guid, docId As Integer) As DataRow
        Using conn As New SqlConnection(ConnectionString)
            Using cmd As New SqlCommand("s0976GetFactureRappel", conn) With {.CommandType = CommandType.StoredProcedure}
                cmd.Parameters.Add(New SqlParameter("@CompanyGUID", company))
                cmd.Parameters.Add(New SqlParameter("@DocumentId", docId))
                Dim dt As New DataTable()
                Using da As New SqlDataAdapter(cmd) : da.Fill(dt) : End Using
                Return If(dt.Rows.Count > 0, dt.Rows(0), Nothing)
            End Using
        End Using
    End Function

    ''' <summary>(T488) Relances de la facture, la plus récente d'abord (s1111ListRelancesFacture).</summary>
    Private Shared Function LireRelances(company As Guid, docId As Integer) As DataTable
        Dim dt As New DataTable()
        Using conn As New SqlConnection(ConnectionString)
            Using cmd As New SqlCommand("s1111ListRelancesFacture", conn) With {.CommandType = CommandType.StoredProcedure}
                cmd.Parameters.Add(New SqlParameter("@CompanyGUID", company))
                cmd.Parameters.Add(New SqlParameter("@DocumentId", docId))
                Using da As New SqlDataAdapter(cmd) : da.Fill(dt) : End Using
            End Using
        End Using
        Return dt
    End Function

    Private Function DateHeure(d As DateTime) As String
        Dim ci As New System.Globalization.CultureInfo(If(_lang = "en", "en-CA", If(_lang = "es", "es-ES", "fr-CA")))
        Return d.ToString(If(_lang = "en", "MMMM d, yyyy 'at' h:mm tt", "d MMMM yyyy 'à' HH'h'mm").Replace("'à'", If(_lang = "es", "'a las'", "'à'")), ci)
    End Function

    Private Shared Sub Inscrire(company As Guid, docId As Integer, canal As String, destinataire As String, userId As Integer, mailId As Integer?)
        Using conn As New SqlConnection(ConnectionString)
            Using cmd As New SqlCommand("s0975InsertRappelFacture", conn) With {.CommandType = CommandType.StoredProcedure}
                cmd.Parameters.Add(New SqlParameter("@CompanyGUID", company))
                cmd.Parameters.Add(New SqlParameter("@DocumentId", docId))
                cmd.Parameters.Add(New SqlParameter("@Canal", canal))
                cmd.Parameters.Add(New SqlParameter("@Destinataire", If(destinataire, CObj(DBNull.Value))))
                cmd.Parameters.Add(New SqlParameter("@UserId", userId))
                cmd.Parameters.Add(New SqlParameter("@MailId", If(mailId.HasValue, CObj(mailId.Value), DBNull.Value)))
                conn.Open()
                cmd.ExecuteNonQuery()
            End Using
        End Using
    End Sub

    ''' <summary>Réinscrit tout de suite les activités de la compagnie (s0973).</summary>
    Private Shared Sub Synchroniser(company As Guid)
        Using conn As New SqlConnection(ConnectionString)
            Using cmd As New SqlCommand("s0973SyncActivitesAFaire", conn) With {.CommandType = CommandType.StoredProcedure, .CommandTimeout = 120}
                cmd.Parameters.Add(New SqlParameter("@CompanyGUID", company))
                conn.Open()
                cmd.ExecuteNonQuery()
            End Using
        End Using
    End Sub

    ' ---------------------------------------------------------------------
    ' Petits outils
    ' ---------------------------------------------------------------------

    Private Sub Repondre(context As HttpContext, js As JavaScriptSerializer, statut As Integer, o As Object)
        context.Response.StatusCode = statut
        context.Response.Write(js.Serialize(o))
    End Sub

    Private Function T(fr As String, en As String, es As String) As String
        Select Case _lang
            Case "en" : Return en
            Case "es" : Return es
            Case Else : Return fr
        End Select
    End Function

    Private Function Cult() As CultureInfo
        Select Case _lang
            Case "en" : Return New CultureInfo("en-CA")
            Case "es" : Return New CultureInfo("es-ES")
            Case Else : Return New CultureInfo("fr-CA")
        End Select
    End Function

    Private Function Montant(v As Decimal) As String
        If _lang = "en" Then Return v.ToString("C2", New CultureInfo("en-CA"))
        Return v.ToString("N2", Cult()) & " $"
    End Function

    Private Function DateLongue(v As Object) As String
        If v Is Nothing OrElse IsDBNull(v) Then Return ""
        Dim d As Date = Convert.ToDateTime(v)
        If _lang = "en" Then Return d.ToString("MMMM d, yyyy", Cult())
        Return d.ToString("d MMMM yyyy", Cult())
    End Function

    ''' <summary>« #1040 » pour un numéro, le numéro tel quel sinon.</summary>
    Private Shared Function LireNumero(f As DataRow) As String
        Dim n As String = Txt(f("DocumentNumber"))
        If n = "" Then Return "#" & Txt(f("Id"))
        Return If(Char.IsDigit(n(0)), "#" & n, n)
    End Function

    ''' <summary>Garde les chiffres (et un + initial) ; 10 chiffres nord-américains → +1.</summary>
    Private Shared Function NormaliserTel(s As String) As String
        If String.IsNullOrWhiteSpace(s) Then Return ""
        Dim plus As Boolean = s.Trim().StartsWith("+")
        Dim chiffres As New StringBuilder()
        For Each c As Char In s
            If Char.IsDigit(c) Then chiffres.Append(c)
        Next
        Dim n As String = chiffres.ToString()
        If n.Length < 7 Then Return ""
        If plus Then Return "+" & n
        If n.Length = 10 Then Return "+1" & n
        If n.Length = 11 AndAlso n.StartsWith("1") Then Return "+" & n
        Return n
    End Function

    Private Shared Function Txt(o As Object) As String
        If o Is Nothing OrElse IsDBNull(o) Then Return ""
        Return Convert.ToString(o).Trim()
    End Function

    Private Shared Function Dec(o As Object) As Decimal
        If o Is Nothing OrElse IsDBNull(o) Then Return 0D
        Return Convert.ToDecimal(o)
    End Function

End Class
