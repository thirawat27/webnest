'===============================================================================
' webnest_crypto ('$IMPORT:'webnest_crypto', or '$IMPORT:'webnest')
'===============================================================================
' Keys, passwords and tokens for logins:
'
'   stored$ = PasswordHash(password$)            ' keep this, not the password
'   IF PasswordCheck(typed$, stored$) THEN ...   ' the right password
'   t$ = JwtMake("{" + q$ + "sub" + q$ + ":" + q$ + "ann" + q$ + "}", secret$, 3600)
'   IF JwtCheck(t$, secret$) THEN who$ = JwtClaim(t$, "sub")
'
' HmacSha256 (RFC 2104), PBKDF2-HMAC-SHA256 (RFC 8018), random bytes of the
' system (BCryptGenRandom on Windows, /dev/urandom elsewhere), version 4
' UUIDs and JSON Web Tokens signed with HS256 (RFC 7519). Comparisons of
' secrets take the same time whatever the bytes are.
'
' Written in QBNex BASIC only, on top of the hash, json and datetime modules
' of the standard library. Names that start with wn are the module's own and
' may change.
'===============================================================================

'$IMPORT:'hash'
'$IMPORT:'json'
'$IMPORT:'datetime'

$IF WIN THEN
    DECLARE DYNAMIC LIBRARY "bcrypt"
        FUNCTION wnBCryptGenRandom& ALIAS "BCryptGenRandom" (BYVAL alg AS _OFFSET, BYVAL buf AS _OFFSET, BYVAL count AS _UNSIGNED LONG, BYVAL flags AS _UNSIGNED LONG)
        FUNCTION wnBCryptOpen& ALIAS "BCryptOpenAlgorithmProvider" (BYVAL alg AS _OFFSET, BYVAL id AS _OFFSET, BYVAL impl AS _OFFSET, BYVAL flags AS _UNSIGNED LONG)
        FUNCTION wnBCryptPbkdf2& ALIAS "BCryptDeriveKeyPBKDF2" (BYVAL alg AS _OFFSET, BYVAL pass AS _OFFSET, BYVAL passLen AS _UNSIGNED LONG, BYVAL salt AS _OFFSET, BYVAL saltLen AS _UNSIGNED LONG, BYVAL rounds AS _UNSIGNED _INTEGER64, BYVAL buf AS _OFFSET, BYVAL count AS _UNSIGNED LONG, BYVAL flags AS _UNSIGNED LONG)
    END DECLARE
    DIM SHARED wngCSha256 AS _OFFSET ' HMAC-SHA256 of the system, once opened
$END IF

' the pool of the fallback generator (used only when the system gives no
' random bytes)
DIM SHARED wngCPool AS STRING, wngCCount AS _INTEGER64

'-------------------------------------------------------------------------------
' Hashes and comparisons
'-------------------------------------------------------------------------------

' HMAC-SHA256 of message with key, as lower-case hex (64 digits):
'   HmacSha256("key", "The quick brown fox jumps over the lazy dog")
'   gives f7bc83f430538424b13298e6aa6fb143ef4d59a14946175997479dbc2d1a3cd8
FUNCTION HmacSha256$ (key AS STRING, message AS STRING)
    HmacSha256$ = Hex_Encode$(wnHmac$(key, message))
END FUNCTION

' PBKDF2-HMAC-SHA256 of password and salt: bytes bytes after iterations
' rounds, as lower-case hex. PasswordHash uses it.
FUNCTION Pbkdf2Sha256$ (password AS STRING, salt AS STRING, iterations AS LONG, bytes AS LONG)
    Pbkdf2Sha256$ = Hex_Encode$(wnPbkdf2$(password, salt, iterations, bytes))
END FUNCTION

