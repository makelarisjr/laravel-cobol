*> ===============================================================
*> Queue.cbl: Laravel's queues. A job is a program in app/Jobs,
*> called with a JOB-CONTEXT (jobcontext.cpy); dispatching it puts
*> it on a queue, and a worker (./artisan queue:work) runs it:
*>
*>   INITIALIZE PENDING-JOB
*>   CALL "JobOnQueue" USING PENDING-JOB "podcasts"
*>   CALL "Dispatch" USING PENDING-JOB "ProcessPodcast" WS-PODCAST
*>
*> Dispatching:
*>   JobOnQueue, JobDelay, JobOnConnection
*>                   ->onQueue(), ->delay(), ->onConnection()
*>   Dispatch        ProcessPodcast::dispatch($podcast)
*>   DispatchSync    ProcessPodcast::dispatchSync($podcast)
*> In a job:
*>   JobThrow        throw new Exception('...'): this attempt failed
*>   JobRelease      $this->release(10)
*>   JobFail         $this->fail('...'): failed for good
*> The queue (what the queue: commands do):
*>   QueueSize, QueueClear, QueueRetry, QueueForget, QueueFlush,
*>   QueueFailedCount, QueueRestart
*> Queue::fake() for tests: QueueFake and QueueFakeReset, with the
*> assertions in tests/TestCase.cbl.
*>   StrUuid         Str::uuid(): a random (version 4) UUID
*>
*> QUEUE_CONNECTION picks where Dispatch sends a job: database (the
*> default: the jobs table, for a worker), sync (run it now, as
*> DispatchSync) or null (drop it).
*> ===============================================================

IDENTIFICATION DIVISION.
PROGRAM-ID. StrUuid.
DATA DIVISION.
WORKING-STORAGE SECTION.
01 WS-HEX                       PIC X(40).
01 WS-DIGITS                    PIC X(16) VALUE "0123456789abcdef".
01 WS-VARIANTS                  PIC X(4) VALUE "89ab".
01 WS-AT                        PIC 9(4) COMP.
LINKAGE SECTION.
01 L-UUID                       PIC X(36).
PROCEDURE DIVISION USING L-UUID.
    *> 8-4-4-4-12 hex digits; version 4, and the RFC 4122 variant
    CALL "RandomHex" USING WS-HEX
    MOVE "4" TO WS-HEX(13:1)
    PERFORM VARYING WS-AT FROM 1 BY 1 UNTIL WS-AT > 16
        IF WS-DIGITS(WS-AT:1) = WS-HEX(17:1)
            EXIT PERFORM
        END-IF
    END-PERFORM
    MOVE WS-VARIANTS(FUNCTION MOD(WS-AT - 1, 4) + 1:1) TO WS-HEX(17:1)
    STRING WS-HEX(1:8) "-" WS-HEX(9:4) "-" WS-HEX(13:4) "-"
           WS-HEX(17:4) "-" WS-HEX(21:12)
        DELIMITED BY SIZE INTO L-UUID
    END-STRING
    GOBACK.
END PROGRAM StrUuid.


IDENTIFICATION DIVISION.
PROGRAM-ID. JobOnQueue.
DATA DIVISION.
WORKING-STORAGE SECTION.
01 WS-LEN                       PIC 9(8) COMP.
01 WS-BAD                       PIC 9(8) COMP.
01 WS-NAME                      PIC X(256).
LINKAGE SECTION.
COPY "queue.cpy".
01 L-QUEUE                      PIC X ANY LENGTH.
PROCEDURE DIVISION USING PENDING-JOB L-QUEUE.
    *> ->onQueue('podcasts'): a name of up to 32 characters, without
    *> the spaces and commas a worker's --queue list is split on
    IF PJ-ERROR NOT = SPACES
        GOBACK
    END-IF
    MOVE 0 TO WS-LEN WS-BAD
    IF L-QUEUE NOT = SPACES
        MOVE FUNCTION LENGTH(FUNCTION TRIM(L-QUEUE)) TO WS-LEN
        MOVE FUNCTION TRIM(L-QUEUE) TO WS-NAME
        IF WS-LEN <= LENGTH OF WS-NAME
            INSPECT WS-NAME(1:WS-LEN) TALLYING WS-BAD FOR ALL "," ALL " "
        END-IF
    END-IF
    IF WS-LEN = 0 OR WS-LEN > LENGTH OF PJ-QUEUE OR WS-BAD > 0
        STRING "Queue name [" FUNCTION TRIM(L-QUEUE) "] must be 1 to 32"
               " characters, without spaces or commas."
            DELIMITED BY SIZE INTO PJ-ERROR
        END-STRING
        GOBACK
    END-IF
    MOVE FUNCTION TRIM(L-QUEUE) TO PJ-QUEUE
    GOBACK.
