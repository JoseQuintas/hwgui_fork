/*
 * $Id$
 * HWGUI - Harbour Win32 GUI library source code:
 * PDF writer using the existing GDI report renderer
 * Copyright 2026 Itamar M. Lins Jr.
 */
#include "hwgui.ch"
#include "fileio.ch"
#include "common.ch"

FUNCTION hwg_HPrinterPDF( oPrn, cFile, nDpi )
   LOCAL nW, nH, nWP, nHP, nX, nY, nPages, i, nObj, hDC
   LOCAL hFile, cRGB, cZip, cFilter, cStream, cKids := "", cLF := Chr(10)
   LOCAL aOff, nXref, lOk, cSize, cDraw
   DEFAULT nDpi TO 300
   IF Empty(cFile) .OR. Empty(oPrn:aPages) .OR. Empty(oPrn:aJob)
      RETURN .F.
   ENDIF
   IF nDpi < 72 .OR. nDpi > 600 .OR. Val(oPrn:aJob[4]) <= 0 .OR. Val(oPrn:aJob[5]) <= 0
      RETURN .F.
   ENDIF
   nW := Val(oPrn:aJob[2])/Val(oPrn:aJob[4])
   nH := Val(oPrn:aJob[3])/Val(oPrn:aJob[5])
   nWP := nW*72/25.4
   nHP := nH*72/25.4
   nX := Round(nW*nDpi/25.4,0)
   nY := Round(nH*nDpi/25.4,0)
   IF Min(nX,nY) <= 0 .OR. Max(nX,nY) > 32767 .OR. nX*nY > 40000000 .OR. Max(nWP,nHP) > 14400
      RETURN .F.
   ENDIF
   nPages := Len(oPrn:aPages)
   aOff := Array(2+3*nPages)
   hFile := FCreate(cFile,FC_NORMAL)
   IF hFile < 0
      RETURN .F.
   ENDIF
   FOR i := 1 TO nPages
      cKids += hb_ntos(3+(i-1)*3)+" 0 R "
   NEXT
   cSize := LTrim(Str(nWP,18,4))+" "+LTrim(Str(nHP,18,4))
   lOk := PdfWrite(hFile,"%PDF-1.4"+cLF+"%"+Chr(226)+Chr(227)+Chr(207)+Chr(211)+cLF)
   lOk := lOk .AND. PdfObj(hFile,aOff,1,"<< /Type /Catalog /Pages 2 0 R >>")
   lOk := lOk .AND. PdfObj(hFile,aOff,2,"<< /Type /Pages /Count "+hb_ntos(nPages)+" /Kids ["+cKids+"] >>")
   FOR i := 1 TO nPages
      IF !lOk
         EXIT
      ENDIF
      hDC := hwg_PdfCreateSurface(nX,nY)
      IF Empty(hDC)
         lOk := .F.
         EXIT
      ENDIF
      IF oPrn:lUseMeta
         lOk := hwg_PlayEnhMetaFile(hDC,oPrn:aPages[i],0,0,nX,nY) != 0
      ELSE
         oPrn:PrintScript(hDC,i,0,0,nX,nY)
      ENDIF
      cRGB := hwg_PdfSurfaceRGB(hDC)
      hwg_PdfDestroySurface(hDC)
      IF !lOk .OR. Len(cRGB) != nX*nY*3
         lOk := .F.
         EXIT
      ENDIF
      cZip := hb_ZCompress(cRGB)
      cFilter := ""
      IF ValType(cZip) == "C" .AND. !Empty(cZip)
         cRGB := cZip
         cFilter := " /Filter /FlateDecode"
      ENDIF
      nObj := 3+(i-1)*3
      lOk := PdfObj(hFile,aOff,nObj,"<< /Type /Page /Parent 2 0 R /MediaBox [0 0 "+cSize+"] /Resources << /XObject << /Im0 "+hb_ntos(nObj+1)+" 0 R >> >> /Contents "+hb_ntos(nObj+2)+" 0 R >>")
      cStream := "<< /Type /XObject /Subtype /Image /Width "+hb_ntos(nX)+" /Height "+hb_ntos(nY)+" /ColorSpace /DeviceRGB /BitsPerComponent 8"+cFilter+" /Length "+hb_ntos(Len(cRGB))+" >>"+cLF+"stream"+cLF+cRGB+cLF+"endstream"
      lOk := lOk .AND. PdfObj(hFile,aOff,nObj+1,cStream)
      cDraw := "q"+cLF+LTrim(Str(nWP,18,4))+" 0 0 "+LTrim(Str(nHP,18,4))+" 0 0 cm"+cLF+"/Im0 Do"+cLF+"Q"+cLF
      lOk := lOk .AND. PdfObj(hFile,aOff,nObj+2,"<< /Length "+hb_ntos(Len(cDraw))+" >>"+cLF+"stream"+cLF+cDraw+"endstream")
   NEXT
   IF lOk
      nXref := FSeek(hFile,0,FS_RELATIVE)
      lOk := PdfWrite(hFile,"xref"+cLF+"0 "+hb_ntos(Len(aOff)+1)+cLF+"0000000000 65535 f "+cLF)
      FOR i := 1 TO Len(aOff)
         lOk := lOk .AND. PdfWrite(hFile,StrZero(aOff[i],10)+" 00000 n "+cLF)
      NEXT
      lOk := lOk .AND. PdfWrite(hFile,"trailer"+cLF+"<< /Size "+hb_ntos(Len(aOff)+1)+" /Root 1 0 R >>"+cLF+"startxref"+cLF+hb_ntos(nXref)+cLF+"%%EOF"+cLF)
   ENDIF
   lOk := FClose(hFile) .AND. lOk
   IF !lOk
      FErase(cFile)
   ENDIF
RETURN lOk

STATIC FUNCTION PdfWrite(hFile,cData)
RETURN FWrite(hFile,cData)==Len(cData)

STATIC FUNCTION PdfObj(hFile,aOff,nObj,cData)
   LOCAL cLF := Chr(10)
   aOff[nObj] := FSeek(hFile,0,FS_RELATIVE)
RETURN aOff[nObj]>=0 .AND. PdfWrite(hFile,hb_ntos(nObj)+" 0 obj"+cLF+cData+cLF+"endobj"+cLF)
