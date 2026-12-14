' The text helpers, without a server.
'$IMPORT:'webnest'
$CONSOLE:ONLY
q$ = CHR$(34)
PRINT HtmlText("<a href=" + q$ + "x" + q$ + ">Tom & Jerry's</a>")
PRINT JsonText("say " + q$ + "hi" + q$ + " \ " + CHR$(10) + CHR$(9) + CHR$(1) + "ไทย")
PRINT "{" + JsonPair("name", JsonText("Ann")) + "," + JsonPair("age", "30") + "}"
PRINT UrlEncode("a b&c=d/é~ok")
PRINT UrlDecode("a+b%26c%3Dd%2F%C3%A9~ok%zz%4")
PRINT UrlDecode("a+b", 0)
FOR i = 1 TO 8
    READ f$
    PRINT f$; " "; MimeType(f$)
NEXT
DATA "index.HTML","app.js","data.json","logo.png","photo.jpeg","font.woff2","noext","a.b.svg"
FOR i = 1 TO 6
    READ s
    PRINT s; StatusText(s)
NEXT
DATA 200,201,304,404,500,299
PRINT "port before Web:"; WebPort; " poll:"; WebPoll
SYSTEM
