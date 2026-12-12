/*
 * $Id$
 *
 * HWGUI - Harbour Win32 GUI library source code:
 * C level menu functions
 *
 * Copyright 2001 Alexander S.Kresin <alex@kresin.ru>
 * www - http://www.kresin.ru
 */

#define OEMRESOURCE
#include "hwingui.h"
#include <commctrl.h>

/* REMOVED: Obsolete Digital Mars C support
 * #ifdef __DMC__
 * #define MIIM_BITMAP     0x00000080
 * #endif
 */

#include "hbapiitm.h"
#include "hbvm.h"
#include "hbstack.h"

#define  FLAG_DISABLED   1

/* Dark-mode helpers defined in control.c (see control.c for details) */
extern BOOL hwg_should_apps_use_dark_mode( void );
extern HBRUSH hwg_get_dark_brush( int nKind );

/* >>> MENU-FONT-BITMAP >>> ---------------------------------------------------
 * Owner-draw menu items with customizable font, size and bitmap.
 *
 * Win32 does not allow changing the font of a standard menu item. The only
 * way to control font/size is to convert the item to MFT_OWNERDRAW and draw
 * it in WM_MEASUREITEM/WM_DRAWITEM. Bitmaps can still go through the native
 * MIIM_BITMAP path, but here they are also supported in owner-draw mode so
 * that font + icon can be combined in the same item.
 *
 * Flow:
 *   1. PRG calls HWG_SETMENUFONT( cFace, nSize, nWeight, lItalic ) once to
 *      set the default font used by all owner-draw items that do not carry
 *      their own font.
 *   2. When the MENUITEM command includes FONT and/or BITMAP, HWG__ADDMENUITEM
 *      receives those extra parameters and calls hwg_SetMenuItemStyle() to
 *      mark the newly inserted item as MFT_OWNERDRAW and store its metadata.
 *   3. window.c intercepts WM_MEASUREITEM/WM_DRAWITEM in s_MainWndProc,
 *      s_FrameWndProc and s_MDIChildWndProc and calls
 *      hwg_OnMenuMeasureItem() / hwg_OnMenuDrawItem().
 *   4. HWG_EXITPROC calls hwg_ClearMenuFonts() / hwg_ClearMenuOD().
 * -------------------------------------------------------------------------- */

#define HWG_MENU_MAX_ITEMS  512

typedef struct _HWG_MENU_ITEM_OD
{
      UINT    nId;
      TCHAR  *pszText;
      BOOL    bDisabled;
      BOOL    bChecked;
      BOOL    bSubMenu;   /* item opens a submenu (cascade arrow needed) */
      BOOL    bUsed;      /* slot in use */
      HMENU   hMenu;      /* menu that owns the item (IDs can repeat across menus) */
      int     nHeight;
      HBITMAP hBmp;
      HFONT   hFont;   /* per-item font; NULL means "use global" */
} HWG_MENU_ITEM_OD;

static HWG_MENU_ITEM_OD s_aMenuOD[HWG_MENU_MAX_ITEMS];
static int              s_iMenuODCount = 0;

/* Global font parameters */
static TCHAR s_szMenuFontFace[LF_FACESIZE] = TEXT( "Segoe UI" );
static int   s_iMenuFontSize   = 9;    /* points */
static int   s_iMenuFontWeight = FW_NORMAL;
static BOOL  s_bMenuFontItalic = FALSE;

/* HFONT cache per HWND */
#define HWG_MENU_MAX_FONTS 64
typedef struct { HWND hWnd; HFONT hFont; } HWG_MENU_FONT_ENTRY;
static HWG_MENU_FONT_ENTRY s_aMenuFonts[HWG_MENU_MAX_FONTS];
static int s_iMenuFontCount = 0;

static void s_FreeMenuODSlot( HWG_MENU_ITEM_OD *p )
{
      if( p->pszText )
            hb_xfree( p->pszText );
      if( p->hFont )
            DeleteObject( p->hFont );
      memset( p, 0, sizeof( *p ) );
}

/* Exact lookup: the same command ID may exist in several menus
 * (main menu, context menus...), so the owner HMENU is part of the key. */
static HWG_MENU_ITEM_OD *s_FindMenuOD( HMENU hMenu, UINT nId )
{
      int i;
      for( i = 0; i < s_iMenuODCount; i++ )
            if( s_aMenuOD[i].bUsed && s_aMenuOD[i].hMenu == hMenu && s_aMenuOD[i].nId == nId )
                  return &s_aMenuOD[i];
      return NULL;
}

/* Lookup used by WM_MEASUREITEM / WM_DRAWITEM: the slot index + 1 is stored
 * in the menu item's dwItemData, so there is no ambiguity between menus. */
static HWG_MENU_ITEM_OD *s_MenuODFromData( ULONG_PTR nData )
{
      if( nData >= 1 && nData <= ( ULONG_PTR ) s_iMenuODCount && s_aMenuOD[nData - 1].bUsed )
            return &s_aMenuOD[nData - 1];
      return NULL;
}

static HWG_MENU_ITEM_OD *s_AllocMenuOD( HMENU hMenu, UINT nId )
{
      int i, j, nPass;

      for( nPass = 0; nPass < 2; nPass++ )
      {
            i = -1;
            for( j = 0; j < s_iMenuODCount; j++ )
            {
                  if( !s_aMenuOD[j].bUsed )
                  {
                        i = j;
                        break;
                  }
            }

            if( i < 0 && s_iMenuODCount < HWG_MENU_MAX_ITEMS )
                  i = s_iMenuODCount++;

            if( i >= 0 )
            {
                  memset( &s_aMenuOD[i], 0, sizeof( s_aMenuOD[i] ) );
                  s_aMenuOD[i].bUsed = TRUE;
                  s_aMenuOD[i].hMenu = hMenu;
                  s_aMenuOD[i].nId   = nId;
                  return &s_aMenuOD[i];
            }

            /* Table full: drop entries of menus that no longer exist */
            for( i = 0; i < s_iMenuODCount; i++ )
                  if( s_aMenuOD[i].bUsed && !IsMenu( s_aMenuOD[i].hMenu ) )
                        s_FreeMenuODSlot( &s_aMenuOD[i] );
      }
      return NULL;
}

/* Releases the entries of hMenu and of all its submenus (before DestroyMenu) */
static void s_ReleaseMenuOD( HMENU hMenu )
{
      int i, nCount = GetMenuItemCount( hMenu );
      MENUITEMINFO mii;

      for( i = 0; i < nCount; i++ )
      {
            memset( &mii, 0, sizeof( mii ) );
            mii.cbSize = sizeof( mii );
            mii.fMask  = MIIM_ID | MIIM_SUBMENU;
            if( GetMenuItemInfo( hMenu, i, TRUE, &mii ) )
            {
                  HWG_MENU_ITEM_OD *p = s_FindMenuOD( hMenu, mii.wID );
                  if( p )
                        s_FreeMenuODSlot( p );
                  if( mii.hSubMenu )
                        s_ReleaseMenuOD( mii.hSubMenu );
            }
      }
}

/* Reads the item caption into pOd->pszText (replacing any previous text) */
static void s_ReadMenuText( HMENU hMenu, UINT uItem, BOOL bByPos, HWG_MENU_ITEM_OD *pOd )
{
      MENUITEMINFO mt;
      LPTSTR buf;

      memset( &mt, 0, sizeof( mt ) );
      mt.cbSize = sizeof( mt );
      mt.fMask  = MIIM_STRING;
      if( GetMenuItemInfo( hMenu, uItem, bByPos, &mt ) )
      {
            buf = ( LPTSTR ) hb_xgrab( ( mt.cch + 1 ) * sizeof( TCHAR ) );
            buf[0] = 0;
            mt.dwTypeData = buf;
            mt.cch = mt.cch + 1;
            if( GetMenuItemInfo( hMenu, uItem, bByPos, &mt ) )
            {
                  HB_SIZE nLen = lstrlen( buf );
                  if( pOd->pszText )
                        hb_xfree( pOd->pszText );
                  pOd->pszText = ( TCHAR * ) hb_xgrab( ( nLen + 1 ) * sizeof( TCHAR ) );
                  CopyMemory( pOd->pszText, buf, nLen * sizeof( TCHAR ) );
                  pOd->pszText[nLen] = 0;
            }
            hb_xfree( buf );
      }
}

