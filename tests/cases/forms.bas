' JSON that was sent, numbers, checks of fields, what the client likes best,
' and the logins of HTTP.
'$IMPORT:'webnest_api'
'$IMPORT:'webnest_forms'
$CONSOLE:ONLY
'$INCLUDE:'client.bi'
DIM crlf AS STRING, q AS STRING
crlf = CHR$(13) + CHR$(10): q = CHR$(34)
WebQuiet

PRINT "== numbers"
PRINT NumberOf("12"); NumberOf(" -3.5 "); NumberOf(".5"); NumberOf("1e3", -1); NumberOf("&H" + STRING$(20, "F"), -1); NumberOf("", 7); NumberOf("12x", 7)
PRINT NumberOf("151", 0, 0, 150); NumberOf("150", 0, 0, 150); NumberOf("-1", 5, 0); NumberOf("1.2.3", 9); NumberOf("-", 9); NumberOf(STRING$(41, "1"), 9)

PRINT "== rules"
CheckRule "required", " "
CheckRule "min:3", "กข"
CheckRule "min:3", "กขค"
CheckRule "max:3", "กขค"
CheckRule "max:2", "abc"
CheckRule "required|min:2|max:3", "a"
CheckRule "number", "1e5"
CheckRule "integer", "1.5"
CheckRule "integer|atleast:18", "17"
CheckRule "atleast:18|atmost:20", "20"
CheckRule "atmost:20", "20.01"
CheckRule "atmost:20", "&HFF"
CheckRule "in:red, green", "blue"
CheckRule "in:red, green", "green"
CheckRule "nosuch", "x"
emails$ = "a@b|a.b+c@d-e.co.th|@b|a@|a@b..c|a@-b.c|a b@c.d|a@b@c|ก@b.c|a@b.c"
PRINT "email:";: Many emails$, "email"
PRINT "url:";: Many "http://a|https://a.b/c?d=1#e|ftp://a|http://|javascript:alert(1)|http:///x|https://a b|https://a/" + q + "x|HTTPS://A", "url"
PRINT "date:";: Many "2026-12-31|2026-02-29|2024-02-29|1900-02-29|2000-02-29|2026-13-01|2026-1-01|2026-04-31|2569-01-00", "date"

Web 18114
j$ = "{" + q + "user" + q + ":{" + q + "name" + q + ":" + q + "ก\n" + q + "}," + q + "items" + q + ":[1,{" + q + "n" + q + ":2.50}]," + q + "no" + q + ":null," + q + "yes" + q + ":true}"
AskBody "POST", "/json", j$, ""
AskBody "POST", "/json", "[" + j$ + "," + j$ + "]", ""
AskBody "POST", "/json", "{" + q + "a" + q + ":", ""
AskBody "POST", "/json", STRING$(5000, "["), ""
AskBody "POST", "/json", "", ""
AskBody "POST", "/join", "email=x&age=17&p1=a&p2=b", ""
AskBody "POST", "/join", "email=a%40b.co&age=&p1=a&p2=a", ""
AskBody "POST", "/join?lang=th", "age=x&p1=a&p2=", ""
PRINT "== likes"
Likes "", ""
Likes "application/json", "th-TH, th;q=0.9, en;q=0.8"
Likes "text/*;q=0.5, */*;q=0.6", "*"
Likes "image/png", "fr"
Likes "text/html;q=0, */*", "en;q=0.1, th;q=0.2"
Likes "text/html;q=&HFFFFFFFFFFFFFFFFFFFFF", ","
PRINT "== logins"
Ask "GET /basic HTTP/1.1" + crlf + crlf
Login "Basic " + Base64_Encode("ann:pä:ss")
Login "bASIC  " + Base64_Encode("ann:pä:ss")
Login "Basic " + Base64_Encode("ann:pass")
Login "Basic " + Base64_Encode("ann")
Login "Basic %%%"
Login "Bearer t0k"
Login "Bearer nope"
DO
    IF WebPoll THEN
        IF Route("POST", "/json") THEN
            IF RequestJsonOk THEN
                Reply "[" + RequestJson("user.name") + "] " + RequestJson("items[1].n") + STR$(RequestJsonCount("items")) + STR$(RequestJsonCount) + " " + RequestJson("no", "(null)") + " " + RequestJson("yes") + " " + RequestJson("[1].items[0]", "(none)")
            ELSE
                ReplyStatus 400, "not JSON" + STR$(RequestJsonCount) + RequestJson("a", "!")
            END IF
        END IF
        IF Route("POST", "/join") THEN
            CheckLanguage QueryField("lang")
            CheckForm "email", "required|email"
            CheckForm "age", "integer|atleast:18"
            CheckForm "p2", "same:p1", QueryField("own", "")
            TemplateErrors
            IF CheckOk THEN Reply "welcome" ELSE Reply CheckErrorsJson + " " + CheckError("age") + "/" + CheckError + TemplateText(" {{#each errors}}{{name}} {{/each}}{{value_email}}: {{error_email}}")
        END IF
        IF Route("GET", "/likes") THEN Reply "[" + RequestAccepts("text/html, application/json") + "][" + RequestLanguage("en, th") + "]"
        IF Route("GET", "/basic") THEN
            IF BasicLogin("ann", "pä:ss") THEN
                Reply "in: " + BasicUser
            ELSEIF BearerToken <> "" THEN
                IF BearerToken = "t0k" THEN Reply "token" ELSE AskToken
            ELSE
                AskLogin "The " + q + "shop" + q + crlf + "X: 1"
            END IF
        END IF
    END IF
LOOP UNTIL Pump
WebClose
ShowAll "vary|www-authenticate|x"
SYSTEM

SUB CheckRule (rules AS STRING, value AS STRING)
    PRINT rules; " ["; value; "] ";
    CheckValue "v", value, rules
    PRINT CheckError("v");
    CheckLanguage "th"
    CheckValue "t", value, rules
    PRINT " / "; CheckError("t"); CheckOk
    CheckLanguage "en"
    wnNewTurn
END SUB

' Which of the values a rule takes.
SUB Many (list AS STRING, rule AS STRING)
    DIM p AS LONG, e AS LONG
    p = 1
    DO WHILE p <= LEN(list)
        e = INSTR(p, list + "|", "|")
        CheckValue "v", MID$(list, p, e - p), rule
        PRINT CheckOk;
        wnNewTurn
        p = e + 1
    LOOP
    PRINT
END SUB

SUB Likes (accept AS STRING, language AS STRING)
    DIM h AS STRING, crlf AS STRING
    crlf = CHR$(13) + CHR$(10)
    IF accept <> "" THEN h = "Accept: " + accept + crlf
    IF language <> "" THEN h = h + "Accept-Language: " + language + crlf
    Ask "GET /likes HTTP/1.1" + crlf + h + crlf
END SUB

SUB Login (value AS STRING)
    DIM crlf AS STRING
    crlf = CHR$(13) + CHR$(10)
    Ask "GET /basic HTTP/1.1" + crlf + "Authorization: " + value + crlf + crlf
END SUB
'$INCLUDE:'client.bm'
