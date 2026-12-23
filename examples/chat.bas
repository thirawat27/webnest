' A chat in the browser with WebSockets: everybody on the page sees what
' anybody says, as it is said.
'   qb run examples/chat.bas     then open http://localhost:8080/ in two windows
'$IMPORT:'webnest'
$CONSOLE:ONLY
DIM SHARED nick(1 TO 100000) AS STRING ' the name of each socket

Web 8080
WebSocketRoute "/chat"
DO WHILE WebOpen
    IF Route("GET", "/") THEN ReplyPage "Chat", Page$, "#log{height:20rem;overflow-y:auto;border:1px solid #ccc;padding:.5rem}#say{width:80%}"

    IF SocketOpened("/chat") THEN
        nick(Slot) = Cut$(QueryField("name", "guest"), 20)
        SocketBroadcast ChatLine$("*", nick(Slot) + " came in (" + LTRIM$(STR$(SocketCount)) + " here)")
    END IF

    IF SocketMessage("/chat") THEN
        IF SocketText <> "" THEN SocketBroadcast ChatLine$(nick(Slot), Cut$(SocketText, 500))
    END IF

    IF SocketClosed("/chat") THEN
        SocketBroadcast ChatLine$("*", nick(Slot) + " left")
        nick(Slot) = ""
    END IF
LOOP
SYSTEM

' A line of the chat as JSON: {"who":"Ann","text":"hi"}
FUNCTION ChatLine$ (who AS STRING, text AS STRING)
    ChatLine$ = "{" + JsonField("who", who) + "," + JsonField("text", text) + "}"
END FUNCTION

FUNCTION Page$
    DIM s AS STRING
    s = "<h1>Chat</h1><div id='log'></div>"
    s = s + "<form id='f'><input id='say' autocomplete='off' placeholder='Say something'> <button>Send</button></form>"
    s = s + "<script>"
    s = s + "const name = prompt('Your name?') || 'guest';"
    s = s + "const ws = new WebSocket((location.protocol === 'https:' ? 'wss://' : 'ws://') + location.host + '/chat?name=' + encodeURIComponent(name));"
    s = s + "const log = document.getElementById('log');"
    s = s + "function show(who, text) { const p = document.createElement('div');"
    s = s + " const b = document.createElement('b'); b.textContent = who + ' '; p.append(b, text);"
    s = s + " log.append(p); log.scrollTop = log.scrollHeight; }"
    s = s + "ws.onmessage = e => { const m = JSON.parse(e.data); show(m.who, m.text); };"
    s = s + "ws.onclose = () => show('*', 'disconnected');"
    s = s + "document.getElementById('f').onsubmit = e => { e.preventDefault(); const i = document.getElementById('say');"
    s = s + " if (i.value) ws.send(i.value); i.value = ''; };"
    s = s + "</script>"
    Page$ = s
END FUNCTION

' The first n bytes of s, with no part of a character at the end (a Thai
' letter is 3 bytes).
FUNCTION Cut$ (s AS STRING, n AS LONG)
    DIM k AS LONG
    k = n
    IF LEN(s) > n THEN
        DO WHILE k > 0
            IF (ASC(s, k + 1) AND 192) <> 128 THEN EXIT DO
            k = k - 1
        LOOP
    END IF
    Cut$ = LEFT$(s, k)
END FUNCTION

' The place of the socket of the event in nick.
FUNCTION Slot&
    Slot& = (SocketId MOD 100000) + 1
END FUNCTION
