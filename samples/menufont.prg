/*
 * $Id: menufont.prg $
 *
 * HWGUI - Harbour Win32 GUI library source code:
 * Sample demonstrating custom fonts and bitmaps in menus (Owner-Draw)
 *
 * Copyright 2026 HWGUI Team
*/

#include "hwgui.ch"

FUNCTION Main()
   LOCAL oWnd

   // 1. Set the default font for all menu items
   // (Face, Size, Weight, Italic)
   Hwg_SetMenuFont( "Segoe UI", 12, 400, .F. )

   INIT WINDOW oWnd TITLE "Menu with Fonts and Icons Example" SIZE 600, 400

   MENU OF oWnd
      MENU TITLE "&File"

         // Uses new.bmp image with Bold font
         MENUITEM "&New"       ID 101 ACTION hwg_MsgInfo("New clicked") ;
                  FONT "Segoe UI", 12, 700 BITMAP "..\image\new.bmp"

         // Uses open.bmp image with normal font
         MENUITEM "&Open..."   ID 102 ACTION hwg_MsgInfo("Open clicked") ;
                  FONT "Segoe UI", 12 BITMAP "..\image\open.bmp"

         SEPARATOR

         // Checkable item (native checkmark)
         MENUITEMCHECK "&Enable Option" ID 103 ACTION ToggleOption() FONT "Segoe UI", 12

         SEPARATOR

         // Uses exit.bmp image
         MENUITEM "E&xit"      ID 104 ACTION oWnd:Close() ;
                  FONT "Segoe UI", 12 BITMAP "..\image\exit.bmp"
      ENDMENU

      MENU TITLE "&Help"
         MENUITEM "&About"     ID 201 ACTION hwg_MsgInfo("HWGUI Fonts & Bitmaps Sample") ;
                  FONT "Segoe UI", 12
      ENDMENU
   ENDMENU

   ACTIVATE WINDOW oWnd CENTER
RETURN Nil

FUNCTION ToggleOption()
   STATIC lActive := .F.
   LOCAL oActiveWnd

   /* Toggle the state */
   lActive := !lActive

   oActiveWnd := hwg_GetActiveWindow()

   IF ! Empty( oActiveWnd )
      /* 1. Toggle the Checkmark on item 103 */
      HWG_CHECKMENUITEM( oActiveWnd, 103, lActive )

      /* 2. Enable/Disable the "Exit" item (ID 104) based on the state */
      /* Pass .T. to Enable, .F. to Disable (Gray out) */
      HWG_ENABLEMENUITEM( oActiveWnd, 104, !lActive )
   ENDIF

   hwg_MsgInfo( "Option is: " + IIf(lActive, "Active (Exit disabled)", "Inactive (Exit enabled)") )
RETURN Nil
