*> ===============================================================
*> QueueWorker.cbl: the queue's artisan commands.
*>   QueueWorker    queue:work, Laravel's worker: takes jobs from
*>                  the jobs table and runs them, in this process
*>   QueueCommand   queue:failed, queue:retry, queue:forget,
*>                  queue:flush, queue:clear and queue:restart
*> Both take the command line as a CONSOLE-INPUT (console.cpy), and
*> give the exit code in RETURN-CODE.
*> ===============================================================

IDENTIFICATION DIVISION.
PROGRAM-ID. QueueWorker.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "model.cpy".
COPY "jobcontext.cpy".
COPY "queue_job.cpy".
COPY "queue_failed_job.cpy".
01 WS-CONNECTION                PIC X(16).
01 WS-QUEUES                    PIC X(256).
01 WS-VALUE                     PIC X(256).
01 WS-OPTION                    PIC X(32).
01 WS-NUMBER                    PIC 9(9).
01 WS-ONCE                      PIC X.
01 WS-STOP-WHEN-EMPTY           PIC X.
01 WS-QUIET                     PIC X.
01 WS-FORCE                     PIC X.
01 WS-SLEEP                     PIC 9(9).
01 WS-TRIES                     PIC 9(9).
01 WS-BACKOFF                   PIC 9(9).
01 WS-MAX-JOBS                  PIC 9(9).
01 WS-MAX-TIME                  PIC 9(9).
01 WS-RETRY-AFTER               PIC 9(9).
01 WS-RETRY-AFTER-TEXT          PIC X(16).
01 WS-JOBS-DONE                 PIC 9(9).
01 WS-MAX-TRIES                 PIC 9(9).
01 WS-DELAY                     PIC 9(9).
01 WS-DELAY-TEXT                PIC X(16).
01 WS-LAST-RESTART              PIC 9(12).
01 WS-RESTART                   PIC 9(12).
01 WS-EXIT                      PIC 9 VALUE 0.
01 WS-STOP                      PIC X.
01 WS-BAD                       PIC X.
01 WS-MESSAGE                   PIC X(512).
01 WS-EXCEPTION                 PIC X(320).
01 WS-COUNT                     PIC 9(4) COMP.
*> Time: Clock for the lines (as now()), the wall clock for how
*> long a job took and how long the worker has run
01 WS-NOW                       PIC 9(12).
01 WS-DATE-TIME                 PIC X(19).
01 WS-MICROS                    PIC 9(18).
01 WS-STARTED-MICROS            PIC 9(18).
01 WS-WORKER-MICROS             PIC 9(18).
01 WS-TOOK                      PIC 9(18).
01 WS-MS-EDIT                   PIC Z(2)9.99.
01 WS-SEC-EDIT                  PIC Z(8)9.99.
01 WS-NANOS                     PIC 9(18) COMP-5.
*> One line of output: "  <time> <job> ..... RUNNING"
01 WS-LEFT                      PIC X(120).
01 WS-RIGHT                     PIC X(40).
01 WS-OUT                       PIC X(200).
01 WS-DOTS                      PIC X(120) VALUE ALL ".".
01 WS-LEFT-LEN                  PIC S9(4) COMP.
01 WS-RIGHT-LEN                 PIC S9(4) COMP.
01 WS-DOT-LEN                   PIC S9(4) COMP.
LINKAGE SECTION.
COPY "console.cpy".
PROCEDURE DIVISION USING CONSOLE-INPUT.
    *> ./artisan queue:work [database] [--queue=high,default] [--once]
    *>     [--stop-when-empty] [--sleep=3] [--tries=1] [--backoff=0]
    *>     [--max-jobs=0] [--max-time=0] [--force] [--quiet]
    MOVE 0 TO WS-EXIT WS-JOBS-DONE
    PERFORM READ-OPTIONS
    IF WS-BAD = "Y"
        MOVE 1 TO RETURN-CODE
        GOBACK
    END-IF
    IF WS-QUIET NOT = "Y"
        DISPLAY " "
        MOVE 0 TO WS-COUNT
        INSPECT WS-QUEUES TALLYING WS-COUNT FOR ALL ","
        IF WS-COUNT = 0
            DISPLAY "   INFO  Processing jobs from the ["
                    FUNCTION TRIM(WS-QUEUES) "] queue."
        ELSE
            DISPLAY "   INFO  Processing jobs from the ["
                    FUNCTION TRIM(WS-QUEUES) "] queues."
        END-IF
        DISPLAY " "
    END-IF
    CALL "QueueRestartSignal" USING "get" WS-LAST-RESTART
    CALL "Microtime" USING WS-WORKER-MICROS
    MOVE "N" TO WS-STOP
    PERFORM UNTIL WS-STOP = "Y"
        PERFORM WORK-ONCE
    END-PERFORM
    MOVE WS-EXIT TO RETURN-CODE
    GOBACK.

