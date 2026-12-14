' Routes, parameters, queries, forms, cookies, headers and the answers.
'$IMPORT:'webnest'
$CONSOLE:ONLY
'$INCLUDE:'client.bi'
WebQuiet
Web 18101
AskGet "/"
AskGet "/hello/Ann%20Lee"
AskGet "/hello/"
AskGet "/hello/a/b"
AskGet "/files/docs/a%2Bb.txt"
AskGet "/search?q=red+cat&page=2&empty="
AskGet "/users/7/"
AskBody "POST", "/form", "name=Ann+Lee&city=Bangkok%20%E0%B8%81", "Content-Type: application/x-www-form-urlencoded" + CHR$(13) + CHR$(10)
AskBody "PUT", "/json", "{" + CHR$(34) + "a" + CHR$(34) + ":1}", ""
AskBody "DELETE", "/hello/Ann", "", ""
Ask "GET /cookie HTTP/1.1" + CHR$(13) + CHR$(10) + "Cookie: theme=dark; who=Ann%20Lee" + CHR$(13) + CHR$(10) + "X-Test: yes" + CHR$(13) + CHR$(10) + CHR$(13) + CHR$(10)
AskGet "/setcookie"
AskGet "/go"
AskGet "/created"
AskGet "/teapot"
Ask "HEAD /hello/Bo HTTP/1.1" + CHR$(13) + CHR$(10) + CHR$(13) + CHR$(10)
AskGet "/nothing/here"
AskGet "/twice"
DO
    IF WebPoll THEN
        IF Route("GET", "/") THEN ReplyHtml "<p>home</p>"
        IF Route("GET", "/hello/:name") THEN Reply "Hello, " + Param("name") + "!"
        IF Route("*", "/files/*") THEN Reply "file " + Param("*") + " by " + RequestMethod
        IF Route("GET", "/search") THEN Reply "q=" + QueryField("q") + " page=" + QueryField("page") + " empty=[" + QueryField("empty", "x") + "] missing=[" + QueryField("missing", "none") + "] raw=" + QueryString
        IF Route("GET", "/users/:id") THEN Reply "user " + Param("id") + " at " + RequestPath
        IF Route("POST", "/form") THEN Reply FormField("name") + " / " + FormField("city") + " / " + FormField("zip", "?")
        IF Route("PUT", "/json") THEN ReplyJson "{" + JsonPair("got", JsonText(RequestBody)) + "}"
        IF Route("GET", "/cookie") THEN Reply Cookie("theme") + " " + Cookie("who") + " " + Cookie("none") + "|" + RequestHeader("x-test") + "|" + RequestHeader("HOST") + "|" + ClientAddress
        IF Route("GET", "/setcookie") THEN SetCookie "who", "Ann Lee", 3600: SetCookie "old", "", -1: Reply "set"
        IF Route("GET", "/go") THEN Redirect "/elsewhere"
        IF Route("GET", "/created") THEN SetStatus 201: SetHeader "X-Id", "42": Reply "made"
        IF Route("GET", "/teapot") THEN ReplyStatus 403, "Members only"
        IF Route("GET", "/twice") THEN Reply "first"
        IF Route("GET", "/twice") THEN Reply "second"
        IF Replied THEN replies = replies + 1
    END IF
LOOP UNTIL Pump
WebClose
ShowAll "location|set-cookie|x-id|content-type|content-length"
PRINT "answered by routes:"; replies; " served:"; WebServed
SYSTEM
'$INCLUDE:'client.bm'
