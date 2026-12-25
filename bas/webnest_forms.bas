'===============================================================================
' webnest_forms ('$IMPORT:'webnest_forms', which brings webnest)
'===============================================================================
' What forms need besides FormField: files, checks, messages for the next page,
' and pages of long lists:
'
'   '$IMPORT:'webnest_forms'
'   IF Route("POST", "/join") THEN
'       CheckForm "email", "required|email"
'       IF CheckOk THEN
'           IF UploadCount("photo") THEN ok = UploadSave("photo", "photos/")
'           FlashAdd "Welcome": Redirect "/"
'       ELSE
'           TemplateErrors: ReplyTemplate "join.html"
'       END IF
'   END IF
'
' Names that start with wn are the module's own and may change.
'===============================================================================

'$IMPORT:'webnest'

' the turn of the loop these belong to; the messages of FlashNext, the pages of
' Pager
DIM SHARED wngFmTurn AS LONG
DIM SHARED wngFlText AS STRING, wngFlKind AS STRING
DIM SHARED wngPgNow AS LONG, wngPgCount AS LONG, wngPgSize AS LONG, wngPgTotal AS LONG, wngPgName AS STRING

' the checks of a form: name, value, error; -1 for messages in Thai
DIM SHARED wngChN AS LONG, wngChThai AS LONG
REDIM SHARED wngChName(1 TO 16) AS STRING, wngChValue(1 TO 16) AS STRING, wngChError(1 TO 16) AS STRING

'-------------------------------------------------------------------------------
' Files that are sent to the server (uploads)
'-------------------------------------------------------------------------------

' How many files the form sent (<form method="post"
' enctype="multipart/form-data"> with <input type="file" name="photo">), or
' how many in field. Fields without a file chosen do not count. The size of
' all of it is limited by WebMaxBody.
'   IF UploadCount("photo") THEN ok = UploadSave("photo", "photos/")
FUNCTION UploadCount& (OPTIONAL field AS STRING = "")
    DIM i AS LONG, n AS LONG
    IF NOT wnIsMultipart THEN UploadCount& = 0: EXIT FUNCTION
    FOR i = 1 TO wngPtN
        IF wngPtIsFile(i) AND (field = "" OR wngPtField(i) = field) THEN n = n + 1
    NEXT
    UploadCount& = n
END FUNCTION

' The name the file had, made safe for a file of this computer: no folders,
' no signs that Windows refuses. number is for a field with several files;
' field "" counts through the files of all fields. "" when there is none.
FUNCTION UploadName$ (field AS STRING, OPTIONAL number AS LONG = 1)
    DIM i AS LONG
    i = wnPart&(field, -1, number)
    IF i THEN UploadName$ = wnSafeName$(wngPtName(i)) ELSE UploadName$ = ""
END FUNCTION

' The type the browser says the file has: image/png. Anybody can write
' anything there.
FUNCTION UploadType$ (field AS STRING, OPTIONAL number AS LONG = 1)
    DIM i AS LONG
    i = wnPart&(field, -1, number)
    IF i THEN UploadType$ = wngPtType(i) ELSE UploadType$ = ""
END FUNCTION

' The size of the file in bytes; -1 when there is none.
FUNCTION UploadSize& (field AS STRING, OPTIONAL number AS LONG = 1)
    DIM i AS LONG
    i = wnPart&(field, -1, number)
    IF i THEN UploadSize& = wngPtLen(i) ELSE UploadSize& = -1
END FUNCTION

' The bytes of the file.
FUNCTION UploadData$ (field AS STRING, OPTIONAL number AS LONG = 1)
    DIM i AS LONG
    i = wnPart&(field, -1, number)
    IF i THEN UploadData$ = MID$(wngBody, wngPtAt(i), wngPtLen(i)) ELSE UploadData$ = ""
END FUNCTION

