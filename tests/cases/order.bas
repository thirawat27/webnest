' Requests that wait are answered in the order their connections came, and
' WebWait waits no longer than it is told.
'$IMPORT:'webnest'
$CONSOLE:ONLY
'$INCLUDE:'client.bi'
WebQuiet
Web 18122
WebHealth
AskGet "/first"
IF WebWait(5) THEN Reply "": PRINT RequestPath
AskGet "/a": AskGet "/health": AskGet "/b": AskGet "/c"
' a request that is not whole does not hold up the ones after it
c1& = _OPENCLIENT("TCP/IP:18122:127.0.0.1")
a$ = "GET /late HTTP/1.1" + CHR$(13) + CHR$(10): PUT #c1&, , a$
AskGet "/d"
_DELAY 0.3
FOR i = 1 TO 4
    IF WebWait(5) THEN PRINT RequestPath: Reply ""
NEXT
a$ = CHR$(13) + CHR$(10): PUT #c1&, , a$
IF WebWait(5) THEN PRINT RequestPath: Reply ""
t# = TIMER(.001)
PRINT "nothing:"; WebWait(0.2); ABS(TIMER(.001) - t#) >= 0.19; ABS(TIMER(.001) - t#) < 3
WebClose
t# = TIMER(.001)
PRINT "closed:"; WebWait(5); ABS(TIMER(.001) - t#) < 3
SYSTEM
'$INCLUDE:'client.bm'
