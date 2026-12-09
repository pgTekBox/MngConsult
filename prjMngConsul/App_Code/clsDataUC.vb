Imports System
Imports System.Data
Imports System.Data.SqlClient
Imports Telerik.Web.UI
Imports Telerik.Web.UI.Editor.DialogControls


Public Class clsDataUC
    Inherits System.Web.UI.UserControl

    ''' <summary>
    ''' Langue courante de l'interface (fr/en/es), conservée en Session.
    ''' Un paramètre ?lang=xx dans l'URL (sélecteur de langue du header) est
    ''' prioritaire et met à jour la Session ; sinon on relit la valeur mémorisée,
    ''' défaut « fr ». Partagée avec les pages via la même clé Session("Lang").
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



    Public Property UserFirstName() As String
        Get
            Try
                If Session("UserFirstName") Is Nothing Then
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
                If Session("UserLastName") Is Nothing Then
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
                If Session("UserEmail") Is Nothing Then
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
    ' Connexion vers la BD MailService (insertion dans T400Mails pour envoi).
    ' Aligné sur clsData.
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
        Dim oCom As New SqlClient.SqlCommand
        oCom.CommandText = SQLStatement
        oCom.Connection = New SqlClient.SqlConnection(ConnectionString)
        oCom.CommandType = CommandType.StoredProcedure
        oCom.Connection.Open()
        oCom.ExecuteNonQuery()
        oCom.Connection.Close()
    End Sub
    Public Sub ExecuteSQL(ByVal SQLStatement As String, AllParameters As Collection)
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
        Dim oDa As New SqlClient.SqlDataAdapter(SQLStatement, ConnectionString)
        Dim oDs As New DataSet
        oDa.Fill(oDs)
        Return oDs
    End Function

    Public Function ExecuteSQLds(ByVal SQLStatement As String, AllParameters As Collection) As DataSet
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

    ''' <summary>Indique si la compagnie courante a connecté un compte Square (OAuth).</summary>
    Public Function IsSquareConnected() As Boolean
        Try
            Dim col As New Collection
            col.Add(New SqlParameter("@CompanyGUID", Company))
            Dim ds As DataSet = ExecuteSQLds("s0663GetCompanySquareAuth", col)
            If ds IsNot Nothing AndAlso ds.Tables.Count > 0 AndAlso ds.Tables(0).Rows.Count > 0 Then
                Return Not IsDBNull(ds.Tables(0).Rows(0)("SquareAccessTokenEnc"))
            End If
        Catch
        End Try
        Return False
    End Function





End Class
