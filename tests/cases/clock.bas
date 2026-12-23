' A clock that goes back (TIME$ sets that of the program only): a client that
' says nothing is still refused in time, and does not stay for hours.
'$IMPORT:'webnest'
$CONSOLE:ONLY
'$INCLUDE:'client.bi'
crlf$ = CHR$(13) + CHR$(10)
WebQuiet
TIME$ = "12:00:00"
WebTimeout 0.5
Web 18110
Ask "GET /half HTTP/1.1" + crlf$
start# = TIMER(.001)
DO: dummy = WebPoll: LOOP UNTIL TIMER(.001) - start# > 0.2
TIME$ = "11:50:00"
start# = TIMER(.001)
DO: dummy = WebPoll: LOOP UNTIL Pump OR TIMER(.001) - start# > 5
PRINT "in time:"; (TIMER(.001) - start# < 3)
WebClose
ShowAll ""
SYSTEM
'$INCLUDE:'client.bm'
