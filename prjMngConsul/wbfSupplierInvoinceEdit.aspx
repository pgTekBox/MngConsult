<%@ Page Language="vb" AutoEventWireup="false" MaintainScrollPositionOnPostback="true" CodeBehind="wbfSupplierInvoinceEdit.aspx.vb" Inherits="MngConsul.wbfSupplierInvoinceEdit" %>

<%@ Register Assembly="Telerik.Web.UI" Namespace="Telerik.Web.UI" TagPrefix="telerik" %>
<!DOCTYPE html>

<html xmlns="http://www.w3.org/1999/xhtml">
<head runat="server">
    <title>Facture fournisseur — Édition</title>
    <meta name="viewport" content="width=device-width, initial-scale=1" />
    <link href='css/listvew.css?v=<%=DateTime.Now.Ticks %>' rel="stylesheet" />

    <style>
        .badge-posted {
    display: inline-flex;
    align-items: center;
    gap: 6px;
    padding: 6px 12px;
    border-radius: 999px;
    background: #ecfdf5;
    color: #059669;
    font-size: 12px;
    font-weight: 700;
    border: 1px solid #a7f3d0;
}

        .readonly {
     
    opacity: 0.85;
}
        .readonly-blocked {
    pointer-events: none;
}
.readonly input,
.readonly textarea {
    background-color: #f1f5f9 !important;
}


 
.no-arrow .rddlFakeInput   
   {
      padding-right: 30px;
     text-align: center;
     font-weight: 700;
     padding-right: 30px;
}
.no-arrow .rddlSelect {
     
     text-align: center;
     font-weight: 700;
    display: none !important;
}


