'===============================================================================
' webnest_kit ('$IMPORT:'webnest_kit')
'===============================================================================
' The functions of webnest_text under names that no program uses: wnJsonText
' is JsonText, wnUrlEncode is UrlEncode, and so on. For packages: a program that
' imports a package gets the names of everything the package imports, so a
' package that imported webnest_text would take HtmlText or JsonText away from
' programs that have a function of that name. Programs import webnest_text.
'
' The ten functions down to wnStatusText stay as they are; the rest is the
' module's own and may change. Written in QBNex BASIC only; it imports nothing.
'===============================================================================

' text safe inside HTML: & < > " ' become entities.
FUNCTION wnHtmlText$ (text AS STRING)
    DIM r AS STRING, i AS LONG, e AS STRING, plain AS LONG
    IF INSTR(text, "&") = 0 AND INSTR(text, "<") = 0 AND INSTR(text, ">") = 0 AND INSTR(text, CHR$(34)) = 0 AND INSTR(text, "'") = 0 THEN wnHtmlText$ = text: EXIT FUNCTION
    plain = 1
    FOR i = 1 TO LEN(text)
        SELECT CASE ASC(text, i)
            CASE 38: e = "&amp;"
            CASE 60: e = "&lt;"
            CASE 62: e = "&gt;"
            CASE 34: e = "&quot;"
            CASE 39: e = "&#39;"
            CASE ELSE: e = ""
        END SELECT
        IF e <> "" THEN r = r + MID$(text, plain, i - plain) + e: plain = i + 1
    NEXT
    wnHtmlText$ = r + MID$(text, plain)
END FUNCTION

' text as a JSON string, with its quotes; quotes, backslashes and control
' characters inside get a \ : wnJsonText("a" + CHR$(10)) is "a\n".
FUNCTION wnJsonText$ (text AS STRING)
    DIM r AS STRING, i AS LONG, a AS LONG, plain AS LONG
    r = CHR$(34): plain = 1
    FOR i = 1 TO LEN(text)
        a = ASC(text, i)
        IF a < 32 OR a = 34 OR a = 92 THEN
            r = r + MID$(text, plain, i - plain): plain = i + 1
            SELECT CASE a
                CASE 34: r = r + "\" + CHR$(34)
                CASE 92: r = r + "\\"
                CASE 10: r = r + "\n"
                CASE 13: r = r + "\r"
                CASE 9: r = r + "\t"
                CASE ELSE: r = r + "\u00" + RIGHT$("0" + HEX$(a), 2)
            END SELECT
        END IF
    NEXT
    wnJsonText$ = r + MID$(text, plain) + CHR$(34)
END FUNCTION

' A JSON array of texts from a list: wnJsonList("U1, U2") is ["U1","U2"], and
' wnJsonList("") is []. Spaces around a text are left out.
FUNCTION wnJsonList$ (list AS STRING, OPTIONAL separator AS STRING = ",")
    DIM r AS STRING, p AS LONG, e AS LONG
    IF list = "" OR separator = "" THEN wnJsonList$ = "[]": EXIT FUNCTION
    p = 1
    DO
        e = INSTR(p, list, separator): IF e = 0 THEN e = LEN(list) + 1
        IF p > 1 THEN r = r + ","
        r = r + wnJsonText$(wnTrim$(MID$(list, p, e - p)))
        p = e + LEN(separator)
    LOOP UNTIL e > LEN(list)
    wnJsonList$ = "[" + r + "]"
END FUNCTION

' "name": "text" for a JSON object: "{" + wnJsonField("name", n$) + "}".
FUNCTION wnJsonField$ (name AS STRING, text AS STRING)
    wnJsonField$ = wnJsonText$(name) + ":" + wnJsonText$(text)
END FUNCTION

' "name": value for a JSON object; value is JSON already (a number, true, an
' object): "{" + wnJsonPair("age", "30") + "}". For text there is wnJsonField.
FUNCTION wnJsonPair$ (name AS STRING, value AS STRING)
    wnJsonPair$ = wnJsonText$(name) + ":" + value
END FUNCTION

