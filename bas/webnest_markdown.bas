'===============================================================================
' webnest_markdown ('$IMPORT:'webnest_markdown', or '$IMPORT:'webnest')
'===============================================================================
' Markdown to HTML:
'
'   page$ = MarkdownHtml(text$)
'
' Headings, paragraphs, *emphasis*, **strong**, ~~strike~~, `code`, fenced and
' indented code, links, images, lists (also nested), block quotes, tables
' and horizontal rules, as CommonMark and GitHub write them. HTML inside the
' text is shown as text, not run, unless MarkdownHtml(text$, -1) is asked for;
' links to javascript: and the like are not made. UTF-8 text (Thai, ...)
' passes through as it is.
'
' Written in QBNex BASIC only. Names that start with wn are the module's own
' and may change.
'===============================================================================

'-------------------------------------------------------------------------------
' Markdown
'-------------------------------------------------------------------------------

' The HTML of Markdown text. rawHtml -1 lets HTML in the text through as it
' is: only for text you trust.
FUNCTION MarkdownHtml$ (text AS STRING, OPTIONAL rawHtml AS LONG = 0)
    DIM t AS STRING, i AS LONG, r AS STRING, gap AS LONG, plain AS LONG
    t = text
    IF LEFT$(t, 3) = CHR$(239) + CHR$(187) + CHR$(191) THEN t = MID$(t, 4)
    ' one kind of line end, and no NUL or the two marks the lists use
    plain = 1
    FOR i = 1 TO LEN(t)
        SELECT CASE ASC(t, i)
            CASE 13
                r = r + MID$(t, plain, i - plain): plain = i + 1
                IF MID$(t, i + 1, 1) <> CHR$(10) THEN r = r + CHR$(10)
            CASE 0, 1, 2
                r = r + MID$(t, plain, i - plain) + CHR$(239) + CHR$(191) + CHR$(189): plain = i + 1
        END SELECT
    NEXT
    r = r + MID$(t, plain)
    MarkdownHtml$ = wnMdBlocks$(r, 0, gap, rawHtml, 0)
END FUNCTION

'-------------------------------------------------------------------------------
' The module's own: blocks
'-------------------------------------------------------------------------------

' The HTML of the blocks of text (lines with LF). tight: paragraphs without
' <p> (a list item of a tight list). gap becomes -1 when a blank line is
' between two blocks. level: how many lists and quotes it is in; past 100 they
' are text, because each level goes over all that is inside it once more.
FUNCTION wnMdBlocks$ (text AS STRING, tight AS LONG, gap AS LONG, rawHtml AS LONG, level AS LONG)
    DIM n AS LONG, i AS LONG, j AS LONG, p AS LONG, q AS LONG
    DIM out AS STRING, ln AS STRING, s AS STRING, ind AS LONG, body AS STRING
    DIM pending AS LONG, k AS LONG, fch AS STRING, flen AS LONG, info AS STRING
    DIM sl AS STRING, g AS LONG, para AS STRING, lv AS LONG

    ' the lines, with leading tabs as spaces
    n = 0
    p = 1
    DO WHILE p <= LEN(text)
        q = INSTR(p, text, CHR$(10)): IF q = 0 THEN q = LEN(text) + 1
        n = n + 1
        p = q + 1
    LOOP
    IF n = 0 THEN wnMdBlocks$ = "": EXIT FUNCTION
    REDIM lines(1 TO n) AS STRING
    n = 0: p = 1
    DO WHILE p <= LEN(text)
        q = INSTR(p, text, CHR$(10)): IF q = 0 THEN q = LEN(text) + 1
        n = n + 1
        lines(n) = wnMdTabs$(MID$(text, p, q - p), 0)
        p = q + 1
    LOOP

    i = 1
    DO WHILE i <= n
        ln = lines(i)
        IF wnMdBlank(ln) THEN
            IF out <> "" THEN pending = -1
            i = i + 1
            _CONTINUE
        END IF
        IF pending THEN gap = -1: pending = 0
        ind = wnMdIndent(ln)
        s = MID$(ln, ind + 1)

        ' indented code
        IF ind >= 4 THEN
            j = i
            DO WHILE j <= n
                IF NOT wnMdBlank(lines(j)) AND wnMdIndent(lines(j)) < 4 THEN EXIT DO
                j = j + 1
            LOOP
            ' no blank lines at its end
            k = j - 1
            DO WHILE wnMdBlank(lines(k))
                k = k - 1
            LOOP
            body = ""
            FOR q = i TO k
                body = body + MID$(lines(q), 5) + CHR$(10)
            NEXT
            out = out + "<pre><code>" + wnMdEsc$(body) + "</code></pre>" + CHR$(10)
            IF j > k + 1 THEN pending = -1 ' blank lines went by after it
            i = j
            _CONTINUE
        END IF

        ' fenced code
        flen = wnMdFence(s)
        IF flen THEN
            fch = LEFT$(s, 1)
            info = LTRIM$(RTRIM$(MID$(s, flen + 1)))
            k = INSTR(info, " "): IF k THEN info = LEFT$(info, k - 1)
            body = ""
            j = i + 1
            DO WHILE j <= n
                IF wnMdIndent(lines(j)) < 4 THEN
                    sl = LTRIM$(RTRIM$(lines(j)))
                    IF LEN(sl) >= flen AND sl = STRING$(LEN(sl), fch) THEN EXIT DO
                END IF
                k = wnMdIndent(lines(j)): IF k > ind THEN k = ind
                body = body + MID$(lines(j), k + 1) + CHR$(10)
                j = j + 1
            LOOP
            IF info <> "" THEN
                out = out + "<pre><code class=" + CHR$(34) + "language-" + wnMdAttr$(info) + CHR$(34) + ">"
            ELSE
                out = out + "<pre><code>"
            END IF
            out = out + wnMdEsc$(body) + "</code></pre>" + CHR$(10)
            i = j + 1
            _CONTINUE
        END IF

        ' # heading
        lv = wnMdHeading(s)
        IF lv THEN
            out = out + "<h" + LTRIM$(STR$(lv)) + ">" + wnMdInline$(wnMdHeadingText$(s, lv), rawHtml) + "</h" + LTRIM$(STR$(lv)) + ">" + CHR$(10)
            i = i + 1
            _CONTINUE
        END IF

        ' --- rule
        IF wnMdRule(s) THEN
            out = out + "<hr>" + CHR$(10)
            i = i + 1
            _CONTINUE
        END IF

        ' > quote
        IF LEFT$(s, 1) = ">" AND level < 100 THEN
            body = ""
            j = i
            DO WHILE j <= n
                IF wnMdBlank(lines(j)) THEN EXIT DO
                sl = MID$(lines(j), wnMdIndent(lines(j)) + 1)
                IF wnMdIndent(lines(j)) < 4 AND LEFT$(sl, 1) = ">" THEN
                    sl = MID$(sl, 2)
                    IF LEFT$(sl, 1) = " " THEN sl = MID$(sl, 2)
                    body = body + sl + CHR$(10)
                ELSEIF wnMdStarts(lines(j), rawHtml) THEN
                    EXIT DO
                ELSE
                    body = body + wnMdLazy$(lines(j)) + CHR$(10) ' a lazy line of the paragraph
                END IF
                j = j + 1
            LOOP
            g = 0
            out = out + "<blockquote>" + CHR$(10) + wnMdBlocks$(body, 0, g, rawHtml, level + 1) + "</blockquote>" + CHR$(10)
            i = j
            _CONTINUE
        END IF

        ' - list
        IF wnMdMarker(s) AND level < 100 THEN
            out = out + wnMdList$(lines(), i, n, rawHtml, level)
            IF wnMdBlank(lines(i - 1)) THEN pending = -1 ' blank lines went by after it
            _CONTINUE
        END IF

        ' <div> HTML, when it is let through
        IF rawHtml AND wnMdHtmlStart(s) THEN
            DO WHILE i <= n
                IF wnMdBlank(lines(i)) THEN EXIT DO
                out = out + lines(i) + CHR$(10)
                i = i + 1
            LOOP
            _CONTINUE
        END IF

        ' | table |
        IF i < n THEN
            IF wnMdTableStart(ln, lines(i + 1)) THEN
                out = out + wnMdTable$(lines(), i, n, rawHtml)
                _CONTINUE
            END IF
        END IF

        ' a paragraph, or a heading underlined with === or ---
        para = LTRIM$(ln)
        j = i + 1
        lv = 0
        DO WHILE j <= n
            IF wnMdBlank(lines(j)) THEN EXIT DO
            sl = LTRIM$(RTRIM$(lines(j)))
            IF wnMdIndent(lines(j)) < 4 AND sl <> "" THEN
                IF sl = STRING$(LEN(sl), "=") THEN lv = 1: j = j + 1: EXIT DO
                IF sl = STRING$(LEN(sl), "-") THEN lv = 2: j = j + 1: EXIT DO
            END IF
            IF wnMdInterrupts(lines(j), rawHtml) THEN EXIT DO
            IF j < n THEN
                IF wnMdTableStart(lines(j), lines(j + 1)) THEN EXIT DO
            END IF
            para = para + CHR$(10) + LTRIM$(lines(j))
            j = j + 1
        LOOP
        para = RTRIM$(para)
        IF lv THEN
            out = out + "<h" + LTRIM$(STR$(lv)) + ">" + wnMdInline$(para, rawHtml) + "</h" + LTRIM$(STR$(lv)) + ">" + CHR$(10)
        ELSEIF tight THEN
            out = out + CHR$(1) + wnMdInline$(para, rawHtml) + CHR$(2) + CHR$(10)
        ELSE
            out = out + "<p>" + wnMdInline$(para, rawHtml) + "</p>" + CHR$(10)
        END IF
        i = j
    LOOP
    wnMdBlocks$ = out
