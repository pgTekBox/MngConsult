Imports System.Data
Imports System.Globalization

''' <summary>
''' (T503) Le régime de taxes de vente d'une compagnie, selon sa province (paramètre PROVINCE) :
'''   QC  : TPS 5 % + TVQ 9,975 %, les deux remises à Revenu Québec (TVQ récupérable par le RTI) ;
'''   TVH : une seule taxe harmonisée (ON 13 %, NB/NL/PE 15 %, NS 14 %), remise à l'ARC ;
'''   TPS : TPS 5 % seulement (AB, NT, NU, YT), remise à l'ARC ;
'''   PST : TPS 5 % à l'ARC + taxe provinciale séparée (BC/SK TVP, MB TVD) remise à la province,
'''         non récupérable sur les achats.
''' Taxe 1 = colonne TPS des documents, taxe 2 = colonne TVQ. Lu par s1125GetRegimeTaxe (f1125RegimeTaxe).
''' </summary>
Public Class clsRegimeTaxe

    Public Property Province As String = "QC"
    Public Property Regime As String = "QC"
    Public Property TauxT1 As Decimal = 0.05D
    Public Property TauxT2 As Decimal = 0.09975D
    Public Property NomT1 As String = "TPS"
    Public Property NomT2 As String = "TVQ"
    Public Property Organisme1 As String = "RQ"
    Public Property Organisme2 As String = "RQ"

    ''' <summary>Le régime lu d'une ligne de s1125 / f1125 ; le Québec si la ligne manque.</summary>
    Public Shared Function DepuisLigne(r As DataRow) As clsRegimeTaxe
        Dim x As New clsRegimeTaxe()
        If r Is Nothing Then Return x
        x.Province = Txt(r, "Province", "QC")
        x.Regime = Txt(r, "Regime", "QC")
        x.TauxT1 = Dcm(r, "TauxT1", x.TauxT1)
        x.TauxT2 = Dcm(r, "TauxT2", x.TauxT2)
        x.NomT1 = Txt(r, "NomT1", "TPS")
        x.NomT2 = Txt(r, "NomT2", "")
        x.Organisme1 = Txt(r, "Organisme1", "RQ")
        x.Organisme2 = Txt(r, "Organisme2", "")
        Return x
    End Function

    ''' <summary>La compagnie a-t-elle une deuxième taxe (TVQ, TVP ou TVD) ?</summary>
    Public ReadOnly Property AvecTaxe2 As Boolean
        Get
            Return TauxT2 > 0D
        End Get
    End Property

    ''' <summary>La taxe 2 payée aux fournisseurs est-elle récupérable (TVQ : oui ; TVP/TVD : non) ?</summary>
    Public ReadOnly Property Taxe2Recuperable As Boolean
        Get
            Return Regime = "QC"
        End Get
    End Property

    ''' <summary>Les deux taxes sont-elles remises au même endroit (une seule déclaration) ?</summary>
    Public ReadOnly Property UneSeuleRemise As Boolean
        Get
            Return Not (Regime = "PST")
        End Get
    End Property

    ''' <summary>Nom court d'une taxe (1 ou 2) dans une langue : TPS/GST/IVA, TVH/HST, TVQ/QST/IVQ, TVP/PST, TVD/RST.</summary>
    Public Function Nom(n As Integer, lang As String) As String
        Return NomLocal(If(n = 1, NomT1, NomT2), lang)
    End Function

    ''' <summary>« TVH (13 %) », « GST (5%) »…</summary>
    Public Function Libelle(n As Integer, lang As String) As String
        ' (T504) Client hors Canada : exportation détaxée
        If Regime = "EXP" AndAlso n = 1 Then Return Nom(1, lang) & If(lang = "en", " (0% — export)", If(lang = "es", " (0 % — exportación)", " (0 % — exportation)"))
        Return Nom(n, lang) & " (" & TauxTexte(n, lang) & If(lang = "en", "%", " %") & ")"
    End Function

    ''' <summary>« TVH — 13 % » (titres de cartes).</summary>
    Public Function Titre(n As Integer, lang As String) As String
        Return Nom(n, lang) & " — " & TauxTexte(n, lang) & If(lang = "en", "%", " %")
    End Function

    ''' <summary>Le taux en pourcentage, sans zéros inutiles : 13 / 9,975 / 9.975.</summary>
    Public Function TauxTexte(n As Integer, lang As String) As String
        Dim t As Decimal = If(n = 1, TauxT1, TauxT2) * 100D
        Dim s As String = t.ToString("0.###", CultureInfo.InvariantCulture)
        Return If(lang = "en", s, s.Replace(".", ","))
    End Function

    ''' <summary>Le taux pour JavaScript (point décimal).</summary>
    Public Function TauxJs(n As Integer) As String
        Return If(n = 1, TauxT1, TauxT2).ToString("0.######", CultureInfo.InvariantCulture)
    End Function

    ''' <summary>Qui reçoit la taxe 1 ou 2 : Revenu Québec, l'ARC ou la province.</summary>
    Public Function Organisme(n As Integer, lang As String) As String
        Return NomOrganisme(If(n = 1, Organisme1, Organisme2), lang)
    End Function

    Public Shared Function NomLocal(nom As String, lang As String) As String
        Select Case (If(nom, "")).ToUpperInvariant()
            Case "TPS" : Return Choisir(lang, "TPS", "GST", "IVA")
            Case "TVH" : Return Choisir(lang, "TVH", "HST", "HST")
            Case "TVQ" : Return Choisir(lang, "TVQ", "QST", "IVQ")
            Case "TVP" : Return Choisir(lang, "TVP", "PST", "PST")
            Case "TVD" : Return Choisir(lang, "TVD", "RST", "RST")
            Case Else : Return If(nom, "")
        End Select
    End Function

    Public Shared Function NomOrganisme(code As String, lang As String) As String
        Select Case (If(code, "")).ToUpperInvariant()
            Case "RQ" : Return "Revenu Québec"
            Case "ARC" : Return Choisir(lang, "l’ARC", "the CRA", "la ARC")
            Case "BC" : Return Choisir(lang, "la Colombie-Britannique (ministère des Finances)", "British Columbia (Ministry of Finance)", "Columbia Británica (Ministerio de Finanzas)")
            Case "SK" : Return Choisir(lang, "la Saskatchewan (ministère des Finances)", "Saskatchewan (Ministry of Finance)", "Saskatchewan (Ministerio de Finanzas)")
            Case "MB" : Return Choisir(lang, "le Manitoba (ministère des Finances)", "Manitoba (Department of Finance)", "Manitoba (Departamento de Finanzas)")
            Case Else : Return ""
        End Select
    End Function

    Private Shared Function Choisir(lang As String, fr As String, en As String, es As String) As String
        Select Case lang
            Case "en" : Return en
            Case "es" : Return es
            Case Else : Return fr
        End Select
    End Function

    Private Shared Function Txt(r As DataRow, col As String, defaut As String) As String
        If Not r.Table.Columns.Contains(col) OrElse IsDBNull(r(col)) Then Return defaut
        Return Convert.ToString(r(col)).Trim()
    End Function

    Private Shared Function Dcm(r As DataRow, col As String, defaut As Decimal) As Decimal
        If Not r.Table.Columns.Contains(col) OrElse IsDBNull(r(col)) Then Return defaut
        Return Convert.ToDecimal(r(col))
    End Function

End Class
