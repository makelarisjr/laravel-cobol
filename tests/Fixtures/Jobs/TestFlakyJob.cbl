*> ===============================================================
*> TestFlakyJob: a job for the tests (QueueTest) that throws on its
*> first N attempts, N being its data, then works. It has no $tries
*> of its own, so the worker's --tries counts.
*> ===============================================================
IDENTIFICATION DIVISION.
PROGRAM-ID. TestFlakyJob.
DATA DIVISION.
WORKING-STORAGE SECTION.
01 JOB-DATA                     PIC X(512).
01 WS-ATTEMPTS                  PIC Z(3)9.
01 WS-MESSAGE                   PIC X(320).
LINKAGE SECTION.
COPY "jobcontext.cpy".
PROCEDURE DIVISION USING JOB-CONTEXT.
    MOVE JC-DATA TO JOB-DATA
    MOVE JC-ATTEMPTS TO WS-ATTEMPTS
    EVALUATE JC-OP
        WHEN "handle"
            MOVE SPACES TO WS-MESSAGE
            IF JC-ATTEMPTS <= FUNCTION NUMVAL(JOB-DATA)
                STRING "Attempt " FUNCTION TRIM(WS-ATTEMPTS) " failed."
                    DELIMITED BY SIZE INTO WS-MESSAGE
                END-STRING
                CALL "JobThrow" USING JOB-CONTEXT WS-MESSAGE
                GOBACK
            END-IF
            STRING "TestFlakyJob worked on attempt "
                   FUNCTION TRIM(WS-ATTEMPTS)
                DELIMITED BY SIZE INTO WS-MESSAGE
            END-STRING
            CALL "LogInfo" USING WS-MESSAGE
        WHEN "failed"
            MOVE SPACES TO WS-MESSAGE
            STRING "TestFlakyJob failed: " FUNCTION TRIM(JC-EXCEPTION)
                DELIMITED BY SIZE INTO WS-MESSAGE
            END-STRING
            CALL "LogWarning" USING WS-MESSAGE
    END-EVALUATE
    GOBACK.
END PROGRAM TestFlakyJob.
