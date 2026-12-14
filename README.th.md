# webnest

ทำเว็บเซิร์ฟเวอร์และ JSON API ด้วยคำสั่ง BASIC ธรรมดาของ [QBNex](https://github.com/thirawat27/QBNex)
มีเส้นทาง (route) พารามิเตอร์ query string ฟอร์ม คุกกี้ การเปลี่ยนเส้นทาง และการเสิร์ฟไฟล์จากโฟลเดอร์
เขียนด้วยภาษา QBNex ล้วน ไฟล์เดียว ไม่มีไลบรารีภายนอก ใช้ได้เหมือนกันบน Windows, Linux และ macOS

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

## ตัวอย่าง

| | |
|---|---|
| [hello](examples/hello.bas) | เซิร์ฟเวอร์ที่เล็กที่สุด มีหน้าเว็บกับ route ที่รับพารามิเตอร์ |
| [todo](examples/todo.bas) | JSON API (GET, POST) หน้าเว็บที่สร้างจากข้อมูล และไฟล์ในโฟลเดอร์ [public](examples/public) |
| [guestbook](examples/guestbook.bas) | ฟอร์มที่ส่งด้วย POST เปลี่ยนเส้นทางหลังส่ง และจำชื่อด้วยคุกกี้ |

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
| `RequestBody` | เนื้อหาตามที่ส่งมา: JSON ข้อความ หรือไบต์ |
| `RequestHeader("User-Agent")` | header ตัวพิมพ์เล็กใหญ่แบบไหนก็ได้ |
| `Cookie("theme")` | คุกกี้ที่เบราว์เซอร์ส่งมา |
| `RequestMethod`, `RequestPath`, `QueryString`, `ClientAddress` | ข้อมูลอื่นของคำขอ |

## คำตอบ

```basic
Reply "ข้อความธรรมดา"                       ' 200, text/plain
ReplyHtml "<h1>หน้าเว็บ</h1>"               ' text/html
ReplyJson "{" + JsonPair("ok", "true") + "}"
ReplyFile "report.pdf"                    ' ชนิดไฟล์ดูจากนามสกุล
ReplyStatus 404                           ' หรือ ReplyStatus 403, "สมาชิกเท่านั้น"
Redirect "/login"                         ' 303 หรือ Redirect "/new", 301

SetStatus 201                             ' ใช้กับ Reply ถัดไป
SetHeader "Cache-Control", "no-store"
SetCookie "theme", "dark", 3600           ' หน่วยวินาที ใส่ -1 เพื่อลบ
```

ข้อความส่งเป็น UTF-8 ภาษาไทยและภาษาอื่นจึงใช้ได้ตามที่เขียน

## เสิร์ฟไฟล์จากโฟลเดอร์

```basic
WebFiles "/", "public"            ' public/style.css คือ /style.css
WebFiles "/static", "assets"      ' assets/logo.png คือ /static/logo.png
```

คำขอ `GET` ที่ไม่มี route ไหนตอบจะไปหาในโฟลเดอร์นี้ ถ้าเป็นโฟลเดอร์จะได้ `index.html` ข้างใน
และ path ที่มี `..` จะถูกปฏิเสธ

## ตัวช่วยจัดการข้อความ

`HtmlText(s$)` ทำให้ข้อความปลอดภัยเมื่อใส่ใน HTML ส่วน `JsonText(s$)` สร้างสตริง JSON และ
`JsonPair(name$, value$)` สร้าง `"name": value` หนึ่งคู่ของออบเจกต์ นอกจากนี้มี `UrlEncode`, `UrlDecode`,
`MimeType(file$)` และ `StatusText(404)` ถ้าจะอ่าน JSON ใช้โมดูล `json` ของ QBNex: `'$IMPORT:'json'`

## ใช้คู่กับหน้าต่างหรืองานอื่น

`WebOpen` รอคำขอถัดไป ส่วน `WebPoll` ไม่รอเลย โปรแกรมจึงเสิร์ฟเว็บไปพร้อมกับทำงานอื่นในลูปเดียวกันได้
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
| `WebStop` | หยุดหลังตอบคำขอปัจจุบันเสร็จ |
| `WebClose` | ปิดทุกอย่างทันที |
| `WebQuiet` | ไม่พิมพ์บรรทัดบอกคำขอบนหน้าจอ |
| `WebMaxBody bytes` | เนื้อหาที่ใหญ่กว่านี้ได้ 413 (ค่าเริ่มต้น 8 MB) |
| `WebTimeout seconds` | คำขอที่ส่งไม่ครบภายในเวลานี้ได้ 408 (ค่าเริ่มต้น 10) |
| `WebPort`, `WebServed`, `Replied` | พอร์ต จำนวนคำตอบที่ส่งไปแล้ว และคำขอนี้ตอบแล้วหรือยัง |

ทุกคำสั่งและฟังก์ชันอยู่ใน [docs/reference.md](docs/reference.md)

## ทำอะไรได้และไม่ได้

webnest ใช้ HTTP/1.1 ตอบหนึ่งคำขอต่อหนึ่งการเชื่อมต่อ และเปิดการเชื่อมต่อพร้อมกันได้ถึง 64 ช่อง
พอสำหรับเครื่องมือ แดชบอร์ด API ในเครื่อง งานโรงเรียน และเว็บไซต์เล็กๆ แต่ไม่ทำ HTTPS เอง
ถ้าจะเปิดให้คนจากอินเทอร์เน็ตเข้า ให้วางไว้หลัง proxy เช่น Caddy หรือ nginx

## การทดสอบ

`tests/cases` มีโปรแกรมที่เปิดเซิร์ฟเวอร์แล้วคุยกับมันผ่านการเชื่อมต่อจริง CI รันด้วย conformance runner ของ QBNex
บน Windows, Linux และ macOS

```sh
cargo run --release -p qbnex-conformance -- --qb ./qb --cases ../webnest/tests/cases
```

## สัญญาอนุญาต

MIT