/* Creates (or reuses) an HFONT for hWnd. Cached so it is not leaked on
 * every repaint. hwg_ClearMenuFonts() releases them at shutdown. */
HFONT hwg_GetMenuFont( HWND hWnd )
{
      int i;
      HDC hDC;
      int nPixels;

      for( i = 0; i < s_iMenuFontCount; i++ )
            if( s_aMenuFonts[i].hWnd == hWnd )
                  return s_aMenuFonts[i].hFont;

      hDC = GetDC( hWnd );
      nPixels = -MulDiv( s_iMenuFontSize, GetDeviceCaps( hDC, LOGPIXELSY ), 72 );
      ReleaseDC( hWnd, hDC );

      {
            HFONT hFont = CreateFont(
                  nPixels, 0, 0, 0,
                  s_iMenuFontWeight,
                  s_bMenuFontItalic ? TRUE : FALSE,
                  FALSE, FALSE,
                  ANSI_CHARSET,             /* fixes accented characters (c-cedilla, a-tilde) */
                                     OUT_DEFAULT_PRECIS,
                                     CLIP_DEFAULT_PRECIS,
                                     CLEARTYPE_QUALITY,
                                     DEFAULT_PITCH | FF_DONTCARE,
                                     s_szMenuFontFace );

            if( hFont && s_iMenuFontCount < HWG_MENU_MAX_FONTS )
            {
                  s_aMenuFonts[s_iMenuFontCount].hWnd  = hWnd;
                  s_aMenuFonts[s_iMenuFontCount].hFont = hFont;
                  s_iMenuFontCount++;
            }
            return hFont;
      }
}

void hwg_ClearMenuFonts( void )
{
      int i;
      for( i = 0; i < s_iMenuFontCount; i++ )
            if( s_aMenuFonts[i].hFont )
                  DeleteObject( s_aMenuFonts[i].hFont );
      s_iMenuFontCount = 0;
}

void hwg_ClearMenuOD( void )
{
      int i;
      for( i = 0; i < s_iMenuODCount; i++ )
      {
            if( s_aMenuOD[i].pszText )
                  hb_xfree( s_aMenuOD[i].pszText );
            if( s_aMenuOD[i].hFont )
                  DeleteObject( s_aMenuOD[i].hFont );
      }
      s_iMenuODCount = 0;
}

/* Internal helper: marks item nId as owner-draw, stores font/bitmap info.
 * Called from HWG__ADDMENUITEM and from the HWG__SETMENUITEMSTYLE HB_FUNC.
 * The table slot index is stored in the item's dwItemData. */
static BOOL hwg_SetMenuItemStyle( HMENU hMenu, UINT nId,
                                  LPCTSTR lpFace, int nSize, int nWeight,
                                  BOOL lItalic, HBITMAP hBmp )
{
      HWG_MENU_ITEM_OD *pOd;
      MENUITEMINFO mii;
      BOOL bAlready;

      memset( &mii, 0, sizeof( mii ) );
      mii.cbSize = sizeof( mii );
      mii.fMask  = MIIM_FTYPE;
      if( !GetMenuItemInfo( hMenu, nId, FALSE, &mii ) )
            return FALSE;
      bAlready = ( mii.fType & MFT_OWNERDRAW ) ? TRUE : FALSE;

      pOd = s_FindMenuOD( hMenu, nId );

      /* A freshly inserted (not yet owner-draw) item must never inherit the
       * data of an old entry with the same handle/ID: start from scratch. */
      if( pOd && !bAlready )
      {
            s_FreeMenuODSlot( pOd );
            pOd = NULL;
      }
      if( !pOd )
      {
            pOd = s_AllocMenuOD( hMenu, nId );
            if( !pOd )
                  return FALSE;
      }

      /* Copy the current caption (before converting the item) */
      if( !bAlready || !pOd->pszText )
            s_ReadMenuText( hMenu, nId, FALSE, pOd );

      memset( &mii, 0, sizeof( mii ) );
      mii.cbSize     = sizeof( mii );
      mii.fMask      = MIIM_FTYPE | MIIM_DATA;
      mii.fType      = MFT_OWNERDRAW;
      mii.dwItemData = ( ULONG_PTR ) ( pOd - s_aMenuOD ) + 1;
      if( !SetMenuItemInfo( hMenu, nId, FALSE, &mii ) )
      {
            s_FreeMenuODSlot( pOd );
            return FALSE;
      }

      /* Per-item font, when explicitly given */
      if( lpFace && nSize > 0 )
      {
            HDC hDC;
            int nPixels;
            if( pOd->hFont )
                  DeleteObject( pOd->hFont );
            hDC = GetDC( NULL );
            nPixels = -MulDiv( nSize, GetDeviceCaps( hDC, LOGPIXELSY ), 72 );
            ReleaseDC( NULL, hDC );
            pOd->hFont = CreateFont( nPixels, 0, 0, 0,
                                     nWeight > 0 ? nWeight : FW_NORMAL,
                                     lItalic ? TRUE : FALSE,
                                     FALSE, FALSE, DEFAULT_CHARSET,
                                     OUT_DEFAULT_PRECIS, CLIP_DEFAULT_PRECIS,
                                     CLEARTYPE_QUALITY,
                                     DEFAULT_PITCH | FF_DONTCARE, lpFace );
      }

      if( hBmp )
            pOd->hBmp = hBmp;

      return TRUE;
}

/* Helper to recursively apply owner-draw to all items in a menu */
static void hwg_ApplyOwnerDrawToMenu( HMENU hMenu )
{
      int i, nCount = GetMenuItemCount( hMenu );
      MENUITEMINFO mii;

      for( i = 0; i < nCount; i++ )
      {
            memset( &mii, 0, sizeof( MENUITEMINFO ) );
            mii.cbSize = sizeof( MENUITEMINFO );
            mii.fMask  = MIIM_FTYPE | MIIM_SUBMENU | MIIM_ID;

            if( GetMenuItemInfo( hMenu, i, TRUE, &mii ) )
            {
                  HMENU hSub = mii.hSubMenu;

                  /* Skip separators */
                  if( !( mii.fType & MFT_SEPARATOR ) )
                  {
                        HWG_MENU_ITEM_OD *pOd = s_FindMenuOD( hMenu, mii.wID );

                        if( !pOd )
                        {
                              pOd = s_AllocMenuOD( hMenu, mii.wID );
                              if( pOd && !( mii.fType & MFT_OWNERDRAW ) )
                                    s_ReadMenuText( hMenu, i, TRUE, pOd );
                        }

                        if( pOd )
                        {
                              MENUITEMINFO mi2;

                              if( hSub )
                                    pOd->bSubMenu = TRUE;

                              /* Convert to owner-draw and link the slot */
                              memset( &mi2, 0, sizeof( mi2 ) );
                              mi2.cbSize     = sizeof( mi2 );
                              mi2.fMask      = MIIM_FTYPE | MIIM_DATA;
                              mi2.fType      = mii.fType | MFT_OWNERDRAW;
                              mi2.dwItemData = ( ULONG_PTR ) ( pOd - s_aMenuOD ) + 1;
                              SetMenuItemInfo( hMenu, i, TRUE, &mi2 );
                        }
                  }

                  /* Recurse into submenus */
                  if( hSub )
                        hwg_ApplyOwnerDrawToMenu( hSub );
            }
      }
}

