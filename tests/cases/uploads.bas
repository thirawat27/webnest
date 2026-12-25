' Files and fields of multipart/form-data forms, several fields of one name,
' body limits by path, and forms that are broken.
'$IMPORT:'webnest_forms'
$CONSOLE:ONLY
'$INCLUDE:'client.bi'
DIM SHARED crlf AS STRING, q AS STRING
crlf = CHR$(13) + CHR$(10): q = CHR$(34)
IF NOT _DIREXISTS("wnup") THEN MKDIR "wnup"
WebQuiet
WebMaxBody 1000
WebMaxBody 100000, "/up/*"
Web 18113

all$ = "": FOR i = 0 TO 255: all$ = all$ + CHR$(i): NEXT
bytes$ = all$ + crlf + "--XbXno" + crlf + "--Xb" + crlf + crlf
f$ = Part("title", "", "", "รูป & more") + Part("tag", "", "", "a") + Part("tag", "", "", "") + Part("tag", "", "", "c")
f$ = f$ + Part("photo", "C:\pics\..\รูป <1>.png", "image/png", bytes$) + Part("photo", "", "application/octet-stream", "")
f$ = f$ + Part("photo", "../../nul.txt", "text/plain", "") + Part("other", "...", "", "x")
Post "/up/all", "XbX", f$ + "--XbX--" + crlf
Post "/up/quoted", q + "a b" + q + "; charset=utf-8", "ignored" + crlf + "--a b  " + crlf + "content-disposition:form-data; NAME=title" + crlf + crlf + "ok" + crlf + "--a b--"
long$ = "": FOR i = 1 TO 100: long$ = long$ + "ก": NEXT
Post "/up/long", "XbX", Part("photo", long$ + ".jpeg", "image/jpeg", "x") + "--XbX--"
PRINT "broken:"
Post "/up/cut", "XbX", Part("title", "", "", "whole") + "--XbX" + crlf + "Content-Disposition: form-data; name=" + q + "tag" + q + crlf + crlf + "cut of"
Post "/up/empty", "XbX", ""
Post "/up/junk", "XbX", "--XbX" + crlf + "no blank line" + crlf + "--XbX--"
Post "/up/nobound", "", f$ + "--XbX--"
Post "/up/dashes", "-", STRING$(50000, "-")
Post "/up/noname", "XbX", "--XbX" + crlf + "Content-Disposition: form-data; filename=" + q + "x" + q + crlf + crlf + "x" + crlf + "--XbX--"
AskBody "POST", "/up/url", "title=a+b&tag=1&tag=%E0%B8%81&tag&x", ""
AskBody "POST", "/small", STRING$(1001, "x"), ""
AskBody "POST", "/up/big", STRING$(100001, "x"), ""
AskGet "/up?tag=1&tag=2&&tag=3%26"
DO
    IF WebPoll THEN
        IF Route("POST", "/up/:name") THEN Reply Told$
        IF Route("GET", "/up") THEN Reply STR$(QueryCount("tag")) + " [" + QueryItem("tag", 3) + "][" + QueryItem("tag", 4) + "][" + QueryItem("tag", 0) + "]" + STR$(UploadCount)
    END IF
LOOP UNTIL Pump
WebClose
ShowAll ""
' what was written is what was sent
OPEN "wnup/รูป _1_.png" FOR BINARY AS #1
a$ = SPACE$(LOF(1)): GET #1, , a$: CLOSE #1
PRINT "same bytes:"; a$ = bytes$
KILL "wnup/รูป _1_.png": KILL "wnup/_nul.txt": KILL "wnup/file": KILL "wnup/" + LEFT$(long$, 195) + ".jpeg": RMDIR "wnup"
SYSTEM

FUNCTION Told$
    DIM r AS STRING, i AS LONG
    r = Param("name") + ": title=" + FormField("title", "(none)") + " tags" + STR$(FormCount("tag"))
    FOR i = 1 TO FormCount("tag"): r = r + "[" + FormItem("tag", i) + "]": NEXT
    r = r + " files" + STR$(UploadCount) + STR$(UploadCount("photo")) + STR$(UploadSize("none"))
    FOR i = 1 TO UploadCount
        r = r + CHR$(10) + "    " + UploadName("", i) + " |" + UploadType("", i) + "|" + STR$(UploadSize("", i)) + STR$(LEN(UploadData("", i))) + " saved" + STR$(UploadSave("", "wnup/", i))
    NEXT
    IF UploadSave("photo", "no/such/folder/x") THEN r = r + " ?"
    IF UploadName("photo", 3) <> "" OR UploadData("title") <> "" THEN r = r + " ??"
    Told$ = r
END FUNCTION

FUNCTION Part$ (nm AS STRING, file AS STRING, kind AS STRING, value AS STRING)
    DIM h AS STRING
    h = "--XbX" + crlf + "Content-Disposition: form-data; name=" + q + nm + q
    IF kind <> "" OR file <> "" THEN h = h + "; filename=" + q + file + q
    IF kind <> "" THEN h = h + crlf + "Content-Type: " + kind
    Part$ = h + crlf + crlf + value + crlf
END FUNCTION

SUB Post (path AS STRING, boundary AS STRING, content AS STRING)
    DIM b AS STRING
    IF boundary <> "" THEN b = "; boundary=" + boundary
    AskBody "POST", path, content, "Content-Type: multipart/form-data" + b + crlf
END SUB
'$INCLUDE:'client.bm'