READ-OPTIONS.
    MOVE "N" TO WS-BAD
    IF CI-ERROR NOT = SPACES
        DISPLAY " "
        DISPLAY "   ERROR  " FUNCTION TRIM(CI-ERROR)
        DISPLAY " "
        MOVE "Y" TO WS-BAD
        EXIT PARAGRAPH
    END-IF
    *> The connection: the argument, or QUEUE_CONNECTION
    MOVE CI-ARGUMENT(1) TO WS-CONNECTION
    IF CI-ARGUMENT-COUNT = 0 OR WS-CONNECTION = SPACES
        CALL "Env" USING "QUEUE_CONNECTION" "database" WS-CONNECTION
    END-IF
    EVALUATE WS-CONNECTION
        WHEN "database"
        WHEN SPACES
            CONTINUE
        WHEN "sync"
        WHEN "null"
            DISPLAY " "
            DISPLAY "   ERROR  The [" FUNCTION TRIM(WS-CONNECTION)
                    "] queue connection keeps no jobs for a worker:"
                    " set QUEUE_CONNECTION=database."
            DISPLAY " "
            MOVE "Y" TO WS-BAD
            EXIT PARAGRAPH
        WHEN OTHER
            DISPLAY " "
            DISPLAY "   ERROR  The [" FUNCTION TRIM(WS-CONNECTION)
                    "] queue connection has not been configured."
            DISPLAY " "
            MOVE "Y" TO WS-BAD
            EXIT PARAGRAPH
    END-EVALUATE
    CALL "ConsoleOption" USING CONSOLE-INPUT "queue" WS-QUEUES
    IF RETURN-CODE NOT = 0 OR WS-QUEUES = SPACES
        MOVE "default" TO WS-QUEUES
    END-IF
    MOVE "N" TO WS-ONCE WS-STOP-WHEN-EMPTY WS-QUIET WS-FORCE
    CALL "ConsoleOption" USING CONSOLE-INPUT "once" WS-VALUE
    IF RETURN-CODE = 0
        MOVE "Y" TO WS-ONCE
    END-IF
    CALL "ConsoleOption" USING CONSOLE-INPUT "stop-when-empty" WS-VALUE
    IF RETURN-CODE = 0
        MOVE "Y" TO WS-STOP-WHEN-EMPTY
    END-IF
    CALL "ConsoleOption" USING CONSOLE-INPUT "quiet" WS-VALUE
    IF RETURN-CODE = 0
        MOVE "Y" TO WS-QUIET
    END-IF
    CALL "ConsoleOption" USING CONSOLE-INPUT "force" WS-VALUE
    IF RETURN-CODE = 0
        MOVE "Y" TO WS-FORCE
    END-IF
    MOVE "sleep" TO WS-OPTION
    MOVE 3 TO WS-NUMBER
    PERFORM NUMBER-OPTION
    MOVE WS-NUMBER TO WS-SLEEP
    MOVE "tries" TO WS-OPTION
    MOVE 1 TO WS-NUMBER
    PERFORM NUMBER-OPTION
    MOVE WS-NUMBER TO WS-TRIES
    MOVE "backoff" TO WS-OPTION
    MOVE 0 TO WS-NUMBER
    PERFORM NUMBER-OPTION
    MOVE WS-NUMBER TO WS-BACKOFF
    MOVE "max-jobs" TO WS-OPTION
    MOVE 0 TO WS-NUMBER
    PERFORM NUMBER-OPTION
    MOVE WS-NUMBER TO WS-MAX-JOBS
    MOVE "max-time" TO WS-OPTION
    MOVE 0 TO WS-NUMBER
    PERFORM NUMBER-OPTION
    MOVE WS-NUMBER TO WS-MAX-TIME
    *> retry_after: a job taken this long ago is taken again
    CALL "Env" USING "QUEUE_RETRY_AFTER" "90" WS-RETRY-AFTER-TEXT
    CALL "HttpWholeNumber" USING WS-RETRY-AFTER-TEXT WS-RETRY-AFTER
    IF RETURN-CODE NOT = 0 OR WS-RETRY-AFTER = 0
        MOVE 90 TO WS-RETRY-AFTER
    END-IF
    MOVE WS-RETRY-AFTER TO WS-RETRY-AFTER-TEXT.

