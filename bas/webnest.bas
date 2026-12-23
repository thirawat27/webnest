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
'   logins                   PasswordHash, PasswordCheck, SessionSet, SessionGet,
'                            CsrfField, CsrfCheck, SetSignedCookie, JwtMake
'   WebSockets               WebSocketRoute "/chat"
'                            IF SocketMessage("/chat") THEN SocketBroadcast SocketText
'
' Written in QBNex BASIC only, on top of _OPENHOST: HTTP/1.1, one request on a
' connection, many connections at a time; WebSocket connections stay open.
' Text is UTF-8.
'
' Names that start with wn are the module's own and may change.
'===============================================================================

'$IMPORT:'webnest_template'
'$IMPORT:'webnest_markdown'
'$IMPORT:'webnest_crypto'

CONST wngMaxConns = 64 ' connections open at a time
CONST wngMaxHeaders = 64 ' header lines kept of a request
CONST wngMaxParams = 16 ' :name parts of a route

' the server
DIM SHARED wngHost AS LONG, wngPort AS LONG, wngOpen AS LONG, wngStop AS LONG, wngQuiet AS LONG
DIM SHARED wngMaxBody AS LONG, wngTimeout AS DOUBLE, wngServed AS LONG
DIM SHARED wngFilesAt AS STRING, wngFilesDir AS STRING

' the connections: handle, bytes read, when it opened, bytes the request
' needs, -1 when it is refused and only read empty, when bytes came last
DIM SHARED wngConn(1 TO 64) AS LONG, wngBuf(1 TO 64) AS STRING
DIM SHARED wngSince(1 TO 64) AS DOUBLE, wngNeed(1 TO 64) AS LONG
DIM SHARED wngRefused(1 TO 64) AS LONG, wngLast(1 TO 64) AS DOUBLE

' the turn: when it began (TIMER), the connection taken last, -1 when the
' sockets come before the requests
DIM SHARED wngBusyAt AS DOUBLE, wngNow AS DOUBLE, wngConnNext AS LONG, wngSockFirst AS LONG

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

' the socket event being answered: kind (0 none, 1 opened, 2 message,
' 3 closed), socket id, path, message, binary, close code
DIM SHARED wngEvKind AS LONG, wngEvId AS LONG, wngEvPath AS STRING, wngEvText AS STRING
DIM SHARED wngEvBinary AS LONG, wngEvCode AS LONG

' sessions: id, last use (Unix seconds), values; the session of the request
REDIM SHARED wngSesId(1 TO 16) AS STRING, wngSesSeen(1 TO 16) AS DOUBLE, wngSesData(1 TO 16) AS STRING
DIM SHARED wngSesN AS LONG, wngSesCur AS LONG, wngSesAge AS LONG, wngSecret AS STRING
CONST wngMaxSessions = 10000

wngMaxBody = 8388608
wngTimeout = 10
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
    IF NOT wngQuiet THEN PRINT "webnest: http://localhost:" + LTRIM$(STR$(port)) + "/"
END SUB

' Waits for the next request and gives -1 when it is there; 0 once WebStop
' was called (after the request being answered). The loop of a server:
'   DO WHILE WebOpen ... LOOP
FUNCTION WebOpen%
    DIM d AS DOUBLE
    DO
        IF WebPoll THEN WebOpen% = -1: EXIT FUNCTION
        IF NOT wngOpen THEN WebOpen% = 0: EXIT FUNCTION
        ' the next request often comes at once: no sleep, which takes 2 ms or
        ' more, just after an answer. A clock that went back means sleep too
        d = TIMER(.001) - wngBusyAt
        IF d < 0 OR d > .002 THEN _DELAY 0.002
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
    wnAccept
    ' requests and socket events take turns, so many of one never hold up the
    ' other
    IF wngSockFirst THEN
        IF wnPollSockets THEN WebPoll% = -1: EXIT FUNCTION
        IF wnPollRequests THEN WebPoll% = -1
    ELSE
        IF wnPollRequests THEN WebPoll% = -1: EXIT FUNCTION
        IF wnPollSockets THEN WebPoll% = -1
    END IF
