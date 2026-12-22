Imports System.Data.SqlClient
Imports System.Globalization
Imports System.Text

''' <summary>
''' Codes et taux de taxe (T553), comme QuickBooks : un CODE nommé (« TPS/TVQ QC - 9,975 »)
''' regroupe des COMPOSANTES (TPS, TVQ, TVH, TVP) ; chaque composante garde l'historique de
''' ses TAUX, chacun avec sa date effective. Quand un taux change, on ajoute une ligne
''' datée : l'ancien taux reste pour les documents antérieurs.
'''
''' Les actions sont des &lt;button name="act"&gt; natifs lus au retour (comme ValiderTaxes),
''' puis la page se recharge (PRG) sur le code choisi.
''' </summary>
Public Class wbfTaxeCodes
    Inherits clsData

    Private _sel As Integer = 0
    Private _nouveau As Boolean = False
    Private _ouvrir As Boolean = False   ' ?ouvrir=1 : la fenêtre du code choisi est ouverte

    Protected Sub Page_Load(sender As Object, e As EventArgs) Handles Me.Load
        If Not isAuthenticated Then
            Response.Redirect("~/Default.aspx")
            Return
        End If

        Integer.TryParse(If(Request.QueryString("Id"), ""), _sel)
        _nouveau = Request.QueryString("nouveau") = "1"
        _ouvrir = Request.QueryString("ouvrir") = "1"

        If IsPostBack Then
            Integer.TryParse(If(Request.Form("sel"), ""), _sel)
            Dim act As String = If(Request.Form("act"), "")
            If act <> "" Then
                Agir(act)
                Return
            End If
        End If

        litTitrePage.Text = H(T("Codes et taux de taxe", "Tax codes and rates", "Códigos y tasas de impuesto"))
        litTitre.Text = litTitrePage.Text
        litSous.Text = H(T("chaque code, ses composantes et l'historique de leurs taux", "each code, its components and the history of their rates", "cada código, sus componentes y el historial de sus tasas"))
        litLede.Text = T("Un <b>code de taxe</b> (par exemple « TPS/TVQ QC - 9,975 ») regroupe une ou plusieurs <b>composantes</b> : TPS, TVQ, TVH ou TVP. Chaque composante a des <b>taux datés</b> : quand un taux change, ajoutez le nouveau avec sa <b>date effective</b> ; l'ancien reste, et un document prend toujours le taux en vigueur à sa date.",
                         "A <b>tax code</b> (for example &ldquo;TPS/TVQ QC - 9,975&rdquo;) groups one or more <b>components</b>: GST, QST, HST or PST. Each component has <b>dated rates</b>: when a rate changes, add the new one with its <b>effective date</b>; the old one stays, and a document always takes the rate in effect on its date.",
                         "Un <b>código de impuesto</b> (por ejemplo «TPS/TVQ QC - 9,975») agrupa uno o varios <b>componentes</b>: TPS, TVQ, TVH o TVP. Cada componente tiene <b>tasas fechadas</b>: cuando una tasa cambia, agregue la nueva con su <b>fecha efectiva</b>; la anterior se conserva, y un documento siempre toma la tasa vigente en su fecha.")

        Dim m As Object = Session("tcMsg")
        If m IsNot Nothing Then
            Dim a() As String = Convert.ToString(m).Split("|"c)
            litMsg.Text = "<div class='msg " & H(a(0)) & "'>" & H(If(a.Length > 1, a(1), "")) & "</div>"
            Session.Remove("tcMsg")
        End If

        Afficher()
    End Sub

    ' =========================================================================
    ' LES ACTIONS
    ' =========================================================================

    Private Sub Agir(act As String)
        Dim ok As String = "", err As String = ""
        Try
            If act = "base" Then
                Dim r As DataRow = Ligne("s1173CreerTaxesDeBase", P("@CompanyGUID", Company), P("@UserId", UserId))
                ok = String.Format(T("{0} codes de base créés.", "{0} base codes created.", "{0} códigos base creados."), Ent(r, "NbCrees"))

            ElseIf act = "code:save" Then
                Dim id As Integer : Integer.TryParse(F("code_id"), id)
                Dim r As DataRow = Ligne("s1168SaveTaxeCode", P("@CompanyGUID", Company), P("@Id", id), P("@Nom", F("code_nom")),
                                         P("@Description", F("code_desc")), P("@Usage", Choix(F("code_usage"), "LES_DEUX", "VENTE", "ACHAT")),
                                         P("@Genre", Choix(F("code_genre"), "TAXABLE", "DETAXE", "EXONERE", "HORS_CHAMP", "REDRESSEMENT")),
                                         P("@Actif", F("code_actif") <> ""))
                Select Case Txt(r, "Erreur")
                    Case "NOM" : err = T("Le nom du code est obligatoire.", "The code name is required.", "El nombre del código es obligatorio.")
                    Case "DOUBLON" : err = T("Un autre code porte déjà ce nom.", "Another code already has this name.", "Otro código ya tiene este nombre.")
                    Case Else
                        _sel = Ent(r, "Id")
                        ok = T("Code enregistré.", "Code saved.", "Código guardado.")
                End Select

            ElseIf act = "comp:add" Then
                Dim taux As Decimal, part As Decimal, d As Date
                If Not LirePct(F("cp_taux"), taux) OrElse Not LireDate(F("cp_date"), d) Then
                    err = T("Saisissez un taux entre 0 et 100 et sa date effective.", "Enter a rate between 0 and 100 and its effective date.", "Ingrese una tasa entre 0 y 100 y su fecha efectiva.")
                Else
                    If Not LirePct(F("cp_part"), part) OrElse F("cp_part").Trim() = "" Then part = 100D
                    Dim r As DataRow = Ligne("s1169SaveTaxeComposante", P("@CompanyGUID", Company), P("@Id", 0), P("@TaxeCodeId", _sel),
                                             P("@Nom", F("cp_nom")), P("@TypeTaxe", Choix(F("cp_type"), "TPS", "TVQ", "TVH", "TVP", "AUTRE")),
                                             P("@Organisme", F("cp_org")), P("@CompteVente", F("cp_cv")), P("@CompteAchat", F("cp_ca")),
                                             P("@PartRecuperable", part), P("@Taux", taux), P("@DateEffective", d), P("@UserId", UserId))
                    If Txt(r, "Erreur") = "NOM" Then
                        err = T("Le nom de la composante est obligatoire.", "The component name is required.", "El nombre del componente es obligatorio.")
                    Else
                        ok = T("Composante ajoutée.", "Component added.", "Componente agregado.")
                    End If
                End If

            ElseIf act.StartsWith("comp:save:") Then
                Dim c As Integer : Integer.TryParse(act.Substring(10), c)
                Dim part As Decimal
                If Not LirePct(F("e_part_" & c), part) Then part = 100D
                Ligne("s1169SaveTaxeComposante", P("@CompanyGUID", Company), P("@Id", c), P("@TaxeCodeId", _sel),
                      P("@Nom", F("e_nom_" & c)), P("@TypeTaxe", Choix(F("e_type_" & c), "TPS", "TVQ", "TVH", "TVP", "AUTRE")),
                      P("@Organisme", F("e_org_" & c)), P("@CompteVente", F("e_cv_" & c)), P("@CompteAchat", F("e_ca_" & c)),
                      P("@PartRecuperable", part), P("@Taux", DBNull.Value), P("@DateEffective", DBNull.Value), P("@UserId", UserId))
                ok = T("Composante enregistrée.", "Component saved.", "Componente guardado.")

            ElseIf act.StartsWith("taux:") Then
                Dim c As Integer : Integer.TryParse(act.Substring(5), c)
                Dim taux As Decimal, d As Date
                If F("tx_" & c).Trim() = "" OrElse Not LirePct(F("tx_" & c), taux) OrElse Not LireDate(F("dt_" & c), d) Then
                    err = T("Saisissez un taux entre 0 et 100 et sa date effective.", "Enter a rate between 0 and 100 and its effective date.", "Ingrese una tasa entre 0 y 100 y su fecha efectiva.")
                Else
                    Dim r As DataRow = Ligne("s1170AddTaxeTaux", P("@CompanyGUID", Company), P("@ComposanteId", c), P("@Taux", taux),
                                             P("@DateEffective", d), P("@Note", F("nt_" & c)), P("@UserId", UserId))
                    ok = If(Txt(r, "Erreur") = "CORRIGE",
                            String.Format(T("Le taux du {0} est corrigé.", "The rate of {0} is corrected.", "La tasa del {0} está corregida."), d.ToString("yyyy-MM-dd")),
                            String.Format(T("Nouveau taux ajouté à partir du {0}. Les taux précédents sont conservés.", "New rate added from {0}. Previous rates are kept.", "Nueva tasa agregada a partir del {0}. Las tasas anteriores se conservan."), d.ToString("yyyy-MM-dd")))
                End If

            ElseIf act.StartsWith("deltaux:") Then
                Dim id As Integer : Integer.TryParse(act.Substring(8), id)
                Dim r As DataRow = Ligne("s1171DeleteTaxeTaux", P("@CompanyGUID", Company), P("@Id", id))
                If Txt(r, "Erreur") = "DERNIER" Then
                    err = T("Une composante garde au moins un taux : retirez plutôt la composante.", "A component keeps at least one rate: remove the component instead.", "Un componente conserva al menos una tasa: retire mejor el componente.")
                Else
                    ok = T("Taux retiré.", "Rate removed.", "Tasa retirada.")
                End If

            ElseIf act.StartsWith("delcode:") Then
                ' T560 : supprimer un code qui ne sert nulle part
                Dim id As Integer : Integer.TryParse(act.Substring(8), id)
                Dim r As DataRow = Ligne("s1182DeleteTaxeCode", P("@CompanyGUID", Company), P("@Id", id))
                If Txt(r, "Erreur") = "EN_USAGE" Then
                    err = String.Format(T("Ce code sert dans {0} ligne(s) de facture ou de soumission : il ne peut pas être supprimé. Décochez plutôt « Actif ».", "This code is used on {0} invoice or quote line(s): it cannot be deleted. Untick ""Active"" instead.", "Este código se usa en {0} línea(s) de factura o cotización: no se puede eliminar. Desmarque mejor «Activo»."), Ent(r, "NbUtilisations"))
                Else
                    If _sel = id Then _sel = 0
                    ok = T("Code supprimé.", "Code deleted.", "Código eliminado.")
                End If

            ElseIf act.StartsWith("delcomp:") Then
                Dim id As Integer : Integer.TryParse(act.Substring(8), id)
                Ligne("s1172DeleteTaxeComposante", P("@CompanyGUID", Company), P("@Id", id))
                ok = T("Composante retirée.", "Component removed.", "Componente retirado.")
            End If
        Catch ex As Exception
            err = T("L'enregistrement a échoué : ", "Saving failed: ", "El guardado falló: ") & ex.Message
        End Try

        Session("tcMsg") = If(err <> "", "err|" & err, "ok|" & ok)
        ' Après une action faite dans la fenêtre, on revient avec la fenêtre ouverte sur le même code.
        Dim fen As Boolean = act <> "base" AndAlso Not act.StartsWith("delcode:")
        Response.Redirect("~/wbfTaxeCodes.aspx" & If(_sel > 0, "?Id=" & _sel & If(fen, "&ouvrir=1", ""), If(err <> "" AndAlso act = "code:save", "?nouveau=1", "")), False)
        Context.ApplicationInstance.CompleteRequest()
    End Sub

    ' =========================================================================
    ' L'AFFICHAGE
    ' =========================================================================

    Private Sub Afficher()
        Dim ds As DataSet = ExecuteSQLds("s1167GetTaxeCodes", Params(P("@CompanyGUID", Company)))
        Dim codes As DataTable = ds.Tables(0), compos As DataTable = ds.Tables(1), taux As DataTable = ds.Tables(2)
        Dim sb As New StringBuilder()
        sb.Append("<input type='hidden' name='sel' value='" & _sel & "' />")
        Dim lienNouveau As String = "<a class='btn' href='wbfTaxeCodes.aspx?nouveau=1'>+ " & H(T("Nouveau code", "New code", "Nuevo código")) & "</a>"

        If codes.Rows.Count = 0 Then
            sb.Append("<div class='rien'>" & T("Aucun code de taxe pour cette compagnie. Créez les codes de base (TPS, TVQ, TPS/TVQ, TVH, détaxé, exonéré, hors champ) ou versez ceux de QuickBooks à l'étape 9 de l'importation.",
                                             "No tax code for this company. Create the base codes (GST, QST, GST/QST, HST, zero-rated, exempt, out of scope) or bring QuickBooks' codes over in step 9 of the import.",
                                             "Ningún código de impuesto para esta compañía. Cree los códigos base (TPS, TVQ, TPS/TVQ, TVH, tasa cero, exento, fuera de alcance) o traiga los de QuickBooks en el paso 9 de la importación.") &
                      "<br /><br /><button type='submit' class='btn primaire' name='act' value='base'>" & H(T("Créer les codes de base", "Create the base codes", "Crear los códigos base")) & "</button> " & lienNouveau & "</div>")
            If _nouveau Then sb.Append(Fenetre(Nothing, Nothing, Nothing))
            litContenu.Text = sb.ToString()
            Return
        End If

        Dim actifs As Integer = 0, inactifs As Integer = 0, aCompleter As Integer = 0
        For Each r As DataRow In codes.Rows
            If CBool(r("Actif")) Then actifs += 1 Else inactifs += 1
            If CBool(r("Actif")) AndAlso CBool(r("ACompleter")) Then aCompleter += 1
        Next
        sb.Append("<div class='tc-repere'>" &
                  Bloc(T("Codes actifs", "Active codes", "Códigos activos"), actifs.ToString(), "") &
                  Bloc(T("À compléter", "To complete", "Por completar"), aCompleter.ToString(), If(aCompleter > 0, "mi", "")) &
                  Bloc(T("Inactifs", "Inactive", "Inactivos"), inactifs.ToString(), "") &
                  "<span class='esp'></span>" & lienNouveau & "</div>")

        ' --- la liste des codes (pleine largeur) : le nom et le crayon ouvrent la fenêtre du code
        sb.Append("<table class='tc'><thead><tr><th>" & H(T("Code", "Code", "Código")) & "</th><th>" &
                  H(T("Composantes aujourd'hui", "Components today", "Componentes hoy")) & "</th><th class='n'>" & H(T("Total", "Total", "Total")) & "</th><th class='act'></th></tr></thead><tbody>")
        For Each r As DataRow In codes.Rows
            Dim id As Integer = Ent(r, "Id")
            Dim cls As String = If(id = _sel AndAlso Not _nouveau, "choisi", "") & If(CBool(r("Actif")), "", " inactif")
            Dim parts As New List(Of String)
            For Each c As DataRow In compos.Select("TaxeCodeId = " & id, "Ordre ASC")
                parts.Add(H(Txt(c, "Nom")) & " " & If(IsDBNull(c("Taux")), "—", Pct(c("Taux")) & " %"))
            Next
            sb.Append("<tr class='" & cls.Trim() & "'><td><a class='code' href='" & LienCode(id) & "'>" & H(Txt(r, "Nom")) & "</a>" &
                      If(Txt(r, "Description") <> "", "<span class='desc-code'>" & H(Txt(r, "Description")) & "</span>", "") & "<span class='fil'>" &
                      Etiquettes(r) & "</span></td><td>" &
                      If(parts.Count = 0, "<span class='fil'>" & H(T("aucune composante", "no component", "ningún componente")) & "</span>", String.Join(" + ", parts)) &
                      "</td><td class='n'>" & If(IsDBNull(r("TauxTotal")), "—", Pct(r("TauxTotal")) & " %") & "</td><td class='act'>" & Actions(r) & "</td></tr>")
        Next
        sb.Append("</tbody></table>")

        ' --- la fenêtre : nouveau code, ou le code choisi (?Id=…&ouvrir=1)
        If _nouveau Then
            sb.Append(Fenetre(Nothing, Nothing, Nothing))
        ElseIf _ouvrir Then
            Dim choisi() As DataRow = codes.Select("Id = " & _sel)
            If choisi.Length > 0 Then sb.Append(Fenetre(choisi(0), compos.Select("TaxeCodeId = " & _sel, "Ordre ASC"), taux))
        End If
        litContenu.Text = sb.ToString()
    End Sub

    Private Shared Function LienCode(id As Integer) As String
        Return "wbfTaxeCodes.aspx?Id=" & id & "&amp;ouvrir=1"
    End Function

    Private Function Etiquettes(r As DataRow, Optional avecOrigine As Boolean = True) As String
        Return Etiq(LibGenre(Txt(r, "Genre")), "gris") & Etiq(LibUsage(Txt(r, "Usage")), "gris") &
               If(CBool(r("Actif")), "", Etiq(T("Inactif", "Inactive", "Inactivo"), "gris")) &
               If(CBool(r("Actif")) AndAlso CBool(r("ACompleter")), Etiq(T("À compléter", "To complete", "Por completar"), "act"), "") &
               If(avecOrigine AndAlso Txt(r, "Origine") = "QBO", Etiq("QuickBooks", "bleu"), "")
    End Function

    ''' <summary>Crayon (ouvre la fenêtre du code, comme son nom) et poubelle (seulement si le code ne sert nulle part).</summary>
    Private Function Actions(r As DataRow) As String
        Dim id As Integer = Ent(r, "Id")
        Dim s As String = "<a class='ico-btn' href='" & LienCode(id) & "' title='" & H(T("Modifier le code et ses taux", "Edit the code and its rates", "Modificar el código y sus tasas")) & "'>" & ICO_CRAYON & "</a>"
        If Ent(r, "NbUtilisations") = 0 Then
            s &= "<button type='submit' class='ico-btn rouge' name='act' value='delcode:" & id & "' title='" & H(T("Supprimer le code (il ne sert nulle part)", "Delete the code (it is not used anywhere)", "Eliminar el código (no se usa en ninguna parte)")) & "'" &
                 " onclick=""if (!appConfirmClic(this, '" & JsTxt(String.Format(T("Supprimer le code « {0} », ses composantes et l'historique de ses taux ? Il ne sert dans aucune facture ni soumission.", "Delete the code ""{0}"", its components and the history of its rates? It is not used on any invoice or quote.", "¿Eliminar el código «{0}», sus componentes y el historial de sus tasas? No se usa en ninguna factura ni cotización."), Txt(r, "Nom"))) & "')) { return false; }"">" & ICO_POUBELLE & "</button>"
        Else
            s &= "<span class='ico-btn vide' title='" & H(String.Format(T("Utilisé dans {0} ligne(s) : ne peut pas être supprimé", "Used on {0} line(s): cannot be deleted", "Usado en {0} línea(s): no se puede eliminar"), Ent(r, "NbUtilisations"))) & "'></span>"
        End If
        Return s
    End Function

    Private Const ICO_CRAYON As String = "<svg viewBox='0 0 24 24' width='15' height='15' fill='none' stroke='currentColor' stroke-width='2' stroke-linecap='round' stroke-linejoin='round'><path d='M12 20h9'/><path d='M16.5 3.5a2.1 2.1 0 0 1 3 3L7 19l-4 1 1-4z'/></svg>"
    Private Const ICO_POUBELLE As String = "<svg viewBox='0 0 24 24' width='15' height='15' fill='none' stroke='currentColor' stroke-width='2' stroke-linecap='round' stroke-linejoin='round'><path d='M3 6h18'/><path d='M8 6V4h8v2'/><path d='M19 6l-1 14H6L5 6'/><path d='M10 11v6M14 11v6'/></svg>"

    ''' <summary>
    ''' La fenêtre d'un code (ouverte par son nom ou son crayon) : la fiche du code, puis ses
    ''' composantes et l'historique de leurs taux. Vide pour un nouveau code (les composantes
    ''' viennent après le premier enregistrement). Elle ne se ferme pas sur un clic à côté ;
    ''' après chaque action, la page revient avec la fenêtre ouverte sur le même code.
    ''' </summary>
    Private Function Fenetre(r As DataRow, compos() As DataRow, taux As DataTable) As String
        Dim sb As New StringBuilder()
        sb.Append("<div id='tcFond' class='tc-fond ouvert'><div class='tc-fen' role='dialog' aria-modal='true' aria-labelledby='tcFenTitre'>")
        sb.Append("<div class='tc-fen-tete'><div><h2 id='tcFenTitre'>" & H(If(r Is Nothing, T("Nouveau code de taxe", "New tax code", "Nuevo código de impuesto"), Txt(r, "Nom"))) & "</h2>" &
                  If(r Is Nothing, "", "<div class='fil-code'>" & Etiquettes(r, False) & "</div>") & "</div>" &
                  "<button type='button' class='ico-btn' onclick='tcFermer()' title='" & H(T("Fermer", "Close", "Cerrar")) & "'>✕</button></div>")
        sb.Append(AideFenetre())
        ' la fiche du code
        sb.Append("<div class='carte' data-entree='code:save'><h2>" & H(T("Le code", "The code", "El código")) & "</h2>")
        sb.Append("<input type='hidden' name='code_id' value='" & If(r Is Nothing, 0, Ent(r, "Id")) & "' /><div class='champs'>")
        sb.Append(Champ(T("Nom", "Name", "Nombre"), "<input type='text' class='nom' name='code_nom' id='tcNom' maxlength='200' value='" & H(Txt(r, "Nom")) & "' />"))
        sb.Append(ChampLarge(T("Description", "Description", "Descripción"), "<input type='text' class='desc' name='code_desc' maxlength='500' value='" & H(Txt(r, "Description")) & "' />"))
        sb.Append("</div><div class='champs' style='margin-top:10px'>")
        sb.Append(Champ(T("Genre", "Kind", "Tipo"), Liste("code_genre", If(r Is Nothing, "TAXABLE", Txt(r, "Genre")), {"TAXABLE", "DETAXE", "EXONERE", "HORS_CHAMP", "REDRESSEMENT"}, AddressOf LibGenre)))
        sb.Append(Champ(T("Usage", "Use", "Uso"), Liste("code_usage", If(r Is Nothing, "LES_DEUX", Txt(r, "Usage")), {"LES_DEUX", "VENTE", "ACHAT"}, AddressOf LibUsage)))
        sb.Append("<div class='champ coche'><label style='margin:0'><input type='checkbox' name='code_actif' value='1'" &
                  If(r Is Nothing OrElse CBool(r("Actif")), " checked", "") & " /> " & H(T("Actif", "Active", "Activo")) & "</label></div>")
        sb.Append("<span class='esp'></span><div class='champ'><button type='submit' class='btn primaire' name='act' value='code:save'>" & H(T("Enregistrer le code", "Save the code", "Guardar el código")) & "</button></div></div>")
        If r Is Nothing Then
            sb.Append("<p class='aide' style='margin:10px 0 0'>" & H(T("Enregistrez d'abord le code : ses composantes (TPS, TVQ…) et leurs taux s'ajoutent ensuite dans cette même fenêtre.", "Save the code first: its components (GST, QST…) and their rates are then added in this same window.", "Guarde primero el código: sus componentes (TPS, TVQ…) y sus tasas se agregan luego en esta misma ventana.")) & "</p>")
        End If
        sb.Append("</div>")
        ' ses composantes et leurs taux
        If r IsNot Nothing Then sb.Append(Composantes(r, compos, taux))
        sb.Append("<div class='tc-fen-pied'><button type='button' class='btn' onclick='tcFermer()'>" & H(T("Fermer", "Close", "Cerrar")) & "</button></div>")
        sb.Append("</div></div>")
        Return sb.ToString()
    End Function

    ''' <summary>L'aide détaillée de la fenêtre d'un code (repliée par défaut).</summary>
    Private Function AideFenetre() As String
        Dim sb As New StringBuilder()
        sb.Append("<details class='tc-aide'><summary>" & H(T("Comment fonctionne cette fenêtre ?", "How does this window work?", "¿Cómo funciona esta ventana?")) & "</summary><div class='tc-aide-corps'>")

        sb.Append("<h4>" & H(T("1. Le code", "1. The code", "1. El código")) & "</h4><p>" & T(
            "Un <b>code de taxe</b> est ce que vous choisissez sur chaque ligne de facture, de soumission ou de reçu (colonne « Tx »). Il dit quelles taxes s'appliquent à la ligne et à quel taux.",
            "A <b>tax code</b> is what you choose on each invoice, quote or receipt line (""Tx"" column). It says which taxes apply to the line and at what rate.",
            "Un <b>código de impuesto</b> es lo que elige en cada línea de factura, cotización o recibo (columna «Tx»). Indica qué impuestos se aplican a la línea y a qué tasa.") & "</p><ul>")
        sb.Append("<li>" & T("<b>Nom</b> : ce qui s'affiche dans les menus des factures et dans le PDF (colonne « Taxe »). Deux codes ne peuvent pas porter le même nom.",
                             "<b>Name</b>: what shows in the invoice menus and in the PDF (""Taxe"" column). Two codes cannot share a name.",
                             "<b>Nombre</b>: lo que aparece en los menús de las facturas y en el PDF (columna «Taxe»). Dos códigos no pueden tener el mismo nombre.") & "</li>")
        sb.Append("<li>" & T("<b>Description</b> : une note pour vous ; elle paraît sous le nom dans la liste.",
                             "<b>Description</b>: a note for you; it shows under the name in the list.",
                             "<b>Descripción</b>: una nota para usted; aparece bajo el nombre en la lista.") & "</li>")
        sb.Append("<li>" & T("<b>Genre</b> : <i>Taxable</i> (taxes calculées selon les composantes), <i>Détaxé</i> (taxable à 0 % : produits alimentaires de base, exportations ; les taxes payées sur vos achats restent récupérables), <i>Exonéré</i> (aucune taxe et pas de récupération : loyers résidentiels, services financiers, soins de santé), <i>Hors champ</i> (hors du régime de taxe : salaires, dons, pourboires), <i>Redressement</i> (correction d'une déclaration).",
                             "<b>Kind</b>: <i>Taxable</i> (taxes computed from the components), <i>Zero-rated</i> (taxable at 0%: basic groceries, exports; taxes paid on your purchases stay recoverable), <i>Exempt</i> (no tax and no recovery: residential rent, financial services, health care), <i>Out of scope</i> (outside the tax system: wages, donations, tips), <i>Adjustment</i> (correction of a return).",
                             "<b>Tipo</b>: <i>Gravable</i> (impuestos calculados según los componentes), <i>Tasa cero</i> (gravable al 0 %: alimentos básicos, exportaciones; los impuestos pagados en sus compras siguen siendo recuperables), <i>Exento</i> (sin impuesto ni recuperación: alquileres residenciales, servicios financieros, salud), <i>Fuera de alcance</i> (fuera del régimen: salarios, donativos, propinas), <i>Ajuste</i> (corrección de una declaración).") & "</li>")
        sb.Append("<li>" & T("<b>Usage</b> : où le code est proposé — factures clients et soumissions (<i>Ventes</i>), factures fournisseurs et reçus (<i>Achats</i>), ou les deux.",
                             "<b>Use</b>: where the code is offered — customer invoices and quotes (<i>Sales</i>), supplier invoices and receipts (<i>Purchases</i>), or both.",
                             "<b>Uso</b>: dónde se propone el código — facturas de clientes y cotizaciones (<i>Ventas</i>), facturas de proveedores y recibos (<i>Compras</i>), o ambos.") & "</li>")
        sb.Append("<li>" & T("<b>Actif</b> : décoché, le code n'est plus proposé sur les nouvelles lignes ; les documents qui l'utilisent déjà le gardent.",
                             "<b>Active</b>: unticked, the code is no longer offered on new lines; documents already using it keep it.",
                             "<b>Activo</b>: desmarcado, el código ya no se propone en las líneas nuevas; los documentos que ya lo usan lo conservan.") & "</li></ul>")
        sb.Append("<p>" & T("Cliquez sur <b>Enregistrer le code</b> pour garder ces changements.", "Click <b>Save the code</b> to keep these changes.", "Haga clic en <b>Guardar el código</b> para conservar estos cambios.") & "</p>")

        sb.Append("<h4>" & H(T("2. Les composantes", "2. The components", "2. Los componentes")) & "</h4><p>" & T(
            "Une <b>composante</b> est une taxe à l'intérieur du code. « TPS/TVQ » a deux composantes : la TPS (5 %) et la TVQ (9,975 %). Un code sans taxe (exonéré, détaxé, hors champ) n'en a aucune, ou une à 0 %.",
            "A <b>component</b> is one tax inside the code. ""GST/QST"" has two components: GST (5%) and QST (9.975%). A code without tax (exempt, zero-rated, out of scope) has none, or one at 0%.",
            "Un <b>componente</b> es un impuesto dentro del código. «TPS/TVQ» tiene dos componentes: la TPS (5 %) y la TVQ (9,975 %). Un código sin impuesto (exento, tasa cero, fuera de alcance) no tiene ninguno, o uno al 0 %.") & "</p><ul>")
        sb.Append("<li>" & T("<b>Taxe</b> : TPS ou TVH (colonne TPS des factures), TVQ ou TVP (colonne TVQ).",
                             "<b>Tax</b>: GST or HST (GST column of invoices), QST or PST (QST column).",
                             "<b>Impuesto</b>: TPS o TVH (columna TPS de las facturas), TVQ o TVP (columna TVQ).") & "</li>")
        sb.Append("<li>" & T("<b>Organisme</b> : à qui la taxe est remise — ARC (fédéral) ou RQ (Revenu Québec). Il sert au rapport de taxes.",
                             "<b>Agency</b>: who the tax is remitted to — CRA (federal) or RQ (Revenu Québec). It is used by the tax report.",
                             "<b>Organismo</b>: a quién se remite el impuesto — ARC (federal) o RQ (Revenu Québec). Sirve para el informe de impuestos.") & "</li>")
        sb.Append("<li>" & T("<b>Compte ventes</b> : le compte du plan comptable où va la taxe perçue sur vos ventes (une dette, par exemple 2200). <b>Compte achats</b> : le compte où va la taxe payée sur vos achats, à récupérer (par exemple 1450).",
                             "<b>Sales account</b>: the chart-of-accounts account that receives the tax collected on your sales (a liability, for example 2200). <b>Purchases account</b>: the account that receives the tax paid on your purchases, to recover (for example 1450).",
                             "<b>Cuenta ventas</b>: la cuenta del plan contable donde va el impuesto cobrado en sus ventas (una deuda, por ejemplo 2200). <b>Cuenta compras</b>: la cuenta donde va el impuesto pagado en sus compras, a recuperar (por ejemplo 1450).") & "</li>")
        sb.Append("<li>" & T("<b>Récupérable %</b> : la part de la taxe payée sur un achat que vous récupérez (crédit ou remboursement de taxe). 100 % en général ; 50 % pour les repas et frais de représentation. La part non récupérable s'ajoute à la dépense.",
                             "<b>Recoverable %</b>: the share of the tax paid on a purchase that you recover (input tax credit or refund). Usually 100%; 50% for meals and entertainment. The non-recoverable share is added to the expense.",
                             "<b>Recuperable %</b>: la parte del impuesto pagado en una compra que usted recupera (crédito o reembolso de impuesto). En general 100 %; 50 % para comidas y gastos de representación. La parte no recuperable se suma al gasto.") & "</li>")
        sb.Append("<li>" & T("<b>Enregistrer</b> garde les paramètres de la composante ; <b>Retirer</b> enlève la composante et tout son historique de taux.",
                             "<b>Save</b> keeps the component's settings; <b>Remove</b> takes away the component and its whole rate history.",
                             "<b>Guardar</b> conserva los parámetros del componente; <b>Retirar</b> quita el componente y todo su historial de tasas.") & "</li></ul>")

        sb.Append("<h4>" & H(T("3. Les taux et leur date effective", "3. Rates and their effective date", "3. Las tasas y su fecha efectiva")) & "</h4><p>" & T(
            "Chaque composante garde l'<b>historique de ses taux</b>. Un document (facture, soumission, reçu) prend toujours le taux <b>en vigueur à sa date</b> : une facture de 2025 garde l'ancien taux même après un changement.",
            "Each component keeps the <b>history of its rates</b>. A document (invoice, quote, receipt) always takes the rate <b>in effect on its date</b>: a 2025 invoice keeps the old rate even after a change.",
            "Cada componente conserva el <b>historial de sus tasas</b>. Un documento (factura, cotización, recibo) siempre toma la tasa <b>vigente en su fecha</b>: una factura de 2025 conserva la tasa anterior incluso después de un cambio.") & "</p><ul>")
        sb.Append("<li>" & T("<b>Le taux change</b> (par exemple la TPS passe à 6 % le 2027-07-01) : saisissez 6 dans « Nouveau taux % », la date 2027-07-01, puis <b>Ajouter le taux</b>. L'ancien taux reste ; le nouveau est « à venir », puis « en vigueur » le jour venu.",
                             "<b>The rate changes</b> (for example GST goes to 6% on 2027-07-01): enter 6 in ""New rate %"", the date 2027-07-01, then <b>Add the rate</b>. The old rate stays; the new one is ""upcoming"", then ""in effect"" on the day.",
                             "<b>La tasa cambia</b> (por ejemplo la TPS pasa al 6 % el 2027-07-01): ingrese 6 en «Nueva tasa %», la fecha 2027-07-01 y luego <b>Agregar la tasa</b>. La tasa anterior se conserva; la nueva queda «próxima» y luego «vigente» ese día.") & "</li>")
        sb.Append("<li>" & T("<b>Une erreur de saisie</b> : ajoutez le bon taux à la <b>même date</b> ; il remplace celui de cette date.",
                             "<b>An entry error</b>: add the right rate on the <b>same date</b>; it replaces the one of that date.",
                             "<b>Un error de captura</b>: agregue la tasa correcta en la <b>misma fecha</b>; reemplaza la de esa fecha.") & "</li>")
        sb.Append("<li>" & T("<b>✕</b> retire un taux de l'historique : seulement pour une erreur, car les documents de sa période l'utilisent. Une composante garde toujours au moins un taux.",
                             "<b>✕</b> removes a rate from the history: only for an error, since documents of its period use it. A component always keeps at least one rate.",
                             "<b>✕</b> retira una tasa del historial: solo para un error, ya que los documentos de su período la usan. Un componente siempre conserva al menos una tasa.") & "</li></ul>")

        sb.Append("<h4>" & H(T("4. Ajouter une composante", "4. Add a component", "4. Agregar un componente")) & "</h4><p>" & T(
            "En bas de la fenêtre : le nom, la taxe, l'organisme, les comptes, la part récupérable, puis le premier taux et sa date effective, et <b>Ajouter</b>.",
            "At the bottom of the window: the name, tax, agency, accounts, recoverable share, then the first rate and its effective date, and <b>Add</b>.",
            "Al pie de la ventana: el nombre, el impuesto, el organismo, las cuentas, la parte recuperable, luego la primera tasa y su fecha efectiva, y <b>Agregar</b>.") & "</p>")

        sb.Append("<h4>" & H(T("Bon à savoir", "Good to know", "Bueno saber")) & "</h4><ul>")
        sb.Append("<li>" & T("Dans un champ, la touche Entrée déclenche le bouton de son bloc (enregistrer le code, la composante ou ajouter le taux).",
                             "In a field, the Enter key triggers its block's button (save the code, the component or add the rate).",
                             "En un campo, la tecla Intro activa el botón de su bloque (guardar el código, el componente o agregar la tasa).") & "</li>")
        sb.Append("<li>" & T("Après chaque enregistrement, la fenêtre se rouvre sur le même code. Fermer, ✕ ou Échap la ferment ; un clic à côté ne la ferme pas.",
                             "After each save, the window reopens on the same code. Close, ✕ or Esc close it; a click outside does not.",
                             "Tras cada guardado, la ventana se vuelve a abrir en el mismo código. Cerrar, ✕ o Esc la cierran; un clic fuera no la cierra.") & "</li>")
        sb.Append("<li>" & T("Un code qui ne sert dans aucune facture ni soumission peut être supprimé par la poubelle de la liste ; sinon, décochez « Actif ».",
                             "A code not used on any invoice or quote can be deleted with the list's trash can; otherwise, untick ""Active"".",
                             "Un código que no se usa en ninguna factura ni cotización se puede eliminar con la papelera de la lista; si no, desmarque «Activo».") & "</li></ul>")
        sb.Append("</div></details>")
        Return sb.ToString()
    End Function

    Private Function Composantes(code As DataRow, compos() As DataRow, taux As DataTable) As String
        Dim sb As New StringBuilder()
        Dim jour As String = Date.Today.ToString("yyyy-MM-dd")
        sb.Append("<div class='carte'><h2>" & H(T("Composantes et taux", "Components and rates", "Componentes y tasas")) & "</h2>")
        sb.Append("<p class='aide'>" & H(T("Pour un changement de taux, saisissez le nouveau taux et sa date effective : il s'ajoute à l'historique, l'ancien reste. Même date qu'un taux existant : ce taux est corrigé.",
                                            "For a rate change, enter the new rate and its effective date: it is added to the history, the old one stays. Same date as an existing rate: that rate is corrected.",
                                            "Para un cambio de tasa, ingrese la nueva tasa y su fecha efectiva: se agrega al historial, la anterior se conserva. Misma fecha que una tasa existente: esa tasa se corrige.")) & "</p>")
        If compos.Length = 0 Then
            sb.Append("<p class='aide'><b>" & H(If(Txt(code, "Genre") = "TAXABLE",
                T("Ce code taxable n'a aucune composante : ajoutez-en une ci-dessous (par exemple TPS 5 %, avec la part récupérable sur les achats).", "This taxable code has no component: add one below (for example GST 5%, with the recoverable share on purchases).", "Este código gravable no tiene componentes: agregue uno abajo (por ejemplo TPS 5 %, con la parte recuperable en las compras)."),
                T("Ce code n'a aucune composante : c'est normal pour un code sans taxe.", "This code has no component: that is normal for a code without tax.", "Este código no tiene componentes: es normal para un código sin impuesto."))) & "</b></p>")
        End If

        For Each c As DataRow In compos
            Dim cid As Integer = Ent(c, "ComposanteId")
            sb.Append("<div class='compo' data-entree='comp:save:" & cid & "'><div class='tete'><h3>" & H(Txt(c, "Nom")) & "</h3>" &
                      If(IsDBNull(c("Taux")), Etiq(T("aucun taux en vigueur", "no rate in effect", "ninguna tasa vigente"), "act"),
                         Etiq(String.Format(T("{0} % aujourd'hui", "{0}% today", "{0} % hoy"), Pct(c("Taux"))), "ok")) &
                      "<span class='esp'></span><button type='submit' class='btn petit danger' name='act' value='delcomp:" & cid & "' onclick=""if (!appConfirmClic(this, '" &
                      JsTxt(T("Retirer cette composante et tous ses taux ?", "Remove this component and all its rates?", "¿Retirar este componente y todas sus tasas?")) & "')) { return false; }"">" &
                      H(T("Retirer", "Remove", "Retirar")) & "</button></div>")
            ' paramètres de la composante
            sb.Append("<div class='champs param'>" &
                      Champ(T("Nom", "Name", "Nombre"), "<input type='text' name='e_nom_" & cid & "' style='width:150px' maxlength='100' value='" & H(Txt(c, "Nom")) & "' />") &
                      Champ(T("Taxe", "Tax", "Impuesto"), Liste("e_type_" & cid, Txt(c, "TypeTaxe"), {"TPS", "TVQ", "TVH", "TVP", "AUTRE"}, AddressOf LibType)) &
                      Champ(T("Organisme", "Agency", "Organismo"), "<input type='text' class='org' name='e_org_" & cid & "' maxlength='10' value='" & H(Txt(c, "Organisme")) & "' title='ARC, RQ…' />") &
                      Champ(T("Compte ventes", "Sales account", "Cuenta ventas"), "<input type='text' class='cpt' name='e_cv_" & cid & "' maxlength='20' value='" & H(Txt(c, "CompteVente")) & "' />") &
                      Champ(T("Compte achats", "Purchases account", "Cuenta compras"), "<input type='text' class='cpt' name='e_ca_" & cid & "' maxlength='20' value='" & H(Txt(c, "CompteAchat")) & "' />") &
                      Champ(T("Récupérable %", "Recoverable %", "Recuperable %"), "<input type='text' class='pct' name='e_part_" & cid & "' value='" & Pct(c("PartRecuperable")) & "' />") &
                      "<div class='champ'><button type='submit' class='btn petit' name='act' value='comp:save:" & cid & "'>" & H(T("Enregistrer", "Save", "Guardar")) & "</button></div></div>")
            ' historique des taux
            sb.Append("<table class='hist'><thead><tr><th>" & H(T("Date effective", "Effective date", "Fecha efectiva")) & "</th><th class='n'>" & H(T("Taux", "Rate", "Tasa")) &
                      "</th><th>" & H(T("Note", "Note", "Nota")) & "</th><th></th></tr></thead><tbody>")
            For Each tr As DataRow In taux.Select("ComposanteId = " & cid, "DateEffective DESC")
                Dim vig As Boolean = CBool(tr("EnVigueur")), avenir As Boolean = CBool(tr("AVenir"))
                sb.Append("<tr" & If(vig, " class='vig'", "") & "><td>" & Convert.ToDateTime(tr("DateEffective")).ToString("yyyy-MM-dd") & " " &
                          If(vig, Etiq(T("en vigueur", "in effect", "vigente"), "ok"), If(avenir, Etiq(T("à venir", "upcoming", "próxima"), "bleu"), Etiq(T("ancien", "previous", "anterior"), "gris"))) &
                          "</td><td class='n'>" & Pct(tr("Taux")) & " %</td><td>" & H(Txt(tr, "Note")) & "</td><td class='n'>" &
                          "<button type='submit' class='btn petit danger' name='act' value='deltaux:" & Ent(tr, "Id") & "' onclick=""if (!appConfirmClic(this, '" &
                          JsTxt(T("Retirer ce taux ? À faire seulement pour une erreur de saisie : un ancien taux sert aux documents de sa période.", "Remove this rate? Only for an entry error: a previous rate is used by the documents of its period.", "¿Retirar esta tasa? Solo para un error de captura: una tasa anterior sirve a los documentos de su período.")) &
                          "')) { return false; }"">✕</button></td></tr>")
            Next
            sb.Append("</tbody></table>")
            ' nouveau taux
            sb.Append("<div class='champs' data-entree='taux:" & cid & "'>" &
                      Champ(T("Nouveau taux %", "New rate %", "Nueva tasa %"), "<input type='text' class='pct' name='tx_" & cid & "' />") &
                      Champ(T("Date effective", "Effective date", "Fecha efectiva"), "<input type='date' name='dt_" & cid & "' value='" & jour & "' />") &
                      Champ(T("Note", "Note", "Nota"), "<input type='text' class='note' name='nt_" & cid & "' maxlength='300' />") &
                      "<div class='champ'><button type='submit' class='btn primaire petit' name='act' value='taux:" & cid & "'>" & H(T("Ajouter le taux", "Add the rate", "Agregar la tasa")) & "</button></div></div></div>")
        Next

        ' nouvelle composante
        sb.Append("<div class='compo' data-entree='comp:add'><div class='tete'><h3>" & H(T("Ajouter une composante", "Add a component", "Agregar un componente")) & "</h3></div><div class='champs'>" &
                  Champ(T("Nom", "Name", "Nombre"), "<input type='text' name='cp_nom' style='width:150px' maxlength='100' placeholder='TPS' />") &
                  Champ(T("Taxe", "Tax", "Impuesto"), Liste("cp_type", "TPS", {"TPS", "TVQ", "TVH", "TVP", "AUTRE"}, AddressOf LibType)) &
                  Champ(T("Organisme", "Agency", "Organismo"), "<input type='text' class='org' name='cp_org' maxlength='10' placeholder='RQ' />") &
                  Champ(T("Compte ventes", "Sales account", "Cuenta ventas"), "<input type='text' class='cpt' name='cp_cv' maxlength='20' placeholder='2200' />") &
                  Champ(T("Compte achats", "Purchases account", "Cuenta compras"), "<input type='text' class='cpt' name='cp_ca' maxlength='20' placeholder='1450' />") &
                  Champ(T("Récupérable %", "Recoverable %", "Recuperable %"), "<input type='text' class='pct' name='cp_part' value='100' />") &
                  Champ(T("Taux %", "Rate %", "Tasa %"), "<input type='text' class='pct' name='cp_taux' />") &
                  Champ(T("Date effective", "Effective date", "Fecha efectiva"), "<input type='date' name='cp_date' value='" & jour & "' />") &
                  "<div class='champ'><button type='submit' class='btn petit' name='act' value='comp:add'>" & H(T("Ajouter", "Add", "Agregar")) & "</button></div></div></div>")
        sb.Append("</div>")
        Return sb.ToString()
    End Function

    ' =========================================================================
    ' PETITS OUTILS
    ' =========================================================================

    Private Function LibGenre(v As String) As String
        Select Case v
            Case "DETAXE" : Return T("Détaxé (0 %)", "Zero-rated (0%)", "Tasa cero (0 %)")
            Case "EXONERE" : Return T("Exonéré", "Exempt", "Exento")
            Case "HORS_CHAMP" : Return T("Hors champ", "Out of scope", "Fuera de alcance")
            Case "REDRESSEMENT" : Return T("Redressement", "Adjustment", "Ajuste")
            Case Else : Return T("Taxable", "Taxable", "Gravable")
        End Select
    End Function

    Private Function LibUsage(v As String) As String
        Select Case v
            Case "VENTE" : Return T("Ventes", "Sales", "Ventas")
            Case "ACHAT" : Return T("Achats", "Purchases", "Compras")
            Case Else : Return T("Ventes et achats", "Sales and purchases", "Ventas y compras")
        End Select
    End Function

    Private Function LibType(v As String) As String
        Select Case v
            Case "TPS" : Return T("TPS", "GST", "TPS")
            Case "TVQ" : Return T("TVQ", "QST", "TVQ")
            Case "TVH" : Return T("TVH", "HST", "TVH")
            Case "TVP" : Return T("TVP", "PST", "TVP")
            Case Else : Return T("Autre", "Other", "Otro")
        End Select
    End Function

    Private Shared Function Liste(nom As String, valeur As String, choix() As String, libelle As Func(Of String, String)) As String
        Dim sb As New StringBuilder("<select name='" & nom & "'>")
        For Each c As String In choix
            sb.Append("<option value='" & c & "'" & If(c = valeur, " selected", "") & ">" & H(libelle(c)) & "</option>")
        Next
        Return sb.Append("</select>").ToString()
    End Function

    Private Shared Function Champ(libelle As String, html As String) As String
        Return "<div class='champ'><label>" & H(libelle) & "</label>" & html & "</div>"
    End Function

    Private Shared Function ChampLarge(libelle As String, html As String) As String
        Return "<div class='champ large'><label>" & H(libelle) & "</label>" & html & "</div>"
    End Function

    Private Shared Function Bloc(libelle As String, valeur As String, genre As String) As String
        Return "<div class='" & genre & "'><div class='l'>" & H(libelle) & "</div><div class='v'>" & H(valeur) & "</div></div>"
    End Function

    Private Shared Function Etiq(texte As String, genre As String) As String
        Return "<span class='etiq " & genre & "'>" & H(texte) & "</span>"
    End Function

    Private Shared Function Choix(v As String, ParamArray permis() As String) As String
        For Each p As String In permis
            If String.Equals(v, p, StringComparison.OrdinalIgnoreCase) Then Return p
        Next
        Return permis(0)
    End Function

    Private Function F(nom As String) As String
        Return If(Request.Form(nom), "").Trim()
    End Function

    Private Shared Function P(nom As String, valeur As Object) As SqlParameter
        Return New SqlParameter(nom, If(valeur, DBNull.Value))
    End Function

    Private Shared Function Params(ParamArray ps() As SqlParameter) As Collection
        Dim c As New Collection
        For Each x As SqlParameter In ps : c.Add(x) : Next
        Return c
    End Function

    Private Function Ligne(proc As String, ParamArray ps() As SqlParameter) As DataRow
        Dim ds As DataSet = ExecuteSQLds(proc, Params(ps))
        If ds Is Nothing OrElse ds.Tables.Count = 0 OrElse ds.Tables(0).Rows.Count = 0 Then Return Nothing
        Return ds.Tables(0).Rows(0)
    End Function

    Private Function T(fr As String, en As String, es As String) As String
        Select Case CurrentLang
            Case "en" : Return en
            Case "es" : Return es
            Case Else : Return fr
        End Select
    End Function

    Private Shared ReadOnly FrCa As CultureInfo = CultureInfo.GetCultureInfo("fr-CA")

    Private Shared Function H(texte As String) As String
        Return HttpUtility.HtmlEncode(If(texte, ""))
    End Function

    Private Shared Function JsTxt(texte As String) As String
        Return H(HttpUtility.JavaScriptStringEncode(If(texte, "")))
    End Function

    Private Shared Function Txt(r As DataRow, col As String) As String
        If r Is Nothing OrElse Not r.Table.Columns.Contains(col) OrElse IsDBNull(r(col)) Then Return ""
        Return Convert.ToString(r(col))
    End Function

    Private Shared Function Ent(r As DataRow, col As String) As Integer
        If r Is Nothing OrElse Not r.Table.Columns.Contains(col) OrElse IsDBNull(r(col)) Then Return 0
        Return Convert.ToInt32(r(col))
    End Function

    Private Shared Function Pct(v As Object) As String
        If v Is Nothing OrElse IsDBNull(v) Then Return ""
        Return Convert.ToDecimal(v).ToString("0.####", FrCa)
    End Function

    ''' <summary>« 9,975 », « 9.975 », « 9,975 % » : tout se lit.</summary>
    Private Shared Function LirePct(texte As String, ByRef valeur As Decimal) As Boolean
        Dim t As String = If(texte, "").Replace("%", "").Replace(" ", "").Trim()
        If t = "" Then valeur = 0D : Return True
        If Decimal.TryParse(t.Replace(",", "."), NumberStyles.Number, CultureInfo.InvariantCulture, valeur) Then
            Return valeur >= 0D AndAlso valeur <= 100D
        End If
        Return False
    End Function

    Private Shared Function LireDate(texte As String, ByRef d As Date) As Boolean
        Return Date.TryParseExact(If(texte, "").Trim(), "yyyy-MM-dd", CultureInfo.InvariantCulture, DateTimeStyles.None, d)
    End Function

End Class
