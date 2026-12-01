/*
 * $Id$
 * HWGUI - Harbour Win32 GUI library source code:
 * GDI raster PDF support
 * Copyright 2026 Itamar M. Lins Jr.
 */
#include "hwingui.h"
#include "incomp_pointer.h"
#include <string.h>

/* Create a white, top-down 24-bit DIB selected into a memory DC. */
HB_FUNC( HWG_PDFCREATESURFACE )
{
   int w = hb_parni( 1 ), h = hb_parni( 2 );
   HDC dc = NULL;
   HBITMAP bmp;
   BITMAPINFO bi;
   void * bits = NULL;
   if( w > 0 && h > 0 && w <= 32767 && h <= 32767 &&
       ( double ) w * h <= 40000000.0 )
   {
      ZeroMemory( &bi, sizeof( bi ) );
      bi.bmiHeader.biSize = sizeof( BITMAPINFOHEADER );
      bi.bmiHeader.biWidth = w;
      bi.bmiHeader.biHeight = -h;
      bi.bmiHeader.biPlanes = 1;
      bi.bmiHeader.biBitCount = 24;
      bi.bmiHeader.biCompression = BI_RGB;
      dc = CreateCompatibleDC( NULL );
      if( dc )
      {
         bmp = CreateDIBSection( dc, &bi, DIB_RGB_COLORS, &bits, NULL, 0 );
         if( bmp && bits && SelectObject( dc, bmp ) )
            memset( bits, 255, ( ( ( HB_SIZE ) w * 3 + 3 ) & ~( HB_SIZE ) 3 ) * h );
         else
         {
            if( bmp ) DeleteObject( bmp );
            DeleteDC( dc );
            dc = NULL;
         }
      }
   }
   HB_RETHANDLE( dc );
}

/* Return packed RGB, top row first, without DIB padding. */
HB_FUNC( HWG_PDFSURFACERGB )
{
   HDC dc = ( HDC ) HB_PARHANDLE( 1 );
   DIBSECTION ds;
   HBITMAP bmp = dc ? ( HBITMAP ) GetCurrentObject( dc, OBJ_BITMAP ) : NULL;
   ZeroMemory( &ds, sizeof( ds ) );
   if( bmp && GetObject( bmp, sizeof( ds ), &ds ) == sizeof( ds ) &&
       ds.dsBm.bmBits && ds.dsBm.bmBitsPixel == 24 &&
       ds.dsBm.bmWidth > 0 && ds.dsBm.bmHeight != 0 )
   {
      int w = ds.dsBm.bmWidth, h = ds.dsBm.bmHeight < 0 ? -ds.dsBm.bmHeight : ds.dsBm.bmHeight;
      int x, y;
      HB_SIZE len = ( HB_SIZE ) w * h * 3;
      char * rgb = ( char * ) hb_xgrab( len + 1 );
      unsigned char * dst = ( unsigned char * ) rgb;
      GdiFlush();
      /* The surface is created top-down; GetObject may normalize the height. */
      for( y = 0; y < h; ++y )
      {
         const unsigned char * src = ( const unsigned char * ) ds.dsBm.bmBits +
                                      ( HB_SIZE ) y * ds.dsBm.bmWidthBytes;
         for( x = 0; x < w; ++x, src += 3, dst += 3 )
         {
            dst[ 0 ] = src[ 2 ]; dst[ 1 ] = src[ 1 ]; dst[ 2 ] = src[ 0 ];
         }
      }
      rgb[ len ] = 0;
      hb_retclen_buffer( rgb, len );
   }
   else
      hb_retc_null();
}

HB_FUNC( HWG_PDFDESTROYSURFACE )
{
   HDC dc = ( HDC ) HB_PARHANDLE( 1 );
   if( dc )
   {
      HBITMAP bmp = ( HBITMAP ) GetCurrentObject( dc, OBJ_BITMAP );
      DeleteDC( dc );
      if( bmp ) DeleteObject( bmp );
   }
}