END FUNCTION

' The list that starts at line i; i moves past it.
FUNCTION wnMdList$ (lines() AS STRING, i AS LONG, n AS LONG, rawHtml AS LONG, level AS LONG)
    DIM ln AS STRING, ind AS LONG, s AS STRING, mk AS STRING, kind AS STRING
    DIM w AS LONG, content AS LONG, first AS STRING, items AS LONG, j AS LONG
    DIM loose AS LONG, blank AS LONG, body AS STRING, startNo AS STRING, g AS LONG
    DIM sp AS LONG, rest AS STRING, h AS STRING, out AS STRING, k AS LONG, lastText AS LONG

    REDIM bodies(1 TO 1) AS STRING
    ln = lines(i)
    ind = wnMdIndent(ln)
    s = MID$(ln, ind + 1)
    mk = wnMdMarkerText$(s)
    kind = RIGHT$(mk, 1)
    IF LEN(mk) > 1 THEN startNo = LEFT$(mk, LEN(mk) - 1)

    items = 0
    DO WHILE i <= n
        ln = lines(i)
        IF wnMdBlank(ln) THEN EXIT DO
        ind = wnMdIndent(ln)
        IF ind >= 4 THEN EXIT DO
        s = MID$(ln, ind + 1)
        mk = wnMdMarkerText$(s)
        IF mk = "" OR RIGHT$(mk, 1) <> kind THEN EXIT DO
        IF wnMdRule(s) THEN EXIT DO

        ' the first line of the item
        w = ind + LEN(mk)
        rest = wnMdTabs$(MID$(s, LEN(mk) + 1), w)
        sp = wnMdIndent(rest)
        IF wnMdBlank(rest) THEN
            content = w + 1: first = ""
        ELSEIF sp >= 5 THEN
            content = w + 1: first = MID$(rest, 2)
        ELSE
            content = w + sp: first = MID$(rest, sp + 1)
        END IF
        body = first + CHR$(10)
        lastText = wnMdText(first)
        blank = 0
        j = i + 1
        DO WHILE j <= n
            ln = lines(j)
            IF wnMdBlank(ln) THEN
                IF first = "" AND j = i + 1 THEN EXIT DO ' an empty item ends at a blank line
                blank = blank + 1
                body = body + CHR$(10)
            ELSEIF wnMdIndent(ln) >= content THEN
                body = body + MID$(ln, content + 1) + CHR$(10)
                blank = 0: lastText = wnMdText(MID$(ln, content + 1))
            ELSEIF wnMdIndent(ln) < 4 AND wnMdMarker(LTRIM$(ln)) THEN
                EXIT DO ' the next item
            ELSEIF blank = 0 AND lastText AND NOT wnMdInterrupts(ln, rawHtml) THEN
                body = body + wnMdLazy$(ln) + CHR$(10) ' a lazy line of the paragraph
            ELSE
                EXIT DO
            END IF
            j = j + 1
        LOOP
        items = items + 1
        IF items > UBOUND(bodies) THEN REDIM _PRESERVE bodies(1 TO items * 2) AS STRING
        bodies(items) = body
        i = j
        ' a blank line before the next item of this list makes it loose
        IF blank > 0 AND i <= n THEN
            ind = wnMdIndent(lines(i))
            IF ind < 4 THEN
                mk = wnMdMarkerText$(MID$(lines(i), ind + 1))
                IF mk <> "" AND RIGHT$(mk, 1) = kind THEN loose = -1
            END IF
        END IF
        IF blank > 0 AND i <= n THEN
            IF NOT loose THEN EXIT DO
        END IF
    LOOP

    ' each item is made once, as in a tight list, with marks where a loose one
    ' has <p>: making it again would double the work with every level
    FOR k = 1 TO items
        g = 0
        bodies(k) = wnMdBlocks$(bodies(k), -1, g, rawHtml, level + 1)
        IF g THEN loose = -1
    NEXT

    IF kind = "-" OR kind = "*" OR kind = "+" THEN
        out = "<ul>" + CHR$(10)
    ELSEIF VAL(startNo) <> 1 THEN
        out = "<ol start=" + CHR$(34) + LTRIM$(STR$(VAL(startNo))) + CHR$(34) + ">" + CHR$(10)
    ELSE
        out = "<ol>" + CHR$(10)
    END IF
    FOR k = 1 TO items
        h = bodies(k)
        IF loose THEN h = wnMdLoose$(h)
        IF h = "" THEN
            out = out + "<li></li>" + CHR$(10)
        ELSE
            IF RIGHT$(h, 2) = CHR$(2) + CHR$(10) THEN h = LEFT$(h, LEN(h) - 1)
            IF LEFT$(h, 1) = CHR$(1) THEN out = out + "<li>" ELSE out = out + "<li>" + CHR$(10)
            out = out + wnMdDrop$(h) + "</li>" + CHR$(10)
        END IF
    NEXT
    IF kind = "-" OR kind = "*" OR kind = "+" THEN out = out + "</ul>" + CHR$(10) ELSE out = out + "</ol>" + CHR$(10)
    wnMdList$ = out
