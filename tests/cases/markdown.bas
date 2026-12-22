' Markdown to HTML. The expected HTML is that of markdown-it-py (CommonMark
' with GitHub tables and strikethrough, HTML not let through).
'$IMPORT:'webnest'
$CONSOLE:ONLY
q$ = CHR$(34): lf$ = CHR$(10)
Show "headings", "# One" + lf$ + "## Two ##" + lf$ + "###### Six" + lf$ + "####### seven" + lf$ + "#tag" + lf$ + "" + lf$ + "Under" + lf$ + "===" + lf$ + "" + lf$ + "Also" + lf$ + "---"
Show "paragraphs and breaks", "First line" + lf$ + "same paragraph" + lf$ + "" + lf$ + "hard  " + lf$ + "break and\" + lf$ + "another"
Show "emphasis", "*em* _em_ **strong** __strong__ ***both*** ~~gone~~" + lf$ + "" + lf$ + "snake_case_name 2*3*4 a * b" + lf$ + "" + lf$ + "*a **b** c* **a *b* c** _____x_____"
Show "code", "Use `PRINT` or ``a`b`` here." + lf$ + "" + lf$ + "```basic" + lf$ + "PRINT " + q$ + "<hi>" + q$ + " & x" + lf$ + "```" + lf$ + "" + lf$ + "    indented <code>" + lf$ + "" + lf$ + "~~~" + lf$ + "no language" + lf$ + "~~~"
Show "links and images", "[QBNex](https://github.com/thirawat27/QBNex " + q$ + "the compiler" + q$ + ") and ![a *logo*](logo.png)" + lf$ + "" + lf$ + "<https://example.com/?a=1&b=2> <ann@example.com> [x](</a b>)" + lf$ + "" + lf$ + "[bad](javascript:alert(1)) [ไทย](/วิกิ)"
Show "lists", "- one" + lf$ + "- two" + lf$ + "  - nested" + lf$ + "    - deeper" + lf$ + "- three" + lf$ + "" + lf$ + "1. first" + lf$ + "2. second" + lf$ + "" + lf$ + "7) seven" + lf$ + "8) eight" + lf$ + "" + lf$ + "- loose" + lf$ + "" + lf$ + "- list"
Show "block quotes", "> A quote" + lf$ + "> - with a list" + lf$ + ">" + lf$ + "> > nested" + lf$ + "lazy line" + lf$ + "" + lf$ + "> # heading in a quote"
Show "tables", "| Name | Age | City |" + lf$ + "|:-----|----:|:----:|" + lf$ + "| Ann | 30 | Bangkok |" + lf$ + "| Bo \| Co | `x` |" + lf$ + "" + lf$ + "not | a table"
Show "rules", "***" + lf$ + "- - -" + lf$ + "___"
Show "raw HTML is text", "<script>alert(1)</script>" + lf$ + "" + lf$ + "<b>bold</b> & " + q$ + "quotes" + q$ + " 5 > 3"
Show "Thai", "# สวัสดี" + lf$ + "" + lf$ + "ภาษาไทย **ตัวหนา** และ *ตัวเอียง* กับ `โค้ด`" + lf$ + "" + lf$ + "- หนึ่ง" + lf$ + "- สอง"
Show "entities in links and titles", "[a](/x?a=1&amp;b=2 " + q$ + "T &amp; &copy; <i>" + q$ + ") ![b](/&#x0e01;.png) [c](&#106;avascript:x) [d](java&#x73;cript:x)"
Show "a link in a link", "[a [b](/b) c](/c) [![i](/i.png)](/d)"
Show "a tab after the marker", "-" + CHR$(9) + "foo" + lf$ + "-" + CHR$(9) + "bar" + lf$ + "" + lf$ + "1." + CHR$(9) + "one"
Show "a blank line after a nested list", "- a" + lf$ + "  - b" + lf$ + "" + lf$ + "  c" + lf$ + "- d"
' work that doubled with every level: this would never end
deep$ = "": FOR i = 1 TO 60: deep$ = deep$ + SPACE$(i * 2 - 2) + "- x" + lf$: NEXT
h$ = MarkdownHtml(deep$)
PRINT "== 60 lists in each other:"; Times(h$, "<ul>"); Times(h$, "</ul>"); Times(h$, "<li>x")
a$ = "": FOR i = 1 TO 2000: a$ = a$ + "[a](": NEXT
PRINT "== links that never close:"; (MarkdownHtml(a$) = "<p>" + a$ + "</p>" + lf$)
' HTML let through when asked, and links that are refused either way
PRINT "== raw HTML let through"
PRINT MarkdownHtml("<div class=" + q$ + "x" + q$ + ">" + lf$ + "block" + lf$ + "</div>" + lf$ + lf$ + "a <b>b</b> [c](javascript:x)", -1)
PRINT "== CRLF line ends and a BOM"
PRINT MarkdownHtml(CHR$(239) + CHR$(187) + CHR$(191) + "# A" + CHR$(13) + CHR$(10) + "b" + CHR$(13) + CHR$(10) + "c");
PRINT "== empty": PRINT "[" + MarkdownHtml("") + "]"
SYSTEM

SUB Show (title AS STRING, text AS STRING)
    PRINT "== " + title
    PRINT MarkdownHtml(text);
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
