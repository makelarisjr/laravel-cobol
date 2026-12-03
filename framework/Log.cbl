*> ===============================================================
*> Log.cbl: Laravel's Log facade, with the single and stderr
*> channels of config/logging.php.
*>   CALL "Log" USING "error" WS-MESSAGE      Log::error($message)
*>   CALL "LogError" USING WS-MESSAGE         the same, shorter; also
*>   LogWarning, LogInfo, LogDebug            Log::warning() and so on
*>
*> A line is Monolog's, as Laravel writes it:
*>   [2026-12-03 20:56:48] production.ERROR: Table [posts] does not exist.
*> The time is UTC, from Clock (so FreezeTime and Travel move it),
*> and "production" is APP_ENV.
*>
*> Settings, from the environment or .env:
*>   LOG_CHANNEL  single (the default): append to LOG_PATH
*>                stderr: write to standard error, for a container
*>                null: write nothing
*>   LOG_PATH     storage/logs/laravel.log
*>   LOG_LEVEL    the least severe level written, debug by default.
*>                The levels, most severe first, are RFC 5424's:
*>                emergency alert critical error warning notice info
*>                debug.
*>
*> Lines are appended to the file, so processes logging at once
*> don't overwrite each other. A message keeps its line breaks, as
*> Laravel's do; any other control character (a tab, a carriage
*> return) becomes a space, since a line sequential file refuses
*> them. A message longer than 8,000 characters is cut there and
*> ends with "[truncated]".
*> A log that can't be opened doesn't fail the caller: the line
*> goes to standard error instead, with the reason.
*> ===============================================================
IDENTIFICATION DIVISION.
PROGRAM-ID. Log.
ENVIRONMENT DIVISION.
INPUT-OUTPUT SECTION.
FILE-CONTROL.
    SELECT OPTIONAL LOG-FILE ASSIGN TO DYNAMIC WS-PATH
        ORGANIZATION LINE SEQUENTIAL
        FILE STATUS WS-FS.
DATA DIVISION.
FILE SECTION.
FD LOG-FILE.
01 LOG-LINE                     PIC X(8192).
WORKING-STORAGE SECTION.
01 WS-FS                        PIC XX.
01 WS-PATH                      PIC X(256).
01 WS-CHANNEL                   PIC X(16).
01 WS-MINIMUM                   PIC X(16).
01 WS-ENV                       PIC X(64).
01 WS-LEVEL                     PIC X(16).
01 WS-LEVEL-UPPER               PIC X(16).
01 WS-RANK                      PIC 9.
01 WS-MINIMUM-RANK              PIC 9.
01 WS-SECONDS                   PIC 9(12).
01 WS-TIME                      PIC X(19).
01 WS-LINE                      PIC X(8192).
01 WS-PREFIX-LEN                PIC 9(4) COMP.
01 WS-ROOM                      PIC 9(4) COMP.
01 WS-MESSAGE-LEN               PIC 9(8) COMP.
01 WS-LINE-LEN                  PIC 9(4) COMP.
01 WS-TRUNCATED                 PIC X.
01 WS-TRUNCATED-MARK            PIC X(12) VALUE " [truncated]".
01 WS-ATTEMPT                   PIC 9(2).
01 I                            PIC 9(4) COMP.
01 WS-START                     PIC 9(4) COMP.
01 WS-SEGMENT-LEN               PIC 9(4) COMP.
01 WS-NANOSECONDS               PIC 9(18) COMP-5.
*> The framework's own message, for a level that doesn't exist
01 WS-OWN                       PIC X.
01 WS-OWN-TEXT                  PIC X(200).
01 WS-RESULT                    PIC 9.
LINKAGE SECTION.
01 L-LEVEL                      PIC X ANY LENGTH.
01 L-MESSAGE                    PIC X ANY LENGTH.
PROCEDURE DIVISION USING L-LEVEL L-MESSAGE.
    MOVE FUNCTION LOWER-CASE(FUNCTION TRIM(L-LEVEL)) TO WS-LEVEL
    PERFORM RANK-OF-LEVEL
    MOVE "N" TO WS-OWN
    MOVE 0 TO WS-RESULT
    IF WS-RANK = 0
        *> Monolog throws for a level it doesn't know, and the handler
        *> reports that: an error entry saying so, in place of the
        *> message, and RETURN-CODE 1
        MOVE SPACES TO WS-OWN-TEXT
        STRING 'Level "' FUNCTION TRIM(L-LEVEL)
               '" is not defined, use one of: emergency, alert, '
               'critical, error, warning, notice, info, debug'
            DELIMITED BY SIZE INTO WS-OWN-TEXT
        END-STRING
        MOVE "Y" TO WS-OWN
        MOVE 1 TO WS-RESULT
        MOVE "error" TO WS-LEVEL
        PERFORM RANK-OF-LEVEL
    END-IF
    CALL "Env" USING "LOG_CHANNEL" "single" WS-CHANNEL
    IF WS-CHANNEL = SPACES
        MOVE "single" TO WS-CHANNEL
    END-IF
    MOVE FUNCTION LOWER-CASE(WS-CHANNEL) TO WS-CHANNEL
    IF WS-CHANNEL = "null"
        MOVE WS-RESULT TO RETURN-CODE
        GOBACK
    END-IF
    CALL "Env" USING "LOG_LEVEL" "debug" WS-MINIMUM
    MOVE FUNCTION LOWER-CASE(FUNCTION TRIM(WS-MINIMUM)) TO WS-MINIMUM
    PERFORM RANK-OF-MINIMUM
    IF WS-RANK > WS-MINIMUM-RANK
        MOVE WS-RESULT TO RETURN-CODE
        GOBACK
    END-IF
    PERFORM FORMAT-LINE
    EVALUATE WS-CHANNEL
        WHEN "stderr"
            DISPLAY WS-LINE(1:WS-LINE-LEN) UPON SYSERR
        WHEN OTHER
            *> "single", and anything unknown: Laravel would fall
            *> back to its emergency log, the same file
            PERFORM WRITE-TO-FILE
    END-EVALUATE
    MOVE WS-RESULT TO RETURN-CODE
    GOBACK.