END PROGRAM JobOnQueue.


IDENTIFICATION DIVISION.
PROGRAM-ID. JobDelay.
DATA DIVISION.
WORKING-STORAGE SECTION.
01 WS-NUMBER                    PIC 9(9).
LINKAGE SECTION.
COPY "queue.cpy".
01 L-SECONDS                    PIC X ANY LENGTH.
PROCEDURE DIVISION USING PENDING-JOB L-SECONDS.
    *> ->delay(60): seconds before a worker may take the job
    CALL "HttpWholeNumber" USING L-SECONDS WS-NUMBER
    IF RETURN-CODE NOT = 0
        IF PJ-ERROR = SPACES
            STRING "Delay [" FUNCTION TRIM(L-SECONDS)
                   "] is not a whole number of seconds."
                DELIMITED BY SIZE INTO PJ-ERROR
            END-STRING
        END-IF
        GOBACK
    END-IF
    MOVE WS-NUMBER TO PJ-DELAY
    GOBACK.
END PROGRAM JobDelay.


IDENTIFICATION DIVISION.
PROGRAM-ID. JobOnConnection.
DATA DIVISION.
LINKAGE SECTION.
COPY "queue.cpy".
01 L-CONNECTION                 PIC X ANY LENGTH.
PROCEDURE DIVISION USING PENDING-JOB L-CONNECTION.
    *> ->onConnection('sync'): database, sync or null, whatever
    *> QUEUE_CONNECTION says
    MOVE L-CONNECTION TO PJ-CONNECTION
    GOBACK.
END PROGRAM JobOnConnection.


IDENTIFICATION DIVISION.
PROGRAM-ID. JobCall IS RECURSIVE.
*> RECURSIVE, as are JobCheck, Dispatch and DispatchSync, and with
*> LOCAL-STORAGE: a job may dispatch a job, so these are called
*> again while they run (the worker's JobCall is running the job;
*> on sync, so are Dispatch and DispatchSync)
DATA DIVISION.
LOCAL-STORAGE SECTION.
01 WS-PROGRAM                   PIC X(31).
LINKAGE SECTION.
COPY "jobcontext.cpy".
PROCEDURE DIVISION USING JOB-CONTEXT.
    *> Call the job JC-JOB names. RETURN-CODE 1 if there is no such
    *> program, which counts as the job throwing. A handle starts
    *> with no result; failed keeps JC-EXCEPTION, its reason.
    IF JC-OP = "handle"
        MOVE SPACES TO JC-RESULT JC-EXCEPTION
        MOVE 0 TO JC-RELEASE-DELAY
    END-IF
    MOVE JC-JOB TO WS-PROGRAM
    MOVE 0 TO RETURN-CODE
    CALL WS-PROGRAM USING JOB-CONTEXT
        ON EXCEPTION
            MOVE "thrown" TO JC-RESULT
            STRING "Job program [" FUNCTION TRIM(JC-JOB)
                   "] was not found. Run make if it is new."
                DELIMITED BY SIZE INTO JC-EXCEPTION
            END-STRING
            MOVE 1 TO RETURN-CODE
            GOBACK
    END-CALL
    MOVE 0 TO RETURN-CODE
    GOBACK.
END PROGRAM JobCall.


