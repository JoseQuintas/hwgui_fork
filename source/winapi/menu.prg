/*
 * $Id$
 *
 * HWGUI - Harbour Win32 GUI library source code:
 * Prg level menu functions
 *
 * Copyright 2001 Alexander S.Kresin <alex@kresin.ru>
 * www - http://www.kresin.ru
*/

#include "hwgui.ch"
#include "hbclass.ch"

#define  MENU_FIRST_ID          32000
#define  CONTEXTMENU_FIRST_ID   32900
#define  FLAG_DISABLED          1
#define  FLAG_CHECK             2

STATIC _aMenuDef, _oWnd, _aAccel, _nLevel, _Id, _oMenu, _oBitmap

CLASS HMenu INHERIT HObject

   DATA handle
   DATA aMenu
   METHOD New()  INLINE Self
   METHOD END()  INLINE Hwg_DestroyMenu( ::handle )
   METHOD Show( oWnd, xPos, yPos, lWnd )

ENDCLASS

METHOD Show( oWnd, xPos, yPos, lWnd ) CLASS HMenu

   LOCAL aCoor

   oWnd:oPopup := Self
   IF PCount() == 1 .OR. lWnd == Nil .OR. ! lWnd
      IF PCount() == 1
         aCoor := hwg_GetCursorPos()
         xPos  := aCoor[ 1 ]
         yPos  := aCoor[ 2 ]
      ENDIF
      Hwg_trackmenu( ::handle, xPos, yPos, oWnd:handle )
   ELSE
      aCoor := hwg_Clienttoscreen( oWnd:handle, xPos, yPos )
      Hwg_trackmenu( ::handle, aCoor[ 1 ], aCoor[ 2 ], oWnd:handle )
   ENDIF

   RETURN Nil

FUNCTION Hwg_CreateMenu

   LOCAL hMenu

   IF Empty( hMenu := hwg__CreateMenu() )
      RETURN Nil
   ENDIF

   RETURN { { },,, hMenu }

FUNCTION Hwg_SetMenu( oWnd, aMenu )

   IF ! Empty( oWnd:handle )
      IF hwg__SetMenu( oWnd:handle, aMenu[ 5 ] )
         oWnd:menu := aMenu
      ELSE
         RETURN .F.
      ENDIF
   ELSE
      oWnd:menu := aMenu
   ENDIF

   RETURN .T.

/*
 *  AddMenuItem( aMenu, cItem, nMenuId, lSubMenu, bItem, nPos,
 *               cFont, nFontSize, nFontWeight, lItalic, hBmp ) --> aMenuItem
 *
 *  If nPos is omitted, the function appends the menu item to the end of
 *  the menu; otherwise it inserts it at nPos.
 *
 *  cFont / nFontSize / nFontWeight / lItalic : per-item font attributes.
 *      When Nil, the item uses the global font set with Hwg_SetMenuFont().
 *  hBmp : HBITMAP handle to draw on the item (Nil = no bitmap).
 */

FUNCTION Hwg_AddMenuItem( aMenu, cItem, nMenuId, lSubMenu, bItem, nPos, ;
                          cFont, nFontSize, nFontWeight, lItalic, hBmp )

   LOCAL hSubMenu, aItem

   IF nPos == Nil
      nPos := Len( aMenu[ 1 ] ) + 1
   ENDIF

   hSubMenu := aMenu[ 5 ]
   hSubMenu := hwg__AddMenuItem( hSubMenu, cItem, nPos - 1, .T., nMenuId, ;
                                  , lSubMenu, ;
                                  cFont, nFontSize, nFontWeight, lItalic, hBmp )

   IF Empty( lSubMenu )
      /* Menu item normal: 12 posições */
      aItem := { bItem, cItem, nMenuId, 0, Nil, Nil, Nil, ;
                 cFont, nFontSize, nFontWeight, lItalic, hBmp }
   ELSE
      /* Submenu: guarda o handle na posição 5 */
      aItem := { { }, cItem, nMenuId, 0, hSubMenu, Nil, Nil, ;
                 cFont, nFontSize, nFontWeight, lItalic, hBmp }
   ENDIF

   IF nPos > Len( aMenu[ 1 ] )
      AAdd( aMenu[ 1 ], aItem )
      RETURN ATail( aMenu[ 1 ] )
   ELSE
      AAdd( aMenu[ 1 ], Nil )
      AIns( aMenu[ 1 ], nPos )
      aMenu[ 1, nPos ] := aItem
      RETURN aMenu[ 1, nPos ]
   ENDIF

   RETURN Nil

