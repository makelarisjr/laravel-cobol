*> ===============================================================
*> artisan: the command line, as in `php artisan`.
*>   ./artisan route:list             list the routes
*>   ./artisan make:controller Name   generate a controller
*>   ./artisan migrate                create missing tables
*>   ./artisan migrate:fresh          recreate every table, empty
*>   ./artisan down | up              maintenance mode on / off
*>   ./artisan serve [--port=8000]    start the development server
*>   ./artisan test                   run the feature tests
*> ===============================================================
IDENTIFICATION DIVISION.
PROGRAM-ID. Artisan.
ENVIRONMENT DIVISION.
CONFIGURATION SECTION.
SPECIAL-NAMES.
    CLASS PROGRAM-NAME-CHAR IS "A" THRU "Z" "a" THRU "z" "0" THRU "9".
INPUT-OUTPUT SECTION.
FILE-CONTROL.
    SELECT STUB-FILE ASSIGN TO "stubs/controller.stub"
        ORGANIZATION LINE SEQUENTIAL
        FILE STATUS WS-FS.
    SELECT TARGET-FILE ASSIGN TO DYNAMIC WS-TARGET-PATH
        ORGANIZATION LINE SEQUENTIAL
        FILE STATUS WS-FS.
DATA DIVISION.
FILE SECTION.
FD STUB-FILE.
01 STUB-LINE                    PIC X(256).
FD TARGET-FILE.
01 TARGET-LINE                  PIC X(256).
WORKING-STORAGE SECTION.
COPY "routes.cpy".
01 WS-FS                        PIC XX.
01 WS-ARGC                      PIC 9(4).
01 WS-COMMAND                   PIC X(64).
01 WS-ARG                       PIC X(256).
01 WS-EXIT-CODE                 PIC S9(4) COMP.
01 WS-NAME                      PIC X(64).
01 WS-NAME-LEN                  PIC 9(4) COMP.
01 WS-TARGET-PATH               PIC X(256).
01 WS-FILE-INFO                 PIC X(16).
01 WS-LINE                      PIC X(256).
01 WS-NEW-LINE                  PIC X(256).
01 WS-BEFORE                    PIC 9(4) COMP.
01 WS-PORT                      PIC X(8).
01 WS-PORT-LEN                  PIC 9(4) COMP.
01 WS-SYSTEM-COMMAND            PIC X(256).
01 I                            PIC 9(4) COMP.
01 WS-METHOD                    PIC X(10).
01 WS-URI                       PIC X(128).
01 WS-ACTION                    PIC X(64).
01 WS-OUT                       PIC X(120).
01 WS-DOTS                      PIC X(120) VALUE ALL ".".
01 WS-LEFT-LEN                  PIC S9(4) COMP.
01 WS-RIGHT-LEN                 PIC S9(4) COMP.
01 WS-DOT-LEN                   PIC S9(4) COMP.
01 WS-COUNT-EDIT                PIC Z(3)9.
PROCEDURE DIVISION.
    MOVE SPACES TO WS-COMMAND WS-ARG
    ACCEPT WS-ARGC FROM ARGUMENT-NUMBER
    IF WS-ARGC >= 1
        ACCEPT WS-COMMAND FROM ARGUMENT-VALUE
    END-IF
    IF WS-ARGC >= 2
        ACCEPT WS-ARG FROM ARGUMENT-VALUE
    END-IF
    MOVE 0 TO WS-EXIT-CODE
    EVALUATE WS-COMMAND
        WHEN SPACES
        WHEN "list"
            PERFORM SHOW-HELP
        WHEN "route:list"
            PERFORM ROUTE-LIST
        WHEN "make:controller"
            PERFORM MAKE-CONTROLLER
        WHEN "migrate"
            DISPLAY " "
            DISPLAY "   INFO  Running migrations."
            DISPLAY " "
            CALL "Migrate" USING "migrate" "Y"
            MOVE RETURN-CODE TO WS-EXIT-CODE
            DISPLAY " "
        WHEN "migrate:fresh"
            DISPLAY " "
            DISPLAY "   INFO  Dropping all tables and creating them again."
            DISPLAY " "
            CALL "Migrate" USING "fresh" "Y"
            MOVE RETURN-CODE TO WS-EXIT-CODE
            DISPLAY " "
        WHEN "down"
            CALL "MaintenanceMode" USING "down"
            DISPLAY " "
            IF RETURN-CODE = 0
                DISPLAY "   INFO  Application is now in maintenance mode."
            ELSE
                DISPLAY "   INFO  Application is already down."
            END-IF
            DISPLAY " "
        WHEN "up"
            CALL "MaintenanceMode" USING "up"
            DISPLAY " "
            IF RETURN-CODE = 0
                DISPLAY "   INFO  Application is now live."
            ELSE
                DISPLAY "   INFO  Application is already up."
            END-IF
            DISPLAY " "
        WHEN "serve"
            PERFORM SERVE
        WHEN "test"
            CALL "SYSTEM" USING "build/run-tests"
            IF RETURN-CODE NOT = 0
                MOVE 1 TO WS-EXIT-CODE
            END-IF
        WHEN OTHER
            DISPLAY " "
            DISPLAY "   ERROR  Command """ FUNCTION TRIM(WS-COMMAND)
                    """ is not defined."
            DISPLAY " "
            MOVE 1 TO WS-EXIT-CODE
    END-EVALUATE
    MOVE WS-EXIT-CODE TO RETURN-CODE
    STOP RUN.

SHOW-HELP.
    DISPLAY " "
    DISPLAY "  Laravel COBOL"
    DISPLAY " "
    DISPLAY "  Usage:"
    DISPLAY "    ./artisan <command> [argument]"
    DISPLAY " "
    DISPLAY "  Available commands:"
    DISPLAY "    down              Put the application into maintenance mode"
    DISPLAY "    serve             Serve the application on a development server"
    DISPLAY "    test              Run the feature tests"
    DISPLAY "    up                Bring the application out of maintenance mode"
    DISPLAY "   make"
    DISPLAY "    make:controller   Create a new controller program"
    DISPLAY "   migrate"
    DISPLAY "    migrate           Create the tables that do not exist yet"
    DISPLAY "    migrate:fresh     Drop all tables and create them again"
    DISPLAY "   route"
    DISPLAY "    route:list        List all registered routes"
    DISPLAY " ".

ROUTE-LIST.
    CALL "RouteTable" USING ROUTE-TABLE
    DISPLAY " "
    PERFORM VARYING I FROM 1 BY 1 UNTIL I > RT-COUNT
        IF RT-METHOD(I) = "GET"
            MOVE "GET|HEAD" TO WS-METHOD
        ELSE
            MOVE RT-METHOD(I) TO WS-METHOD
        END-IF
        *> Laravel prints "users/{id}", without the leading slash
        IF RT-URI(I) = "/"
            MOVE "/" TO WS-URI
        ELSE
            MOVE RT-URI(I)(2:) TO WS-URI
        END-IF
        MOVE SPACES TO WS-ACTION
        STRING RT-CONTROLLER(I) DELIMITED BY SPACE
               "@" DELIMITED BY SIZE
               RT-ACTION(I) DELIMITED BY SPACE
            INTO WS-ACTION
        END-STRING
        MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-URI TRAILING)) TO WS-LEFT-LEN
        MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-ACTION TRAILING))
            TO WS-RIGHT-LEN
        MOVE SPACES TO WS-OUT
        MOVE WS-METHOD TO WS-OUT(3:10)
        MOVE WS-URI(1:WS-LEFT-LEN) TO WS-OUT(13:WS-LEFT-LEN)
        ADD 12 TO WS-LEFT-LEN
        COMPUTE WS-DOT-LEN = 80 - WS-LEFT-LEN - WS-RIGHT-LEN - 2
        IF WS-DOT-LEN < 3
            MOVE 3 TO WS-DOT-LEN
        END-IF
        MOVE WS-DOTS(1:WS-DOT-LEN) TO WS-OUT(WS-LEFT-LEN + 2:WS-DOT-LEN)
        MOVE WS-ACTION(1:WS-RIGHT-LEN)
            TO WS-OUT(WS-LEFT-LEN + WS-DOT-LEN + 3:WS-RIGHT-LEN)
        DISPLAY FUNCTION TRIM(WS-OUT TRAILING)
    END-PERFORM
    MOVE RT-COUNT TO WS-COUNT-EDIT
    DISPLAY " "
    DISPLAY "                                                 Showing ["
            FUNCTION TRIM(WS-COUNT-EDIT) "] routes"
    DISPLAY " ".

MAKE-CONTROLLER.
    MOVE FUNCTION TRIM(WS-ARG) TO WS-NAME
    MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-NAME TRAILING)) TO WS-NAME-LEN
    DISPLAY " "
    IF WS-NAME-LEN = 0
        DISPLAY "   ERROR  Not enough arguments (missing: ""name"")."
        DISPLAY " "
        MOVE 1 TO WS-EXIT-CODE
        EXIT PARAGRAPH
    END-IF
    *> A controller is a COBOL program, so its name must be a valid
    *> PROGRAM-ID: letters and digits, at most 31 characters
    IF WS-NAME-LEN > 31
       OR WS-NAME(1:WS-NAME-LEN) IS NOT PROGRAM-NAME-CHAR
       OR WS-NAME(1:1) IS NOT ALPHABETIC-UPPER
        DISPLAY "   ERROR  A controller name must start with a capital"
                " letter, use only letters and digits,"
        DISPLAY "          and be at most 31 characters long"
                " (it becomes a COBOL PROGRAM-ID)."
        DISPLAY " "
        MOVE 1 TO WS-EXIT-CODE
        EXIT PARAGRAPH
    END-IF
    MOVE SPACES TO WS-TARGET-PATH
    STRING "app/Http/Controllers/" WS-NAME(1:WS-NAME-LEN) ".cbl"
        DELIMITED BY SIZE INTO WS-TARGET-PATH
    END-STRING
    CALL "CBL_CHECK_FILE_EXIST" USING WS-TARGET-PATH WS-FILE-INFO
    IF RETURN-CODE = 0
        DISPLAY "   ERROR  Controller [" FUNCTION TRIM(WS-TARGET-PATH)
                "] already exists."
        DISPLAY " "
        MOVE 1 TO WS-EXIT-CODE
        EXIT PARAGRAPH
    END-IF
    OPEN INPUT STUB-FILE
    IF WS-FS NOT = "00"
        DISPLAY "   ERROR  stubs/controller.stub is missing."
        DISPLAY " "
        MOVE 1 TO WS-EXIT-CODE
        EXIT PARAGRAPH
    END-IF
    OPEN OUTPUT TARGET-FILE
    PERFORM UNTIL EXIT
        READ STUB-FILE
            AT END EXIT PERFORM
        END-READ
        MOVE STUB-LINE TO WS-LINE
        PERFORM REPLACE-CLASS-NAME
        MOVE WS-LINE TO TARGET-LINE
        WRITE TARGET-LINE
    END-PERFORM
    CLOSE STUB-FILE TARGET-FILE
    DISPLAY "   INFO  Controller [" FUNCTION TRIM(WS-TARGET-PATH)
            "] created successfully."
    DISPLAY " "
    DISPLAY "         Next: add a route in routes/web.txt, then run make."
    DISPLAY " ".

REPLACE-CLASS-NAME.
    *> Swap every "{{ class }}" in the stub for the controller name
    PERFORM UNTIL EXIT
        MOVE 0 TO WS-BEFORE
        INSPECT WS-LINE TALLYING WS-BEFORE
            FOR CHARACTERS BEFORE INITIAL "{{ class }}"
        IF WS-BEFORE >= LENGTH OF WS-LINE
            EXIT PERFORM
        END-IF
        MOVE SPACES TO WS-NEW-LINE
        IF WS-BEFORE > 0
            MOVE WS-LINE(1:WS-BEFORE) TO WS-NEW-LINE(1:WS-BEFORE)
        END-IF
        MOVE WS-NAME(1:WS-NAME-LEN)
            TO WS-NEW-LINE(WS-BEFORE + 1:WS-NAME-LEN)
        IF WS-BEFORE + 12 <= LENGTH OF WS-LINE
            MOVE WS-LINE(WS-BEFORE + 12:)
                TO WS-NEW-LINE(WS-BEFORE + WS-NAME-LEN + 1:)
        END-IF
        MOVE WS-NEW-LINE TO WS-LINE
    END-PERFORM.

SERVE.
    MOVE "8000" TO WS-PORT
    IF WS-ARG(1:7) = "--port="
        MOVE FUNCTION TRIM(WS-ARG(8:)) TO WS-PORT
        MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-PORT TRAILING))
            TO WS-PORT-LEN
        IF WS-PORT-LEN = 0 OR WS-PORT-LEN > 5
            MOVE "x" TO WS-PORT
            MOVE 1 TO WS-PORT-LEN
        END-IF
        IF WS-PORT(1:WS-PORT-LEN) IS NOT NUMERIC
            DISPLAY "   ERROR  --port must be a number."
            MOVE 1 TO WS-EXIT-CODE
            EXIT PARAGRAPH
        END-IF
    END-IF
    MOVE SPACES TO WS-SYSTEM-COMMAND
    STRING "python3 bootstrap/serve.py " WS-PORT
        DELIMITED BY SIZE INTO WS-SYSTEM-COMMAND
    END-STRING
    CALL "SYSTEM" USING WS-SYSTEM-COMMAND
    IF RETURN-CODE NOT = 0
        MOVE 1 TO WS-EXIT-CODE
    END-IF.
END PROGRAM Artisan.
