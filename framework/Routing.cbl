*> ===============================================================
*> Routing.cbl
*>   RouteTable  load routes/web.txt and routes/api.txt into a
*>               ROUTE-TABLE
*>   Router      match a request: sets REQ-CONTROLLER, REQ-ACTION,
*>               REQ-MIDDLEWARE, REQ-ROUTE-GROUP and route
*>               parameters; status 200, 404 or 405 (and REQ-ALLOW)
*> ===============================================================

IDENTIFICATION DIVISION.
PROGRAM-ID. RouteTable.
ENVIRONMENT DIVISION.
INPUT-OUTPUT SECTION.
FILE-CONTROL.
    SELECT OPTIONAL ROUTES-FILE ASSIGN TO DYNAMIC WS-ROUTES-PATH
        ORGANIZATION LINE SEQUENTIAL
        FILE STATUS WS-FS.
DATA DIVISION.
FILE SECTION.
FD ROUTES-FILE.
01 ROUTE-LINE                   PIC X(512).
WORKING-STORAGE SECTION.
01 WS-FS                        PIC XX.
01 WS-ROUTES-PATH               PIC X(64).
01 WS-GROUP                     PIC X(8).
01 WS-LINE                      PIC X(512).
01 WS-METHOD                    PIC X(16).
01 WS-URI                       PIC X(256).
01 WS-FULL-URI                  PIC X(256).
01 WS-ACTION                    PIC X(64).
01 WS-AT                        PIC 9(4) COMP.
01 WS-PTR                       PIC 9(4) COMP.
LINKAGE SECTION.
COPY "routes.cpy".
PROCEDURE DIVISION USING ROUTE-TABLE.
    INITIALIZE ROUTE-TABLE
    MOVE "Y" TO RT-LOADED
    *> routes/web.php, then routes/api.php, whose routes Laravel puts
    *> under /api and in the api middleware group
    MOVE "routes/web.txt" TO WS-ROUTES-PATH
    MOVE "web" TO WS-GROUP
    PERFORM LOAD-FILE
    MOVE "routes/api.txt" TO WS-ROUTES-PATH
    MOVE "api" TO WS-GROUP
    PERFORM LOAD-FILE
    GOBACK.

LOAD-FILE.
    OPEN INPUT ROUTES-FILE
    IF WS-FS NOT = "00"
        EXIT PARAGRAPH
    END-IF
    PERFORM UNTIL EXIT
        READ ROUTES-FILE
            AT END EXIT PERFORM
        END-READ
        MOVE FUNCTION TRIM(ROUTE-LINE) TO WS-LINE
        IF WS-LINE = SPACES OR WS-LINE(1:1) = "#"
            EXIT PERFORM CYCLE
        END-IF
        MOVE SPACES TO WS-METHOD WS-URI WS-ACTION
        MOVE 1 TO WS-PTR
        UNSTRING WS-LINE DELIMITED BY ALL SPACES
            INTO WS-METHOD WS-URI WS-ACTION
            WITH POINTER WS-PTR
        END-UNSTRING
        IF WS-URI = SPACES OR WS-ACTION = SPACES OR RT-COUNT >= 64
            EXIT PERFORM CYCLE
        END-IF
        *> /user in routes/api.txt is /api/user
        IF WS-GROUP = "api"
            MOVE SPACES TO WS-FULL-URI
            IF WS-URI = "/"
                MOVE "/api" TO WS-FULL-URI
            ELSE
                STRING "/api" WS-URI DELIMITED BY SIZE INTO WS-FULL-URI
                END-STRING
            END-IF
            MOVE WS-FULL-URI TO WS-URI
        END-IF
        ADD 1 TO RT-COUNT
        MOVE FUNCTION UPPER-CASE(WS-METHOD) TO RT-METHOD(RT-COUNT)
        MOVE WS-URI TO RT-URI(RT-COUNT)
        MOVE WS-GROUP TO RT-GROUP(RT-COUNT)
        *> Whatever follows the action is the route's middleware:
        *> ->middleware(['auth'])
        IF WS-PTR <= LENGTH OF WS-LINE
            MOVE FUNCTION TRIM(WS-LINE(WS-PTR:)) TO RT-MIDDLEWARE(RT-COUNT)
        END-IF
        *> "UserController@show" -> controller + action.
        *> No "@" means an invokable controller, like Laravel's __invoke.
        MOVE 0 TO WS-AT
        INSPECT WS-ACTION TALLYING WS-AT FOR CHARACTERS BEFORE INITIAL "@"
        IF WS-AT > 0 AND WS-AT < LENGTH OF WS-ACTION
            MOVE WS-ACTION(1:WS-AT) TO RT-CONTROLLER(RT-COUNT)
            MOVE WS-ACTION(WS-AT + 2:) TO RT-ACTION(RT-COUNT)
        ELSE
            MOVE WS-ACTION TO RT-CONTROLLER(RT-COUNT)
            MOVE "__invoke" TO RT-ACTION(RT-COUNT)
        END-IF
    END-PERFORM
    CLOSE ROUTES-FILE.