/* =============================================
    FOOTER TOTAUX
 ============================================= */
 .footerbar {
     position: sticky;
     bottom: 0;
     background: #fff;
     border-top: 1px solid var(--line);
     padding: 8px 14px;
 }


        .product-selector,
        .supplier-selector,
        .account-selector {
            display: block;
            width: 100%;
            min-height: 38px;
            padding: 8px 10px;
            border: 1px solid #D5DDE8;
            border-radius: 10px;
            background: #fff;
            cursor: pointer;
            box-sizing: border-box;
        }
        .clamp-2 {
    display: -webkit-box;
    -webkit-line-clamp: 2; /* nombre de lignes */
    -webkit-box-orient: vertical;
    overflow: hidden;
    text-overflow: ellipsis;
}
            .product-selectore::after,
            .supplier-selector::after,
            .account-selector::after {
                content: "▾";
                float: right;
                color: #44536E;
            }

            .product-selector:active,
            .supplier-selector:active,
            .account-selector:active {
                background: #f1f5f9;
            }

        .product-picker-overlay,
        .supplier-picker-overlay,
        .account-picker-overlay {
            position: fixed;
            inset: 0;
            z-index: 99999;
            background: rgba(15, 23, 42, .35);
        }

        .product-picker-shell,
        .supplier-picker-shell,
        .account-picker-shell {
            position: absolute;
            inset: 0;
            background: #fff;
            display: flex;
            flex-direction: column;
            height: 100%;
            min-height: 0;
        }
        .lblproductselect{
                padding: 0px;
               border: 0px;
               background-color: transparent;
              font-size: 25px;
        }
        .product-picker-title {
            font-size: 18px;
            font-weight: 800;
        }

        .product-picker-search,
        .product-picker-searchbar,
        .supplier-picker-searchbar,
        .account-picker-searchbar {
            display: flex;
            align-items: center;
            gap: 10px;
            padding: 14px;
            border-bottom: 1px solid var(--line);
            background: #fff;
        }

        .product-picker-close {
            border: 0;
            background: transparent;
            font-size: 24px;
            cursor: pointer;
        }

        .product-picker-close-inline,
        .supplier-picker-close-inline,
        .account-picker-close-inline {
            margin-left: auto;
            width: 44px;
            height: 44px;
            flex: 0 0 44px;
            border: 1px solid #cbd5e1;
            border-radius: 12px;
            background: #fff;
            font-size: 20px;
            line-height: 1;
            cursor: pointer;
            display: inline-flex;
            align-items: center;
            justify-content: center;
        }

            .product-picker-close-inline:active,
            .supplier-picker-close-inline:active,
            .account-picker-close-inline:active {
                background: #f8fafc;
            }

        .product-picker-input,
        .supplier-picker-input,
        .account-picker-input {
            width: 100%;
            max-width: 260px;
            min-width: 0;
            height: 44px;
            padding: 0 12px;
            border: 1px solid #cbd5e1;
            border-radius: 12px;
            box-sizing: border-box;
            font-size: 16px;
        }

        .product-picker-list,
        .supplier-picker-list,
        .account-picker-list {
            flex: 1 1 auto;
            min-height: 0;
            overflow: hidden;
            display: flex;
            flex-direction: column;
        }

        .product-picker-item {
            padding: 14px 16px;
            border-bottom: 1px solid #f1f5f9;
            cursor: pointer;
        }

            .product-picker-item:active {
                background: #f8fafc;
            }

        .rw-page {
            height: 100%;
            display: flex;
            flex-direction: column;
        }

        .topbar {
            position: sticky;
            top: 0;
            z-index: 5;
            padding: 14px;
            background: rgba(255,255,255,.9);
            border-bottom: 1px solid var(--line);
        }

        .content {
            flex: 1;
            overflow: auto;
            padding: 14px;
            padding-bottom: 90px;
        }

        .container {
            max-width: 1200px;
            margin: 0 auto;
            display: flex;
            flex-direction: column;
            gap: 12px;
        }

        .card {
            background: #fff;
            border: 1px solid var(--line);
            border-radius: var(--r-xl);
            box-shadow: var(--shadow);
        }

        .card-header {
            padding: 12px 14px;
            display: flex;
            justify-content: space-between;
            align-items: center;
            border-bottom: 1px solid var(--line);
        }

        .card-body {
            padding: 14px;
        }

        .row2,
        .row3,
        .row4 {
            display: grid;
            gap: 12px;
        }

        .qty-right input {
            text-align: right !important;
        }



        .RadComboBoxDropDown,
        .rcbSlide {
            max-height: 220px !important;
            overflow-y: auto !important;
            overflow-x: hidden !important;
            -webkit-overflow-scrolling: touch !important;
            touch-action: pan-y !important;
        }

        .RadInput, .RadPicker, .RadComboBox, .RadNumericTextBox {
            width: 100% !important;
        }

        .list-shell {
            flex: 1 1 auto;
            min-height: 0;
            display: flex;
            flex-direction: column;
            background: var(--card);
            border: 1px solid var(--line);
            border-radius: var(--radius);
            box-shadow: var(--shadow);
            overflow: hidden;
        }

        .lv-header,
        .lv-footer {
            padding: 14px 16px;
            background: #fff;
        }

        .lv-header {
            border-bottom: 1px solid var(--line);
            display: flex;
            gap: 10px;
            align-items: center;
            flex-wrap: wrap;
        }

        .lv-footer {
            flex: 0 0 auto;
            position: sticky;
            bottom: 0;
            z-index: 3;
            padding: 14px 16px;
            background: #fff;
            border-top: 1px solid var(--line);
            text-align: right;
        }

        .search-box {
            flex: 1;
            min-width: 240px;
        }

        .items-wrap {
            flex: 1 1 auto;
            min-height: 0;
            overflow-y: auto;
            -webkit-overflow-scrolling: touch;
            padding: 14px;
            display: grid;
            grid-template-columns: repeat(auto-fit, minmax(240px, 1fr));
            gap: 14px;
        }

        .product-card {
            display: grid;
            grid-template-columns: 1fr auto;
            align-items: center;
            gap: 10px;
            border: 1px solid var(--line);
            border-radius: 12px;
            padding: 12px 14px;
            background: #fff;
            cursor: pointer;
        }

        .supplier-card,
        .account-card {
            align-items: center;
            gap: 10px;
            border: 1px solid var(--line);
            border-radius: 12px;
            padding: 12px 14px;
            background: #fff;
            cursor: pointer;
        }

        .product-name {
            font-size: 15px;
            font-weight: 600;
        }

        .product-account {
            font-size: 11px;
            font-weight: 600;
            text-align: right;
            color: grey;
        }

        .Contact-name {
            font-size: 16px;
            font-weight: 800;
            color: var(--accent);
        }

        .product-meta,
        .account-code {
            color: var(--muted);
            font-size: 13px;
            margin-bottom: 6px;
        }

        .product-price {
            font-size: 16px;
            font-weight: 800;
            color: var(--accent);
            text-align: right;
        }

        .BillingTo,
        .account-name {
            font-size: 15px;
            font-weight: 600;
        }

        .empty {
            padding: 24px;
            color: var(--muted);
            text-align: center;
        }

        .btn-add {
            min-width: 180px;
        }

        .fab-addline {
            position: fixed;
            right: 190px;
            bottom: 22px;
            z-index: 2000;
        }

            .fab-addline,
            .fab-addline span,
            .fab-addline img {
                display: block;
            }

                .fab-addline img {
                    width: 56px;
                    height: 56px;
                }

         

        .items-headerRD {
            display: grid;
  grid-template-columns: 1fr 30px  190px 50px 80px 80px var(--col-taxe, 45px) 45px 90px;
  border: 1px solid var(--line);
  border-radius: var(--r-lg);
  overflow: hidden;
  margin-bottom: 8px;
   padding: 10px;
      font-size: 12px;
      font-weight: 900;
      color: var(--muted);
      background: #f8fafc;
      border-right: 1px solid var(--line);
        }

        .item-gridcutinv {
            display: grid;
            grid-template-columns: 1fr 30px  190px 50px 80px 80px var(--col-taxe, 45px) 45px 90px;
        }

        .row2 {
            grid-template-columns: 1fr 1fr;
        }

        .row3 {
            grid-template-columns: auto auto 1fr;
        }

        .row4 {
            grid-template-columns: auto auto auto 1fr;
        }

            .row3 {
                grid-template-columns: auto auto 1fr;
            }

        .row2 {
            grid-template-columns: 1fr 1fr;
        }

        .no-right-border {
    border-right: none !important;
}
        
        .no-left-border {
    border-left: none  !important;
        background-color: antiquewhite;
}
          .totals {
      display: grid;
    grid-template-columns: auto auto;  
    justify-content: end;             
    column-gap: 30px;    
    
  }
         
     
    </style>
    <%-- Signature « Portail du client » (voir css/edition-60s.css) --%>
    <link rel="preconnect" href="https://fonts.googleapis.com" />
    <link rel="stylesheet" href="https://fonts.googleapis.com/css2?family=Nunito:wght@400;600;700;800&display=swap" />
    <link rel="stylesheet" href="css/edition-60s.css?v=2026102104" />
    <script src="js/appPopup.js?v=2026111704"></script>
