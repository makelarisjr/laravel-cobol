*> ---------------------------------------------------------------
*> failed_jobs: the jobs that failed for good, kept for queue:retry.
*> Changing this layout needs ./artisan migrate:fresh.
*> ---------------------------------------------------------------
01 QUEUE-FAILED-JOB-RECORD.
    05 QUEUE-FAILED-JOB-ID      PIC 9(9).
    05 QUEUE-FAILED-JOB-UUID    PIC X(36).
    05 QUEUE-FAILED-JOB-CONNECTION PIC X(16).
    05 QUEUE-FAILED-JOB-QUEUE   PIC X(32).
    05 QUEUE-FAILED-JOB-NAME    PIC X(31).
    05 QUEUE-FAILED-JOB-TRIES   PIC 9(4).
    05 QUEUE-FAILED-JOB-DATA    PIC X(512).
    *> Why: the exception's message
    05 QUEUE-FAILED-JOB-EXCEPTION PIC X(320).
    *> A Unix time, from Clock
    05 QUEUE-FAILED-JOB-FAILED-AT PIC 9(12).
