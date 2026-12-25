'===============================================================================
' webnest_live ('$IMPORT:'webnest_live', which brings webnest)
'===============================================================================
' Pages that change by themselves: events a page listens to, answers that are
' sent piece by piece, rooms and values for WebSockets:
'
'   '$IMPORT:'webnest_live'
'   IF Route("GET", "/news") THEN ReplyEvents
'   EventBroadcast "it rains", "", "/news"
'   IF SocketOpened("/chat") THEN SocketJoin SocketId, "cats"
'   IF SocketMessage("/chat") THEN SocketToRoom "cats", SocketText
'
' Names that start with wn are the module's own and may change.
'===============================================================================

'$IMPORT:'webnest'

' the id given last, the one of ReplyStream or ReplyEvents
DIM SHARED wngStLastId AS LONG, wngStNow AS LONG

'-------------------------------------------------------------------------------
' Answers that go on: streams and events
'-------------------------------------------------------------------------------

' Begins an answer that is sent piece by piece, in this turn and later ones:
'   ReplyStream "text/csv": id = StreamId
'   StreamSend id, "a,b" + CHR$(10)
'   StreamEnd id
' Up to 256 are open at a time; one more is answered 503 and StreamId is 0.
SUB ReplyStream (OPTIONAL contentType AS STRING = "text/plain; charset=utf-8")
    wngStNow = 0
    IF wngCur = 0 OR wngReplied THEN EXIT SUB
    IF wngVersion = "HTTP/1.0" THEN
        wnStreamStart contentType, 2, ""
    ELSE
        wnStreamStart contentType, 1, "Transfer-Encoding: chunked" + CHR$(13) + CHR$(10)
    END IF
END SUB

' Begins an answer of events that a page listens to (server-sent events):
'   in the page   new EventSource("/news").onmessage = e => show(e.data)
'   here          IF Route("GET", "/news") THEN ReplyEvents
'                 EventBroadcast "it rains", "", "/news"
' A browser that comes back sends the id of the last event it had in
' RequestHeader("Last-Event-ID").
SUB ReplyEvents
    wngStNow = 0
    IF wngCur = 0 OR wngReplied THEN EXIT SUB
    IF NOT wnHasHeader("cache-control") THEN SetHeader "Cache-Control", "no-store"
    wnStreamStart "text/event-stream", 3, ""
END SUB

' The id of the answer ReplyStream or ReplyEvents began last; 0 when it could
' not.
FUNCTION StreamId&
    StreamId& = wngStNow
END FUNCTION

' Sends more of the answer id (nothing when it is over).
SUB StreamSend (id AS LONG, text AS STRING)
    DIM i AS LONG, crlf AS STRING
    i = wnStream&(id)
    IF i = 0 OR text = "" THEN EXIT SUB
    crlf = CHR$(13) + CHR$(10)
    IF wngStKind(i) = 1 THEN wnStreamPut i, HEX$(LEN(text)) + crlf + text + crlf ELSE wnStreamPut i, text
END SUB

' The answer id is whole.
SUB StreamEnd (id AS LONG)
    DIM i AS LONG, crlf AS STRING
    i = wnStream&(id)
    IF i = 0 THEN EXIT SUB
    crlf = CHR$(13) + CHR$(10)
    IF wngStKind(i) = 1 THEN wnStreamPut i, "0" + crlf + crlf
    ' the end of a long one may still be on its way (see wnSent)
    IF wngStSent(i) > wngAtOnce THEN
        wnLong i, wngStSent(i)
    ELSE
        wnStreamDrop i
    END IF
END SUB

' -1 while the answer id goes on and the other side is there.
FUNCTION StreamIsOpen% (id AS LONG)
    DIM i AS LONG
    StreamIsOpen% = 0
    i = wnStream&(id)
    IF i = 0 THEN EXIT FUNCTION
    IF _CONNECTED(wngStConn(i)) THEN StreamIsOpen% = -1 ELSE wnStreamDrop i
END FUNCTION