NUMBER-OPTION.
    *> --name=N: WS-NUMBER, or its default if not given
    CALL "ConsoleOption" USING CONSOLE-INPUT WS-OPTION WS-VALUE
    IF RETURN-CODE = 0
        CALL "HttpWholeNumber" USING WS-VALUE WS-NUMBER
        IF RETURN-CODE NOT = 0
            DISPLAY " "
            DISPLAY "   ERROR  The --" FUNCTION TRIM(WS-OPTION)
                    " option must be a whole number."
            DISPLAY " "
            MOVE "Y" TO WS-BAD
        END-IF
    END-IF.

WORK-ONCE.
    *> One turn of the loop: stop, rest, or run the next job
    CALL "QueueRestartSignal" USING "get" WS-RESTART
    IF WS-RESTART NOT = WS-LAST-RESTART
        MOVE "Y" TO WS-STOP
        EXIT PARAGRAPH
    END-IF
    *> In maintenance mode a worker rests, unless --force
    IF WS-FORCE NOT = "Y" AND WS-ONCE NOT = "Y"
        CALL "MaintenanceMode" USING "status"
        IF RETURN-CODE = 0
            IF WS-SLEEP > 0
                MOVE WS-SLEEP TO WS-NUMBER
            ELSE
                MOVE 1 TO WS-NUMBER
            END-IF
            PERFORM SLEEP-SECONDS
            IF WS-STOP-WHEN-EMPTY = "Y"
                MOVE "Y" TO WS-STOP
            END-IF
            EXIT PARAGRAPH
        END-IF
    END-IF
    INITIALIZE MODEL-CALL
    MOVE "reserve" TO MC-OP
    MOVE WS-QUEUES TO MC-VALUE
    MOVE WS-RETRY-AFTER-TEXT TO MC-FIELD
    CALL "QueueJob" USING MODEL-CALL
    IF MC-ERROR NOT = SPACES
        *> As Laravel's worker: report it, rest a second, go on
        CALL "LogError" USING MC-ERROR
        IF WS-QUIET NOT = "Y"
            DISPLAY "   ERROR  " FUNCTION TRIM(MC-ERROR)
        END-IF
        MOVE 1 TO WS-NUMBER
        PERFORM SLEEP-SECONDS
        IF WS-ONCE = "Y" OR WS-STOP-WHEN-EMPTY = "Y"
            MOVE 1 TO WS-EXIT
            MOVE "Y" TO WS-STOP
        END-IF
        EXIT PARAGRAPH
    END-IF
    IF NOT MC-WAS-FOUND
        IF WS-ONCE = "Y" OR WS-STOP-WHEN-EMPTY = "Y"
            MOVE "Y" TO WS-STOP
        ELSE
            MOVE WS-SLEEP TO WS-NUMBER
            PERFORM SLEEP-SECONDS
        END-IF
        EXIT PARAGRAPH
    END-IF
    MOVE MC-RECORD TO QUEUE-JOB-RECORD
    PERFORM PROCESS-JOB
    ADD 1 TO WS-JOBS-DONE
    IF WS-ONCE = "Y"
        MOVE "Y" TO WS-STOP
    END-IF
    IF WS-MAX-JOBS > 0 AND WS-JOBS-DONE >= WS-MAX-JOBS
        MOVE "Y" TO WS-STOP
    END-IF
    IF WS-MAX-TIME > 0
        CALL "Microtime" USING WS-MICROS
        IF WS-MICROS - WS-WORKER-MICROS >= WS-MAX-TIME * 1000000
            MOVE "Y" TO WS-STOP
        END-IF
    END-IF.

