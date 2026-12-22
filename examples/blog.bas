' A small blog: posts written in Markdown, pages from the templates of
' views, a login with a session, forms with CSRF tokens, and a JSON API with
' JSON Web Tokens.
'   cd examples
'   qb run blog.bas        then open http://localhost:8080/ and log in as
'                          admin with the password the program prints
'   curl -d "user=admin&password=..." http://localhost:8080/api/login
'   curl -H "Authorization: Bearer <token>" http://localhost:8080/api/me
'$IMPORT:'webnest'
$CONSOLE:ONLY
DIM SHARED title(1 TO 500) AS STRING, body(1 TO 500) AS STRING, posted(1 TO 500) AS STRING, count AS LONG
DIM SHARED adminHash AS STRING, apiKey AS STRING

' a password made for this run: only its hash is kept
password$ = LEFT$(RandomToken, 12)
adminHash = PasswordHash(password$)
PRINT "log in as admin with the password "; password$
apiKey = RandomBytes(32) ' signs the tokens of the API
AddPost "Hello, ภาษาไทย", "This blog is written in **QBNex BASIC**." + CHR$(10) + CHR$(10) + "- posts in *Markdown*" + CHR$(10) + "- pages from templates" + CHR$(10) + CHR$(10) + "```basic" + CHR$(10) + "PRINT " + CHR$(34) + "สวัสดี" + CHR$(34) + CHR$(10) + "```"

TemplateFolder "views"
TemplateLayout "layout.html"
Web 8080
DO WHILE WebOpen
    TemplateSet "user", SessionGet("user")

    IF Route("GET", "/") THEN
        TemplateSet "title", "QBNex blog"
        FOR i = count TO 1 STEP -1
            TemplateRow "posts"
            TemplateField "id", LTRIM$(STR$(i))
            TemplateField "title", title(i)
            TemplateField "date", posted(i)
        NEXT
        ReplyTemplate "home.html"
    END IF

    IF Route("GET", "/post/:id") THEN
        i = 0 ' found by its text: VAL of what a visitor sends can stop the program
        FOR k = 1 TO count: IF Param("id") = LTRIM$(STR$(k)) THEN i = k
        NEXT
        IF i < 1 OR i > count THEN
            ReplyStatus 404
        ELSE
            TemplateSet "title", title(i)
            TemplateSet "date", posted(i)
            TemplateSet "body", MarkdownHtml(body(i)) ' HTML in a post is shown as text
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
        ELSEIF FormField("title") = "" OR count = 500 THEN
            ReplyStatus 422, "A post needs a title."
        ELSE
            AddPost FormField("title"), FormField("body")
            Redirect "/post/" + LTRIM$(STR$(count))
        END IF
    END IF

    ' the API: a token for a name and password, then the token on each call
    IF Route("POST", "/api/login") THEN
        IF FormField("user") = "admin" AND PasswordCheck(FormField("password"), adminHash) THEN
            ReplyJson "{" + JsonPair("token", JsonText(JwtMake("{" + JsonPair("sub", JsonText("admin")) + "}", apiKey, 3600))) + "}"
        ELSE
            ReplyStatus 401
        END IF
    END IF

    IF Route("GET", "/api/me") THEN
        t$ = MID$(RequestHeader("Authorization"), 8)
        IF LEFT$(RequestHeader("Authorization"), 7) = "Bearer " AND JwtCheck(t$, apiKey) THEN
            ReplyJson "{" + JsonPair("user", JsonText(JwtClaim(t$, "sub"))) + "," + JsonPair("posts", LTRIM$(STR$(count))) + "}"
        ELSE
            ReplyStatus 401
        END IF
    END IF
LOOP
SYSTEM

SUB AddPost (t AS STRING, b AS STRING)
    count = count + 1
    title(count) = t: body(count) = b: posted(count) = DATE$ + " " + TIME$
END SUB

SUB LoginPage (message AS STRING)
    TemplateSet "title", "Log in"
    TemplateSet "error", message
    TemplateSet "name", FormField("user")
    TemplateSet "csrf", CsrfField
    ReplyTemplate "login.html"
END SUB