IDENTIFICATION DIVISION.
PROGRAM-ID. JobCheck IS RECURSIVE.
DATA DIVISION.
LOCAL-STORAGE SECTION.
01 WS-LEN                       PIC 9(8) COMP.
LINKAGE SECTION.
COPY "queue.cpy".
COPY "jobcontext.cpy".
01 L-JOB                        PIC X ANY LENGTH.
01 L-DATA                       PIC X ANY LENGTH.
PROCEDURE DIVISION USING PENDING-JOB JOB-CONTEXT L-JOB L-DATA.
    *> What Dispatch and DispatchSync check first: a program name,
    *> data that fits, and a program by that name (asked for its
    *> properties, as Laravel reads them when it queues a job).
    *> RETURN-CODE 1 with PJ-ERROR set if not.
    MOVE 1 TO RETURN-CODE
    IF PJ-ERROR NOT = SPACES
        GOBACK
    END-IF
    MOVE 0 TO WS-LEN
    IF L-JOB NOT = SPACES
        MOVE FUNCTION LENGTH(FUNCTION TRIM(L-JOB)) TO WS-LEN
    END-IF
    IF WS-LEN = 0 OR WS-LEN > 31
        STRING "Job program [" FUNCTION TRIM(L-JOB)
               "] is not a program name of 1 to 31 characters."
            DELIMITED BY SIZE INTO PJ-ERROR
        END-STRING
        GOBACK
    END-IF
    IF FUNCTION LENGTH(L-DATA) > LENGTH OF JC-DATA
        IF L-DATA(LENGTH OF JC-DATA + 1:) NOT = SPACES
            MOVE "A job's data can be at most 512 bytes." TO PJ-ERROR
            GOBACK
        END-IF
    END-IF
    INITIALIZE JOB-CONTEXT
    MOVE "properties" TO JC-OP
    MOVE FUNCTION TRIM(L-JOB) TO JC-JOB
    MOVE L-DATA TO JC-DATA
    MOVE PJ-QUEUE TO JC-QUEUE
    IF JC-QUEUE = SPACES
        MOVE "default" TO JC-QUEUE
    END-IF
    CALL "JobCall" USING JOB-CONTEXT
    IF RETURN-CODE NOT = 0
        MOVE JC-EXCEPTION TO PJ-ERROR
        MOVE 1 TO RETURN-CODE
        GOBACK
    END-IF
    MOVE 0 TO RETURN-CODE
    GOBACK.
END PROGRAM JobCheck.


IDENTIFICATION DIVISION.
PROGRAM-ID. Dispatch IS RECURSIVE.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "queuefake.cpy".
LOCAL-STORAGE SECTION.
COPY "jobcontext.cpy".
COPY "queue_job.cpy".
COPY "model.cpy".
01 WS-CONNECTION                PIC X(16).
01 WS-NOW                       PIC 9(12).
LINKAGE SECTION.
COPY "queue.cpy".
01 L-JOB                        PIC X ANY LENGTH.
01 L-DATA                       PIC X ANY LENGTH.
PROCEDURE DIVISION USING PENDING-JOB L-JOB L-DATA.
    *> ProcessPodcast::dispatch($podcast). L-DATA is what the job
    *> gets in JC-DATA: any record of up to 512 bytes. RETURN-CODE 0:
    *> it is queued (PJ-UUID names it); 1: PJ-ERROR says why not.
    MOVE SPACES TO PJ-UUID
    CALL "JobCheck" USING PENDING-JOB JOB-CONTEXT L-JOB L-DATA
    IF RETURN-CODE NOT = 0
        GOBACK
    END-IF
    *> Queue::fake(): recorded, not queued, whatever the connection
    IF QF-FAKING = "Y"
        ADD 1 TO QF-PUSHED-COUNT
        IF QF-PUSHED-COUNT <= 32
            MOVE JC-JOB TO QF-PUSHED-JOB(QF-PUSHED-COUNT)
            MOVE JC-QUEUE TO QF-PUSHED-QUEUE(QF-PUSHED-COUNT)
            MOVE PJ-DELAY TO QF-PUSHED-DELAY(QF-PUSHED-COUNT)
            MOVE JC-DATA TO QF-PUSHED-DATA(QF-PUSHED-COUNT)
        END-IF
        CALL "StrUuid" USING PJ-UUID
        MOVE 0 TO RETURN-CODE
        GOBACK
    END-IF
    MOVE PJ-CONNECTION TO WS-CONNECTION
    IF WS-CONNECTION = SPACES
        CALL "Env" USING "QUEUE_CONNECTION" "database" WS-CONNECTION
    END-IF
    EVALUATE WS-CONNECTION
        WHEN "sync"
            CALL "DispatchSync" USING PENDING-JOB L-JOB L-DATA
            GOBACK
        WHEN "null"
            MOVE 0 TO RETURN-CODE
            GOBACK
        WHEN "database"
        WHEN SPACES
            CONTINUE
        WHEN OTHER
            STRING "The [" FUNCTION TRIM(WS-CONNECTION)
                   "] queue connection has not been configured."
                DELIMITED BY SIZE INTO PJ-ERROR
            END-STRING
            MOVE 1 TO RETURN-CODE
            GOBACK
    END-EVALUATE
    INITIALIZE QUEUE-JOB-RECORD
    CALL "StrUuid" USING PJ-UUID
    MOVE JC-QUEUE TO QUEUE-JOB-QUEUE
    MOVE JC-JOB TO QUEUE-JOB-NAME
    MOVE PJ-UUID TO QUEUE-JOB-UUID
    MOVE 0 TO QUEUE-JOB-ATTEMPTS
    MOVE JC-TRIES TO QUEUE-JOB-TRIES
    CALL "Clock" USING "now" WS-NOW
    COMPUTE QUEUE-JOB-AVAILABLE-AT = WS-NOW + PJ-DELAY
    MOVE JC-DATA TO QUEUE-JOB-DATA
    INITIALIZE MODEL-CALL
    MOVE "push" TO MC-OP
    MOVE QUEUE-JOB-RECORD TO MC-RECORD
    CALL "QueueJob" USING MODEL-CALL
    IF MC-ERROR NOT = SPACES
        MOVE MC-ERROR TO PJ-ERROR
        MOVE SPACES TO PJ-UUID
        MOVE 1 TO RETURN-CODE
        GOBACK
    END-IF
    MOVE 0 TO RETURN-CODE
    GOBACK.