' Writes the file to file, over what was there; when file ends with / it is a
' folder and the file gets the name of UploadName. -1 when it is written.
FUNCTION UploadSave% (field AS STRING, file AS STRING, OPTIONAL number AS LONG = 1)
    DIM i AS LONG, path AS STRING
    UploadSave% = 0
    i = wnPart&(field, -1, number)
    IF i = 0 OR file = "" THEN EXIT FUNCTION
    path = file
    IF RIGHT$(path, 1) = "/" OR RIGHT$(path, 1) = "\" THEN path = path + wnSafeName$(wngPtName(i))
    UploadSave% = wnWriteFile(path, MID$(wngBody, wngPtAt(i), wngPtLen(i)))
END FUNCTION

'-------------------------------------------------------------------------------
' Fields that are sent several times
'-------------------------------------------------------------------------------

' How many fields called name the form has: checkboxes and lists with
' "multiple" send one for each choice. FormItem(name, 1) is the first.
FUNCTION FormCount& (name AS STRING)
    DIM i AS LONG, n AS LONG
    IF wnIsMultipart THEN
        FOR i = 1 TO wngPtN
            IF NOT wngPtIsFile(i) AND wngPtField(i) = name THEN n = n + 1
        NEXT
        FormCount& = n
    ELSE
        FormCount& = wnFieldCount&(wngBody, name)
    END IF
END FUNCTION

' The number-th field called name of the form; "" when there is none.
FUNCTION FormItem$ (name AS STRING, number AS LONG)
    DIM i AS LONG
    IF wnIsMultipart THEN
        i = wnPart&(name, 0, number)
        IF i THEN FormItem$ = MID$(wngBody, wngPtAt(i), wngPtLen(i)) ELSE FormItem$ = ""
    ELSE
        FormItem$ = wnFieldItem$(wngBody, name, number)
    END IF
END FUNCTION

' The same for the query string: /search?tag=a&tag=b
FUNCTION QueryCount& (name AS STRING)
    QueryCount& = wnFieldCount&(wngQuery, name)
END FUNCTION

FUNCTION QueryItem$ (name AS STRING, number AS LONG)
    QueryItem$ = wnFieldItem$(wngQuery, name, number)
END FUNCTION

'-------------------------------------------------------------------------------
' Checking the fields of a form
'-------------------------------------------------------------------------------

' Checks the field name of the form. rules are divided by | :
'   required  min:3  max:100 (letters)  number  integer  atleast:0  atmost:10
'   email  url  date (2026-12-31)  in:red,green,blue  same:password
' A field that is empty and not required is right. message is shown instead of
' the usual text. The first rule that fails makes the error of the field.
'   CheckForm "email", "required|email|max:100"
'   IF CheckOk THEN ... ELSE TemplateErrors: ReplyTemplate "form.html"
SUB CheckForm (name AS STRING, rules AS STRING, OPTIONAL message AS STRING = "")
    CheckValue name, FormField$(name), rules, message
END SUB

' The same for a value from anywhere: CheckValue "age", RequestJson("age"), "integer"
SUB CheckValue (name AS STRING, value AS STRING, rules AS STRING, OPTIONAL message AS STRING = "")
    DIM p AS LONG, q AS LONG, rule AS STRING, e AS STRING
    wnFormsTurn
    p = 1
    DO WHILE p <= LEN(rules) AND e = ""
        q = INSTR(p, rules, "|"): IF q = 0 THEN q = LEN(rules) + 1
        rule = wnTrim$(MID$(rules, p, q - p))
        IF rule <> "" THEN e = wnRuleError$(rule, value)
        p = q + 1
    LOOP
    IF e <> "" AND message <> "" THEN e = message
    wngChN = wngChN + 1
    IF wngChN > UBOUND(wngChName) THEN
        REDIM _PRESERVE wngChName(1 TO wngChN * 2) AS STRING
        REDIM _PRESERVE wngChValue(1 TO wngChN * 2) AS STRING
        REDIM _PRESERVE wngChError(1 TO wngChN * 2) AS STRING
    END IF
    wngChName(wngChN) = name: wngChValue(wngChN) = value: wngChError(wngChN) = e
END SUB

' -1 when nothing was wrong in the checks of this request.
FUNCTION CheckOk%
    CheckOk% = (CheckError$() = "")
END FUNCTION

