Imports System.Data
Imports System.Data.SqlClient

''' <summary>
''' (T514) Transmission d'une remise au gouvernement — SIMULATION.
''' En attendant les autorisations de Revenu Québec et de l'ARC, la déclaration de taxes
''' (wbfRapportTaxe) ou la remise DAS (wbfRemisesDAS) « part » par courriel au lieu de l'API :
''' paramètres globaux TRANSMISSION_COURRIEL_TAXE / TRANSMISSION_COURRIEL_DAS. Comme l'API le
''' fera, chaque transmission reçoit un numéro de confirmation et un code de paiement
''' (s1137, préfixés SIM-). Le courriel porte en pièce jointe le corps JSON qui serait envoyé.
''' Le jour où l'API sera autorisée, seul Transmettre change : l'appel remplace le courriel.
''' </summary>
Public Class clsTransmissionGouv

    ''' <summary>
    ''' Onglet « Comment payer » des Remises DAS et de la page CNESST : les façons de payer l'organisme
    ''' (ARC_DAS = retenues sur la paie fédérales, RQ_DAS = retenues et cotisations de Revenu Québec,
    ''' CNESST = solde de l'avis de cotisation), puis le délai à prévoir. HTML prêt à afficher.
    ''' </summary>
    ''' <summary>
    ''' Pages Remises DAS et CNESST (?popup=1) et liste du Rapport de taxes (?fenetre=1) ouvertes dans une
    ''' fenêtre depuis le relevé bancaire :
    ''' le cadre de l'ERP est masqué, les liens internes restent dans la fenêtre (popup=1) ou ouvrent
    ''' la page entière (_top), et après une action réussie la page derrière se relit (rafraichirParent).
    ''' </summary>
    Public Shared Function HtmlFenetre(rafraichirParent As Boolean) As String
        Dim sb As New System.Text.StringBuilder()
        sb.Append("<style>")
        sb.Append(".mc-sidebar, .mc-app > *:not(.mc-shell), .ia-flottant, .cp-flottant { display: none !important }")
        sb.Append(".mc-shell, .mc-maincol { padding: 0 !important; margin: 0 !important; display: block !important }")
        sb.Append(".mc-mainwrap { margin: 0 !important; padding: 0 !important; border: 0 !important; box-shadow: none !important; border-radius: 0 !important }")
        sb.Append(".rg-page, .tax-page { max-width: none; padding: 10px 16px 16px }")
        sb.Append("</style><script>")
        sb.Append("document.addEventListener('DOMContentLoaded', function () {")
        sb.Append(" document.querySelectorAll('a[href]').forEach(function (a) {")
        sb.Append("  var h = a.getAttribute('href') || '';")
        sb.Append("  if (a.target || /^(#|javascript:|mailto:|https?:)/i.test(h)) { return; }")
        sb.Append("  if (/^\/?(wbfRemisesDAS|wbfCNESST)(\.aspx)?([?#]|$)/i.test(h)) { a.href = h + (h.indexOf('?') < 0 ? '?' : '&') + 'popup=1'; }")
        sb.Append("  else { a.target = '_top'; }")
        sb.Append(" });")
        sb.Append("});")
        If rafraichirParent Then
            sb.Append("try { var p = window.parent; if (p && p !== window && typeof p.rafraichirParent === 'function') { p.rafraichirParent(); } } catch (e) { }")
        End If
        sb.Append("</script>")
        Return sb.ToString()
    End Function

    ''' <summary>Ajoute « popup=1 » à une adresse de retour quand la page est dans une fenêtre.</summary>
    Public Shared Function AvecFenetre(url As String, enFenetre As Boolean) As String
        If Not enFenetre Then Return url
        Return url & If(url.Contains("?"), "&", "?") & "popup=1"
    End Function

    Public Shared Function FaconsDePayer(organisme As String, lang As String, url As String, lienTexte As String) As String
        Dim T = Function(fr As String, en As String, es As String) If(lang = "en", en, If(lang = "es", es, fr))
        Dim H = Function(s As String) HttpUtility.HtmlEncode(s)
        Dim lien As String = If(String.IsNullOrEmpty(url), "", " <a href=""" & H(url) & """ target=""_blank"" rel=""noopener"">" & H(lienTexte) & " ↗</a>")
        Dim sb As New StringBuilder("<h4 class=""cp-titre"">" & H(T("Les façons de payer", "Ways to pay", "Formas de pagar")) & "</h4>")
        Dim n As Integer = 0
        Dim Facon = Sub(titre As String, texte As String, extra As String)
                        n += 1
                        sb.Append("<div class=""cp-facon""><span class=""cp-no"">").Append(n).Append("</span><div><b>").Append(H(titre)).Append("</b><p>").Append(H(texte)).Append(extra).Append("</p></div></div>")
                    End Sub
        Dim banque As String = T("Par votre banque en ligne", "Through your online banking", "Por su banca en línea")
        Dim comptoir As String = T("Au comptoir de votre institution financière", "At your financial institution’s counter", "En la ventanilla de su institución financiera")
        Dim cheque As String = T("Par chèque", "By cheque", "Con cheque")
        Select Case organisme
            Case "ARC_DAS"
                Facon(banque, T("Ajoutez le fournisseur « ARC – retenues sur la paie » (le nom exact varie selon la banque). Comme numéro de compte, entrez votre numéro d’entreprise (compte de retenues RP), puis payez le total. Le plus simple et le plus courant.",
                                "Add the payee ""CRA – payroll deductions"" (the exact name varies by bank). As the account number, enter your business number (RP payroll account), then pay the total. The simplest and most common way.",
                                "Agregue el beneficiario «ARC – retenciones de nómina» (el nombre exacto varía según el banco). Como número de cuenta, ingrese su número de empresa (cuenta de retenciones RP) y pague el total. La forma más simple y común."), "")
                Facon(T("Dans Mon dossier d’entreprise de l’ARC", "In CRA My Business Account", "En Mon dossier d’entreprise de la ARC"),
                      T("Payez avec Mon paiement (Interac en ligne ou carte de débit) ou autorisez un débit préautorisé.", "Pay with My Payment (Interac Online or debit card) or set up a pre-authorized debit.", "Pague con Mon paiement (Interac en línea o tarjeta de débito) o autorice un débito preautorizado."), lien)
                Facon(comptoir, T("Avec le bordereau de versement des retenues (PD7A).", "With the payroll remittance voucher (PD7A).", "Con el comprobante de pago de las retenciones (PD7A)."), "")
                Facon(cheque, T("À l’ordre du Receveur général du Canada, envoyé avec le bordereau de versement. Prévoyez le délai de la poste.", "Payable to the Receiver General for Canada, mailed with the remittance voucher. Allow for mail delays.", "A la orden del Receveur général du Canada, enviado con el comprobante. Prevea el plazo del correo."), "")
            Case "RQ_DAS"
                Facon(banque, T("Ajoutez le fournisseur « Revenu Québec – retenues à la source et cotisations de l’employeur » (le nom exact varie selon la banque). Comme numéro de compte, entrez votre numéro d’identification (dossier RS), puis payez le total. Le plus simple et le plus courant.",
                                "Add the payee ""Revenu Québec – source deductions and employer contributions"" (the exact name varies by bank). As the account number, enter your identification number (RS file), then pay the total. The simplest and most common way.",
                                "Agregue el beneficiario «Revenu Québec – retenciones en la fuente y cotizaciones del empleador» (el nombre exacto varía según el banco). Como número de cuenta, ingrese su número de identificación (expediente RS) y pague el total. La forma más simple y común."), "")
                Facon(T("Dans Mon dossier pour les entreprises", "In My Account for businesses", "En Mon dossier para empresas"),
                      T("Payez en ligne ou autorisez un prélèvement sur votre compte bancaire à la date de votre choix.", "Pay online or authorize a pre-authorized debit from your bank account on the date you choose.", "Pague en línea o autorice un débito preautorizado de su cuenta bancaria en la fecha que elija."), lien)
                Facon(comptoir, T("Avec le bordereau de paiement des retenues à la source et des cotisations de l’employeur.", "With the source deductions and employer contributions remittance slip.", "Con el comprobante de pago de las retenciones en la fuente y cotizaciones del empleador."), "")
                Facon(cheque, T("À l’ordre du ministre du Revenu du Québec, envoyé avec le bordereau de paiement. Prévoyez le délai de la poste.", "Payable to the Ministre du Revenu du Québec, mailed with the remittance slip. Allow for mail delays.", "A la orden del Ministre du Revenu du Québec, enviado con el comprobante. Prevea el plazo del correo."), "")
            Case Else ' CNESST
                Facon(T("Versements périodiques : avec vos retenues à la source", "Periodic payments: with your source deductions", "Pagos periódicos: con sus retenciones en la fuente"),
                      T("Pendant l’année, la cotisation se paie à Revenu Québec, en même temps que les retenues à la source (page Remises DAS).", "During the year, the premium is paid to Revenu Québec, together with source deductions (Payroll remittances page).", "Durante el año, la cotización se paga a Revenu Québec, junto con las retenciones en la fuente (página Remesas DAS)."),
                      " <a href=""wbfRemisesDAS.aspx"">" & H(T("Remises DAS", "Payroll remittances", "Remesas DAS")) & "</a>")
                Facon(banque, T("Pour le solde de l’avis de cotisation : ajoutez le fournisseur « CNESST » et, comme numéro de compte, votre numéro de dossier CNESST (sur l’avis de cotisation).", "For the balance of the assessment notice: add the payee ""CNESST"" and, as the account number, your CNESST file number (on the assessment notice).", "Para el saldo del aviso de cotización: agregue el beneficiario «CNESST» y, como número de cuenta, su número de expediente CNESST (en el aviso de cotización)."), "")
                Facon(T("Dans Mon espace CNESST", "In Mon espace CNESST", "En Mon espace CNESST"),
                      T("Consultez votre avis de cotisation et payez le solde en ligne.", "View your assessment notice and pay the balance online.", "Consulte su aviso de cotización y pague el saldo en línea."), lien)
                Facon(cheque, T("À l’ordre de la CNESST, avec le coupon de l’avis de cotisation. Prévoyez le délai de la poste.", "Payable to the CNESST, with the assessment notice stub. Allow for mail delays.", "A la orden de la CNESST, con el talón del aviso de cotización. Prevea el plazo del correo."), "")
        End Select
        If organisme <> "CNESST" Then
            Facon(T("Par carte de crédit", "By credit card", "Con tarjeta de crédito"), T("Possible seulement par un service tiers accepté par le gouvernement (ex. PaySimply, Plastiq). Des frais d’environ 2,5 % s’ajoutent au montant, et le paiement n’est pas immédiat : il prend quelques jours ouvrables à parvenir au gouvernement, payez donc avant l’échéance.", "Only through a third-party service accepted by the government (e.g. PaySimply, Plastiq). Fees of about 2.5% are added to the amount, and the payment is not immediate: it takes a few business days to reach the government, so pay before the due date.", "Solo mediante un servicio de terceros aceptado por el gobierno (p. ej. PaySimply, Plastiq). Se añaden cargos de aproximadamente 2,5 % al monto, y el pago no es inmediato: tarda algunos días hábiles en llegar al gobierno, así que pague antes del vencimiento."), "")
        End If
        sb.Append("<p class=""rg-aide cp-delai"">").Append(H(T("Payez quelques jours avant l’échéance : un paiement par la banque peut prendre de 1 à 3 jours ouvrables. Un paiement en retard entraîne des intérêts et des pénalités.",
            "Pay a few days before the due date: a bank payment can take 1 to 3 business days. A late payment brings interest and penalties.",
            "Pague unos días antes del vencimiento: un pago bancario puede tardar de 1 a 3 días hábiles. Un pago atrasado genera intereses y multas."))).Append("</p>")
        Return sb.ToString()
    End Function

    Public Const TypeTaxe As String = "TAXE"
    Public Const TypeDas As String = "DAS"
    ''' <summary>(T519) La Déclaration des salaires CNESST (clé DSA:{année}).</summary>
    Public Const TypeCnesst As String = "CNESST"

    ''' <summary>L'adresse de la simulation (paramètre global), sinon celle par défaut.</summary>
    Public Shared Function Adresse(cs As String, type As String) As String
        Dim cle As String = If(type = TypeDas, "TRANSMISSION_COURRIEL_DAS", If(type = TypeCnesst, "TRANSMISSION_COURRIEL_CNESST", "TRANSMISSION_COURRIEL_TAXE"))
        Dim defaut As String = If(type = TypeTaxe, "taxe@60sec.ca", "das@60sec.ca")
        Try
            Using cn As New SqlConnection(cs)
                Using cmd As New SqlCommand("dbo.s0000GetParameter", cn) With {.CommandType = CommandType.StoredProcedure}
                    cmd.Parameters.AddWithValue("@Parameter", cle)
                    cn.Open()
                    Using rd = cmd.ExecuteReader()
                        If rd.Read() Then
                            Dim v As String = Convert.ToString(rd("Value")).Trim()
                            If v.Contains("@") Then Return v
                        End If
                    End Using
                End Using
            End Using
        Catch
        End Try
        Return defaut
    End Function

    ''' <summary>Les transmissions actives d'une compagnie pour un type (s1138), la plus récente d'abord.</summary>
    Public Shared Function Lister(cs As String, company As Object, type As String, Optional cle As String = Nothing) As DataTable
        Dim t As New DataTable()
        Try
            Using cn As New SqlConnection(cs)
                Using cmd As New SqlCommand("dbo.s1138ListTransmissionsGouv", cn) With {.CommandType = CommandType.StoredProcedure}
                    cmd.Parameters.AddWithValue("@CompanyGUID", company)
                    cmd.Parameters.AddWithValue("@Type", type)
                    cmd.Parameters.AddWithValue("@Cle", If(cle Is Nothing, CObj(DBNull.Value), cle))
                    Using da As New SqlDataAdapter(cmd)
                        da.Fill(t)
                    End Using
                End Using
            End Using
        Catch
        End Try
        Return t
    End Function

    ''' <summary>
    ''' Transmet (simulation) : enregistre la transmission (s1137 : numéro de confirmation et code
    ''' de paiement), puis envoie le courriel à l'adresse de la simulation avec le corps JSON en
    ''' pièce jointe. Déjà transmise : rend la transmission existante sans renvoyer de courriel
    ''' (colonne Existait = 1).
    ''' </summary>
    Public Shared Function Transmettre(cs As String, csMail As String, company As Object, type As String, organisme As String,
                                       cle As String, debut As Date?, fin As Date?, montant As Decimal,
                                       contenuJson As String, sujet As String, html As String, texte As String,
                                       userId As Integer, utilisateur As String) As DataRow
        Dim dest As String = Adresse(cs, type)
        Dim t As New DataTable()
        Using cn As New SqlConnection(cs)
            Using cmd As New SqlCommand("dbo.s1137TransmettreGouv", cn) With {.CommandType = CommandType.StoredProcedure}
                cmd.Parameters.AddWithValue("@CompanyGUID", company)
                cmd.Parameters.AddWithValue("@Type", type)
                cmd.Parameters.AddWithValue("@Organisme", organisme)
                cmd.Parameters.AddWithValue("@Cle", cle)
                cmd.Parameters.AddWithValue("@Debut", If(debut.HasValue, CObj(debut.Value), DBNull.Value))
                cmd.Parameters.AddWithValue("@Fin", If(fin.HasValue, CObj(fin.Value), DBNull.Value))
                cmd.Parameters.AddWithValue("@Montant", montant)
                cmd.Parameters.AddWithValue("@Destinataire", dest)
                cmd.Parameters.AddWithValue("@Contenu", If(contenuJson, ""))
                cmd.Parameters.AddWithValue("@UserId", userId)
                cmd.Parameters.AddWithValue("@Utilisateur", If(String.IsNullOrEmpty(utilisateur), CObj(DBNull.Value), utilisateur))
                Using da As New SqlDataAdapter(cmd)
                    da.Fill(t)
                End Using
            End Using
        End Using
        If t.Rows.Count = 0 Then Return Nothing
        Dim r As DataRow = t.Rows(0)
        If Convert.ToBoolean(r("Existait")) Then Return r

        ' Le numéro et le code, dans le courriel comme dans la réponse de l'API
        Dim conf As String = Convert.ToString(r("NumeroConfirmation")), code As String = Convert.ToString(r("CodePaiement"))
        html = html.Replace("{CONFIRMATION}", HttpUtility.HtmlEncode(conf)).Replace("{CODE_PAIEMENT}", HttpUtility.HtmlEncode(code))
        texte = texte.Replace("{CONFIRMATION}", conf).Replace("{CODE_PAIEMENT}", code)
        Dim json As String = If(contenuJson, "").Replace("{CONFIRMATION}", conf).Replace("{CODE_PAIEMENT}", code)
        ' L'envoi (MailService) brise tout caractère non ASCII écrit tel quel dans le HTML
        ' (« Num??ro », « ??? » pour — et ’) : en entités numériques, il passe intact.
        html = EntitesHtml(html)
        texte = Ascii(texte)
        sujet = Ascii(sujet)
        Try
            Dim mailId As Integer? = Nothing
            Using conn As New SqlConnection(csMail)
                conn.Open()
                Using cmd As New SqlCommand("s0610InsertOutboundMail", conn) With {.CommandType = CommandType.StoredProcedure}
                    cmd.Parameters.AddWithValue("@To", dest)
                    cmd.Parameters.AddWithValue("@Subject", sujet.Replace("{CONFIRMATION}", conf))
                    cmd.Parameters.AddWithValue("@HTMLBody", html)
                    cmd.Parameters.AddWithValue("@TextBody", texte)
                    Dim v As Object = cmd.ExecuteScalar()
                    If v IsNot Nothing AndAlso Not IsDBNull(v) Then mailId = Convert.ToInt32(v)
                End Using
                If mailId.HasValue AndAlso json <> "" Then
                    Using cmd As New SqlCommand("s1579InsertAttachemnt_A", conn) With {.CommandType = CommandType.StoredProcedure}
                        cmd.Parameters.AddWithValue("@FileName", "transmission-" & conf & ".json")
                        cmd.Parameters.AddWithValue("@content", Text.Encoding.UTF8.GetBytes(json))
                        cmd.Parameters.AddWithValue("@MailId", mailId.Value)
                        cmd.Parameters.AddWithValue("@ContentType", "application/json")
                        cmd.Parameters.AddWithValue("@ContentId", "")
                        cmd.ExecuteNonQuery()
                    End Using
                End If
            End Using
            If mailId.HasValue Then
                Using cn As New SqlConnection(cs)
                    Using cmd As New SqlCommand("dbo.s1139LierCourrielTransmission", cn) With {.CommandType = CommandType.StoredProcedure}
                        cmd.Parameters.AddWithValue("@CompanyGUID", company)
                        cmd.Parameters.AddWithValue("@Id", Convert.ToInt32(r("Id")))
                        cmd.Parameters.AddWithValue("@MailId", mailId.Value)
                        cn.Open()
                        cmd.ExecuteNonQuery()
                    End Using
                End Using
            End If
        Catch
            ' Le courriel ne doit pas défaire la transmission : elle reste au journal (MailId vide).
        End Try
        Return r
    End Function

    ''' <summary>(T518) Annule (Statut ANNULEE) la transmission active d'une clé : elle pourra être transmise de nouveau.</summary>
    Public Shared Sub Annuler(cs As String, company As Object, type As String, cle As String, userId As Integer)
        Using cn As New SqlConnection(cs)
            Using cmd As New SqlCommand("dbo.s1142AnnulerTransmissionGouv", cn) With {.CommandType = CommandType.StoredProcedure}
                cmd.Parameters.AddWithValue("@CompanyGUID", company)
                cmd.Parameters.AddWithValue("@Type", type)
                cmd.Parameters.AddWithValue("@Cle", cle)
                cmd.Parameters.AddWithValue("@UserId", userId)
                cn.Open()
                cmd.ExecuteNonQuery()
            End Using
        End Using
    End Sub

    ''' <summary>Chaque caractère non ASCII du HTML en entité numérique (&amp;#233; pour é, &amp;#8212; pour —).</summary>
    Public Shared Function EntitesHtml(s As String) As String
        If String.IsNullOrEmpty(s) Then Return s
        Dim sb As New Text.StringBuilder(s.Length + 64)
        Dim i As Integer = 0
        While i < s.Length
            Dim c As Char = s(i)
            If AscW(c) < 128 AndAlso AscW(c) >= 0 Then
                sb.Append(c)
            ElseIf Char.IsHighSurrogate(c) AndAlso i + 1 < s.Length AndAlso Char.IsLowSurrogate(s(i + 1)) Then
                sb.Append("&#").Append(Char.ConvertToUtf32(c, s(i + 1))).Append(";"c)
                i += 1
            Else
                sb.Append("&#").Append(CInt(AscW(c) And &HFFFF)).Append(";"c)
            End If
            i += 1
        End While
        Return sb.ToString()
    End Function

    ''' <summary>Pour l'objet et la version texte : la ponctuation typographique en équivalent simple (— → -, ’ → ').</summary>
    Public Shared Function Ascii(s As String) As String
        If String.IsNullOrEmpty(s) Then Return s
        Return s.Replace(ChrW(8212), "-").Replace(ChrW(8211), "-").Replace(ChrW(8217), "'").Replace(ChrW(8216), "'").
                 Replace(ChrW(8220), """").Replace(ChrW(8221), """").Replace(ChrW(8594), "->").Replace(ChrW(160), " ").Replace(ChrW(8239), " ")
    End Function

    ''' <summary>Le gabarit HTML commun du courriel : bandeau SIMULATION, en-tête, tableau, numéros.</summary>
    Public Shared Function GabaritHtml(titre As String, entete As List(Of KeyValuePair(Of String, String)),
                                       lignes As List(Of String()), pied As String) As String
        Dim H = Function(s As String) HttpUtility.HtmlEncode(If(s, ""))
        Dim sb As New Text.StringBuilder()
        sb.Append("<div style=""font-family:Segoe UI,Arial,sans-serif;font-size:14px;color:#0E1F3D;max-width:720px"">")
        sb.Append("<div style=""background:#FBF1DC;color:#7A5200;border-radius:10px;padding:10px 14px;font-weight:700;margin-bottom:14px"">")
        sb.Append("SIMULATION — transmission fictive en attendant l’autorisation du gouvernement. Rien n’a été transmis à Revenu Québec ni à l’ARC.</div>")
        sb.Append("<h2 style=""margin:0 0 10px;font-size:19px"">").Append(H(titre)).Append("</h2>")
        sb.Append("<table style=""border-collapse:collapse;margin-bottom:14px"">")
        For Each kv In entete
            sb.Append("<tr><td style=""padding:3px 14px 3px 0;color:#44536E"">").Append(H(kv.Key)).Append("</td><td style=""padding:3px 0;font-weight:700"">").Append(H(kv.Value)).Append("</td></tr>")
        Next
        sb.Append("<tr><td style=""padding:3px 14px 3px 0;color:#44536E"">Numéro de confirmation</td><td style=""padding:3px 0;font-weight:700"">{CONFIRMATION}</td></tr>")
        sb.Append("<tr><td style=""padding:3px 14px 3px 0;color:#44536E"">Code de paiement</td><td style=""padding:3px 0;font-weight:700"">{CODE_PAIEMENT}</td></tr>")
        sb.Append("</table>")
        sb.Append("<table style=""border-collapse:collapse;width:100%"">")
        For Each l In lignes
            Dim fort As Boolean = l.Length > 3 AndAlso l(3) = "1"
            sb.Append("<tr><td style=""padding:6px 8px;border-bottom:1px solid #E3E9F1;width:60px;font-weight:700;color:#1B4F9C"">").Append(H(l(0))).
               Append("</td><td style=""padding:6px 8px;border-bottom:1px solid #E3E9F1").Append(If(fort, ";font-weight:800", "")).Append(""">").Append(H(l(1))).
               Append("</td><td style=""padding:6px 8px;border-bottom:1px solid #E3E9F1;text-align:right;white-space:nowrap").Append(If(fort, ";font-weight:800", "")).Append(""">").Append(H(l(2))).Append("</td></tr>")
        Next
        sb.Append("</table>")
        If Not String.IsNullOrEmpty(pied) Then sb.Append("<p style=""margin-top:14px;font-size:12.5px;color:#5B6B86"">").Append(H(pied)).Append("</p>")
        sb.Append("</div>")
        Return sb.ToString()
    End Function

    ''' <summary>La version texte du même courriel.</summary>
    Public Shared Function GabaritTexte(titre As String, entete As List(Of KeyValuePair(Of String, String)), lignes As List(Of String())) As String
        Dim sb As New Text.StringBuilder()
        sb.AppendLine("SIMULATION — transmission fictive. Rien n'a été transmis à Revenu Québec ni à l'ARC.").AppendLine()
        sb.AppendLine(titre)
        For Each kv In entete : sb.AppendLine(kv.Key & " : " & kv.Value) : Next
        sb.AppendLine("Numéro de confirmation : {CONFIRMATION}")
        sb.AppendLine("Code de paiement : {CODE_PAIEMENT}").AppendLine()
        For Each l In lignes : sb.AppendLine((l(0) & " " & l(1)).Trim() & " : " & l(2)) : Next
        Return sb.ToString()
    End Function
End Class