END PROGRAM Dispatch.


IDENTIFICATION DIVISION.
PROGRAM-ID. DispatchSync IS RECURSIVE.
DATA DIVISION.
LOCAL-STORAGE SECTION.
COPY "jobcontext.cpy".
01 WS-EXCEPTION                 PIC X(320).
LINKAGE SECTION.
COPY "queue.cpy".
01 L-JOB                        PIC X ANY LENGTH.
01 L-DATA                       PIC X ANY LENGTH.
PROCEDURE DIVISION USING PENDING-JOB L-JOB L-DATA.
    *> ProcessPodcast::dispatchSync($podcast): run it now, in this
    *> process, once. If it throws, its failed() runs and RETURN-CODE
    *> is 1, with the message in PJ-ERROR, as Laravel rethrows.
    *> JobRelease does nothing here, and JobFail runs failed().
    MOVE SPACES TO PJ-UUID
    CALL "JobCheck" USING PENDING-JOB JOB-CONTEXT L-JOB L-DATA
    IF RETURN-CODE NOT = 0
        GOBACK
    END-IF
    CALL "StrUuid" USING PJ-UUID
    MOVE PJ-UUID TO JC-UUID
    MOVE "handle" TO JC-OP
    MOVE 1 TO JC-ATTEMPTS
    MOVE 0 TO JC-TRIES JC-BACKOFF
    CALL "JobCall" USING JOB-CONTEXT
    EVALUATE TRUE
        WHEN JC-THROWN
            MOVE JC-EXCEPTION TO PJ-ERROR
            PERFORM CALL-FAILED
            MOVE 1 TO RETURN-CODE
        WHEN JC-FAILED
            PERFORM CALL-FAILED
            MOVE 0 TO RETURN-CODE
        WHEN OTHER
            MOVE 0 TO RETURN-CODE
    END-EVALUATE
    GOBACK.

CALL-FAILED.
    MOVE JC-EXCEPTION TO WS-EXCEPTION
    MOVE "failed" TO JC-OP
    CALL "JobCall" USING JOB-CONTEXT
    *> failed() can't change the message the job failed with
    MOVE WS-EXCEPTION TO JC-EXCEPTION.
END PROGRAM DispatchSync.


IDENTIFICATION DIVISION.
PROGRAM-ID. JobThrow.
DATA DIVISION.
LINKAGE SECTION.
COPY "jobcontext.cpy".
01 L-MESSAGE                    PIC X ANY LENGTH.
PROCEDURE DIVISION USING JOB-CONTEXT L-MESSAGE.
    *> throw new Exception('...'), from handle: this attempt failed.
    *> The job should GOBACK next. A worker tries it again, after its
    *> backoff, until it has used its tries, and then it fails.
    MOVE "thrown" TO JC-RESULT
    MOVE L-MESSAGE TO JC-EXCEPTION
    IF JC-EXCEPTION = SPACES
        MOVE "The job threw an exception." TO JC-EXCEPTION
    END-IF
    GOBACK.