' text for a URL part: spaces and signs as %XX (UTF-8 kept as bytes).
FUNCTION wnUrlEncode$ (text AS STRING)
    DIM r AS STRING, i AS LONG, plain AS LONG, a AS LONG, digits AS STRING
    plain = 1: digits = "0123456789ABCDEF"
    FOR i = 1 TO LEN(text)
        a = ASC(text, i)
        SELECT CASE a
            CASE 97 TO 122, 48 TO 57, 65 TO 90, 45, 46, 95, 126 ' a-z 0-9 A-Z - . _ ~
            CASE ELSE
                r = r + MID$(text, plain, i - plain) + "%" + CHR$(ASC(digits, a \ 16 + 1)) + CHR$(ASC(digits, (a AND 15) + 1))
                plain = i + 1
        END SELECT
    NEXT
    wnUrlEncode$ = r + MID$(text, plain)
END FUNCTION

' %XX back to bytes, and + to a space unless plusIsSpace is 0 (paths).
FUNCTION wnUrlDecode$ (text AS STRING, OPTIONAL plusIsSpace AS LONG = -1)
    DIM r AS STRING, i AS LONG, a AS LONG, plain AS LONG, h AS LONG, l AS LONG
    IF INSTR(text, "%") = 0 AND (plusIsSpace = 0 OR INSTR(text, "+") = 0) THEN wnUrlDecode$ = text: EXIT FUNCTION
    i = 1: plain = 1
    DO WHILE i <= LEN(text)
        a = ASC(text, i)
        IF a = 43 AND plusIsSpace THEN
            r = r + MID$(text, plain, i - plain) + " ": plain = i + 1
        ELSEIF a = 37 AND i + 2 <= LEN(text) THEN
            h = wnHexDigit&(ASC(text, i + 1)): l = wnHexDigit&(ASC(text, i + 2))
            IF h >= 0 AND l >= 0 THEN
                r = r + MID$(text, plain, i - plain) + CHR$(h * 16 + l)
                i = i + 2: plain = i + 1
            END IF
        END IF
        i = i + 1
    LOOP
    wnUrlDecode$ = r + MID$(text, plain)
END FUNCTION

' text as a number; whenBad when it is not a plain number (12, -3.5) or not
' from lowest to highest. It never stops the program, as VAL can.
'   age = wnNumberOf(FormField("age"), 0, 0, 150)
FUNCTION wnNumberOf# (text AS STRING, OPTIONAL whenBad AS DOUBLE = 0, OPTIONAL lowest AS DOUBLE = -1D+300, OPTIONAL highest AS DOUBLE = 1D+300)
    DIM v AS DOUBLE
    wnNumberOf# = whenBad
    IF NOT wnIsNumber(wnTrim$(text)) THEN EXIT FUNCTION
    v = VAL(wnTrim$(text))
    IF v >= lowest AND v <= highest THEN wnNumberOf# = v
END FUNCTION

' The content type of a file by its extension: page.html is text/html.
FUNCTION wnMimeType$ (file AS STRING)
    DIM e AS STRING, p AS LONG
    p = _INSTRREV(file, ".")
    IF p > 0 THEN e = LCASE$(MID$(file, p + 1))
    SELECT CASE e
        CASE "html", "htm": wnMimeType$ = "text/html; charset=utf-8"
        CASE "css": wnMimeType$ = "text/css; charset=utf-8"
        CASE "js", "mjs": wnMimeType$ = "text/javascript; charset=utf-8"
        CASE "json": wnMimeType$ = "application/json; charset=utf-8"
        CASE "txt", "md", "bas": wnMimeType$ = "text/plain; charset=utf-8"
        CASE "csv": wnMimeType$ = "text/csv; charset=utf-8"
        CASE "xml": wnMimeType$ = "application/xml"
        CASE "svg": wnMimeType$ = "image/svg+xml"
        CASE "png": wnMimeType$ = "image/png"
        CASE "jpg", "jpeg": wnMimeType$ = "image/jpeg"
        CASE "gif": wnMimeType$ = "image/gif"
        CASE "webp": wnMimeType$ = "image/webp"
        CASE "ico": wnMimeType$ = "image/x-icon"
        CASE "wasm": wnMimeType$ = "application/wasm"
        CASE "pdf": wnMimeType$ = "application/pdf"
        CASE "zip": wnMimeType$ = "application/zip"
        CASE "mp3": wnMimeType$ = "audio/mpeg"
        CASE "wav": wnMimeType$ = "audio/wav"
        CASE "mp4": wnMimeType$ = "video/mp4"
        CASE "webm": wnMimeType$ = "video/webm"
        CASE "ogv": wnMimeType$ = "video/ogg"
        CASE "ogg", "oga", "opus": wnMimeType$ = "audio/ogg"
        CASE "m4a": wnMimeType$ = "audio/mp4"
        CASE "aac": wnMimeType$ = "audio/aac"
        CASE "flac": wnMimeType$ = "audio/flac"
        CASE "avif": wnMimeType$ = "image/avif"
        CASE "bmp": wnMimeType$ = "image/bmp"
        CASE "ics": wnMimeType$ = "text/calendar; charset=utf-8"
        CASE "webmanifest": wnMimeType$ = "application/manifest+json"
        CASE "docx": wnMimeType$ = "application/vnd.openxmlformats-officedocument.wordprocessingml.document"
        CASE "xlsx": wnMimeType$ = "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet"
        CASE "pptx": wnMimeType$ = "application/vnd.openxmlformats-officedocument.presentationml.presentation"
        CASE "woff": wnMimeType$ = "font/woff"
        CASE "woff2": wnMimeType$ = "font/woff2"
        CASE "ttf": wnMimeType$ = "font/ttf"
        CASE ELSE: wnMimeType$ = "application/octet-stream"
    END SELECT