HB_FUNC( HWG_SETMENUFONT_C )
{
      void *hFace;
      LPCTSTR lpFace = HB_PARSTR( 1, &hFace, NULL );

      /* Update the global font face if provided */
      if( lpFace )
            lstrcpyn( s_szMenuFontFace, lpFace, LF_FACESIZE );

      /* Update the global font size if provided */
      if( !HB_ISNIL( 2 ) )
            s_iMenuFontSize = hb_parni( 2 );

      /* Update the global font weight if provided */
      if( !HB_ISNIL( 3 ) )
            s_iMenuFontWeight = hb_parni( 3 );

      /* Update the italic flag if provided */
      if( !HB_ISNIL( 4 ) && HB_ISLOG( 4 ) )
            s_bMenuFontItalic = hb_parl( 4 );

      hb_strfree( hFace );

      /* Clear the font cache to force recreation with the new parameters */
      hwg_ClearMenuFonts();

      /* Force all existing menus to use owner-draw with the new font */
      if( aWindows[0] )
      {
            HMENU hMainMenu = GetMenu( aWindows[0] );
            if( hMainMenu )
                  hwg_ApplyOwnerDrawToMenu( hMainMenu );
      }
}

/* HWG__SETMENUITEMSTYLE( hMenu, nId, cFont, nSize, nWeight, lItalic, hBmp )
 * Public Harbour wrapper around hwg_SetMenuItemStyle(). */
HB_FUNC( HWG__SETMENUITEMSTYLE )
{
      void *hFace;
      LPCTSTR lpFace = HB_PARSTR( 3, &hFace, NULL );
      BOOL ok = hwg_SetMenuItemStyle(
            ( HMENU ) HB_PARHANDLE( 1 ), ( UINT ) hb_parni( 2 ),
                                     lpFace,
                                     ( hb_pcount() > 3 && !HB_ISNIL( 4 ) ) ? hb_parni( 4 ) : 0,
                                     ( hb_pcount() > 4 && !HB_ISNIL( 5 ) ) ? hb_parni( 5 ) : 0,
                                     ( hb_pcount() > 5 && HB_ISLOG( 6 ) ) ? hb_parl( 6 ) : FALSE,
                                     ( hb_pcount() > 6 && !HB_ISNIL( 7 ) )
                                     ? ( HBITMAP ) HB_PARHANDLE( 7 ) : NULL );
      hb_strfree( hFace );
      hb_retl( ok );
}

/* WM_MEASUREITEM handler. Returns TRUE when the message was handled. */
BOOL hwg_OnMenuMeasureItem( HWND hWnd, WPARAM wParam, LPARAM lParam )
{
      MEASUREITEMSTRUCT *mis = ( MEASUREITEMSTRUCT * ) lParam;
      HWG_MENU_ITEM_OD  *pOd;
      HDC    hDC;
      HFONT  hFont, hOld;
      SIZE   sz;
      int    nTextLen;
      int    nLeftWidth;

      HB_SYMBOL_UNUSED( wParam );

      if( !mis || mis->CtlType != ODT_MENU )
            return FALSE;

      pOd = s_MenuODFromData( ( ULONG_PTR ) mis->itemData );
      if( !pOd )
            return FALSE;

      hDC   = GetDC( hWnd );
      hFont = pOd->hFont ? pOd->hFont : hwg_GetMenuFont( hWnd );
      hOld  = ( HFONT ) SelectObject( hDC, hFont );

      nTextLen = pOd->pszText ? lstrlen( pOd->pszText ) : 0;
      if( nTextLen > 0 )
            GetTextExtentPoint32( hDC, pOd->pszText, nTextLen, &sz );
      else
      {
            sz.cx = 0;
            sz.cy = 16;
      }

      SelectObject( hDC, hOld );
      ReleaseDC( hWnd, hDC );

      nLeftWidth = 28;
      if( pOd->hBmp )
      {
            BITMAP bm;
            if( GetObject( pOd->hBmp, sizeof( bm ), &bm ) )
                  nLeftWidth = bm.bmWidth + 12;
      }

      mis->itemWidth  = ( UINT ) ( sz.cx + nLeftWidth + 16 );
      mis->itemHeight = ( UINT ) ( pOd->nHeight > 0
      ? pOd->nHeight
      : ( sz.cy + 10 ) );
      return TRUE;
}