END PROGRAM RouteTable.


IDENTIFICATION DIVISION.
PROGRAM-ID. Router.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "routes.cpy".
*> Path segments: /users/42 -> "users", "42"
01 WS-SEGMENTS.
    05 WS-SEG-COUNT             PIC 9(4) COMP.
    05 WS-SEG                   PIC X(128) OCCURS 16 TIMES.
01 WS-REQUEST-SEGMENTS.
    05 RQ-SEG-COUNT             PIC 9(4) COMP.
    05 RQ-SEG                   PIC X(128) OCCURS 16 TIMES.
01 WS-ROUTE-SEGMENTS.
    05 RS-SEG-COUNT             PIC 9(4) COMP.
    05 RS-SEG                   PIC X(128) OCCURS 16 TIMES.
01 WS-CAPTURES.
    05 WS-CAP-COUNT             PIC 9(4) COMP.
    05 WS-CAP OCCURS 8 TIMES.
        10 WS-CAP-KEY           PIC X(32).
        10 WS-CAP-VAL           PIC X(128).
01 WS-PATH                      PIC X(256).
01 WS-TOKEN                     PIC X(128).
01 WS-LEN                       PIC 9(4) COMP.
01 WS-PTR                       PIC 9(4) COMP.
01 WS-TOO-MANY                  PIC X.
01 WS-MATCHED                   PIC X.
01 WS-BRACE                     PIC 9(4) COMP.
01 R                            PIC 9(4) COMP.
01 S                            PIC 9(4) COMP.
01 WS-ALLOW-COUNT               PIC 9(4) COMP.
01 WS-ALLOWED                   PIC X(8) OCCURS 8 TIMES.
01 WS-METHOD                    PIC X(8).
LINKAGE SECTION.
COPY "request.cpy".
01 L-STATUS                     PIC 9(3).
PROCEDURE DIVISION USING HTTP-REQUEST L-STATUS.
    IF RT-LOADED NOT = "Y"
        CALL "RouteTable" USING ROUTE-TABLE
    END-IF
    MOVE 404 TO L-STATUS
    MOVE SPACES TO REQ-ALLOW REQ-ROUTE-GROUP
    MOVE 0 TO WS-ALLOW-COUNT
    MOVE REQ-PATH TO WS-PATH
    PERFORM SPLIT-PATH
    IF WS-TOO-MANY = "Y"
        GOBACK
    END-IF
    MOVE WS-SEGMENTS TO WS-REQUEST-SEGMENTS

    *> First match wins, top to bottom, like Laravel
    PERFORM VARYING R FROM 1 BY 1 UNTIL R > RT-COUNT
        MOVE RT-URI(R) TO WS-PATH
        PERFORM SPLIT-PATH
        MOVE WS-SEGMENTS TO WS-ROUTE-SEGMENTS
        PERFORM MATCH-SEGMENTS
        IF WS-MATCHED = "Y"
            IF RT-METHOD(R) = REQ-METHOD
               OR (RT-METHOD(R) = "GET" AND REQ-METHOD = "HEAD")
                MOVE RT-CONTROLLER(R) TO REQ-CONTROLLER
                MOVE RT-ACTION(R) TO REQ-ACTION
                MOVE RT-MIDDLEWARE(R) TO REQ-MIDDLEWARE
                MOVE RT-GROUP(R) TO REQ-ROUTE-GROUP
                PERFORM VARYING S FROM 1 BY 1 UNTIL S > WS-CAP-COUNT
                    MOVE WS-CAP-KEY(S) TO REQ-PARAM-KEY(S)
                    MOVE WS-CAP-VAL(S) TO REQ-PARAM-VAL(S)
                END-PERFORM
                MOVE WS-CAP-COUNT TO REQ-PARAM-COUNT
                MOVE 200 TO L-STATUS
                GOBACK
            END-IF
            *> The path exists, just not for this method
            MOVE 405 TO L-STATUS
            PERFORM ALLOW-METHOD
        END-IF
    END-PERFORM
    IF L-STATUS = 405
        PERFORM JOIN-ALLOWED
    END-IF
    GOBACK.

