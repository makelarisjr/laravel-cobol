*> ---------------------------------------------------------------
*> JOB-CONTEXT: what a job program (app/Jobs/*.cbl) is called with,
*> by a worker, by DispatchSync, or by RunJob in a test:
*>     PROCEDURE DIVISION USING JOB-CONTEXT.
*> A job sets its properties (JC-TRIES, JC-BACKOFF) first, on every
*> call, then does what JC-OP asks:
*>   handle      $job->handle(): the work, from JC-DATA
*>   failed      $job->failed($e): it has failed for good, and
*>               JC-EXCEPTION says why
*>   properties  nothing more: Dispatch reads the properties
*> ---------------------------------------------------------------
01 JOB-CONTEXT.
    05 JC-OP                    PIC X(16).
    *> Its program name
    05 JC-JOB                   PIC X(31).
    *> What it was dispatched with, laid out as the job reads it
    05 JC-DATA                  PIC X(512).
    *> $this->attempts(): 1 the first time
    05 JC-ATTEMPTS              PIC 9(4).
    *> $this->job->uuid(), and the queue it came from
    05 JC-UUID                  PIC X(36).
    05 JC-QUEUE                 PIC X(32).
    *> Properties: public $tries = 3 and public $backoff = 10. They
    *> come in as the worker's --tries and --backoff; 0 tries means
    *> no limit.
    05 JC-TRIES                 PIC 9(4).
    05 JC-BACKOFF               PIC 9(6).
    *> How it went, as JobThrow, JobRelease and JobFail set it
    05 JC-RESULT                PIC X(16).
        88 JC-DONE              VALUE SPACES.
        88 JC-THROWN            VALUE "thrown".
        88 JC-RELEASED          VALUE "released".
        88 JC-FAILED            VALUE "failed".
    *> JobRelease's delay, in seconds
    05 JC-RELEASE-DELAY         PIC 9(6).
    *> The exception's message: JobThrow's or JobFail's, and for
    *> "failed", the one it failed with
    05 JC-EXCEPTION             PIC X(320).
