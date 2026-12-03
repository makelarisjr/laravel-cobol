*> ---------------------------------------------------------------
*> ROUTE-TABLE: routes/web.txt and routes/api.txt, loaded by
*> CALL "RouteTable".
*> ---------------------------------------------------------------
01 ROUTE-TABLE.
    05 RT-LOADED                PIC X.
    05 RT-COUNT                 PIC 9(4) COMP.
    05 RT-ENTRY OCCURS 64 TIMES.
        10 RT-METHOD            PIC X(8).
        10 RT-URI               PIC X(128).
        10 RT-CONTROLLER        PIC X(31).
        10 RT-ACTION            PIC X(31).
        *> Middleware aliases after the action, e.g. "auth"
        10 RT-MIDDLEWARE        PIC X(64).
        *> "web", or "api" for routes/api.txt (its URIs start /api)
        10 RT-GROUP             PIC X(8).