' What is wrong with the field name; without a name, the first error of all.
' "" when it is right.
FUNCTION CheckError$ (OPTIONAL name AS STRING = "")
    DIM i AS LONG
    wnFormsTurn
    FOR i = 1 TO wngChN
        IF wngChError(i) <> "" AND (name = "" OR wngChName(i) = name) THEN CheckError$ = wngChError(i): EXIT FUNCTION
    NEXT
    CheckError$ = ""
END FUNCTION

' The errors as JSON: {"email":"must be an e-mail address"}
FUNCTION CheckErrorsJson$
    DIM i AS LONG, r AS STRING
    wnFormsTurn
    FOR i = 1 TO wngChN
        IF wngChError(i) <> "" THEN
            IF r <> "" THEN r = r + ","
            r = r + JsonField$(wngChName(i), wngChError(i))
        END IF
    NEXT
    CheckErrorsJson$ = "{" + r + "}"
END FUNCTION

' Gives the checks to the templates, to show the form again: {{value_email}}
' is what was typed, {{error_email}} what is wrong with it, and the list
' errors has a row with name and text for each error.
SUB TemplateErrors
    DIM i AS LONG
    wnFormsTurn
    FOR i = 1 TO wngChN
        TemplateSet "value_" + wngChName(i), wngChValue(i)
        IF wngChError(i) <> "" THEN
            TemplateSet "error_" + wngChName(i), wngChError(i)
            TemplateRow "errors"
            TemplateField "name", wngChName(i)
            TemplateField "text", wngChError(i)
        END IF
    NEXT
END SUB

' The language of the errors: "en" (the default) or "th".
SUB CheckLanguage (language AS STRING)
    wngChThai = (LCASE$(LEFT$(language, 2)) = "th")
END SUB

'-------------------------------------------------------------------------------
' Messages for the next page, and pages of long lists
'-------------------------------------------------------------------------------

' Keeps a message in the session until a page shows it: after a Redirect the
' next request can say what happened. kind is a word of your own.
'   FlashAdd "Saved": Redirect "/"
SUB FlashAdd (text AS STRING, OPTIONAL kind AS STRING = "info")
    SessionSet "_flash", SessionGet$("_flash") + MKL$(LEN(kind)) + kind + MKL$(LEN(text)) + text
END SUB

' Takes the next message out of the session; -1 when there was one:
'   DO WHILE FlashNext: h$ = h$ + "<p>" + HtmlText(FlashText) + "</p>": LOOP
FUNCTION FlashNext%
    DIM b AS STRING, n AS LONG, m AS LONG
    wnFormsTurn
    b = SessionGet$("_flash")
    wngFlText = "": wngFlKind = ""
    FlashNext% = 0
    IF LEN(b) < 8 THEN EXIT FUNCTION
    n = CVL(LEFT$(b, 4)): m = CVL(MID$(b, 5 + n, 4))
    wngFlKind = MID$(b, 5, n): wngFlText = MID$(b, 9 + n, m)
    SessionSet "_flash", MID$(b, 9 + n + m)
    FlashNext% = -1
END FUNCTION

FUNCTION FlashText$
    wnFormsTurn
    FlashText$ = wngFlText
END FUNCTION

FUNCTION FlashKind$
    wnFormsTurn
    FlashKind$ = wngFlKind
END FUNCTION

' All the messages as rows of a template list, with text and kind:
'   {{#each flash}}<p class="{{kind}}">{{text}}</p>{{/each}}
SUB TemplateFlash (OPTIONAL list AS STRING = "flash")
    DO WHILE FlashNext
        TemplateRow list
        TemplateField "text", wngFlText: TemplateField "kind", wngFlKind
    LOOP
END SUB

' Divides total rows into pages of perPage. The page is the field name of the
' query (/posts?page=3), and always one that there is.
'   Pager total, 10
'   FOR i = PagerFirst TO PagerLast: ... row i ...: NEXT
'   ReplyHtml h$ + PagerLinks
SUB Pager (total AS LONG, OPTIONAL perPage AS LONG = 20, OPTIONAL name AS STRING = "page")
    wnFormsTurn
    wngPgTotal = total: IF wngPgTotal < 0 THEN wngPgTotal = 0
    wngPgSize = perPage: IF wngPgSize < 1 THEN wngPgSize = 1
    wngPgCount = INT((wngPgTotal - 1) / wngPgSize) + 1: IF wngPgCount < 1 THEN wngPgCount = 1
    wngPgName = name
    wngPgNow = NumberOf#(QueryField$(name), 1, 1, 2147483647)
    IF wngPgNow > wngPgCount THEN wngPgNow = wngPgCount