PROCESS-JOB.
    CALL "Microtime" USING WS-STARTED-MICROS
    MOVE "RUNNING" TO WS-RIGHT
    PERFORM PRINT-LINE
    INITIALIZE JOB-CONTEXT
    MOVE QUEUE-JOB-NAME TO JC-JOB
    MOVE QUEUE-JOB-DATA TO JC-DATA
    MOVE QUEUE-JOB-ATTEMPTS TO JC-ATTEMPTS
    MOVE QUEUE-JOB-UUID TO JC-UUID
    MOVE QUEUE-JOB-QUEUE TO JC-QUEUE
    IF QUEUE-JOB-TRIES > 0
        MOVE QUEUE-JOB-TRIES TO WS-MAX-TRIES
    ELSE
        MOVE WS-TRIES TO WS-MAX-TRIES
    END-IF
    *> Taken more times than it may be: its worker must have died
    *> running it, maybe because of it
    IF WS-MAX-TRIES > 0 AND QUEUE-JOB-ATTEMPTS > WS-MAX-TRIES
        MOVE SPACES TO WS-EXCEPTION
        STRING FUNCTION TRIM(QUEUE-JOB-NAME)
               " has been attempted too many times."
            DELIMITED BY SIZE INTO WS-EXCEPTION
        END-STRING
        PERFORM REPORT-EXCEPTION
        PERFORM FAIL-JOB
        MOVE "FAIL" TO WS-RIGHT
        PERFORM PRINT-DONE
        EXIT PARAGRAPH
    END-IF
    MOVE "handle" TO JC-OP
    MOVE WS-MAX-TRIES TO JC-TRIES
    MOVE WS-BACKOFF TO JC-BACKOFF
    CALL "JobCall" USING JOB-CONTEXT
    *> The job's own $tries, if it has them
    MOVE JC-TRIES TO WS-MAX-TRIES
    EVALUATE TRUE
        WHEN JC-RELEASED
            MOVE JC-RELEASE-DELAY TO WS-DELAY
            PERFORM RELEASE-JOB
            MOVE "DONE" TO WS-RIGHT
        WHEN JC-FAILED
            MOVE JC-EXCEPTION TO WS-EXCEPTION
            PERFORM FAIL-JOB
            MOVE "FAIL" TO WS-RIGHT
        WHEN JC-THROWN
            MOVE JC-EXCEPTION TO WS-EXCEPTION
            PERFORM REPORT-EXCEPTION
            IF WS-MAX-TRIES > 0 AND QUEUE-JOB-ATTEMPTS >= WS-MAX-TRIES
                PERFORM FAIL-JOB
            ELSE
                MOVE JC-BACKOFF TO WS-DELAY
                PERFORM RELEASE-JOB
            END-IF
            MOVE "FAIL" TO WS-RIGHT
        WHEN OTHER
            PERFORM DELETE-JOB
            MOVE "DONE" TO WS-RIGHT
    END-EVALUATE
    PERFORM PRINT-DONE.

