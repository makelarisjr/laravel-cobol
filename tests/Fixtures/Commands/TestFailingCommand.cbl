*> ===============================================================
*> TestFailingCommand: exits with code 3, for ScheduleTest
*> ===============================================================
IDENTIFICATION DIVISION.
PROGRAM-ID. TestFailingCommand.
DATA DIVISION.
LINKAGE SECTION.
COPY "console.cpy".
PROCEDURE DIVISION USING CONSOLE-INPUT.
    MOVE 3 TO RETURN-CODE
    GOBACK.
END PROGRAM TestFailingCommand.