END SUB

' The page, and how many there are.
FUNCTION PagerPage&
    wnFormsTurn
    PagerPage& = wngPgNow
END FUNCTION

FUNCTION PagerPages&
    wnFormsTurn
    PagerPages& = wngPgCount
END FUNCTION

' The first and the last row of the page (1 and 0 when there are no rows).
FUNCTION PagerFirst&
    wnFormsTurn
    PagerFirst& = (wngPgNow - 1) * wngPgSize + 1
END FUNCTION

FUNCTION PagerLast&
    DIM n AS DOUBLE
    wnFormsTurn
    n = CDBL(wngPgNow) * wngPgSize
    IF n > wngPgTotal THEN n = wngPgTotal
    PagerLast& = n
END FUNCTION

' Links to the other pages as HTML, "" when there is one page only. The other
' fields of the query stay in them.
FUNCTION PagerLinks$ (OPTIONAL before AS STRING = "&laquo;", OPTIONAL after AS STRING = "&raquo;")
    DIM r AS STRING, i AS LONG
    wnFormsTurn
    IF wngPgCount < 2 THEN PagerLinks$ = "": EXIT FUNCTION
    r = "<nav class='pager'>"
    IF wngPgNow > 1 THEN r = r + wnPagerLink$(wngPgNow - 1, before, " rel='prev'") + " "
    i = 1
    DO WHILE i <= wngPgCount
        IF i = 1 OR i = wngPgCount OR ABS(i - wngPgNow) <= 2 THEN
            IF i = wngPgNow THEN r = r + "<b aria-current='page'>" + LTRIM$(STR$(i)) + "</b> " ELSE r = r + wnPagerLink$(i, LTRIM$(STR$(i)), "") + " "
            i = i + 1
        ELSE
            r = r + "&hellip; "
            IF i < wngPgNow THEN i = wngPgNow - 2 ELSE i = wngPgCount
        END IF
    LOOP
    IF wngPgNow < wngPgCount THEN r = r + wnPagerLink$(wngPgNow + 1, after, " rel='next'")
    PagerLinks$ = RTRIM$(r) + "</nav>"
END FUNCTION

'-------------------------------------------------------------------------------
' The module's own
'-------------------------------------------------------------------------------

' Forgets the checks, the message and the pages of the turn before.
SUB wnFormsTurn
    IF wngFmTurn = wngTurns THEN EXIT SUB
    wngFmTurn = wngTurns
    wngChN = 0: wngFlText = "": wngFlKind = "": wngPgCount = 0
END SUB

' How many fields of name=value&name=value text are called name.
FUNCTION wnFieldCount& (text AS STRING, name AS STRING)
    DIM n AS LONG, t AS STRING
    t = wnFieldWalk$(text, name, 0, n)
    wnFieldCount& = n
END FUNCTION

FUNCTION wnFieldItem$ (text AS STRING, name AS STRING, number AS LONG)
    DIM n AS LONG
    IF number < 1 THEN wnFieldItem$ = "": EXIT FUNCTION
    wnFieldItem$ = wnFieldWalk$(text, name, number, n)
END FUNCTION

' The number-th field called name; n gets how many were seen.
FUNCTION wnFieldWalk$ (text AS STRING, name AS STRING, number AS LONG, n AS LONG)
    DIM p AS LONG, q AS LONG, part AS STRING, eq AS LONG
    wnFieldWalk$ = ""
    p = 1
    DO WHILE p <= LEN(text)
        q = INSTR(p, text, "&"): IF q = 0 THEN q = LEN(text) + 1
        part = MID$(text, p, q - p)
        IF part <> "" THEN
            eq = INSTR(part + "=", "=")
            IF UrlDecode$(LEFT$(part, eq - 1)) = name THEN
                n = n + 1
                IF n = number THEN wnFieldWalk$ = UrlDecode$(MID$(part, eq + 1)): EXIT FUNCTION
            END IF
        END IF
        p = q + 1
    LOOP
