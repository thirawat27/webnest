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
' Also part of webnest (all of it comes with '$IMPORT:'webnest'):
'   pages from templates     TemplateSet "title", t$: ReplyTemplate "page.html"
'   Markdown                 ReplyHtml MarkdownHtml(post$)
'   work between requests    WebTimer "clean", 60: IF TimerDue("clean") THEN ...
'   for the internet         WebSecure, WebLimit, WebCors, WebGzip, WebLog, WebHealth
'   logins                   PasswordHash, PasswordCheck, SessionSet, SessionGet,
'                            CsrfField, CsrfCheck, SetSignedCookie, JwtMake
'   WebSockets               WebSocketRoute "/chat"
'                            IF SocketMessage("/chat") THEN SocketBroadcast SocketText
' The text helpers (webnest_text), webnest_crypto, webnest_template and
' webnest_markdown can be imported alone. More comes with modules that bring
' this one along:
'   webnest_forms            UploadSave, CheckForm, FlashAdd, Pager
'   webnest_api              RequestJson, RequestAccepts, BasicLogin, BearerToken
'   webnest_live             ReplyEvents, EventBroadcast, ReplyStream, SocketToRoom
'   webnest_jobs             WebJob "backup", "daily 02:00"
'
' Written in QBNex BASIC only, on top of _OPENHOST: HTTP/1.1, many connections at
' a time, several requests on one when the client asks for it. Text is UTF-8.
'
' Names that start with wn are the module's own and may change.
'===============================================================================

'$IMPORT:'webnest_text'
'$IMPORT:'webnest_template'
'$IMPORT:'webnest_markdown'
'$IMPORT:'webnest_crypto'

CONST wngMaxConns = 64 ' connections open at a time
CONST wngKeepConns = 48 ' none is kept for a next request when more are open
CONST wngMaxHeaders = 64 ' header lines kept of a request
CONST wngMaxParams = 16 ' :name parts of a route
' a file larger than this (4 MB) is not read whole when a part of it is asked
' for, and a part of a film to its end is as much
CONST wngLargeFile = 4194304
' an answer with more bytes is not closed at once, as its end may still wait in
' the program: Windows takes all of it, Linux and macOS tell when it is sent
' (wnPollLong)
$IF WIN THEN
    CONST wngAtOnce = 2147483647
$ELSE
    CONST wngAtOnce = 32768
$END IF
' (LINUX is true on macOS too: ask for MAC)
$IF MAC THEN
    DECLARE LIBRARY
        FUNCTION wnPeerName& ALIAS "getpeername" (BYVAL socket AS LONG, BYVAL address AS _OFFSET, BYVAL size AS _OFFSET)
        FUNCTION wnSocketOption& ALIAS "getsockopt" (BYVAL socket AS LONG, BYVAL level AS LONG, BYVAL which AS LONG, BYVAL value AS _OFFSET, BYVAL size AS _OFFSET)
    END DECLARE
$END IF

' the server
DIM SHARED wngHost AS LONG, wngPort AS LONG, wngOpen AS LONG, wngStop AS LONG, wngQuiet AS LONG
DIM SHARED wngMaxBody AS LONG, wngTimeout AS DOUBLE, wngServed AS LONG
DIM SHARED wngFilesAt AS STRING, wngFilesDir AS STRING

' the connections: handle, bytes read, when it opened, bytes the request
' needs, -1 when it is refused and only read empty, when bytes came last
DIM SHARED wngConn(1 TO 64) AS LONG, wngBuf(1 TO 64) AS STRING
DIM SHARED wngSince(1 TO 64) AS DOUBLE, wngNeed(1 TO 64) AS LONG
DIM SHARED wngRefused(1 TO 64) AS LONG, wngLast(1 TO 64) AS DOUBLE
' how many bytes are in wngBuf (LEN of an array element copies it), -1 when
' some of them were not looked at yet, -1 when it had an answer and waits for
' the next request; the last connection in use, how many are
DIM SHARED wngHave(1 TO 64) AS LONG, wngLook(1 TO 64) AS LONG, wngKept(1 TO 64) AS LONG
DIM SHARED wngTop AS LONG, wngUsed AS LONG
' which connection came first: 1, 2, 3 ... as they are taken
DIM SHARED wngOrder(1 TO 64) AS DOUBLE, wngTaken AS DOUBLE
' seconds a connection waits for a next request, -1 when the one of this answer
' does
DIM SHARED wngKeepTime AS DOUBLE, wngKeepNow AS LONG

' the turn: when it began (TIMER), -1 when the sockets come before the requests
DIM SHARED wngBusyAt AS DOUBLE, wngNow AS DOUBLE, wngSockFirst AS LONG

' the request being answered
DIM SHARED wngCur AS LONG, wngHandle AS LONG, wngReplied AS LONG
DIM SHARED wngMethod AS STRING, wngTarget AS STRING, wngPath AS STRING, wngQuery AS STRING
DIM SHARED wngBody AS STRING, wngVersion AS STRING, wngClient AS STRING
DIM SHARED wngHdrN AS LONG, wngHdrName(1 TO 64) AS STRING, wngHdrVal(1 TO 64) AS STRING
DIM SHARED wngParN AS LONG, wngParName(1 TO 16) AS STRING, wngParVal(1 TO 16) AS STRING

' the answer being made: status, extra header lines
DIM SHARED wngStatus AS LONG, wngOutHeaders AS STRING

' WebSockets: the routes that take them; the sockets: state (0 free, 1 open,
' 2 closing, 3 ended), connection, id, path, bytes read, the message being
' joined from fragments, when closing began, the close code, where the next
' frame starts in the bytes read, -1 when whole frames may be left there,
' when bytes went over it last, when it was read last
CONST wngMaxSockets = 256
DIM SHARED wngWsN AS LONG, wngWsRoute(1 TO 32) AS STRING, wngWsAnyOrigin(1 TO 32) AS LONG
DIM SHARED wngSkState(1 TO 256) AS LONG, wngSkConn(1 TO 256) AS LONG, wngSkId(1 TO 256) AS LONG
DIM SHARED wngSkPath(1 TO 256) AS STRING, wngSkBuf(1 TO 256) AS STRING, wngSkFrag(1 TO 256) AS STRING
DIM SHARED wngSkFragOp(1 TO 256) AS LONG, wngSkSince(1 TO 256) AS DOUBLE, wngSkCode(1 TO 256) AS LONG
DIM SHARED wngSkPos(1 TO 256) AS LONG, wngSkMore(1 TO 256) AS LONG
DIM SHARED wngSkPart(1 TO 256) AS STRING, wngSkAt(1 TO 256) AS LONG
DIM SHARED wngSkLast(1 TO 256) AS DOUBLE, wngSkRead(1 TO 256) AS DOUBLE
DIM SHARED wngSkLastId AS LONG, wngSkNext AS LONG, wngSkMax AS LONG
DIM SHARED wngSkTop AS LONG ' the last place in use

' the socket event being answered: kind (0 none, 1 opened, 2 message,
' 3 closed), socket id, path, message, binary, close code
DIM SHARED wngEvKind AS LONG, wngEvId AS LONG, wngEvPath AS STRING, wngEvText AS STRING
DIM SHARED wngEvBinary AS LONG, wngEvCode AS LONG

' sessions: id, last use (Unix seconds), values; the session of the request
REDIM SHARED wngSesId(1 TO 16) AS STRING, wngSesSeen(1 TO 16) AS DOUBLE, wngSesData(1 TO 16) AS STRING
DIM SHARED wngSesN AS LONG, wngSesCur AS LONG, wngSesAge AS LONG, wngSecret AS STRING
CONST wngMaxSessions = 10000

' the settings: body limits of single paths, headers of every answer, files
DIM SHARED wngMbN AS LONG, wngMbPath(1 TO 16) AS STRING, wngMbMax(1 TO 16) AS LONG
DIM SHARED wngAllN AS LONG, wngAllName(1 TO 32) AS STRING, wngAllVal(1 TO 32) AS STRING
DIM SHARED wngSecure AS LONG, wngFilesAge AS LONG, wngZipMin AS LONG, wngProxy AS LONG
DIM SHARED wngErrN AS LONG, wngErrStatus(1 TO 32) AS LONG, wngErrFile(1 TO 32) AS STRING
DIM SHARED wngLogFile AS STRING, wngLogLong AS LONG, wngLogLines AS STRING, wngLogAt AS DOUBLE
DIM SHARED wngHealthAt AS STRING, wngMetricsAt AS STRING
DIM SHARED wngMethodsOn AS LONG, wngFinal AS LONG, wngFinalEnd AS DOUBLE

' what is checked before the loop sees a request: -1 when anything is; CORS
' and the limits of requests
DIM SHARED wngBefore AS LONG
DIM SHARED wngCorsFrom AS STRING, wngCorsLogin AS LONG, wngCorsVerbs AS STRING, wngCorsHeads AS STRING, wngCorsAge AS LONG
DIM SHARED wngLimN AS LONG, wngLimPath(1 TO 8) AS STRING, wngLimMax(1 TO 8) AS LONG, wngLimSecs(1 TO 8) AS LONG

' counts by key (an address, a name): the key, when its time ends (Unix
' seconds), the count
CONST wngMaxKeys = 4096
REDIM SHARED wngRtKey(1 TO 1) AS STRING, wngRtEnd(1 TO 1) AS DOUBLE, wngRtN(1 TO 1) AS LONG

' more of the request being answered: the group of the routes, the methods its
' path has, what goes in Vary, the user of BasicLogin
DIM SHARED wngGroup AS STRING, wngAllowed AS STRING, wngVary AS STRING, wngUser AS STRING

' the parts of its form: -1 once read, name, file name, type, where it is in
' the body, -1 for a file
DIM SHARED wngPtRead AS LONG, wngPtN AS LONG
REDIM SHARED wngPtField(1 TO 16) AS STRING, wngPtName(1 TO 16) AS STRING, wngPtType(1 TO 16) AS STRING
REDIM SHARED wngPtAt(1 TO 16) AS LONG, wngPtLen(1 TO 16) AS LONG, wngPtIsFile(1 TO 16) AS LONG
CONST wngMaxParts = 1000

' answers that go on after their turn: connection, id, path, kind (1 chunks,
' 2 bytes until it closes, 3 events, 4 a long answer on its way), when bytes
' went over it last, bytes sent, when it has to end
CONST wngMaxStreams = 256
DIM SHARED wngStConn(1 TO 256) AS LONG, wngStId(1 TO 256) AS LONG, wngStPath(1 TO 256) AS STRING
DIM SHARED wngStKind(1 TO 256) AS LONG, wngStLast(1 TO 256) AS DOUBLE, wngStSent(1 TO 256) AS DOUBLE
DIM SHARED wngStSince(1 TO 256) AS DOUBLE, wngStLong(1 TO 256) AS DOUBLE
DIM SHARED wngStN AS LONG, wngStPoll AS DOUBLE
' the long answers on their way: how many, how Linux names the connection in its
' list, -1 when it was seen with all sent; when the list was read, how long it took
DIM SHARED wngLongN AS LONG, wngStKey(1 TO 256) AS STRING, wngStEmpty(1 TO 256) AS LONG
DIM SHARED wngLongAt AS DOUBLE, wngLongTook AS DOUBLE

' the timers: name, seconds, when it is due (Unix seconds), times left (-1
' always); the timer of this turn, -1 when the last turn was one
DIM SHARED wngTmN AS LONG, wngTmName(1 TO 32) AS STRING, wngTmEvery(1 TO 32) AS DOUBLE
DIM SHARED wngTmDue(1 TO 32) AS DOUBLE, wngTmLeft(1 TO 32) AS LONG
DIM SHARED wngTmNow AS STRING, wngTmTurn AS LONG

' counts the requests and events that began, so that the modules on top
' of this one know a new turn from the one before
DIM SHARED wngTurns AS LONG

' more of the sockets: rooms, values, -1 when a ping has no answer yet, when
' the last bytes came; seconds of quiet before a ping
DIM SHARED wngSkRooms(1 TO 256) AS STRING, wngSkVals(1 TO 256) AS STRING
DIM SHARED wngSkPing(1 TO 256) AS LONG, wngSkHeard(1 TO 256) AS DOUBLE, wngSkAlive AS DOUBLE

' the file of the sessions: 1 when only the times changed, 2 when a value did,
' when it was written last, how long that took
DIM SHARED wngSfFile AS STRING, wngSfDirty AS LONG, wngSfAt AS DOUBLE, wngSfTook AS DOUBLE

' the counts of WebMetrics
DIM SHARED wngCount(100 TO 599) AS LONG, wngBytes AS DOUBLE, wngStarted AS DOUBLE
DIM SHARED wngDate AS STRING, wngDateAt AS DOUBLE

wngMaxBody = 8388608
wngTimeout = 10
wngKeepTime = 5
wngSkMax = 1048576
wngSesAge = 86400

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
    wngFinal = 0: wngBytes = 0: wngStarted = Date_Now
    ERASE wngCount
    IF NOT wngQuiet THEN PRINT "webnest: http://localhost:" + LTRIM$(STR$(port)) + "/"
END SUB

' Waits for the next request and gives -1 when it is there; 0 once WebStop
' was called (after the request being answered). The loop of a server:
'   DO WHILE WebOpen ... LOOP
FUNCTION WebOpen%
    DO
        IF WebPoll THEN WebOpen% = -1: EXIT FUNCTION
        IF NOT wngOpen THEN WebOpen% = 0: EXIT FUNCTION
        wnPause
    LOOP
END FUNCTION

' -1 when a request is there now or comes within seconds, else 0: for a loop
' that does something else too, without a _DELAY of its own.
FUNCTION WebWait% (seconds AS DOUBLE)
    DIM t AS DOUBLE
    t = TIMER(.001)
    DO
        IF WebPoll THEN WebWait% = -1: EXIT FUNCTION
        IF NOT wngOpen OR wnSince#(t) >= seconds THEN WebWait% = 0: EXIT FUNCTION
        wnPause
    LOOP
END FUNCTION

' Like WebOpen but never waits: -1 when a request is there now, else 0. For
' a program that does something else too, such as a formkit window:
'   DO WHILE FormOpen
'       IF WebPoll THEN ... the routes ...
'       ... the widgets ...
'   LOOP
FUNCTION WebPoll%
    WebPoll% = 0
    wnFinish
    wngEvKind = 0
    IF NOT wngOpen THEN EXIT FUNCTION
    IF wngStop THEN WebClose: EXIT FUNCTION
    wngNow = TIMER(.001)
    IF wngSfDirty THEN wnSessionsDue
    IF wngStN THEN wnPollStreams
    IF wngLongN THEN wnPollLong
    IF wngFinal THEN
        IF wnAllDone THEN WebClose: EXIT FUNCTION
    ELSE
        wnAccept
    END IF
    ' a timer comes before the rest, but never twice running, so that a slow one
    ' cannot hold up the requests
    IF wngTmN > 0 AND NOT wngTmTurn THEN
        IF wnPollTimers THEN WebPoll% = -1: EXIT FUNCTION
    END IF
    wngTmTurn = 0
    ' requests and socket events take turns, so many of one never hold up the
    ' other
    IF wngSockFirst THEN
        IF wnPollSockets THEN WebPoll% = -1: EXIT FUNCTION
        IF wnPollRequests THEN WebPoll% = -1: EXIT FUNCTION
    ELSE
        IF wnPollRequests THEN WebPoll% = -1: EXIT FUNCTION
        IF wnPollSockets THEN WebPoll% = -1: EXIT FUNCTION
    END IF
    IF wngLogLines <> "" THEN wnLogWrite
END FUNCTION

' Ends the server in an orderly way: no new connections; requests on their
' way are answered and long answers go out whole, for at most seconds; the
' sockets and events are closed (1001, going away). WebOpen gives 0 after it.
SUB WebShutdown (OPTIONAL seconds AS DOUBLE = 10)
    DIM i AS LONG
    IF NOT wngOpen OR wngFinal THEN EXIT SUB
    wngFinal = -1: wngFinalEnd = Date_Now + seconds * 1000
    CLOSE wngHost: wngHost = 0
    FOR i = 1 TO wngMaxSockets
        IF wngSkState(i) = 1 THEN SocketClose wngSkId(i), 1001
    NEXT
    FOR i = 1 TO wngMaxStreams
        IF wngStKind(i) = 3 THEN wnStreamDrop i
    NEXT
END SUB

' Ends the server after the request being answered: WebOpen gives 0.
SUB WebStop
    wngStop = -1
END SUB

' Closes the server and every connection at once (WebSockets with 1001,
' going away).
SUB WebClose
    DIM i AS LONG
    wnFinish
    FOR i = 1 TO wngMaxConns
        wnDrop i
    NEXT
    FOR i = 1 TO wngMaxSockets
        IF wngSkState(i) = 1 THEN wnSockFrame i, 8, wnCloseBody$(1001, "")
        IF wngSkState(i) THEN wnSockDrop i
        wngSkState(i) = 0
    NEXT
    FOR i = 1 TO wngMaxStreams
        IF wngStKind(i) THEN wnStreamDrop i
    NEXT
    IF wngHost THEN CLOSE wngHost
    wngHost = 0: wngOpen = 0: wngStop = 0: wngFinal = 0
    wnLogWrite
    IF wngSfDirty THEN wnSessionsWrite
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
' With pattern (as in Route), only those to such a path: files are larger than
' forms. WebMaxBody 50000000, "/upload"
SUB WebMaxBody (bytes AS LONG, OPTIONAL pattern AS STRING = "")
    DIM i AS LONG
    IF pattern = "" THEN wngMaxBody = bytes: EXIT SUB
    FOR i = 1 TO wngMbN
        IF wngMbPath(i) = pattern THEN wngMbMax(i) = bytes: EXIT SUB
    NEXT
    IF wngMbN >= 16 THEN EXIT SUB
    wngMbN = wngMbN + 1
    wngMbPath(wngMbN) = pattern: wngMbMax(wngMbN) = bytes
END SUB

' A connection that has not sent its whole request after seconds is closed
' (default 10).
SUB WebTimeout (seconds AS DOUBLE)
    wngTimeout = seconds
END SUB

