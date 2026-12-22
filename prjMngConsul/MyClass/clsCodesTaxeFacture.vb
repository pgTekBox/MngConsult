Imports System.Data
Imports System.Globalization
Imports System.Text
Imports Telerik.Web.UI

''' <summary>
''' T554 : le code de taxe par ligne des écrans de facture (client et fournisseur).
''' La liste vient de s1178GetCodesTaxeFacture : codes actifs du bon usage, leurs
''' taux à la date du document (T1 = TPS/TVH, T2 = TVQ/TVP, en %), le code proposé
''' par défaut pour chaque statut de taxe et le statut (T068) qui suit le code.
''' Sans aucun code pour la compagnie, les écrans gardent l'ancien statut de taxe.
''' Valeur d'un code dans la liste déroulante : "c" &amp; Id.
''' </summary>
Public NotInheritable Class clsCodesTaxeFacture
    Private Sub New()
    End Sub

    Public Const Prefixe As String = "c"

    ''' <summary>Code Id d'une valeur de liste ("c30" → 30), ou 0.</summary>
    Public Shared Function CodeDeValeur(valeur As String) As Integer
        Dim n As Integer
        If Not String.IsNullOrEmpty(valeur) AndAlso valeur.StartsWith(Prefixe) AndAlso Integer.TryParse(valeur.Substring(1), n) Then Return n
        Return 0
    End Function

    ''' <summary>Les taux des codes pour le JavaScript : {"c30":[0.05,0.09975],…}.</summary>
    Public Shared Function TauxJs(codes As DataTable) As String
        Dim sb As New StringBuilder("{")
        If codes IsNot Nothing Then
            Dim premier As Boolean = True
            For Each r As DataRow In codes.Rows
                If Not premier Then sb.Append(",")
                premier = False
                Dim t1 As Decimal = Convert.ToDecimal(r("T1")) / 100D
                Dim t2 As Decimal = Convert.ToDecimal(r("T2")) / 100D
                sb.Append("""").Append(Prefixe).Append(Convert.ToInt32(r("Id"))).Append(""":[")
                sb.Append(t1.ToString("0.######", CultureInfo.InvariantCulture)).Append(",")
                sb.Append(t2.ToString("0.######", CultureInfo.InvariantCulture)).Append("]")
            Next
        End If
        Return sb.Append("}").ToString()
    End Function

    ''' <summary>Le statut de taxe (T068) qui suit un code, ou -1.</summary>
    Public Shared Function StatutDuCode(codes As DataTable, codeId As Integer) As Integer
        If codes Is Nothing Then Return -1
        For Each r As DataRow In codes.Rows
            If Convert.ToInt32(r("Id")) = codeId Then
                Return If(IsDBNull(r("TaxeStatusId")), -1, Convert.ToInt32(r("TaxeStatusId")))
            End If
        Next
        Return -1
    End Function

    ''' <summary>Remplit la liste d'une ligne : le code de la ligne, sinon le code par défaut
    ''' de son statut (code du statut lu dans statuts : Id → TaxStatus ; inconnu = TAXABLE).</summary>
    Public Shared Sub Remplir(ddl As RadDropDownList, codes As DataTable, codeLigne As Object, statutLigne As Object, statuts As DataTable)
        ddl.Items.Clear()
        Dim choisi As Integer = 0
        If codeLigne IsNot Nothing AndAlso Not IsDBNull(codeLigne) Then choisi = Convert.ToInt32(codeLigne)
        If choisi = 0 Then
            Dim code As String = "TAXABLE"
            If statutLigne IsNot Nothing AndAlso Not IsDBNull(statutLigne) AndAlso statuts IsNot Nothing Then
                For Each s As DataRow In statuts.Rows
                    If Convert.ToInt32(s("Id")) = Convert.ToInt32(statutLigne) Then code = Convert.ToString(s("TaxStatus")) : Exit For
                Next
            End If
            For Each r As DataRow In codes.Rows
                If CBool(r("Defaut")) AndAlso String.Equals(Convert.ToString(r("Statut")), code, StringComparison.OrdinalIgnoreCase) Then
                    choisi = Convert.ToInt32(r("Id")) : Exit For
                End If
            Next
        End If
        For Each r As DataRow In codes.Rows
            Dim it As New DropDownListItem(Convert.ToString(r("Nom")), Prefixe & Convert.ToInt32(r("Id")).ToString())
            it.Selected = (Convert.ToInt32(r("Id")) = choisi)
            ddl.Items.Add(it)
        Next
        ddl.Width = Unit.Pixel(150)
        ddl.DropDownWidth = Unit.Pixel(240)
        ddl.ToolTip = If(ddl.SelectedItem Is Nothing, "", ddl.SelectedItem.Text)
    End Sub

    ''' <summary>Les lignes pour le type de table dbo.TVP_InvoiceItem_v6 (sans la colonne TaxeCodeId).</summary>
    Public Shared Function LignesSansCode(dt As DataTable) As DataTable
        Dim c As DataTable = dt.Copy()
        If c.Columns.Contains("TaxeCodeId") Then c.Columns.Remove("TaxeCodeId")
        Return c
    End Function

    ''' <summary>Les codes par ligne pour dbo.TVP_LigneTaxeCode (lignes non supprimées qui ont un code).</summary>
    Public Shared Function CodesParLigne(dt As DataTable) As DataTable
        Dim c As New DataTable()
        c.Columns.Add("LigneId", GetType(Integer))
        c.Columns.Add("TaxeCodeId", GetType(Integer))
        If dt IsNot Nothing AndAlso dt.Columns.Contains("TaxeCodeId") Then
            For Each r As DataRow In dt.Rows
                If IsDBNull(r("TaxeCodeId")) Then Continue For
                c.Rows.Add(Convert.ToInt32(r("Id")), Convert.ToInt32(r("TaxeCodeId")))
            Next
        End If
        Return c
    End Function
End Class