SPLIT-PATH.
    INITIALIZE WS-SEGMENTS
    MOVE "N" TO WS-TOO-MANY
    MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-PATH TRAILING)) TO WS-LEN
    MOVE 1 TO WS-PTR
    PERFORM UNTIL WS-PTR > WS-LEN
        MOVE SPACES TO WS-TOKEN
        UNSTRING WS-PATH(1:WS-LEN) DELIMITED BY "/"
            INTO WS-TOKEN
            WITH POINTER WS-PTR
        END-UNSTRING
        IF WS-TOKEN NOT = SPACES
            IF WS-SEG-COUNT < 16
                ADD 1 TO WS-SEG-COUNT
                MOVE WS-TOKEN TO WS-SEG(WS-SEG-COUNT)
            ELSE
                MOVE "Y" TO WS-TOO-MANY
            END-IF
        END-IF
    END-PERFORM.

MATCH-SEGMENTS.
    MOVE "N" TO WS-MATCHED
    MOVE 0 TO WS-CAP-COUNT
    IF RS-SEG-COUNT NOT = RQ-SEG-COUNT
        EXIT PARAGRAPH
    END-IF
    PERFORM VARYING S FROM 1 BY 1 UNTIL S > RS-SEG-COUNT
        IF RS-SEG(S)(1:1) = "{"
            *> {id}: capture this segment as a route parameter
            MOVE 0 TO WS-BRACE
            INSPECT RS-SEG(S) TALLYING WS-BRACE
                FOR CHARACTERS BEFORE INITIAL "}"
            IF WS-CAP-COUNT < 8
                ADD 1 TO WS-CAP-COUNT
                MOVE SPACES TO WS-CAP-KEY(WS-CAP-COUNT)
                IF WS-BRACE > 1
                    MOVE RS-SEG(S)(2:WS-BRACE - 1)
                        TO WS-CAP-KEY(WS-CAP-COUNT)
                END-IF
                MOVE RQ-SEG(S) TO WS-CAP-VAL(WS-CAP-COUNT)
            END-IF
        ELSE
            IF RS-SEG(S) NOT = RQ-SEG(S)
                EXIT PARAGRAPH
            END-IF
        END-IF
    END-PERFORM
    MOVE "Y" TO WS-MATCHED.
ALLOW-METHOD.
    *> For the 405's Allow header: each method once, HEAD with GET
    MOVE RT-METHOD(R) TO WS-METHOD
    PERFORM ADD-ALLOWED
    IF RT-METHOD(R) = "GET"
        MOVE "HEAD" TO WS-METHOD
        PERFORM ADD-ALLOWED
    END-IF.

ADD-ALLOWED.
    PERFORM VARYING S FROM 1 BY 1 UNTIL S > WS-ALLOW-COUNT
        IF WS-ALLOWED(S) = WS-METHOD
            EXIT PARAGRAPH
        END-IF
    END-PERFORM
    IF WS-ALLOW-COUNT < 8
        ADD 1 TO WS-ALLOW-COUNT
        MOVE WS-METHOD TO WS-ALLOWED(WS-ALLOW-COUNT)
    END-IF.

JOIN-ALLOWED.
    *> "GET, HEAD, PUT, PATCH, DELETE"
    MOVE SPACES TO REQ-ALLOW
    MOVE 1 TO WS-PTR
    PERFORM VARYING S FROM 1 BY 1 UNTIL S > WS-ALLOW-COUNT
        IF S > 1
            STRING ", " DELIMITED BY SIZE
                INTO REQ-ALLOW WITH POINTER WS-PTR
            END-STRING
        END-IF
        STRING WS-ALLOWED(S) DELIMITED BY SPACE
            INTO REQ-ALLOW WITH POINTER WS-PTR
        END-STRING
    END-PERFORM.

END PROGRAM Router.
