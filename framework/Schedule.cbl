*> ===============================================================
*> Schedule.cbl: routes/console.txt, the COBOL routes/console.php:
*> the app's own artisan commands, and the task scheduler.
*>
*>   command   inspire      InspireCommand   Display an inspiring quote
*>   schedule  hourly       job      PruneStaleUploads
*>   schedule  daily        command  report:send --queue=reports
*>
*> A command line is Artisan::command('inspire', ...)->purpose('...'):
*> the command's name, the program that runs it, and what it does
*> (for ./artisan list). The program is called with the command line
*> and sets RETURN-CODE, its exit code:
*>     PROCEDURE DIVISION USING CONSOLE-INPUT.
*>
*> A schedule line is Schedule::job(new PruneStaleUploads)->hourly(),
*> or Schedule::command('report:send --queue=reports')->daily().
*> When it is due, the scheduler dispatches the job (with no data:
*> framework/Queue.cbl), or runs ./artisan with the command line, in
*> its own process, as Laravel does. The frequencies: everyMinute,
*> everyTwoMinutes, everyFiveMinutes, everyTenMinutes,
*> everyFifteenMinutes, everyThirtyMinutes, hourly, daily (at
*> midnight) and weekly (Sunday at midnight), in UTC.
*>
*>   ConsoleRoutes       read routes/console.txt, an entry at a time
*>   ScheduleDue         is a frequency due at this minute?
*>   ScheduleRun         ./artisan schedule:run, from cron every minute
*>   ScheduleWork        ./artisan schedule:work: schedule:run at the
*>                       start of every minute, until it is stopped
*>   ScheduleList        ./artisan schedule:list
*>   ConsoleCommandCall  run an app command: RETURN-CODE is its exit
*>                       code. L-FOUND says if routes/console.txt has
*>                       it ("Y"), not ("N"), or has it but its
*>                       program is not built ("X").
*>   ConsoleCommandList  the app commands, for ./artisan list
*> ===============================================================

