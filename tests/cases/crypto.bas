' HMAC, PBKDF2, passwords, random values and JSON Web Tokens, without a
' server. The vectors are those of RFC 4231 (HMAC-SHA256), RFC 7914 section
' 11 (PBKDF2-HMAC-SHA256) and RFC 7515 appendix A.1 (a JWS with HS256).
'$IMPORT:'webnest'
$CONSOLE:ONLY
q$ = CHR$(34)

PRINT "HMAC-SHA256 (RFC 4231 cases 1, 2, 3, 4, 6, 7)"
PRINT HmacSha256(STRING$(20, 11), "Hi There")
PRINT HmacSha256("Jefe", "what do ya want for nothing?")
PRINT HmacSha256(STRING$(20, 170), STRING$(50, 221))
k$ = "": FOR i = 1 TO 25: k$ = k$ + CHR$(i): NEXT
PRINT HmacSha256(k$, STRING$(50, 205))
PRINT HmacSha256(STRING$(131, 170), "Test Using Larger Than Block-Size Key - Hash Key First")
PRINT HmacSha256(STRING$(131, 170), "This is a test using a larger than block-size key and a larger than block-size data. The key needs to be hashed before being used by the HMAC algorithm.")
PRINT HmacSha256("", "")

PRINT "PBKDF2-HMAC-SHA256 (RFC 7914)"
PRINT Pbkdf2Sha256("passwd", "salt", 1, 64)
PRINT Pbkdf2Sha256("Password", "NaCl", 80000, 64)
PRINT Pbkdf2Sha256("password", "salt", 4096, 32)
PRINT Pbkdf2Sha256(STRING$(100, "p"), "salt", 2, 20)

PRINT Pbkdf2Sha256("", "salt", 2, 32)
PRINT Pbkdf2Sha256("password", "", 2, 32)

PRINT "passwords"
h$ = PasswordHash("correct horse ไทย", 1000)
PRINT LEFT$(h$, 19); " parts:"; Parts(h$, "$"); " salt:"; LEN(Base64_Decode(PartOf$(h$, 3))); " key:"; LEN(Base64_Decode(PartOf$(h$, 4)))
PRINT "right:"; PasswordCheck("correct horse ไทย", h$); " wrong:"; PasswordCheck("correct horse", h$); " empty:"; PasswordCheck("", h$)
PRINT "another salt:"; (PasswordHash("correct horse ไทย", 1000) <> h$)
' a hash made by Python: hashlib.pbkdf2_hmac("sha256", b"hunter2", salt, 1000)
py$ = "pbkdf2-sha256$1000$c2FsdHNhbHRzYWx0c2FsdA$RilxBxnvGa3JIyaXwlUUKmvuPzxjHerJeqIuhiIvKNU"
PRINT "python:"; PasswordCheck("hunter2", py$); PasswordCheck("hunter3", py$)
PRINT "changed:"; PasswordCheck("hunter2", LEFT$(py$, LEN(py$) - 1) + "J"); PasswordCheck("hunter2", "pbkdf2-sha256$999$" + MID$(py$, 20))
PRINT "not a hash:"; PasswordCheck("hunter2", "hunter2"); PasswordCheck("x", "pbkdf2-sha256$0$a$b"); PasswordCheck("x", "")
PRINT "default rounds: "; LEFT$(PasswordHash("x"), 21)

PRINT "comparison"
PRINT SafeEqual("abc", "abc"); SafeEqual("abc", "abd"); SafeEqual("abc", "ab"); SafeEqual("", ""); SafeEqual("a", ""); SafeEqual("", "a")

PRINT "random"
t$ = RandomToken
PRINT LEN(t$); LEN(RandomToken(16)); LEN(RandomBytes(100)); LEN(RandomBytes(0)); (t$ <> RandomToken); UrlSafe(t$)
u$ = Uuid
PRINT LEN(u$); MID$(u$, 9, 1) + MID$(u$, 14, 1) + MID$(u$, 15, 1) + MID$(u$, 19, 1) + MID$(u$, 24, 1); INSTR("89ab", MID$(u$, 20, 1)) > 0; (u$ <> Uuid)
' the bytes are spread out: every value of a byte comes up in 64 KB
b$ = RandomBytes(65536)
DIM seen(255) AS LONG
FOR i = 1 TO LEN(b$): seen(ASC(b$, i)) = seen(ASC(b$, i)) + 1: NEXT
lo = 65536: hi = 0
FOR i = 0 TO 255
    IF seen(i) < lo THEN lo = seen(i)
    IF seen(i) > hi THEN hi = seen(i)
NEXT
PRINT "every byte value:"; lo > 150 AND hi < 380

