
/*
 * $Id$
 *
 * HWGUI - Harbour Win32 GUI library source code:
 * HRadioButton class
 *
 * Copyright 2002 Alexander S.Kresin <alex@kresin.ru>
 * www - http://www.kresin.ru
*/

#include "hwgui.ch"
#include "hbclass.ch"

CLASS HRadioGroup INHERIT HObject

   CLASS VAR oGroupCurrent
   DATA aButtons
   DATA nValue  INIT 1
   DATA bSetGet
   DATA oHGroup

   METHOD New( vari, bSetGet )
   METHOD NewRg( oWndParent, nId, nStyle, vari, bSetGet, nLeft, nTop, nWidth, nHeight, ;
      cCaption, oFont, bInit, bSize, tcolor, bColor )
   METHOD EndGroup( nSelected )
   METHOD Value( nValue ) SETGET
   METHOD Refresh() INLINE iif( ::bSetGet != Nil, ::Value := Eval(::bSetGet ), .T. )

ENDCLASS

METHOD New( vari, bSetGet ) CLASS HRadioGroup

   ::oGroupCurrent := Self
   ::aButtons := {}

   IF vari != Nil
      IF ValType( vari ) == "N"
         ::nValue := vari
      ENDIF
      ::bSetGet := bSetGet
   ENDIF

   RETURN Self

METHOD NewRg( oWndParent, nId, nStyle, vari, bSetGet, nLeft, nTop, nWidth, nHeight, ;
      cCaption, oFont, bInit, bSize, tcolor, bColor ) CLASS HRadioGroup

   ::oGroupCurrent := Self
   ::aButtons := {}

   ::oHGroup := HGroup():New( oWndParent, nId, nStyle, nLeft, nTop, nWidth, nHeight, cCaption, ;
         oFont, bInit, bSize, , tcolor, bColor )

   IF vari != NIL
      IF Valtype( vari ) == "N"
         ::nValue := vari
      ENDIF
      ::bSetGet := bSetGet
   ENDIF

   RETURN Self

METHOD EndGroup( nSelected ) CLASS HRadioGroup

   LOCAL nLen

   IF ::oGroupCurrent != Nil .AND. ( nLen := Len( ::oGroupCurrent:aButtons ) ) > 0

      nSelected := iif( nSelected != Nil .AND. nSelected <= nLen .AND. nSelected > 0, ;
         nSelected, ::oGroupCurrent:nValue )
      IF nSelected != 0 .AND. nSelected <= nlen
         IF !Empty( ::oGroupCurrent:aButtons[nlen]:handle )
            hwg_Checkradiobutton( ::oGroupCurrent:aButtons[nlen]:oParent:handle, ;
               ::oGroupCurrent:aButtons[1]:id,    ;
               ::oGroupCurrent:aButtons[nLen]:id, ;
               ::oGroupCurrent:aButtons[nSelected]:id )
         ELSE
            ::oGroupCurrent:aButtons[nLen]:bInit :=                      ;
               &( "{|o|hwg_Checkradiobutton(o:oParent:handle," +         ;
               LTrim( Str( ::oGroupCurrent:aButtons[1]:id ) ) + "," +    ;
               LTrim( Str( ::oGroupCurrent:aButtons[nLen]:id ) ) + "," + ;
               LTrim( Str( ::oGroupCurrent:aButtons[nSelected]:id ) ) + ")}" )
         ENDIF
      ENDIF
   ENDIF
   ::oGroupCurrent := Nil

   RETURN Nil

METHOD Value( nValue ) CLASS HRadioGroup

   LOCAL nLen

   IF nValue != Nil
      IF ( nLen := Len( ::aButtons ) ) > 0 .AND. nValue > 0 .AND. nValue <= nLen
         hwg_Checkradiobutton( ::aButtons[nlen]:oParent:handle, ;
            ::aButtons[1]:id,    ;
            ::aButtons[nLen]:id, ;
            ::aButtons[nValue]:id )
         ::nValue := nValue
         IF ::bSetGet != NIL
            Eval( ::bSetGet, nValue, Self )
         ENDIF
      ENDIF
   ENDIF

   RETURN ::nValue