IDENTIFICATION DIVISION.
PROGRAM-ID. ConsoleRoutes.
*> "first", then "next" until L-KIND comes back as spaces: one entry
*> of routes/console.txt each time, without comments (#) and blank
*> lines. L-FIRST and L-SECOND are its first two words after the
*> kind, L-REST the rest of the line:
*>   command   name       program     description
*>   schedule  frequency  job|command the job, or the command line
*> "use" reads another file from now on (tests do: UseConsoleRoutes),
*> given in L-REST; spaces go back to routes/console.txt.
ENVIRONMENT DIVISION.
INPUT-OUTPUT SECTION.
FILE-CONTROL.
    SELECT OPTIONAL CONSOLE-FILE ASSIGN TO DYNAMIC WS-PATH
        ORGANIZATION LINE SEQUENTIAL
        FILE STATUS WS-FS.
DATA DIVISION.
FILE SECTION.
FD CONSOLE-FILE.
01 CONSOLE-LINE                 PIC X(512).
WORKING-STORAGE SECTION.
01 WS-FS                        PIC XX.
01 WS-PATH                      PIC X(256) VALUE "routes/console.txt".
01 WS-IS-OPEN                   PIC X VALUE "N".
01 WS-LINE                      PIC X(512).
01 WS-PTR                       PIC 9(4) COMP.
01 WS-WORD                      PIC X(64).
LINKAGE SECTION.
01 L-OP                         PIC X ANY LENGTH.
01 L-KIND                       PIC X(16).
01 L-FIRST                      PIC X(64).
01 L-SECOND                     PIC X(64).
01 L-REST                       PIC X(256).
PROCEDURE DIVISION USING L-OP L-KIND L-FIRST L-SECOND L-REST.
    IF L-OP = "use"
        IF WS-IS-OPEN = "Y"
            CLOSE CONSOLE-FILE
            MOVE "N" TO WS-IS-OPEN
        END-IF
        IF L-REST = SPACES
            MOVE "routes/console.txt" TO WS-PATH
        ELSE
            MOVE L-REST TO WS-PATH
        END-IF
        GOBACK
    END-IF
    MOVE SPACES TO L-KIND L-FIRST L-SECOND L-REST
    IF L-OP = "first"
        IF WS-IS-OPEN = "Y"
            CLOSE CONSOLE-FILE
        END-IF
        MOVE "N" TO WS-IS-OPEN
        OPEN INPUT CONSOLE-FILE
        *> 05: OPTIONAL, and not there. A file is optional, as
        *> routes/console.php is.
        IF WS-FS = "00"
            MOVE "Y" TO WS-IS-OPEN
        ELSE
            IF WS-FS = "05"
                CLOSE CONSOLE-FILE
            END-IF
            GOBACK
        END-IF
    END-IF
    IF WS-IS-OPEN = "N"
        GOBACK
    END-IF
    PERFORM UNTIL L-KIND NOT = SPACES
        READ CONSOLE-FILE INTO WS-LINE
            AT END
                CLOSE CONSOLE-FILE
                MOVE "N" TO WS-IS-OPEN
                GOBACK
        END-READ
        MOVE FUNCTION TRIM(WS-LINE LEADING) TO WS-LINE
        IF WS-LINE NOT = SPACES AND WS-LINE(1:1) NOT = "#"
            MOVE 1 TO WS-PTR
            MOVE SPACES TO WS-WORD
            UNSTRING WS-LINE DELIMITED BY ALL SPACE
                INTO WS-WORD L-FIRST L-SECOND
                WITH POINTER WS-PTR
            END-UNSTRING
            MOVE WS-WORD TO L-KIND
            IF L-KIND = SPACES
                MOVE "?" TO L-KIND
            END-IF
            IF WS-PTR <= LENGTH OF WS-LINE
                MOVE FUNCTION TRIM(WS-LINE(WS-PTR:)) TO L-REST
            END-IF
        END-IF
    END-PERFORM
    GOBACK.
END PROGRAM ConsoleRoutes.


IDENTIFICATION DIVISION.
PROGRAM-ID. ScheduleDue.
*> Is L-FREQUENCY due at this minute (Unix seconds / 60)? L-DUE "Y"
*> or "N", and its cron expression. RETURN-CODE 1: the scheduler
*> does not know the frequency.
DATA DIVISION.
WORKING-STORAGE SECTION.
01 WS-EVERY                     PIC 9(6).
01 WS-DAY                       PIC 9(12).
LINKAGE SECTION.
01 L-FREQUENCY                  PIC X(64).
01 L-MINUTE                     PIC 9(12).
01 L-DUE                        PIC X.
01 L-CRON                       PIC X(16).
PROCEDURE DIVISION USING L-FREQUENCY L-MINUTE L-DUE L-CRON.
    MOVE "N" TO L-DUE
    MOVE 0 TO RETURN-CODE
    EVALUATE L-FREQUENCY
        WHEN "everyMinute"
            MOVE 1 TO WS-EVERY
            MOVE "* * * * *" TO L-CRON
        WHEN "everyTwoMinutes"
            MOVE 2 TO WS-EVERY
            MOVE "*/2 * * * *" TO L-CRON
        WHEN "everyFiveMinutes"
            MOVE 5 TO WS-EVERY
            MOVE "*/5 * * * *" TO L-CRON
        WHEN "everyTenMinutes"
            MOVE 10 TO WS-EVERY
            MOVE "*/10 * * * *" TO L-CRON
        WHEN "everyFifteenMinutes"
            MOVE 15 TO WS-EVERY
            MOVE "*/15 * * * *" TO L-CRON
        WHEN "everyThirtyMinutes"
            MOVE 30 TO WS-EVERY
            MOVE "*/30 * * * *" TO L-CRON
        WHEN "hourly"
            MOVE 60 TO WS-EVERY
            MOVE "0 * * * *" TO L-CRON
        WHEN "daily"
            MOVE 1440 TO WS-EVERY
            MOVE "0 0 * * *" TO L-CRON
        WHEN "weekly"
            MOVE 1440 TO WS-EVERY
            MOVE "0 0 * * 0" TO L-CRON
        WHEN OTHER
            MOVE SPACES TO L-CRON
            MOVE 1 TO RETURN-CODE
            GOBACK
    END-EVALUATE
    *> Every n minutes from the hour (or from midnight): the epoch
    *> began on one, so its minutes count from one too
    IF FUNCTION MOD(L-MINUTE, WS-EVERY) = 0
        MOVE "Y" TO L-DUE
    END-IF
    *> 1970-01-01 was a Thursday: Sunday is 3 days on
    IF L-FREQUENCY = "weekly" AND L-DUE = "Y"
        COMPUTE WS-DAY = L-MINUTE / 1440
        IF FUNCTION MOD(WS-DAY + 4, 7) NOT = 0
            MOVE "N" TO L-DUE
        END-IF
    END-IF
    GOBACK.
END PROGRAM ScheduleDue.


IDENTIFICATION DIVISION.
PROGRAM-ID. ScheduleRun.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "queue.cpy".
COPY "process.cpy".
01 WS-KIND                      PIC X(16).
01 WS-FREQUENCY                 PIC X(64).
01 WS-TYPE                      PIC X(64).
01 WS-TARGET                    PIC X(256).
01 WS-JOB                       PIC X(64).
01 WS-WORD                      PIC X(256).
01 WS-PTR                       PIC 9(4) COMP.
01 WS-DUE                       PIC X.
01 WS-CRON                      PIC X(16).
01 WS-NOW                       PIC 9(12).
01 WS-MINUTE                    PIC 9(12).
01 WS-DATE-TIME                 PIC X(19).
01 WS-RAN                       PIC 9(4) COMP.
01 WS-DATA                      PIC X(512).
01 WS-STARTED                   PIC 9(18).
01 WS-MICROS                    PIC 9(18).
01 WS-TOOK                      PIC 9(18).
01 WS-MS-EDIT                   PIC Z(5)9.99.
01 WS-SEC-EDIT                  PIC Z(5)9.99.
01 WS-EXIT-EDIT                 PIC ZZ9.
01 WS-WHAT                      PIC X(300).
01 WS-STATUS                    PIC X(8).
01 WS-LEFT                      PIC X(400).
01 WS-RIGHT                     PIC X(40).
01 WS-OUT                       PIC X(440).
01 WS-DOTS                      PIC X(120) VALUE ALL ".".
01 WS-LEFT-LEN                  PIC S9(4) COMP.
01 WS-RIGHT-LEN                 PIC S9(4) COMP.
01 WS-DOT-LEN                   PIC S9(4) COMP.
01 WS-MESSAGE                   PIC X(512).
01 WS-EXIT                      PIC 9.
LINKAGE SECTION.
*> "Y": print nothing (--quiet)
01 L-QUIET                      PIC X.
PROCEDURE DIVISION USING L-QUIET.
    *> Run every task that is due this minute. RETURN-CODE 1 if one
    *> could not be dispatched, or its command failed.
    MOVE 0 TO WS-RAN WS-EXIT
    CALL "Clock" USING "now" WS-NOW
    *> Due is reckoned from the start of this minute, as cron does
    COMPUTE WS-MINUTE = WS-NOW / 60
    CALL "ConsoleRoutes" USING "first" WS-KIND WS-FREQUENCY WS-TYPE WS-TARGET
    PERFORM UNTIL WS-KIND = SPACES
        IF WS-KIND = "schedule"
            PERFORM RUN-IF-DUE
        END-IF
        CALL "ConsoleRoutes" USING "next" WS-KIND WS-FREQUENCY WS-TYPE WS-TARGET
    END-PERFORM
    IF L-QUIET NOT = "Y"
        IF WS-RAN = 0
            DISPLAY " "
            DISPLAY "   INFO  No scheduled commands are ready to run."
        END-IF
        DISPLAY " "
    END-IF
    MOVE WS-EXIT TO RETURN-CODE
    GOBACK.

RUN-IF-DUE.
    CALL "ScheduleDue" USING WS-FREQUENCY WS-MINUTE WS-DUE WS-CRON
    IF RETURN-CODE NOT = 0
        MOVE SPACES TO WS-MESSAGE
        STRING "routes/console.txt: [" FUNCTION TRIM(WS-FREQUENCY)
               "] is not a frequency the scheduler knows."
            DELIMITED BY SIZE INTO WS-MESSAGE
        END-STRING
        PERFORM REPORT-ERROR
        EXIT PARAGRAPH
    END-IF
    IF WS-TYPE NOT = "job" AND WS-TYPE NOT = "command"
        MOVE SPACES TO WS-MESSAGE
        STRING "routes/console.txt: schedule a job or a command, not ["
               FUNCTION TRIM(WS-TYPE) "]."
            DELIMITED BY SIZE INTO WS-MESSAGE
        END-STRING
        PERFORM REPORT-ERROR
        EXIT PARAGRAPH
    END-IF
    IF WS-DUE = "N"
        EXIT PARAGRAPH
    END-IF
    IF WS-RAN = 0 AND L-QUIET NOT = "Y"
        DISPLAY " "
        DISPLAY "   INFO  Running scheduled tasks."
        DISPLAY " "
    END-IF
    ADD 1 TO WS-RAN
    CALL "Microtime" USING WS-STARTED
    IF WS-TYPE = "job"
        PERFORM DISPATCH-JOB
    ELSE
        PERFORM RUN-COMMAND
    END-IF
    PERFORM PRINT-TASK.

DISPATCH-JOB.
    *> Schedule::job(new PruneStaleUploads): onto its queue, for a
    *> worker
    MOVE SPACES TO WS-JOB
    UNSTRING WS-TARGET DELIMITED BY ALL SPACE INTO WS-JOB
    END-UNSTRING
    MOVE SPACES TO WS-WHAT
    STRING "Running [" FUNCTION TRIM(WS-JOB) "]"
        DELIMITED BY SIZE INTO WS-WHAT
    END-STRING
    INITIALIZE PENDING-JOB
    MOVE SPACES TO WS-DATA
    CALL "Dispatch" USING PENDING-JOB WS-JOB WS-DATA
    IF RETURN-CODE = 0
        MOVE "DONE" TO WS-STATUS
    ELSE
        MOVE "FAIL" TO WS-STATUS
        MOVE 1 TO WS-EXIT
        MOVE SPACES TO WS-MESSAGE
        STRING "Scheduled job [" FUNCTION TRIM(WS-JOB)
               "] could not be dispatched: " FUNCTION TRIM(PJ-ERROR)
            DELIMITED BY SIZE INTO WS-MESSAGE
        END-STRING
        CALL "LogError" USING WS-MESSAGE
    END-IF.

RUN-COMMAND.
    *> Schedule::command('report:send'): ./artisan report:send, in a
    *> process of its own, its output thrown away
    MOVE SPACES TO WS-WHAT
    STRING "Running ['artisan' " FUNCTION TRIM(WS-TARGET) "]"
        DELIMITED BY SIZE INTO WS-WHAT
    END-STRING
    INITIALIZE PENDING-PROCESS
    CALL "ProcessArg" USING PENDING-PROCESS "./artisan"
    MOVE 1 TO WS-PTR
    PERFORM UNTIL WS-PTR > LENGTH OF WS-TARGET
                  OR WS-TARGET(WS-PTR:) = SPACES
        MOVE SPACES TO WS-WORD
        UNSTRING WS-TARGET DELIMITED BY ALL SPACE INTO WS-WORD
            WITH POINTER WS-PTR
        END-UNSTRING
        IF WS-WORD NOT = SPACES
            CALL "ProcessArg" USING PENDING-PROCESS WS-WORD
        END-IF
    END-PERFORM
    CALL "ProcessForever" USING PENDING-PROCESS
    CALL "ProcessRun" USING PENDING-PROCESS PROCESS-RESULT
    MOVE SPACES TO WS-MESSAGE
    EVALUATE TRUE
        WHEN RETURN-CODE NOT = 0
            MOVE PROC-EXCEPTION TO WS-MESSAGE
        WHEN PROC-FAILED
            MOVE PROC-EXIT-CODE TO WS-EXIT-EDIT
            STRING "Scheduled command [" FUNCTION TRIM(WS-TARGET)
                   "] failed with exit code " FUNCTION TRIM(WS-EXIT-EDIT) "."
                DELIMITED BY SIZE INTO WS-MESSAGE
            END-STRING
    END-EVALUATE
    IF WS-MESSAGE = SPACES
        MOVE "DONE" TO WS-STATUS
    ELSE
        MOVE "FAIL" TO WS-STATUS
        MOVE 1 TO WS-EXIT
        CALL "LogError" USING WS-MESSAGE
    END-IF.

PRINT-TASK.
    *> "  2026-12-03 20:56:00 Running [PruneStaleUploads] .... 7.06ms DONE"
    IF L-QUIET = "Y"
        EXIT PARAGRAPH
    END-IF
    CALL "Microtime" USING WS-MICROS
    COMPUTE WS-TOOK = WS-MICROS - WS-STARTED
    MOVE SPACES TO WS-RIGHT
    IF WS-TOOK < 1000000
        COMPUTE WS-MS-EDIT = WS-TOOK / 1000
        STRING FUNCTION TRIM(WS-MS-EDIT) "ms " FUNCTION TRIM(WS-STATUS)
            DELIMITED BY SIZE INTO WS-RIGHT
        END-STRING
    ELSE
        COMPUTE WS-SEC-EDIT = WS-TOOK / 1000000
        STRING FUNCTION TRIM(WS-SEC-EDIT) "s " FUNCTION TRIM(WS-STATUS)
            DELIMITED BY SIZE INTO WS-RIGHT
        END-STRING
    END-IF
    COMPUTE WS-NOW = WS-MINUTE * 60
    CALL "DateTimeString" USING WS-NOW WS-DATE-TIME
    MOVE SPACES TO WS-LEFT
    STRING "  " WS-DATE-TIME " " FUNCTION TRIM(WS-WHAT)
        DELIMITED BY SIZE INTO WS-LEFT
    END-STRING
    MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-LEFT TRAILING)) TO WS-LEFT-LEN
    MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-RIGHT TRAILING)) TO WS-RIGHT-LEN
    COMPUTE WS-DOT-LEN = 80 - WS-LEFT-LEN - WS-RIGHT-LEN - 2
    IF WS-DOT-LEN < 3
        MOVE 3 TO WS-DOT-LEN
    END-IF
    MOVE SPACES TO WS-OUT
    STRING WS-LEFT(1:WS-LEFT-LEN) " " WS-DOTS(1:WS-DOT-LEN) " "
           WS-RIGHT(1:WS-RIGHT-LEN)
        DELIMITED BY SIZE INTO WS-OUT
    END-STRING
    DISPLAY FUNCTION TRIM(WS-OUT TRAILING).

