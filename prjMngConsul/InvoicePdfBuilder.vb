Imports QuestPDF.Fluent
Imports QuestPDF.Helpers
Imports QuestPDF.Infrastructure

''' <summary>
''' PDF d'une facture client ou d'une soumission (T475), selon l'un des 5 modèles choisis dans
''' les paramètres (INV_MODELE / SOUM_MODELE) : MODERNE, CLASSIQUE, MINIMAL, BANDEAU, COMPACT.
''' Les modèles partagent la même mise en page ; ils diffèrent par les couleurs, la police,
''' la densité, l'en-tête (filet ou bandeau) et le style des cartes et du tableau (<see cref="PdfTheme"/>).
''' </summary>
Public Class InvoicePdfBuilder

    Private Const CLR_TEXT As String = "#0f172a"
    Private Const CLR_TEXT_MUTED As String = "#64748b"
    Private Const CLR_TEXT_LIGHT As String = "#475569"
    Private Const CLR_LINE As String = "#e2e8f0"
    Private Const CLR_LINE_DARK As String = "#cbd5e1"
    Private Const CLR_WHITE As String = "#ffffff"
    Private Const CLR_STAMP As String = "#dc2626"   ' Rouge tampon « PAYÉ »

    ''' <summary>Les codes des 5 modèles, dans l'ordre du menu des paramètres.</summary>
    Public Shared ReadOnly MODELES As String() = {"MODERNE", "CLASSIQUE", "MINIMAL", "BANDEAU", "COMPACT"}

    ' ============================================================
    ' Point d'entrée
    ' ============================================================
    Public Shared Function Build(invoice As InvoiceData) As Byte()
        Return Creer(invoice).GeneratePdf()
    End Function

    Private Shared Function Creer(invoice As InvoiceData) As Document
        Dim t As PdfTheme = PdfTheme.Pour(invoice.Modele)
        Return Document.Create(
            Sub(container)
                container.Page(
                    Sub(page)
                        page.Size(PageSizes.Letter)
                        page.Margin(t.Marge)
                        page.PageColor(CLR_WHITE)
                        page.DefaultTextStyle(
                            Function(x) x.FontSize(t.Taille).FontFamily(t.Police).FontColor(CLR_TEXT))

                        page.Content().Element(Sub(c) ComposeBody(c, invoice, t))
                        page.Footer().Element(Sub(c) ComposeFooter(c, invoice, t))
                    End Sub)
            End Sub)
    End Function

    ''' <summary>Un aperçu PDF du modèle avec des données fictives.</summary>
    Public Shared Function BuildApercu(modele As String, estSoumission As Boolean) As Byte()
        Return Build(DonneesApercu(modele, estSoumission))
    End Function

    ''' <summary>L'image PNG de la 1re page d'un document.</summary>
    Public Shared Function BuildImage(invoice As InvoiceData, dpi As Integer) As Byte()
        Dim reglages As New ImageGenerationSettings With {.ImageFormat = ImageFormat.Png, .RasterDpi = dpi}
        Return Creer(invoice).GenerateImages(reglages).First()
    End Function

    ''' <summary>L'image PNG de la 1re page de l'aperçu (vignettes des paramètres).</summary>
    Public Shared Function BuildApercuImage(modele As String, estSoumission As Boolean, dpi As Integer) As Byte()
        Dim reglages As New ImageGenerationSettings With {.ImageFormat = ImageFormat.Png, .RasterDpi = dpi}
        Return Creer(DonneesApercu(modele, estSoumission)).GenerateImages(reglages).First()
    End Function

    Private Shared Function DonneesApercu(modele As String, estSoumission As Boolean) As InvoiceData
        Dim d As New InvoiceData With {
            .Modele = modele, .EstSoumission = estSoumission,
            .CompanyName = "Votre entreprise inc.", .CompanyTagline = "Votre nom commercial",
            .CompanyAddressLine1 = "123, rue Principale", .CompanyAddressLine2 = "Granby, QC J2G 1A1",
            .CompanyPhone = "450 555-0100", .CompanyEmail = "info@votreentreprise.ca",
            .CompanyTpsNumber = "123456789 RT0001", .CompanyTvqNumber = "1234567890 TQ0001",
            .InvoiceNumber = If(estSoumission, "1042", "FAC-2026-0042"),
            .IssueDate = Date.Today, .DueDate = Date.Today.AddDays(30),
            .CustomerName = "Client exemple ltée", .CustomerAddressLine1 = "45, boulevard du Parc",
            .CustomerAddressLine2 = "Bromont, QC J2L 2B3", .CustomerEmail = "compta@clientexemple.ca",
            .PaymentTerms = If(estSoumission, "", "Payable dans les 30 jours."),
            .Notes = "Merci de votre confiance !"}
        d.Items.Add(New InvoiceLine With {.Description = "Tonte de pelouse", .SubDescription = "Saison complète, 24 visites", .Qty = 1D, .UnitPrice = 1200D, .Amount = 1200D})
        d.Items.Add(New InvoiceLine With {.Description = "Taille de haie", .SubDescription = "Cèdres, environ 30 m", .Qty = 2D, .UnitPrice = 275D, .Amount = 550D})
        d.Items.Add(New InvoiceLine With {.Description = "Paillis de cèdre", .Qty = 12D, .UnitPrice = 8.5D, .Amount = 102D})
        d.SubTotal = 1852D
        d.Tps = Math.Round(d.SubTotal * 0.05D, 2)
        d.Tvq = Math.Round(d.SubTotal * 0.09975D, 2)
        d.Total = d.SubTotal + d.Tps + d.Tvq
        Return d
    End Function

    ' ============================================================
    ' Corps
    ' ============================================================
    Private Shared Sub ComposeBody(container As IContainer, inv As InvoiceData, t As PdfTheme)
        container.Column(
        Sub(col)
            col.Spacing(t.Espace)

            ' Si payée, un élément de hauteur nulle dessine le tampon au centre-haut de la page.
            If inv.IsPaid AndAlso Not inv.EstSoumission Then
                col.Item().Height(0).Element(
                    Sub(stampSlot)
                        stampSlot.TranslateX(120).TranslateY(280).
                            Element(Sub(c) ComposePaidStamp(c))
                    End Sub)
            End If

            ComposeHeader(col, inv, t)
            ComposeMetaCards(col, inv, t)
            ComposeClientCards(col, inv, t)
            ComposeItemsTable(col, inv, t)
            ComposeTotals(col, inv, t)
            ComposeResumeTaxes(col, inv, t)   ' T559

            ' Bas : conditions de paiement, puis notes.
            If Not String.IsNullOrEmpty(inv.PaymentTerms) Then
                ComposeNote(col, "CONDITIONS DE PAIEMENT", inv.PaymentTerms, t)
            End If
            If Not String.IsNullOrEmpty(inv.Notes) Then
                ComposeNote(col, "NOTES", inv.Notes, t)
            End If
        End Sub)
    End Sub

    ' ============================================================
    ' En-tête : filet sous le logo (MODERNE, CLASSIQUE, MINIMAL, COMPACT) ou bandeau plein (BANDEAU)
    ' ============================================================
    Private Shared Sub ComposeHeader(col As ColumnDescriptor, inv As InvoiceData, t As PdfTheme)
        Dim titre As String = If(inv.EstSoumission, "SOUMISSION", "FACTURE")
        Dim nomClr As String = If(t.Bandeau, CLR_WHITE, CLR_TEXT)
        Dim sousClr As String = If(t.Bandeau, "#e2f3f1", CLR_TEXT_MUTED)
        Dim titreClr As String = If(t.Bandeau, CLR_WHITE, t.TitreCouleur)

        Dim boite As IContainer = col.Item()
        If t.Bandeau Then
            boite = boite.Background(t.Primaire).Padding(16)
        ElseIf t.FiletEntete > 0 Then
            boite = boite.BorderBottom(t.FiletEntete).BorderColor(t.Primaire).PaddingBottom(t.Espace)
        Else
            boite = boite.PaddingBottom(4)
        End If

        boite.Row(
            Sub(row)
                row.RelativeItem().Row(
                    Sub(brandRow)
                        Dim logo As Integer = t.Logo
                        If inv.LogoBytes IsNot Nothing AndAlso inv.LogoBytes.Length > 0 Then
                            Dim cadre As IContainer = brandRow.AutoItem().Width(logo).Height(logo)
                            If t.Bandeau Then cadre = cadre.Background(CLR_WHITE).Padding(3)
                            cadre.AlignCenter().AlignMiddle().Image(inv.LogoBytes).FitArea()
                        Else
                            brandRow.AutoItem().Width(logo).Height(logo).
                                Background(If(t.Bandeau, CLR_WHITE, t.Primaire)).AlignCenter().AlignMiddle().
                                Text(GetInitial(inv.CompanyName)).
                                    FontSize(logo * 0.48F).Bold().FontColor(If(t.Bandeau, t.Primaire, CLR_WHITE))
                        End If

                        brandRow.ConstantItem(12)

                        brandRow.RelativeItem().AlignMiddle().Column(
                            Sub(c)
                                c.Item().Text(inv.CompanyName).FontSize(t.Taille + 6).Bold().FontColor(nomClr)
                                If Not String.IsNullOrEmpty(inv.CompanyTagline) Then
                                    c.Item().Text(inv.CompanyTagline).FontSize(t.Taille).FontColor(sousClr)
                                End If
                            End Sub)
                    End Sub)

                row.AutoItem().AlignRight().AlignMiddle().Column(
                    Sub(c)
                        Dim tx = c.Item().AlignRight().Text(titre).FontSize(t.TitreTaille).FontColor(titreClr)
                        If t.TitreGras Then tx.Bold()
                        If t.TitreEspace > 0 Then tx.LetterSpacing(t.TitreEspace)
                        c.Item().AlignRight().Text("N° " & inv.InvoiceNumber).FontSize(t.Taille + 1).FontColor(sousClr)
                    End Sub)
            End Sub)
    End Sub

    ' ============================================================
    ' Les 3 repères : dates et montant
    ' ============================================================
    Private Shared Sub ComposeMetaCards(col As ColumnDescriptor, inv As InvoiceData, t As PdfTheme)
        Dim l1 As String = If(inv.EstSoumission, "DATE", "DATE D'ÉMISSION")
        Dim l2 As String = If(inv.EstSoumission, "VALIDE JUSQU'AU", "DATE D'ÉCHÉANCE")
        Dim l3 As String = If(inv.EstSoumission, "TOTAL", "MONTANT DÛ")
        Dim v2 As String = If(inv.EstSoumission AndAlso inv.DueDate = Date.MinValue, "—", inv.DueDate.ToString("yyyy-MM-dd"))

        col.Item().Row(
            Sub(row)
                row.Spacing(10)
                row.RelativeItem().Element(Sub(c) BuildMetaCard(c, l1, inv.IssueDate.ToString("yyyy-MM-dd"), False, t))
                row.RelativeItem().Element(Sub(c) BuildMetaCard(c, l2, v2, False, t))
                row.RelativeItem().Element(Sub(c) BuildMetaCard(c, l3, inv.Total.ToString("C"), True, t))
            End Sub)
    End Sub

    Private Shared Sub BuildMetaCard(container As IContainer, label As String, value As String, accent As Boolean, t As PdfTheme)
        Dim valueColor As String = If(accent, t.Primaire, CLR_TEXT)
        Dim boite As IContainer = container
        If t.Cartes Then
            boite = boite.Background(If(accent, t.FondAccent, CLR_WHITE)).Border(0.5F).BorderColor(CLR_LINE).Padding(t.Pad + 2)
        Else
            ' Sans carte : un filet fin au-dessus, comme une ligne de formulaire.
            boite = boite.BorderTop(If(accent, 1.5F, 0.75F)).BorderColor(If(accent, t.Primaire, CLR_LINE_DARK)).PaddingTop(5)
        End If
        boite.Column(
            Sub(c)
                c.Item().Text(label).FontSize(t.Taille - 1).FontColor(CLR_TEXT_MUTED).Bold()
                c.Item().PaddingTop(2).Text(value).FontSize(t.Taille + 3).Bold().FontColor(valueColor)
            End Sub)
    End Sub

    ' ============================================================
    ' Émetteur / client
    ' ============================================================
    Private Shared Sub ComposeClientCards(col As ColumnDescriptor, inv As InvoiceData, t As PdfTheme)
        Dim parQui As String = If(inv.EstSoumission, "PRÉPARÉE PAR", "FACTURÉ PAR")
        Dim pourQui As String = If(inv.EstSoumission, "PRÉPARÉE POUR", "FACTURÉ À")

        col.Item().Row(
            Sub(row)
                row.Spacing(15)

                CarteTiers(row.RelativeItem(), t).Column(
                    Sub(c)
                        c.Item().Text(parQui).FontSize(t.Taille - 1).FontColor(CLR_TEXT_MUTED).Bold()
                        c.Item().PaddingTop(3).Text(inv.CompanyName).FontSize(t.Taille + 2).Bold()
                        Ligne(c, inv.CompanyAddressLine1, t)
                        Ligne(c, inv.CompanyAddressLine2, t)
                        Ligne(c, inv.CompanyPhone, t)
                        Ligne(c, inv.CompanyEmail, t)
                        If Not String.IsNullOrEmpty(inv.CompanyTpsNumber) Then
                            c.Item().PaddingTop(4).Text(inv.NomT1 & " : " & inv.CompanyTpsNumber).FontSize(t.Taille - 1).FontColor(CLR_TEXT_MUTED)
                        End If
                        If Not String.IsNullOrEmpty(inv.CompanyTvqNumber) AndAlso Not String.IsNullOrEmpty(inv.NomT2) Then
                            c.Item().Text(inv.NomT2 & " : " & inv.CompanyTvqNumber).FontSize(t.Taille - 1).FontColor(CLR_TEXT_MUTED)
                        End If
                    End Sub)

                CarteTiers(row.RelativeItem(), t).Column(
                    Sub(c)
                        c.Item().Text(pourQui).FontSize(t.Taille - 1).FontColor(CLR_TEXT_MUTED).Bold()
                        c.Item().PaddingTop(3).Text(inv.CustomerName).FontSize(t.Taille + 2).Bold()
                        Ligne(c, inv.CustomerAddressLine1, t)
                        Ligne(c, inv.CustomerAddressLine2, t)
                        Ligne(c, inv.CustomerPhone, t)
                        Ligne(c, inv.CustomerEmail, t)
                    End Sub)
            End Sub)
    End Sub

    Private Shared Function CarteTiers(c As IContainer, t As PdfTheme) As IContainer
        If t.Cartes Then Return c.Background(t.FondClair).Padding(t.Pad + 4)
        Return c.PaddingVertical(2)
    End Function

    Private Shared Sub Ligne(c As ColumnDescriptor, texte As String, t As PdfTheme)
        If Not String.IsNullOrEmpty(texte) Then c.Item().Text(texte).FontSize(t.Taille).FontColor(CLR_TEXT_LIGHT)
    End Sub

    ' ============================================================
    ' Tableau des lignes
    ' ============================================================
    Private Shared Sub ComposeItemsTable(col As ColumnDescriptor, inv As InvoiceData, t As PdfTheme)
        ' T558 : une colonne « Taxe » (code de taxe de la ligne) dès qu'une ligne en a un
        Dim avecTaxe As Boolean = inv.Items.Exists(Function(x) Not String.IsNullOrEmpty(x.TaxeCode))
        col.Item().Table(
            Sub(table)
                table.ColumnsDefinition(
                    Sub(cols)
                        cols.RelativeColumn(5)    ' Description
                        cols.RelativeColumn(1)    ' Qté
                        cols.RelativeColumn(2)    ' Prix
                        If avecTaxe Then cols.RelativeColumn(2)    ' Taxe (T558)
                        cols.RelativeColumn(2)    ' Montant
                    End Sub)

                table.Header(
                    Sub(header)
                        EnteteCellule(header.Cell(), t).Text("DESCRIPTION").FontSize(t.Taille - 0.5F).Bold().FontColor(EnteteTexte(t))
                        EnteteCellule(header.Cell(), t).AlignCenter().Text("QTÉ").FontSize(t.Taille - 0.5F).Bold().FontColor(EnteteTexte(t))
                        EnteteCellule(header.Cell(), t).AlignRight().Text("PRIX").FontSize(t.Taille - 0.5F).Bold().FontColor(EnteteTexte(t))
                        If avecTaxe Then EnteteCellule(header.Cell(), t).AlignCenter().Text("TAXE").FontSize(t.Taille - 0.5F).Bold().FontColor(EnteteTexte(t))
                        EnteteCellule(header.Cell(), t).AlignRight().Text("MONTANT").FontSize(t.Taille - 0.5F).Bold().FontColor(EnteteTexte(t))
                    End Sub)

                For i As Integer = 0 To inv.Items.Count - 1
                    Dim line = inv.Items(i)
                    Dim bg As String = If(t.Zebre AndAlso i Mod 2 = 1, t.FondClair, CLR_WHITE)

                    Cellule(table.Cell(), bg, t).Column(
                        Sub(c)
                            c.Item().Text(line.Description).FontSize(t.Taille + 0.5F).Bold()
                            If Not String.IsNullOrEmpty(line.SubDescription) AndAlso line.SubDescription <> line.Description Then
                                c.Item().PaddingTop(1).Text(line.SubDescription).FontSize(t.Taille - 1).FontColor(CLR_TEXT_MUTED)
                            End If
                        End Sub)
                    Cellule(table.Cell(), bg, t).AlignCenter().AlignMiddle().Text(line.Qty.ToString("0.##")).FontSize(t.Taille + 0.5F)
                    Cellule(table.Cell(), bg, t).AlignRight().AlignMiddle().Text(line.UnitPrice.ToString("C")).FontSize(t.Taille + 0.5F)
                    If avecTaxe Then Cellule(table.Cell(), bg, t).AlignCenter().AlignMiddle().Text(If(line.TaxeCode, "")).FontSize(t.Taille - 1)
                    Cellule(table.Cell(), bg, t).AlignRight().AlignMiddle().Text(line.Amount.ToString("C")).FontSize(t.Taille + 0.5F).Bold()
                Next
            End Sub)
    End Sub

    Private Shared Function EnteteCellule(c As IContainer, t As PdfTheme) As IContainer
        If t.EnteteTableauPlein Then Return c.Background(t.Primaire).Padding(t.Pad)
        Return c.BorderBottom(1.5F).BorderColor(t.Primaire).PaddingVertical(t.Pad).PaddingHorizontal(t.Pad / 2)
    End Function

    Private Shared Function EnteteTexte(t As PdfTheme) As String
        Return If(t.EnteteTableauPlein, CLR_WHITE, t.Primaire)
    End Function

    Private Shared Function Cellule(c As IContainer, bg As String, t As PdfTheme) As IContainer
        If t.Zebre Then Return c.Background(bg).Padding(t.Pad)
        Return c.BorderBottom(0.5F).BorderColor(CLR_LINE).PaddingVertical(t.Pad).PaddingHorizontal(t.Pad / 2)
    End Function

    ' ============================================================
    ' Totaux
    ' ============================================================
    Private Shared Sub ComposeTotals(col As ColumnDescriptor, inv As InvoiceData, t As PdfTheme)
        Dim boite As IContainer = col.Item().AlignRight().Width(260)
        If t.Cartes Then boite = boite.Background(t.FondClair).Padding(t.Pad + 4)
        boite.Column(
            Sub(c)
                BuildTotalLine(c, "Sous-total", inv.SubTotal, t)
                If inv.Tps > 0 Then BuildTotalLine(c, inv.NomT1 & " (" & inv.TpsRate.ToString("0.###") & " %)", inv.Tps, t)
                If inv.Tvq > 0 Then BuildTotalLine(c, If(inv.NomT2 = "", "TVQ", inv.NomT2) & " (" & inv.TvqRate.ToString("0.###") & " %)", inv.Tvq, t)

                c.Item().PaddingVertical(5).LineHorizontal(0.5F).LineColor(CLR_LINE_DARK)

                If t.TotalPlein Then
                    c.Item().Background(t.Primaire).Padding(t.Pad).Row(
                        Sub(row)
                            row.RelativeItem().AlignMiddle().Text("TOTAL").FontSize(t.Taille + 1).Bold().FontColor(CLR_WHITE)
                            row.AutoItem().Text(inv.Total.ToString("C")).FontSize(t.Taille + 5).Bold().FontColor(CLR_WHITE)
                        End Sub)
                Else
                    c.Item().BorderBottom(2).BorderColor(t.Primaire).PaddingVertical(4).Row(
                        Sub(row)
                            row.RelativeItem().AlignMiddle().Text("TOTAL").FontSize(t.Taille + 1).Bold().FontColor(t.Primaire)
                            row.AutoItem().Text(inv.Total.ToString("C")).FontSize(t.Taille + 5).Bold().FontColor(t.Primaire)
                        End Sub)
                End If
            End Sub)
    End Sub

    ' ============================================================
    ' T559 : résumé des taxes par code de taxe (dès qu'une ligne a un code)
    ' ============================================================
    Private Shared Sub ComposeResumeTaxes(col As ColumnDescriptor, inv As InvoiceData, t As PdfTheme)
        If Not inv.Items.Exists(Function(x) Not String.IsNullOrEmpty(x.TaxeCode)) Then Exit Sub
        Dim groupes = inv.Items.GroupBy(Function(x) If(String.IsNullOrEmpty(x.TaxeCode), "—", x.TaxeCode)).
            Select(Function(g) New With {.Code = g.Key, .Base = g.Sum(Function(x) x.Amount),
                                         .T1 = g.Sum(Function(x) x.Tps), .T2 = g.Sum(Function(x) x.Tvq)}).
            OrderBy(Function(g) g.Code).ToList()
        Dim nom1 As String = If(String.IsNullOrEmpty(inv.NomT1), "TPS", inv.NomT1)
        Dim nom2 As String = If(String.IsNullOrEmpty(inv.NomT2), "TVQ", inv.NomT2)
        Dim avecT2 As Boolean = groupes.Exists(Function(g) g.T2 <> 0D)

        col.Item().PaddingTop(t.Espace).Text("RÉSUMÉ DES TAXES").FontSize(t.Taille - 0.5F).Bold().FontColor(CLR_TEXT_MUTED)
        col.Item().PaddingTop(4).Table(
            Sub(table)
                table.ColumnsDefinition(
                    Sub(cols)
                        cols.RelativeColumn(5)
                        cols.RelativeColumn(2)
                        cols.RelativeColumn(2)
                        If avecT2 Then cols.RelativeColumn(2)
                        cols.RelativeColumn(2)
                    End Sub)
                table.Header(
                    Sub(h)
                        For Each e In New String() {"CODE DE TAXE", "BASE", nom1.ToUpper(), If(avecT2, nom2.ToUpper(), Nothing), "TOTAL TAXES"}
                            If e Is Nothing Then Continue For
                            Dim c = h.Cell().BorderBottom(1).BorderColor(CLR_LINE_DARK).PaddingVertical(3).PaddingHorizontal(4)
                            If e = "CODE DE TAXE" Then
                                c.Text(e).FontSize(t.Taille - 1.5F).Bold().FontColor(CLR_TEXT_MUTED)
                            Else
                                c.AlignRight().Text(e).FontSize(t.Taille - 1.5F).Bold().FontColor(CLR_TEXT_MUTED)
                            End If
                        Next
                    End Sub)
                For Each g In groupes
                    Dim valeurs As New List(Of Decimal) From {g.Base, g.T1}
                    If avecT2 Then valeurs.Add(g.T2)
                    valeurs.Add(g.T1 + g.T2)
                    table.Cell().BorderBottom(0.5F).BorderColor(CLR_LINE_DARK).PaddingVertical(3).PaddingHorizontal(4).Text(g.Code).FontSize(t.Taille - 0.5F)
                    For Each v In valeurs
                        table.Cell().BorderBottom(0.5F).BorderColor(CLR_LINE_DARK).PaddingVertical(3).PaddingHorizontal(4).AlignRight().Text(v.ToString("C")).FontSize(t.Taille - 0.5F)
                    Next
                Next
            End Sub)
    End Sub

    Private Shared Sub BuildTotalLine(c As ColumnDescriptor, label As String, value As Decimal, t As PdfTheme)
        c.Item().PaddingVertical(2).Row(
            Sub(row)
                row.RelativeItem().Text(label).FontSize(t.Taille + 0.5F).FontColor(CLR_TEXT_LIGHT)
                row.AutoItem().Text(value.ToString("C")).FontSize(t.Taille + 0.5F).Bold()
            End Sub)
    End Sub

    ' ============================================================
    ' Encadrés du bas (conditions, notes)
    ' ============================================================
    Private Shared Sub ComposeNote(col As ColumnDescriptor, title As String, body As String, t As PdfTheme)
        Dim boite As IContainer = col.Item().BorderLeft(3).BorderColor(t.Secondaire)
        If t.Cartes Then boite = boite.Background(t.FondNote)
        boite.Padding(t.Pad).Column(
            Sub(c)
                c.Item().Text(title).FontSize(t.Taille - 1).Bold().FontColor(t.TexteNote)
                c.Item().PaddingTop(2).Text(body).FontSize(t.Taille).FontColor(t.TexteNote)
            End Sub)
    End Sub

    ' ============================================================
    ' Tampon « PAYÉ » : rouge, 90 pt, encadré, incliné de -22°.
    ' ============================================================
    Private Shared Sub ComposePaidStamp(container As IContainer)
        container.Rotate(-22).Width(280).Height(120).
            Border(4).BorderColor(CLR_STAMP).
            Padding(10).
            AlignCenter().AlignMiddle().
            Text("PAYÉ").
                FontSize(90).Bold().FontColor(CLR_STAMP).LetterSpacing(0.05F)
    End Sub

    ' ============================================================
    ' Pied de page
    ' ============================================================
    Private Shared Sub ComposeFooter(container As IContainer, inv As InvoiceData, t As PdfTheme)
        container.BorderTop(0.5F).BorderColor(CLR_LINE).PaddingTop(8).
            AlignCenter().Text(
            Sub(text)
                text.DefaultTextStyle(Function(x) x.FontSize(t.Taille - 1).FontColor(CLR_TEXT_MUTED))
                text.Span(inv.CompanyName)
                If Not String.IsNullOrEmpty(inv.CompanyAddressLine1) Then text.Span(" — " & inv.CompanyAddressLine1)
                If Not String.IsNullOrEmpty(inv.CompanyEmail) Then text.Span(" — " & inv.CompanyEmail)
                text.Span(" — Page ")
                text.CurrentPageNumber()
                text.Span(" / ")
                text.TotalPages()
            End Sub)
    End Sub

    Private Shared Function GetInitial(s As String) As String
        If String.IsNullOrEmpty(s) Then Return "?"
        Return s.Substring(0, 1).ToUpper()
    End Function

