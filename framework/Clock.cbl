*> ===============================================================
*> Clock.cbl: what time it is, as a Unix timestamp, and a way for
*> tests to move it (Carbon::setTestNow(), $this->travel()).
*>   CALL "Clock" USING "now" WS-SECONDS      now()->timestamp
*>   CALL "Clock" USING "freeze" WS-SECONDS   $this->freezeTime()
*>   CALL "Clock" USING "travel" WS-SECONDS   $this->travel(n)->seconds()
*>   CALL "Clock" USING "at" WS-SECONDS       $this->travelTo($moment): the
*>                    clock stops at that timestamp
*>   CALL "Clock" USING "back" WS-SECONDS     $this->travelBack()
*>   CALL "DateTimeString" USING WS-SECONDS WS-TEXT
*>                    Carbon::createFromTimestamp($s)->toDateTimeString():
*>                    "2026-12-03 20:56:48", in UTC (config/app.php's
*>                    default timezone)
*>   CALL "Microtime" USING WS-MICROS
*>                    microtime(true), in whole microseconds: the real
*>                    clock, for how long something took (tests'
*>                    FreezeTime and Travel don't move it)
*> ===============================================================
IDENTIFICATION DIVISION.
PROGRAM-ID. Clock.
DATA DIVISION.
WORKING-STORAGE SECTION.
01 WS-FROZEN                    PIC X VALUE "N".
01 WS-FROZEN-AT                 PIC 9(12) VALUE 0.
01 WS-OFFSET                    PIC 9(12) VALUE 0.
01 WS-NOW                       PIC X(21).
01 WS-SECONDS                   PIC 9(12).
01 WS-ZONE                      PIC 9(6).
LINKAGE SECTION.
01 L-OP                         PIC X ANY LENGTH.
01 L-SECONDS                    PIC 9(12).
PROCEDURE DIVISION USING L-OP L-SECONDS.
    EVALUATE L-OP
        WHEN "now"
            IF WS-FROZEN = "Y"
                MOVE WS-FROZEN-AT TO L-SECONDS
            ELSE
                PERFORM REAL-TIME
                COMPUTE L-SECONDS = WS-SECONDS + WS-OFFSET
            END-IF
        WHEN "freeze"
            PERFORM REAL-TIME
            COMPUTE WS-FROZEN-AT = WS-SECONDS + WS-OFFSET
            MOVE "Y" TO WS-FROZEN
            MOVE WS-FROZEN-AT TO L-SECONDS
        WHEN "travel"
            IF WS-FROZEN = "Y"
                ADD L-SECONDS TO WS-FROZEN-AT
            ELSE
                ADD L-SECONDS TO WS-OFFSET
            END-IF
        WHEN "at"
            MOVE L-SECONDS TO WS-FROZEN-AT
            MOVE "Y" TO WS-FROZEN
        WHEN "back"
            MOVE "N" TO WS-FROZEN
            MOVE 0 TO WS-OFFSET WS-FROZEN-AT
    END-EVALUATE
    GOBACK.

REAL-TIME.
    *> CURRENT-DATE is local time plus its offset from UTC
    *> ("20261202223015" ... "+0100"); a timestamp counts UTC seconds
    *> since 1970-01-01
    MOVE FUNCTION CURRENT-DATE TO WS-NOW
    COMPUTE WS-SECONDS =
        (FUNCTION INTEGER-OF-DATE(FUNCTION NUMVAL(WS-NOW(1:8)))
         - FUNCTION INTEGER-OF-DATE(19700101)) * 86400
        + FUNCTION NUMVAL(WS-NOW(9:2)) * 3600
        + FUNCTION NUMVAL(WS-NOW(11:2)) * 60
        + FUNCTION NUMVAL(WS-NOW(13:2))
    IF (WS-NOW(17:1) = "+" OR WS-NOW(17:1) = "-")
       AND WS-NOW(18:4) IS NUMERIC
        COMPUTE WS-ZONE = FUNCTION NUMVAL(WS-NOW(18:2)) * 3600
                        + FUNCTION NUMVAL(WS-NOW(20:2)) * 60
        IF WS-NOW(17:1) = "+"
            SUBTRACT WS-ZONE FROM WS-SECONDS
        ELSE
            ADD WS-ZONE TO WS-SECONDS
        END-IF
    END-IF.
END PROGRAM Clock.


IDENTIFICATION DIVISION.
PROGRAM-ID. DateTimeString.
DATA DIVISION.
WORKING-STORAGE SECTION.
01 WS-DAYS                      PIC 9(9).
01 WS-REST                      PIC 9(9).
01 WS-DATE                      PIC 9(8).
01 WS-HH                        PIC 99.
01 WS-MM                        PIC 99.
01 WS-SS                        PIC 99.
LINKAGE SECTION.
01 L-SECONDS                    PIC 9(12).
01 L-TEXT                       PIC X ANY LENGTH.
PROCEDURE DIVISION USING L-SECONDS L-TEXT.
    DIVIDE L-SECONDS BY 86400 GIVING WS-DAYS REMAINDER WS-REST
    COMPUTE WS-DATE = FUNCTION DATE-OF-INTEGER(
        WS-DAYS + FUNCTION INTEGER-OF-DATE(19700101))
    DIVIDE WS-REST BY 3600 GIVING WS-HH REMAINDER WS-REST
    DIVIDE WS-REST BY 60 GIVING WS-MM REMAINDER WS-SS
    MOVE SPACES TO L-TEXT
    STRING WS-DATE(1:4) "-" WS-DATE(5:2) "-" WS-DATE(7:2) " "
           WS-HH ":" WS-MM ":" WS-SS
        DELIMITED BY SIZE INTO L-TEXT
    END-STRING
    GOBACK.
END PROGRAM DateTimeString.


IDENTIFICATION DIVISION.
PROGRAM-ID. Microtime.
ENVIRONMENT DIVISION.
CONFIGURATION SECTION.
SPECIAL-NAMES.
    CALL-CONVENTION 8 IS STATIC-LINK.
DATA DIVISION.
WORKING-STORAGE SECTION.
*> struct timespec on 64-bit macOS and Linux: two 8-byte integers
01 WS-TIMESPEC.
    05 WS-TV-SEC                USAGE BINARY-DOUBLE.
    05 WS-TV-NSEC               USAGE BINARY-DOUBLE.
*> CLOCK_REALTIME is 0 on both
01 WS-CLOCK-ID                  USAGE BINARY-LONG VALUE 0.
01 WS-RESULT                    USAGE BINARY-LONG.
LINKAGE SECTION.
01 L-MICROS                     PIC 9(18).
PROCEDURE DIVISION USING L-MICROS.
    CALL STATIC-LINK "clock_gettime" USING BY VALUE WS-CLOCK-ID
        BY REFERENCE WS-TIMESPEC RETURNING WS-RESULT
    COMPUTE L-MICROS = WS-TV-SEC * 1000000 + WS-TV-NSEC / 1000
    GOBACK.
END PROGRAM Microtime.