REPORT-ERROR.
    MOVE 1 TO WS-EXIT
    CALL "LogError" USING WS-MESSAGE
    IF L-QUIET NOT = "Y"
        DISPLAY " "
        DISPLAY "   ERROR  " FUNCTION TRIM(WS-MESSAGE)
    END-IF.
END PROGRAM ScheduleRun.


IDENTIFICATION DIVISION.
PROGRAM-ID. ScheduleWork.
DATA DIVISION.
WORKING-STORAGE SECTION.
01 WS-NOW                       PIC 9(12).
01 WS-WAIT                      PIC 9(4).
01 WS-NANOS                     PIC 9(18).
LINKAGE SECTION.
01 L-QUIET                      PIC X.
PROCEDURE DIVISION USING L-QUIET.
    *> schedule:run at second 0 of every minute, until the process
    *> is stopped (Ctrl+C, or SIGTERM from a supervisor)
    IF L-QUIET NOT = "Y"
        DISPLAY " "
        DISPLAY "   INFO  Running scheduled tasks every minute."
        DISPLAY " "
    END-IF
    PERFORM FOREVER
        CALL "Clock" USING "now" WS-NOW
        COMPUTE WS-WAIT = 60 - FUNCTION MOD(WS-NOW, 60)
        COMPUTE WS-NANOS = WS-WAIT * 1000000000
        CALL "CBL_GC_NANOSLEEP" USING WS-NANOS
        CALL "ScheduleRun" USING L-QUIET
    END-PERFORM
    GOBACK.