END FUNCTION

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
' decoded; whenMissing when it is not there. VAL of text from outside can stop
' the program: VAL("&H" and 17 digits) is an Overflow error.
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
SUB ReplyFile (file AS STRING)
    DIM data AS STRING
    IF NOT _FILEEXISTS(file) THEN ReplyStatus 404: EXIT SUB
    IF NOT wnReadFile(file, data) THEN ReplyStatus 503: EXIT SUB
    wnSend MimeType$(file), data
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
    IF t = "" THEN t = LTRIM$(STR$(status)) + " " + StatusText$(status)
    wngStatus = status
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
    IF maxAge > 0 THEN ends = wnUnixTime&& + maxAge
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
    wngSesId(wngSesCur) = RandomToken$
    SetSignedCookie "wn_session", wngSesId(wngSesCur)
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
    FOR i = 1 TO wngMaxSockets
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
    FOR i = 1 TO wngMaxSockets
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

' "name": "text" for a JSON object: "{" + JsonField("name", n$) + "}".
FUNCTION JsonField$ (name AS STRING, text AS STRING)
    JsonField$ = JsonText$(name) + ":" + JsonText$(text)
END FUNCTION

' "name": value for a JSON object; value is JSON already (a number, true, an
' object): "{" + JsonPair("age", "30") + "}". For text there is JsonField.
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
        CASE 101: StatusText$ = "Switching Protocols"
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
        CASE 410: StatusText$ = "Gone"
        CASE 411: StatusText$ = "Length Required"
        CASE 413: StatusText$ = "Content Too Large"
        CASE 415: StatusText$ = "Unsupported Media Type"
        CASE 422: StatusText$ = "Unprocessable Content"
        CASE 426: StatusText$ = "Upgrade Required"
        CASE 429: StatusText$ = "Too Many Requests"
        CASE 431: StatusText$ = "Request Header Fields Too Large"
        CASE 500: StatusText$ = "Internal Server Error"
        CASE 501: StatusText$ = "Not Implemented"
        CASE 502: StatusText$ = "Bad Gateway"
        CASE 503: StatusText$ = "Service Unavailable"
        CASE 504: StatusText$ = "Gateway Timeout"
        CASE ELSE: StatusText$ = "Status"
    END SELECT
END FUNCTION

'-------------------------------------------------------------------------------
' The module's own
'-------------------------------------------------------------------------------

' -1 when a request is whole and is the current one now. The connections are
' looked at from the one after the last taken, so every one has its turn.
FUNCTION wnPollRequests%
    DIM i AS LONG, k AS LONG
    wnPollRequests% = 0
    FOR k = 1 TO wngMaxConns
        i = ((wngConnNext + k - 1) MOD wngMaxConns) + 1
        IF wngConn(i) THEN
            IF wnRead(i) THEN
                IF wnStart(i) THEN wngConnNext = i: wngSockFirst = -1: wnPollRequests% = -1: EXIT FUNCTION
            END IF
        END IF
    NEXT
END FUNCTION

' -1 when a socket has an event, the current one now; from a different socket
' each time so every one has its turn.
FUNCTION wnPollSockets%
    DIM i AS LONG, k AS LONG
    wnPollSockets% = 0
    FOR k = 1 TO wngMaxSockets
        i = ((wngSkNext + k - 1) MOD wngMaxSockets) + 1
        IF wngSkState(i) THEN
            IF wnSockPoll(i) THEN wngSkNext = i: wngSockFirst = 0: wnPollSockets% = -1: EXIT FUNCTION
        END IF
    NEXT
END FUNCTION

' Takes the connections that are waiting, while there is room. When there is
' none, a connection that sent nothing for a second makes room.
SUB wnAccept
    DIM c AS LONG, i AS LONG, slot AS LONG
    DO
        slot = 0
        FOR i = 1 TO wngMaxConns
            IF wngConn(i) = 0 THEN slot = i: EXIT FOR
        NEXT
        IF slot = 0 THEN slot = wnIdleConn&
        IF slot = 0 THEN EXIT SUB
        c = _OPENCONNECTION(wngHost)
        IF c = 0 THEN EXIT SUB
        wnDrop slot
        wngConn(slot) = c: wngSince(slot) = wngNow
    LOOP
