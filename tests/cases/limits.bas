' Requests that are not whole, not HTTP, too large, or come in pieces.
'$IMPORT:'webnest'
$CONSOLE:ONLY
'$INCLUDE:'client.bi'
crlf$ = CHR$(13) + CHR$(10)
WebQuiet
WebMaxBody 10
WebTimeout 0.5
Web 18103
Ask "HELLO" + crlf$ + crlf$
Ask "GET nothing HTTP/1.1" + crlf$ + crlf$
AskBody "POST", "/echo", "0123456789", ""
AskBody "POST", "/echo", "0123456789A", ""
Ask "POST /echo HTTP/1.1" + crlf$ + "Transfer-Encoding: chunked" + crlf$ + crlf$ + "1" + crlf$ + "x" + crlf$ + "0" + crlf$ + crlf$
Ask "GET /echo HTTP/1.1" + crlf$ + "Host: never ends"
Ask "POST /echo HTTP/1.1" + crlf$ + "Content-Length: 5" + crlf$
piece = tcN
start# = TIMER(.001)
DO
    IF WebPoll THEN
        IF Route("POST", "/echo") THEN Reply "got [" + RequestBody + "]"
    END IF
    IF piece > 0 AND TIMER(.001) - start# > 0.2 THEN
        a$ = crlf$ + "ab": PUT #tcConn(piece), , a$
        a$ = "cde": PUT #tcConn(piece), , a$
        piece = 0
    END IF
LOOP UNTIL Pump
WebClose
ShowAll ""
PRINT "served:"; WebServed
SYSTEM
'$INCLUDE:'client.bm'
