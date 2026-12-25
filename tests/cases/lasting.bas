' Sessions in a file, messages for the next page, and pages of a list.
'$IMPORT:'webnest_forms'
$CONSOLE:ONLY
'$INCLUDE:'client.bi'
DIM SHARED crlf AS STRING
crlf = CHR$(13) + CHR$(10)
IF _FILEEXISTS("wn.ses") THEN KILL "wn.ses"
WebQuiet
WebSecret "a key that stays the same ......"
SessionFile "wn.ses"
Web 18119

PRINT "== the file"
AskGet "/set?v=%00%E0%B8%81"
Run2
c$ = MID$(tcGot(1), INSTR(tcGot(1), "Set-Cookie: ") + 12)
c$ = "Cookie: " + LEFT$(c$, INSTR(c$, ";") - 1) + crlf
WebClose
PRINT "written:"; _FILEEXISTS("wn.ses"); _FILEEXISTS("wn.ses.new")
OPEN "wn.ses" FOR BINARY AS #1: good$ = SPACE$(LOF(1)): GET #1, , good$: CLOSE #1
' as if the program began again
Again good$, "whole", c$
Again LEFT$(good$, LEN(good$) - 9), "cut", c$
bad$ = good$: MID$(bad$, 30, 1) = CHR$(ASC(bad$, 30) XOR 1)
Again bad$, "changed", c$
Again "", "empty", c$
Again good$, "whole", c$
WebSecret "another key ...................."
Again good$, "another key", c$
WebSecret "a key that stays the same ......"
SessionMaxAge -1
Again good$, "too old", c$
SessionMaxAge 100
Again "something else", "not ours", c$
OPEN "wn.ses" FOR INPUT AS #1: LINE INPUT #1, a$: CLOSE #1
PRINT "left alone: "; a$
KILL "wn.ses"

PRINT "== messages"
SessionFile ""
Web 18119
Fresh
AskGet "/flash"
Run2
c$ = MID$(tcGot(1), INSTR(tcGot(1), "Set-Cookie: ") + 12)
c$ = "Cookie: " + LEFT$(c$, INSTR(c$, ";") - 1) + crlf
Fresh: Ask "GET /shown HTTP/1.1" + crlf + c$ + crlf
Run2: Show 1, ""
Fresh: Ask "GET /shown HTTP/1.1" + crlf + c$ + crlf
Run2: Show 1, ""

PRINT "== pages"
Fresh
AskGet "/list?q=%3Cb%3E%27&page=5&x"
AskGet "/list"
AskGet "/list?page=99"
AskGet "/list?page=-1"
AskGet "/list?page=%26HFFFFFFFFFFFFFFFFFF"
AskGet "/list?page=2&total=0"
AskGet "/list?page=2&total=11"
AskGet "/list?page=2&total=10"
Run2
ShowAll ""
WebClose
SYSTEM

SUB Again (bytes AS STRING, what AS STRING, cookieLine AS STRING)
    SessionFile ""
    WebClose
    wngSesN = 0
    IF _FILEEXISTS("wn.ses") THEN KILL "wn.ses"
    OPEN "wn.ses" FOR OUTPUT AS #1: PRINT #1, bytes;: CLOSE #1
    SessionFile "wn.ses"
    Web 18119
    Fresh: Ask "GET /get HTTP/1.1" + crlf + cookieLine + crlf
    Run2
    PRINT what; ": "; MID$(tcGot(1), INSTR(tcGot(1), crlf + crlf) + 4)
    WebClose
END SUB

SUB Turn
    IF NOT WebPoll THEN EXIT SUB
    IF Route("GET", "/set") THEN SessionSet "v", QueryField("v"): Reply "set"
    IF Route("GET", "/get") THEN Reply "[" + Hex_Encode(SessionGet("v")) + "]"
    IF Route("GET", "/flash") THEN FlashAdd "Saved <1>": FlashAdd "", "": FlashAdd "ผิด", "error": Redirect "/shown"
    IF Route("GET", "/shown") THEN
        IF FlashNext THEN Reply FlashKind + "=" + FlashText + TemplateText$("") + Rest$ ELSE Reply "no message"
    END IF
    IF Route("GET", "/list") THEN
        Pager NumberOf(QueryField("total", "95")), 10
        Reply LTRIM$(STR$(PagerPage)) + " of" + STR$(PagerPages) + ":" + STR$(PagerFirst) + " to" + STR$(PagerLast) + " " + PagerLinks("<", ">")
    END IF
END SUB

FUNCTION Rest$
    TemplateFlash
    Rest$ = TemplateText("{{#each flash}};{{kind}}={{text}}{{/each}}")
END FUNCTION

' Answers what was asked since Fresh.
SUB Run2
    DO: Turn: LOOP UNTIL Pump
END SUB

SUB Fresh
    tcN = 0: ERASE tcGot: ERASE tcDone
END SUB
'$INCLUDE:'client.bm'
