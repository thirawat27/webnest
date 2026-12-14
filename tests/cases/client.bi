' A small HTTP client for the tests: Ask sends a request on its own
' connection; Pump reads the answers; Answer$ is the answer of request n
' (status line, the headers the test cares about, the body).
DIM SHARED tcConn(1 TO 64) AS LONG, tcGot(1 TO 64) AS STRING, tcDone(1 TO 64) AS LONG, tcN AS LONG
