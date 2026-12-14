' The smallest web server: open http://localhost:8080/ in a browser.
'   qb run examples/hello.bas
'$IMPORT:'webnest'
$CONSOLE:ONLY

Web 8080
DO WHILE WebOpen
    IF Route("GET", "/") THEN ReplyHtml "<h1>Hello from QBNex</h1><p>Try <a href='/hello/Ann'>/hello/Ann</a></p>"
    IF Route("GET", "/hello/:name") THEN Reply "Hello, " + Param("name") + "!"
LOOP
SYSTEM
