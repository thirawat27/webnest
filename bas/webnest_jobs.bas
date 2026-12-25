'===============================================================================
' webnest_jobs ('$IMPORT:'webnest_jobs', which brings webnest and clockwork)
'===============================================================================
' Work on a schedule while the server answers requests, with the rules of the
' package clockwork:
'
'   '$IMPORT:'webnest_jobs'
'   WebJob "backup", "daily 02:00"
'   WebJob "clean", "every 10m"
'   WebJob "report", "mon-fri 08:30"
'   Web 8080
'   DO WHILE WebOpen
'       IF WebJobDue("backup") THEN ...
'       IF Route("GET", "/") THEN ...
'   LOOP
'
' JobPause, JobRunNow, NextRun and the rest of clockwork work with these jobs.
' ClockWait and ClockPoll are not for this loop: WebJobDue calls them. A program
' that needs only "every so many seconds" has WebTimer in webnest itself.
'
' Names that start with wn are the module's own and may change.
'===============================================================================

'$IMPORT:'webnest'
'$IMPORT:'clockwork'

DIM SHARED wngJbTurn AS LONG, wngJbDue AS LONG

' Adds a job, or changes its rule: every 10m, daily 02:00, mon-fri 08:30,
' cron 0 8 * * mon, once 2026-12-31 23:59, in 5m. A rule that is not right ends
' the program with a message, as Job of clockwork does.
SUB WebJob (name AS STRING, rule AS STRING)
    Job name, rule
    WebTimer "webnest_jobs", 0.1
END SUB

' -1 when this turn of the loop is for the job name. A turn has one job; two
' that are due at the same time have a turn each.
FUNCTION WebJobDue% (name AS STRING)
    WebJobDue% = 0
    IF NOT TimerDue("webnest_jobs") THEN EXIT FUNCTION
    IF wngJbTurn <> wngTurns THEN wngJbTurn = wngTurns: wngJbDue = ClockPoll
    IF wngJbDue THEN WebJobDue% = Due(name)
END FUNCTION
