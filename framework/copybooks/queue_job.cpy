*> ---------------------------------------------------------------
*> jobs: the database queue's table, one row per job waiting to run
*> or running. Changing this layout needs ./artisan migrate:fresh.
*> ---------------------------------------------------------------
01 QUEUE-JOB-RECORD.
    05 QUEUE-JOB-ID             PIC 9(9).
    *> The queue it waits on: "default", "podcasts"...
    05 QUEUE-JOB-QUEUE          PIC X(32).
    *> The job's program
    05 QUEUE-JOB-NAME           PIC X(31).
    05 QUEUE-JOB-UUID           PIC X(36).
    *> How many times a worker has taken it
    05 QUEUE-JOB-ATTEMPTS       PIC 9(4).
    *> The job's $tries when it was dispatched (0: the worker's)
    05 QUEUE-JOB-TRIES          PIC 9(4).
    *> Unix times, from Clock. reserved_at 0: no worker has it.
    05 QUEUE-JOB-RESERVED-AT    PIC 9(12).
    05 QUEUE-JOB-AVAILABLE-AT   PIC 9(12).
    05 QUEUE-JOB-CREATED-AT     PIC 9(12).
    *> Its data, laid out as the job's program reads it
    05 QUEUE-JOB-DATA           PIC X(512).
