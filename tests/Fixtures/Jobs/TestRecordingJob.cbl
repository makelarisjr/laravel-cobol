*> ===============================================================
*> TestRecordingJob: a job for the tests (QueueTest). It does its
*> work by writing to the log what it was given, so a test can see
*> that it ran, with what, and on which attempt:
*>   TestRecordingJob handled [episode 1], attempt 1, on default
*> ===============================================================
IDENTIFICATION DIVISION.
PROGRAM-ID. TestRecordingJob.
DATA DIVISION.
WORKING-STORAGE SECTION.
01 JOB-DATA                     PIC X(512).
01 WS-ATTEMPTS                  PIC Z(3)9.
01 WS-MESSAGE                   PIC X(640).
LINKAGE SECTION.
COPY "jobcontext.cpy".
PROCEDURE DIVISION USING JOB-CONTEXT.
    MOVE JC-DATA TO JOB-DATA
    IF JC-OP = "handle"
        MOVE JC-ATTEMPTS TO WS-ATTEMPTS
        MOVE SPACES TO WS-MESSAGE
        STRING "TestRecordingJob handled [" FUNCTION TRIM(JOB-DATA)
               "], attempt " FUNCTION TRIM(WS-ATTEMPTS)
               ", on " FUNCTION TRIM(JC-QUEUE)
            DELIMITED BY SIZE INTO WS-MESSAGE
        END-STRING
        CALL "LogInfo" USING WS-MESSAGE
    END-IF
    GOBACK.
END PROGRAM TestRecordingJob.
