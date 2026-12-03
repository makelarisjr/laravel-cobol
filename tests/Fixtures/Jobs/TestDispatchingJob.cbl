*> ===============================================================
*> TestDispatchingJob: a job for the tests (QueueTest) that
*> dispatches another, as jobs often do: a TestRecordingJob, given
*> "from " and its own data. Then it logs what it was given, so a
*> test can see its context came through the dispatch unchanged:
*>   TestDispatchingJob handled [order 5], attempt 1, on default
*> ===============================================================
IDENTIFICATION DIVISION.
PROGRAM-ID. TestDispatchingJob.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "queue.cpy".
01 JOB-DATA                     PIC X(512).
01 WS-NEXT-DATA                 PIC X(512).
01 WS-ATTEMPTS                  PIC Z(3)9.
01 WS-MESSAGE                   PIC X(640).
LINKAGE SECTION.
COPY "jobcontext.cpy".
PROCEDURE DIVISION USING JOB-CONTEXT.
    MOVE JC-DATA TO JOB-DATA
    IF JC-OP = "handle"
        MOVE SPACES TO WS-NEXT-DATA
        STRING "from " FUNCTION TRIM(JOB-DATA)
            DELIMITED BY SIZE INTO WS-NEXT-DATA
        END-STRING
        INITIALIZE PENDING-JOB
        CALL "Dispatch" USING PENDING-JOB "TestRecordingJob" WS-NEXT-DATA
        IF RETURN-CODE NOT = 0
            CALL "JobThrow" USING JOB-CONTEXT PJ-ERROR
            GOBACK
        END-IF
        MOVE JC-ATTEMPTS TO WS-ATTEMPTS
        MOVE SPACES TO WS-MESSAGE
        STRING "TestDispatchingJob handled [" FUNCTION TRIM(JC-DATA)
               "], attempt " FUNCTION TRIM(WS-ATTEMPTS)
               ", on " FUNCTION TRIM(JC-QUEUE)
            DELIMITED BY SIZE INTO WS-MESSAGE
        END-STRING
        CALL "LogInfo" USING WS-MESSAGE
    END-IF
    GOBACK.
END PROGRAM TestDispatchingJob.
