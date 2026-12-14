# webnest

Web servers and JSON APIs for [QBNex](https://github.com/thirawat27/QBNex), as plain BASIC
statements: routes, parameters, query strings, forms, cookies, redirects and the files of a
folder. Written entirely in QBNex BASIC: one file, no native library, the same on Windows,
Linux and macOS.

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

## Examples

| | |
|---|---|
| [hello](examples/hello.bas) | the smallest server: a page and a route with a parameter |
| [todo](examples/todo.bas) | a JSON API (GET, POST), a page made from data, and the files of [public](examples/public) |
| [guestbook](examples/guestbook.bas) | a form sent with POST, a redirect after it, and a cookie |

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
| `RequestBody` | the body as it came: JSON, text or bytes |
| `RequestHeader("User-Agent")` | a header, in any letter case |
| `Cookie("theme")` | a cookie the browser sent |
| `RequestMethod`, `RequestPath`, `QueryString`, `ClientAddress` | the rest of it |

## The answer

```basic
Reply "plain text"                        ' 200, text/plain
ReplyHtml "<h1>A page</h1>"               ' text/html
ReplyJson "{" + JsonPair("ok", "true") + "}"
ReplyFile "report.pdf"                    ' the type comes from the extension
ReplyStatus 404                           ' or ReplyStatus 403, "Members only"
Redirect "/login"                         ' 303; Redirect "/new", 301

SetStatus 201                             ' for the next Reply
SetHeader "Cache-Control", "no-store"
SetCookie "theme", "dark", 3600           ' seconds; -1 removes it
```

Text is sent as UTF-8, so Thai and every other language work as they are.

## Files of a folder

```basic
WebFiles "/", "public"            ' public/style.css is /style.css
WebFiles "/static", "assets"      ' assets/logo.png is /static/logo.png
```

A `GET` request that no route answered is looked up in the folder. A folder gives its
`index.html`; paths with `..` are refused.

## Text helpers

`HtmlText(s$)` makes text safe inside HTML. `JsonText(s$)` makes a JSON string, and
`JsonPair(name$, value$)` one `"name": value` of an object. `UrlEncode`, `UrlDecode`,
`MimeType(file$)` and `StatusText(404)` complete them. For reading JSON, QBNex has the `json`
module: `'$IMPORT:'json'`.

## With a window, or anything else

`WebOpen` waits for the next request. `WebPoll` never waits, so a program can serve the web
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
| `WebStop` | ends after the request being answered |
| `WebClose` | closes everything at once |
| `WebQuiet` | no line on the screen for each request |
| `WebMaxBody bytes` | larger bodies are answered 413 (default 8 MB) |
| `WebTimeout seconds` | a request that is not whole by then is answered 408 (default 10) |
| `WebPort`, `WebServed`, `Replied` | the port, the number of answers, whether this request has one |

[docs/reference.md](docs/reference.md) has every statement and function.

## What it is, and what it is not

webnest speaks HTTP/1.1, answers one request on each connection and keeps up to 64 connections
open at a time. That is plenty for tools, dashboards, local APIs, school projects and small
sites. It does not do HTTPS itself: put it behind a proxy such as Caddy or nginx when it faces
the internet.

## Tests

`tests/cases` holds programs that start a server and talk to it over real connections. CI runs
them with the QBNex conformance runner on Windows, Linux and macOS:

```sh
cargo run --release -p qbnex-conformance -- --qb ./qb --cases ../webnest/tests/cases
```

## License

MIT
