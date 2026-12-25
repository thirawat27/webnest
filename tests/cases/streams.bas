' Answers in pieces, events, timers, and an orderly end.
'$IMPORT:'webnest_live'
$CONSOLE:ONLY
'$INCLUDE:'client.bi'
DIM SHARED crlf AS STRING, ticks AS LONG, once AS LONG, id AS LONG
crlf = CHR$(13) + CHR$(10)
WebQuiet
Web 18117

PRINT "== pieces"
AskGet "/csv"
Ask "GET /csv HTTP/1.0" + crlf + crlf
Ask "HEAD /csv HTTP/1.1" + crlf + crlf
DO: Turn: LOOP UNTIL Pump
ShowBytes 1: ShowBytes 2: ShowBytes 3
PRINT "open:"; StreamCount; StreamIsOpen(1)

PRINT "== events"
tcN = 0: ERASE tcGot: ERASE tcDone
AskGet "/events/a"
AskGet "/events/b"
WaitOpen 2
PRINT "open:"; StreamCount; StreamCount("/events/a"); StreamCount("/events/:x"); StreamCount("/x")
EventBroadcast "to all"
EventBroadcast "line 1" + CHR$(10) + "line 2" + crlf + "line 3" + CHR$(13), "news" + CHR$(10) + "data: forged", "/events/a", "7"
EventSend id, "ก", "", "8"
EventSend 999, "nobody"
StreamSend 0, "nobody"
Settle
FOR i = 1 TO 2
    PRINT "listener"; i; INSTR(tcGot(i), "Content-Type: text/event-stream") > 0; INSTR(tcGot(i), "Cache-Control: no-store") > 0; INSTR(tcGot(i), "Content-Length") = 0
    ShowBytes i
NEXT
' one goes away
CLOSE tcConn(1): tcDone(1) = -1
WaitOpen 1
PRINT "open:"; StreamCount("/events/a"); StreamCount("/events/b")

PRINT "== timers"
WebTimer "tick", 0.02
WebTimer "once", 0.05, 1
WebTimer "never", 60
AskGet "/csv"
t# = TIMER(.001)
DO: Turn: LOOP UNTIL ticks >= 5 OR ABS(TIMER(.001) - t#) > 10
PRINT "five ticks:"; ticks = 5; " not too soon:"; ABS(TIMER(.001) - t#) >= 0.08
WebTimer "tick", 0
Settle
PRINT "stopped:"; ticks = 5; " once:"; once; " a request between:"; tcDone(3)

PRINT "== the end"
Ask "GET /slow HTTP/1.1" + crlf
Settle
WebShutdown 5
PRINT "new connection:"; _OPENCLIENT("TCP/IP:18117:127.0.0.1")
a$ = crlf: PUT #tcConn(4), , a$
t# = TIMER(.001)
DO WHILE WebOpen
    IF Route("GET", "/slow") THEN Reply "answered at the end"
LOOP
PRINT "in time:"; ABS(TIMER(.001) - t#) < 4; " open:"; StreamCount
DO: LOOP UNTIL Pump
Show 4, ""
PRINT "listener ended:"; tcDone(2)
SYSTEM

SUB Turn
    DIM s AS LONG
    IF NOT WebPoll THEN EXIT SUB
    IF TimerDue("tick") THEN ticks = ticks + 1
    IF TimerDue("once") THEN once = once + 1
    IF TimerDue("never") THEN PRINT "?"
    IF Route("GET", "/csv") THEN
        ReplyStream "text/csv"
        s = StreamId
        StreamSend s, "a,b" + CHR$(10)
        StreamSend s, ""
        StreamSend s, STRING$(26, "x")
        StreamEnd s
        StreamSend s, "too late"
    END IF
    IF Route("GET", "/events/:x") THEN ReplyEvents: id = StreamId
END SUB

SUB WaitOpen (n AS LONG)
    DIM t AS DOUBLE
    t = TIMER(.001)
    DO: Turn: LOOP UNTIL StreamCount() = n OR ABS(TIMER(.001) - t) > 5
END SUB

SUB Settle
    DIM t AS DOUBLE, x AS LONG
    t = TIMER(.001)
    DO: Turn: x = Pump: LOOP UNTIL ABS(TIMER(.001) - t) > 0.3
END SUB

' The body of answer n, with its line ends to see.
SUB ShowBytes (n AS LONG)
    DIM b AS STRING, i AS LONG, r AS STRING, c AS STRING
    b = MID$(tcGot(n), INSTR(tcGot(n), crlf + crlf) + 4)
    FOR i = 1 TO LEN(b)
        c = MID$(b, i, 1)
        IF c = CHR$(13) THEN r = r + "\r" ELSE IF c = CHR$(10) THEN r = r + "\n" ELSE r = r + c
    NEXT
    PRINT "#" + LTRIM$(STR$(n)) + " " + LEFT$(tcGot(n), 15) + " chunked:"; INSTR(tcGot(n), "Transfer-Encoding: chunked") > 0; " "; r
END SUB
'$INCLUDE:'client.bm'