' -1 when a and b are the same bytes. It takes the same time whatever bytes
' differ, so it does not tell an attacker how much of a secret was right:
' use it to compare tokens, signatures and keys.
FUNCTION SafeEqual% (a AS STRING, b AS STRING)
    DIM r AS LONG, i AS LONG, la AS LONG, lb AS LONG
    la = LEN(a): lb = LEN(b)
    r = la XOR lb
    IF lb = 0 THEN SafeEqual% = (la = 0): EXIT FUNCTION
    FOR i = 1 TO la
        r = r OR (ASC(a, i) XOR ASC(b, ((i - 1) MOD lb) + 1))
    NEXT
    SafeEqual% = (r = 0)
END FUNCTION

'-------------------------------------------------------------------------------
' Passwords
'-------------------------------------------------------------------------------

' A password made fit to keep: a random salt and PBKDF2-HMAC-SHA256 of the
' password, in one string with the number of rounds:
'   pbkdf2-sha256$100000$<salt>$<hash>
' Keep it instead of the password; PasswordCheck tells if a password is the
' one. More rounds are slower for an attacker and for the server alike.
FUNCTION PasswordHash$ (password AS STRING, OPTIONAL iterations AS LONG = 100000)
    DIM salt AS STRING, n AS LONG
    n = iterations
    IF n < 1 THEN n = 100000
    salt = RandomBytes$(16)
    PasswordHash$ = "pbkdf2-sha256$" + LTRIM$(STR$(n)) + "$" + Base64_Encode$(salt, -1) + "$" + Base64_Encode$(wnPbkdf2$(password, salt, n, 32), -1)
END FUNCTION

' -1 when password is the one stored (a string of PasswordHash); 0 when it
' is not, or stored is not such a string.
FUNCTION PasswordCheck% (password AS STRING, stored AS STRING)
    DIM p1 AS LONG, p2 AS LONG, p3 AS LONG, n AS DOUBLE, salt AS STRING, want AS STRING
    PasswordCheck% = 0
    IF LEFT$(stored, 14) <> "pbkdf2-sha256$" THEN EXIT FUNCTION
    p1 = 14
    p2 = INSTR(p1 + 1, stored, "$"): IF p2 = 0 THEN EXIT FUNCTION
    p3 = INSTR(p2 + 1, stored, "$"): IF p3 = 0 THEN EXIT FUNCTION
    n = VAL(MID$(stored, p1 + 1, p2 - p1 - 1))
    IF n < 1 OR n > 10000000 OR n <> INT(n) THEN EXIT FUNCTION
    salt = Base64_Decode$(MID$(stored, p2 + 1, p3 - p2 - 1))
    want = Base64_Decode$(MID$(stored, p3 + 1))
    IF LEN(want) < 16 THEN EXIT FUNCTION
    PasswordCheck% = SafeEqual%(wnPbkdf2$(password, salt, n, LEN(want)), want)
END FUNCTION

'-------------------------------------------------------------------------------
' Random values
'-------------------------------------------------------------------------------

' count random bytes from the system's generator, fit for keys and tokens.
FUNCTION RandomBytes$ (count AS LONG)
    DIM b AS STRING, ok AS LONG
    IF count <= 0 THEN RandomBytes$ = "": EXIT FUNCTION
    b = STRING$(count, 0)
    $IF WIN THEN
        IF wnBCryptGenRandom(0, _OFFSET(b), count, 2) = 0 THEN ok = -1
    $ELSE
        DIM f AS LONG
        IF _DIREXISTS("/dev") THEN
            f = FREEFILE
            OPEN "/dev/urandom" FOR BINARY ACCESS READ AS #f
            GET #f, , b
            CLOSE #f
            ok = -1
        END IF
    $END IF
    IF NOT ok THEN b = wnFallbackBytes$(count)
    RandomBytes$ = b
END FUNCTION

' A random token for a URL, a cookie or a form: bytes random bytes (32 by
' default) as URL-safe Base64, 43 letters, digits, - and _.
FUNCTION RandomToken$ (OPTIONAL bytes AS LONG = 32)
    RandomToken$ = Base64_Encode$(RandomBytes$(bytes), -1)
END FUNCTION

