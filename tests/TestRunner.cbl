*> ===============================================================
*> TestRunner: runs every suite in tests/Feature (the Makefile lists
*> them in build/test-suites.txt) and prints a Pest-style report.
*> Exit code 1 if anything failed.
*> ===============================================================
IDENTIFICATION DIVISION.
PROGRAM-ID. TestRunner.
ENVIRONMENT DIVISION.
INPUT-OUTPUT SECTION.
FILE-CONTROL.
    SELECT SUITES-FILE ASSIGN TO "build/test-suites.txt"
        ORGANIZATION LINE SEQUENTIAL
        FILE STATUS WS-FS.
DATA DIVISION.
FILE SECTION.
FD SUITES-FILE.
01 SUITE-LINE                   PIC X(80).
WORKING-STORAGE SECTION.
COPY "testing.cpy".
01 WS-FS                        PIC XX.
01 WS-SUITE                     PIC X(31).
01 WS-PASSED-EDIT               PIC Z(3)9.
01 WS-FAILED-EDIT               PIC Z(3)9.
01 WS-SKIPPED-EDIT              PIC Z(3)9.
01 WS-COUNTS                    PIC X(80).
01 WS-PTR                       PIC 9(4) COMP.
01 WS-ASSERTIONS-EDIT           PIC Z(5)9.
PROCEDURE DIVISION.
    *> Like phpunit.xml: the tests run as APP_ENV=testing, and get a
    *> database and sessions of their own
    SET ENVIRONMENT "APP_ENV" TO "testing"
    SET ENVIRONMENT "DB_PATH" TO "storage/testing"
    SET ENVIRONMENT "SESSION_PATH" TO "storage/testing"
    *> ...and cheap password hashes (1 MiB, one pass), as phpunit.xml
    *> sets BCRYPT_ROUNDS=4: the tests check logic, not hash strength
    SET ENVIRONMENT "ARGON_MEMORY" TO "1024"
    SET ENVIRONMENT "ARGON_TIME" TO "1"
    *> ...and a cache in memory (CACHE_STORE=array), which It empties
    *> before every test
    SET ENVIRONMENT "CACHE_STORE" TO "array"
    *> ...and a log of their own, which It empties before every test
    SET ENVIRONMENT "LOG_CHANNEL" TO "single"
    SET ENVIRONMENT "LOG_PATH" TO "storage/testing/laravel.log"
    SET ENVIRONMENT "LOG_LEVEL" TO "debug"
    *> ...and jobs that run as they are dispatched (QUEUE_CONNECTION=
    *> sync). A test of the worker sets it to database itself.
    SET ENVIRONMENT "QUEUE_CONNECTION" TO "sync"
    MOVE 0 TO TS-PASSED TS-FAILED TS-SKIPPED TS-ASSERTIONS
    MOVE "N" TO TS-IN-TEST
    OPEN INPUT SUITES-FILE
    IF WS-FS NOT = "00"
        DISPLAY "   ERROR  build/test-suites.txt is missing. Run make."
        MOVE 1 TO RETURN-CODE
        STOP RUN
    END-IF
    PERFORM UNTIL EXIT
        READ SUITES-FILE
            AT END EXIT PERFORM
        END-READ
        IF SUITE-LINE = SPACES
            EXIT PERFORM CYCLE
        END-IF
        MOVE FUNCTION TRIM(SUITE-LINE) TO WS-SUITE
        DISPLAY " "
        DISPLAY "   " FUNCTION TRIM(WS-SUITE)
        CALL WS-SUITE
            ON EXCEPTION
                DISPLAY "  " X"E2A8AF" " could not load " FUNCTION TRIM(WS-SUITE)
                ADD 1 TO TS-FAILED
        END-CALL
        CALL "FinishTest"
    END-PERFORM
    CLOSE SUITES-FILE
    *> Leave no session file behind
    CALL "ResetSession"

    *> "Tests:    1 failed, 2 skipped, 70 passed (230 assertions)"
    MOVE TS-PASSED TO WS-PASSED-EDIT
    MOVE TS-FAILED TO WS-FAILED-EDIT
    MOVE TS-SKIPPED TO WS-SKIPPED-EDIT
    MOVE TS-ASSERTIONS TO WS-ASSERTIONS-EDIT
    MOVE SPACES TO WS-COUNTS
    MOVE 1 TO WS-PTR
    IF TS-FAILED > 0
        STRING FUNCTION TRIM(WS-FAILED-EDIT) " failed, "
            DELIMITED BY SIZE INTO WS-COUNTS WITH POINTER WS-PTR
        END-STRING
    END-IF
    IF TS-SKIPPED > 0
        STRING FUNCTION TRIM(WS-SKIPPED-EDIT) " skipped, "
            DELIMITED BY SIZE INTO WS-COUNTS WITH POINTER WS-PTR
        END-STRING
    END-IF
    STRING FUNCTION TRIM(WS-PASSED-EDIT) " passed ("
           FUNCTION TRIM(WS-ASSERTIONS-EDIT) " assertions)"
        DELIMITED BY SIZE INTO WS-COUNTS WITH POINTER WS-PTR
    END-STRING
    DISPLAY " "
    DISPLAY "  Tests:    " FUNCTION TRIM(WS-COUNTS)
    DISPLAY " "
    IF TS-FAILED > 0
        MOVE 1 TO RETURN-CODE
    ELSE
        MOVE 0 TO RETURN-CODE
    END-IF
    STOP RUN.
END PROGRAM TestRunner.