' How long a connection stays open after an answer for the next request, when the
' client asks for it (Connection: keep-alive), as browsers do: that saves the
' time of a new connection. 5 seconds unless set; 0 closes it after each answer.
SUB WebKeepAlive (seconds AS DOUBLE)
    wngKeepTime = seconds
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
    DIM m AS STRING, pat AS STRING
    Route% = 0
    IF wngCur = 0 OR wngReplied THEN EXIT FUNCTION
    m = verb
    IF m <> wngMethod THEN m = UCASE$(m)
    IF wngGroup <> "" THEN pat = wngGroup + wnTrimSlash$(pattern) ELSE pat = pattern
    IF m <> "*" AND m <> wngMethod THEN
        IF NOT (m = "GET" AND wngMethod = "HEAD") THEN
            IF wngMethodsOn THEN
                IF wnLike(pat, wngPath) THEN wnAllow m
            END IF
            EXIT FUNCTION
        END IF
    END IF
    IF wnMatch(pat, wngPath) THEN Route% = -1
END FUNCTION

' -1 when the path is prefix or under it. The patterns of the Routes after it
' then go on from there, until the next RouteGroup or request:
'   IF RouteGroup("/admin") THEN
'       IF SessionGet("user") = "" THEN Redirect "/login"
'       IF Route("GET", "/users") THEN ...      it is /admin/users
'   END IF
' prefix may have :name parts. RouteGroup("") ends the group.
FUNCTION RouteGroup% (prefix AS STRING)
    DIM base AS STRING
    RouteGroup% = 0
    wngGroup = ""
    IF wngCur = 0 OR wngReplied THEN EXIT FUNCTION
    base = wnTrimSlash$(prefix)
    IF base = "/" THEN RouteGroup% = -1: EXIT FUNCTION
    IF wnMatch(base + "/*", wngPath) THEN wngGroup = base: RouteGroup% = -1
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
' decoded; whenMissing when it is not there. VAL of text from outside can stop
' the program: VAL("&H" and 17 digits) is an Overflow error.
FUNCTION QueryField$ (name AS STRING, OPTIONAL whenMissing AS STRING = "")
    QueryField$ = wnField$(wngQuery, name, whenMissing)
END FUNCTION

' A field of a form sent with POST (application/x-www-form-urlencoded, or
' multipart/form-data as forms with files are), decoded; whenMissing when it
' is not there.
FUNCTION FormField$ (name AS STRING, OPTIONAL whenMissing AS STRING = "")
    DIM i AS LONG
    IF wnIsMultipart THEN
        i = wnPart&(name, 0, 1)
        IF i THEN FormField$ = MID$(wngBody, wngPtAt(i), wngPtLen(i)) ELSE FormField$ = whenMissing
    ELSE
        FormField$ = wnField$(wngBody, name, whenMissing)
    END IF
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
            IF LEFT$(part, eq - 1) = name THEN Cookie$ = UrlDecode$(MID$(part, eq + 1), 0): EXIT FUNCTION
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

' Answers with a whole web page around body, which is HTML: the title (text), the
' character set, a width that suits phones, and plain letters. css is added to that:
'   ReplyPage "Shop", "<h1>Hello</h1>", "h1{color:green}"
SUB ReplyPage (title AS STRING, body AS STRING, OPTIONAL css AS STRING = "")
    DIM s AS STRING
    s = "<!DOCTYPE html>" + CHR$(10) + "<html><head><meta charset='utf-8'><meta name='viewport' content='width=device-width, initial-scale=1'>"
    s = s + "<title>" + HtmlText$(title) + "</title><style>body{font-family:system-ui,sans-serif;line-height:1.5;overflow-wrap:anywhere;max-width:42rem;margin:2rem auto;padding:0 1rem}"
    ReplyHtml s + css + "</style></head>" + CHR$(10) + "<body>" + body + "</body></html>" + CHR$(10)
END SUB

' Answers with JSON text (application/json):
'   ReplyJson "{" + JsonField("name", n$) + "," + JsonPair("ok", "true") + "}"
' gives {"name":"Ann","ok":true}. JsonField is for text, JsonPair for the rest.
SUB ReplyJson (json AS STRING)
    wnSend "application/json; charset=utf-8", json
END SUB

' Answers with a file; its type comes from its extension. A file that is not
' there is answered 404, one that cannot be read now (another program has it
' locked) 503.
' The answer has an ETag, so a browser that has the file already is answered
' 304, and a part of it can be asked for (Range), as players of videos do. A
' file above 4 MB has no ETag and is never packed; only the part that is asked
' for is read.
SUB ReplyFile (file AS STRING)
    DIM data AS STRING, size AS DOUBLE
    IF wngCur = 0 OR wngReplied THEN EXIT SUB
    IF NOT _FILEEXISTS(file) THEN ReplyStatus 404: EXIT SUB
    IF NOT wnReadPart(file, 0, -1, data, size) THEN ReplyStatus 503: EXIT SUB
    IF size > wngLargeFile THEN wnSendLarge file, size ELSE wnSendData MimeType$(file), data
END SUB

' Answers with a file that the browser saves as name (the name of the file
' when it is left out; Thai and other letters work) instead of showing it.
SUB ReplyDownload (file AS STRING, OPTIONAL name AS STRING = "")
    DIM n AS STRING, i AS LONG, a AS LONG, plain AS STRING
    IF NOT _FILEEXISTS(file) THEN ReplyStatus 404: EXIT SUB
    n = name
    IF n = "" THEN n = file
    n = wnSafeName$(n)
    ' the name in ASCII for old programs, and as it is (RFC 6266 and 8187)
    FOR i = 1 TO LEN(n)
        a = ASC(n, i)
        IF a < 128 THEN
            IF a = 37 THEN plain = plain + "_" ELSE plain = plain + CHR$(a)
        ELSEIF a >= 192 THEN
            plain = plain + "_"
        END IF
    NEXT
    SetHeader "Content-Disposition", "attachment; filename=" + CHR$(34) + plain + CHR$(34) + "; filename*=UTF-8''" + UrlEncode$(n)
    ReplyFile file
END SUB

' Answers with the page of a template file (see Template): its values come
' from TemplateSet, TemplateRow and TemplateField. A file that is not there
' (or cannot be read) is answered 500.
SUB ReplyTemplate (file AS STRING)
    DIM page AS STRING
    page = Template$(file)
    IF page = "" AND wnTLoad(file) = 0 THEN ReplyStatus 500, "Template not found: " + file: EXIT SUB
    wnSend "text/html; charset=utf-8", page
END SUB

' Answers with status and its text as the page: ReplyStatus 404, or
' ReplyStatus 403, "Members only".
SUB ReplyStatus (status AS LONG, OPTIONAL text AS STRING = "")
    DIM t AS STRING
    t = text
    wngStatus = status
    IF t = "" THEN
        IF wngErrN THEN
            IF wnErrorPage(status) THEN EXIT SUB
        END IF
        t = LTRIM$(STR$(status)) + " " + StatusText$(status)
    END IF
    wnSend "text/plain; charset=utf-8", t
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
' Line ends in it are left out: a value that came from the browser must not
' start a header of its own.
SUB SetHeader (name AS STRING, value AS STRING)
    wngOutHeaders = wngOutHeaders + wnOneLine$(name + ": " + value) + CHR$(13) + CHR$(10)
END SUB

' A cookie the browser keeps and sends back (Cookie). maxAge in seconds; 0
' keeps it until the browser closes, -1 removes it. Behind a proxy that says
' the browser used https (X-Forwarded-Proto) the cookie is Secure.
SUB SetCookie (name AS STRING, value AS STRING, OPTIONAL maxAge AS LONG = 0)
    DIM c AS STRING
    c = name + "=" + UrlEncode$(value) + "; Path=/; HttpOnly; SameSite=Lax"
    IF maxAge > 0 THEN c = c + "; Max-Age=" + LTRIM$(STR$(maxAge))
    IF maxAge < 0 THEN c = c + "; Max-Age=0"
    IF LEFT$(LCASE$(RequestHeader$("x-forwarded-proto")), 5) = "https" THEN c = c + "; Secure"
    SetHeader "Set-Cookie", c
END SUB

' -1 once the request has its answer.
FUNCTION Replied%
    Replied% = wngReplied
END FUNCTION

'-------------------------------------------------------------------------------
' Signed cookies, sessions and forms
'-------------------------------------------------------------------------------

' The key that signs cookies and sessions. Without it, a random key is made
' when the server first needs one, so they last until the program ends; set
' one (32 random bytes or more, kept secret) for them to outlive a restart.
SUB WebSecret (secret AS STRING)
    wngSecret = secret
END SUB

' A cookie with a signature: SignedCookie gives value back only when nobody
' changed it, and only for maxAge seconds (0 until the browser closes). The
' browser can read the value, so keep secrets out of it.
SUB SetSignedCookie (name AS STRING, value AS STRING, OPTIONAL maxAge AS LONG = 0)
    DIM body AS STRING, ends AS _INTEGER64
    ' rounded up: a cookie for 1 second is not gone after a part of it
    IF maxAge > 0 THEN ends = -INT(-Date_Now / 1000) + maxAge
    body = Base64_Encode$(value, -1) + "." + LTRIM$(STR$(ends))
    SetCookie name, body + "." + Base64_Encode$(wnHmac$(wnSecret$, name + "=" + body), -1), maxAge
END SUB

' The value of a cookie of SetSignedCookie; "" when it is missing, changed,
' signed with another key or too old.
FUNCTION SignedCookie$ (name AS STRING)
    DIM c AS STRING, p1 AS LONG, p2 AS LONG, body AS STRING, ends AS DOUBLE
    SignedCookie$ = ""
    c = Cookie$(name)
    p2 = _INSTRREV(c, "."): IF p2 < 2 THEN EXIT FUNCTION
    body = LEFT$(c, p2 - 1)
    p1 = _INSTRREV(body, "."): IF p1 = 0 THEN EXIT FUNCTION
    IF NOT SafeEqual%(MID$(c, p2 + 1), Base64_Encode$(wnHmac$(wnSecret$, name + "=" + body), -1)) THEN EXIT FUNCTION
    ends = VAL(MID$(body, p1 + 1))
    IF ends > 0 AND ends <= wnUnixTime&& THEN EXIT FUNCTION
    SignedCookie$ = Base64_Decode$(LEFT$(body, p1 - 1))
END FUNCTION

' Finds the session of the browser that sent the request, or starts a new
' one (a random id in a signed cookie). SessionSet does it by itself.
SUB SessionStart
    IF wngSesCur = 0 THEN wngSesCur = wnSessionFind&
    IF wngSesCur = 0 THEN wngSesCur = wnSessionNew&
END SUB

' A value of the session: SessionGet("user"); "" when there is none. It
' never starts a session.
FUNCTION SessionGet$ (name AS STRING)
    IF wngSesCur = 0 THEN wngSesCur = wnSessionFind&
    IF wngSesCur = 0 THEN SessionGet$ = "": EXIT FUNCTION
    SessionGet$ = wnBagGet$(wngSesData(wngSesCur), name)
END FUNCTION

' Keeps a value in the session (starting one when needed); "" removes it.
' The values stay on the server; the browser has only the id.
SUB SessionSet (name AS STRING, value AS STRING)
    SessionStart
    wngSesData(wngSesCur) = wnBagSet$(wngSesData(wngSesCur), name, value)
    wngSfDirty = 2
END SUB

' Ends the session: its values are gone and the browser forgets its cookie.
' Logging out.
SUB SessionEnd
    DIM i AS LONG
    IF wngSesCur = 0 THEN wngSesCur = wnSessionFind&
    IF wngSesCur THEN
        i = wngSesCur: wngSesCur = 0
        wnSessionDrop i
    END IF
    SetCookie "wn_session", "", -1
END SUB

' Gives the session a new id and keeps its values: call it when someone logs
' in, so an id somebody else knew before is worth nothing after.
SUB SessionRenew
    SessionStart
    wngSesId(wngSesCur) = RandomToken$: wngSfDirty = 2
    SetSignedCookie "wn_session", wngSesId(wngSesCur)
END SUB

' Keeps the sessions in file too, so that they are there again when the
' program starts the next time. Call it before the loop, after WebSecret with
' the same key each time: the cookies of another key are worth nothing. The
' file is written a second after a change at most, and by WebClose. Whoever
' can read it can read the values: keep it out of the folder of WebFiles.
SUB SessionFile (file AS STRING)
    IF wngSfDirty THEN wnSessionsWrite
    wngSfFile = file: wngSfDirty = 0: wngSfAt = 0: wngSfTook = 0
    IF file <> "" THEN wnSessionsRead
END SUB

' A session nobody used for seconds ends (default 86400, a day).
SUB SessionMaxAge (seconds AS LONG)
    wngSesAge = seconds
END SUB

' The token of the session that a form sends back to prove it came from
' this site (CsrfField puts it in a form; CsrfCheck checks it).
FUNCTION CsrfToken$
    DIM t AS STRING
    t = SessionGet$("_csrf")
    IF t = "" THEN t = RandomToken$: SessionSet "_csrf", t
    CsrfToken$ = t
END FUNCTION

' A hidden field with the token, for inside a <form>:
'   <form method="post">{{{csrf}}} ...      TemplateSet "csrf", CsrfField
FUNCTION CsrfField$
    DIM q AS STRING
    q = CHR$(34)
    CsrfField$ = "<input type=" + q + "hidden" + q + " name=" + q + "csrf" + q + " value=" + q + CsrfToken$ + q + ">"
END FUNCTION

' -1 when the request sent the token of its session: the form field csrf,
' or the header X-CSRF-Token. Check it before a POST changes anything:
'   IF NOT CsrfCheck THEN ReplyStatus 403: ...
FUNCTION CsrfCheck%
    DIM t AS STRING, sent AS STRING
    t = SessionGet$("_csrf")
    sent = FormField$("csrf")
    IF sent = "" THEN sent = RequestHeader$("x-csrf-token")
    CsrfCheck% = 0
    IF t <> "" THEN CsrfCheck% = SafeEqual%(sent, t)
END FUNCTION

'-------------------------------------------------------------------------------
' WebSockets
'-------------------------------------------------------------------------------

' WebSocket connections to paths like pattern (as in Route) are taken: they
' stay open and come to the loop as SocketOpened, SocketMessage and
' SocketClosed. A page of another site may not open them, unless anyOrigin.
SUB WebSocketRoute (pattern AS STRING, OPTIONAL anyOrigin AS LONG = 0)
    IF wngWsN >= 32 THEN EXIT SUB
    wngWsN = wngWsN + 1
    wngWsRoute(wngWsN) = pattern: wngWsAnyOrigin(wngWsN) = anyOrigin
END SUB

' -1 when a socket just opened (on a path like pattern; any when ""). The
' request that opened it is the request now: Cookie, QueryField, SessionGet
' and Param work. SocketClose refuses it.
FUNCTION SocketOpened% (OPTIONAL pattern AS STRING = "")
    SocketOpened% = wnEvent(1, pattern)
END FUNCTION

' -1 when a socket sent a message (SocketText).
FUNCTION SocketMessage% (OPTIONAL pattern AS STRING = "")
    SocketMessage% = wnEvent(2, pattern)
END FUNCTION

' -1 when a socket closed, from either side (SocketCloseCode says how).
FUNCTION SocketClosed% (OPTIONAL pattern AS STRING = "")
    SocketClosed% = wnEvent(3, pattern)
END FUNCTION

' The id of the socket of SocketOpened, SocketMessage or SocketClosed.
FUNCTION SocketId&
    SocketId& = wngEvId
END FUNCTION

' The message of SocketMessage: text (UTF-8) or bytes (SocketBinary).
FUNCTION SocketText$
    SocketText$ = wngEvText
END FUNCTION

' -1 when the message was binary.
FUNCTION SocketBinary%
    SocketBinary% = wngEvBinary
END FUNCTION

' The path of socket id (of the event when id is 0): /chat
FUNCTION SocketPath$ (OPTIONAL id AS LONG = 0)
    DIM i AS LONG
    IF id = 0 THEN SocketPath$ = wngEvPath: EXIT FUNCTION
    i = wnSockSlot(id)
    IF i THEN SocketPath$ = wngSkPath(i) ELSE SocketPath$ = ""
END FUNCTION

' How the socket of SocketClosed ended: 1000 normal, 1001 going away, 1006
' cut off, 1009 message too large, ...
FUNCTION SocketCloseCode&
    SocketCloseCode& = wngEvCode
END FUNCTION

' Sends text to socket id (nothing when it is not open). Bytes that are not
' UTF-8 go as U+FFFD: a browser would cut the connection.
SUB SocketSend (id AS LONG, text AS STRING)
    DIM i AS LONG
    i = wnSockSlot(id)
    IF i THEN
        IF wngSkState(i) = 1 THEN wnSockFrame i, 1, wnUtf8$(text)
    END IF
END SUB

' Sends bytes to socket id as a binary message.
SUB SocketSendBinary (id AS LONG, bytes AS STRING)
    DIM i AS LONG
    i = wnSockSlot(id)
    IF i THEN
        IF wngSkState(i) = 1 THEN wnSockFrame i, 2, bytes
    END IF
END SUB

' Sends text to every open socket (on a path like pattern; all when ""), as
' SocketSend does.
SUB SocketBroadcast (text AS STRING, OPTIONAL pattern AS STRING = "")
    DIM i AS LONG, t AS STRING
    t = wnUtf8$(text)
    FOR i = 1 TO wngSkTop
        IF wngSkState(i) = 1 THEN
            IF pattern = "" THEN
                wnSockFrame i, 1, t
            ELSEIF wnLike(pattern, wngSkPath(i)) THEN
                wnSockFrame i, 1, t
            END IF
        END IF
    NEXT
END SUB

' Closes socket id with code (1000, normal) and reason; SocketClosed comes
' when the other side has answered.
SUB SocketClose (id AS LONG, OPTIONAL code AS LONG = 1000, OPTIONAL reason AS STRING = "")
    DIM i AS LONG
    i = wnSockSlot(id)
    IF i = 0 THEN EXIT SUB
    IF wngSkState(i) <> 1 THEN EXIT SUB
    wnSockFrame i, 8, wnCloseBody$(code, reason)
    wngSkState(i) = 2: wngSkCode(i) = code: wngSkSince(i) = TIMER(.001)
END SUB