END SUB

' The connection that has been open longest (more than a second) and sent
' nothing; 0 when there is none.
FUNCTION wnIdleConn&
    DIM i AS LONG, a AS STRING, longest AS DOUBLE
    wnIdleConn& = 0
    longest = 1
    FOR i = 1 TO wngMaxConns
        IF wngBuf(i) = "" THEN
            GET #wngConn(i), , a
            IF LEN(a) THEN
                IF wngRefused(i) THEN wngLast(i) = wngNow ELSE wngBuf(i) = a
            ELSEIF wnSince#(wngSince(i)) > longest THEN
                longest = wnSince#(wngSince(i)): wnIdleConn& = i
            END IF
        END IF
    NEXT
END FUNCTION

' Reads what connection i sent; -1 when its request is whole.
FUNCTION wnRead% (i AS LONG)
    DIM a AS STRING, he AS LONG, head AS STRING, n AS DOUBLE, status AS LONG
    wnRead% = 0
    GET #wngConn(i), , a
    IF wngRefused(i) THEN
        IF LEN(a) THEN wngLast(i) = wngNow
        IF _CONNECTED(wngConn(i)) = 0 OR wnSince#(wngLast(i)) > 0.5 OR wnSince#(wngSince(i)) > wngTimeout THEN wnDrop i
        EXIT FUNCTION
    END IF
    IF LEN(a) THEN wngBuf(i) = wngBuf(i) + a
    IF wngNeed(i) = 0 THEN
        he = INSTR(wngBuf(i), CHR$(13) + CHR$(10) + CHR$(13) + CHR$(10))
        IF he > 65536 OR (he = 0 AND LEN(wngBuf(i)) > 65536) THEN wnRefuse i, 431: EXIT FUNCTION
        IF he THEN
            head = LCASE$(LEFT$(wngBuf(i), he + 1))
            status = wnHeadStatus(head, n)
            IF status THEN wnRefuse i, status: EXIT FUNCTION
            wngNeed(i) = he + 3 + n
            ' a client that asks first sends the body only after this
            IF LEN(wngBuf(i)) < wngNeed(i) AND wnHeadValue$(head, "expect") = "100-continue" THEN
                a = "HTTP/1.1 100 Continue" + CHR$(13) + CHR$(10) + CHR$(13) + CHR$(10)
                PUT #wngConn(i), , a
            END IF
        END IF
    END IF
    IF wngNeed(i) > 0 AND LEN(wngBuf(i)) >= wngNeed(i) THEN wnRead% = -1: EXIT FUNCTION
    IF _CONNECTED(wngConn(i)) = 0 THEN wnDrop i: EXIT FUNCTION
    IF wnSince#(wngSince(i)) > wngTimeout THEN wnRefuse i, 408
END FUNCTION

' What is wrong with the header lines of head (lower case, CRLF lines): the
' status to refuse it with, or 0; n gets the length of the body.
FUNCTION wnHeadStatus% (head AS STRING, n AS DOUBLE)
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
    IF n > wngMaxBody THEN wnHeadStatus% = 413 ELSE wnHeadStatus% = 0
END FUNCTION

FUNCTION wnDigits% (s AS STRING)
    DIM i AS LONG
    wnDigits% = 0
    FOR i = 1 TO LEN(s)
        IF ASC(s, i) < 48 OR ASC(s, i) > 57 THEN EXIT FUNCTION
    NEXT
    wnDigits% = (s <> "")
END FUNCTION

' s without spaces and tabs at both ends.
FUNCTION wnTrim$ (s AS STRING)
    DIM a AS LONG, b AS LONG
    a = 1: b = LEN(s)
    DO WHILE a <= b
        IF ASC(s, a) <> 32 AND ASC(s, a) <> 9 THEN EXIT DO
        a = a + 1
    LOOP
    DO WHILE b >= a
        IF ASC(s, b) <> 32 AND ASC(s, b) <> 9 THEN EXIT DO
        b = b - 1
    LOOP
    wnTrim$ = MID$(s, a, b - a + 1)