' A random UUID (version 4): 1b4e28ba-2fa1-4d2c-883f-0016d3cca427
FUNCTION Uuid$
    DIM b AS STRING, h AS STRING
    b = RandomBytes$(16)
    MID$(b, 7, 1) = CHR$((ASC(b, 7) AND 15) OR 64)
    MID$(b, 9, 1) = CHR$((ASC(b, 9) AND 63) OR 128)
    h = Hex_Encode$(b)
    Uuid$ = MID$(h, 1, 8) + "-" + MID$(h, 9, 4) + "-" + MID$(h, 13, 4) + "-" + MID$(h, 17, 4) + "-" + MID$(h, 21, 12)
END FUNCTION

'-------------------------------------------------------------------------------
' JSON Web Tokens (HS256)
'-------------------------------------------------------------------------------

' A signed token of claims (a JSON object) with secret. With seconds, it
' gets "iat" (now) and "exp" (now + seconds), and JwtCheck refuses it after:
' below 0 it has expired already, 0 is a token that never does.
'   t$ = JwtMake("{" + JsonPair("sub", JsonText("ann")) + "}", secret$, 3600)
FUNCTION JwtMake$ (claims AS STRING, secret AS STRING, OPTIONAL seconds AS LONG = 0)
    DIM c AS STRING, q AS STRING, now AS _INTEGER64, extra AS STRING, p AS LONG, s AS STRING
    q = CHR$(34)
    c = LTRIM$(RTRIM$(claims))
    IF c = "" THEN c = "{}"
    IF seconds <> 0 THEN
        now = wnUnixTime&&
        extra = q + "iat" + q + ":" + LTRIM$(STR$(now)) + "," + q + "exp" + q + ":" + LTRIM$(STR$(now + seconds))
        p = _INSTRREV(c, "}")
        IF p > 0 THEN
            s = RTRIM$(LEFT$(c, p - 1))
            IF RIGHT$(s, 1) = "{" THEN c = s + extra + "}" ELSE c = s + "," + extra + "}"
        END IF
    END IF
    s = "{" + q + "alg" + q + ":" + q + "HS256" + q + "," + q + "typ" + q + ":" + q + "JWT" + q + "}"
    s = Base64_Encode$(s, -1) + "." + Base64_Encode$(c, -1)
    JwtMake$ = s + "." + Base64_Encode$(wnHmac$(secret, s), -1)
END FUNCTION

' -1 when token was signed with secret (HS256), its claims are a JSON
' object, and it has not expired ("exp") and is valid already ("nbf"). token
' may be the whole Authorization header, "Bearer <token>".
FUNCTION JwtCheck% (token AS STRING, secret AS STRING)
    DIM p1 AS LONG, p2 AS LONG, h AS LONG, pl AS LONG, alg AS STRING, now AS DOUBLE, ok AS LONG, t AS STRING
    JwtCheck% = 0
    t = wnBearer$(token)
    p1 = INSTR(t, "."): IF p1 = 0 THEN EXIT FUNCTION
    p2 = INSTR(p1 + 1, t, "."): IF p2 = 0 THEN EXIT FUNCTION
    IF INSTR(p2 + 1, t, ".") THEN EXIT FUNCTION
    IF NOT SafeEqual%(MID$(t, p2 + 1), Base64_Encode$(wnHmac$(secret, LEFT$(t, p2 - 1)), -1)) THEN EXIT FUNCTION
    h = Json_Parse(Base64_Decode$(LEFT$(t, p1 - 1)))
    IF h = 0 THEN EXIT FUNCTION
    alg = Json_Str$(h, "alg")
    Json_Free h
    IF alg <> "HS256" THEN EXIT FUNCTION
    pl = Json_Parse(Base64_Decode$(MID$(t, p1 + 1, p2 - p1 - 1)))
    IF pl = 0 THEN EXIT FUNCTION
    now = wnUnixTime&&
    ok = (Json_Type$(pl, "") = "object")
    IF ok AND Json_Has(pl, "exp") THEN
        IF Json_Type$(pl, "exp") <> "number" THEN
            ok = 0
        ELSEIF Json_Num(pl, "exp") <= now THEN
            ok = 0
        END IF
    END IF
    IF ok AND Json_Has(pl, "nbf") THEN
        IF Json_Type$(pl, "nbf") <> "number" THEN
            ok = 0
        ELSEIF Json_Num(pl, "nbf") > now THEN
            ok = 0
        END IF
    END IF
    Json_Free pl
    JwtCheck% = ok