REPORT-EXCEPTION.
    *> As Laravel's handler reports a job's exception: to the log,
    *> with the job as context
    MOVE SPACES TO WS-MESSAGE
    STRING FUNCTION TRIM(WS-EXCEPTION) ' {"job":"'
           FUNCTION TRIM(QUEUE-JOB-NAME) '","uuid":"'
           FUNCTION TRIM(QUEUE-JOB-UUID) '"}'
        DELIMITED BY SIZE INTO WS-MESSAGE
    END-STRING
    CALL "LogError" USING WS-MESSAGE.

RELEASE-JOB.
    INITIALIZE MODEL-CALL
    MOVE "release" TO MC-OP
    MOVE QUEUE-JOB-RECORD TO MC-RECORD
    MOVE WS-DELAY TO WS-DELAY-TEXT
    MOVE WS-DELAY-TEXT TO MC-VALUE
    CALL "QueueJob" USING MODEL-CALL
    IF MC-ERROR NOT = SPACES
        CALL "LogError" USING MC-ERROR
    END-IF.

DELETE-JOB.
    INITIALIZE MODEL-CALL
    MOVE "delete" TO MC-OP
    MOVE QUEUE-JOB-RECORD TO MC-RECORD
    CALL "QueueJob" USING MODEL-CALL
    IF MC-ERROR NOT = SPACES
        CALL "LogError" USING MC-ERROR
    END-IF.

FAIL-JOB.
    *> Into failed_jobs first, then out of jobs, then failed(): a
    *> crash in between leaves the job to fail again, never lost
    INITIALIZE QUEUE-FAILED-JOB-RECORD
    MOVE QUEUE-JOB-UUID TO QUEUE-FAILED-JOB-UUID
    MOVE "database" TO QUEUE-FAILED-JOB-CONNECTION
    MOVE QUEUE-JOB-QUEUE TO QUEUE-FAILED-JOB-QUEUE
    MOVE QUEUE-JOB-NAME TO QUEUE-FAILED-JOB-NAME
    MOVE QUEUE-JOB-TRIES TO QUEUE-FAILED-JOB-TRIES
    MOVE QUEUE-JOB-DATA TO QUEUE-FAILED-JOB-DATA
    MOVE WS-EXCEPTION TO QUEUE-FAILED-JOB-EXCEPTION
    INITIALIZE MODEL-CALL
    MOVE "log" TO MC-OP
    MOVE QUEUE-FAILED-JOB-RECORD TO MC-RECORD
    CALL "QueueFailedJob" USING MODEL-CALL
    IF MC-ERROR NOT = SPACES
        CALL "LogError" USING MC-ERROR
    END-IF
    PERFORM DELETE-JOB
    MOVE "failed" TO JC-OP
    MOVE WS-EXCEPTION TO JC-EXCEPTION
    CALL "JobCall" USING JOB-CONTEXT.

PRINT-DONE.
    *> "12.34ms DONE", or "1.50s FAIL"
    CALL "Microtime" USING WS-MICROS
    COMPUTE WS-TOOK = WS-MICROS - WS-STARTED-MICROS
    MOVE WS-RIGHT TO WS-VALUE
    MOVE SPACES TO WS-RIGHT
    IF WS-TOOK < 1000000
        COMPUTE WS-MS-EDIT = WS-TOOK / 1000
        STRING FUNCTION TRIM(WS-MS-EDIT) "ms " FUNCTION TRIM(WS-VALUE)
            DELIMITED BY SIZE INTO WS-RIGHT
        END-STRING
    ELSE
        COMPUTE WS-SEC-EDIT = WS-TOOK / 1000000
        STRING FUNCTION TRIM(WS-SEC-EDIT) "s " FUNCTION TRIM(WS-VALUE)
            DELIMITED BY SIZE INTO WS-RIGHT
        END-STRING
    END-IF
    PERFORM PRINT-LINE.

