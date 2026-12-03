*> ===============================================================
*> QueueStore.cbl: where the database queue keeps its jobs.
*>   QueueLock           one lock for both tables
*>   QueueJob            the jobs table (framework model)
*>   QueueFailedJob      the failed_jobs table (framework model)
*>   QueueRestartSignal  queue:restart's timestamp, in the cache
*>
*> Workers, web requests and commands all read and write the same
*> two indexed files, and an indexed file is not safe to change from
*> two processes at once. So every operation on them takes QueueLock
*> first: an exclusive flock() on queue.lock, next to the tables in
*> DB_PATH. The kernel lets it go when the process ends, however it
*> ends, so a worker that dies holding it can't block the others.
*> Under the lock a worker's "reserve" (find the next job, mark it
*> taken) is one step, so two workers never take the same job.
*> ===============================================================

IDENTIFICATION DIVISION.
PROGRAM-ID. QueueLock.
ENVIRONMENT DIVISION.
CONFIGURATION SECTION.
SPECIAL-NAMES.
    CALL-CONVENTION 8 IS STATIC-LINK.
DATA DIVISION.
WORKING-STORAGE SECTION.
*> Taken this many times by this process: only the first takes the
*> flock and only the last lets it go, so an operation made of
*> several can hold it throughout
01 WS-DEPTH                     PIC 9(4) COMP VALUE 0.
*> CBL_OPEN_FILE's handle is the file descriptor, as a C int
01 WS-HANDLE                    PIC X(4).
01 WS-FD REDEFINES WS-HANDLE    USAGE BINARY-LONG.
01 WS-ACCESS                    PIC X COMP-X VALUE 3.
01 WS-DENY                      PIC X COMP-X VALUE 0.
01 WS-DEVICE                    PIC X COMP-X VALUE 0.
01 WS-OPERATION                 USAGE BINARY-LONG.
01 WS-RESULT                    USAGE BINARY-LONG.
01 WS-TRIES                     PIC 9(4) COMP.
01 WS-DB-PATH                   PIC X(200).
01 WS-LOCK-PATH                 PIC X(256).
LINKAGE SECTION.
01 L-OP                         PIC X ANY LENGTH.
PROCEDURE DIVISION USING L-OP.
    *> CALL "QueueLock" USING "lock" ... CALL "QueueLock" USING
    *> "unlock". RETURN-CODE 1: the lock file can't be opened (is
    *> DB_PATH there, and writable?).
    MOVE 0 TO RETURN-CODE
    EVALUATE L-OP
        WHEN "lock"
            IF WS-DEPTH = 0
                PERFORM TAKE-LOCK
                IF RETURN-CODE NOT = 0
                    GOBACK
                END-IF
            END-IF
            ADD 1 TO WS-DEPTH
        WHEN "unlock"
            IF WS-DEPTH = 1
                PERFORM LET-GO
            END-IF
            IF WS-DEPTH > 0
                SUBTRACT 1 FROM WS-DEPTH
            END-IF
    END-EVALUATE
    GOBACK.

TAKE-LOCK.
    CALL "Env" USING "DB_PATH" "storage/database" WS-DB-PATH
    MOVE SPACES TO WS-LOCK-PATH
    STRING FUNCTION TRIM(WS-DB-PATH) "/queue.lock"
        DELIMITED BY SIZE INTO WS-LOCK-PATH
    END-STRING
    CALL "CBL_OPEN_FILE" USING WS-LOCK-PATH WS-ACCESS WS-DENY WS-DEVICE
        WS-HANDLE
    IF RETURN-CODE NOT = 0
        CALL "CBL_CREATE_FILE" USING WS-LOCK-PATH WS-ACCESS WS-DENY
            WS-DEVICE WS-HANDLE
        IF RETURN-CODE NOT = 0
            MOVE 1 TO RETURN-CODE
            EXIT PARAGRAPH
        END-IF
    END-IF
    *> LOCK_EX: wait for any other process to let go. A signal can
    *> interrupt the wait; then wait again.
    MOVE 2 TO WS-OPERATION
    PERFORM VARYING WS-TRIES FROM 1 BY 1 UNTIL WS-TRIES > 100
        CALL STATIC-LINK "flock" USING BY VALUE WS-FD
            BY VALUE WS-OPERATION RETURNING WS-RESULT
        IF WS-RESULT = 0
            EXIT PERFORM
        END-IF
    END-PERFORM
    IF WS-RESULT NOT = 0
        CALL "CBL_CLOSE_FILE" USING WS-HANDLE
        MOVE 1 TO RETURN-CODE
        EXIT PARAGRAPH
    END-IF
    MOVE 0 TO RETURN-CODE.

LET-GO.
    *> LOCK_UN; closing the file would let go of it too
    MOVE 8 TO WS-OPERATION
    CALL STATIC-LINK "flock" USING BY VALUE WS-FD
        BY VALUE WS-OPERATION RETURNING WS-RESULT
    CALL "CBL_CLOSE_FILE" USING WS-HANDLE.
