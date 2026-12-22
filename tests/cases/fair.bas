' Many clients at once: requests and socket events take turns, and quiet
' connections do not keep others out.
'$IMPORT:'webnest'
$CONSOLE:ONLY
'$INCLUDE:'client.bi'
DIM a AS STRING, m AS STRING, idle(1 TO 64) AS LONG, t AS DOUBLE
crlf$ = CHR$(13) + CHR$(10)
WebQuiet
Web 18109
WebTimeout 60
WebSocketRoute "/ws"

ws& = _OPENCLIENT("TCP/IP:18109:127.0.0.1")
a = "GET /ws HTTP/1.1" + crlf$ + "Host: t" + crlf$ + "Upgrade: websocket" + crlf$ + "Connection: Upgrade" + crlf$ + "Sec-WebSocket-Version: 13" + crlf$ + "Sec-WebSocket-Key: dGhlIHNhbXBsZSBub25jZQ==" + crlf$ + crlf$
PUT #ws&, , a
DO: LOOP UNTIL WebPoll
PRINT "socket open:"; SocketOpened

' all of it is there before the server looks
FOR i = 1 TO 4
    m = CHR$(129) + CHR$(129) + STRING$(4, 0) + LTRIM$(STR$(i))
    PUT #ws&, , m
    AskGet "/" + LTRIM$(STR$(i))
NEXT
_DELAY 0.5
DO WHILE turns < 8
    IF WebPoll THEN
        turns = turns + 1
        IF SocketMessage THEN order$ = order$ + " socket"
        IF RequestMethod = "GET" THEN order$ = order$ + " request": Reply "ok"
    END IF
LOOP
IF LEFT$(order$, 7) = " socket" THEN order$ = MID$(order$, 8) + " socket"
PRINT "turns:"; order$
DO: dummy = WebPoll: LOOP UNTIL Pump
CLOSE ws&

FOR i = 1 TO 64: idle(i) = _OPENCLIENT("TCP/IP:18109:127.0.0.1"): NEXT
t = TIMER(.001)
DO: dummy = WebPoll: LOOP UNTIL ABS(TIMER(.001) - t) > 0.3
AskGet "/late"
DO
    IF WebPoll THEN Reply "in time"
LOOP UNTIL Pump OR ABS(TIMER(.001) - t) > 30
Show tcN, ""
WebClose
SYSTEM
'$INCLUDE:'client.bm'
