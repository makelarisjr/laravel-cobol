*> ===============================================================
*> LogTest: the Log facade. The tests write to
*> storage/testing/laravel.log (TestRunner sets LOG_PATH), which It
*> empties before each one.
*> ===============================================================
IDENTIFICATION DIVISION.
PROGRAM-ID. LogTest.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "response.cpy".
01 WS-SECONDS                   PIC 9(12).
01 WS-TIME                      PIC X(19).
01 WS-EXPECTED                  PIC X(200).
01 WS-LONG                      PIC X(9000) VALUE ALL "x".
01 WS-MESSAGE                   PIC X(64).
01 WS-CODE                      PIC 9(4).
PROCEDURE DIVISION.
    CALL "It" USING "writes Laravel's line: time, environment, level, message"
    CALL "FreezeTime"
    CALL "Clock" USING "now" WS-SECONDS
    CALL "DateTimeString" USING WS-SECONDS WS-TIME
    CALL "LogError" USING "Something broke."
    MOVE SPACES TO WS-EXPECTED
    STRING "[" WS-TIME "] testing.ERROR: Something broke."
        DELIMITED BY SIZE INTO WS-EXPECTED
    END-STRING
    CALL "AssertLogged" USING "error" WS-EXPECTED

    CALL "It" USING "formats a timestamp as Carbon's toDateTimeString, in UTC"
    MOVE 0 TO WS-SECONDS
    CALL "DateTimeString" USING WS-SECONDS WS-TIME
    CALL "AssertEquals" USING "1970-01-01 00:00:00" WS-TIME
    MOVE 1796331408 TO WS-SECONDS
    CALL "DateTimeString" USING WS-SECONDS WS-TIME
    CALL "AssertEquals" USING "2026-12-03 20:56:48" WS-TIME

    CALL "It" USING "writes every level under its own name"
    CALL "Log" USING "emergency" "one"
    CALL "Log" USING "critical" "two"
    CALL "LogWarning" USING "three"
    CALL "Log" USING "notice" "four"
    CALL "LogInfo" USING "five"
    CALL "LogDebug" USING "six"
    CALL "AssertLogged" USING "emergency" "one"
    CALL "AssertLogged" USING "critical" "two"
    CALL "AssertLogged" USING "warning" "three"
    CALL "AssertLogged" USING "notice" "four"
    CALL "AssertLogged" USING "info" "five"
    CALL "AssertLogged" USING "debug" "six"
    CALL "AssertNotLogged" USING "error" "three"

    CALL "It" USING "leaves out levels below LOG_LEVEL"
    SET ENVIRONMENT "LOG_LEVEL" TO "warning"
    CALL "LogDebug" USING "chatter"
    CALL "LogInfo" USING "more chatter"
    CALL "LogWarning" USING "disk almost full"
    CALL "LogError" USING "disk full"
    SET ENVIRONMENT "LOG_LEVEL" TO "debug"
    CALL "AssertNotLogged" USING " " "chatter"
    CALL "AssertLogged" USING "warning" "disk almost full"
    CALL "AssertLogged" USING "error" "disk full"

    CALL "It" USING "refuses a level Monolog doesn't have"
    CALL "Log" USING "loud" "nobody hears this"
    MOVE RETURN-CODE TO WS-CODE
    CALL "AssertEquals" USING "1" WS-CODE
    CALL "AssertLogged" USING "error"
        'Level "loud" is not defined, use one of: emergency, alert'
    CALL "AssertNotLogged" USING " " "nobody hears this"

    CALL "It" USING "keeps a message's line breaks, and spaces out other control characters"
    STRING "first line" X"0A" "second" X"09" "line" X"0D"
        DELIMITED BY SIZE INTO WS-MESSAGE
    END-STRING
    CALL "LogError" USING WS-MESSAGE
    CALL "AssertLogged" USING "error" "] testing.ERROR: first line"
    *> The second line belongs to the same entry
    CALL "AssertLogged" USING "error" "second line"

    CALL "It" USING "cuts a message past 8,000 characters and says so"
    CALL "LogError" USING WS-LONG
    CALL "AssertLogged" USING "error" "xxxxx [truncated]"

    CALL "It" USING "writes nothing on the null channel"
    SET ENVIRONMENT "LOG_CHANNEL" TO "null"
    CALL "LogError" USING "into the void"
    SET ENVIRONMENT "LOG_CHANNEL" TO "single"
    CALL "AssertNothingLogged"

    CALL "It" USING "appends: earlier entries stay"
    CALL "LogInfo" USING "first"
    CALL "LogInfo" USING "second"
    CALL "AssertLogged" USING "info" "first"
    CALL "AssertLogged" USING "info" "second"

    CALL "It" USING "logs a 500, as the exception handler reports one"
    CALL "Abort" USING HTTP-RESPONSE "500" "Table [posts] does not exist."
    CALL "AssertLogged" USING "error" "Table [posts] does not exist."

    CALL "It" USING "doesn't log a 404 or a 403"
    CALL "Abort" USING HTTP-RESPONSE "404" " "
    CALL "Abort" USING HTTP-RESPONSE "403" "This action is unauthorized."
    CALL "AssertNothingLogged"
    GOBACK.
END PROGRAM LogTest.
