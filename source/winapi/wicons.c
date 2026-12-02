/*
 * $Id: wicons.c 0000 2026-02-26 09:54:45Z itamarlins $
 * HWGUI - Native toolbar icons
 * No external image or SVG library required.
 */

#include <windows.h>
#include "hbapi.h"

#define ICON_EXIT       1
#define ICON_PRINT      2
#define ICON_SETTINGS   3
#define ICON_FIRST      4
#define ICON_PREVIOUS   5
#define ICON_NEXT       6
#define ICON_LAST       7
#define ICON_ZOOMOUT    8
#define ICON_ZOOMIN     9
#define ICON_FITPAGE   10
#define ICON_PDF       11

#define IX(v) ( x + MulDiv( (v), nSize, 24 ) )
#define IY(v) ( y + MulDiv( (v), nSize, 24 ) )

#define MOVE(a,b) MoveToEx( hDC, IX(a), IY(b), NULL )
#define LINE(a,b) LineTo( hDC, IX(a), IY(b) )

#define RECT(a,b,c,d) \
Rectangle( hDC, IX(a), IY(b), IX(c), IY(d) )

#define ELLIPSE(a,b,c,d) \
Ellipse( hDC, IX(a), IY(b), IX(c), IY(d) )

static BOOL hwg_DrawNativeIconInternal( HDC hDC, int nIcon,
                                        int x, int y, int nSize,
                                        COLORREF nColor )
{
   HPEN hPen;
   int nSaved;
   int nPenWidth;

   if( !hDC || nSize < 8 ||
      nIcon < ICON_EXIT || nIcon > ICON_PDF )
   {
      return FALSE;
   }

   nPenWidth = MulDiv( 3, nSize, 48 );

   if( nPenWidth < 1 )
      nPenWidth = 1;

   hPen = CreatePen( PS_SOLID, nPenWidth, nColor );

   if( !hPen )
   {
      return FALSE;
   }

   nSaved = SaveDC( hDC );

   if( !nSaved )
   {
      DeleteObject( hPen );
      return FALSE;
   }

   SelectObject( hDC, hPen );
   SelectObject( hDC, GetStockObject( NULL_BRUSH ) );

   switch( nIcon )
   {
      case ICON_EXIT:

         MOVE( 11, 3 );
         LINE( 4, 3 );
         LINE( 4, 21 );
         LINE( 11, 21 );

         MOVE( 9, 12 );
         LINE( 21, 12 );

         MOVE( 16, 7 );
         LINE( 21, 12 );
         LINE( 16, 17 );
         break;

      case ICON_PRINT:

         RECT( 7, 2, 17, 8 );

         MOVE( 7, 17 );
         LINE( 3, 17 );
         LINE( 3, 8 );
         LINE( 21, 8 );
         LINE( 21, 17 );
         LINE( 17, 17 );

         RECT( 7, 13, 17, 22 );

         MOVE( 16, 11 );
         LINE( 18, 11 );
         break;

      case ICON_SETTINGS:
      {
         POINT pt[] =
         {
            { IX(10), IY(2)  },
            { IX(14), IY(2)  },
            { IX(15), IY(5)  },
            { IX(17), IY(6)  },
            { IX(20), IY(5)  },
            { IX(22), IY(9)  },
            { IX(20), IY(11) },
            { IX(20), IY(13) },
            { IX(22), IY(15) },
            { IX(20), IY(19) },
            { IX(17), IY(18) },
            { IX(15), IY(19) },
            { IX(14), IY(22) },
            { IX(10), IY(22) },
            { IX(9),  IY(19) },
            { IX(7),  IY(18) },
            { IX(4),  IY(19) },
            { IX(2),  IY(15) },
            { IX(4),  IY(13) },
            { IX(4),  IY(11) },
            { IX(2),  IY(9)  },
            { IX(4),  IY(5)  },
            { IX(7),  IY(6)  },
            { IX(9),  IY(5)  },
            { IX(10), IY(2)  }
         };

         Polyline( hDC, pt, sizeof(pt) / sizeof(pt[0]) );

         ELLIPSE( 8, 8, 16, 16 );

         break;
      }

      case ICON_FIRST:

         MOVE( 5, 5 );
         LINE( 5, 19 );

         MOVE( 18, 5 );
         LINE( 9, 12 );
         LINE( 18, 19 );
         break;

      case ICON_PREVIOUS:

         MOVE( 16, 5 );
         LINE( 8, 12 );
         LINE( 16, 19 );
         break;

      case ICON_NEXT:

         MOVE( 8, 5 );
         LINE( 16, 12 );
         LINE( 8, 19 );
         break;

      case ICON_LAST:

         MOVE( 19, 5 );
         LINE( 19, 19 );

         MOVE( 6, 5 );
         LINE( 15, 12 );
         LINE( 6, 19 );
         break;

      case ICON_ZOOMOUT:
      case ICON_ZOOMIN:

         ELLIPSE( 3, 3, 16, 16 );

         MOVE( 14, 14 );
         LINE( 21, 21 );

         MOVE( 6, 9 );
         LINE( 13, 9 );

         if( nIcon == ICON_ZOOMIN )
         {
            MOVE( 9, 6 );
            LINE( 9, 13 );
         }
         break;

      case ICON_FITPAGE:

         RECT( 7, 3, 17, 21 );

         MOVE( 3, 8 );
         LINE( 3, 3 );
         LINE( 5, 3 );

         MOVE( 19, 3 );
         LINE( 21, 3 );
         LINE( 21, 8 );

         MOVE( 3, 16 );
         LINE( 3, 21 );
         LINE( 5, 21 );

         MOVE( 19, 21 );
         LINE( 21, 21 );
         LINE( 21, 16 );
         break;

      case ICON_PDF:

         MOVE( 5, 21 );
         LINE( 5, 3 );
         LINE( 14, 3 );
         LINE( 19, 8 );
         LINE( 19, 21 );
         LINE( 5, 21 );

         MOVE( 14, 3 );
         LINE( 14, 8 );
         LINE( 19, 8 );

         MOVE( 12, 10 );
         LINE( 12, 17 );

         MOVE( 8, 14 );
         LINE( 12, 18 );
         LINE( 16, 14 );
         break;
   }

   RestoreDC( hDC, nSaved );
   DeleteObject( hPen );

   return TRUE;
}