RANK-OF-LEVEL.
    *> 1 is the most severe
    EVALUATE WS-LEVEL
        WHEN "emergency" MOVE 1 TO WS-RANK
        WHEN "alert"     MOVE 2 TO WS-RANK
        WHEN "critical"  MOVE 3 TO WS-RANK
        WHEN "error"     MOVE 4 TO WS-RANK
        WHEN "warning"   MOVE 5 TO WS-RANK
        WHEN "notice"    MOVE 6 TO WS-RANK
        WHEN "info"      MOVE 7 TO WS-RANK
        WHEN "debug"     MOVE 8 TO WS-RANK
        WHEN OTHER       MOVE 0 TO WS-RANK
    END-EVALUATE.

RANK-OF-MINIMUM.
    EVALUATE WS-MINIMUM
        WHEN "emergency" MOVE 1 TO WS-MINIMUM-RANK
        WHEN "alert"     MOVE 2 TO WS-MINIMUM-RANK
        WHEN "critical"  MOVE 3 TO WS-MINIMUM-RANK
        WHEN "error"     MOVE 4 TO WS-MINIMUM-RANK
        WHEN "warning"   MOVE 5 TO WS-MINIMUM-RANK
        WHEN "notice"    MOVE 6 TO WS-MINIMUM-RANK
        WHEN "info"      MOVE 7 TO WS-MINIMUM-RANK
        WHEN OTHER       MOVE 8 TO WS-MINIMUM-RANK
    END-EVALUATE.

FORMAT-LINE.
    *> "[2026-12-03 20:56:48] production.ERROR: "
    CALL "Clock" USING "now" WS-SECONDS
    CALL "DateTimeString" USING WS-SECONDS WS-TIME
    CALL "Env" USING "APP_ENV" "production" WS-ENV
    IF WS-ENV = SPACES
        MOVE "production" TO WS-ENV
    END-IF
    MOVE FUNCTION UPPER-CASE(WS-LEVEL) TO WS-LEVEL-UPPER
    MOVE SPACES TO WS-LINE
    MOVE 1 TO WS-PREFIX-LEN
    STRING "[" WS-TIME "] " DELIMITED BY SIZE
           FUNCTION TRIM(WS-ENV) DELIMITED BY SIZE
           "." DELIMITED BY SIZE
           FUNCTION TRIM(WS-LEVEL-UPPER) DELIMITED BY SIZE
           ": " DELIMITED BY SIZE
        INTO WS-LINE WITH POINTER WS-PREFIX-LEN
    END-STRING
    SUBTRACT 1 FROM WS-PREFIX-LEN
    *> The message, whole if it fits
    MOVE 0 TO WS-MESSAGE-LEN
    EVALUATE TRUE
        WHEN WS-OWN = "Y"
            MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-OWN-TEXT TRAILING))
                TO WS-MESSAGE-LEN
        WHEN L-MESSAGE NOT = SPACES
            MOVE FUNCTION LENGTH(FUNCTION TRIM(L-MESSAGE TRAILING))
                TO WS-MESSAGE-LEN
    END-EVALUATE
    COMPUTE WS-ROOM = 8000 - WS-PREFIX-LEN
    MOVE "N" TO WS-TRUNCATED
    IF WS-MESSAGE-LEN > WS-ROOM
        MOVE WS-ROOM TO WS-MESSAGE-LEN
        MOVE "Y" TO WS-TRUNCATED
    END-IF
    MOVE WS-PREFIX-LEN TO WS-LINE-LEN
    IF WS-MESSAGE-LEN > 0
        IF WS-OWN = "Y"
            MOVE WS-OWN-TEXT(1:WS-MESSAGE-LEN)
                TO WS-LINE(WS-LINE-LEN + 1:WS-MESSAGE-LEN)
        ELSE
            MOVE L-MESSAGE(1:WS-MESSAGE-LEN)
                TO WS-LINE(WS-LINE-LEN + 1:WS-MESSAGE-LEN)
        END-IF
        ADD WS-MESSAGE-LEN TO WS-LINE-LEN
    END-IF
    IF WS-TRUNCATED = "Y"
        MOVE WS-TRUNCATED-MARK
            TO WS-LINE(WS-LINE-LEN + 1:LENGTH OF WS-TRUNCATED-MARK)
        ADD LENGTH OF WS-TRUNCATED-MARK TO WS-LINE-LEN
    END-IF
    *> Line breaks stay (as X"0A", written as separate lines); other
    *> control characters become spaces
    PERFORM VARYING I FROM 1 BY 1 UNTIL I > WS-LINE-LEN
        IF WS-LINE(I:1) < " " AND WS-LINE(I:1) NOT = X"0A"
            MOVE SPACE TO WS-LINE(I:1)
        END-IF
    END-PERFORM.

