*> ===============================================================
*> PersonalAccessToken: Sanctum's model, its table an indexed file.
*>   primary key     id
*>   alternate key   tokenable_id, with duplicates: a user can have
*>                   many tokens, one per device
*> Called with a MODEL-CALL (framework/copybooks/model.cpy):
*>   find         the token with the id in MC-VALUE
*>   create       MC-RECORD (a TOKEN-RECORD) gets the next id and
*>                created_at; the row comes back in MC-RECORD
*>   touch        last_used_at = now, for the id in MC-VALUE
*>   delete       the token with the id in MC-VALUE
*>   deleteWhere  every token of the user whose id is in MC-VALUE
*>                (MC-FIELD "tokenable_id"): $user->tokens()->delete()
*>   migrate, fresh
*> Sanctum.cbl creates and checks tokens; apps rarely call this.
*> ===============================================================
IDENTIFICATION DIVISION.
PROGRAM-ID. PersonalAccessToken.
ENVIRONMENT DIVISION.
INPUT-OUTPUT SECTION.
FILE-CONTROL.
    SELECT TOKENS-TABLE ASSIGN TO DYNAMIC WS-TABLE-PATH
        ORGANIZATION INDEXED
        ACCESS MODE DYNAMIC
        RECORD KEY DB-TOKEN-ID
        ALTERNATE RECORD KEY DB-TOKEN-USER-ID WITH DUPLICATES
        FILE STATUS WS-FS.
DATA DIVISION.
FILE SECTION.
FD TOKENS-TABLE.
COPY "personal_access_token.cpy"
    REPLACING LEADING ==TOKEN-== BY ==DB-TOKEN-==.
WORKING-STORAGE SECTION.
01 WS-FS                        PIC XX.
01 WS-IS-OPEN                   PIC X VALUE "N".
01 WS-DB-PATH                   PIC X(200).
01 WS-TABLE-PATH                PIC X(256).
01 WS-MAX-ID                    PIC 9(9).
01 WS-ID-EDIT                   PIC Z(8)9.
01 WS-ID-TEXT                   PIC X(256).
01 WS-ID-LEN                    PIC 9(4) COMP.
01 WS-USER-ID                   PIC 9(9).
01 WS-NOW                       PIC 9(12).
01 WS-FILE-INFO                 PIC X(16).
LINKAGE SECTION.
COPY "model.cpy".
PROCEDURE DIVISION USING MODEL-CALL.
    MOVE "N" TO MC-FOUND
    MOVE SPACES TO MC-ERROR
    IF WS-IS-OPEN = "N"
        PERFORM RESOLVE-PATH
    END-IF
    EVALUATE MC-OP
        WHEN "find"
            PERFORM FIND-BY-ID
        WHEN "create"
            PERFORM CREATE-RECORD
        WHEN "touch"
            PERFORM TOUCH-RECORD
        WHEN "delete"
            PERFORM DELETE-RECORD
        WHEN "deleteWhere"
            PERFORM DELETE-WHERE
        WHEN "migrate"
            PERFORM MIGRATE-TABLE
        WHEN "fresh"
            PERFORM FRESH-TABLE
        WHEN OTHER
            STRING "Unknown model operation [" DELIMITED BY SIZE
                   MC-OP DELIMITED BY SPACE
                   "]." DELIMITED BY SIZE
                INTO MC-ERROR
            END-STRING
    END-EVALUATE
    PERFORM CLOSE-TABLE
    GOBACK.

RESOLVE-PATH.
    CALL "Env" USING "DB_PATH" "storage/database" WS-DB-PATH
    MOVE SPACES TO WS-TABLE-PATH
    STRING WS-DB-PATH DELIMITED BY SPACE
           "/personal_access_tokens.dat" DELIMITED BY SIZE
        INTO WS-TABLE-PATH
    END-STRING.

