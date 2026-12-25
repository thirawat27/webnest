'===============================================================================
' webnest_template ('$IMPORT:'webnest_template', or '$IMPORT:'webnest')
'===============================================================================
' Web pages from template files, with values set from BASIC:
'
'   TemplateSet "title", "My blog"
'   FOR i = 1 TO count
'       TemplateRow "posts"                 ' a row of the list posts
'       TemplateField "title", title$(i)    ' a value of that row
'   NEXT
'   page$ = Template("home.html")           ' ReplyTemplate "home.html" answers
'
' and home.html:
'
'   <h1>{{title}}</h1>
'   {{#each posts}}<p>{{title}}</p>{{else}}<p>No posts yet.</p>{{/each}}
'
' {{name}} is a value made safe for HTML; {{{name}}} the value as it is.
' {{#if name}} ... {{else if other}} ... {{else}} ... {{/if}}, {{#if a == "b"}},
' {{#unless name}} ... {{/unless}}, {{#each list}} ... {{/each}},
' {{name | upper | truncate:20}} changes a value on its way,
' {{> header}} puts in header.html, {{! a comment }} shows nothing. A layout
' (TemplateLayout) wraps every page: {{{content}}} in it is the page.
' Files are read once and kept, parsed.
'
' Written in QBNex BASIC only. Names that start with wn are the module's own
' and may change.
'===============================================================================

'$IMPORT:'webnest_text'

' the parts of the parsed templates: kind, text (or name), where an if or
' each has its else and its end
CONST wngTText = 1, wngTValue = 2, wngTRaw = 3, wngTIf = 4, wngTElse = 5, wngTEndIf = 6
CONST wngTEach = 7, wngTEndEach = 8, wngTPartial = 9, wngTElseIf = 10
REDIM SHARED wngTKind(1 TO 64) AS LONG, wngTStr(1 TO 64) AS STRING
REDIM SHARED wngTElseAt(1 TO 64) AS LONG, wngTEndAt(1 TO 64) AS LONG
DIM SHARED wngTN AS LONG

' the files read: name, first and last part
REDIM SHARED wngTFile(1 TO 16) AS STRING, wngTFirst(1 TO 16) AS LONG, wngTLast(1 TO 16) AS LONG
DIM SHARED wngTFiles AS LONG

' the values, the rows of the lists and the values of the rows
REDIM SHARED wngTName(1 TO 32) AS STRING, wngTVal(1 TO 32) AS STRING
DIM SHARED wngTVals AS LONG
REDIM SHARED wngTRowFirst(1 TO 32) AS LONG, wngTRowLast(1 TO 32) AS LONG
DIM SHARED wngTRows AS LONG
' the lists: name, first and last row, how many; the next row of the same list
' after each row; the list of the last row
REDIM SHARED wngTList(1 TO 8) AS STRING, wngTListFirst(1 TO 8) AS LONG, wngTListLast(1 TO 8) AS LONG, wngTListRows(1 TO 8) AS LONG
REDIM SHARED wngTRowNext(1 TO 32) AS LONG
DIM SHARED wngTLists AS LONG, wngTListNow AS LONG
REDIM SHARED wngTFName(1 TO 64) AS STRING, wngTFVal(1 TO 64) AS STRING
DIM SHARED wngTFields AS LONG

DIM SHARED wngTFolder AS STRING, wngTLayout AS STRING, wngTNoCache AS LONG, wngTDepth AS LONG
DIM SHARED wngTCount AS LONG ' the rows of the list {{#each}} is in

'-------------------------------------------------------------------------------
' Values
'-------------------------------------------------------------------------------

' A value of the templates: {{name}} shows it. Setting name again replaces it.
SUB TemplateSet (name AS STRING, value AS STRING)
    DIM i AS LONG
    FOR i = 1 TO wngTVals
        IF wngTName(i) = name THEN wngTVal(i) = value: EXIT SUB
    NEXT
    wngTVals = wngTVals + 1
    IF wngTVals > UBOUND(wngTName) THEN
        REDIM _PRESERVE wngTName(1 TO wngTVals * 2) AS STRING
        REDIM _PRESERVE wngTVal(1 TO wngTVals * 2) AS STRING
    END IF
    wngTName(wngTVals) = name: wngTVal(wngTVals) = value
END SUB

