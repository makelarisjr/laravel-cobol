*> ===============================================================
*> TestRestartingJob: a job for the tests (QueueTest) that does what
*> ./artisan queue:restart does, so a test can see the worker that
*> ran it stop.
*> ===============================================================
IDENTIFICATION DIVISION.
PROGRAM-ID. TestRestartingJob.
DATA DIVISION.
LINKAGE SECTION.
COPY "jobcontext.cpy".
PROCEDURE DIVISION USING JOB-CONTEXT.
    IF JC-OP = "handle"
        CALL "QueueRestart"
    END-IF
    GOBACK.
END PROGRAM TestRestartingJob.