END PROGRAM ScheduleWork.


IDENTIFICATION DIVISION.
PROGRAM-ID. ScheduleList.
DATA DIVISION.
WORKING-STORAGE SECTION.
01 WS-KIND                      PIC X(16).
01 WS-FREQUENCY                 PIC X(64).
01 WS-TYPE                      PIC X(64).
01 WS-TARGET                    PIC X(256).
01 WS-DUE                       PIC X.
01 WS-CRON                      PIC X(16).
01 WS-COUNT                     PIC 9(4) COMP.
01 WS-NOW                       PIC 9(12).
01 WS-MINUTE                    PIC 9(12).
01 WS-NEXT                      PIC 9(12).
01 WS-TRIES                     PIC 9(6).
01 WS-DATE-TIME                 PIC X(19).
01 WS-LEFT                      PIC X(400).
01 WS-RIGHT                     PIC X(40).
01 WS-OUT                       PIC X(440).
01 WS-DOTS                      PIC X(120) VALUE ALL ".".
01 WS-LEFT-LEN                  PIC S9(4) COMP.
01 WS-RIGHT-LEN                 PIC S9(4) COMP.
01 WS-DOT-LEN                   PIC S9(4) COMP.
PROCEDURE DIVISION.
    *> "  0 * * * *  PruneStaleUploads ..... Next Due: 2026-12-03 21:00:00"
    MOVE 0 TO WS-COUNT
    CALL "Clock" USING "now" WS-NOW
    DISPLAY " "
    CALL "ConsoleRoutes" USING "first" WS-KIND WS-FREQUENCY WS-TYPE WS-TARGET
    PERFORM UNTIL WS-KIND = SPACES
        IF WS-KIND = "schedule"
            ADD 1 TO WS-COUNT
            PERFORM LIST-TASK
        END-IF
        CALL "ConsoleRoutes" USING "next" WS-KIND WS-FREQUENCY WS-TYPE WS-TARGET
    END-PERFORM
    IF WS-COUNT = 0
        DISPLAY "   INFO  No scheduled tasks have been defined."
    END-IF
    DISPLAY " "
    GOBACK.