' A new row at the end of list ({{#each list}} goes through the rows);
' TemplateField gives it its values.
SUB TemplateRow (list AS STRING)
    DIM k AS LONG
    k = wngTListNow
    IF k THEN
        IF wngTList(k) <> list THEN k = wnTList&(list)
    END IF
    IF k = 0 THEN
        k = wngTLists + 1: wngTLists = k
        IF k > UBOUND(wngTList) THEN
            REDIM _PRESERVE wngTList(1 TO k * 2) AS STRING, wngTListFirst(1 TO k * 2) AS LONG
            REDIM _PRESERVE wngTListLast(1 TO k * 2) AS LONG, wngTListRows(1 TO k * 2) AS LONG
        END IF
        wngTList(k) = list: wngTListRows(k) = 0
    END IF
    wngTListNow = k
    wngTRows = wngTRows + 1
    IF wngTRows > UBOUND(wngTRowNext) THEN
        REDIM _PRESERVE wngTRowNext(1 TO wngTRows * 2) AS LONG
        REDIM _PRESERVE wngTRowFirst(1 TO wngTRows * 2) AS LONG
        REDIM _PRESERVE wngTRowLast(1 TO wngTRows * 2) AS LONG
    END IF
    wngTRowNext(wngTRows) = 0
    IF wngTListRows(k) THEN wngTRowNext(wngTListLast(k)) = wngTRows ELSE wngTListFirst(k) = wngTRows
    wngTListLast(k) = wngTRows: wngTListRows(k) = wngTListRows(k) + 1
    wngTRowFirst(wngTRows) = wngTFields + 1: wngTRowLast(wngTRows) = wngTFields
END SUB

' A value of the row TemplateRow made last: {{name}} inside {{#each}}.
SUB TemplateField (name AS STRING, value AS STRING)
    DIM i AS LONG
    IF wngTRows = 0 THEN EXIT SUB
    FOR i = wngTRowFirst(wngTRows) TO wngTRowLast(wngTRows)
        IF wngTFName(i) = name THEN wngTFVal(i) = value: EXIT SUB
    NEXT
    wngTFields = wngTFields + 1
    IF wngTFields > UBOUND(wngTFName) THEN
        REDIM _PRESERVE wngTFName(1 TO wngTFields * 2) AS STRING
        REDIM _PRESERVE wngTFVal(1 TO wngTFields * 2) AS STRING
    END IF
    wngTFName(wngTFields) = name: wngTFVal(wngTFields) = value
    wngTRowLast(wngTRows) = wngTFields
END SUB

' One row of list for each item of an array; {{.}} is the item:
'   TemplateList "tags", tags$()       {{#each tags}}<b>{{.}}</b>{{/each}}
SUB TemplateList (list AS STRING, items() AS STRING)
    DIM i AS LONG
    FOR i = LBOUND(items) TO UBOUND(items)
        TemplateRow list
        TemplateField ".", items(i)
    NEXT
END SUB

' Forgets every value and list. webnest does it when a request starts, so the
' values of one request never show in the answer to another.
SUB TemplateClear
    wngTVals = 0: wngTRows = 0: wngTFields = 0: wngTLists = 0: wngTListNow = 0
END SUB

'-------------------------------------------------------------------------------
' Pages
'-------------------------------------------------------------------------------

' The page of template file (in the folder of TemplateFolder), in the
' layout when there is one; "" when the file is not there.
FUNCTION Template$ (file AS STRING)
    DIM f AS LONG, page AS STRING, l AS LONG
    IF wngTNoCache THEN wngTN = 0: wngTFiles = 0
    wngTDepth = 0
    f = wnTLoad(file)
    IF f = 0 THEN Template$ = "": EXIT FUNCTION
    page = wnTRender$(wngTFirst(f), wngTLast(f), 0, 0)
    IF wngTLayout <> "" THEN
        l = wnTLoad(wngTLayout)
        IF l THEN
            TemplateSet "content", page
            page = wnTRender$(wngTFirst(l), wngTLast(l), 0, 0)
        END IF
    END IF
    Template$ = page
END FUNCTION

' The page of a template in text: TemplateText("<b>{{name}}</b>"). No layout.
FUNCTION TemplateText$ (text AS STRING)
    DIM keepN AS LONG, keepF AS LONG, first AS LONG
    IF wngTNoCache THEN wngTN = 0: wngTFiles = 0
    wngTDepth = 0
    keepN = wngTN: keepF = wngTFiles
    first = wngTN + 1
    wnTParse text
    TemplateText$ = wnTRender$(first, wngTN, 0, 0)
    ' its parts are not kept, unless a partial was read after them
    IF wngTFiles = keepF THEN wngTN = keepN
