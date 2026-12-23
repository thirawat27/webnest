' A whole page around a body, and fields of text for JSON.
'$IMPORT:'webnest'
$CONSOLE:ONLY
'$INCLUDE:'client.bi'
q$ = CHR$(34)
PRINT JsonField("name", "Ann"); " "; JsonField("say " + q$, "a" + q$ + "\" + CHR$(10) + "ไทย"); " "; JsonField("", "")
PRINT "{" + JsonField("name", "Ann") + "," + JsonPair("age", "30") + "}"
PRINT "as before: "; JsonField("n", "1") = JsonPair("n", JsonText("1"))
WebQuiet
Web 18112
AskGet "/"
AskGet "/css"
AskGet "/empty"
DO
    IF WebPoll THEN
        IF Route("GET", "/") THEN ReplyPage "Tom & <Jerry> ไทย", "<h1>Hi</h1>"
        IF Route("GET", "/css") THEN SetStatus 201: ReplyPage "Css", "<p>x</p>", "h1{color:green}"
        IF Route("GET", "/empty") THEN ReplyPage "", ""
    END IF
LOOP UNTIL Pump
WebClose
ShowAll "content-type|content-length"
SYSTEM
'$INCLUDE:'client.bm'