LIST-TASK.
    *> The next minute it is due: at most a week of minutes away
    COMPUTE WS-MINUTE = WS-NOW / 60 + 1
    CALL "ScheduleDue" USING WS-FREQUENCY WS-MINUTE WS-DUE WS-CRON
    MOVE SPACES TO WS-LEFT WS-RIGHT
    IF RETURN-CODE NOT = 0
        STRING "  ?          " FUNCTION TRIM(WS-TARGET)
            DELIMITED BY SIZE INTO WS-LEFT
        END-STRING
        STRING "Unknown frequency: " FUNCTION TRIM(WS-FREQUENCY)
            DELIMITED BY SIZE INTO WS-RIGHT
        END-STRING
    ELSE
        MOVE 0 TO WS-TRIES
        PERFORM UNTIL WS-DUE = "Y" OR WS-TRIES > 10080
            ADD 1 TO WS-MINUTE WS-TRIES
            CALL "ScheduleDue" USING WS-FREQUENCY WS-MINUTE WS-DUE WS-CRON
        END-PERFORM
        COMPUTE WS-NEXT = WS-MINUTE * 60
        CALL "DateTimeString" USING WS-NEXT WS-DATE-TIME
        IF WS-TYPE = "command"
            STRING "  " WS-CRON(1:12) " ./artisan " FUNCTION TRIM(WS-TARGET)
                DELIMITED BY SIZE INTO WS-LEFT
            END-STRING
        ELSE
            STRING "  " WS-CRON(1:12) " " FUNCTION TRIM(WS-TARGET)
                DELIMITED BY SIZE INTO WS-LEFT
            END-STRING
        END-IF
        STRING "Next Due: " WS-DATE-TIME
            DELIMITED BY SIZE INTO WS-RIGHT
        END-STRING
    END-IF
    MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-LEFT TRAILING)) TO WS-LEFT-LEN
    MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-RIGHT TRAILING)) TO WS-RIGHT-LEN
    COMPUTE WS-DOT-LEN = 80 - WS-LEFT-LEN - WS-RIGHT-LEN - 2
    IF WS-DOT-LEN < 3
        MOVE 3 TO WS-DOT-LEN
    END-IF
    MOVE SPACES TO WS-OUT
    STRING WS-LEFT(1:WS-LEFT-LEN) " " WS-DOTS(1:WS-DOT-LEN) " "
           WS-RIGHT(1:WS-RIGHT-LEN)
        DELIMITED BY SIZE INTO WS-OUT
    END-STRING
    DISPLAY FUNCTION TRIM(WS-OUT TRAILING).