/* WM_DRAWITEM handler. Returns TRUE when the message was handled. */
BOOL hwg_OnMenuDrawItem( HWND hWnd, WPARAM wParam, LPARAM lParam )
{
      DRAWITEMSTRUCT   *dis = ( DRAWITEMSTRUCT * ) lParam;
      HWG_MENU_ITEM_OD *pOd;
      HFONT  hFont, hOld;
      COLORREF clrText, clrBk;
      HBRUSH hBr;
      RECT   rc;
      int    nLeftWidth;
      BOOL   lDisabled;
      BOOL   lDark;
      HMENU  hOwnerMenu;

      HB_SYMBOL_UNUSED( wParam );

      if( !dis || dis->CtlType != ODT_MENU )
            return FALSE;

      pOd = s_MenuODFromData( ( ULONG_PTR ) dis->itemData );
      if( !pOd )
            return FALSE;

      /* FIXED: for ODT_MENU the HMENU that owns the item is in
       * dis->hwndItem. wParam is NOT the HMENU in WM_DRAWITEM. */
      hOwnerMenu = ( HMENU ) dis->hwndItem;

      rc = dis->rcItem;
      lDisabled = ( dis->itemState & ODS_DISABLED ) ? TRUE : FALSE;

      /* Detect system dark mode via HWGUI's helper */
      lDark = hwg_should_apps_use_dark_mode();

      /* Colors: respect Dark Mode */
      if( lDark )
      {
            /* Dark mode palette (matching Windows 10/11 shell menus) */
            clrBk   = RGB( 32, 32, 32 );       /* menu background   */
            clrText = RGB( 235, 235, 235 );    /* menu text         */
            if( lDisabled )
                  clrText = RGB( 130, 130, 130 );

            if( dis->itemState & ODS_SELECTED && !lDisabled )
            {
                  clrBk   = RGB( 0, 120, 215 ); /* highlight (blue) */
                  clrText = RGB( 255, 255, 255 );
            }
      }
      else
      {
            /* Light mode palette (uses system colors) */
            clrBk   = GetSysColor( COLOR_MENU );
            clrText = lDisabled
            ? GetSysColor( COLOR_GRAYTEXT )
            : GetSysColor( COLOR_MENUTEXT );
            if( dis->itemState & ODS_SELECTED && !lDisabled )
            {
                  clrBk   = GetSysColor( COLOR_HIGHLIGHT );
                  clrText = GetSysColor( COLOR_HIGHLIGHTTEXT );
            }
      }

      hBr = CreateSolidBrush( clrBk );
      FillRect( dis->hDC, &rc, hBr );

      hFont = pOd->hFont ? pOd->hFont : hwg_GetMenuFont( hWnd );
      hOld  = ( HFONT ) SelectObject( dis->hDC, hFont );
      SetBkMode( dis->hDC, TRANSPARENT );
      SetTextColor( dis->hDC, clrText );

      nLeftWidth = 28;

      /* --- Bitmap (icon) --- */
      if( pOd->hBmp )
      {
            BITMAP bm;
            if( GetObject( pOd->hBmp, sizeof( bm ), &bm ) )
            {
                  int x = rc.left + 6;
                  int y = rc.top + ( ( rc.bottom - rc.top ) - bm.bmHeight ) / 2;

                  RECT rcImg = { x, y, x + bm.bmWidth, y + bm.bmHeight };
                  FillRect( dis->hDC, &rcImg, hBr );

                  if( lDisabled )
                  {
                        DrawState( dis->hDC, NULL, NULL, ( LPARAM ) pOd->hBmp, 0,
                                   x, y, bm.bmWidth, bm.bmHeight,
                                   DST_BITMAP | DSS_DISABLED );
                  }
                  else
                  {
                        HDC hMem = CreateCompatibleDC( dis->hDC );
                        HBITMAP hOldBmp = ( HBITMAP ) SelectObject( hMem, pOd->hBmp );
                        BLENDFUNCTION bf;
                        bf.BlendOp = AC_SRC_OVER;
                        bf.BlendFlags = 0;
                        bf.SourceConstantAlpha = 255;
                        bf.AlphaFormat = AC_SRC_ALPHA;

                        AlphaBlend( dis->hDC, x, y, bm.bmWidth, bm.bmHeight,
                                    hMem, 0, 0, bm.bmWidth, bm.bmHeight, bf );

                        SelectObject( hMem, hOldBmp );
                        DeleteDC( hMem );
                  }
                  nLeftWidth = bm.bmWidth + 12;
            }
      }
      else
      {
            /* --- Checkmark (for MENUITEMCHECK) --- */
            UINT uState = GetMenuState( hOwnerMenu, dis->itemID, MF_BYCOMMAND );
            BOOL lIsChecked = pOd->bChecked || ( ( uState != (UINT)-1 ) && ( uState & MF_CHECKED ) );

            if( lIsChecked )
            {
                  RECT rcCheck;
                  int nCheckSize = GetSystemMetrics( SM_CXMENUCHECK );
                  rcCheck.left   = rc.left + 4;
                  rcCheck.top    = rc.top + ( ( rc.bottom - rc.top ) - nCheckSize ) / 2;
                  rcCheck.right  = rcCheck.left + nCheckSize;
                  rcCheck.bottom = rcCheck.top + nCheckSize;

                  if( lDark )
                  {
                        /* Dark Mode: draw a white checkmark manually */
                        HPEN hPen = CreatePen( PS_SOLID, 2, RGB( 235, 235, 235 ) );
                        HPEN hOldPen = ( HPEN ) SelectObject( dis->hDC, hPen );
                        MoveToEx( dis->hDC, rcCheck.left + 2, rcCheck.top + nCheckSize/2, NULL );
                        LineTo( dis->hDC, rcCheck.left + nCheckSize/2, rcCheck.bottom - 2 );
                        LineTo( dis->hDC, rcCheck.right - 2, rcCheck.top + 2 );
                        SelectObject( dis->hDC, hOldPen );
                        DeleteObject( hPen );
                  }
                  else
                  {
                        DrawFrameControl( dis->hDC, &rcCheck, DFC_MENU,
                                          DFCS_MENUCHECK | ( lDisabled ? DFCS_INACTIVE : 0 ) );
                  }
            }
      }

      /* --- Text --- */
      if( pOd->pszText )
      {
            RECT rcText = rc;
            rcText.left  += nLeftWidth;
            rcText.right -= 20;  /* leave room for the submenu arrow */
            DrawText( dis->hDC, pOd->pszText, -1, &rcText,
                      DT_SINGLELINE | DT_VCENTER | DT_LEFT );
      }

      /* --- Submenu arrow ---
       * Windows draws its own cascade arrow AFTER WM_DRAWITEM for owner-draw
       * popup items, using COLOR_MENUTEXT (black). In dark mode that arrow is
       * almost invisible on the dark background. So we draw our own arrow with
       * the current text color and then exclude the arrow area from the clip
       * region, which prevents the system from painting over it.
       * The menu bar (top-level items) has no arrow, so it is skipped. */
      if( pOd->bSubMenu && hOwnerMenu != GetMenu( hWnd ) )
      {
            int cx = rc.right - 11;
            int cy = rc.top + ( rc.bottom - rc.top ) / 2;
            POINT pt[3];
            HBRUSH hArrowBr = CreateSolidBrush( clrText );
            HPEN   hArrowPen = CreatePen( PS_SOLID, 1, clrText );
            HBRUSH hOldBr = ( HBRUSH ) SelectObject( dis->hDC, hArrowBr );
            HPEN   hOldPen = ( HPEN ) SelectObject( dis->hDC, hArrowPen );

            pt[0].x = cx - 2;  pt[0].y = cy - 4;
            pt[1].x = cx - 2;  pt[1].y = cy + 4;
            pt[2].x = cx + 2;  pt[2].y = cy;
            Polygon( dis->hDC, pt, 3 );

            SelectObject( dis->hDC, hOldPen );
            SelectObject( dis->hDC, hOldBr );
            DeleteObject( hArrowPen );
            DeleteObject( hArrowBr );

            /* Block the system arrow (drawn after we return) */
            ExcludeClipRect( dis->hDC, rc.right - 24, rc.top, rc.right, rc.bottom );
      }

      SelectObject( dis->hDC, hOld );
      DeleteObject( hBr );

      return TRUE;
}

/* <<< MENU-FONT-BITMAP <<< --------------------------------------------------- */

/*=============================================================================
 * HWG__CREATEMENU()
 * Creates a new menu
 *===========================================================================*/
HB_FUNC( HWG__CREATEMENU )
{
      HMENU hMenu = CreateMenu();
      HB_RETHANDLE( hMenu );
}

/*=============================================================================
 * HWG__CREATEPOPUPMENU()
 * Creates a popup menu
 *===========================================================================*/
HB_FUNC( HWG__CREATEPOPUPMENU )
{
      HMENU hMenu = CreatePopupMenu();
      HB_RETHANDLE( hMenu );
}

/*=============================================================================
 * HWG__ADDMENUITEM()
 * Adds an item to a menu.
 *
 * Extra parameters (since MENU-FONT-BITMAP support):
 *   8  cFont      - font face name (Nil = use global font)
 *   9  nFontSize  - size in points (0/Nil = use global font)
 *   10 nFontWeight - FW_NORMAL / FW_BOLD ... (0 = default)
 *   11 lItalic    - .T. for italic
 *   12 hBmp       - HBITMAP handle or Nil
 *===========================================================================*/
