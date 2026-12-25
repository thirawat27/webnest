# Reference

Every statement and function of webnest. `[...]` may be left out. Names that start with `wn`
are the module's own and may change.

A function whose arguments may all be left out needs its `()` before `=`: write
`IF UploadCount() = 0 THEN`, not `IF UploadCount = 0 THEN`. The compiler of QBNex 2.7.0 refuses the
second one. This is so for `UploadCount`, `RequestJsonCount`, `StreamCount`, `SocketCount`,
`SocketPath`, `CheckError` and `PagerLinks`.

- [The server](#the-server)
- [Routes](#routes)
- [The request](#the-request)
- [Files and forms](#files-and-forms)
- [Checking what was sent](#checking-what-was-sent)
- [The answer](#the-answer)
- [Caching, parts of files and gzip](#caching-parts-of-files-and-gzip)
- [Messages and pages of a list](#messages-and-pages-of-a-list)
- [Answers in pieces, and events](#answers-in-pieces-and-events)
- [Before the loop: other sites, limits, logs](#before-the-loop-other-sites-limits-logs)
- [Timers and jobs](#timers-and-jobs)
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
| `WebWait(seconds)` | `WebPoll` that waits: it takes the next request when one is there now or comes within `seconds` (-1), else 0. Use it in place of `WebPoll`, not before it, in a loop with other work: `IF WebWait(0.2) THEN` the routes `ELSE` the other work, without a `_DELAY` |
| `WebShutdown [seconds]` | an orderly end: no new connections, the requests that began are still answered, streams and sockets are closed; `WebOpen` gives 0 when that is done, or after `seconds` (10) |
| `WebStop` | `WebOpen` gives 0 after the request being answered; the server is closed then |
| `WebClose` | closes the server and every connection at once |
| `WebFiles urlPath$, folder$` | serves the files of `folder$` at `urlPath$` to `GET` and `HEAD` requests no route answered |
| `WebQuiet [on]` | no line on the screen for each request; `WebQuiet 0` turns the lines on again |
| `WebMaxBody bytes, [pattern$]` | a request with a larger body is answered `413` (default 8388608). With `pattern$` (as in `Route`) for those paths only, up to 16 of them |
| `WebTimeout seconds` | a connection that has not sent a whole request by then is answered `408` (default 10) |
| `WebKeepAlive seconds` | how long a connection is kept for the next request of a client that asks for it with `Connection: keep-alive` (default 5); 0 closes it after each answer. See [How a request is handled](#how-a-request-is-handled) |
| `WebPort` | the port, 0 before `Web` |
| `WebServed` | how many requests were answered since `Web` |

`IF Route(...)` may stand after the lines of another module that uses webnest, such as a bot: a
request nobody has answered is still there for it.

## Routes

| | |
|---|---|
| `Route(method$, pattern$)` | -1 when the request is `method$` to a path like `pattern$` and it has no answer yet |
| `RouteGroup(prefix$)` | -1 when the path starts with `prefix$` (`/api/:version`); the routes after it are for the rest of the path. `RouteGroup("")` ends the group, and so does the end of the turn |

```basic
IF RouteGroup("/admin") THEN
    IF SessionGet("user") = "" THEN Redirect "/login"   ' the routes below do not match now
    IF Route("GET", "/users") THEN ...                  ' /admin/users
END IF
ended = RouteGroup("")
```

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
| `FormField(name$, [whenMissing$])` | a field of a body sent as `application/x-www-form-urlencoded` or `multipart/form-data` |
| `RequestBody` | the body as it came |
| `RequestHeader(name$)` | a header, in any letter case; `""` when missing |
| `Cookie(name$)` | a cookie of the `Cookie` header, with `%XX` decoded (`+` stays `+`) |
| `RequestMethod` | `GET`, `POST`, ... in capitals |
| `RequestPath` | the path as it came, without the query: `/users/7` |
| `QueryString` | the query as it came, without `?` |
| `ClientAddress` | the address of the other computer: `127.0.0.1`; behind a proxy see `WebProxy` |

With `'$IMPORT:'webnest_api'`, which brings `webnest`, also:

| | |
|---|---|
| `RequestJson(path$, [whenMissing$])` | a value of a JSON body: `"name"`, `"user.name"`, `"items[0].price"`. Texts come without quotes; `null` and what is not there is `whenMissing$` |
| `RequestJsonOk` | -1 when the body is JSON |
| `RequestJsonCount([path$])` | how many items the array, or fields the object, has |
| `RequestAccepts(offers$)` | which of the types `"text/html, application/json"` the client likes best (`Accept`); the first one when it does not say, `""` when it takes none. Adds `Vary` |
| `RequestLanguage(offers$)` | the same for `"en, th"` and `Accept-Language`; the first one when none fits |
| `BasicUser`, `BasicPassword` | the name and password of HTTP Basic authentication |
| `BasicLogin(user$, password$)` | -1 when they are these; it takes the same time whatever differs |
| `AskLogin [realm$]` | answers `401`, and the browser asks for a name and password |
| `BearerToken` | the token of `Authorization: Bearer ...` |
| `AskToken [realm$]` | answers `401` for a missing or wrong token |

All of it is text that anybody can write. Look at it before `VAL`: `&H` and 17 hex digits give an
Overflow error, which ends a program that does not catch it. `NumberOf` never does:
`NumberOf(QueryField("page"), 1, 1, 999)` is 1 for anything that is not a number from 1 to 999.

Basic authentication and tokens can be read on the way: use them behind a proxy with HTTPS.

## Files and forms

These, the checks and the messages below come with `'$IMPORT:'webnest_forms'`, which brings
`webnest`. `FormField` is in webnest itself.

| | |
|---|---|
| `UploadCount([field$])` | how many files came (in the field `field$`) |
| `UploadName(field$, [n])` | the name of file `n` (1), made safe: no folders, no signs Windows refuses, at most 200 bytes. A `field$` of `""` counts the files of all fields |
| `UploadType(field$, [n])` | the type the client says it has. Do not trust it |
| `UploadSize(field$, [n])` | its bytes; -1 when there is no such file |
| `UploadData(field$, [n])` | the file itself |
| `UploadSave(field$, file$, [n])` | writes it; -1 when that worked. A `file$` that ends with `/` is a folder: the file gets its `UploadName` there and replaces one of that name |
| `FormCount(name$)`, `FormItem(name$, n)` | the values of a field that came more than once (check boxes) |
| `QueryCount(name$)`, `QueryItem(name$, n)` | the same for the query string |

The form needs `method="post" enctype="multipart/form-data"`. A file input left empty is no file. A
request holds up to 1000 parts, and as many bytes as `WebMaxBody` lets in; it is in memory while it
is answered. Keep files from strangers outside the folder of `WebFiles`: an `.html` file there would
be a page of your site.

## Checking what was sent

In the module `webnest_forms`.

| | |
|---|---|
| `CheckForm name$, rules$, [message$]` | checks a form field; `message$` replaces the text of the failure |
| `CheckValue name$, value$, rules$, [message$]` | checks any other text under a name |
| `CheckOk` | -1 while nothing has failed in this request |
| `CheckError([name$])` | what is wrong with `name$`, or the first thing that is wrong; `""` when nothing is |
| `CheckErrorsJson` | `{"email":"must be an e-mail address"}` |
| `TemplateErrors` | for templates: `{{value_email}}` (what was typed), `{{error_email}}`, and the list `errors` with `name` and `text` |
| `CheckLanguage language$` | `"th"` for messages in Thai, `"en"` for English |

Rules are separated by `|`; the first that fails gives the message. A field left empty passes every
rule but `required`.

| | |
|---|---|
| `required` | something other than spaces |
| `min:3`, `max:40` | characters (a Thai mark counts as one) |
| `number`, `integer`, `atleast:18`, `atmost:99.5` | plain decimal numbers |
| `email`, `url`, `date` | `a@b.co`; `http://` or `https://`; a real day as `YYYY-MM-DD` (a year of the common era) |
| `in:red,green` | one of these |
| `same:password` | equal to that form field |

## The answer

The first answer of a request is sent; later ones are ignored.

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
| `ReplyDownload file$, [name$]` | the file, to be saved under `name$` (its own name unless given; Thai works) |
| `WebHeader name$, value$` | a header line of every answer from now on; `""` removes it. `SetHeader` with the same name wins |
| `WebSecure [policy$]` | headers for every answer: `X-Content-Type-Options: nosniff`, `X-Frame-Options: DENY`, `Referrer-Policy`, `Cross-Origin-Opener-Policy`, `Strict-Transport-Security` when a proxy says the browser used https, and `Content-Security-Policy: policy$` when given |
| `WebErrorPage status, file$` | the page for answers with `status` that have no text of their own (0: for 400 and up). It is a template with `{{status}}` and `{{message}}` |
| `SetCookie name$, value$, [maxAge]` | `maxAge` in seconds; 0 until the browser closes, -1 removes the cookie. Cookies are `HttpOnly`, `SameSite=Lax`, for the whole site, and `Secure` when a proxy says with `X-Forwarded-Proto: https` that the browser used https |
| `Replied` | -1 once the request has an answer |

## Caching, parts of files and gzip

| | |
|---|---|
| `SetCache seconds, [shared]` | the next answer may be kept that long by the browser, and by proxies when `shared` is -1; 0 is `no-store` |
| `NotModified(tag$, [changed])` | gives the answer the version `tag$` (any text) and the time `changed` (as `Date_Now`), and answers `304` when the browser has that one already: `IF NOT NotModified(v$) THEN ReplyHtml ...` |
| `WebFilesCache seconds` | browsers may keep the files of `WebFiles` that long without asking |
| `WebGzip [minBytes]` | text answers of `minBytes` (1024) or more go as gzip to clients that take it |

`ReplyFile`, `ReplyDownload` and `WebFiles` send an `ETag` made from the content, answer
`If-None-Match` with `304`, and take one `Range` (`206`, or `416` when it lies outside the file), so
videos can be wound and downloads continued. Several ranges at once get the whole file. A file has
no `Last-Modified`, because QBNex cannot ask for the time of a file.

Of a file above 4 MB only the part that is asked for is read. It has no `ETag`, which would take
reading all of it for each request, so `If-Range` gets the whole file, and `WebGzip` leaves it as it
is. When a player asks for a sound or a film from some place to its end (`bytes=0-`), it gets 4 MB
and asks for the next; `ReplyDownload` and other types give all that was asked for. A whole file is
in memory while it is sent, and on Linux and macOS QBNex holds at most 64 MB for a client that reads
slowly: a larger one loses its connection. On macOS an answer of more than 2 MB is over when the client
closes the connection, as clients do that go by `Content-Length`; one that waits for the server to close
it waits 30 seconds and one more for each 32 KB.

Do not use `WebGzip` for pages that hold a secret next to text a visitor chooses: the size of the
answer can give the secret away (BREACH).

## Messages and pages of a list

In the module `webnest_forms`.

| | |
|---|---|
| `FlashAdd text$, [kind$]` | a message for the next page this visitor sees, also after a `Redirect`; `kind$` is `"info"` unless given. It is kept in the session |
| `FlashNext`, `FlashText`, `FlashKind` | `DO WHILE FlashNext` goes through the messages; each is shown once |
| `TemplateFlash [list$]` | the messages as a list for templates (`flash`) with `text` and `kind` |
| `Pager total, [perPage], [name$]` | works out the page of a list of `total` things, 20 on a page, from the query field `page` |
| `PagerPage`, `PagerPages` | this page, and how many there are; a page that is not there is the nearest one |
| `PagerFirst`, `PagerLast` | the numbers of its first and last thing, from 1 |
| `PagerLinks([before$], [after$])` | `<nav class='pager'>` with links to the other pages; the rest of the query stays. `""` when there is one page. `before$` and `after$` are HTML (`&laquo;` and `&raquo;`) |

## Answers in pieces, and events

With `'$IMPORT:'webnest_live'`, which brings `webnest`:

| | |
|---|---|
| `ReplyStream [contentType$]` | begins an answer that goes on after this turn |
| `ReplyEvents` | the same for server-sent events: `new EventSource("/events")` in the page |
| `StreamId` | the id of the stream begun last |
| `StreamSend id, text$` | a piece; nothing when the stream is gone |
| `StreamEnd id` | the end of the answer |
| `StreamIsOpen(id)`, `StreamCount([pattern$])` | whether it is open; how many are |
| `EventSend id, text$, [event$], [eventId$]` | an event to one listener; `text$` may have several lines |
| `EventBroadcast text$, [event$], [pattern$], [eventId$]` | an event to every listener (on paths like `pattern$`) |

Up to 256 streams are open at a time, besides the 64 connections. A comment goes to event listeners
that heard nothing for 15 seconds, so that proxies keep the connection. After a break the browser
connects again by itself and sends the header `Last-Event-ID`.

## Before the loop: other sites, limits, logs

What these answer, webnest answers by itself: the loop gets no turn for it.

| | |
|---|---|
| `WebCors from$, [login], [verbs$], [headers$], [maxAge]` | scripts of other sites may read the answers: `"*"` for any site, or a list, `"https://a.com, https://b.com"`. `login` -1 lets them send cookies (never with `"*"`). `""` turns it off |
| `WebLimit count, seconds, [pattern$]` | more than `count` requests from one address within `seconds` get `429` with `Retry-After`. Up to 8 limits; a `count` of 0 removes one |
| `TooMany(key$, count, seconds)` | a limit of your own: -1 when `key$` was asked for more than `count` times within `seconds`: `IF TooMany("login " + user$, 5, 300) THEN ReplyStatus 429` |
| `WebProxy [on]` | the program is behind a proxy: `ClientAddress` is the last address of `X-Forwarded-For`. Only when every request comes through the proxy: anybody else can write what they like there |
| `WebHealth [path$]` | `/health` answers `{"status":"ok","uptime":12}` |
| `WebMetrics [path$]` | `/metrics` for Prometheus: requests by status, bytes, open connections. Everybody can read it: let the proxy keep it from the internet |
| `WebMethods [on]` | a path that has a route for another method gets `405` with `Allow`, and `OPTIONS` is answered |
| `WebLog file$, [longer]` | a line for each request in the Common Log Format, written when no request waits, and after a second at the latest; `longer` -1 adds `Referer` and `User-Agent` (Combined). `""` ends it |

## Timers and jobs

| | |
|---|---|
| `WebTimer name$, seconds, [times]` | gives the loop a turn every `seconds`, without a request; `times` 0 is for ever. `seconds` 0 removes it |
| `TimerDue(name$)` | -1 when this turn is for that timer |

With `'$IMPORT:'webnest_jobs'` in place of `webnest`, jobs have the rules of
[clockwork](https://github.com/thirawat27/clockwork):

| | |
|---|---|
| `WebJob name$, rule$` | `"every 10m"`, `"daily 02:00"`, `"mon-fri 08:30"`, `"cron 0 8 1 * *"`, `"once 2026-12-31 23:59"`, `"in 5m"` |
| `WebJobDue(name$)` | -1 when this turn is for that job |

`JobPause`, `JobRunNow`, `NextRun` and the rest of clockwork work with them; `ClockWait` and
`ClockPoll` are not for this loop. A job holds up the requests while it runs.

## Text helpers

| | |
|---|---|
| `HtmlText(text$)` | `& < > " '` as entities |
| `JsonText(text$)` | a JSON string with its quotes; control characters as `\n` or `\u001F` |
| `JsonList(list$, [separator$])` | a JSON array of texts: `JsonList("U1, U2")` is `["U1","U2"]` |
| `JsonField(name$, text$)` | `"name":"text"`: a field of text |
| `JsonPair(name$, value$)` | `"name":value`; `value$` is JSON already: a number, `true`, an object |
| `UrlEncode(text$)` | everything but letters, digits and `- _ . ~` as `%XX` |
| `UrlDecode(text$, [plusIsSpace])` | `%XX` as bytes; `+` as a space unless `plusIsSpace` is 0 |
| `NumberOf(text$, [whenBad], [lowest], [highest])` | the number in a text such as `-12.5`; `whenBad` (0) for anything else, and outside `lowest` to `highest` |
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
| `{{else if name}}` | another condition of the same `{{#if}}` |
| `{{#unless name}}` ... `{{else}}` ... `{{/unless}}` | when `{{#if name}}` would not |
| `{{#if a == "b"}}` | also `!=`, `<`, `>`, `<=`, `>=`, and `not name`. Each side is a name, a number or a text in `"`. Two numbers are compared as numbers |
| `{{#each list}}` ... `{{else}}` ... `{{/each}}` | the part once for each row of the list, in order; the `{{else}}` part when there are none. Inside, a name is looked for in the row, then in the values; `{{@index}}` is 1, 2, 3 ... and `{{.}}` the item of `TemplateList`. `{{@count}}` is the number of rows; `@first`, `@last` and `@odd` are for `{{#if}}` |
| `{{name \| upper}}` | the value through a filter, or several, one after the other: see below |
| `{{> name}}` | the template file `name` (`name.html` when it has no extension) with the same values; up to 16 deep |
| `{{! text }}` | a comment: nothing |

Filters: `upper`, `lower`, `trim`, `default:"none"` (when it is empty), `length` (characters),
`truncate:20` (whole characters, with their Thai marks, then `…`), `number:2` (`1,234.50`), `url` (as `UrlEncode`), `json`
(as `JsonText`, with `<`, `>`, `&` and `'` as `\u003c` ..., so `{{{name | json}}}` is safe inside `<script>`), `lines` (`<br>` at line ends). A filter
that is not known changes nothing.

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
| `RandomBytes(count)` | bytes from the system's generator: `BCryptGenRandom` on Windows, `/dev/urandom` on Linux and macOS (when the system gives none the program gets error 57, never weaker bytes) |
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

`SessionFile file$` keeps the sessions in a file, so that they outlive the program. Call it before
the loop, after `WebSecret` with a key that stays the same. A change is written within a second (the
time of the last use within a minute), and at the end. The file holds what `SessionSet` was given:
keep it where nobody else reads it. A file that is not one of webnest is left alone.

Sessions live in the memory of the program (and in the file, when there is one): up to 10000 (the one unused longest goes first),
each until it is not used for `SessionMaxAge` seconds. A page with `CsrfField` starts a session for
every visitor without one, so 10000 requests to such a page push out the sessions of people who
are logged in: on the open internet, let `WebLimit` or the proxy limit how many requests one address may send.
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

Rooms and values come with `'$IMPORT:'webnest_live'`, which brings `webnest`:

| | |
|---|---|
| `SocketJoin id, room$`, `SocketLeave id, [room$]` | puts a socket in a room, or takes it out (of all without `room$`). A room is there while somebody is in it |
| `SocketToRoom room$, text$, [except]` | a message to everybody in the room, but not to socket `except` |
| `SocketInRoom(id, room$)`, `SocketRoomCount(room$)` | -1 when it is in the room; how many are |
| `SocketSet id, name$, value$`, `SocketGet(id, name$)` | values kept with a socket. Set them in `SocketOpened`, where `SessionGet` works, to know in `SocketMessage` who it is |
| `SocketKeepAlive seconds` | a ping to a socket that was silent that long; one that stays silent as long again is closed with 1006. 0 (the default) for none |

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
   connection whose request is whole. Requests that wait are taken in the order their connections
   came. What `WebCors`, `WebLimit`, `WebHealth`, `WebMetrics` and `OPTIONS` answer never gets here.
2. The loop body runs. The first `Reply...` sends the answer. Then the connection is closed, or kept
   for the next request (see below).
3. The next `WebOpen` or `WebPoll` first finishes the request before: if nothing answered it, a
   `GET` gets a file of `WebFiles`, and anything else `404 Not Found`.

Requests that never become whole are answered by webnest itself, without a turn of the loop:
`400` (not HTTP, or a `Content-Length` that is not one number), `408` (too slow), `411` (a
`Transfer-Encoding` body), `413` (too large) and `431` (headers over 64 KB). A client that sends
`Expect: 100-continue` is told to go on when its headers are right.

A connection is kept when the request has the header `Connection: keep-alive`, as browsers and proxies
send it, no more than 48 connections are open, and the answer is not above 2 MB (32 KB on Linux) nor a
stream. All others get `Connection: close`. Requests sent one after the other without waiting are
answered in their order.

When all 64 connections are taken, one that has sent nothing for a second, or for a quarter of a second
after its last answer, is closed for the next. One that began a request keeps its place until
`WebTimeout`, so 64 clients that send half a request keep others waiting that long: a proxy in front
takes that away.

`WebOpen` and `WebPoll` also give -1 for each event of a WebSocket, one event a turn. Requests and
events take turns when both are waiting, and so do the sockets, so that none waits behind another.
A timer that is due comes before both, but never twice in a row.

## Modules

`'$IMPORT:'webnest'` brings the server, templates, Markdown, logins and the text helpers. What not
every server needs is in modules of its own, so that the others compile faster. Each brings
`webnest`, and they can be used together:

| | |
|---|---|
| `webnest_forms` | `Upload...`, `FormCount`, `FormItem`, `QueryCount`, `QueryItem`, `Check...`, `TemplateErrors`, `Flash...`, `TemplateFlash`, `Pager...` |
| `webnest_api` | `RequestJson`, `RequestJsonOk`, `RequestJsonCount`, `RequestAccepts`, `RequestLanguage`, `BasicUser`, `BasicPassword`, `BasicLogin`, `AskLogin`, `BearerToken`, `AskToken` |
| `webnest_live` | `ReplyStream`, `ReplyEvents`, `Stream...`, `Event...`, `SocketJoin`, `SocketLeave`, `SocketInRoom`, `SocketToRoom`, `SocketRoomCount`, `SocketSet`, `SocketGet`, `SocketKeepAlive` |
| `webnest_jobs` | `WebJob`, `WebJobDue`; it brings clockwork too |

The parts that do not need a server can be imported alone, in a program or in another package:

| | |
|---|---|
| `webnest_text` | `HtmlText`, `JsonText`, `JsonList`, `JsonField`, `JsonPair`, `UrlEncode`, `UrlDecode`, `NumberOf`, `MimeType`, `StatusText` |
| `webnest_kit` | the same ten as `wnHtmlText`, `wnJsonText` ... `wnStatusText`, for packages: a package that imports it takes no name away from the programs that use the package |
| `webnest_crypto` | `HmacSha256`, `Pbkdf2Sha256`, `SafeEqual`, `PasswordHash`, `PasswordCheck`, `RandomBytes`, `RandomToken`, `Uuid`, `JwtMake`, `JwtCheck`, `JwtClaim` |
| `webnest_template` | everything that starts with `Template`; it brings `webnest_text` |
| `webnest_markdown` | `MarkdownHtml` |

webnest needs QBNex 2.7.0 or later.