END FUNCTION

' The table that starts at line i; i moves past it.
FUNCTION wnMdTable$ (lines() AS STRING, i AS LONG, n AS LONG, rawHtml AS LONG)
    DIM cols AS LONG, k AS LONG, out AS STRING, c AS STRING, cnt AS LONG
    REDIM head(1 TO 64) AS STRING, align(1 TO 64) AS STRING, cells(1 TO 64) AS STRING
    cols = wnMdCells(lines(i), head())
    cnt = wnMdCells(lines(i + 1), cells())
    FOR k = 1 TO cols
        c = LTRIM$(RTRIM$(cells(k)))
        align(k) = ""
        IF LEFT$(c, 1) = ":" AND RIGHT$(c, 1) = ":" THEN
            align(k) = " style=" + CHR$(34) + "text-align:center" + CHR$(34)
        ELSEIF LEFT$(c, 1) = ":" THEN
            align(k) = " style=" + CHR$(34) + "text-align:left" + CHR$(34)
        ELSEIF RIGHT$(c, 1) = ":" THEN
            align(k) = " style=" + CHR$(34) + "text-align:right" + CHR$(34)
        END IF
    NEXT
    out = "<table>" + CHR$(10) + "<thead>" + CHR$(10) + "<tr>" + CHR$(10)
    FOR k = 1 TO cols
        out = out + "<th" + align(k) + ">" + wnMdInline$(head(k), rawHtml) + "</th>" + CHR$(10)
    NEXT
    out = out + "</tr>" + CHR$(10) + "</thead>" + CHR$(10)
    i = i + 2
    IF i <= n THEN
        IF NOT wnMdBlank(lines(i)) AND NOT wnMdStarts(lines(i), rawHtml) AND wnMdIndent(lines(i)) < 4 THEN out = out + "<tbody>" + CHR$(10)
    END IF
    cnt = 0
    DO WHILE i <= n
        IF wnMdBlank(lines(i)) THEN EXIT DO
        IF wnMdStarts(lines(i), rawHtml) OR wnMdIndent(lines(i)) >= 4 THEN EXIT DO
        cnt = cnt + 1
        FOR k = 1 TO 64: cells(k) = "": NEXT
        k = wnMdCells(lines(i), cells())
        out = out + "<tr>" + CHR$(10)
        FOR k = 1 TO cols
            out = out + "<td" + align(k) + ">" + wnMdInline$(cells(k), rawHtml) + "</td>" + CHR$(10)
        NEXT
        out = out + "</tr>" + CHR$(10)
        i = i + 1
    LOOP
    IF cnt THEN out = out + "</tbody>" + CHR$(10)
    wnMdTable$ = out + "</table>" + CHR$(10)
END FUNCTION

' -1 when line ln with the line after it starts a table: a row of cells,
' then the same number of --- cells.
FUNCTION wnMdTableStart% (ln AS STRING, nxt AS STRING)
    DIM a AS LONG, b AS LONG, k AS LONG, c AS STRING
    wnMdTableStart% = 0
    IF INSTR(ln, "|") = 0 OR wnMdIndent(ln) >= 4 OR wnMdIndent(nxt) >= 4 THEN EXIT FUNCTION
    IF INSTR(nxt, "-") = 0 OR wnMdStarts(nxt, 0) THEN EXIT FUNCTION
    REDIM x(1 TO 64) AS STRING, y(1 TO 64) AS STRING
    a = wnMdCells(ln, x())
    b = wnMdCells(nxt, y())
    IF a <> b OR a = 0 THEN EXIT FUNCTION
    IF INSTR(LTRIM$(nxt), "|") = 0 AND a = 1 THEN EXIT FUNCTION
    FOR k = 1 TO b
        c = LTRIM$(RTRIM$(y(k)))
        IF LEFT$(c, 1) = ":" THEN c = MID$(c, 2)
        IF RIGHT$(c, 1) = ":" THEN c = LEFT$(c, LEN(c) - 1)
        IF c = "" THEN EXIT FUNCTION
        IF c <> STRING$(LEN(c), "-") THEN EXIT FUNCTION
    NEXT
    wnMdTableStart% = -1
END FUNCTION

' The cells of a table row (| at the start and end left out, \| kept as |
' text); how many.
FUNCTION wnMdCells% (ln AS STRING, cells() AS STRING)
    DIM s AS STRING, i AS LONG, c AS STRING, cur AS STRING, n AS LONG
    s = LTRIM$(RTRIM$(ln))
    IF LEFT$(s, 1) = "|" THEN s = MID$(s, 2)
    IF RIGHT$(s, 1) = "|" AND RIGHT$(s, 2) <> "\|" THEN s = LEFT$(s, LEN(s) - 1)
    i = 1
    DO WHILE i <= LEN(s)
        c = MID$(s, i, 1)
        IF c = "\" AND MID$(s, i + 1, 1) = "|" THEN
            cur = cur + "|": i = i + 1
        ELSEIF c = "|" THEN
            n = n + 1
            IF n <= UBOUND(cells) THEN cells(n) = LTRIM$(RTRIM$(cur))
            cur = ""
        ELSE
            cur = cur + c
        END IF
        i = i + 1
    LOOP
    n = n + 1
    IF n <= UBOUND(cells) THEN cells(n) = LTRIM$(RTRIM$(cur))
    IF n > UBOUND(cells) THEN n = UBOUND(cells)
    wnMdCells% = n
END FUNCTION

' -1 when line ln ends a paragraph: a heading, rule, fence, quote, list
' item that is not empty, or HTML that is let through.
FUNCTION wnMdInterrupts% (ln AS STRING, rawHtml AS LONG)
    DIM s AS STRING, mk AS STRING
    wnMdInterrupts% = 0
    IF wnMdIndent(ln) >= 4 THEN EXIT FUNCTION
    s = MID$(ln, wnMdIndent(ln) + 1)
    IF wnMdStarts(ln, rawHtml) THEN
        wnMdInterrupts% = -1
        mk = wnMdMarkerText$(s)
        IF mk <> "" AND NOT wnMdRule(s) THEN
            ' only a list item with text, and a numbered one only from 1
            IF wnMdBlank(wnMdTabs$(MID$(s, LEN(mk) + 1), 0)) THEN wnMdInterrupts% = 0
            IF LEN(mk) > 1 AND VAL(LEFT$(mk, LEN(mk) - 1)) <> 1 THEN wnMdInterrupts% = 0
        END IF
    END IF
END FUNCTION

' -1 when line ln starts a block other than a paragraph.
FUNCTION wnMdStarts% (ln AS STRING, rawHtml AS LONG)
    DIM s AS STRING
    wnMdStarts% = 0
    IF wnMdIndent(ln) >= 4 THEN EXIT FUNCTION
    s = MID$(ln, wnMdIndent(ln) + 1)
    IF wnMdHeading(s) OR wnMdRule(s) OR wnMdFence(s) > 0 OR LEFT$(s, 1) = ">" OR wnMdMarker(s) THEN wnMdStarts% = -1
    IF rawHtml THEN
        IF wnMdHtmlStart(s) THEN wnMdStarts% = -1
    END IF
END FUNCTION

