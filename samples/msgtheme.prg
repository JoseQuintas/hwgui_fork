/*
 * msgtheme.prg - demo of hwg_MsgBoxTheme()
 *
 * Build (example): hbmk2 msgtheme.prg hwgui.hbc
 */

#include "hwgui.ch"

FUNCTION Main()

   LOCAL oMain
   LOCAL nBack := IIf( hwg_ShouldAppsUseDarkMode(), hwg_DarkThemeColor( 0 ), NIL )

   INIT WINDOW oMain MAIN TITLE "MsgBox theme demo" BACKCOLOR nBack ;
      AT 200, 100 SIZE 340, 270

   @ 20,  20 BUTTON "0 - Auto (follow Windows)" SIZE 300, 32 ;
      ON CLICK {|| ShowBox( 0 ) }

   @ 20,  60 BUTTON "1 - Dark" SIZE 300, 32 ;
      ON CLICK {|| ShowBox( 1 ) }

   @ 20, 100 BUTTON "2 - Light" SIZE 300, 32 ;
      ON CLICK {|| ShowBox( 2 ) }

   @ 20, 140 BUTTON "3 - Custom (dark blue / white)" SIZE 300, 32 ;
      ON CLICK {|| ShowBox( 3 ) }

   @ 20, 180 BUTTON "3 - Custom (light yellow / black)" SIZE 300, 32 ;
      ON CLICK {|| ShowBox( 4 ) }

   ACTIVATE WINDOW oMain

RETURN NIL

/*
 * ShowBox( nOption )
 * Sets the theme, shows two message boxes and restores the previous mode.
 */
STATIC FUNCTION ShowBox( nOption )

   LOCAL nOld

   DO CASE
   CASE nOption == 0
      nOld := hwg_MsgBoxTheme( 0 )
   CASE nOption == 1
      nOld := hwg_MsgBoxTheme( 1 )
   CASE nOption == 2
      nOld := hwg_MsgBoxTheme( 2 )
   CASE nOption == 3
      // Colors are 0x00BBGGRR: background dark blue, text white
      nOld := hwg_MsgBoxTheme( 3, 0x402010, 0xFFFFFF )
   CASE nOption == 4
      // Background light yellow, text black
      nOld := hwg_MsgBoxTheme( 3, 0xC0FFFF, 0x000000 )
   ENDCASE

   hwg_MsgInfo( "Please enter a user name.", "Attention" )

   IF hwg_MsgYesNo( "Confirm the change?", "Question" )
      hwg_MsgInfo( "Confirmed.", "Result" )
   ENDIF

   // Restore the mode that was active before this demo call
   hwg_MsgBoxTheme( nOld )

RETURN NIL
