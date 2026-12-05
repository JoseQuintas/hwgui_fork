/*
 * agenda.prg - Custom month-calendar/agenda widget for HWGui.
 *
 * A lightweight alternative to FiveWin's TCalEx, built on top of HStatic
 * with a custom paint handler.  Works on both backends:
 *   - WinAPI : native GDI drawing
 *   - GTK4   : Cairo-based drawing
 *
 * Appointments are persisted in a DBF file created on first run,
 * in the current working directory (see AGENDA_DBF below).
 *
 * Build (WinAPI):
 *     hbmk2 agenda.prg C:\dev\hwgui\hwgui.hbp
 * Build (GTK4 / Linux):
 *     hbmk2 agenda.prg
 */

#include "hbclass.ch"
#include "hwgui.ch"

#define WIN_W      820
#define WIN_H      620

/* Name (without extension) of the DBF file.  It is created on the
 * first run if it does not exist.  Delete the file to reset the
 * agenda, or change this constant to use a different dataset. */
#define AGENDA_DBF  "agenda"

/* Calendar geometry, in pixels.  The header heights are tuned for
 * the 12pt body font selected in Main().  If you change the font
 * size, adjust both these values and the character / line estimates
 * inside DrawTextAt(). */
#define AG_TITLE_H  36
#define AG_WDAY_H   26
#define AG_HEAD_H   ( AG_TITLE_H + AG_WDAY_H )

/* Colors, in WinAPI 0x00BBGGRR form.  The GTK4 backend normalises
 * them to Cairo-style RGB internally, so the same numeric values
 * work on both platforms. */
#define AG_TITLE_BG   AgColor( 0x00E8D8B8, 0x00303030 )
#define AG_TITLE_TXT  AgColor( 0x00403010, 0x00EBEBEB )
#define AG_WDAY_BG    AgColor( 0x00D8C8A8, 0x003B3B3B )
#define AG_WDAY_TXT   AgColor( 0x00605030, 0x00D0D0D0 )
#define AG_DAY_BG     AgColor( 0x00FFFFFF, 0x00202020 )
#define AG_OTHER_BG   AgColor( 0x00F2F2F2, 0x00292929 )
#define AG_WKND_BG    AgColor( 0x00F8F0E8, 0x00303030 )
#define AG_TODAY_BG   AgColor( 0x00D8FFD8, 0x00354D28 )
#define AG_SEL_BG     AgColor( 0x00FFD8B0, 0x00784B24 )
#define AG_DAY_TXT    AgColor( 0x00202020, 0x00EBEBEB )
#define AG_OTHER_TXT  AgColor( 0x00B8B8B8, 0x00999999 )
#define AG_GRID_LINE  AgColor( 0x00C8C8C8, 0x00454545 )
#define AG_APPT_DOT   0x000000D0
#define AG_NAV_TXT    AgColor( 0x00302010, 0x00EBEBEB )

REQUEST HB_CODEPAGE_UTF8EX

STATIC nAgLang := 1
STATIC lAgDark := .F.
STATIC oMain, oFont
STATIC oAgenda
STATIC oLbx

/* Cached list of appointments currently shown in the side list.
 * Kept in sync by ShowAppts() and used by EditAppt() / DelAppt()
 * to translate the HListBox 1-based selection back into the actual
 * TAppointment object, without recomputing GetApptsOfDay() again. */
STATIC aCurAppts := {}

/* ------------------------------------------------------------------ */

FUNCTION Main( cLang )

   AgInitLang( cLang )

   #ifdef __PLATFORM__WINDOWS
      hwg_SetPreferredAppMode( 1 )
      lAgDark := hwg_ShouldAppsUseDarkMode()
      PREPARE FONT oFont NAME "Segoe UI"  WIDTH 0 HEIGHT -16 WEIGHT 400
   #else
      PREPARE FONT oFont NAME "Noto Sans" WIDTH 0 HEIGHT -16 WEIGHT 400
   #endif

   /* Open (and create if needed) the DBF before the window is built. */
   IF ! OpenAgendaDBF()
      hwg_MsgStop( AgText( 23 ) + AGENDA_DBF + ".dbf" + Chr(10) + ;
                   AgText( 24 ) )
      RETURN Nil
   ENDIF

   INIT WINDOW oMain MAIN ;
      TITLE AgText( 15 ) ;
      AT 100, 50 SIZE WIN_W, WIN_H ;
      FONT oFont ;
      BACKCOLOR AgColor( 0x00FFFFFF, 0x00202020 )

#ifdef __PLATFORM__WINDOWS
   IF lAgDark
      oMain:SetColor( hwg_DarkThemeColor( 1 ), hwg_DarkThemeColor( 0 ), .T. )
      hwg_SetDarkTitleBar( oMain:handle, .T. )
   ENDIF