' -1 when s (no indent) starts an HTML block: <tag, </tag or <!.
FUNCTION wnMdHtmlStart% (s AS STRING)
    DIM c AS STRING
    wnMdHtmlStart% = 0
    IF LEFT$(s, 1) <> "<" THEN EXIT FUNCTION
    c = MID$(s, 2, 1)
    IF c = "/" OR c = "!" OR c = "?" THEN c = MID$(s, 3, 1)
    IF wnMdLetter(c) OR MID$(s, 2, 1) = "!" THEN wnMdHtmlStart% = -1
END FUNCTION

' The level of a # heading (1 to 6); 0 when s is none.
FUNCTION wnMdHeading% (s AS STRING)
    DIM k AS LONG
    k = 0
    DO WHILE MID$(s, k + 1, 1) = "#"
        k = k + 1
    LOOP
    wnMdHeading% = 0
    IF k >= 1 AND k <= 6 THEN
        IF LEN(s) = k OR MID$(s, k + 1, 1) = " " THEN wnMdHeading% = k
    END IF
END FUNCTION

' The text of a # heading, without the #s around it.
FUNCTION wnMdHeadingText$ (s AS STRING, lv AS LONG)
    DIM t AS STRING, k AS LONG
    t = LTRIM$(RTRIM$(MID$(s, lv + 1)))
    k = LEN(t)
    DO WHILE k > 0
        IF MID$(t, k, 1) <> "#" THEN EXIT DO
        k = k - 1
    LOOP
    IF k = 0 THEN
        t = ""
    ELSEIF k < LEN(t) AND MID$(t, k, 1) = " " THEN
        t = RTRIM$(LEFT$(t, k))
    END IF
    wnMdHeadingText$ = t
END FUNCTION

' -1 when s is a rule: three or more of * - or _ alone, spaces between.
FUNCTION wnMdRule% (s AS STRING)
    DIM c AS STRING, k AS LONG, n AS LONG, ch AS STRING
    wnMdRule% = 0
    c = LEFT$(s, 1)
    IF c <> "*" AND c <> "-" AND c <> "_" THEN EXIT FUNCTION
    FOR k = 1 TO LEN(s)
        ch = MID$(s, k, 1)
        IF ch = c THEN
            n = n + 1
        ELSEIF ch <> " " AND ch <> CHR$(9) THEN
            EXIT FUNCTION
        END IF
    NEXT
    IF n >= 3 THEN wnMdRule% = -1
END FUNCTION

' The length of the ``` or ~~~ that opens a fence in s; 0 when s is none.
FUNCTION wnMdFence& (s AS STRING)
    DIM c AS STRING, k AS LONG
    wnMdFence& = 0
    c = LEFT$(s, 1)
    IF c <> "`" AND c <> "~" THEN EXIT FUNCTION
    k = 0
    DO WHILE MID$(s, k + 1, 1) = c
        k = k + 1
    LOOP
    IF k < 3 THEN EXIT FUNCTION
    IF c = "`" AND INSTR(k + 1, s, "`") > 0 THEN EXIT FUNCTION
    wnMdFence& = k
END FUNCTION

' -1 when s (no indent) starts a list item.
FUNCTION wnMdMarker% (s AS STRING)
    wnMdMarker% = (wnMdMarkerText$(s) <> "")
END FUNCTION

' The marker of a list item at the start of s ("-", "*", "+", "3." or
' "3)"); "" when s is none.
FUNCTION wnMdMarkerText$ (s AS STRING)
    DIM c AS STRING, k AS LONG, nx AS STRING
    wnMdMarkerText$ = ""
    c = LEFT$(s, 1)
    IF c = "-" OR c = "*" OR c = "+" THEN
        nx = MID$(s, 2, 1)
        IF nx = "" OR nx = " " OR nx = CHR$(9) THEN wnMdMarkerText$ = c
        EXIT FUNCTION
    END IF
    k = 0
    DO WHILE k < 9 AND INSTR("0123456789", MID$(s, k + 1, 1)) > 0 AND MID$(s, k + 1, 1) <> ""
        k = k + 1
    LOOP
    IF k = 0 THEN EXIT FUNCTION
    c = MID$(s, k + 1, 1)
    IF c <> "." AND c <> ")" THEN EXIT FUNCTION
    nx = MID$(s, k + 2, 1)
    IF nx = "" OR nx = " " OR nx = CHR$(9) THEN wnMdMarkerText$ = LEFT$(s, k + 1)
END FUNCTION

' -1 when ln may end in paragraph text that a lazy line can go on (not a
' heading, rule, fence or empty list item).
FUNCTION wnMdText% (ln AS STRING)
    DIM s AS STRING, mk AS STRING, k AS LONG
    wnMdText% = 0
    IF wnMdBlank(ln) THEN EXIT FUNCTION
    s = MID$(ln, wnMdIndent(ln) + 1)
    IF wnMdIndent(ln) < 4 THEN
        IF wnMdHeading(s) OR wnMdRule(s) OR wnMdFence(s) > 0 THEN EXIT FUNCTION
        k = 1
        DO
            mk = wnMdMarkerText$(MID$(s, k, 11)) ' the longest marker and what follows
            IF mk = "" THEN EXIT DO
            k = k + LEN(mk)
            DO WHILE MID$(s, k, 1) = " " OR MID$(s, k, 1) = CHR$(9)
                k = k + 1
            LOOP
            IF k > LEN(s) THEN EXIT FUNCTION
        LOOP
    END IF
    wnMdText% = -1
END FUNCTION

' A lazy line of a paragraph made to stay text inside the item or quote:
' === or --- would make a heading of the paragraph, |---| a table.
FUNCTION wnMdLazy$ (ln AS STRING)
    DIM t AS STRING, i AS LONG, other AS LONG
    t = LTRIM$(RTRIM$(ln))
    wnMdLazy$ = ln
    IF t = "" THEN EXIT FUNCTION
    IF t = STRING$(LEN(t), "=") THEN wnMdLazy$ = "\" + t: EXIT FUNCTION
    FOR i = 1 TO LEN(t)
        IF INSTR("|-: ", MID$(t, i, 1)) = 0 THEN other = -1
    NEXT
    IF NOT other AND INSTR(t, "-") > 0 THEN wnMdLazy$ = "\" + t
END FUNCTION

' s with the marks of tight paragraphs as <p> and </p>.
FUNCTION wnMdLoose$ (s AS STRING)
    DIM r AS STRING, i AS LONG, plain AS LONG
    plain = 1
    FOR i = 1 TO LEN(s)
        IF ASC(s, i) = 1 THEN
            r = r + MID$(s, plain, i - plain) + "<p>": plain = i + 1
        ELSEIF ASC(s, i) = 2 THEN
            r = r + MID$(s, plain, i - plain) + "</p>": plain = i + 1
        END IF
    NEXT
    wnMdLoose$ = r + MID$(s, plain)
END FUNCTION

' s without the marks a tight paragraph left.
FUNCTION wnMdDrop$ (s AS STRING)
    DIM r AS STRING, i AS LONG, plain AS LONG
    plain = 1
    FOR i = 1 TO LEN(s)
        IF ASC(s, i) = 1 OR ASC(s, i) = 2 THEN r = r + MID$(s, plain, i - plain): plain = i + 1
    NEXT
    wnMdDrop$ = r + MID$(s, plain)
END FUNCTION

