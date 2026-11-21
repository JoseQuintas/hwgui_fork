/*
 * $Id$
 *
 * HWGUI - Harbour Win32 GUI library source code:
 * C level messages functions
 *
 * Copyright 2001 Alexander S.Kresin <alex@kresin.ru>
 * www - http://www.kresin.ru
 */

#include "hwingui.h"
#include <commctrl.h>
#include <richedit.h>

/* Defined in control.c.  Returns TRUE when the next MessageBox must be
 * themed (dark mode, or a custom colour scheme chosen by the programmer
 * through hwg_MsgBoxTheme()). */
extern BOOL hwg_msgbox_needs_theme( void );

/* Defined in control.c. */
extern void hwg_apply_window_theme( HWND hWnd );

/*=============================================================================
 * CBT hook - apply the theme to MessageBox
 *
 * MessageBox() creates an internal dialog of class "#32770" and does not
 * return its HWND before showing it. The WH_CBT hook on HCBT_ACTIVATE
 * intercepts the exact moment the dialog is about to be activated; there
 * we apply the theme and remove the hook (it serves only one MessageBox).
 *
 * The theme itself is applied by hwg_apply_window_theme() (defined in
 * control.c), which decides the colours from the mode selected with
 * hwg_MsgBoxTheme(): auto (follow the application), dark, light or custom.
 *===========================================================================*/
static HHOOK s_hMsgBoxHook = NULL;

static LRESULT CALLBACK hwg_msgbox_cbt_proc( int nCode, WPARAM wParam,
                                             LPARAM lParam )
{
      HHOOK hHook = s_hMsgBoxHook;   /* keep a copy: it is cleared below */

      if( nCode == HCBT_ACTIVATE )
      {
            HWND  hWnd = ( HWND ) wParam;
            TCHAR szClass[ 16 ];

            if( GetClassName( hWnd, szClass, HB_SIZEOFARRAY( szClass ) ) &&
                  lstrcmpi( szClass, TEXT( "#32770" ) ) == 0 )
                  hwg_apply_window_theme( hWnd );

            if( s_hMsgBoxHook )
            {
                  UnhookWindowsHookEx( s_hMsgBoxHook );
                  s_hMsgBoxHook = NULL;
            }
      }

      return CallNextHookEx( hHook, nCode, wParam, lParam );
}

/*=============================================================================
 * s_msgbox_raw - MessageBox with theme (raw parameters)
 *
 * Used by s_msgbox() and by HWG_MSGTEMP(), which already have the strings.
 *===========================================================================*/
static int s_msgbox_raw( LPCTSTR msg, LPCTSTR title, UINT uType )
{
      int iResult;

      /* hwg_msgbox_needs_theme() is cheap (cached dark-mode read plus a
       * few static variables).  In light mode the native MessageBox is
       * used untouched. */
      if( hwg_msgbox_needs_theme() && s_hMsgBoxHook == NULL )
      {
            s_hMsgBoxHook = SetWindowsHookEx(
                  WH_CBT,
                  ( HOOKPROC ) hwg_msgbox_cbt_proc,
                                             NULL,
                                             GetCurrentThreadId() );
      }

      iResult = MessageBox( GetActiveWindow(  ), msg, title, uType );

      /* Safety net: if the hook was not triggered (MessageBox cancelled
       * before HCBT_ACTIVATE), remove it so it does not leak. */
      if( s_hMsgBoxHook )
      {
            UnhookWindowsHookEx( s_hMsgBoxHook );
            s_hMsgBoxHook = NULL;
      }

      return iResult;
}

/*=============================================================================
 * s_msgbox - extracts msg/title from Harbour params (1 and 2) and delegates
 *===========================================================================*/
static int s_msgbox( UINT uType )
{
      void   *hText, *hTitle;
      int     iResult;
      LPCTSTR msg   = HB_PARSTR( 1, &hText, NULL );
      LPCTSTR title = HB_PARSTRDEF( 2, &hTitle, NULL );

      iResult = s_msgbox_raw( msg, title, uType );

      hb_strfree( hText );
      hb_strfree( hTitle );

      return iResult;
}

/*=============================================================================
 * PRG functions - unchanged from the original
 *===========================================================================*/

HB_FUNC( HWG_MSGINFO )
{
      s_msgbox( MB_OK | MB_ICONINFORMATION );
}

HB_FUNC( HWG_MSGSTOP )
{
      s_msgbox( MB_OK | MB_ICONSTOP );
}

HB_FUNC( HWG_MSGOKCANCEL )
{
      hb_retni( s_msgbox( MB_OKCANCEL | MB_ICONQUESTION ) );
}

HB_FUNC( HWG_MSGYESNO )
{
      hb_retl( s_msgbox( MB_YESNO | MB_ICONQUESTION ) == IDYES );
}

HB_FUNC( HWG_MSGNOYES )
{
      hb_retl( s_msgbox( MB_YESNO | MB_ICONQUESTION | MB_DEFBUTTON2 ) == IDYES );
}

HB_FUNC( HWG_MSGYESNOCANCEL )
{
      int iResult = s_msgbox( MB_YESNOCANCEL | MB_ICONQUESTION );
      hb_retni( (iResult==6)? 1 : ( (iResult==7)? 2 : 0 ) );
}

HB_FUNC( HWG_MSGEXCLAMATION )
{
      s_msgbox( MB_ICONEXCLAMATION | MB_OK | MB_SYSTEMMODAL );
}

HB_FUNC( HWG_MSGRETRYCANCEL )
{
      hb_retni( s_msgbox( MB_RETRYCANCEL | MB_ICONQUESTION ) );
}

HB_FUNC( HWG_MSGBEEP )
{
      MessageBeep( ( hb_pcount(  ) ==
      0 ) ? ( LONG ) 0xFFFFFFFF : hb_parnl( 1 ) );
}

/*
 * HWG_MSGTEMP - debugging. Goes through s_msgbox_raw(), so it also
 * inherits the theme (cheap and consistent).
 */
HB_FUNC( HWG_MSGTEMP )
{
      char cres[60];
      LPCTSTR msg;

      #if __HARBOUR__ - 0 >= 0x010100
      hb_snprintf( cres, sizeof( cres ),
                   "WS_OVERLAPPEDWINDOW: %lx NM_FIRST: %d ",
                   ( LONG ) WS_OVERLAPPEDWINDOW, NM_FIRST );
      #else
      sprintf( cres, "WS_OVERLAPPEDWINDOW: %lx NM_FIRST: %d ",
               ( LONG ) WS_OVERLAPPEDWINDOW, NM_FIRST );
      #endif
      {
            #ifdef UNICODE
            TCHAR wcres[60];
            MultiByteToWideChar( CP_ACP, 0, cres, -1, wcres,
                                 HB_SIZEOFARRAY( wcres ) );
            msg = wcres;
            #else
            msg = cres;
            #endif
            hb_retni( s_msgbox_raw( msg,
                                    TEXT( "DialogBaseUnits" ),
                                    MB_OKCANCEL | MB_ICONQUESTION ) );
      }
}

/* ===================== EOF of message.c ==================== */