END FUNCTION

' A claim of token as text ("" when missing): JwtClaim(t$, "sub"). It does
' not check the token: call JwtCheck first.
FUNCTION JwtClaim$ (token AS STRING, name AS STRING)
    DIM p1 AS LONG, p2 AS LONG, pl AS LONG, x AS LONG, t AS STRING
    JwtClaim$ = ""
    t = wnBearer$(token)
    p1 = INSTR(t, "."): IF p1 = 0 THEN EXIT FUNCTION
    p2 = INSTR(p1 + 1, t, "."): IF p2 = 0 THEN EXIT FUNCTION
    pl = Json_Parse(Base64_Decode$(MID$(t, p1 + 1, p2 - p1 - 1)))
    IF pl = 0 THEN EXIT FUNCTION
    ' the claim of just that name first: names such as https://a.b/role have
    ' dots, which are steps in a path
    IF Json_Type$(pl, "") = "object" THEN x = JsonObjectGet%(pl, name)
    IF x > 0 THEN JwtClaim$ = Json_Str$(x, "") ELSE JwtClaim$ = Json_Str$(pl, name)
    Json_Free pl
END FUNCTION

'-------------------------------------------------------------------------------
' The module's own
'-------------------------------------------------------------------------------

' token without the "Bearer " of an Authorization header, when it has that.
FUNCTION wnBearer$ (token AS STRING)
    IF LCASE$(LEFT$(token, 7)) = "bearer " THEN wnBearer$ = LTRIM$(MID$(token, 8)) ELSE wnBearer$ = token
END FUNCTION

' Seconds since 1970-01-01 UTC.
FUNCTION wnUnixTime&&
    wnUnixTime&& = INT(Date_Now / 1000)
END FUNCTION

' The 32 bytes of the SHA-256 of s.
FUNCTION wnSha$ (s AS STRING)
    wnSha$ = Hex_Decode$(Hash_Sha256$(s))
END FUNCTION

' The 32 bytes of HMAC-SHA256.
FUNCTION wnHmac$ (key AS STRING, message AS STRING)
    DIM k AS STRING
    k = wnBlockKey$(key)
    wnHmac$ = wnSha$(wnXorByte$(k, 92) + wnSha$(wnXorByte$(k, 54) + message))
END FUNCTION

' key as one 64-byte block of SHA-256: hashed when longer, zeros after.
FUNCTION wnBlockKey$ (key AS STRING)
    DIM k AS STRING
    k = key
    IF LEN(k) > 64 THEN k = wnSha$(k)
    wnBlockKey$ = k + STRING$(64 - LEN(k), 0)
END FUNCTION

' Every byte of s XOR v.
FUNCTION wnXorByte$ (s AS STRING, v AS LONG)
    DIM r AS STRING, i AS LONG
    r = s
    FOR i = 1 TO LEN(r)
        MID$(r, i, 1) = CHR$(ASC(r, i) XOR v)
    NEXT
    wnXorByte$ = r
END FUNCTION