' How many sockets are open (on a path like pattern; all when "").
FUNCTION SocketCount& (OPTIONAL pattern AS STRING = "")
    DIM i AS LONG, n AS LONG
    FOR i = 1 TO wngSkTop
        IF wngSkState(i) = 1 THEN
            IF pattern = "" THEN
                n = n + 1
            ELSEIF wnLike(pattern, wngSkPath(i)) THEN
                n = n + 1
            END IF
        END IF
    NEXT
    SocketCount& = n
END FUNCTION

' A socket that sends a larger message is closed with 1009 (default 1 MB).
SUB SocketMaxMessage (bytes AS LONG)
    wngSkMax = bytes
END SUB

'-------------------------------------------------------------------------------
' Headers, caches and pages of errors
'-------------------------------------------------------------------------------

' A header line of every answer from now on, unless the answer has one of that
' name from SetHeader; value "" takes it away.
SUB WebHeader (name AS STRING, value AS STRING)
    DIM i AS LONG, n AS STRING
    n = wnOneLine$(name)
    FOR i = 1 TO wngAllN
        IF LCASE$(wngAllName(i)) = LCASE$(n) THEN EXIT FOR
    NEXT
    IF value = "" THEN
        IF i > wngAllN THEN EXIT SUB
        wngAllName(i) = wngAllName(wngAllN): wngAllVal(i) = wngAllVal(wngAllN)
        wngAllN = wngAllN - 1
        EXIT SUB
    END IF
    IF i > 32 THEN EXIT SUB
    IF i > wngAllN THEN wngAllN = i
    wngAllName(i) = n: wngAllVal(i) = wnOneLine$(value)
END SUB

' The headers that make browsers careful with every page: no guessing of
' types, no showing inside pages of others, less in Referer, and https only
' once it was used. policy is a Content-Security-Policy, such as
' "default-src 'self'", which also stops scripts and styles inside the HTML.
SUB WebSecure (OPTIONAL policy AS STRING = "")
    WebHeader "X-Content-Type-Options", "nosniff"
    WebHeader "X-Frame-Options", "DENY"
    WebHeader "Referrer-Policy", "strict-origin-when-cross-origin"
    WebHeader "Cross-Origin-Opener-Policy", "same-origin"
    WebHeader "Content-Security-Policy", policy
    wngSecure = -1
END SUB

' Browsers and proxies may keep the files of WebFiles for seconds without
' asking again (0, the default: they ask, and get 304 when nothing changed).
SUB WebFilesCache (seconds AS LONG)
    wngFilesAge = seconds
END SUB

' How long the browser may keep the next answer: seconds, for this reader
' only, or for everybody when shared is -1; 0 never.
SUB SetCache (seconds AS LONG, OPTIONAL shared AS LONG = 0)
    IF seconds <= 0 THEN
        SetHeader "Cache-Control", "no-store"
    ELSEIF shared THEN
        SetHeader "Cache-Control", "public, max-age=" + LTRIM$(STR$(seconds))
    ELSE
        SetHeader "Cache-Control", "private, max-age=" + LTRIM$(STR$(seconds))
    END IF
END SUB

' Marks the answer with a version, and answers 304 (nothing changed) and gives
' -1 when the browser has that version already. tag is any text that changes
' with the page, changed the time of the change (as Date_Now gives it); one
' of them is enough.
'   IF Route("GET", "/news") THEN
'       IF NOT NotModified("news" + STR$(version)) THEN ReplyHtml news$
'   END IF
FUNCTION NotModified% (tag AS STRING, OPTIONAL changed AS DOUBLE = 0)
    DIM t AS STRING, h AS STRING, same AS LONG, since AS DOUBLE
    NotModified% = 0
    IF wngCur = 0 OR wngReplied THEN EXIT FUNCTION
    IF tag <> "" THEN
        t = CHR$(34) + LEFT$(Hash_Sha1$(tag), 20) + CHR$(34)
        SetHeader "ETag", "W/" + t
    END IF
    IF changed > 0 THEN SetHeader "Last-Modified", wnHttpDate$(changed)
    IF wngMethod <> "GET" AND wngMethod <> "HEAD" THEN EXIT FUNCTION
    h = wnAllHeaders$("if-none-match")
    IF h <> "" THEN
        same = wnHasTag(h, t, -1)
    ELSEIF changed > 0 THEN
        since = wnHttpTime#(RequestHeader$("if-modified-since"))
        same = (since > 0 AND INT(changed / 1000) * 1000 <= since)
    END IF
    IF same THEN ReplyStatus 304: NotModified% = -1
END FUNCTION

' Sends pages, scripts and other text of minBytes or more packed (gzip) to
' the browsers that take it, which is nearly all. WebGzip 0 turns it off
' again (the default).
SUB WebGzip (OPTIONAL minBytes AS LONG = 1024)
    wngZipMin = minBytes
END SUB

' A template file for the answers with status that have no text of their own
' (ReplyStatus 404, and the 404 of a request nothing answered); status 0 is
' for all others from 400 up. {{status}} and {{message}} are 404 and Not Found.
SUB WebErrorPage (status AS LONG, file AS STRING)
    DIM i AS LONG
    FOR i = 1 TO wngErrN
        IF wngErrStatus(i) = status THEN wngErrFile(i) = file: EXIT SUB
    NEXT
    IF wngErrN >= 32 THEN EXIT SUB
    wngErrN = wngErrN + 1
    wngErrStatus(wngErrN) = status: wngErrFile(wngErrN) = file
END SUB

'-------------------------------------------------------------------------------
' Before the loop: other sites, limits, health; and the log
'-------------------------------------------------------------------------------

' Lets pages of other sites use this server from their scripts (CORS). from is
' "*" for all, or their origins: "https://a.com, https://b.com". With login
' their cookies come along, which needs origins by name. The question a
' browser asks before (OPTIONS) is answered without a turn of the loop.
' verbs and headers are what they may use; headers "" allows those asked for.
SUB WebCors (from AS STRING, OPTIONAL login AS LONG = 0, OPTIONAL verbs AS STRING = "GET, POST, PUT, PATCH, DELETE", OPTIONAL headers AS STRING = "", OPTIONAL maxAge AS LONG = 600)
    wngCorsFrom = wnTrim$(from): wngCorsLogin = login
    wngCorsVerbs = verbs: wngCorsHeads = headers: wngCorsAge = maxAge
    wnBeforeOn
END SUB

' At most count requests of one address in seconds, or 429 (Too Many Requests)
' with the seconds to wait. With pattern (as in Route) only the requests to
' such paths count. count 0 takes the limit away.
'   WebLimit 100, 10: WebLimit 5, 60, "/login"
SUB WebLimit (count AS LONG, seconds AS LONG, OPTIONAL pattern AS STRING = "")
    DIM i AS LONG
    FOR i = 1 TO wngLimN
        IF wngLimPath(i) = pattern THEN EXIT FOR
    NEXT
    IF i > 8 THEN EXIT SUB
    IF i > wngLimN THEN wngLimN = i
    wngLimPath(i) = pattern: wngLimMax(i) = count: wngLimSecs(i) = seconds
    wnBeforeOn
END SUB

' Counts one more of key, and gives -1 when that is more than count in
' seconds: for limits of your own, such as wrong passwords.
'   IF TooMany("login " + ClientAddress, 5, 60) THEN ReplyStatus 429
FUNCTION TooMany% (key AS STRING, count AS LONG, seconds AS LONG)
    TooMany% = (wnWait&("k" + key, count, seconds) > 0)
END FUNCTION

' The server is behind a proxy on the way to the browser (Caddy, nginx):
' ClientAddress, WebLimit and the log take the address the proxy writes in
' X-Forwarded-For. Without a proxy anybody could write one there.
SUB WebProxy (OPTIONAL behind AS LONG = -1)
    wngProxy = behind
    wnBeforeOn
END SUB

' Answers path with {"status":"ok"} and the seconds the server is up, for
' programs that look whether it is alive.
SUB WebHealth (OPTIONAL path AS STRING = "/health")
    wngHealthAt = path
    wnBeforeOn
END SUB

' Answers path with the counts of the server as Prometheus reads them.
' Anybody who can reach the server can read them.
SUB WebMetrics (OPTIONAL path AS STRING = "/metrics")
    wngMetricsAt = path
    wnBeforeOn
END SUB

' A path that has routes, but none for the method of the request, is answered
' 405 with the methods it has (Allow) instead of 404, and OPTIONS with 204.
SUB WebMethods (OPTIONAL strict AS LONG = -1)
    wngMethodsOn = strict
END SUB

' Writes a line to file for each answer, in the common log format of web
' servers, or with the Referer and the browser too (combined) when longer is
' -1. WebLog "" ends it. The lines are written as soon as no request waits, and
' after a second at the latest.
SUB WebLog (file AS STRING, OPTIONAL longer AS LONG = 0)
    wnLogWrite
    wngLogFile = file: wngLogLong = longer
END SUB

'-------------------------------------------------------------------------------
' Work between the requests
'-------------------------------------------------------------------------------

' Gives the loop a turn of its own every seconds, in which TimerDue(name) is
' -1: for work that is not an answer. times is how often (0, the default, is
' always). WebTimer name, 0 stops it. Up to 32 timers.
'   WebTimer "clean", 60
'   DO WHILE WebOpen
'       IF TimerDue("clean") THEN ...
SUB WebTimer (name AS STRING, seconds AS DOUBLE, OPTIONAL times AS LONG = 0)
    DIM i AS LONG
    FOR i = 1 TO wngTmN
        IF wngTmName(i) = name THEN EXIT FOR
    NEXT
    IF seconds <= 0 THEN
        IF i <= wngTmN THEN wnTimerDrop i
        EXIT SUB
    END IF
    IF i > 32 THEN EXIT SUB
    IF i > wngTmN THEN wngTmN = i
    wngTmName(i) = name: wngTmEvery(i) = seconds
    wngTmDue(i) = Date_Now / 1000 + seconds
    IF times > 0 THEN wngTmLeft(i) = times ELSE wngTmLeft(i) = -1
END SUB

' -1 when this turn of the loop is for the timer name.
FUNCTION TimerDue% (name AS STRING)
    TimerDue% = (wngEvKind = 4 AND wngTmNow = name)
END FUNCTION

'-------------------------------------------------------------------------------
' The module's own
'-------------------------------------------------------------------------------

' Sleeps a moment between two looks for a request.
SUB wnPause
    DIM d AS DOUBLE
    d = TIMER(.001) - wngBusyAt
    ' the next request often comes at once: no sleep, which takes 2 ms or more,
    ' just after an answer. After 10 quiet seconds the sleeps are longer, so that a
    ' server nobody asks uses next to nothing. A clock that went back means sleep
    IF d < 0 OR d > 10 THEN
        _DELAY 0.009
    ELSEIF d > .002 THEN
        _DELAY 0.002
    END IF
END SUB

' -1 when a request is whole and is the current one now. Requests that wait are
' answered in the order their connections came.
FUNCTION wnPollRequests%
    DIM first AS LONG, i AS LONG, k AS LONG
    wnPollRequests% = 0
    DO
        first = wnFirstWhole&
        IF first = 0 THEN
            ' the connections are read once in a turn, and not while some of the
            ' requests that came the last time still wait
            IF k THEN EXIT FUNCTION
            k = -1
            FOR i = 1 TO wngTop
                IF wngConn(i) THEN wnRead i
            NEXT
            first = wnFirstWhole&
            IF first = 0 THEN EXIT FUNCTION
        END IF
        IF wnStart(first) THEN wngSockFirst = -1: wnPollRequests% = -1: EXIT FUNCTION
        ' refused, or answered before the loop: the next one
    LOOP
END FUNCTION

' Of the connections whose request is whole, the one that came first; 0 when there
' is none.
FUNCTION wnFirstWhole&
    DIM i AS LONG, first AS LONG
    FOR i = 1 TO wngTop
        IF wngNeed(i) > 0 AND wngHave(i) >= wngNeed(i) THEN
            IF first = 0 THEN
                first = i
            ELSEIF wngOrder(i) < wngOrder(first) THEN
                first = i
            END IF
        END IF
    NEXT
    wnFirstWhole& = first
END FUNCTION

' -1 when a socket has an event, the current one now; from a different socket
' each time so every one has its turn.
FUNCTION wnPollSockets%
    DIM i AS LONG, k AS LONG
    wnPollSockets% = 0
    DO WHILE wngSkTop > 0
        IF wngSkState(wngSkTop) THEN EXIT DO
        wngSkTop = wngSkTop - 1
    LOOP
    FOR k = 1 TO wngSkTop
        i = ((wngSkNext + k - 1) MOD wngSkTop) + 1
        IF wngSkState(i) THEN
            IF wnSockPoll(i) THEN wngSkNext = i: wngSockFirst = 0: wnPollSockets% = -1: EXIT FUNCTION
        END IF
    NEXT
END FUNCTION

' Takes the connections that are waiting, while there is room. When there is
' none, a connection that waits for nothing makes room.
SUB wnAccept
    DIM c AS LONG, i AS LONG, slot AS LONG
    DO
        slot = 0
        FOR i = 1 TO wngTop
            IF wngConn(i) = 0 THEN slot = i: EXIT FOR
        NEXT
        IF slot = 0 AND wngTop < wngMaxConns THEN slot = wngTop + 1
        IF slot = 0 THEN slot = wnIdleConn&
        IF slot = 0 THEN EXIT SUB
        c = _OPENCONNECTION(wngHost)
        IF c = 0 THEN EXIT SUB
        IF wngConn(slot) THEN wnDrop slot
        wngConn(slot) = c: wngSince(slot) = wngNow
        wngUsed = wngUsed + 1: IF slot > wngTop THEN wngTop = slot
        wngTaken = wngTaken + 1: wngOrder(slot) = wngTaken
    LOOP
END SUB

' The connection that has sent nothing for longest: for more than a second, or a
' quarter of one after its last answer; 0 when there is none.
FUNCTION wnIdleConn&
    DIM i AS LONG, k AS LONG, longest AS DOUBLE, d AS DOUBLE
    wnIdleConn& = 0
    DO
        k = 0: longest = 0
        FOR i = 1 TO wngTop
            IF wngHave(i) = 0 THEN
                d = wnSince#(wngSince(i))
                IF d > longest AND (d > 1 OR (wngKept(i) AND d > 0.25)) THEN longest = d: k = i
            END IF
        NEXT
        IF k = 0 THEN EXIT FUNCTION
        ' unless something has come just now
        IF wnTake&(k) = 0 THEN wnIdleConn& = k: EXIT FUNCTION
        IF wngRefused(k) THEN EXIT FUNCTION
    LOOP
END FUNCTION

' Takes what came on connection i, and gives how many bytes that is.
FUNCTION wnTake& (i AS LONG)
    DIM a AS STRING
    GET #wngConn(i), , a
    wnTake& = LEN(a)
    IF a = "" THEN EXIT FUNCTION
    IF wngRefused(i) THEN wngLast(i) = wngNow: EXIT FUNCTION
    ' the time for a next request begins with its first byte
    IF wngKept(i) THEN wngKept(i) = 0: wngSince(i) = wngNow
    wngBuf(i) = wngBuf(i) + a: wngHave(i) = wngHave(i) + LEN(a): wngLook(i) = -1
END FUNCTION

' Reads what connection i sent; wngNeed is set when the lines of the head are there.
SUB wnRead (i AS LONG)
    DIM head AS STRING, n AS DOUBLE, status AS LONG, he AS LONG, most AS LONG
    IF wngKept(i) THEN
        IF wnSince#(wngSince(i)) > wngKeepTime THEN wnDrop i: EXIT SUB
        ' one that is quiet for a while is read 50 times a second
        IF wnSince#(wngSince(i)) > 0.1 AND wnSince#(wngLast(i)) < 0.02 THEN EXIT SUB
        wngLast(i) = wngNow
    END IF
    n = wnTake&(i)
    IF wngRefused(i) THEN
        IF _CONNECTED(wngConn(i)) = 0 OR wnSince#(wngLast(i)) > 0.5 OR wnSince#(wngSince(i)) > wngTimeout THEN wnDrop i
        EXIT SUB
    END IF
    IF wngNeed(i) = 0 AND wngLook(i) THEN
        wngLook(i) = 0
        head = LEFT$(wngBuf(i), 65540)
        he = INSTR(head, CHR$(13) + CHR$(10) + CHR$(13) + CHR$(10))
        IF he > 65536 OR (he = 0 AND wngHave(i) > 65536) THEN wnRefuse i, 431: EXIT SUB
        IF he THEN
            most = wngMaxBody
            IF wngMbN THEN most = wnBodyLimit&(LEFT$(head, INSTR(head, CHR$(13)) - 1))
            head = LCASE$(LEFT$(head, he + 1))
            status = wnHeadStatus(head, n, most)
            IF status THEN wnRefuse i, status: EXIT SUB
            wngNeed(i) = he + 3 + n
            ' a client that asks first sends the body only after this
            IF wngHave(i) < wngNeed(i) AND wnHeadValue$(head, "expect") = "100-continue" THEN
                head = "HTTP/1.1 100 Continue" + CHR$(13) + CHR$(10) + CHR$(13) + CHR$(10)
                PUT #wngConn(i), , head
            END IF
        END IF
    END IF
    IF wngNeed(i) > 0 AND wngHave(i) >= wngNeed(i) THEN EXIT SUB
    IF _CONNECTED(wngConn(i)) = 0 THEN wnDrop i: EXIT SUB
    IF NOT wngKept(i) AND wnSince#(wngSince(i)) > wngTimeout THEN wnRefuse i, 408
END SUB

