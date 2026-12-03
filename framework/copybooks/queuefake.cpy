*> ---------------------------------------------------------------
*> QUEUE-FAKES: Queue::fake() and RunJob, for tests. EXTERNAL, so
*> what Dispatch records is what the assertions in tests/TestCase.cbl
*> read. The runtime starts it as zero bytes: not faking.
*> ---------------------------------------------------------------
01 QUEUE-FAKES EXTERNAL.
    *> "Y" after QueueFake: Dispatch records jobs instead of queueing
    05 QF-FAKING                PIC X.
    *> Every job pushed, counted; the first 32 are kept
    05 QF-PUSHED-COUNT          PIC 9(4) COMP.
    05 QF-PUSHED OCCURS 32 TIMES.
        10 QF-PUSHED-JOB        PIC X(31).
        10 QF-PUSHED-QUEUE      PIC X(32).
        10 QF-PUSHED-DELAY      PIC 9(9).
        10 QF-PUSHED-DATA       PIC X(512).
    *> What the job RunJob ran did ("Y" in QF-RAN once it has run)
    05 QF-RAN                   PIC X.
    05 QF-RAN-RESULT            PIC X(16).
    05 QF-RAN-RELEASE-DELAY     PIC 9(6).
    05 QF-RAN-EXCEPTION         PIC X(320).
