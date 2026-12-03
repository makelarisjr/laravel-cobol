*> ---------------------------------------------------------------
*> HTTP-FAKES: Http::fake() for tests. EXTERNAL, so the fakes a
*> test sets up are the ones HttpSend sees, and the requests it
*> records are the ones the assertions in tests/TestCase.cbl read.
*> The runtime starts it as zero bytes: no fakes, not recording.
*> ---------------------------------------------------------------
01 HTTP-FAKES EXTERNAL.
    *> "Y" after HttpFake or HttpPreventStrayRequests: every request
    *> is recorded, faked or not
    05 HF-RECORDING             PIC X.
    *> "Y": a request no fake matches is refused, not sent
    05 HF-PREVENT-STRAY         PIC X.
    05 HF-FAKE-COUNT            PIC 9(4) COMP.
    05 HF-FAKE OCCURS 16 TIMES.
        *> Str::is() pattern, with a "*" put in front as Laravel does
        10 HF-PATTERN           PIC X(256).
        *> "Y": one response of a sequence, given out once
        10 HF-SEQUENCE          PIC X.
        10 HF-USED              PIC X.
        10 HF-STATUS            PIC 9(3).
        10 HF-HEADER-COUNT      PIC 9(4) COMP.
        10 HF-HEADER OCCURS 6 TIMES.
            15 HF-HEADER-NAME   PIC X(64).
            15 HF-HEADER-VALUE  PIC X(256).
        10 HF-BODY              PIC X(4096).
    *> Every request sent, counted; the first 16 are kept
    05 HF-SENT-COUNT            PIC 9(4) COMP.
    05 HF-SENT OCCURS 16 TIMES.
        10 HF-SENT-METHOD       PIC X(8).
        10 HF-SENT-URL          PIC X(2048).
        10 HF-SENT-HEADER-COUNT PIC 9(4) COMP.
        10 HF-SENT-HEADER OCCURS 17 TIMES.
            15 HF-SENT-HEADER-NAME  PIC X(64).
            15 HF-SENT-HEADER-VALUE PIC X(256).
        10 HF-SENT-BODY-LEN     PIC 9(8) COMP.
        10 HF-SENT-BODY         PIC X(8192).
    *> The request HttpAssertSent found, for HttpAssertSentHeader and
    *> HttpAssertSentBody to look at
    05 HF-ASSERT-AT             PIC 9(4) COMP.
