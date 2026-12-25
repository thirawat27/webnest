' A small blog: posts written in Markdown, pages from the templates of
' views, a login with a session, forms with CSRF tokens, and a JSON API with
' JSON Web Tokens. The posts are kept in blog.db with tuplewood.
'   qbit install webnest tuplewood
'   cd examples
'   qb run blog.bas        then open http://localhost:8080/ and log in as
'                          admin with the password the program prints
'   curl -d "user=admin&password=..." http://localhost:8080/api/login
'   curl -H "Authorization: Bearer <token>" http://localhost:8080/api/me
'$IMPORT:'webnest_forms'
'$IMPORT:'db'
$CONSOLE:ONLY
DIM SHARED blog AS Db, q AS DbQuery
DIM SHARED adminHash AS STRING, apiKey AS STRING

' a password made for this run: only its hash is kept
password$ = LEFT$(RandomToken, 12)
adminHash = PasswordHash(password$)
PRINT "log in as admin with the password "; password$
apiKey = RandomBytes(32) ' signs the tokens of the API
blog.Open "blog.db"
blog.Exec "CREATE TABLE IF NOT EXISTS post (id INTEGER PRIMARY KEY, title TEXT, body TEXT, posted TEXT)"
IF blog.Num("SELECT count(*) FROM post") = 0 THEN AddPost "Hello, world", "This blog is written in **QBNex BASIC**." + CHR$(10) + CHR$(10) + "- posts in *Markdown*" + CHR$(10) + "- pages from templates" + CHR$(10) + CHR$(10) + "```basic" + CHR$(10) + "PRINT " + CHR$(34) + "Hello" + CHR$(34) + CHR$(10) + "```"

TemplateFolder "views"
TemplateLayout "layout.html"
Web 8080
DO WHILE WebOpen
    TemplateSet "user", SessionGet("user")

    IF Route("GET", "/") THEN
        TemplateSet "title", "QBNex blog"
        q.Prepare blog, "SELECT id, title, posted FROM post ORDER BY id DESC"
        WHILE q.Fetch
            TemplateRow "posts"
            TemplateField "id", q.Str("id")
            TemplateField "title", q.Str("title")
            TemplateField "date", q.Str("posted")
        WEND
        ReplyTemplate "home.html"
    END IF

    IF Route("GET", "/post/:id") THEN
        q.Prepare blog, "SELECT title, body, posted FROM post WHERE id = :id"
        q.SetStr "id", Param("id") ' a value, never a part of the SQL
        IF NOT q.Fetch THEN
            ReplyStatus 404
        ELSE
            TemplateFlash
            TemplateSet "title", q.Str("title")
            TemplateSet "date", q.Str("posted")
            TemplateSet "body", MarkdownHtml(q.Str("body")) ' HTML in a post is shown as text
            ReplyTemplate "post.html"
        END IF
    END IF

    IF Route("GET", "/login") THEN LoginPage ""

    IF Route("POST", "/login") THEN
        IF NOT CsrfCheck THEN
            ReplyStatus 403
        ELSEIF FormField("user") = "admin" AND PasswordCheck(FormField("password"), adminHash) THEN
            SessionRenew ' a new session id after a login
            SessionSet "user", "admin"
            Redirect "/"
        ELSE
            LoginPage "Wrong name or password."
        END IF
    END IF

    IF Route("GET", "/logout") THEN SessionEnd: Redirect "/"

    IF Route("GET", "/new") THEN
        IF SessionGet("user") = "" THEN
            Redirect "/login"
        ELSE
            TemplateSet "title", "Write a post"
            TemplateSet "csrf", CsrfField
            ReplyTemplate "new.html"
        END IF
    END IF

    IF Route("POST", "/new") THEN
        IF SessionGet("user") = "" OR NOT CsrfCheck THEN
            ReplyStatus 403
        ELSEIF FormField("title") = "" THEN
            ReplyStatus 422, "A post needs a title."
        ELSE
            AddPost FormField("title"), FormField("body")
            FlashAdd "The post is online."
            Redirect "/post/" + LTRIM$(STR$(blog.LastId))
        END IF
    END IF

    ' the API: a token for a name and password, then the token on each call
    IF Route("POST", "/api/login") THEN
        IF FormField("user") = "admin" AND PasswordCheck(FormField("password"), adminHash) THEN
            ReplyJson "{" + JsonField("token", JwtMake("{" + JsonField("sub", "admin") + "}", apiKey, 3600)) + "}"
        ELSE
            ReplyStatus 401
        END IF
    END IF

    IF Route("GET", "/api/me") THEN
        t$ = RequestHeader("Authorization")
        IF JwtCheck(t$, apiKey) THEN
            ReplyJson "{" + JsonField("user", JwtClaim(t$, "sub")) + "," + JsonPair("posts", LTRIM$(STR$(blog.Num("SELECT count(*) FROM post")))) + "}"
        ELSE
            ReplyStatus 401
        END IF
    END IF
LOOP
SYSTEM

SUB AddPost (t AS STRING, b AS STRING)
    q.Prepare blog, "INSERT INTO post (title, body, posted) VALUES (:title, :body, :posted)"
    q.SetStr "title", t: q.SetStr "body", b: q.SetStr "posted", DATE$ + " " + TIME$
    q.Exec
END SUB

SUB LoginPage (message AS STRING)
    TemplateSet "title", "Log in"
    TemplateSet "error", message
    TemplateSet "name", FormField("user")
    TemplateSet "csrf", CsrfField
    ReplyTemplate "login.html"
END SUB