' How many streams and listeners of events are open (on a path like pattern;
' all when "").
FUNCTION StreamCount& (OPTIONAL pattern AS STRING = "")
    DIM i AS LONG, n AS LONG
    IF wngStN = 0 THEN StreamCount& = 0: EXIT FUNCTION
    FOR i = 1 TO wngMaxStreams
        IF wngStKind(i) >= 1 AND wngStKind(i) <= 3 THEN
            IF pattern = "" THEN
                n = n + 1
            ELSEIF wnLike(pattern, wngStPath(i)) THEN
                n = n + 1
            END IF
        END IF
    NEXT
    StreamCount& = n
END FUNCTION

' Sends an event to the listener id: its data, its name (the page hears it with
' addEventListener), and an id the browser says when it comes back.
SUB EventSend (id AS LONG, text AS STRING, OPTIONAL event AS STRING = "", OPTIONAL eventId AS STRING = "")
    DIM i AS LONG
    i = wnStream&(id)
    IF i THEN
        IF wngStKind(i) = 3 THEN wnStreamPut i, wnEventText$(text, event, eventId)
    END IF
END SUB

' Sends an event to every listener (on a path like pattern; all when "").
SUB EventBroadcast (text AS STRING, OPTIONAL event AS STRING = "", OPTIONAL pattern AS STRING = "", OPTIONAL eventId AS STRING = "")
    DIM i AS LONG, t AS STRING
    IF wngStN = 0 THEN EXIT SUB
    t = wnEventText$(text, event, eventId)
    FOR i = 1 TO wngMaxStreams
        IF wngStKind(i) = 3 THEN
            IF pattern = "" THEN
                wnStreamPut i, t
            ELSEIF wnLike(pattern, wngStPath(i)) THEN
                wnStreamPut i, t
            END IF
        END IF
    NEXT
END SUB

'-------------------------------------------------------------------------------
' Rooms and values of WebSockets
'-------------------------------------------------------------------------------

' Puts socket id in a room (a name of your own); it can be in several.
SUB SocketJoin (id AS LONG, room AS STRING)
    DIM i AS LONG
    i = wnSockSlot(id)
    IF i THEN wngSkRooms(i) = wnBagSet$(wngSkRooms(i), room, "1")
END SUB

' Takes socket id out of a room, or of all when room is left out.
SUB SocketLeave (id AS LONG, OPTIONAL room AS STRING = "")
    DIM i AS LONG
    i = wnSockSlot(id)
    IF i = 0 THEN EXIT SUB
    IF room = "" THEN wngSkRooms(i) = "" ELSE wngSkRooms(i) = wnBagSet$(wngSkRooms(i), room, "")
END SUB

' -1 when socket id is in room. It is still right in the turn of SocketClosed.
FUNCTION SocketInRoom% (id AS LONG, room AS STRING)
    DIM i AS LONG
    i = wnSockKnown&(id)
    SocketInRoom% = 0
    IF i THEN SocketInRoom% = (wnBagGet$(wngSkRooms(i), room) = "1")
END FUNCTION

' Sends text to every open socket in room, but not to socket except.
SUB SocketToRoom (room AS STRING, text AS STRING, OPTIONAL except AS LONG = 0)
    DIM i AS LONG, t AS STRING
    t = wnUtf8$(text)
    FOR i = 1 TO wngSkTop
        IF wngSkState(i) = 1 AND wngSkId(i) <> except AND wngSkRooms(i) <> "" THEN
            IF wnBagGet$(wngSkRooms(i), room) = "1" THEN wnSockFrame i, 1, t
        END IF
    NEXT
END SUB

' How many open sockets are in room.
FUNCTION SocketRoomCount& (room AS STRING)
    DIM i AS LONG, n AS LONG
    FOR i = 1 TO wngSkTop
        IF wngSkState(i) = 1 AND wngSkRooms(i) <> "" THEN
            IF wnBagGet$(wngSkRooms(i), room) = "1" THEN n = n + 1
        END IF
    NEXT
    SocketRoomCount& = n
END FUNCTION