HB_FUNC( HWG__ADDMENUITEM )
{
      UINT uFlags = MF_BYPOSITION;
      void *hNewItem;
      LPCTSTR lpNewItem;
      int nPos;
      MENUITEMINFO mii;

      if( !HB_ISNIL( 6 ) && ( hb_parni( 6 ) & FLAG_DISABLED ) )
            uFlags |= MFS_DISABLED;

      if( !HB_ISNIL( 6 ) && ( hb_parni( 6 ) & 2 ) )  /* 2 is FLAG_CHECK */
            uFlags |= MFS_CHECKED;

      lpNewItem = HB_PARSTR( 2, &hNewItem, NULL );
      if( lpNewItem )
      {
            BOOL lString = 0;
            LPCTSTR ptr = lpNewItem;
            while( *ptr )
            {
                  if( *ptr != ' ' && *ptr != '-' )
                  {
                        lString = 1;
                        break;
                  }
                  ptr++;
            }
            uFlags |= ( lString ) ? MF_STRING : MF_SEPARATOR;
      }
      else
            uFlags |= MF_SEPARATOR;

      if( !HB_ISNIL( 7 ) && hb_parl( 7 ) )
      {
            HMENU hSubMenu = CreateMenu();

            if( hSubMenu == NULL )
            {
                  HB_RETHANDLE( NULL );
            }
            else
            {
                  uFlags |= MF_POPUP;
                  if( !InsertMenu( ( HMENU ) HB_PARHANDLE( 1 ), hb_parni( 3 ), uFlags,
                        ( UINT_PTR ) hSubMenu, lpNewItem ) )
                  {
                        /* FIXED: InsertMenu failed - the submenu was never attached,
                         * so it must be destroyed here or its handle leaks. Return
                         * NULL to signal failure to the caller instead of an orphan
                         * handle. */
                        DestroyMenu( hSubMenu );
                        HB_RETHANDLE( NULL );
                  }
                  else
                  {
                        HB_RETHANDLE( hSubMenu );

                        nPos = GetMenuItemCount( ( HMENU ) HB_PARHANDLE( 1 ) );

                        /* Set the ID for the submenu item */
                        memset( &mii, 0, sizeof( MENUITEMINFO ) );
                        mii.cbSize = sizeof( MENUITEMINFO );
                        mii.fMask = MIIM_ID;
                        if( GetMenuItemInfo( ( HMENU ) HB_PARHANDLE( 1 ), nPos - 1, TRUE, &mii ) )
                        {
                              mii.wID = hb_parni( 5 );
                              SetMenuItemInfo( ( HMENU ) HB_PARHANDLE( 1 ), nPos - 1, TRUE, &mii );
                        }

                        /* FORCE THE SUBMENU TITLE TO BE OWNER-DRAW */
                        {
                              HWG_MENU_ITEM_OD *pSubOd;

                              /* Register the title in the owner-draw table */
                              hwg_SetMenuItemStyle( ( HMENU ) HB_PARHANDLE( 1 ),
                                                    hb_parni( 5 ),
                                                    NULL, 0, 0, FALSE, NULL );

                              /* Remember that this item has a submenu, so
                               * WM_DRAWITEM can draw the cascade arrow */
                              pSubOd = s_FindMenuOD( ( HMENU ) HB_PARHANDLE( 1 ), ( UINT ) hb_parni( 5 ) );
                              if( pSubOd )
                                    pSubOd->bSubMenu = TRUE;
                        }
                  }
            }
      }
      else
      {
            /* FIXED: return the actual result of InsertMenu() instead of a
             * hardcoded 0, so the caller can detect failure. */
            BOOL okInsert = InsertMenu( ( HMENU ) HB_PARHANDLE( 1 ),
                                        hb_parni( 3 ), uFlags,
                                        ( UINT_PTR ) hb_parni( 5 ), lpNewItem );

            /* Force owner-draw for ALL non-separator items to apply the global font */
            if( okInsert && !( uFlags & MF_SEPARATOR ) )
            {
                  void *hFace = NULL;
                  LPCTSTR lpFace = NULL;
                  int    nSize = 0;
                  int    nW = 0;
                  BOOL   lIt = FALSE;
                  HBITMAP hBmp = NULL;

                  /* Check if explicit font/bitmap parameters were passed */
                  if( hb_pcount() > 7 )
                  {
                        lpFace = HB_PARSTR( 8, &hFace, NULL );
                        nSize  = ( hb_pcount() > 8 )  ? hb_parni( 9 )  : 0;
                        nW     = ( hb_pcount() > 9 )  ? hb_parni( 10 ) : 0;
                        lIt    = ( hb_pcount() > 10 && HB_ISLOG( 11 ) ) ? hb_parl( 11 ) : FALSE;
                        hBmp   = ( hb_pcount() > 11 && !HB_ISNIL( 12 ) ) ? ( HBITMAP ) HB_PARHANDLE( 12 ) : NULL;
                  }

                  /* If no explicit font was given, register the item with the global font */
                  if( !lpFace && !hBmp )
                  {
                        hwg_SetMenuItemStyle( ( HMENU ) HB_PARHANDLE( 1 ),
                                              hb_parni( 5 ),
                                              NULL, 0, 0, FALSE, NULL );
                  }
                  else
                  {
                        hwg_SetMenuItemStyle( ( HMENU ) HB_PARHANDLE( 1 ),
                                              hb_parni( 5 ),
                                              lpFace, nSize, nW, lIt, hBmp );
                  }

                  if( hFace )
                        hb_strfree( hFace );
            }
            /* <<< MENU-FONT-BITMAP <<< */

            hb_retnl( okInsert ? 1 : 0 );
      }
      hb_strfree( hNewItem );
}

/*=============================================================================
 * HWG__CREATESUBMENU()
 * Creates a submenu
 *===========================================================================*/
HB_FUNC( HWG__CREATESUBMENU )
{
      MENUITEMINFO mii;
      HMENU hSubMenu = CreateMenu();

      memset( &mii, 0, sizeof( MENUITEMINFO ) );
      mii.cbSize = sizeof( MENUITEMINFO );
      mii.fMask = MIIM_SUBMENU;
      mii.hSubMenu = hSubMenu;

      if( SetMenuItemInfo( ( HMENU ) HB_PARHANDLE( 1 ), hb_parni( 2 ), 0, &mii ) )
      {
            /* The item now has a submenu: flag it for the cascade arrow */
            HWG_MENU_ITEM_OD *pOd = s_FindMenuOD( ( HMENU ) HB_PARHANDLE( 1 ), ( UINT ) hb_parni( 2 ) );
            if( pOd )
                  pOd->bSubMenu = TRUE;
            HB_RETHANDLE( hSubMenu );
      }
      else
      {
            /* FIXED: SetMenuItemInfo failed - hSubMenu was never attached to
             * any parent menu, so it must be destroyed here or its handle
             * (and the GDI/menu resources behind it) leaks. */
            if( hSubMenu != NULL )
                  DestroyMenu( hSubMenu );
            HB_RETHANDLE( NULL );
      }
}

/*=============================================================================
 * HWG__SETMENU()
 * Sets a menu to a window
 *===========================================================================*/
HB_FUNC( HWG__SETMENU )
{
      HWND  hWnd  = ( HWND ) HB_PARHANDLE( 1 );
      HMENU hMenu = ( HMENU ) HB_PARHANDLE( 2 );
      BOOL  ok    = SetMenu( hWnd, hMenu );

      /* Dark mode: only the items are owner-draw, so the rest of the menu bar
       * (the area after the last title) is painted by Windows with its light
       * system colour. Give the bar and its submenus the dark brush. The brush
       * is the shared one from control.c and must never be deleted here. */
      if( ok && hMenu && hwg_should_apps_use_dark_mode() )
      {
            MENUINFO mi;

            memset( &mi, 0, sizeof( mi ) );
            mi.cbSize  = sizeof( mi );
            mi.fMask   = MIM_BACKGROUND | MIM_APPLYTOSUBMENUS;
            mi.hbrBack = hwg_get_dark_brush( 0 );
            SetMenuInfo( hMenu, &mi );
            DrawMenuBar( hWnd );
      }

      hb_retl( ok );
}

/*=============================================================================
 * HWG_GETMENUHANDLE()
 * Gets menu handle from a window
 *===========================================================================*/
HB_FUNC( HWG_GETMENUHANDLE )
{
      HWND handle = ( hb_pcount() > 0 && !HB_ISNIL( 1 ) ) ? ( HWND ) HB_PARHANDLE( 1 ) : aWindows[0];
      HB_RETHANDLE( GetMenu( handle ) );
}

/* Helper to find the correct menu handle containing the item */
static HMENU hwg_FindMenuByItemId( HMENU hMenu, UINT nId )
{
      int i, nCount = GetMenuItemCount( hMenu );
      MENUITEMINFO mii;

      for( i = 0; i < nCount; i++ )
      {
            memset( &mii, 0, sizeof( MENUITEMINFO ) );
            mii.cbSize = sizeof( MENUITEMINFO );
            mii.fMask  = MIIM_ID | MIIM_SUBMENU;

            if( GetMenuItemInfo( hMenu, i, TRUE, &mii ) )
            {
                  if( mii.wID == nId )
                  {
                        return hMenu; /* Found it! */
                  }

                  if( mii.hSubMenu )
                  {
                        HMENU hFound = hwg_FindMenuByItemId( mii.hSubMenu, nId );
                        if( hFound )
                              return hFound;
                  }
            }
      }
      return NULL;
}