END FUNCTION

' What is wrong with value by one rule of CheckForm; "" when it is right.
FUNCTION wnRuleError$ (rule AS STRING, value AS STRING)
    DIM k AS STRING, a AS STRING, c AS LONG, v AS STRING, i AS LONG, t AS STRING, x AS DOUBLE
    wnRuleError$ = ""
    c = INSTR(rule + ":", ":")
    k = LCASE$(LEFT$(rule, c - 1)): a = MID$(rule, c + 1)
    v = wnTrim$(value)
    IF k = "required" THEN
        IF v = "" THEN wnRuleError$ = wnSay$("is required", "ต้องกรอก")
        EXIT FUNCTION
    END IF
    IF k = "same" THEN
        IF value <> FormField$(a) THEN wnRuleError$ = wnSay$("is not the same", "ไม่ตรงกัน")
        EXIT FUNCTION
    END IF
    IF v = "" THEN EXIT FUNCTION
    SELECT CASE k
        CASE "min"
            IF wnLetters&(value) < VAL(a) THEN wnRuleError$ = wnSay$("must have " + a + " characters or more", "ต้องมีอย่างน้อย " + a + " ตัวอักษร")
        CASE "max"
            IF wnLetters&(value) > VAL(a) THEN wnRuleError$ = wnSay$("must have " + a + " characters or fewer", "ต้องมีไม่เกิน " + a + " ตัวอักษร")
        CASE "number"
            IF NOT wnIsNumber(v) THEN wnRuleError$ = wnSay$("must be a number", "ต้องเป็นตัวเลข")
        CASE "integer"
            IF NOT wnIsNumber(v) OR INSTR(v, ".") > 0 THEN wnRuleError$ = wnSay$("must be a whole number", "ต้องเป็นจำนวนเต็ม")
        CASE "atleast", "atmost"
            IF wnIsNumber(v) THEN x = VAL(v) ELSE wnRuleError$ = wnSay$("must be a number", "ต้องเป็นตัวเลข"): EXIT FUNCTION
            IF k = "atleast" AND x < VAL(a) THEN wnRuleError$ = wnSay$("must be " + a + " or more", "ต้องไม่น้อยกว่า " + a)
            IF k = "atmost" AND x > VAL(a) THEN wnRuleError$ = wnSay$("must be " + a + " or less", "ต้องไม่เกิน " + a)
        CASE "email"
            IF NOT wnIsEmail(v) THEN wnRuleError$ = wnSay$("must be an e-mail address", "ต้องเป็นที่อยู่อีเมล")
        CASE "url"
            IF NOT wnIsUrl(v) THEN wnRuleError$ = wnSay$("must be a web address", "ต้องเป็นที่อยู่เว็บ")
        CASE "date"
            IF NOT wnIsDate(v) THEN wnRuleError$ = wnSay$("must be a date such as 2026-12-31", "ต้องเป็นวันที่แบบ 2026-12-31 (ปี ค.ศ.)")
        CASE "in"
            i = 1
            DO
                t = wnNextItem$(a, i)
                IF t = value THEN EXIT FUNCTION
            LOOP UNTIL t = ""
            wnRuleError$ = wnSay$("is not one of the choices", "ไม่ใช่ตัวเลือกที่มี")
        CASE ELSE
            wnRuleError$ = "unknown rule: " + rule
    END SELECT
END FUNCTION

FUNCTION wnSay$ (english AS STRING, thai AS STRING)
    IF wngChThai THEN wnSay$ = thai ELSE wnSay$ = english
END FUNCTION