' ln, which starts at column col, with the tabs of its indent as spaces (tab
' stops of 4).
FUNCTION wnMdTabs$ (ln AS STRING, col AS LONG)
    DIM r AS STRING, i AS LONG, c AS STRING
    IF INSTR(ln, CHR$(9)) = 0 THEN wnMdTabs$ = ln: EXIT FUNCTION
    FOR i = 1 TO LEN(ln)
        c = MID$(ln, i, 1)
        IF c = " " THEN
            r = r + c
        ELSEIF c = CHR$(9) THEN
            r = r + SPACE$(4 - ((col + LEN(r)) MOD 4))
        ELSE
            wnMdTabs$ = r + MID$(ln, i): EXIT FUNCTION
        END IF
    NEXT
    wnMdTabs$ = r
END FUNCTION

FUNCTION wnMdIndent& (ln AS STRING)
    DIM k AS LONG
    DO WHILE k < LEN(ln)
        IF ASC(ln, k + 1) <> 32 THEN EXIT DO
        k = k + 1
    LOOP
    wnMdIndent& = k
END FUNCTION

FUNCTION wnMdBlank% (ln AS STRING)
    wnMdBlank% = (wnMdIndent(ln) = LEN(ln))
END FUNCTION

'-------------------------------------------------------------------------------
' The module's own: text inside a block
'-------------------------------------------------------------------------------

' The HTML of the text of one block: emphasis, code, links, images, breaks.
FUNCTION wnMdInline$ (text AS STRING, rawHtml AS LONG)
    DIM p AS LONG, c AS STRING, cur AS STRING, nn AS LONG, dn AS LONG
    DIM k AS LONG, rl AS LONG, q AS LONG, bef AS STRING, aft AS STRING
    DIM lf AS LONG, rf AS LONG, o AS LONG, d AS LONG, use AS LONG, found AS LONG
    DIM r AS STRING, x AS STRING, endAt AS LONG, sp AS LONG, top AS LONG, kind AS LONG, low(0 TO 17) AS LONG

    ' most text has none of these: the arrays are made when they are needed
    IF INSTR(text, "*") > 0 OR INSTR(text, "_") > 0 OR INSTR(text, "~") > 0 THEN
        REDIM node(1 TO 16) AS STRING, dNode(1 TO 16) AS LONG, dCh(1 TO 16) AS STRING
        REDIM dCnt(1 TO 16) AS LONG, dOrig(1 TO 16) AS LONG, dOpen(1 TO 16) AS LONG
        REDIM dClose(1 TO 16) AS LONG, dPrev(1 TO 16) AS LONG, dPre(1 TO 16) AS STRING, dPost(1 TO 16) AS STRING
    END IF
    IF INSTR(text, "[") THEN
        REDIM closes(0 TO 0) AS LONG
        wnMdPairs text, closes()
    END IF

    p = 1
    DO WHILE p <= LEN(text)
        ' the plain text up to the next sign at once
        q = p
        DO WHILE q <= LEN(text)
            SELECT CASE ASC(text, q)
                CASE 10, 33, 38, 42, 60, 91, 92, 95, 96, 126: EXIT DO ' LF ! & * < [ \ _ ` ~
            END SELECT
            q = q + 1
        LOOP
        IF q > p THEN
            cur = cur + wnMdEsc$(MID$(text, p, q - p)): p = q
            IF p > LEN(text) THEN EXIT DO
        END IF
        c = MID$(text, p, 1)
        SELECT CASE c
            CASE "\"
                x = MID$(text, p + 1, 1)
                IF x = CHR$(10) THEN
                    cur = cur + "<br>" + CHR$(10): p = p + 2
                ELSEIF x <> "" AND wnMdPunct(x) THEN
                    cur = cur + wnMdEsc$(x): p = p + 2
                ELSE
                    cur = cur + "\": p = p + 1
                END IF

            CASE "`"
                rl = wnMdRun(text, p, "`")
                q = p + rl
                endAt = 0
                DO WHILE q <= LEN(text)
                    q = INSTR(q, text, STRING$(rl, "`"))
                    IF q = 0 THEN EXIT DO
                    k = wnMdRun(text, q, "`")
                    IF k = rl THEN endAt = q: EXIT DO
                    q = q + k
                LOOP
                IF endAt THEN
                    x = MID$(text, p + rl, endAt - p - rl)
                    FOR k = 1 TO LEN(x)
                        IF MID$(x, k, 1) = CHR$(10) THEN MID$(x, k, 1) = " "
                    NEXT
                    IF LEN(x) >= 2 AND LEFT$(x, 1) = " " AND RIGHT$(x, 1) = " " AND LTRIM$(x) <> "" THEN x = MID$(x, 2, LEN(x) - 2)
                    cur = cur + "<code>" + wnMdEsc$(x) + "</code>"
                    p = endAt + rl
                ELSE
                    cur = cur + STRING$(rl, "`"): p = p + rl
                END IF

            CASE "*", "_", "~"
                rl = wnMdRun(text, p, c)
                IF c = "~" AND rl <> 2 THEN
                    cur = cur + STRING$(rl, "~"): p = p + rl
                ELSE
                    IF p = 1 THEN bef = " " ELSE bef = MID$(text, p - 1, 1)
                    aft = MID$(text, p + rl, 1): IF aft = "" THEN aft = " "
                    lf = NOT wnMdSpace(aft) AND (NOT wnMdPunct(aft) OR wnMdSpace(bef) OR wnMdPunct(bef))
                    rf = NOT wnMdSpace(bef) AND (NOT wnMdPunct(bef) OR wnMdSpace(aft) OR wnMdPunct(aft))
                    nn = nn + 1: IF nn > UBOUND(node) THEN REDIM _PRESERVE node(1 TO nn * 2) AS STRING
                    node(nn) = cur: cur = ""
                    nn = nn + 1: IF nn > UBOUND(node) THEN REDIM _PRESERVE node(1 TO nn * 2) AS STRING
                    dn = dn + 1
                    IF dn > UBOUND(dNode) THEN
                        REDIM _PRESERVE dNode(1 TO dn * 2) AS LONG: REDIM _PRESERVE dCh(1 TO dn * 2) AS STRING
                        REDIM _PRESERVE dCnt(1 TO dn * 2) AS LONG: REDIM _PRESERVE dOrig(1 TO dn * 2) AS LONG
                        REDIM _PRESERVE dOpen(1 TO dn * 2) AS LONG: REDIM _PRESERVE dClose(1 TO dn * 2) AS LONG
                        REDIM _PRESERVE dPrev(1 TO dn * 2) AS LONG: REDIM _PRESERVE dPre(1 TO dn * 2) AS STRING
                        REDIM _PRESERVE dPost(1 TO dn * 2) AS STRING
                    END IF
                    dNode(dn) = nn: dCh(dn) = c: dCnt(dn) = rl: dOrig(dn) = rl
                    dPre(dn) = "": dPost(dn) = ""
                    IF c = "_" THEN
                        dOpen(dn) = lf AND (NOT rf OR wnMdPunct(bef))
                        dClose(dn) = rf AND (NOT lf OR wnMdPunct(aft))
                    ELSE
                        dOpen(dn) = lf: dClose(dn) = rf
                    END IF
                    p = p + rl
                END IF

            CASE "!", "["
                k = 0
                IF c = "!" THEN
                    IF MID$(text, p + 1, 1) = "[" THEN k = wnMdLink(text, p + 1, closes(p + 2), -1, x, rawHtml)
                ELSE
                    k = wnMdLink(text, p, closes(p + 1), 0, x, rawHtml)
                END IF
                IF k THEN
                    cur = cur + x: p = k
                ELSE
                    cur = cur + c: p = p + 1
                END IF

            CASE "<"
                k = wnMdAutolink(text, p, x)
                IF k = 0 AND rawHtml THEN k = wnMdTag(text, p, x)
                IF k THEN
                    cur = cur + x: p = k
                ELSE
                    cur = cur + "&lt;": p = p + 1
                END IF

            CASE "&"
                k = wnMdEntity(text, p)
                IF k THEN cur = cur + MID$(text, p, k - p): p = k ELSE cur = cur + "&amp;": p = p + 1

            CASE CHR$(10)
                ' a line break: two spaces before it make <br>
                sp = 0
                DO WHILE RIGHT$(cur, 1) = " "
                    cur = LEFT$(cur, LEN(cur) - 1): sp = sp + 1
                LOOP
                IF sp >= 2 THEN cur = cur + "<br>" + CHR$(10) ELSE cur = cur + CHR$(10)
                p = p + 1
                DO WHILE MID$(text, p, 1) = " "
                    p = p + 1
                LOOP
        END SELECT
    LOOP
    IF dn THEN
        nn = nn + 1: IF nn > UBOUND(node) THEN REDIM _PRESERVE node(1 TO nn) AS STRING
        node(nn) = cur
    ELSE
        r = cur
    END IF

    ' emphasis: each closer takes the nearest opener of its kind. dPrev goes from
    ' one opener that is left to the one before it (top is the last), and low is
    ' where a closer of the same kind looked in vain: looking at all of them again
    ' for each closer is slow
    FOR d = 1 TO dn
        dPrev(d) = top
        IF dClose(d) THEN
            kind = (INSTR("*_~", dCh(d)) - 1) * 6 + (dOrig(d) MOD 3)
            IF dOpen(d) THEN kind = kind + 3
            DO WHILE dCnt(d) > 0
                found = 0
                o = dPrev(d)
                DO WHILE o > low(kind)
                    IF dCh(o) = dCh(d) THEN
                        IF dCh(d) = "~" THEN
                            found = o
                        ELSEIF (dClose(o) OR dOpen(d)) AND (dOrig(o) + dOrig(d)) MOD 3 = 0 AND NOT ((dOrig(o) MOD 3 = 0) AND (dOrig(d) MOD 3 = 0)) THEN
                            ' the rule of three: not a pair
                        ELSE
                            found = o
                        END IF
                        IF found THEN EXIT DO
                    END IF
                    o = dPrev(o)
                LOOP
                IF found = 0 THEN low(kind) = d - 1: EXIT DO
                o = found
                IF dCh(d) = "~" THEN
                    use = 2: dPost(o) = "<s>" + dPost(o): dPre(d) = dPre(d) + "</s>"
                ELSEIF dCnt(o) >= 2 AND dCnt(d) >= 2 THEN
                    use = 2: dPost(o) = "<strong>" + dPost(o): dPre(d) = dPre(d) + "</strong>"
                ELSE
                    use = 1: dPost(o) = "<em>" + dPost(o): dPre(d) = dPre(d) + "</em>"
                END IF
                dCnt(o) = dCnt(o) - use: dCnt(d) = dCnt(d) - use
                IF dCnt(o) = 0 THEN dPrev(d) = dPrev(o) ELSE dPrev(d) = o
            LOOP
        END IF
        IF dOpen(d) AND dCnt(d) > 0 THEN top = d ELSE top = dPrev(d)
    NEXT
    FOR d = 1 TO dn
        node(dNode(d)) = dPre(d) + STRING$(dCnt(d), dCh(d)) + dPost(d)
    NEXT
    FOR k = 1 TO nn
        r = r + node(k)
    NEXT
    ' no line break at the very end
    DO WHILE RIGHT$(r, 1) = CHR$(10)
        r = LEFT$(r, LEN(r) - 1)
        IF RIGHT$(r, 4) = "<br>" THEN r = LEFT$(r, LEN(r) - 4)
    LOOP
    wnMdInline$ = r
