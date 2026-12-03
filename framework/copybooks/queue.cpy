*> ---------------------------------------------------------------
*> PENDING-JOB: a job being dispatched (framework/Queue.cbl), as
*> ProcessPodcast::dispatch($podcast)->onQueue('podcasts'):
*>     INITIALIZE PENDING-JOB
*>     CALL "JobOnQueue" USING PENDING-JOB "podcasts"
*>     CALL "Dispatch" USING PENDING-JOB "ProcessPodcast" WS-PODCAST
*> ---------------------------------------------------------------
01 PENDING-JOB.
    *> Why it can't be dispatched: set by a builder or by Dispatch,
    *> which then gives RETURN-CODE 1
    05 PJ-ERROR                 PIC X(320).
    *> ->onQueue('podcasts'). Blank: "default".
    05 PJ-QUEUE                 PIC X(32).
    *> ->delay(60): seconds before a worker may take it
    05 PJ-DELAY                 PIC 9(9).
    *> ->onConnection('sync'). Blank: QUEUE_CONNECTION.
    05 PJ-CONNECTION            PIC X(16).
    *> After Dispatch: the job's uuid, which failed_jobs keeps too
    05 PJ-UUID                  PIC X(36).