End Class

''' <summary>L'allure d'un modèle de PDF : couleurs, police, densité, en-tête, cartes, tableau.</summary>
Public Class PdfTheme
    Public Property Primaire As String = "#2563eb"
    Public Property Secondaire As String = "#06b6d4"
    Public Property FondClair As String = "#f8fafc"
    Public Property FondAccent As String = "#eff6ff"
    Public Property FondNote As String = "#ecfeff"
    Public Property TexteNote As String = "#0e7490"
    Public Property TitreCouleur As String = "#2563eb"
    Public Property Police As String = "Arial"
    Public Property Taille As Single = 10
    Public Property TitreTaille As Single = 28
    Public Property TitreGras As Boolean = True
    Public Property TitreEspace As Single = 0
    Public Property Marge As Single = 40
    Public Property Espace As Single = 14
    Public Property Pad As Single = 10
    Public Property Logo As Integer = 50
    Public Property Bandeau As Boolean = False
    Public Property FiletEntete As Single = 3
    Public Property Cartes As Boolean = True
    Public Property Zebre As Boolean = True
    Public Property EnteteTableauPlein As Boolean = True
    Public Property TotalPlein As Boolean = True

    Public Shared Function Pour(modele As String) As PdfTheme
        Select Case If(modele, "").Trim().ToUpperInvariant()
            Case "CLASSIQUE"
                ' Noir et blanc, police à empattements, filets plutôt que des fonds.
                Return New PdfTheme With {
                    .Primaire = "#111827", .Secondaire = "#6b7280", .TitreCouleur = "#111827",
                    .FondClair = "#ffffff", .FondAccent = "#ffffff", .FondNote = "#ffffff", .TexteNote = "#374151",
                    .Police = "Times New Roman", .Taille = 10.5F, .TitreTaille = 26, .TitreEspace = 0.08F,
                    .FiletEntete = 1.5F, .Cartes = False, .Zebre = False, .EnteteTableauPlein = False, .TotalPlein = False}
            Case "MINIMAL"
                ' Beaucoup de blanc, gris ardoise, titre léger, aucun fond.
                Return New PdfTheme With {
                    .Primaire = "#475569", .Secondaire = "#cbd5e1", .TitreCouleur = "#94a3b8",
                    .FondClair = "#ffffff", .FondAccent = "#ffffff", .FondNote = "#ffffff", .TexteNote = "#475569",
                    .Police = "Calibri", .Taille = 10, .TitreTaille = 22, .TitreGras = False, .TitreEspace = 0.25F,
                    .Marge = 48, .Espace = 18, .FiletEntete = 0, .Cartes = False, .Zebre = False,
                    .EnteteTableauPlein = False, .TotalPlein = False}
            Case "BANDEAU"
                ' Bandeau sarcelle plein en tête, cartes claires assorties.
                Return New PdfTheme With {
                    .Primaire = "#0f766e", .Secondaire = "#14b8a6", .TitreCouleur = "#ffffff",
                    .FondClair = "#f0fdfa", .FondAccent = "#ccfbf1", .FondNote = "#f0fdfa", .TexteNote = "#115e59",
                    .Police = "Arial", .Taille = 10, .TitreTaille = 26, .Bandeau = True}
            Case "COMPACT"
                ' Dense, pour les longues factures : petite police, marges et cellules serrées.
                Return New PdfTheme With {
                    .Primaire = "#6d28d9", .Secondaire = "#a78bfa", .TitreCouleur = "#6d28d9",
                    .FondClair = "#faf5ff", .FondAccent = "#f3e8ff", .FondNote = "#faf5ff", .TexteNote = "#5b21b6",
                    .Police = "Arial", .Taille = 8.5F, .TitreTaille = 20, .Marge = 28, .Espace = 8, .Pad = 5,
                    .Logo = 36, .FiletEntete = 2}
            Case Else
                ' MODERNE : le modèle d'origine (bleu, cartes, tableau zébré).
                Return New PdfTheme()
        End Select
    End Function
End Class


' ============================================================
' Modèles de données
' ============================================================
Public Class InvoiceData

    ''' <summary>Code du modèle de PDF (MODERNE, CLASSIQUE, MINIMAL, BANDEAU, COMPACT).</summary>
    Public Property Modele As String = "MODERNE"
    ''' <summary>True pour une soumission : titre, libellés, pas de tampon « PAYÉ ».</summary>
    Public Property EstSoumission As Boolean = False

    Public Property CompanyName As String
    Public Property CompanyTagline As String = ""
    ''' <summary>Octets du logo de l'entreprise (T010Company.Logo). Si présent, remplace le monogramme.</summary>
    Public Property LogoBytes As Byte()
    Public Property CompanyAddressLine1 As String
    Public Property CompanyAddressLine2 As String
    Public Property CompanyPhone As String
    Public Property CompanyEmail As String
    Public Property CompanyTpsNumber As String
    Public Property CompanyTvqNumber As String

    Public Property InvoiceNumber As String
    Public Property IssueDate As Date
    ''' <summary>Échéance (facture) ou date d'expiration (soumission ; Date.MinValue = aucune).</summary>
    Public Property DueDate As Date

    Public Property CustomerName As String
    Public Property CustomerAddressLine1 As String
    Public Property CustomerAddressLine2 As String
    Public Property CustomerPhone As String
    Public Property CustomerEmail As String

    Public Property Items As New List(Of InvoiceLine)

    Public Property SubTotal As Decimal
    Public Property TpsRate As Decimal = 5D
    Public Property Tps As Decimal
    Public Property TvqRate As Decimal = 9.975D
    ''' <summary>(T503) Noms des taxes selon la province de la compagnie : TPS/TVH, et TVQ/TVP/TVD (vide = aucune).</summary>
    Public Property NomT1 As String = "TPS"
    Public Property NomT2 As String = "TVQ"
    Public Property Tvq As Decimal
    Public Property Total As Decimal

    ''' <summary>Conditions de paiement (paramètre PDF_PAYMENT_TERMS) — affichées en bas de la facture.</summary>
    Public Property PaymentTerms As String = ""

    ''' <summary>Mentions / notes (paramètre PDF_NOTES) — affichées tout en bas, sous les conditions.</summary>
    Public Property Notes As String = ""

    ''' <summary>
    ''' Si True, un tampon « PAYÉ » est apposé sur la 1ère page du PDF.
    ''' Mis à True par LoadInvoiceForPdf quand ResteAPayer = 0 (ou IsPaid = 1).
    ''' </summary>
    Public Property IsPaid As Boolean = False

End Class

Public Class InvoiceLine
    Public Property Description As String
    Public Property SubDescription As String
    Public Property Qty As Decimal
    Public Property UnitPrice As Decimal
    Public Property Amount As Decimal
    ''' <summary>T558 : le code de taxe de la ligne (vide = pas de colonne Taxe).</summary>
    Public Property TaxeCode As String = ""
    ''' <summary>T559 : taxes de la ligne (TPS/TVH, TVQ/TVP), pour le résumé par code.</summary>
    Public Property Tps As Decimal
    Public Property Tvq As Decimal
End Class