PRINT-LINE.
    *> "  2026-12-03 20:56:48 ProcessPodcast ........ RUNNING"
    IF WS-QUIET = "Y"
        EXIT PARAGRAPH
    END-IF
    CALL "Clock" USING "now" WS-NOW
    CALL "DateTimeString" USING WS-NOW WS-DATE-TIME
    MOVE SPACES TO WS-LEFT
    STRING "  " WS-DATE-TIME " " FUNCTION TRIM(QUEUE-JOB-NAME)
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

SLEEP-SECONDS.
    IF WS-NUMBER > 0
        COMPUTE WS-NANOS = WS-NUMBER * 1000000000
        CALL "CBL_GC_NANOSLEEP" USING WS-NANOS
    END-IF.
END PROGRAM QueueWorker.


IDENTIFICATION DIVISION.
PROGRAM-ID. QueueCommand.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "model.cpy".
COPY "queue_failed_job.cpy".
01 WS-EXIT                      PIC 9 VALUE 0.
01 WS-VALUE                     PIC X(256).
01 WS-QUEUE                     PIC X(256).
01 WS-UUID                      PIC X(256).
01 WS-ERROR                     PIC X(320).
01 WS-COUNT                     PIC 9(9).
01 WS-COUNT-EDIT                PIC Z(8)9.
01 WS-FOUND                     PIC X.
01 WS-LAST-ID                   PIC X(32).
01 WS-ENV                       PIC X(32).
01 WS-DATE-TIME                 PIC X(19).
01 WS-MICROS                    PIC 9(18).
01 WS-STARTED                   PIC 9(18).
01 WS-MS-EDIT                   PIC Z(8)9.99.
01 WS-LEFT                      PIC X(200).
01 WS-RIGHT                     PIC X(200).
01 WS-OUT                       PIC X(400).
01 WS-DOTS                      PIC X(120) VALUE ALL ".".
01 WS-LEFT-LEN                  PIC S9(4) COMP.
01 WS-RIGHT-LEN                 PIC S9(4) COMP.
01 WS-DOT-LEN                   PIC S9(4) COMP.
01 I                            PIC 9(4) COMP.
LINKAGE SECTION.
COPY "console.cpy".
PROCEDURE DIVISION USING CONSOLE-INPUT.
    MOVE 0 TO WS-EXIT
    DISPLAY " "
    IF CI-ERROR NOT = SPACES
        DISPLAY "   ERROR  " FUNCTION TRIM(CI-ERROR)
        DISPLAY " "
        MOVE 1 TO RETURN-CODE
        GOBACK
    END-IF
    EVALUATE CI-COMMAND
        WHEN "queue:failed"
            PERFORM LIST-FAILED
        WHEN "queue:retry"
            PERFORM RETRY-FAILED
        WHEN "queue:forget"
            PERFORM FORGET-FAILED
        WHEN "queue:flush"
            PERFORM FLUSH-FAILED
        WHEN "queue:clear"
            PERFORM CLEAR-QUEUE
        WHEN "queue:restart"
            CALL "QueueRestart"
            IF RETURN-CODE = 0
                DISPLAY "   INFO  Broadcasting queue restart signal."
            ELSE
                DISPLAY "   ERROR  Could not write the restart signal to"
                        " the cache. Is CACHE_PATH writable?"
                MOVE 1 TO WS-EXIT
            END-IF
    END-EVALUATE
    DISPLAY " "
    MOVE WS-EXIT TO RETURN-CODE
    GOBACK.

