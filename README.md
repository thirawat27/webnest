# webnest

Web servers, JSON APIs and WebSockets for [QBNex](https://github.com/thirawat27/QBNex), as
plain BASIC statements: routes, parameters, query strings, forms, cookies, redirects, the files
of a folder, pages from templates, Markdown, logins with sessions and password hashes, CSRF
tokens, JSON Web Tokens and WebSockets, file uploads, checks of forms, live events, caching, limits
and jobs. Written entirely in QBNex BASIC: no native library, the
same on Windows, Linux and macOS.

[ภาษาไทย](README.th.md)

```basic
'$IMPORT:'webnest'
$CONSOLE:ONLY

Web 8080
DO WHILE WebOpen
    IF Route("GET", "/") THEN ReplyHtml "<h1>Hello from QBNex</h1>"
    IF Route("GET", "/hello/:name") THEN Reply "Hello, " + Param("name") + "!"
LOOP
SYSTEM
```

That is a whole web server: open <http://localhost:8080/hello/Ann> in a browser. The loop
runs once for every request, and the first `Route` that matches answers it. A request that no
route answers gets `404 Not Found` by itself. There are no callbacks, no handles and nothing to
set up.

## Install

```sh
qbit install webnest          # from the registry
qbit install ./webnest        # or from a copy of this repository
```

`qbit update webnest` gets a newer version. More packages:
[qbit registry](https://github.com/thirawat27/qbit-registry).

## Showcase

<table align="center">
  <tr>
    <td width="50%" align="center"><a href="docs/images/post.png"><img src="docs/images/post.png" width="100%" alt="A post of the blog"></a><br><b><a href="examples/blog.bas">blog</a></b><br>Markdown and templates</td>
    <td width="50%" align="center"><a href="docs/images/new.png"><img src="docs/images/new.png" width="100%" alt="Writing a post after the login"></a><br><b><a href="examples/blog.bas">blog: a new post</a></b><br>A login, a session and a CSRF token</td>
  </tr>
  <tr>
    <td width="50%" align="center"><a href="docs/images/chat.png"><img src="docs/images/chat.png" width="100%" alt="Two people in the chat"></a><br><b><a href="examples/chat.bas">chat</a></b><br>WebSockets: everybody sees it as it is said</td>
  </tr>
</table>

## Examples

| | |
|---|---|
| [hello](examples/hello.bas) | the smallest server: a page and a route with a parameter |
| [todo](examples/todo.bas) | a JSON API (GET, POST) in front of a database, a page made from data, and the files of [public](examples/public). Needs `qbit install tuplewood` |
| [guestbook](examples/guestbook.bas) | a form sent with POST, a redirect after it, and a cookie |
| [blog](examples/blog.bas) | posts in Markdown, pages from the templates of [views](examples/views), a login with a session and CSRF tokens, an API with JSON Web Tokens. Needs `qbit install tuplewood` |
| [shelf](examples/shelf.bas) | files sent from a phone or computer and taken from another: uploads, checks, events that show a new file at once, a limit, and a job that tidies up. Needs `qbit install clockwork tuplewood` |
| [chat](examples/chat.bas) | a chat in the browser over WebSockets |

```sh
cd examples
qb run todo.bas
curl -d "text=buy milk" http://localhost:8080/api/todos
curl http://localhost:8080/api/todos
```

## Routes

```basic
IF Route("GET", "/") THEN ...
IF Route("GET", "/users/:id") THEN Reply "user " + Param("id")
IF Route("POST", "/users/:id/photos") THEN ...
IF Route("*", "/files/*") THEN Reply "you asked for " + Param("*")
```

`Route(method$, pattern$)` is -1 when the request has that method and a path like the
pattern, and nothing answered it yet; so the first route that matches wins. In the pattern,
`:name` takes one part of the path and `*` at the end takes the rest. Methods are `GET`, `POST`,
`PUT`, `PATCH`, `DELETE`, or `*` for any; `GET` also takes `HEAD` requests. A `/` at the end of
the path makes no difference.

## The request

| | |
|---|---|
| `Param("id")` | what `:id` (or `*`) of the route took, decoded |
| `QueryField("q", [whenMissing$])` | `/search?q=cat` gives `"cat"` |
| `FormField("name", [whenMissing$])` | a field of a form sent with POST |
| `NumberOf(text$, [whenBad], [lowest], [highest])` | a number out of any text, never an error |
| `RequestBody` | the body as it came: JSON, text or bytes |
| `RequestHeader("User-Agent")` | a header, in any letter case |
| `Cookie("theme")` | a cookie the browser sent |
| `RequestMethod`, `RequestPath`, `QueryString`, `ClientAddress` | the rest of it |

Anybody can write what is in a request. Look at a text before `VAL`: `&H` and 17 hex
digits give an Overflow error, which ends the program. `NumberOf` does that for you.

`RouteGroup("/api")` puts routes under one path. The module `webnest_api` is for programs that talk
to programs: `RequestJson("user.name")` is a value of a JSON body, `BasicLogin` and `BearerToken`
read logins of HTTP, and `RequestLanguage("en, th")` tells which language the visitor likes best.

## Forms and files

```basic
'$IMPORT:'webnest_forms'
Web 8080
DO WHILE WebOpen
    IF Route("POST", "/photos") THEN GetPhoto
LOOP

SUB GetPhoto
    CheckForm "email", "required|email"
    CheckForm "note", "max:200"
    IF NOT CheckOk THEN
        ReplyStatus 422, CheckError()
    ELSEIF UploadSave("photo", "photos/") THEN
        FlashAdd "Thank you": Redirect "/"
    END IF
END SUB
```

`webnest_forms` brings `webnest` along, as `webnest_api` and `webnest_live` do.

A form with `enctype="multipart/form-data"` sends files. `UploadCount`, `UploadName`, `UploadType`,
`UploadSize` and `UploadData` tell about them; names are made safe, so nobody writes outside the
folder. The rules are `required`, `min`, `max`, `number`, `integer`, `atleast`, `atmost`, `email`,
`url`, `date`, `in` and `same`; `CheckLanguage "th"` gives the messages in Thai. `FlashAdd` keeps a
message for the next page (`FlashNext`, `TemplateFlash`), and `Pager` with `PagerLinks` splits a long
list into pages.

## The answer

```basic
Reply "plain text"                        ' 200, text/plain
ReplyPage "Shop", "<h1>A page</h1>"       ' a whole page: title, UTF-8, fit for phones
ReplyHtml "<h1>A page</h1>"               ' only this, as text/html
ReplyJson "{" + JsonPair("ok", "true") + "}"
ReplyFile "report.pdf"                    ' the type comes from the extension
ReplyStatus 404                           ' or ReplyStatus 403, "Members only"
Redirect "/login"                         ' 303; Redirect "/new", 301

SetStatus 201                             ' for the next Reply
SetHeader "Cache-Control", "no-store"
SetCookie "theme", "dark", 3600           ' seconds; -1 removes it
```

Text is sent as UTF-8, so Thai and every other language work as they are.

## Live pages

```basic
'$IMPORT:'webnest_live'
WebTimer "clock", 1
Web 8080
DO WHILE WebOpen
    IF Route("GET", "/time") THEN ReplyEvents           ' new EventSource("/time") in the page
    IF TimerDue("clock") THEN EventBroadcast TIME$
LOOP
```

`ReplyEvents` keeps an answer open for events, `ReplyStream` for a long text in pieces
(`StreamSend`, `StreamEnd`). `WebTimer` gives the loop a turn every so many seconds. For
"every night at two", the module `webnest_jobs` puts the rules of
[clockwork](https://github.com/thirawat27/clockwork) into the loop:

```basic
'$IMPORT:'webnest_jobs'
WebJob "backup", "daily 02:00"
Web 8080
DO WHILE WebOpen
    IF WebJobDue("backup") THEN MakeBackup
    IF Route("GET", "/") THEN Reply NextRun("backup")
LOOP
```

## For a site other people use

```basic
WebSecure                          ' headers that browsers obey: no framing, no guessing of types
WebGzip                            ' text goes compressed
WebLimit 100, 60                   ' 100 requests a minute from one address, then 429
WebCors "https://app.example.com"  ' scripts of that site may call this API
WebHealth: WebMetrics              ' /health, and /metrics for Prometheus
WebLog "access.log"                ' a line for each request
WebErrorPage 404, "views/404.html" ' your own page, with {{status}} and {{message}}
```

Files are sent with an `ETag`, answer `304` when nothing changed, and can be fetched in parts
(`Range`), so videos can be wound; of a large file only that part is read. `NotModified(version$)` does the same for pages, and
`WebShutdown` ends the server when the last answers are out. Behind a proxy, `WebProxy` finds the
real `ClientAddress`.

## Files of a folder

```basic
WebFiles "/", "public"            ' public/style.css is /style.css
WebFiles "/static", "assets"      ' assets/logo.png is /static/logo.png
```

A `GET` request that no route answered is looked up in the folder. A folder gives its
`index.html`; paths with `..` are refused.

## Text helpers

`HtmlText(s$)` makes text safe inside HTML. `JsonText(s$)` makes a JSON string, and
`JsonField(name$, text$)` one `"name": "text"` of an object; `JsonPair(name$, value$)` is
the same for a number, `true` or other JSON, and `JsonList("a, b")` makes an array of texts.
`UrlEncode`, `UrlDecode`, `MimeType(file$)` and `StatusText(404)` complete them. A program that needs
only these, such as a bot, imports `webnest_text` instead of the server. For reading JSON other than the
body of a request, QBNex has the `json` module: `'$IMPORT:'json'`.

## Pages from templates

```basic
TemplateFolder "views"                    ' where the files are
TemplateLayout "layout.html"              ' wraps every page: {{{content}}} in it
TemplateSet "title", "My blog"
FOR i = 1 TO count
    TemplateRow "posts"                   ' a new row of the list posts
    TemplateField "title", title$(i)      ' a value of that row
NEXT
ReplyTemplate "home.html"                 ' or page$ = Template("home.html")
```

and `views/home.html`:

```html
{{> header}}
<h1>{{title}}</h1>
{{#each posts}}
  <p>{{@index}}. {{title}}</p>
{{else}}
  <p>No posts yet.</p>
{{/each}}
{{#if user}}<a href="/logout">Log out</a>{{else}}<a href="/login">Log in</a>{{/if}}
```

| | |
|---|---|
| `{{name}}` | the value, made safe for HTML (`<` is `&lt;`) |
| `{{{name}}}` | the value as it is: HTML you made, such as `MarkdownHtml` or `CsrfField` |
| `{{#if name}}` ... `{{else}}` ... `{{/if}}` | when the value is not `""`, `0` or `false`, or the list has rows |
| `{{#each list}}` ... `{{else}}` ... `{{/each}}` | once for each row; inside, `{{name}}` is a value of the row first, `{{@index}}` its number |
| `{{#if price > 100}}` ... `{{else if new}}` ..., `{{#unless name}}` | comparisons (`==`, `!=`, `<`, `>`, `<=`, `>=`, `not`), more conditions, and the opposite |
| `{{name \| upper}}` | filters: `upper`, `lower`, `trim`, `default:"none"`, `length`, `truncate:20`, `number:2`, `url`, `json`, `lines` |
| `{{> header}}` | the file `header.html` of the folder |
| `{{! a comment }}` | nothing |

`TemplateList "tags", tags$()` makes a row for each item of an array (`{{.}}` is the item).
`TemplateText(text$)` renders a template in a string. Files are read once and kept parsed;
`TemplateCache 0` reads them again every time, for editing templates while the server runs.
The values are cleared when a request starts, so one visitor's values never show to another.
A line that holds only a block tag (`{{#each}}`, `{{/if}}`, ...) leaves no empty line behind.

## Markdown

```basic
ReplyHtml MarkdownHtml(text$)
```

Headings, paragraphs, `*emphasis*`, `**strong**`, `~~strike~~`, code spans, fenced and indented
code (` ```basic ` gives `class="language-basic"`), links, images, lists (nested, numbered),
block quotes, tables (with `:---:` alignment), rules and line breaks, as
[CommonMark](https://commonmark.org) and GitHub write them. HTML in the text is shown as text, and
links to `javascript:` and the like are not made, so posts from visitors are safe to show.
`MarkdownHtml(text$, -1)` lets HTML through, for text you trust. Thai and other UTF-8 text
passes through as it is. The `webnest_markdown` module can be imported alone.

## Logins and security

```basic
stored$ = PasswordHash(password$)                  ' keep this, never the password
IF PasswordCheck(typed$, stored$) THEN             ' at login
    SessionRenew                                   ' a new session id after a login
    SessionSet "user", name$
END IF
IF SessionGet("user") = "" THEN Redirect "/login"  ' on pages for members
SessionEnd                                         ' log out
```

| | |
|---|---|
| `PasswordHash(password$, [rounds])` | PBKDF2-HMAC-SHA256 with a random salt, as one string: `pbkdf2-sha256$100000$salt$hash`. 100000 rounds take under a second |
| `PasswordCheck(password$, stored$)` | -1 when the password is the one stored |
| `SessionStart`, `SessionGet(name$)`, `SessionSet name$, value$`, `SessionEnd`, `SessionRenew` | values kept on the server for each browser; the browser has only a random id in a signed cookie. `SessionMaxAge seconds` (default a day without use) |
| `CsrfField`, `CsrfCheck` | a hidden field with the session's token for a form, and the check of it on POST (also from the `X-CSRF-Token` header) |
| `SetSignedCookie name$, value$, [maxAge]`, `SignedCookie(name$)` | a cookie nobody can change: `SignedCookie` gives `""` when it was changed or is too old |
| `WebSecret key$` | the key of the signatures; without it a random one is made for each run |
| `JwtMake(claims$, secret$, [seconds])`, `JwtCheck(token$, secret$)`, `JwtClaim(token$, name$)` | JSON Web Tokens signed with HS256, with `exp` after `seconds` (0: never) |
| `HmacSha256(key$, text$)`, `Pbkdf2Sha256(...)`, `SafeEqual(a$, b$)` | the parts: HMAC, PBKDF2 and a comparison that takes the same time whatever differs |
| `RandomToken([bytes])`, `RandomBytes(count)`, `Uuid` | random values from the system's generator (`BCryptGenRandom` on Windows, `/dev/urandom` elsewhere) |

A form with a token:

```basic
IF Route("GET", "/new") THEN TemplateSet "csrf", CsrfField: ReplyTemplate "new.html"   ' {{{csrf}}} in the form
IF Route("POST", "/new") THEN
    IF NOT CsrfCheck THEN ReplyStatus 403 ELSE ...
END IF
```

## WebSockets

```basic
WebSocketRoute "/chat"
DO WHILE WebOpen
    IF Route("GET", "/") THEN ReplyHtml page$
    IF SocketOpened("/chat") THEN SocketSend SocketId, "welcome"
    IF SocketMessage("/chat") THEN SocketBroadcast SocketText, "/chat"
    IF SocketClosed("/chat") THEN PRINT "socket"; SocketId; "closed:"; SocketCloseCode
LOOP
```

A request to a path of `WebSocketRoute` that asks for a WebSocket is answered `101` and the
connection stays open. Its events come to the same loop as the requests: `SocketOpened`,
`SocketMessage` and `SocketClosed` (each with an optional path pattern, `:name` works) with
`SocketId`, `SocketText`, `SocketBinary` and `SocketPath`. While `SocketOpened` is -1 the
request that opened the socket is the current one (`Cookie`, `QueryField`, `SessionGet`), so a
program can refuse it with `SocketClose`.

| | |
|---|---|
| `SocketSend id, text$`, `SocketSendBinary id, bytes$` | to one socket |
| `SocketBroadcast text$, [pattern$]` | to every open socket (of a path) |
| `SocketClose id, [code], [reason$]` | closes it (1000 unless given) |
| `SocketCount([pattern$])` | how many are open |
| `SocketJoin id, room$`, `SocketToRoom room$, text$`, `SocketLeave id` | rooms: a message only to those who are in it (module `webnest_live`) |
| `SocketSet id, name$, value$`, `SocketGet(id, name$)` | what the program wants to know about a socket (module `webnest_live`) |
| `SocketKeepAlive seconds` | pings that find sockets whose other side is gone |
| `SocketMaxMessage bytes` | larger messages close the socket with 1009 (default 1 MB) |

webnest takes masked frames only, joins fragments, answers pings, checks that text is UTF-8,
and does the close handshake. A page of another site may not open a socket (the `Origin` must be
the `Host`) unless `WebSocketRoute "/chat", -1`. Up to 256 sockets are open at a time.

## With a window, or anything else

`WebOpen` waits for the next request. `WebPoll` never waits (`WebWait(0.01)` waits that long at most), so a program can serve the web
and do something else in the same loop, such as a [formkit](https://github.com/thirawat27/formkit)
window:

```basic
'$IMPORT:'formkit'
'$IMPORT:'webnest'
Web 8080
Form "Server", 320, 140
DO WHILE FormOpen
    IF WebPoll THEN
        IF Route("GET", "/count") THEN Reply STR$(clicks)
    END IF
    IF Button("Click") THEN clicks = clicks + 1
    Label "Requests:" + STR$(WebServed)
LOOP
```

## The server

| | |
|---|---|
| `Web port` | starts listening; other computers can reach it unless a firewall stops them |
| `DO WHILE WebOpen` ... `LOOP` | one turn for every request, until `WebStop` |
| `WebPoll` | -1 when a request is there now; never waits |
| `WebStop`, `WebShutdown` | ends after the request being answered; after every request that began |
| `WebClose` | closes everything at once |
| `WebQuiet` | no line on the screen for each request |
| `WebMaxBody bytes` | larger bodies are answered 413 (default 8 MB) |
| `WebTimeout seconds` | a request that is not whole by then is answered 408 (default 10) |
| `WebKeepAlive seconds` | how long a connection waits for its next request (default 5); 0 closes it after each answer |
| `WebPort`, `WebServed`, `Replied` | the port, the number of answers, whether this request has one |

[docs/reference.md](docs/reference.md) has every statement and function.

## What it is, and what it is not

webnest speaks HTTP/1.1, keeps a connection open for the next request when the client asks for it, and
has up to 64 connections open at a time, and up to 256 WebSockets besides. That is plenty for tools, dashboards, local APIs, school projects and small
sites. It does not do HTTPS itself: put it behind a proxy such as Caddy or nginx when it faces
the internet. Cookies are `Secure` when the proxy sends `X-Forwarded-Proto: https`, as Caddy does
by itself. Sessions are kept in memory and end with the program, unless `SessionFile "sessions.dat"` keeps them
in a file. A request is
answered while the others wait, so a slow one (such as `PasswordHash`) holds the rest up.

## Tests

`tests/cases` holds programs that start a server and talk to it over real connections. CI runs
them with the QBNex conformance runner on Windows, Linux and macOS. The vectors of the tests are
those of RFC 4231 (HMAC), RFC 7914 (PBKDF2), RFC 7515 (JWS) and RFC 6455 (WebSocket), and the
Markdown is checked against markdown-it. Some of them use other packages too:
`qbit install qbtest tuplewood` first.

```sh
cargo run --release -p qbnex-conformance -- --qb ./qb --cases ../webnest/tests/cases
```

## License

MIT