END PROGRAM JobThrow.


IDENTIFICATION DIVISION.
PROGRAM-ID. JobRelease.
DATA DIVISION.
WORKING-STORAGE SECTION.
01 WS-NUMBER                    PIC 9(9).
LINKAGE SECTION.
COPY "jobcontext.cpy".
01 L-SECONDS                    PIC X ANY LENGTH.
PROCEDURE DIVISION USING JOB-CONTEXT L-SECONDS.
    *> $this->release(10): back on the queue, to be tried again in
    *> that many seconds (blank: now). This attempt still counts.
    MOVE "released" TO JC-RESULT
    MOVE 0 TO JC-RELEASE-DELAY
    IF L-SECONDS NOT = SPACES
        CALL "HttpWholeNumber" USING L-SECONDS WS-NUMBER
        IF RETURN-CODE = 0 AND WS-NUMBER <= 999999
            MOVE WS-NUMBER TO JC-RELEASE-DELAY
        END-IF
    END-IF
    GOBACK.
END PROGRAM JobRelease.


IDENTIFICATION DIVISION.
PROGRAM-ID. JobFail.
DATA DIVISION.
LINKAGE SECTION.
COPY "jobcontext.cpy".
01 L-MESSAGE                    PIC X ANY LENGTH.
PROCEDURE DIVISION USING JOB-CONTEXT L-MESSAGE.
    *> $this->fail('...'): failed for good, whatever tries are left.
    *> Its failed() runs, and it goes to failed_jobs.
    MOVE "failed" TO JC-RESULT
    MOVE L-MESSAGE TO JC-EXCEPTION
    IF JC-EXCEPTION = SPACES
        MOVE "This job was marked as failed." TO JC-EXCEPTION
    END-IF
    GOBACK.
END PROGRAM JobFail.


*> ---- the queue -----------------------------------------------------

