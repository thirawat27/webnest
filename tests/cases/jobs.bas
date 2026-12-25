' Jobs of clockwork in the loop of the server, with requests in between.
'$IMPORT:'webnest_jobs'
$CONSOLE:ONLY
'$INCLUDE:'client.bi'
WebQuiet
' a clock of the test's own: a Monday morning
ClockSetTime "2026-12-14 07:59:58"
WebJob "open", "mon-fri 08:00"
WebJob "both", "daily 08:00"
WebJob "never", "cron 0 0 31 2 *"
WebJob "later", "in 1h"
Web 18120
AskGet "/a"
t# = TIMER(.001)
DO
    IF WebPoll THEN
        IF WebJobDue("open") THEN PRINT "open "; ClockText(-1D300, "time"); opened: opened = opened + 1
        IF WebJobDue("both") THEN PRINT "both, on its own turn:"; NOT WebJobDue("open"): done = done + 1
        IF WebJobDue("both") AND done = 1 THEN PRINT "asked twice in a turn"
        IF WebJobDue("never") OR WebJobDue("nobody") THEN PRINT "?"
        IF Route("GET", "/a") THEN Reply "a": PRINT "a request": ClockAdvance 5
        IF TimerDue("mine") THEN mine = mine + 1
    END IF
    x = Pump
LOOP UNTIL done > 0 OR ABS(TIMER(.001) - t#) > 10
PRINT "next: "; NextRun("open"); " / "; NextRun("later"); JobRuns("open"); JobRuns("both"); JobRuns("later")
' the timers of the program go on beside it
WebTimer "mine", 0.02, 3
t# = TIMER(.001)
DO
    IF WebPoll THEN
        IF TimerDue("mine") THEN mine = mine + 1
        IF WebJobDue("open") THEN PRINT "?"
    END IF
LOOP UNTIL ABS(TIMER(.001) - t#) > 0.5
PRINT "a timer beside it:"; mine
WebClose
SYSTEM
'$INCLUDE:'client.bm'
