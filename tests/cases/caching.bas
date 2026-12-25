' Files with ETag, 304 and Range; pages with versions; gzip; downloads;
' headers of every answer.
'$IMPORT:'webnest'
$CONSOLE:ONLY
'$INCLUDE:'client.bi'
DIM SHARED crlf AS STRING, q AS STRING
crlf = CHR$(13) + CHR$(10): q = CHR$(34)
IF NOT _DIREXISTS("wncache") THEN MKDIR "wncache"
OPEN "wncache/ten.txt" FOR OUTPUT AS #1: PRINT #1, "0123456789";: CLOSE #1
long$ = "": FOR i = 1 TO 100: long$ = long$ + "ภาษาไทย " + STR$(i): NEXT
OPEN "wncache/long.txt" FOR OUTPUT AS #1: PRINT #1, long$;: CLOSE #1
WebQuiet
WebFiles "/", "wncache"
WebFilesCache 60
WebHeader "X-All", "1" + crlf + "Evil: 1": WebHeader "X-Page", "all": WebHeader "X-Gone", "1": WebHeader "x-gone", ""
WebSecure "default-src 'self'"
Web 18115
tag$ = q + LEFT$(Hash_Sha1("0123456789"), 20) + q
keep$ = "etag|content-range|content-length|cache-control|accept-ranges|last-modified"

PRINT "== a file"
Fetch "/ten.txt", ""
Fetch "/ten.txt", "If-None-Match: " + q + "x" + q + ", W/" + tag$ + crlf
Fetch "/ten.txt", "If-None-Match: *" + crlf
Fetch "/ten.txt", "If-None-Match: " + q + "x" + q + crlf
Run2 keep$
PRINT "== parts of it"
ranges$ = "bytes=0-3|bytes=7-|bytes=-2|bytes=-99|bytes=5-99|bytes=10-|bytes=-0|bytes=4-2|bytes=0-0,2-3|bytes=a-b|bytes=-|lines=1-2|bytes=" + STRING$(30, "9") + "-"
p = 1
DO WHILE p < LEN(ranges$)
    e = INSTR(p, ranges$ + "|", "|")
    Fetch "/ten.txt", "Range: " + MID$(ranges$, p, e - p) + crlf
    p = e + 1
LOOP
Fetch "/ten.txt", "Range: bytes=1-2" + crlf + "If-Range: " + tag$ + crlf
Fetch "/ten.txt", "Range: bytes=1-2" + crlf + "If-Range: " + q + "old" + q + crlf
Ask "HEAD /ten.txt HTTP/1.1" + crlf + "Range: bytes=0-3" + crlf + crlf
Run2 "content-range|content-length"
PRINT "== pages"
Fetch "/page", ""
page$ = "W/" + q + LEFT$(Hash_Sha1("v1"), 20) + q
Fetch "/page", "If-None-Match: " + page$ + crlf
Fetch "/page", "If-Modified-Since: Sun, 06 Nov 1994 08:49:37 GMT" + crlf
Fetch "/page", "If-Modified-Since: Sun, 06 Nov 1994 08:49:36 GMT" + crlf
Fetch "/page", "If-None-Match: " + q + "no" + q + crlf + "If-Modified-Since: Sun, 06 Nov 1994 08:49:37 GMT" + crlf
Fetch "/page", "If-Modified-Since: Sun, 99 Nov 1994 99:49:37 GMT" + crlf
AskBody "POST", "/page", "", "If-None-Match: *" + crlf
Run2 keep$
PRINT "== headers"
Fetch "/own", ""
Fetch "/own", "X-Forwarded-Proto: https" + crlf
Fetch "/dl", ""
Run2 "x-all|evil|x-page|x-gone|x-content-type-options|x-frame-options|referrer-policy|cross-origin-opener-policy|content-security-policy|strict-transport-security|content-disposition|cache-control"
PRINT "== gzip"
WebGzip 300
Fetch "/long.txt", "Accept-Encoding: br, gzip" + crlf
Fetch "/long.txt", "Accept-Encoding: gzip;q=0, *" + crlf
Fetch "/long.txt", ""
Fetch "/ten.txt", "Accept-Encoding: gzip" + crlf
Fetch "/long.txt", "Accept-Encoding: gzip" + crlf + "Range: bytes=0-20" + crlf
Fetch "/long.txt", "Accept-Encoding: *;q=0.5" + crlf + "If-None-Match: " + q + LEFT$(Hash_Sha1(long$), 20) + "-gz" + q + crlf
DO: Turn: LOOP UNTIL Pump
g$ = tcGot(1)
IF INSTR(g$, "Content-Encoding: gzip") THEN
    g$ = MID$(g$, INSTR(g$, crlf + crlf) + 4)
    PRINT "shorter:"; LEN(g$) < LEN(long$); " head: "; Hex_Encode(LEFT$(g$, 10)); " size:"; CVL(RIGHT$(g$, 4)) = LEN(long$); " crc:"; _CV(_UNSIGNED LONG, LEFT$(RIGHT$(g$, 8), 4)) = Hash_Crc32(long$)
    ' the data in a zlib wrap again, with its Adler-32 from the original
    PRINT "same data:"; CHR$(120) + CHR$(156) + MID$(g$, 11, LEN(g$) - 18) + RIGHT$(_DEFLATE$(long$), 4) = _DEFLATE$(long$); _INFLATE$(_DEFLATE$(long$)) = long$
END IF
FOR i = 2 TO tcN
    p = INSTR(tcGot(i), crlf + crlf)
    h$ = LEFT$(tcGot(i), p)
    PRINT LEFT$(h$, INSTR(h$, crlf) - 1); " body"; LEN(tcGot(i)) - p - 3; " packed:"; INSTR(h$, "gzip") > 0; " vary:"; INSTR(h$, "Vary: Accept-Encoding") > 0
NEXT
WebClose
KILL "wncache/ten.txt": KILL "wncache/long.txt": RMDIR "wncache"
SYSTEM

SUB Turn
    IF NOT WebPoll THEN EXIT SUB
    IF Route("*", "/page") THEN
        IF NOT NotModified("v1", 784111777000) THEN Reply "a page"
    END IF
    IF Route("GET", "/own") THEN SetHeader "X-Page", "own": SetCache 60, -1: Reply "own"
    IF Route("GET", "/dl") THEN SetCache 0: ReplyDownload "wncache/ten.txt", "../รายงาน 100%" + q + ".txt"
END SUB

SUB Fetch (path AS STRING, extra AS STRING)
    Ask "GET " + path + " HTTP/1.1" + crlf + extra + crlf
END SUB

SUB Run2 (keep AS STRING)
    DO: Turn: LOOP UNTIL Pump
    ShowAll keep
    tcN = 0: ERASE tcGot: ERASE tcDone
END SUB
'$INCLUDE:'client.bm'
