*> ===============================================================
*> MaintenanceMode: the flag behind `artisan down` / `artisan up`.
*>   CALL "MaintenanceMode" USING "down" | "up" | "status"
*> RETURN-CODE: for "status", 0 = down and 1 = up.
*>              for "down"/"up", 0 = changed and 1 = already so.
*> ===============================================================
IDENTIFICATION DIVISION.
PROGRAM-ID. MaintenanceMode.
ENVIRONMENT DIVISION.
INPUT-OUTPUT SECTION.
FILE-CONTROL.
    SELECT DOWN-FILE ASSIGN TO "storage/framework/down"
        ORGANIZATION LINE SEQUENTIAL
        FILE STATUS WS-FS.
DATA DIVISION.
FILE SECTION.
FD DOWN-FILE.
01 DOWN-LINE                    PIC X(80).
WORKING-STORAGE SECTION.
01 WS-FS                        PIC XX.
01 WS-FILE-INFO                 PIC X(16).
01 WS-IS-DOWN                   PIC X.
LINKAGE SECTION.
01 L-ACTION                     PIC X ANY LENGTH.
PROCEDURE DIVISION USING L-ACTION.
    CALL "CBL_CHECK_FILE_EXIST" USING "storage/framework/down"
        WS-FILE-INFO
    IF RETURN-CODE = 0
        MOVE "Y" TO WS-IS-DOWN
    ELSE
        MOVE "N" TO WS-IS-DOWN
    END-IF
    EVALUATE L-ACTION
        WHEN "down"
            IF WS-IS-DOWN = "Y"
                MOVE 1 TO RETURN-CODE
            ELSE
                OPEN OUTPUT DOWN-FILE
                MOVE "down" TO DOWN-LINE
                WRITE DOWN-LINE
                CLOSE DOWN-FILE
                MOVE 0 TO RETURN-CODE
            END-IF
        WHEN "up"
            IF WS-IS-DOWN = "Y"
                CALL "CBL_DELETE_FILE" USING "storage/framework/down"
                MOVE 0 TO RETURN-CODE
            ELSE
                MOVE 1 TO RETURN-CODE
            END-IF
        WHEN OTHER
            IF WS-IS-DOWN = "Y"
                MOVE 0 TO RETURN-CODE
            ELSE
                MOVE 1 TO RETURN-CODE
            END-IF
    END-EVALUATE
    GOBACK.
END PROGRAM MaintenanceMode.