OPEN-TABLE.
    IF WS-IS-OPEN = "Y"
        EXIT PARAGRAPH
    END-IF
    OPEN I-O TOKENS-TABLE
    EVALUATE WS-FS
        WHEN "00"
            MOVE "Y" TO WS-IS-OPEN
        WHEN "35"
            MOVE "Table [personal_access_tokens] does not exist. Run ./artisan migrate."
                TO MC-ERROR
        WHEN "39"
            MOVE "Table [personal_access_tokens] has an older layout. Run ./artisan migrate:fresh."
                TO MC-ERROR
        WHEN OTHER
            STRING "Could not open the personal_access_tokens table (file status "
                   WS-FS ")."
                DELIMITED BY SIZE INTO MC-ERROR
            END-STRING
    END-EVALUATE.

CLOSE-TABLE.
    IF WS-IS-OPEN = "Y"
        CLOSE TOKENS-TABLE
        MOVE "N" TO WS-IS-OPEN
    END-IF.

READ-ID.
    *> MC-VALUE as an id: 1 to 9 digits, or no row at all (a longer
    *> number would be cut to fit and name another token)
    MOVE 0 TO WS-ID-LEN
    MOVE FUNCTION TRIM(MC-VALUE) TO WS-ID-TEXT
    IF WS-ID-TEXT NOT = SPACES
        MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-ID-TEXT TRAILING))
            TO WS-ID-LEN
    END-IF
    IF WS-ID-LEN = 0 OR WS-ID-LEN > 9
        MOVE 0 TO WS-ID-LEN
    ELSE
        IF WS-ID-TEXT(1:WS-ID-LEN) IS NOT NUMERIC
            MOVE 0 TO WS-ID-LEN
        END-IF
    END-IF.

FIND-BY-ID.
    PERFORM READ-ID
    IF WS-ID-LEN = 0
        EXIT PARAGRAPH
    END-IF
    PERFORM OPEN-TABLE
    IF MC-ERROR NOT = SPACES
        EXIT PARAGRAPH
    END-IF
    MOVE WS-ID-TEXT(1:WS-ID-LEN) TO DB-TOKEN-ID
    READ TOKENS-TABLE KEY IS DB-TOKEN-ID
        INVALID KEY
            CONTINUE
        NOT INVALID KEY
            PERFORM FOUND-RECORD
    END-READ.

FOUND-RECORD.
    MOVE "Y" TO MC-FOUND
    MOVE DB-TOKEN-RECORD TO MC-RECORD
    MOVE DB-TOKEN-ID TO WS-ID-EDIT
    MOVE FUNCTION TRIM(WS-ID-EDIT) TO MC-ID.

CREATE-RECORD.
    PERFORM OPEN-TABLE
    IF MC-ERROR NOT = SPACES
        EXIT PARAGRAPH
    END-IF
    *> Auto-increment: one past the highest id so far
    MOVE 0 TO WS-MAX-ID DB-TOKEN-ID
    START TOKENS-TABLE KEY IS NOT LESS THAN DB-TOKEN-ID
        INVALID KEY
            CONTINUE
        NOT INVALID KEY
            PERFORM UNTIL EXIT
                READ TOKENS-TABLE NEXT RECORD
                    AT END EXIT PERFORM
                END-READ
                MOVE DB-TOKEN-ID TO WS-MAX-ID
            END-PERFORM
    END-START
    MOVE MC-RECORD TO DB-TOKEN-RECORD
    COMPUTE DB-TOKEN-ID = WS-MAX-ID + 1
    CALL "Clock" USING "now" WS-NOW
    MOVE WS-NOW TO DB-TOKEN-CREATED-AT
    MOVE 0 TO DB-TOKEN-LAST-USED-AT
    WRITE DB-TOKEN-RECORD
        INVALID KEY
            STRING "Could not write to personal_access_tokens (file status "
                   WS-FS ")."
                DELIMITED BY SIZE INTO MC-ERROR
            END-STRING
        NOT INVALID KEY
            PERFORM FOUND-RECORD
    END-WRITE.

