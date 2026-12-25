'===============================================================================
' webnest_api ('$IMPORT:'webnest_api', which brings webnest)
'===============================================================================
' For programs that talk to programs: the JSON a request sent, the type and the
' language the client likes best, and logins without a page (Basic, Bearer):
'
'   '$IMPORT:'webnest_api'
'   IF Route("POST", "/api/tasks") THEN
'       IF NOT JwtCheck(BearerToken, secret$) THEN
'           AskToken
'       ELSEIF RequestJson("title") = "" THEN
'           ReplyStatus 422, "no title"
'       ELSE ...
'
' Names that start with wn are the module's own and may change.
'===============================================================================

'$IMPORT:'webnest'

' the JSON of the request: the turn it belongs to, -1 once read, the value (0
' when it is not JSON)
DIM SHARED wngJsTurn AS LONG, wngJsRead AS LONG, wngJsRoot AS LONG

'-------------------------------------------------------------------------------
' JSON of a request
'-------------------------------------------------------------------------------

' A value of the JSON the request sent, as text: path is as in the json
' module, "user.name" or "items[0].price". whenMissing when it is not there,
' is null, or the body is not JSON.
FUNCTION RequestJson$ (path AS STRING, OPTIONAL whenMissing AS STRING = "")
    DIM v AS LONG
    RequestJson$ = whenMissing
    IF NOT RequestJsonOk THEN EXIT FUNCTION
    v = Json_Get(wngJsRoot, path)
    IF v = 0 THEN EXIT FUNCTION
    IF Json_Type$(v) <> "null" THEN RequestJson$ = Json_Str$(v)
END FUNCTION

' -1 when the body of the request is JSON:
'   IF NOT RequestJsonOk THEN ReplyStatus 400, "not JSON"
FUNCTION RequestJsonOk%
    IF wngJsTurn <> wngTurns THEN
        wngJsTurn = wngTurns
        IF wngJsRoot THEN Json_Free wngJsRoot
        wngJsRead = 0: wngJsRoot = 0
    END IF
    IF NOT wngJsRead THEN
        wngJsRead = -1
        IF wngBody <> "" THEN wngJsRoot = Json_Parse(wngBody)
    END IF
    RequestJsonOk% = (wngJsRoot <> 0)
END FUNCTION

' How many items the list (or members the object) at path has:
'   FOR i = 0 TO RequestJsonCount("items") - 1
'       n$ = RequestJson("items[" + LTRIM$(STR$(i)) + "].name")
FUNCTION RequestJsonCount& (OPTIONAL path AS STRING = "")
    RequestJsonCount& = 0
    IF RequestJsonOk THEN RequestJsonCount& = Json_Count(wngJsRoot, path)
END FUNCTION

'-------------------------------------------------------------------------------
' What the client likes best
'-------------------------------------------------------------------------------

' The one of offers the client likes best (its Accept header); the first when
' it does not say, "" when it takes none of them (ReplyStatus 406):
'   IF RequestAccepts("text/html, application/json") = "application/json" THEN
FUNCTION RequestAccepts$ (offers AS STRING)
    wnVary "Accept"
    RequestAccepts$ = wnBest$(offers, wnAllHeaders$("accept"), 0)
END FUNCTION

' The language of offers the reader likes best (the Accept-Language header);
' the first when none of them is liked: RequestLanguage("en, th")
FUNCTION RequestLanguage$ (offers AS STRING)
    DIM t AS STRING, p AS LONG
    wnVary "Accept-Language"
    t = wnBest$(offers, wnAllHeaders$("accept-language"), -1)
    p = 1
    IF t = "" THEN t = wnNextItem$(offers, p)
    RequestLanguage$ = t
END FUNCTION

'-------------------------------------------------------------------------------
' Logins of a request
'-------------------------------------------------------------------------------

' The name and the password the browser asked for after AskLogin (HTTP Basic,
' RFC 7617); "" when it sent none. They come with every request and anybody
' on the way can read them, so use them behind https only.
FUNCTION BasicUser$
    DIM t AS STRING
    t = wnBasic$
    BasicUser$ = LEFT$(t, INSTR(t + ":", ":") - 1)
END FUNCTION

FUNCTION BasicPassword$
    DIM t AS STRING
    t = wnBasic$
    BasicPassword$ = MID$(t, INSTR(t + ":", ":") + 1)
END FUNCTION

' -1 when the request came with this name and password. The time it takes does
' not say what is wrong.
'   IF NOT BasicLogin("admin", password$) THEN AskLogin
FUNCTION BasicLogin% (user AS STRING, password AS STRING)
    DIM a AS LONG, b AS LONG
    BasicLogin% = 0
    a = SafeEqual%(BasicUser$, user): b = SafeEqual%(BasicPassword$, password)
    IF wnBasic$ <> "" AND a AND b THEN wngUser = user: BasicLogin% = -1