' What is wrong with the header lines of head (lower case, CRLF lines): the
' status to refuse it with, or 0; n gets the length of the body, which may be
' most bytes.
FUNCTION wnHeadStatus% (head AS STRING, n AS DOUBLE, most AS LONG)
    DIM p AS LONG, q AS LONG, ln AS STRING, colon AS LONG, v AS STRING, found AS LONG
    n = 0
    p = INSTR(head, CHR$(13) + CHR$(10)) + 2
    DO WHILE p < LEN(head)
        q = INSTR(p, head, CHR$(13) + CHR$(10)): IF q = 0 THEN q = LEN(head) + 1
        ln = MID$(head, p, q - p)
        colon = INSTR(ln, ":")
        IF colon > 1 THEN
            ' a space before the : could hide a header from this check
            IF INSTR(" " + CHR$(9), MID$(ln, colon - 1, 1)) THEN wnHeadStatus% = 400: EXIT FUNCTION
            SELECT CASE LEFT$(ln, colon - 1)
                CASE "transfer-encoding": wnHeadStatus% = 411: EXIT FUNCTION
                CASE "content-length"
                    v = wnTrim$(MID$(ln, colon + 1))
                    ' only digits: VAL takes 1e3 and &H10 too, and stops the
                    ' program when a &H number is too long
                    IF NOT wnDigits(v) THEN wnHeadStatus% = 400: EXIT FUNCTION
                    IF found AND VAL(v) <> n THEN wnHeadStatus% = 400: EXIT FUNCTION
                    n = VAL(v): found = -1
            END SELECT
        END IF
        p = q + 2
    LOOP
    IF n > most THEN wnHeadStatus% = 413 ELSE wnHeadStatus% = 0
END FUNCTION

FUNCTION wnDigits% (s AS STRING)
    DIM i AS LONG
    wnDigits% = 0
    FOR i = 1 TO LEN(s)
        IF ASC(s, i) < 48 OR ASC(s, i) > 57 THEN EXIT FUNCTION
    NEXT
    wnDigits% = (s <> "")
END FUNCTION

' s without CR, LF and NUL, for a header line.
FUNCTION wnOneLine$ (s AS STRING)
    DIM r AS STRING, i AS LONG, a AS LONG
    IF INSTR(s, CHR$(13)) = 0 AND INSTR(s, CHR$(10)) = 0 AND INSTR(s, CHR$(0)) = 0 THEN wnOneLine$ = s: EXIT FUNCTION
    FOR i = 1 TO LEN(s)
        a = ASC(s, i)
        IF a <> 13 AND a <> 10 AND a <> 0 THEN r = r + CHR$(a)
    NEXT
    wnOneLine$ = r
END FUNCTION

' s for the screen: control characters as %XX, so a request cannot send
' commands to the terminal.
FUNCTION wnShown$ (s AS STRING)
    DIM r AS STRING, i AS LONG, a AS LONG, b AS LONG
    FOR i = 1 TO LEN(s)
        a = ASC(s, i): b = 0
        IF a = 194 AND i < LEN(s) THEN b = ASC(s, i + 1)
        ' also U+0080 to U+009F, which are C2 80 to C2 9F
        IF a < 32 OR a = 127 OR (b >= 128 AND b <= 159) THEN
            r = r + "%" + RIGHT$("0" + HEX$(a), 2)
            IF b THEN r = r + "%" + HEX$(b): i = i + 1
        ELSE
            r = r + CHR$(a)
        END IF
    NEXT
    wnShown$ = r
END FUNCTION

' Seconds from t to the start of this turn (TIMER goes back to 0 at
' midnight; a clock that was set back a little is no time at all).
FUNCTION wnSince# (t AS DOUBLE)
    DIM d AS DOUBLE
    d = wngNow - t
    IF d < -43200 THEN d = d + 86400
    IF d < 0 THEN t = wngNow: d = 0 ' the clock went back: count from now
    wnSince# = d
END FUNCTION

' Makes the whole request of connection i the current one; 0 when it is not
' HTTP (it is answered 400 and closed).
FUNCTION wnStart% (i AS LONG)
    DIM he AS LONG, head AS STRING, line1 AS STRING, p AS LONG, q AS LONG, ln AS STRING
    DIM colon AS LONG, s1 AS LONG, s2 AS LONG, all AS STRING
    wnStart% = 0
    SWAP all, wngBuf(i) ' a large body is not copied more than once
    he = INSTR(all, CHR$(13) + CHR$(10) + CHR$(13) + CHR$(10))
    head = LEFT$(all, he + 1)
    wngBody = MID$(all, he + 4, wngNeed(i) - he - 3)
    ' what came after this request is the start of the next one, or of a socket
    IF wngHave(i) > wngNeed(i) THEN wngBuf(i) = MID$(all, wngNeed(i) + 1)
    wngHave(i) = wngHave(i) - wngNeed(i): all = ""
    p = INSTR(head, CHR$(13) + CHR$(10))
    line1 = LEFT$(head, p - 1)
    s1 = INSTR(line1, " "): s2 = _INSTRREV(line1, " ")
    IF s1 = 0 OR s2 <= s1 THEN wngBuf(i) = line1: wnRefuse i, 400: EXIT FUNCTION
    wngMethod = UCASE$(LEFT$(line1, s1 - 1))
    wngTarget = MID$(line1, s1 + 1, s2 - s1 - 1)
    wngVersion = MID$(line1, s2 + 1)
    ' http://host/path, as a request to a proxy is written
    IF LCASE$(LEFT$(wngTarget, 7)) = "http://" OR LCASE$(LEFT$(wngTarget, 8)) = "https://" THEN
        wngTarget = MID$(wngTarget, INSTR(wngTarget, "://") + 3)
        p = INSTR(wngTarget, "/"): q = INSTR(wngTarget, "?")
        IF p > 0 AND (q = 0 OR p < q) THEN
            wngTarget = MID$(wngTarget, p)
        ELSEIF q THEN
            wngTarget = "/" + MID$(wngTarget, q)
        ELSE
            wngTarget = "/"
        END IF
        p = LEN(line1) + 1
    END IF
    IF LEFT$(wngVersion, 5) <> "HTTP/" OR LEFT$(wngTarget, 1) <> "/" THEN wngBuf(i) = line1: wnRefuse i, 400: EXIT FUNCTION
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
            wngHdrVal(wngHdrN) = wnTrim$(MID$(ln, colon + 1))
        END IF
        p = q + 2
    LOOP
    wngClient = wnAddress$(wngConn(i))
    wngCur = i: wngHandle = wngConn(i): wngReplied = 0
    wngStatus = 200: wngOutHeaders = "": wngParN = 0
    wnNewTurn
    IF wngBefore THEN
        ' answered before the loop: no turn for it
        IF wnAnsweredBefore THEN wngCur = 0: EXIT FUNCTION
    END IF
    wnStart% = -1
    IF wngMethod = "GET" AND wngWsN > 0 THEN
        IF INSTR(LCASE$(RequestHeader$("upgrade")), "websocket") THEN wnUpgrade i
    END IF
END FUNCTION

' What a request or event starts with: no template values, no session yet.
SUB wnNewTurn
    wngTurns = wngTurns + 1
    TemplateClear
    wngSesCur = 0
    wngGroup = "": wngAllowed = "": wngVary = "": wngUser = ""
    wngPtRead = 0: wngPtN = 0
END SUB