#endif

   /* Close the DBF when the window is destroyed.  The .T. return
    * value tells HWGui the close is allowed (see onDestroy in
    * hwindow.prg: a .F. return blocks the destruction). */
   oMain:bDestroy := { || CloseAgendaDBF(), .T. }

   /* ---- Menu ---- */
   MENU OF oMain
      MENU TITLE AgText( 1 )
         MENUITEM AgText( 2 )   ACTION NewAppt()
         MENUITEM AgText( 3 )   ACTION EditAppt()
         MENUITEM AgText( 4 )   ACTION DelAppt()
         SEPARATOR
         MENUITEM AgText( 5 )   ACTION oMain:Close()
      ENDMENU
      MENU TITLE AgText( 6 )
         MENUITEM AgText( 7 )   ACTION oAgenda:GotoToday()
         SEPARATOR
         MENUITEM AgText( 8 )   ACTION oAgenda:PrevMonth()
         MENUITEM AgText( 9 )   ACTION oAgenda:NextMonth()
         SEPARATOR
         MENUITEM AgText( 10 )  ACTION AddSamples()
         MENUITEM AgText( 11 )  ACTION ClearAll()
      ENDMENU
      MENU TITLE AgText( 12 )
         #ifdef __PLATFORM__WINDOWS
            MENUITEM AgText( 13 ) ACTION hwg_MsgInfo( AgText( 14 ) + Chr(10) + ;
                                          "HWGui + WinAPI" )
         #else
            MENUITEM AgText( 13 ) ACTION hwg_MsgInfo( AgText( 14 ) + Chr(10) + ;
                                          "HWGui + GTK4" )
         #endif
      ENDMENU
   ENDMENU

   /* ---- Custom calendar widget ---- */
   oAgenda := TAgendaEx():New( oMain, 10, 10, 520, 580, Date() )

   /* ---- Navigation buttons ---- */
   @ 550,  10 BUTTON AgText( 16 ) SIZE  80, 32 OF oMain ;
        ON CLICK { || oAgenda:PrevMonth() }
   @ 640,  10 BUTTON AgText( 17 ) SIZE  80, 32 OF oMain ;
        ON CLICK { || oAgenda:NextMonth() }
   @ 550,  50 BUTTON AgText( 18 )   SIZE 170, 32 OF oMain ;
        ON CLICK { || oAgenda:GotoToday() }

   /* ---- CRUD buttons ---- */
   @ 550,  90 BUTTON AgText( 19 )     SIZE  80, 32 OF oMain ;
        ON CLICK { || NewAppt() }
   @ 640,  90 BUTTON AgText( 20 )    SIZE  80, 32 OF oMain ;
        ON CLICK { || EditAppt() }
   @ 550, 128 BUTTON AgText( 21 )  SIZE 170, 32 OF oMain ;
        ON CLICK { || DelAppt() }

   /* ---- Appointment list ----
    *
    * The ITEMS clause is mandatory: without it the #xcommand parser
    * does not bind oLbx to the object and the variable stays NIL.
    */
   @ 550, 170 SAY AgText( 22 ) OF oMain SIZE 200, 22
   @ 550, 195 LISTBOX oLbx ITEMS {} SIZE 250, 385 OF oMain ;
        ON DBLCLICK { || EditAppt() }

   /* ---- Load persisted data.  On a fresh DBF, seed it with the
    * sample set so the demo shows something the first time. ---- */
   LoadApptsFromDBF()

   SELECT AGENDA
   DbGoTop()
   IF Eof()
      AddSamples()
   ENDIF
   SELECT AGENDA

   /* ---- Event hooks ---- */
   oAgenda:bOnSelect   := { | d | ShowAppts( d ) }
   oAgenda:bOnDblClick := { | d | OnDayDblClick( d ) }

   ShowAppts( Date() )

   ACTIVATE WINDOW oMain CENTER

   /* Belt and braces: close the DBF even if the bDestroy hook did
    * not run (e.g. an alternative close path in a future HWGui). */
   CloseAgendaDBF()

   RETURN Nil

/* ================================================================== */
/* DBF persistence layer                                              */
/* ================================================================== */

/* Open the DBF, creating it on first run.  Returns .T. on success. */
STATIC FUNCTION OpenAgendaDBF()

   LOCAL aStruct

   IF ! File( AGENDA_DBF + ".dbf" )
      aStruct := { ;
         { "ID",        "N",  10, 0 }, ;
         { "DATA",      "D",   8, 0 }, ;
         { "HORA",      "C",   5, 0 }, ;
         { "DURACAO",   "N",   4, 0 }, ;
         { "TITULO",    "C",  60, 0 }, ;
         { "DESCRICAO", "C", 200, 0 }, ;
         { "COR",       "N",   8, 0 } ;
      }
      DbCreate( AGENDA_DBF, aStruct )
   ENDIF

   USE (AGENDA_DBF) ALIAS AGENDA NEW EXCLUSIVE
   IF NetErr()
      RETURN .F.
   ENDIF

   RETURN .T.

/* ------------------------------------------------------------------ */

STATIC FUNCTION CloseAgendaDBF()

   IF Select( "AGENDA" ) > 0
      DbCommitAll()
      DbCloseArea()
   ENDIF

   RETURN Nil

/* ------------------------------------------------------------------ */

/* Read every record into oAgenda:aAppts.  Called once at startup.
 * The array is reset first so a second call does not duplicate the
 * in-memory list.  Blank records (left over from earlier buggy runs
 * of DBFAddAppt) are skipped by the guard on TITULO. */
STATIC FUNCTION LoadApptsFromDBF()

   LOCAL oAppt

   oAgenda:aAppts := {}

   SELECT AGENDA
   DbGoTop()

   DO WHILE ! Eof()
      IF ! Empty( AllTrim( AGENDA->TITULO ) )
         oAppt := TAppointment():New( AGENDA->DATA, ;
                                       AllTrim( AGENDA->HORA ), ;
                                       AGENDA->DURACAO, ;
                                       AllTrim( AGENDA->TITULO ), ;
                                       AllTrim( AGENDA->DESCRICAO ), ;
                                       AGENDA->COR )
         oAppt:nId := AGENDA->ID
         AAdd( oAgenda:aAppts, oAppt )
      ENDIF
      DbSkip()
   ENDDO

   DbGoTop()

   RETURN Nil

/* ------------------------------------------------------------------ */

/* Return max(ID) + 1.  Simple linear scan; fine for the demo scale.
 * For large datasets, build an index on ID and use DbSeek. */
STATIC FUNCTION NextApptId()

   LOCAL nMax := 0

   SELECT AGENDA
   DbGoTop()

   DO WHILE ! Eof()
      IF AGENDA->ID > nMax
         nMax := AGENDA->ID
      ENDIF
      DbSkip()
   ENDDO

   DbGoTop()

   RETURN nMax + 1

/* ------------------------------------------------------------------ */

/* Append one appointment.  The id is computed BEFORE DbAppend()
 * because NextApptId() moves the record pointer (DbGoTop / DbSkip),
 * and anything assigned to AGENDA->field after that would land on
 * whichever record the pointer stopped at -- not on the freshly
 * appended one.  That was the cause of "only the last entry shows
 * up": every Add was overwriting record #1. */
STATIC FUNCTION DBFAddAppt( oAppt )

   LOCAL nNewId

   SELECT AGENDA
   nNewId := NextApptId()

   DbAppend()
   AGENDA->ID        := nNewId
   AGENDA->DATA      := oAppt:dDate
   AGENDA->HORA      := oAppt:cTime
   AGENDA->DURACAO   := oAppt:nDuration
   AGENDA->TITULO    := oAppt:cTitle
   AGENDA->DESCRICAO := oAppt:cDescription
   AGENDA->COR       := oAppt:nColor

   oAppt:nId := nNewId

   DbCommit()

   RETURN Nil

/* ------------------------------------------------------------------ */

/* Update the record whose ID matches oAppt:nId.  If oAppt has no
 * ID yet (nId is 0), the record is appended instead. */
STATIC FUNCTION DBFUpdateAppt( oAppt )

   LOCAL nId := oAppt:nId

   IF nId == Nil .OR. nId == 0
      DBFAddAppt( oAppt )
      RETURN Nil
   ENDIF

   SELECT AGENDA
   DbGoTop()

   DO WHILE ! Eof()
      IF AGENDA->ID == nId
         AGENDA->DATA      := oAppt:dDate
         AGENDA->HORA      := oAppt:cTime
         AGENDA->DURACAO   := oAppt:nDuration
         AGENDA->TITULO    := oAppt:cTitle
         AGENDA->DESCRICAO := oAppt:cDescription
         AGENDA->COR       := oAppt:nColor
         DbCommit()
         EXIT
      ENDIF
      DbSkip()
   ENDDO

   DbGoTop()

   RETURN Nil