' The bytes of PBKDF2-HMAC-SHA256 (RFC 8018).
FUNCTION wnPbkdf2$ (password AS STRING, salt AS STRING, iterations AS LONG, bytes AS LONG)
    DIM k AS STRING, ik AS STRING, ok AS STRING, u AS STRING, r AS STRING
    DIM blk AS LONG, it AS LONG
    DIM a1 AS _UNSIGNED _INTEGER64, a2 AS _UNSIGNED _INTEGER64, a3 AS _UNSIGNED _INTEGER64, a4 AS _UNSIGNED _INTEGER64
    $IF WIN THEN
        ' the same bytes from the system, about 30 times faster
        r = wnSystemPbkdf2$(password, salt, iterations, bytes)
        IF r <> "" THEN wnPbkdf2$ = r: EXIT FUNCTION
    $END IF
    k = wnBlockKey$(password)
    ik = wnXorByte$(k, 54): ok = wnXorByte$(k, 92)
    DO WHILE LEN(r) < bytes
        blk = blk + 1
        u = wnSha$(ok + wnSha$(ik + salt + CHR$(_SHR(blk, 24) AND 255) + CHR$(_SHR(blk, 16) AND 255) + CHR$(_SHR(blk, 8) AND 255) + CHR$(blk AND 255)))
        a1 = _CV(_UNSIGNED _INTEGER64, MID$(u, 1, 8)): a2 = _CV(_UNSIGNED _INTEGER64, MID$(u, 9, 8))
        a3 = _CV(_UNSIGNED _INTEGER64, MID$(u, 17, 8)): a4 = _CV(_UNSIGNED _INTEGER64, MID$(u, 25, 8))
        FOR it = 2 TO iterations
            u = wnSha$(ok + wnSha$(ik + u))
            a1 = a1 XOR _CV(_UNSIGNED _INTEGER64, MID$(u, 1, 8)): a2 = a2 XOR _CV(_UNSIGNED _INTEGER64, MID$(u, 9, 8))
            a3 = a3 XOR _CV(_UNSIGNED _INTEGER64, MID$(u, 17, 8)): a4 = a4 XOR _CV(_UNSIGNED _INTEGER64, MID$(u, 25, 8))
        NEXT
        r = r + _MK$(_UNSIGNED _INTEGER64, a1) + _MK$(_UNSIGNED _INTEGER64, a2) + _MK$(_UNSIGNED _INTEGER64, a3) + _MK$(_UNSIGNED _INTEGER64, a4)
    LOOP
    wnPbkdf2$ = LEFT$(r, bytes)
END FUNCTION

$IF WIN THEN
    ' PBKDF2-HMAC-SHA256 of Windows; "" when it cannot.
    FUNCTION wnSystemPbkdf2$ (password AS STRING, salt AS STRING, iterations AS LONG, bytes AS LONG)
        DIM id AS STRING, i AS LONG, r AS STRING
        IF iterations < 1 OR bytes < 1 THEN EXIT FUNCTION
        IF wngCSha256 = 0 THEN
            FOR i = 1 TO 6: id = id + MID$("SHA256", i, 1) + CHR$(0): NEXT ' UTF-16
            id = id + CHR$(0) + CHR$(0)
            IF wnBCryptOpen(_OFFSET(wngCSha256), _OFFSET(id), 0, 8) <> 0 THEN wngCSha256 = 0: EXIT FUNCTION
        END IF
        r = STRING$(bytes, 0)
        IF wnBCryptPbkdf2(wngCSha256, _OFFSET(password), LEN(password), _OFFSET(salt), LEN(salt), iterations, _OFFSET(r), bytes, 0) = 0 THEN wnSystemPbkdf2$ = r
    END FUNCTION
$END IF

' Random bytes when the system gives none: SHA-256 of a pool of the clock,
' the date and a counter. Weaker than the system's generator.
FUNCTION wnFallbackBytes$ (count AS LONG)
    DIM r AS STRING, t AS DOUBLE
    IF wngCPool = "" THEN
        RANDOMIZE TIMER
        wngCPool = wnSha$(DATE$ + TIME$ + STR$(TIMER(.001)) + STR$(RND) + STR$(Date_Now))
    END IF
    DO WHILE LEN(r) < count
        wngCCount = wngCCount + 1
        t = TIMER(.001)
        wngCPool = wnSha$(wngCPool + STR$(wngCCount) + STR$(t) + STR$(RND))
        r = r + wnSha$("out" + wngCPool)
    LOOP
    wnFallbackBytes$ = LEFT$(r, count)
END FUNCTION
