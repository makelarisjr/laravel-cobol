*> ===============================================================
*> CheckForMaintenanceMode (Laravel's pre-8 name; the newer
*> PreventRequestsDuringMaintenance is 32 characters, one over COBOL's
*> 31-character limit for program names): a "before" middleware that
*> answers with 503 while `./artisan down` is in effect.
*> ===============================================================
IDENTIFICATION DIVISION.
PROGRAM-ID. CheckForMaintenanceMode.
DATA DIVISION.
LINKAGE SECTION.
COPY "request.cpy".
COPY "response.cpy".
01 L-PHASE                      PIC X(8).
PROCEDURE DIVISION USING HTTP-REQUEST HTTP-RESPONSE L-PHASE.
    IF L-PHASE = "before"
        CALL "MaintenanceMode" USING "status"
        IF RETURN-CODE = 0
            CALL "Abort" USING HTTP-RESPONSE "503" " "
            *> Answer now: skip the router, the controller and any
            *> middleware further in
            MOVE "Y" TO RES-HALTED
        END-IF
        MOVE 0 TO RETURN-CODE
    END-IF
    GOBACK.
END PROGRAM CheckForMaintenanceMode.
