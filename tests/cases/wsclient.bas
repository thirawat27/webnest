' WebSockets with the ws client of QBNex (2.4.1 or later): the program
' starts a copy of itself as the server (Ws_Connect waits for its answer, so
' they cannot share one loop) and talks to it with two clients.
'$IMPORT:'webnest'
'$IMPORT:'ws'
$CONSOLE:ONLY
IF COMMAND$ = "serve" THEN Serve: SYSTEM

SHELL _DONTWAIT CHR$(34) + COMMAND$(0) + CHR$(34) + " serve"
' the server needs a moment to start
t# = TIMER(.001)
DO
    a& = Ws_Connect("ws://127.0.0.1:18107/chat?name=Ann", "Cookie: color=red", 2000)
    IF a& THEN EXIT DO
    _DELAY 0.1
LOOP UNTIL ABS(TIMER(.001) - t#) > 20
IF a& = 0 THEN PRINT "no server: "; LastError: SYSTEM 1
PRINT "a: "; Take$(a&)
PRINT "a: "; Take$(a&)
b& = Ws_Connect("ws://127.0.0.1:18107/chat?name=Bo", "", 5000)
PRINT "b: "; Take$(b&)
PRINT "b: "; Take$(b&)
PRINT "a: "; Take$(a&)

Ws_Send a&, "hello ไทย"
PRINT "a: "; Take$(a&)
PRINT "b: "; Take$(b&)

big$ = STRING$(100000, "z")
Ws_Send b&, big$
PRINT "b: "; Take$(b&)
PRINT "a: "; Take$(a&)

bytes$ = CHR$(0) + CHR$(1) + CHR$(255) + "x"
Ws_SendBinary a&, bytes$
r$ = Take$(a&)
PRINT "a: binary"; Ws_Binary; (r$ = bytes$)

Ws_Close b&, 1000, "leaving"
PRINT "a: "; Take$(a&)

Ws_Send a&, "kick me"
DO WHILE Ws_Connected(a&)
    _DELAY 0.05
LOOP
PRINT "a closed:"; Ws_CloseCode(a&); " "; Ws_CloseReason(a&)
Ws_Close a&

c& = Ws_Connect("ws://127.0.0.1:18107/chat?name=Cy", "", 5000)
PRINT "c: "; Take$(c&)
PRINT "c: "; Take$(c&)
Ws_Send c&, "quit"
DO WHILE Ws_Connected(c&)
    _DELAY 0.05
LOOP
PRINT "c closed:"; Ws_CloseCode(c&)
Ws_Close c&
SYSTEM

' The next message of connection c (waits up to 5 seconds).
FUNCTION Take$ (c AS LONG)
    DIM m AS STRING
    IF Ws_Wait(c, 5000) = 0 THEN Take$ = "(nothing)": EXIT FUNCTION
    m = Ws_Receive(c)
    IF LEN(m) > 60 THEN m = LEFT$(m, 20) + "... (" + LTRIM$(STR$(LEN(m))) + " bytes)"
    Take$ = m
END FUNCTION

' The server: a chat that tells everybody what anybody says.
SUB Serve
    DIM t AS DOUBLE, who(1 TO 16) AS STRING
    WebQuiet
    Web 18107
    WebSocketRoute "/chat"
    t = TIMER(.001)
    DO WHILE WebOpen
        IF SocketOpened("/chat") THEN
            who(SocketId) = QueryField("name")
            SocketSend SocketId, "welcome " + who(SocketId) + " (" + Cookie("color") + ")"
            SocketBroadcast who(SocketId) + " came; " + LTRIM$(STR$(SocketCount)) + " here", "/chat"
        END IF
        IF SocketMessage("/chat") THEN
            IF SocketBinary THEN
                SocketSendBinary SocketId, SocketText
            ELSEIF SocketText = "kick me" THEN
                SocketClose SocketId, 4001, "as you asked"
            ELSEIF SocketText = "quit" THEN
                WebStop
            ELSE
                SocketBroadcast who(SocketId) + ": " + SocketText
            END IF
        END IF
        IF SocketClosed("/chat") THEN
            SocketBroadcast who(SocketId) + " left (" + LTRIM$(STR$(SocketCloseCode)) + "); " + LTRIM$(STR$(SocketCount)) + " here"
        END IF
        IF ABS(TIMER(.001) - t) > 60 THEN WebStop
    LOOP
END SUB