END PROGRAM QueueLock.


*> ===============================================================
*> QueueJob: the jobs table, Laravel's database queue.
*>   primary key  id, which is also the order jobs are taken in
*> Called with a MODEL-CALL (framework/copybooks/model.cpy), the row
*> a QUEUE-JOB-RECORD (queue_job.cpy):
*>   push      MC-RECORD gets the next id and created_at
*>   reserve   the first job a worker may take now, from the queues
*>             in MC-VALUE ("high,default", in that order), marked
*>             as taken: attempts + 1, reserved_at = now. A job taken
*>             more than MC-FIELD seconds ago (retry_after) is taken
*>             again: its worker must have died.
*>   release   MC-RECORD (a job reserved) back on its queue, for
*>             MC-VALUE seconds from now, at the back of the queue
*>   delete    MC-RECORD, a job reserved: done
*>   find      the job with the id in MC-VALUE
*>   after     the first job with an id above MC-VALUE: a cursor
*>   size      how many jobs the queue in MC-VALUE holds (blank: all
*>             queues), in MC-ID
*>   clear     delete them; how many, in MC-ID
*>   migrate, fresh
*> release and delete check the job's uuid too, so a job a second
*> worker has taken since is never touched.
*> ===============================================================
IDENTIFICATION DIVISION.
PROGRAM-ID. QueueJob.
ENVIRONMENT DIVISION.
INPUT-OUTPUT SECTION.
FILE-CONTROL.
    SELECT JOBS-TABLE ASSIGN TO DYNAMIC WS-TABLE-PATH
        ORGANIZATION INDEXED
        ACCESS MODE DYNAMIC
        RECORD KEY DB-QUEUE-JOB-ID
        FILE STATUS WS-FS.
DATA DIVISION.
FILE SECTION.
FD JOBS-TABLE.
COPY "queue_job.cpy" REPLACING LEADING ==QUEUE-JOB-== BY ==DB-QUEUE-JOB-==.
WORKING-STORAGE SECTION.
COPY "queue_job.cpy".
01 WS-FS                        PIC XX.
01 WS-IS-OPEN                   PIC X VALUE "N".
01 WS-DB-PATH                   PIC X(200).
01 WS-TABLE-PATH                PIC X(256).
01 WS-MAX-ID                    PIC 9(9).
01 WS-LAST-ID                   PIC 9(9).
01 WS-ID-EDIT                   PIC Z(8)9.
01 WS-NUMBER                    PIC 9(9).
01 WS-NOW                       PIC 9(12).
01 WS-RETRY-AFTER               PIC 9(9).
01 WS-COUNT                     PIC 9(9).
01 WS-QUEUES                    PIC X(256).
01 WS-QUEUE                     PIC X(64).
01 WS-PTR                       PIC 9(4) COMP.
01 WS-FILE-INFO                 PIC X(16).
LINKAGE SECTION.
COPY "model.cpy".
PROCEDURE DIVISION USING MODEL-CALL.
    MOVE "N" TO MC-FOUND
    MOVE SPACES TO MC-ERROR
    PERFORM RESOLVE-PATH
    CALL "QueueLock" USING "lock"
    IF RETURN-CODE NOT = 0
        STRING "Could not lock the queue: is " FUNCTION TRIM(WS-DB-PATH)
               " there, and writable?"
            DELIMITED BY SIZE INTO MC-ERROR
        END-STRING
        GOBACK
    END-IF
    EVALUATE MC-OP
        WHEN "push"
            PERFORM PUSH-JOB
        WHEN "reserve"
            PERFORM RESERVE-JOB
        WHEN "release"
            PERFORM RELEASE-JOB
        WHEN "delete"
            PERFORM DELETE-JOB
        WHEN "find"
            PERFORM FIND-BY-ID
        WHEN "after"
            PERFORM NEXT-AFTER
        WHEN "size"
            PERFORM COUNT-JOBS
        WHEN "clear"
            PERFORM CLEAR-JOBS
        WHEN "migrate"
            PERFORM MIGRATE-TABLE
        WHEN "fresh"
            PERFORM FRESH-TABLE
        WHEN OTHER
            STRING "Unknown model operation [" DELIMITED BY SIZE
                   MC-OP DELIMITED BY SPACE
                   "]." DELIMITED BY SIZE
                INTO MC-ERROR
            END-STRING
    END-EVALUATE
    PERFORM CLOSE-TABLE
    CALL "QueueLock" USING "unlock"
    MOVE 0 TO RETURN-CODE
    GOBACK.

RESOLVE-PATH.
    CALL "Env" USING "DB_PATH" "storage/database" WS-DB-PATH
    MOVE SPACES TO WS-TABLE-PATH
    STRING WS-DB-PATH DELIMITED BY SPACE
           "/jobs.dat" DELIMITED BY SIZE
        INTO WS-TABLE-PATH
    END-STRING.

