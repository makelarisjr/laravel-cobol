*> ---------------------------------------------------------------
*> The HTTP client (framework/HttpClient.cbl), Laravel's Http
*> facade: PENDING-REQUEST is the request being built, and
*> CLIENT-RESPONSE what came back.
*>     INITIALIZE PENDING-REQUEST
*>     CALL "HttpAcceptJson" USING PENDING-REQUEST
*>     CALL "HttpGet" USING PENDING-REQUEST url CLIENT-RESPONSE
*> Every size here is a hard limit. A builder given more than fits
*> sets PR-ERROR, and the request is then refused, not cut short.
*> ---------------------------------------------------------------
01 PENDING-REQUEST.
    *> Why the request can't be sent: set by a builder, reported by
    *> HttpSend in CLIENT-EXCEPTION
    05 PR-ERROR                 PIC X(256).
    *> Http::baseUrl(): put in front of a URL without http(s)://
    05 PR-BASE-URL              PIC X(512).
    05 PR-HEADER-COUNT          PIC 9(4) COMP.
    05 PR-HEADER OCCURS 16 TIMES.
        10 PR-HEADER-NAME       PIC X(64).
        10 PR-HEADER-VALUE      PIC X(1024).
    *> How PR-DATA travels in a POST, PUT, PATCH or DELETE: "json"
    *> (or blank, Laravel's default), "form", or "body" (PR-BODY as is)
    05 PR-BODY-FORMAT           PIC X(8).
    05 PR-DATA-COUNT            PIC 9(4) COMP.
    05 PR-DATA OCCURS 32 TIMES.
        10 PR-DATA-KEY          PIC X(64).
        10 PR-DATA-VALUE        PIC X(1024).
        *> "Y": the value is JSON already (36, true, {"a":1}), not a string
        10 PR-DATA-RAW          PIC X.
    05 PR-BODY-LEN              PIC 9(8) COMP.
    05 PR-BODY                  PIC X(65536).
    *> Seconds. 0 means Laravel's defaults: 30, and 10 to connect.
    05 PR-TIMEOUT               PIC 9(4).
    05 PR-CONNECT-TIMEOUT       PIC 9(4).
    *> retry($times, $sleepMilliseconds). 0 tries means one.
    05 PR-TRIES                 PIC 9(2).
    05 PR-RETRY-SLEEP           PIC 9(6).
    05 PR-NO-REDIRECTS          PIC X.
    05 PR-NO-VERIFY             PIC X.
    *> throw(): a 4xx or 5xx response sets RETURN-CODE 1
    05 PR-THROW                 PIC X.

01 CLIENT-RESPONSE.
    *> 0 when no response came: RETURN-CODE 1, and CLIENT-EXCEPTION
    *> says why
    05 CLIENT-STATUS            PIC 9(3).
        88 CLIENT-OK            VALUE 200.
        88 CLIENT-SUCCESSFUL    VALUE 200 THRU 299.
        88 CLIENT-REDIRECT      VALUE 300 THRU 399.
        88 CLIENT-CLIENT-ERROR  VALUE 400 THRU 499.
        88 CLIENT-SERVER-ERROR  VALUE 500 THRU 599.
        88 CLIENT-FAILED        VALUE 400 THRU 599.
    *> The message of the exception Laravel would throw:
    *> "cURL error 6: Could not resolve host: api.example.test"
    05 CLIENT-EXCEPTION         PIC X(256).
    05 CLIENT-HEADER-COUNT      PIC 9(4) COMP.
    05 CLIENT-HEADER OCCURS 48 TIMES.
        10 CLIENT-HEADER-NAME   PIC X(64).
        10 CLIENT-HEADER-VALUE  PIC X(1024).
    *> "Y": the response had more headers, or a longer value, than
    *> CLIENT-HEADER holds; some are missing or cut short
    05 CLIENT-HEADERS-CUT       PIC X.
    05 CLIENT-BODY-LEN          PIC 9(8) COMP.
    05 CLIENT-BODY              PIC X(65536).