FUNCTION Hwg_FindMenuItem( aMenu, nId, nPos )

   LOCAL nPos1, aSubMenu

   nPos := 1
   DO WHILE nPos <= Len( aMenu[ 1 ] )
      IF aMenu[ 1, nPos, 3 ] == nId
         RETURN aMenu
      ELSEIF ValType( aMenu[ 1, nPos, 1 ] ) == "A"
         IF ( aSubMenu := Hwg_FindMenuItem( aMenu[ 1, nPos ] , nId, @nPos1 ) ) != Nil
            nPos := nPos1
            RETURN aSubMenu
         ENDIF
      ENDIF
      nPos ++
   ENDDO

   RETURN Nil

FUNCTION Hwg_GetSubMenuHandle( aMenu, nId )

   LOCAL aSubMenu := Hwg_FindMenuItem( aMenu, nId )

   RETURN IIf( aSubMenu == Nil, 0, aSubMenu[ 5 ] )

FUNCTION hwg_BuildMenu( aMenuInit, hWnd, oWnd, nPosParent, lPopup )

   LOCAL hMenu, nPos, aMenu, oBmp

   IF nPosParent == Nil
      IF lPopup == Nil .OR. ! lPopup
         hMenu := hwg__CreateMenu()
      ELSE
         hMenu := hwg__CreatePopupMenu()
      ENDIF
      aMenu := { aMenuInit,,,, hMenu }
   ELSE
      hMenu := aMenuInit[ 5 ]
      nPos := Len( aMenuInit[ 1 ] )
      aMenu := aMenuInit[ 1, nPosParent ]
      /* This code is just to ensure hfrmtmpl.prg menu runtime is enabled */
      IIf( ValType( aMenu[ 4 ] ) == "L", aMenu[ 4 ] := .f., )
      hMenu := hwg__AddMenuItem( hMenu, aMenu[ 2 ], nPos + 1, .T., aMenu[ 3 ], aMenu[ 4 ], .T. )
      IF Len( aMenu ) < 5
         AAdd( aMenu, hMenu )
      ELSE
         aMenu[ 5 ] := hMenu
      ENDIF
   ENDIF

   nPos := 1
   DO WHILE nPos <= Len( aMenu[ 1 ] )
      IF ValType( aMenu[ 1, nPos, 1 ] ) == "A"
         hwg_BuildMenu( aMenu,,, nPos )
      ELSE
         IF aMenu[ 1, nPos, 1 ] == Nil .OR. aMenu[ 1, nPos, 2 ] != Nil
            /* This code is just to ensure hfrmtmpl.prg menu runtime is enabled */
            IIf( ValType( aMenu[ 1, nPos, 4 ] ) == "L", aMenu[ 1, nPos, 4 ] := .f., )

            hwg__AddMenuItem( hMenu, aMenu[ 1, nPos, 2 ], nPos, .T., ;
                              aMenu[ 1, nPos, 3 ], aMenu[ 1, nPos, 4 ], .F., ;
                              aMenu[ 1, nPos, 8 ], aMenu[ 1, nPos, 9 ], ;
                              aMenu[ 1, nPos, 10 ], aMenu[ 1, nPos, 11 ], ;
                              aMenu[ 1, nPos, 12 ] )

            oBmp := SearchPosBitmap( aMenu[ 1, nPos, 3 ] )
            IF oBmp[ 1 ] .AND. Empty( aMenu[ 1, nPos, 12 ] )
               hwg__Setmenuitembitmaps( hMenu, aMenu[ 1, nPos, 3 ], oBmp[ 2 ], "" )
            ENDIF
         ENDIF
      ENDIF
      nPos ++
   ENDDO

   IF hWnd != Nil .AND. oWnd != Nil
      Hwg_SetMenu( oWnd, aMenu )
   ELSEIF _oMenu != Nil
      _oMenu:handle := aMenu[ 5 ]
      _oMenu:aMenu := aMenu
   ENDIF

   RETURN Nil

FUNCTION Hwg_BeginMenu( oWnd, nId, cTitle )

   LOCAL aMenu, i

   IF oWnd != Nil
      _aMenuDef := { }
      _aAccel   := { }
      _oBitmap  := { }
      _oWnd     := oWnd
      _oMenu    := Nil
      _nLevel   := 0
      _Id       := IIf( nId == Nil, MENU_FIRST_ID, nId )
   ELSE
      nId   := IIf( nId == Nil, ++ _Id, nId )
      aMenu := _aMenuDef
      FOR i := 1 TO _nLevel
         aMenu := ATail( aMenu )[ 1 ]
      NEXT
      _nLevel ++
      AAdd( aMenu, { { }, cTitle, nId, 0 } )
   ENDIF

   RETURN .T.

