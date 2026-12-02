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
    05 RES-BODY-LEN             PIC 9(8) COMP.
    05 RES-BODY                 PIC X(65536).