/* ------------------------------------------------------------------ */

/* Physically remove the record whose ID matches oAppt:nId. */
STATIC FUNCTION DBFDeleteAppt( oAppt )

   LOCAL nId := oAppt:nId

   IF nId == Nil .OR. nId == 0
      RETURN Nil
   ENDIF

   SELECT AGENDA
   DbGoTop()

   DO WHILE ! Eof()
      IF AGENDA->ID == nId
         DbDelete()
         //__DbPack()
         DbCommit()
         EXIT
      ENDIF
      DbSkip()
   ENDDO

   DbGoTop()

   RETURN Nil

/* ------------------------------------------------------------------ */

/* Remove every record. */
STATIC FUNCTION DBFClearAll()

   SELECT AGENDA
   DbGoTop()

   DO WHILE ! Eof()
      DbDelete()
      DbSkip()
   ENDDO

   //__DbPack()
   DbCommit()
   DbGoTop()

   RETURN Nil

/* ================================================================== */
/* Application logic                                                  */
/* ================================================================== */

/* Adds one appointment to both the in-memory list and the DBF. */
STATIC FUNCTION AddApptEx( oAppt )

   DBFAddAppt( oAppt )
   oAgenda:AddAppt( oAppt )

   RETURN Nil

/* ------------------------------------------------------------------ */

STATIC FUNCTION AddSamples()

   AddApptEx( TAppointment():New( Date(),   "09:00", 60, ;
               AgText( 25 ), AgText( 26 ) ) )
   AddApptEx( TAppointment():New( Date(),   "14:00", 90, ;
               AgText( 27 ),  AgText( 28 ) ) )
   AddApptEx( TAppointment():New( Date()+1, "10:30", 30, ;
               AgText( 29 ),     "" ) )

   ShowAppts( oAgenda:dSelected )

   RETURN Nil

/* ------------------------------------------------------------------ */

STATIC FUNCTION ClearAll()

   IF ! hwg_MsgYesNo( AgText( 30 ) )
      RETURN Nil
   ENDIF

   DBFClearAll()
   oAgenda:aAppts := {}
   oAgenda:Refresh()
   ShowAppts( oAgenda:dSelected )

   RETURN Nil

/* ------------------------------------------------------------------ */

/* Rebuild the side list from the appointments of dDay, and cache the
 * result in aCurAppts so Edit/Del can translate the HListBox
 * selection back into the corresponding TAppointment object. */
STATIC FUNCTION ShowAppts( dDay )

   LOCAL aA     := oAgenda:GetApptsOfDay( dDay )
   LOCAL aItems := {}
   LOCAL i

   FOR i := 1 TO Len( aA )
      AAdd( aItems, aA[i]:cTime + "  " + aA[i]:cTitle )
   NEXT

   aCurAppts := aA

   oLbx:aItems := aItems
   oLbx:Requery()

   RETURN Nil

/* ------------------------------------------------------------------ */

/* Returns the 1-based index of the row currently selected in the
 * HListBox, or 0 when nothing is selected.
 *
 * Read directly from the widget via LB_GETCURSEL instead of relying
 * on oLbx:value, because on GTK4 the LBN_SELCHANGE notification path
 * requires hlistbox.prg to handle the message in onEvent() -- which
 * is not guaranteed across all builds.  Asking the widget is immune
 * to that and works on both backends. */
STATIC FUNCTION SelectedIndex()

   LOCAL n := hwg_SendMessage( oLbx:handle, LB_GETCURSEL, 0, 0 )

   RETURN IF( n >= 0, n + 1, 0 )

/* ------------------------------------------------------------------ */

STATIC FUNCTION OnDayDblClick( dDay )

   IF hwg_MsgYesNo( AgText( 31 ) + DToC( dDay ) + "?" )
      NewApptOn( dDay )
   ENDIF

   RETURN Nil

/* ------------------------------------------------------------------ */

STATIC FUNCTION NewAppt()

   NewApptOn( oAgenda:dSelected )

   RETURN Nil

/* ------------------------------------------------------------------ */

STATIC FUNCTION NewApptOn( dDay )

   LOCAL oAppt := TAppointment():New( dDay, "09:00", 60, "", "" )

   IF EditApptDialog( oAppt, .T. )
      AddApptEx( oAppt )
      ShowAppts( dDay )
   ENDIF

   RETURN Nil

/* ------------------------------------------------------------------ */

/* Edit the appointment currently selected in the side list.  If the
 * list is empty or nothing is selected, show a message and bail. */
STATIC FUNCTION EditAppt()

   LOCAL nPos, oAppt

   IF Empty( aCurAppts )
      hwg_MsgInfo( AgText( 32 ) )
      RETURN Nil
   ENDIF

   nPos := SelectedIndex()
   IF nPos < 1 .OR. nPos > Len( aCurAppts )
      hwg_MsgInfo( AgText( 33 ) )
      RETURN Nil
   ENDIF

   /* Work on a copy so a Cancel leaves the original untouched.
    * CloneAppt preserves nId, so DBFUpdateAppt can locate the row. */
   oAppt := CloneAppt( aCurAppts[ nPos ] )

   IF EditApptDialog( oAppt, .F. )
      DBFUpdateAppt( oAppt )
      oAgenda:ReplaceAppt( aCurAppts[ nPos ], oAppt )
      ShowAppts( oAgenda:dSelected )
   ENDIF

   RETURN Nil

/* ------------------------------------------------------------------ */

STATIC FUNCTION DelAppt()

   LOCAL nPos, oAppt

   IF Empty( aCurAppts )
      hwg_MsgInfo( AgText( 34 ) )
      RETURN Nil
   ENDIF

   nPos := SelectedIndex()
   IF nPos < 1 .OR. nPos > Len( aCurAppts )
      hwg_MsgInfo( AgText( 33 ) )
      RETURN Nil
   ENDIF

   oAppt := aCurAppts[ nPos ]

   IF ! hwg_MsgYesNo( AgText( 35 ) + oAppt:cTitle + AgText( 36 ) + oAppt:cTime + "?" )
      RETURN Nil
   ENDIF

   DBFDeleteAppt( oAppt )
   oAgenda:DelAppt( oAppt )
   ShowAppts( oAgenda:dSelected )

   RETURN Nil

/* ------------------------------------------------------------------ */

/* Shallow clone used by EditAppt so Cancel discards the changes.
 * The DBF id is carried over so the eventual update targets the
 * right record. */
