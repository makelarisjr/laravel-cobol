*> ===============================================================
*> AddPoweredByHeader: an "after" middleware that changes the
*> response on its way out.
*> ===============================================================
IDENTIFICATION DIVISION.
PROGRAM-ID. AddPoweredByHeader.
DATA DIVISION.
LINKAGE SECTION.
COPY "request.cpy".
COPY "response.cpy".
01 L-PHASE                      PIC X(8).
PROCEDURE DIVISION USING HTTP-REQUEST HTTP-RESPONSE L-PHASE.
    IF L-PHASE = "after"
        CALL "ResponseHeader" USING HTTP-RESPONSE "X-Powered-By" "COBOL"
    END-IF
    GOBACK.
END PROGRAM AddPoweredByHeader.
