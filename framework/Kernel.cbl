*> ===============================================================
*> Kernel: turns a request into a response.
*>
*>   global middleware, "before" phases (outermost first)
*>     -> Router (404 / 405 here)
*>       -> [web] group "before" phases: sessions, CSRF
*>         -> the route's own middleware: auth, guest, throttle
*>           -> controller
*>         -> ...and back out, "after" phases, innermost first
*>   global middleware, "after" phases (innermost first)
*>
*> As in Laravel, the web group only runs for a request that matched
*> a route, so a POST to a path that does not exist is a 404 or 405,
*> not a CSRF failure.
*>
*> Laravel builds this onion out of closures ($next). COBOL has no
*> closures, so each middleware is a program called twice, once per
*> phase. Setting RES-HALTED in "before" answers the request early.
*> A fourth argument carries its parameters: "6,1" for throttle:6,1.
*> ===============================================================
IDENTIFICATION DIVISION.
PROGRAM-ID. Kernel.
ENVIRONMENT DIVISION.
INPUT-OUTPUT SECTION.
FILE-CONTROL.
    SELECT OPTIONAL MIDDLEWARE-FILE ASSIGN TO "bootstrap/middleware.txt"
        ORGANIZATION LINE SEQUENTIAL
        FILE STATUS WS-FS.
DATA DIVISION.
FILE SECTION.
FD MIDDLEWARE-FILE.
01 MIDDLEWARE-LINE              PIC X(256).
WORKING-STORAGE SECTION.
01 WS-FS                        PIC XX.
01 WS-LOADED                    PIC X VALUE "N".
01 WS-GROUP                     PIC X.
01 WS-MIDDLEWARE-COUNT          PIC 9(4) COMP VALUE 0.
01 WS-MIDDLEWARE-LIST.
    05 WS-MIDDLEWARE OCCURS 16 TIMES.
        10 WS-MIDDLEWARE-PROGRAM PIC X(31).
        10 WS-MIDDLEWARE-PARAMS PIC X(64).
01 WS-WEB-COUNT                 PIC 9(4) COMP VALUE 0.
01 WS-WEB-LIST.
    05 WS-WEB OCCURS 16 TIMES.
        10 WS-WEB-PROGRAM       PIC X(31).
        10 WS-WEB-PARAMS        PIC X(64).
*> [aliases]: "auth" -> Authenticate, as in Laravel's middleware aliases
01 WS-ALIAS-COUNT               PIC 9(4) COMP VALUE 0.
01 WS-ALIAS-LIST.
    05 WS-ALIAS OCCURS 16 TIMES.
        10 WS-ALIAS-NAME        PIC X(31).
        10 WS-ALIAS-PROGRAM     PIC X(31).
*> The onion around a controller: the web group, then the route's own
01 WS-ROUTE-COUNT               PIC 9(4) COMP.
01 WS-ROUTE-LIST.
    05 WS-ROUTE-MW OCCURS 24 TIMES.
        10 WS-ROUTE-PROGRAM     PIC X(31).
        10 WS-ROUTE-PARAMS      PIC X(64).