END FUNCTION

' s without CR, LF and NUL, for a header line.
FUNCTION wnOneLine$ (s AS STRING)
    DIM r AS STRING, i AS LONG, a AS LONG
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
    DIM colon AS LONG, s1 AS LONG, s2 AS LONG
    wnStart% = 0
    he = INSTR(wngBuf(i), CHR$(13) + CHR$(10) + CHR$(13) + CHR$(10))
    head = LEFT$(wngBuf(i), he + 1)
    wngBody = MID$(wngBuf(i), he + 4, wngNeed(i) - he - 3)
    p = INSTR(head, CHR$(13) + CHR$(10))
    line1 = LEFT$(head, p - 1)
    s1 = INSTR(line1, " "): s2 = _INSTRREV(line1, " ")
    IF s1 = 0 OR s2 <= s1 THEN wnRefuse i, 400: EXIT FUNCTION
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
    IF LEFT$(wngVersion, 5) <> "HTTP/" OR LEFT$(wngTarget, 1) <> "/" THEN wnRefuse i, 400: EXIT FUNCTION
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
    wngClient = _CONNECTIONADDRESS(wngConn(i))
    p = _INSTRREV(wngClient, ":")
    IF p THEN wngClient = MID$(wngClient, p + 1)
    wngCur = i: wngHandle = wngConn(i): wngReplied = 0
    wngStatus = 200: wngOutHeaders = "": wngParN = 0
    wnNewTurn
    wnStart% = -1
    IF wngMethod = "GET" AND wngWsN > 0 THEN
        IF INSTR(LCASE$(RequestHeader$("upgrade")), "websocket") THEN wnUpgrade i
    END IF
END FUNCTION

' What a request or event starts with: no template values, no session yet.
SUB wnNewTurn
    TemplateClear
    wngSesCur = 0
END SUB

' After the loop body: a request no Route answered gets a file of WebFiles,
' or 404.
SUB wnFinish
    DIM rel AS STRING, file AS STRING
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
                IF NOT wngReplied AND _FILEEXISTS(file) THEN ReplyFile file
            END IF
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
    DIM out AS STRING, crlf AS STRING, noBody AS LONG
    IF wngCur = 0 OR wngReplied THEN EXIT SUB
    crlf = CHR$(13) + CHR$(10)
    out = "HTTP/1.1 " + LTRIM$(STR$(wngStatus)) + " " + StatusText$(wngStatus) + crlf
    noBody = (wngStatus = 204 OR wngStatus = 304) ' these never have one
    IF NOT noBody THEN
        out = out + "Content-Type: " + wnOneLine$(contentType) + crlf
        out = out + "Content-Length: " + LTRIM$(STR$(LEN(content))) + crlf
    END IF
    out = out + "Connection: close" + crlf + "Server: webnest" + crlf + wngOutHeaders + crlf
    IF wngMethod <> "HEAD" AND NOT noBody THEN out = out + content
    PUT #wngHandle, , out
    wngReplied = -1
    wngServed = wngServed + 1: wngBusyAt = TIMER(.001)
    IF NOT wngQuiet THEN PRINT wnShown$(wngMethod + " " + wngTarget) + " " + LTRIM$(STR$(wngStatus))
    wnDrop wngCur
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
    IF status = 408 OR wngNeed(i) > 0 THEN wnDrop i: EXIT SUB
    wngRefused(i) = -1: wngBuf(i) = ""
    wngSince(i) = wngNow: wngLast(i) = wngNow
END SUB

