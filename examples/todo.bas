' A to-do list as a JSON API and a web page, kept in memory.
'   qb run examples/todo.bas     then open http://localhost:8080/
'$IMPORT:'webnest'
$CONSOLE:ONLY
DIM SHARED todo(1 TO 100) AS STRING, done(1 TO 100) AS LONG, count AS LONG

Web 8080
WebFiles "/", "public"
DO WHILE WebOpen
    IF Route("GET", "/api/todos") THEN ReplyJson TodoList$

    IF Route("POST", "/api/todos") THEN
        IF FormField("text") = "" OR count = 100 THEN
            ReplyStatus 422, "text is missing"
        ELSE
            count = count + 1: todo(count) = FormField("text")
            SetStatus 201
            ReplyJson TodoJson$(count)
        END IF
    END IF

    IF Route("POST", "/api/todos/:id/done") THEN
        i = 0 ' found by its text: VAL of what a visitor sends can stop the program
        FOR k = 1 TO count: IF Param("id") = _TOSTR$(k) THEN i = k
        NEXT
        IF i < 1 OR i > count THEN ReplyStatus 404 ELSE done(i) = -1: ReplyJson TodoJson$(i)
    END IF

    IF Route("GET", "/todos") THEN
        page$ = "<h1>To do</h1><ul>"
        FOR i = 1 TO count
            page$ = page$ + "<li>" + HtmlText(todo(i))
            IF done(i) THEN page$ = page$ + " (done)"
            page$ = page$ + "</li>"
        NEXT
        ReplyHtml page$ + "</ul>"
    END IF
LOOP

FUNCTION TodoJson$ (i AS LONG)
    DIM d AS STRING
    d = "false": IF done(i) THEN d = "true"
    TodoJson$ = "{" + JsonPair("id", _TOSTR$(i)) + "," + JsonPair("text", JsonText(todo(i))) + "," + JsonPair("done", d) + "}"
END FUNCTION

FUNCTION TodoList$
    DIM s AS STRING, i AS LONG
    FOR i = 1 TO count
        IF i > 1 THEN s = s + ","
        s = s + TodoJson$(i)
    NEXT
    TodoList$ = "[" + s + "]"
END FUNCTION