END FUNCTION

' Answers 401 so that the browser asks for a name and a password; realm says
' what for.
SUB AskLogin (OPTIONAL realm AS STRING = "Members")
    SetHeader "WWW-Authenticate", "Basic realm=" + wnQuoted$(realm) + ", charset=" + CHR$(34) + "UTF-8" + CHR$(34)
    ReplyStatus 401
END SUB

' The token of an "Authorization: Bearer ..." header (RFC 6750); "" when
' there is none: IF JwtCheck(BearerToken, secret$) THEN
FUNCTION BearerToken$
    DIM h AS STRING
    h = RequestHeader$("authorization")
    IF LCASE$(LEFT$(h, 7)) = "bearer " THEN BearerToken$ = wnTrim$(MID$(h, 8)) ELSE BearerToken$ = ""
END FUNCTION

' Answers 401 to a program whose token is missing or not good.
SUB AskToken (OPTIONAL realm AS STRING = "api")
    DIM h AS STRING
    h = "Bearer realm=" + wnQuoted$(realm)
    IF BearerToken$ <> "" THEN h = h + ", error=" + CHR$(34) + "invalid_token" + CHR$(34)
    SetHeader "WWW-Authenticate", h
    ReplyStatus 401
END SUB

'-------------------------------------------------------------------------------
' The module's own
'-------------------------------------------------------------------------------

' name:password of the Authorization header; "" when there is none.
FUNCTION wnBasic$
    DIM h AS STRING, t AS STRING
    wnBasic$ = ""
    h = RequestHeader$("authorization")
    IF LCASE$(LEFT$(h, 6)) <> "basic " THEN EXIT FUNCTION
    t = Base64_Decode$(wnTrim$(MID$(h, 7)))
    IF INSTR(t, ":") THEN wnBasic$ = t
END FUNCTION

' text in quotes for a header.
FUNCTION wnQuoted$ (text AS STRING)
    DIM r AS STRING, i AS LONG, c AS STRING
    FOR i = 1 TO LEN(text)
        c = MID$(text, i, 1)
        IF c = CHR$(34) OR c = "\" THEN r = r + "\"
        r = r + c
    NEXT
    wnQuoted$ = CHR$(34) + r + CHR$(34)
END FUNCTION

' The item of offers with the most weight in accept, an Accept or (when
' isLang) an Accept-Language header; the first of equals, "" when none.
FUNCTION wnBest$ (offers AS STRING, accept AS STRING, isLang AS LONG)
    DIM at AS LONG, k AS LONG, from AS LONG, o AS STRING, t AS STRING, r AS STRING, w AS STRING
    DIM q AS DOUBLE, best AS DOUBLE, fit AS LONG, fits AS LONG, oq AS DOUBLE, p AS LONG
    at = 1
    IF accept = "" THEN wnBest$ = wnNextItem$(offers, at): EXIT FUNCTION
    DO
        o = wnNextItem$(offers, at)
        IF o = "" THEN EXIT DO
        ' the range that fits closest says the weight
        fits = 0: oq = 0: from = 1
        FOR k = 1 TO 100
            t = wnNextItem$(accept, from)
            IF t = "" THEN EXIT FOR
            p = INSTR(t + ";", ";")
            w = LCASE$(wnTrim$(LEFT$(t, p - 1)))
            q = wnWeight#(MID$(t, p))
            fit = wnFit&(LCASE$(o), w, isLang)
            IF fit > fits THEN fits = fit: oq = q
        NEXT
        IF oq > best THEN best = oq: r = o
    LOOP
    wnBest$ = r
END FUNCTION

' How closely range w takes offer o: 0 not at all.
FUNCTION wnFit& (o AS STRING, w AS STRING, isLang AS LONG)
    wnFit& = 0
    IF isLang THEN
        IF w = "*" THEN
            wnFit& = 1
        ELSEIF o = w THEN
            wnFit& = 1000
        ELSEIF LEFT$(o, LEN(w) + 1) = w + "-" OR LEFT$(w, LEN(o) + 1) = o + "-" THEN
            wnFit& = 1 + LEN(w)
        END IF
    ELSE
        IF w = "*/*" THEN
            wnFit& = 1
        ELSEIF o = w THEN
            wnFit& = 3
        ELSEIF RIGHT$(w, 2) = "/*" AND LEFT$(o, LEN(w) - 1) = LEFT$(w, LEN(w) - 1) THEN
            wnFit& = 2
        END IF
    END IF
END FUNCTION