STATIC FUNCTION CloneAppt( oSrc )

   LOCAL oNew := TAppointment():New( oSrc:dDate, oSrc:cTime, ;
                                     oSrc:nDuration, oSrc:cTitle, ;
                                     oSrc:cDescription, oSrc:nColor )

   oNew:nId := oSrc:nId

   RETURN oNew

/* ------------------------------------------------------------------ */

/* Modal dialog shared by New and Edit.  Returns .T. when the user
 * confirmed with OK, .F. on Cancel. */
STATIC FUNCTION EditApptDialog( oAppt, lIsNew )

   LOCAL oDlg, oGetTime, oGetTitle, oGetDesc
   LOCAL cTime  := oAppt:cTime
   LOCAL cTitle := oAppt:cTitle
   LOCAL cDesc  := oAppt:cDescription
   LOCAL lOK    := .F.
   LOCAL cCaption := IF( lIsNew, AgText( 37 ), AgText( 38 ) )

   INIT DIALOG oDlg TITLE cCaption ;
      AT 0, 0 SIZE 460, 300 ;
      FONT oFont

#ifdef __PLATFORM__WINDOWS
   IF lAgDark
      oDlg:SetColor( hwg_DarkThemeColor( 1 ), hwg_DarkThemeColor( 0 ), .T. )
   ENDIF
#endif

   @  20,  20 SAY AgText( 39 ) SIZE  80, 24
   @ 110,  20 SAY DToC( oAppt:dDate ) SIZE 320, 24

   @  20,  60 SAY AgText( 40 ) SIZE  80, 24
   @ 110,  60 GET oGetTime VAR cTime SIZE 110, 28

   @  20, 100 SAY AgText( 41 ) SIZE  80, 24
   @ 110, 100 GET oGetTitle VAR cTitle SIZE 320, 28

   @  20, 140 SAY AgText( 42 ) SIZE  80, 24
   @ 110, 140 GET oGetDesc  VAR cDesc SIZE 320, 28

   @ 140, 220 BUTTON AgText( 43 )     SIZE 90, 34 ;
        ON CLICK { || SaveDialog( oAppt, cTime, cTitle, cDesc, @lOK ), ;
                       IF( lOK, oDlg:Close(), Nil ) }

   @ 250, 220 BUTTON AgText( 44 ) SIZE 90, 34 ;
        ON CLICK { || oDlg:Close() }

   ACTIVATE DIALOG oDlg CENTER

   RETURN lOK

/* ------------------------------------------------------------------ */

STATIC FUNCTION SaveDialog( oAppt, cTime, cTitle, cDesc, lOK )

   cTitle := AllTrim( cTitle )
   IF Empty( cTitle )
      hwg_MsgInfo( AgText( 45 ) )
      RETURN Nil
   ENDIF

   cTime := AllTrim( cTime )
   IF ! IsValidTime( cTime )
      hwg_MsgInfo( AgText( 46 ) )
      RETURN Nil
   ENDIF

   oAppt:cTime        := cTime
   oAppt:cTitle       := cTitle
   oAppt:cDescription := cDesc

   lOK := .T.

   RETURN Nil

/* ------------------------------------------------------------------ */

STATIC FUNCTION IsValidTime( cTime )

   LOCAL nColon, cHH, cMM, nHH, nMM

   IF Empty( cTime )
      RETURN .F.
   ENDIF

   nColon := At( ":", cTime )
   IF nColon < 2 .OR. nColon > 3
      RETURN .F.
   ENDIF

   cHH := SubStr( cTime, 1, nColon - 1 )
   cMM := SubStr( cTime, nColon + 1 )

   IF Len( cMM ) != 2 .OR. ! ( ( cHH + cMM ) == DigitsOnly( cHH + cMM ) )
      RETURN .F.
   ENDIF

   nHH := Val( cHH )
   nMM := Val( cMM )

   RETURN nHH >= 0 .AND. nHH <= 23 .AND. nMM >= 0 .AND. nMM <= 59

/* ------------------------------------------------------------------ */

STATIC FUNCTION DigitsOnly( cStr )

   LOCAL i, c

   IF Empty( cStr )
      RETURN ""
   ENDIF

   FOR i := 1 TO Len( cStr )
      c := SubStr( cStr, i, 1 )
      IF c < "0" .OR. c > "9"
         RETURN ""
      ENDIF
   NEXT

   RETURN cStr

/* ================================================================== */
/* TAppointment - a single appointment                                */
/* ================================================================== */

CLASS TAppointment

   DATA dDate, cTime, nDuration, cTitle, cDescription, nColor
   DATA nId                    /* DBF record id (0 = not saved yet) */

   METHOD New( dDate, cTime, nDur, cTit, cDesc, nColor ) CONSTRUCTOR

ENDCLASS

METHOD New( dDate, cTime, nDur, cTit, cDesc, nColor ) CLASS TAppointment

   ::dDate        := dDate
   ::cTime        := cTime
   ::nDuration    := nDur
   ::cTitle       := cTit
   ::cDescription := cDesc
   ::nColor       := IF( nColor == Nil, AG_APPT_DOT, nColor )
   ::nId          := 0

   RETURN Self

/* ================================================================== */
/* TAgendaEx - custom-drawn month calendar with appointment markers   */
/* ================================================================== */

CLASS TAgendaEx FROM HStatic

   DATA dViewFirst
   DATA dSelected
   DATA aAppts
   DATA aDayNames

   DATA bOnSelect
   DATA bOnDblClick
   DATA bOnMonthChange

   DATA nColW, nRowH

   METHOD Init()                                         /* platform hook */
   METHOD New( oParent, nX, nY, nW, nH, dInit ) CONSTRUCTOR
   METHOD RecalcDims()
   METHOD Paint( hDC )
   METHOD DrawTitleBar( hDC )
   METHOD DrawWeekHeader( hDC )
   METHOD DrawCells( hDC )
   METHOD DrawCell( hDC, nIdx, dCell, lOther, lSel )
   METHOD HitTestDay( nX, nY )
   METHOD FirstCellDate()
   METHOD PrevMonth()
   METHOD NextMonth()
   METHOD GotoToday()
   METHOD AddAppt( oAppt )
   METHOD ReplaceAppt( oOld, oNew )
   METHOD DelAppt( oAppt )
   METHOD GetApptsOfDay( dDate )
   METHOD HasAppts( dDate )
   METHOD MonthLabel()
   METHOD OnLButtonDown( nX, nY )
   METHOD OnLButtonDblClick( nX, nY )
   METHOD onEvent( msg, wParam, lParam )

ENDCLASS

/* ------------------------------------------------------------------ */

METHOD Init() CLASS TAgendaEx

   ::Super:Init()