OPEN-TABLE.
    IF WS-IS-OPEN = "Y"
        EXIT PARAGRAPH
    END-IF
    OPEN I-O JOBS-TABLE
    EVALUATE WS-FS
        WHEN "00"
            MOVE "Y" TO WS-IS-OPEN
        WHEN "35"
            MOVE "Table [jobs] does not exist. Run ./artisan migrate."
                TO MC-ERROR
        WHEN "39"
            MOVE "Table [jobs] has an older layout. Run ./artisan migrate:fresh."
                TO MC-ERROR
        WHEN OTHER
            STRING "Could not open the jobs table (file status "
                   WS-FS ")."
                DELIMITED BY SIZE INTO MC-ERROR
            END-STRING
    END-EVALUATE.

CLOSE-TABLE.
    IF WS-IS-OPEN = "Y"
        CLOSE JOBS-TABLE
        MOVE "N" TO WS-IS-OPEN
    END-IF.

FOUND-RECORD.
    MOVE "Y" TO MC-FOUND
    MOVE DB-QUEUE-JOB-RECORD TO MC-RECORD
    MOVE DB-QUEUE-JOB-ID TO WS-ID-EDIT
    MOVE FUNCTION TRIM(WS-ID-EDIT) TO MC-ID.

READ-NUMBER.
    *> MC-VALUE as a whole number, in WS-NUMBER (0 if it isn't one)
    CALL "HttpWholeNumber" USING MC-VALUE WS-NUMBER
    IF RETURN-CODE NOT = 0
        MOVE 0 TO WS-NUMBER
    END-IF.

FIND-MAX-ID.
    *> Auto-increment: one past the highest id so far
    MOVE 0 TO WS-MAX-ID DB-QUEUE-JOB-ID
    START JOBS-TABLE KEY IS NOT LESS THAN DB-QUEUE-JOB-ID
        INVALID KEY
            CONTINUE
        NOT INVALID KEY
            PERFORM UNTIL EXIT
                READ JOBS-TABLE NEXT RECORD
                    AT END EXIT PERFORM
                END-READ
                MOVE DB-QUEUE-JOB-ID TO WS-MAX-ID
            END-PERFORM
    END-START.

WRITE-NEW.
    *> DB-QUEUE-JOB-RECORD, under the next id
    PERFORM FIND-MAX-ID
    MOVE QUEUE-JOB-RECORD TO DB-QUEUE-JOB-RECORD
    COMPUTE DB-QUEUE-JOB-ID = WS-MAX-ID + 1
    WRITE DB-QUEUE-JOB-RECORD
        INVALID KEY
            STRING "Could not write to jobs (file status " WS-FS ")."
                DELIMITED BY SIZE INTO MC-ERROR
            END-STRING
        NOT INVALID KEY
            PERFORM FOUND-RECORD
    END-WRITE.

PUSH-JOB.
    PERFORM OPEN-TABLE
    IF MC-ERROR NOT = SPACES
        EXIT PARAGRAPH
    END-IF
    MOVE MC-RECORD TO QUEUE-JOB-RECORD
    CALL "Clock" USING "now" WS-NOW
    MOVE WS-NOW TO QUEUE-JOB-CREATED-AT
    MOVE 0 TO QUEUE-JOB-RESERVED-AT
    PERFORM WRITE-NEW.

RESERVE-JOB.
    PERFORM OPEN-TABLE
    IF MC-ERROR NOT = SPACES
        EXIT PARAGRAPH
    END-IF
    CALL "HttpWholeNumber" USING MC-FIELD WS-RETRY-AFTER
    IF RETURN-CODE NOT = 0
        MOVE 90 TO WS-RETRY-AFTER
    END-IF
    CALL "Clock" USING "now" WS-NOW
    MOVE MC-VALUE TO WS-QUEUES
    MOVE 1 TO WS-PTR
    *> Queue by queue, in the order given; in each, oldest first
    PERFORM UNTIL WS-PTR > LENGTH OF WS-QUEUES OR MC-WAS-FOUND
        MOVE SPACES TO WS-QUEUE
        UNSTRING WS-QUEUES DELIMITED BY ","
            INTO WS-QUEUE
            WITH POINTER WS-PTR
        END-UNSTRING
        IF WS-QUEUE = SPACES
            EXIT PERFORM CYCLE
        END-IF
        MOVE FUNCTION TRIM(WS-QUEUE) TO WS-QUEUE
        MOVE 0 TO DB-QUEUE-JOB-ID
        START JOBS-TABLE KEY IS NOT LESS THAN DB-QUEUE-JOB-ID
            INVALID KEY
                EXIT PERFORM CYCLE
        END-START
        PERFORM UNTIL EXIT
            READ JOBS-TABLE NEXT RECORD
                AT END EXIT PERFORM
            END-READ
            IF DB-QUEUE-JOB-QUEUE = WS-QUEUE
               AND ((DB-QUEUE-JOB-RESERVED-AT = 0
                     AND DB-QUEUE-JOB-AVAILABLE-AT <= WS-NOW)
                 OR (DB-QUEUE-JOB-RESERVED-AT > 0
                     AND DB-QUEUE-JOB-RESERVED-AT + WS-RETRY-AFTER
                         <= WS-NOW))
                IF DB-QUEUE-JOB-ATTEMPTS < 9999
                    ADD 1 TO DB-QUEUE-JOB-ATTEMPTS
                END-IF
                MOVE WS-NOW TO DB-QUEUE-JOB-RESERVED-AT
                REWRITE DB-QUEUE-JOB-RECORD
                    INVALID KEY
                        STRING "Could not update jobs (file status "
                               WS-FS ")."
                            DELIMITED BY SIZE INTO MC-ERROR
                        END-STRING
                    NOT INVALID KEY
                        PERFORM FOUND-RECORD
                END-REWRITE
                EXIT PERFORM
            END-IF
        END-PERFORM
        IF MC-ERROR NOT = SPACES
            EXIT PERFORM
        END-IF
    END-PERFORM.

READ-RESERVED.
    *> The job in MC-RECORD, if it is still the same job: its id and
    *> its uuid
    MOVE MC-RECORD TO QUEUE-JOB-RECORD
    PERFORM OPEN-TABLE
    IF MC-ERROR NOT = SPACES
        EXIT PARAGRAPH
    END-IF
    MOVE QUEUE-JOB-ID TO DB-QUEUE-JOB-ID
    READ JOBS-TABLE KEY IS DB-QUEUE-JOB-ID
        INVALID KEY
            MOVE "N" TO MC-FOUND
        NOT INVALID KEY
            IF DB-QUEUE-JOB-UUID = QUEUE-JOB-UUID
                MOVE "Y" TO MC-FOUND
            ELSE
                MOVE "N" TO MC-FOUND
            END-IF
    END-READ.

RELEASE-JOB.
    *> As Laravel's database queue: delete the job, and push it again
    *> with its attempts, available MC-VALUE seconds from now
    PERFORM READ-NUMBER
    PERFORM READ-RESERVED
    IF MC-ERROR NOT = SPACES OR NOT MC-WAS-FOUND
        EXIT PARAGRAPH
    END-IF
    MOVE DB-QUEUE-JOB-RECORD TO QUEUE-JOB-RECORD
    DELETE JOBS-TABLE RECORD
        INVALID KEY
            MOVE "N" TO MC-FOUND
            STRING "Could not delete from jobs (file status " WS-FS ")."
                DELIMITED BY SIZE INTO MC-ERROR
            END-STRING
            EXIT PARAGRAPH
    END-DELETE
    CALL "Clock" USING "now" WS-NOW
    MOVE 0 TO QUEUE-JOB-RESERVED-AT
    COMPUTE QUEUE-JOB-AVAILABLE-AT = WS-NOW + WS-NUMBER
    PERFORM WRITE-NEW.

DELETE-JOB.
    PERFORM READ-RESERVED
    IF MC-ERROR NOT = SPACES OR NOT MC-WAS-FOUND
        EXIT PARAGRAPH
    END-IF
    DELETE JOBS-TABLE RECORD
        INVALID KEY
            MOVE "N" TO MC-FOUND
            STRING "Could not delete from jobs (file status " WS-FS ")."
                DELIMITED BY SIZE INTO MC-ERROR
            END-STRING
    END-DELETE.

FIND-BY-ID.
    PERFORM READ-NUMBER
    IF WS-NUMBER = 0
        EXIT PARAGRAPH
    END-IF
    PERFORM OPEN-TABLE
    IF MC-ERROR NOT = SPACES
        EXIT PARAGRAPH
    END-IF
    MOVE WS-NUMBER TO DB-QUEUE-JOB-ID
    READ JOBS-TABLE KEY IS DB-QUEUE-JOB-ID
        INVALID KEY
            CONTINUE
        NOT INVALID KEY
            PERFORM FOUND-RECORD
    END-READ.

NEXT-AFTER.
    PERFORM READ-NUMBER
    PERFORM OPEN-TABLE
    IF MC-ERROR NOT = SPACES
        EXIT PARAGRAPH
    END-IF
    MOVE WS-NUMBER TO DB-QUEUE-JOB-ID
    START JOBS-TABLE KEY IS GREATER THAN DB-QUEUE-JOB-ID
        INVALID KEY
            EXIT PARAGRAPH
    END-START
    READ JOBS-TABLE NEXT RECORD
        AT END
            CONTINUE
        NOT AT END
            PERFORM FOUND-RECORD
    END-READ.

COUNT-JOBS.
    MOVE 0 TO WS-COUNT
    PERFORM OPEN-TABLE
    IF MC-ERROR NOT = SPACES
        EXIT PARAGRAPH
    END-IF
    MOVE 0 TO DB-QUEUE-JOB-ID
    START JOBS-TABLE KEY IS NOT LESS THAN DB-QUEUE-JOB-ID
        INVALID KEY
            CONTINUE
        NOT INVALID KEY
            PERFORM UNTIL EXIT
                READ JOBS-TABLE NEXT RECORD
                    AT END EXIT PERFORM
                END-READ
                IF MC-VALUE = SPACES OR DB-QUEUE-JOB-QUEUE = MC-VALUE
                    ADD 1 TO WS-COUNT
                END-IF
            END-PERFORM
    END-START
    MOVE WS-COUNT TO WS-ID-EDIT
    MOVE FUNCTION TRIM(WS-ID-EDIT) TO MC-ID.

CLEAR-JOBS.
    *> Each pass starts again after the last id seen, so a delete
    *> never trips over a half-finished read
    MOVE 0 TO WS-COUNT WS-LAST-ID
    PERFORM OPEN-TABLE
    IF MC-ERROR NOT = SPACES
        EXIT PARAGRAPH
    END-IF
    PERFORM UNTIL EXIT
        MOVE WS-LAST-ID TO DB-QUEUE-JOB-ID
        START JOBS-TABLE KEY IS GREATER THAN DB-QUEUE-JOB-ID
            INVALID KEY
                EXIT PERFORM
        END-START
        READ JOBS-TABLE NEXT RECORD
            AT END EXIT PERFORM
        END-READ
        MOVE DB-QUEUE-JOB-ID TO WS-LAST-ID
        IF MC-VALUE = SPACES OR DB-QUEUE-JOB-QUEUE = MC-VALUE
            DELETE JOBS-TABLE RECORD
                INVALID KEY
                    STRING "Could not delete from jobs (file status "
                           WS-FS ")."
                        DELIMITED BY SIZE INTO MC-ERROR
                    END-STRING
                    EXIT PERFORM
            END-DELETE
            ADD 1 TO WS-COUNT
        END-IF
    END-PERFORM
    MOVE WS-COUNT TO WS-ID-EDIT
    MOVE FUNCTION TRIM(WS-ID-EDIT) TO MC-ID.

MIGRATE-TABLE.
    MOVE WS-TABLE-PATH TO MC-VALUE
    CALL "CBL_CHECK_FILE_EXIST" USING WS-TABLE-PATH WS-FILE-INFO
    IF RETURN-CODE = 0
        MOVE "Y" TO MC-FOUND
    ELSE
        PERFORM CREATE-EMPTY-TABLE
    END-IF.

FRESH-TABLE.
    MOVE WS-TABLE-PATH TO MC-VALUE
    PERFORM CLOSE-TABLE
    PERFORM CREATE-EMPTY-TABLE.

CREATE-EMPTY-TABLE.
    OPEN OUTPUT JOBS-TABLE
    IF WS-FS NOT = "00"
        STRING "Could not create the jobs table (file status "
               WS-FS ")."
            DELIMITED BY SIZE INTO MC-ERROR
        END-STRING
        EXIT PARAGRAPH
    END-IF
    CLOSE JOBS-TABLE.
END PROGRAM QueueJob.


*> ===============================================================
*> QueueFailedJob: the failed_jobs table.
*>   primary key    id
*>   alternate key  uuid, the job's own
*> Called with a MODEL-CALL, the row a QUEUE-FAILED-JOB-RECORD
*> (queue_failed_job.cpy):
*>   log      MC-RECORD, failed now. A job with that uuid already
*>            there is replaced: it failed again.
*>   find     the failed job whose uuid is MC-VALUE
*>   delete   ...and delete it
*>   after    the first one with an id above MC-VALUE: a cursor
*>   count    how many there are, in MC-ID
*>   flush    delete them all; how many, in MC-ID
*>   migrate, fresh
*> ===============================================================
IDENTIFICATION DIVISION.
PROGRAM-ID. QueueFailedJob.
ENVIRONMENT DIVISION.
INPUT-OUTPUT SECTION.
FILE-CONTROL.
    SELECT FAILED-TABLE ASSIGN TO DYNAMIC WS-TABLE-PATH
        ORGANIZATION INDEXED
        ACCESS MODE DYNAMIC
        RECORD KEY DB-QUEUE-FAILED-JOB-ID
        ALTERNATE RECORD KEY DB-QUEUE-FAILED-JOB-UUID
        FILE STATUS WS-FS.
DATA DIVISION.
FILE SECTION.
FD FAILED-TABLE.
COPY "queue_failed_job.cpy"
    REPLACING LEADING ==QUEUE-FAILED-JOB-== BY ==DB-QUEUE-FAILED-JOB-==.
WORKING-STORAGE SECTION.
COPY "queue_failed_job.cpy".
01 WS-FS                        PIC XX.
01 WS-IS-OPEN                   PIC X VALUE "N".
01 WS-DB-PATH                   PIC X(200).
01 WS-TABLE-PATH                PIC X(256).
01 WS-MAX-ID                    PIC 9(9).
01 WS-LAST-ID                   PIC 9(9).
01 WS-ID-EDIT                   PIC Z(8)9.
01 WS-NUMBER                    PIC 9(9).
01 WS-NOW                       PIC 9(12).
01 WS-COUNT                     PIC 9(9).
01 WS-FILE-INFO                 PIC X(16).
LINKAGE SECTION.
COPY "model.cpy".
PROCEDURE DIVISION USING MODEL-CALL.
    MOVE "N" TO MC-FOUND
    MOVE SPACES TO MC-ERROR
    PERFORM RESOLVE-PATH
    CALL "QueueLock" USING "lock"
    IF RETURN-CODE NOT = 0
        STRING "Could not lock the queue: is " FUNCTION TRIM(WS-DB-PATH)
               " there, and writable?"
            DELIMITED BY SIZE INTO MC-ERROR
        END-STRING
        GOBACK
    END-IF
    EVALUATE MC-OP
        WHEN "log"
            PERFORM LOG-FAILED
        WHEN "find"
            PERFORM FIND-BY-UUID
        WHEN "delete"
            PERFORM DELETE-BY-UUID
        WHEN "after"
            PERFORM NEXT-AFTER
        WHEN "count"
            PERFORM COUNT-FAILED
        WHEN "flush"
            PERFORM FLUSH-FAILED
        WHEN "migrate"
            PERFORM MIGRATE-TABLE
        WHEN "fresh"
            PERFORM FRESH-TABLE
        WHEN OTHER
            STRING "Unknown model operation [" DELIMITED BY SIZE
                   MC-OP DELIMITED BY SPACE
                   "]." DELIMITED BY SIZE
                INTO MC-ERROR
            END-STRING
    END-EVALUATE
    PERFORM CLOSE-TABLE
    CALL "QueueLock" USING "unlock"
    MOVE 0 TO RETURN-CODE
    GOBACK.

RESOLVE-PATH.
    CALL "Env" USING "DB_PATH" "storage/database" WS-DB-PATH
    MOVE SPACES TO WS-TABLE-PATH
    STRING WS-DB-PATH DELIMITED BY SPACE
           "/failed_jobs.dat" DELIMITED BY SIZE
        INTO WS-TABLE-PATH
    END-STRING.

OPEN-TABLE.
    IF WS-IS-OPEN = "Y"
        EXIT PARAGRAPH
    END-IF
    OPEN I-O FAILED-TABLE
    EVALUATE WS-FS
        WHEN "00"
            MOVE "Y" TO WS-IS-OPEN
        WHEN "35"
            MOVE "Table [failed_jobs] does not exist. Run ./artisan migrate."
                TO MC-ERROR
        WHEN "39"
            MOVE "Table [failed_jobs] has an older layout. Run ./artisan migrate:fresh."
                TO MC-ERROR
        WHEN OTHER
            STRING "Could not open the failed_jobs table (file status "
                   WS-FS ")."
                DELIMITED BY SIZE INTO MC-ERROR
            END-STRING
    END-EVALUATE.

CLOSE-TABLE.
    IF WS-IS-OPEN = "Y"
        CLOSE FAILED-TABLE
        MOVE "N" TO WS-IS-OPEN
    END-IF.

FOUND-RECORD.
    MOVE "Y" TO MC-FOUND
    MOVE DB-QUEUE-FAILED-JOB-RECORD TO MC-RECORD
    MOVE DB-QUEUE-FAILED-JOB-ID TO WS-ID-EDIT
    MOVE FUNCTION TRIM(WS-ID-EDIT) TO MC-ID.

LOG-FAILED.
    PERFORM OPEN-TABLE
    IF MC-ERROR NOT = SPACES
        EXIT PARAGRAPH
    END-IF
    MOVE MC-RECORD TO QUEUE-FAILED-JOB-RECORD
    CALL "Clock" USING "now" WS-NOW
    MOVE WS-NOW TO QUEUE-FAILED-JOB-FAILED-AT
    MOVE QUEUE-FAILED-JOB-UUID TO DB-QUEUE-FAILED-JOB-UUID
    READ FAILED-TABLE KEY IS DB-QUEUE-FAILED-JOB-UUID
        INVALID KEY
            CONTINUE
        NOT INVALID KEY
            *> It failed before: the new failure replaces the old one
            MOVE DB-QUEUE-FAILED-JOB-ID TO QUEUE-FAILED-JOB-ID
            MOVE QUEUE-FAILED-JOB-RECORD TO DB-QUEUE-FAILED-JOB-RECORD
            REWRITE DB-QUEUE-FAILED-JOB-RECORD
                INVALID KEY
                    STRING "Could not update failed_jobs (file status "
                           WS-FS ")."
                        DELIMITED BY SIZE INTO MC-ERROR
                    END-STRING
                NOT INVALID KEY
                    PERFORM FOUND-RECORD
            END-REWRITE
            EXIT PARAGRAPH
    END-READ
    MOVE 0 TO WS-MAX-ID DB-QUEUE-FAILED-JOB-ID
    START FAILED-TABLE KEY IS NOT LESS THAN DB-QUEUE-FAILED-JOB-ID
        INVALID KEY
            CONTINUE
        NOT INVALID KEY
            PERFORM UNTIL EXIT
                READ FAILED-TABLE NEXT RECORD
                    AT END EXIT PERFORM
                END-READ
                MOVE DB-QUEUE-FAILED-JOB-ID TO WS-MAX-ID
            END-PERFORM
    END-START
    MOVE QUEUE-FAILED-JOB-RECORD TO DB-QUEUE-FAILED-JOB-RECORD
    COMPUTE DB-QUEUE-FAILED-JOB-ID = WS-MAX-ID + 1
    WRITE DB-QUEUE-FAILED-JOB-RECORD
        INVALID KEY
            STRING "Could not write to failed_jobs (file status "
                   WS-FS ")."
                DELIMITED BY SIZE INTO MC-ERROR
            END-STRING
        NOT INVALID KEY
            PERFORM FOUND-RECORD
    END-WRITE.

FIND-BY-UUID.
    IF MC-VALUE = SPACES
        EXIT PARAGRAPH
    END-IF
    PERFORM OPEN-TABLE
    IF MC-ERROR NOT = SPACES
        EXIT PARAGRAPH
    END-IF
    MOVE MC-VALUE TO DB-QUEUE-FAILED-JOB-UUID
    IF MC-VALUE(37:) NOT = SPACES
        EXIT PARAGRAPH
    END-IF
    READ FAILED-TABLE KEY IS DB-QUEUE-FAILED-JOB-UUID
        INVALID KEY
            CONTINUE
        NOT INVALID KEY
            PERFORM FOUND-RECORD
    END-READ.

DELETE-BY-UUID.
    PERFORM FIND-BY-UUID
    IF MC-ERROR NOT = SPACES OR NOT MC-WAS-FOUND
        EXIT PARAGRAPH
    END-IF
    DELETE FAILED-TABLE RECORD
        INVALID KEY
            MOVE "N" TO MC-FOUND
            STRING "Could not delete from failed_jobs (file status "
                   WS-FS ")."
                DELIMITED BY SIZE INTO MC-ERROR
            END-STRING
    END-DELETE.

NEXT-AFTER.
    CALL "HttpWholeNumber" USING MC-VALUE WS-NUMBER
    IF RETURN-CODE NOT = 0
        MOVE 0 TO WS-NUMBER
    END-IF
    PERFORM OPEN-TABLE
    IF MC-ERROR NOT = SPACES
        EXIT PARAGRAPH
    END-IF
    MOVE WS-NUMBER TO DB-QUEUE-FAILED-JOB-ID
    START FAILED-TABLE KEY IS GREATER THAN DB-QUEUE-FAILED-JOB-ID
        INVALID KEY
            EXIT PARAGRAPH
    END-START
    READ FAILED-TABLE NEXT RECORD
        AT END
            CONTINUE
        NOT AT END
            PERFORM FOUND-RECORD
    END-READ.

COUNT-FAILED.
    MOVE 0 TO WS-COUNT
    PERFORM OPEN-TABLE
    IF MC-ERROR NOT = SPACES
        EXIT PARAGRAPH
    END-IF
    MOVE 0 TO DB-QUEUE-FAILED-JOB-ID
    START FAILED-TABLE KEY IS NOT LESS THAN DB-QUEUE-FAILED-JOB-ID
        INVALID KEY
            CONTINUE
        NOT INVALID KEY
            PERFORM UNTIL EXIT
                READ FAILED-TABLE NEXT RECORD
                    AT END EXIT PERFORM
                END-READ
                ADD 1 TO WS-COUNT
            END-PERFORM
    END-START
    MOVE WS-COUNT TO WS-ID-EDIT
    MOVE FUNCTION TRIM(WS-ID-EDIT) TO MC-ID.

FLUSH-FAILED.
    MOVE 0 TO WS-COUNT WS-LAST-ID
    PERFORM OPEN-TABLE
    IF MC-ERROR NOT = SPACES
        EXIT PARAGRAPH
    END-IF
    PERFORM UNTIL EXIT
        MOVE WS-LAST-ID TO DB-QUEUE-FAILED-JOB-ID
        START FAILED-TABLE KEY IS GREATER THAN DB-QUEUE-FAILED-JOB-ID
            INVALID KEY
                EXIT PERFORM
        END-START
        READ FAILED-TABLE NEXT RECORD
            AT END EXIT PERFORM
        END-READ
        MOVE DB-QUEUE-FAILED-JOB-ID TO WS-LAST-ID
        DELETE FAILED-TABLE RECORD
            INVALID KEY
                STRING "Could not delete from failed_jobs (file status "
                       WS-FS ")."
                    DELIMITED BY SIZE INTO MC-ERROR
                END-STRING
                EXIT PERFORM
        END-DELETE
        ADD 1 TO WS-COUNT
    END-PERFORM
    MOVE WS-COUNT TO WS-ID-EDIT
    MOVE FUNCTION TRIM(WS-ID-EDIT) TO MC-ID.

MIGRATE-TABLE.
    MOVE WS-TABLE-PATH TO MC-VALUE
    CALL "CBL_CHECK_FILE_EXIST" USING WS-TABLE-PATH WS-FILE-INFO
    IF RETURN-CODE = 0
        MOVE "Y" TO MC-FOUND
    ELSE
        PERFORM CREATE-EMPTY-TABLE
    END-IF.

FRESH-TABLE.
    MOVE WS-TABLE-PATH TO MC-VALUE
    PERFORM CLOSE-TABLE
    PERFORM CREATE-EMPTY-TABLE.

CREATE-EMPTY-TABLE.
    OPEN OUTPUT FAILED-TABLE
    IF WS-FS NOT = "00"
        STRING "Could not create the failed_jobs table (file status "
               WS-FS ")."
            DELIMITED BY SIZE INTO MC-ERROR
        END-STRING
        EXIT PARAGRAPH
    END-IF
    CLOSE FAILED-TABLE.
END PROGRAM QueueFailedJob.


*> ===============================================================
*> QueueRestartSignal: when queue:restart last ran, as Laravel keeps
*> it in the cache under illuminate:queue:restart.
*>   CALL "QueueRestartSignal" USING "get" | "put" WS-TIME
*> "get" gives the Unix time (0: never); "put" stores now. In the
*> file store it is CACHE_PATH/illuminate_queue_restart, written
*> whole and renamed into place, so a worker never reads half of it;
*> with CACHE_STORE=array it lasts as long as the process.
*> ===============================================================
IDENTIFICATION DIVISION.
PROGRAM-ID. QueueRestartSignal.
ENVIRONMENT DIVISION.
INPUT-OUTPUT SECTION.
FILE-CONTROL.
    SELECT SIGNAL-FILE ASSIGN TO DYNAMIC WS-FILE-PATH
        ORGANIZATION SEQUENTIAL
        FILE STATUS WS-FS.
DATA DIVISION.
FILE SECTION.
FD SIGNAL-FILE.
01 SIGNAL-RECORD                PIC 9(12).
WORKING-STORAGE SECTION.
01 WS-FS                        PIC XX.
01 WS-STORE                     PIC X(16).
01 WS-DIR                       PIC X(256).
01 WS-TARGET                    PIC X(512).
01 WS-FILE-PATH                 PIC X(512).
01 WS-RANDOM                    PIC X(40).
01 WS-NOW                       PIC 9(12).
01 WS-ARRAY-TIME                PIC 9(12) VALUE 0.
LINKAGE SECTION.
01 L-OP                         PIC X ANY LENGTH.
01 L-TIME                       PIC 9(12).
PROCEDURE DIVISION USING L-OP L-TIME.
    MOVE 0 TO RETURN-CODE
    CALL "Env" USING "CACHE_STORE" "file" WS-STORE
    IF WS-STORE = "array"
        IF L-OP = "put"
            CALL "Clock" USING "now" WS-ARRAY-TIME
        END-IF
        MOVE WS-ARRAY-TIME TO L-TIME
        GOBACK
    END-IF
    CALL "Env" USING "CACHE_PATH" "storage/framework/cache" WS-DIR
    MOVE SPACES TO WS-TARGET
    STRING FUNCTION TRIM(WS-DIR) "/illuminate_queue_restart"
        DELIMITED BY SIZE INTO WS-TARGET
    END-STRING
    IF L-OP = "put"
        PERFORM PUT-SIGNAL
    END-IF
    MOVE 0 TO L-TIME
    MOVE WS-TARGET TO WS-FILE-PATH
    OPEN INPUT SIGNAL-FILE
    IF WS-FS = "00"
        READ SIGNAL-FILE
            NOT AT END
                IF SIGNAL-RECORD IS NUMERIC
                    MOVE SIGNAL-RECORD TO L-TIME
                END-IF
        END-READ
        CLOSE SIGNAL-FILE
    END-IF
    GOBACK.

PUT-SIGNAL.
    CALL "Clock" USING "now" WS-NOW
    CALL "RandomHex" USING WS-RANDOM
    MOVE SPACES TO WS-FILE-PATH
    STRING FUNCTION TRIM(WS-TARGET) "." WS-RANDOM(1:12)
        DELIMITED BY SIZE INTO WS-FILE-PATH
    END-STRING
    OPEN OUTPUT SIGNAL-FILE
    IF WS-FS NOT = "00"
        MOVE 1 TO RETURN-CODE
        EXIT PARAGRAPH
    END-IF
    MOVE WS-NOW TO SIGNAL-RECORD
    WRITE SIGNAL-RECORD
    CLOSE SIGNAL-FILE
    CALL "CBL_RENAME_FILE" USING WS-FILE-PATH WS-TARGET
    IF RETURN-CODE NOT = 0
        CALL "CBL_DELETE_FILE" USING WS-FILE-PATH
        MOVE 1 TO RETURN-CODE
    END-IF.
END PROGRAM QueueRestartSignal.
