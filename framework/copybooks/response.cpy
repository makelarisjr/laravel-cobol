*> ---------------------------------------------------------------
*> HTTP-RESPONSE: status, headers and body.
*> ---------------------------------------------------------------
01 HTTP-RESPONSE.
    05 RES-STATUS               PIC 9(3).
    *> Set by a middleware that answers the request itself, so the
    *> router and controller are skipped (Laravel: not calling $next)
    05 RES-HALTED               PIC X.
        88 RES-IS-HALTED        VALUE "Y".
    05 RES-HEADER-COUNT         PIC 9(4) COMP.
    05 RES-HEADER OCCURS 16 TIMES.
        10 RES-HEADER-NAME      PIC X(64).
        10 RES-HEADER-VALUE     PIC X(256).
    *> "Y": errors (Abort, a failed validation, a guest turned away)
    *> answer in JSON. The Kernel sets it for a request that expects
    *> JSON, and for any URL under /api.
    05 RES-JSON-ERRORS          PIC X.
        88 RES-ERRORS-AS-JSON   VALUE "Y".
    *> The JSON writer (framework/JsonResponse.cbl), between JsonResponse
    *> and the end of the request: what is still open, and the first
    *> mistake, which turns the response into a 500
    05 RES-JSON.
        10 RES-JSON-STARTED     PIC X.
        10 RES-JSON-DONE        PIC X.
        10 RES-JSON-ERROR       PIC X(160).
        10 RES-JSON-DEPTH       PIC 9(4) COMP.
        10 RES-JSON-LEVEL OCCURS 32 TIMES.
            *> "{" or "["
            15 RES-JSON-KIND    PIC X.
            15 RES-JSON-ITEMS   PIC 9(8) COMP.
    05 RES-BODY-LEN             PIC 9(8) COMP.
    05 RES-BODY                 PIC X(65536).