LIST-FAILED.
    *> "  2026-12-03 20:56:48 <uuid> ..... database@default ProcessPodcast"
    MOVE "N" TO WS-FOUND
    MOVE "0" TO WS-LAST-ID
    PERFORM UNTIL EXIT
        PERFORM NEXT-FAILED
        IF NOT MC-WAS-FOUND
            EXIT PERFORM
        END-IF
        MOVE "Y" TO WS-FOUND
        CALL "DateTimeString" USING QUEUE-FAILED-JOB-FAILED-AT
            WS-DATE-TIME
        MOVE SPACES TO WS-LEFT WS-RIGHT
        STRING "  " WS-DATE-TIME " " QUEUE-FAILED-JOB-UUID
            DELIMITED BY SIZE INTO WS-LEFT
        END-STRING
        STRING FUNCTION TRIM(QUEUE-FAILED-JOB-CONNECTION) "@"
               FUNCTION TRIM(QUEUE-FAILED-JOB-QUEUE) " "
               FUNCTION TRIM(QUEUE-FAILED-JOB-NAME)
            DELIMITED BY SIZE INTO WS-RIGHT
        END-STRING
        PERFORM PRINT-LINE
    END-PERFORM
    IF MC-ERROR NOT = SPACES
        DISPLAY "   ERROR  " FUNCTION TRIM(MC-ERROR)
        MOVE 1 TO WS-EXIT
        EXIT PARAGRAPH
    END-IF
    IF WS-FOUND = "N"
        DISPLAY "   INFO  No failed jobs found."
    END-IF.

NEXT-FAILED.
    *> The failed job after WS-LAST-ID, in QUEUE-FAILED-JOB-RECORD
    INITIALIZE MODEL-CALL
    MOVE "after" TO MC-OP
    MOVE WS-LAST-ID TO MC-VALUE
    CALL "QueueFailedJob" USING MODEL-CALL
    IF MC-WAS-FOUND
        MOVE MC-RECORD TO QUEUE-FAILED-JOB-RECORD
        MOVE MC-ID TO WS-LAST-ID
    END-IF.

RETRY-FAILED.
    *> queue:retry <uuid>..., queue:retry all, queue:retry --queue=name
    CALL "ConsoleOption" USING CONSOLE-INPUT "queue" WS-QUEUE
    IF RETURN-CODE NOT = 0
        MOVE SPACES TO WS-QUEUE
    END-IF
    IF CI-ARGUMENT-COUNT = 0 AND WS-QUEUE = SPACES
        DISPLAY "   INFO  No retryable jobs found."
        EXIT PARAGRAPH
    END-IF
    IF CI-ARGUMENT(1) = "all" OR WS-QUEUE NOT = SPACES
        PERFORM RETRY-ALL
        EXIT PARAGRAPH
    END-IF
    DISPLAY "   INFO  Pushing failed queue jobs back onto the queue."
    DISPLAY " "
    PERFORM VARYING I FROM 1 BY 1 UNTIL I > CI-ARGUMENT-COUNT
        MOVE CI-ARGUMENT(I) TO WS-UUID
        PERFORM RETRY-ONE
    END-PERFORM.

RETRY-ALL.
    MOVE "N" TO WS-FOUND
    MOVE "0" TO WS-LAST-ID
    PERFORM UNTIL EXIT
        PERFORM NEXT-FAILED
        IF NOT MC-WAS-FOUND
            EXIT PERFORM
        END-IF
        IF WS-QUEUE = SPACES OR QUEUE-FAILED-JOB-QUEUE = WS-QUEUE
            IF WS-FOUND = "N"
                DISPLAY "   INFO  Pushing failed queue jobs back onto the queue."
                DISPLAY " "
                MOVE "Y" TO WS-FOUND
            END-IF
            MOVE QUEUE-FAILED-JOB-UUID TO WS-UUID
            PERFORM RETRY-ONE
        END-IF
    END-PERFORM
    IF MC-ERROR NOT = SPACES
        DISPLAY "   ERROR  " FUNCTION TRIM(MC-ERROR)
        MOVE 1 TO WS-EXIT
        EXIT PARAGRAPH
    END-IF
    IF WS-FOUND = "N"
        DISPLAY "   INFO  No retryable jobs found."
    END-IF.

