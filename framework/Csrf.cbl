*> ===============================================================
*> VerifyCsrfToken: the middleware behind @csrf.
*>
*> Every request that can change something (anything but GET, HEAD
*> and OPTIONS) must carry the session's token, as the _token form
*> field or an X-CSRF-TOKEN header. Another site can make a browser
*> post to us, cookie and all, but cannot read the token from our
*> pages. Without it the answer is 419 Page Expired.
*> ===============================================================
IDENTIFICATION DIVISION.
PROGRAM-ID. VerifyCsrfToken.
DATA DIVISION.
WORKING-STORAGE SECTION.
01 WS-EXPECTED                  PIC X(256).
01 WS-GIVEN                     PIC X(256).
01 WS-DIFFERENCES               PIC 9(4) COMP.
01 I                            PIC 9(4) COMP.
LINKAGE SECTION.
COPY "request.cpy".
COPY "response.cpy".
01 L-PHASE                      PIC X(8).
PROCEDURE DIVISION USING HTTP-REQUEST HTTP-RESPONSE L-PHASE.
    IF L-PHASE NOT = "before"
        GOBACK
    END-IF
    IF REQ-METHOD = "GET" OR REQ-METHOD = "HEAD"
                          OR REQ-METHOD = "OPTIONS"
        GOBACK
    END-IF
    CALL "SessionGet" USING "_token" WS-EXPECTED
    CALL "RequestInput" USING HTTP-REQUEST "_token" WS-GIVEN
    IF WS-GIVEN = SPACES
        MOVE REQ-CSRF-HEADER TO WS-GIVEN
    END-IF
    *> Compare every character, whatever the first mismatch: how long
    *> the check takes says nothing about how much of a guess was right
    MOVE 0 TO WS-DIFFERENCES
    PERFORM VARYING I FROM 1 BY 1 UNTIL I > LENGTH OF WS-GIVEN
        IF WS-GIVEN(I:1) NOT = WS-EXPECTED(I:1)
            ADD 1 TO WS-DIFFERENCES
        END-IF
    END-PERFORM
    *> A page gets 419 Page Expired; a script asking for JSON reads
    *> Laravel's TokenMismatchException message
    IF WS-EXPECTED = SPACES OR WS-DIFFERENCES > 0
        IF RES-ERRORS-AS-JSON
            CALL "Abort" USING HTTP-RESPONSE "419" "CSRF token mismatch."
        ELSE
            CALL "Abort" USING HTTP-RESPONSE "419" " "
        END-IF
        MOVE "Y" TO RES-HALTED
    END-IF
    GOBACK.
END PROGRAM VerifyCsrfToken.