SUB wnDrop (i AS LONG)
    IF wngConn(i) THEN CLOSE wngConn(i)
    wngConn(i) = 0: wngBuf(i) = "": wngNeed(i) = 0: wngRefused(i) = 0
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
        ELSEIF ps <> seg AND ps <> UrlDecode$(seg, 0) THEN ' browsers send ก as %E0%B8%81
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
    FOR i = 1 TO wngMaxSockets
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
    IF NOT wngQuiet THEN PRINT wnShown$(wngMethod + " " + wngTarget) + " 101"
    wngServed = wngServed + 1

    ' the connection is the socket's now; bytes after the request are its first
    rest = MID$(wngBuf(i), wngNeed(i) + 1)
    wngSkLastId = wngSkLastId + 1
    wngSkState(slot) = 1: wngSkConn(slot) = wngConn(i): wngSkId(slot) = wngSkLastId
    wngSkPath(slot) = wngPath: wngSkBuf(slot) = rest: wngSkFrag(slot) = "": wngSkFragOp(slot) = 0
    wngSkCode(slot) = 0: wngSkPos(slot) = 1: wngSkMore(slot) = 0: wngSkPart(slot) = "": wngSkAt(slot) = 0
    wngSkLast(slot) = wngNow: wngSkRead(slot) = wngNow
    wngConn(i) = 0: wngBuf(i) = "": wngNeed(i) = 0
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
            wngSkBuf(i) = wngSkBuf(i) + a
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
    ' no request goes with it
    wngCur = 0: wngMethod = "": wngPath = wngSkPath(i): wngTarget = wngSkPath(i): wngQuery = ""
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
    IF _CONNECTED(wngSkConn(i)) THEN PUT #wngSkConn(i), , f: wngSkLast(i) = wngNow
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

' s with U+FFFD for every part that is not UTF-8 (as browsers do it).
FUNCTION wnUtf8$ (s AS STRING)
    DIM r AS STRING, i AS LONG, k AS LONG, n AS LONG, c AS LONG, lo AS LONG, hi AS LONG
    IF wnUtf8Ok(s) THEN wnUtf8$ = s: EXIT FUNCTION
    i = 1
    DO WHILE i <= LEN(s)
        ' n bytes more, the first of them from lo to hi
        c = ASC(s, i): lo = 128: hi = 191
        SELECT CASE c
            CASE 0 TO 127: n = 0
            CASE 194 TO 223: n = 1
            CASE 224: n = 2: lo = 160
            CASE 237: n = 2: hi = 159
            CASE 225 TO 239: n = 2
            CASE 240: n = 3: lo = 144
            CASE 241 TO 243: n = 3
            CASE 244: n = 3: hi = 143
            CASE ELSE: n = -1
        END SELECT
        k = 1
        DO WHILE k <= n AND i + k <= LEN(s)
            c = ASC(s, i + k)
            IF c < lo OR c > hi THEN EXIT DO
            lo = 128: hi = 191: k = k + 1
        LOOP
        IF n >= 0 AND k > n THEN r = r + MID$(s, i, k) ELSE r = r + CHR$(239) + CHR$(191) + CHR$(189)
        i = i + k
    LOOP
    wnUtf8$ = r
END FUNCTION

' -1 when s is valid UTF-8.
FUNCTION wnUtf8Ok% (s AS STRING)
    DIM i AS LONG, c AS LONG, n AS LONG, k AS LONG, cp AS LONG, c2 AS LONG
    wnUtf8Ok% = 0
    i = 1
    DO WHILE i <= LEN(s)
        c = ASC(s, i)
        IF c < 128 THEN
            i = i + 1
        ELSE
            IF c >= 194 AND c <= 223 THEN
                n = 1: cp = c AND 31
            ELSEIF c >= 224 AND c <= 239 THEN
                n = 2: cp = c AND 15
            ELSEIF c >= 240 AND c <= 244 THEN
                n = 3: cp = c AND 7
            ELSE
                EXIT FUNCTION
            END IF
            IF i + n > LEN(s) THEN EXIT FUNCTION
            FOR k = 1 TO n
                c2 = ASC(s, i + k)
                IF (c2 AND 192) <> 128 THEN EXIT FUNCTION
                cp = cp * 64 + (c2 AND 63)
            NEXT
            IF n = 2 AND (cp < 2048 OR (cp >= 55296 AND cp <= 57343)) THEN EXIT FUNCTION
            IF n = 3 AND (cp < 65536 OR cp > 1114111) THEN EXIT FUNCTION
            i = i + n + 1
        END IF
    LOOP
    wnUtf8Ok% = -1
END FUNCTION
