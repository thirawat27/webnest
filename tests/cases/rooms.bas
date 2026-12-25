' Rooms and values of WebSockets, and the pings that find a dead one.
'$IMPORT:'webnest_live'
$CONSOLE:ONLY
DIM SHARED cl(1 TO 4) AS LONG, cb(1 TO 4) AS STRING, crlf AS STRING
crlf = CHR$(13) + CHR$(10)
WebQuiet
WebSocketRoute "/ws"
Web 18118
FOR i = 1 TO 3: Connect i, CHR$(64 + i): NEXT
PRINT "rooms:"; SocketRoomCount("all"); SocketRoomCount("odd"); SocketRoomCount("none"); SocketInRoom(1, "odd"); SocketInRoom(2, "odd"); SocketInRoom(99, "odd")
SocketToRoom "all", "to all"
SocketToRoom "odd", "to odd but 1", 1
SocketToRoom "none", "nobody"
SocketJoin 99, "all"
SocketSet 2, "name", "Bo": SocketSet 3, "name", ""
PRINT "names: ["; SocketGet(1, "name"); "]["; SocketGet(2, "name"); "]["; SocketGet(3, "name"); "]["; SocketGet(99, "name"); "]"
SocketLeave 3, "odd"
SocketToRoom "odd", "only 1"
SocketLeave 3
PRINT "rooms:"; SocketRoomCount("all"); SocketRoomCount("odd")
Settle 0.2
FOR i = 1 TO 3: PRINT i; Frames$(i): NEXT

PRINT "== pings"
' 1 answers, 2 does not, 3 talks by itself
SocketKeepAlive 0.3
t# = TIMER(.001)
DO
    Turn
    f$ = Frames$(1)
    IF INSTR(f$, "9") THEN pings = pings + 1: SendFrame 1, 138, ""
    IF TIMER(.001) - last# > 0.1 THEN last# = TIMER(.001): SendFrame 3, 129, "hi"
LOOP UNTIL ABS(TIMER(.001) - t#) > 1.5
SocketKeepAlive 0
PRINT "1 was asked:"; pings >= 2; " open:"; SocketCount; SocketPath(1); " ["; SocketPath(2); "] "; SocketPath(3)
f$ = Frames$(3)
PRINT "3 was asked:"; INSTR(f$, "9") > 0
CLOSE cl(1)
Settle 0.2
WebClose
SYSTEM

SUB Turn
    IF NOT WebPoll THEN EXIT SUB
    IF SocketOpened THEN
        SocketSet SocketId, "name", QueryField("name")
        SocketJoin SocketId, "all": SocketJoin SocketId, "all"
        IF SocketId AND 1 THEN SocketJoin SocketId, "odd"
    END IF
    IF SocketClosed THEN PRINT "closed"; SocketId; SocketGet(SocketId, "name"); SocketInRoom(SocketId, "all"); SocketInRoom(SocketId, "odd"); SocketCloseCode; SocketRoomCount("all")
END SUB

SUB Settle (secs AS DOUBLE)
    DIM t AS DOUBLE
    t = TIMER(.001)
    DO: Turn: LOOP UNTIL ABS(TIMER(.001) - t) > secs
END SUB

SUB Connect (k AS LONG, who AS STRING)
    DIM a AS STRING, t AS DOUBLE
    cl(k) = _OPENCLIENT("TCP/IP:18118:127.0.0.1")
    a = "GET /ws?name=" + who + " HTTP/1.1" + crlf + "Host: x" + crlf + "Upgrade: websocket" + crlf + "Connection: Upgrade" + crlf + "Sec-WebSocket-Version: 13" + crlf + "Sec-WebSocket-Key: dGhlIHNhbXBsZSBub25jZQ==" + crlf + crlf
    PUT #cl(k), , a
    t = TIMER(.001)
    DO
        Turn
        GET #cl(k), , a: cb(k) = cb(k) + a
    LOOP UNTIL INSTR(cb(k), crlf + crlf) > 0 OR ABS(TIMER(.001) - t) > 5
    cb(k) = MID$(cb(k), INSTR(cb(k), crlf + crlf) + 4)
END SUB

' A masked frame (the mask is 0) of up to 125 bytes.
SUB SendFrame (k AS LONG, first AS LONG, text AS STRING)
    DIM a AS STRING
    a = CHR$(first) + CHR$(128 + LEN(text)) + STRING$(4, 0) + text
    PUT #cl(k), , a
END SUB

' The frames that came: opcode and text.
FUNCTION Frames$ (k AS LONG)
    DIM a AS STRING, r AS STRING, n AS LONG
    GET #cl(k), , a: cb(k) = cb(k) + a
    DO WHILE LEN(cb(k)) >= 2
        n = ASC(cb(k), 2)
        IF LEN(cb(k)) < 2 + n THEN EXIT DO
        r = r + "<" + LTRIM$(STR$(ASC(cb(k), 1) AND 15)) + " " + MID$(cb(k), 3, n) + ">"
        cb(k) = MID$(cb(k), 3 + n)
    LOOP
    Frames$ = r
END FUNCTION