END FUNCTION

' For every position of text, the ] that closes a [ just before it, 0 when none
' does: closes(p + 1) is that of the [ at p. A ] after a \ or in `code` is text.
' From the end to the start, because looking from every [ is slow.
SUB wnMdPairs (text AS STRING, closes() AS LONG)
    DIM q AS LONG, e AS LONG, i AS LONG, n AS LONG
    n = LEN(text)
    REDIM closes(0 TO n + 2) AS LONG
    REDIM ticks(0 TO n) AS LONG ' where the next run of so many ` or more is
    FOR q = n TO 1 STEP -1
        SELECT CASE ASC(text, q)
            CASE 92 ' \
                closes(q) = closes(q + 2): e = 0
            CASE 96 ' `
                e = e + 1
                IF ticks(e) THEN closes(q) = closes(ticks(e) + e) ELSE closes(q) = closes(q + e)
                IF MID$(text, q - 1, 1) <> "`" OR q = 1 THEN
                    FOR i = 1 TO e: ticks(i) = q: NEXT
                END IF
            CASE 91 ' [
                IF closes(q + 1) THEN closes(q) = closes(closes(q + 1) + 1)
                e = 0
            CASE 93 ' ]
                closes(q) = q: e = 0
            CASE ELSE
                closes(q) = closes(q + 1): e = 0
        END SELECT
    NEXT
END SUB