FUNCTION Hwg_ContextMenu()

   _aMenuDef := { }
   _oBitmap  := { }
   _oWnd := Nil
   _nLevel := 0
   _Id := CONTEXTMENU_FIRST_ID
   _oMenu := HMenu():New()
   RETURN _oMenu

FUNCTION Hwg_EndMenu()

   IF _nLevel > 0
      _nLevel --
   ELSE
      hwg_BuildMenu( AClone( _aMenuDef ), IIf( _oWnd != Nil, _oWnd:handle, Nil ), ;
                 _oWnd,, IIf( _oWnd != Nil, .F., .T. ) )
      IF _oWnd != Nil .AND. _aAccel != Nil .AND. ! Empty( _aAccel )
         _oWnd:hAccel := hwg_Createacceleratortable( _aAccel )
      ENDIF
      _aMenuDef := Nil
      _oBitmap  := Nil
      _aAccel   := Nil
      _oWnd     := Nil
      _oMenu    := Nil
   ENDIF

   RETURN .T.

/*
 * DefineMenuItem( cItem, nId, bItem, lDisabled, accFlag, accKey,
 *                 lBitmap, lResource, lCheck,
 *                 nWidth, nHeight, nBackColor,
 *                 cFont, nFontSize, nFontWeight, lItalic )
 *
 * Extra parameters (since MENU-FONT-BITMAP support):
 *   cFont       - font face (Nil = use global font set with Hwg_SetMenuFont)
 *   nFontSize   - size in points (Nil = use global size)
 *   nFontWeight - FW_NORMAL / FW_BOLD (Nil = FW_NORMAL)
 *   lItalic     - .T. for italic
 *
 * The array stored in _aMenuDef has 12 elements:
 *   1 bItem, 2 cItem, 3 nId, 4 nFlag, 5 subHandle,
 *   6 nWidth, 7 nHeight, 8 cFont, 9 nFontSize,
 *   10 nFontWeight, 11 lItalic, 12 hBmp
 */
FUNCTION Hwg_DefineMenuItem( cItem, nId, bItem, lDisabled, accFlag, accKey, ;
                             lBitmap, lResource, lCheck, ;
                             nWidth, nHeight, nBackColor, ;
                             cFont, nFontSize, nFontWeight, lItalic )

   LOCAL aMenu, i, oBmp, nFlag, hBmp

   lCheck    := IIf( lCheck    == Nil, .F., lCheck )
   lDisabled := IIf( lDisabled == Nil, .F., lDisabled )
   nFlag     := Hwg_BitOr( IIf( lCheck, FLAG_CHECK, 0 ), ;
                           IIf( lDisabled, FLAG_DISABLED, 0 ) )

   aMenu := _aMenuDef
   FOR i := 1 TO _nLevel
      aMenu := ATail( aMenu )[ 1 ]
   NEXT

   IF ! Empty( cItem )
      cItem := StrTran( cItem, "\t", Chr( 9 ) )
   ENDIF

   nId := IIf( nId == Nil .AND. cItem != Nil, ++ _Id, nId )

   /* Load the bitmap now so it can already travel to the C level as
    * an HBITMAP. When a bitmap is present, the item is rendered via
    * owner-draw (see hwg__AddMenuItem), not through the native
    * SetMenuItemBitmaps path. */
   hBmp := Nil
   IF lBitmap != Nil .AND. ! Empty( lBitmap )
      IF lResource == Nil ; lResource := .F. ; ENDIF

      IF ! lResource
         oBmp := HBitmap():AddFile( lBitmap, , , nWidth, nHeight )
      ELSE
         oBmp := HBitmap():AddResource( lBitmap, , , nWidth, nHeight, nBackColor )
      ENDIF

      /* Check if the bitmap was loaded successfully to avoid runtime errors */
      IF ! Empty( oBmp )
         hBmp := oBmp:Handle
         AAdd( _oBitmap, { .t., oBmp:Handle, cItem, nId } )
      ELSE
         AAdd( _oBitmap, { .F., "", cItem, nId } )
      ENDIF
   ELSE
      AAdd( _oBitmap, { .F., "", cItem, nId } )
   ENDIF

   /* Store font and bitmap alongside the item definition. hwg_BuildMenu
    * will forward them to hwg__AddMenuItem, which in turn calls
    * hwg_SetMenuItemStyle() to convert the item to owner-draw when
    * needed. */
   AAdd( aMenu, { bItem, cItem, nId, nFlag, ;
                  Nil, nWidth, nHeight, ;
                  cFont, nFontSize, nFontWeight, lItalic, hBmp } )

   IF accFlag != Nil .AND. accKey != Nil
      AAdd( _aAccel, { accFlag, accKey, nId } )
   ENDIF

   RETURN .T.