' An e-mail address as <input type="email"> takes it (the HTML standard).
FUNCTION wnIsEmail% (s AS STRING)
    DIM at AS LONG, i AS LONG, d AS STRING, p AS LONG, part AS STRING
    wnIsEmail% = 0
    at = INSTR(s, "@")
    IF at < 2 THEN EXIT FUNCTION
    FOR i = 1 TO at - 1
        IF NOT wnIsAlnum(ASC(s, i)) AND INSTR(".!#$%&'*+/=?^_`{|}~-", MID$(s, i, 1)) = 0 THEN EXIT FUNCTION
    NEXT
    d = MID$(s, at + 1) + "."
    IF d = "." THEN EXIT FUNCTION
    DO WHILE d <> ""
        p = INSTR(d, ".")
        part = LEFT$(d, p - 1): d = MID$(d, p + 1)
        IF part = "" OR LEN(part) > 63 OR LEFT$(part, 1) = "-" OR RIGHT$(part, 1) = "-" THEN EXIT FUNCTION
        FOR i = 1 TO LEN(part)
            IF NOT wnIsAlnum(ASC(part, i)) AND ASC(part, i) <> 45 THEN EXIT FUNCTION
        NEXT
    LOOP
    wnIsEmail% = -1
END FUNCTION

FUNCTION wnIsAlnum% (a AS LONG)
    wnIsAlnum% = ((a >= 48 AND a <= 57) OR (a >= 65 AND a <= 90) OR (a >= 97 AND a <= 122))
END FUNCTION

' http:// or https:// with a host, and nothing that could leave a link.
FUNCTION wnIsUrl% (s AS STRING)
    DIM i AS LONG, t AS STRING
    wnIsUrl% = 0
    t = LCASE$(s)
    IF LEFT$(t, 7) = "http://" THEN
        t = MID$(t, 8)
    ELSEIF LEFT$(t, 8) = "https://" THEN
        t = MID$(t, 9)
    ELSE
        EXIT FUNCTION
    END IF
    IF t = "" OR INSTR("/?#:.@", LEFT$(t, 1)) > 0 THEN EXIT FUNCTION
    FOR i = 1 TO LEN(t)
        IF ASC(t, i) <= 32 OR ASC(t, i) = 127 OR INSTR("<>\^`{|}" + CHR$(34), MID$(t, i, 1)) > 0 THEN EXIT FUNCTION
    NEXT
    wnIsUrl% = -1
END FUNCTION

' A day that there is, as <input type="date"> sends it: 2026-12-31
FUNCTION wnIsDate% (s AS STRING)
    DIM y AS LONG, m AS LONG, d AS LONG, last AS LONG
    wnIsDate% = 0
    IF LEN(s) <> 10 OR MID$(s, 5, 1) <> "-" OR MID$(s, 8, 1) <> "-" THEN EXIT FUNCTION
    IF NOT wnDigits(LEFT$(s, 4) + MID$(s, 6, 2) + MID$(s, 9, 2)) THEN EXIT FUNCTION
    y = VAL(LEFT$(s, 4)): m = VAL(MID$(s, 6, 2)): d = VAL(MID$(s, 9, 2))
    IF y < 1 OR m < 1 OR m > 12 THEN EXIT FUNCTION
    last = VAL(MID$("312831303130313130313031", m * 2 - 1, 2))
    IF m = 2 AND ((y MOD 4 = 0 AND y MOD 100 <> 0) OR y MOD 400 = 0) THEN last = 29
    wnIsDate% = (d >= 1 AND d <= last)
END FUNCTION

' A link of the pager to page n; only the query is written, so it stays on
' the page it is on.
FUNCTION wnPagerLink$ (n AS LONG, label AS STRING, more AS STRING)
    DIM p AS LONG, q AS LONG, part AS STRING, r AS STRING
    p = 1
    DO WHILE p <= LEN(wngQuery)
        q = INSTR(p, wngQuery, "&"): IF q = 0 THEN q = LEN(wngQuery) + 1
        part = MID$(wngQuery, p, q - p)
        IF part <> "" AND UrlDecode$(LEFT$(part, INSTR(part + "=", "=") - 1)) <> wngPgName THEN r = r + part + "&"
        p = q + 1
    LOOP
    r = "?" + r + UrlEncode$(wngPgName) + "=" + LTRIM$(STR$(n))
    wnPagerLink$ = "<a href='" + HtmlText$(r) + "'" + more + ">" + label + "</a>"
END FUNCTION
