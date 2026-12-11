Imports System
Imports System.Data
Imports System.Data.SqlClient
Imports Telerik.Web.UI
Imports Telerik.Web.UI.Editor.DialogControls



Public Class clsData
    Inherits System.Web.UI.Page

    ''' <summary>
    ''' Langue courante de l'interface (fr/en/es), conservée en Session.
    ''' Un paramètre ?lang=xx dans l'URL (sélecteur de langue du header) est
    ''' prioritaire et met à jour la Session ; sinon on relit la valeur mémorisée,
    ''' défaut « fr ». Ainsi la langue persiste d'une page à l'autre (menu de
    ''' gauche, etc.) sans devoir propager ?lang= sur chaque lien.
    ''' </summary>
    Public Property CurrentLang() As String
        Get
            Dim q As String = If(Request.QueryString("lang"), "").Trim().ToLowerInvariant()
            If q = "fr" OrElse q = "en" OrElse q = "es" Then
                Session("Lang") = q
                Return q
            End If
            Dim s As String = TryCast(Session("Lang"), String)
            If s = "fr" OrElse s = "en" OrElse s = "es" Then Return s
            Return "fr"
        End Get
        Set(value As String)
            Dim v As String = If(value, "").Trim().ToLowerInvariant()
            If v = "fr" OrElse v = "en" OrElse v = "es" Then Session("Lang") = v
        End Set
    End Property

    Private Function GetUserByEmail(email As String) As DataRow
        Try
            Dim p As New Collection
            p.Add(New SqlParameter("@Email", email))
            Dim ds As DataSet = ExecuteSQLds("s0200GetUserByEmail", p)
            If ds.Tables(0).Rows.Count > 0 Then Return ds.Tables(0).Rows(0)
        Catch ex As Exception
            ' Ne pas révéler les détails au user
            System.Diagnostics.Debug.WriteLine("Login error: " & ex.Message)
        End Try
        Return Nothing
    End Function
    Private Function GetUserById(UserId As Integer) As DataRow
        Try
            Dim p As New Collection
            p.Add(New SqlParameter("@Id", UserId))
            Dim ds As DataSet = ExecuteSQLds("s0314GetUserByUserId", p)
            If ds.Tables(0).Rows.Count > 0 Then Return ds.Tables(0).Rows(0)
        Catch ex As Exception
            ' Ne pas révéler les détails au user
            System.Diagnostics.Debug.WriteLine("Login error: " & ex.Message)
        End Try
        Return Nothing
    End Function


    Public Property IsAccountant() As Boolean
        Get
            Try
                If Session("IsAccountant") Is Nothing Then
                    Dim userRow As DataRow = GetUserById(UserId)
                    Session("IsAccountant") = CType(userRow("IsAccountant"), Boolean)
                End If
                Return Session("IsAccountant")
            Catch ex As Exception
                Return False
            End Try
        End Get
        Set(ByVal Value As Boolean)
            Session("IsAccountant") = Value
        End Set
    End Property

    ''' <summary>
    ''' Vrai quand le comptable a choisi « Portail comptable » dans le sélecteur
    ''' de l'en-tête : le menu de gauche et les pages basculent sur l'espace du
    ''' cabinet. Mis à False dès qu'il entre dans une compagnie (dossier).
    ''' </summary>
    Public Property EnPortailComptable() As Boolean
        Get
            Try
                ' Jamais défini explicitement : un comptable démarre dans le portail
                ' par défaut (le sélecteur de l'en-tête se positionne sur « Portail
                ' comptable »). Dès qu'il entre dans un dossier, la valeur est posée
                ' (False) et prime ; un non-comptable reste toujours hors portail.
                If Session("PortailComptable") Is Nothing Then Return IsAccountant
                Return CBool(Session("PortailComptable"))
            Catch
                Return False
            End Try
        End Get
        Set(ByVal Value As Boolean)
            Session("PortailComptable") = Value
        End Set
    End Property


    Public Property isAdmin() As Boolean
        Get
            Try
                If Session("isAdmin") Is Nothing Then
                    Dim userRow As DataRow = GetUserById(UserId)
                    Session("isAdmin") = CType(userRow("isAdmin"), Boolean)
                End If
                Return Session("isAdmin")
            Catch ex As Exception
                Return False
            End Try
        End Get
        Set(ByVal Value As Boolean)
            Session("isAdmin") = Value
        End Set
    End Property

    Public Property isAuthenticated() As Boolean
        Get
            Try
                If UserId = 0 Then
                    Return False
                End If
                Return True

            Catch ex As Exception
                Return False
            End Try
        End Get
        Set(ByVal Value As Boolean)

        End Set
    End Property
    Public Property Abonnement() As String
        Get
            Try
                If String.IsNullOrEmpty(Session("Abonnement")) Then
                    Session("Abonnement") = ""
                End If

                Return Session("Abonnement")
            Catch ex As Exception
                Return ""
            End Try

        End Get
        Set(ByVal Value As String)
            Session("Abonnement") = Value
        End Set
    End Property


    Public Property Company() As Guid
        Get
            Try
                If Session("Company") Is Nothing Then
                    Session("Company") = Guid.Parse("00000000-0000-0000-0000-000000000000")
                End If

                Return Session("Company")
            Catch ex As Exception
                Return Guid.Empty
            End Try

        End Get
        Set(ByVal Value As Guid)
            Session("Company") = Value
        End Set
    End Property

    ''' <summary>(T503) Le régime de taxes de la compagnie de session (province → taux et noms des taxes), lu une fois par requête.</summary>
    Public Function RegimeTaxe() As clsRegimeTaxe
        Const cle As String = "__regimeTaxe"
        Dim ctx = HttpContext.Current
        If ctx IsNot Nothing AndAlso TypeOf ctx.Items(cle) Is clsRegimeTaxe Then Return DirectCast(ctx.Items(cle), clsRegimeTaxe)
        Dim x As clsRegimeTaxe
        Try
            Dim p As New Collection
            p.Add(New SqlParameter("@CompanyGUID", Company))
            Dim ds As DataSet = ExecuteSQLds("s1125GetRegimeTaxe", p)
            x = clsRegimeTaxe.DepuisLigne(If(ds IsNot Nothing AndAlso ds.Tables.Count > 0 AndAlso ds.Tables(0).Rows.Count > 0, ds.Tables(0).Rows(0), Nothing))
        Catch
            x = New clsRegimeTaxe()
        End Try
        If ctx IsNot Nothing Then ctx.Items(cle) = x
        Return x
    End Function

    ''' <summary>(T504) Les taxes d une vente au client donné : TPS/TVH de la province du client, 2e taxe
    ''' seulement dans la province de la compagnie, 0 hors Canada. Sans client : régime de la compagnie.</summary>
    Public Function RegimeTaxeTiers(partyGuid As Guid) As clsRegimeTaxe
        If partyGuid = Guid.Empty Then Return RegimeTaxe()
        Dim cle As String = "__regimeTaxe_" & partyGuid.ToString()
        Dim ctx = HttpContext.Current
        If ctx IsNot Nothing AndAlso TypeOf ctx.Items(cle) Is clsRegimeTaxe Then Return DirectCast(ctx.Items(cle), clsRegimeTaxe)
        Dim x As clsRegimeTaxe
        Try
            Dim p As New Collection
            p.Add(New SqlParameter("@CompanyGUID", Company))
            p.Add(New SqlParameter("@PartyGUID", partyGuid))
            Dim ds As DataSet = ExecuteSQLds("s1128GetRegimeTaxeTiers", p)
            If ds Is Nothing OrElse ds.Tables.Count = 0 OrElse ds.Tables(0).Rows.Count = 0 Then Return RegimeTaxe()
            x = clsRegimeTaxe.DepuisLigne(ds.Tables(0).Rows(0))
        Catch
            Return RegimeTaxe()
        End Try
        If ctx IsNot Nothing Then ctx.Items(cle) = x
        Return x
    End Function

    Public Property UserId() As Integer
        Get
            Try
                If Session("UserId") Is Nothing Then
                    Session("UserId") = 0
                End If

                Return Session("UserId")
            Catch ex As Exception
                Return 0
            End Try

        End Get
        Set(ByVal Value As Integer)

            Session("UserId") = Value



        End Set
    End Property

    Public Property CompanyName() As String
        Get
            Try
                ' Nom de la compagnie COURANTE (celle de session), pas la compagnie
                ' maison de l'utilisateur : le comptable change de dossier via le
                ' sélecteur, le nom doit suivre. Relu dans la base à chaque requête
                ' (cache de la seule requête, HttpContext.Items) : un nom modifié dans
                ' les Paramètres paraît tout de suite dans l'en-tête et les rapports.
                Dim ctx As HttpContext = HttpContext.Current
                Dim cle As String = "CompanyName:" & Company.ToString()
                If ctx.Items(cle) Is Nothing Then ctx.Items(cle) = GetCompanyNameByGuid(Company)
                Return CStr(ctx.Items(cle))
            Catch ex As Exception
                Return ""
            End Try
        End Get
        Set(ByVal Value As String)
            HttpContext.Current.Items("CompanyName:" & Company.ToString()) = Value
        End Set
    End Property

    ''' <summary>Nom d'une compagnie par son GUID (s0918GetCompanyName → fCompanyName).</summary>
    Private Function GetCompanyNameByGuid(cg As Guid) As String
        Try
            Dim p As New Collection
            p.Add(New SqlParameter("@CompanyGUID", cg))
            Dim ds As DataSet = ExecuteSQLds("s0918GetCompanyName", p)
            If ds IsNot Nothing AndAlso ds.Tables.Count > 0 AndAlso ds.Tables(0).Rows.Count > 0 Then
                Return CStr(ds.Tables(0).Rows(0)("Name"))
            End If
        Catch
        End Try
        Return ""
    End Function

    Public Property UserFirstName() As String
        Get
            Try
                If String.IsNullOrEmpty(Session("UserFirstName")) Then

                    Dim userRow As DataRow = GetUserById(UserId)
                    Session("UserFirstName") = CType(userRow("FirstName"), String)
                End If
                Return Session("UserFirstName")
            Catch ex As Exception
                Return ""
            End Try
        End Get
        Set(ByVal Value As String)
            Session("UserFirstName") = Value
        End Set
    End Property

    Public Property UserLastName() As String
        Get
            Try
                If String.IsNullOrEmpty(Session("UserLastName")) Then

                    Dim userRow As DataRow = GetUserById(UserId)
                    Session("UserLastName") = CType(userRow("LastName"), String)
                End If
                Return Session("UserLastName")
            Catch ex As Exception
                Return ""
            End Try
        End Get
        Set(ByVal Value As String)
            Session("UserLastName") = Value
        End Set
    End Property
    Public Property UserEmail() As String
        Get
            Try
                If String.IsNullOrEmpty(Session("UserEmail")) Then

                    Dim userRow As DataRow = GetUserById(UserId)
                    Session("UserEmail") = CType(userRow("Email"), String)
                End If
                Return Session("UserEmail")
            Catch ex As Exception
                Return ""
            End Try
        End Get
        Set(ByVal Value As String)
            Session("UserEmail") = Value
        End Set
    End Property


    Private m_ConnectionString As String = ""
    Public Property ConnectionString() As String
        Get
            Try

                If m_ConnectionString.Length = 0 Then
                    Dim sConnect As String = System.Configuration.ConfigurationManager.AppSettings("ConnectionString")
                    m_ConnectionString = sConnect
                End If
                Return m_ConnectionString
            Catch ex As Exception
                Return ""
            End Try

        End Get
        Set(ByVal Value As String)
            m_ConnectionString = Value
        End Set
    End Property

    ' -------------------------------------------------------------------------
    ' Connection vers la BD MailService (insertion dans T400Mails pour envoi).
    ' Utilisée par les méthodes ExecuteSQLMail / ExecuteSQLdsMail.
    ' -------------------------------------------------------------------------
    Private m_ConnectionStringMail As String = ""
    Public Property ConnectionStringMail() As String
        Get
            Try
                If m_ConnectionStringMail.Length = 0 Then
                    Dim sConnect As String = System.Configuration.ConfigurationManager.AppSettings("ConnectionStringMail")
                    m_ConnectionStringMail = sConnect
                End If
                Return m_ConnectionStringMail
            Catch ex As Exception
                Return ""
            End Try
        End Get
        Set(ByVal Value As String)
            m_ConnectionStringMail = Value
        End Set
    End Property

    ' -------------------------------------------------------------------------
    ' Exécute une stored procedure dans la BD MailService.
    ' Équivalent de ExecuteSQL mais sur la 2e connection string.
    ' -------------------------------------------------------------------------
    Public Sub ExecuteSQLMail(ByVal SQLStatement As String, AllParameters As Collection)
        Dim DRconn As SqlClient.SqlConnection
        DRconn = New SqlClient.SqlConnection(ConnectionStringMail)

        Dim oCom As New SqlClient.SqlCommand
        oCom.CommandText = SQLStatement
        oCom.Connection = DRconn
        oCom.CommandType = CommandType.StoredProcedure

        For Each oParam As Data.SqlClient.SqlParameter In AllParameters
            oCom.Parameters.Add(oParam)
        Next

        oCom.Connection.Open()
        oCom.ExecuteNonQuery()
        oCom.Connection.Close()
    End Sub

    ' -------------------------------------------------------------------------
    ' Exécute une stored procedure dans MailService et retourne un DataSet.
    ' Utile quand la proc retourne l'Id du mail inséré (OUTPUT INSERTED.Id).
    ' -------------------------------------------------------------------------
    Public Function ExecuteSQLdsMail(ByVal SQLStatement As String, AllParameters As Collection) As DataSet
        Dim DRconn As SqlClient.SqlConnection
        DRconn = New SqlClient.SqlConnection(ConnectionStringMail)
        Dim MyDA As New SqlClient.SqlDataAdapter

        Dim oCom As New SqlClient.SqlCommand
        oCom.CommandText = SQLStatement
        oCom.Connection = DRconn
        oCom.CommandType = CommandType.StoredProcedure
        MyDA.SelectCommand = oCom

        For Each oParam As Data.SqlClient.SqlParameter In AllParameters
            oCom.Parameters.Add(oParam)
        Next

        Dim oDs As New DataSet
        MyDA.Fill(oDs)
        Return oDs
    End Function

    Public Sub ExecuteSQL(ByVal SQLStatement As String)
        GarderLectureSeule(SQLStatement, True)    ' T395
        Dim oCom As New SqlClient.SqlCommand
        oCom.CommandText = SQLStatement
        oCom.Connection = New SqlClient.SqlConnection(ConnectionString)
        oCom.CommandType = CommandType.StoredProcedure
        oCom.Connection.Open()
        oCom.ExecuteNonQuery()
        oCom.Connection.Close()
    End Sub
    Public Sub ExecuteSQL(ByVal SQLStatement As String, AllParameters As Collection)
        GarderLectureSeule(SQLStatement, True)    ' T395 : accès restreint = lecture seule
        Dim DRconn As SqlClient.SqlConnection
        DRconn = New SqlClient.SqlConnection(ConnectionString)


        Dim oCom As New SqlClient.SqlCommand
        oCom.CommandText = SQLStatement
        oCom.Connection = DRconn
        oCom.CommandType = CommandType.StoredProcedure


        For Each oParam As Data.SqlClient.SqlParameter In AllParameters
            oCom.Parameters.Add(oParam)
        Next

        oCom.Connection.Open()
        oCom.ExecuteNonQuery()
        oCom.Connection.Close()

    End Sub
    ''' <summary>
    ''' Affiche un message à l'utilisateur via la boîte définie dans Site.Master.
    '''
    ''' N'utilise PAS radalert : appelé depuis un script de démarrage, il s'exécute
    ''' avant que Telerik ait créé son RadWindowManager côté client et lève
    ''' « Cannot read properties of undefined (reading 'radalert') ». L'exception
    ''' interrompt le traitement de la réponse AJAX, après quoi la page ne réagit
    ''' plus aux clics suivants.
    ''' </summary>
    ''' <param name="msg">Texte affiché (inséré via textContent, jamais interprété).</param>
    ''' <param name="title">Titre de la boîte ; « Information » si vide.</param>
    Public Sub ShowMessageBox(msg As String, Optional title As String = "")
        Dim script As String = "showAppMessage('" & HttpUtility.JavaScriptStringEncode(If(msg, "")) &
                               "','" & HttpUtility.JavaScriptStringEncode(If(title, "")) & "');"
        ScriptManager.RegisterStartupScript(Me, Me.GetType(), "appMsg", script, True)
    End Sub

    ' ══════════════════════════════════════════════════════════════════════
    '  Cloisonnement par compagnie (T306)
    '  Tout identifiant qui revient du navigateur — adresse, champ caché,
    '  argument AJAX — doit être confronté à la compagnie de la session AVANT
    '  de lire ou de modifier l'enregistrement : la plupart des procédures
    '  « par Id » ne reçoivent pas la compagnie et ne peuvent pas le faire.
    ' ══════════════════════════════════════════════════════════════════════

    ''' <summary>
    ''' Vrai si l'enregistrement appartient à la compagnie de la session.
    ''' Types : PARTY, ADRESSE, DOCUMENT, ECRITURE, TEMPLATE, PRODUIT, COMPTE, PARAM, IMPORT.
    ''' </summary>
    Public Function Appartient(type As String, id As Integer) As Boolean
        If id <= 0 Then Return False
        Try
            Dim p As New Collection
            p.Add(New SqlClient.SqlParameter("@CompanyGUID", Company))
            p.Add(New SqlClient.SqlParameter("@Type", type))
            p.Add(New SqlClient.SqlParameter("@Id", id))
            Dim ds As DataSet = ExecuteSQLds("s0891AppartientCompagnie", p)
            Return ds IsNot Nothing AndAlso ds.Tables.Count > 0 AndAlso ds.Tables(0).Rows.Count > 0 AndAlso
                   Convert.ToBoolean(ds.Tables(0).Rows(0)("Ok"))
        Catch
            ' Dans le doute, on refuse.
            Return False
        End Try
    End Function

    ''' <summary>Même contrôle pour un reçu numérisé, identifié par son imageGUID (type RECU).</summary>
    Public Function AppartientRecu(imageGuid As Guid) As Boolean
        Try
            Dim p As New Collection
            p.Add(New SqlClient.SqlParameter("@CompanyGUID", Company))
            p.Add(New SqlClient.SqlParameter("@Type", "RECU"))
            p.Add(New SqlClient.SqlParameter("@Guid", imageGuid))
            Dim ds As DataSet = ExecuteSQLds("s0891AppartientCompagnie", p)
            Return ds IsNot Nothing AndAlso ds.Tables.Count > 0 AndAlso ds.Tables(0).Rows.Count > 0 AndAlso
                   Convert.ToBoolean(ds.Tables(0).Rows(0)("Ok"))
        Catch
            Return False
        End Try
    End Function

    ''' <summary>
    ''' Arrête la requête (403) si l'enregistrement n'est pas à la compagnie de
    ''' la session. À appeler dès qu'un identifiant est lu dans l'adresse.
    ''' </summary>
    Public Sub ExigerAppartenance(type As String, id As Integer)
        If Appartient(type, id) Then Return
        Response.Clear()
        Response.StatusCode = 403
        Response.Write("Accès refusé.")
        Response.End()
    End Sub

    Public Function ExecuteSQLds(ByVal SQLStatement As String) As DataSet
        GarderLectureSeule(SQLStatement, False)   ' T395
        Dim oDa As New SqlClient.SqlDataAdapter(SQLStatement, ConnectionString)
        Dim oDs As New DataSet
        oDa.Fill(oDs)
        Return oDs
    End Function

    Public Function ExecuteSQLds(ByVal SQLStatement As String, AllParameters As Collection) As DataSet
        GarderLectureSeule(SQLStatement, False)   ' T395 : accès restreint = lecture seule
        Dim DRconn As SqlClient.SqlConnection
        DRconn = New SqlClient.SqlConnection(ConnectionString)
        Dim MyDA As New SqlClient.SqlDataAdapter

        Dim oCom As New SqlClient.SqlCommand
        oCom.CommandText = SQLStatement
        oCom.Connection = DRconn
        oCom.CommandType = CommandType.StoredProcedure
        MyDA.SelectCommand = oCom

        For Each oParam As Data.SqlClient.SqlParameter In AllParameters
            oCom.Parameters.Add(oParam)
        Next

        Dim oDs As New DataSet
        MyDA.Fill(oDs)
        Return oDs

    End Function

    Sub SetDDL(ByVal oDDL As System.Web.UI.WebControls.DropDownList, ByVal DisplayName As String, ByVal KeyField As String, ByVal SQLStatement As String)

        Dim oCon As New SqlClient.SqlConnection(Me.ConnectionString)
        oCon.Open()
        Dim oCom As New SqlClient.SqlCommand(SQLStatement, oCon)
        oCom.CommandType = CommandType.StoredProcedure
        Dim oDr As SqlClient.SqlDataReader
        oDr = oCom.ExecuteReader
        oDDL.Items.Clear()
        Do While oDr.Read()
            Dim MyItem As New ListItem(CheckStringNull(oDr(DisplayName)), CheckStringNull(oDr(KeyField).ToString))
            oDDL.Items.Add(MyItem)
        Loop
        oDr.Close()
        oCom.Connection.Close()
        oCon.Close()

    End Sub

    Sub SetDDL(ByVal oDDL As RadDropDownList, ByVal DisplayName As String, ByVal KeyField As String, ByVal SQLStatement As String, AllParameters As Collection)




        Dim oCon As New SqlClient.SqlConnection(Me.ConnectionString)
        oCon.Open()
        Dim oCom As New SqlClient.SqlCommand(SQLStatement, oCon)

        For Each oParam As Data.SqlClient.SqlParameter In AllParameters
            oCom.Parameters.Add(oParam)
        Next
        oCom.CommandType = CommandType.StoredProcedure
        Dim oDr As SqlClient.SqlDataReader
        oDr = oCom.ExecuteReader
        oDDL.Items.Clear()
        Do While oDr.Read()
            Dim MyItem As New DropDownListItem(CheckStringNull(oDr(DisplayName)), CheckStringNull(oDr(KeyField).ToString))
            oDDL.Items.Add(MyItem)

        Loop
        oDr.Close()
        oCom.Connection.Close()
        oCon.Close()

        For Each oItem As DropDownListItem In oDDL.Items
            oItem.Selected = False
        Next

    End Sub



    Sub SetDDL(ByVal oDDL As RadDropDownList, ByVal DisplayName As String, ByVal KeyField As String, ByVal SQLStatement As String)

        Dim oCon As New SqlClient.SqlConnection(Me.ConnectionString)
        oCon.Open()





        Dim oCom As New SqlClient.SqlCommand(SQLStatement, oCon)
        oCom.CommandType = CommandType.StoredProcedure
        Dim oDr As SqlClient.SqlDataReader
        oDr = oCom.ExecuteReader
        oDDL.Items.Clear()
        Do While oDr.Read()
            Dim MyItem As New DropDownListItem(CheckStringNull(oDr(DisplayName)), CheckStringNull(oDr(KeyField).ToString))
            oDDL.Items.Add(MyItem)

        Loop
        oDr.Close()
        oCom.Connection.Close()
        oCon.Close()

        For Each oItem As DropDownListItem In oDDL.Items
            oItem.Selected = False
        Next

    End Sub


    Sub SetDDL(ByVal oDDL As RadDropDownList, ByVal DisplayName As String, ByVal KeyField As String, ByVal SQLStatement As String, ByVal SetSelectedValue As Integer)

        Dim oCon As New SqlClient.SqlConnection(Me.ConnectionString)
        oCon.Open()
        Dim oCom As New SqlClient.SqlCommand(SQLStatement, oCon)
        oCom.CommandType = CommandType.StoredProcedure
        Dim oDr As SqlClient.SqlDataReader
        oDr = oCom.ExecuteReader
        oDDL.Items.Clear()
        Do While oDr.Read()
            Dim MyItem As New DropDownListItem(CheckStringNull(oDr(DisplayName)), CheckStringNull(oDr(KeyField).ToString))
            If SetSelectedValue = oDr(KeyField) Then MyItem.Selected = True
            oDDL.Items.Add(MyItem)

        Loop
        oDr.Close()
        oCom.Connection.Close()
        oCon.Close()

        For Each oItem As DropDownListItem In oDDL.Items
            oItem.Selected = False

        Next
        For Each oItem As DropDownListItem In oDDL.Items
            If SetSelectedValue = oItem.Value Then
                oItem.Selected = True
                Exit For
            End If
        Next

    End Sub


    Sub SetDDL(ByVal oDDL As System.Web.UI.WebControls.DropDownList, ByVal DisplayName As String, ByVal KeyField As String, ByVal SQLStatement As String, ByVal SetSelectedValue As Integer)

        Dim oCon As New SqlClient.SqlConnection(Me.ConnectionString)
        oCon.Open()
        Dim oCom As New SqlClient.SqlCommand(SQLStatement, oCon)
        oCom.CommandType = CommandType.StoredProcedure
        Dim oDr As SqlClient.SqlDataReader
        oDr = oCom.ExecuteReader
        oDDL.Items.Clear()
        Do While oDr.Read()
            Dim MyItem As New ListItem(CheckStringNull(oDr(DisplayName)), CheckStringNull(oDr(KeyField).ToString))
            If SetSelectedValue = oDr(KeyField) Then MyItem.Selected = True
            oDDL.Items.Add(MyItem)

        Loop
        oDr.Close()
        oCom.Connection.Close()
        oCon.Close()

        For Each oItem As ListItem In oDDL.Items
            oItem.Selected = False

        Next
        For Each oItem As ListItem In oDDL.Items
            If SetSelectedValue = oItem.Value Then
                oItem.Selected = True
                Exit For
            End If
        Next

    End Sub
    Private Function CheckStringNull(ByVal oObj As Object) As Object
        If IsDBNull(oObj) Then
            Return ""
        Else
            Return oObj
        End If
    End Function
    Public Function ToDoubleAnyCulture(value As String) As Double

        If String.IsNullOrWhiteSpace(value) Then
            Return 0
        End If

        value = value.Trim()

        ' enlever espaces
        value = value.Replace(" ", "")

        ' trouver le dernier séparateur
        Dim lastDot = value.LastIndexOf("."c)
        Dim lastComma = value.LastIndexOf(","c)

        Dim decimalPos = Math.Max(lastDot, lastComma)

        If decimalPos >= 0 Then
            Dim intPart = value.Substring(0, decimalPos)
            Dim decPart = value.Substring(decimalPos + 1)

            ' enlever autres séparateurs
            intPart = intPart.Replace(".", "").Replace(",", "")

            value = intPart & "." & decPart
        End If

        Dim result As Double

        If Double.TryParse(value,
        Globalization.NumberStyles.Float,
        Globalization.CultureInfo.InvariantCulture,
        result) Then

            Return result
        End If

        Return 0

    End Function

    Public Function FormatQty(value As Object) As String

        If value Is Nothing OrElse IsDBNull(value) Then
            Return ""
        End If

        Dim s As String = value.ToString().Trim()

        ' normaliser
        s = s.Replace(",", ".")

        Dim n As Double

        If Not Double.TryParse(s,
        Globalization.NumberStyles.Any,
        Globalization.CultureInfo.InvariantCulture,
        n) Then

            Return ""
        End If

        ' max 2 décimales
        n = Math.Floor(n * 100) / 100

        Dim result As String = n.ToString("0.##", Globalization.CultureInfo.InvariantCulture)

        Return result

    End Function


    Public Function FormatUnitPrice(value As String) As String

        If String.IsNullOrWhiteSpace(value) Then
            Return ""
        End If

        ' normaliser
        value = value.Trim()
        value = value.Replace(",", ".")
        ' T468 : garder le signe moins (remboursement, note de crédit) ; il était retiré.
        Dim negatif As Boolean = value.StartsWith("-")

        ' garder seulement chiffres et .
        Dim clean As String = ""
        For Each c As Char In value
            If Char.IsDigit(c) Or c = "."c Then
                clean &= c
            End If
        Next

        ' un seul point
        Dim firstDot = clean.IndexOf("."c)
        If firstDot >= 0 Then

            Dim left = clean.Substring(0, firstDot)
            Dim right = clean.Substring(firstDot + 1).Replace(".", "")

            ' max 2 décimales
            If right.Length > 2 Then
                right = right.Substring(0, 2)
            End If

            clean = left & "." & right

        End If

        If negatif AndAlso clean <> "" Then clean = "-" & clean

        Dim n As Double

        If Not Double.TryParse(clean, Globalization.NumberStyles.Any,
                           Globalization.CultureInfo.InvariantCulture, n) Then
            Return ""
        End If

        Dim dec = n.ToString("0.00", Globalization.CultureInfo.InvariantCulture)

        If dec.EndsWith(".00") Then
            Return CInt(n).ToString()
        End If

        Return dec

    End Function
    'Sub SetDDL(ByVal oDDL As System.Web.UI.WebControls.DropDownList, ByVal DisplayName As String, ByVal KeyField As String, ByVal SQLStatement As String, DefaultValue As Integer)



    '    Dim oCon As New SqlClient.SqlConnection(Me.ConnectionString)
    '    oCon.Open()
    '    Dim oCom As New SqlClient.SqlCommand("exec " & SQLStatement, oCon)
    '    Dim oDr As SqlClient.SqlDataReader
    '    oDr = oCom.ExecuteReader
    '    oDDL.Items.Clear()
    '    Do While oDr.Read()

    '        Dim MyItem As New ListItem(CheckStringNull(oDr(DisplayName)), CheckStringNull(oDr(KeyField).ToString))

    '        If oDr(KeyField) = DefaultValue Then
    '            MyItem.Selected = True
    '            oDDL.SelectedValue = DefaultValue.ToString
    '        End If
    '        oDDL.Items.Add(MyItem)

    '    Loop
    '    oDr.Close()
    '    oCom.Connection.Close()
    '    oCon.Close()

    'End Sub



    'Sub SetDDL(ByVal oDDL As System.Web.UI.WebControls.DropDownList, ByVal DisplayName As String, ByVal KeyField As String, ByVal SQLStatement As String)



    '    Dim oCon As New SqlClient.SqlConnection(Me.ConnectionString)
    '    oCon.Open()
    '    Dim oCom As New SqlClient.SqlCommand("exec " & SQLStatement, oCon)
    '    Dim oDr As SqlClient.SqlDataReader
    '    oDr = oCom.ExecuteReader
    '    oDDL.Items.Clear()
    '    Do While oDr.Read()

    '        Dim MyItem As New ListItem(CheckStringNull(oDr(DisplayName)), CheckStringNull(oDr(KeyField).ToString))

    '        oDDL.Items.Add(MyItem)

    '    Loop
    '    oDr.Close()
    '    oCom.Connection.Close()
    '    oCon.Close()

    'End Sub




    Sub SetListBox(ByVal oDDL As System.Web.UI.WebControls.ListBox, ByVal DisplayName As String, ByVal KeyField As String, ByVal SQLStatement As String)

        Dim oCon As New SqlClient.SqlConnection(Me.ConnectionString)
        oCon.Open()
        Dim oCom As New SqlClient.SqlCommand("exec " & SQLStatement, oCon)
        Dim oDr As SqlClient.SqlDataReader
        oDr = oCom.ExecuteReader
        oDDL.Items.Clear()
        Do While oDr.Read()

            Dim MyItem As New ListItem(CheckStringNull(oDr(DisplayName)), CheckStringNull(oDr(KeyField).ToString))
            oDDL.Items.Add(MyItem)
        Loop
        oDr.Close()
        oCom.Connection.Close()
        oCon.Close()

    End Sub

    'Private Function CheckStringNull(ByVal oObj As Object) As Object
    '    If IsDBNull(oObj) Then
    '        Return ""
    '    Else
    '        Return oObj
    '    End If
    'End Function
    Public Sub FillListBox(ByVal SQLstatement As String, ByVal SelectSQL As String, ByRef lstBox As System.Web.UI.WebControls.ListBox)

        Dim oDa As New SqlClient.SqlDataAdapter(SQLstatement & "," & SelectSQL, ConnectionString)
        Dim oDs As New DataSet

        Dim iSelectedIndex As Integer = -1

        lstBox.Items.Clear()
        oDa.Fill(oDs)
        lstBox.DataSource = oDs.Tables(0)
        lstBox.DataTextField = "Name"
        lstBox.DataValueField = "Id"
        lstBox.DataBind()
    End Sub
    Public Sub FillListBox(ByVal SQLstatement As String, ByRef lstBox As System.Web.UI.WebControls.ListBox)

        Dim oDa As New SqlClient.SqlDataAdapter(SQLstatement, ConnectionString)
        Dim oDs As New DataSet

        Dim iSelectedIndex As Integer = -1

        lstBox.Items.Clear()
        oDa.Fill(oDs)
        lstBox.DataSource = oDs.Tables(0)
        lstBox.DataTextField = "Name"
        lstBox.DataValueField = "Id"
        lstBox.DataBind()
    End Sub

    Public Sub SetRadComboCheckBox(oCombo As RadComboBox, sList As String)

        Dim arrItem As Array = sList.Split(",")



        For z As Integer = 0 To arrItem.Length - 1
            Dim sListitem As String = arrItem(z)
            For Each oItem As Telerik.Web.UI.RadComboBoxItem In oCombo.Items
                If sListitem = oItem.Value Then
                    oItem.Checked = True
                End If
            Next
        Next


    End Sub

    Public Sub SetRadComboCheckBox(oCombo As RadDropDownTree, sList As String)

        oCombo.EmbeddedTree.UncheckAllNodes()

        Dim arrItem As Array = sList.Split(",")



        For z As Integer = 0 To arrItem.Length - 1
            Dim sListitem As String = arrItem(z)
            Dim oItem As Telerik.Web.UI.RadTreeNode = oCombo.EmbeddedTree.FindNodeByValue(sListitem)
            If Not oItem Is Nothing Then
                If sListitem = oItem.Value Then
                    oItem.Checked = True
                End If
            End If
        Next
    End Sub

    Public Function FormatDateFr(value As Object) As String
        If value Is Nothing OrElse IsDBNull(value) Then Return ""
        Dim d As DateTime = CDate(value)
        Return d.ToString("dd MMM yyyy", New System.Globalization.CultureInfo("fr-FR"))
    End Function

    ' =========================================================================
    ' Square - jeton d'acces de la compagnie (OAuth par abonne)
    ' =========================================================================

    ''' <summary>
    ''' Retourne un access token Square valide pour la compagnie courante.
    ''' Rafraichit automatiquement si l'expiration approche. A defaut de
    ''' connexion OAuth, retombe sur le jeton unique de Web.config (sandbox).
    ''' </summary>
    Public Function GetValidSquareAccessToken() As String
        Try
            Dim col As New Collection
            col.Add(New SqlClient.SqlParameter("@CompanyGUID", Company))
            Dim ds As DataSet = ExecuteSQLds("s0663GetCompanySquareAuth", col)

            If ds IsNot Nothing AndAlso ds.Tables.Count > 0 AndAlso ds.Tables(0).Rows.Count > 0 Then
                Dim row As DataRow = ds.Tables(0).Rows(0)
                Dim accEnc As String = If(IsDBNull(row("SquareAccessTokenEnc")), "", row("SquareAccessTokenEnc").ToString())

                If Not String.IsNullOrEmpty(accEnc) Then
                    Dim access As String = clsCrypto.Decrypt(accEnc)
                    Dim expires As DateTime = If(IsDBNull(row("SquareTokenExpiresAt")), DateTime.MinValue, CDate(row("SquareTokenExpiresAt")))

                    ' Rafraichir si le jeton expire dans moins de 7 jours
                    If expires <> DateTime.MinValue AndAlso expires <= DateTime.Now.AddDays(7) Then
                        Dim refEnc As String = If(IsDBNull(row("SquareRefreshTokenEnc")), "", row("SquareRefreshTokenEnc").ToString())
                        If Not String.IsNullOrEmpty(refEnc) Then
                            Try
                                Dim info As clsSquare.SquareTokenInfo = clsSquare.RefreshAccessToken(clsCrypto.Decrypt(refEnc))
                                SaveCompanySquareTokens(info, Nothing, Nothing)
                                access = info.AccessToken
                            Catch
                                ' Garder l'ancien jeton si le refresh echoue
                            End Try
                        End If
                    End If
                    Return access
                End If
            End If
        Catch ex As Exception
            System.Diagnostics.Debug.WriteLine("GetValidSquareAccessToken: " & ex.Message)
        End Try

        ' Fallback : jeton unique de Web.config (utile en sandbox avant OAuth)
        Return System.Configuration.ConfigurationManager.AppSettings("Square.AccessToken")
    End Function

    ''' <summary>Location Square principale de la compagnie (pour le terminal).</summary>
    Public Function GetCompanySquareLocationId() As String
        Try
            Dim col As New Collection
            col.Add(New SqlClient.SqlParameter("@CompanyGUID", Company))
            Dim ds As DataSet = ExecuteSQLds("s0663GetCompanySquareAuth", col)
            If ds IsNot Nothing AndAlso ds.Tables.Count > 0 AndAlso ds.Tables(0).Rows.Count > 0 Then
                Dim row As DataRow = ds.Tables(0).Rows(0)
                If Not IsDBNull(row("SquareLocationId")) Then Return row("SquareLocationId").ToString()
            End If
        Catch
        End Try
        Return ""
    End Function

    ''' <summary>Octets du logo de la compagnie courante (T010Company.Logo) via s0690GetCompanyLogo,
    ''' ou Nothing si aucun logo. Utilisé pour le PDF de facture et l'en-tête de l'app.</summary>
    Public Function GetCompanyLogoBytes() As Byte()
        Try
            Dim col As New Collection
            col.Add(New SqlClient.SqlParameter("@CompanyGUID", Company))
            Dim ds As DataSet = ExecuteSQLds("s0690GetCompanyLogo", col)
            If ds IsNot Nothing AndAlso ds.Tables.Count > 0 AndAlso ds.Tables(0).Rows.Count > 0 Then
                Dim r As DataRow = ds.Tables(0).Rows(0)
                If Not IsDBNull(r("Logo")) Then
                    Dim bytes As Byte() = CType(r("Logo"), Byte())
                    If bytes IsNot Nothing AndAlso bytes.Length > 0 Then Return bytes
                End If
            End If
        Catch
        End Try
        Return Nothing
    End Function

    ''' <summary>Indique si la compagnie a connecte un compte Square (OAuth).</summary>
    Public Function IsSquareConnected() As Boolean
        Try
            Dim col As New Collection
            col.Add(New SqlClient.SqlParameter("@CompanyGUID", Company))
            Dim ds As DataSet = ExecuteSQLds("s0663GetCompanySquareAuth", col)
            If ds IsNot Nothing AndAlso ds.Tables.Count > 0 AndAlso ds.Tables(0).Rows.Count > 0 Then
                Return Not IsDBNull(ds.Tables(0).Rows(0)("SquareAccessTokenEnc"))
            End If
        Catch
        End Try
        Return False
    End Function

    ''' <summary>Enregistre (chiffres) les jetons Square de la compagnie courante.</summary>
    Public Sub SaveCompanySquareTokens(info As clsSquare.SquareTokenInfo, merchantId As String, locationId As String)
        Dim col As New Collection
        col.Add(New SqlClient.SqlParameter("@CompanyGUID", Company))
        col.Add(New SqlClient.SqlParameter("@MerchantId", If(String.IsNullOrEmpty(merchantId), CObj(DBNull.Value), merchantId)))
        col.Add(New SqlClient.SqlParameter("@AccessTokenEnc", If(info Is Nothing OrElse String.IsNullOrEmpty(info.AccessToken), CObj(DBNull.Value), clsCrypto.Encrypt(info.AccessToken))))
        col.Add(New SqlClient.SqlParameter("@RefreshTokenEnc", If(info Is Nothing OrElse String.IsNullOrEmpty(info.RefreshToken), CObj(DBNull.Value), clsCrypto.Encrypt(info.RefreshToken))))
        col.Add(New SqlClient.SqlParameter("@ExpiresAt", If(info Is Nothing OrElse info.ExpiresAt = DateTime.MinValue, CObj(DBNull.Value), CObj(info.ExpiresAt))))
        col.Add(New SqlClient.SqlParameter("@LocationId", If(String.IsNullOrEmpty(locationId), CObj(DBNull.Value), locationId)))
        ExecuteSQL("s0662SaveCompanySquareTokens", col)
    End Sub


    ' ══════════════════════════════════════════════════════════════════════
    '  Actions permises dans un dossier (T393)
    '  Un employé du cabinet entré dans l'ERP d'un client n'ouvre que les
    '  pages des actions que l'administrateur lui a cochées pour ce dossier
    '  (« Gérer les dossiers »). Sinon : retour à l'accueil, avec un message.
    ' ══════════════════════════════════════════════════════════════════════
    Protected Overrides Sub OnLoad(e As EventArgs)
        Dim refus As String = ""
        Try
            If Session IsNot Nothing AndAlso Session("UserId") IsNot Nothing AndAlso IsAccountant AndAlso Company <> Guid.Empty Then
                Dim url As String = PageEtRequete()
                Dim action As String = clsActionsDossier.ActionDePage(url)
                If action <> "" AndAlso Not clsActionsDossier.PagePermise(UserEmail, Company, url) Then
                    refus = clsActionsDossier.MessageRefusPage(UserEmail, Company, url, CurrentLang)
                End If
            End If
        Catch
            refus = ""
        End Try

        If refus <> "" Then
            Session("ActionRefusee") = refus
            ' Fenêtre surgissante (RadWindow) : pas de tableau de bord dans la fenêtre
            If Me.AppRelativeVirtualPath.IndexOf("popup", StringComparison.OrdinalIgnoreCase) >= 0 Then
                Session.Remove("ActionRefusee")
                Response.Clear()
                Response.ContentType = "text/html; charset=utf-8"
                Response.Write("<!DOCTYPE html><html><head><meta charset=""utf-8""></head><body style=""margin:0;font-family:Arial,sans-serif;background:#F7F9FC;"">" &
                               "<div style=""margin:40px auto;max-width:460px;padding:22px 24px;border-radius:14px;background:#FBF1DC;color:#7A5200;font-weight:700;font-size:14px;line-height:1.5;"">&#128274; " &
                               HttpUtility.HtmlEncode(refus) & "</div></body></html>")
                Context.ApplicationInstance.CompleteRequest()
                Response.End()
                Return
            End If
            Response.Redirect("~/Default.aspx", True)
            Return
        End If

        ' Le message du refus, affiché sur la page d'arrivée
        Try
            If Session IsNot Nothing AndAlso Session("ActionRefusee") IsNot Nothing Then
                Dim msg As String = Convert.ToString(Session("ActionRefusee"))
                Session.Remove("ActionRefusee")
                Dim l As String = CurrentLang
                ShowMessageBox(msg, If(l = "en", "Access", If(l = "es", "Acceso", "Accès")))
            End If
        Catch
        End Try

        Try
            If LectureSeule Then MasquerAccesComplet(Me)
        Catch
        End Try

        MyBase.OnLoad(e)
    End Sub


    ' Contrôles de synchronisation et de règlement : retirés de la page en lecture seule
    Private Shared ReadOnly IdsAccesComplet As New System.Text.RegularExpressions.Regex(
        "(square|sync|plaid|apideck|quickbooks|encaiss|decaiss|paymentlink)", System.Text.RegularExpressions.RegexOptions.IgnoreCase)

    Private Sub MasquerAccesComplet(parent As Control)
        For Each c As Control In parent.Controls
            Dim id As String = c.ID
            If Not String.IsNullOrEmpty(id) AndAlso IdsAccesComplet.IsMatch(id) AndAlso
               (TypeOf c Is IButtonControl OrElse TypeOf c Is UserControl OrElse TypeOf c Is HyperLink) Then
                c.Visible = False
            ElseIf c.HasControls() Then
                MasquerAccesComplet(c)
            End If
        Next
    End Sub

    ''' <summary>
    ''' Cellule « numéro » des listes de factures : le numéro ouvre la facture en
    ''' consultation (lecture seule, ?Lecture=1) dans la fenêtre de la page ; le
    ''' PDF, que la procédure pose sur le numéro, passe sur un petit bouton à côté.
    ''' </summary>
    Public Function NumeroFactureLien(id As Object, numeroHtml As Object, fenetre As String, page As String) As String
        Dim brut As String = If(numeroHtml Is Nothing OrElse IsDBNull(numeroHtml), "", numeroHtml.ToString())
        Dim texte As String = HttpUtility.HtmlDecode(System.Text.RegularExpressions.Regex.Replace(brut, "<[^>]*>", "")).Trim()
        Dim n As Integer = 0
        If id IsNot Nothing AndAlso Not IsDBNull(id) Then Integer.TryParse(id.ToString(), n)
        If n <= 0 Then Return HttpUtility.HtmlEncode(texte)
        Dim l As String = CurrentLang
        Dim tip As String = If(l = "en", "View the invoice (read-only)", If(l = "es", "Ver la factura (solo lectura)", "Voir la facture en lecture seule"))
        Dim sb As New System.Text.StringBuilder()
        sb.Append("<a href=""#"" class=""num-lien"" data-lecture=""1"" title=""").Append(HttpUtility.HtmlAttributeEncode(tip)).Append(""" onclick=""")
        sb.Append(HttpUtility.HtmlAttributeEncode("openRadWindowParam(" & n & ", 'Lecture=1', '" & fenetre & "', '" & page & "', L_VIEW_INVOICE, L_VIEW_INVOICE); return false;"))
        sb.Append(""">").Append(HttpUtility.HtmlEncode(If(texte = "", "#" & n, texte))).Append("</a>")
        Dim m = System.Text.RegularExpressions.Regex.Match(brut, "onclick=""(openPdfOverlay\([^""]*)""", System.Text.RegularExpressions.RegexOptions.IgnoreCase)
        If m.Success Then
            ' Symbole PDF (feuille au coin plié + bandeau rouge « PDF »), affiché sous le numéro.
            Dim tipPdf As String = If(l = "en", "View the PDF", If(l = "es", "Ver el PDF", "Voir le PDF"))
            sb.Append("<button type=""button"" class=""num-pdf"" data-lecture=""1"" title=""").Append(tipPdf).Append(""" aria-label=""").Append(tipPdf).Append(""" onclick=""").Append(m.Groups(1).Value).Append(""">")
            sb.Append("<svg viewBox=""0 0 24 28"" width=""20"" height=""23"" aria-hidden=""true"">")
            sb.Append("<path d=""M4 1h11l6 6v19a1 1 0 0 1-1 1H4a1 1 0 0 1-1-1V2a1 1 0 0 1 1-1z"" fill=""#fff"" stroke=""#94A3B8"" stroke-width=""1.4""/>")
            sb.Append("<path d=""M15 1v5a1 1 0 0 0 1 1h5"" fill=""#E2E8F0"" stroke=""#94A3B8"" stroke-width=""1.4""/>")
            sb.Append("<rect x=""0.5"" y=""14"" width=""19"" height=""9"" rx=""1.5"" fill=""#D93025""/>")
            sb.Append("<text x=""10"" y=""21.2"" text-anchor=""middle"" font-family=""Arial, sans-serif"" font-weight=""700"" font-size=""7"" fill=""#fff"">PDF</text>")
            sb.Append("</svg></button>")
        End If
        Dim r = System.Text.RegularExpressions.Regex.Match(brut, "openImageViewer\('([^']*)'\)")
        If r.Success Then
            Dim recu As String = If(l = "en", "Receipt", If(l = "es", "Recibo", "Reçu"))
            sb.Append("<button type=""button"" class=""num-pdf num-recu"" data-lecture=""1"" title=""").Append(recu).Append(""" onclick=""")
            sb.Append(HttpUtility.HtmlAttributeEncode("openImageViewer('" & r.Groups(1).Value & "');")).Append(""">").Append(recu).Append("</button>")
        End If
        Return sb.ToString()
    End Function
    ''' <summary>La page courante avec sa requête (« ~/wbfX.aspx?sens=… ») pour le contrôle d'accès.</summary>
    Private Function PageEtRequete() As String
        Dim q As String = ""
        Try
            q = Request.Url.Query
        Catch
        End Try
        Return Me.AppRelativeVirtualPath & q
    End Function


    ' ══════════════════════════════════════════════════════════════════════
    '  Accès restreint = lecture seule (T395)
    '  Dans une zone dont le niveau est « restreint » pour l'employé du
    '  cabinet, la page se consulte mais aucune écriture n'atteint la base :
    '  ExecuteSQL (écritures) et ExecuteSQLds sur une procédure qui écrit
    '  lèvent LectureSeuleException ; OnError la transforme en message.
    ' ══════════════════════════════════════════════════════════════════════
    Private _lectureSeule As Boolean? = Nothing

    ''' <summary>Vrai si la page courante est en lecture seule : niveau « restreint » de l'employé, ou consultation (?Lecture=1).</summary>
    Public ReadOnly Property LectureSeule As Boolean
        Get
            If _lectureSeule.HasValue Then Return _lectureSeule.Value
            ' Garde anti-récursion : lire le courriel ou la compagnie peut interroger la
            ' base (ExecuteSQLds → GarderLectureSeule → LectureSeule) pendant le calcul.
            _lectureSeule = False
            Dim r As Boolean = Consultation
            Try
                If Not r AndAlso Session IsNot Nothing AndAlso Session("UserId") IsNot Nothing AndAlso IsAccountant AndAlso Company <> Guid.Empty Then
                    Dim action As String = clsActionsDossier.ActionDePage(PageEtRequete())
                    If action <> "" Then r = (clsActionsDossier.NiveauDe(UserEmail, Company, action) = "restreint")
                End If
            Catch
                r = False
            End Try
            _lectureSeule = r
            Return r
        End Get
    End Property

    ''' <summary>Page ouverte pour consultation seulement (?Lecture=1), ex. le numéro d'une facture dans la liste.</summary>
    Public ReadOnly Property Consultation As Boolean
        Get
            Try
                Return Request IsNot Nothing AndAlso Request.QueryString("Lecture") = "1"
            Catch
                Return False
            End Try
        End Get
    End Property

    ' Procédures qui ne font que lire, même appelées par ExecuteSQL
    Private Shared ReadOnly VerbesLecture As String() = {"Get", "List", "Count", "Valid", "Check", "Find", "Search", "Read", "Lire", "Is", "Exists", "Load"}
    ' Verbes d'écriture (ExecuteSQLds sert surtout à lire, sauf ces procédures)
    Private Shared ReadOnly VerbesEcriture As String() = {"Insert", "Update", "Delete", "Save", "Set", "Create", "Assign", "Add", "Remove",
        "Annuler", "Lier", "Delier", "Comptabiliser", "Marquer", "Regler", "Generer", "Supprimer", "Creer", "Enregistrer", "Import",
        "Push", "Apply", "Applique", "Approve", "Reject", "Cancel", "Close", "Cloturer", "Rouvrir", "Inscrire", "Ignorer", "Simuler", "Reset", "Restore", "Accept"}

    ''' <summary>Le nom de la procédure sans le préfixe « sNNNN » / « sp_ » / « dbo. ».</summary>
    Private Shared Function VerbeDe(proc As String) As String
        Dim n As String = If(proc, "").Trim()
        If n.StartsWith("dbo.", StringComparison.OrdinalIgnoreCase) Then n = n.Substring(4)
        If n.StartsWith("sp_", StringComparison.OrdinalIgnoreCase) Then Return n.Substring(3)
        If n.Length > 5 AndAlso (n(0) = "s"c OrElse n(0) = "S"c) AndAlso Char.IsDigit(n(1)) Then
            Dim i As Integer = 1
            While i < n.Length AndAlso Char.IsDigit(n(i)) : i += 1 : End While
            Return n.Substring(i)
        End If
        Return n
    End Function

    Private Shared Function CommencePar(nom As String, verbes As String()) As Boolean
        For Each v As String In verbes
            If nom.StartsWith(v, StringComparison.OrdinalIgnoreCase) Then Return True
        Next
        Return False
    End Function

    ''' <summary>Refuse une écriture en lecture seule. nonQuery = appel par ExecuteSQL (écriture sauf verbe de lecture).</summary>
    Private Sub GarderLectureSeule(proc As String, nonQuery As Boolean)
        If Not LectureSeule Then Return
        Dim nom As String = VerbeDe(proc)
        Dim ecrit As Boolean = If(nonQuery, Not CommencePar(nom, VerbesLecture), CommencePar(nom, VerbesEcriture))
        If ecrit Then Throw New LectureSeuleException(MessageLectureSeule())
    End Sub

    Private Function MessageLectureSeule() As String
        If Consultation Then
            Select Case CurrentLang
                Case "en" : Return "View only: this document is open for viewing. Nothing was saved."
                Case "es" : Return "Solo consulta: este documento está abierto para consulta. No se guardó nada."
                Case Else : Return "Consultation seulement : ce document est ouvert en lecture seule. Rien n'a été enregistré."
            End Select
        End If
        Select Case CurrentLang
            Case "en" : Return "Read-only access: your firm lets you view this area of the file, but not change it. Nothing was saved."
            Case "es" : Return "Acceso de solo lectura: su despacho le permite consultar esta zona del expediente, pero no modificarla. No se guardó nada."
            Case Else : Return "Accès en lecture seule : votre cabinet vous permet de consulter cette zone du dossier, mais pas de la modifier. Rien n'a été enregistré."
        End Select
    End Function

    ''' <summary>Une écriture refusée et non interceptée par la page : message, puis retour à la même page.</summary>
    Protected Overrides Sub OnError(e As EventArgs)
        Dim ex As Exception = Server.GetLastError()
        While ex IsNot Nothing AndAlso Not TypeOf ex Is LectureSeuleException
            ex = ex.InnerException
        End While
        If ex IsNot Nothing Then
            Server.ClearError()
            Session("LectureSeuleMsg") = ex.Message
            ' Fin nette de la requête : la page interrompue ne doit pas se rendre
            Response.Clear()
            Response.Redirect(Request.RawUrl, True)
            Return
        End If
        MyBase.OnError(e)
    End Sub

    ''' <summary>Bandeau « Lecture seule » et boutons de modification grisés (js/appPopup.js : appLectureSeule).</summary>
    Protected Overrides Sub OnPreRender(e As EventArgs)
        MyBase.OnPreRender(e)
        Try
            If LectureSeule Then
                Dim l As String = CurrentLang
                Dim txt As String = If(l = "en", "Read-only — your firm gives you restricted access to this area of the file: you can view it but not change it.",
                                    If(l = "es", "Solo lectura — su despacho le da un acceso restringido a esta zona del expediente: puede consultarla pero no modificarla.",
                                       "Lecture seule — votre cabinet vous donne un accès restreint à cette zone du dossier : vous pouvez la consulter, mais pas la modifier."))
                If Consultation Then txt = If(l = "en", "View only — this document is open read-only.", If(l = "es", "Solo consulta — este documento está abierto en solo lectura.", "Consultation — ce document est ouvert en lecture seule."))
                ScriptManager.RegisterStartupScript(Me, Me.GetType(), "lectureSeule",
                    "if (window.appLectureSeule) appLectureSeule('" & HttpUtility.JavaScriptStringEncode(txt) & "');", True)
            End If
            If Session IsNot Nothing AndAlso Session("LectureSeuleMsg") IsNot Nothing Then
                Dim m As String = Convert.ToString(Session("LectureSeuleMsg"))
                Session.Remove("LectureSeuleMsg")
                ShowMessageBox(m, If(CurrentLang = "en", "Read-only", If(CurrentLang = "es", "Solo lectura", "Lecture seule")))
            End If
        Catch
        End Try
    End Sub

    ' =========================================================================
    ' Sélecteur d'exercice des rapports (T454, s1086). Une liste déroulante à
    ' côté des dates : choisir un exercice remplit ses dates de début et de fin,
    ' puis relance le rapport. « Dates choisies » quand les dates ne
    ' correspondent à aucun exercice.
    ' =========================================================================
    Private _exercicesCie As DataTable

    ''' <summary>Les exercices de la compagnie (s1086), du plus récent au plus ancien.</summary>
    Public Function ExercicesCompagnie() As DataTable
        If _exercicesCie Is Nothing Then
            Try
                Dim p As New Collection
                p.Add(New SqlParameter("@CompanyGUID", Company))
                Dim ds As DataSet = ExecuteSQLds("s1086ListExercices", p)
                If ds IsNot Nothing AndAlso ds.Tables.Count > 0 Then _exercicesCie = ds.Tables(0)
            Catch
            End Try
            If _exercicesCie Is Nothing Then _exercicesCie = New DataTable()
        End If
        Return _exercicesCie
    End Function

    ''' <summary>Au premier affichage d'un rapport : le début de l'exercice courant
    ''' (au lieu du 1er janvier, faux pour un exercice non civil) et, si
    ''' finExercice, sa fin. Sans exercice courant, les dates restent inchangées.</summary>
    Public Sub DatesExerciceParDefaut(debut As RadDatePicker, fin As RadDatePicker, finExercice As Boolean)
        For Each r As DataRow In ExercicesCompagnie().Rows
            If Convert.ToBoolean(r("Courant")) Then
                If debut IsNot Nothing Then debut.SelectedDate = CDate(r("DateDebut"))
                If fin IsNot Nothing AndAlso finExercice Then fin.SelectedDate = CDate(r("DateFin"))
                Exit For
            End If
        Next
    End Sub

    ''' <summary>Le HTML de la liste « Exercice » (debut peut être Nothing pour un
    ''' rapport à une seule date : on prend alors la fin de l'exercice). Vide s'il
    ''' n'y a aucun exercice.</summary>
    Public Function SelecteurExercice(debut As RadDatePicker, fin As RadDatePicker, bouton As Control) As String
        Dim t As DataTable = ExercicesCompagnie()
        If t.Rows.Count = 0 Then Return ""
        Dim lang As String = CurrentLang
        Dim T3 = Function(fr As String, en As String, es As String) If(lang = "en", en, If(lang = "es", es, fr))
        Dim auj As Date = Date.Today
        Dim dD As Date? = If(debut IsNot Nothing AndAlso debut.SelectedDate.HasValue, debut.SelectedDate.Value.Date, CType(Nothing, Date?))
        Dim dF As Date? = If(fin IsNot Nothing AndAlso fin.SelectedDate.HasValue, fin.SelectedDate.Value.Date, CType(Nothing, Date?))
        Dim fmt As String = "yyyy-MM-dd", inv = Globalization.CultureInfo.InvariantCulture
        ' Dates affichées dans la liste : « 1 janv. 2026 » (la valeur reste aaaa-mm-jj).
        Dim fmtAff As String = "d MMM yyyy"
        Dim cultAff As Globalization.CultureInfo = Globalization.CultureInfo.GetCultureInfo(If(lang = "en", "en-CA", If(lang = "es", "es-ES", "fr-CA")))
        Dim opts As New System.Text.StringBuilder(), trouve As Boolean = False
        For Each r As DataRow In t.Rows
            Dim deb As Date = CDate(r("DateDebut")), fn As Date = CDate(r("DateFin"))
            Dim courant As Boolean = Convert.ToBoolean(r("Courant")), termine As Boolean = Convert.ToBoolean(r("Termine"))
            Dim etat As String
            If Convert.ToString(r("Statut")) <> "OUVERT" Then
                etat = T3("fermé", "closed", "cerrado")
            ElseIf termine Then
                etat = T3("à fermer", "to close", "por cerrar")
            ElseIf courant Then
                etat = T3("en cours", "current", "en curso")
            Else
                etat = T3("ouvert", "open", "abierto")
            End If
            ' La fin d'un exercice en cours peut aussi être aujourd'hui (dates par défaut).
            Dim finOk As Boolean = dF.HasValue AndAlso (dF.Value = fn OrElse (courant AndAlso dF.Value = auj))
            Dim choisi As Boolean = Not trouve AndAlso finOk AndAlso (debut Is Nothing OrElse (dD.HasValue AndAlso dD.Value = deb))
            If choisi Then trouve = True
            opts.Append("<option value=""").Append(deb.ToString(fmt, inv)).Append("|").Append(fn.ToString(fmt, inv)).Append("""")
            If choisi Then opts.Append(" selected")
            opts.Append(">").Append(System.Web.HttpUtility.HtmlEncode(Convert.ToString(r("Annee")) & " · " & deb.ToString(fmtAff, cultAff) & " → " & fn.ToString(fmtAff, cultAff) & " · " & etat)).Append("</option>")
        Next
        opts.Append("<option value=""""").Append(If(trouve, "", " selected")).Append(">").Append(System.Web.HttpUtility.HtmlEncode(T3("Dates choisies", "Chosen dates", "Fechas elegidas"))).Append("</option>")

        Dim sb As New System.Text.StringBuilder()
        sb.Append("<label for=""selExercice"">").Append(System.Web.HttpUtility.HtmlEncode(T3("Exercice :", "Fiscal year:", "Ejercicio:"))).Append("</label>")
        sb.Append("<select id=""selExercice"" class=""sel-exercice"" onchange=""choisirExercice(this)""")
        If debut IsNot Nothing Then sb.Append(" data-debut=""").Append(debut.ClientID).Append("""")
        If fin IsNot Nothing Then sb.Append(" data-fin=""").Append(fin.ClientID).Append("""")
        If bouton IsNot Nothing Then sb.Append(" data-bouton=""").Append(bouton.ClientID).Append("""")
        sb.Append(">").Append(opts.ToString()).Append("</select>")
        sb.Append("<script>function choisirExercice(s){if(!s.value)return;var v=s.value.split('|');")
        sb.Append("function dt(x){var p=x.split('-');return new Date(+p[0],+p[1]-1,+p[2]);}")
        sb.Append("var d=s.getAttribute('data-debut'),f=s.getAttribute('data-fin'),b=s.getAttribute('data-bouton');")
        sb.Append("if(d&&$find(d))$find(d).set_selectedDate(dt(v[0]));if(f&&$find(f))$find(f).set_selectedDate(dt(v[1]));")
        sb.Append("var bt=b&&document.getElementById(b);if(bt)bt.click();}</script>")
        sb.Append("<style>.sel-exercice{height:34px;border:1px solid var(--mc-line,#D5DDE8);border-radius:8px;padding:0 8px;font:inherit;margin-right:12px;max-width:360px;}</style>")
        Return sb.ToString()
    End Function

    ' =========================================================================
    ' Colonnes de comparaison des rapports (T455) : à côté de la période (ou de
    ' la date) principale, l'usager ajoute des périodes ; une colonne de
    ' montants chacune. Elles vivent dans un champ caché de la page
    ' (« aaaa-mm-jj|aaaa-mm-jj;… », ou « aaaa-mm-jj;… » pour un rapport à une
    ' date) et sont mémorisées par usager et par compagnie (s1087 / s1088).
    ' =========================================================================
    Public Class PeriodeRapport
        Public Debut As Date
        Public Fin As Date
    End Class

    Public Const MaxPeriodesAjoutees As Integer = 6

    ''' <summary>Les périodes ajoutées, lues du champ caché (invalides ignorées) ;
    ''' le champ est réécrit avec les seules périodes retenues.</summary>
    Public Function LirePeriodesAjoutees(hf As HiddenField, uneDate As Boolean) As List(Of PeriodeRapport)
        Dim l As New List(Of PeriodeRapport), propres As New List(Of String)
        Dim inv = Globalization.CultureInfo.InvariantCulture
        For Each morceau As String In If(hf.Value, "").Split(";"c)
            If propres.Count >= MaxPeriodesAjoutees Then Exit For
            Dim d = morceau.Split("|"c)
            Dim dd As Date, df As Date
            If uneDate Then
                If d.Length <> 1 OrElse Not Date.TryParseExact(d(0).Trim(), "yyyy-MM-dd", inv, Globalization.DateTimeStyles.None, df) Then Continue For
                dd = df
                propres.Add(df.ToString("yyyy-MM-dd", inv))
            Else
                If d.Length <> 2 Then Continue For
                If Not Date.TryParseExact(d(0).Trim(), "yyyy-MM-dd", inv, Globalization.DateTimeStyles.None, dd) Then Continue For
                If Not Date.TryParseExact(d(1).Trim(), "yyyy-MM-dd", inv, Globalization.DateTimeStyles.None, df) Then Continue For
                If df < dd Then Continue For
                propres.Add(dd.ToString("yyyy-MM-dd", inv) & "|" & df.ToString("yyyy-MM-dd", inv))
            End If
            l.Add(New PeriodeRapport With {.Debut = dd, .Fin = df})
        Next
        hf.Value = String.Join(";", propres)
        Return l
    End Function

    Public Function PeriodesRapportMemorisees(cle As String) As String
        Try
            Dim p As New Collection
            p.Add(New SqlParameter("@UserId", UserId))
            p.Add(New SqlParameter("@CompanyGUID", Company))
            p.Add(New SqlParameter("@Rapport", cle))
            Dim ds As DataSet = ExecuteSQLds("s1087GetPreferenceRapport", p)
            If ds Is Nothing OrElse ds.Tables.Count = 0 OrElse ds.Tables(0).Rows.Count = 0 Then Return ""
            Return Convert.ToString(ds.Tables(0).Rows(0)("Valeur"))
        Catch
            Return ""
        End Try
    End Function

    Public Sub MemoriserPeriodesRapport(cle As String, valeur As String)
        Try
            Dim p As New Collection
            p.Add(New SqlParameter("@UserId", UserId))
            p.Add(New SqlParameter("@CompanyGUID", Company))
            p.Add(New SqlParameter("@Rapport", cle))
            p.Add(New SqlParameter("@Valeur", If(valeur, "")))
            ExecuteSQLds("s1088SavePreferenceRapport", p)
        Catch
            ' Une préférence non enregistrée n'empêche pas le rapport.
        End Try
    End Sub

    ''' <summary>Le bouton « + Ajouter … », la liste des périodes ajoutées et leur
    ''' script. proposition : « mois » = le mois de la date de fin principale ;
    ''' « anneePrec » = la période (ou la date) principale un an plus tôt.</summary>
    Public Function InterfacePeriodes(hf As HiddenField, bouton As Control, dpDebut As RadDatePicker, dpFin As RadDatePicker,
                                      uneDate As Boolean, proposition As String) As String
        Dim sb As New System.Text.StringBuilder()
        Dim libAjout As String = If(uneDate, "+ Ajouter une date", "+ Ajouter une période")
        sb.Append("<button type=""button"" class=""btn ghost rp-ajout"" onclick=""rpAjouter()"">").Append(libAjout).Append("</button>")
        sb.Append("<div class=""rp-periodes"" id=""rpPeriodes""></div>")
        sb.Append("<script>(function(){var MAX=").Append(MaxPeriodesAjoutees).Append(",UNE=").Append(If(uneDate, "true", "false"))
        sb.Append(",PROP='").Append(proposition).Append("',HF='").Append(hf.ClientID).Append("',BT='").Append(If(bouton Is Nothing, "", bouton.ClientID))
        sb.Append("',DD='").Append(If(dpDebut Is Nothing, "", dpDebut.ClientID)).Append("',DF='").Append(If(dpFin Is Nothing, "", dpFin.ClientID)).Append("';")
        sb.Append(<js><![CDATA[
function hf(){return document.getElementById(HF);}
function lire(){var v=hf().value;return v?v.split(';').map(function(x){return x.split('|');}):[];}
function ecrire(l){hf().value=l.map(function(p){return p.join('|');}).join(';');}
function generer(){var b=document.getElementById(BT);if(b)b.click();}
function iso(d){return d.getFullYear()+'-'+('0'+(d.getMonth()+1)).slice(-2)+'-'+('0'+d.getDate()).slice(-2);}
function an(d){return new Date(d.getFullYear()-1,d.getMonth(),d.getDate());}
function dateDe(id){var p=id&&window.$find?$find(id):null;return (p&&p.get_selectedDate())||null;}
function dessiner(){var l=lire(),h='';
 l.forEach(function(p,i){h+='<div class="rp-per"><span class="rp-per-lab">'+(UNE?'Date ':'Période ')+(i+2)+' :</span>'+
  (UNE?'<label>Au</label><input type="date" data-i="'+i+'" data-c="0" value="'+p[0]+'">':
   '<label>Du</label><input type="date" data-i="'+i+'" data-c="0" value="'+p[0]+'"><label>au</label><input type="date" data-i="'+i+'" data-c="1" value="'+p[1]+'">')+
  '<button type="button" class="rp-retirer" data-i="'+i+'" title="Retirer" aria-label="Retirer">✕</button></div>';});
 var z=document.getElementById('rpPeriodes');z.innerHTML=h;z.style.display=l.length?'':'none';
 var aj=document.querySelector('.rp-ajout');if(aj)aj.disabled=l.length>=MAX;}
window.rpAjouter=function(){var l=lire();if(l.length>=MAX)return;var f=dateDe(DF)||new Date(),d=dateDe(DD)||f;
 if(UNE){l.push([iso(an(f))]);}
 else if(PROP==='anneePrec'){l.push([iso(an(d)),iso(an(f))]);}
 else{l.push([iso(new Date(f.getFullYear(),f.getMonth(),1)),iso(new Date(f.getFullYear(),f.getMonth()+1,0))]);}
 ecrire(l);dessiner();generer();};
document.addEventListener('change',function(e){var c=e.target;if(!c.matches||!c.matches('#rpPeriodes input[type=date]'))return;
 var l=lire();l[+c.getAttribute('data-i')][+c.getAttribute('data-c')]=c.value;ecrire(l);});
document.addEventListener('click',function(e){var b=e.target.closest?e.target.closest('.rp-retirer'):null;if(!b)return;
 var l=lire();l.splice(+b.getAttribute('data-i'),1);ecrire(l);dessiner();generer();});
if(document.readyState==='loading')document.addEventListener('DOMContentLoaded',dessiner);else dessiner();
})();</script>
<style>
.rp-periodes{flex-basis:100%;display:flex;flex-direction:column;gap:8px;}
.rp-per{display:flex;align-items:center;gap:8px;flex-wrap:wrap;}
.rp-per-lab{font-size:13px;font-weight:800;color:#0E1F3D;min-width:80px;}
.rp-per input[type=date]{min-height:40px;padding:0 10px;border:1px solid #AEBBCD;border-radius:12px;font:inherit;}
.rp-retirer{width:32px;height:32px;border:1px solid #D5DDE8;border-radius:50%;background:#fff;color:#A3261C;cursor:pointer;font-weight:800;}
.filter-period .btn.ghost{background:#fff !important;color:#1B4F9C !important;}
.filter-period .btn.ghost:hover{background:#EEF3FA !important;}
.filter-period .btn.ghost:disabled{opacity:.5;cursor:default;}
</style>]]></js>.Value)
        Return sb.ToString()
    End Function

End Class