#ifdef __PLATFORM__WINDOWS
   // Windows: subclass the native STATIC so mouse messages reach
   // onEvent().  Without this the STATIC ignores WM_LBUTTONDOWN and
   // the calendar never changes day on click.  Other HStatic controls
   // (SAY) are not affected because the subclass is installed here,
   // not in HStatic:Init.
   hwg_InitStaticProc( ::handle )
#endif
   // GTK4: HWGui wires the widget signals internally and calls
   // onEvent() directly.  Nothing to do.

   RETURN Nil

/* ------------------------------------------------------------------ */

METHOD New( oParent, nX, nY, nW, nH, dInit ) CLASS TAgendaEx

   LOCAL d0
   LOCAL nStyle

   d0 := IF( dInit == Nil, Date(), dInit )

   ::dSelected  := d0
   ::dViewFirst := d0 - Day( d0 ) + 1
   ::aDayNames  := AgDayNames()
   ::aAppts     := {}

#ifdef __PLATFORM__WINDOWS
   // Windows: SS_OWNERDRAW routes painting through the parent's
   // WM_DRAWITEM.  SS_NOTIFY is required for the STATIC to receive
   // mouse messages at all - without it, onEvent() never fires.
   nStyle := hwg_BitOr( SS_OWNERDRAW, SS_NOTIFY )
#else
   // GTK4: SS_OWNERDRAW is what makes HStatic connect the widget
   // "draw" signal and invoke the user bPaint.  Same as it was
   // before the WinAPI fix - do not change.
   nStyle := SS_OWNERDRAW
#endif

   ::Super:New( oParent, 0, nStyle, nX, nY, nW, nH )

   ::RecalcDims()

   ::bPaint := { | o, w | DoPaint( o ) }

   RETURN Self

/* ------------------------------------------------------------------ */

METHOD onEvent( msg, wParam, lParam ) CLASS TAgendaEx

   LOCAL nX, nY

   DO CASE
   CASE msg == WM_LBUTTONDOWN
      nX := hwg_Loword( lParam )
      nY := hwg_Hiword( lParam )
      ::OnLButtonDown( nX, nY )
      RETURN 0

   CASE msg == WM_LBUTTONDBLCLK
      nX := hwg_Loword( lParam )
      nY := hwg_Hiword( lParam )
      ::OnLButtonDblClick( nX, nY )
      RETURN 0
   ENDCASE

#ifdef __PLATFORM__WINDOWS
   // Windows: returning -1 makes StaticSubclassProc call the saved
   // original procedure, so WM_PAINT / WM_ERASEBKGND / focus / etc.
   // behave as default.  Without this the subclass swallows the
   // messages, WM_PAINT never validates and the app loops forever.
   RETURN -1
#else
   // GTK4: fall through to the parent class.
   RETURN ::Super:onEvent( msg, wParam, lParam )
#endif

/* ------------------------------------------------------------------ */

STATIC FUNCTION DoPaint( oAgenda )

   LOCAL hDC

#ifdef __PLATFORM__WINDOWS
   // Windows: painting is driven by the parent's WM_DRAWITEM, which
   // calls HStatic:DrawFromLpDis() -> Paint( hDC ).  DoPaint() is
   // not used on this path; calling it would bypass the paint cycle
   // and trigger an endless WM_PAINT loop.
   HB_SYMBOL_UNUSED( oAgenda )
#else
   // GTK4: HWGui invokes bPaint from the widget draw signal; a fresh
   // device context is valid at this point.
   hDC := hwg_GetDC( oAgenda:handle )
   IF hDC != Nil
      oAgenda:Paint( hDC )
      hwg_ReleaseDC( oAgenda:handle, hDC )
   ENDIF
#endif

   RETURN Nil

/* ------------------------------------------------------------------ */

METHOD RecalcDims() CLASS TAgendaEx

   ::nColW := Int( ::nWidth / 7 )
   ::nRowH := Int( ( ::nHeight - AG_HEAD_H ) / 6 )

   IF ::nRowH < 10
      ::nRowH := 10
   ENDIF

   RETURN Nil

/* ------------------------------------------------------------------ */

METHOD FirstCellDate() CLASS TAgendaEx

   RETURN ::dViewFirst - ( Dow( ::dViewFirst ) - 1 )

/* ------------------------------------------------------------------ */

METHOD MonthLabel() CLASS TAgendaEx

   LOCAL aM := AgMonthNames()

   RETURN aM[ Month( ::dViewFirst ) ] + " / " + ;
          StrZero( Year( ::dViewFirst ), 4 )

/* ------------------------------------------------------------------ */

METHOD Paint( hDC ) CLASS TAgendaEx

   IF hDC == Nil
      RETURN Nil
   ENDIF

   ::DrawTitleBar( hDC )
   ::DrawWeekHeader( hDC )
   ::DrawCells( hDC )

   RETURN Nil

/* ------------------------------------------------------------------ */

METHOD DrawTitleBar( hDC ) CLASS TAgendaEx

   LOCAL cLabel := ::MonthLabel()

   FillArea( hDC, 0, 0, ::nWidth, AG_TITLE_H, AG_TITLE_BG )

   DrawTextAt( hDC, "<", 0, 0, 32, AG_TITLE_H, .T., AG_NAV_TXT )
   DrawTextAt( hDC, ">", ::nWidth - 32, 0, ::nWidth, AG_TITLE_H, .T., AG_NAV_TXT )
   DrawTextAt( hDC, cLabel, 36, 0, ::nWidth - 36, AG_TITLE_H, .T., AG_TITLE_TXT )

   RETURN Nil

/* ------------------------------------------------------------------ */

METHOD DrawWeekHeader( hDC ) CLASS TAgendaEx

   LOCAL i, nX, nW := ::nColW

   FillArea( hDC, 0, AG_TITLE_H, ::nWidth, AG_HEAD_H, AG_WDAY_BG )

   FOR i := 1 TO 7
      nX := ( i - 1 ) * nW
      DrawTextAt( hDC, ::aDayNames[i], nX, AG_TITLE_H, ;
                  nX + nW, AG_HEAD_H, .T., AG_WDAY_TXT )
   NEXT

   RETURN Nil

/* ------------------------------------------------------------------ */

METHOD DrawCells( hDC ) CLASS TAgendaEx

   LOCAL i, dCell, dFirst, lOther, lSel

   dFirst := ::FirstCellDate()

   FOR i := 0 TO 41
      dCell  := dFirst + i
      lOther := ( Month( dCell ) != Month( ::dViewFirst ) )
      lSel   := ( dCell == ::dSelected )
      ::DrawCell( hDC, i, dCell, lOther, lSel )
   NEXT

   RETURN Nil

/* ------------------------------------------------------------------ */

