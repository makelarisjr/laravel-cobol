*> ===============================================================
*> TestFailingJob: a job for the tests (QueueTest) that fails for
*> good ($this->fail()) with its data as the message, however many
*> tries it has ($tries = 5). Its failed() writes to the log.
*> ===============================================================
IDENTIFICATION DIVISION.
PROGRAM-ID. TestFailingJob.
DATA DIVISION.
WORKING-STORAGE SECTION.
01 JOB-DATA                     PIC X(512).
01 WS-MESSAGE                   PIC X(400).
LINKAGE SECTION.
COPY "jobcontext.cpy".
PROCEDURE DIVISION USING JOB-CONTEXT.
    MOVE 5 TO JC-TRIES
    MOVE JC-DATA TO JOB-DATA
    EVALUATE JC-OP
        WHEN "handle"
            CALL "JobFail" USING JOB-CONTEXT JOB-DATA
        WHEN "failed"
            MOVE SPACES TO WS-MESSAGE
            STRING "TestFailingJob failed: " FUNCTION TRIM(JC-EXCEPTION)
                DELIMITED BY SIZE INTO WS-MESSAGE
            END-STRING
            CALL "LogWarning" USING WS-MESSAGE
    END-EVALUATE
    GOBACK.
END PROGRAM TestFailingJob.
