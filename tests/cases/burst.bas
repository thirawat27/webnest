' 200,000 small messages at once: each comes once, in order, and no message
' costs a copy of all that wait behind it. The program starts a copy of itself
' as the client that sends them. Then text that is not UTF-8, which the server
' sends as U+FFFD.
'$IMPORT:'webnest'
$CONSOLE:ONLY
DIM a AS STRING, m AS STRING, t AS DOUBLE, n AS LONG, bad AS LONG, want AS STRING
DIM SHARED hello AS STRING
crlf$ = CHR$(13) + CHR$(10)
hello = "GET /ws HTTP/1.1" + crlf$ + "Host: t" + crlf$ + "Upgrade: websocket" + crlf$ + "Connection: Upgrade" + crlf$ + "Sec-WebSocket-Version: 13" + crlf$ + "Sec-WebSocket-Key: dGhlIHNhbXBsZSBub25jZQ==" + crlf$ + crlf$
IF LEFT$(COMMAND$, 5) = "blast" THEN Blast: SYSTEM
WebQuiet
Web 18111
WebSocketRoute "/ws"

' (sh shares the output of the test with the copy; Windows does not)
cmd$ = CHR$(34) + COMMAND$(0) + CHR$(34) + " blast"
IF INSTR(_OS$, "[WINDOWS]") = 0 THEN cmd$ = cmd$ + " >/dev/null 2>&1"
SHELL _DONTWAIT cmd$
t = TIMER(.001)
DO: LOOP UNTIL WebPoll OR ABS(TIMER(.001) - t) > 20
PRINT "open:"; SocketOpened
t = TIMER(.001)
DO
    IF WebPoll THEN GOSUB Take
LOOP UNTIL code& <> 0 OR ABS(TIMER(.001) - t) > 40
PRINT "messages:"; n; " out of order:"; bad; " large:"; large&; " closed:"; code&
IF ABS(TIMER(.001) - t) < 30 THEN PRINT "in time" ELSE PRINT "too slow:"; TIMER(.001) - t

PRINT "== text that is not UTF-8"
c& = _OPENCLIENT("TCP/IP:18111:127.0.0.1")
a = hello
PUT #c&, , a
DO: LOOP UNTIL WebPoll
id& = SocketId
SocketSend id&, "ไทย ok"
SocketSend id&, LEFT$("ไทย", 4)
SocketBroadcast LEFT$("ไทย", 5) + "|" + CHR$(255) + CHR$(192) + CHR$(128) + "|"
SocketBroadcast CHR$(237) + CHR$(160) + CHR$(128) + "|" + CHR$(240) + CHR$(159) + CHR$(152) + "x"
SocketSendBinary id&, LEFT$("ไทย", 4)
m = "": t = TIMER(.001)
DO
    dummy = WebPoll
    GET #c&, , a: m = m + a
LOOP UNTIL ABS(TIMER(.001) - t) > 0.5
m = MID$(m, INSTR(m, crlf$ + crlf$) + 4)
DO WHILE LEN(m) >= 2
    n = ASC(m, 2)
    PRINT RIGHT$("0" + HEX$(ASC(m, 1)), 2); " "; Hex_Encode(MID$(m, 3, n))
    m = MID$(m, n + 3)
LOOP
WebClose
SYSTEM

Take:
IF SocketMessage THEN
    IF SocketBinary THEN
        large& = LEN(SocketText)
    ELSE
        n = n + 1: want = LTRIM$(STR$(n))
        IF SocketText <> want THEN bad = bad + 1
    END IF
END IF
IF SocketClosed THEN code& = SocketCloseCode
RETURN

' The client: the mask is 0, so the bytes are sent as they are; the lengths
' differ, and every 1,000th message is in two parts. A large one last, then
' the end.
SUB Blast
    DIM a AS STRING, m AS STRING, c AS LONG, i AS LONG, t AS DOUBLE
    c = _OPENCLIENT("TCP/IP:18111:127.0.0.1")
    a = hello
    FOR i = 1 TO 200000
        m = LTRIM$(STR$(i))
        IF i MOD 1000 = 0 THEN
            a = a + CHR$(1) + CHR$(129) + STRING$(4, 0) + LEFT$(m, 1)
            a = a + CHR$(128) + CHR$(128 + LEN(m) - 1) + STRING$(4, 0) + MID$(m, 2)
        ELSE
            a = a + CHR$(129) + CHR$(128 + LEN(m)) + STRING$(4, 0) + m
        END IF
    NEXT
    a = a + CHR$(130) + CHR$(255) + STRING$(5, 0) + CHR$(3) + CHR$(13) + CHR$(64) + STRING$(4, 0) + STRING$(200000, "z")
    a = a + CHR$(136) + CHR$(130) + STRING$(4, 0) + CHR$(3) + CHR$(232)
    PUT #c, , a
    t = TIMER(.001)
    DO
        GET #c, , m
    LOOP UNTIL _CONNECTED(c) = 0 OR ABS(TIMER(.001) - t) > 60
END SUB
