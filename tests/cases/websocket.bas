' WebSockets, frame by frame: a client written here sends the bytes of RFC
' 6455 itself (masked frames, fragments, pings, close), and some it must not
' (unmasked frames, bad UTF-8, too large), next to plain HTTP requests.
'$IMPORT:'webnest'
$CONSOLE:ONLY
'$INCLUDE:'client.bi'
DIM SHARED cl(1 TO 9) AS LONG, cb(1 TO 9) AS STRING, crlf AS STRING
crlf = CHR$(13) + CHR$(10)
WebQuiet
Web 18106
WebSocketRoute "/chat"
WebSocketRoute "/room/:name"

PRINT "== handshake (the key of RFC 6455 section 1.3)"
PRINT WebSocketAccept("dGhlIHNhbXBsZSBub25jZQ==")
PRINT Shake$(1, "/chat", "")
Settle
PRINT Frame$(1)

PRINT "== messages"
Send 1, 129, "hi ไทย", -1
PRINT Frame$(1)
' fragments, with a ping between them
Send 1, 1, "Hel", -1
Send 1, 0, "lo ", -1
Send 1, 137, "are you there", -1
PRINT Frame$(1)
Send 1, 128, "world", -1
PRINT Frame$(1)
b$ = "": FOR i = 0 TO 255: b$ = b$ + CHR$(i): NEXT
Send 1, 130, b$, -1
f$ = Frame$(1)
PRINT LEFT$(f$, 12); " bytes"; LEN(f$) - 12; ASC(f$, 13); ASC(f$, LEN(f$))
Send 1, 129, "big", -1
f$ = Frame$(1)
PRINT LEFT$(f$, 12); " length"; LEN(f$) - 12; " all b:"; (MID$(f$, 13) = STRING$(70000, "b"))
Send 1, 129, STRING$(70000, "a"), -1
PRINT Frame$(1)
Send 1, 129, "", -1
PRINT Frame$(1)

PRINT "== more sockets, and HTTP between them"
PRINT Shake$(2, "/room/blue", "")
PRINT "2:"; Frame$(2)
PRINT Shake$(3, "/room/red", "Origin: http://127.0.0.1:18106" + crlf)
PRINT "3:"; Frame$(3)
AskGet "/info"
AskGet "/chat"
DO: Turn: LOOP UNTIL Pump
Show 1, "": Show 2, ""
Send 2, 129, "room", -1
PRINT "2:"; Frame$(2)
PRINT "3:"; Frame$(3)

PRINT "== refused"
PRINT Shake$(4, "/room/x", "Origin: http://evil.example" + crlf)
PRINT Shake$(5, "/nosocket", "")
PRINT RawShake$(6, "GET /chat HTTP/1.1" + crlf + "Host: t" + crlf + "Upgrade: websocket" + crlf + "Connection: Upgrade" + crlf + "Sec-WebSocket-Version: 8" + crlf + "Sec-WebSocket-Key: dGhlIHNhbXBsZSBub25jZQ==" + crlf + crlf)
PRINT RawShake$(7, "GET /chat HTTP/1.1" + crlf + "Host: t" + crlf + "Upgrade: websocket" + crlf + "Connection: Upgrade" + crlf + "Sec-WebSocket-Version: 13" + crlf + "Sec-WebSocket-Key: short" + crlf + crlf)
PRINT "open:"; SocketCount; SocketCount("/room/:name"); SocketCount("/chat")

PRINT "== broken frames"
Send 2, 129, "not masked", 0
PRINT "2:"; Frame$(2)
Settle
Send 3, 129, "bad " + CHR$(192) + CHR$(128), -1
PRINT "3:"; Frame$(3)
Settle
CLOSE cl(2): CLOSE cl(3)

PRINT "== too large"
SocketMaxMessage 100
PRINT Shake$(8, "/chat", "")
Settle
PRINT Frame$(8)
Send 8, 129, STRING$(101, "x"), -1
PRINT Frame$(8)
Settle

PRINT "== closing"
Send 1, 129, "kick", -1
PRINT Frame$(1)
Send 1, 136, CHR$(15) + CHR$(160), -1
Settle
PRINT Shake$(9, "/chat", "")
Settle
PRINT Frame$(9)
Send 9, 136, CHR$(3) + CHR$(232) + "bye", -1
PRINT Frame$(9)
Settle
PRINT Shake$(2, "/chat", "")
Settle
PRINT Frame$(2)
CLOSE cl(2)
Settle
PRINT "open:"; SocketCount

