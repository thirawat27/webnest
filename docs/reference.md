# Reference

Every statement and function of webnest. `[...]` may be left out. Names that start with `wn`
are the module's own and may change.

- [The server](#the-server)
- [Routes](#routes)
- [The request](#the-request)
- [The answer](#the-answer)
- [Text helpers](#text-helpers)
- [Templates](#templates)
- [Markdown](#markdown)
- [Passwords, keys and tokens](#passwords-keys-and-tokens)
- [Signed cookies, sessions and forms](#signed-cookies-sessions-and-forms)
- [WebSockets](#websockets)
- [How a request is handled](#how-a-request-is-handled)
- [Modules](#modules)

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
  the path makes no difference. Letters such as ก may come as they are or as `%XX`.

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
| `Cookie(name$)` | a cookie of the `Cookie` header, with `%XX` decoded (`+` stays `+`) |
| `RequestMethod` | `GET`, `POST`, ... in capitals |
| `RequestPath` | the path as it came, without the query: `/users/7` |
| `QueryString` | the query as it came, without `?` |
| `ClientAddress` | the address of the other computer: `127.0.0.1` |

All of it is text that anybody can write. Look at it before `VAL`: `&H` and 17 hex digits give an
Overflow error, which ends a program that does not catch it.

## The answer

The first answer of a request is sent; later ones are ignored. After it the connection is closed.

| | |
|---|---|
| `Reply text$, [contentType$]` | the default type is `text/plain; charset=utf-8` |
| `ReplyPage title$, body$, [css$]` | a whole page around `body$` (HTML): the title (text), UTF-8, a width that suits phones and plain letters; `css$` is added to that |
| `ReplyHtml html$` | `text/html; charset=utf-8` |
| `ReplyJson json$` | `application/json; charset=utf-8` |
| `ReplyFile file$` | the file, its type from `MimeType`; `404` when it is not there, `503` when it cannot be read now (another program has it locked) |
| `ReplyTemplate file$` | the page of a template file (`Template`) as `text/html`; `500` when the file is not there or cannot be read |
| `ReplyStatus status, [text$]` | the status, with its text (`404 Not Found`) or `text$` as the body. `204` and `304` never have a body |
| `Redirect url$, [status]` | `Location: url$` with `303` (the browser follows with `GET`), or `301`, `302`, `307`, `308` |
| `SetStatus status` | the status of the next answer (default 200) |
| `SetHeader name$, value$` | one more header line of the next answer; line ends in it are left out |
| `SetCookie name$, value$, [maxAge]` | `maxAge` in seconds; 0 until the browser closes, -1 removes the cookie. Cookies are `HttpOnly`, `SameSite=Lax`, for the whole site, and `Secure` when a proxy says with `X-Forwarded-Proto: https` that the browser used https |
| `Replied` | -1 once the request has an answer |

## Text helpers

| | |
|---|---|
| `HtmlText(text$)` | `& < > " '` as entities |
| `JsonText(text$)` | a JSON string with its quotes |
| `JsonField(name$, text$)` | `"name":"text"`: a field of text |
| `JsonPair(name$, value$)` | `"name":value`; `value$` is JSON already: a number, `true`, an object |
| `UrlEncode(text$)` | everything but letters, digits and `- _ . ~` as `%XX` |
| `UrlDecode(text$, [plusIsSpace])` | `%XX` as bytes; `+` as a space unless `plusIsSpace` is 0 |
| `MimeType(file$)` | the content type of a file by its extension |
| `StatusText(status)` | `"Not Found"` for 404 |

## Templates

| | |
|---|---|
| `TemplateSet name$, value$` | a value; setting a name again replaces it |
| `TemplateRow list$` | a new row at the end of `list$` |
| `TemplateField name$, value$` | a value of the row `TemplateRow` made last (ignored before any row) |
| `TemplateList list$, items$()` | a row for each item of the array, with the item as `.` |
| `TemplateClear` | forgets every value and list. webnest does it when each request and socket event starts |
| `Template(file$)` | the page of a template file, wrapped in the layout when there is one; `""` when the file is not there |
| `TemplateText(text$)` | the page of a template in a string (no layout) |
| `TemplateFolder folder$` | the folder of the files and partials; the current folder before |
| `TemplateLayout file$` | a template that wraps every page of `Template`: `{{{content}}}` in it is the page. `""` for none |
| `TemplateCache [keep]` | files are read once and kept parsed (the default); `TemplateCache 0` reads them for every page |

Tags (spaces inside `{{ }}` make no difference):

| | |
|---|---|
| `{{name}}` | the value with `& < > " '` as entities; `""` when there is none |
| `{{{name}}}` | the value as it is |
| `{{#if name}}` ... `{{else}}` ... `{{/if}}` | true when the value is not `""`, `0` or `false` (spaces and letter case aside), or when `name` is a list with rows |
| `{{#each list}}` ... `{{else}}` ... `{{/each}}` | the part once for each row of the list, in order; the `{{else}}` part when there are none. Inside, a name is looked for in the row, then in the values; `{{@index}}` is 1, 2, 3 ... and `{{.}}` the item of `TemplateList` |
| `{{> name}}` | the template file `name` (`name.html` when it has no extension) with the same values; up to 16 deep |
| `{{! text }}` | a comment: nothing |

A line with only a block tag (`#if`, `else`, `/if`, `#each`, `/each`, a comment) and spaces is
left out whole. A `{{` without its `}}` is text; an end tag that closes nothing is left out, and
a block left open ends at the end of the template. Lists cannot hold lists: in a nested
`{{#each}}` the row of the inner list is the one looked in.

## Markdown

| | |
|---|---|
| `MarkdownHtml(text$, [rawHtml])` | the HTML of Markdown text. HTML in the text is shown as text unless `rawHtml` is -1. Lists and quotes nest 100 levels deep; deeper ones are shown as text |

What is understood, as in CommonMark with GitHub's tables and strikethrough:

- `#` to `######` headings, and headings underlined with `===` or `---`;
- paragraphs; a line break where a line ends with two spaces or `\`;
- `*em*` or `_em_`, `**strong**` or `__strong__`, `~~strike~~` (`<s>`), with the rules of
  CommonMark for `*` and `_` inside words;
- `` `code` `` spans, fences of ```` ``` ```` or `~~~` (the first word after it gives
  `class="language-..."`), and code indented by 4 spaces;
- `[text](url "title")`, `![alt](src "title")`, `<https://...>` and `<name@host>`;
- lists with `-`, `*`, `+` or `1.` / `1)` (another first number gives `start`), nested by
  indenting, tight or loose (`<p>` in each item when a blank line is between items);
- `>` block quotes, also nested;
- tables of `|` cells with a row of `---` under the head (`:--`, `:-:`, `--:` align them);
- `***`, `---` or `___` rules;
- `\` before punctuation keeps it as it is; entities such as `&amp;` and `&#169;` are kept.

A link in the text of a link stays, and the outer one is text. A URL with more than 32 `(` in each
other is text too.

Links and images to `javascript:`, `vbscript:`, `file:` and `data:` (other than `data:image/png`,
`gif`, `jpeg` and `webp`) are not made: the text stays as it was written. Bytes that may not be
in a URL become `%XX` (Thai in a link works). Not understood: reference links (`[text][ref]`),
footnotes, task lists and bare URLs.

## Passwords, keys and tokens

| | |
|---|---|
| `HmacSha256(key$, message$)` | HMAC-SHA256 (RFC 2104) as 64 lower-case hex digits |
| `Pbkdf2Sha256(password$, salt$, rounds, bytes)` | PBKDF2-HMAC-SHA256 (RFC 8018) as hex |
| `PasswordHash(password$, [rounds])` | `pbkdf2-sha256$<rounds>$<salt>$<hash>`: a random 16-byte salt and a 32-byte hash, both as URL-safe Base64 without padding. 100000 rounds unless given |
| `PasswordCheck(password$, stored$)` | -1 when the password is the one of `stored$`; 0 also when `stored$` is not such a string (or has more than 10000000 rounds) |
| `SafeEqual(a$, b$)` | -1 when the bytes are the same; the time it takes does not depend on where they differ |
| `RandomBytes(count)` | bytes from the system's generator: `BCryptGenRandom` on Windows, `/dev/urandom` on Linux and macOS (when neither works, SHA-256 of the clock, which is weaker) |
| `RandomToken([bytes])` | `bytes` random bytes (32 unless given) as URL-safe Base64: 43 letters, digits, `-` and `_` |
| `Uuid` | a random UUID, version 4: `1b4e28ba-2fa1-4d2c-883f-0016d3cca427` |
| `JwtMake(claims$, secret$, [seconds])` | a JSON Web Token: header `{"alg":"HS256","typ":"JWT"}`, `claims$` (a JSON object; `""` is `{}`), HMAC-SHA256 signature. With `seconds`, `"iat"` (now) and `"exp"` (now + `seconds`) are added; below 0 the token has expired already, 0 (the default) adds neither |
| `JwtCheck(token$, secret$)` | -1 when the token was signed with `secret$`, its `alg` is `HS256`, its claims are an object, `exp` (when there) is after now and `nbf` (when there) not after now. `token$` here and in `JwtClaim` may be the whole `Authorization` header, `Bearer <token>`: `JwtCheck(RequestHeader("Authorization"), secret$)` |
| `JwtClaim(token$, name$)` | a claim as text (a string without its quotes, a number as written); it does not check the token. `name$` is a claim by its whole name (`https://a.b/role`), or else a path (`user.id`) |
| `WebSocketAccept(key$)` | the `Sec-WebSocket-Accept` of a `Sec-WebSocket-Key` |

The hash, json and datetime modules of the standard library come with these, so `Hash_Sha256`,
`Base64_Encode`, `Json_Parse`, `Date_Now` and the rest can be used too.

## Signed cookies, sessions and forms

| | |
|---|---|
| `WebSecret key$` | the key that signs cookies and session ids. Without it a random key is made at the first use, so signed cookies and sessions do not outlive the program |
| `SetSignedCookie name$, value$, [maxAge]` | a cookie `value.expiry.signature` (HMAC-SHA256 of the name and the rest); `maxAge` as in `SetCookie`, and the expiry is signed too |
| `SignedCookie(name$)` | the value; `""` when the cookie is missing, changed, signed with another key or past its `maxAge` |
| `SessionStart` | finds the session of the request (cookie `wn_session`) or starts a new one |
| `SessionGet(name$)` | a value of the session; `""` when there is none. It never starts a session |
| `SessionSet name$, value$` | keeps a value (starting a session when needed); `""` removes it |
| `SessionEnd` | removes the session and its cookie |
| `SessionRenew` | the same values under a new id: call it at login |
| `SessionMaxAge seconds` | a session not used for that long ends (default 86400) |
| `CsrfToken` | the random token of the session (starting one when needed) |
| `CsrfField` | `<input type="hidden" name="csrf" value="...">` |
| `CsrfCheck` | -1 when the form field `csrf`, or else the header `X-CSRF-Token`, is the token of the session |

Sessions live in the memory of the program: up to 10000 (the one unused longest goes first),
each until it is not used for `SessionMaxAge` seconds. A page with `CsrfField` starts a session for
every visitor without one, so 10000 requests to such a page push out the sessions of people who
are logged in: on the open internet, let the proxy limit how many requests one address may send.
The session cookie is `HttpOnly` and
`SameSite=Lax` and lasts until the browser closes.

## WebSockets

| | |
|---|---|
| `WebSocketRoute pattern$, [anyOrigin]` | requests to paths like `pattern$` (as in `Route`) that ask for a WebSocket open one (up to 32 patterns). Unless `anyOrigin` is -1, a request whose `Origin` names another host than its `Host` is answered `403` |
| `SocketOpened([pattern$])` | -1 when a socket (on a path like `pattern$`) just opened. The request that opened it is the current request: `RequestHeader`, `Cookie`, `QueryField`, `Param`, `SessionGet` work |
| `SocketMessage([pattern$])` | -1 when a socket sent a whole message |
| `SocketClosed([pattern$])` | -1 when a socket ended, from either side or cut off |
| `SocketId` | the id of the event's socket: 1, 2, 3 ... never used twice in a run |
| `SocketText` | the message: text (UTF-8) or bytes |
| `SocketBinary` | -1 when the message was binary |
| `SocketPath([id])` | the path of the event's socket, or of socket `id` (`""` when it is not open) |
| `SocketCloseCode` | how the socket of `SocketClosed` ended: the code of the close frame, 1005 without one, 1006 cut off, or the code webnest closed it with |
| `SocketSend id, text$` | a text message to socket `id`; nothing when it is not open. Bytes that are not UTF-8, such as half a Thai letter that `LEFT$` left, go as U+FFFD |
| `SocketSendBinary id, bytes$` | a binary message |
| `SocketBroadcast text$, [pattern$]` | a text message, as `SocketSend` sends it, to every open socket, or to those on paths like `pattern$` |
| `SocketClose id, [code], [reason$]` | sends a close frame (1000 unless given); `SocketClosed` comes when the other side answers, or after 2 seconds |
| `SocketCount([pattern$])` | how many sockets are open |
| `SocketMaxMessage bytes` | a larger message closes its socket with 1009 (default 1048576) |

The handshake needs `GET`, `Upgrade: websocket`, `Connection: Upgrade`,
`Sec-WebSocket-Version: 13` (else `426`) and a `Sec-WebSocket-Key` of 16 bytes (else `400`).
webnest closes a socket with 1002 when a frame is not masked, has reserved bits, is a control
frame over 125 bytes or in pieces, a continuation comes without a start, or a close frame has a
code that may not be sent; with 1007 when a text message or a close reason is not UTF-8; and with 1009 when a message is larger than `SocketMaxMessage`. Pings are
answered with pongs. No extensions (compression) and no subprotocols. During `SocketMessage` and
`SocketClosed` there is no request: `RequestMethod` is `""` and `RequestPath` the socket's path.
`WebClose` closes every socket with 1001.

A reason longer than 123 bytes is cut at a whole character. A socket that sent nothing for a second
is looked at 50 times a second, so its next message can come up to 0.02 s later. Closing a socket
whose other side has stopped reading can hold the program up for a second.

## How a request is handled

1. `WebOpen` or `WebPoll` takes new connections, reads what they sent, and gives -1 for the first
   connection whose request is whole.
2. The loop body runs. The first `Reply...` sends the answer and closes the connection.
3. The next `WebOpen` or `WebPoll` first finishes the request before: if nothing answered it, a
   `GET` gets a file of `WebFiles`, and anything else `404 Not Found`.

Requests that never become whole are answered by webnest itself, without a turn of the loop:
`400` (not HTTP, or a `Content-Length` that is not one number), `408` (too slow), `411` (a
`Transfer-Encoding` body), `413` (too large) and `431` (headers over 64 KB). A client that sends
`Expect: 100-continue` is told to go on when its headers are right.

When all 64 connections are taken, one that has sent nothing for a second is closed for the next.

`WebOpen` and `WebPoll` also give -1 for each event of a WebSocket, one event a turn. Requests and
events take turns when both are waiting, and so do the connections and the sockets, so that none
waits behind another.

## Modules

`'$IMPORT:'webnest'` brings everything. The parts that do not need a server can be imported
alone: `webnest_template` (templates), `webnest_markdown` (`MarkdownHtml`) and `webnest_crypto`
(passwords, keys, tokens). webnest needs QBNex 2.3.2 or later; the test `wsclient.bas` uses the
`ws` client module of QBNex 2.4.1 or later.
