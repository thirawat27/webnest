' The text, crypto, template and Markdown modules without the server, checked
' with qbtest: this is how the packages for bots use them.
'$IMPORT:'webnest_text'
'$IMPORT:'webnest_crypto'
'$IMPORT:'webnest_template'
'$IMPORT:'webnest_markdown'
'$IMPORT:'qbtest'
$CONSOLE:ONLY
q$ = CHR$(34)
TestTiming 0

Test "JSON text"
ExpectText JsonField("ชื่อ", "a" + q$ + "b\" + CHR$(10) + CHR$(0)), q$ + "ชื่อ" + q$ + ":" + q$ + "a\" + q$ + "b\\\n\u0000" + q$
ExpectText JsonPair("n", "1.5"), q$ + "n" + q$ + ":1.5"
ExpectText JsonText(""), q$ + q$

ExpectText JsonText("ก" + CHR$(31) + "ข"), q$ + "ก\u001Fข" + q$
ExpectText JsonList("U1, U2,"), "[" + q$ + "U1" + q$ + "," + q$ + "U2" + q$ + "," + q$ + q$ + "]"
ExpectText JsonList("a, b||c", "||"), "[" + q$ + "a, b" + q$ + "," + q$ + "c" + q$ + "]"
ExpectText JsonList(""), "[]"

Test "URLs"
ExpectText UrlEncode("a b&ก/~"), "a%20b%26%E0%B8%81%2F~"
ExpectText UrlDecode("a+b%26%E0%B8%81%zz%"), "a b&ก%zz%"
ExpectText UrlDecode("a+b", 0), "a+b"

Test "HTML, types and statuses"
ExpectText HtmlText("<a href='x'>" + q$ + "&"), "&lt;a href=&#39;x&#39;&gt;&quot;&amp;"
ExpectText MimeType("a/b.PNG"), "image/png"
ExpectText MimeType("a.webm"), "video/webm"
ExpectText MimeType("no extension"), "application/octet-stream"
ExpectText StatusText(429), "Too Many Requests"

Test "numbers"
ExpectEqual NumberOf("12.5"), 12.5
ExpectEqual NumberOf("&HFFFFFFFFFFFFFFFFF", -1), -1
ExpectEqual NumberOf("200", 7, 0, 150), 7

Test "HMAC of RFC 4231, case 2"
ExpectText HmacSha256("Jefe", "what do ya want for nothing?"), "5bdcc146bf60754e6a042426089575c75a003f089d2739839dec58b964ec3843"
Expect SafeEqual("abc", "abc")
ExpectFalse SafeEqual("abc", "abd")
ExpectFalse SafeEqual("abc", "ab")

Test "a template and Markdown"
TemplateSet "name", "<ann>"
ExpectText TemplateText("{{name | upper}}"), "&lt;ANN&gt;"
ExpectText MarkdownHtml("**ก**"), "<p><strong>ก</strong></p>" + CHR$(10)
TestDone
