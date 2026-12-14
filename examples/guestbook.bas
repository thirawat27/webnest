' A guest book: a form that is sent with POST, a redirect after it, and a
' cookie that remembers the name of the visitor.
'   qb run examples/guestbook.bas     then open http://localhost:8080/
'$IMPORT:'webnest'
$CONSOLE:ONLY
DIM SHARED who(1 TO 200) AS STRING, said(1 TO 200) AS STRING, count AS LONG

Web 8080
DO WHILE WebOpen
    IF Route("GET", "/") THEN ReplyHtml Page$

    IF Route("POST", "/sign") THEN
        n$ = LEFT$(FormField("name"), 40): m$ = LEFT$(FormField("message"), 400)
        IF n$ <> "" AND m$ <> "" THEN
            IF count = 200 THEN count = 199: FOR i = 1 TO 199: who(i) = who(i + 1): said(i) = said(i + 1): NEXT
            count = count + 1: who(count) = n$: said(count) = m$
            SetCookie "name", n$, 86400 * 30
        END IF
        Redirect "/"
    END IF
LOOP
SYSTEM

FUNCTION Page$
    DIM s AS STRING, i AS LONG
    s = "<!DOCTYPE html><meta charset='utf-8'><title>Guest book</title>"
    s = s + "<style>body{font-family:sans-serif;max-width:40rem;margin:2rem auto}li{margin:.5rem 0}</style>"
    s = s + "<h1>Guest book</h1><form method='post' action='/sign'>"
    s = s + "<p><input name='name' placeholder='Your name' value='" + HtmlText(Cookie("name")) + "'></p>"
    s = s + "<p><textarea name='message' rows='3' cols='40' placeholder='Say something'></textarea></p>"
    s = s + "<p><button>Sign</button></p></form><ul>"
    FOR i = count TO 1 STEP -1
        s = s + "<li><b>" + HtmlText(who(i)) + "</b>: " + HtmlText(said(i)) + "</li>"
    NEXT
    Page$ = s + "</ul>"
END FUNCTION
