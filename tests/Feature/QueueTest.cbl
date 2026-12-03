*> ===============================================================
*> QueueTest: queues. Most tests dispatch onto the database
*> connection and run the real worker (QueueWork) in this process;
*> then the sync and null connections, Queue::fake() and RunJob. The
*> jobs are in tests/Fixtures/Jobs.
*> ===============================================================
IDENTIFICATION DIVISION.
PROGRAM-ID. QueueTest.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "queue.cpy".
COPY "model.cpy".
COPY "queue_failed_job.cpy".
01 WS-CODE                      PIC 9(9).
01 WS-COUNT                     PIC 9(9).
01 WS-ERROR                     PIC X(320).
01 WS-UUID                      PIC X(36).
01 WS-OTHER-UUID                PIC X(36).
01 WS-BIG                       PIC X(600).
PROCEDURE DIVISION.
    *> config(['queue.default' => 'database']): the tests run with
    *> sync (TestRunner); these dispatch onto the jobs table
    SET ENVIRONMENT "QUEUE_CONNECTION" TO "database"

    CALL "It" USING "puts a dispatched job on the jobs table, for a worker"
    CALL "RefreshDatabase"
    INITIALIZE PENDING-JOB
    CALL "Dispatch" USING PENDING-JOB "TestRecordingJob" "episode 1"
    MOVE RETURN-CODE TO WS-CODE
    CALL "AssertEquals" USING "0" WS-CODE
    CALL "AssertEquals" USING " " PJ-ERROR
    IF PJ-UUID = SPACES
        CALL "RecordFailure" USING "PJ-UUID should name the job."
    END-IF
    CALL "QueueSize" USING "default" WS-COUNT
    CALL "AssertEquals" USING "1" WS-COUNT
    CALL "AssertNothingLogged"

    CALL "It" USING "runs the queued jobs with queue:work, oldest first"
    CALL "RefreshDatabase"
    INITIALIZE PENDING-JOB
    CALL "Dispatch" USING PENDING-JOB "TestRecordingJob" "episode 1"
    INITIALIZE PENDING-JOB
    CALL "Dispatch" USING PENDING-JOB "TestRecordingJob" "episode 2"
    CALL "QueueWork" USING "--once"
    CALL "AssertLogged" USING "info"
        "TestRecordingJob handled [episode 1], attempt 1, on default"
    CALL "AssertNotLogged" USING "info" "episode 2"
    CALL "QueueSize" USING "default" WS-COUNT
    CALL "AssertEquals" USING "1" WS-COUNT
    CALL "QueueWork" USING "--stop-when-empty"
    MOVE RETURN-CODE TO WS-CODE
    CALL "AssertEquals" USING "0" WS-CODE
    CALL "AssertLogged" USING "info"
        "TestRecordingJob handled [episode 2], attempt 1, on default"
    CALL "QueueSize" USING " " WS-COUNT
    CALL "AssertEquals" USING "0" WS-COUNT

    CALL "It" USING "runs a job that dispatches another, and then that one"
    CALL "RefreshDatabase"
    INITIALIZE PENDING-JOB
    CALL "Dispatch" USING PENDING-JOB "TestDispatchingJob" "order 5"
    CALL "QueueWork" USING "--once"
    CALL "AssertLogged" USING "info"
        "TestDispatchingJob handled [order 5], attempt 1, on default"
    CALL "QueueSize" USING "default" WS-COUNT
    CALL "AssertEquals" USING "1" WS-COUNT
    CALL "QueueWork" USING "--stop-when-empty"
    CALL "AssertLogged" USING "info"
        "TestRecordingJob handled [from order 5], attempt 1, on default"
    CALL "QueueSize" USING " " WS-COUNT
    CALL "AssertEquals" USING "0" WS-COUNT

    CALL "It" USING "takes jobs from the queues in the order --queue names them"
    CALL "RefreshDatabase"
    INITIALIZE PENDING-JOB
    CALL "JobOnQueue" USING PENDING-JOB "low"
    CALL "Dispatch" USING PENDING-JOB "TestRecordingJob" "first in"
    INITIALIZE PENDING-JOB
    CALL "JobOnQueue" USING PENDING-JOB "high"
    CALL "Dispatch" USING PENDING-JOB "TestRecordingJob" "urgent"
    CALL "QueueWork" USING "--queue=high,low --once"
    CALL "AssertLogged" USING "info" "handled [urgent], attempt 1, on high"
    CALL "QueueSize" USING "high" WS-COUNT
    CALL "AssertEquals" USING "0" WS-COUNT
    CALL "QueueSize" USING "low" WS-COUNT
    CALL "AssertEquals" USING "1" WS-COUNT
    *> A worker on the default queue never sees either
    CALL "QueueWork" USING "--stop-when-empty"
    CALL "QueueSize" USING "low" WS-COUNT
    CALL "AssertEquals" USING "1" WS-COUNT

    CALL "It" USING "leaves a delayed job alone until its time"
    CALL "RefreshDatabase"
    INITIALIZE PENDING-JOB
    CALL "JobDelay" USING PENDING-JOB "60"
    CALL "Dispatch" USING PENDING-JOB "TestRecordingJob" "later"
    CALL "QueueWork" USING "--stop-when-empty"
    CALL "AssertNothingLogged"
    CALL "Travel" USING "60"
    CALL "QueueWork" USING "--stop-when-empty"
    CALL "AssertLogged" USING "info" "handled [later], attempt 1"
    CALL "QueueSize" USING "default" WS-COUNT
    CALL "AssertEquals" USING "0" WS-COUNT

    CALL "It" USING "tries a job that throws again, up to the worker's --tries"
    CALL "RefreshDatabase"
    INITIALIZE PENDING-JOB
    CALL "Dispatch" USING PENDING-JOB "TestFlakyJob" "2"
    CALL "QueueWork" USING "--stop-when-empty --tries=3"
    *> Each failed attempt is reported, with the job, as Laravel's
    *> exception handler would
    CALL "AssertLogged" USING "error" "Attempt 1 failed. {""job"":""TestFlakyJob"""
    CALL "AssertLogged" USING "error" "Attempt 2 failed."
    CALL "AssertLogged" USING "info" "TestFlakyJob worked on attempt 3"
    CALL "QueueFailedCount" USING WS-COUNT
    CALL "AssertEquals" USING "0" WS-COUNT
    CALL "QueueSize" USING "default" WS-COUNT
    CALL "AssertEquals" USING "0" WS-COUNT

    CALL "It" USING "fails a job that throws once it has used its tries"
    CALL "RefreshDatabase"
    INITIALIZE PENDING-JOB
    CALL "Dispatch" USING PENDING-JOB "TestFlakyJob" "5"
    MOVE PJ-UUID TO WS-UUID
    *> --tries=1, the default: one attempt
    CALL "QueueWork" USING "--stop-when-empty"
    CALL "AssertLogged" USING "warning" "TestFlakyJob failed: Attempt 1 failed."
    CALL "AssertNotLogged" USING "error" "Attempt 2"
    CALL "QueueSize" USING "default" WS-COUNT
    CALL "AssertEquals" USING "0" WS-COUNT
    INITIALIZE MODEL-CALL
    MOVE "find" TO MC-OP
    MOVE WS-UUID TO MC-VALUE
    CALL "QueueFailedJob" USING MODEL-CALL
    CALL "AssertEquals" USING "Y" MC-FOUND
    MOVE MC-RECORD TO QUEUE-FAILED-JOB-RECORD
    CALL "AssertEquals" USING "TestFlakyJob" QUEUE-FAILED-JOB-NAME
    CALL "AssertEquals" USING "database" QUEUE-FAILED-JOB-CONNECTION
    CALL "AssertEquals" USING "default" QUEUE-FAILED-JOB-QUEUE
    CALL "AssertEquals" USING "5" QUEUE-FAILED-JOB-DATA
    CALL "AssertEquals" USING "Attempt 1 failed." QUEUE-FAILED-JOB-EXCEPTION
    IF QUEUE-FAILED-JOB-FAILED-AT = 0
        CALL "RecordFailure" USING "failed_at should be set."
    END-IF

    CALL "It" USING "lets a job's own $tries and $backoff count over the worker's"
    CALL "RefreshDatabase"
    INITIALIZE PENDING-JOB
    CALL "Dispatch" USING PENDING-JOB "TestThrowingJob" " "
    CALL "QueueWork" USING "--stop-when-empty --tries=1 --backoff=0"
    *> Released for its 5 seconds of backoff, not failed
    CALL "QueueFailedCount" USING WS-COUNT
    CALL "AssertEquals" USING "0" WS-COUNT
    CALL "QueueSize" USING "default" WS-COUNT
    CALL "AssertEquals" USING "1" WS-COUNT
    CALL "Travel" USING "4"
    CALL "QueueWork" USING "--stop-when-empty"
    CALL "AssertNotLogged" USING "warning" "TestThrowingJob failed"
    CALL "Travel" USING "1"
    CALL "QueueWork" USING "--stop-when-empty"
    CALL "Travel" USING "5"
    CALL "QueueWork" USING "--stop-when-empty"
    CALL "AssertLogged" USING "warning" "TestThrowingJob failed: Something broke."
    CALL "QueueFailedCount" USING WS-COUNT
    CALL "AssertEquals" USING "1" WS-COUNT
    CALL "QueueSize" USING "default" WS-COUNT
    CALL "AssertEquals" USING "0" WS-COUNT

    CALL "It" USING "puts a released job back on the queue for later"
    CALL "RefreshDatabase"
    INITIALIZE PENDING-JOB
    CALL "Dispatch" USING PENDING-JOB "TestReleasingJob" " "
    CALL "QueueWork" USING "--stop-when-empty --tries=2"
    CALL "QueueSize" USING "default" WS-COUNT
    CALL "AssertEquals" USING "1" WS-COUNT
    CALL "AssertNothingLogged"
    CALL "Travel" USING "29"
    CALL "QueueWork" USING "--stop-when-empty --tries=2"
    CALL "AssertNothingLogged"
    CALL "Travel" USING "1"
    CALL "QueueWork" USING "--stop-when-empty --tries=2"
    CALL "AssertLogged" USING "info" "TestReleasingJob worked on attempt 2"
    CALL "QueueSize" USING "default" WS-COUNT
    CALL "AssertEquals" USING "0" WS-COUNT

    CALL "It" USING "fails a released job that comes back with no tries left"
    CALL "RefreshDatabase"
    INITIALIZE PENDING-JOB
    CALL "Dispatch" USING PENDING-JOB "TestReleasingJob" " "
    MOVE PJ-UUID TO WS-UUID
    CALL "QueueWork" USING "--stop-when-empty"
    CALL "Travel" USING "30"
    CALL "QueueWork" USING "--stop-when-empty"
    CALL "AssertNotLogged" USING "info" "TestReleasingJob worked"
    CALL "AssertLogged" USING "error"
        "TestReleasingJob has been attempted too many times."
    INITIALIZE MODEL-CALL
    MOVE "find" TO MC-OP
    MOVE WS-UUID TO MC-VALUE
    CALL "QueueFailedJob" USING MODEL-CALL
    MOVE MC-RECORD TO QUEUE-FAILED-JOB-RECORD
    CALL "AssertEquals" USING
        "TestReleasingJob has been attempted too many times."
        QUEUE-FAILED-JOB-EXCEPTION

    CALL "It" USING "fails a job for good when it calls JobFail, and runs its failed()"
    CALL "RefreshDatabase"
    INITIALIZE PENDING-JOB
    CALL "Dispatch" USING PENDING-JOB "TestFailingJob" "Payment declined."
    CALL "QueueWork" USING "--stop-when-empty --tries=3"
    CALL "AssertLogged" USING "warning" "TestFailingJob failed: Payment declined."
    *> Not an exception: nothing reported
    CALL "AssertNotLogged" USING "error" "Payment declined."
    CALL "QueueFailedCount" USING WS-COUNT
    CALL "AssertEquals" USING "1" WS-COUNT
    CALL "QueueSize" USING "default" WS-COUNT
    CALL "AssertEquals" USING "0" WS-COUNT

    CALL "It" USING "takes a job back from a worker that died, after retry_after"
    CALL "RefreshDatabase"
    INITIALIZE PENDING-JOB
    CALL "Dispatch" USING PENDING-JOB "TestRecordingJob" "orphan"
    *> A worker takes it, then dies before it is done
    INITIALIZE MODEL-CALL
    MOVE "reserve" TO MC-OP
    MOVE "default" TO MC-VALUE
    MOVE "90" TO MC-FIELD
    CALL "QueueJob" USING MODEL-CALL
    CALL "AssertEquals" USING "Y" MC-FOUND
    CALL "QueueWork" USING "--stop-when-empty --tries=3"
    CALL "AssertNothingLogged"
    CALL "Travel" USING "91"
    CALL "QueueWork" USING "--stop-when-empty --tries=3"
    CALL "AssertLogged" USING "info" "handled [orphan], attempt 2"
    CALL "QueueSize" USING "default" WS-COUNT
    CALL "AssertEquals" USING "0" WS-COUNT

    CALL "It" USING "fails a job taken back with no tries left, as attempted too many times"
    CALL "RefreshDatabase"
    INITIALIZE PENDING-JOB
    CALL "Dispatch" USING PENDING-JOB "TestRecordingJob" "orphan"
    INITIALIZE MODEL-CALL
    MOVE "reserve" TO MC-OP
    MOVE "default" TO MC-VALUE
    MOVE "90" TO MC-FIELD
    CALL "QueueJob" USING MODEL-CALL
    CALL "Travel" USING "91"
    CALL "QueueWork" USING "--stop-when-empty"
    CALL "AssertNotLogged" USING "info" "handled [orphan]"
    CALL "AssertLogged" USING "error"
        "TestRecordingJob has been attempted too many times."
    CALL "QueueFailedCount" USING WS-COUNT
    CALL "AssertEquals" USING "1" WS-COUNT

    CALL "It" USING "stops after --max-jobs"
    CALL "RefreshDatabase"
    INITIALIZE PENDING-JOB
    CALL "Dispatch" USING PENDING-JOB "TestRecordingJob" "1"
    INITIALIZE PENDING-JOB
    CALL "Dispatch" USING PENDING-JOB "TestRecordingJob" "2"
    INITIALIZE PENDING-JOB
    CALL "Dispatch" USING PENDING-JOB "TestRecordingJob" "3"
    CALL "QueueWork" USING "--max-jobs=2"
    CALL "QueueSize" USING "default" WS-COUNT
    CALL "AssertEquals" USING "1" WS-COUNT

    CALL "It" USING "stops a worker once queue:restart has run"
    CALL "RefreshDatabase"
    *> The signal is a time, in seconds: make it one no earlier test
    *> could have sent
    CALL "Travel" USING "86400"
    INITIALIZE PENDING-JOB
    CALL "Dispatch" USING PENDING-JOB "TestRestartingJob" " "
    INITIALIZE PENDING-JOB
    CALL "Dispatch" USING PENDING-JOB "TestRecordingJob" "after the restart"
    *> Stops after the restarting job, never reaching the other...
    CALL "QueueWork" USING "--stop-when-empty"
    CALL "AssertNothingLogged"
    CALL "QueueSize" USING "default" WS-COUNT
    CALL "AssertEquals" USING "1" WS-COUNT
    *> ...which a new worker runs
    CALL "QueueWork" USING "--stop-when-empty"
    CALL "AssertLogged" USING "info" "handled [after the restart]"

    CALL "It" USING "rests in maintenance mode, unless --force"
    CALL "RefreshDatabase"
    INITIALIZE PENDING-JOB
    CALL "Dispatch" USING PENDING-JOB "TestRecordingJob" "in maintenance"
    CALL "MaintenanceMode" USING "down"
    CALL "QueueWork" USING "--stop-when-empty --sleep=0"
    CALL "QueueSize" USING "default" WS-COUNT
    CALL "AssertEquals" USING "1" WS-COUNT
    CALL "QueueWork" USING "--stop-when-empty --force"
    CALL "MaintenanceMode" USING "up"
    CALL "AssertLogged" USING "info" "handled [in maintenance]"
    CALL "QueueSize" USING "default" WS-COUNT
    CALL "AssertEquals" USING "0" WS-COUNT

    CALL "It" USING "puts a failed job back on its queue with queue:retry"
    CALL "RefreshDatabase"
    *> A job whose worker died, failed when it was taken back
    INITIALIZE PENDING-JOB
    CALL "Dispatch" USING PENDING-JOB "TestRecordingJob" "retried"
    MOVE PJ-UUID TO WS-UUID
    INITIALIZE MODEL-CALL
    MOVE "reserve" TO MC-OP
    MOVE "default" TO MC-VALUE
    MOVE "90" TO MC-FIELD
    CALL "QueueJob" USING MODEL-CALL
    CALL "Travel" USING "91"
    CALL "QueueWork" USING "--stop-when-empty"
    CALL "QueueFailedCount" USING WS-COUNT
    CALL "AssertEquals" USING "1" WS-COUNT
    CALL "QueueRetry" USING WS-UUID WS-ERROR
    MOVE RETURN-CODE TO WS-CODE
    CALL "AssertEquals" USING "0" WS-CODE
    CALL "AssertEquals" USING " " WS-ERROR
    CALL "QueueFailedCount" USING WS-COUNT
    CALL "AssertEquals" USING "0" WS-COUNT
    *> Back as it was dispatched: its first attempt again
    CALL "QueueWork" USING "--stop-when-empty"
    CALL "AssertLogged" USING "info" "handled [retried], attempt 1"
    CALL "QueueRetry" USING WS-UUID WS-ERROR
    MOVE RETURN-CODE TO WS-CODE
    CALL "AssertEquals" USING "1" WS-CODE

    CALL "It" USING "forgets one failed job, and flushes them all"
    CALL "RefreshDatabase"
    INITIALIZE PENDING-JOB
    CALL "Dispatch" USING PENDING-JOB "TestFailingJob" "one"
    MOVE PJ-UUID TO WS-UUID
    INITIALIZE PENDING-JOB
    CALL "Dispatch" USING PENDING-JOB "TestFailingJob" "two"
    MOVE PJ-UUID TO WS-OTHER-UUID
    INITIALIZE PENDING-JOB
    CALL "Dispatch" USING PENDING-JOB "TestFailingJob" "three"
    CALL "QueueWork" USING "--stop-when-empty"
    CALL "QueueForget" USING WS-UUID WS-ERROR
    MOVE RETURN-CODE TO WS-CODE
    CALL "AssertEquals" USING "0" WS-CODE
    CALL "QueueForget" USING WS-UUID WS-ERROR
    MOVE RETURN-CODE TO WS-CODE
    CALL "AssertEquals" USING "1" WS-CODE
    CALL "QueueFailedCount" USING WS-COUNT
    CALL "AssertEquals" USING "2" WS-COUNT
    INITIALIZE MODEL-CALL
    MOVE "find" TO MC-OP
    MOVE WS-OTHER-UUID TO MC-VALUE
    CALL "QueueFailedJob" USING MODEL-CALL
    CALL "AssertEquals" USING "Y" MC-FOUND
    CALL "QueueFlush" USING WS-COUNT WS-ERROR
    CALL "AssertEquals" USING "2" WS-COUNT
    CALL "QueueFailedCount" USING WS-COUNT
    CALL "AssertEquals" USING "0" WS-COUNT

    CALL "It" USING "clears one queue with queue:clear"
    CALL "RefreshDatabase"
    INITIALIZE PENDING-JOB
    CALL "Dispatch" USING PENDING-JOB "TestRecordingJob" "1"
    INITIALIZE PENDING-JOB
    CALL "Dispatch" USING PENDING-JOB "TestRecordingJob" "2"
    INITIALIZE PENDING-JOB
    CALL "JobOnQueue" USING PENDING-JOB "other"
    CALL "Dispatch" USING PENDING-JOB "TestRecordingJob" "3"
    CALL "QueueClear" USING "default" WS-COUNT WS-ERROR
    CALL "AssertEquals" USING "2" WS-COUNT
    CALL "QueueSize" USING "default" WS-COUNT
    CALL "AssertEquals" USING "0" WS-COUNT
    CALL "QueueSize" USING "other" WS-COUNT
    CALL "AssertEquals" USING "1" WS-COUNT

    CALL "It" USING "refuses a job program that does not exist"
    CALL "RefreshDatabase"
    INITIALIZE PENDING-JOB
    CALL "Dispatch" USING PENDING-JOB "NoSuchJob" "x"
    MOVE RETURN-CODE TO WS-CODE
    CALL "AssertEquals" USING "1" WS-CODE
    CALL "AssertEquals" USING
        "Job program [NoSuchJob] was not found. Run make if it is new."
        PJ-ERROR
    CALL "AssertEquals" USING " " PJ-UUID
    CALL "QueueSize" USING " " WS-COUNT
    CALL "AssertEquals" USING "0" WS-COUNT

    CALL "It" USING "refuses data of more than 512 bytes, and a bad queue or delay"
    CALL "RefreshDatabase"
    MOVE ALL "x" TO WS-BIG
    INITIALIZE PENDING-JOB
    CALL "Dispatch" USING PENDING-JOB "TestRecordingJob" WS-BIG
    MOVE RETURN-CODE TO WS-CODE
    CALL "AssertEquals" USING "1" WS-CODE
    CALL "AssertEquals" USING "A job's data can be at most 512 bytes." PJ-ERROR
    *> 512 is fine, with spaces after it
    MOVE SPACES TO WS-BIG
    MOVE ALL "x" TO WS-BIG(1:512)
    INITIALIZE PENDING-JOB
    CALL "Dispatch" USING PENDING-JOB "TestRecordingJob" WS-BIG
    MOVE RETURN-CODE TO WS-CODE
    CALL "AssertEquals" USING "0" WS-CODE
    INITIALIZE PENDING-JOB
    CALL "JobOnQueue" USING PENDING-JOB "high,low"
    CALL "Dispatch" USING PENDING-JOB "TestRecordingJob" "x"
    MOVE RETURN-CODE TO WS-CODE
    CALL "AssertEquals" USING "1" WS-CODE
    CALL "AssertEquals" USING
        "Queue name [high,low] must be 1 to 32 characters, without spaces or commas."
        PJ-ERROR
    INITIALIZE PENDING-JOB
    CALL "JobDelay" USING PENDING-JOB "soon"
    CALL "Dispatch" USING PENDING-JOB "TestRecordingJob" "x"
    MOVE RETURN-CODE TO WS-CODE
    CALL "AssertEquals" USING "1" WS-CODE
    CALL "AssertEquals" USING
        "Delay [soon] is not a whole number of seconds." PJ-ERROR
    CALL "QueueSize" USING " " WS-COUNT
    CALL "AssertEquals" USING "1" WS-COUNT

    CALL "It" USING "refuses a connection that has not been configured"
    INITIALIZE PENDING-JOB
    CALL "JobOnConnection" USING PENDING-JOB "redis"
    CALL "Dispatch" USING PENDING-JOB "TestRecordingJob" "x"
    MOVE RETURN-CODE TO WS-CODE
    CALL "AssertEquals" USING "1" WS-CODE
    CALL "AssertEquals" USING
        "The [redis] queue connection has not been configured." PJ-ERROR

    CALL "It" USING "drops jobs on the null connection"
    CALL "RefreshDatabase"
    INITIALIZE PENDING-JOB
    CALL "JobOnConnection" USING PENDING-JOB "null"
    CALL "Dispatch" USING PENDING-JOB "TestRecordingJob" "x"
    MOVE RETURN-CODE TO WS-CODE
    CALL "AssertEquals" USING "0" WS-CODE
    CALL "AssertNothingLogged"
    CALL "QueueSize" USING " " WS-COUNT
    CALL "AssertEquals" USING "0" WS-COUNT

    *> ---- sync: what the other suites run with ----
    SET ENVIRONMENT "QUEUE_CONNECTION" TO "sync"

    CALL "It" USING "runs a job as it is dispatched on the sync connection"
    CALL "RefreshDatabase"
    INITIALIZE PENDING-JOB
    CALL "Dispatch" USING PENDING-JOB "TestRecordingJob" "right now"
    MOVE RETURN-CODE TO WS-CODE
    CALL "AssertEquals" USING "0" WS-CODE
    CALL "AssertLogged" USING "info" "handled [right now], attempt 1, on default"
    CALL "QueueSize" USING " " WS-COUNT
    CALL "AssertEquals" USING "0" WS-COUNT

    CALL "It" USING "runs a sync job's own dispatches as they happen, leaving it as it was"
    CALL "RefreshDatabase"
    INITIALIZE PENDING-JOB
    CALL "Dispatch" USING PENDING-JOB "TestDispatchingJob" "order 6"
    MOVE RETURN-CODE TO WS-CODE
    CALL "AssertEquals" USING "0" WS-CODE
    CALL "AssertLogged" USING "info"
        "TestRecordingJob handled [from order 6], attempt 1, on default"
    CALL "AssertLogged" USING "info"
        "TestDispatchingJob handled [order 6], attempt 1, on default"
    CALL "QueueSize" USING " " WS-COUNT
    CALL "AssertEquals" USING "0" WS-COUNT

    CALL "It" USING "runs failed() and gives RETURN-CODE 1 when a sync job throws"
    INITIALIZE PENDING-JOB
    CALL "Dispatch" USING PENDING-JOB "TestThrowingJob" " "
    MOVE RETURN-CODE TO WS-CODE
    CALL "AssertEquals" USING "1" WS-CODE
    CALL "AssertEquals" USING "Something broke." PJ-ERROR
    CALL "AssertLogged" USING "warning" "TestThrowingJob failed: Something broke."
    *> JobFail is not an exception: failed() runs, and RETURN-CODE is 0
    INITIALIZE PENDING-JOB
    CALL "DispatchSync" USING PENDING-JOB "TestFailingJob" "Out of stock."
    MOVE RETURN-CODE TO WS-CODE
    CALL "AssertEquals" USING "0" WS-CODE
    CALL "AssertEquals" USING " " PJ-ERROR
    CALL "AssertLogged" USING "warning" "TestFailingJob failed: Out of stock."

    CALL "It" USING "runs a job now with DispatchSync, whatever the connection"
    SET ENVIRONMENT "QUEUE_CONNECTION" TO "database"
    CALL "RefreshDatabase"
    INITIALIZE PENDING-JOB
    CALL "DispatchSync" USING PENDING-JOB "TestRecordingJob" "sync"
    SET ENVIRONMENT "QUEUE_CONNECTION" TO "sync"
    CALL "AssertLogged" USING "info" "handled [sync], attempt 1"
    CALL "QueueSize" USING " " WS-COUNT
    CALL "AssertEquals" USING "0" WS-COUNT

    *> ---- Queue::fake() ----

    CALL "It" USING "records dispatched jobs instead of running them, after QueueFake"
    CALL "QueueFake"
    INITIALIZE PENDING-JOB
    CALL "JobOnQueue" USING PENDING-JOB "podcasts"
    CALL "Dispatch" USING PENDING-JOB "TestRecordingJob" "episode 7"
    MOVE RETURN-CODE TO WS-CODE
    CALL "AssertEquals" USING "0" WS-CODE
    IF PJ-UUID = SPACES
        CALL "RecordFailure" USING "PJ-UUID should name the job."
    END-IF
    INITIALIZE PENDING-JOB
    CALL "Dispatch" USING PENDING-JOB "TestRecordingJob" "episode 8"
    CALL "AssertNothingLogged"
    CALL "QueueAssertPushed" USING "TestRecordingJob"
    CALL "QueueAssertPushedOn" USING "podcasts" "TestRecordingJob"
    CALL "QueueAssertPushedOn" USING "default" "TestRecordingJob"
    CALL "QueueAssertPushedTimes" USING "TestRecordingJob" "2"
    CALL "QueueAssertPushedTimes" USING " " "2"
    CALL "QueueAssertPushedWith" USING "TestRecordingJob" "episode 8"
    CALL "QueueAssertNotPushed" USING "TestFailingJob"
    *> A job that can't be dispatched isn't recorded either
    INITIALIZE PENDING-JOB
    CALL "Dispatch" USING PENDING-JOB "NoSuchJob" " "
    MOVE RETURN-CODE TO WS-CODE
    CALL "AssertEquals" USING "1" WS-CODE
    CALL "QueueAssertNotPushed" USING "NoSuchJob"

    CALL "It" USING "goes back to the real queue after QueueFakeReset, as every test does"
    CALL "QueueFake"
    CALL "QueueAssertNothingPushed"
    CALL "QueueFakeReset"
    INITIALIZE PENDING-JOB
    CALL "Dispatch" USING PENDING-JOB "TestRecordingJob" "real"
    CALL "AssertLogged" USING "info" "handled [real]"

    *> ---- a job's handle, run by hand ----

    CALL "It" USING "runs a job's handle with RunJob, and says how it ended"
    CALL "RunJob" USING "TestReleasingJob" " " " "
    CALL "JobAssertReleased" USING "30"
    CALL "JobAssertReleased" USING " "
    CALL "JobAssertNotFailed"
    CALL "RunJob" USING "TestReleasingJob" " " "2"
    CALL "JobAssertNotReleased"
    CALL "AssertLogged" USING "info" "TestReleasingJob worked on attempt 2"
    CALL "RunJob" USING "TestFailingJob" "Card expired." " "
    CALL "JobAssertFailed" USING "Card expired."
    CALL "JobAssertFailed" USING " "
    CALL "JobAssertNotReleased"
    *> handle only: failed() is not run
    CALL "AssertNotLogged" USING "warning" "TestFailingJob failed"
    CALL "RunJob" USING "TestThrowingJob" " " " "
    CALL "JobAssertThrew" USING "Something broke."
    CALL "QueueFake"
    CALL "RunJob" USING "TestDispatchingJob" "order 7" " "
    CALL "JobAssertNotFailed"
    CALL "QueueAssertPushedWith" USING "TestRecordingJob" "from order 7"
    CALL "AssertLogged" USING "info" "TestDispatchingJob handled [order 7]"
    CALL "QueueFakeReset"
    CALL "RunJob" USING "TestFlakyJob" "1" "2"
    CALL "JobAssertNotFailed"
    CALL "JobAssertNotReleased"
    CALL "AssertLogged" USING "info" "TestFlakyJob worked on attempt 2"

    CALL "It" USING "makes random version 4 uuids"
    CALL "StrUuid" USING WS-UUID
    CALL "StrUuid" USING WS-OTHER-UUID
    IF WS-UUID = WS-OTHER-UUID
        CALL "RecordFailure" USING "Two uuids should differ."
    END-IF
    CALL "AssertEquals" USING "-" WS-UUID(9:1)
    CALL "AssertEquals" USING "-" WS-UUID(14:1)
    CALL "AssertEquals" USING "-" WS-UUID(19:1)
    CALL "AssertEquals" USING "-" WS-UUID(24:1)
    CALL "AssertEquals" USING "4" WS-UUID(15:1)
    IF WS-UUID(20:1) NOT = "8" AND NOT = "9" AND NOT = "a" AND NOT = "b"
        CALL "RecordFailure" USING "The uuid's variant should be 8, 9, a or b."
    END-IF
    MOVE 0 TO WS-COUNT
    INSPECT WS-UUID TALLYING WS-COUNT FOR ALL "0" ALL "1" ALL "2" ALL "3"
        ALL "4" ALL "5" ALL "6" ALL "7" ALL "8" ALL "9" ALL "a" ALL "b"
        ALL "c" ALL "d" ALL "e" ALL "f"
    CALL "AssertEquals" USING "32" WS-COUNT

    GOBACK.
END PROGRAM QueueTest.