WRITE-TO-FILE.
    CALL "Env" USING "LOG_PATH" "storage/logs/laravel.log" WS-PATH
    IF WS-PATH = SPACES
        MOVE "storage/logs/laravel.log" TO WS-PATH
    END-IF
    *> Another process may hold the file for a moment (status 61):
    *> try again for up to half a second before giving up on it
    PERFORM VARYING WS-ATTEMPT FROM 1 BY 1 UNTIL WS-ATTEMPT > 10
        OPEN EXTEND SHARING WITH ALL OTHER LOG-FILE
        IF WS-FS(1:1) = "0"
            EXIT PERFORM
        END-IF
        IF WS-FS NOT = "61"
            EXIT PERFORM
        END-IF
        MOVE 50000000 TO WS-NANOSECONDS
        CALL "CBL_GC_NANOSLEEP" USING WS-NANOSECONDS
    END-PERFORM
    IF WS-FS(1:1) NOT = "0"
        DISPLAY "Log: could not open " FUNCTION TRIM(WS-PATH)
                " (file status " WS-FS "): "
                WS-LINE(1:WS-LINE-LEN) UPON SYSERR
        EXIT PARAGRAPH
    END-IF
    *> One record per line of the message
    MOVE 1 TO WS-START
    PERFORM VARYING I FROM 1 BY 1 UNTIL I > WS-LINE-LEN + 1
        IF I > WS-LINE-LEN OR WS-LINE(I:1) = X"0A"
            COMPUTE WS-SEGMENT-LEN = I - WS-START
            MOVE SPACES TO LOG-LINE
            IF WS-SEGMENT-LEN > 0
                MOVE WS-LINE(WS-START:WS-SEGMENT-LEN) TO LOG-LINE
            END-IF
            WRITE LOG-LINE
            COMPUTE WS-START = I + 1
        END-IF
    END-PERFORM
    CLOSE LOG-FILE.
END PROGRAM Log.


IDENTIFICATION DIVISION.
PROGRAM-ID. LogError.
DATA DIVISION.
LINKAGE SECTION.
01 L-MESSAGE                    PIC X ANY LENGTH.
PROCEDURE DIVISION USING L-MESSAGE.
    CALL "Log" USING "error" L-MESSAGE
    GOBACK.
END PROGRAM LogError.


IDENTIFICATION DIVISION.
PROGRAM-ID. LogWarning.
DATA DIVISION.
LINKAGE SECTION.
01 L-MESSAGE                    PIC X ANY LENGTH.
PROCEDURE DIVISION USING L-MESSAGE.
    CALL "Log" USING "warning" L-MESSAGE
    GOBACK.
END PROGRAM LogWarning.


IDENTIFICATION DIVISION.
PROGRAM-ID. LogInfo.
DATA DIVISION.
LINKAGE SECTION.
01 L-MESSAGE                    PIC X ANY LENGTH.
PROCEDURE DIVISION USING L-MESSAGE.
    CALL "Log" USING "info" L-MESSAGE
    GOBACK.
END PROGRAM LogInfo.


IDENTIFICATION DIVISION.
PROGRAM-ID. LogDebug.
DATA DIVISION.
LINKAGE SECTION.
01 L-MESSAGE                    PIC X ANY LENGTH.
PROCEDURE DIVISION USING L-MESSAGE.
    CALL "Log" USING "debug" L-MESSAGE
    GOBACK.
END PROGRAM LogDebug.
