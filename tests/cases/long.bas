' Markdown a visitor can send to stop the server: paragraphs longer than
' 32,767 bytes (these never ended), and lists, quotes and [ by the thousand
' (these took a time that grew with their square). The seconds are far more
' than are needed now.
'$IMPORT:'webnest_markdown'
$CONSOLE:ONLY
lf$ = CHR$(10): a$ = STRING$(40000, "a")
PRINT "== after 40,000 letters"
Tail a$ + " &amp; [x](http://a.b) <http://a.b> `code` **b**"
Tail a$ + " " + STRING$(40000, "*") + "b"
Tail a$ + " " + STRING$(40000, "`") + "b"
PRINT "== an indent of 40,000"
Tail "- a" + lf$ + SPACE$(40000) + "b"

PRINT "== 100 levels, the rest is text"
t# = TIMER(.001)
h$ = MarkdownHtml(STRING$(102, ">") + "a")
PRINT Times(h$, "<blockquote>"); Times(h$, "</blockquote>"); INSTR(h$, "<p>&gt;&gt;a</p>") > 0
d$ = "": FOR i = 1 TO 102: d$ = d$ + "- ": NEXT
h$ = MarkdownHtml(d$ + "a")
PRINT Times(h$, "<ul>"); Times(h$, "</ul>"); INSTR(h$, "<li>- - a</li>") > 0
h$ = MarkdownHtml(STRING$(40000, ">") + "a")
PRINT Times(h$, "<blockquote>")
d$ = "": FOR i = 1 TO 5000: d$ = d$ + "- ": NEXT
h$ = MarkdownHtml(d$ + "a")
PRINT Times(h$, "<ul>")
Took t#

PRINT "== [ that nothing closes"
t# = TIMER(.001)
b$ = STRING$(40000, "[")
PRINT MarkdownHtml(b$) = "<p>" + b$ + "</p>" + lf$
Tail b$ + "[a](u) [ [b](u) \[c](u) `]` [`]`](u) [d"
Took t#
SYSTEM

' The end of the HTML of text.
SUB Tail (text AS STRING)
    DIM h AS STRING
    h = MarkdownHtml(text)
    PRINT LEN(h); " "; RIGHT$(h, 130);
END SUB

SUB Took (since AS DOUBLE)
    DIM d AS DOUBLE
    d = TIMER(.001) - since: IF d < 0 THEN d = d + 86400
    IF d < 20 THEN PRINT "in time" ELSE PRINT "too slow:"; d
END SUB

' How many times part is in s.
FUNCTION Times& (s AS STRING, part AS STRING)
    DIM n AS LONG, p AS LONG
    p = INSTR(s, part)
    DO WHILE p
        n = n + 1: p = INSTR(p + 1, s, part)
    LOOP
    Times& = n
END FUNCTION
