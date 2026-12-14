'===============================================================================
' webnest ('$IMPORT:'webnest')
'===============================================================================
' Web servers and web APIs as plain BASIC statements:
'
'   '$IMPORT:'webnest'
'   $CONSOLE:ONLY
'   Web 8080
'   DO WHILE WebOpen
'       IF Route("GET", "/") THEN ReplyHtml "<h1>Hello</h1>"
'       IF Route("GET", "/hello/:name") THEN Reply "Hello, " + Param("name") + "!"
'   LOOP
'
' WebOpen waits for the next request. The loop runs once for every request:
' the first Route that matches answers it with a Reply. A request no Route
' answered gets a file of the folder WebFiles named, or 404 Not Found.
' There are no callbacks, no handles and nothing to set up.
'
' Written in QBNex BASIC only, on top of _OPENHOST: HTTP/1.1, one request on a
' connection, many connections at a time. Text is UTF-8.
'
' Names that start with wn are the module's own and may change.
'===============================================================================

CONST wngMaxConns = 64 ' connections open at a time
CONST wngMaxHeaders = 64 ' header lines kept of a request
CONST wngMaxParams = 16 ' :name parts of a route

' the server
DIM SHARED wngHost AS LONG, wngPort AS LONG, wngOpen AS LONG, wngStop AS LONG, wngQuiet AS LONG
DIM SHARED wngMaxBody AS LONG, wngTimeout AS DOUBLE, wngServed AS LONG
DIM SHARED wngFilesAt AS STRING, wngFilesDir AS STRING

' the connections: handle, bytes read, when it opened, bytes the request needs
DIM SHARED wngConn(1 TO 64) AS LONG, wngBuf(1 TO 64) AS STRING
DIM SHARED wngSince(1 TO 64) AS DOUBLE, wngNeed(1 TO 64) AS LONG

' the request being answered
DIM SHARED wngCur AS LONG, wngHandle AS LONG, wngReplied AS LONG
DIM SHARED wngMethod AS STRING, wngTarget AS STRING, wngPath AS STRING, wngQuery AS STRING
DIM SHARED wngBody AS STRING, wngVersion AS STRING, wngClient AS STRING
DIM SHARED wngHdrN AS LONG, wngHdrName(1 TO 64) AS STRING, wngHdrVal(1 TO 64) AS STRING
DIM SHARED wngParN AS LONG, wngParName(1 TO 16) AS STRING, wngParVal(1 TO 16) AS STRING

' the answer being made: status, extra header lines
DIM SHARED wngStatus AS LONG, wngOutHeaders AS STRING

wngMaxBody = 8388608
wngTimeout = 10

'-------------------------------------------------------------------------------
' The server
'-------------------------------------------------------------------------------

' Starts the server on port (8080, 3000, ...): computers on the network can
' reach it as http://this-computer:port/ unless a firewall stops them.
' A port that is taken stops the program with a message.
SUB Web (port AS LONG)
    DIM h AS LONG
    IF wngOpen THEN WebClose
    h = _OPENHOST("TCP/IP:" + LTRIM$(STR$(port)))
    IF h = 0 THEN
        PRINT "webnest: port"; port; "cannot be opened (is another program using it?)"
        SYSTEM 1
    END IF
    wngHost = h: wngPort = port: wngOpen = -1: wngStop = 0: wngCur = 0: wngServed = 0
    IF NOT wngQuiet THEN PRINT "webnest: http://localhost:" + LTRIM$(STR$(port)) + "/"
END SUB

' Waits for the next request and gives -1 when it is there; 0 once WebStop
' was called (after the request being answered). The loop of a server:
'   DO WHILE WebOpen ... LOOP
FUNCTION WebOpen%
    DO
        IF WebPoll THEN WebOpen% = -1: EXIT FUNCTION
        IF NOT wngOpen THEN WebOpen% = 0: EXIT FUNCTION
        _DELAY 0.002
    LOOP
END FUNCTION

