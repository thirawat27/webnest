# Reference

Every statement and function of webnest. `[...]` may be left out. Names that start with `wn`
are the module's own and may change.

- [The server](#the-server)
- [Routes](#routes)
- [The request](#the-request)
- [The answer](#the-answer)
- [Text helpers](#text-helpers)
- [How a request is handled](#how-a-request-is-handled)

## The server

| | |
|---|---|
| `Web port` | starts listening on `port` on every address of the computer. A port that is taken ends the program with a message and exit code 1 |
| `WebOpen` | waits for the next request: -1 when it is there, 0 after `WebStop`. `DO WHILE WebOpen` ... `LOOP` |
| `WebPoll` | -1 when a request is there now, else 0 at once. For a loop that does something else too |
| `WebStop` | `WebOpen` gives 0 after the request being answered; the server is closed then |
| `WebClose` | closes the server and every connection at once |
| `WebFiles urlPath$, folder$` | serves the files of `folder$` at `urlPath$` to `GET` and `HEAD` requests no route answered |
| `WebQuiet [on]` | no line on the screen for each request; `WebQuiet 0` turns the lines on again |
| `WebMaxBody bytes` | a request with a larger body is answered `413` (default 8388608) |
| `WebTimeout seconds` | a connection that has not sent a whole request by then is answered `408` (default 10) |
| `WebPort` | the port, 0 before `Web` |
| `WebServed` | how many requests were answered since `Web` |

## Routes

| | |
|---|---|
| `Route(method$, pattern$)` | -1 when the request is `method$` to a path like `pattern$` and it has no answer yet |

- `method$`: `GET`, `POST`, `PUT`, `PATCH`, `DELETE`, `OPTIONS`, or `*` for any, in any letter
  case. `GET` also takes `HEAD`; the answer to `HEAD` has no body.
- `pattern$`: parts separated by `/`. `:name` takes one part that is not empty; `*` as the last
  part takes the rest, also nothing. Other parts must be equal. A `/` at the end of the pattern or
  the path makes no difference.

| pattern | path | `Param` |
|---|---|---|
| `/users/:id` | `/users/7` | `id` = `7` |
| `/users/:id` | `/users/7/photos` | no match |
| `/a/:x/b/:y` | `/a/1/b/2` | `x` = `1`, `y` = `2` |
| `/files/*` | `/files/docs/a.txt` | `*` = `docs/a.txt` |
| `/files/*` | `/files` | `*` = `""` |

## The request

| | |
|---|---|
| `Param(name$)` | the part of the path that `:name` or `*` took, with `%XX` decoded |
| `QueryField(name$, [whenMissing$])` | a value of the query string, decoded (`+` is a space) |
| `FormField(name$, [whenMissing$])` | a field of a body sent as `application/x-www-form-urlencoded` |
| `RequestBody` | the body as it came |
| `RequestHeader(name$)` | a header, in any letter case; `""` when missing |
| `Cookie(name$)` | a cookie of the `Cookie` header, decoded |
| `RequestMethod` | `GET`, `POST`, ... in capitals |
| `RequestPath` | the path as it came, without the query: `/users/7` |
| `QueryString` | the query as it came, without `?` |
| `ClientAddress` | the address of the other computer: `127.0.0.1` |

## The answer

The first answer of a request is sent; later ones are ignored. After it the connection is closed.

| | |
|---|---|
| `Reply text$, [contentType$]` | the default type is `text/plain; charset=utf-8` |
| `ReplyHtml html$` | `text/html; charset=utf-8` |
| `ReplyJson json$` | `application/json; charset=utf-8` |
| `ReplyFile file$` | the file, its type from `MimeType`; `404` when it is not there |
| `ReplyStatus status, [text$]` | the status, with its text (`404 Not Found`) or `text$` as the body |
| `Redirect url$, [status]` | `Location: url$` with `303` (the browser follows with `GET`), or `301`, `302`, `307`, `308` |
| `SetStatus status` | the status of the next answer (default 200) |
| `SetHeader name$, value$` | one more header line of the next answer |
| `SetCookie name$, value$, [maxAge]` | `maxAge` in seconds; 0 until the browser closes, -1 removes the cookie. Cookies are `HttpOnly`, `SameSite=Lax`, for the whole site |
| `Replied` | -1 once the request has an answer |

## Text helpers

| | |
|---|---|
| `HtmlText(text$)` | `& < > " '` as entities |
| `JsonText(text$)` | a JSON string with its quotes |
| `JsonPair(name$, value$)` | `"name":value`; `value$` is JSON already |
| `UrlEncode(text$)` | everything but letters, digits and `- _ . ~` as `%XX` |
| `UrlDecode(text$, [plusIsSpace])` | `%XX` as bytes; `+` as a space unless `plusIsSpace` is 0 |
| `MimeType(file$)` | the content type of a file by its extension |
| `StatusText(status)` | `"Not Found"` for 404 |

## How a request is handled

1. `WebOpen` or `WebPoll` takes new connections, reads what they sent, and gives -1 for the first
   connection whose request is whole.
2. The loop body runs. The first `Reply...` sends the answer and closes the connection.
3. The next `WebOpen` or `WebPoll` first finishes the request before: if nothing answered it, a
   `GET` gets a file of `WebFiles`, and anything else `404 Not Found`.

Requests that never become whole are answered by webnest itself, without a turn of the loop:
`400` (not HTTP), `408` (too slow), `411` (a `Transfer-Encoding` body), `413` (too large) and
`431` (headers over 64 KB).