END PROGRAM ScheduleList.


IDENTIFICATION DIVISION.
PROGRAM-ID. ConsoleCommandCall.
DATA DIVISION.
WORKING-STORAGE SECTION.
01 WS-KIND                      PIC X(16).
01 WS-NAME                      PIC X(64).
01 WS-PROGRAM                   PIC X(64).
01 WS-REST                      PIC X(256).
01 WS-SKIP                      PIC X(64).
01 WS-SKIP-TOO                  PIC X(64).
01 WS-CALLED                    PIC X(31).
01 WS-EXIT                      PIC S9(9) COMP-5.
LINKAGE SECTION.
COPY "console.cpy".
*> "Y": it ran; "N": routes/console.txt has no such command; "X":
*> it has, but there is no program by its name
01 L-FOUND                      PIC X.
PROCEDURE DIVISION USING CONSOLE-INPUT L-FOUND.
    MOVE "N" TO L-FOUND
    CALL "ConsoleRoutes" USING "first" WS-KIND WS-NAME WS-PROGRAM WS-REST
    PERFORM UNTIL WS-KIND = SPACES
        IF WS-KIND = "command" AND WS-NAME = CI-COMMAND
            MOVE "Y" TO L-FOUND
            *> Read on to the end, which closes the file
            PERFORM UNTIL WS-KIND = SPACES
                CALL "ConsoleRoutes" USING "next" WS-KIND WS-SKIP WS-SKIP-TOO
                     WS-REST
            END-PERFORM
        ELSE
            CALL "ConsoleRoutes" USING "next" WS-KIND WS-NAME WS-PROGRAM
                 WS-REST
        END-IF
    END-PERFORM
    IF L-FOUND = "N"
        MOVE 1 TO RETURN-CODE
        GOBACK
    END-IF
    MOVE WS-PROGRAM TO WS-CALLED
    MOVE 0 TO RETURN-CODE
    CALL WS-CALLED USING CONSOLE-INPUT
        ON EXCEPTION
            MOVE "X" TO L-FOUND
            MOVE 1 TO RETURN-CODE
            GOBACK
    END-CALL
    MOVE RETURN-CODE TO WS-EXIT
    MOVE WS-EXIT TO RETURN-CODE
    GOBACK.
