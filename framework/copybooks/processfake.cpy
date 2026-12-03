*> ---------------------------------------------------------------
*> PROCESS-FAKES: Process::fake() for tests. EXTERNAL, so the fakes
*> a test sets up are the ones ProcessRun sees, and the processes it
*> records are the ones the assertions in tests/TestCase.cbl read.
*> The runtime starts it as zero bytes: no fakes, not recording.
*> ---------------------------------------------------------------
01 PROCESS-FAKES EXTERNAL.
    *> "Y" after ProcessFake or ProcessPreventStrayProcesses: every
    *> process is recorded, faked or not
    05 PF-RECORDING             PIC X.
    *> "Y": a process no fake matches is refused, not run
    05 PF-PREVENT-STRAY         PIC X.
    05 PF-FAKE-COUNT            PIC 9(4) COMP.
    05 PF-FAKE OCCURS 16 TIMES.
        *> Str::is() pattern, matched against the command
        10 PF-PATTERN           PIC X(256).
        *> "Y": one result of a sequence, given out once
        10 PF-SEQUENCE          PIC X.
        10 PF-USED              PIC X.
        10 PF-EXIT-CODE         PIC 9(3).
        10 PF-OUTPUT            PIC X(4096).
        10 PF-ERROR-OUTPUT      PIC X(1024).
    *> Every process run, counted; the first 32 are kept
    05 PF-RAN-COUNT             PIC 9(4) COMP.
    05 PF-RAN OCCURS 32 TIMES.
        10 PF-RAN-COMMAND       PIC X(4096).
        10 PF-RAN-PATH          PIC X(512).
        10 PF-RAN-TIMEOUT       PIC 9(6).
        10 PF-RAN-ENV-COUNT     PIC 9(4) COMP.
        10 PF-RAN-ENV OCCURS 16 TIMES.
            15 PF-RAN-ENV-NAME  PIC X(64).
            15 PF-RAN-ENV-VALUE PIC X(256).
        10 PF-RAN-INPUT         PIC X(1024).
    *> The process ProcessAssertRan found, for the assertions that
    *> look at it more closely
    05 PF-ASSERT-AT             PIC 9(4) COMP.