' Keeps a value with socket id (the name of who is there); "" removes it.
SUB SocketSet (id AS LONG, name AS STRING, value AS STRING)
    DIM i AS LONG
    i = wnSockSlot(id)
    IF i THEN wngSkVals(i) = wnBagSet$(wngSkVals(i), name, value)
END SUB

' A value of SocketSet; "" when there is none. It is still there in the turn
' of SocketClosed.
FUNCTION SocketGet$ (id AS LONG, name AS STRING)
    DIM i AS LONG
    i = wnSockKnown&(id)
    IF i THEN SocketGet$ = wnBagGet$(wngSkVals(i), name) ELSE SocketGet$ = ""
END FUNCTION

' Asks a socket that said nothing for seconds whether it is there (a ping,
' which browsers answer by themselves), and ends it with 1006 when no answer
' came after as long again. It also keeps proxies from closing quiet
' sockets. 0 (the default) never asks.
SUB SocketKeepAlive (seconds AS DOUBLE)
    wngSkAlive = seconds
END SUB

'-------------------------------------------------------------------------------
' The module's own
'-------------------------------------------------------------------------------

' Sends the head of an answer that goes on, and keeps its connection.
SUB wnStreamStart (contentType AS STRING, kind AS LONG, more AS STRING)
    DIM out AS STRING, i AS LONG
    out = wnHead$("Content-Type: " + wnOneLine$(contentType) + CHR$(13) + CHR$(10) + more)
    IF wngMethod <> "HEAD" THEN
        i = wnKeep&(wngCur, kind)
        IF i = 0 THEN ReplyStatus 503: EXIT SUB
        PUT #wngStConn(i), , out
        wngStLastId = wngStLastId + 1
        wngStId(i) = wngStLastId: wngStNow = wngStLastId
    ELSE
        PUT #wngHandle, , out
        wnDrop wngCur
    END IF
    wngReplied = -1
    wngBusyAt = TIMER(.001)
    wnCounted wngStatus, -1
END SUB

' The place of the stream id; 0 when it is over.
FUNCTION wnStream& (id AS LONG)
    DIM i AS LONG
    wnStream& = 0
    IF id = 0 OR wngStN = 0 THEN EXIT FUNCTION
    FOR i = 1 TO wngMaxStreams
        IF wngStId(i) = id AND wngStKind(i) >= 1 AND wngStKind(i) <= 3 THEN wnStream& = i: EXIT FUNCTION
    NEXT
END FUNCTION

' An event as the HTML standard writes it: a field on a line, a blank line at
' the end. A line end in the data begins another data line.
FUNCTION wnEventText$ (text AS STRING, event AS STRING, eventId AS STRING)
    DIM r AS STRING, i AS LONG, c AS STRING, lf AS STRING, t AS STRING
    lf = CHR$(10)
    IF event <> "" THEN r = "event: " + wnOneLine$(event) + lf
    IF eventId <> "" THEN r = r + "id: " + wnOneLine$(eventId) + lf
    r = r + "data: "
    t = wnUtf8$(text)
    IF INSTR(t, lf) = 0 AND INSTR(t, CHR$(13)) = 0 THEN
        r = r + t
    ELSE
        FOR i = 1 TO LEN(t)
            c = MID$(t, i, 1)
            IF c = CHR$(13) THEN
                IF MID$(t, i + 1, 1) = lf THEN i = i + 1
                c = lf
            END IF
            IF c = lf THEN r = r + lf + "data: " ELSE r = r + c
        NEXT
    END IF
    wnEventText$ = r + lf + lf
END FUNCTION

' The slot of the socket with id, also in the turn in which it closed.
FUNCTION wnSockKnown& (id AS LONG)
    DIM i AS LONG
    i = wnSockSlot(id)
    IF i = 0 AND id <> 0 AND wngEvKind = 3 AND id = wngEvId THEN
        FOR i = 1 TO wngMaxSockets
            IF wngSkId(i) = id THEN EXIT FOR
        NEXT
        IF i > wngMaxSockets THEN i = 0
    END IF
    wnSockKnown& = i
END FUNCTION
