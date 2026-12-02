*> ===============================================================
*> Migrate: create or recreate the table of every model listed in
*> database/migrations.txt.
*>   CALL "Migrate" USING "migrate" | "fresh"  "Y" (print) | "N"
*> Each model owns its schema (its copybook), so "migrating" a model
*> means asking it to create its indexed file.
*> ===============================================================
IDENTIFICATION DIVISION.
PROGRAM-ID. Migrate.
ENVIRONMENT DIVISION.
INPUT-OUTPUT SECTION.
FILE-CONTROL.
    SELECT MIGRATIONS-FILE ASSIGN TO "database/migrations.txt"
        ORGANIZATION LINE SEQUENTIAL
        FILE STATUS WS-FS.
DATA DIVISION.
FILE SECTION.
FD MIGRATIONS-FILE.
01 MIGRATION-LINE               PIC X(80).
WORKING-STORAGE SECTION.
COPY "model.cpy".
01 WS-FS                        PIC XX.
01 WS-LINE                      PIC X(80).
01 WS-MODEL                     PIC X(31).
01 WS-RESULT                    PIC X(20).
01 WS-FAILED                    PIC X.
01 WS-OUT                       PIC X(120).
01 WS-LEFT                      PIC X(120).
01 WS-DOTS                      PIC X(120) VALUE ALL ".".
01 WS-LEFT-LEN                  PIC S9(4) COMP.
01 WS-RIGHT-LEN                 PIC S9(4) COMP.
01 WS-DOT-LEN                   PIC S9(4) COMP.
LINKAGE SECTION.
01 L-OPERATION                  PIC X ANY LENGTH.
01 L-VERBOSE                    PIC X.
PROCEDURE DIVISION USING L-OPERATION L-VERBOSE.
    MOVE "N" TO WS-FAILED
    OPEN INPUT MIGRATIONS-FILE
    IF WS-FS NOT = "00"
        IF L-VERBOSE = "Y"
            DISPLAY "   ERROR  database/migrations.txt not found."
        END-IF
        MOVE 1 TO RETURN-CODE
        GOBACK
    END-IF
    PERFORM UNTIL EXIT
        READ MIGRATIONS-FILE
            AT END EXIT PERFORM
        END-READ
        MOVE FUNCTION TRIM(MIGRATION-LINE) TO WS-LINE
        IF WS-LINE = SPACES OR WS-LINE(1:1) = "#"
            EXIT PERFORM CYCLE
        END-IF
        MOVE WS-LINE TO WS-MODEL
        INITIALIZE MODEL-CALL
        MOVE L-OPERATION TO MC-OP
        CALL WS-MODEL USING MODEL-CALL
            ON EXCEPTION
                STRING "Model [" DELIMITED BY SIZE
                       WS-MODEL DELIMITED BY SPACE
                       "] was not found. Run make if it is new." DELIMITED BY SIZE
                    INTO MC-ERROR
                END-STRING
        END-CALL
        EVALUATE TRUE
            WHEN MC-ERROR NOT = SPACES
                MOVE "FAIL" TO WS-RESULT
                MOVE "Y" TO WS-FAILED
            WHEN MC-WAS-FOUND
                MOVE "ALREADY MIGRATED" TO WS-RESULT
            WHEN OTHER
                MOVE "DONE" TO WS-RESULT
        END-EVALUATE
        IF L-VERBOSE = "Y"
            PERFORM PRINT-RESULT
        END-IF
    END-PERFORM
    CLOSE MIGRATIONS-FILE
    IF WS-FAILED = "Y"
        MOVE 1 TO RETURN-CODE
    ELSE
        MOVE 0 TO RETURN-CODE
    END-IF
    GOBACK.

PRINT-RESULT.
    *> "  User  storage/database/users.dat ................ DONE"
    MOVE SPACES TO WS-LEFT
    STRING "  " DELIMITED BY SIZE
           WS-MODEL DELIMITED BY SPACE
           "  " DELIMITED BY SIZE
           MC-VALUE DELIMITED BY SPACE
        INTO WS-LEFT
    END-STRING
    MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-LEFT TRAILING)) TO WS-LEFT-LEN
    MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-RESULT TRAILING)) TO WS-RIGHT-LEN
    COMPUTE WS-DOT-LEN = 76 - WS-LEFT-LEN - WS-RIGHT-LEN - 2
    IF WS-DOT-LEN < 3
        MOVE 3 TO WS-DOT-LEN
    END-IF
    MOVE SPACES TO WS-OUT
    STRING WS-LEFT(1:WS-LEFT-LEN) " " WS-DOTS(1:WS-DOT-LEN) " "
           WS-RESULT(1:WS-RIGHT-LEN)
        DELIMITED BY SIZE INTO WS-OUT
    END-STRING
    DISPLAY FUNCTION TRIM(WS-OUT TRAILING)
    IF MC-ERROR NOT = SPACES
        DISPLAY "    " FUNCTION TRIM(MC-ERROR)
    END-IF.
END PROGRAM Migrate.