METHOD DrawCell( hDC, nIdx, dCell, lOther, lSel ) CLASS TAgendaEx

   LOCAL nRow, nCol, nL, nT, nR, nB, nBg, nTxt, cTxt, lToday
   LOCAL nDotY, k, aA

   nRow := Int( nIdx / 7 )
   nCol := nIdx % 7

   nL := nCol * ::nColW
   nT := AG_HEAD_H + nRow * ::nRowH
   nR := nL + ::nColW
   nB := nT + ::nRowH

   lToday := ( dCell == Date() )

   DO CASE
   CASE lSel                      ; nBg := AG_SEL_BG
   CASE lToday                    ; nBg := AG_TODAY_BG
   CASE lOther                    ; nBg := AG_OTHER_BG
   CASE nCol == 0 .OR. nCol == 6  ; nBg := AG_WKND_BG
   OTHERWISE                      ; nBg := AG_DAY_BG
   ENDCASE

   FillArea( hDC, nL, nT, nR, nB, nBg )
   DrawBorder( hDC, nL, nT, nR, nB, AG_GRID_LINE )

   nTxt := IF( lOther, AG_OTHER_TXT, AG_DAY_TXT )
   cTxt := LTrim( Str( Day( dCell ) ) )
   DrawTextAt( hDC, cTxt, nL + 4, nT + 3, nR - 3, nT + ::nRowH - 3, ;
               .F., nTxt )

   IF ::HasAppts( dCell )
      aA    := ::GetApptsOfDay( dCell )
      nDotY := nT + 8
      FOR k := 1 TO Min( Len( aA ), 5 )
         FillArea( hDC, nR - 9, nDotY, nR - 4, nDotY + 6, IF( lAgDark .AND. aA[k]:nColor == AG_APPT_DOT, ;
                      0x007070FF, aA[k]:nColor ) )
         nDotY += 8
      NEXT
   ENDIF

   RETURN Nil

/* ------------------------------------------------------------------ */

METHOD HitTestDay( nX, nY ) CLASS TAgendaEx

   LOCAL nCol, nRow, nIdx

   IF nY < AG_HEAD_H
      RETURN Nil
   ENDIF

   nCol := Int( nX / ::nColW )
   nRow := Int( ( nY - AG_HEAD_H ) / ::nRowH )

   IF nCol < 0 .OR. nCol > 6 .OR. nRow < 0 .OR. nRow > 5
      RETURN Nil
   ENDIF

   nIdx := nRow * 7 + nCol

   RETURN ::FirstCellDate() + nIdx

/* ------------------------------------------------------------------ */

METHOD PrevMonth() CLASS TAgendaEx

   LOCAL dLast := ::dViewFirst - 1

   ::dViewFirst := dLast - Day( dLast ) + 1
   ::Refresh()

   IF ::bOnMonthChange != Nil
      Eval( ::bOnMonthChange, ::dViewFirst )
   ENDIF

   RETURN Nil

/* ------------------------------------------------------------------ */

METHOD NextMonth() CLASS TAgendaEx

   LOCAL dTmp := ::dViewFirst + 32

   ::dViewFirst := dTmp - Day( dTmp ) + 1
   ::Refresh()

   IF ::bOnMonthChange != Nil
      Eval( ::bOnMonthChange, ::dViewFirst )
   ENDIF

   RETURN Nil

/* ------------------------------------------------------------------ */

METHOD GotoToday() CLASS TAgendaEx

   LOCAL d := Date()

   ::dSelected  := d
   ::dViewFirst := d - Day( d ) + 1
   ::Refresh()

   IF ::bOnMonthChange != Nil
      Eval( ::bOnMonthChange, ::dViewFirst )
   ENDIF

   RETURN Nil

/* ------------------------------------------------------------------ */

METHOD AddAppt( oAppt ) CLASS TAgendaEx
   AAdd( ::aAppts, oAppt )
   ::Refresh()
   RETURN Nil

/* ------------------------------------------------------------------ */

METHOD ReplaceAppt( oOld, oNew ) CLASS TAgendaEx

   LOCAL i

   FOR i := 1 TO Len( ::aAppts )
      IF ::aAppts[i] == oOld
         ::aAppts[i] := oNew
         EXIT
      ENDIF
   NEXT

   ::Refresh()

   RETURN Nil

/* ------------------------------------------------------------------ */

METHOD DelAppt( oAppt ) CLASS TAgendaEx

   LOCAL i

   FOR i := 1 TO Len( ::aAppts )
      IF ::aAppts[i] == oAppt
         hb_ADel( ::aAppts, i, .T. )
         EXIT
      ENDIF
   NEXT

   ::Refresh()

   RETURN Nil

/* ------------------------------------------------------------------ */

METHOD GetApptsOfDay( dDate ) CLASS TAgendaEx

   LOCAL aRes := {}, i

   FOR i := 1 TO Len( ::aAppts )
      IF ::aAppts[i]:dDate == dDate
         AAdd( aRes, ::aAppts[i] )
      ENDIF
   NEXT

   RETURN aRes

/* ------------------------------------------------------------------ */

METHOD HasAppts( dDate ) CLASS TAgendaEx

   LOCAL i

   FOR i := 1 TO Len( ::aAppts )
      IF ::aAppts[i]:dDate == dDate
         RETURN .T.
      ENDIF
   NEXT

   RETURN .F.

/* ------------------------------------------------------------------ */

METHOD OnLButtonDown( nX, nY ) CLASS TAgendaEx

   LOCAL dDay

   IF nY < AG_TITLE_H
      IF nX < 32
         ::PrevMonth()
      ELSEIF nX > ::nWidth - 32
         ::NextMonth()
      ELSE
         ::GotoToday()
      ENDIF
      RETURN Nil
   ENDIF

   dDay := ::HitTestDay( nX, nY )
   IF dDay != Nil
      ::dSelected := dDay
      ::Refresh()
      IF ::bOnSelect != Nil
         Eval( ::bOnSelect, dDay )
      ENDIF
   ENDIF

   RETURN Nil

/* ------------------------------------------------------------------ */

METHOD OnLButtonDblClick( nX, nY ) CLASS TAgendaEx

   LOCAL dDay := ::HitTestDay( nX, nY )

   IF dDay != Nil .AND. ::bOnDblClick != Nil
      Eval( ::bOnDblClick, dDay )
   ENDIF

   RETURN Nil

/* ------------------------------------------------------------------ */
/* Low-level drawing helpers                                          */
/* ------------------------------------------------------------------ */

STATIC FUNCTION AgColor( nLight, nDark )

   RETURN IF( lAgDark, nDark, nLight )

STATIC FUNCTION FillArea( hDC, nL, nT, nR, nB, nColor )

   hwg_FillRect( hDC, nL, nT, nR, nB, HBrush():Add( nColor ):handle )

   RETURN Nil

