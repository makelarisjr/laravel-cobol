*> ===============================================================
*> TestReleasingJob: a job for the tests (QueueTest) that is not
*> ready on its first attempt: it puts itself back on the queue for
*> 30 seconds ($this->release(30)), and works on the next.
*> ===============================================================
IDENTIFICATION DIVISION.
PROGRAM-ID. TestReleasingJob.
DATA DIVISION.
WORKING-STORAGE SECTION.
01 WS-ATTEMPTS                  PIC Z(3)9.
01 WS-MESSAGE                   PIC X(200).
LINKAGE SECTION.
COPY "jobcontext.cpy".
PROCEDURE DIVISION USING JOB-CONTEXT.
    IF JC-OP = "handle"
        IF JC-ATTEMPTS = 1
            CALL "JobRelease" USING JOB-CONTEXT "30"
            GOBACK
        END-IF
        MOVE JC-ATTEMPTS TO WS-ATTEMPTS
        MOVE SPACES TO WS-MESSAGE
        STRING "TestReleasingJob worked on attempt "
               FUNCTION TRIM(WS-ATTEMPTS)
            DELIMITED BY SIZE INTO WS-MESSAGE
        END-STRING
        CALL "LogInfo" USING WS-MESSAGE
    END-IF
    GOBACK.
END PROGRAM TestReleasingJob.