HB_FUNC( HWG_CHECKMENUITEM )
{
      HMENU hMainMenu = NULL;
      HMENU hTargetMenu = NULL;
      UINT nId = hb_parni( 2 );
      UINT uCheck = ( hb_pcount() < 3 || !HB_ISLOG( 3 ) || hb_parl( 3 ) ) ? MF_CHECKED : MF_UNCHECKED;
      HWG_MENU_ITEM_OD *pOd;
      HWND hWnd = NULL;

      if( HB_ISOBJECT( 1 ) )
      {
            PHB_ITEM pObject = hb_param( 1, HB_IT_OBJECT );
            PHB_ITEM pHandle = GetObjectVar( pObject, "HANDLE" );
            if( pHandle && !HB_IS_NIL( pHandle ) )
                  hWnd = ( HWND ) HB_GETHANDLE( pHandle );
      }
      else if( hb_pcount() > 0 && !HB_ISNIL( 1 ) )
      {
            hWnd = ( HWND ) HB_PARHANDLE( 1 );
      }
      else
      {
            hWnd = aWindows[0];
      }

      if( !hWnd )
            return;

      hMainMenu = GetMenu( hWnd );

      /* If no window menu, maybe a raw HMENU was passed */
      if( !hMainMenu && hb_pcount() > 0 && !HB_ISNIL( 1 ) )
      {
            hMainMenu = ( HMENU ) HB_PARHANDLE( 1 );
      }

      if( hMainMenu )
      {
            hTargetMenu = hwg_FindMenuByItemId( hMainMenu, nId );

            if( hTargetMenu )
            {
                  CheckMenuItem( hTargetMenu, nId, MF_BYCOMMAND | uCheck );

                  pOd = s_FindMenuOD( hTargetMenu, nId );
                  if( pOd )
                        pOd->bChecked = ( uCheck == MF_CHECKED );

                  DrawMenuBar( hWnd );
            }
      }
}

/*=============================================================================
 * HWG_ISCHECKEDMENUITEM()
 * Checks if a menu item is checked
 *===========================================================================*/
HB_FUNC( HWG_ISCHECKEDMENUITEM )
{
      HMENU hMenu;

      if( HB_ISOBJECT( 1 ) )
      {
            PHB_ITEM pObject = hb_param( 1, HB_IT_OBJECT );
            PHB_ITEM pHandle = GetObjectVar( pObject, "HANDLE" );
            if( pHandle && !HB_IS_NIL( pHandle ) )
                  hMenu = ( HMENU ) HB_GETHANDLE( pHandle );
            else
            {
                  hb_retl( 0 );
                  return;
            }
      }
      else
      {
            HWND handle = ( hb_pcount() > 0 && !HB_ISNIL( 1 ) ) ? ( ( HWND ) HB_PARHANDLE( 1 ) ) : aWindows[0];
            hMenu = GetMenu( handle );
            if( !hMenu )
                  hMenu = ( HMENU ) HB_PARHANDLE( 1 );
      }

      if( hMenu )
      {
            UINT uCheck = GetMenuState( hMenu, hb_parni( 2 ), MF_BYCOMMAND );
            hb_retl( uCheck & MF_CHECKED );
      }
      else
            hb_retl( 0 );
}

/*=============================================================================
 * HWG_ENABLEMENUITEM()
 * Enables or disables a menu item
 *===========================================================================*/
HB_FUNC( HWG_ENABLEMENUITEM )
{
      HMENU hMenu;
      UINT uEnable = ( hb_pcount() < 3 || !HB_ISLOG( 3 ) || hb_parl( 3 ) ) ? MF_ENABLED : MF_GRAYED;
      UINT uFlag = ( hb_pcount() < 4 || !HB_ISLOG( 4 ) || hb_parl( 4 ) ) ? MF_BYCOMMAND : MF_BYPOSITION;

      if( HB_ISOBJECT( 1 ) )
      {
            PHB_ITEM pObject = hb_param( 1, HB_IT_OBJECT );
            PHB_ITEM pHandle = GetObjectVar( pObject, "HANDLE" );
            if( pHandle && !HB_IS_NIL( pHandle ) )
                  hMenu = ( HMENU ) HB_GETHANDLE( pHandle );
            else
            {
                  hb_retl( FALSE );
                  return;
            }
      }
      else
      {
            HWND handle = ( hb_pcount() > 0 && !HB_ISNIL( 1 ) ) ? ( ( HWND ) HB_PARHANDLE( 1 ) ) : aWindows[0];
            hMenu = GetMenu( handle );
            if( !hMenu )
                  hMenu = ( HMENU ) HB_PARHANDLE( 1 );
      }

      if( hMenu )
            hb_retl( EnableMenuItem( hMenu, hb_parni( 2 ), uFlag | uEnable ) );
      else
            hb_retl( FALSE );
}

/*=============================================================================
 * HWG_ISENABLEDMENUITEM()
 * Checks if a menu item is enabled
 *===========================================================================*/
HB_FUNC( HWG_ISENABLEDMENUITEM )
{
      HMENU hMenu;
      UINT uFlag = ( hb_pcount() < 3 || !HB_ISLOG( 3 ) || hb_parl( 3 ) ) ? MF_BYCOMMAND : MF_BYPOSITION;

      if( HB_ISOBJECT( 1 ) )
      {
            PHB_ITEM pObject = hb_param( 1, HB_IT_OBJECT );
            PHB_ITEM pHandle = GetObjectVar( pObject, "HANDLE" );
            if( pHandle && !HB_IS_NIL( pHandle ) )
                  hMenu = ( HMENU ) HB_GETHANDLE( pHandle );
            else
            {
                  hb_retl( 0 );
                  return;
            }
      }
      else
      {
            HWND handle = ( hb_pcount() > 0 && !HB_ISNIL( 1 ) ) ? ( ( HWND ) HB_PARHANDLE( 1 ) ) : aWindows[0];
            hMenu = GetMenu( handle );
            if( !hMenu )
                  hMenu = ( HMENU ) HB_PARHANDLE( 1 );
      }

      if( hMenu )
      {
            UINT uCheck = GetMenuState( hMenu, hb_parni( 2 ), uFlag );
            hb_retl( !( uCheck & MF_GRAYED ) );
      }
      else
            hb_retl( 0 );
}

/*=============================================================================
 * HWG_DELETEMENU()
 * Deletes a menu item
 *===========================================================================*/
HB_FUNC( HWG_DELETEMENU )
{
      HMENU hMenu = ( hb_pcount() > 0 && !HB_ISNIL( 1 ) ) ? ( ( HMENU ) HB_PARHANDLE( 1 ) ) : GetMenu( aWindows[0] );

      if( hMenu )
      {
            UINT nId = ( UINT ) hb_parni( 2 );
            MENUITEMINFO mii;

            memset( &mii, 0, sizeof( mii ) );
            mii.cbSize = sizeof( mii );
            mii.fMask = MIIM_FTYPE | MIIM_DATA | MIIM_SUBMENU;
            if( GetMenuItemInfo( hMenu, nId, FALSE, &mii ) &&
                RemoveMenu( hMenu, nId, MF_BYCOMMAND ) )
            {
                  if( mii.fType & MFT_OWNERDRAW )
                  {
                        HWG_MENU_ITEM_OD *p = s_MenuODFromData( mii.dwItemData );

                        if( p && p->nId == nId )
                              s_FreeMenuODSlot( p );
                  }
                  if( mii.hSubMenu )
                  {
                        s_ReleaseMenuOD( mii.hSubMenu );
                        DestroyMenu( mii.hSubMenu );
                  }
            }
      }
}

/*=============================================================================
 * HWG_TRACKMENU()
 * Displays a context menu
 *===========================================================================*/
HB_FUNC( HWG_TRACKMENU )
{
      HWND hWnd = ( HWND ) HB_PARHANDLE( 4 );
      HMENU hMenu = ( HMENU ) HB_PARHANDLE( 1 );
      HBRUSH hDarkBrush = NULL;
      MENUINFO mi;
      BOOL bResult;

      /* Create a temporary dark brush for the menu background */
      if( hwg_should_apps_use_dark_mode() && hMenu )
      {
            hDarkBrush = CreateSolidBrush( RGB( 32, 32, 32 ) );

            memset( &mi, 0, sizeof( mi ) );
            mi.cbSize  = sizeof( mi );
            mi.fMask   = MIM_BACKGROUND | MIM_APPLYTOSUBMENUS;
            mi.hbrBack = hDarkBrush;
            SetMenuInfo( hMenu, &mi );
      }

      SetForegroundWindow( hWnd );

      /* This call blocks until the menu is closed */
      bResult = TrackPopupMenu( hMenu,
                                HB_ISNIL( 5 ) ? TPM_RIGHTALIGN : hb_parni( 5 ),
                                hb_parni( 2 ), hb_parni( 3 ),
                                0, hWnd, NULL );

      PostMessage( hWnd, 0, 0, 0 );

      /* CLEANUP: Free the owner-draw slots and the brush after the menu is closed.
       *        This prevents the 512-item limit from being reached and memory leaks. */
      if( hMenu && IsMenu( hMenu ) )
      {
            s_ReleaseMenuOD( hMenu ); /* Clears the font/icon cache for this menu */
      }

      if( hDarkBrush )
      {
            DeleteObject( hDarkBrush );
      }

      hb_retl( bResult );
}