*> One entry: "throttle:6,1" -> ThrottleRequests, "6,1"
01 WS-NAME                      PIC X(64).
01 WS-PROGRAM                   PIC X(31).
01 WS-PARAMS                    PIC X(64).
01 WS-PTR                       PIC 9(4) COMP.
01 WS-COLON                     PIC 9(4) COMP.
01 J                            PIC S9(4) COMP.
01 WS-LINE                      PIC X(256).
01 WS-RAN                       PIC S9(4) COMP.
01 WS-WEB-RAN                   PIC S9(4) COMP.
01 WS-MISSING                   PIC X(31).
01 I                            PIC S9(4) COMP.
01 WS-PHASE                     PIC X(8).
01 WS-ROUTE-STATUS              PIC 9(3).
01 WS-MESSAGE                   PIC X(160).
01 WS-HAS-CONTENT-TYPE          PIC X.
COPY "auth.cpy".
LINKAGE SECTION.
COPY "request.cpy".
COPY "response.cpy".
PROCEDURE DIVISION USING HTTP-REQUEST HTTP-RESPONSE.
    IF WS-LOADED = "N"
        PERFORM LOAD-MIDDLEWARE
    END-IF
    INITIALIZE HTTP-RESPONSE
    MOVE 200 TO RES-STATUS
    *> A new request: nobody is known to be logged in until its
    *> session says so
    INITIALIZE AUTH-STATE

    *> On the way in: "before" phases, outermost first
    MOVE "before" TO WS-PHASE
    MOVE 0 TO WS-RAN
    PERFORM VARYING I FROM 1 BY 1
            UNTIL I > WS-MIDDLEWARE-COUNT OR RES-IS-HALTED
        MOVE I TO WS-RAN
        CALL WS-MIDDLEWARE-PROGRAM(I) USING HTTP-REQUEST HTTP-RESPONSE
                WS-PHASE WS-MIDDLEWARE-PARAMS(I)
            ON EXCEPTION
                MOVE WS-MIDDLEWARE-PROGRAM(I) TO WS-MISSING
                PERFORM MISSING-MIDDLEWARE
        END-CALL
    END-PERFORM

    IF RES-IS-HALTED
        *> The middleware that answered early never reached its $next,
        *> so it gets no "after" phase. The ones outside it still do.
        SUBTRACT 1 FROM WS-RAN
    ELSE
        PERFORM DISPATCH-TO-ROUTE
    END-IF

    *> On the way out: "after" phases, innermost first
    MOVE "after" TO WS-PHASE
    PERFORM VARYING I FROM WS-RAN BY -1 UNTIL I < 1
        CALL WS-MIDDLEWARE-PROGRAM(I) USING HTTP-REQUEST HTTP-RESPONSE
                WS-PHASE WS-MIDDLEWARE-PARAMS(I)
            ON EXCEPTION
                CONTINUE
        END-CALL
    END-PERFORM

    PERFORM DEFAULT-CONTENT-TYPE
    MOVE 0 TO RETURN-CODE
    GOBACK.

DISPATCH-TO-ROUTE.
    IF REQ-TOO-LARGE = "Y"
        CALL "Abort" USING HTTP-RESPONSE "413" " "
        EXIT PARAGRAPH
    END-IF
    IF REQ-TOO-LARGE = "H"
        CALL "Abort" USING HTTP-RESPONSE "431" " "
        EXIT PARAGRAPH
    END-IF
    CALL "Router" USING HTTP-REQUEST WS-ROUTE-STATUS
    EVALUATE WS-ROUTE-STATUS
        WHEN 200
            PERFORM RUN-WEB-GROUP
        WHEN 405
            CALL "Abort" USING HTTP-RESPONSE "405" " "
        WHEN OTHER
            CALL "Abort" USING HTTP-RESPONSE "404" " "
    END-EVALUATE.

RUN-WEB-GROUP.
    *> The same onion again, around the controller: the web group
    *> first, then the route's own middleware, so "auth" can read
    *> the session that StartSession has loaded
    MOVE 0 TO WS-ROUTE-COUNT
    PERFORM VARYING I FROM 1 BY 1 UNTIL I > WS-WEB-COUNT
        ADD 1 TO WS-ROUTE-COUNT
        MOVE WS-WEB(I) TO WS-ROUTE-MW(WS-ROUTE-COUNT)
    END-PERFORM
    PERFORM ADD-ROUTE-MIDDLEWARE
    MOVE "before" TO WS-PHASE
    MOVE 0 TO WS-WEB-RAN
    PERFORM VARYING I FROM 1 BY 1
            UNTIL I > WS-ROUTE-COUNT OR RES-IS-HALTED
        MOVE I TO WS-WEB-RAN
        CALL WS-ROUTE-PROGRAM(I) USING HTTP-REQUEST HTTP-RESPONSE
                WS-PHASE WS-ROUTE-PARAMS(I)
            ON EXCEPTION
                MOVE WS-ROUTE-PROGRAM(I) TO WS-MISSING
                PERFORM MISSING-MIDDLEWARE
        END-CALL
    END-PERFORM
    IF RES-IS-HALTED
        SUBTRACT 1 FROM WS-WEB-RAN
    ELSE
        PERFORM CALL-CONTROLLER
    END-IF
    MOVE "after" TO WS-PHASE
    PERFORM VARYING I FROM WS-WEB-RAN BY -1 UNTIL I < 1
        CALL WS-ROUTE-PROGRAM(I) USING HTTP-REQUEST HTTP-RESPONSE
                WS-PHASE WS-ROUTE-PARAMS(I)
            ON EXCEPTION
                CONTINUE
        END-CALL
    END-PERFORM.

