' What webnest does around the routes: groups, methods, other sites (CORS),
' limits, the proxy, health, metrics, pages of errors and the log.
'$IMPORT:'webnest_api'
$CONSOLE:ONLY
'$INCLUDE:'client.bi'
DIM SHARED crlf AS STRING, turns AS LONG
crlf = CHR$(13) + CHR$(10)
OPEN "wnerr.html" FOR OUTPUT AS #1: PRINT #1, "<h1>{{status}}: {{message}}</h1>";: CLOSE #1
IF _FILEEXISTS("wn.log") THEN KILL "wn.log"
WebQuiet
Web 18116

PRINT "== groups"
AskGet "/api/v1/users/7"
AskGet "/api/v2"
AskGet "/api"
AskGet "/apix/v1/users/7"
AskGet "/users/7"
AskGet "/admin/list"
AskGet "/api/v1/none"
Run2 ""
PRINT "== methods"
AskBody "POST", "/users/7", "", ""
WebMethods
AskBody "POST", "/users/7", "", ""
Ask "OPTIONS /users/7 HTTP/1.1" + crlf + crlf
Ask "HEAD /users/7 HTTP/1.1" + crlf + crlf
AskGet "/nope"
Run2 "allow"
PRINT "== pages of errors"
WebErrorPage 0, "wnerr.html"
AskGet "/nope"
AskGet "/teapot"
AskGet "/own404"
WebErrorPage 404, "missing-file.html"
AskGet "/nope"
Run2 "content-type"
PRINT "== other sites"
cors$ = "access-control-allow-origin|access-control-allow-credentials|access-control-allow-methods|access-control-allow-headers|access-control-max-age|vary"
WebCors "*", -1
turns = 0
Ask "GET /users/1 HTTP/1.1" + crlf + "Origin: https://a.com" + crlf + crlf
Ask "OPTIONS /users/1 HTTP/1.1" + crlf + "Origin: https://a.com" + crlf + "Access-Control-Request-Method: PUT" + crlf + "Access-Control-Request-Headers: x-a, x-b" + crlf + crlf
Run2 cors$
PRINT "turns of the loop:"; turns
WebCors "https://a.com, https://b.com", -1, "GET, PUT", "X-Key", 5
Ask "GET /users/1 HTTP/1.1" + crlf + "Origin: https://b.com" + crlf + crlf
Ask "GET /users/1 HTTP/1.1" + crlf + "Origin: https://b.com.evil.com" + crlf + crlf
AskGet "/users/1"
Ask "OPTIONS /users/1 HTTP/1.1" + crlf + "Origin: https://a.com" + crlf + "Access-Control-Request-Method: PUT" + crlf + crlf
Run2 cors$
WebCors ""
PRINT "== limits"
WebProxy
WebLimit 2, 60, "/users/:id"
FOR i = 1 TO 3: From "/users/1", "9.9.9.9, 1.2.3.4": NEXT
From "/users/1", "1.2.3.5"
From "/who", "1.2.3.4"
From "/who", "<script>"
From "/who", "2001:db8::1"
WebLog "wn.log", -1
From "/users/1", "1.2.3.5"
From "/users/1", "1.2.3.5"
Ask "GET /who HTTP/1.1" + crlf + "User-Agent: a" + CHR$(34) + "b\" + CHR$(27) + "[2J" + crlf + "Referer: http://x/" + crlf + "Authorization: Basic " + Base64_Encode("ann:x") + crlf + crlf
DO: Turn: LOOP UNTIL Pump
Ask "BROKEN" + CHR$(9) + "x" + crlf + crlf
Run2 "retry-after"
WebLog ""
WebLimit 0, 60, "/users/:id"
PRINT "of my own:"; TooMany("k", 2, 60); TooMany("k", 2, 60); TooMany("k", 2, 60); TooMany("other", 2, 60)
IF TooMany("quick", 1, 1) THEN PRINT "?"
_DELAY 1.1
PRINT "after its time:"; TooMany("quick", 1, 1)
PRINT "== health and metrics"
WebHealth: WebMetrics "/m"
AskGet "/health"
AskBody "HEAD", "/health/", "", ""
AskBody "POST", "/health", "", ""
DO: Turn: LOOP UNTIL Pump
tcGot(1) = LEFT$(tcGot(1), INSTR(tcGot(1), "uptime") + 7)
Run2 "content-type|cache-control"
AskGet "/m"
DO: Turn: LOOP UNTIL Pump
m$ = tcGot(1)
PRINT INSTR(m$, "text/plain; version=0.0.4") > 0; INSTR(m$, CHR$(10) + "webnest_requests_total{status=" + CHR$(34) + "429" + CHR$(34) + "} 2" + CHR$(10)) > 0; INSTR(m$, CHR$(10) + "webnest_sockets 0" + CHR$(10)) > 0; RIGHT$(m$, 1) = CHR$(10)
WebClose
PRINT "== the log"
OPEN "wn.log" FOR INPUT AS #1
DO UNTIL EOF(1)
    LINE INPUT #1, ln$
    a = INSTR(ln$, "["): b = INSTR(ln$, "]")
    d$ = MID$(ln$, a, b - a + 1)
    PRINT LEFT$(ln$, a); LEN(d$); MID$(d$, 4, 1); MID$(d$, 8, 1); MID$(d$, 13, 1); MID$(ln$, b)
LOOP
CLOSE #1
KILL "wn.log": KILL "wnerr.html"
SYSTEM

SUB Turn
    IF NOT WebPoll THEN EXIT SUB
    turns = turns + 1
    IF RouteGroup("/api/:version") THEN
        IF Route("GET", "/users/:id") THEN Reply "api " + Param("version") + " user " + Param("id")
        IF Route("GET", "/") THEN Reply "api " + Param("version")
    END IF
    IF RouteGroup("/admin") THEN
        ReplyStatus 401, "log in first"
        IF Route("GET", "/list") THEN PRINT "?"
    END IF
    ended = RouteGroup("")
    IF Route("GET", "/users/:id") THEN Reply "user " + Param("id")
    IF Route("DELETE", "/users/:id") THEN Reply "deleted"
    IF Route("GET", "/teapot") THEN ReplyStatus 503
    IF Route("GET", "/own404") THEN ReplyStatus 404, "my own text"
    IF Route("GET", "/who") THEN
        IF BasicLogin("ann", "x") THEN Reply "ann" ELSE Reply ClientAddress
    END IF
END SUB

SUB From (path AS STRING, address AS STRING)
    Ask "GET " + path + " HTTP/1.1" + crlf + "X-Forwarded-For: " + address + crlf + crlf
    DO: Turn: LOOP UNTIL Pump
END SUB

SUB Run2 (keep AS STRING)
    DO: Turn: LOOP UNTIL Pump
    ShowAll keep
    tcN = 0: ERASE tcGot: ERASE tcDone
END SUB
'$INCLUDE:'client.bm'
