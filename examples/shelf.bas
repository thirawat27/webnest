' A shelf of files for the people around you: send files from the page, take
' them from any other device, and they go away by themselves after a day.
'   qbit install webnest clockwork tuplewood
'   cd examples
'   qb run shelf.bas        then open http://localhost:8080/ in two windows
'   curl -F "file=@photo.jpg" -F "note=from the trip" http://localhost:8080/api/files
' webnest takes the files and shows each new one at once in every open page
' (events), clockwork says when to tidy up, tuplewood keeps the list.
'$IMPORT:'webnest_forms'
'$IMPORT:'webnest_api'
'$IMPORT:'webnest_live'
'$IMPORT:'webnest_jobs'
'$IMPORT:'db'
$CONSOLE:ONLY
CONST KeepHours = 24
DIM SHARED shelf AS Db, q AS DbQuery

IF NOT _DIREXISTS("shelf") THEN MKDIR "shelf"
shelf.Open "shelf/list.db"
shelf.Exec "CREATE TABLE IF NOT EXISTS file (id INTEGER PRIMARY KEY, name TEXT, note TEXT, size INTEGER, added REAL)"

TemplateFolder "views"
WebSecure ' headers that keep the page from being framed or guessed at
WebGzip
WebMaxBody 100000000, "/api/files" ' 100 MB here, 8 MB elsewhere
WebLimit 60, 60, "/api/*" ' 60 requests a minute from one address
WebHealth
WebJob "tidy", "every 10m"
Web 8080
DO WHILE WebOpen
    IF WebJobDue("tidy") THEN Tidy

    IF Route("GET", "/") THEN
        TemplateFlash
        TemplateErrors
        q.Prepare shelf, "SELECT * FROM file ORDER BY id DESC"
        WHILE q.Fetch
            TemplateRow "files"
            TemplateField "id", q.Str("id")
            TemplateField "name", q.Str("name")
            TemplateField "note", q.Str("note")
            TemplateField "size", LTRIM$(STR$(q.Num("size") / 1024))
        WEND
        ReplyTemplate "shelf.html"
    END IF

    ' every open page listens here
    IF Route("GET", "/events") THEN ReplyEvents

    IF Route("POST", "/api/files") THEN
        CheckForm "note", "max:80"
        IF UploadCount("file") = 0 OR UploadName("file") = "" THEN
            Answer 422, "Choose a file first."
        ELSEIF NOT CheckOk THEN
            Answer 422, "The note " + CheckError("note") + "."
        ELSE
            FOR i = 1 TO UploadCount("file"): AddFile i: NEXT
            EventBroadcast "new", "shelf", "/events"
            Answer 201, LTRIM$(STR$(UploadCount("file"))) + " on the shelf."
        END IF
    END IF

    IF Route("GET", "/files/:id") THEN
        q.Prepare shelf, "SELECT id, name FROM file WHERE id = :id"
        q.SetStr "id", Param("id")
        ' the name on the disk is the number of the row, never what somebody sent
        IF q.Fetch THEN ReplyDownload "shelf/" + q.Str("id") + ".bin", q.Str("name") ELSE ReplyStatus 404
    END IF
LOOP
shelf.Close
SYSTEM

SUB AddFile (n AS LONG)
    DIM id AS STRING
    q.Prepare shelf, "INSERT INTO file (name, note, size, added) VALUES (:name, :note, :size, :added)"
    q.SetStr "name", UploadName("file", n): q.SetStr "note", FormField("note")
    q.SetNum "size", UploadSize("file", n): q.SetNum "added", ClockNow
    q.Exec
    id = LTRIM$(STR$(shelf.LastId))
    IF NOT UploadSave("file", "shelf/" + id + ".bin", n) THEN PRINT "cannot write shelf/"; id; ".bin"
END SUB

' A browser goes back to the page, which shows the message; a program gets JSON.
SUB Answer (status AS LONG, text AS STRING)
    IF RequestAccepts("application/json, text/html") = "text/html" THEN
        FlashAdd text
        Redirect "/"
    ELSE
        SetStatus status
        ReplyJson "{" + JsonField("message", text) + "}"
    END IF
END SUB

' Files that are older than KeepHours go away.
SUB Tidy
    DIM limit AS DOUBLE
    limit = ClockNow - KeepHours * 3600
    q.Prepare shelf, "SELECT id FROM file WHERE added < :limit"
    q.SetNum "limit", limit
    WHILE q.Fetch
        IF _FILEEXISTS("shelf/" + q.Str("id") + ".bin") THEN KILL "shelf/" + q.Str("id") + ".bin"
    WEND
    q.Prepare shelf, "DELETE FROM file WHERE added < :limit"
    q.SetNum "limit", limit
    q.Exec
    IF shelf.Changes THEN EventBroadcast "gone", "shelf", "/events"
END SUB