/*=============================================================================
 * HWG_DESTROYMENU()
 * Destroys a menu
 *===========================================================================*/
HB_FUNC( HWG_DESTROYMENU )
{
      HMENU hMenu = ( HMENU ) HB_PARHANDLE( 1 );

      /* Free the owner-draw data of this menu and its submenus */
      if( hMenu && IsMenu( hMenu ) )
            s_ReleaseMenuOD( hMenu );

      hb_retl( DestroyMenu( hMenu ) );
}

/*=============================================================================
 * HWG_CREATEACCELERATORTABLE()
 * Creates an accelerator table
 *===========================================================================*/
HB_FUNC( HWG_CREATEACCELERATORTABLE )
{
      PHB_ITEM pArray = hb_param( 1, HB_IT_ARRAY ), pSubArr;
      LPACCEL lpaccl;
      ULONG ul, ulEntries = hb_arrayLen( pArray );
      HACCEL h;

      lpaccl = ( LPACCEL ) hb_xgrab( sizeof( ACCEL ) * ulEntries );

      for( ul = 1; ul <= ulEntries; ul++ )
      {
            pSubArr = hb_arrayGetItemPtr( pArray, ul );
            lpaccl[ul - 1].fVirt = ( BYTE ) hb_arrayGetNL( pSubArr, 1 ) | FNOINVERT | FVIRTKEY;
            lpaccl[ul - 1].key = ( WORD ) hb_arrayGetNL( pSubArr, 2 );
            lpaccl[ul - 1].cmd = ( WORD ) hb_arrayGetNL( pSubArr, 3 );
      }
      h = CreateAcceleratorTable( lpaccl, ( int ) ulEntries );

      hb_xfree( lpaccl );
      HB_RETHANDLE( h );
}

/*=============================================================================
 * HWG_DESTROYACCELERATORTABLE()
 * Destroys an accelerator table
 *===========================================================================*/
HB_FUNC( HWG_DESTROYACCELERATORTABLE )
{
      hb_retl( DestroyAcceleratorTable( ( HACCEL ) HB_PARHANDLE( 1 ) ) );
}

/*=============================================================================
 * HWG_DRAWMENUBAR()
 * Redraws the menu bar
 *===========================================================================*/
HB_FUNC( HWG_DRAWMENUBAR )
{
      hb_retl( ( BOOL ) DrawMenuBar( ( HWND ) HB_PARHANDLE( 1 ) ) );
}

/*=============================================================================
 * HWG_GETMENUCAPTION()
 * Gets the caption of a menu item
 *===========================================================================*/
HB_FUNC( HWG_GETMENUCAPTION )
{
      HMENU hMenu;

      if( HB_ISOBJECT( 1 ) )
      {
            PHB_ITEM pObject = hb_param( 1, HB_IT_OBJECT );
            PHB_ITEM pHandle = GetObjectVar( pObject, "HANDLE" );
            if( pHandle && !HB_IS_NIL( pHandle ) )
                  hMenu = ( HMENU ) HB_GETHANDLE( pHandle );
            else
            {
                  hb_retc( "" );
                  return;
            }
      }
      else
      {
            HWND handle = ( hb_pcount() > 0 && !HB_ISNIL( 1 ) ) ? ( ( HWND ) HB_PARHANDLE( 1 ) ) : aWindows[0];
            hMenu = GetMenu( handle );
            if( !hMenu )
                  hMenu = ( HMENU ) HB_PARHANDLE( 1 );
      }

      if( !hMenu )
      {
            hb_retc( "" );
            return;
      }

      {
            MENUITEMINFO mii;
            LPTSTR lpBuffer;
            DWORD dwSize = 0;

            /* First call: get the required buffer size */
            memset( &mii, 0, sizeof( MENUITEMINFO ) );
            mii.cbSize = sizeof( MENUITEMINFO );
            mii.fMask = MIIM_STRING;
            mii.dwTypeData = NULL;
            mii.cch = 0;
            if( !GetMenuItemInfo( hMenu, hb_parni( 2 ), 0, &mii ) )
            {
                  /* FIXED: bail out explicitly on failure instead of relying on
                   * mii.cch happening to still be 0 from the memset above. */
                  hb_retc( "" );
                  return;
            }

            dwSize = mii.cch + 1;
            lpBuffer = ( LPTSTR ) hb_xgrab( dwSize * sizeof( TCHAR ) );
            if( !lpBuffer )
            {
                  hb_retc( "" );
                  return;
            }

            lpBuffer[0] = '\0';
            mii.dwTypeData = lpBuffer;
            mii.cch = dwSize;

            if( GetMenuItemInfo( hMenu, hb_parni( 2 ), 0, &mii ) )
                  HB_RETSTR( lpBuffer );
            else
                  hb_retc( "" );

            hb_xfree( lpBuffer );
      }
}

/*=============================================================================
 * HWG_SETMENUCAPTION()
 * Sets the caption of a menu item
 *===========================================================================*/
HB_FUNC( HWG_SETMENUCAPTION )
{
      HMENU hMenu;

      if( HB_ISOBJECT( 1 ) )
      {
            PHB_ITEM pObject = hb_param( 1, HB_IT_OBJECT );
            PHB_ITEM pHandle = GetObjectVar( pObject, "HANDLE" );
            if( pHandle && !HB_IS_NIL( pHandle ) )
                  hMenu = ( HMENU ) HB_GETHANDLE( pHandle );
            else
            {
                  hb_retl( 0 );
                  return;
            }
      }
      else
      {
            HWND handle = ( hb_pcount() > 0 && !HB_ISNIL( 1 ) ) ? ( ( HWND ) HB_PARHANDLE( 1 ) ) : aWindows[0];
            hMenu = GetMenu( handle );
            if( !hMenu )
                  hMenu = ( HMENU ) HB_PARHANDLE( 1 );
      }

      if( !hMenu )
      {
            hb_retl( 0 );
            return;
      }

      {
            MENUITEMINFO mii;
            void *hData;
            memset( &mii, 0, sizeof( MENUITEMINFO ) );
            mii.cbSize = sizeof( MENUITEMINFO );
            mii.fMask = MIIM_STRING;
            mii.dwTypeData = ( LPTSTR ) HB_PARSTR( 3, &hData, NULL );

            {
                  BOOL ok = SetMenuItemInfo( hMenu, hb_parni( 2 ), 0, &mii );
                  HWG_MENU_ITEM_OD *pOd = s_FindMenuOD( hMenu, ( UINT ) hb_parni( 2 ) );

                  /* Owner-draw items draw from our own copy of the caption */
                  if( pOd && mii.dwTypeData )
                  {
                        HB_SIZE nLen = lstrlen( mii.dwTypeData );
                        if( pOd->pszText )
                              hb_xfree( pOd->pszText );
                        pOd->pszText = ( TCHAR * ) hb_xgrab( ( nLen + 1 ) * sizeof( TCHAR ) );
                        CopyMemory( pOd->pszText, mii.dwTypeData, nLen * sizeof( TCHAR ) );
                        pOd->pszText[nLen] = 0;
                        ok = TRUE;
                  }
                  hb_retl( ok ? 1 : 0 );
            }
            hb_strfree( hData );
      }
}

/*=============================================================================
 * HWG__SETMENUITEMBITMAPS()
 * Sets bitmaps for a menu item
 *===========================================================================*/