' A [link](url "title") or ![image](src) whose [ is at p and its ] at closeAt:
' its HTML goes to html, and the position after it is given; 0 when there is
' none.
FUNCTION wnMdLink& (text AS STRING, p AS LONG, closeAt AS LONG, image AS LONG, html AS STRING, rawHtml AS LONG)
    DIM q AS LONG, depth AS LONG, c AS STRING, label AS STRING, url AS STRING, title AS STRING
    DIM e AS LONG, h AS STRING, plain AS STRING, i AS LONG, inTag AS LONG
    wnMdLink& = 0
    IF closeAt = 0 THEN EXIT FUNCTION
    IF MID$(text, closeAt + 1, 1) <> "(" THEN EXIT FUNCTION
    label = MID$(text, p + 1, closeAt - p - 1)

    ' (url "title")
    q = closeAt + 2
    DO WHILE MID$(text, q, 1) = " " OR MID$(text, q, 1) = CHR$(10)
        q = q + 1
    LOOP
    IF MID$(text, q, 1) = "<" THEN
        e = q + 1
        DO WHILE e <= LEN(text)
            c = MID$(text, e, 1)
            IF c = ">" OR c = "<" OR c = CHR$(10) THEN EXIT DO
            IF c = "\" THEN e = e + 1
            e = e + 1
        LOOP
        IF MID$(text, e, 1) <> ">" THEN EXIT FUNCTION
        url = MID$(text, q + 1, e - q - 1)
        q = e + 1
    ELSE
        e = q: depth = 0
        DO WHILE e <= LEN(text)
            c = MID$(text, e, 1)
            IF c = " " OR ASC(c) < 32 THEN EXIT DO
            IF c = "\" AND wnMdPunct(MID$(text, e + 1, 1)) THEN
                e = e + 1
            ELSEIF c = "(" THEN
                depth = depth + 1
                ' no URL has that many, and looking on from every [ is slow
                IF depth > 32 THEN EXIT FUNCTION
            ELSEIF c = ")" THEN
                IF depth = 0 THEN EXIT DO
                depth = depth - 1
            END IF
            e = e + 1
        LOOP
        url = MID$(text, q, e - q)
        q = e
    END IF
    e = q
    DO WHILE MID$(text, q, 1) = " " OR MID$(text, q, 1) = CHR$(10)
        q = q + 1
    LOOP
    c = MID$(text, q, 1)
    IF (c = CHR$(34) OR c = "'" OR c = "(") AND q > e THEN
        IF c = "(" THEN c = ")"
        e = q + 1
        DO WHILE e <= LEN(text)
            IF MID$(text, e, 1) = "\" THEN
                e = e + 1
            ELSEIF MID$(text, e, 1) = c THEN
                EXIT DO
            END IF
            e = e + 1
        LOOP
        IF e > LEN(text) THEN EXIT FUNCTION
        title = MID$(text, q + 1, e - q - 1)
        q = e + 1
        DO WHILE MID$(text, q, 1) = " " OR MID$(text, q, 1) = CHR$(10)
            q = q + 1
        LOOP
    END IF
    IF MID$(text, q, 1) <> ")" THEN EXIT FUNCTION

    url = wnMdUrl$(wnMdUnescape$(url))
    IF url = CHR$(0) THEN EXIT FUNCTION ' javascript: and the like
    h = wnMdInline$(label, rawHtml)
    IF image THEN
        ' the alt text is the text of the label without its tags
        inTag = 0
        FOR i = 1 TO LEN(h)
            c = MID$(h, i, 1)
            IF c = "<" THEN
                inTag = -1
            ELSEIF c = ">" AND inTag THEN
                inTag = 0
            ELSEIF NOT inTag THEN
                plain = plain + c
            END IF
        NEXT
        html = "<img src=" + CHR$(34) + url + CHR$(34) + " alt=" + CHR$(34) + plain + CHR$(34)
        IF title <> "" THEN html = html + " title=" + CHR$(34) + wnMdAttr$(title) + CHR$(34)
        html = html + ">"
    ELSE
        ' no link in a link: the inner one stays, and this [ is text. The label
        ' is not made again, which would double the work with every level
        IF INSTR(h, "<a href=") THEN html = "[" + h: wnMdLink& = closeAt: EXIT FUNCTION
        html = "<a href=" + CHR$(34) + url + CHR$(34)
        IF title <> "" THEN html = html + " title=" + CHR$(34) + wnMdAttr$(title) + CHR$(34)
        html = html + ">" + h + "</a>"
    END IF
    wnMdLink& = q + 1
END FUNCTION