' Like WebOpen but never waits: -1 when a request is there now, else 0. For
' a program that does something else too, such as a formkit window:
'   DO WHILE FormOpen
'       IF WebPoll THEN ... the routes ...
'       ... the widgets ...
'   LOOP
FUNCTION WebPoll%
    DIM i AS LONG
    WebPoll% = 0
    wnFinish
    IF NOT wngOpen THEN EXIT FUNCTION
    IF wngStop THEN WebClose: EXIT FUNCTION
    wnAccept
    FOR i = 1 TO wngMaxConns
        IF wngConn(i) THEN
            IF wnRead(i) THEN
                IF wnStart(i) THEN WebPoll% = -1: EXIT FUNCTION
            END IF
        END IF
    NEXT
END FUNCTION

' Ends the server after the request being answered: WebOpen gives 0.
SUB WebStop
    wngStop = -1
END SUB

' Closes the server and every connection at once.
SUB WebClose
    DIM i AS LONG
    wnFinish
    FOR i = 1 TO wngMaxConns
        IF wngConn(i) THEN CLOSE wngConn(i): wngConn(i) = 0: wngBuf(i) = ""
    NEXT
    IF wngHost THEN CLOSE wngHost
    wngHost = 0: wngOpen = 0: wngStop = 0
END SUB

' The port the server listens on (0 before Web).
FUNCTION WebPort&
    WebPort& = wngPort
END FUNCTION

' How many requests were answered since Web.
FUNCTION WebServed&
    WebServed& = wngServed
END FUNCTION

' No line on the screen for each request (on is the default: WebQuiet 0).
SUB WebQuiet (OPTIONAL quiet AS LONG = -1)
    wngQuiet = quiet
END SUB

' Requests with a body larger than bytes are answered 413 (default 8 MB).
SUB WebMaxBody (bytes AS LONG)
    wngMaxBody = bytes
END SUB

' A connection that has not sent its whole request after seconds is closed
' (default 10).
SUB WebTimeout (seconds AS DOUBLE)
    wngTimeout = seconds
END SUB

