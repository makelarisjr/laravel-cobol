*> ===============================================================
*> TestGreetCommand: "greet {name} {--yell}", for ScheduleTest. It
*> logs its greeting, so a test can see what it was given.
*> ===============================================================
IDENTIFICATION DIVISION.
PROGRAM-ID. TestGreetCommand.
DATA DIVISION.
WORKING-STORAGE SECTION.
01 WS-VALUE                     PIC X(256).
01 WS-GREETING                  PIC X(300).
LINKAGE SECTION.
COPY "console.cpy".
PROCEDURE DIVISION USING CONSOLE-INPUT.
    IF CI-ARGUMENT-COUNT = 0
        CALL "LogError" USING 'Not enough arguments (missing: "name").'
        MOVE 1 TO RETURN-CODE
        GOBACK
    END-IF
    MOVE SPACES TO WS-GREETING
    STRING "Hello, " FUNCTION TRIM(CI-ARGUMENT(1)) "!"
        DELIMITED BY SIZE INTO WS-GREETING
    END-STRING
    CALL "ConsoleOption" USING CONSOLE-INPUT "yell" WS-VALUE
    IF RETURN-CODE = 0
        MOVE FUNCTION UPPER-CASE(WS-GREETING) TO WS-GREETING
    END-IF
    CALL "LogInfo" USING WS-GREETING
    MOVE 0 TO RETURN-CODE
    GOBACK.
END PROGRAM TestGreetCommand.