END FUNCTION

' The words of an HTTP status: wnStatusText(404) is "Not Found".
FUNCTION wnStatusText$ (status AS LONG)
    SELECT CASE status
        CASE 101: wnStatusText$ = "Switching Protocols"
        CASE 200: wnStatusText$ = "OK"
        CASE 201: wnStatusText$ = "Created"
        CASE 202: wnStatusText$ = "Accepted"
        CASE 204: wnStatusText$ = "No Content"
        CASE 206: wnStatusText$ = "Partial Content"
        CASE 301: wnStatusText$ = "Moved Permanently"
        CASE 302: wnStatusText$ = "Found"
        CASE 303: wnStatusText$ = "See Other"
        CASE 304: wnStatusText$ = "Not Modified"
        CASE 307: wnStatusText$ = "Temporary Redirect"
        CASE 308: wnStatusText$ = "Permanent Redirect"
        CASE 400: wnStatusText$ = "Bad Request"
        CASE 401: wnStatusText$ = "Unauthorized"
        CASE 403: wnStatusText$ = "Forbidden"
        CASE 404: wnStatusText$ = "Not Found"
        CASE 405: wnStatusText$ = "Method Not Allowed"
        CASE 406: wnStatusText$ = "Not Acceptable"
        CASE 408: wnStatusText$ = "Request Timeout"
        CASE 409: wnStatusText$ = "Conflict"
        CASE 410: wnStatusText$ = "Gone"
        CASE 411: wnStatusText$ = "Length Required"
        CASE 412: wnStatusText$ = "Precondition Failed"
        CASE 413: wnStatusText$ = "Content Too Large"
        CASE 415: wnStatusText$ = "Unsupported Media Type"
        CASE 416: wnStatusText$ = "Range Not Satisfiable"
        CASE 422: wnStatusText$ = "Unprocessable Content"
        CASE 426: wnStatusText$ = "Upgrade Required"
        CASE 428: wnStatusText$ = "Precondition Required"
        CASE 429: wnStatusText$ = "Too Many Requests"
        CASE 431: wnStatusText$ = "Request Header Fields Too Large"
        CASE 500: wnStatusText$ = "Internal Server Error"
        CASE 501: wnStatusText$ = "Not Implemented"
        CASE 502: wnStatusText$ = "Bad Gateway"
        CASE 503: wnStatusText$ = "Service Unavailable"
        CASE 504: wnStatusText$ = "Gateway Timeout"
        CASE ELSE: wnStatusText$ = "Status"
    END SELECT
END FUNCTION

'-------------------------------------------------------------------------------
' The module's own
'-------------------------------------------------------------------------------

' The value of a hex digit by its code; -1 when it is none.
FUNCTION wnHexDigit& (a AS LONG)
    SELECT CASE a
        CASE 48 TO 57: wnHexDigit& = a - 48
        CASE 65 TO 70: wnHexDigit& = a - 55
        CASE 97 TO 102: wnHexDigit& = a - 87
        CASE ELSE: wnHexDigit& = -1
    END SELECT
END FUNCTION