PRINT "== close frames that are not right, and a reason that is too long"
CloseWith CHR$(3)
CloseWith CHR$(3) + CHR$(231)
CloseWith CHR$(3) + CHR$(237)
CloseWith CHR$(3) + CHR$(232) + CHR$(192) + CHR$(128)
CloseWith ""
PRINT Shake$(3, "/chat", "")
Settle
PRINT Frame$(3)
Send 3, 129, "kick in Thai", -1
f$ = Frame$(3)
PRINT f$; LEN(f$)
CLOSE cl(3)
Settle

PRINT "== a burst of frames, and a large message in pieces"
SocketMaxMessage 300000
PRINT Shake$(4, "/chat", "")
Settle
PRINT Frame$(4)
b$ = ""
FOR i = 1 TO 5000: b$ = b$ + CHR$(138) + CHR$(128) + "mask": NEXT
PUT #cl(4), , b$
Send 4, 1, STRING$(150000, "p"), -1
Send 4, 137, "between", -1
Send 4, 128, STRING$(150000, "q"), -1
' the pong may come before the last piece of the message is there: the frames
' are shown when both have come
f$ = Frame$(4)
b$ = Frame$(4)
PRINT f$
PRINT b$
WebClose
SYSTEM

' One turn of the server: what it does for each event and request.
SUB Turn
    DIM t AS STRING, i AS LONG
    IF NOT WebPoll THEN EXIT SUB
    IF SocketOpened THEN
        PRINT "  opened"; SocketId; SocketPath
        IF SocketOpened("/room/:name") THEN PRINT "  in room "; Param("name")
        SocketSend SocketId, "welcome to " + SocketPath
    END IF
    IF SocketMessage THEN
        t = SocketText
        IF LEN(t) > 40 THEN PRINT "  message"; SocketId; LEN(t); "bytes" ELSE PRINT "  message"; SocketId; " ["; t; "]"; SocketBinary
        IF SocketBinary THEN
            SocketSendBinary SocketId, t
        ELSEIF t = "big" THEN
            SocketSend SocketId, STRING$(70000, "b")
        ELSEIF t = "kick in Thai" THEN
            t = "x": FOR i = 1 TO 50: t = t + "ก": NEXT
            SocketClose SocketId, 4000, t
        ELSEIF t = "kick" THEN
            SocketClose SocketId, 4000, "kicked"
        ELSEIF SocketMessage("/room/:name") THEN
            SocketBroadcast "to the rooms, from " + Param("name"), "/room/:name"
        ELSE
            SocketSend SocketId, "echo " + LTRIM$(STR$(LEN(t))) + ": " + LEFT$(t, 20)
        END IF
    END IF
    IF SocketClosed THEN
        PRINT "  closed"; SocketId; SocketPath; SocketCloseCode
    END IF
    IF Route("GET", "/info") THEN Reply "sockets" + STR$(SocketCount)
    IF Route("GET", "/chat") THEN Reply "a page, not a socket"
END SUB

' Opens a socket and closes it with a close frame of payload.
SUB CloseWith (payload AS STRING)
    DIM f AS STRING
    f = Shake$(3, "/chat", "")
    Settle
    f = Frame$(3)
    Send 3, 136, payload, -1
    PRINT Frame$(3)
    CLOSE cl(3)
    Settle
END SUB

' Lets the server work for a moment.
SUB Settle
    DIM t AS DOUBLE
    t = TIMER(.001)
    DO
        Turn
    LOOP UNTIL ABS(TIMER(.001) - t) > 0.3
END SUB

' Opens connection k and asks for a socket at path; the status line and the
' accept header of the answer.
FUNCTION Shake$ (k AS LONG, path AS STRING, extra AS STRING)
    Shake$ = RawShake$(k, "GET " + path + " HTTP/1.1" + crlf + "Host: 127.0.0.1:18106" + crlf + "Upgrade: websocket" + crlf + "Connection: keep-alive, Upgrade" + crlf + "Sec-WebSocket-Version: 13" + crlf + "Sec-WebSocket-Key: dGhlIHNhbXBsZSBub25jZQ==" + crlf + extra + crlf)
END FUNCTION

