*> ---------------------------------------------------------------
*> TEST-STATE: shared by every test program. EXTERNAL means one
*> copy for the whole run, whichever program declares it.
*> ---------------------------------------------------------------
01 TEST-STATE EXTERNAL.
    05 TS-PASSED                PIC 9(4).
    05 TS-FAILED                PIC 9(4).
    05 TS-SKIPPED               PIC 9(4).
    05 TS-ASSERTIONS            PIC 9(6).
    05 TS-IN-TEST               PIC X.
    05 TS-DESCRIPTION           PIC X(120).
    05 TS-TEST-FAILED           PIC X.
    05 TS-FAILURE               PIC X(300).
    *> Skip: the test can't run here, and says why
    05 TS-TEST-SKIPPED          PIC X.
    05 TS-SKIP-REASON           PIC X(120).
    *> The cookie jar: "name=value" from the last Set-Cookie, sent
    *> with the next request, the way a browser would
    05 TS-COOKIE                PIC X(256).
    *> The browser's address, REMOTE_ADDR (blank: 127.0.0.1)
    05 TS-IP                    PIC X(45).
    *> Headers sent with every request until the next test:
    *> WithToken, WithHeader ($this->withHeaders([...]))
    05 TS-AUTHORIZATION         PIC X(512).
    05 TS-ACCEPT                PIC X(256).
    05 TS-CONTENT-TYPE          PIC X(128).
    05 TS-REQUESTED-WITH        PIC X(32).
    *> RunArtisan: the exit code of the last command it ran
    05 TS-EXIT-CODE             PIC S9(9).