FUNCTION Hwg_DefineAccelItem( nId, bItem, accFlag, accKey )

   LOCAL aMenu, i

   aMenu := _aMenuDef
   FOR i := 1 TO _nLevel
      aMenu := ATail( aMenu )[ 1 ]
   NEXT
   nId := IIf( nId == Nil, ++ _Id, nId )
   AAdd( aMenu, { bItem, Nil, nId, 0 } )
   AAdd( _aAccel, { accFlag, accKey, nId } )

   RETURN .T.


FUNCTION Hwg_SetMenuItemBitmaps( aMenu, nId, abmp1, abmp2 )

   LOCAL aSubMenu := Hwg_FindMenuItem( aMenu, nId )
   LOCAL oMenu  && := aSubMenu

   oMenu := IIf( aSubMenu == Nil, 0, aSubMenu[ 5 ] )
   hwg__Setmenuitembitmaps( oMenu, nId, abmp1, abmp2 )

   RETURN Nil

FUNCTION Hwg_InsertBitmapMenu( aMenu, nId, lBitmap, oResource )

   LOCAL aSubMenu := Hwg_FindMenuItem( aMenu, nId )
   LOCAL oBmp
   LOCAL oMenu && := aSubMenu, oBmp

   // Serge(seohic) suggestion
   IF oResource == Nil .or. ! oResource
      oBmp := HBitmap():AddFile( lBitmap )
   ELSE
      oBmp := HBitmap():AddResource( lBitmap )
   ENDIF
   oMenu := IIf( aSubMenu == Nil, 0, aSubMenu[ 5 ] )
   HWG__InsertBitmapMenu( oMenu, nId, oBmp:handle )
   RETURN Nil

STATIC FUNCTION SearchPosBitmap( nPos_Id )

   LOCAL nPos := 1, lBmp := { .F., "" }

   IF _oBitmap != Nil
      DO WHILE nPos <= Len( _oBitmap )

         IF _oBitmap[ nPos ][ 4 ] == nPos_Id
            lBmp := { _oBitmap[ nPos ][ 1 ], _oBitmap[ nPos ][ 2 ], _oBitmap[ nPos ][ 3 ] }
         ENDIF

         nPos ++

      ENDDO
   ENDIF

   RETURN lBmp

FUNCTION hwg_DeleteMenuItem( oWnd, nId )

   LOCAL aSubMenu, nPos

   IF ( aSubMenu := Hwg_FindMenuItem( oWnd:menu, nId, @nPos ) ) != Nil
      ADel( aSubMenu[ 1 ], nPos )
      ASize( aSubMenu[ 1 ], Len( aSubMenu[ 1 ] ) - 1 )

      hwg_DeleteMenu( hwg_Getmenuhandle( oWnd:handle ), nId )
   ENDIF

   RETURN Nil

/* ============================================================
 * Owner-draw menu support: command extensions
 * ------------------------------------------------------------
 * MENUITEM gains a FONT clause:
 *
 *   MENUITEM "Novo" ACTION Fazer() FONT "Segoe UI", 12
 *   MENUITEM "Novo" ACTION Fazer() FONT "Segoe UI", 12, 700
 *   MENUITEM "Novo" ACTION Fazer() FONT "Segoe UI", 12, 700, .T.
 *
 * FONT may be combined with BITMAP / FROM RESOURCE / WIDTH / HEIGHT /
 * BACKCOLOR as before; the item will be rendered via owner-draw when
 * any of those is present.
 * ============================================================ */

#xcommand MENU [ OF <oWnd> ] [ ID <nId> ] [ TITLE <cTitle> ] ;
          => ;
    Hwg_BeginMenu( <oWnd>, <nId>, <cTitle> )

#xcommand CONTEXT MENU <oMenu> ;
          => ;
    <oMenu> := Hwg_ContextMenu()

#xcommand ENDMENU           => Hwg_EndMenu()