</head>
<body class="f60">
    <form id="form1" runat="server">
        <telerik:RadScriptManager
            ID="RadScriptManager1"
            runat="server"
            EnablePartialRendering="true"
            AsyncPostBackTimeout="300" />

        <telerik:RadAjaxLoadingPanel ID="RadAjaxLoadingPanel1" runat="server" Skin="Metro"></telerik:RadAjaxLoadingPanel>

        <telerik:RadAjaxManager ID="Ram1" runat="server">
            <AjaxSettings>
                <telerik:AjaxSetting AjaxControlID="Ram1">
                    <UpdatedControls>
                        <telerik:AjaxUpdatedControl ControlID="rpItems" />
                        <telerik:AjaxUpdatedControl ControlID="lblSupplier" />
                        <telerik:AjaxUpdatedControl ControlID="rdLabel" />
                        <telerik:AjaxUpdatedControl ControlID="lblSubTotal" />
                        <telerik:AjaxUpdatedControl ControlID="lblTax1" />
                        <telerik:AjaxUpdatedControl ControlID="lblTax2" />
                        <telerik:AjaxUpdatedControl ControlID="lblTotal" />
                    </UpdatedControls>
                </telerik:AjaxSetting>

                <telerik:AjaxSetting AjaxControlID="btnAddLine">
                    <UpdatedControls>
                        <telerik:AjaxUpdatedControl ControlID="rpItems" />
                        <telerik:AjaxUpdatedControl ControlID="lblSubTotal" />
                        <telerik:AjaxUpdatedControl ControlID="lblTax1" />
                        <telerik:AjaxUpdatedControl ControlID="lblTax2" />
                        <telerik:AjaxUpdatedControl ControlID="lblTotal" />
                    </UpdatedControls>
                </telerik:AjaxSetting>

                <telerik:AjaxSetting AjaxControlID="rpItems">
                    <UpdatedControls>
                        <telerik:AjaxUpdatedControl ControlID="rpItems" />
                        <telerik:AjaxUpdatedControl ControlID="lblSubTotal" />
                        <telerik:AjaxUpdatedControl ControlID="lblTax1" />
                        <telerik:AjaxUpdatedControl ControlID="lblTax2" />
                        <telerik:AjaxUpdatedControl ControlID="lblTotal" />
                    </UpdatedControls>
                </telerik:AjaxSetting>
            </AjaxSettings>
        </telerik:RadAjaxManager>

        <asp:Panel ID="pnlMain" runat="server" CssClass="rw-page">

           

            <%-- En-tête : rubrique et titre (PreRender) --%>
            <div class="f60-tete"><div class="f60-tete-t"><div class="f60-rub"><asp:Literal ID="litRubrique" runat="server" /></div><h2><asp:Literal ID="litTitreDoc" runat="server" /></h2></div></div>

            <div class="content">
                <div class="container">

                    <asp:Label ID="lblPostedBadge" runat="server" CssClass="badge-posted" Visible="false" Text="Comptabilisé"></asp:Label>
                    <div class="card">
                        <div class="card-body">

                            <div class="row2">
                                <div>
                                    <label><asp:Literal ID="litLblSupplier" runat="server" /></label>
                                    <asp:Label ID="lblSupplier" runat="server" CssClass="supplier-selector" Text="Sélectionner un fournisseur"></asp:Label>
                                </div>

                                <div class="field">
                                    <div style="height: 100%; display: flex; align-items: flex-end;">
                                        <telerik:RadLabel ID="rdLabel" runat="server"></telerik:RadLabel>
                                    </div>
                                </div>
                            </div>

                            <div style="height: 12px"></div>

                            <div class="row4">
                                <div  style="width:160px">
                                    <label><asp:Literal ID="litLblInvoiceDate" runat="server" /></label>
                                    <telerik:RadDatePicker  Width="160px"  ID="dpIssueDate" runat="server" />
                                </div>

                                <div id="divDueDate" runat="server" style="width:160px">
                                    <label><asp:Literal ID="litLblDueDate" runat="server" /></label>
                                    <telerik:RadDatePicker   ID="dpDueDate" runat="server" />
                                </div>

                                <div  style="width:160px">
                                    <label><asp:Literal ID="litLblReceivedDate" runat="server" /></label>
                                    <telerik:RadDatePicker   ID="dpReceivedDate" runat="server" />
                                </div>

                                <div >
                                    <br />
                                    <label><asp:Literal ID="litLblPosted" runat="server" /></label><asp:CheckBox ID="chkPost" runat="server" />

                                </div>

                            </div>

                            <div style="height: 12px"></div>

                            <div class="row2">
                                <div>
                                    <label><asp:Literal ID="litLblRefNo" runat="server" /></label>
                                    <telerik:RadTextBox ID="txtRefNo" runat="server" EmptyMessage="Référence fournisseur…" MaxLength="200" />
                                </div>
                                <div id="divPoNumber" runat="server">
                                    <label><asp:Literal ID="litLblPoNumber" runat="server" /></label>
                                    <telerik:RadTextBox ID="txtPoNumber" runat="server" EmptyMessage="PO-…" MaxLength="50" />
                                </div>
                            </div>

                        </div>
                    </div>

                    <div class="card">
                        <div class="card-header">
                            <strong><asp:Literal ID="litLblLines" runat="server" /></strong>
                        </div>

                        <div class="card-body">
                            <div class="items-headerRD">
                                <div><asp:Literal ID="litColProduct" runat="server" /></div>
                             <div></div>
                                <div style="text-align: center"><asp:Literal ID="litColAccount" runat="server" /></div>

                                <div style="text-align: center"><asp:Literal ID="litColQty" runat="server" /></div>
                                <div style="text-align: center"><asp:Literal ID="litColUnitPrice" runat="server" /></div>
                                <div style="text-align: right"><asp:Literal ID="litColLineTotal" runat="server" /></div>
                                <div style="text-align: center"><asp:Literal ID="litColTx" runat="server" /></div>
                                <div style="text-align: center"></div>
                                <div style="text-align: center"><asp:Literal ID="litColOrder" runat="server" /></div>
                            </div>

                            <div class="items-wrap" style="display: block; padding: 0;">
                                <asp:Repeater ID="rpItems" runat="server">
                                    <ItemTemplate>
                                        <div class="item-row" style="border:none; padding-bottom: 5px;" >
                                            <div class="item-gridcutinv ">
                                                <asp:HiddenField ID="hidId" runat="server" Value='<%# Eval("Id") %>' />
                                                 <div class="cell no-right-border">
                                                    
                                                    <telerik:RadTextBox ID="txtDesc" runat="server"  CssClass="no-right-border clamp-2"
                                                        TextMode="MultiLine" Rows="2" MaxLength="1000"
                                                        Text='<%# Eval("Description") %>' />
                                                </div>
                                                <div class="cell no-left-border">
                                                     
                                                    <asp:Label ID="lblProduct" runat="server"  
                                                        CssClass="product-selector lblproductselect"
                                                        Text="▾"
                                                        OnClientClick='<%# "openProductPicker(this," & Eval("Id") & "); return false;" %>'>
                                                    </asp:Label>
                                                    <asp:HiddenField ID="hidProductId" runat="server" Value='<%# Eval("ProductId") %>' />
                                                </div>

                                             

                                                <div class="cell">
                                                    
                                                    <asp:Label ID="lblAccount" runat="server"
                                                        CssClass="account-selector js-account-selector"
                                                        Text='<%# Eval("AccountName") %>'>
                                                    </asp:Label>
                                                    <asp:HiddenField ID="hidAccountId" runat="server" Value='<%# Eval("AccountId") %>' />
                                                </div>

                                                <div class="cell" style="text-align: right">
                                                     
                                                    
                                                    <span class="qty-right">
                                                        <telerik:RadTextBox ID="numQty" runat="server"
                                                            Text='<%# FormatQty(Eval("Qty")) %>'
                                                            CssClass="num-right"
                                                            oninput="fixNumber(this)" onblur="formatQtyOnBlur(this)" onfocus="this.select()">
                                                        </telerik:RadTextBox>
                                                    </span>
                                                </div>

                                                <div class="cell" style="text-align: right">
                                                     
                                                    
                                                    <span class="qty-right">
                                                        <telerik:RadTextBox ID="numUnitPrice" runat="server"
                                                            Text='<%# FormatUnitPrice(Eval("UnitPrice")) %>'
                                                            CssClass="num-right"
                                                            oninput="fixNumber(this)" onblur="formatPrice(this)" onfocus="this.select()">
                                                        </telerik:RadTextBox>
                                                    </span>
                                                </div>

                                                <div class="cell" style="text-align: right">
                                                     
                                                    <asp:Label ID="lblAmount" runat="server" CssClass="lbl-amount"
                                                        Text='<%# Eval("Amount","{0:N2}") %>' />
                                                </div>
                                                  <div class="cell" style="text-align: right">
       <telerik:RadDropDownList ID="rdTaxeStatus" OnClientItemSelected="onButtonClicked"  CssClass="no-arrow"    runat="server"  RenderMode="Auto" DropDownAutoWidth="Enabled" DropDownWidth="50px" Width="40px"></telerik:RadDropDownList>
   </div>
                                                <div class="cell actions" style="text-align: center">
                                                    <telerik:RadImageButton ID="RadImageButton1"
                                                        runat="server"
                                                        Text=""
                                                        CssClass="imgaction"
                                                        Width="25px"
                                                        Height="35px"
                                                        Image-Url="~/Images/del200.png" Image-Sizing="Stretch"
                                                        CommandName="DeleteLine"
                                                        CommandArgument='<%# Eval("Id") %>'
                                                        OnClientClicking="function(s,e){ appConfirmRad(s, e, L_CONFIRM_DELLINE); }">
                                                    </telerik:RadImageButton>
                                                </div>

                                                <div class="cell actions" style="text-align: center">
                                                    <telerik:RadImageButton ID="OrdreHaut"
                                                        runat="server"
                                                        CssClass="imgaction"
                                                        Text=""
                                                        Width="25px"
                                                         OnClientClicked ="onButtonClicked"
                                                        Height="35px"
                                                        Image-Url="~/Images/flechehaut.png" Image-Sizing="Stretch"
                                                        CommandName="OrdreHaut"
                                                        CommandArgument='<%# Eval("Id") %>'>
                                                    </telerik:RadImageButton>

                                                    <telerik:RadImageButton ID="OrdreBas"
                                                        runat="server"
                                                        Text=""
                                                        CssClass="imgaction"
                                                         OnClientClicked ="onButtonClicked"
                                                        Width="25px"
                                                        Height="35px"
                                                        Image-Url="~/Images/flechebas.png" Image-Sizing="Stretch"
                                                        CommandName="OrdreBas"
                                                        CommandArgument='<%# Eval("Id") %>'>
                                                    </telerik:RadImageButton>
                                                </div>
                                            </div>
                                        </div>
                                    </ItemTemplate>
                                </asp:Repeater>
                            </div>

                            <%-- Ajouter une ligne (sous les lignes) --%>
                            <div class="fab-addline">
                                <telerik:RadImageButton ID="btnAddLine"
                    runat="server"
                    Image-Url="~/Images/rondplus45.png"
                    Width="56px"
                    Height="56px"
                    ToolTip="Ajouter une ligne">
                </telerik:RadImageButton>
                            </div>
                        </div>
                    </div>
                </div>
            </div>

            <div class="footerbar">
                <div class="f60-actions">
                    <telerik:RadButton ID="radSave" runat="server" OnClientClicked="onSaveClicked" Text="Enregistrer" />
                </div>
                <div class="totals">
                    <div class="tot">
                        <asp:Literal ID="litCapSubTotal" runat="server" />
                    </div>
                    <div class="tot" style="justify-self: end;">
                        <strong>
                            <asp:Label ID="lblSubTotal" runat="server" Text="0.00" /></strong>
                    </div>

                    <div class="tot"><asp:Literal ID="litCapTps" runat="server" /></div>
                    <div class="tot" style="justify-self: end;">
                        <strong>
                            <asp:Label ID="lblTax1" runat="server" Text="0.00" /></strong>
                    </div>

                    <%-- (T503) Deuxième taxe (TVQ, TVP ou TVD) : cachée quand la province n'en a pas --%>
                    <asp:PlaceHolder ID="phTax2" runat="server">
                    <div class="tot"><asp:Literal ID="litCapTvq" runat="server" /></div>
                    <div class="tot" style="justify-self: end;">
                        <strong>
                            <asp:Label ID="lblTax2" runat="server" Text="0.00" /></strong>
                    </div>
                    </asp:PlaceHolder>

                    <div class="tot"><asp:Literal ID="litCapTotal" runat="server" /></div>
                    <div class="tot" style="justify-self: end;">
                        <strong>
                            <asp:Label ID="lblTotal" runat="server" Text="0.00" /></strong>
                    </div>
                </div>
            </div>



            <%-- Section overlay des Produits --%>
            <asp:HiddenField ID="hidSelectedProductId" runat="server" />
            <div id="productPickerOverlay" class="product-picker-overlay" style="display: none;">
                <div class="product-picker-shell">
                    <div class="product-picker-search">
                        <input type="text" id="productPickerSearch" oninput="filterProductsClient()" class="product-picker-input" placeholder="Rechercher un produit..." />
                        <button type="button" class="product-picker-close-inline" onclick="closeProductPicker()" aria-label="Fermer">✕</button>
                    </div>

                    <div id="productPickerList" class="product-picker-list">
                        <div class="list-shell">
                            <telerik:RadListView ID="rlvProducts" runat="server"
                                AllowPaging="false"
                                ItemPlaceholderID="itemPlaceholder">

                                <LayoutTemplate>
                                    <div class="items-wrap">
                                        <asp:PlaceHolder ID="itemPlaceholder" runat="server"></asp:PlaceHolder>
                                    </div>

                                    <div class="lv-footer">
                                        <telerik:RadButton ID="btnAddProducts" runat="server" Text="Ajouter des produits"
                                            CssClass="btn-add" OnClick="btnAddProducts_Click" />
                                    </div>
                                </LayoutTemplate>

                                <ItemTemplate>
                                    <div class="product-card" data-search='<%# Eval("Name").ToString().ToLower() %>' onclick="selectProduct('<%# Eval("Code") %>')">
                                        <div class="product-name"><%# Eval("Name") %></div>
                                        <div class="product-price"><%# Eval("Prix", "{0:C2}") %></div>
                                        <div></div>
                                        <div class="product-account"><%# Eval("account") %></div>
                                    </div>
                                </ItemTemplate>

                                <EmptyDataTemplate>
                                    <div class="empty"><asp:Literal ID="litEmptyProducts" runat="server" /></div>
                                </EmptyDataTemplate>
                            </telerik:RadListView>
                        </div>
                    </div>
                </div>
            </div>

            <%-- Section overlay des Suppliers --%>
            <asp:HiddenField ID="hidSelectedSupplierId" runat="server" />
            <div id="supplierPickerOverlay" class="supplier-picker-overlay" style="display: none;">
                <div class="supplier-picker-shell">
                    <div class="supplier-picker-searchbar">
                        <input type="text" id="supplierPickerSearch" oninput="filterSuppliersClient()" class="supplier-picker-input" placeholder="Rechercher un fournisseur..." />
                        <button type="button" class="supplier-picker-close-inline" onclick="closeSupplierPicker()" aria-label="Fermer">✕</button>
                    </div>

                    <div id="supplierPickerList" class="supplier-picker-list">
                        <div class="list-shell">
                            <telerik:RadListView ID="rlvSuppliers" runat="server"
                                AllowPaging="false"
                                ItemPlaceholderID="itemsupplierPlaceholder">

                                <LayoutTemplate>
                                    <div class="items-wrap">
                                        <asp:PlaceHolder ID="itemsupplierPlaceholder" runat="server"></asp:PlaceHolder>
                                    </div>

                                    <div class="lv-footer">
                                        <telerik:RadButton ID="btnAddSuppliers" runat="server" Text="Ajouter des fournisseurs" CssClass="btn-add" />
                                    </div>
                                </LayoutTemplate>

                                <ItemTemplate>
                                    <div class="supplier-card" data-search='<%# Eval("search").ToString().ToLower() %>' onclick="selectSupplier('<%# Eval("Id") %>')">
                                        <div class="Contact-name"><%# Eval("ContactName") %></div>
                                        <div class="BillingTo"><%# Eval("BillingTo") %></div>
                                    </div>
                                </ItemTemplate>

                                <EmptyDataTemplate>
                                    <div class="empty"><asp:Literal ID="litEmptySuppliers" runat="server" /></div>
                                </EmptyDataTemplate>
                            </telerik:RadListView>
                        </div>
                    </div>
                </div>
            </div>

            <%-- Section overlay des Comptes --%>
            <asp:HiddenField ID="hidSelectedAccountId" runat="server" />
            <div id="accountPickerOverlay" class="account-picker-overlay" style="display: none;">
                <div class="account-picker-shell">
                    <div class="account-picker-searchbar">
                        <input type="text" id="accountPickerSearch" oninput="filterAccountsClient()" class="account-picker-input" placeholder="Rechercher un compte..." />
                        <button type="button" class="account-picker-close-inline" onclick="closeAccountPicker()" aria-label="Fermer">✕</button>
                    </div>

                    <div id="accountPickerList" class="account-picker-list">
                        <div class="list-shell">
                            <telerik:RadListView ID="rlvAccounts" runat="server"
                                AllowPaging="false"
                                ItemPlaceholderID="itemaccountPlaceholder">

                                <LayoutTemplate>
                                    <div class="items-wrap">
                                        <asp:PlaceHolder ID="itemaccountPlaceholder" runat="server"></asp:PlaceHolder>
                                    </div>

                                    <div class="lv-footer">
                                        <telerik:RadButton ID="btnAddAccounts" runat="server" Text="Ajouter des comptes" CssClass="btn-add" />
                                    </div>
                                </LayoutTemplate>

                                <ItemTemplate>
                                    <div class="account-card" data-search='<%# Eval("search").ToString().ToLower() %>' onclick="selectAccount('<%# Eval("Id") %>')">
                                        <div class="account-code"><%# Eval("NoCompte") %></div>
                                        <div class="account-name"><%# Eval("Name") %></div>
                                    </div>
                                </ItemTemplate>

                                <EmptyDataTemplate>
                                    <div class="empty"><asp:Literal ID="litEmptyAccounts" runat="server" /></div>
                                </EmptyDataTemplate>
                            </telerik:RadListView>
                        </div>
                    </div>
                </div>
            </div>

        </asp:Panel>

        <telerik:RadCodeBlock ID="rcbInvoiceJs" runat="server">
        <script type="text/javascript">


            var IS_READONLY = <%= chkPost.Checked.ToString().ToLower() %>;

            // Libelles localises (fr/en/es). Ce bloc est HORS de pnlMain, les blocs de rendu
            // serveur y sont donc autorises. Les inputs HTML des selecteurs recoivent leur
            // placeholder/aria-label ici car on ne peut pas les traduire dans pnlMain.
            var L_CONFIRM_DELLINE = "<%= L("confirmDelLine") %>";
            var L_EMPTY_PRODUCTS = "<%= L("emptyProducts") %>";
            var L_EMPTY_SUPPLIERS = "<%= L("emptySuppliers") %>";
            var L_EMPTY_ACCOUNTS = "<%= L("emptyAccounts") %>";
            (function () {
                function setPh(id, v) { var el = document.getElementById(id); if (el) el.placeholder = v; }
                function setClose(sel, v) { document.querySelectorAll(sel).forEach(function (b) { b.setAttribute("aria-label", v); }); }
                function apply() {
                    setPh("productPickerSearch", "<%= L("searchProduct") %>");
                    setPh("supplierPickerSearch", "<%= L("searchSupplier") %>");
                    setPh("accountPickerSearch", "<%= L("searchAccount") %>");
                    setClose(".product-picker-close-inline,.supplier-picker-close-inline,.account-picker-close-inline", "<%= L("close") %>");
                }
                if (document.readyState !== "loading") apply();
                else document.addEventListener("DOMContentLoaded", apply);
            })();

            function onSaveClicked(sender, args) {

                // 👉 remet le flag à propre
                if (window.parent && window.parent.setInvoiceClean) {
                    window.parent.setInvoiceClean();
                }

                // ⚠️ ne pas annuler → laisse le postback / save serveur se faire
            }

            function onButtonClicked(sender, args) {
                 
               
                if (window.parent && window.parent.setInvoiceDirty) {
                    window.parent.setInvoiceDirty();
                }
            }

            /* Récupère la référence à la RadWindow parente (mode popup) */
            function GetRadWindow() {
                var oWindow = null;
                if (window.radWindow) oWindow = window.radWindow;
                else if (window.frameElement && window.frameElement.radWindow)
                    oWindow = window.frameElement.radWindow;
                return oWindow;
            }

            /* Ferme la fenêtre courante (retour liste fournisseurs) */
            function closeWin() {
                var oWnd = GetRadWindow();
                if (oWnd) oWnd.close();
            }


            function trimZeros(s) {
                s = (s || "").toString().trim();
                if (s === "") return "";
                if (s.endsWith(".")) s = s.slice(0, -1);
                if (s.indexOf(".") >= 0) {
                    s = s.replace(/0+$/, "");
                    s = s.replace(/\.$/, "");
                }
                return s;
            }

            function formatQtyOnBlur(el) {
                fixNumber(el);
                el.value = trimZeros(el.value);
            }

            function formatPrice(el) {
                fixNumber(el);
                let v = el.value;
                if (v === "") return;
                let n = parseFloat(v);
                if (isNaN(n)) {
                    el.value = "";
                    return;
                }
                let dec = n.toFixed(2);
                if (dec.endsWith(".00")) {
                    el.value = parseInt(n);
                    return;
                }
                el.value = dec;
            }

            function fixNumber(el) {
                // T468 : garder un signe moins en tête (remboursement, note de crédit).
                const neg = /^\s*-/.test(el.value || "");
                let v = (el.value || "").replace(/,/g, ".");
                v = v.replace(/[^0-9.]/g, "");
                const firstDot = v.indexOf(".");
                if (firstDot !== -1) {
                    let left = v.substring(0, firstDot);
                    let right = v.substring(firstDot + 1).replace(/\./g, "");
                    right = right.substring(0, 2);
                    v = left + "." + right;
                }
                el.value = (neg ? "-" : "") + v;
            }

            var TAX_TPS = <%= RegimeTaxe().TauxJs(1) %>;   // T503 : taux de la province de la compagnie
            var TAX_TVQ = <%= RegimeTaxe().TauxJs(2) %>;
            // T467 : Id des statuts « Taxable » (un par compagnie), pas seulement l'Id 1.
            var TAXABLE_IDS = <%= TaxableIdsJs() %>;
            // T554 : taux des codes de taxe ("c30":[TPS/TVH, TVQ/TVP]) à la date du document
            var CODES_TAXE = <%= CodesTaxeJs() %>;
            if (Object.keys(CODES_TAXE).length) document.documentElement.style.setProperty("--col-taxe", "160px");
            function getTaxValue(row) {
                var ddlEl = row.querySelector("[id*='rdTaxeStatus']");
                var ddl = ddlEl ? $find(ddlEl.id) : null;
                var item = ddl ? ddl.get_selectedItem() : null;
                return item ? ("" + item.get_value()) : "";
            }
            // T544 : les totaux enregistrés (taxes de la source à l'import), montrés tant que les
            // montants et les statuts de taxe des lignes restent ceux du chargement.
            var TOTAUX_ENREG = <%= TotauxEnregistresJs() %>;
            var signatureInitiale = null;

            function toNum(v) {
                if (v == null) return 0;
                v = ("" + v).replace(/\s/g, "").replace(",", ".");
                var n = parseFloat(v);
                return isNaN(n) ? 0 : n;
            }

            function fmt2(n) {
                n = (isNaN(n) || n == null) ? 0 : n;
                return n.toLocaleString(undefined, { minimumFractionDigits: 2, maximumFractionDigits: 2 });
            }

            function recalcRow(row) {
                var qtyEl = row.querySelector("input[id*='numQty']");
                var prEl = row.querySelector("input[id*='numUnitPrice']");
                if (!qtyEl || !prEl) return 0;

                var qty = toNum(qtyEl.value);
                var pr = toNum(prEl.value);

                var amt = Math.round(qty * pr * 100) / 100;

                var lbl = row.querySelector(".lbl-amount");
                if (lbl) lbl.innerText = fmt2(amt);

                return amt;
            }
            //Uncaught TypeError: ddl.get_value is not a function
            function getTaxStatus(row) {
                var ddlEl = row.querySelector("[id*='rdTaxeStatus']");
                if (!ddlEl) return 1;

                var ddl = $find(ddlEl.id);
                if (!ddl) return 1;

                var item = ddl.get_selectedItem();
                if (!item) return 1;

                var taxStatus = parseInt(item.get_value(), 10);

                return isNaN(taxStatus) ? 1 : taxStatus;
            }

            


                function recalcTotals() {

                    // T544 : rien de changé depuis le chargement → les totaux enregistrés
                    if (TOTAUX_ENREG) {
                        var sig = [], pret = true;
                        document.querySelectorAll(".item-row").forEach(function (row) {
                            if (row.getAttribute("data-deleted") === "1") return;
                            var ddlEl = row.querySelector("[id*='rdTaxeStatus']");
                            if (ddlEl && !$find(ddlEl.id)) pret = false;
                            sig.push(recalcRow(row).toFixed(2) + "/" + getTaxValue(row));   // T554 : code de taxe compris
                        });
                        sig = sig.join(";");
                        if (pret && signatureInitiale === null) signatureInitiale = sig;
                        if (!pret || sig === signatureInitiale) {
                            var e1 = document.getElementById("<%= lblSubTotal.ClientID %>"), e2 = document.getElementById("<%= lblTax1.ClientID %>"),
                                e3 = document.getElementById("<%= lblTax2.ClientID %>"), e4 = document.getElementById("<%= lblTotal.ClientID %>");
                            if (e1) e1.innerText = fmt2(TOTAUX_ENREG.s);
                            if (e2) e2.innerText = fmt2(TOTAUX_ENREG.t1);
                            if (e3) e3.innerText = fmt2(TOTAUX_ENREG.t2);
                            if (e4) e4.innerText = fmt2(TOTAUX_ENREG.t);
                            return;
                        }
                    }

                    var subtotal = 0;
                    var taxableSubtotal = 0;
                    var codeTps = 0, codeTvq = 0;   // T554 : lignes avec code, taxe arrondie par ligne

                    document.querySelectorAll(".item-row").forEach(function (row) {

                        if (row.getAttribute("data-deleted") === "1") return;

                        var amount = recalcRow(row);
                        subtotal += amount;


                        var tv = getTaxValue(row);
                        if (CODES_TAXE[tv]) {
                            codeTps += Math.round(amount * CODES_TAXE[tv][0] * 100) / 100;
                            codeTvq += Math.round(amount * CODES_TAXE[tv][1] * 100) / 100;
                            return;
                        }
                        var taxStatus = getTaxStatus(row);

                        console.log("taxStatus", taxStatus);



                        // 🔥 seulement TAXABLE (1)
                        if (TAXABLE_IDS.indexOf(taxStatus) >= 0) {
                            taxableSubtotal += amount;
                        }

                    });

                    subtotal = Math.round(subtotal * 100) / 100;
                    taxableSubtotal = Math.round(taxableSubtotal * 100) / 100;

                    var tps = Math.round(taxableSubtotal * TAX_TPS * 100) / 100;
                    var tvq = Math.round(taxableSubtotal * TAX_TVQ * 100) / 100;
                    tps = Math.round((tps + codeTps) * 100) / 100;
                    tvq = Math.round((tvq + codeTvq) * 100) / 100;

                    var total = Math.round((subtotal + tps + tvq) * 100) / 100;

                    var elSub = document.getElementById("<%= lblSubTotal.ClientID %>");
                    var elTps = document.getElementById("<%= lblTax1.ClientID %>");
                    var elTvq = document.getElementById("<%= lblTax2.ClientID %>");
                    var elTot = document.getElementById("<%= lblTotal.ClientID %>");

                    if (elSub) elSub.innerText = fmt2(subtotal);
                    if (elTps) elTps.innerText = fmt2(tps);
                    if (elTvq) elTvq.innerText = fmt2(tvq);
                    if (elTot) elTot.innerText = fmt2(total);
                }


                function wireInvoiceInputs() {

                    document.querySelectorAll("[id*='rdTaxeStatus']").forEach(function (ddl) {

                        var combo = $find(ddl.id);
                        if (!combo || ddl.dataset.wired === "1") return;

                        ddl.dataset.wired = "1";

                        combo.add_selectedIndexChanged(function () {
                            recalcTotals();
                        });

                    });




                    document.querySelectorAll(".item-row input[id*='numQty'], .item-row input[id*='numUnitPrice']")
                        .forEach(function (inp) {
                            if (inp.dataset.wired === "1") return;
                            inp.dataset.wired = "1";

                            inp.addEventListener("input", function () {
                                var row = inp.closest(".item-row");
                                if (row) {
                                    recalcRow(row);
                                    recalcTotals();
                                }
                            });

                            inp.addEventListener("keyup", function () {
                                var row = inp.closest(".item-row");
                                if (row) {
                                    recalcRow(row);
                                    recalcTotals();
                                }
                            });
                        });

                    recalcTotals();
                }




                function wireAccountSelectors() {
                    document.querySelectorAll(".js-account-selector").forEach(function (el) {
                        if (el.dataset.wired === "1") return;
                        el.dataset.wired = "1";

                        el.addEventListener("click", function () {
                            var row = el.closest(".item-row");
                            if (!row) return;
                            var hidId = row.querySelector("input[id*='hidId']");
                            var itemId = hidId ? hidId.value : "0";

                            openAccountPicker(el, itemId);
                        });
                    });
                }




            document.addEventListener("DOMContentLoaded", function () {
                wireInvoiceInputs();
                wireAccountSelectors();
            });

            if (window.Sys && Sys.Application) {
                Sys.Application.add_load(function () {
                    wireInvoiceInputs();
                    wireAccountSelectors();
                });
            }

            function normalizeText(str) {
                return (str || "")
                    .toLowerCase()
                    .normalize("NFD")
                    .replace(/[\u0300-\u036f]/g, "");
            }

            var currentProductLabel = null;
            var currentItemId = null;

            function closeProductPicker() {
                var overlay = document.getElementById("productPickerOverlay");
                if (overlay) overlay.style.display = "none";
                document.documentElement.classList.remove("no-page-scroll");
                document.body.classList.remove("no-page-scroll");
            }

            function openProductPicker(label, itemId) {
                if (IS_READONLY) return;
                currentItemId = itemId;
                currentProductLabel = label;
                var overlay = document.getElementById("productPickerOverlay");
                if (overlay) overlay.style.display = "block";
                if (window.parent && window.parent.setInvoiceDirty) {
                    window.parent.setInvoiceDirty();
                }
            }

            function selectProduct(productId) {
                document.getElementById("<%= hidSelectedProductId.ClientID %>").value = productId;
                if (!currentProductLabel) return;
                closeProductPicker();
                var ajaxManager = $find("<%= Ram1.ClientID %>");
                ajaxManager.ajaxRequest('PRODUCT|' + currentItemId.toString() + '|' + productId.toString());
            }

            function filterProductsClient() {
                var tb = document.getElementById("productPickerSearch");
                var q = (tb ? tb.value : "").toLowerCase().trim();

                var cards = document.querySelectorAll("#productPickerList .product-card");
                var visibleCount = 0;

                cards.forEach(function (card) {
                    var text = normalizeText(card.getAttribute("data-search"));
                    var show = q === "" || text.indexOf(q) !== -1;
                    card.style.display = show ? "" : "none";
                    if (show) visibleCount++;
                });

                toggleEmptyProductsMessage(visibleCount === 0);
            }

            function toggleEmptyProductsMessage(show) {
                var list = document.getElementById("productPickerList");
                if (!list) return;

                var empty = document.getElementById("productPickerEmptyJs");
                if (!empty) {
                    empty = document.createElement("div");
                    empty.id = "productPickerEmptyJs";
                    empty.className = "empty";
                    empty.innerText = L_EMPTY_PRODUCTS;
                    empty.style.display = "none";
                    list.appendChild(empty);
                }

                empty.style.display = show ? "block" : "none";
            }

            var currentSupplierLabel = null;

            function closeSupplierPicker() {
                var overlay = document.getElementById("supplierPickerOverlay");
                if (overlay) overlay.style.display = "none";
                document.documentElement.classList.remove("no-page-scroll");
                document.body.classList.remove("no-page-scroll");
            }

            function openSupplierPicker(label) {
                if (IS_READONLY) return;
                currentSupplierLabel = label;
                var overlay = document.getElementById("supplierPickerOverlay");
                if (overlay) overlay.style.display = "block";

                if (window.parent && window.parent.setInvoiceDirty) {
                    window.parent.setInvoiceDirty();
                }



            }

            function selectSupplier(supplierId) {
                document.getElementById("<%= hidSelectedSupplierId.ClientID %>").value = supplierId;
                closeSupplierPicker();
                var ajaxManager = $find("<%= Ram1.ClientID %>");
                ajaxManager.ajaxRequest('SUPPLIER|' + supplierId.toString());

                if (window.parent && window.parent.setInvoiceDirty) {
                    window.parent.setInvoiceDirty();
                }
            }

            function filterSuppliersClient() {
                var tb = document.getElementById("supplierPickerSearch");
                var q = (tb ? tb.value : "").toLowerCase().trim();

                var cards = document.querySelectorAll("#supplierPickerList .supplier-card");
                var visibleCount = 0;

                cards.forEach(function (card) {
                    var text = normalizeText(card.getAttribute("data-search"));
                    var show = q === "" || text.indexOf(q) !== -1;
                    card.style.display = show ? "" : "none";
                    if (show) visibleCount++;
                });

                toggleEmptySuppliersMessage(visibleCount === 0);
            }

            function toggleEmptySuppliersMessage(show) {
                var list = document.getElementById("supplierPickerList");
                if (!list) return;

                var empty = document.getElementById("supplierPickerEmptyJs");
                if (!empty) {
                    empty = document.createElement("div");
                    empty.id = "supplierPickerEmptyJs";
                    empty.className = "empty";
                    empty.innerText = L_EMPTY_SUPPLIERS;
                    empty.style.display = "none";
                    list.appendChild(empty);
                }

                empty.style.display = show ? "block" : "none";
            }

            var currentAccountLabel = null;
            var currentAccountItemId = null;

            function closeAccountPicker() {
                var overlay = document.getElementById("accountPickerOverlay");
                if (overlay) overlay.style.display = "none";
                document.documentElement.classList.remove("no-page-scroll");
                document.body.classList.remove("no-page-scroll");
                console.log("Closed account picker");
                //currentAccountLabel = null;
                //currentAccountItemId = null;
            }

            function openAccountPicker(label, itemId) {
                currentAccountLabel = label;
                currentAccountItemId = itemId;
                console.log("Opening account picker 2 for item ID: " + itemId);
                var overlay = document.getElementById("accountPickerOverlay");
                if (overlay) overlay.style.display = "block";
                if (window.parent && window.parent.setInvoiceDirty) {
                    window.parent.setInvoiceDirty();
                }
            }

            function selectAccount(accountId) {
                console.log("Selected account ID: " + accountId);
                document.getElementById("<%= hidSelectedAccountId.ClientID %>").value = accountId;

                if (!currentAccountLabel) return;
                closeAccountPicker();
                var ajaxManager = $find("<%= Ram1.ClientID %>");
                var itemId = currentAccountItemId || 0;

                console.log("Sending AJAX request for item ID: " + itemId + " and account ID: " + accountId);
                ajaxManager.ajaxRequest('ACCOUNT|' + itemId.toString() + '|' + accountId.toString());
            }

            function filterAccountsClient() {
                var tb = document.getElementById("accountPickerSearch");
                var q = (tb ? tb.value : "").toLowerCase().trim();

                var cards = document.querySelectorAll("#accountPickerList .account-card");
                var visibleCount = 0;

                cards.forEach(function (card) {
                    var text = normalizeText(card.getAttribute("data-search"));
                    var show = q === "" || text.indexOf(q) !== -1;
                    card.style.display = show ? "" : "none";
                    if (show) visibleCount++;
                });

                toggleEmptyAccountsMessage(visibleCount === 0);
            }

            function toggleEmptyAccountsMessage(show) {
                var list = document.getElementById("accountPickerList");
                if (!list) return;

                var empty = document.getElementById("accountPickerEmptyJs");
                if (!empty) {
                    empty = document.createElement("div");
                    empty.id = "accountPickerEmptyJs";
                    empty.className = "empty";
                    empty.innerText = L_EMPTY_ACCOUNTS;
                    empty.style.display = "none";
                    list.appendChild(empty);
                }

                empty.style.display = show ? "block" : "none";
            }






        </script>
        </telerik:RadCodeBlock>
    </form>
</body>
</html>
