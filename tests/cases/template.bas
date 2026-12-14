' Templates: values, if, each, partials, the layout, the cache, and pages
' answered with ReplyTemplate.
'$IMPORT:'webnest'
$CONSOLE:ONLY
'$INCLUDE:'client.bi'
q$ = CHR$(34): lf$ = CHR$(10)

PRINT "== values"
TemplateSet "name", "Tom & " + q$ + "Jerry" + q$ + " <b>"
TemplateSet "thai", "ภาษาไทย"
PRINT TemplateText("Hi {{name}}! {{{name}}} {{ thai }} [{{missing}}] {{! not shown }}end")
TemplateSet "name", "Ann"
PRINT TemplateText("{{name}} again, {{name")
PRINT TemplateText("no tags at all")

PRINT "== if"
TemplateSet "yes", "1": TemplateSet "zero", "0": TemplateSet "off", "false": TemplateSet "empty", "": TemplateSet "minus", STR$(-1)
PRINT TemplateText("{{#if yes}}A{{/if}}{{#if zero}}B{{else}}b{{/if}}{{#if off}}C{{else}}c{{/if}}{{#if empty}}D{{/if}}{{#if nothing}}E{{else}}e{{/if}}{{#if minus}}F{{/if}}")
PRINT TemplateText("{{#if yes}}1{{#if zero}}2{{else}}3{{#if yes}}4{{/if}}{{/if}}5{{/if}}")

PRINT "== each"
FOR i = 1 TO 3
    TemplateRow "posts"
    TemplateField "title", "Post <" + LTRIM$(STR$(i)) + ">"
    IF i = 2 THEN TemplateField "star", "yes"
NEXT
DIM tags(1 TO 3) AS STRING
tags(1) = "basic": tags(2) = "web": tags(3) = "ไทย"
TemplateList "tags", tags()
PRINT TemplateText("{{#each posts}}{{@index}}.{{title}}{{#if star}}*{{/if}}({{name}}) {{/each}}")
PRINT TemplateText("{{#each tags}}[{{.}}]{{/each}} {{#each none}}x{{else}}no rows{{/each}} {{#if posts}}has posts{{/if}} {{#if none}}?{{else}}no list{{/if}}")
PRINT TemplateText("{{#each posts}}{{#each tags}}{{.}}{{/each}};{{/each}}")
PRINT TemplateText("{{#each posts}}unclosed {{title}} ")
PRINT TemplateText("{{/if}}stray{{/each}} {{else}}")

PRINT "== lines with only a block tag go"
PRINT TemplateText("<ul>" + lf$ + "  {{#each tags}}" + lf$ + "  <li>{{.}}</li>" + lf$ + "  {{/each}}" + lf$ + "</ul>")

PRINT "== files, partials and the layout"
IF NOT _DIREXISTS("wnviews") THEN MKDIR "wnviews"
WriteFile "wnviews/header.html", "<h1>{{title}}</h1>"
WriteFile "wnviews/row.html", "<li>{{title}}</li>"
WriteFile "wnviews/page.html", "{{> header}}" + lf$ + "<ul>" + lf$ + "{{#each posts}}" + lf$ + "{{> row}}" + lf$ + "{{/each}}" + lf$ + "</ul>" + lf$
WriteFile "wnviews/layout.html", CHR$(239) + CHR$(187) + CHR$(191) + "<html><title>{{title}}</title><body>" + lf$ + "{{{content}}}</body></html>"
WriteFile "wnviews/self.html", "x{{> self.html}}"
TemplateFolder "wnviews/"
TemplateSet "title", "My <blog>"
PRINT Template("page.html");
PRINT "[" + Template("missing.html") + "] "; LEN(Template("self.html"))
TemplateLayout "layout.html"
PRINT Template("page.html")
TemplateLayout ""

PRINT "== the cache"
WriteFile "wnviews/c.html", "first {{title}}"
PRINT Template("c.html")
WriteFile "wnviews/c.html", "second {{title}}"
PRINT Template("c.html")
TemplateCache 0
PRINT Template("c.html")
WriteFile "wnviews/c.html", "third {{title}}"
PRINT Template("c.html")
TemplateCache
TemplateClear
PRINT "[" + TemplateText("{{title}}{{#each posts}}x{{/each}}") + "]"

PRINT "== pages answered"
WebQuiet
Web 18104
AskGet "/page"
AskGet "/other"
AskGet "/missing"
DO
    IF WebPoll THEN
        IF Route("GET", "/page") THEN
            TemplateSet "title", "Hello"
            TemplateRow "posts": TemplateField "title", "one"
            TemplateLayout "layout.html"
            ReplyTemplate "page.html"
            TemplateLayout ""
        END IF
        ' the values of the request before are gone
        IF Route("GET", "/other") THEN ReplyHtml TemplateText("[{{title}}][{{#each posts}}x{{/each}}]")
        IF Route("GET", "/missing") THEN ReplyTemplate "nothere.html"
    END IF
LOOP UNTIL Pump
WebClose
ShowAll "content-type"

KILL "wnviews/header.html": KILL "wnviews/row.html": KILL "wnviews/page.html": KILL "wnviews/layout.html"
KILL "wnviews/self.html": KILL "wnviews/c.html": RMDIR "wnviews"
SYSTEM

SUB WriteFile (file AS STRING, text AS STRING)
    OPEN file FOR OUTPUT AS #1: PRINT #1, text;: CLOSE #1
END SUB
'$INCLUDE:'client.bm'