ADD-ROUTE-MIDDLEWARE.
    *> "auth throttle:6,1" -> each name, through the aliases. A name
    *> that is not an alias is taken as the program's own name.
    MOVE 1 TO WS-PTR
    PERFORM UNTIL WS-PTR > LENGTH OF REQ-MIDDLEWARE
        MOVE SPACES TO WS-NAME
        UNSTRING REQ-MIDDLEWARE DELIMITED BY ALL SPACES
            INTO WS-NAME
            WITH POINTER WS-PTR
        END-UNSTRING
        IF WS-NAME = SPACES
            EXIT PERFORM
        END-IF
        IF WS-ROUTE-COUNT >= 24
            EXIT PERFORM
        END-IF
        PERFORM SPLIT-NAME
        PERFORM RESOLVE-ALIAS
        ADD 1 TO WS-ROUTE-COUNT
        MOVE WS-PROGRAM TO WS-ROUTE-PROGRAM(WS-ROUTE-COUNT)
        MOVE WS-PARAMS TO WS-ROUTE-PARAMS(WS-ROUTE-COUNT)
    END-PERFORM.

SPLIT-NAME.
    *> "throttle:6,1" -> "throttle" and "6,1"
    MOVE SPACES TO WS-PROGRAM WS-PARAMS
    MOVE 1 TO WS-COLON
    UNSTRING WS-NAME DELIMITED BY ":"
        INTO WS-PROGRAM
        WITH POINTER WS-COLON
    END-UNSTRING
    IF WS-COLON <= LENGTH OF WS-NAME
        MOVE WS-NAME(WS-COLON:) TO WS-PARAMS
    END-IF.

RESOLVE-ALIAS.
    PERFORM VARYING J FROM 1 BY 1 UNTIL J > WS-ALIAS-COUNT
        IF WS-ALIAS-NAME(J) = WS-PROGRAM
            MOVE WS-ALIAS-PROGRAM(J) TO WS-PROGRAM
            EXIT PERFORM
        END-IF
    END-PERFORM.

CALL-CONTROLLER.
    *> The controller's name is data: COBOL can CALL a program
    *> whose name is held in a variable, resolved at run time.
    CALL REQ-CONTROLLER USING HTTP-REQUEST HTTP-RESPONSE
        ON EXCEPTION
            MOVE SPACES TO WS-MESSAGE
            STRING "Target class [" DELIMITED BY SIZE
                   REQ-CONTROLLER DELIMITED BY SPACE
                   "] does not exist." DELIMITED BY SIZE
                INTO WS-MESSAGE
            END-STRING
            CALL "Abort" USING HTTP-RESPONSE "500" WS-MESSAGE
    END-CALL.

MISSING-MIDDLEWARE.
    MOVE SPACES TO WS-MESSAGE
    STRING "Middleware [" DELIMITED BY SIZE
           WS-MISSING DELIMITED BY SPACE
           "] does not exist." DELIMITED BY SIZE
        INTO WS-MESSAGE
    END-STRING
    CALL "Abort" USING HTTP-RESPONSE "500" WS-MESSAGE
    MOVE "Y" TO RES-HALTED.