END FUNCTION

' The folder of the template files and partials (the current folder before).
SUB TemplateFolder (folder AS STRING)
    wngTFolder = folder
    DO WHILE LEN(wngTFolder) > 1 AND (RIGHT$(wngTFolder, 1) = "/" OR RIGHT$(wngTFolder, 1) = "\")
        wngTFolder = LEFT$(wngTFolder, LEN(wngTFolder) - 1)
    LOOP
END SUB

' A template file that wraps every page of Template: {{{content}}} in it is
' the page. TemplateLayout "" for none.
SUB TemplateLayout (file AS STRING)
    wngTLayout = file
END SUB

' Files are read once and kept (on is the default). TemplateCache 0 reads
' them again for every page: for changing templates while the server runs.
SUB TemplateCache (OPTIONAL keep AS LONG = -1)
    wngTNoCache = NOT keep
    wngTN = 0: wngTFiles = 0
END SUB

'-------------------------------------------------------------------------------
' The module's own
'-------------------------------------------------------------------------------

' The number of file in the files read, reading and parsing it the first
' time; 0 when it is not there or cannot be read.
FUNCTION wnTLoad& (file AS STRING)
    DIM i AS LONG, path AS STRING, t AS STRING
    FOR i = 1 TO wngTFiles
        IF wngTFile(i) = file THEN wnTLoad& = i: EXIT FUNCTION
    NEXT
    wnTLoad& = 0
    path = file
    IF wngTFolder <> "" AND LEFT$(file, 1) <> "/" AND LEFT$(file, 1) <> "\" AND MID$(file, 2, 1) <> ":" THEN path = wngTFolder + "/" + file
    IF NOT _FILEEXISTS(path) THEN EXIT FUNCTION
    IF NOT wnReadFile(path, t) THEN EXIT FUNCTION
    IF LEFT$(t, 3) = CHR$(239) + CHR$(187) + CHR$(191) THEN t = MID$(t, 4)
    wngTFiles = wngTFiles + 1
    IF wngTFiles > UBOUND(wngTFile) THEN
        REDIM _PRESERVE wngTFile(1 TO wngTFiles * 2) AS STRING
        REDIM _PRESERVE wngTFirst(1 TO wngTFiles * 2) AS LONG
        REDIM _PRESERVE wngTLast(1 TO wngTFiles * 2) AS LONG
    END IF
    wngTFile(wngTFiles) = file
    wngTFirst(wngTFiles) = wngTN + 1
    wnTParse t
    wngTLast(wngTFiles) = wngTN
    wnTLoad& = wngTFiles
END FUNCTION

' Reads the whole of file to data; 0 when it cannot be read (another program
' has it locked, or it may not be read), which must not stop the server.
FUNCTION wnReadFile% (file AS STRING, data AS STRING)
    DIM h AS LONG, ok AS LONG
    h = FREEFILE
    TRY
        OPEN file FOR BINARY ACCESS READ AS #h
        data = SPACE$(LOF(h))
        GET #h, , data
        ok = -1
    CATCH
        data = ""
    END TRY
    CLOSE #h
    wnReadFile% = ok
END FUNCTION

' Parses template text into parts at the end of the parts.
SUB wnTParse (text AS STRING)
    DIM p AS LONG, q AS LONG, e AS LONG, tag AS STRING, raw AS LONG
    DIM k AS LONG, kind AS LONG, nm AS STRING, sp AS LONG, ls AS LONG, ok AS LONG
    REDIM stack(1 TO 32) AS LONG, chain(1 TO 32) AS LONG ' chain: an {{else if}}, which ends with the {{#if}} before it
    DIM depth AS LONG
    p = 1
    DO WHILE p <= LEN(text)
        q = INSTR(p, text, "{{")
        IF q = 0 THEN wnTAdd wngTText, MID$(text, p): EXIT DO
        raw = (MID$(text, q + 2, 1) = "{")
        IF raw THEN e = INSTR(q + 3, text, "}}}") ELSE e = INSTR(q + 2, text, "}}")
        IF e = 0 THEN wnTAdd wngTText, MID$(text, p): EXIT DO
        IF raw THEN tag = MID$(text, q + 3, e - q - 3) ELSE tag = MID$(text, q + 2, e - q - 2)
        tag = LTRIM$(RTRIM$(tag))
        IF raw THEN e = e + 3 ELSE e = e + 2

        ' the kind of tag
        kind = wngTValue: nm = tag
        IF raw THEN
            kind = wngTRaw
        ELSEIF LEFT$(tag, 1) = "!" THEN
            kind = 0
        ELSEIF LEFT$(tag, 4) = "#if " THEN
            kind = wngTIf: nm = LTRIM$(MID$(tag, 5))
        ELSEIF LEFT$(tag, 6) = "#each " THEN
            kind = wngTEach: nm = LTRIM$(MID$(tag, 7))
        ELSEIF LEFT$(tag, 8) = "#unless " THEN
            kind = wngTIf: nm = "not " + LTRIM$(MID$(tag, 9))
        ELSEIF tag = "else" THEN
            kind = wngTElse
        ELSEIF LEFT$(tag, 8) = "else if " AND wnTInIf(depth, stack()) THEN
            kind = wngTElseIf: nm = LTRIM$(MID$(tag, 9))
        ELSEIF tag = "/if" OR tag = "/unless" THEN
            kind = wngTEndIf
        ELSEIF tag = "/each" THEN
            kind = wngTEndEach
        ELSEIF LEFT$(tag, 1) = ">" THEN
            kind = wngTPartial: nm = LTRIM$(MID$(tag, 2))
        END IF

        ' a block tag alone on its line takes the line with it
        IF kind <> wngTValue AND kind <> wngTRaw AND kind <> wngTPartial THEN
            ls = _INSTRREV(LEFT$(text, q - 1), CHR$(10)) + 1
            ok = (ls >= p)
            IF ok THEN ok = (LTRIM$(wnTNoTabs$(MID$(text, ls, q - ls))) = "")
            IF ok THEN
                sp = e
                DO WHILE MID$(text, sp, 1) = " " OR MID$(text, sp, 1) = CHR$(9)
                    sp = sp + 1
                LOOP
                IF MID$(text, sp, 1) = CHR$(13) THEN sp = sp + 1
                IF MID$(text, sp, 1) = CHR$(10) OR sp > LEN(text) THEN
                    q = ls: e = sp + 1
                END IF
            END IF
        END IF
        IF q > p THEN wnTAdd wngTText, MID$(text, p, q - p)
        p = e

        SELECT CASE kind
            CASE wngTValue, wngTRaw, wngTPartial
                wnTAdd kind, nm
            CASE wngTIf, wngTEach
                wnTAdd kind, nm
                depth = depth + 1
                IF depth > UBOUND(stack) THEN REDIM _PRESERVE stack(1 TO depth * 2) AS LONG, chain(1 TO depth * 2) AS LONG
                stack(depth) = wngTN: chain(depth) = 0
            CASE wngTElseIf
                ' the same as {{else}}{{#if}} with one {{/if}} for both
                wnTAdd wngTElse, ""
                wngTElseAt(stack(depth)) = wngTN
                wnTAdd wngTIf, nm
                depth = depth + 1
                IF depth > UBOUND(stack) THEN REDIM _PRESERVE stack(1 TO depth * 2) AS LONG, chain(1 TO depth * 2) AS LONG
                stack(depth) = wngTN: chain(depth) = -1
            CASE wngTElse
                IF depth > 0 THEN
                    IF wngTElseAt(stack(depth)) = 0 THEN
                        wnTAdd kind, ""
                        wngTElseAt(stack(depth)) = wngTN
                    END IF
                END IF
            CASE wngTEndIf, wngTEndEach
                IF depth > 0 THEN
                    k = stack(depth)
                    IF (kind = wngTEndIf AND wngTKind(k) = wngTIf) OR (kind = wngTEndEach AND wngTKind(k) = wngTEach) THEN
                        wnTAdd kind, ""
                        wngTEndAt(k) = wngTN
                        DO WHILE chain(depth)
                            depth = depth - 1
                            wnTAdd wngTEndIf, ""
                            wngTEndAt(stack(depth)) = wngTN
                        LOOP
                        depth = depth - 1
                    END IF
                END IF
        END SELECT
    LOOP
    ' blocks left open end at the end of the text
    DO WHILE depth > 0
        IF wngTKind(stack(depth)) = wngTIf THEN wnTAdd wngTEndIf, "" ELSE wnTAdd wngTEndEach, ""
        wngTEndAt(stack(depth)) = wngTN
        depth = depth - 1
    LOOP
END SUB

' -1 when the block open now is an {{#if}} that had no {{else}} yet.
FUNCTION wnTInIf% (depth AS LONG, stack() AS LONG)
    wnTInIf% = 0
    IF depth = 0 THEN EXIT FUNCTION
    wnTInIf% = (wngTKind(stack(depth)) = wngTIf AND wngTElseAt(stack(depth)) = 0)
END FUNCTION

FUNCTION wnTNoTabs$ (s AS STRING)
    DIM r AS STRING, i AS LONG
    r = s
    IF INSTR(r, CHR$(9)) = 0 THEN wnTNoTabs$ = r: EXIT FUNCTION
    FOR i = 1 TO LEN(r)
        IF MID$(r, i, 1) = CHR$(9) THEN MID$(r, i, 1) = " "
    NEXT
    wnTNoTabs$ = r
END FUNCTION

SUB wnTAdd (kind AS LONG, text AS STRING)
    wngTN = wngTN + 1
    IF wngTN > UBOUND(wngTKind) THEN
        REDIM _PRESERVE wngTKind(1 TO wngTN * 2) AS LONG
        REDIM _PRESERVE wngTStr(1 TO wngTN * 2) AS STRING
        REDIM _PRESERVE wngTElseAt(1 TO wngTN * 2) AS LONG
        REDIM _PRESERVE wngTEndAt(1 TO wngTN * 2) AS LONG
    END IF
    wngTKind(wngTN) = kind: wngTStr(wngTN) = text
    wngTElseAt(wngTN) = 0: wngTEndAt(wngTN) = 0
END SUB

' The text of parts first to last; row is the row of {{#each}} (0 outside),
' index its number in the list.
FUNCTION wnTRender$ (first AS LONG, last AS LONG, row AS LONG, index AS LONG)
    DIM i AS LONG, r AS STRING, stopAt AS LONG, e AS LONG, k AS LONG, n AS LONG, f AS LONG, keep AS LONG
    i = first
    DO WHILE i <= last
        SELECT CASE wngTKind(i)
            CASE wngTText
                r = r + wngTStr(i)
            CASE wngTValue
                IF INSTR(wngTStr(i), "|") THEN r = r + wnTFiltered$(wngTStr(i), row, index, -1) ELSE r = r + HtmlText$(wnTValue$(wngTStr(i), row, index))
            CASE wngTRaw
                IF INSTR(wngTStr(i), "|") THEN r = r + wnTFiltered$(wngTStr(i), row, index, 0) ELSE r = r + wnTValue$(wngTStr(i), row, index)
            CASE wngTIf
                e = wngTEndAt(i)
                IF wnTCond(wngTStr(i), row, index) THEN
                    stopAt = e: IF wngTElseAt(i) THEN stopAt = wngTElseAt(i)
                    r = r + wnTRender$(i + 1, stopAt - 1, row, index)
                ELSEIF wngTElseAt(i) THEN
                    r = r + wnTRender$(wngTElseAt(i) + 1, e - 1, row, index)
                END IF
                i = e
            CASE wngTEach
                e = wngTEndAt(i)
                stopAt = e: IF wngTElseAt(i) THEN stopAt = wngTElseAt(i)
                n = 0: keep = wngTCount: wngTCount = 0
                f = wnTList&(wngTStr(i))
                IF f THEN
                    wngTCount = wngTListRows(f)
                    k = wngTListFirst(f)
                    DO WHILE k
                        n = n + 1
                        r = r + wnTRender$(i + 1, stopAt - 1, k, n)
                        k = wngTRowNext(k)
                    LOOP
                END IF
                wngTCount = keep
                IF n = 0 AND wngTElseAt(i) THEN r = r + wnTRender$(wngTElseAt(i) + 1, e - 1, row, index)
                i = e
            CASE wngTPartial
                IF wngTDepth < 16 THEN
                    f = wnTLoad(wnTPartialFile$(wngTStr(i)))
                    IF f THEN
                        wngTDepth = wngTDepth + 1
                        r = r + wnTRender$(wngTFirst(f), wngTLast(f), row, index)
                        wngTDepth = wngTDepth - 1
                    END IF
                END IF
        END SELECT
        i = i + 1
    LOOP
    wnTRender$ = r
END FUNCTION

' The number of the list with this name; 0 when it has no rows.
FUNCTION wnTList& (name AS STRING)
    DIM i AS LONG
    FOR i = 1 TO wngTLists
        IF wngTList(i) = name THEN wnTList& = i: EXIT FUNCTION
    NEXT
    wnTList& = 0
END FUNCTION

' The file of a partial: header is header.html.
FUNCTION wnTPartialFile$ (name AS STRING)
    DIM b AS STRING
    b = MID$(name, _INSTRREV(name, "/") + 1)
    IF INSTR(b, ".") THEN wnTPartialFile$ = name ELSE wnTPartialFile$ = name + ".html"
END FUNCTION

' The value of name: of the row first, then of TemplateSet; @index is the
' number of the row, @count how many there are, @first, @last and @odd are 1
' or 0.
FUNCTION wnTValue$ (name AS STRING, row AS LONG, index AS LONG)
    DIM i AS LONG
    IF row THEN
        IF LEFT$(name, 1) = "@" THEN
            SELECT CASE name
                CASE "@index": wnTValue$ = LTRIM$(STR$(index)): EXIT FUNCTION
                CASE "@count": wnTValue$ = LTRIM$(STR$(wngTCount)): EXIT FUNCTION
                CASE "@first": wnTValue$ = LTRIM$(STR$(-(index = 1))): EXIT FUNCTION
                CASE "@last": wnTValue$ = LTRIM$(STR$(-(index = wngTCount))): EXIT FUNCTION
                CASE "@odd": wnTValue$ = LTRIM$(STR$(index AND 1)): EXIT FUNCTION
            END SELECT
        END IF
        FOR i = wngTRowFirst(row) TO wngTRowLast(row)
            IF wngTFName(i) = name THEN wnTValue$ = wngTFVal(i): EXIT FUNCTION
        NEXT
    END IF
    FOR i = 1 TO wngTVals
        IF wngTName(i) = name THEN wnTValue$ = wngTVal(i): EXIT FUNCTION
    NEXT
    wnTValue$ = ""
END FUNCTION

' -1 when the condition of an {{#if}} is true: a name, not and a condition, or
' two of names, numbers and "text" with == != < > <= >= between them.
FUNCTION wnTCond% (expr AS STRING, row AS LONG, index AS LONG)
    DIM p AS LONG, c AS STRING, op AS STRING, a AS STRING, b AS STRING, d AS LONG, inText AS LONG
    wnTCond% = 0
    IF wnTHas(expr, row) THEN wnTCond% = wnTTrue(expr, row): EXIT FUNCTION
    IF LEFT$(expr, 1) = "@" AND INSTR(expr, " ") = 0 THEN
        a = wnTValue$(expr, row, index)
        wnTCond% = (a <> "" AND a <> "0"): EXIT FUNCTION
    END IF
    IF LEFT$(expr, 4) = "not " THEN wnTCond% = NOT wnTCond(LTRIM$(MID$(expr, 5)), row, index): EXIT FUNCTION
    FOR p = 1 TO LEN(expr)
        c = MID$(expr, p, 1)
        IF c = CHR$(34) THEN
            inText = NOT inText
        ELSEIF c = " " AND NOT inText THEN
            op = MID$(expr, p + 1, INSTR(p + 1, expr + " ", " ") - p - 1)
            IF op <> "" AND INSTR("|==|!=|<|>|<=|>=|", "|" + op + "|") > 0 THEN EXIT FOR
        END IF
    NEXT
    IF p > LEN(expr) THEN EXIT FUNCTION ' a name with no value
    a = wnTOperand$(LEFT$(expr, p - 1), row, index)
    b = wnTOperand$(MID$(expr, p + 1 + LEN(op)), row, index)
    IF wnIsNumber(LTRIM$(RTRIM$(a))) AND wnIsNumber(LTRIM$(RTRIM$(b))) THEN
        d = SGN(VAL(a) - VAL(b))
    ELSE
        IF a < b THEN d = -1
        IF a > b THEN d = 1
    END IF
    SELECT CASE op
        CASE "==": wnTCond% = (d = 0)
        CASE "!=": wnTCond% = (d <> 0)
        CASE "<": wnTCond% = (d < 0)
        CASE ">": wnTCond% = (d > 0)
        CASE "<=": wnTCond% = (d <= 0)
        CASE ">=": wnTCond% = (d >= 0)
    END SELECT
END FUNCTION

' One side of a condition: "text", a number, or the value of a name.
FUNCTION wnTOperand$ (text AS STRING, row AS LONG, index AS LONG)
    DIM t AS STRING
    t = LTRIM$(RTRIM$(text))
    IF LEN(t) >= 2 AND LEFT$(t, 1) = CHR$(34) AND RIGHT$(t, 1) = CHR$(34) THEN
        wnTOperand$ = MID$(t, 2, LEN(t) - 2)
    ELSEIF wnIsNumber(t) THEN
        wnTOperand$ = t
    ELSE
        wnTOperand$ = wnTValue$(t, row, index)
    END IF
END FUNCTION

' -1 when there is a value or a list with just this name.
FUNCTION wnTHas% (name AS STRING, row AS LONG)
    DIM i AS LONG
    wnTHas% = -1
    IF row THEN
        FOR i = wngTRowFirst(row) TO wngTRowLast(row)
            IF wngTFName(i) = name THEN EXIT FUNCTION
        NEXT
    END IF
    FOR i = 1 TO wngTVals
        IF wngTName(i) = name THEN EXIT FUNCTION
    NEXT
    wnTHas% = (wnTList&(name) > 0)
END FUNCTION

' The value of a name and the filters after it: price | number:2. Safe for
' HTML when esc is -1.
FUNCTION wnTFiltered$ (tag AS STRING, row AS LONG, index AS LONG, esc AS LONG)
    DIM v AS STRING, p AS LONG, q AS LONG, f AS STRING, a AS STRING, c AS LONG, done AS LONG
    IF wnTHas(tag, row) THEN
        ' a name that has a | itself
        v = wnTValue$(tag, row, index)
    ELSE
        p = INSTR(tag, "|")
        v = wnTValue$(RTRIM$(LEFT$(tag, p - 1)), row, index)
        DO WHILE p > 0
            q = INSTR(p + 1, tag, "|")
            IF q THEN f = MID$(tag, p + 1, q - p - 1) ELSE f = MID$(tag, p + 1)
            f = LTRIM$(RTRIM$(f)): p = q
            c = INSTR(f + ":", ":")
            a = LTRIM$(MID$(f, c + 1))
            IF LEN(a) >= 2 AND LEFT$(a, 1) = CHR$(34) AND RIGHT$(a, 1) = CHR$(34) THEN a = MID$(a, 2, LEN(a) - 2)
            SELECT CASE LCASE$(RTRIM$(LEFT$(f, c - 1)))
                CASE "upper": v = UCASE$(v)
                CASE "lower": v = LCASE$(v)
                CASE "trim": v = LTRIM$(RTRIM$(v))
                CASE "default": IF v = "" THEN v = a
                CASE "length": v = LTRIM$(STR$(wnLetters&(v)))
                CASE "truncate": IF wnIsNumber(a) THEN v = wnTCut$(v, VAL(a))
                CASE "number": IF wnIsNumber(a) THEN v = wnTNumber$(v, VAL(a)) ELSE v = wnTNumber$(v, 0)
                CASE "url": v = UrlEncode$(v)
                CASE "json": v = wnTJson$(v)
                CASE "lines"
                    ' the lines as HTML lines: made safe here, so not again
                    IF esc AND NOT done THEN v = HtmlText$(v): done = -1
                    v = wnTLines$(v)
            END SELECT
        LOOP
    END IF
    IF esc AND NOT done THEN v = HtmlText$(v)
    wnTFiltered$ = v
END FUNCTION

' The first count characters of s, with ... when that is not all. Thai vowels
' and tone marks above and below stay with their letter.
FUNCTION wnTCut$ (s AS STRING, count AS LONG)
    DIM i AS LONG, n AS LONG, a AS LONG, b AS LONG
    wnTCut$ = s
    FOR i = 1 TO LEN(s)
        a = ASC(s, i)
        IF (a AND 192) <> 128 THEN
            n = n + 1
            IF n > count THEN
                b = 0
                IF a = 224 AND i + 2 <= LEN(s) THEN b = ASC(s, i + 1) * 256& + ASC(s, i + 2)
                ' U+0E31, U+0E34 to U+0E3A, U+0E47 to U+0E4E
                IF NOT (b = &HB8B1& OR (b >= &HB8B4& AND b <= &HB8BA&) OR (b >= &HB987& AND b <= &HB98E&)) THEN
                    wnTCut$ = LEFT$(s, i - 1) + CHR$(226) + CHR$(128) + CHR$(166)
                    EXIT FUNCTION
                END IF
            END IF
        END IF
    NEXT
END FUNCTION

' v with commas and places decimals: 1234.5 is 1,234.50. Other text stays.
FUNCTION wnTNumber$ (v AS STRING, places AS LONG)
    DIM t AS STRING, w AS STRING, f AS STRING, p AS LONG, i AS LONG, minus AS LONG, r AS STRING, n AS LONG, up AS LONG
    t = LTRIM$(RTRIM$(v))
    IF NOT wnIsNumber(t) THEN wnTNumber$ = v: EXIT FUNCTION
    n = places: IF n < 0 THEN n = 0
    IF n > 20 THEN n = 20
    IF LEFT$(t, 1) = "-" THEN minus = -1
    IF LEFT$(t, 1) = "-" OR LEFT$(t, 1) = "+" THEN t = MID$(t, 2)
    p = INSTR(t + ".", ".")
    w = LEFT$(t, p - 1): f = MID$(t, p + 1) + STRING$(n + 1, "0")
    ' rounded in the digits themselves, so 1.005 is 1.01
    up = (ASC(f, n + 1) >= 53)
    t = "0" + w + LEFT$(f, n)
    FOR i = LEN(t) TO 1 STEP -1
        IF NOT up THEN EXIT FOR
        IF MID$(t, i, 1) = "9" THEN MID$(t, i, 1) = "0" ELSE MID$(t, i, 1) = CHR$(ASC(t, i) + 1): up = 0
    NEXT
    w = LEFT$(t, LEN(t) - n): f = RIGHT$(t, n)
    DO WHILE LEN(w) > 1 AND LEFT$(w, 1) = "0"
        w = MID$(w, 2)
    LOOP
    FOR i = 1 TO LEN(w)
        IF i > 1 AND (LEN(w) - i + 1) MOD 3 = 0 THEN r = r + ","
        r = r + MID$(w, i, 1)
    NEXT
    IF n THEN r = r + "." + f
    IF minus THEN
        FOR i = 1 TO LEN(r)
            IF INSTR("123456789", MID$(r, i, 1)) THEN r = "-" + r: EXIT FOR
        NEXT
    END IF
    wnTNumber$ = r
END FUNCTION

' s as a string of JavaScript or JSON that may stand inside <script>: < > and
' & are written as \u003c, and so on.
FUNCTION wnTJson$ (s AS STRING)
    DIM r AS STRING, i AS LONG, a AS LONG
    FOR i = 1 TO LEN(s)
        a = ASC(s, i)
        SELECT CASE a
            CASE 34, 92: r = r + "\" + CHR$(a)
            CASE 0 TO 31, 38, 39, 60, 62, 127: r = r + "\u00" + LCASE$(RIGHT$("0" + HEX$(a), 2))
            CASE ELSE: r = r + CHR$(a)
        END SELECT
    NEXT
    wnTJson$ = CHR$(34) + r + CHR$(34)
END FUNCTION

' s with <br> at its line ends.
FUNCTION wnTLines$ (s AS STRING)
    DIM r AS STRING, i AS LONG, c AS STRING
    FOR i = 1 TO LEN(s)
        c = MID$(s, i, 1)
        IF c = CHR$(10) THEN r = r + "<br>" + c ELSE IF c <> CHR$(13) THEN r = r + c
    NEXT
    wnTLines$ = r
END FUNCTION

' -1 when name is a list with rows, or a value that is not "", "0" or
' "false".
FUNCTION wnTTrue% (name AS STRING, row AS LONG)
    DIM k AS LONG, v AS STRING, found AS LONG
    wnTTrue% = 0
    IF row THEN
        FOR k = wngTRowFirst(row) TO wngTRowLast(row)
            IF wngTFName(k) = name THEN v = wngTFVal(k): found = -1: EXIT FOR
        NEXT
    END IF
    IF NOT found THEN
        FOR k = 1 TO wngTVals
            IF wngTName(k) = name THEN v = wngTVal(k): found = -1: EXIT FOR
        NEXT
    END IF
    IF NOT found THEN
        wnTTrue% = (wnTList&(name) > 0)
        EXIT FUNCTION
    END IF
    v = LCASE$(LTRIM$(RTRIM$(v)))
    IF v <> "" AND v <> "0" AND v <> "false" THEN wnTTrue% = -1
END FUNCTION
