' Files of a folder (WebFiles), with WebOpen and WebStop.
'$IMPORT:'webnest'
$CONSOLE:ONLY
'$INCLUDE:'client.bi'
IF NOT _DIREXISTS("wnsite") THEN MKDIR "wnsite"
IF NOT _DIREXISTS("wnsite/sub") THEN MKDIR "wnsite/sub"
WriteFile "wnsite/index.html", "<p>index</p>"
WriteFile "wnsite/style.css", "p{}"
WriteFile "wnsite/sub/index.html", "<p>sub</p>"
WriteFile "wnsite/sub/a b.txt", "with a space"
WriteFile "secret.txt", "secret"

WebQuiet
Web 18102
WebFiles "/", "wnsite/"
AskGet "/"
AskGet "/style.css"
AskGet "/sub"
AskGet "/sub/?x=1"
AskGet "/sub/a%20b.txt"
AskGet "/../secret.txt"
AskGet "/%2e%2e/secret.txt"
AskGet "/sub/..%5c..%5csecret.txt"
AskGet "/missing.png"
AskBody "POST", "/style.css", "", ""
Ask "HEAD /style.css HTTP/1.1" + CHR$(13) + CHR$(10) + CHR$(13) + CHR$(10)
AskGet "/sub?x=1&y=%0d%0aA"
AskGet "/api"
DO WHILE WebOpen
    IF Route("GET", "/api") THEN Reply "a route"
    IF WebServed >= tcN - 1 THEN WebStop
LOOP
PRINT "open after stop:"; WebPoll
DO: LOOP UNTIL Pump
ShowAll "content-type|location"
PRINT "served:"; WebServed

KILL "wnsite/sub/index.html": KILL "wnsite/sub/a b.txt": RMDIR "wnsite/sub"
KILL "wnsite/index.html": KILL "wnsite/style.css": RMDIR "wnsite"
KILL "secret.txt"
SYSTEM

SUB WriteFile (file AS STRING, text AS STRING)
    OPEN file FOR OUTPUT AS #1: PRINT #1, text;: CLOSE #1
END SUB
'$INCLUDE:'client.bm'