' After the loop body: a request no Route answered gets a file of WebFiles,
' or 404.
SUB wnFinish
    DIM rel AS STRING, file AS STRING
    IF LEN(wngBody) > 65536 THEN wngBody = ""
    IF wngCur = 0 THEN EXIT SUB
    IF NOT wngReplied THEN
        IF wngFilesDir <> "" AND (wngMethod = "GET" OR wngMethod = "HEAD") THEN
            rel = wnUnder$(wngPath, wngFilesAt)
            IF rel <> CHR$(0) AND INSTR(rel, "..") = 0 AND INSTR(rel, "\") = 0 AND INSTR(rel, ":") = 0 AND INSTR(rel, CHR$(0)) = 0 AND NOT wnOddName(rel) THEN
                file = wngFilesDir + rel
                IF _DIREXISTS(file) THEN
                    IF RIGHT$(LEFT$(wngTarget, INSTR(wngTarget + "?", "?") - 1), 1) <> "/" THEN
                        ' one / at the start: //name/ is another host. The query stays
                        file = wngPath
                        DO WHILE LEFT$(file, 2) = "//"
                            file = MID$(file, 2)
                        LOOP
                        Redirect file + "/" + MID$(wngTarget, INSTR(wngTarget + "?", "?")), 301
                    ELSE
                        file = file + "/index.html"
                    END IF
                END IF
                IF NOT wngReplied AND _FILEEXISTS(file) THEN
                    IF wngFilesAge > 0 AND NOT wnHasHeader("cache-control") THEN SetHeader "Cache-Control", "public, max-age=" + LTRIM$(STR$(wngFilesAge))
                    ReplyFile file
                END IF
            END IF
        END IF
        IF wngAllowed <> "" AND NOT wngReplied THEN
            wnAllow "OPTIONS"
            SetHeader "Allow", wngAllowed
            IF wngMethod = "OPTIONS" THEN ReplyStatus 204 ELSE ReplyStatus 405
        END IF
        IF NOT wngReplied THEN wngStatus = 404: ReplyStatus 404
    END IF
    wngCur = 0
END SUB

' -1 when a part of path ends with a dot or a space, which Windows leaves out:
' page.html. would be page.html with another type.
FUNCTION wnOddName% (path AS STRING)
    wnOddName% = 0
    IF INSTR(_OS$, "[WINDOWS]") = 0 THEN EXIT FUNCTION
    IF INSTR(path + "/", "./") > 0 OR INSTR(path + "/", " /") > 0 THEN wnOddName% = -1
END FUNCTION

' Writes the answer to the current request and closes its connection.
SUB wnSend (contentType AS STRING, content AS STRING)
    DIM out AS STRING, crlf AS STRING, noBody AS LONG, zip AS STRING, n AS LONG
    IF wngCur = 0 OR wngReplied THEN EXIT SUB
    crlf = CHR$(13) + CHR$(10)
    noBody = (wngStatus = 204 OR wngStatus = 304) ' these never have one
    n = LEN(content)
    wngKeepNow = wnMayKeep(n)
    IF noBody THEN
        out = wnHead$("")
    ELSE
        IF wngZipMin THEN
            IF wnZips(contentType, n) THEN
                zip = wnGzip$(content): n = LEN(zip)
                SetHeader "Content-Encoding", "gzip"
            END IF
        END IF
        out = wnHead$("Content-Type: " + wnOneLine$(contentType) + crlf + "Content-Length: " + LTRIM$(STR$(n)) + crlf)
    END IF
    IF wngMethod = "HEAD" OR noBody THEN
        n = 0
    ELSEIF zip <> "" THEN
        out = out + zip
    ELSE
        out = out + content
    END IF
    PUT #wngHandle, , out
    wnSent n
END SUB

' Ends the answer to the current request, of which n bytes of content were
' given to the system.
SUB wnSent (n AS LONG)
    DIM k AS LONG
    wngReplied = -1
    wngBusyAt = TIMER(.001)
    wnCounted wngStatus, n
    ' CLOSE waits until the system took everything, and gives up when the client
    ' takes nothing for a second: a long answer goes on by itself instead
    IF n > wngAtOnce THEN
        k = wnKeep&(wngCur, 4)
        IF k THEN wnLong k, n: EXIT SUB
    END IF
    IF wngKeepNow THEN wnReuse wngCur ELSE wnDrop wngCur
    wngKeepNow = 0
END SUB

' -1 when the connection stays open after this answer of n bytes: the client asks
' for it and there is room for others.
FUNCTION wnMayKeep% (n AS LONG)
    wnMayKeep% = 0
    IF wngKeepTime <= 0 OR wngUsed > wngKeepConns OR wngFinal OR wngStop OR n > 2097152 OR n > wngAtOnce THEN EXIT FUNCTION
    IF LCASE$(RequestHeader$("connection")) <> "keep-alive" THEN EXIT FUNCTION
    wnMayKeep% = NOT wnHasHeader("connection")
END FUNCTION

' Connection i has its answer and waits for the next request.
SUB wnReuse (i AS LONG)
    wngNeed(i) = 0: wngLook(i) = (wngHave(i) > 0): wngKept(i) = (wngHave(i) = 0)
    wngSince(i) = wngBusyAt: wngLast(i) = wngBusyAt
    wngTaken = wngTaken + 1: wngOrder(i) = wngTaken
END SUB

' The status line and the header lines of the answer; first are those that
' say what the body is.
FUNCTION wnHead$ (first AS STRING)
    DIM out AS STRING, crlf AS STRING, i AS LONG
    crlf = CHR$(13) + CHR$(10)
    out = "HTTP/1.1 " + LTRIM$(STR$(wngStatus)) + " " + StatusText$(wngStatus) + crlf + first
    IF wngKeepNow THEN out = out + "Connection: keep-alive" + crlf ELSE out = out + "Connection: close" + crlf
    out = out + "Server: webnest" + crlf
    IF NOT wnHasHeader("date") THEN out = out + "Date: " + wnDateNow$ + crlf
    out = out + wngOutHeaders
    FOR i = 1 TO wngAllN
        IF NOT wnHasHeader(LCASE$(wngAllName(i))) THEN out = out + wngAllName(i) + ": " + wngAllVal(i) + crlf
    NEXT
    ' browsers may keep this only when it came over https (RFC 6797)
    IF wngSecure THEN
        IF wnIsHttps AND NOT wnHasHeader("strict-transport-security") THEN out = out + "Strict-Transport-Security: max-age=63072000" + crlf
    END IF
    IF wngVary <> "" THEN out = out + "Vary: " + wngVary + crlf
    wnHead$ = out + crlf
END FUNCTION

' Counts and logs an answer of the current request with n bytes (-1: not
' known).
SUB wnCounted (status AS LONG, n AS LONG)
    wngServed = wngServed + 1
    IF status >= 100 AND status <= 599 THEN wngCount(status) = wngCount(status) + 1
    IF n > 0 THEN wngBytes = wngBytes + n
    IF NOT wngQuiet THEN PRINT wnShown$(wngMethod + " " + wngTarget) + " " + LTRIM$(STR$(status))
    IF wngLogFile <> "" THEN wnLogLine wngClient, wngMethod + " " + wngTarget + " " + wngVersion, status, n, -1
END SUB

' Answers connection i with status and closes it (a request that is not
' whole or not HTTP). While the rest of the request may be on its way, it is
' read and thrown away first: closing with bytes unread would take the answer
' back.
SUB wnRefuse (i AS LONG, status AS LONG)
    DIM out AS STRING, crlf AS STRING, text AS STRING
    crlf = CHR$(13) + CHR$(10)
    text = StatusText$(status)
    out = "HTTP/1.1 " + LTRIM$(STR$(status)) + " " + text + crlf
    out = out + "Content-Type: text/plain; charset=utf-8" + crlf
    out = out + "Content-Length: " + LTRIM$(STR$(LEN(text))) + crlf + "Connection: close" + crlf + crlf + text
    PUT #wngConn(i), , out
    wngCount(status) = wngCount(status) + 1
    IF wngLogFile <> "" THEN
        text = LEFT$(wngBuf(i), INSTR(wngBuf(i) + CHR$(13), CHR$(13)) - 1)
        wnLogLine wnAddress$(wngConn(i)), LEFT$(text, 8192), status, LEN(StatusText$(status)), 0
    END IF
    IF status = 408 OR wngNeed(i) > 0 THEN wnDrop i: EXIT SUB
    wngRefused(i) = -1: wngBuf(i) = "": wngHave(i) = 0: wngLook(i) = 0: wngKept(i) = 0
    wngSince(i) = wngNow: wngLast(i) = wngNow
END SUB

SUB wnDrop (i AS LONG)
    IF wngConn(i) = 0 THEN EXIT SUB
    CLOSE wngConn(i)
    wnFree i
END SUB

' The place of connection i is free; the connection is closed or has another.
SUB wnFree (i AS LONG)
    wngConn(i) = 0: wngBuf(i) = "": wngHave(i) = 0: wngLook(i) = 0: wngNeed(i) = 0
    wngRefused(i) = 0: wngKept(i) = 0
    wngUsed = wngUsed - 1
    DO WHILE wngTop > 0
        IF wngConn(wngTop) THEN EXIT DO
        wngTop = wngTop - 1
    LOOP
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
    IF wnDiffers(pattern, path) THEN EXIT FUNCTION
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
        ELSEIF ps <> seg AND ps <> UrlDecode$(seg, 0) THEN ' browsers send ก as %E0%B8%81
            wngParN = 0: EXIT FUNCTION
        END IF
        pp = pq + 1: ap = aq + 1
        IF pp > LEN(pat) + 1 THEN EXIT DO
    LOOP
    IF ap > LEN(path) + 1 THEN wnMatch% = -1 ELSE wngParN = 0
END FUNCTION

' -1 when the plain letters at the start of pattern and path say already that they
' do not match, which is so for most of many routes. 0 says nothing.
FUNCTION wnDiffers% (pattern AS STRING, path AS STRING)
    DIM i AS LONG, n AS LONG, a AS LONG
    wnDiffers% = 0
    IF INSTR(path, "%") > 0 OR LEFT$(pattern, 1) <> "/" THEN EXIT FUNCTION
    n = LEN(pattern): IF LEN(path) < n THEN n = LEN(path)
    FOR i = 1 TO n
        a = ASC(pattern, i)
        IF a <> ASC(path, i) THEN
            wnDiffers% = (a <> 58 AND a <> 42) ' : *
            EXIT FUNCTION
        END IF
    NEXT
END FUNCTION

SUB wnAddParam (name AS STRING, value AS STRING)
    IF wngParN >= wngMaxParams THEN EXIT SUB
    wngParN = wngParN + 1
    wngParName(wngParN) = name: wngParVal(wngParN) = value
END SUB

'-------------------------------------------------------------------------------
' The module's own: sessions
'-------------------------------------------------------------------------------

FUNCTION wnSecret$
    IF wngSecret = "" THEN wngSecret = RandomBytes$(32)
    wnSecret$ = wngSecret
END FUNCTION

' The session of the cookie of the request; 0 when there is none (or it
' ended).
FUNCTION wnSessionFind&
    DIM id AS STRING, i AS LONG, now AS DOUBLE
    wnSessionFind& = 0
    id = SignedCookie$("wn_session")
    IF id = "" THEN EXIT FUNCTION
    now = wnUnixTime&&
    FOR i = 1 TO wngSesN
        IF wngSesId(i) = id THEN
            IF now - wngSesSeen(i) > wngSesAge THEN wnSessionDrop i: EXIT FUNCTION
            wngSesSeen(i) = now
            IF wngSfDirty = 0 THEN wngSfDirty = 1
            wnSessionFind& = i
            EXIT FUNCTION
        END IF
    NEXT
END FUNCTION

' A new session with its cookie; the sessions that ended make room, and the
' one unused longest when there are too many.
FUNCTION wnSessionNew&
    DIM i AS LONG, now AS DOUBLE, old AS LONG
    now = wnUnixTime&&
    FOR i = wngSesN TO 1 STEP -1
        IF now - wngSesSeen(i) > wngSesAge THEN wnSessionDrop i
    NEXT
    IF wngSesN >= wngMaxSessions THEN
        old = 1
        FOR i = 2 TO wngSesN
            IF wngSesSeen(i) < wngSesSeen(old) THEN old = i
        NEXT
        wnSessionDrop old
    END IF
    wngSesN = wngSesN + 1
    IF wngSesN > UBOUND(wngSesId) THEN
        REDIM _PRESERVE wngSesId(1 TO wngSesN * 2) AS STRING
        REDIM _PRESERVE wngSesSeen(1 TO wngSesN * 2) AS DOUBLE
        REDIM _PRESERVE wngSesData(1 TO wngSesN * 2) AS STRING
    END IF
    wngSesId(wngSesN) = RandomToken$: wngSesSeen(wngSesN) = now: wngSesData(wngSesN) = ""
    SetSignedCookie "wn_session", wngSesId(wngSesN)
    wngSfDirty = 2
    wnSessionNew& = wngSesN
END FUNCTION

' Removes session i (the last one takes its place).
SUB wnSessionDrop (i AS LONG)
    IF i < wngSesN THEN
        wngSesId(i) = wngSesId(wngSesN): wngSesSeen(i) = wngSesSeen(wngSesN): wngSesData(i) = wngSesData(wngSesN)
        IF wngSesCur = wngSesN THEN wngSesCur = i
    END IF
    wngSesId(wngSesN) = "": wngSesData(wngSesN) = ""
    wngSesN = wngSesN - 1
    wngSfDirty = 2
END SUB

' The values of a session are one string: the length of a name, the name,
' the length of its value, the value, and so on.
FUNCTION wnBagGet$ (bag AS STRING, name AS STRING)
    DIM p AS LONG, ln AS LONG, lv AS LONG
    p = 1
    DO WHILE p + 8 <= LEN(bag) + 1
        ln = CVL(MID$(bag, p, 4))
        lv = CVL(MID$(bag, p + 4 + ln, 4))
        IF MID$(bag, p + 4, ln) = name THEN wnBagGet$ = MID$(bag, p + 8 + ln, lv): EXIT FUNCTION
        p = p + 8 + ln + lv
    LOOP
    wnBagGet$ = ""
END FUNCTION

FUNCTION wnBagSet$ (bag AS STRING, name AS STRING, value AS STRING)
    DIM p AS LONG, ln AS LONG, lv AS LONG, r AS STRING
    p = 1
    DO WHILE p + 8 <= LEN(bag) + 1
        ln = CVL(MID$(bag, p, 4))
        lv = CVL(MID$(bag, p + 4 + ln, 4))
        IF MID$(bag, p + 4, ln) <> name THEN r = r + MID$(bag, p, 8 + ln + lv)
        p = p + 8 + ln + lv
    LOOP
    IF value <> "" THEN r = r + MKL$(LEN(name)) + name + MKL$(LEN(value)) + value
    wnBagSet$ = r
END FUNCTION

'-------------------------------------------------------------------------------
' The module's own: WebSockets (RFC 6455)
'-------------------------------------------------------------------------------

' -1 when the socket event is kind (1 opened, 2 message, 3 closed) on a path
' like pattern.
FUNCTION wnEvent% (kind AS LONG, pattern AS STRING)
    wnEvent% = 0
    IF wngEvKind <> kind THEN EXIT FUNCTION
    IF pattern = "" THEN
        wnEvent% = -1
    ELSEIF wnMatch(pattern, wngEvPath) THEN
        wnEvent% = -1
    END IF
END FUNCTION

' -1 when path matches pattern; Param keeps what it had.
FUNCTION wnLike% (pattern AS STRING, path AS STRING)
    DIM n AS LONG, i AS LONG
    DIM keepName(1 TO 16) AS STRING, keepVal(1 TO 16) AS STRING
    n = wngParN
    FOR i = 1 TO n: keepName(i) = wngParName(i): keepVal(i) = wngParVal(i): NEXT
    wnLike% = wnMatch(pattern, path)
    wngParN = n
    FOR i = 1 TO n: wngParName(i) = keepName(i): wngParVal(i) = keepVal(i): NEXT
END FUNCTION

' The slot of the socket with id; 0 when there is none.
FUNCTION wnSockSlot& (id AS LONG)
    DIM i AS LONG
    wnSockSlot& = 0
    IF id = 0 THEN EXIT FUNCTION
    FOR i = 1 TO wngSkTop
        IF wngSkState(i) <> 0 AND wngSkId(i) = id THEN wnSockSlot& = i: EXIT FUNCTION
    NEXT
END FUNCTION

' Answers the request of connection i that asks for a WebSocket: 101 and
' the connection becomes a socket (SocketOpened), or 400/403/426.
SUB wnUpgrade (i AS LONG)
    DIM r AS LONG, k AS LONG, key AS STRING, origin AS STRING, host AS STRING, slot AS LONG
    DIM out AS STRING, crlf AS STRING, rest AS STRING
    FOR k = 1 TO wngWsN
        IF wnLike(wngWsRoute(k), wngPath) THEN r = k: EXIT FOR
    NEXT
    IF r = 0 THEN EXIT SUB ' not a socket route: the loop answers it
    IF INSTR(LCASE$(RequestHeader$("connection")), "upgrade") = 0 THEN ReplyStatus 400: EXIT SUB
    IF RequestHeader$("sec-websocket-version") <> "13" THEN
        SetHeader "Sec-WebSocket-Version", "13": ReplyStatus 426, "Upgrade Required": EXIT SUB
    END IF
    key = RequestHeader$("sec-websocket-key")
    IF LEN(Base64_Decode$(key)) <> 16 THEN ReplyStatus 400: EXIT SUB
    origin = LCASE$(RequestHeader$("origin"))
    IF origin <> "" AND NOT wngWsAnyOrigin(r) THEN
        k = INSTR(origin, "://")
        IF k THEN origin = MID$(origin, k + 3)
        host = LCASE$(RequestHeader$("host"))
        IF origin <> host THEN ReplyStatus 403, "Forbidden: WebSocket from another site": EXIT SUB
    END IF
    FOR k = 1 TO wngMaxSockets
        IF wngSkState(k) = 0 THEN slot = k: EXIT FOR
    NEXT
    IF slot = 0 THEN ReplyStatus 503: EXIT SUB

    crlf = CHR$(13) + CHR$(10)
    out = "HTTP/1.1 101 Switching Protocols" + crlf + "Upgrade: websocket" + crlf + "Connection: Upgrade" + crlf
    out = out + "Sec-WebSocket-Accept: " + WebSocketAccept$(key) + crlf + crlf
    PUT #wngConn(i), , out
    wnCounted 101, -1

    ' the connection is the socket's now; bytes after the request are its first
    rest = wngBuf(i)
    wngSkLastId = wngSkLastId + 1
    wngSkState(slot) = 1: wngSkConn(slot) = wngConn(i): wngSkId(slot) = wngSkLastId
    wngSkPath(slot) = wngPath: wngSkBuf(slot) = rest: wngSkFrag(slot) = "": wngSkFragOp(slot) = 0
    wngSkCode(slot) = 0: wngSkPos(slot) = 1: wngSkMore(slot) = 0: wngSkPart(slot) = "": wngSkAt(slot) = 0
    wngSkLast(slot) = wngNow: wngSkRead(slot) = wngNow
    wngSkRooms(slot) = "": wngSkVals(slot) = "": wngSkPing(slot) = 0: wngSkHeard(slot) = wngNow
    wnFree i
    IF slot > wngSkTop THEN wngSkTop = slot
    wngCur = 0: wngReplied = -1
    wngEvKind = 1: wngEvId = wngSkLastId: wngEvPath = wngPath: wngEvText = "": wngEvBinary = 0: wngEvCode = 0
END SUB

' Sec-WebSocket-Accept of a Sec-WebSocket-Key (RFC 6455 section 4.2.2).
FUNCTION WebSocketAccept$ (key AS STRING)
    WebSocketAccept$ = Base64_Encode$(Hex_Decode$(Hash_Sha1$(LTRIM$(RTRIM$(key)) + "258EAFA5-E914-47DA-95CA-C5AB0DC85B11")))
END FUNCTION

' Reads socket i and makes its next event; -1 when there is one.
FUNCTION wnSockPoll% (i AS LONG)
    DIM a AS STRING, b0 AS LONG, b1 AS LONG, n AS DOUBLE, hl AS LONG, op AS LONG, fin AS LONG
    DIM mask AS STRING, pay AS STRING, k AS LONG, code AS LONG
    DIM buf AS STRING, s AS LONG, have AS LONG, frames AS LONG
    wnSockPoll% = 0
    IF wngSkState(i) = 3 THEN wnSockEvent i, 3, "", 0: wngSkState(i) = 0: wnSockPoll% = -1: EXIT FUNCTION
    IF NOT wngSkMore(i) THEN
        ' a socket that was quiet for a second is read 50 times a second
        IF wngSkState(i) = 1 AND wnSince#(wngSkLast(i)) > 1 AND wnSince#(wngSkRead(i)) < 0.02 THEN EXIT FUNCTION
        wngSkRead(i) = wngNow
        GET #wngSkConn(i), , a
        IF LEN(a) THEN
            wngSkLast(i) = wngNow
            wngSkHeard(i) = wngNow: wngSkPing(i) = 0
            wngSkBuf(i) = wngSkBuf(i) + a
        ELSEIF wngSkAlive > 0 AND wngSkState(i) = 1 THEN
            wnSockAlive i
        END IF
    END IF
    wngSkMore(i) = 0
    ' ASC and MID$ of an array element copy all of it: once a turn, and only
    ' the piece the frames are read from (wnSockMore gives the next)
    buf = wngSkPart(i)
    DO
        ' the rest in the next turn, so one socket cannot hold up the others
        IF frames = 256 THEN wngSkMore(i) = -1: EXIT DO
        frames = frames + 1
        ' one frame: 2 bytes, the length, the mask, the payload
        s = wngSkPos(i) - 1: have = LEN(buf) - s
        IF have < 2 THEN
            IF wnSockMore(i, buf, 2) THEN _CONTINUE
            EXIT DO
        END IF
        b0 = ASC(buf, s + 1): b1 = ASC(buf, s + 2)
        fin = (b0 AND 128) <> 0: op = b0 AND 15
        IF (b0 AND 112) <> 0 OR (b1 AND 128) = 0 THEN wnSockFail i, 1002, "protocol error": EXIT DO
        n = b1 AND 127: hl = 2
        IF n = 126 THEN
            IF have < 4 THEN
                IF wnSockMore(i, buf, 4) THEN _CONTINUE
                EXIT DO
            END IF
            n = ASC(buf, s + 3) * 256& + ASC(buf, s + 4): hl = 4
        ELSEIF n = 127 THEN
            IF have < 10 THEN
                IF wnSockMore(i, buf, 10) THEN _CONTINUE
                EXIT DO
            END IF
            n = 0
            FOR k = 3 TO 10
                n = n * 256 + ASC(buf, s + k)
            NEXT
            hl = 10
        END IF
        IF op >= 8 AND (NOT fin OR n > 125) THEN wnSockFail i, 1002, "protocol error": EXIT DO
        IF op < 8 AND n + LEN(wngSkFrag(i)) > wngSkMax THEN wnSockFail i, 1009, "message too large": EXIT DO
        IF have < hl + 4 + n THEN
            IF wnSockMore(i, buf, hl + 4 + n) THEN _CONTINUE
            EXIT DO
        END IF
        mask = MID$(buf, s + hl + 1, 4)
        pay = wnUnmask$(MID$(buf, s + hl + 5, n), mask)
        wngSkPos(i) = s + hl + 5 + n

        SELECT CASE op
            CASE 0, 1, 2
                IF op = 0 AND wngSkFragOp(i) = 0 THEN wnSockFail i, 1002, "protocol error": EXIT DO
                IF op <> 0 AND wngSkFragOp(i) <> 0 THEN wnSockFail i, 1002, "protocol error": EXIT DO
                IF op <> 0 THEN wngSkFragOp(i) = op
                wngSkFrag(i) = wngSkFrag(i) + pay
                IF fin THEN
                    op = wngSkFragOp(i): pay = wngSkFrag(i)
                    wngSkFrag(i) = "": wngSkFragOp(i) = 0
                    IF wngSkState(i) = 1 THEN
                        IF op = 1 AND NOT wnUtf8Ok(pay) THEN wnSockFail i, 1007, "not UTF-8": EXIT DO
                        wngSkMore(i) = -1
                        wnSockEvent i, 2, pay, (op = 2)
                        wnSockPoll% = -1
                        EXIT FUNCTION
                    END IF
                END IF
            CASE 8
                ' close: answer it (unless this side began), then the end
                code = 1005
                IF LEN(pay) >= 2 THEN code = ASC(pay, 1) * 256& + ASC(pay, 2)
                IF wngSkState(i) = 1 THEN
                    IF LEN(pay) = 1 OR (LEN(pay) >= 2 AND NOT wnCloseCodeOk(code)) THEN wnSockFail i, 1002, "protocol error": EXIT DO
                    IF NOT wnUtf8Ok(MID$(pay, 3)) THEN wnSockFail i, 1007, "not UTF-8": EXIT DO
                END IF
                IF wngSkState(i) = 1 THEN
                    IF code = 1005 THEN wnSockFrame i, 8, "" ELSE wnSockFrame i, 8, LEFT$(pay, 2)
                    wngSkCode(i) = code
                END IF
                wnSockDrop i
                wnSockEvent i, 3, "", 0: wngSkState(i) = 0
                wnSockPoll% = -1
                EXIT FUNCTION
            CASE 9
                IF wngSkState(i) = 1 THEN wnSockFrame i, 10, pay
            CASE 10
                ' a pong: nothing to do
            CASE ELSE
                wnSockFail i, 1002, "protocol error": EXIT DO
        END SELECT
    LOOP
    IF wngSkState(i) = 3 THEN wnSockEvent i, 3, "", 0: wngSkState(i) = 0: wnSockPoll% = -1: EXIT FUNCTION
    ' cut off (once every frame it sent is read), or no answer to the close of
    ' this side within 2 seconds
    IF NOT wngSkMore(i) AND _CONNECTED(wngSkConn(i)) = 0 THEN
        IF wngSkState(i) = 1 THEN wngSkCode(i) = 1006
        wnSockDrop i
        wnSockEvent i, 3, "", 0: wngSkState(i) = 0
        wnSockPoll% = -1
    ELSEIF wngSkState(i) = 2 THEN
        IF ABS(TIMER(.001) - wngSkSince(i)) > 2 THEN
            wnSockDrop i
            wnSockEvent i, 3, "", 0: wngSkState(i) = 0
            wnSockPoll% = -1
        END IF
    END IF
END FUNCTION

' Moves the next bytes of socket i into buf, the piece its frames are read
' from: a frame of need bytes and some 64 KB after it. 0 when none are left.
FUNCTION wnSockMore% (i AS LONG, buf AS STRING, need AS DOUBLE)
    DIM n AS DOUBLE
    wnSockMore% = 0
    n = LEN(wngSkBuf(i)) - wngSkAt(i)
    IF n = 0 THEN EXIT FUNCTION
    IF n > need + 65536 THEN n = need + 65536
    buf = MID$(buf, wngSkPos(i)) + MID$(wngSkBuf(i), wngSkAt(i) + 1, n)
    wngSkPart(i) = buf: wngSkPos(i) = 1: wngSkAt(i) = wngSkAt(i) + n
    IF wngSkAt(i) = LEN(wngSkBuf(i)) THEN wngSkBuf(i) = "": wngSkAt(i) = 0
    wnSockMore% = -1
END FUNCTION

' Makes the event of socket i the current one.
SUB wnSockEvent (i AS LONG, kind AS LONG, text AS STRING, isBin AS LONG)
    wngEvKind = kind: wngEvId = wngSkId(i): wngEvPath = wngSkPath(i)
    wngEvText = text: wngEvBinary = isBin: wngEvCode = wngSkCode(i)
    wnNoRequest wngSkPath(i)
END SUB

' A turn that no request goes with.
SUB wnNoRequest (path AS STRING)
    wngCur = 0: wngMethod = "": wngPath = path: wngTarget = path: wngQuery = ""
    wngBody = "": wngHdrN = 0: wngParN = 0
    wnNewTurn
END SUB

' Closes socket i at once with code: it broke the protocol.
SUB wnSockFail (i AS LONG, code AS LONG, reason AS STRING)
    IF wngSkState(i) = 1 THEN wnSockFrame i, 8, wnCloseBody$(code, reason)
    wngSkCode(i) = code
    wnSockDrop i
    wngSkState(i) = 3
END SUB

' Closes the connection of socket i (the slot stays for its event).
SUB wnSockDrop (i AS LONG)
    IF wngSkConn(i) THEN CLOSE wngSkConn(i)
    wngSkConn(i) = 0: wngSkBuf(i) = "": wngSkFrag(i) = "": wngSkPos(i) = 1: wngSkMore(i) = 0
    wngSkPart(i) = "": wngSkAt(i) = 0
END SUB

' Sends one frame (not masked, as from a server) to socket i.
SUB wnSockFrame (i AS LONG, op AS LONG, payload AS STRING)
    DIM f AS STRING, n AS DOUBLE, k AS LONG
    IF wngSkConn(i) = 0 THEN EXIT SUB
    n = LEN(payload)
    f = CHR$(128 OR op)
    IF n < 126 THEN
        f = f + CHR$(n)
    ELSEIF n < 65536 THEN
        f = f + CHR$(126) + CHR$(INT(n / 256)) + CHR$(n AND 255)
    ELSE
        f = f + CHR$(127)
        FOR k = 7 TO 0 STEP -1
            f = f + CHR$(INT(n / 2 ^ (8 * k)) AND 255)
        NEXT
    END IF
    f = f + payload
    IF _CONNECTED(wngSkConn(i)) THEN PUT #wngSkConn(i), , f: wngSkLast(i) = wngNow: wngBusyAt = TIMER(.001)
END SUB

' The payload of a close frame: the code (2 bytes) and the reason, up to 123
' bytes of it and no part of a character.
FUNCTION wnCloseBody$ (code AS LONG, reason AS STRING)
    DIM n AS LONG
    n = LEN(reason)
    IF n > 123 THEN
        n = 123
        DO WHILE n > 0
            IF (ASC(reason, n + 1) AND 192) <> 128 THEN EXIT DO
            n = n - 1
        LOOP
    END IF
    wnCloseBody$ = CHR$(_SHR(code, 8) AND 255) + CHR$(code AND 255) + LEFT$(reason, n)
END FUNCTION

' -1 when code may be in a close frame (RFC 6455 section 7.4).
FUNCTION wnCloseCodeOk% (code AS LONG)
    SELECT CASE code
        CASE 1000 TO 1003, 1007 TO 1014, 3000 TO 4999: wnCloseCodeOk% = -1
        CASE ELSE: wnCloseCodeOk% = 0
    END SELECT
END FUNCTION

' masked XOR the 4 bytes of mask, over and over.
FUNCTION wnUnmask$ (masked AS STRING, mask AS STRING)
    DIM r AS STRING, k AS _UNSIGNED _INTEGER64, j AS LONG
    k = _CV(_UNSIGNED _INTEGER64, mask + mask)
    ' r grows: MID$(r, j, 8) = ... would copy the whole string each time
    FOR j = 1 TO LEN(masked) - 7 STEP 8
        r = r + _MK$(_UNSIGNED _INTEGER64, _CV(_UNSIGNED _INTEGER64, MID$(masked, j, 8)) XOR k)
    NEXT
    FOR j = j TO LEN(masked)
        r = r + CHR$(ASC(masked, j) XOR ASC(mask, ((j - 1) MOD 4) + 1))
    NEXT
    wnUnmask$ = r
END FUNCTION

'-------------------------------------------------------------------------------
' The module's own: headers, files and what is before the loop
'-------------------------------------------------------------------------------

' The IPv4 address at the other end of connection c: 127.0.0.1
FUNCTION wnAddress$ (c AS LONG)
    DIM a AS STRING
    a = _CONNECTIONADDRESS(c)
    wnAddress$ = MID$(a, _INSTRREV(a, ":") + 1)
END FUNCTION

' -1 when SetHeader has a header called name (lower case) already.
FUNCTION wnHasHeader% (name AS STRING)
    wnHasHeader% = 0
    IF wngOutHeaders = "" THEN EXIT FUNCTION
    wnHasHeader% = (INSTR(LCASE$(CHR$(10) + wngOutHeaders), CHR$(10) + name + ":") > 0)
END FUNCTION

' All the lines of header name (lower case) as one list.
FUNCTION wnAllHeaders$ (name AS STRING)
    DIM i AS LONG, r AS STRING
    FOR i = 1 TO wngHdrN
        IF wngHdrName(i) = name THEN
            IF r <> "" THEN r = r + ", "
            r = r + wngHdrVal(i)
        END IF
    NEXT
    wnAllHeaders$ = r
END FUNCTION

' The answer depends on header name of the request: caches must know.
SUB wnVary (name AS STRING)
    IF INSTR(", " + wngVary + ",", ", " + name + ",") THEN EXIT SUB
    IF wngVary <> "" THEN wngVary = wngVary + ", "
    wngVary = wngVary + name
END SUB

' The path has a route for verb (Allow).
SUB wnAllow (verb AS STRING)
    IF INSTR(", " + wngAllowed + ",", ", " + verb + ",") THEN EXIT SUB
    IF wngAllowed <> "" THEN wngAllowed = wngAllowed + ", "
    wngAllowed = wngAllowed + verb
    IF verb = "GET" THEN wnAllow "HEAD"
END SUB

FUNCTION wnIsHttps%
    wnIsHttps% = (LEFT$(LCASE$(RequestHeader$("x-forwarded-proto")), 5) = "https")
END FUNCTION

' t (milliseconds, UTC) as HTTP writes it: Sun, 06 Nov 1994 08:49:37 GMT
FUNCTION wnHttpDate$ (t AS DOUBLE)
    wnHttpDate$ = Date_Format$(t, "%a, %d %b %Y %H:%M:%S GMT")
END FUNCTION

' The time of such a text; 0 when it is none.
FUNCTION wnHttpTime# (text AS STRING)
    DIM t AS DOUBLE
    wnHttpTime# = 0
    IF LEN(text) <> 29 THEN EXIT FUNCTION
    t = Date_Parse#(text, "%a, %d %b %Y %H:%M:%S GMT")
    IF Date_IsValid(t) THEN wnHttpTime# = t
END FUNCTION

' The Date header of now, made once a second.
FUNCTION wnDateNow$
    DIM t AS DOUBLE
    t = INT(Date_Now / 1000)
    IF t <> wngDateAt THEN wngDateAt = t: wngDate = wnHttpDate$(t * 1000)
    wnDateNow$ = wngDate
END FUNCTION

' Answers with the bytes of a file: whole, a part of it (Range), or 304.
SUB wnSendData (contentType AS STRING, data AS STRING)
    DIM tag AS STRING, plain AS STRING, h AS STRING, a AS DOUBLE, b AS DOUBLE, k AS LONG
    IF wngStatus <> 200 OR (wngMethod <> "GET" AND wngMethod <> "HEAD") THEN wnSend contentType, data: EXIT SUB
    IF NOT wnHasHeader("etag") THEN
        plain = LEFT$(Hash_Sha1$(data), 20): tag = plain
        ' the packed file is another answer with another tag
        IF wngZipMin THEN
            IF wnZips(contentType, LEN(data)) THEN tag = tag + "-gz"
        END IF
        plain = CHR$(34) + plain + CHR$(34): tag = CHR$(34) + tag + CHR$(34)
        h = wnAllHeaders$("if-none-match")
        IF h <> "" THEN
            IF wnHasTag(h, tag, -1) THEN SetHeader "ETag", tag: wngStatus = 304: wnSend contentType, "": EXIT SUB
        END IF
    END IF
    ' a part is never packed: it is one of the plain file
    k = wnPartAsked(LEN(data), plain, a, b)
    IF k = 1 THEN tag = plain
    IF tag <> "" AND k <> 2 THEN SetHeader "ETag", tag
    SELECT CASE k
        CASE 0: SetHeader "Accept-Ranges", "bytes": wnSend contentType, data
        CASE 1: wnPartHeaders a, b, LEN(data): wnSend contentType, MID$(data, a + 1, b - a + 1)
        CASE 2: wnPastEnd LEN(data)
    END SELECT
END SUB

' Answers with a file above wngLargeFile, of size bytes. Only what is sent is
' read, and it has no ETag: that would take reading all of it each time, and
' its size alone does not tell a file from a changed one.
SUB wnSendLarge (file AS STRING, size AS DOUBLE)
    DIM a AS DOUBLE, b AS DOUBLE, k AS LONG, kind AS STRING, data AS STRING, crlf AS STRING, n AS DOUBLE
    kind = MimeType$(file): crlf = CHR$(13) + CHR$(10)
    wngKeepNow = 0
    IF wngStatus = 204 OR wngStatus = 304 THEN wnSend kind, "": EXIT SUB
    a = 0: b = size - 1
    IF wngStatus = 200 AND (wngMethod = "GET" OR wngMethod = "HEAD") THEN
        IF NOT wnHasHeader("etag") THEN
            ' only * can be right
            IF wnTrim$(wnAllHeaders$("if-none-match")) = "*" THEN wngStatus = 304: wnSend kind, "": EXIT SUB
        END IF
        k = wnPartAsked(size, "", a, b)
        IF k = 2 THEN wnPastEnd size: EXIT SUB
        ' a player asks for a film "to the end" and stops when it has enough: it
        ' gets a piece and asks for the next (RFC 9110, 15.3.7). A download gets
        ' all it asked for, as not every program looks at what came
        IF k = 1 AND b = size - 1 AND b - a >= wngLargeFile AND NOT wnHasHeader("content-disposition") THEN
            IF RIGHT$(wnTrim$(RequestHeader$("range")), 1) = "-" AND (LEFT$(kind, 6) = "video/" OR LEFT$(kind, 6) = "audio/") THEN b = a + wngLargeFile - 1
        END IF
    END IF
    n = b - a + 1
    IF wngMethod <> "HEAD" THEN
        IF NOT wnReadPart(file, a, n, data, size) THEN ReplyStatus 503: EXIT SUB
    END IF
    IF k = 1 THEN
        wnPartHeaders a, b, size
    ELSEIF wngStatus = 200 THEN
        SetHeader "Accept-Ranges", "bytes"
    END IF
    ' the head by itself, so that the file is in memory once
    crlf = wnHead$("Content-Type: " + kind + crlf + "Content-Length: " + LTRIM$(STR$(n)) + crlf)
    PUT #wngHandle, , crlf
    IF wngMethod <> "HEAD" THEN PUT #wngHandle, , data
    wnSent LEN(data)
END SUB

' Whether the request asks for a part of the size bytes of a file, as wnRange:
' 1 for the bytes a to b, 2 for some past the end, 0 for all. tag is the ETag
' of the file.
FUNCTION wnPartAsked% (size AS DOUBLE, tag AS STRING, a AS DOUBLE, b AS DOUBLE)
    DIM h AS STRING, t AS STRING, x AS DOUBLE, y AS DOUBLE, k AS LONG
    wnPartAsked% = 0
    h = RequestHeader$("range")
    IF h = "" OR wngMethod <> "GET" THEN EXIT FUNCTION
    ' the client has a part of another version: all of this one
    t = RequestHeader$("if-range")
    IF t <> "" AND (tag = "" OR t <> tag) THEN EXIT FUNCTION
    k = wnRange(h, size, x, y)
    IF k = 1 THEN a = x: b = y
    wnPartAsked% = k
END FUNCTION

' The status and the headers of an answer with the bytes a to b of size.
SUB wnPartHeaders (a AS DOUBLE, b AS DOUBLE, size AS DOUBLE)
    wngStatus = 206
    SetHeader "Accept-Ranges", "bytes"
    SetHeader "Content-Range", "bytes " + LTRIM$(STR$(a)) + "-" + LTRIM$(STR$(b)) + "/" + LTRIM$(STR$(size))
END SUB

' Answers that the part is past the end of the size bytes.
SUB wnPastEnd (size AS DOUBLE)
    wngStatus = 416
    SetHeader "Accept-Ranges", "bytes"
    SetHeader "Content-Range", "bytes */" + LTRIM$(STR$(size))
    wnSend "text/plain; charset=utf-8", "416 " + StatusText$(416)
END SUB

' Reads count bytes of file from the byte first (from 0) to data, and its size;
' with count -1 all of it, unless it is above wngLargeFile: then nothing. 0
' when it cannot be read.
FUNCTION wnReadPart% (file AS STRING, first AS DOUBLE, count AS DOUBLE, data AS STRING, size AS DOUBLE)
    DIM h AS LONG, ok AS LONG, n AS DOUBLE, at AS _INTEGER64
    h = FREEFILE
    TRY
        OPEN file FOR BINARY ACCESS READ AS #h
        size = LOF(h): n = count
        IF n < 0 THEN
            IF size > wngLargeFile THEN n = 0 ELSE n = size
        END IF
        data = SPACE$(n): at = first + 1
        IF n > 0 THEN GET #h, at, data
        ' it became shorter meanwhile
        ok = (first + n <= size)
    CATCH
        data = ""
    END TRY
    CLOSE #h
    wnReadPart% = ok
END FUNCTION

' The bytes a to b (from 0) of n that a Range header asks for: 1 when there
' are some, 2 when they are past the end, 0 when it is to be left alone (not
' understood, or several parts).
FUNCTION wnRange% (h AS STRING, n AS DOUBLE, a AS DOUBLE, b AS DOUBLE)
    DIM t AS STRING, p AS LONG, f AS STRING, l AS STRING
    wnRange% = 0
    IF LCASE$(LEFT$(h, 6)) <> "bytes=" THEN EXIT FUNCTION
    t = wnTrim$(MID$(h, 7))
    p = INSTR(t, "-"): IF p = 0 THEN EXIT FUNCTION
    f = LEFT$(t, p - 1): l = MID$(t, p + 1)
    IF (f <> "" AND NOT wnDigits(f)) OR (l <> "" AND NOT wnDigits(l)) OR LEN(t) > 31 THEN EXIT FUNCTION
    IF f = "" THEN
        IF l = "" THEN EXIT FUNCTION
        a = n - VAL(l): b = n - 1
        IF a < 0 THEN a = 0
        IF VAL(l) = 0 THEN wnRange% = 2: EXIT FUNCTION
    ELSE
        a = VAL(f): b = n - 1
        IF l <> "" THEN
            IF VAL(l) < a THEN EXIT FUNCTION
            IF VAL(l) < b THEN b = VAL(l)
        END IF
    END IF
    IF a >= n THEN wnRange% = 2 ELSE wnRange% = 1
END FUNCTION

' -1 when tag ("x" with its quotes) is in list, an If-None-Match header, or
' the list is *. W/ makes no difference when weak is -1.
FUNCTION wnHasTag% (list AS STRING, tag AS STRING, weak AS LONG)
    DIM p AS LONG, t AS STRING
    wnHasTag% = 0
    IF wnTrim$(list) = "*" THEN wnHasTag% = -1: EXIT FUNCTION
    IF tag = "" THEN EXIT FUNCTION
    p = 1
    DO
        t = wnNextItem$(list, p)
        IF t = "" THEN EXIT FUNCTION
        IF weak AND LEFT$(t, 2) = "W/" THEN t = MID$(t, 3)
        IF t = tag THEN wnHasTag% = -1: EXIT FUNCTION
    LOOP
END FUNCTION

' The next item of a list with commas from byte p on (1 at first; it moves
' on), without the spaces around it; "" after the last. Empty items do not
' count.
FUNCTION wnNextItem$ (list AS STRING, p AS LONG)
    DIM q AS LONG, t AS STRING
    wnNextItem$ = ""
    DO WHILE p <= LEN(list)
        q = INSTR(p, list, ","): IF q = 0 THEN q = LEN(list) + 1
        t = wnTrim$(MID$(list, p, q - p))
        p = q + 1
        IF t <> "" THEN wnNextItem$ = t: EXIT FUNCTION
    LOOP
END FUNCTION

' The q of ";q=0.8" (RFC 9110 section 12.4.2); 1 when there is none.
FUNCTION wnWeight# (t AS STRING)
    DIM s AS STRING, p AS LONG, v AS DOUBLE
    wnWeight# = 1
    s = LCASE$(t)
    p = INSTR(s, "q=")
    IF p = 0 THEN EXIT FUNCTION
    s = MID$(s, p + 2)
    s = wnTrim$(LEFT$(s, INSTR(s + ";", ";") - 1))
    IF LEN(s) > 5 OR NOT wnIsNumber(s) THEN wnWeight# = 0: EXIT FUNCTION
    v = VAL(s)
    IF v < 0 OR v > 1 THEN v = 0
    wnWeight# = v
END FUNCTION

' -1 when an answer of n bytes of contentType goes packed: WebGzip is on, it
' is text, long enough, and the client takes gzip.
FUNCTION wnZips% (contentType AS STRING, n AS LONG)
    DIM t AS STRING, p AS LONG, e AS STRING, c AS STRING, ok AS LONG
    wnZips% = 0
    IF wngStatus = 206 OR wngStatus = 304 OR n < wngZipMin OR n < 20 THEN EXIT FUNCTION
    t = LCASE$(contentType)
    IF LEFT$(t, 5) <> "text/" AND INSTR(t, "json") = 0 AND INSTR(t, "xml") = 0 AND INSTR(t, "javascript") = 0 THEN EXIT FUNCTION
    IF wnHasHeader("content-encoding") THEN EXIT FUNCTION
    wnVary "Accept-Encoding"
    e = LCASE$(wnAllHeaders$("accept-encoding"))
    p = 1
    DO
        t = wnNextItem$(e, p)
        IF t = "" THEN EXIT DO
        c = wnTrim$(LEFT$(t, INSTR(t + ";", ";") - 1))
        IF c = "gzip" OR c = "x-gzip" THEN ok = (wnWeight#(MID$(t, LEN(c) + 1)) > 0): EXIT DO
        IF c = "*" THEN ok = (wnWeight#(MID$(t, LEN(c) + 1)) > 0)
    LOOP
    wnZips% = ok
END FUNCTION

' content as gzip (RFC 1952): _DEFLATE$ gives the same data in another wrap
' (RFC 1950: 2 bytes before it and 4 after).
FUNCTION wnGzip$ (content AS STRING)
    DIM z AS STRING, h AS STRING
    z = _DEFLATE$(content)
    h = CHR$(31) + CHR$(139) + CHR$(8) + STRING$(6, 0) + CHR$(255)
    wnGzip$ = h + MID$(z, 3, LEN(z) - 6) + _MK$(_UNSIGNED LONG, Hash_Crc32~&(content)) + MKL$(LEN(content))
END FUNCTION

' Answers with the page of WebErrorPage for status; 0 when there is none.
FUNCTION wnErrorPage% (status AS LONG)
    DIM i AS LONG, k AS LONG
    wnErrorPage% = 0
    IF status < 400 THEN EXIT FUNCTION
    FOR i = 1 TO wngErrN
        IF wngErrStatus(i) = status THEN k = i: EXIT FOR
        IF wngErrStatus(i) = 0 THEN k = i
    NEXT
    IF k = 0 THEN EXIT FUNCTION
    IF wnTLoad(wngErrFile(k)) = 0 THEN EXIT FUNCTION
    TemplateSet "status", LTRIM$(STR$(status))
    TemplateSet "message", StatusText$(status)
    wnSend "text/html; charset=utf-8", Template$(wngErrFile(k))
    wnErrorPage% = -1
END FUNCTION

' Whether a request has to go through wnAnsweredBefore.
SUB wnBeforeOn
    wngBefore = (wngCorsFrom <> "" OR wngLimN > 0 OR wngProxy <> 0 OR wngHealthAt <> "" OR wngMetricsAt <> "")
END SUB

' What is done with a request before the loop sees it; -1 when that answered
' it.
FUNCTION wnAnsweredBefore%
    DIM i AS LONG, t AS STRING, secs AS LONG, wait AS LONG, hit AS LONG
    wnAnsweredBefore% = 0
    IF wngProxy THEN
        ' the last address is the one the proxy itself saw
        t = wnAllHeaders$("x-forwarded-for")
        t = wnTrim$(MID$(t, _INSTRREV(t, ",") + 1))
        IF wnIsAddress(t) THEN wngClient = t
    END IF
    IF wngCorsFrom <> "" THEN
        IF wnCors THEN wnSend "", "": wnAnsweredBefore% = -1: EXIT FUNCTION
    END IF
    FOR i = 1 TO wngLimN
        IF wngLimMax(i) > 0 THEN
            hit = (wngLimPath(i) = "")
            IF NOT hit THEN hit = wnLike(wngLimPath(i), wngPath)
            IF hit THEN
                secs = wnWait&("a" + CHR$(i) + wngClient, wngLimMax(i), wngLimSecs(i))
                IF secs > wait THEN wait = secs
            END IF
        END IF
    NEXT
    IF wait > 0 THEN
        SetHeader "Retry-After", LTRIM$(STR$(wait))
        ReplyStatus 429
        wnAnsweredBefore% = -1: EXIT FUNCTION
    END IF
    IF wngMethod <> "GET" AND wngMethod <> "HEAD" THEN EXIT FUNCTION
    IF wngHealthAt <> "" AND wngPath = wngHealthAt THEN
        SetCache 0
        ReplyJson "{" + JsonField$("status", "ok") + "," + JsonPair$("uptime", LTRIM$(STR$(INT((Date_Now - wngStarted) / 1000)))) + "}"
        wnAnsweredBefore% = -1
    ELSEIF wngMetricsAt <> "" AND wngPath = wngMetricsAt THEN
        SetCache 0
        wnSend "text/plain; version=0.0.4; charset=utf-8", wnMetrics$
        wnAnsweredBefore% = -1
    END IF
END FUNCTION

' -1 when t looks like an address (IPv4 or IPv6), not some other text.
FUNCTION wnIsAddress% (t AS STRING)
    DIM i AS LONG
    wnIsAddress% = 0
    IF LEN(t) < 2 OR LEN(t) > 45 THEN EXIT FUNCTION
    FOR i = 1 TO LEN(t)
        IF INSTR("0123456789abcdefABCDEF.:", MID$(t, i, 1)) = 0 THEN EXIT FUNCTION
    NEXT
    wnIsAddress% = -1
END FUNCTION

' The headers for a page of another site (the Fetch standard); -1 when the
' request is only the question before the real one.
FUNCTION wnCors%
    DIM origin AS STRING, t AS STRING, p AS LONG, ok AS LONG
    wnCors% = 0
    origin = RequestHeader$("origin")
    IF wngCorsFrom = "*" THEN
        IF origin = "" THEN EXIT FUNCTION
        SetHeader "Access-Control-Allow-Origin", "*"
    ELSE
        wnVary "Origin"
        IF origin = "" THEN EXIT FUNCTION
        p = 1
        DO
            t = wnNextItem$(wngCorsFrom, p)
            IF t = "" THEN EXIT DO
            IF t = origin THEN ok = -1: EXIT DO
        LOOP
        ' without the header the browser keeps the answer from the page
        IF NOT ok THEN EXIT FUNCTION
        SetHeader "Access-Control-Allow-Origin", origin
        IF wngCorsLogin THEN SetHeader "Access-Control-Allow-Credentials", "true"
    END IF
    IF wngMethod <> "OPTIONS" OR RequestHeader$("access-control-request-method") = "" THEN EXIT FUNCTION
    SetHeader "Access-Control-Allow-Methods", wngCorsVerbs
    t = wngCorsHeads
    IF t = "" THEN t = wnAllHeaders$("access-control-request-headers"): wnVary "Access-Control-Request-Headers"
    IF t <> "" THEN SetHeader "Access-Control-Allow-Headers", t
    SetHeader "Access-Control-Max-Age", LTRIM$(STR$(wngCorsAge))
    wngStatus = 204
    wnCors% = -1
END FUNCTION

' Counts one more of key; the seconds to wait when that is more than count in
' seconds, else 0. A key has 8 places in the table; the one that ends first
' makes room, so the table never grows.
FUNCTION wnWait& (key AS STRING, count AS LONG, seconds AS LONG)
    DIM i AS LONG, k AS LONG, at AS LONG, now AS DOUBLE, found AS LONG
    wnWait& = 0
    IF UBOUND(wngRtKey) = 1 THEN
        REDIM wngRtKey(1 TO wngMaxKeys) AS STRING, wngRtEnd(1 TO wngMaxKeys) AS DOUBLE, wngRtN(1 TO wngMaxKeys) AS LONG
    END IF
    now = Date_Now / 1000
    k = Hash_Crc32~&(key) MOD wngMaxKeys
    FOR i = 0 TO 7
        at = ((k + i) MOD wngMaxKeys) + 1
        IF wngRtKey(at) = key THEN found = at: EXIT FOR
    NEXT
    IF found THEN
        ' over, or the clock went back
        IF wngRtEnd(found) <= now OR wngRtEnd(found) > now + seconds THEN wngRtN(found) = 0
    ELSE
        found = k + 1
        FOR i = 1 TO 7
            at = ((k + i) MOD wngMaxKeys) + 1
            IF wngRtEnd(at) < wngRtEnd(found) THEN found = at
        NEXT
        wngRtKey(found) = key: wngRtN(found) = 0
    END IF
    IF wngRtN(found) = 0 THEN wngRtEnd(found) = now + seconds
    IF wngRtN(found) >= count THEN
        wnWait& = -INT(now - wngRtEnd(found))
    ELSE
        wngRtN(found) = wngRtN(found) + 1
    END IF
END FUNCTION

' The page of WebMetrics (the text format of Prometheus, version 0.0.4).
FUNCTION wnMetrics$
    DIM r AS STRING, i AS LONG, n AS LONG, lf AS STRING
    lf = CHR$(10)
    r = "# HELP webnest_requests_total Answers by status." + lf + "# TYPE webnest_requests_total counter" + lf
    FOR i = 100 TO 599
        IF wngCount(i) THEN r = r + "webnest_requests_total{status=" + CHR$(34) + LTRIM$(STR$(i)) + CHR$(34) + "} " + LTRIM$(STR$(wngCount(i))) + lf
    NEXT
    r = r + "# HELP webnest_sent_bytes_total Bytes of the bodies of answers." + lf + "# TYPE webnest_sent_bytes_total counter" + lf
    r = r + "webnest_sent_bytes_total " + LTRIM$(STR$(CDBL(wngBytes))) + lf
    FOR i = 1 TO wngTop
        IF wngConn(i) <> 0 AND NOT wngKept(i) THEN n = n + 1
    NEXT
    r = r + wnGauge$("uptime_seconds", "Seconds since the start.", INT((Date_Now - wngStarted) / 1000))
    r = r + wnGauge$("connections", "Connections with a request on its way.", n)
    r = r + wnGauge$("sockets", "Open WebSockets.", SocketCount&)
    r = r + wnGauge$("streams", "Open streams and listeners of events.", StreamCount&)
    r = r + wnGauge$("sessions", "Sessions.", wngSesN)
    wnMetrics$ = r
END FUNCTION

FUNCTION wnGauge$ (name AS STRING, help AS STRING, value AS DOUBLE)
    wnGauge$ = "# HELP webnest_" + name + " " + help + CHR$(10) + "# TYPE webnest_" + name + " gauge" + CHR$(10) + "webnest_" + name + " " + LTRIM$(STR$(value)) + CHR$(10)
END FUNCTION

' A line of the access log. n is -1 when the size is not known, whole 0 when
' the request was refused before its headers were taken.
SUB wnLogLine (address AS STRING, request AS STRING, status AS LONG, n AS LONG, whole AS LONG)
    DIM t AS STRING, u AS STRING, q AS STRING
    q = CHR$(34)
    u = "-"
    IF whole AND wngUser <> "" THEN u = wnLogText$(wngUser)
    t = address + " - " + u + " [" + Date_Format$(Date_Now, "%d/%b/%Y:%H:%M:%S %z", -1) + "] " + q + wnLogText$(request) + q + " " + LTRIM$(STR$(status)) + " "
    IF n > 0 THEN t = t + LTRIM$(STR$(n)) ELSE t = t + "-"
    IF wngLogLong AND NOT whole THEN
        t = t + " " + q + "-" + q + " " + q + "-" + q
    ELSEIF wngLogLong THEN
        t = t + " " + q + wnLogText$(wnOr$(RequestHeader$("referer"), "-")) + q + " " + q + wnLogText$(wnOr$(RequestHeader$("user-agent"), "-")) + q
    END IF
    ' opening the file takes longer than an answer: many lines at a time
    IF wngLogLines = "" THEN wngLogAt = wngNow
    wngLogLines = wngLogLines + t + wnLineEnd$
    IF LEN(wngLogLines) > 65536 OR wnSince#(wngLogAt) > 1 THEN wnLogWrite
END SUB

' Writes the lines that wait to the log.
SUB wnLogWrite
    DIM h AS LONG
    IF wngLogLines = "" THEN EXIT SUB
    ' a log that cannot be written (a full disk) must not stop the server
    h = FREEFILE
    TRY
        OPEN wngLogFile FOR APPEND AS #h
        PRINT #h, wngLogLines;
    CATCH
    END TRY
    CLOSE #h
    wngLogLines = ""
END SUB

' What ends a line of a text file here.
FUNCTION wnLineEnd$
    IF INSTR(_OS$, "[WINDOWS]") THEN wnLineEnd$ = CHR$(13) + CHR$(10) ELSE wnLineEnd$ = CHR$(10)
END FUNCTION

FUNCTION wnOr$ (a AS STRING, b AS STRING)
    IF a = "" THEN wnOr$ = b ELSE wnOr$ = a
END FUNCTION

' s for the log: quotes and control characters cannot end the field or the
' line. Letters above ASCII are kept.
FUNCTION wnLogText$ (s AS STRING)
    DIM r AS STRING, i AS LONG, a AS LONG
    FOR i = 1 TO LEN(s)
        a = ASC(s, i)
        IF a = 34 OR a = 92 THEN
            r = r + "\" + CHR$(a)
        ELSEIF a < 32 OR a = 127 THEN
            r = r + "\x" + LCASE$(RIGHT$("0" + HEX$(a), 2))
        ELSE
            r = r + CHR$(a)
        END IF
    NEXT
    wnLogText$ = r
END FUNCTION

' The most bytes a request may have, by its first line.
FUNCTION wnBodyLimit& (line1 AS STRING)
    DIM p AS LONG, t AS STRING, i AS LONG
    wnBodyLimit& = wngMaxBody
    p = INSTR(line1, " ")
    t = MID$(line1, p + 1)
    t = LEFT$(t, INSTR(t + " ", " ") - 1)
    t = LEFT$(t, INSTR(t + "?", "?") - 1)
    IF p = 0 OR LEFT$(t, 1) <> "/" THEN EXIT FUNCTION
    t = wnTrimSlash$(t)
    FOR i = 1 TO wngMbN
        IF wnLike(wngMbPath(i), t) THEN wnBodyLimit& = wngMbMax(i): EXIT FUNCTION
    NEXT
END FUNCTION

'-------------------------------------------------------------------------------
' The module's own: forms
'-------------------------------------------------------------------------------

' -1 when the request is a form in parts; they are read the first time.
FUNCTION wnIsMultipart%
    DIM t AS STRING, b AS STRING
    wnIsMultipart% = 0
    IF wngPtRead THEN wnIsMultipart% = (wngPtRead = 1): EXIT FUNCTION
    wngPtRead = 2
    t = RequestHeader$("content-type")
    IF LCASE$(LEFT$(t, 19)) <> "multipart/form-data" THEN EXIT FUNCTION
    wngPtRead = 1: wnIsMultipart% = -1
    b = wnHeadParam$(t, "boundary")
    IF b <> "" AND LEN(b) <= 70 THEN wnParts "--" + b
END FUNCTION

' Finds the parts of the body (RFC 7578, and RFC 2046 section 5.1): each is
' between two lines that begin with mark, and has header lines and a value. A
' part without its end is left out, and so are those after the first 1000.
SUB wnParts (mark AS STRING)
    DIM p AS LONG, q AS LONG, h AS LONG, crlf AS STRING, head AS STRING, d AS STRING, f AS STRING, t AS STRING, n AS LONG
    crlf = CHR$(13) + CHR$(10)
    p = wnMark&(mark, 1)
    DO WHILE p > 0 AND n < wngMaxParts
        n = n + 1
        p = p + LEN(mark)
        IF MID$(wngBody, p, 2) = "--" THEN EXIT SUB
        p = INSTR(p, wngBody, crlf)
        IF p = 0 THEN EXIT SUB
        q = wnMark&(mark, p)
        IF q = 0 THEN EXIT SUB
        ' the header lines, up to 8 KB; q - 2 is the line end before the mark,
        ' which is not of the value
        h = q - 2 - p: IF h > 8196 THEN h = 8196
        head = MID$(wngBody, p, h)
        h = INSTR(head, crlf + crlf)
        IF h > 0 THEN
            head = LEFT$(head, h - 1) + crlf
            h = p + h - 1
            d = wnPartHead$(head, "content-disposition")
            f = wnHeadParam$(d, "name")
            IF LCASE$(LEFT$(d, 9)) = "form-data" AND f <> "" THEN
                t = wnPartHead$(head, "content-type")
                wnAddPart f, d, t, h + 4, q - 2 - (h + 4)
            END IF
        END IF
        p = q
    LOOP
END SUB

' Where the next line that begins with mark starts, from byte p on; 0 when
' there is none.
FUNCTION wnMark& (mark AS STRING, p AS LONG)
    DIM q AS LONG, e AS LONG
    q = p
    DO
        q = INSTR(q, wngBody, mark)
        IF q = 0 THEN wnMark& = 0: EXIT FUNCTION
        e = q + LEN(mark)
        IF q = 1 OR (q > 2 AND MID$(wngBody, q - 2, 2) = CHR$(13) + CHR$(10)) THEN
            ' only -- or spaces and the line end may follow, or it is a value
            IF MID$(wngBody, e, 2) = "--" THEN wnMark& = q: EXIT FUNCTION
            DO WHILE MID$(wngBody, e, 1) = " " OR MID$(wngBody, e, 1) = CHR$(9)
                e = e + 1
            LOOP
            IF MID$(wngBody, e, 2) = CHR$(13) + CHR$(10) THEN wnMark& = q: EXIT FUNCTION
        END IF
        q = q + LEN(mark)
    LOOP
END FUNCTION

SUB wnAddPart (field AS STRING, disposition AS STRING, contentType AS STRING, at AS LONG, bytes AS LONG)
    DIM n AS LONG, isFile AS LONG, name AS STRING
    name = wnHeadParam$(disposition, "filename")
    isFile = (INSTR(LCASE$(disposition), "filename=") > 0)
    ' a file field in which nothing was chosen
    IF isFile AND name = "" AND bytes = 0 THEN EXIT SUB
    n = wngPtN + 1
    IF n > UBOUND(wngPtField) THEN
        REDIM _PRESERVE wngPtField(1 TO n * 2) AS STRING, wngPtName(1 TO n * 2) AS STRING, wngPtType(1 TO n * 2) AS STRING
        REDIM _PRESERVE wngPtAt(1 TO n * 2) AS LONG, wngPtLen(1 TO n * 2) AS LONG, wngPtIsFile(1 TO n * 2) AS LONG
    END IF
    wngPtN = n
    wngPtField(n) = field: wngPtName(n) = name: wngPtType(n) = contentType
    wngPtAt(n) = at: wngPtLen(n) = bytes: wngPtIsFile(n) = isFile
END SUB

' The number of the number-th file (or value, when isFile is 0) of field in
' the parts; 0 when there is none.
FUNCTION wnPart& (field AS STRING, isFile AS LONG, number AS LONG)
    DIM i AS LONG, n AS LONG
    wnPart& = 0
    IF NOT wnIsMultipart THEN EXIT FUNCTION
    FOR i = 1 TO wngPtN
        IF wngPtIsFile(i) = isFile AND (wngPtField(i) = field OR (isFile AND field = "")) THEN
            n = n + 1
            IF n = number THEN wnPart& = i: EXIT FUNCTION
        END IF
    NEXT
END FUNCTION

' The value of header name (lower case) in the header lines of a part.
FUNCTION wnPartHead$ (head AS STRING, name AS STRING)
    DIM p AS LONG, q AS LONG, ln AS STRING, c AS LONG
    wnPartHead$ = ""
    p = 1
    DO WHILE p < LEN(head)
        q = INSTR(p, head, CHR$(13) + CHR$(10))
        ln = MID$(head, p, q - p)
        c = INSTR(ln, ":")
        IF c > 1 THEN
            IF LCASE$(LEFT$(ln, c - 1)) = name THEN wnPartHead$ = wnTrim$(MID$(ln, c + 1)): EXIT FUNCTION
        END IF
        p = q + 2
    LOOP
END FUNCTION

' The parameter name (lower case) of a header value: boundary of
' multipart/form-data; boundary="x". A \ in quotes takes the next sign as it is
' only before " and \, for the paths old browsers send have one too.
FUNCTION wnHeadParam$ (v AS STRING, name AS STRING)
    DIM p AS LONG, e AS LONG, k AS STRING, r AS STRING, c AS STRING
    wnHeadParam$ = ""
    p = INSTR(v, ";")
    DO WHILE p > 0 AND p < LEN(v)
        e = INSTR(p, v, "="): IF e = 0 THEN EXIT FUNCTION
        k = LCASE$(wnTrim$(MID$(v, p + 1, e - p - 1)))
        p = e + 1: r = ""
        IF MID$(v, p, 1) = CHR$(34) THEN
            p = p + 1
            DO WHILE p <= LEN(v)
                c = MID$(v, p, 1)
                IF c = CHR$(34) THEN EXIT DO
                IF c = "\" AND (MID$(v, p + 1, 1) = CHR$(34) OR MID$(v, p + 1, 1) = "\") THEN p = p + 1: c = MID$(v, p, 1)
                r = r + c: p = p + 1
            LOOP
            p = INSTR(p + 1, v, ";")
        ELSE
            e = INSTR(p, v, ";"): IF e = 0 THEN e = LEN(v) + 1
            r = wnTrim$(MID$(v, p, e - p)): p = e
        END IF
        IF k = name THEN wnHeadParam$ = wnQuoteBack$(r): EXIT FUNCTION
    LOOP
END FUNCTION

' Browsers write " in a name as %22 (the HTML standard).
FUNCTION wnQuoteBack$ (s AS STRING)
    DIM r AS STRING, p AS LONG
    r = s
    p = INSTR(r, "%22")
    DO WHILE p
        r = LEFT$(r, p - 1) + CHR$(34) + MID$(r, p + 3)
        p = INSTR(p, r, "%22")
    LOOP
    wnQuoteBack$ = r
END FUNCTION

' name without folders, control characters and what Windows does not take in
' a file name.
FUNCTION wnSafeName$ (name AS STRING)
    DIM s AS STRING, r AS STRING, i AS LONG, a AS LONG, stem AS STRING
    s = wnUtf8$(name)
    FOR i = LEN(s) TO 1 STEP -1
        IF MID$(s, i, 1) = "/" OR MID$(s, i, 1) = "\" THEN EXIT FOR
    NEXT
    s = MID$(s, i + 1)
    FOR i = 1 TO LEN(s)
        a = ASC(s, i)
        IF a >= 32 AND a <> 127 THEN
            IF INSTR("<>:|?*" + CHR$(34), CHR$(a)) THEN r = r + "_" ELSE r = r + CHR$(a)
        END IF
    NEXT
    IF LEN(r) > 200 THEN
        ' whole characters of the start, and the extension
        i = _INSTRREV(r, ".")
        IF i > 0 AND LEN(r) - i < 16 THEN stem = MID$(r, i)
        i = 200 - LEN(stem)
        DO WHILE i > 0
            IF (ASC(r, i + 1) AND 192) <> 128 THEN EXIT DO
            i = i - 1
        LOOP
        r = LEFT$(r, i) + stem
    END IF
    DO WHILE LEFT$(r, 1) = " " OR LEFT$(r, 1) = "."
        r = MID$(r, 2)
    LOOP
    DO WHILE RIGHT$(r, 1) = " " OR RIGHT$(r, 1) = "."
        r = LEFT$(r, LEN(r) - 1)
    LOOP
    ' the names of devices in Windows, with any extension
    stem = UCASE$(RTRIM$(LEFT$(r, INSTR(r + ".", ".") - 1)))
    IF INSTR("|CON|PRN|AUX|NUL|CONIN$|CONOUT$|", "|" + stem + "|") THEN r = "_" + r
    IF (LEFT$(stem, 3) = "COM" OR LEFT$(stem, 3) = "LPT") AND LEN(stem) >= 4 AND LEN(stem) <= 5 THEN r = "_" + r
    IF r = "" THEN r = "file"
    wnSafeName$ = r
END FUNCTION

' Writes data to file, over what was there; 0 when it cannot be written.
FUNCTION wnWriteFile% (file AS STRING, data AS STRING)
    DIM h AS LONG, ok AS LONG
    h = FREEFILE
    TRY
        OPEN file FOR OUTPUT AS #h
        PRINT #h, data;
        ok = -1
    CATCH
        ok = 0
    END TRY
    TRY
        CLOSE #h
    CATCH
        ok = 0
    END TRY
    wnWriteFile% = ok
END FUNCTION

'-------------------------------------------------------------------------------
' The module's own: streams, timers, the end
'-------------------------------------------------------------------------------

' Moves connection i to the answers that go on; its place, or 0 when all are
' taken.
FUNCTION wnKeep& (i AS LONG, kind AS LONG)
    DIM k AS LONG
    wnKeep& = 0
    FOR k = 1 TO wngMaxStreams
        IF wngStKind(k) = 0 THEN EXIT FOR
    NEXT
    IF k > wngMaxStreams THEN EXIT FUNCTION
    wngStConn(k) = wngConn(i): wngStKind(k) = kind: wngStId(k) = 0: wngStPath(k) = wngPath
    wngStLast(k) = wngNow: wngStSince(k) = wngNow: wngStSent(k) = 0
    wnFree i
    wngStN = wngStN + 1
    wnKeep& = k
END FUNCTION

SUB wnStreamPut (i AS LONG, bytes AS STRING)
    IF _CONNECTED(wngStConn(i)) = 0 THEN wnStreamDrop i: EXIT SUB
    PUT #wngStConn(i), , bytes
    wngStLast(i) = wngNow
    wngStSent(i) = wngStSent(i) + LEN(bytes)
    wngBytes = wngBytes + LEN(bytes)
END SUB

SUB wnStreamDrop (i AS LONG)
    IF wngStKind(i) = 4 THEN wngLongN = wngLongN - 1
    IF wngStConn(i) THEN CLOSE wngStConn(i)
    wngStConn(i) = 0: wngStKind(i) = 0: wngStId(i) = 0: wngStPath(i) = ""
    wngStN = wngStN - 1
END SUB

' Looks after the answers that go on, 20 times a second: those whose other
' side has gone end; listeners of events that heard nothing for 15 seconds get
' a comment, so that no proxy between closes the connection.
SUB wnPollStreams
    DIM i AS LONG, a AS STRING
    IF wnSince#(wngStPoll) < 0.05 THEN EXIT SUB
    wngStPoll = wngNow
    FOR i = 1 TO wngMaxStreams
        IF wngStKind(i) THEN
            GET #wngStConn(i), , a
            IF _CONNECTED(wngStConn(i)) = 0 THEN
                wnStreamDrop i
            ELSEIF wngStKind(i) = 4 THEN
                ' slower than 32 KB a second is cut off in the end
                IF wnSince#(wngStSince(i)) > wngStLong(i) THEN wnStreamDrop i
            ELSEIF wngStKind(i) = 3 THEN
                IF wnSince#(wngStLast(i)) > 15 THEN wnStreamPut i, ":" + CHR$(10) + CHR$(10)
            END IF
        END IF
    NEXT
END SUB

' The answer i, of bytes, is given to the system and closed when all of it is sent.
SUB wnLong (i AS LONG, bytes AS DOUBLE)
    DIM a AS STRING, p AS LONG, ip AS STRING, k AS LONG, port AS LONG, h AS STRING, bytes4 AS STRING
    wngStKind(i) = 4: wngStSince(i) = wngNow: wngStLong(i) = 30 + bytes / 32768
    wngLongN = wngLongN + 1: wngStEmpty(i) = 0: wngStKey(i) = ""
    IF INSTR(_OS$, "WIN") THEN EXIT SUB
    ' TCP/IP:port:1.2.3.4, with the two bytes of the port in turn, is
    ' :this port 04030201:port in the list of Linux, in hex digits
    a = _CONNECTIONADDRESS(wngStConn(i))
    p = _INSTRREV(a, ":"): ip = MID$(a, p + 1) + "."
    port = VAL(MID$(a, 8, p - 8))
    FOR k = 1 TO 4
        h = RIGHT$("0" + HEX$(VAL(LEFT$(ip, INSTR(ip, ".") - 1))), 2) + h
        bytes4 = bytes4 + CHR$(VAL(LEFT$(ip, INSTR(ip, ".") - 1)))
        ip = MID$(ip, INSTR(ip, ".") + 1)
    NEXT
    $IF MAC THEN
        wngStKey(i) = wnSocketOf$(CHR$(port AND 255) + CHR$(port \ 256) + bytes4)
        EXIT SUB
    $END IF
    wngStKey(i) = ":" + RIGHT$("000" + HEX$(wngPort), 4) + " " + h + ":" + RIGHT$("0" + HEX$(port AND 255), 2) + RIGHT$("0" + HEX$(port \ 256), 2) + " "
END SUB

$IF MAC THEN
    ' The number of the socket whose other side has this port and address (6 bytes
    ' as the network has them), as text; "" when there is none.
    FUNCTION wnSocketOf$ (peer AS STRING)
        DIM s AS LONG, a AS STRING, size AS LONG
        wnSocketOf$ = ""
        FOR s = 0 TO 1023
            a = STRING$(128, 0): size = 128
            IF wnPeerName(s, _OFFSET(a), _OFFSET(size)) = 0 THEN
                IF MID$(a, 3, 6) = peer THEN wnSocketOf$ = LTRIM$(STR$(s)): EXIT FUNCTION
            END IF
        NEXT
    END FUNCTION

    ' How many bytes the system still has to send on socket s; -1 when it does not say.
    FUNCTION wnUnsent& (s AS LONG)
        DIM n AS LONG, size AS LONG
        size = 4
        IF wnSocketOption(s, &HFFFF&, &H1024, _OFFSET(n), _OFFSET(size)) = 0 THEN wnUnsent& = n ELSE wnUnsent& = -1 ' SOL_SOCKET, SO_NWRITE
    END FUNCTION
$END IF

' Closes the long answers that are sent. A program is not told what waits to be
' sent, but Linux lists it for all connections, and macOS says it of a socket.
SUB wnPollLong
    DIM h AS LONG, part AS STRING, all AS STRING, i AS LONG, p AS LONG, t AS DOUBLE
    IF INSTR(_OS$, "WIN") THEN EXIT SUB
    IF wnSince#(wngLongAt) < 0.005 + wngLongTook * 4 THEN EXIT SUB
    ' _CONNECTED passes on what waits in the program
    FOR i = 1 TO wngMaxStreams
        IF wngStKind(i) = 4 THEN p = _CONNECTED(wngStConn(i))
    NEXT
    t = TIMER(.001): wngLongAt = wngNow
    $IF MAC THEN
        FOR i = 1 TO wngMaxStreams
            IF wngStKind(i) = 4 AND wngStKey(i) <> "" THEN
                IF wnUnsent&(VAL(wngStKey(i))) <> 0 THEN
                    wngStEmpty(i) = 0
                ELSEIF wngStEmpty(i) THEN
                    wnStreamDrop i ' twice empty: nothing came after it
                ELSE
                    wngStEmpty(i) = -1
                END IF
            END IF
        NEXT
        EXIT SUB
    $END IF
    h = FREEFILE
    TRY
        ' its length is said to be 0, so it is read until a piece is not full
        OPEN "/proc/net/tcp" FOR BINARY ACCESS READ AS #h
        DO
            part = SPACE$(65536)
            GET #h, , part
            all = all + part
        LOOP UNTIL INSTR(RIGHT$(part, 200), CHR$(10)) = 0
    CATCH
        all = ""
    END TRY
    CLOSE #h
    wngLongTook = TIMER(.001) - t: IF wngLongTook < 0 THEN wngLongTook = 0
    IF all = "" THEN EXIT SUB
    FOR i = 1 TO wngMaxStreams
        IF wngStKind(i) = 4 THEN
            ' after the addresses: the state (2 digits), a space, the bytes to send
            p = INSTR(all, wngStKey(i))
            IF p > 0 AND MID$(all, p + LEN(wngStKey(i)) + 3, 8) <> "00000000" THEN
                wngStEmpty(i) = 0
            ELSEIF wngStEmpty(i) THEN
                wnStreamDrop i ' twice empty or not there: nothing came after it
            ELSE
                wngStEmpty(i) = -1
            END IF
        END IF
    NEXT
END SUB

' -1 when a timer is due: this turn is its turn. The one due longest first.
FUNCTION wnPollTimers%
    DIM i AS LONG, k AS LONG, now AS DOUBLE
    wnPollTimers% = 0
    now = Date_Now / 1000
    FOR i = 1 TO wngTmN
        ' the clock went back: count from now
        IF wngTmDue(i) > now + wngTmEvery(i) THEN wngTmDue(i) = now + wngTmEvery(i)
        IF wngTmDue(i) <= now THEN
            IF k = 0 THEN
                k = i
            ELSEIF wngTmDue(i) < wngTmDue(k) THEN
                k = i
            END IF
        END IF
    NEXT
    IF k = 0 THEN EXIT FUNCTION
    wngTmNow = wngTmName(k)
    ' turns that were missed are not made up for
    wngTmDue(k) = wngTmDue(k) + wngTmEvery(k)
    IF wngTmDue(k) <= now THEN wngTmDue(k) = now + wngTmEvery(k)
    IF wngTmLeft(k) > 0 THEN
        wngTmLeft(k) = wngTmLeft(k) - 1
        IF wngTmLeft(k) = 0 THEN wnTimerDrop k
    END IF
    wngTmTurn = -1
    wnNoRequest ""
    wngEvKind = 4: wngEvId = 0: wngEvPath = "": wngEvText = ""
    wnPollTimers% = -1
END FUNCTION

SUB wnTimerDrop (i AS LONG)
    DIM n AS LONG
    n = wngTmN
    wngTmName(i) = wngTmName(n): wngTmEvery(i) = wngTmEvery(n)
    wngTmDue(i) = wngTmDue(n): wngTmLeft(i) = wngTmLeft(n)
    wngTmN = n - 1
END SUB

' -1 when nothing is left to do after WebShutdown, or its time is over.
FUNCTION wnAllDone%
    DIM i AS LONG
    wnAllDone% = -1
    IF Date_Now >= wngFinalEnd THEN EXIT FUNCTION
    FOR i = 1 TO wngMaxConns
        IF wngConn(i) THEN
            ' one that has sent nothing in a moment has no request
            IF wngHave(i) > 0 OR wngNeed(i) > 0 OR wngRefused(i) OR (NOT wngKept(i) AND wnSince#(wngSince(i)) < 0.2) THEN wnAllDone% = 0: EXIT FUNCTION
        END IF
    NEXT
    FOR i = 1 TO wngMaxSockets
        IF wngSkState(i) THEN wnAllDone% = 0: EXIT FUNCTION
    NEXT
    IF wngStN THEN wnAllDone% = 0
END FUNCTION

' Socket i has sent nothing now: asks whether it is there when it is quiet for
' long, and ends it when the answer does not come.
SUB wnSockAlive (i AS LONG)
    IF wnSince#(wngSkHeard(i)) < wngSkAlive THEN EXIT SUB
    IF wngSkPing(i) THEN
        wngSkCode(i) = 1006
        wnSockDrop i
        wngSkState(i) = 3
    ELSE
        wngSkPing(i) = -1: wngSkHeard(i) = wngNow
        wnSockFrame i, 9, ""
    END IF
END SUB

'-------------------------------------------------------------------------------
' The module's own: the file of the sessions
'-------------------------------------------------------------------------------

' Writes the sessions when it is time: a second after a value changed, a
' minute after one was only used; less often when the file takes long.
SUB wnSessionsDue
    DIM gap AS DOUBLE, now AS DOUBLE
    IF wngSfFile = "" THEN wngSfDirty = 0: EXIT SUB
    now = Date_Now / 1000
    gap = 1: IF wngSfDirty = 1 THEN gap = 60
    IF wngSfTook * 20 > gap THEN gap = wngSfTook * 20
    IF wngSfAt = 0 OR wngSfAt > now THEN wngSfAt = now
    IF now - wngSfAt >= gap THEN wnSessionsWrite
END SUB

' The file: a line, for each session its id, the time it was used last and its
' values, and the CRC-32 of all that. It is written beside and put in place
' whole, so a program that is cut off leaves the old one.
SUB wnSessionsWrite
    DIM r AS STRING, i AS LONG, start AS DOUBLE, tmp AS STRING
    wngSfDirty = 0
    IF wngSfFile = "" THEN EXIT SUB
    start = Date_Now / 1000
    r = "webnest sessions 1" + CHR$(10)
    FOR i = 1 TO wngSesN
        r = r + MKL$(LEN(wngSesId(i))) + wngSesId(i) + MKD$(wngSesSeen(i)) + MKL$(LEN(wngSesData(i))) + wngSesData(i)
    NEXT
    r = r + _MK$(_UNSIGNED LONG, Hash_Crc32~&(r))
    tmp = wngSfFile + ".new"
    IF wnWriteFile(tmp, r) THEN
        TRY
            IF _FILEEXISTS(wngSfFile) THEN KILL wngSfFile
            NAME tmp AS wngSfFile
        CATCH
            wngSfDirty = 1 ' another program has it open: later
        END TRY
    ELSE
        wngSfDirty = 1
    END IF
    wngSfAt = Date_Now / 1000: wngSfTook = wngSfAt - start
END SUB

' Reads the file of the sessions; one that is broken is no session at all.
SUB wnSessionsRead
    DIM r AS STRING, p AS LONG, n AS LONG, id AS STRING, seen AS DOUBLE, file AS STRING, now AS DOUBLE, head AS STRING
    head = "webnest sessions 1" + CHR$(10)
    file = wngSfFile
    IF NOT _FILEEXISTS(file) THEN file = file + ".new" ' cut off between the two steps
    IF NOT _FILEEXISTS(file) THEN EXIT SUB
    IF NOT wnReadFile(file, r) THEN r = "?"
    IF r <> "" AND LEFT$(r, LEN(head)) <> head THEN
        PRINT "webnest: "; file; " is not a file of sessions (it is left alone)"
        wngSfFile = "": EXIT SUB
    END IF
    IF LEN(r) < LEN(head) + 4 THEN EXIT SUB
    IF _MK$(_UNSIGNED LONG, Hash_Crc32~&(LEFT$(r, LEN(r) - 4))) <> RIGHT$(r, 4) THEN EXIT SUB
    now = wnUnixTime&&
    p = LEN(head) + 1
    wngSesN = 0: wngSesCur = 0
    DO WHILE p + 16 <= LEN(r) - 3 AND wngSesN < wngMaxSessions
        n = CVL(MID$(r, p, 4)): id = MID$(r, p + 4, n): p = p + 4 + n
        seen = CVD(MID$(r, p, 8)): n = CVL(MID$(r, p + 8, 4))
        IF now - seen <= wngSesAge THEN
            wngSesN = wngSesN + 1
            IF wngSesN > UBOUND(wngSesId) THEN
                REDIM _PRESERVE wngSesId(1 TO wngSesN * 2) AS STRING
                REDIM _PRESERVE wngSesSeen(1 TO wngSesN * 2) AS DOUBLE
                REDIM _PRESERVE wngSesData(1 TO wngSesN * 2) AS STRING
            END IF
            wngSesId(wngSesN) = id: wngSesSeen(wngSesN) = seen: wngSesData(wngSesN) = MID$(r, p + 12, n)
        END IF
        p = p + 12 + n
    LOOP
END SUB
