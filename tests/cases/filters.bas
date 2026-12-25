' Templates: else if, unless, comparisons, the row, filters.
'$IMPORT:'webnest_template'
$CONSOLE:ONLY
q$ = CHR$(34): lf$ = CHR$(10)

PRINT "== else if, unless"
t$ = "{{#if n == 1}}one{{else if n == 2}}two{{else if big}}big{{else}}many{{/if}}."
FOR i = 1 TO 3
    TemplateSet "n", LTRIM$(STR$(i)): PRINT TemplateText(t$);
NEXT
TemplateSet "big", "yes": PRINT TemplateText(t$)
PRINT TemplateText("{{#unless big}}small{{else}}large{{/unless}} {{#unless nothing}}none{{/unless}} {{#if not big}}no{{/if}}{{#if not nothing}}yes{{/if}}")
PRINT TemplateText("{{#if big}}{{#if nothing}}a{{else if n == 3}}b{{/if}}c{{else}}d{{/if}}e")
PRINT TemplateText("open {{#if nothing}}a{{else if n == 3}}b{{else if big}}c")
PRINT TemplateText("<p>" + lf$ + "  {{#if nothing}}" + lf$ + "a" + lf$ + "  {{else if big}}" + lf$ + "b" + lf$ + "  {{/if}}" + lf$ + "</p>")
PRINT TemplateText("[{{else if big}}] {{#each none}}x{{else if big}}y{{/each}}|")

PRINT "== comparisons"
TemplateSet "price", "9.50": TemplateSet "name", "ann lee": TemplateSet "s", "10"
c$ = "price == 9.5|price < s|price > s|s >= 10|s <= 9|name == " + q$ + "ann lee" + q$ + "|name != " + q$ + "x < y" + q$ + "|" + q$ + "b" + q$ + " > " + q$ + "a" + q$ + "|missing == " + q$ + q$ + "|s == &HA|name ==|== s|a b c"
p = 1
DO WHILE p < LEN(c$)
    e = INSTR(p, c$ + "|", "|"): x$ = MID$(c$, p, e - p): p = e + 1
    PRINT x$; ": "; TemplateText("{{#if " + x$ + "}}yes{{else}}no{{/if}}")
LOOP

PRINT "== the row"
FOR i = 1 TO 3
    TemplateRow "l": TemplateField "v", CHR$(64 + i)
    TemplateRow "m": TemplateField "w", CHR$(96 + i)
NEXT
PRINT TemplateText("{{#each l}}{{#unless @first}}, {{/unless}}{{v}}{{@index}}/{{@count}}{{#if @odd}}*{{/if}}{{#if @last}}.{{/if}}{{/each}}")
PRINT TemplateText("{{#each l}}{{#each m}}{{#if @index == 2}}{{w}}{{/if}}{{/each}}{{@count}}{{#if v == " + q$ + "B" + q$ + "}}!{{/if}} {{/each}}[{{@count}}]")

PRINT "== filters"
TemplateSet "html", "<b>" + lf$ + "a & b": TemplateSet "th", "สวัสดีครับ ก้้"
TemplateSet "js", "</script>" + q$ + "\ก" + CHR$(9)
f$ = "name | upper;name|upper|lower;missing | default:none;missing | default:" + q$ + "a: b" + q$ + ";name | default:x;th | length;th | truncate:4;th | truncate:12;th | truncate:99;name | truncate:3 | upper;html | upper;html | lines;name | url;th | truncate:1 | url;js | json;s | nosuch"
f$ = f$ + ";price | number:2;price | number;big1 | number:2;neg | number:2;tiny | number:1;name | number:2"
TemplateSet "big1", "1234567890123.999": TemplateSet "neg", "-1234.5": TemplateSet "tiny", "-0.04"
p = 1
DO WHILE p < LEN(f$)
    e = INSTR(p, f$ + ";", ";"): x$ = MID$(f$, p, e - p): p = e + 1
    PRINT x$; ": "; TemplateText("{{" + x$ + "}}")
LOOP
PRINT TemplateText("{{{html | lines}}} {{{js | json}}}")

PRINT "== names as they were"
TemplateSet "a | upper", "pipe": TemplateSet "a == b", "1"
PRINT TemplateText("{{a | upper}} {{#if a == b}}by name{{/if}}")
SYSTEM
