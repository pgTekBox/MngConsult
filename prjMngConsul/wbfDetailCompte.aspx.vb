Imports System.Globalization
Imports System.Text

''' <summary>
''' T457 : comment un montant de l'état des résultats est construit — les lignes
''' d'écriture validées du compte pour la période (s1090), leurs débits et crédits,
''' et le calcul du solde selon le sens du compte.
''' Paramètres : c = Id du compte, du / au = dates (aaaa-mm-jj), t = titre de la colonne.
''' o=1 (bilan, T458) : le solde est cumulatif ; on ajoute le solde reporté (lignes
''' datées avant « du », s1091) aux lignes de la période.
''' </summary>
Public Class wbfDetailCompte
    Inherits clsData

    Private Shared ReadOnly CultureDates As CultureInfo = CultureInfo.GetCultureInfo("fr-CA")

    Protected Sub Page_Load(ByVal sender As Object, ByVal e As System.EventArgs) Handles Me.Load
        If Not isAuthenticated Then
            litDetail.Text = "<div class=""vide"">Session expirée : reconnectez-vous.</div>"
            Return
        End If

        Dim compteId As Integer
        Dim du As Date, au As Date
        If Not Integer.TryParse(Request.QueryString("c"), compteId) OrElse
           Not Date.TryParseExact(Request.QueryString("du"), "yyyy-MM-dd", CultureInfo.InvariantCulture, DateTimeStyles.None, du) OrElse
           Not Date.TryParseExact(Request.QueryString("au"), "yyyy-MM-dd", CultureInfo.InvariantCulture, DateTimeStyles.None, au) Then
            litDetail.Text = "<div class=""vide"">Paramètres invalides.</div>"
            Return
        End If

        Dim p As New Collection
        p.Add(New SqlClient.SqlParameter("@CompanyGUID", Company))
        p.Add(New SqlClient.SqlParameter("@PlanComptableId", compteId))
        p.Add(New SqlClient.SqlParameter("@DateDebut", du))
        p.Add(New SqlClient.SqlParameter("@DateFin", au))
        Dim ds As DataSet = ExecuteSQLds("s1090GetDetailCompte", p)
        If ds Is Nothing OrElse ds.Tables.Count < 2 OrElse ds.Tables(0).Rows.Count = 0 Then
            litDetail.Text = "<div class=""vide"">Compte introuvable.</div>"
            Return
        End If

        Dim c As DataRow = ds.Tables(0).Rows(0)
        Dim sensCredit As Boolean = Convert.ToString(c("Sens")) = "C"
        Dim titre As String = Request.QueryString("t")
        Dim cumul As Boolean = Request.QueryString("o") = "1"
        Dim sb As New StringBuilder()

        ' Le genre du compte, d'après sa section (pour la phrase d'explication).
        Dim genre As String
        Select Case Convert.ToString(c("ClasseParentCode"))
            Case "REV" : genre = "de revenu"
            Case "ACT-CT", "ACT-LT" : genre = "d'actif"
            Case "PAS-CT", "PAS-LT" : genre = "de passif"
            Case "CP" : genre = "de capitaux propres"
            Case Else : genre = "de charge"
        End Select

        sb.Append("<div class=""tete""><div>")
        sb.AppendFormat("<div class=""compte""><span class=""num"">{0}</span>{1}</div>", H(c("Numero")), H(c("Nom")))
        sb.AppendFormat("<div class=""sous"">{0} · compte {1}</div>", H(c("SousClasseDescription")), If(sensCredit, "créditeur", "débiteur") & " · compte " & genre)
        sb.Append("</div>")
        If cumul Then
            sb.AppendFormat("<div class=""periode"">{0}au {1}</div></div>", If(String.IsNullOrWhiteSpace(titre), "", H(titre) & " · "), FormatDate(au))
        Else
            sb.AppendFormat("<div class=""periode"">{0}{1} – {2}</div></div>",
                            If(String.IsNullOrWhiteSpace(titre), "", H(titre) & " · "), FormatDate(du), FormatDate(au))
        End If

        ' Bilan : le solde reporté, fait des lignes datées avant le début de la période.
        Dim report As Decimal = 0D, nbAvant As Integer = 0
        If cumul Then
            Dim pa As New Collection
            pa.Add(New SqlClient.SqlParameter("@CompanyGUID", Company))
            pa.Add(New SqlClient.SqlParameter("@PlanComptableId", compteId))
            pa.Add(New SqlClient.SqlParameter("@Date", du))
            Dim dsa As DataSet = ExecuteSQLds("s1091GetSoldeCompteAvant", pa)
            If dsa IsNot Nothing AndAlso dsa.Tables.Count > 0 AndAlso dsa.Tables(0).Rows.Count > 0 Then
                Dim ra As DataRow = dsa.Tables(0).Rows(0)
                Dim oD As Decimal = CDec(ra("TotalDebit")), oC As Decimal = CDec(ra("TotalCredit"))
                report = If(sensCredit, oC - oD, oD - oC)
                nbAvant = CInt(ra("NbLignes"))
            End If
        End If

        Dim lignes As DataTable = ds.Tables(1)
        lignesOntType = lignes.Columns.Contains("DocumentTypeId")
        Dim totD As Decimal = 0D, totC As Decimal = 0D
        For Each r As DataRow In lignes.Rows
            totD += CDec(r("MontantDebit"))
            totC += CDec(r("MontantCredit"))
        Next
        Dim solde As Decimal = report + If(sensCredit, totC - totD, totD - totC)

        ' Le calcul, dans le sens du compte.
        sb.Append("<div class=""formule"">")
        If cumul Then
            Bloc(sb, "Solde au " & FormatDate(du.AddDays(-1)), report) : sb.Append("<span class=""op"">+</span>")
        End If
        If sensCredit Then
            Bloc(sb, "Crédits", totC) : sb.Append("<span class=""op"">−</span>") : Bloc(sb, "Débits", totD)
        Else
            Bloc(sb, "Débits", totD) : sb.Append("<span class=""op"">−</span>") : Bloc(sb, "Crédits", totC)
        End If
        sb.Append("<span class=""op"">=</span>")
        sb.AppendFormat("<div class=""bloc res""><div class=""k"">Montant du rapport</div><div class=""v"">{0}</div></div>", FormatMontant(solde))
        sb.AppendFormat("<div class=""note"">{0}{1} ligne(s) d'écriture validée(s) datée(s) du {2} au {3}. Compte {4} : les {5} l'augmentent, les {6} le diminuent.</div>",
                        If(cumul, String.Format("Solde reporté : {0} ligne(s) antérieure(s) au {1}. ", nbAvant, FormatDate(du)), ""),
                        lignes.Rows.Count, FormatDate(du), FormatDate(au), genre,
                        If(sensCredit, "crédits", "débits"), If(sensCredit, "débits", "crédits"))
        sb.Append("</div>")

        If lignes.Rows.Count = 0 Then
            sb.Append("<div class=""vide"">Aucune écriture validée sur ce compte pour cette période.</div>")
        Else
            sb.Append("<table><tr><th>Date</th><th>Pièce</th><th>Journal</th><th>Libellé</th><th class=""m"">Débit</th><th class=""m"">Crédit</th></tr>")
            For Each r As DataRow In lignes.Rows
                sb.AppendFormat("<tr><td class=""d"">{0}</td><td>{1}</td><td>{2}</td><td>{3}</td><td class=""m"">{4}</td><td class=""m"">{5}</td></tr>",
                                FormatDate(CDate(r("DateEcriture"))), LiensPiece(r), H(r("JournalCode")), H(r("Libelle")),
                                MontantCellule(CDec(r("MontantDebit"))), MontantCellule(CDec(r("MontantCredit"))))
            Next
            sb.AppendFormat("<tr class=""tot""><td colspan=""4"">Total</td><td class=""m"">{0}</td><td class=""m"">{1}</td></tr>", FormatMontant(totD), FormatMontant(totC))
            sb.Append("</table>")
        End If

        litDetail.Text = sb.ToString()
    End Sub

    ''' <summary>
    ''' T459 : la pièce ouvre son document d'origine (facture client ou fournisseur,
    ''' mêmes pages que le rapport de taxes) ; le lien « écriture » ouvre l'écriture
    ''' comptable (lecture seule une fois validée). Les deux s'ouvrent dans une seconde
    ''' fenêtre du rapport (erPiece), ou dans un onglet à défaut.
    ''' </summary>
    Private lignesOntType As Boolean

    Private Function LiensPiece(r As DataRow) As String
        Dim num As String = If(IsDBNull(r("NumeroPiece")), "", Convert.ToString(r("NumeroPiece")).Trim())
        Dim src As String = If(IsDBNull(r("SourceType")), "", Convert.ToString(r("SourceType")))
        Dim srcId As Integer = If(IsDBNull(r("SourceId")), 0, CInt(r("SourceId")))
        Dim ecr As Integer = CInt(r("EcritureId"))
        Dim lienEcr As String = String.Format("<a href=""wbfJournalEntryEdit.aspx?Id={0}"" class=""lien-ecr"" title=""Ouvrir l'écriture comptable"" onclick=""return ouvrirPiece(this.href, 'Écriture {1}');"">écriture</a>",
                                              ecr, HttpUtility.JavaScriptStringEncode(If(num = "", ecr.ToString(), num)))
        If srcId > 0 AndAlso (src = "FACTURE_CLIENT" OrElse src = "FACTURE_FOURN") Then
            Dim page As String = If(src = "FACTURE_CLIENT", "wbfInvoiceEdit.aspx", "wbfSupplierInvoinceEdit.aspx")
            ' T460 : le genre réel du document (une dépense importée n'est pas une facture
            ' fournisseur et n'apparaît pas dans la liste des factures fournisseurs).
            Dim typeId As Integer = If(lignesOntType AndAlso Not IsDBNull(r("DocumentTypeId")), CInt(r("DocumentTypeId")), If(src = "FACTURE_CLIENT", 1, 2))
            Dim genre As String
            Select Case typeId
                Case 1 : genre = "facture client"
                Case 3 : genre = "note de crédit client"
                Case 4 : genre = "note de crédit fournisseur"
                Case 5 : genre = "reçu"
                Case 6 : genre = "dépense"
                Case 7 : genre = "reçu de vente"
                Case Else : genre = "facture fournisseur"
            End Select
            Dim titre As String = Char.ToUpper(genre(0)) & genre.Substring(1) & " " & num
            Return String.Format("<a href=""{0}?Id={1}"" class=""lien-piece"" title=""Ouvrir la pièce ({4})"" onclick=""return ouvrirPiece(this.href, '{3}');"">{2}</a> <span class=""genre"">{4}</span> {5}",
                                 page, srcId, If(num = "", "(sans numéro)", H(num)), HttpUtility.JavaScriptStringEncode(titre),
                                 genre, lienEcr)
        End If
        Return String.Format("<a href=""wbfJournalEntryEdit.aspx?Id={0}"" class=""lien-piece"" title=""Ouvrir l'écriture comptable"" onclick=""return ouvrirPiece(this.href, 'Écriture {2}');"">{1}</a>",
                             ecr, If(num = "", "(sans numéro)", H(num)), HttpUtility.JavaScriptStringEncode(If(num = "", ecr.ToString(), num)))
    End Function

    Private Shared Sub Bloc(sb As StringBuilder, k As String, v As Decimal)
        sb.AppendFormat("<div class=""bloc""><div class=""k"">{0}</div><div class=""v"">{1}</div></div>", k, FormatMontant(v))
    End Sub

    Private Function H(v As Object) As String
        Return Server.HtmlEncode(If(IsDBNull(v), "", Convert.ToString(v)))
    End Function

    Private Shared Function FormatDate(d As Date) As String
        Return d.ToString("d MMM yyyy", CultureDates)
    End Function

    Private Shared Function MontantCellule(m As Decimal) As String
        Return If(m = 0D, "", FormatMontant(m))
    End Function

    Private Shared Function FormatMontant(m As Decimal) As String
        Dim s As String = Math.Abs(m).ToString("N2", CultureDates) & " $"
        Return If(m < 0, "(" & s & ")", s)
    End Function

End Class