' Serves the files of folder at urlPath for GET requests no Route answered:
'   WebFiles "/", "public"          public/style.css is /style.css
'   WebFiles "/static", "assets"    assets/logo.png is /static/logo.png
' A folder gives its index.html. Paths with .. are refused.
SUB WebFiles (urlPath AS STRING, folder AS STRING)
    wngFilesAt = wnTrimSlash$(urlPath)
    wngFilesDir = folder
    DO WHILE LEN(wngFilesDir) > 1 AND (RIGHT$(wngFilesDir, 1) = "/" OR RIGHT$(wngFilesDir, 1) = "\")
        wngFilesDir = LEFT$(wngFilesDir, LEN(wngFilesDir) - 1)
    LOOP
END SUB

'-------------------------------------------------------------------------------
' The request
'-------------------------------------------------------------------------------

' -1 when the request is method (GET, POST, PUT, PATCH, DELETE; * is any)
' to a path like pattern, and no Route answered it yet. In pattern, :name
' takes one part of the path (Param("name")) and * at the end the rest
' (Param("*")). GET also takes HEAD requests.
'   IF Route("GET", "/users/:id") THEN Reply "user " + Param("id")
'   IF Route("*", "/files/*") THEN Reply Param("*")
FUNCTION Route% (verb AS STRING, pattern AS STRING)
    DIM m AS STRING
    Route% = 0
    IF wngCur = 0 OR wngReplied THEN EXIT FUNCTION
    m = UCASE$(verb)
    IF m <> "*" AND m <> wngMethod THEN
        IF NOT (m = "GET" AND wngMethod = "HEAD") THEN EXIT FUNCTION
    END IF
    IF wnMatch(pattern, wngPath) THEN Route% = -1
END FUNCTION

' The part of the path that :name (or *) of the matched Route took, decoded.
FUNCTION Param$ (key AS STRING)
    DIM i AS LONG
    FOR i = 1 TO wngParN
        IF wngParName(i) = key THEN Param$ = wngParVal(i): EXIT FUNCTION
    NEXT
    Param$ = ""
END FUNCTION

' A value of the query string (/search?q=cat gives QueryField("q") = "cat"),
' decoded; whenMissing when it is not there.
FUNCTION QueryField$ (name AS STRING, OPTIONAL whenMissing AS STRING = "")
    QueryField$ = wnField$(wngQuery, name, whenMissing)
END FUNCTION

' A field of a form sent with POST (application/x-www-form-urlencoded),
' decoded; whenMissing when it is not there.
FUNCTION FormField$ (name AS STRING, OPTIONAL whenMissing AS STRING = "")
    FormField$ = wnField$(wngBody, name, whenMissing)
END FUNCTION

' The body of the request as it came (JSON, text, bytes).
FUNCTION RequestBody$
    RequestBody$ = wngBody
END FUNCTION

' A header of the request, in any letter case: RequestHeader("User-Agent").
FUNCTION RequestHeader$ (name AS STRING)
    DIM i AS LONG, n AS STRING
    n = LCASE$(name)
    FOR i = 1 TO wngHdrN
        IF wngHdrName(i) = n THEN RequestHeader$ = wngHdrVal(i): EXIT FUNCTION
    NEXT
    RequestHeader$ = ""
END FUNCTION

' A cookie the browser sent (see SetCookie).
FUNCTION Cookie$ (name AS STRING)
    DIM c AS STRING, part AS STRING, p AS LONG, q AS LONG, eq AS LONG
    c = RequestHeader$("cookie")
    p = 1
    DO WHILE p <= LEN(c)
        q = INSTR(p, c, ";"): IF q = 0 THEN q = LEN(c) + 1
        part = LTRIM$(RTRIM$(MID$(c, p, q - p)))
        eq = INSTR(part, "=")
        IF eq > 0 THEN
            IF LEFT$(part, eq - 1) = name THEN Cookie$ = UrlDecode$(MID$(part, eq + 1)): EXIT FUNCTION
        END IF
        p = q + 1
    LOOP
    Cookie$ = ""
END FUNCTION

' GET, POST, PUT, PATCH, DELETE, HEAD, OPTIONS ...
FUNCTION RequestMethod$
    RequestMethod$ = wngMethod
END FUNCTION

' The path of the request as it came, without the query: /users/7
FUNCTION RequestPath$
    RequestPath$ = wngPath
END FUNCTION

' The query string as it came, without ?: q=cat&page=2
FUNCTION QueryString$
    QueryString$ = wngQuery
END FUNCTION

' The address of the computer that sent the request: 127.0.0.1
FUNCTION ClientAddress$
    ClientAddress$ = wngClient
END FUNCTION

'-------------------------------------------------------------------------------
' The answer
'-------------------------------------------------------------------------------

' Answers with text (text/plain, UTF-8). The status is 200 unless SetStatus
' said otherwise.
SUB Reply (text AS STRING, OPTIONAL contentType AS STRING = "text/plain; charset=utf-8")
    wnSend contentType, text
END SUB

' Answers with a web page (text/html, UTF-8).
SUB ReplyHtml (html AS STRING)
    wnSend "text/html; charset=utf-8", html
END SUB

' Answers with JSON text (application/json):
'   ReplyJson "{" + JsonPair("ok", "true") + "}"        gives {"ok":true}
' JsonText and JsonPair help to build it.
SUB ReplyJson (json AS STRING)
    wnSend "application/json; charset=utf-8", json
END SUB

' Answers with a file; its type comes from its extension. A file that is not
' there is answered 404.
SUB ReplyFile (file AS STRING)
    DIM f AS LONG, data AS STRING
    IF NOT _FILEEXISTS(file) THEN ReplyStatus 404: EXIT SUB
    f = FREEFILE
    OPEN file FOR BINARY AS #f
    data = SPACE$(LOF(f))
    GET #f, , data
    CLOSE #f
    wnSend MimeType$(file), data
END SUB

' Answers with status and its text as the page: ReplyStatus 404, or
' ReplyStatus 403, "Members only".
SUB ReplyStatus (status AS LONG, OPTIONAL text AS STRING = "")
    wngStatus = status
    IF text = "" THEN text = LTRIM$(STR$(status)) + " " + StatusText$(status)
    wnSend "text/plain; charset=utf-8", text
END SUB

' Sends the browser to url (303 See Other: after a POST the browser asks for
' url with GET). Redirect "/login", 302 for another status.
SUB Redirect (url AS STRING, OPTIONAL status AS LONG = 303)
    wngStatus = status
    SetHeader "Location", url
    wnSend "text/plain; charset=utf-8", ""
END SUB

' The status of the next Reply: SetStatus 201 (Created).
SUB SetStatus (status AS LONG)
    wngStatus = status
END SUB

' A header line of the next Reply: SetHeader "Cache-Control", "no-store".
SUB SetHeader (name AS STRING, value AS STRING)
    wngOutHeaders = wngOutHeaders + name + ": " + value + CHR$(13) + CHR$(10)
END SUB

' A cookie the browser keeps and sends back (Cookie). maxAge in seconds; 0
' keeps it until the browser closes, -1 removes it.
SUB SetCookie (name AS STRING, value AS STRING, OPTIONAL maxAge AS LONG = 0)
    DIM c AS STRING
    c = name + "=" + UrlEncode$(value) + "; Path=/; HttpOnly; SameSite=Lax"
    IF maxAge > 0 THEN c = c + "; Max-Age=" + LTRIM$(STR$(maxAge))
    IF maxAge < 0 THEN c = c + "; Max-Age=0"
    SetHeader "Set-Cookie", c
END SUB

' -1 once the request has its answer.
FUNCTION Replied%
    Replied% = wngReplied
END FUNCTION

'-------------------------------------------------------------------------------
' Text helpers
'-------------------------------------------------------------------------------

' text safe inside HTML: & < > " ' become entities.
FUNCTION HtmlText$ (text AS STRING)
    DIM r AS STRING, i AS LONG, c AS STRING
    FOR i = 1 TO LEN(text)
        c = MID$(text, i, 1)
        SELECT CASE c
            CASE "&": r = r + "&amp;"
            CASE "<": r = r + "&lt;"
            CASE ">": r = r + "&gt;"
            CASE CHR$(34): r = r + "&quot;"
            CASE "'": r = r + "&#39;"
            CASE ELSE: r = r + c
        END SELECT
    NEXT
    HtmlText$ = r
END FUNCTION

' text as a JSON string, with its quotes; quotes, backslashes and control
' characters inside get a \ : JsonText("a" + CHR$(10)) is "a\n".
FUNCTION JsonText$ (text AS STRING)
    DIM r AS STRING, i AS LONG, c AS STRING, a AS LONG
    r = CHR$(34)
    FOR i = 1 TO LEN(text)
        c = MID$(text, i, 1): a = ASC(c)
        SELECT CASE a
            CASE 34: r = r + "\" + CHR$(34)
            CASE 92: r = r + "\\"
            CASE 10: r = r + "\n"
            CASE 13: r = r + "\r"
            CASE 9: r = r + "\t"
            CASE IS < 32: r = r + "\u00" + RIGHT$("0" + HEX$(a), 2)
            CASE ELSE: r = r + c
        END SELECT
    NEXT
    JsonText$ = r + CHR$(34)
END FUNCTION

' "name": value for a JSON object; value is JSON already (JsonText, a
' number, true): "{" + JsonPair("name", JsonText(n$)) + "}".
FUNCTION JsonPair$ (name AS STRING, value AS STRING)
    JsonPair$ = JsonText$(name) + ":" + value
END FUNCTION

' text for a URL part: spaces and signs as %XX (UTF-8 kept as bytes).
FUNCTION UrlEncode$ (text AS STRING)
    DIM r AS STRING, i AS LONG, c AS STRING, a AS LONG
    FOR i = 1 TO LEN(text)
        c = MID$(text, i, 1): a = ASC(c)
        IF (a >= 48 AND a <= 57) OR (a >= 65 AND a <= 90) OR (a >= 97 AND a <= 122) OR INSTR("-_.~", c) > 0 THEN
            r = r + c
        ELSE
            r = r + "%" + RIGHT$("0" + HEX$(a), 2)
        END IF
    NEXT
    UrlEncode$ = r
END FUNCTION

' %XX back to bytes, and + to a space unless plusIsSpace is 0 (paths).
FUNCTION UrlDecode$ (text AS STRING, OPTIONAL plusIsSpace AS LONG = -1)
    DIM r AS STRING, i AS LONG, c AS STRING, h AS STRING
    i = 1
    DO WHILE i <= LEN(text)
        c = MID$(text, i, 1)
        IF c = "+" AND plusIsSpace THEN
            r = r + " "
        ELSEIF c = "%" AND i + 2 <= LEN(text) THEN
            h = UCASE$(MID$(text, i + 1, 2))
            IF wnIsHex(h) THEN
                r = r + CHR$(VAL("&H" + h)): i = i + 2
            ELSE
                r = r + c
            END IF
        ELSE
            r = r + c
        END IF
        i = i + 1
    LOOP
    UrlDecode$ = r
END FUNCTION

' The content type of a file by its extension: page.html is text/html.
FUNCTION MimeType$ (file AS STRING)
    DIM e AS STRING, p AS LONG
    p = _INSTRREV(file, ".")
    IF p > 0 THEN e = LCASE$(MID$(file, p + 1))
    SELECT CASE e
        CASE "html", "htm": MimeType$ = "text/html; charset=utf-8"
        CASE "css": MimeType$ = "text/css; charset=utf-8"
        CASE "js", "mjs": MimeType$ = "text/javascript; charset=utf-8"
        CASE "json": MimeType$ = "application/json; charset=utf-8"
        CASE "txt", "md", "bas": MimeType$ = "text/plain; charset=utf-8"
        CASE "csv": MimeType$ = "text/csv; charset=utf-8"
        CASE "xml": MimeType$ = "application/xml"
        CASE "svg": MimeType$ = "image/svg+xml"
        CASE "png": MimeType$ = "image/png"
        CASE "jpg", "jpeg": MimeType$ = "image/jpeg"
        CASE "gif": MimeType$ = "image/gif"
        CASE "webp": MimeType$ = "image/webp"
        CASE "ico": MimeType$ = "image/x-icon"
        CASE "wasm": MimeType$ = "application/wasm"
        CASE "pdf": MimeType$ = "application/pdf"
        CASE "zip": MimeType$ = "application/zip"
        CASE "mp3": MimeType$ = "audio/mpeg"
        CASE "wav": MimeType$ = "audio/wav"
        CASE "mp4": MimeType$ = "video/mp4"
        CASE "woff2": MimeType$ = "font/woff2"
        CASE "ttf": MimeType$ = "font/ttf"
        CASE ELSE: MimeType$ = "application/octet-stream"
    END SELECT
END FUNCTION

' The words of an HTTP status: StatusText(404) is "Not Found".
FUNCTION StatusText$ (status AS LONG)
    SELECT CASE status
        CASE 200: StatusText$ = "OK"
        CASE 201: StatusText$ = "Created"
        CASE 202: StatusText$ = "Accepted"
        CASE 204: StatusText$ = "No Content"
        CASE 301: StatusText$ = "Moved Permanently"
        CASE 302: StatusText$ = "Found"
        CASE 303: StatusText$ = "See Other"
        CASE 304: StatusText$ = "Not Modified"
        CASE 307: StatusText$ = "Temporary Redirect"
        CASE 308: StatusText$ = "Permanent Redirect"
        CASE 400: StatusText$ = "Bad Request"
        CASE 401: StatusText$ = "Unauthorized"
        CASE 403: StatusText$ = "Forbidden"
        CASE 404: StatusText$ = "Not Found"
        CASE 405: StatusText$ = "Method Not Allowed"
        CASE 408: StatusText$ = "Request Timeout"
        CASE 409: StatusText$ = "Conflict"
        CASE 411: StatusText$ = "Length Required"
        CASE 413: StatusText$ = "Content Too Large"
        CASE 415: StatusText$ = "Unsupported Media Type"
        CASE 422: StatusText$ = "Unprocessable Content"
        CASE 429: StatusText$ = "Too Many Requests"
        CASE 500: StatusText$ = "Internal Server Error"
        CASE 501: StatusText$ = "Not Implemented"
        CASE 503: StatusText$ = "Service Unavailable"
        CASE ELSE: StatusText$ = "Status"
    END SELECT
END FUNCTION

'-------------------------------------------------------------------------------
' The module's own
'-------------------------------------------------------------------------------

' Takes the connections that are waiting, while there is room.
SUB wnAccept
    DIM c AS LONG, i AS LONG, slot AS LONG
    DO
        slot = 0
        FOR i = 1 TO wngMaxConns
            IF wngConn(i) = 0 THEN slot = i: EXIT FOR
        NEXT
        IF slot = 0 THEN EXIT SUB
        c = _OPENCONNECTION(wngHost)
        IF c = 0 THEN EXIT SUB
        wngConn(slot) = c: wngBuf(slot) = "": wngNeed(slot) = 0: wngSince(slot) = TIMER(.001)
    LOOP
END SUB

' Reads what connection i sent; -1 when its request is whole.
FUNCTION wnRead% (i AS LONG)
    DIM a AS STRING, he AS LONG, cl AS STRING, head AS STRING, n AS DOUBLE
    wnRead% = 0
    GET #wngConn(i), , a
    IF LEN(a) THEN wngBuf(i) = wngBuf(i) + a
    IF wngNeed(i) = 0 THEN
        he = INSTR(wngBuf(i), CHR$(13) + CHR$(10) + CHR$(13) + CHR$(10))
        IF he = 0 THEN
            IF LEN(wngBuf(i)) > 65536 THEN wnRefuse i, 431, "Request Header Fields Too Large": EXIT FUNCTION
        ELSE
            head = LCASE$(LEFT$(wngBuf(i), he))
            IF INSTR(head, CHR$(10) + "transfer-encoding:") THEN wnRefuse i, 411, StatusText$(411): EXIT FUNCTION
            cl = wnHeadValue$(head, "content-length")
            n = VAL(cl)
            IF n < 0 OR n > wngMaxBody THEN wnRefuse i, 413, StatusText$(413): EXIT FUNCTION
            wngNeed(i) = he + 3 + n
        END IF
    END IF
    IF wngNeed(i) > 0 AND LEN(wngBuf(i)) >= wngNeed(i) THEN wnRead% = -1: EXIT FUNCTION
    IF _CONNECTED(wngConn(i)) = 0 THEN wnDrop i: EXIT FUNCTION
    IF wnAge#(i) > wngTimeout THEN wnRefuse i, 408, "Request Timeout"
END FUNCTION

' Seconds since connection i opened (TIMER goes back to 0 at midnight).
FUNCTION wnAge# (i AS LONG)
    DIM t AS DOUBLE
    t = TIMER(.001) - wngSince(i)
    IF t < 0 THEN t = t + 86400
    wnAge# = t
END FUNCTION

' Makes the whole request of connection i the current one; 0 when it is not
' HTTP (it is answered 400 and closed).
FUNCTION wnStart% (i AS LONG)
    DIM he AS LONG, head AS STRING, line1 AS STRING, p AS LONG, q AS LONG, ln AS STRING
    DIM colon AS LONG, s1 AS LONG, s2 AS LONG
    wnStart% = 0
    he = INSTR(wngBuf(i), CHR$(13) + CHR$(10) + CHR$(13) + CHR$(10))
    head = LEFT$(wngBuf(i), he + 1)
    wngBody = MID$(wngBuf(i), he + 4, wngNeed(i) - he - 3)
    p = INSTR(head, CHR$(13) + CHR$(10))
    line1 = LEFT$(head, p - 1)
    s1 = INSTR(line1, " "): s2 = _INSTRREV(line1, " ")
    IF s1 = 0 OR s2 <= s1 THEN wnRefuse i, 400, StatusText$(400): EXIT FUNCTION
    wngMethod = UCASE$(LEFT$(line1, s1 - 1))
    wngTarget = MID$(line1, s1 + 1, s2 - s1 - 1)
    wngVersion = MID$(line1, s2 + 1)
    IF LEFT$(wngVersion, 5) <> "HTTP/" OR LEFT$(wngTarget, 1) <> "/" THEN wnRefuse i, 400, StatusText$(400): EXIT FUNCTION
    q = INSTR(wngTarget, "?")
    IF q THEN
        wngPath = wnTrimSlash$(LEFT$(wngTarget, q - 1)): wngQuery = MID$(wngTarget, q + 1)
    ELSE
        wngPath = wnTrimSlash$(wngTarget): wngQuery = ""
    END IF
    wngHdrN = 0
    p = p + 2
    DO WHILE p < LEN(head)
        q = INSTR(p, head, CHR$(13) + CHR$(10)): IF q = 0 THEN q = LEN(head) + 1
        ln = MID$(head, p, q - p)
        colon = INSTR(ln, ":")
        IF colon > 1 AND wngHdrN < wngMaxHeaders THEN
            wngHdrN = wngHdrN + 1
            wngHdrName(wngHdrN) = LCASE$(RTRIM$(LEFT$(ln, colon - 1)))
            wngHdrVal(wngHdrN) = LTRIM$(RTRIM$(MID$(ln, colon + 1)))
        END IF
        p = q + 2
    LOOP
    wngClient = _CONNECTIONADDRESS(wngConn(i))
    p = _INSTRREV(wngClient, ":")
    IF p THEN wngClient = MID$(wngClient, p + 1)
    wngCur = i: wngHandle = wngConn(i): wngReplied = 0
    wngStatus = 200: wngOutHeaders = "": wngParN = 0
    wnStart% = -1
END FUNCTION

' After the loop body: a request no Route answered gets a file of WebFiles,
' or 404.
SUB wnFinish
    DIM rel AS STRING, file AS STRING
    IF wngCur = 0 THEN EXIT SUB
    IF NOT wngReplied THEN
        IF wngFilesDir <> "" AND (wngMethod = "GET" OR wngMethod = "HEAD") THEN
            rel = wnUnder$(wngPath, wngFilesAt)
            IF rel <> CHR$(0) AND INSTR(rel, "..") = 0 AND INSTR(rel, "\") = 0 AND INSTR(rel, ":") = 0 AND INSTR(rel, CHR$(0)) = 0 THEN
                file = wngFilesDir + rel
                IF _DIREXISTS(file) THEN
                    IF RIGHT$(LEFT$(wngTarget, INSTR(wngTarget + "?", "?") - 1), 1) <> "/" THEN
                        Redirect wngPath + "/", 301
                    ELSE
                        file = file + "/index.html"
                    END IF
                END IF
                IF NOT wngReplied AND _FILEEXISTS(file) THEN ReplyFile file
            END IF
        END IF
        IF NOT wngReplied THEN wngStatus = 404: ReplyStatus 404
    END IF
    wngCur = 0
END SUB

' Writes the answer to the current request and closes its connection.
SUB wnSend (contentType AS STRING, content AS STRING)
    DIM out AS STRING, crlf AS STRING
    IF wngCur = 0 OR wngReplied THEN EXIT SUB
    crlf = CHR$(13) + CHR$(10)
    out = "HTTP/1.1 " + LTRIM$(STR$(wngStatus)) + " " + StatusText$(wngStatus) + crlf
    out = out + "Content-Type: " + contentType + crlf
    out = out + "Content-Length: " + LTRIM$(STR$(LEN(content))) + crlf
    out = out + "Connection: close" + crlf + "Server: webnest" + crlf + wngOutHeaders + crlf
    IF wngMethod <> "HEAD" THEN out = out + content
    PUT #wngHandle, , out
    wngReplied = -1
    wngServed = wngServed + 1
    IF NOT wngQuiet THEN PRINT wngMethod + " " + wngTarget + " " + LTRIM$(STR$(wngStatus))
    wnDrop wngCur
END SUB

' Answers connection i with status and closes it (a request that is not
' whole or not HTTP).
SUB wnRefuse (i AS LONG, status AS LONG, text AS STRING)
    DIM out AS STRING, crlf AS STRING
    crlf = CHR$(13) + CHR$(10)
    out = "HTTP/1.1 " + LTRIM$(STR$(status)) + " " + StatusText$(status) + crlf
    out = out + "Content-Type: text/plain; charset=utf-8" + crlf
    out = out + "Content-Length: " + LTRIM$(STR$(LEN(text))) + crlf + "Connection: close" + crlf + crlf + text
    PUT #wngConn(i), , out
    wnDrop i
END SUB

SUB wnDrop (i AS LONG)
    IF wngConn(i) THEN CLOSE wngConn(i)
    wngConn(i) = 0: wngBuf(i) = "": wngNeed(i) = 0
END SUB

' The value of header name in head (lower case, CRLF lines); "" when missing.
FUNCTION wnHeadValue$ (head AS STRING, name AS STRING)
    DIM p AS LONG, q AS LONG
    p = INSTR(head, CHR$(10) + name + ":")
    IF p = 0 THEN EXIT FUNCTION
    p = p + LEN(name) + 2
    q = INSTR(p, head, CHR$(13))
    IF q = 0 THEN q = LEN(head) + 1
    wnHeadValue$ = LTRIM$(RTRIM$(MID$(head, p, q - p)))
END FUNCTION

' One field of name=value&name=value text, decoded.
FUNCTION wnField$ (text AS STRING, name AS STRING, whenMissing AS STRING)
    DIM p AS LONG, q AS LONG, part AS STRING, eq AS LONG, k AS STRING
    p = 1
    DO WHILE p <= LEN(text)
        q = INSTR(p, text, "&"): IF q = 0 THEN q = LEN(text) + 1
        part = MID$(text, p, q - p)
        eq = INSTR(part, "=")
        IF eq THEN k = LEFT$(part, eq - 1) ELSE k = part
        IF UrlDecode$(k) = name THEN
            IF eq THEN wnField$ = UrlDecode$(MID$(part, eq + 1)) ELSE wnField$ = ""
            EXIT FUNCTION
        END IF
        p = q + 1
    LOOP
    wnField$ = whenMissing
END FUNCTION

' path with no / at the end (but "/" stays "/").
FUNCTION wnTrimSlash$ (path AS STRING)
    DIM p AS STRING
    p = path
    IF LEFT$(p, 1) <> "/" THEN p = "/" + p
    DO WHILE LEN(p) > 1 AND RIGHT$(p, 1) = "/"
        p = LEFT$(p, LEN(p) - 1)
    LOOP
    wnTrimSlash$ = p
END FUNCTION

' The rest of path under base ("/" or "/static"), starting with / or empty;
' CHR$(0) when path is not under base.
FUNCTION wnUnder$ (path AS STRING, base AS STRING)
    DIM d AS STRING
    d = UrlDecode$(path, 0)
    IF base = "/" THEN
        IF d = "/" THEN wnUnder$ = "" ELSE wnUnder$ = d
        EXIT FUNCTION
    END IF
    IF d = base THEN wnUnder$ = "": EXIT FUNCTION
    IF LEFT$(d, LEN(base) + 1) = base + "/" THEN wnUnder$ = MID$(d, LEN(base) + 1): EXIT FUNCTION
    wnUnder$ = CHR$(0)
END FUNCTION

' -1 when path matches pattern; the :name parts go to Param.
FUNCTION wnMatch% (pattern AS STRING, path AS STRING)
    DIM pat AS STRING, pp AS LONG, ap AS LONG, pq AS LONG, aq AS LONG
    DIM ps AS STRING, seg AS STRING
    wnMatch% = 0
    wngParN = 0
    pat = wnTrimSlash$(pattern)
    pp = 2: ap = 2
    IF pat = "/" THEN
        IF path = "/" THEN wnMatch% = -1
        EXIT FUNCTION
    END IF
    DO
        pq = INSTR(pp, pat, "/"): IF pq = 0 THEN pq = LEN(pat) + 1
        ps = MID$(pat, pp, pq - pp)
        IF ps = "*" AND pq > LEN(pat) THEN
            IF ap > LEN(path) THEN wnAddParam "*", "" ELSE wnAddParam "*", UrlDecode$(MID$(path, ap), 0)
            wnMatch% = -1: EXIT FUNCTION
        END IF
        IF ap > LEN(path) THEN wngParN = 0: EXIT FUNCTION
        aq = INSTR(ap, path, "/"): IF aq = 0 THEN aq = LEN(path) + 1
        seg = MID$(path, ap, aq - ap)
        IF LEFT$(ps, 1) = ":" THEN
            IF seg = "" THEN wngParN = 0: EXIT FUNCTION
            wnAddParam MID$(ps, 2), UrlDecode$(seg, 0)
        ELSEIF ps <> seg THEN
            wngParN = 0: EXIT FUNCTION
        END IF
        pp = pq + 1: ap = aq + 1
        IF pp > LEN(pat) + 1 THEN EXIT DO
    LOOP
    IF ap > LEN(path) + 1 THEN wnMatch% = -1 ELSE wngParN = 0
END FUNCTION

SUB wnAddParam (name AS STRING, value AS STRING)
    IF wngParN >= wngMaxParams THEN EXIT SUB
    wngParN = wngParN + 1
    wngParName(wngParN) = name: wngParVal(wngParN) = value
END SUB

FUNCTION wnIsHex% (h AS STRING)
    DIM i AS LONG
    wnIsHex% = 0
    IF LEN(h) <> 2 THEN EXIT FUNCTION
    FOR i = 1 TO 2
        IF INSTR("0123456789ABCDEF", MID$(h, i, 1)) = 0 THEN EXIT FUNCTION
    NEXT
    wnIsHex% = -1
END FUNCTION