FUNCTION RawShake$ (k AS LONG, request AS STRING)
    DIM t AS DOUBLE, he AS LONG, h AS STRING, r AS STRING, a AS STRING
    cl(k) = _OPENCLIENT("TCP/IP:18106:127.0.0.1")
    cb(k) = ""
    a = request
    PUT #cl(k), , a
    t = TIMER(.001)
    DO
        Turn
        GET #cl(k), , a
        cb(k) = cb(k) + a
        he = INSTR(cb(k), crlf + crlf)
        IF ABS(TIMER(.001) - t) > 5 THEN RawShake$ = "(no answer)": EXIT FUNCTION
    LOOP UNTIL he > 0
    h = LEFT$(cb(k), he - 1)
    cb(k) = MID$(cb(k), he + 4)
    r = LEFT$(h, INSTR(h + crlf, crlf) - 1)
    IF INSTR(h, "Sec-WebSocket-Accept: ") THEN r = r + " | " + MID$(h, INSTR(h, "Sec-WebSocket-Accept: "), 50)
    IF LEFT$(r, 12) <> "HTTP/1.1 101" THEN
        ' a refusal: the body, and the connection ends
        DO
            Turn
            GET #cl(k), , a
            cb(k) = cb(k) + a
        LOOP UNTIL _CONNECTED(cl(k)) = 0 OR ABS(TIMER(.001) - t) > 5
        r = r + " | " + cb(k)
        CLOSE cl(k)
    END IF
    RawShake$ = r
END FUNCTION

' Sends one frame from connection k: b0 is FIN and the opcode, masked or not.
SUB Send (k AS LONG, b0 AS LONG, payload AS STRING, masked AS LONG)
    DIM f AS STRING, n AS LONG, m AS STRING, i AS LONG, b1 AS LONG
    n = LEN(payload)
    IF masked THEN b1 = 128
    f = CHR$(b0)
    IF n < 126 THEN
        f = f + CHR$(b1 OR n)
    ELSEIF n < 65536 THEN
        f = f + CHR$(b1 OR 126) + CHR$(n \ 256) + CHR$(n AND 255)
    ELSE
        f = f + CHR$(b1 OR 127) + STRING$(5, 0) + CHR$(n \ 65536) + CHR$((n \ 256) AND 255) + CHR$(n AND 255)
    END IF
    IF masked THEN
        m = "Mk" + CHR$(0) + CHR$(255)
        f = f + m
        FOR i = 1 TO n
            f = f + CHR$(ASC(payload, i) XOR ASC(m, ((i - 1) MOD 4) + 1))
        NEXT
    ELSE
        f = f + payload
    END IF
    PUT #cl(k), , f
END SUB

' The next frame connection k gets, as "opcode NN | payload" (a close frame
' shows its code and reason).
FUNCTION Frame$ (k AS LONG)
    DIM t AS DOUBLE, a AS STRING, n AS DOUBLE, hl AS LONG, i AS LONG, op AS LONG, p AS STRING
    t = TIMER(.001)
    DO
        Turn
        GET #cl(k), , a
        cb(k) = cb(k) + a
        IF LEN(cb(k)) >= 2 THEN
            IF ASC(cb(k), 2) AND 128 THEN Frame$ = "masked by the server!": EXIT FUNCTION
            n = ASC(cb(k), 2) AND 127: hl = 2
            IF n = 126 AND LEN(cb(k)) >= 4 THEN n = ASC(cb(k), 3) * 256& + ASC(cb(k), 4): hl = 4
            IF n = 127 AND LEN(cb(k)) >= 10 THEN
                n = 0
                FOR i = 3 TO 10: n = n * 256 + ASC(cb(k), i): NEXT
                hl = 10
            END IF
            IF n < 126 OR hl > 2 THEN
                IF LEN(cb(k)) >= hl + n THEN EXIT DO
            END IF
        END IF
        IF ABS(TIMER(.001) - t) > 5 THEN Frame$ = "(no frame)": EXIT FUNCTION
    LOOP
    op = ASC(cb(k), 1)
    p = MID$(cb(k), hl + 1, n)
    cb(k) = MID$(cb(k), hl + 1 + n)
    IF (op AND 15) = 8 AND LEN(p) >= 2 THEN p = "code" + STR$(ASC(p, 1) * 256& + ASC(p, 2)) + " " + MID$(p, 3)
    Frame$ = "opcode " + RIGHT$("0" + HEX$(op), 2) + " | " + p
END FUNCTION
'$INCLUDE:'client.bm'
