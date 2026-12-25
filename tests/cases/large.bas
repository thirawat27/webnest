' Files above 4 MB: only the part that is asked for is read, a film "to the
' end" comes in pieces, and there is no ETag.
'$IMPORT:'webnest'
$CONSOLE:ONLY
'$INCLUDE:'client.bi'
DIM SHARED crlf AS STRING, all AS STRING
crlf = CHR$(13) + CHR$(10)
IF NOT _DIREXISTS("wnlarge") THEN MKDIR "wnlarge"
' 5,000,000 bytes: 000000000. 000000001. ...
FOR i = 0 TO 499: part$ = part$ + RIGHT$("00000000" + LTRIM$(STR$(i)), 9) + ".": NEXT
all = SPACE$(5000000)
FOR i = 0 TO 999: MID$(all, i * 5000& + 1) = part$: MID$(all, i * 5000& + 1) = "<" + LTRIM$(STR$(i)) + ">": NEXT
Save "film.webm", all
Save "pack.zip", all
Save "words.txt", all
Save "edge.webm", LEFT$(all, 4194304)
Save "over.webm", LEFT$(all, 4194305)
WebQuiet
WebGzip
WebFiles "/", "wnlarge"
Web 18123

PRINT "== whole"
Fetch "/film.webm", ""
Fetch "/film.webm", "If-None-Match: " + CHR$(34) + "x" + CHR$(34) + crlf
Fetch "/film.webm", "If-None-Match: *" + crlf
Ask "HEAD /film.webm HTTP/1.1" + crlf + "Range: bytes=0-3" + crlf + crlf
Fetch "/words.txt", "Accept-Encoding: gzip" + crlf
Look
PRINT "== parts"
ranges$ = "0-0|0-999|2500000-2500999|4999999-|4999999-4999999|4999990-9999999|-1|-1000|-9999999|0-4999999|5000000-|5000000-5000001|-0|9-5|0-1,5-6"
p = 1
DO WHILE p < LEN(ranges$)
    e = INSTR(p, ranges$ + "|", "|")
    PRINT MID$(ranges$, p, e - p); ": ";
    Fetch "/film.webm", "Range: bytes=" + MID$(ranges$, p, e - p) + crlf
    Look
    p = e + 1
LOOP
PRINT "== to the end"
Fetch "/film.webm", "Range: bytes=0-" + crlf
Fetch "/film.webm", "Range: bytes=4194304-" + crlf
Fetch "/film.webm", "Range: bytes=805696-" + crlf
Fetch "/film.webm", "Range: bytes=805695-" + crlf
Fetch "/pack.zip", "Range: bytes=0-" + crlf
Fetch "/down", "Range: bytes=1-" + crlf
Fetch "/edge.webm", "Range: bytes=0-" + crlf
Fetch "/over.webm", "Range: bytes=0-" + crlf
Look
PRINT "== If-Range"
Fetch "/film.webm", "Range: bytes=0-9" + crlf + "If-Range: " + CHR$(34) + "x" + CHR$(34) + crlf
Fetch "/film.webm", "Range: bytes=0-9" + crlf + "If-Range: Sun, 06 Nov 1994 08:49:37 GMT" + crlf
Look
PRINT "== a status of its own"
Fetch "/gone", "Range: bytes=0-9" + crlf
Look
WebClose
KILL "wnlarge/film.webm": KILL "wnlarge/pack.zip": KILL "wnlarge/words.txt"
KILL "wnlarge/edge.webm": KILL "wnlarge/over.webm": RMDIR "wnlarge"
SYSTEM

SUB Save (file AS STRING, content AS STRING)
    OPEN "wnlarge/" + file FOR OUTPUT AS #1: PRINT #1, content;: CLOSE #1
END SUB

SUB Fetch (path AS STRING, extra AS STRING)
    Ask "GET " + path + " HTTP/1.1" + crlf + extra + crlf
END SUB

' Prints each answer: status, range, size, whether the bytes are the right ones
' of the file, and the other headers there are.
SUB Look
    DIM i AS LONG, g AS STRING, h AS STRING, r AS STRING, at AS LONG, k AS STRING
    DO
        IF WebPoll THEN
            IF Route("GET", "/down") THEN ReplyDownload "wnlarge/film.webm"
            IF Route("GET", "/gone") THEN SetStatus 404: ReplyFile "wnlarge/film.webm"
        END IF
    LOOP UNTIL Pump
    FOR i = 1 TO tcN
        g = tcGot(i): at = INSTR(g, crlf + crlf)
        h = LEFT$(g, at + 1): g = MID$(g, at + 4)
        PRINT MID$(h, 10, INSTR(h, crlf) - 10);
        r = Head$(h, "Content-Range"): at = 0
        IF r <> "" THEN PRINT " ["; r; "]";: at = VAL(MID$(r, 7))
        PRINT " length "; Head$(h, "Content-Length"); " got "; LTRIM$(STR$(LEN(g)));
        IF LEFT$(h, 12) <> "HTTP/1.1 416" AND LEN(g) > 0 THEN
            IF g = MID$(all, at + 1, LEN(g)) THEN PRINT " right"; ELSE PRINT " wrong";
        END IF
        IF Head$(h, "Accept-Ranges") <> "bytes" THEN PRINT " no Accept-Ranges";
        IF Head$(h, "ETag") <> "" THEN PRINT " ETag";
        k = Head$(h, "Content-Encoding"): IF k <> "" THEN PRINT " "; k;
        PRINT
    NEXT
    tcN = 0: ERASE tcGot: ERASE tcDone
END SUB

FUNCTION Head$ (h AS STRING, n AS STRING)
    DIM p AS LONG
    p = INSTR(h, crlf + n + ": ")
    IF p = 0 THEN Head$ = "": EXIT FUNCTION
    p = p + LEN(n) + 4
    Head$ = MID$(h, p, INSTR(p, h, crlf) - p)
END FUNCTION
'$INCLUDE:'client.bm'
