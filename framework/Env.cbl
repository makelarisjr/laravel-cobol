*> ===============================================================
*> Env: env('KEY', 'default').
*> A real environment variable wins over .env, as with phpdotenv.
*>   CALL "Env" USING "APP_NAME" "Laravel COBOL" WS-RESULT
*> ===============================================================
IDENTIFICATION DIVISION.
PROGRAM-ID. Env.
ENVIRONMENT DIVISION.
INPUT-OUTPUT SECTION.
FILE-CONTROL.
    SELECT OPTIONAL DOTENV-FILE ASSIGN TO ".env"
        ORGANIZATION LINE SEQUENTIAL
        FILE STATUS WS-FS.
DATA DIVISION.
FILE SECTION.
FD DOTENV-FILE.
01 DOTENV-LINE                  PIC X(512).
WORKING-STORAGE SECTION.
01 WS-FS                        PIC XX.
01 WS-LOADED                    PIC X VALUE "N".
01 WS-ENTRY-COUNT               PIC 9(4) COMP VALUE 0.
01 WS-ENTRIES.
    05 WS-ENTRY OCCURS 64 TIMES.
        10 WS-ENTRY-KEY         PIC X(64).
        10 WS-ENTRY-VAL         PIC X(256).
01 WS-KEY                       PIC X(64).
01 WS-VAL                       PIC X(256).
01 WS-TMP                       PIC X(256).
01 WS-LINE                      PIC X(512).
01 WS-EQ                        PIC 9(4) COMP.
01 WS-LEN                       PIC 9(4) COMP.
01 I                            PIC 9(4) COMP.
LINKAGE SECTION.
01 L-KEY                        PIC X ANY LENGTH.
01 L-DEFAULT                    PIC X ANY LENGTH.
01 L-RESULT                     PIC X ANY LENGTH.
PROCEDURE DIVISION USING L-KEY L-DEFAULT L-RESULT.
    MOVE L-KEY TO WS-KEY
    MOVE SPACES TO WS-VAL
    ACCEPT WS-VAL FROM ENVIRONMENT WS-KEY
        ON EXCEPTION
            PERFORM LOOKUP-DOTENV
    END-ACCEPT
    MOVE WS-VAL TO L-RESULT
    GOBACK.

LOOKUP-DOTENV.
    IF WS-LOADED = "N"
        PERFORM LOAD-DOTENV
    END-IF
    MOVE L-DEFAULT TO WS-VAL
    PERFORM VARYING I FROM 1 BY 1 UNTIL I > WS-ENTRY-COUNT
        IF WS-ENTRY-KEY(I) = WS-KEY
            MOVE WS-ENTRY-VAL(I) TO WS-VAL
            EXIT PERFORM
        END-IF
    END-PERFORM.

LOAD-DOTENV.
    MOVE "Y" TO WS-LOADED
    OPEN INPUT DOTENV-FILE
    PERFORM UNTIL EXIT
        READ DOTENV-FILE
            AT END EXIT PERFORM
        END-READ
        MOVE FUNCTION TRIM(DOTENV-LINE) TO WS-LINE
        IF WS-LINE = SPACES OR WS-LINE(1:1) = "#"
            EXIT PERFORM CYCLE
        END-IF
        MOVE 0 TO WS-EQ
        INSPECT WS-LINE TALLYING WS-EQ FOR CHARACTERS BEFORE INITIAL "="
        IF WS-EQ = 0 OR WS-EQ >= LENGTH OF WS-LINE - 1
            EXIT PERFORM CYCLE
        END-IF
        IF WS-ENTRY-COUNT < 64
            ADD 1 TO WS-ENTRY-COUNT
            MOVE FUNCTION TRIM(WS-LINE(1:WS-EQ))
                TO WS-ENTRY-KEY(WS-ENTRY-COUNT)
            MOVE FUNCTION TRIM(WS-LINE(WS-EQ + 2:)) TO WS-VAL
            PERFORM STRIP-QUOTES
            MOVE WS-VAL TO WS-ENTRY-VAL(WS-ENTRY-COUNT)
        END-IF
    END-PERFORM
    CLOSE DOTENV-FILE.

STRIP-QUOTES.
    *> APP_NAME="Laravel COBOL" -> Laravel COBOL
    MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-VAL TRAILING)) TO WS-LEN
    IF WS-LEN >= 2
        IF (WS-VAL(1:1) = '"' OR WS-VAL(1:1) = "'")
           AND WS-VAL(WS-LEN:1) = WS-VAL(1:1)
            MOVE SPACES TO WS-TMP
            IF WS-LEN > 2
                MOVE WS-VAL(2:WS-LEN - 2) TO WS-TMP
            END-IF
            MOVE WS-TMP TO WS-VAL
        END-IF
    END-IF.
END PROGRAM Env.
