Imports System.Globalization
Imports System.Text

''' <summary>
''' T457 : comment un montant de l'état des résultats est construit — les lignes
''' d'écriture validées du compte pour la période (s1090), leurs débits et crédits,
''' et le calcul du solde selon le sens du compte.
''' Paramètres : c = Id du compte, du / au = dates (aaaa-mm-jj), t = titre de la colonne.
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
        Dim sb As New StringBuilder()

        sb.Append("<div class=""tete""><div>")
        sb.AppendFormat("<div class=""compte""><span class=""num"">{0}</span>{1}</div>", H(c("Numero")), H(c("Nom")))
        sb.AppendFormat("<div class=""sous"">{0} · compte {1}</div>", H(c("SousClasseDescription")), If(sensCredit, "créditeur (revenu)", "débiteur (charge)"))
        sb.Append("</div>")
        sb.AppendFormat("<div class=""periode"">{0}{1} – {2}</div></div>",
                        If(String.IsNullOrWhiteSpace(titre), "", H(titre) & " · "), FormatDate(du), FormatDate(au))

        Dim lignes As DataTable = ds.Tables(1)
        Dim totD As Decimal = 0D, totC As Decimal = 0D
        For Each r As DataRow In lignes.Rows
            totD += CDec(r("MontantDebit"))
            totC += CDec(r("MontantCredit"))
        Next
        Dim solde As Decimal = If(sensCredit, totC - totD, totD - totC)

        ' Le calcul, dans le sens du compte.
        sb.Append("<div class=""formule"">")
        If sensCredit Then
            Bloc(sb, "Crédits", totC) : sb.Append("<span class=""op"">−</span>") : Bloc(sb, "Débits", totD)
        Else
            Bloc(sb, "Débits", totD) : sb.Append("<span class=""op"">−</span>") : Bloc(sb, "Crédits", totC)
        End If
        sb.Append("<span class=""op"">=</span>")
        sb.AppendFormat("<div class=""bloc res""><div class=""k"">Montant du rapport</div><div class=""v"">{0}</div></div>", FormatMontant(solde))
        sb.AppendFormat("<div class=""note"">{0} ligne(s) d'écriture validée(s) datée(s) de la période. {1}</div>",
                        lignes.Rows.Count,
                        If(sensCredit, "Compte de revenu : les crédits l'augmentent, les débits (retours, corrections) le diminuent.",
                                       "Compte de charge : les débits l'augmentent, les crédits (remboursements, corrections) le diminuent."))
        sb.Append("</div>")

        If lignes.Rows.Count = 0 Then
            sb.Append("<div class=""vide"">Aucune écriture validée sur ce compte pour cette période.</div>")
        Else
            sb.Append("<table><tr><th>Date</th><th>Pièce</th><th>Journal</th><th>Libellé</th><th class=""m"">Débit</th><th class=""m"">Crédit</th></tr>")
            For Each r As DataRow In lignes.Rows
                sb.AppendFormat("<tr><td class=""d"">{0}</td><td>{1}</td><td>{2}</td><td>{3}</td><td class=""m"">{4}</td><td class=""m"">{5}</td></tr>",
                                FormatDate(CDate(r("DateEcriture"))), H(r("NumeroPiece")), H(r("JournalCode")), H(r("Libelle")),
                                MontantCellule(CDec(r("MontantDebit"))), MontantCellule(CDec(r("MontantCredit"))))
            Next
            sb.AppendFormat("<tr class=""tot""><td colspan=""4"">Total</td><td class=""m"">{0}</td><td class=""m"">{1}</td></tr>", FormatMontant(totD), FormatMontant(totC))
            sb.Append("</table>")
        End If

        litDetail.Text = sb.ToString()
    End Sub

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
