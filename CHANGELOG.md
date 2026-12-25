# Changelog

All notable changes to webnest are written here. The format is based on
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and versions follow
[Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [1.0.0]

### Added

- Several requests on one connection: a client that sends `Connection: keep-alive` gets it kept for 5 seconds. `WebKeepAlive` changes the time or turns it off.
- `WebWait`: `WebPoll` that waits for a while. `WebShutdown`: an end that answers the requests that began.
- `RouteGroup`: routes under one path. `WebTimer`, `TimerDue`: turns of the loop without a request.
- `ReplyDownload`, `SetCache`, `NotModified`, `WebFilesCache`, `WebHeader`, `WebErrorPage`, `WebGzip`.
- Files are sent with an `ETag`, answered with `304` when nothing changed, and in parts (`Range`). Of a file above 4 MB only the part asked for is read.
- `WebSecure`, `WebCors`, `WebLimit`, `TooMany`, `WebProxy`, `WebMethods`, `WebHealth`, `WebMetrics`, `WebLog`.
- `WebMaxBody` takes a pattern, for a limit of some paths only.
- `SessionFile`: sessions that outlive the program.
- `FormField` reads `multipart/form-data` too.
- `NumberOf`: a number out of any text without an error. `JsonList`: a JSON array of texts.
- Templates: `{{else if}}`, `{{#unless}}`, comparisons, filters (`{{name | upper}}`), `{{@count}}`, `{{@first}}`, `{{@last}}`, `{{@odd}}`.
- Module `webnest_forms`: uploads, checks of forms, messages for the next page, pages of a list.
- Module `webnest_api`: JSON bodies, `Accept` and `Accept-Language`, Basic and Bearer logins.
- Module `webnest_live`: answers in pieces, server-sent events, rooms and values of WebSockets, `SocketKeepAlive`.
- Module `webnest_jobs`: jobs with the rules of clockwork, which the package now depends on.
- Module `webnest_text`: the text helpers without the server.
- Example `shelf`. The example `todo` keeps its list in a database (`tuplewood`).

### Changed

- `RandomBytes`, and with it `RandomToken`, `Uuid`, `PasswordHash` and sessions, raises error 57 when the system gives no random bytes. It used SHA-256 of the clock then, which can be guessed.
- Requests that wait are taken in the order their connections came.
- Less CPU time for each request, long bodies, forms, templates with many rows, Markdown and WebSocket messages; less memory for large uploads.
- A server that nobody asks sleeps longer: after 10 quiet seconds the next request can wait up to 0.01 s.

### Fixed

- `webnest_crypto` compiles with the next version of QBNex, whose JSON handles are `LONG`, and with 2.7.0.
- Linux and macOS: an answer that the client did not take at once held up the whole server, and lost its end when the client read nothing for a second.
- Markdown with thousands of `*` or `_` in one paragraph took time that grew with the square of their number.

### Upgrading

- Programs written for 0.2 compile as they are, unless they have a SUB, FUNCTION or variable with one of the new names of `webnest` above (such as `TooMany`, `SetCache` or `NumberOf`): rename it.
- Several requests can come on one connection. A client that asks for `keep-alive` and then waits for the server to close has to read `Content-Length`, or the program calls `WebKeepAlive 0`.
- `qbit` installs clockwork together with webnest.

## [0.2.1] - 2026-12-23

### Added

- `ReplyPage` and `JsonField`.

### Changed

- A `+` in a cookie stays a `+`.
- `204` and `304` never have a body. `ReplyFile` answers `503` for a file that cannot be read now.
- `JwtMake` with `seconds` below 0 makes a token that has expired.

### Fixed

- Bugs in requests, sessions, JSON Web Tokens, Markdown and WebSockets.

## [0.2.0] - 2026-12-14

### Added

- Templates, Markdown, sessions, password hashes, signed cookies, CSRF tokens, JSON Web Tokens and WebSockets.
- Modules `webnest_template`, `webnest_markdown` and `webnest_crypto`.
- Example `blog` and `chat`.

## [0.1.0] - 2026-12-14

First release: routes, forms, cookies, redirects, files of a folder and JSON helpers.