#xcommand MENUITEM <item> [ ID <nId> ]      ;
            ACTION <act>                    ;
            [ FONT <cFont> [, <nFontSize> [, <nFontWeight> [, <lItalic> ] ] ] ] ;
            [ BITMAP <bmp> ]                ;
            [ WIDTH <nW> ]                  ;
            [ HEIGHT <nH> ]                 ;
            [ BACKCOLOR <nBg> ]             ;
            [<res: FROM RESOURCE>]          ;
            [ ACCELERATOR <flag>, <key> ]   ;
            [<lDisabled: DISABLED>]         ;
          => ;
    Hwg_DefineMenuItem( <item>, <nId>, <{act}>, <.lDisabled.>, ;
                        <flag>, <key>, <bmp>, <.res.>, .f., ;
                        <nW>, <nH>, <nBg>, ;
                        <cFont>, <nFontSize>, <nFontWeight>, <lItalic> )

#xcommand MENUITEMCHECK <item> [ ID <nId> ] ;
            [ ACTION <act> ]                ;
            [ FONT <cFont> [, <nFontSize> [, <nFontWeight> [, <lItalic> ] ] ] ] ;
            [ BITMAP <bmp> ]                ;
            [ WIDTH <nW> ]                  ;
            [ HEIGHT <nH> ]                 ;
            [ BACKCOLOR <nBg> ]             ;
            [<res: FROM RESOURCE>]          ;
            [ ACCELERATOR <flag>, <key> ]   ;
            [<lDisabled: DISABLED>]         ;
          => ;
    Hwg_DefineMenuItem( <item>, <nId>, <{act}>, <.lDisabled.>, ;
                        <flag>, <key>, <bmp>, <.res.>, .t., ;
                        <nW>, <nH>, <nBg>, ;
                        <cFont>, <nFontSize>, <nFontWeight>, <lItalic> )

#xcommand MENUITEMBITMAP <oMain>  ID <nId> ;
            BITMAP <bmp>                  ;
            [<res: FROM RESOURCE>]         ;
          => ;
    Hwg_InsertBitmapMenu( <oMain>:menu, <nId>, <bmp>, <.res.>)

#xcommand ACCELERATOR <flag>, <key>       ;
            [ ID <nId> ]                  ;
            ACTION <act>                  ;
          => ;
    Hwg_DefineAccelItem( <nId>, <{act}>, <flag>, <key> )

#xcommand SEPARATOR         => Hwg_DefineMenuItem()

/* ============================================================
 * Owner-draw menu support: public API
 * ============================================================ */

/*
 * Hwg_SetMenuFont( cFace, nSize, nWeight, lItalic )
 *
 * Sets the global default font for owner-draw menu items. Items whose
 * MENUITEM command does not specify its own FONT clause use these
 * values. Called once at start-up typically:
 *
 *   Hwg_SetMenuFont( "Segoe UI", 11, 500, .F. )
 */
FUNCTION Hwg_SetMenuFont( cFace, nSize, nWeight, lItalic )

   IF cFace   == Nil ; cFace   := "Segoe UI" ; ENDIF
   IF nSize   == Nil ; nSize   := 9          ; ENDIF
   IF nWeight == Nil ; nWeight := 400        ; ENDIF
   IF lItalic == Nil ; lItalic := .F.        ; ENDIF

   RETURN HWG_SETMENUFONT_C( cFace, nSize, nWeight, lItalic )

/*
 * Hwg_SetMenuItemStyle( aMenu, nId, cFont, nSize, nWeight, lItalic, hBmp )
 *
 * Late override: marks an already-created menu item as owner-draw and
 * changes its font/bitmap. Normally not needed when the MENUITEM command
 * already carries FONT/BITMAP, but useful for runtime changes.
 */
FUNCTION Hwg_SetMenuItemStyle( aMenu, nId, cFont, nSize, nWeight, lItalic, hBmp )

   LOCAL aSubMenu := Hwg_FindMenuItem( aMenu, nId )

   LOCAL hMenu    := IIf( aSubMenu == Nil, 0, aSubMenu[ 5 ] )

   IF Empty( hMenu )
      hMenu := aMenu[ 5 ]
   ENDIF

   IF Empty( hMenu )
      RETURN .F.
   ENDIF

   RETURN HWG__SETMENUITEMSTYLE( hMenu, nId, cFont, nSize, nWeight, lItalic, hBmp )

/* ====================== EOF of menu.prg ======================= */