TOUCH-RECORD.
    *> $token->forceFill(['last_used_at' => now()])->save()
    PERFORM FIND-BY-ID
    IF MC-ERROR NOT = SPACES OR NOT MC-WAS-FOUND
        EXIT PARAGRAPH
    END-IF
    CALL "Clock" USING "now" WS-NOW
    MOVE WS-NOW TO DB-TOKEN-LAST-USED-AT
    REWRITE DB-TOKEN-RECORD
        INVALID KEY
            MOVE "N" TO MC-FOUND
            STRING "Could not update personal_access_tokens (file status "
                   WS-FS ")."
                DELIMITED BY SIZE INTO MC-ERROR
            END-STRING
        NOT INVALID KEY
            PERFORM FOUND-RECORD
    END-REWRITE.

DELETE-RECORD.
    PERFORM FIND-BY-ID
    IF MC-ERROR NOT = SPACES OR NOT MC-WAS-FOUND
        EXIT PARAGRAPH
    END-IF
    DELETE TOKENS-TABLE RECORD
        INVALID KEY
            MOVE "N" TO MC-FOUND
            STRING "Could not delete from personal_access_tokens (file status "
                   WS-FS ")."
                DELIMITED BY SIZE INTO MC-ERROR
            END-STRING
    END-DELETE.

DELETE-WHERE.
    *> Every token of one user. Each pass looks the first one up
    *> afresh by the alternate key, so deleting never trips over a
    *> half-finished read.
    IF MC-FIELD NOT = "tokenable_id"
        STRING "Column [" DELIMITED BY SIZE
               MC-FIELD DELIMITED BY SPACE
               "] is not a key of the personal_access_tokens table."
                   DELIMITED BY SIZE
            INTO MC-ERROR
        END-STRING
        EXIT PARAGRAPH
    END-IF
    PERFORM READ-ID
    IF WS-ID-LEN = 0
        EXIT PARAGRAPH
    END-IF
    MOVE WS-ID-TEXT(1:WS-ID-LEN) TO WS-USER-ID
    PERFORM OPEN-TABLE
    IF MC-ERROR NOT = SPACES
        EXIT PARAGRAPH
    END-IF
    PERFORM UNTIL EXIT
        MOVE WS-USER-ID TO DB-TOKEN-USER-ID
        READ TOKENS-TABLE KEY IS DB-TOKEN-USER-ID
            INVALID KEY
                EXIT PERFORM
        END-READ
        DELETE TOKENS-TABLE RECORD
            INVALID KEY
                STRING "Could not delete from personal_access_tokens (file status "
                       WS-FS ")."
                    DELIMITED BY SIZE INTO MC-ERROR
                END-STRING
                EXIT PERFORM
        END-DELETE
        MOVE "Y" TO MC-FOUND
    END-PERFORM.

MIGRATE-TABLE.
    MOVE WS-TABLE-PATH TO MC-VALUE
    CALL "CBL_CHECK_FILE_EXIST" USING WS-TABLE-PATH WS-FILE-INFO
    IF RETURN-CODE = 0
        MOVE "Y" TO MC-FOUND
    ELSE
        PERFORM CREATE-EMPTY-TABLE
    END-IF
    MOVE 0 TO RETURN-CODE.

FRESH-TABLE.
    MOVE WS-TABLE-PATH TO MC-VALUE
    PERFORM CLOSE-TABLE
    PERFORM CREATE-EMPTY-TABLE.

CREATE-EMPTY-TABLE.
    OPEN OUTPUT TOKENS-TABLE
    IF WS-FS NOT = "00"
        STRING "Could not create the personal_access_tokens table (file status "
               WS-FS ")."
            DELIMITED BY SIZE INTO MC-ERROR
        END-STRING
        EXIT PARAGRAPH
    END-IF
    CLOSE TOKENS-TABLE.
END PROGRAM PersonalAccessToken.
