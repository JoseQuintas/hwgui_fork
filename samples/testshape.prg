
#include "hwgui.ch"

FUNCTION Main()

   LOCAL oDlg
   LOCAL oCheck1, oCheck2, oCheck3
   LOCAL oRadio1, oRadio2, oRadio3
   LOCAL lCheck1 := .T.
   LOCAL lCheck2 := .T.
   LOCAL lCheck3 := .T.
   LOCAL nRadio := 1, oGr

   INIT DIALOG oDlg ;
      TITLE "CheckBox / RadioButton Shapes" ;
      AT 0, 0 SIZE 520, 340

   @ 20,20 SAY "Checkbox" SIZE 200,25

   @ 20,55 GET CHECKBOX oCheck1 VAR lCheck1 ;
      CAPTION "Square" SIZE 200,40 ;
      SHAPE HWG_SHAPE_SQUARE SHAPESIZE 18

   @ 20,100 GET CHECKBOX oCheck2 VAR lCheck2 ;
      CAPTION "Round" SIZE 200,40 ;
      SHAPE HWG_SHAPE_ROUND SHAPESIZE 24

   @ 20,145 GET CHECKBOX oCheck3 VAR lCheck3 ;
      CAPTION "Rounded" SIZE 200,40 ;
      SHAPE HWG_SHAPE_ROUNDED SHAPESIZE 30

   @ 270,20 SAY "RadioButton" SIZE 200,25

   GET RADIOGROUP oGr VAR nRadio

      @ 270,55 RADIOBUTTON oRadio1 CAPTION "Square" ;
         SIZE 200,40 ;
         SHAPE HWG_SHAPE_SQUARE SHAPESIZE 18

      @ 270,100 RADIOBUTTON oRadio2 CAPTION "Round" ;
         SIZE 200,40 ;
         SHAPE HWG_SHAPE_ROUND SHAPESIZE 24

      @ 270,145 RADIOBUTTON oRadio3 CAPTION "Rounded" ;
         SIZE 200,40 ;
         SHAPE HWG_SHAPE_ROUNDED SHAPESIZE 30

   END RADIOGROUP

   HB_SYMBOL_UNUSED( oGr )

   // Change shape at runtime.

   @ 20,205 BUTTON "Default" SIZE 110,30 ;
      ON CLICK {|| ;
         oCheck1:SetShape( HWG_SHAPE_DEFAULT ), ;
         oRadio1:SetShape( HWG_SHAPE_DEFAULT ) }

   @ 140,205 BUTTON "Round" SIZE 110,30 ;
      ON CLICK {|| ;
         oCheck1:SetShape( HWG_SHAPE_ROUND ), ;
         oRadio1:SetShape( HWG_SHAPE_ROUND ) }

   @ 260,205 BUTTON "Disable" SIZE 110,30 ;
      ON CLICK {|| ;
         oCheck2:Disable(), oRadio2:Disable() }

   @ 380,205 BUTTON "Enable" SIZE 110,30 ;
      ON CLICK {|| ;
         oCheck2:Enable(), oRadio2:Enable() }

   // Change indicator size at runtime.

   @ 20,250 BUTTON "Size 15" SIZE 110,30 ;
      ON CLICK {|| ;
         oCheck1:SetShapeSize( 15 ), ;
         oCheck2:SetShapeSize( 15 ), ;
         oCheck3:SetShapeSize( 15 ), ;
         oRadio1:SetShapeSize( 15 ), ;
         oRadio2:SetShapeSize( 15 ), ;
         oRadio3:SetShapeSize( 15 ) }

   @ 140,250 BUTTON "Size 20" SIZE 110,30 ;
      ON CLICK {|| ;
         oCheck1:SetShapeSize( 20 ), ;
         oCheck2:SetShapeSize( 20 ), ;
         oCheck3:SetShapeSize( 20 ), ;
         oRadio1:SetShapeSize( 20 ), ;
         oRadio2:SetShapeSize( 20 ), ;
         oRadio3:SetShapeSize( 20 ) }

   @ 260,250 BUTTON "Size 28" SIZE 110,30 ;
      ON CLICK {|| ;
         oCheck1:SetShapeSize( 28 ), ;
         oCheck2:SetShapeSize( 28 ), ;
         oCheck3:SetShapeSize( 28 ), ;
         oRadio1:SetShapeSize( 28 ), ;
         oRadio2:SetShapeSize( 28 ), ;
         oRadio3:SetShapeSize( 28 ) }

   @ 380,250 BUTTON "Size 36" SIZE 110,30 ;
      ON CLICK {|| ;
         oCheck1:SetShapeSize( 36 ), ;
         oCheck2:SetShapeSize( 36 ), ;
         oCheck3:SetShapeSize( 36 ), ;
         oRadio1:SetShapeSize( 36 ), ;
         oRadio2:SetShapeSize( 36 ), ;
         oRadio3:SetShapeSize( 36 ) }

   ACTIVATE DIALOG oDlg CENTER

   RETURN Nil