CLASS HRadioButton INHERIT HControl

   CLASS VAR winclass INIT "BUTTON"

   DATA oGroup
   DATA bClick
   DATA nShape INIT HWG_SHAPE_DEFAULT
   DATA nShapeSize INIT HWG_SHAPESIZE_DEFAULT

   METHOD New( oWndParent, nId, nStyle, nLeft, nTop, ;
      nWidth, nHeight, cCaption, oFont, ;
      bInit, bSize, bPaint, bClick, ctooltip, ;
      tcolor, bcolor, lTransp, nShape, nShapeSize )

   METHOD Activate()
   METHOD Init()

   METHOD Redefine( oWndParent, nId, oFont, ;
      bInit, bSize, bPaint, bClick, ctooltip, ;
      tcolor, bcolor, nShape, nShapeSize )

   METHOD Value( lValue ) SETGET
   METHOD SetShape( nShape )
   METHOD SetShapeSize( nShapeSize )

ENDCLASS

METHOD New( oWndParent, nId, nStyle, nLeft, nTop, nWidth, nHeight, cCaption, oFont, ;
      bInit, bSize, bPaint, bClick, ctooltip, tcolor, bcolor, lTransp, nShape, nShapeSize ) CLASS HRadioButton

   ::oParent := iif( oWndParent == Nil, ::oDefaultParent, oWndParent )
   ::id      := iif( nId == Nil, ::NewId(), nId )
   ::title   := cCaption
   ::oGroup  := HRadioGroup():oGroupCurrent
   IF !Empty( lTransp )
      ::extStyle := WS_EX_TRANSPARENT
   ENDIF
   ::style   := Hwg_BitOr( iif( nStyle == Nil,0,nStyle ), BS_AUTORADIOBUTTON + ;
      WS_CHILD + WS_VISIBLE + WS_TABSTOP + ;
      iif( ::oGroup != Nil .AND. Empty( ::oGroup:aButtons ), WS_GROUP, 0 ) )
   ::oFont   := oFont
   ::nLeft   := nLeft
   ::nTop    := nTop
   ::nWidth  := nWidth
   ::nHeight := nHeight
   ::bInit   := bInit
   IF ValType( bSize ) == "N"
      ::Anchor := bSize
   ELSE
      ::bSize  := bSize
   ENDIF
   ::bPaint  := bPaint
   ::tooltip := ctooltip
   ::tcolor  := tcolor
   IF tColor != Nil .AND. bColor == Nil
      bColor := hwg_Getsyscolor( COLOR_3DFACE )
   ENDIF
   ::bcolor  := bcolor
   IF bColor != Nil
      ::brush := HBrush():Add( bcolor )
   ENDIF

   ::bClick := bClick

   ::SetShapeSize( nShapeSize )
   ::SetShape( nShape )

   ::Activate()
   ::oParent:AddControl( Self )
   IF bClick != Nil .AND. ( ::oGroup == Nil .OR. ::oGroup:bSetGet == Nil )
      ::oParent:AddEvent( 0, ::id, {|o,id| onClick(o,id)} )
   ENDIF
   IF ::oGroup != Nil
      AAdd( ::oGroup:aButtons, Self )
      ::oParent:AddEvent( BN_CLICKED, ::id, { |o,id|__Valid( o:FindControl(id) ) } )
   ENDIF

   RETURN Self

METHOD Activate() CLASS HRadioButton

   IF !Empty( ::oParent:handle )
      ::handle := hwg_Createbutton( ::oParent:handle, ::id, ;
         ::style, ::nLeft, ::nTop, ::nWidth, ::nHeight, ::title )
      ::Init()
   ENDIF

   RETURN Nil


METHOD Init() CLASS HRadioButton

   IF !::lInit
      ::Super:Init()

      IF !Empty( ::handle ) .AND. ;
         ::nShape != HWG_SHAPE_DEFAULT

         hwg_SetCheckShape( ::handle, ;
                            ::nShape, ::nShapeSize )
      ENDIF
   ENDIF

   RETURN Nil