' s without spaces and tabs at both ends.
FUNCTION wnTrim$ (s AS STRING)
    DIM a AS LONG, b AS LONG
    a = 1: b = LEN(s)
    DO WHILE a <= b
        IF ASC(s, a) <> 32 AND ASC(s, a) <> 9 THEN EXIT DO
        a = a + 1
    LOOP
    DO WHILE b >= a
        IF ASC(s, b) <> 32 AND ASC(s, b) <> 9 THEN EXIT DO
        b = b - 1
    LOOP
    wnTrim$ = MID$(s, a, b - a + 1)
END FUNCTION

' s with U+FFFD for every part that is not UTF-8 (as browsers do it).
FUNCTION wnUtf8$ (s AS STRING)
    DIM r AS STRING, i AS LONG, k AS LONG, n AS LONG, c AS LONG, lo AS LONG, hi AS LONG
    IF wnUtf8Ok(s) THEN wnUtf8$ = s: EXIT FUNCTION
    i = 1
    DO WHILE i <= LEN(s)
        ' n bytes more, the first of them from lo to hi
        c = ASC(s, i): lo = 128: hi = 191
        SELECT CASE c
            CASE 0 TO 127: n = 0
            CASE 194 TO 223: n = 1
            CASE 224: n = 2: lo = 160
            CASE 237: n = 2: hi = 159
            CASE 225 TO 239: n = 2
            CASE 240: n = 3: lo = 144
            CASE 241 TO 243: n = 3
            CASE 244: n = 3: hi = 143
            CASE ELSE: n = -1
        END SELECT
        k = 1
        DO WHILE k <= n AND i + k <= LEN(s)
            c = ASC(s, i + k)
            IF c < lo OR c > hi THEN EXIT DO
            lo = 128: hi = 191: k = k + 1
        LOOP
        IF n >= 0 AND k > n THEN r = r + MID$(s, i, k) ELSE r = r + CHR$(239) + CHR$(191) + CHR$(189)
        i = i + k
    LOOP
    wnUtf8$ = r
END FUNCTION

' -1 when s is valid UTF-8.
FUNCTION wnUtf8Ok% (s AS STRING)
    DIM i AS LONG, c AS LONG, n AS LONG, k AS LONG, cp AS LONG, c2 AS LONG
    wnUtf8Ok% = 0
    i = 1
    DO WHILE i <= LEN(s)
        c = ASC(s, i)
        IF c < 128 THEN
            i = i + 1
        ELSE
            IF c >= 194 AND c <= 223 THEN
                n = 1: cp = c AND 31
            ELSEIF c >= 224 AND c <= 239 THEN
                n = 2: cp = c AND 15
            ELSEIF c >= 240 AND c <= 244 THEN
                n = 3: cp = c AND 7
            ELSE
                EXIT FUNCTION
            END IF
            IF i + n > LEN(s) THEN EXIT FUNCTION
            FOR k = 1 TO n
                c2 = ASC(s, i + k)
                IF (c2 AND 192) <> 128 THEN EXIT FUNCTION
                cp = cp * 64 + (c2 AND 63)
            NEXT
            IF n = 2 AND (cp < 2048 OR (cp >= 55296 AND cp <= 57343)) THEN EXIT FUNCTION
            IF n = 3 AND (cp < 65536 OR cp > 1114111) THEN EXIT FUNCTION
            i = i + n + 1
        END IF
    LOOP
    wnUtf8Ok% = -1
END FUNCTION

' -1 when s is a plain number: 12, -3.5, .5. VAL also takes 1e9 and &H10, and
' stops the program at some of them.
FUNCTION wnIsNumber% (s AS STRING)
    DIM i AS LONG, a AS LONG, digits AS LONG, dots AS LONG
    wnIsNumber% = 0
    IF LEN(s) > 40 THEN EXIT FUNCTION
    FOR i = 1 TO LEN(s)
        a = ASC(s, i)
        IF a >= 48 AND a <= 57 THEN
            digits = digits + 1
        ELSEIF a = 46 THEN
            dots = dots + 1
        ELSEIF NOT ((a = 45 OR a = 43) AND i = 1) THEN
            EXIT FUNCTION
        END IF
    NEXT
    wnIsNumber% = (digits > 0 AND dots <= 1)
END FUNCTION

' How many characters s has (UTF-8).
FUNCTION wnLetters& (s AS STRING)
    DIM i AS LONG, n AS LONG
    FOR i = 1 TO LEN(s)
        IF (ASC(s, i) AND 192) <> 128 THEN n = n + 1
    NEXT
    wnLetters& = n
END FUNCTION
