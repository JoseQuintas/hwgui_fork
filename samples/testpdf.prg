/*
 * $Id$
 * HWGUI - Native PDF export sample (Win32)
 */
#include "hwgui.ch"

FUNCTION Main()
   LOCAL oPrn, oFont, oBold, lOk
   LOCAL cFile := hb_DirSepAdd(hb_DirTemp())+"hwgui_testpdf.pdf"

   oPrn := HPrinter():New(".buffer",.T.)
   IF oPrn == NIL
      hwg_MsgStop("Cannot create report.")
      RETURN NIL
   ENDIF
   // Custom paper size in millimeters; no printer driver required.
   oPrn:lUseMeta := .F.
   oPrn:nWidth := 80
   oPrn:nHeight := 120
   oPrn:nHRes := 300/25.4
   oPrn:nVRes := 300/25.4
   oFont := oPrn:AddFont("Arial",9*25.4/72,.F.)
   oBold := oPrn:AddFont("Arial",12*25.4/72,.T.)

   oPrn:StartDoc(.T.)
   oPrn:StartPage()
   oPrn:Say("HWGUI - Native PDF",4,5,76,13,DT_CENTER,oBold)
   oPrn:Line(4,15,76,15)
   oPrn:Say("Custom paper: 80 x 120 mm",4,20,76,27,DT_LEFT,oFont)
   oPrn:Say("Description",4,32,52,39,DT_LEFT,oBold)
   oPrn:Say("Total",52,32,76,39,DT_RIGHT,oBold)
   oPrn:Line(4,40,76,40)
   oPrn:Say("Sample item",4,43,52,50,DT_LEFT,oFont)
   oPrn:Say("25.00",52,43,76,50,DT_RIGHT,oFont)
   oPrn:Box(4,58,76,73)
   oPrn:Say("TOTAL: 25.00",6,62,74,70,DT_RIGHT,oBold)
   oPrn:Say("No external PDF library",4,90,76,97,DT_CENTER,oFont)
   oPrn:Say("End of report",4,105,76,113,DT_CENTER,oFont)
   oPrn:EndPage()
   oPrn:EndDoc()

   lOk := oPrn:SavePDF(cFile,.F.,300)
   oPrn:End()
   oFont:Release()
   oBold:Release()
   IF lOk
      hwg_ShellExecute(cFile)
   ELSE
      hwg_MsgStop("Cannot save PDF.")
   ENDIF
RETURN NIL