/* Parameter lInit was removed a long time ago */
METHOD Redefine( oWndParent, nId, oFont, bInit, bSize, bPaint, ;
      bClick, ctooltip, tcolor, bcolor, nShape, nShapeSize ) CLASS HRadioButton

   ::oParent := iif( oWndParent == Nil, ::oDefaultParent, oWndParent )
   ::id      := nId
   ::oGroup  := HRadioGroup():oGroupCurrent
   ::style   := ::nLeft := ::nTop := ::nWidth := ::nHeight := 0
   ::oFont   := oFont
   ::bInit   := bInit
   IF ValType( bSize ) == "N"
      ::Anchor := bSize
   ELSE
      ::bSize  := bSize
   ENDIF
   ::bPaint  := bPaint
   ::tooltip := ctooltip
   ::tcolor  := tcolor
   IF tColor != Nil .AND. bColor == Nil
      bColor := hwg_Getsyscolor( COLOR_3DFACE )
   ENDIF
   ::bcolor  := bcolor
   IF bColor != Nil
      ::brush := HBrush():Add( bcolor )
   ENDIF

   ::bClick := bClick

   ::SetShapeSize( nShapeSize )
   ::SetShape( nShape )

   ::oParent:AddControl( Self )

   IF bClick != Nil .AND. ( ::oGroup == Nil .OR. ::oGroup:bSetGet == Nil )
      ::oParent:AddEvent( 0, ::id, {|o,id| onClick(o,id)} )
   ENDIF
   IF ::oGroup != Nil
      AAdd( ::oGroup:aButtons, Self )
      ::oParent:AddEvent( BN_CLICKED, ::id, { |o,id|__Valid( o:FindControl(id) ) } )
   ENDIF

   RETURN Self

METHOD Value( lValue ) CLASS HRadioButton

   IF lValue != Nil
      hwg_Sendmessage( ::handle, BM_SETCHECK, Iif(lValue,BST_CHECKED,BST_UNCHECKED), 0 )
   ENDIF

   RETURN ( hwg_Sendmessage( ::handle,BM_GETCHECK,0,0 ) == 1 )


METHOD SetShape( nShape ) CLASS HRadioButton

   IF ValType( nShape ) == "N"
      IF nShape >= HWG_SHAPE_DEFAULT .AND. ;
         nShape <= HWG_SHAPE_ROUNDED .AND. ;
         nShape == Int( nShape )

         IF Empty( ::handle )
            ::nShape := nShape

         ELSEIF hwg_SetCheckShape( ::handle, ;
                    nShape, ::nShapeSize )

            ::nShape := nShape
         ENDIF
      ENDIF
   ENDIF

   RETURN Self

METHOD SetShapeSize( nShapeSize ) CLASS HRadioButton

   IF ValType( nShapeSize ) == "N"
      IF nShapeSize >= HWG_SHAPESIZE_MIN .AND. ;
         nShapeSize <= HWG_SHAPESIZE_MAX .AND. ;
         nShapeSize == Int( nShapeSize )

         IF Empty( ::handle ) .OR. ;
            ::nShape == HWG_SHAPE_DEFAULT

            ::nShapeSize := nShapeSize

         ELSEIF hwg_SetCheckShape( ::handle, ;
                    ::nShape, nShapeSize )

            ::nShapeSize := nShapeSize
         ENDIF

      ENDIF
   ENDIF

   RETURN Self

STATIC FUNCTION __Valid( oCtrl )

   oCtrl:oGroup:nValue := Ascan( oCtrl:oGroup:aButtons, { |o|o:id == oCtrl:id } )
   IF oCtrl:oGroup:bSetGet != Nil
      Eval( oCtrl:oGroup:bSetGet, oCtrl:oGroup:nValue )
   ENDIF
   IF oCtrl:bClick != Nil
      Eval( oCtrl:bClick, oCtrl, oCtrl:oGroup:nValue )
   ENDIF

   RETURN .T.

STATIC FUNCTION onClick( oParent, id )

   LOCAL oCtrl := oParent:FindControl( id )

   IF !Empty( oCtrl )
      Eval( oCtrl:bClick, oCtrl )
   ENDIF

   RETURN .T.

