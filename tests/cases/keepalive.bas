' Several requests on one connection: one after the other, all at once, with a
' body, and how the connection ends.
'$IMPORT:'webnest'
$CONSOLE:ONLY
DIM SHARED crlf AS STRING, got AS STRING, c AS LONG, keep AS STRING
crlf = CHR$(13) + CHR$(10)
keep = "Connection: keep-alive" + crlf
WebQuiet
WebLog "wnkeep.log"
Web 18131

PRINT "== one after the other"
Dial
Say "GET /a HTTP/1.1" + crlf + keep + crlf, 1
Say "GET /b HTTP/1.1" + crlf + keep + crlf, 1
Say "HEAD /c HTTP/1.1" + crlf + "Connection: Keep-Alive" + crlf + crlf, 1
Say "GET /nothing HTTP/1.1" + crlf + keep + crlf, 1
Say "GET /last HTTP/1.1" + crlf + crlf, 1
PRINT "== all at once"
Dial
Say "GET /1 HTTP/1.1" + crlf + keep + crlf + "POST /2 HTTP/1.1" + crlf + keep + "Content-Length: 9" + crlf + crlf + "GET /xyz " + "GET /3 HTTP/1.1" + crlf + keep + crlf + "GET /4 HTTP/1.1" + crlf + "Connection: close" + crlf + crlf, 4
PRINT "== the second in two halves"
Dial
Say "GET /1 HTTP/1.1" + crlf + keep + crlf + "GET /2 HT", 1
Say "TP/1.1" + crlf + keep + crlf, 1
PRINT "== a second that is wrong"
Say "nonsense" + crlf + crlf, 1
PRINT "== quiet for longer than WebKeepAlive"
WebKeepAlive .3
Dial
Say "GET /1 HTTP/1.1" + crlf + keep + crlf, 1
Turn 1.5
GET #c, , r$
PRINT "open:"; _CONNECTED(c)
PRINT "== off"
WebKeepAlive 0
Dial
Say "GET /1 HTTP/1.1" + crlf + keep + crlf, 1
PRINT "== more connections than are kept"
WebKeepAlive 5
DIM many(1 TO 100) AS LONG
FOR i = 1 TO 100
    many(i) = _OPENCLIENT("TCP/IP:18131:127.0.0.1")
    r$ = "GET /m HTTP/1.1" + crlf + keep + crlf
    PUT #many(i), , r$
    Turn 0
NEXT
t# = TIMER(.001): answers = 0
DO
    Turn .01
    FOR i = 1 TO 100
        IF many(i) THEN
            GET #many(i), , r$
            IF INSTR(r$, "200 OK") THEN answers = answers + 1: CLOSE many(i): many(i) = 0
        END IF
    NEXT
LOOP UNTIL answers = 100 OR ABS(TIMER(.001) - t#) > 20
PRINT answers; "answers"
WebClose
OPEN "wnkeep.log" FOR INPUT AS #1
DO UNTIL EOF(1): LINE INPUT #1, r$: lines = lines + 1: LOOP
CLOSE #1: KILL "wnkeep.log"
PRINT lines; "lines in the log, served"; WebServed
SYSTEM

SUB Dial
    IF c THEN CLOSE c
    c = _OPENCLIENT("TCP/IP:18131:127.0.0.1"): got = ""
    IF c = 0 THEN PRINT "cannot connect": SYSTEM 1
END SUB

' The routes, for seconds.
SUB Turn (seconds AS DOUBLE)
    DIM t AS DOUBLE
    t = TIMER(.001)
    DO
        IF WebPoll THEN
            IF Route("POST", "/2") THEN Reply "body " + RequestBody
            IF Route("GET", "/nothing") = 0 THEN Reply "path " + RequestPath
        END IF
    LOOP UNTIL ABS(TIMER(.001) - t) >= seconds
END SUB

' Sends text and prints the answers that come: first lines, Connection, bodies.
SUB Say (text AS STRING, answers AS LONG)
    DIM a AS STRING, t AS DOUBLE, n AS LONG, p AS LONG, he AS LONG, size AS LONG, h AS STRING
    PUT #c, , text
    t = TIMER(.001)
    DO
        Turn 0
        GET #c, , a: got = got + a
        he = INSTR(got, crlf + crlf)
        IF he THEN
            h = LEFT$(got, he + 1)
            size = VAL(MID$(h, INSTR(h, "Content-Length: ") + 16))
            IF INSTR(text, "HEAD") = 1 THEN size = 0
            IF LEN(got) >= he + 3 + size THEN
                p = INSTR(h, "Connection: ")
                PRINT MID$(h, 10, INSTR(h, crlf) - 10); " | "; MID$(h, p, INSTR(p, h, crlf) - p); " | "; MID$(got, he + 4, size)
                got = MID$(got, he + 4 + size): n = n + 1
            END IF
        END IF
    LOOP UNTIL n = answers OR ABS(TIMER(.001) - t) > 5
    IF n < answers THEN PRINT "only"; n; "answers"
    Turn .1
    GET #c, , a: got = got + a
    IF got <> "" THEN PRINT "more: "; got
    PRINT "open:"; _CONNECTED(c)
END SUB