STATIC FUNCTION DrawBorder( hDC, nL, nT, nR, nB, nColor )

   FillArea( hDC, nL,     nT,     nR,     nT + 1, nColor )
   FillArea( hDC, nL,     nB - 1, nR,     nB,     nColor )
   FillArea( hDC, nL,     nT,     nL + 1, nB,     nColor )
   FillArea( hDC, nR - 1, nT,     nR,     nB,     nColor )

   RETURN Nil

STATIC FUNCTION DrawTextAt( hDC, cText, nL, nT, nR, nB, lCentered, nColor )

   LOCAL nX, nY, nTW, nTH

   IF nColor != Nil
      hwg_SetTextColor( hDC, nColor )
   ENDIF

   IF lCentered
      nTW := hb_ULen( cText ) * 9
      nTH := 18
      nX  := nL + Int( ( nR - nL - nTW ) / 2 )
      nY  := nT + Int( ( nB - nT - nTH ) / 2 )
   ELSE
      nX := nL
      nY := nT
   ENDIF

#ifdef __PLATFORM__WINDOWS
   hwg_SetTransparentMode( hDC, .T. )
#endif

#ifdef __PLATFORM__WINDOWS
   IF lCentered
      hwg_DrawText( hDC, cText, nL, nT, nR, nB, DT_CENTER + DT_VCENTER + DT_SINGLELINE )
   ELSE
      hwg_DrawText( hDC, cText, nX, nY, nR, nB, DT_LEFT + DT_SINGLELINE )
   ENDIF
#else
   hwg_DrawText( hDC, cText, nX, nY, nR, nB, DT_LEFT + DT_SINGLELINE )
#endif

   RETURN Nil

/* ------------------------------------------------------------------ */
/* Localization: en, pt-br, es, fr, de, ru, eo                         */
/* ------------------------------------------------------------------ */

STATIC FUNCTION AgInitLang( cLang )

   LOCAL aLang := { "en", "pt-br", "es", "fr", "de", "ru", "eo" }
   LOCAL nLang

   hb_cdpSelect( "UTF8EX" )
   IF Empty( cLang )
#ifdef __PLATFORM__WINDOWS
      cLang := hwg_GetSystemLang()
#else
      cLang := GetEnv( "LC_ALL" )
      IF Empty( cLang )
         cLang := GetEnv( "LC_MESSAGES" )
      ENDIF
      IF Empty( cLang )
         cLang := GetEnv( "LANG" )
      ENDIF
#endif
   ENDIF
   cLang := Lower( StrTran( AllTrim( cLang ), "_", "-" ) )
   cLang := Left( cLang, 2 )
   IF cLang == "pt"
      cLang := "pt-br"
   ENDIF
   nLang := AScan( aLang, {|c| c == cLang } )
   nAgLang := IF( nLang > 0, nLang, 1 )

   RETURN Nil

