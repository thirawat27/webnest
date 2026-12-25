' A database of tuplewood behind an API: what a visitor sends is a value of
' the query, whatever it holds.
'$IMPORT:'webnest_api'
'$IMPORT:'webnest_forms'
'$IMPORT:'db'
$CONSOLE:ONLY
'$INCLUDE:'client.bi'
DIM shop AS Db, q AS DbQuery
shop.Open ":memory:"
shop.Exec "CREATE TABLE IF NOT EXISTS product (id INTEGER PRIMARY KEY, name TEXT, price REAL)"
WebQuiet
Web 18121
j$ = CHR$(34)
AskBody "POST", "/products", "{" + JsonField("name", "ชาเย็น") + "," + JsonPair("price", "25.5") + "}", ""
AskBody "POST", "/products", "{" + JsonField("name", "O'Brien'); DROP TABLE product;--") + "," + JsonPair("price", "9") + "}", ""
AskBody "POST", "/products", "{" + JsonField("name", "") + "," + JsonPair("price", j$ + "x" + j$) + "}", ""
AskBody "POST", "/products", "{", ""
AskGet "/products/1"
AskGet "/products/2"
AskGet "/products/2%20OR%201=1"
AskGet "/products?max=20"
AskGet "/products?max=1;--"
DO
    IF WebPoll THEN
        IF Route("POST", "/products") THEN
            CheckValue "name", RequestJson("name"), "required|max:40"
            CheckValue "price", RequestJson("price"), "required|number|atleast:0"
            IF CheckOk THEN
                q.Prepare shop, "INSERT INTO product (name, price) VALUES (:name, :price)"
                q.SetStr "name", RequestJson("name"): q.SetNum "price", NumberOf(RequestJson("price"))
                q.Exec
                SetStatus 201: ReplyJson "{" + JsonPair("id", LTRIM$(STR$(shop.LastId))) + "}"
            ELSE
                SetStatus 422: ReplyJson CheckErrorsJson
            END IF
        END IF
        IF Route("GET", "/products/:id") THEN
            q.Prepare shop, "SELECT name FROM product WHERE id = :id"
            q.SetStr "id", Param("id")
            IF q.Fetch THEN Reply q.Str("name") ELSE ReplyStatus 404
        END IF
        IF Route("GET", "/products") THEN
            q.Prepare shop, "SELECT count(*) AS n FROM product WHERE price <= :max"
            q.SetNum "max", NumberOf(QueryField("max"), 1000)
            IF q.Fetch THEN Reply q.Str("n")
        END IF
    END IF
LOOP UNTIL Pump
WebClose
shop.Close
ShowAll ""
SYSTEM
'$INCLUDE:'client.bm'
