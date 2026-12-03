*> ---------------------------------------------------------------
*> HTTP-REQUEST: the COBOL counterpart of Illuminate\Http\Request.
*> Every size here is a hard limit. COBOL truncates silently, so
*> anything that can overflow carries a flag the framework checks.
*> ---------------------------------------------------------------
01 HTTP-REQUEST.
    05 REQ-METHOD               PIC X(8).
    05 REQ-PATH                 PIC X(256).
    05 REQ-QUERY                PIC X(2048).
    05 REQ-BODY                 PIC X(8192).
    *> "Y" when the query string, the body or the number of fields did
    *> not fit (answered with 413); "H" when the Cookie header did not (431)
    05 REQ-TOO-LARGE            PIC X.
    *> The Cookie header, and X-CSRF-TOKEN for scripts that post
    05 REQ-COOKIES              PIC X(4096).
    05 REQ-CSRF-HEADER          PIC X(64).
    *> CONTENT_TYPE, and the Accept, Authorization and X-Requested-With
    *> headers: what the body is, what the client wants back, and the
    *> API token it sends ("Bearer 7|...")
    05 REQ-CONTENT-TYPE         PIC X(128).
    05 REQ-ACCEPT               PIC X(256).
    05 REQ-AUTHORIZATION        PIC X(512).
    05 REQ-REQUESTED-WITH       PIC X(32).
    *> $request->ip(): the client's address, from REMOTE_ADDR (behind
    *> a proxy, the proxy's: TrustProxies is not ported)
    05 REQ-IP                   PIC X(45).
    *> Filled in by the router: which controller program and action
    05 REQ-CONTROLLER           PIC X(31).
    05 REQ-ACTION               PIC X(31).
    *> ...and the route's own middleware, e.g. "auth"
    05 REQ-MIDDLEWARE           PIC X(64).
    *> ...and its group: "web" (routes/web.txt) or "api" (routes/api.txt)
    05 REQ-ROUTE-GROUP          PIC X(8).
    *> ...or, for a 405, the methods the path does take: "GET, HEAD"
    05 REQ-ALLOW                PIC X(64).
    *> Query-string and form fields, or the members of a JSON body,
    *> strings trimmed like Laravel's TrimStrings
    05 REQ-INPUT-COUNT          PIC 9(4) COMP.
    05 REQ-INPUT OCCURS 32 TIMES.
        10 REQ-INPUT-KEY        PIC X(32).
        10 REQ-INPUT-VAL        PIC X(256).
        *> "Y" when the submitted value was longer than REQ-INPUT-VAL
        10 REQ-INPUT-CUT        PIC X.
        *> string (every form field), or from JSON: number, boolean
        *> (true is "1", false "0"), null (spaces), array or object
        *> (their JSON text)
        10 REQ-INPUT-TYPE       PIC X(7).
    *> Route parameters, e.g. {id} in /users/{id}
    05 REQ-PARAM-COUNT          PIC 9(4) COMP.
    05 REQ-PARAM OCCURS 8 TIMES.
        10 REQ-PARAM-KEY        PIC X(32).
        10 REQ-PARAM-VAL        PIC X(128).