HB_FUNC( HWG__SETMENUITEMBITMAPS )
{
      hb_retl( SetMenuItemBitmaps( ( HMENU ) HB_PARHANDLE( 1 ), hb_parni( 2 ),
                                   MF_BYCOMMAND, ( HBITMAP ) HB_PARHANDLE( 3 ),
                                   ( HBITMAP ) HB_PARHANDLE( 4 ) ) );
}

/*=============================================================================
 * HWG_GETMENUCHECKMARKDIMENSIONS()
 * Gets checkmark dimensions
 *===========================================================================*/
HB_FUNC( HWG_GETMENUCHECKMARKDIMENSIONS )
{
      hb_retnl( ( LONG ) GetMenuCheckMarkDimensions() );
}

/*=============================================================================
 * HWG_GETMENUBITMAPWIDTH()
 * Gets menu bitmap width
 *===========================================================================*/
HB_FUNC( HWG_GETMENUBITMAPWIDTH )
{
      hb_retni( GetSystemMetrics( SM_CXMENUSIZE ) );
}

/*=============================================================================
 * HWG_GETMENUBITMAPHEIGHT()
 * Gets menu bitmap height
 *===========================================================================*/
HB_FUNC( HWG_GETMENUBITMAPHEIGHT )
{
      hb_retni( GetSystemMetrics( SM_CYMENUSIZE ) );
}

/*=============================================================================
 * HWG_GETMENUCHECKMARKWIDTH()
 * Gets checkmark width
 *===========================================================================*/
HB_FUNC( HWG_GETMENUCHECKMARKWIDTH )
{
      hb_retni( GetSystemMetrics( SM_CXMENUCHECK ) );
}

/*=============================================================================
 * HWG_GETMENUCHECKMARKHEIGHT()
 * Gets checkmark height
 *===========================================================================*/
HB_FUNC( HWG_GETMENUCHECKMARKHEIGHT )
{
      hb_retni( GetSystemMetrics( SM_CYMENUCHECK ) );
}

/*=============================================================================
 * HWG_STRETCHBLT()
 * StretchBlt wrapper
 *===========================================================================*/
HB_FUNC( HWG_STRETCHBLT )
{
      hb_retl( StretchBlt( ( HDC ) HB_PARHANDLE( 1 ),
                           hb_parni( 2 ), hb_parni( 3 ), hb_parni( 4 ), hb_parni( 5 ),
                           ( HDC ) HB_PARHANDLE( 6 ),
                           hb_parni( 7 ), hb_parni( 8 ), hb_parni( 9 ), hb_parni( 10 ),
                           ( DWORD ) hb_parnl( 11 ) ) );
}

/*=============================================================================
 * HWG__INSERTBITMAPMENU()
 * Inserts a bitmap menu item
 *===========================================================================*/
HB_FUNC( HWG__INSERTBITMAPMENU )
{
      MENUITEMINFO mii;

      /* FIXED: the struct was left uninitialized while fMask included
       * MIIM_ID and MIIM_DATA, so SetMenuItemInfo() was reading mii.wID
       * and mii.dwItemData from uninitialized stack memory and writing
       * that garbage into the menu item's command ID and item data.
       * Only MIIM_BITMAP is actually needed here (the only field this
       * function is meant to change is hbmpItem), so the other flags
       * are removed; the struct is also zeroed defensively. */
      memset( &mii, 0, sizeof( MENUITEMINFO ) );
      mii.cbSize = sizeof( MENUITEMINFO );
      mii.fMask = MIIM_BITMAP;
      mii.hbmpItem = ( HBITMAP ) HB_PARHANDLE( 3 );

      hb_retl( SetMenuItemInfo( ( HMENU ) HB_PARHANDLE( 1 ),
                                hb_parni( 2 ), 0, &mii ) ? TRUE : FALSE );
}

/*=============================================================================
 * HWG_MODIFYMENU()
 * Modifies a menu item
 *===========================================================================*/
HB_FUNC( HWG_MODIFYMENU )
{
      void *hStr;
      hb_retl( ModifyMenu( ( HMENU ) HB_PARHANDLE( 1 ), ( UINT ) hb_parni( 2 ),
                           ( UINT ) hb_parni( 3 ), ( UINT ) hb_parni( 4 ),
                           HB_PARSTR( 5, &hStr, NULL ) ) );
      hb_strfree( hStr );
}

/*=============================================================================
 * HWG_ENABLEMENUSYSTEMITEM()
 * Enables/disables a system menu item
 *===========================================================================*/
HB_FUNC( HWG_ENABLEMENUSYSTEMITEM )
{
      HMENU hMenu;
      UINT uEnable = ( hb_pcount() < 3 || !HB_ISLOG( 3 ) || hb_parl( 3 ) ) ? MF_ENABLED : MF_GRAYED;
      UINT uFlag = ( hb_pcount() < 4 || !HB_ISLOG( 4 ) || hb_parl( 4 ) ) ? MF_BYCOMMAND : MF_BYPOSITION;

      hMenu = ( HMENU ) GetSystemMenu( ( HWND ) HB_PARHANDLE( 1 ), 0 );
      if( !hMenu )
            hb_retl( FALSE );
      else
            hb_retl( EnableMenuItem( hMenu, hb_parni( 2 ), uFlag | uEnable ) );
}

/*=============================================================================
 * HWG_SETMENUBACKCOLOR()
 * Sets menu background color
 *===========================================================================*/
HB_FUNC( HWG_SETMENUBACKCOLOR )
{
      HMENU hMenu;

      if( HB_ISOBJECT( 1 ) )
      {
            PHB_ITEM pObject = hb_param( 1, HB_IT_OBJECT );
            PHB_ITEM pHandle = GetObjectVar( pObject, "HANDLE" );
            if( pHandle && !HB_IS_NIL( pHandle ) )
                  hMenu = ( HMENU ) HB_GETHANDLE( pHandle );
            else
                  return;
      }
      else
      {
            HWND handle = ( hb_pcount() > 0 && !HB_ISNIL( 1 ) ) ? ( ( HWND ) HB_PARHANDLE( 1 ) ) : aWindows[0];
            hMenu = GetMenu( handle );
            if( !hMenu )
                  hMenu = ( HMENU ) HB_PARHANDLE( 1 );
      }

      if( hMenu )
      {
            MENUINFO mi, miOld;
            HBRUSH hbrush = NULL;
            HBRUSH hOldBrush = NULL;

            if( hb_pcount() > 1 && !HB_ISNIL( 2 ) )
                  hbrush = CreateSolidBrush( ( COLORREF ) hb_parnl( 2 ) );

            /* FIXED: MENUINFO.hbrBack is NOT copied by Windows - the menu
             * keeps using this exact handle every time it repaints its
             * background. The previous "fix" deleted the brush right after
             * assigning it, leaving the menu with a dangling GDI handle
             * (silent mispaint / undefined behavior on next redraw).
             * The correct fix is to remember whatever brush the menu was
             * using BEFORE this call, install the new one, and only then
             * delete the OLD brush - never the one just installed. */
            memset( &miOld, 0, sizeof( miOld ) );
            miOld.cbSize = sizeof( miOld );
            miOld.fMask = MIM_BACKGROUND;
            if( GetMenuInfo( hMenu, &miOld ) )
                  hOldBrush = miOld.hbrBack;

            memset( &mi, 0, sizeof( mi ) );
            mi.cbSize = sizeof( mi );
            mi.fMask = MIM_BACKGROUND | ( ( HB_ISLOG( 3 ) && !hb_parl( 3 ) ) ? 0 : MIM_APPLYTOSUBMENUS );
            mi.hbrBack = hbrush;
            SetMenuInfo( hMenu, &mi );

            /* Never delete the shared dark brush (see hwg_get_dark_brush) */
            if( hOldBrush && hOldBrush != hbrush && hOldBrush != hwg_get_dark_brush( 0 ) )
                  DeleteObject( hOldBrush );
      }
}

/* ====================== EOF of menu_c.c ======================= */