DEFAULT-CONTENT-TYPE.
    MOVE "N" TO WS-HAS-CONTENT-TYPE
    PERFORM VARYING I FROM 1 BY 1 UNTIL I > RES-HEADER-COUNT
        IF FUNCTION LOWER-CASE(RES-HEADER-NAME(I)) = "content-type"
            MOVE "Y" TO WS-HAS-CONTENT-TYPE
        END-IF
    END-PERFORM
    IF WS-HAS-CONTENT-TYPE = "N"
        CALL "ResponseHeader" USING HTTP-RESPONSE
            "Content-Type" "text/html; charset=utf-8"
    END-IF.

LOAD-MIDDLEWARE.
    *> Global middleware first; a "[web]" line starts the web group,
    *> "[aliases]" the names routes can use
    MOVE "Y" TO WS-LOADED
    MOVE "G" TO WS-GROUP
    OPEN INPUT MIDDLEWARE-FILE
    PERFORM UNTIL EXIT
        READ MIDDLEWARE-FILE
            AT END EXIT PERFORM
        END-READ
        MOVE FUNCTION TRIM(MIDDLEWARE-LINE) TO WS-LINE
        IF WS-LINE = SPACES OR WS-LINE(1:1) = "#"
            EXIT PERFORM CYCLE
        END-IF
        IF WS-LINE = "[web]"
            MOVE "W" TO WS-GROUP
            EXIT PERFORM CYCLE
        END-IF
        IF WS-LINE = "[aliases]"
            MOVE "A" TO WS-GROUP
            EXIT PERFORM CYCLE
        END-IF
        IF WS-GROUP = "A"
            *> "auth  Authenticate"
            IF WS-ALIAS-COUNT < 16
                ADD 1 TO WS-ALIAS-COUNT
                UNSTRING WS-LINE DELIMITED BY ALL SPACES
                    INTO WS-ALIAS-NAME(WS-ALIAS-COUNT)
                         WS-ALIAS-PROGRAM(WS-ALIAS-COUNT)
                END-UNSTRING
            END-IF
            EXIT PERFORM CYCLE
        END-IF
        MOVE WS-LINE TO WS-NAME
        PERFORM SPLIT-NAME
        IF WS-GROUP = "W"
            IF WS-WEB-COUNT < 16
                ADD 1 TO WS-WEB-COUNT
                MOVE WS-PROGRAM TO WS-WEB-PROGRAM(WS-WEB-COUNT)
                MOVE WS-PARAMS TO WS-WEB-PARAMS(WS-WEB-COUNT)
            END-IF
        ELSE
            IF WS-MIDDLEWARE-COUNT < 16
                ADD 1 TO WS-MIDDLEWARE-COUNT
                MOVE WS-PROGRAM TO WS-MIDDLEWARE-PROGRAM(WS-MIDDLEWARE-COUNT)
                MOVE WS-PARAMS TO WS-MIDDLEWARE-PARAMS(WS-MIDDLEWARE-COUNT)
            END-IF
        END-IF
    END-PERFORM
    CLOSE MIDDLEWARE-FILE
    *> The aliases come last in the file, so the groups can use them
    *> only once it has all been read
    PERFORM VARYING I FROM 1 BY 1 UNTIL I > WS-MIDDLEWARE-COUNT
        MOVE WS-MIDDLEWARE-PROGRAM(I) TO WS-PROGRAM
        PERFORM RESOLVE-ALIAS
        MOVE WS-PROGRAM TO WS-MIDDLEWARE-PROGRAM(I)
    END-PERFORM
    PERFORM VARYING I FROM 1 BY 1 UNTIL I > WS-WEB-COUNT
        MOVE WS-WEB-PROGRAM(I) TO WS-PROGRAM
        PERFORM RESOLVE-ALIAS
        MOVE WS-PROGRAM TO WS-WEB-PROGRAM(I)
    END-PERFORM.
END PROGRAM Kernel.