' An autolink <https://...> or <name@host> at p: its HTML goes to html, and
' the position after it is given; 0 when there is none.
FUNCTION wnMdAutolink& (text AS STRING, p AS LONG, html AS STRING)
    DIM e AS LONG, s AS STRING, k AS LONG, c AS STRING, u AS STRING, at AS LONG
    wnMdAutolink& = 0
    e = INSTR(p + 1, text, ">")
    IF e = 0 THEN EXIT FUNCTION
    s = MID$(text, p + 1, e - p - 1)
    IF s = "" OR INSTR(s, " ") > 0 OR INSTR(s, "<") > 0 OR INSTR(s, CHR$(10)) > 0 THEN EXIT FUNCTION
    k = INSTR(s, ":")
    IF k >= 3 AND k <= 33 AND wnMdLetter(LEFT$(s, 1)) THEN
        FOR at = 2 TO k - 1
            c = MID$(s, at, 1)
            IF NOT (wnMdLetter(c) OR INSTR("0123456789+.-", c) > 0) THEN EXIT FUNCTION
        NEXT
        u = wnMdUrl$(s)
        IF u = CHR$(0) THEN EXIT FUNCTION
        html = "<a href=" + CHR$(34) + u + CHR$(34) + ">" + wnMdEsc$(s) + "</a>"
        wnMdAutolink& = e + 1
        EXIT FUNCTION
    END IF
    at = INSTR(s, "@")
    IF at > 1 AND at < LEN(s) AND INSTR(MID$(s, at + 1), ".") > 0 AND INSTR(s, "\") = 0 THEN
        html = "<a href=" + CHR$(34) + "mailto:" + wnMdUrl$(s) + CHR$(34) + ">" + wnMdEsc$(s) + "</a>"
        wnMdAutolink& = e + 1
    END IF
END FUNCTION

' An HTML tag at p (only when HTML is let through): as it is in html, and the
' position after it; 0 when there is none.
FUNCTION wnMdTag& (text AS STRING, p AS LONG, html AS STRING)
    DIM c AS STRING, e AS LONG
    wnMdTag& = 0
    c = MID$(text, p + 1, 1)
    IF c = "/" OR c = "!" OR c = "?" THEN c = MID$(text, p + 2, 1)
    IF NOT (wnMdLetter(c) OR MID$(text, p + 1, 1) = "!") THEN EXIT FUNCTION
    e = INSTR(p, text, ">")
    IF e = 0 THEN EXIT FUNCTION
    html = MID$(text, p, e - p + 1)
    wnMdTag& = e + 1
END FUNCTION

' The position after an entity (&amp; &#123; &#x1F;) at p; 0 when there is
' none.
FUNCTION wnMdEntity& (text AS STRING, p AS LONG)
    DIM q AS LONG, c AS STRING, k AS LONG, isHex AS LONG
    wnMdEntity& = 0
    q = p + 1
    IF MID$(text, q, 1) = "#" THEN
        q = q + 1
        IF UCASE$(MID$(text, q, 1)) = "X" THEN isHex = -1: q = q + 1
        k = 0
        DO
            c = UCASE$(MID$(text, q, 1))
            IF c = "" THEN EXIT DO
            IF INSTR("0123456789", c) = 0 AND NOT (isHex AND INSTR("ABCDEF", c) > 0) THEN EXIT DO
            k = k + 1: q = q + 1
        LOOP
        IF k = 0 OR (isHex AND k > 6) OR (NOT isHex AND k > 7) THEN EXIT FUNCTION
    ELSE
        k = 0
        DO WHILE MID$(text, q, 1) <> ""
            c = MID$(text, q, 1)
            IF NOT (wnMdLetter(c) OR (k > 0 AND INSTR("0123456789", c) > 0)) THEN EXIT DO
            k = k + 1: q = q + 1
        LOOP
        IF k < 2 OR k > 32 THEN EXIT FUNCTION
    END IF
    IF MID$(text, q, 1) = ";" THEN wnMdEntity& = q + 1
END FUNCTION

' url as it goes into href or src: bytes that may not be in a URL as %XX,
' HTML signs as entities. CHR$(0) for javascript:, vbscript:, file: and
' data: other than images.
FUNCTION wnMdUrl$ (url AS STRING)
    DIM u AS STRING, r AS STRING, i AS LONG, e AS STRING, a AS LONG, plain AS LONG
    u = LCASE$(LTRIM$(url))
    IF LEFT$(u, 11) = "javascript:" OR LEFT$(u, 9) = "vbscript:" OR LEFT$(u, 5) = "file:" THEN wnMdUrl$ = CHR$(0): EXIT FUNCTION
    IF LEFT$(u, 5) = "data:" THEN
        IF LEFT$(u, 15) <> "data:image/gif;" AND LEFT$(u, 15) <> "data:image/png;" AND LEFT$(u, 16) <> "data:image/jpeg;" AND LEFT$(u, 16) <> "data:image/webp;" THEN wnMdUrl$ = CHR$(0): EXIT FUNCTION
    END IF
    plain = 1
    FOR i = 1 TO LEN(url)
        a = ASC(url, i): e = ""
        SELECT CASE a
            CASE 97 TO 122, 63 TO 90, 39 TO 59, 33, 35, 36, 61, 95, 126 ' a-z ?@A-Z '()*+,-./0-9:; ! # $ = _ ~
            CASE 38: e = "&amp;"
            CASE 37: IF NOT wnMdIsHex(MID$(url, i + 1, 2)) THEN e = "%25"
            CASE ELSE: e = "%" + RIGHT$("0" + HEX$(a), 2)
        END SELECT
        IF e <> "" THEN r = r + MID$(url, plain, i - plain) + e: plain = i + 1
    NEXT
    wnMdUrl$ = r + MID$(url, plain)
END FUNCTION

' text for an attribute: without the \ before punctuation, safe inside HTML,
' its entities kept.
FUNCTION wnMdAttr$ (text AS STRING)
    DIM r AS STRING, i AS LONG, c AS STRING, k AS LONG
    i = 1
    DO WHILE i <= LEN(text)
        c = MID$(text, i, 1): k = 0
        IF c = "&" THEN k = wnMdEntity(text, i)
        IF k THEN
            r = r + MID$(text, i, k - i): i = k
        ELSE
            IF c = "\" AND wnMdPunct(MID$(text, i + 1, 1)) THEN c = MID$(text, i + 1, 1): i = i + 1
            r = r + wnMdEsc$(c): i = i + 1
        END IF
    LOOP
    wnMdAttr$ = r
END FUNCTION

' The character of an entity (&amp; &#58;) as UTF-8, or the entity as it is
' when its name is not one of those a URL needs.
FUNCTION wnMdChar$ (entity AS STRING)
    DIM n AS LONG
    SELECT CASE entity
        CASE "&amp;": wnMdChar$ = "&": EXIT FUNCTION
        CASE "&lt;": wnMdChar$ = "<": EXIT FUNCTION
        CASE "&gt;": wnMdChar$ = ">": EXIT FUNCTION
        CASE "&quot;": wnMdChar$ = CHR$(34): EXIT FUNCTION
        CASE "&apos;": wnMdChar$ = "'": EXIT FUNCTION
    END SELECT
    IF MID$(entity, 2, 1) <> "#" THEN wnMdChar$ = entity: EXIT FUNCTION
    IF LCASE$(MID$(entity, 3, 1)) = "x" THEN
        n = VAL("&H" + MID$(entity, 4, LEN(entity) - 4) + "&")
    ELSE
        n = VAL(MID$(entity, 3, LEN(entity) - 3))
    END IF
    IF n < 1 OR n > 1114111 OR (n >= 55296 AND n <= 57343) THEN n = 65533
    IF n < 128 THEN
        wnMdChar$ = CHR$(n)
    ELSEIF n < 2048 THEN
        wnMdChar$ = CHR$(192 OR (n \ 64)) + CHR$(128 OR (n AND 63))
    ELSEIF n < 65536 THEN
        wnMdChar$ = CHR$(224 OR (n \ 4096)) + CHR$(128 OR ((n \ 64) AND 63)) + CHR$(128 OR (n AND 63))
    ELSE
        wnMdChar$ = CHR$(240 OR (n \ 262144)) + CHR$(128 OR ((n \ 4096) AND 63)) + CHR$(128 OR ((n \ 64) AND 63)) + CHR$(128 OR (n AND 63))
    END IF
END FUNCTION

' The text of a URL: without the \ before punctuation, its entities as the
' characters they are (so that wnMdUrl sees what the browser will).
FUNCTION wnMdUnescape$ (text AS STRING)
    DIM r AS STRING, i AS LONG, c AS STRING, k AS LONG
    IF INSTR(text, "\") = 0 AND INSTR(text, "&") = 0 THEN wnMdUnescape$ = text: EXIT FUNCTION
    i = 1
    DO WHILE i <= LEN(text)
        c = MID$(text, i, 1)
        IF c = "\" AND wnMdPunct(MID$(text, i + 1, 1)) THEN
            c = MID$(text, i + 1, 1): i = i + 1
        ELSEIF c = "&" THEN
            k = wnMdEntity(text, i)
            IF k THEN c = wnMdChar$(MID$(text, i, k - i)): i = k - 1
        END IF
        r = r + c
        i = i + 1
    LOOP
    wnMdUnescape$ = r
END FUNCTION

' text safe inside HTML: & < > " become entities.
FUNCTION wnMdEsc$ (text AS STRING)
    DIM r AS STRING, i AS LONG, plain AS LONG, e AS STRING
    IF INSTR(text, "&") = 0 AND INSTR(text, "<") = 0 AND INSTR(text, ">") = 0 AND INSTR(text, CHR$(34)) = 0 THEN wnMdEsc$ = text: EXIT FUNCTION
    plain = 1
    FOR i = 1 TO LEN(text)
        SELECT CASE ASC(text, i)
            CASE 38: e = "&amp;"
            CASE 60: e = "&lt;"
            CASE 62: e = "&gt;"
            CASE 34: e = "&quot;"
            CASE ELSE: e = ""
        END SELECT
        IF e <> "" THEN r = r + MID$(text, plain, i - plain) + e: plain = i + 1
    NEXT
    wnMdEsc$ = r + MID$(text, plain)
END FUNCTION

' How many c are in a row at p.
FUNCTION wnMdRun& (text AS STRING, p AS LONG, c AS STRING)
    DIM k AS LONG
    DO WHILE MID$(text, p + k, 1) = c AND p + k <= LEN(text)
        k = k + 1
    LOOP
    wnMdRun& = k
END FUNCTION

FUNCTION wnMdPunct% (c AS STRING)
    wnMdPunct% = 0
    IF c = "" THEN EXIT FUNCTION
    IF INSTR("!" + CHR$(34) + "#$%&'()*+,-./:;<=>?@[\]^_`{|}~", c) > 0 THEN wnMdPunct% = -1
END FUNCTION

FUNCTION wnMdSpace% (c AS STRING)
    wnMdSpace% = (c = " " OR c = CHR$(10) OR c = CHR$(9) OR c = "")
END FUNCTION

FUNCTION wnMdLetter% (c AS STRING)
    DIM a AS LONG
    wnMdLetter% = 0
    IF c = "" THEN EXIT FUNCTION
    a = ASC(c)
    IF (a >= 65 AND a <= 90) OR (a >= 97 AND a <= 122) THEN wnMdLetter% = -1
END FUNCTION

FUNCTION wnMdIsHex% (h AS STRING)
    DIM i AS LONG
    wnMdIsHex% = 0
    IF LEN(h) <> 2 THEN EXIT FUNCTION
    FOR i = 1 TO 2
        IF INSTR("0123456789ABCDEFabcdef", MID$(h, i, 1)) = 0 THEN EXIT FUNCTION
    NEXT
    wnMdIsHex% = -1
END FUNCTION