HB_FUNC( HWG_DRAWNATIVEICON )
{
   HDC hDC = (HDC) hb_parptr( 1 );
   int nIcon = hb_parni( 2 );
   int x = hb_parni( 3 );
   int y = hb_parni( 4 );
   int nSize = hb_parni( 5 );
   COLORREF nColor = (COLORREF) hb_parnl( 6 );

   HDC hMemDC;
   HBITMAP hBitmap;
   HGDIOBJ hOldBitmap;
   int nScale = 4;
   int nBigSize;
   int nSaved;
   BOOL bResult = FALSE;

   if( !hDC || nSize < 8 || nSize > 256 )
   {
      hb_retl( FALSE );
      return;
   }

   nBigSize = nSize * nScale;

   hMemDC = CreateCompatibleDC( hDC );

   if( hMemDC )
   {
      hBitmap = CreateCompatibleBitmap( hDC,
                                        nBigSize,
                                        nBigSize );

      if( hBitmap )
      {
         hOldBitmap = SelectObject( hMemDC, hBitmap );

         if( hOldBitmap && hOldBitmap != HGDI_ERROR )
         {
            /*
             * Preserve the original button background,
             * including hover and pressed states.
             */

            SetStretchBltMode( hMemDC, COLORONCOLOR );

            if( StretchBlt( hMemDC,
               0, 0, nBigSize, nBigSize,
               hDC,
               x, y, nSize, nSize,
               SRCCOPY ) )
            {
               if( hwg_DrawNativeIconInternal(
                  hMemDC, nIcon,
                  0, 0, nBigSize, nColor ) )
               {
                  nSaved = SaveDC( hDC );

                  if( nSaved )
                  {
                     SetStretchBltMode( hDC, HALFTONE );
                     SetBrushOrgEx( hDC, 0, 0, NULL );

                     bResult = StretchBlt(
                        hDC,
                        x, y, nSize, nSize,
                        hMemDC,
                        0, 0, nBigSize, nBigSize,
                        SRCCOPY );

                     RestoreDC( hDC, nSaved );
                  }
               }
            }

            SelectObject( hMemDC, hOldBitmap );
         }

         DeleteObject( hBitmap );
      }

      DeleteDC( hMemDC );
   }

   /*
    * Fallback to direct GDI drawing if the
    * supersampling surface cannot be created.
    */

   if( !bResult )
   {
      bResult = hwg_DrawNativeIconInternal(
         hDC, nIcon, x, y, nSize, nColor );
   }

   hb_retl( bResult );
}

/* ========= EOF of wicons.c ============ */
