' A to-do list as a JSON API and a web page, kept in todo.db with tuplewood.
'   qbit install webnest tuplewood
'   qb run examples/todo.bas     then open http://localhost:8080/
'$IMPORT:'webnest_api'
'$IMPORT:'db'
$CONSOLE:ONLY
DIM SHARED todos AS Db, q AS DbQuery

todos.Open "todo.db"
todos.Exec "CREATE TABLE IF NOT EXISTS todo (id INTEGER PRIMARY KEY, text TEXT, done INTEGER DEFAULT 0)"

Web 8080
WebFiles "/", "public"
DO WHILE WebOpen
    IF Route("GET", "/api/todos") THEN ReplyJson TodoList$

    IF Route("POST", "/api/todos") THEN
        ' a form (text=buy milk) or JSON ({"text":"buy milk"})
        t$ = FormField("text")
        IF RequestJsonOk THEN t$ = RequestJson("text")
        IF t$ = "" OR todos.Num("SELECT count(*) FROM todo") >= 100 THEN
            ReplyStatus 422, "text is missing"
        ELSE
            q.Prepare todos, "INSERT INTO todo (text) VALUES (:text)"
            q.SetStr "text", t$
            q.Exec
            SetStatus 201
            ReplyJson TodoJson$(LTRIM$(STR$(todos.LastId)))
        END IF
    END IF

    IF Route("POST", "/api/todos/:id/done") THEN
        q.Prepare todos, "UPDATE todo SET done = 1 WHERE id = :id"
        q.SetStr "id", Param("id") ' a value, never a part of the SQL
        q.Exec
        IF todos.Changes = 0 THEN ReplyStatus 404 ELSE ReplyJson TodoJson$(Param("id"))
    END IF

    IF Route("GET", "/todos") THEN
        page$ = "<h1>To do</h1><ul>"
        q.Prepare todos, "SELECT text, done FROM todo ORDER BY id"
        WHILE q.Fetch
            page$ = page$ + "<li>" + HtmlText(q.Str("text"))
            IF q.Int("done") THEN page$ = page$ + " (done)"
            page$ = page$ + "</li>"
        WEND
        ReplyPage "To do", page$ + "</ul>"
    END IF
LOOP
todos.Close

' The row q is at, as JSON.
FUNCTION RowJson$
    DIM d AS STRING
    d = "false": IF q.Int("done") THEN d = "true"
    RowJson$ = "{" + JsonPair("id", q.Str("id")) + "," + JsonField("text", q.Str("text")) + "," + JsonPair("done", d) + "}"
END FUNCTION

FUNCTION TodoJson$ (id AS STRING)
    q.Prepare todos, "SELECT * FROM todo WHERE id = :id"
    q.SetStr "id", id
    IF q.Fetch THEN TodoJson$ = RowJson$
END FUNCTION

FUNCTION TodoList$
    DIM s AS STRING
    q.Prepare todos, "SELECT * FROM todo ORDER BY id"
    WHILE q.Fetch
        IF s <> "" THEN s = s + ","
        s = s + RowJson$
    WEND
    TodoList$ = "[" + s + "]"
END FUNCTION
