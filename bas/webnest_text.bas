'===============================================================================
' webnest_text ('$IMPORT:'webnest_text', or '$IMPORT:'webnest')
'===============================================================================
' The text of the web, without a server: HTML, JSON, URLs, types of files. For
' programs and packages that talk to web services:
'
'   body$ = "{" + JsonField("name", n$) + "," + JsonPair("age", "30") + "}"
'   url$ = "https://example.com/?q=" + UrlEncode(words$)
'   age = NumberOf(answer$, 0, 0, 150)
'
' Written in QBNex BASIC only. The work is done in webnest_kit, which has the same
' functions under names for packages (wnJsonText ...).
'===============================================================================

'$IMPORT:'webnest_kit'

' text safe inside HTML: & < > " ' become entities.
FUNCTION HtmlText$ (text AS STRING)
    HtmlText$ = wnHtmlText$(text)
END FUNCTION

' text as a JSON string, with its quotes; quotes, backslashes and control
' characters inside get a \ : JsonText("a" + CHR$(10)) is "a\n".
FUNCTION JsonText$ (text AS STRING)
    JsonText$ = wnJsonText$(text)
END FUNCTION

' A JSON array of texts from a list: JsonList("U1, U2") is ["U1","U2"], and
' JsonList("") is []. Spaces around a text are left out.
FUNCTION JsonList$ (list AS STRING, OPTIONAL separator AS STRING = ",")
    JsonList$ = wnJsonList$(list, separator)
END FUNCTION

' "name": "text" for a JSON object: "{" + JsonField("name", n$) + "}".
FUNCTION JsonField$ (name AS STRING, text AS STRING)
    JsonField$ = wnJsonField$(name, text)
END FUNCTION

' "name": value for a JSON object; value is JSON already (a number, true, an
' object): "{" + JsonPair("age", "30") + "}". For text there is JsonField.
FUNCTION JsonPair$ (name AS STRING, value AS STRING)
    JsonPair$ = wnJsonPair$(name, value)
END FUNCTION

' text for a URL part: spaces and signs as %XX (UTF-8 kept as bytes).
FUNCTION UrlEncode$ (text AS STRING)
    UrlEncode$ = wnUrlEncode$(text)
END FUNCTION

' %XX back to bytes, and + to a space unless plusIsSpace is 0 (paths).
FUNCTION UrlDecode$ (text AS STRING, OPTIONAL plusIsSpace AS LONG = -1)
    UrlDecode$ = wnUrlDecode$(text, plusIsSpace)
END FUNCTION

' text as a number; whenBad when it is not a plain number (12, -3.5) or not
' from lowest to highest. It never stops the program, as VAL can.
'   age = NumberOf(FormField("age"), 0, 0, 150)
FUNCTION NumberOf# (text AS STRING, OPTIONAL whenBad AS DOUBLE = 0, OPTIONAL lowest AS DOUBLE = -1D+300, OPTIONAL highest AS DOUBLE = 1D+300)
    NumberOf# = wnNumberOf#(text, whenBad, lowest, highest)
END FUNCTION

' The content type of a file by its extension: page.html is text/html.
FUNCTION MimeType$ (file AS STRING)
    MimeType$ = wnMimeType$(file)
END FUNCTION

' The words of an HTTP status: StatusText(404) is "Not Found".
FUNCTION StatusText$ (status AS LONG)
    StatusText$ = wnStatusText$(status)
END FUNCTION
