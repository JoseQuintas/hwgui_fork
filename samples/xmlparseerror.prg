/*
 * XML Parser Error Handling Example
 * ---------------------------------
 * Demonstrates the use of HBXML_GETERROROFFSET(), HBXML_GETERRORDESC()
 * and HBXML_GETERRORLINE() to provide meaningful feedback when an XML
 * document fails to parse.
 *
 * The helper XmlErrorMsg() can be reused across the entire application.
 */

#include "hwgui.ch"

/* XML error code constants (mirrors the C #defines) */
#define XML_OK                   0
#define XML_ERROR_NOT_LT         1
#define XML_ERROR_NOT_GT         2
#define XML_ERROR_WRONG_TAG_END  3
#define XML_ERROR_WRONG_END      4
#define XML_ERROR_WRONG_ENTITY   5
#define XML_ERROR_NOT_QUOTE      6
#define XML_ERROR_TERMINATION    7
#define XML_ERROR_FILE          10

FUNCTION Main()

   /* ---------------------------------------------------------------
    * Example 1: Malformed string (missing closing quote on attribute)
    * --------------------------------------------------------------- */
   DemoString( '<root><item name="test></root>' )

   /* ---------------------------------------------------------------
    * Example 2: Mismatched closing tag
    * --------------------------------------------------------------- */
   DemoString( '<root><item></itemx></root>' )

   /* ---------------------------------------------------------------
    * Example 3: Unclosed tag at end of document
    * --------------------------------------------------------------- */
   DemoString( '<root><item>' )

   RETURN Nil

/* -------------------------------------------------------------------
 * DemoString( cXml )
 * Parses a string and reports the error location if any.
 * ------------------------------------------------------------------- */
STATIC FUNCTION DemoString( cXml )
   LOCAL oDoc, nError

   oDoc := HXMLDoc():New()
   nError := HBXML_GETDOC( oDoc, cXml )

   IF nError != XML_OK
      hwg_MsgStop( XmlErrorMsg( nError, cXml ), "XML Parsing Error" )
   ELSE
      hwg_MsgInfo( "XML parsed successfully!" )
   ENDIF

   RETURN Nil

/* -------------------------------------------------------------------
 * XmlErrorMsg( nError, cXml ) --> cMessage
 *
 * Builds a complete, human-readable error report including:
 *   - Error code and description
 *   - Byte offset, line and column
 *   - A small snippet of the XML around the error position
 * ------------------------------------------------------------------- */
STATIC FUNCTION XmlErrorMsg( nError, cXml )
   LOCAL nPos, nLine, nCol, cDesc, cSnippet, CRLF := hb_eol()

   nPos  := HBXML_GETERROROFFSET()
   cDesc := HBXML_GETERRORDESC( nError )
   HBXML_GETERRORLINE( @nLine, @nCol )

   cSnippet := XmlErrorSnippet( cXml, nPos )

   RETURN "XML Parsing Error!"                    + CRLF + ;
          "------------------------------------" + CRLF + ;
          "Code:        " + Str( nError )        + CRLF + ;
          "Description: " + cDesc                + CRLF + ;
          "Byte Offset: " + Str( nPos )          + CRLF + ;
          "Line:        " + Str( nLine )         + CRLF + ;
          "Column:      " + Str( nCol )          + CRLF + ;
          "------------------------------------" + CRLF + ;
          "Context:"                              + CRLF + ;
          cSnippet

/* -------------------------------------------------------------------
 * XmlErrorSnippet( cXml, nPos ) --> cSnippet
 *
 * Returns a short substring of cXml around the error position, with
 * a caret (^) marking the exact byte. Very useful for large files.
 * ------------------------------------------------------------------- */
STATIC FUNCTION XmlErrorSnippet( cXml, nPos )
   LOCAL nStart, nEnd, cBefore, cAfter

   /* Show up to 40 bytes before and 40 after the error position */
   nStart := Max( 1, nPos - 40 + 1 )
   nEnd   := Min( Len( cXml ), nPos + 40 )

   cBefore := SubStr( cXml, nStart, nPos - nStart )
   cAfter  := SubStr( cXml, nPos + 1, nEnd - nPos )

   RETURN cBefore + "[HERE]" + cAfter
