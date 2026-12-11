/*
 * $Id: hprogres.prg 3750 2025-05-09 20:33:12Z itamarlins $
 *
 * HWGUI - Harbour Win32 GUI library source code:
 * HProgressBar class
 *
 * Copyright 2004 Alexander S.Kresin <alex@kresin.ru>
 * www - http://www.kresin.ru
 */
/*
 * Copyright 2008 Luiz Rafal Culik Guimaraes <luiz at xharbour.com.br>
 * port for linux version
 *
 * Bugfix by DF7BE September 2020
 * Checked on Windows Cross Development Environment and
 * Ubuntu-Linux
 *
 * GTK4 port
 *
 * NOTE
 * ----
 * This class relies on the hwg_* abstraction layer:
 *
 *   - hwg_Createprogressbar  → GtkProgressBar        (control.c)
 *   - hwg_Updateprogressbar  → gtk_progress_bar_pulse
 *   - hwg_Setprogressbar     → gtk_progress_bar_set_fraction
 *   - hwg_Resetprogressbar   → set_fraction(0.0)
 *   - hwg_Setwindowtext      → gtk_window_set_title  (window.c)
 *   - hwg_EndDialog          → gtk_window_destroy    (hdialog.prg)
 *
 * The Ticket #52 guard (0 <= nPos <= 1) is still required — GTK4's
 * gtk_progress_bar_set_fraction() also asserts on out-of-range values.
 */

#include "hwgui.ch"
#include "hbclass.ch"

CLASS HProgressBar INHERIT HControl

   CLASS VAR winclass   INIT "ProgressBar"
   DATA  maxPos
   DATA  lNewBox
   DATA  nCount INIT 0
   DATA  nLimit
   DATA  nLastRefresh INIT 0

   METHOD New( oWndParent, nId, nLeft, nTop, nWidth, nHeight, maxPos, nRange, bInit, bSize, bPaint, ctooltip )
   METHOD NewBox( cTitle, nLeft, nTop, nWidth, nHeight, maxPos, nRange , bExit )
   METHOD Activate()
   METHOD Increment()
   METHOD End()
   METHOD Step()
   METHOD SET( cTitle, nPos )
   METHOD RESET()
   METHOD CLOSE()

ENDCLASS

METHOD New( oWndParent, nId, nLeft, nTop, nWidth, nHeight, maxPos, nRange, bInit, bSize, bPaint, ctooltip ) CLASS HProgressBar

   ::Super:New( oWndParent, nId, , nLeft, nTop, nWidth, nHeight, , bInit, bSize, bPaint, ctooltip )

   ::maxPos  := iif( maxPos == Nil, 20, maxPos )
   ::lNewBox := .F.
   ::nLimit := iif( nRange != Nil, Int( nRange/::maxPos ), 1 )

   ::Activate()

   RETURN Self

/* Removed: bInit, bSize, bPaint, ctooltip */
METHOD NewBox( cTitle, nLeft, nTop, nWidth, nHeight, maxPos, nRange, bExit ) CLASS HProgressBar

   LOCAL hOwner := hwg_GetActiveWindow()

   ::style   := WS_CHILD + WS_VISIBLE
   nWidth := iif( nWidth == Nil, 220, nWidth )
   nHeight := iif( nHeight == Nil, 60, nHeight )
   nLeft   := iif( nLeft == Nil, 0, nLeft )
   nTop    := iif( nTop == Nil, 0, nTop )
   nWidth  := iif( nWidth == Nil, 220, nWidth )
   nHeight := iif( nHeight == Nil, 60, nHeight )
   ::nLeft := 20
   ::nTop  := 25
   ::nWidth  := nWidth - 40
   ::nheight  := 20
   ::maxPos  := iif( maxPos == Nil, 20, maxPos )
   ::lNewBox := .T.
   ::nLimit := iif( nRange != Nil, Int( nRange/::maxPos ), 1 )

   INIT DIALOG ::oParent TITLE cTitle       ;
      AT nLeft, nTop SIZE nWidth, nHeight   ;
      STYLE WS_POPUP + WS_VISIBLE + WS_CAPTION + WS_SYSMENU + WS_SIZEBOX + iif( nTop == 0, DS_CENTER, nTop ) + DS_SYSMODAL

   IF bExit != Nil
      ::oParent:bDestroy := bExit
   ENDIF

   ::id := ::NewId()
   ::Activate()
   ::oParent:AddControl( Self )

   // Keep the owner blocked while this modeless dialog is pumped by Step().
   hwg_Set_Modal( ::oParent:handle, hOwner )
   ACTIVATE DIALOG ::oParent NOMODAL
   hwg_ProcessMessage()

   RETURN Self

METHOD Activate() CLASS HProgressBar

   IF !Empty( ::oParent:handle )
      ::handle := hwg_Createprogressbar( ::oParent:handle, ::maxPos, ;
         ::nLeft, ::nTop, ::nWidth, ::nHeight )
      ::Init()
   ENDIF

   RETURN Nil

METHOD Increment() CLASS HProgressBar

   LOCAL nNow

   IF !Empty( ::handle )
      IF !::lNewBox
         hwg_Updateprogressbar( ::handle )
      ELSE
         nNow := hb_MilliSeconds()
         IF Abs( nNow - ::nLastRefresh ) >= 50
            ::nLastRefresh := nNow
            hwg_Updateprogressbar( ::handle )
            hwg_ProcessMessage()
         ENDIF
      ENDIF
   ENDIF

   RETURN Nil

METHOD Step() CLASS HProgressBar

   ::nCount ++
   IF ::nCount == ::nLimit
      ::nCount := 0
      ::Increment()
   ENDIF

   RETURN Nil

METHOD SET( cTitle, nPos ) CLASS HProgressBar

   IF Empty( ::handle )
      RETURN Nil
   ENDIF

   IF cTitle != Nil
      hwg_Setwindowtext( ::oParent:handle, cTitle )
   ENDIF
   IF nPos != Nil
      IF ::nLimit * ::maxpos != 0
         nPos := nPos / (::nLimit*::maxpos)
      ENDIF
      /*
       DF7BE: Ticket #52: avoid message:
       Gtk-CRITICAL ... IA__gtk_progress_set_percentage:
       assertion 'percentage >= 0 && percentage <= 1.0' failed
       if progbar reached end.
      */
      IF ( nPos >= 0  ) .AND. (nPos <= 1 )
       hwg_Setprogressbar( ::handle, nPos )
      END
   ENDIF

   RETURN Nil

METHOD RESET() CLASS HProgressBar

   IF !Empty( ::handle )
      ::nCount := 0
      ::nLastRefresh := 0
      hwg_Resetprogressbar( ::handle )
   ENDIF

   RETURN NIL

METHOD CLOSE() CLASS HProgressBar

   IF !Empty( ::handle )
      IF ::lNewBox
         hwg_EndDialog( ::oParent:handle )
      ELSE
         ::oParent:DelControl( Self )
         ::handle := Nil
      ENDIF
   ENDIF

   RETURN Nil

METHOD End() CLASS HProgressBar

   IF !Empty( ::handle )
      ::Super:End()
      ::handle := Nil
   ENDIF

   RETURN Nil

   * =================== EOF of hprogres.prg ===========================