PRINT "JWT"
claims$ = "{" + JsonPair("sub", JsonText("ann")) + "," + JsonPair("admin", "true") + "}"
t$ = JwtMake(claims$, "secret")
PRINT t$
PRINT JwtCheck(t$, "secret"); JwtCheck(t$, "Secret"); JwtCheck(t$ + "x", "secret"); JwtCheck(LEFT$(t$, LEN(t$) - 43), "secret"); JwtCheck("a.b", "secret")
PRINT JwtClaim(t$, "sub"); " "; JwtClaim(t$, "admin"); " ["; JwtClaim(t$, "none"); "]"
' the claims changed but the signature kept
p1 = INSTR(t$, "."): p2 = INSTR(p1 + 1, t$, ".")
forged$ = LEFT$(t$, p1) + Base64_Encode("{" + JsonPair("sub", JsonText("bob")) + "}", -1) + MID$(t$, p2)
PRINT "forged:"; JwtCheck(forged$, "secret")
' alg none is refused
none$ = Base64_Encode("{" + JsonPair("alg", JsonText("none")) + "}", -1) + "." + MID$(t$, p1 + 1, p2 - p1 - 1) + "."
PRINT "none:"; JwtCheck(none$, "secret")
later$ = JwtMake("{" + JsonPair("exp", "4102444800") + "}", "k")
past$ = JwtMake("{" + JsonPair("exp", "1000000000") + "}", "k")
notyet$ = JwtMake("{" + JsonPair("nbf", "4102444800") + "}", "k")
PRINT "exp 2100:"; JwtCheck(later$, "k"); " exp 2001:"; JwtCheck(past$, "k"); " nbf 2100:"; JwtCheck(notyet$, "k")
e$ = JwtMake(claims$, "k", 3600)
PRINT "for an hour:"; JwtCheck(e$, "k"); VAL(JwtClaim(e$, "exp")) - VAL(JwtClaim(e$, "iat")); VAL(JwtClaim(e$, "iat")) > 1700000000; " "; JwtClaim(e$, "sub")
e$ = JwtMake("", "k", 60)
PRINT "empty claims:"; JwtCheck(e$, "k"); VAL(JwtClaim(e$, "exp")) - VAL(JwtClaim(e$, "iat"))
past$ = JwtMake(claims$, "k", -5)
PRINT "expired 5 seconds ago:"; JwtCheck(past$, "k"); VAL(JwtClaim(past$, "exp")) - VAL(JwtClaim(past$, "iat"))
PRINT "never expires: ["; JwtClaim(JwtMake(claims$, "k", 0), "exp"); "]"
' a claim with dots in its name, and one inside another
n$ = JwtMake("{" + JsonPair("https://a.b/role", JsonText("admin")) + "," + JsonPair("user", "{" + JsonPair("id", "7") + "}") + "}", "k")
PRINT "names: "; JwtClaim(n$, "https://a.b/role"); " "; JwtClaim(n$, "user.id")
' RFC 7515 A.1: the signature, and the token is expired (exp is 2011)
key$ = Base64_Decode("AyM1SysPpbyDfgZld3umj1qzKObwVMkoqQ-EstJQLr_T-1qS0gZH75aKtMN3Yj0iPS4hcgUuTwjAzZr1Z9CAow")
in$ = "eyJ0eXAiOiJKV1QiLA0KICJhbGciOiJIUzI1NiJ9.eyJpc3MiOiJqb2UiLA0KICJleHAiOjEzMDA4MTkzODAsDQogImh0dHA6Ly9leGFtcGxlLmNvbS9pc19yb290Ijp0cnVlfQ"
PRINT Base64_Encode(Hex_Decode(HmacSha256(key$, in$)), -1)
rfc$ = in$ + ".dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk"
PRINT "RFC 7515:"; JwtCheck(rfc$, key$); " "; JwtClaim(rfc$, "iss"); " "; JwtClaim(rfc$, "exp")
' the whole Authorization header: the word in any case, one space or more
PRINT "header:"; JwtCheck("Bearer " + t$, "secret"); JwtCheck("bEARER   " + t$, "secret"); " "; JwtClaim("Bearer " + t$, "sub"); " "; JwtClaim("bearer  " + t$, "admin")
PRINT "wrong key, expired, forged, none:"; JwtCheck("Bearer " + t$, "Secret"); JwtCheck("Bearer " + past$, "k"); JwtCheck("Bearer " + forged$, "secret"); JwtCheck("Bearer " + none$, "secret")
PRINT "other headers:"; JwtCheck("Basic " + t$, "secret"); JwtCheck("Bearer", "secret"); JwtCheck("Bearer ", "secret"); JwtCheck("Bearer  x", "secret"); JwtCheck("", "secret"); JwtCheck("Bearer" + t$, "secret"); JwtCheck("Bearer Bearer " + t$, "secret"); JwtCheck(" Bearer " + t$, "secret")
PRINT "no claims: ["; JwtClaim("Bearer", "sub"); JwtClaim("Bearer  x", "sub"); "]"
SYSTEM

FUNCTION Parts& (s AS STRING, sep AS STRING)
    DIM n AS LONG, i AS LONG
    n = 1
    FOR i = 1 TO LEN(s)
        IF MID$(s, i, 1) = sep THEN n = n + 1
    NEXT
    Parts& = n
END FUNCTION

' Part n of s, the parts separated by $.
FUNCTION PartOf$ (s AS STRING, n AS LONG)
    DIM p AS LONG, q AS LONG, k AS LONG
    p = 1
    FOR k = 1 TO n - 1
        p = INSTR(p, s, "$") + 1
    NEXT
    q = INSTR(p, s, "$"): IF q = 0 THEN q = LEN(s) + 1
    PartOf$ = MID$(s, p, q - p)
END FUNCTION

' -1 when s has only letters, digits, - and _.
FUNCTION UrlSafe% (s AS STRING)
    DIM i AS LONG
    UrlSafe% = 0
    FOR i = 1 TO LEN(s)
        IF INSTR("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_", MID$(s, i, 1)) = 0 THEN EXIT FUNCTION
    NEXT
    UrlSafe% = -1
END FUNCTION
