' Requests that try to get past the server, answers that must not break the
' protocol, and parts of HTTP that proxies and other clients use.
'$IMPORT:'webnest'
$CONSOLE:ONLY
'$INCLUDE:'client.bi'
DIM SHARED crlf AS STRING
crlf = CHR$(13) + CHR$(10)
IF NOT _DIREXISTS("wnstrict") THEN MKDIR "wnstrict"
IF NOT _DIREXISTS("wnstrict/sub") THEN MKDIR "wnstrict/sub"
OPEN "wnstrict/page.html" FOR OUTPUT AS #1: PRINT #1, "<p>page</p>";: CLOSE #1
OPEN "wnstrict/sub/index.html" FOR OUTPUT AS #1: PRINT #1, "<p>sub</p>";: CLOSE #1
WebQuiet
Web 18108
WebMaxBody 100000
WebFiles "/", "wnstrict"

Title "lengths: only digits, and one length"
Post "Content-Length: &H11111111111111111" + crlf, "abc"
Post "Content-Length: 1e3" + crlf, "abc"
Post "Content-Length: -3" + crlf, "abc"
Post "Content-Length:" + crlf, "abc"
Post "Content-Length: 3" + crlf + "Content-Length: 2" + crlf, "abc"
Post "Content-Length: 3" + crlf + "Content-Length: 3" + crlf, "abc"
Post "Content-Length:" + CHR$(9) + "3 " + crlf, "abc"
Post "Content-Length: 99999999999999999999" + crlf, "abc"
Post "Transfer-Encoding : chunked" + crlf + "Content-Length: 3" + crlf, "abc"

Title "a body that is too large, and headers that are"
Post "Content-Length: 3000000" + crlf, STRING$(3000000, "x")
Ask "GET /echo HTTP/1.1" + crlf + "X-Long: " + STRING$(70000, "x") + crlf + crlf

Title "line ends in a header value"
AskGet "/redirect?to=/a%0D%0ASet-Cookie:%20evil=1%00"
AskGet "/headers?v=1%0D%0A%0D%0A<b>"

Title "folders and names"
AskGet "//sub"
AskGet "/page.html."
AskGet "/page.html%20"

Title "targets"
Ask "GET http://test/target?a=1 HTTP/1.1" + crlf + crlf
Ask "GET http://test?/a=1 HTTP/1.1" + crlf + crlf
Ask "GET https://test HTTP/1.1" + crlf + crlf
AskGet "/%E0%B8%81/%E0%B8%82"
AskGet "/ก/ข"

Title "answers without a body, and names of statuses"
AskGet "/status/204": AskGet "/status/304": AskGet "/status/410"
AskGet "/status/431": AskGet "/status/502": AskGet "/status/504"

Title "cookies"
Ask "GET /cookie HTTP/1.1" + crlf + "Cookie: c=a+b%20c" + crlf + crlf
Ask "GET /cookie HTTP/1.1" + crlf + "X-Forwarded-Proto: https" + crlf + crlf

Title "Expect: 100-continue"
Ask "POST /echo HTTP/1.1" + crlf + "Expect: 100-Continue" + crlf + "Content-Length: 3" + crlf + crlf
DO: Turn: LOOP UNTIL Pump OR INSTR(tcGot(tcN), "100 Continue") > 0
IF INSTR(tcGot(tcN), "100 Continue") THEN PRINT "told to go on": tcGot(tcN) = ""
body$ = "abc": PUT #tcConn(tcN), , body$

Title "the log line"
WebQuiet 0
AskGet "/" + CHR$(27) + "[31mred" + CHR$(127) + CHR$(194) + CHR$(155) + "ก"
Title ""
PRINT "the text of ReplyStatus is still empty: ["; none$; "]"
WebClose
KILL "wnstrict/sub/index.html": RMDIR "wnstrict/sub"
KILL "wnstrict/page.html": RMDIR "wnstrict"
SYSTEM

' Shows the answers to what was asked since the last title, then the title.
SUB Title (text AS STRING)
    STATIC shown AS LONG
    DO: Turn: LOOP UNTIL Pump
    DO WHILE shown < tcN
        shown = shown + 1
        Show shown, "location|set-cookie|x-a|content-type|content-length"
    LOOP
    IF text <> "" THEN PRINT "== "; text
END SUB

SUB Post (headers AS STRING, content AS STRING)
    Ask "POST /echo HTTP/1.1" + crlf + headers + crlf + content
END SUB

SUB Turn
    SHARED none$
    IF NOT WebPoll THEN EXIT SUB
    IF Route("POST", "/echo") THEN Reply "got [" + RequestBody + "]"
    IF Route("GET", "/") THEN Reply "home"
    IF Route("GET", "/target") THEN Reply RequestPath + " " + QueryField("a")
    IF Route("GET", "/redirect") THEN Redirect QueryField("to")
    IF Route("GET", "/headers") THEN SetHeader "X-A", QueryField("v"): Reply "x", "text/plain" + QueryField("v")
    IF Route("GET", "/ก/:x") THEN Reply "Thai route, " + Param("x")
    IF Route("GET", "/status/:n") THEN ReplyStatus VAL(Param("n")), none$
    IF Route("GET", "/cookie") THEN SetCookie "s", "1": Reply "[" + Cookie("c") + "]"
END SUB
'$INCLUDE:'client.bm'