IDENTIFICATION DIVISION.
PROGRAM-ID. QueueSize.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "model.cpy".
LINKAGE SECTION.
01 L-QUEUE                      PIC X ANY LENGTH.
01 L-COUNT                      PIC 9(9).
PROCEDURE DIVISION USING L-QUEUE L-COUNT.
    *> Queue::size('podcasts'): its jobs, waiting or running (blank:
    *> every queue's). RETURN-CODE 1 if the table can't be read; the
    *> log says why.
    MOVE 0 TO L-COUNT
    INITIALIZE MODEL-CALL
    MOVE "size" TO MC-OP
    MOVE L-QUEUE TO MC-VALUE
    CALL "QueueJob" USING MODEL-CALL
    IF MC-ERROR NOT = SPACES
        CALL "LogError" USING MC-ERROR
        MOVE 1 TO RETURN-CODE
        GOBACK
    END-IF
    MOVE FUNCTION NUMVAL(MC-ID) TO L-COUNT
    MOVE 0 TO RETURN-CODE
    GOBACK.
END PROGRAM QueueSize.


IDENTIFICATION DIVISION.
PROGRAM-ID. QueueClear.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "model.cpy".
LINKAGE SECTION.
01 L-QUEUE                      PIC X ANY LENGTH.
01 L-COUNT                      PIC 9(9).
01 L-ERROR                      PIC X ANY LENGTH.
PROCEDURE DIVISION USING L-QUEUE L-COUNT L-ERROR.
    *> queue:clear: delete every job on the queue, running or not.
    *> L-COUNT says how many. RETURN-CODE 1: L-ERROR says why not.
    MOVE 0 TO L-COUNT
    MOVE SPACES TO L-ERROR
    INITIALIZE MODEL-CALL
    MOVE "clear" TO MC-OP
    MOVE L-QUEUE TO MC-VALUE
    IF MC-VALUE = SPACES
        MOVE "default" TO MC-VALUE
    END-IF
    CALL "QueueJob" USING MODEL-CALL
    IF MC-ERROR NOT = SPACES
        MOVE MC-ERROR TO L-ERROR
        MOVE 1 TO RETURN-CODE
        GOBACK
    END-IF
    MOVE FUNCTION NUMVAL(MC-ID) TO L-COUNT
    MOVE 0 TO RETURN-CODE
    GOBACK.
END PROGRAM QueueClear.


IDENTIFICATION DIVISION.
PROGRAM-ID. QueueRetry.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "model.cpy".
COPY "queue_job.cpy".
COPY "queue_failed_job.cpy".
01 WS-NOW                       PIC 9(12).
01 WS-RC                        PIC 9.
LINKAGE SECTION.
01 L-UUID                       PIC X ANY LENGTH.
01 L-ERROR                      PIC X ANY LENGTH.
PROCEDURE DIVISION USING L-UUID L-ERROR.
    *> queue:retry <uuid>: the failed job goes back on its queue, as
    *> it was dispatched (no attempts yet, the same uuid), and leaves
    *> failed_jobs. RETURN-CODE 0: done; 1: no failed job has that
    *> uuid; 2: L-ERROR says what went wrong.
    MOVE SPACES TO L-ERROR
    *> Both tables change under one lock: never in both, or neither
    CALL "QueueLock" USING "lock"
    IF RETURN-CODE NOT = 0
        MOVE "Could not lock the queue: is DB_PATH there, and writable?"
            TO L-ERROR
        MOVE 2 TO RETURN-CODE
        GOBACK
    END-IF
    INITIALIZE MODEL-CALL
    MOVE "find" TO MC-OP
    MOVE L-UUID TO MC-VALUE
    CALL "QueueFailedJob" USING MODEL-CALL
    EVALUATE TRUE
        WHEN MC-ERROR NOT = SPACES
            MOVE MC-ERROR TO L-ERROR
            MOVE 2 TO WS-RC
        WHEN NOT MC-WAS-FOUND
            MOVE 1 TO WS-RC
        WHEN OTHER
            PERFORM PUSH-BACK
    END-EVALUATE
    CALL "QueueLock" USING "unlock"
    MOVE WS-RC TO RETURN-CODE
    GOBACK.

PUSH-BACK.
    MOVE MC-RECORD TO QUEUE-FAILED-JOB-RECORD
    INITIALIZE QUEUE-JOB-RECORD
    MOVE QUEUE-FAILED-JOB-QUEUE TO QUEUE-JOB-QUEUE
    MOVE QUEUE-FAILED-JOB-NAME TO QUEUE-JOB-NAME
    MOVE QUEUE-FAILED-JOB-UUID TO QUEUE-JOB-UUID
    MOVE QUEUE-FAILED-JOB-TRIES TO QUEUE-JOB-TRIES
    MOVE QUEUE-FAILED-JOB-DATA TO QUEUE-JOB-DATA
    MOVE 0 TO QUEUE-JOB-ATTEMPTS
    CALL "Clock" USING "now" WS-NOW
    MOVE WS-NOW TO QUEUE-JOB-AVAILABLE-AT
    INITIALIZE MODEL-CALL
    MOVE "push" TO MC-OP
    MOVE QUEUE-JOB-RECORD TO MC-RECORD
    CALL "QueueJob" USING MODEL-CALL
    IF MC-ERROR NOT = SPACES
        MOVE MC-ERROR TO L-ERROR
        MOVE 2 TO WS-RC
        EXIT PARAGRAPH
    END-IF
    INITIALIZE MODEL-CALL
    MOVE "delete" TO MC-OP
    MOVE QUEUE-FAILED-JOB-UUID TO MC-VALUE
    CALL "QueueFailedJob" USING MODEL-CALL
    IF MC-ERROR NOT = SPACES
        MOVE MC-ERROR TO L-ERROR
        MOVE 2 TO WS-RC
        EXIT PARAGRAPH
    END-IF
    MOVE 0 TO WS-RC.
END PROGRAM QueueRetry.


IDENTIFICATION DIVISION.
PROGRAM-ID. QueueForget.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "model.cpy".
LINKAGE SECTION.
01 L-UUID                       PIC X ANY LENGTH.
01 L-ERROR                      PIC X ANY LENGTH.
PROCEDURE DIVISION USING L-UUID L-ERROR.
    *> queue:forget <uuid>: delete one failed job. RETURN-CODE 0:
    *> deleted; 1: none has that uuid; 2: L-ERROR says what went wrong.
    MOVE SPACES TO L-ERROR
    INITIALIZE MODEL-CALL
    MOVE "delete" TO MC-OP
    MOVE L-UUID TO MC-VALUE
    CALL "QueueFailedJob" USING MODEL-CALL
    EVALUATE TRUE
        WHEN MC-ERROR NOT = SPACES
            MOVE MC-ERROR TO L-ERROR
            MOVE 2 TO RETURN-CODE
        WHEN NOT MC-WAS-FOUND
            MOVE 1 TO RETURN-CODE
        WHEN OTHER
            MOVE 0 TO RETURN-CODE
    END-EVALUATE
    GOBACK.
END PROGRAM QueueForget.


IDENTIFICATION DIVISION.
PROGRAM-ID. QueueFlush.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "model.cpy".
LINKAGE SECTION.
01 L-COUNT                      PIC 9(9).
01 L-ERROR                      PIC X ANY LENGTH.
PROCEDURE DIVISION USING L-COUNT L-ERROR.
    *> queue:flush: delete every failed job; L-COUNT says how many.
    *> RETURN-CODE 1: L-ERROR says why not.
    MOVE 0 TO L-COUNT
    MOVE SPACES TO L-ERROR
    INITIALIZE MODEL-CALL
    MOVE "flush" TO MC-OP
    CALL "QueueFailedJob" USING MODEL-CALL
    IF MC-ERROR NOT = SPACES
        MOVE MC-ERROR TO L-ERROR
        MOVE 1 TO RETURN-CODE
        GOBACK
    END-IF
    MOVE FUNCTION NUMVAL(MC-ID) TO L-COUNT
    MOVE 0 TO RETURN-CODE
    GOBACK.
END PROGRAM QueueFlush.


IDENTIFICATION DIVISION.
PROGRAM-ID. QueueFailedCount.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "model.cpy".
LINKAGE SECTION.
01 L-COUNT                      PIC 9(9).
PROCEDURE DIVISION USING L-COUNT.
    *> How many jobs failed_jobs holds. RETURN-CODE 1 if the table
    *> can't be read; the log says why.
    MOVE 0 TO L-COUNT
    INITIALIZE MODEL-CALL
    MOVE "count" TO MC-OP
    CALL "QueueFailedJob" USING MODEL-CALL
    IF MC-ERROR NOT = SPACES
        CALL "LogError" USING MC-ERROR
        MOVE 1 TO RETURN-CODE
        GOBACK
    END-IF
    MOVE FUNCTION NUMVAL(MC-ID) TO L-COUNT
    MOVE 0 TO RETURN-CODE
    GOBACK.
END PROGRAM QueueFailedCount.


IDENTIFICATION DIVISION.
PROGRAM-ID. QueueRestart.
DATA DIVISION.
WORKING-STORAGE SECTION.
01 WS-TIME                      PIC 9(12).
PROCEDURE DIVISION.
    *> queue:restart: every worker stops once its current job is done
    *> (a supervisor such as Docker's restart policy starts it again,
    *> running the code built since). RETURN-CODE 1: the signal could
    *> not be written.
    CALL "QueueRestartSignal" USING "put" WS-TIME
    GOBACK.
END PROGRAM QueueRestart.


*> ---- Queue::fake() --------------------------------------------------

IDENTIFICATION DIVISION.
PROGRAM-ID. QueueFake.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "queuefake.cpy".
PROCEDURE DIVISION.
    *> Queue::fake(): from now on Dispatch records jobs instead of
    *> queueing them, for QueueAssertPushed and the rest.
    *> DispatchSync still runs its job.
    MOVE "Y" TO QF-FAKING
    MOVE 0 TO QF-PUSHED-COUNT
    GOBACK.
END PROGRAM QueueFake.


IDENTIFICATION DIVISION.
PROGRAM-ID. QueueFakeReset.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "queuefake.cpy".
PROCEDURE DIVISION.
    *> Not faking, nothing recorded. The test helper "It" calls this
    *> before every test.
    INITIALIZE QUEUE-FAKES
    MOVE "N" TO QF-FAKING QF-RAN
    GOBACK.
END PROGRAM QueueFakeReset.
