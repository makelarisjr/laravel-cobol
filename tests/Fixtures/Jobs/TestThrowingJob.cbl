*> ===============================================================
*> TestThrowingJob: a job for the tests (QueueTest) that always
*> throws. Its own properties, $tries = 3 and $backoff = 5, count
*> over the worker's. Its failed() writes to the log.
*> ===============================================================
IDENTIFICATION DIVISION.
PROGRAM-ID. TestThrowingJob.
DATA DIVISION.
WORKING-STORAGE SECTION.
01 WS-MESSAGE                   PIC X(400).
LINKAGE SECTION.
COPY "jobcontext.cpy".
PROCEDURE DIVISION USING JOB-CONTEXT.
    MOVE 3 TO JC-TRIES
    MOVE 5 TO JC-BACKOFF
    EVALUATE JC-OP
        WHEN "handle"
            CALL "JobThrow" USING JOB-CONTEXT "Something broke."
        WHEN "failed"
            MOVE SPACES TO WS-MESSAGE
            STRING "TestThrowingJob failed: " FUNCTION TRIM(JC-EXCEPTION)
                DELIMITED BY SIZE INTO WS-MESSAGE
            END-STRING
            CALL "LogWarning" USING WS-MESSAGE
    END-EVALUATE
    GOBACK.
END PROGRAM TestThrowingJob.
