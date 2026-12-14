' A chat in the browser with WebSockets: everybody on the page sees what
' anybody says, as it is said.
'   qb run examples/chat.bas     then open http://localhost:8080/ in two windows
'$IMPORT:'webnest'
$CONSOLE:ONLY
DIM SHARED nick(1 TO 100000) AS STRING ' the name of each socket

Web 8080
WebSocketRoute "/chat"
DO WHILE WebOpen
    IF Route("GET", "/") THEN ReplyHtml Page$

    IF SocketOpened("/chat") THEN
        nick(Slot) = LEFT$(QueryField("name", "guest"), 20)
        SocketBroadcast ChatLine$("*", nick(Slot) + " came in (" + LTRIM$(STR$(SocketCount)) + " here)")
    END IF

    IF SocketMessage("/chat") THEN
        IF SocketText <> "" THEN SocketBroadcast ChatLine$(nick(Slot), LEFT$(SocketText, 500))
    END IF

    IF SocketClosed("/chat") THEN
        SocketBroadcast ChatLine$("*", nick(Slot) + " left")
    END IF
LOOP
SYSTEM

' A line of the chat as JSON: {"who":"Ann","text":"hi"}
FUNCTION ChatLine$ (who AS STRING, text AS STRING)
    ChatLine$ = "{" + JsonPair("who", JsonText(who)) + "," + JsonPair("text", JsonText(text)) + "}"
END FUNCTION

FUNCTION Page$
    DIM s AS STRING
    s = "<!DOCTYPE html><meta charset='utf-8'><title>Chat</title>"
    s = s + "<style>body{font-family:sans-serif;max-width:40rem;margin:2rem auto}#log{height:20rem;overflow-y:auto;border:1px solid #ccc;padding:.5rem}"
    s = s + "#say{width:80%}</style><h1>Chat</h1><div id='log'></div>"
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

' The place of the socket of the event in nick.
FUNCTION Slot&
    Slot& = (SocketId MOD 100000) + 1
END FUNCTION
