/*
 * chartwebclass.prg
 *
 * Uses the HWebChart class through the @ ... WEBCHART command.
 * Compares bar, line and pie side by side with the same data.
 *
 * Build:
 *     hbmk2 chartwebclass.prg
 */

#include "hwgui.ch"

FUNCTION Main()

   LOCAL oDlg, oBar, oLine, oPie
   LOCAL aSales, aShare

   aSales := { ;
      { "Jan", 120, 80 }, ;
      { "Feb", 150, 95 }, ;
      { "Mar", 180, 110 }, ;
      { "Apr", 140, 130 }, ;
      { "May", 210, 155 }, ;
      { "Jun", 175, 140 } }

   aShare := { ;
      { "North", 42 }, ;
      { "South", 27 }, ;
      { "East",  18 }, ;
      { "West",  13 } }

   INIT DIALOG oDlg TITLE "HWebChart" AT 80, 60 SIZE 1200, 780

   @ 20, 20 WEBCHART oBar ;
      TYPE CHART_BAR ;
      ITEMS aSales ;
      TITLE "Monthly sales" ;
      OF oDlg ;
      SIZE 1160, 220

   @ 20, 260 WEBCHART oLine ;
      TYPE CHART_LINE ;
      ITEMS aSales ;
      TITLE "Trend" ;
      OF oDlg ;
      SIZE 1160, 220

   @ 20, 500 WEBCHART oPie ;
      TYPE CHART_PIE ;
      ITEMS aShare ;
      TITLE "Regional share" ;
      OF oDlg ;
      SIZE 1160, 240

   ACTIVATE DIALOG oDlg CENTER

   HB_SYMBOL_UNUSED( oBar )
   HB_SYMBOL_UNUSED( oLine )
   HB_SYMBOL_UNUSED( oPie )

   RETURN Nil
