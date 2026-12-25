# webnest

ทำเว็บเซิร์ฟเวอร์ JSON API และ WebSocket ด้วยคำสั่ง BASIC ธรรมดาของ [QBNex](https://github.com/thirawat27/QBNex)
มีเส้นทาง (route) พารามิเตอร์ query string ฟอร์ม คุกกี้ การเปลี่ยนเส้นทาง การเสิร์ฟไฟล์จากโฟลเดอร์
หน้าเว็บจากเทมเพลต Markdown ระบบล็อกอินพร้อมเซสชันและการแฮชรหัสผ่าน โทเค็น CSRF, JSON Web Token และ WebSocket
รับไฟล์อัปโหลด ตรวจฟอร์ม ส่งเหตุการณ์สดไปที่หน้าเว็บ แคช จำกัดจำนวนคำขอ และทำงานตามเวลา
เขียนด้วยภาษา QBNex ล้วน ไม่มีไลบรารีภายนอก ใช้ได้เหมือนกันบน Windows, Linux และ macOS

[English](README.md)

```basic
'$IMPORT:'webnest'
$CONSOLE:ONLY

Web 8080
DO WHILE WebOpen
    IF Route("GET", "/") THEN ReplyHtml "<h1>สวัสดีจาก QBNex</h1>"
    IF Route("GET", "/hello/:name") THEN Reply "สวัสดีคุณ " + Param("name")
LOOP
SYSTEM
```

ครบทั้งเว็บเซิร์ฟเวอร์แล้ว เปิด <http://localhost:8080/hello/Ann> ในเบราว์เซอร์ได้เลย ลูปทำงานหนึ่งรอบต่อหนึ่งคำขอ
และ `Route` ตัวแรกที่ตรงจะเป็นตัวตอบ คำขอที่ไม่มี route ไหนตอบจะได้ `404 Not Found` เอง
ไม่มี callback ไม่มีแฮนเดิล ไม่ต้องตั้งค่าอะไรก่อน

## ติดตั้ง

```sh
qbit install webnest          # จากทะเบียนกลาง
qbit install ./webnest        # หรือจากสำเนาของ repo นี้
```

`qbit update webnest` อัปเดตเป็นรุ่นใหม่ ดู package อื่นได้ที่ [ทะเบียนของ qbit](https://github.com/thirawat27/qbit-registry)

## Showcase

<table align="center">
  <tr>
    <td width="50%" align="center"><a href="docs/images/post.png"><img src="docs/images/post.png" width="100%" alt="A post of the blog"></a><br><b><a href="examples/blog.bas">blog</a></b><br>Markdown และเทมเพลต</td>
    <td width="50%" align="center"><a href="docs/images/new.png"><img src="docs/images/new.png" width="100%" alt="Writing a post after the login"></a><br><b><a href="examples/blog.bas">blog: เขียนโพสต์</a></b><br>ล็อกอิน เซสชัน และโทเค็น CSRF</td>
  </tr>
  <tr>
    <td width="50%" align="center"><a href="docs/images/chat.png"><img src="docs/images/chat.png" width="100%" alt="Two people in the chat"></a><br><b><a href="examples/chat.bas">chat</a></b><br>WebSocket: ทุกคนเห็นข้อความทันที</td>
  </tr>
</table>

## ตัวอย่าง

| | |
|---|---|
| [hello](examples/hello.bas) | เซิร์ฟเวอร์ที่เล็กที่สุด มีหน้าเว็บกับ route ที่รับพารามิเตอร์ |
| [todo](examples/todo.bas) | JSON API (GET, POST) ที่เก็บข้อมูลในฐานข้อมูล หน้าเว็บที่สร้างจากข้อมูล และไฟล์ในโฟลเดอร์ [public](examples/public) ต้องติดตั้ง `qbit install tuplewood` ด้วย |
| [guestbook](examples/guestbook.bas) | ฟอร์มที่ส่งด้วย POST เปลี่ยนเส้นทางหลังส่ง และจำชื่อด้วยคุกกี้ |
| [blog](examples/blog.bas) | บล็อกที่เขียนโพสต์ด้วย Markdown หน้าเว็บจากเทมเพลตในโฟลเดอร์ [views](examples/views) ล็อกอินด้วยเซสชันและโทเค็น CSRF และ API ที่ใช้ JSON Web Token ต้องติดตั้ง `qbit install tuplewood` ด้วย |
| [shelf](examples/shelf.bas) | ชั้นวางไฟล์ ส่งไฟล์จากมือถือหรือคอมพิวเตอร์แล้วไปหยิบที่อีกเครื่อง มีการอัปโหลด การตรวจฟอร์ม เหตุการณ์ที่ทำให้ไฟล์ใหม่ขึ้นทันที การจำกัดคำขอ และงานเก็บกวาดตามเวลา ต้องติดตั้ง `qbit install clockwork tuplewood` ด้วย |
| [chat](examples/chat.bas) | ห้องแชตในเบราว์เซอร์ผ่าน WebSocket |

```sh
cd examples
qb run todo.bas
curl -d "text=ซื้อนม" http://localhost:8080/api/todos
curl http://localhost:8080/api/todos
```

## Route

```basic
IF Route("GET", "/") THEN ...
IF Route("GET", "/users/:id") THEN Reply "ผู้ใช้ " + Param("id")
IF Route("POST", "/users/:id/photos") THEN ...
IF Route("*", "/files/*") THEN Reply "คุณขอ " + Param("*")
```

`Route(method$, pattern$)` เป็น -1 เมื่อคำขอใช้ method นั้น path ตรงกับรูปแบบ และยังไม่มีใครตอบ
ดังนั้น route แรกที่ตรงจะชนะ ในรูปแบบ `:name` รับหนึ่งช่วงของ path ส่วน `*` ท้ายสุดรับที่เหลือทั้งหมด
method ได้แก่ `GET`, `POST`, `PUT`, `PATCH`, `DELETE` หรือ `*` คือทุกแบบ `GET` รับคำขอ `HEAD` ด้วย
และ `/` ท้าย path จะมีหรือไม่มีก็ได้

## คำขอ

| | |
|---|---|
| `Param("id")` | ค่าที่ `:id` (หรือ `*`) ของ route รับมา ถอดรหัสแล้ว |
| `QueryField("q", [ค่าถ้าไม่มี$])` | `/search?q=แมว` ได้ `"แมว"` |
| `FormField("name", [ค่าถ้าไม่มี$])` | ช่องของฟอร์มที่ส่งด้วย POST |
| `NumberOf(text$, [ค่าถ้าไม่ใช่ตัวเลข], [ต่ำสุด], [สูงสุด])` | แปลงข้อความเป็นตัวเลขโดยไม่มีวันเกิดข้อผิดพลาด |
| `RequestBody` | เนื้อหาตามที่ส่งมา: JSON ข้อความ หรือไบต์ |
| `RequestHeader("User-Agent")` | header ตัวพิมพ์เล็กใหญ่แบบไหนก็ได้ |
| `Cookie("theme")` | คุกกี้ที่เบราว์เซอร์ส่งมา |
| `RequestMethod`, `RequestPath`, `QueryString`, `ClientAddress` | ข้อมูลอื่นของคำขอ |

ใครจะส่งอะไรมาในคำขอก็ได้ จึงควรตรวจข้อความก่อนใช้ `VAL` เพราะ `&H` ที่ตามด้วยเลขฐานสิบหก 17 หลัก
ทำให้เกิดข้อผิดพลาด Overflow และโปรแกรมจะหยุดทำงาน ใช้ `NumberOf` แทนได้เลยโดยไม่ต้องตรวจเอง

`RouteGroup("/api")` รวม route ที่อยู่ใต้ path เดียวกัน ถ้าทำ API ให้โปรแกรมอื่นเรียก ใช้โมดูล `webnest_api`:
`RequestJson("user.name")` อ่านค่าหนึ่งใน JSON ที่ส่งมา `BasicLogin` กับ `BearerToken` อ่านการล็อกอินแบบ HTTP
และ `RequestLanguage("en, th")` บอกว่าผู้เยี่ยมชมอยากอ่านภาษาไหน

## ฟอร์มและไฟล์

```basic
'$IMPORT:'webnest_forms'
Web 8080
DO WHILE WebOpen
    IF Route("POST", "/photos") THEN GetPhoto
LOOP

SUB GetPhoto
    CheckForm "email", "required|email"
    CheckForm "note", "max:200"
    IF NOT CheckOk THEN
        ReplyStatus 422, CheckError()
    ELSEIF UploadSave("photo", "photos/") THEN
        FlashAdd "ขอบคุณครับ": Redirect "/"
    END IF
END SUB
```

`webnest_forms` นำเข้า `webnest` มาให้ด้วย เช่นเดียวกับ `webnest_api` และ `webnest_live`

ฟอร์มที่มี `enctype="multipart/form-data"` ส่งไฟล์มาได้ ดูข้อมูลของไฟล์ด้วย `UploadCount`, `UploadName`,
`UploadType`, `UploadSize` และ `UploadData` ชื่อไฟล์ถูกทำให้ปลอดภัยแล้ว จึงไม่มีใครเขียนไฟล์ออกนอกโฟลเดอร์ได้
กฎที่ใช้ตรวจมี `required`, `min`, `max`, `number`, `integer`, `atleast`, `atmost`, `email`, `url`, `date`,
`in` และ `same` ถ้าอยากได้ข้อความแจ้งเป็นภาษาไทยให้ใช้ `CheckLanguage "th"` ส่วน `FlashAdd` ฝากข้อความไว้แสดงในหน้าถัดไป
(`FlashNext`, `TemplateFlash`) และ `Pager` กับ `PagerLinks` แบ่งรายการยาวๆ ออกเป็นหน้า

## คำตอบ

```basic
Reply "ข้อความธรรมดา"                       ' 200, text/plain
ReplyPage "ร้านค้า", "<h1>หน้าเว็บ</h1>"    ' ทั้งหน้า: ชื่อหน้า UTF-8 พอดีกับจอมือถือ
ReplyHtml "<h1>หน้าเว็บ</h1>"               ' ส่งเท่าที่เขียน เป็น text/html
ReplyJson "{" + JsonPair("ok", "true") + "}"
ReplyFile "report.pdf"                    ' ชนิดไฟล์ดูจากนามสกุล
ReplyStatus 404                           ' หรือ ReplyStatus 403, "สมาชิกเท่านั้น"
Redirect "/login"                         ' 303 หรือ Redirect "/new", 301

SetStatus 201                             ' ใช้กับ Reply ถัดไป
SetHeader "Cache-Control", "no-store"
SetCookie "theme", "dark", 3600           ' หน่วยวินาที ใส่ -1 เพื่อลบ
```

ข้อความส่งเป็น UTF-8 ภาษาไทยและภาษาอื่นจึงใช้ได้ตามที่เขียน

## หน้าเว็บที่อัปเดตเอง

```basic
'$IMPORT:'webnest_live'
WebTimer "clock", 1
Web 8080
DO WHILE WebOpen
    IF Route("GET", "/time") THEN ReplyEvents           ' new EventSource("/time") ในหน้าเว็บ
    IF TimerDue("clock") THEN EventBroadcast TIME$
LOOP
```

`ReplyEvents` เปิดคำตอบค้างไว้เพื่อส่งเหตุการณ์ ส่วน `ReplyStream` ใช้ส่งข้อความยาวทีละท่อน (`StreamSend`, `StreamEnd`)
`WebTimer` ทำให้ลูปได้ทำงานหนึ่งรอบทุกกี่วินาทีตามที่ตั้ง ถ้าต้องการแบบ "ทุกคืนตีสอง" ให้ใช้โมดูล `webnest_jobs`
ซึ่งนำกฎเวลาของ [clockwork](https://github.com/thirawat27/clockwork) มาใช้ในลูปเดียวกัน

```basic
'$IMPORT:'webnest_jobs'
WebJob "backup", "daily 02:00"
Web 8080
DO WHILE WebOpen
    IF WebJobDue("backup") THEN MakeBackup
    IF Route("GET", "/") THEN Reply NextRun("backup")
LOOP
```

## เมื่อเปิดให้คนอื่นใช้

```basic
WebSecure                          ' header ที่สั่งเบราว์เซอร์: ห้ามฝังหน้าในเว็บอื่น ห้ามเดาชนิดไฟล์
WebGzip                            ' บีบอัดข้อความก่อนส่ง
WebLimit 100, 60                   ' เครื่องละ 100 คำขอต่อนาที เกินแล้วได้ 429
WebCors "https://app.example.com"  ' ให้สคริปต์ของเว็บนั้นเรียก API นี้ได้
WebHealth: WebMetrics              ' /health และ /metrics สำหรับ Prometheus
WebLog "access.log"                ' บันทึกคำขอละหนึ่งบรรทัด
WebErrorPage 404, "views/404.html" ' หน้าของคุณเอง ใส่ {{status}} กับ {{message}} ได้
```

ไฟล์ถูกส่งพร้อม `ETag` ถ้าไม่มีอะไรเปลี่ยนจะตอบ `304` และขอเฉพาะบางช่วงได้ (`Range`) จึงเลื่อนดูวิดีโอได้
ถ้าเป็นไฟล์ใหญ่จะอ่านจากดิสก์เฉพาะช่วงที่ขอ
หน้าเว็บทำแบบเดียวกันได้ด้วย `NotModified(version$)` ส่วน `WebShutdown` ปิดเซิร์ฟเวอร์หลังส่งคำตอบที่ค้างอยู่ครบแล้ว
ถ้าอยู่หลัง proxy ให้ใช้ `WebProxy` เพื่อให้ `ClientAddress` เป็นที่อยู่จริงของผู้ใช้

## เสิร์ฟไฟล์จากโฟลเดอร์

```basic
WebFiles "/", "public"            ' public/style.css คือ /style.css
WebFiles "/static", "assets"      ' assets/logo.png คือ /static/logo.png
```

คำขอ `GET` ที่ไม่มี route ไหนตอบจะไปหาในโฟลเดอร์นี้ ถ้าเป็นโฟลเดอร์จะได้ `index.html` ข้างใน
และ path ที่มี `..` จะถูกปฏิเสธ

## ตัวช่วยจัดการข้อความ

`HtmlText(s$)` ทำให้ข้อความปลอดภัยเมื่อใส่ใน HTML ส่วน `JsonText(s$)` สร้างสตริง JSON และ
`JsonField(name$, text$)` สร้าง `"name": "text"` หนึ่งคู่ของออบเจกต์ ถ้าค่าเป็นตัวเลข `true` หรือ JSON อื่น
ใช้ `JsonPair(name$, value$)` และ `JsonList("a, b")` สร้างอาร์เรย์ของข้อความ นอกจากนี้มี `UrlEncode`, `UrlDecode`,
`MimeType(file$)` และ `StatusText(404)` โปรแกรมที่ใช้แค่ส่วนนี้ เช่น บอต ให้นำเข้า `webnest_text` แทนเซิร์ฟเวอร์ทั้งตัว
ถ้าจะอ่าน JSON ที่ไม่ได้มาจากคำขอ ใช้โมดูล `json` ของ QBNex: `'$IMPORT:'json'`

## หน้าเว็บจากเทมเพลต

```basic
TemplateFolder "views"                    ' โฟลเดอร์ของไฟล์เทมเพลต
TemplateLayout "layout.html"              ' หน้าที่ห่อทุกหน้า: {{{content}}} คือเนื้อหน้า
TemplateSet "title", "บล็อกของฉัน"
FOR i = 1 TO count
    TemplateRow "posts"                   ' เพิ่มแถวใหม่ในรายการ posts
    TemplateField "title", title$(i)      ' ค่าของแถวนั้น
NEXT
ReplyTemplate "home.html"                 ' หรือ page$ = Template("home.html")
```

และ `views/home.html`:

```html
{{> header}}
<h1>{{title}}</h1>
{{#each posts}}
  <p>{{@index}}. {{title}}</p>
{{else}}
  <p>ยังไม่มีโพสต์</p>
{{/each}}
{{#if user}}<a href="/logout">ออกจากระบบ</a>{{else}}<a href="/login">เข้าสู่ระบบ</a>{{/if}}
```

| | |
|---|---|
| `{{name}}` | ค่าที่ทำให้ปลอดภัยสำหรับ HTML แล้ว (`<` กลายเป็น `&lt;`) |
| `{{{name}}}` | ค่าตามที่เป็น ใช้กับ HTML ที่โปรแกรมสร้างเอง เช่น `MarkdownHtml` หรือ `CsrfField` |
| `{{#if name}}` ... `{{else}}` ... `{{/if}}` | เมื่อค่าไม่ใช่ `""`, `0` หรือ `false` หรือเมื่อรายการมีแถว |
| `{{#each list}}` ... `{{else}}` ... `{{/each}}` | ทำซ้ำทีละแถว ข้างในนั้น `{{name}}` หาในค่าของแถวก่อน และ `{{@index}}` คือลำดับแถว |
| `{{#if price > 100}}` ... `{{else if new}}` ..., `{{#unless name}}` | เปรียบเทียบ (`==`, `!=`, `<`, `>`, `<=`, `>=`, `not`) เพิ่มเงื่อนไข และเงื่อนไขกลับด้าน |
| `{{name \| upper}}` | ฟิลเตอร์: `upper`, `lower`, `trim`, `default:"ไม่มี"`, `length`, `truncate:20`, `number:2`, `url`, `json`, `lines` |
| `{{> header}}` | ใส่ไฟล์ `header.html` ในโฟลเดอร์เดียวกัน |
| `{{! หมายเหตุ }}` | ไม่แสดงอะไร |

`TemplateList "tags", tags$()` สร้างหนึ่งแถวต่อสมาชิกหนึ่งตัวของอาร์เรย์ (`{{.}}` คือสมาชิกนั้น)
`TemplateText(text$)` ใช้เทมเพลตที่อยู่ในสตริง ไฟล์จะถูกอ่านและแยกส่วนครั้งเดียวแล้วเก็บไว้
ถ้าจะแก้เทมเพลตขณะเซิร์ฟเวอร์ทำงานให้ใช้ `TemplateCache 0` ค่าทั้งหมดจะถูกล้างเมื่อเริ่มคำขอใหม่
ค่าของผู้ใช้คนหนึ่งจึงไม่มีทางไปโผล่ในหน้าของอีกคน บรรทัดที่มีแค่แท็กบล็อก (`{{#each}}`, `{{/if}}` ...) จะไม่ทิ้งบรรทัดว่างไว้

## Markdown

```basic
ReplyHtml MarkdownHtml(text$)
```

รองรับหัวข้อ ย่อหน้า `*ตัวเอียง*` `**ตัวหนา**` `~~ขีดฆ่า~~` โค้ดในบรรทัด บล็อกโค้ดแบบรั้วและแบบย่อหน้า
(` ```basic ` ได้ `class="language-basic"`) ลิงก์ รูปภาพ รายการ (ซ้อนกันได้ มีเลขได้) ข้อความอ้างอิง ตาราง
(จัดแนวด้วย `:---:`) เส้นคั่น และการขึ้นบรรทัด ตามแบบ [CommonMark](https://commonmark.org) และ GitHub
HTML ในข้อความจะแสดงเป็นตัวอักษร และลิงก์ไปที่ `javascript:` หรือแบบอื่นที่อันตรายจะไม่ถูกสร้าง
จึงแสดงโพสต์จากผู้เยี่ยมชมได้อย่างปลอดภัย ถ้าเป็นข้อความที่ไว้ใจได้ใช้ `MarkdownHtml(text$, -1)` เพื่อให้ HTML ผ่านไปได้
ภาษาไทยและข้อความ UTF-8 อื่นผ่านไปตามเดิม โมดูล `webnest_markdown` นำเข้าแยกเดี่ยวได้

## ล็อกอินและความปลอดภัย

```basic
stored$ = PasswordHash(password$)                  ' เก็บค่านี้ ห้ามเก็บรหัสผ่านตรงๆ
IF PasswordCheck(typed$, stored$) THEN             ' ตอนล็อกอิน
    SessionRenew                                   ' เปลี่ยนรหัสเซสชันใหม่หลังล็อกอิน
    SessionSet "user", name$
END IF
IF SessionGet("user") = "" THEN Redirect "/login"  ' หน้าเฉพาะสมาชิก
SessionEnd                                         ' ออกจากระบบ
```

| | |
|---|---|
| `PasswordHash(password$, [rounds])` | PBKDF2-HMAC-SHA256 กับ salt แบบสุ่ม เก็บเป็นสตริงเดียว: `pbkdf2-sha256$100000$salt$hash` ใช้เวลาไม่ถึงหนึ่งวินาทีที่ 100000 รอบ |
| `PasswordCheck(password$, stored$)` | -1 เมื่อรหัสผ่านตรงกับที่เก็บไว้ |
| `SessionStart`, `SessionGet(name$)`, `SessionSet name$, value$`, `SessionEnd`, `SessionRenew` | ค่าที่เก็บบนเซิร์ฟเวอร์แยกตามเบราว์เซอร์ เบราว์เซอร์มีแค่รหัสสุ่มในคุกกี้ที่ลงลายเซ็นไว้ `SessionMaxAge seconds` (ค่าเริ่มต้นคือไม่ได้ใช้หนึ่งวัน) |
| `CsrfField`, `CsrfCheck` | ช่องซ่อนที่มีโทเค็นของเซสชันสำหรับฟอร์ม และการตรวจโทเค็นนั้นตอน POST (รับจาก header `X-CSRF-Token` ได้ด้วย) |
| `SetSignedCookie name$, value$, [maxAge]`, `SignedCookie(name$)` | คุกกี้ที่ไม่มีใครแก้ได้ `SignedCookie` ให้ `""` ถ้าถูกแก้หรือหมดอายุ |
| `WebSecret key$` | กุญแจของลายเซ็น ถ้าไม่ตั้งจะสุ่มใหม่ทุกครั้งที่รันโปรแกรม |
| `JwtMake(claims$, secret$, [seconds])`, `JwtCheck(token$, secret$)`, `JwtClaim(token$, name$)` | JSON Web Token ลงลายเซ็นแบบ HS256 พร้อม `exp` หลัง `seconds` วินาที (0 คือไม่หมดอายุ) |
| `HmacSha256(key$, text$)`, `Pbkdf2Sha256(...)`, `SafeEqual(a$, b$)` | ส่วนประกอบ: HMAC, PBKDF2 และการเปรียบเทียบที่ใช้เวลาเท่ากันไม่ว่าต่างกันตรงไหน |
| `RandomToken([bytes])`, `RandomBytes(count)`, `Uuid` | ค่าสุ่มจากตัวสุ่มของระบบ (`BCryptGenRandom` บน Windows, `/dev/urandom` บนระบบอื่น) |

ฟอร์มที่มีโทเค็น:

```basic
IF Route("GET", "/new") THEN TemplateSet "csrf", CsrfField: ReplyTemplate "new.html"   ' ใส่ {{{csrf}}} ในฟอร์ม
IF Route("POST", "/new") THEN
    IF NOT CsrfCheck THEN ReplyStatus 403 ELSE ...
END IF
```

## WebSocket

```basic
WebSocketRoute "/chat"
DO WHILE WebOpen
    IF Route("GET", "/") THEN ReplyHtml page$
    IF SocketOpened("/chat") THEN SocketSend SocketId, "ยินดีต้อนรับ"
    IF SocketMessage("/chat") THEN SocketBroadcast SocketText, "/chat"
    IF SocketClosed("/chat") THEN PRINT "ซ็อกเก็ต"; SocketId; "ปิดแล้ว:"; SocketCloseCode
LOOP
```

คำขอที่ขอเปิด WebSocket ไปยัง path ของ `WebSocketRoute` จะได้คำตอบ `101` และการเชื่อมต่อจะเปิดค้างไว้
เหตุการณ์ของมันเข้ามาในลูปเดียวกับคำขอ: `SocketOpened`, `SocketMessage` และ `SocketClosed`
(ใส่รูปแบบ path ได้ และใช้ `:name` ได้) พร้อม `SocketId`, `SocketText`, `SocketBinary` และ `SocketPath`
ขณะที่ `SocketOpened` เป็น -1 คำขอที่เปิดซ็อกเก็ตคือคำขอปัจจุบัน (`Cookie`, `QueryField`, `SessionGet` ใช้ได้)
โปรแกรมจึงปฏิเสธได้ด้วย `SocketClose`

| | |
|---|---|
| `SocketSend id, text$`, `SocketSendBinary id, bytes$` | ส่งถึงซ็อกเก็ตเดียว |
| `SocketBroadcast text$, [pattern$]` | ส่งถึงทุกซ็อกเก็ตที่เปิดอยู่ (ของ path นั้น) |
| `SocketClose id, [code], [reason$]` | ปิดซ็อกเก็ต (1000 ถ้าไม่ระบุ) |
| `SocketCount([pattern$])` | จำนวนที่เปิดอยู่ |
| `SocketJoin id, room$`, `SocketToRoom room$, text$`, `SocketLeave id` | ห้อง: ส่งข้อความถึงเฉพาะคนที่อยู่ในห้องนั้น (โมดูล `webnest_live`) |
| `SocketSet id, name$, value$`, `SocketGet(id, name$)` | ข้อมูลที่โปรแกรมอยากจำไว้กับซ็อกเก็ต (โมดูล `webnest_live`) |
| `SocketKeepAlive seconds` | ส่ง ping เพื่อหาซ็อกเก็ตที่อีกฝั่งหายไปแล้ว |
| `SocketMaxMessage bytes` | ข้อความที่ใหญ่กว่านี้ทำให้ซ็อกเก็ตถูกปิดด้วย 1009 (ค่าเริ่มต้น 1 MB) |

webnest รับเฉพาะเฟรมที่มี mask ต่อเฟรมที่แบ่งส่งให้ ตอบ ping ตรวจว่าข้อความเป็น UTF-8 และทำขั้นตอนปิดให้ครบ
หน้าเว็บของเว็บไซต์อื่นเปิดซ็อกเก็ตไม่ได้ (`Origin` ต้องตรงกับ `Host`) เว้นแต่ใช้ `WebSocketRoute "/chat", -1`
เปิดพร้อมกันได้ถึง 256 ซ็อกเก็ต

## ใช้คู่กับหน้าต่างหรืองานอื่น

`WebOpen` รอคำขอถัดไป ส่วน `WebPoll` ไม่รอเลย (`WebWait(0.01)` รอไม่เกินเวลานั้น) โปรแกรมจึงเสิร์ฟเว็บไปพร้อมกับทำงานอื่นในลูปเดียวกันได้
เช่น หน้าต่างของ [formkit](https://github.com/thirawat27/formkit)

```basic
'$IMPORT:'formkit'
'$IMPORT:'webnest'
Web 8080
Form "เซิร์ฟเวอร์", 320, 140
DO WHILE FormOpen
    IF WebPoll THEN
        IF Route("GET", "/count") THEN Reply STR$(clicks)
    END IF
    IF Button("กด") THEN clicks = clicks + 1
    Label "คำขอ:" + STR$(WebServed)
LOOP
```

## ตัวเซิร์ฟเวอร์

| | |
|---|---|
| `Web port` | เริ่มรอรับคำขอ เครื่องอื่นในเครือข่ายเข้าได้ถ้าไฟร์วอลล์ไม่กั้น |
| `DO WHILE WebOpen` ... `LOOP` | หนึ่งรอบต่อหนึ่งคำขอ จนกว่าจะเรียก `WebStop` |
| `WebPoll` | -1 ถ้ามีคำขอรออยู่ตอนนี้ ไม่รอ |
| `WebStop`, `WebShutdown` | หยุดหลังตอบคำขอปัจจุบันเสร็จ หรือหลังตอบทุกคำขอที่เริ่มแล้ว |
| `WebClose` | ปิดทุกอย่างทันที |
| `WebQuiet` | ไม่พิมพ์บรรทัดบอกคำขอบนหน้าจอ |
| `WebMaxBody bytes` | เนื้อหาที่ใหญ่กว่านี้ได้ 413 (ค่าเริ่มต้น 8 MB) |
| `WebTimeout seconds` | คำขอที่ส่งไม่ครบภายในเวลานี้ได้ 408 (ค่าเริ่มต้น 10) |
| `WebKeepAlive seconds` | การเชื่อมต่อรอคำขอถัดไปนานเท่านี้ (ค่าเริ่มต้น 5) ใส่ 0 เพื่อปิดหลังทุกคำตอบ |
| `WebPort`, `WebServed`, `Replied` | พอร์ต จำนวนคำตอบที่ส่งไปแล้ว และคำขอนี้ตอบแล้วหรือยัง |

ทุกคำสั่งและฟังก์ชันอยู่ใน [docs/reference.md](docs/reference.md)

## ทำอะไรได้และไม่ได้

webnest ใช้ HTTP/1.1 เปิดการเชื่อมต่อค้างไว้รอคำขอถัดไปเมื่ออีกฝั่งขอ เปิดการเชื่อมต่อพร้อมกันได้ถึง 64 ช่อง และ WebSocket ได้อีก 256 ช่อง
พอสำหรับเครื่องมือ แดชบอร์ด API ในเครื่อง งานโรงเรียน และเว็บไซต์เล็กๆ แต่ไม่ทำ HTTPS เอง
ถ้าจะเปิดให้คนจากอินเทอร์เน็ตเข้า ให้วางไว้หลัง proxy เช่น Caddy หรือ nginx
คุกกี้จะเป็น `Secure` เมื่อ proxy ส่ง `X-Forwarded-Proto: https` มา ซึ่ง Caddy ส่งให้เองอยู่แล้ว
เซสชันเก็บไว้ในหน่วยความจำและหายไปเมื่อโปรแกรมจบ เว้นแต่ใช้ `SessionFile "sessions.dat"` เพื่อเก็บลงไฟล์ และคำขอถูกตอบทีละคำขอ คำขอที่ช้า (เช่น `PasswordHash`) จึงทำให้คำขออื่นรอ

## การทดสอบ

`tests/cases` มีโปรแกรมที่เปิดเซิร์ฟเวอร์แล้วคุยกับมันผ่านการเชื่อมต่อจริง CI รันด้วย conformance runner ของ QBNex
บน Windows, Linux และ macOS ค่าทดสอบมาจาก RFC 4231 (HMAC), RFC 7914 (PBKDF2), RFC 7515 (JWS) และ RFC 6455 (WebSocket)
และ Markdown ตรวจเทียบกับ markdown-it บางโปรแกรมใช้ package อื่นด้วย ให้ติดตั้งก่อน: `qbit install qbtest tuplewood`

```sh
cargo run --release -p qbnex-conformance -- --qb ./qb --cases ../webnest/tests/cases
```

## สัญญาอนุญาต

MIT