RETRY-ONE.
    *> "  <uuid> ............................... 2.10ms DONE"
    CALL "Microtime" USING WS-STARTED
    CALL "QueueRetry" USING WS-UUID WS-ERROR
    EVALUATE RETURN-CODE
        WHEN 0
            CALL "Microtime" USING WS-MICROS
            COMPUTE WS-MS-EDIT = (WS-MICROS - WS-STARTED) / 1000
            MOVE SPACES TO WS-LEFT WS-RIGHT
            STRING "  " FUNCTION TRIM(WS-UUID) DELIMITED BY SIZE
                INTO WS-LEFT
            END-STRING
            STRING FUNCTION TRIM(WS-MS-EDIT) "ms DONE" DELIMITED BY SIZE
                INTO WS-RIGHT
            END-STRING
            PERFORM PRINT-LINE
        WHEN 1
            DISPLAY "   ERROR  Unable to find failed job with ID ["
                    FUNCTION TRIM(WS-UUID) "]."
            MOVE 1 TO WS-EXIT
        WHEN OTHER
            DISPLAY "   ERROR  " FUNCTION TRIM(WS-ERROR)
            MOVE 1 TO WS-EXIT
    END-EVALUATE.

FORGET-FAILED.
    IF CI-ARGUMENT-COUNT = 0
        DISPLAY "   ERROR  Not enough arguments (missing: ""id"")."
        MOVE 1 TO WS-EXIT
        EXIT PARAGRAPH
    END-IF
    CALL "QueueForget" USING CI-ARGUMENT(1) WS-ERROR
    EVALUATE RETURN-CODE
        WHEN 0
            DISPLAY "   INFO  Failed job deleted successfully."
        WHEN 1
            DISPLAY "   ERROR  No failed job matches the given ID."
            MOVE 1 TO WS-EXIT
        WHEN OTHER
            DISPLAY "   ERROR  " FUNCTION TRIM(WS-ERROR)
            MOVE 1 TO WS-EXIT
    END-EVALUATE.

FLUSH-FAILED.
    CALL "QueueFlush" USING WS-COUNT WS-ERROR
    IF RETURN-CODE = 0
        DISPLAY "   INFO  All failed jobs deleted successfully."
    ELSE
        DISPLAY "   ERROR  " FUNCTION TRIM(WS-ERROR)
        MOVE 1 TO WS-EXIT
    END-IF.

CLEAR-QUEUE.
    *> queue:clear [database] [--queue=name]. In production it asks
    *> first, as Laravel does; there is no one to ask, so it needs
    *> --force.
    CALL "Env" USING "APP_ENV" "production" WS-ENV
    CALL "ConsoleOption" USING CONSOLE-INPUT "force" WS-VALUE
    IF RETURN-CODE NOT = 0 AND WS-ENV = "production"
        DISPLAY "   WARN  Application In Production. Command cancelled:"
                " run it again with --force."
        MOVE 1 TO WS-EXIT
        EXIT PARAGRAPH
    END-IF
    CALL "ConsoleOption" USING CONSOLE-INPUT "queue" WS-QUEUE
    IF RETURN-CODE NOT = 0 OR WS-QUEUE = SPACES
        MOVE "default" TO WS-QUEUE
    END-IF
    CALL "QueueClear" USING WS-QUEUE WS-COUNT WS-ERROR
    IF RETURN-CODE NOT = 0
        DISPLAY "   ERROR  " FUNCTION TRIM(WS-ERROR)
        MOVE 1 TO WS-EXIT
        EXIT PARAGRAPH
    END-IF
    MOVE WS-COUNT TO WS-COUNT-EDIT
    IF WS-COUNT = 1
        DISPLAY "   INFO  Cleared 1 job from the [" FUNCTION TRIM(WS-QUEUE)
                "] queue."
    ELSE
        DISPLAY "   INFO  Cleared " FUNCTION TRIM(WS-COUNT-EDIT)
                " jobs from the [" FUNCTION TRIM(WS-QUEUE) "] queue."
    END-IF.

PRINT-LINE.
    *> WS-LEFT, dots, WS-RIGHT: 80 columns, as Laravel's two columns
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
END PROGRAM QueueCommand.