END PROGRAM ConsoleCommandCall.


IDENTIFICATION DIVISION.
PROGRAM-ID. ConsoleCommandList.
DATA DIVISION.
WORKING-STORAGE SECTION.
01 WS-KIND                      PIC X(16).
01 WS-NAME                      PIC X(64).
01 WS-PROGRAM                   PIC X(64).
01 WS-REST                      PIC X(256).
01 WS-GROUP                     PIC X(64).
01 WS-LAST-GROUP                PIC X(64).
01 WS-COLONS                    PIC 9(4) COMP.
01 WS-OUT                       PIC X(400).
LINKAGE SECTION.
*> "top": the commands without a namespace (inspire); "grouped":
*> the others, under their namespace (report, for report:send)
01 L-WHICH                      PIC X ANY LENGTH.
PROCEDURE DIVISION USING L-WHICH.
    *> As ./artisan list prints them, in routes/console.txt's order
    MOVE SPACES TO WS-LAST-GROUP
    CALL "ConsoleRoutes" USING "first" WS-KIND WS-NAME WS-PROGRAM WS-REST
    PERFORM UNTIL WS-KIND = SPACES
        IF WS-KIND = "command"
            MOVE 0 TO WS-COLONS
            INSPECT WS-NAME TALLYING WS-COLONS FOR ALL ":"
            IF WS-COLONS = 0 AND L-WHICH = "top"
                PERFORM PRINT-COMMAND
            END-IF
            IF WS-COLONS > 0 AND L-WHICH = "grouped"
                MOVE SPACES TO WS-GROUP
                UNSTRING WS-NAME DELIMITED BY ":" INTO WS-GROUP
                END-UNSTRING
                IF WS-GROUP NOT = WS-LAST-GROUP
                    DISPLAY "   " FUNCTION TRIM(WS-GROUP)
                    MOVE WS-GROUP TO WS-LAST-GROUP
                END-IF
                PERFORM PRINT-COMMAND
            END-IF
        END-IF
        CALL "ConsoleRoutes" USING "next" WS-KIND WS-NAME WS-PROGRAM WS-REST
    END-PERFORM
    GOBACK.

PRINT-COMMAND.
    *> "    report:send       Send the weekly report"
    MOVE SPACES TO WS-OUT
    IF FUNCTION LENGTH(FUNCTION TRIM(WS-NAME)) < 18
        MOVE WS-NAME TO WS-OUT(5:)
        MOVE WS-REST TO WS-OUT(23:)
    ELSE
        STRING FUNCTION TRIM(WS-NAME) " " FUNCTION TRIM(WS-REST)
            DELIMITED BY SIZE INTO WS-OUT(5:)
        END-STRING
    END-IF
    DISPLAY FUNCTION TRIM(WS-OUT TRAILING).
END PROGRAM ConsoleCommandList.