STATIC FUNCTION AgText( nText )

   STATIC aText := { ;
      { "&File", "&Arquivo", "&Archivo", "&Fichier", "&Datei", "&Файл", "&Dosiero" }, ;
      { "&New appointment...", "&Novo compromisso...", "&Nueva cita...", "&Nouveau rendez-vous...", "&Neuer Termin...", "&Новая встреча...", "&Nova rendevuo..." }, ;
      { "&Edit selected", "&Editar selecionado", "&Editar selección", "&Modifier la sélection", "&Auswahl bearbeiten", "&Изменить выбранное", "&Redakti elektitan" }, ;
      { "&Delete selected", "&Excluir selecionado", "&Eliminar selección", "&Supprimer la sélection", "Auswahl &löschen", "&Удалить выбранное", "&Forigi elektitan" }, ;
      { "E&xit", "&Sair", "&Salir", "&Quitter", "&Beenden", "&Выход", "&Eliri" }, ;
      { "&View", "&Exibir", "&Ver", "&Affichage", "&Ansicht", "&Вид", "&Vido" }, ;
      { "&Today", "&Hoje", "&Hoy", "&Aujourd’hui", "&Heute", "&Сегодня", "&Hodiaŭ" }, ;
      { "&Previous month", "Mês &anterior", "Mes &anterior", "Mois &précédent", "&Voriger Monat", "&Предыдущий месяц", "&Antaŭa monato" }, ;
      { "&Next month", "&Próximo mês", "Mes &siguiente", "Mois &suivant", "&Nächster Monat", "&Следующий месяц", "&Sekva monato" }, ;
      { "&Add sample data", "Adicionar &exemplos", "Añadir &ejemplos", "Ajouter des &exemples", "&Beispieldaten hinzufügen", "&Добавить примеры", "Aldoni &ekzemplojn" }, ;
      { "&Clear all", "&Limpar tudo", "&Borrar todo", "&Tout effacer", "&Alles löschen", "&Очистить всё", "&Forigi ĉion" }, ;
      { "&Help", "A&juda", "A&yuda", "A&ide", "&Hilfe", "&Справка", "&Helpo" }, ;
      { "&About...", "&Sobre...", "&Acerca de...", "À &propos...", "&Über...", "&О программе...", "&Pri..." }, ;
      { "Agenda Demo", "Demonstração da agenda", "Demostración de agenda", "Démo de l’agenda", "Kalender-Demo", "Демонстрация календаря", "Agendo-demo" }, ;
      { "Agenda - HWGui", "Agenda - HWGui", "Agenda - HWGui", "Agenda - HWGui", "Kalender - HWGui", "Календарь - HWGui", "Agendo - HWGui" }, ;
      { "< Month", "< Mês", "< Mes", "< Mois", "< Monat", "< Месяц", "< Monato" }, ;
      { "Month >", "Mês >", "Mes >", "Mois >", "Monat >", "Месяц >", "Monato >" }, ;
      { "Today", "Hoje", "Hoy", "Aujourd’hui", "Heute", "Сегодня", "Hodiaŭ" }, ;
      { "New", "Novo", "Nueva", "Nouveau", "Neu", "Новая", "Nova" }, ;
      { "Edit", "Editar", "Editar", "Modifier", "Ändern", "Изменить", "Redakti" }, ;
      { "Delete", "Excluir", "Eliminar", "Supprimer", "Löschen", "Удалить", "Forigi" }, ;
      { "Appointments:", "Compromissos:", "Citas:", "Rendez-vous :", "Termine:", "Встречи:", "Rendevuoj:" }, ;
      { "Cannot open ", "Não foi possível abrir ", "No se puede abrir ", "Impossible d’ouvrir ", "Datei kann nicht geöffnet werden: ", "Не удалось открыть ", "Ne eblas malfermi " }, ;
      { "Check write permission in the current folder.", "Verifique a permissão de escrita na pasta atual.", "Compruebe los permisos de escritura de la carpeta actual.", "Vérifiez les droits d’écriture du dossier actuel.", "Prüfen Sie die Schreibrechte im aktuellen Ordner.", "Проверьте права записи в текущей папке.", "Kontrolu la skribpermeson en la aktuala dosierujo." }, ;
      { "Daily standup", "Reunião diária", "Reunión diaria", "Réunion quotidienne", "Tägliche Besprechung", "Ежедневная встреча", "Ĉiutaga kunveno" }, ;
      { "Room 1", "Sala 1", "Sala 1", "Salle 1", "Raum 1", "Комната 1", "Ĉambro 1" }, ;
      { "Client lunch", "Almoço com cliente", "Almuerzo con cliente", "Déjeuner client", "Kundenessen", "Обед с клиентом", "Tagmanĝo kun kliento" }, ;
      { "Restaurant", "Restaurante", "Restaurante", "Restaurant", "Restaurant", "Ресторан", "Restoracio" }, ;
      { "Team call", "Chamada da equipe", "Llamada del equipo", "Appel d’équipe", "Team-Anruf", "Звонок команды", "Teama voko" }, ;
      { "Clear all appointments?", "Excluir todos os compromissos?", "¿Eliminar todas las citas?", "Supprimer tous les rendez-vous ?", "Alle Termine löschen?", "Удалить все встречи?", "Ĉu forigi ĉiujn rendevuojn?" }, ;
      { "Create a new appointment on ", "Criar um compromisso em ", "¿Crear una cita el ", "Créer un rendez-vous le ", "Neuen Termin erstellen am ", "Создать встречу на ", "Ĉu krei rendevuon je " }, ;
      { "No appointments to edit on this day.", "Nenhum compromisso para editar neste dia.", "No hay citas para editar este día.", "Aucun rendez-vous à modifier ce jour.", "Keine Termine an diesem Tag zum Bearbeiten.", "Нет встреч для изменения в этот день.", "Neniu rendevuo redaktebla ĉi-tage." }, ;
      { "Select an appointment first.", "Selecione um compromisso primeiro.", "Seleccione primero una cita.", "Sélectionnez d’abord un rendez-vous.", "Wählen Sie zuerst einen Termin.", "Сначала выберите встречу.", "Unue elektu rendevuon." }, ;
      { "No appointments to delete on this day.", "Nenhum compromisso para excluir neste dia.", "No hay citas para eliminar este día.", "Aucun rendez-vous à supprimer ce jour.", "Keine Termine an diesem Tag zum Löschen.", "Нет встреч для удаления в этот день.", "Neniu rendevuo forigebla ĉi-tage." }, ;
      { "Delete '", "Excluir '", "¿Eliminar '", "Supprimer '", "Löschen: '", "Удалить '", "Ĉu forigi '" }, ;
      { "' at ", "' às ", "' a las ", "' à ", "' um ", "' в ", "' je " }, ;
      { "New appointment", "Novo compromisso", "Nueva cita", "Nouveau rendez-vous", "Neuer Termin", "Новая встреча", "Nova rendevuo" }, ;
      { "Edit appointment", "Editar compromisso", "Editar cita", "Modifier le rendez-vous", "Termin bearbeiten", "Изменить встречу", "Redakti rendevuon" }, ;
      { "Date :", "Data:", "Fecha:", "Date :", "Datum:", "Дата:", "Dato:" }, ;
      { "Time :", "Hora:", "Hora:", "Heure :", "Uhrzeit:", "Время:", "Horo:" }, ;
      { "Title:", "Título:", "Título:", "Titre :", "Titel:", "Тема:", "Titolo:" }, ;
      { "Notes:", "Notas:", "Notas:", "Notes :", "Notizen:", "Заметки:", "Notoj:" }, ;
      { "OK", "OK", "OK", "OK", "OK", "ОК", "Bone" }, ;
      { "Cancel", "Cancelar", "Cancelar", "Annuler", "Abbrechen", "Отмена", "Nuligi" }, ;
      { "Title is required.", "O título é obrigatório.", "El título es obligatorio.", "Le titre est obligatoire.", "Ein Titel ist erforderlich.", "Необходимо указать тему.", "Titolo estas deviga." }, ;
      { "Time must be in HH:MM format (00:00 to 23:59).", "A hora deve estar no formato HH:MM (00:00 a 23:59).", "La hora debe tener formato HH:MM (00:00 a 23:59).", "L’heure doit être au format HH:MM (00:00 à 23:59).", "Uhrzeit im Format HH:MM (00:00 bis 23:59) eingeben.", "Время должно быть в формате ЧЧ:ММ (00:00–23:59).", "La horo devas esti en formato HH:MM (00:00 ĝis 23:59)." } }

   RETURN aText[ nText, nAgLang ]

STATIC FUNCTION AgDayNames()

   STATIC aNames := { ;
      { "Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat" }, ;
      { "Dom", "Seg", "Ter", "Qua", "Qui", "Sex", "Sáb" }, ;
      { "Dom", "Lun", "Mar", "Mié", "Jue", "Vie", "Sáb" }, ;
      { "Dim", "Lun", "Mar", "Mer", "Jeu", "Ven", "Sam" }, ;
      { "So", "Mo", "Di", "Mi", "Do", "Fr", "Sa" }, ;
      { "Вс", "Пн", "Вт", "Ср", "Чт", "Пт", "Сб" }, ;
      { "Dim", "Lun", "Mar", "Mer", "Ĵaŭ", "Ven", "Sab" } }

   RETURN AClone( aNames[ nAgLang ] )

STATIC FUNCTION AgMonthNames()

   STATIC aNames := { ;
      { "January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December" }, ;
      { "Janeiro", "Fevereiro", "Março", "Abril", "Maio", "Junho", "Julho", "Agosto", "Setembro", "Outubro", "Novembro", "Dezembro" }, ;
      { "Enero", "Febrero", "Marzo", "Abril", "Mayo", "Junio", "Julio", "Agosto", "Septiembre", "Octubre", "Noviembre", "Diciembre" }, ;
      { "Janvier", "Février", "Mars", "Avril", "Mai", "Juin", "Juillet", "Août", "Septembre", "Octobre", "Novembre", "Décembre" }, ;
      { "Januar", "Februar", "März", "April", "Mai", "Juni", "Juli", "August", "September", "Oktober", "November", "Dezember" }, ;
      { "Январь", "Февраль", "Март", "Апрель", "Май", "Июнь", "Июль", "Август", "Сентябрь", "Октябрь", "Ноябрь", "Декабрь" }, ;
      { "Januaro", "Februaro", "Marto", "Aprilo", "Majo", "Junio", "Julio", "Aŭgusto", "Septembro", "Oktobro", "Novembro", "Decembro" } }

   RETURN AClone( aNames[ nAgLang ] )
