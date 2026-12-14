' Signed cookies, sessions and CSRF tokens, with a browser that keeps its
' cookies (the jar below). Random values are not printed.
'$IMPORT:'webnest'
$CONSOLE:ONLY
'$INCLUDE:'client.bi'
DIM SHARED jar AS STRING, crlf AS STRING
crlf = CHR$(13) + CHR$(10)
WebQuiet
Web 18105

PRINT "== signed cookies"
Visit "GET", "/signed/set", ""
Visit "GET", "/signed/get", ""
keep$ = jar
jar = Change$(jar, "who=", "who=x")
Visit "GET", "/signed/get", ""
jar = keep$
WebSecret "another key"
Visit "GET", "/signed/get", ""
WebSecret ""
jar = ""

PRINT "== a session"
Visit "GET", "/me", ""
Visit "GET", "/form", ""
token$ = Between$(tcGot(tcN), "value=" + CHR$(34), CHR$(34))
PRINT "token:"; LEN(token$)
first$ = CookieOf$("wn_session")
Visit "POST", "/login", "user=Ann+%E0%B8%81"
Visit "POST", "/login", "user=Ann&csrf=wrong"
Visit "POST", "/login", "user=Ann&csrf=" + token$
PRINT "new id after login:"; (CookieOf$("wn_session") <> first$ AND first$ <> "")
Visit "GET", "/me", ""
' the id from before the login is worth nothing now
keep$ = jar: jar = "wn_session=" + first$
Visit "GET", "/me", ""
' another browser
jar = ""
Visit "GET", "/me", ""
jar = keep$
' the token in a header
Ask "POST /api HTTP/1.1" + crlf + "Cookie: " + jar + crlf + "X-CSRF-Token: " + token$ + crlf + "Content-Length: 0" + crlf + crlf
Serve: Report
Visit "GET", "/logout", ""
Visit "GET", "/me", ""

PRINT "== sessions and cookies end"
SessionMaxAge 1
Visit "POST", "/login2", ""
Visit "GET", "/me", ""
Visit "GET", "/signed/short", ""
Visit "GET", "/signed/get", ""
t# = TIMER(.001)
DO: _DELAY 0.05: LOOP UNTIL ABS(TIMER(.001) - t#) > 2.2
Visit "GET", "/me", ""
Visit "GET", "/signed/get", ""
WebClose
SYSTEM

' One request with the cookies of the jar; the answer is shown and its
' cookies go to the jar.
SUB Visit (verb AS STRING, path AS STRING, body AS STRING)
    DIM extra AS STRING
    IF jar <> "" THEN extra = "Cookie: " + jar + crlf
    IF verb = "POST" THEN extra = extra + "Content-Type: application/x-www-form-urlencoded" + crlf
    AskBody verb, path, body, extra
    Serve
    Report
END SUB

SUB Serve
    DO
        IF WebPoll THEN
            IF Route("GET", "/signed/set") THEN SetSignedCookie "who", "Ann ไทย": SetSignedCookie "short", "brief", 1: Reply "set"
            IF Route("GET", "/signed/short") THEN SetSignedCookie "short", "brief", 1: Reply "set"
            IF Route("GET", "/signed/get") THEN Reply "who=" + SignedCookie("who") + " short=" + SignedCookie("short") + " none=" + SignedCookie("none")
            IF Route("GET", "/me") THEN Reply "user=" + SessionGet("user")
            IF Route("GET", "/form") THEN ReplyHtml "<form method='post'>" + CsrfField + "</form>"
            IF Route("POST", "/login") THEN
                IF CsrfCheck THEN
                    SessionRenew
                    SessionSet "user", FormField("user")
                    Reply "welcome " + SessionGet("user")
                ELSE
                    ReplyStatus 403
                END IF
            END IF
            IF Route("POST", "/login2") THEN SessionSet "user", "Bo": Reply "short session"
            IF Route("POST", "/api") THEN
                IF CsrfCheck THEN Reply "api ok" ELSE ReplyStatus 403
            END IF
            IF Route("GET", "/logout") THEN SessionEnd: Reply "bye"
        END IF
    LOOP UNTIL Pump
END SUB

' Prints the status and body of the last answer, the names of the cookies it
' set (a removed one with -), and keeps them in the jar.
SUB Report
    DIM g AS STRING, he AS LONG, p AS LONG, q AS LONG, ln AS STRING, c AS STRING, nm AS STRING, names AS STRING
    g = tcGot(tcN)
    he = INSTR(g, crlf + crlf)
    p = INSTR(g, crlf)
    IF LEFT$(MID$(g, he + 4), 5) = "<form" THEN
        PRINT LEFT$(g, p - 1); " | a form";
    ELSE
        PRINT LEFT$(g, p - 1); " | "; MID$(g, he + 4);
    END IF
    p = p + 2
    DO WHILE p < he
        q = INSTR(p, g, crlf)
        ln = MID$(g, p, q - p)
        IF LCASE$(LEFT$(ln, 12)) = "set-cookie: " THEN
            c = MID$(ln, 13, INSTR(ln, ";") - 13)
            nm = LEFT$(c, INSTR(c, "=") - 1)
            IF INSTR(ln, "Max-Age=0") THEN
                names = names + " -" + nm
                jar = Without$(jar, nm)
            ELSE
                names = names + " " + nm
                jar = Without$(jar, nm)
                IF jar <> "" THEN jar = jar + "; "
                jar = jar + c
            END IF
        END IF
        p = q + 2
    LOOP
    IF names <> "" THEN PRINT " | cookies:"; names ELSE PRINT
END SUB

' The jar without the cookie nm.
FUNCTION Without$ (j AS STRING, nm AS STRING)
    DIM r AS STRING, p AS LONG, q AS LONG, part AS STRING
    p = 1
    DO WHILE p <= LEN(j)
        q = INSTR(p, j, "; "): IF q = 0 THEN q = LEN(j) + 1
        part = MID$(j, p, q - p)
        IF LEFT$(part, LEN(nm) + 1) <> nm + "=" THEN
            IF r <> "" THEN r = r + "; "
            r = r + part
        END IF
        p = q + 2
    LOOP
    Without$ = r
END FUNCTION

FUNCTION CookieOf$ (nm AS STRING)
    CookieOf$ = Between$("; " + jar + ";", "; " + nm + "=", ";")
END FUNCTION

FUNCTION Between$ (s AS STRING, a AS STRING, b AS STRING)
    DIM p AS LONG, q AS LONG
    p = INSTR(s, a): IF p = 0 THEN EXIT FUNCTION
    p = p + LEN(a)
    q = INSTR(p, s, b): IF q = 0 THEN EXIT FUNCTION
    Between$ = MID$(s, p, q - p)
END FUNCTION

FUNCTION Change$ (s AS STRING, a AS STRING, b AS STRING)
    DIM p AS LONG
    p = INSTR(s, a)
    IF p = 0 THEN Change$ = s ELSE Change$ = LEFT$(s, p - 1) + b + MID$(s, p + LEN(a))
END FUNCTION
'$INCLUDE:'client.bm'
