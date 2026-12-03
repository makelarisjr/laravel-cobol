*> ===============================================================
*> TestAccount: a model for the tests, the test_accounts table. Made
*> from stubs/model.stub, as ./artisan make:model would make it, so
*> it answers what any generated model answers and nothing more: no
*> "get", no email. AuthModelTest logs its rows in with API tokens
*> (AUTH_MODEL=TestAccount), the way an app's own model would be.
*> The tests create its table themselves ("fresh"): it is not in
*> database/migrations.txt, so ./artisan migrate never makes it.
*> ===============================================================
IDENTIFICATION DIVISION.
PROGRAM-ID. TestAccount.
ENVIRONMENT DIVISION.
INPUT-OUTPUT SECTION.
FILE-CONTROL.
    SELECT TABLE-FILE ASSIGN TO DYNAMIC WS-TABLE-PATH
        ORGANIZATION INDEXED
        ACCESS MODE DYNAMIC
        RECORD KEY DB-TEST-ACCOUNT-ID
        FILE STATUS WS-FS.
DATA DIVISION.
FILE SECTION.
FD TABLE-FILE.
COPY "test_account.cpy" REPLACING LEADING ==TEST-ACCOUNT-== BY ==DB-TEST-ACCOUNT-==.
WORKING-STORAGE SECTION.
01 WS-FS                        PIC XX.
01 WS-IS-OPEN                   PIC X VALUE "N".
01 WS-DB-PATH                   PIC X(200).
01 WS-TABLE-PATH                PIC X(256).
*> The row a create or update was given, in the same layout
COPY "test_account.cpy" REPLACING LEADING ==TEST-ACCOUNT-== BY ==NEW-TEST-ACCOUNT-==.
01 WS-MAX-ID                    PIC 9(9).
01 WS-ID-EDIT                   PIC Z(8)9.
01 WS-NOW                       PIC X(21).
01 WS-ID-TEXT                   PIC X(256).
01 WS-ID-LEN                    PIC 9(4) COMP.
01 WS-FILE-INFO                 PIC X(16).
LINKAGE SECTION.
COPY "model.cpy".
PROCEDURE DIVISION USING MODEL-CALL.
    MOVE "N" TO MC-FOUND
    MOVE SPACES TO MC-ERROR
    *> A row travels in MC-RECORD: refuse a layout that would not fit
    *> rather than cut the end off every row
    IF LENGTH OF NEW-TEST-ACCOUNT-RECORD > LENGTH OF MC-RECORD
        MOVE "The test_accounts row is longer than the 1,024 bytes of MC-RECORD."
            TO MC-ERROR
        GOBACK
    END-IF
    IF WS-IS-OPEN = "N"
        PERFORM RESOLVE-PATH
    END-IF
    EVALUATE MC-OP
        WHEN "find"
            PERFORM FIND-BY-ID
        WHEN "where"
        WHEN "exists"
            PERFORM FIND-WHERE
        WHEN "create"
            PERFORM CREATE-RECORD
        WHEN "update"
            PERFORM UPDATE-RECORD
        WHEN "delete"
            PERFORM DELETE-RECORD
        WHEN "first"
            PERFORM CURSOR-FIRST
        WHEN "next"
            PERFORM CURSOR-NEXT
        WHEN "migrate"
            PERFORM MIGRATE-TABLE
        WHEN "fresh"
            PERFORM FRESH-TABLE
        WHEN "close"
            *> End a cursor early; the table is closed below
            CONTINUE
        WHEN OTHER
            STRING "Unknown model operation [" DELIMITED BY SIZE
                   MC-OP DELIMITED BY SPACE
                   "]." DELIMITED BY SIZE
                INTO MC-ERROR
            END-STRING
    END-EVALUATE
    *> Close after every call, except while a cursor still has rows
    IF NOT ((MC-OP = "first" OR MC-OP = "next") AND MC-WAS-FOUND)
        PERFORM CLOSE-TABLE
    END-IF
    GOBACK.

RESOLVE-PATH.
    *> DB_PATH from the environment or .env (tests point it elsewhere)
    CALL "Env" USING "DB_PATH" "storage/database" WS-DB-PATH
    MOVE SPACES TO WS-TABLE-PATH
    STRING WS-DB-PATH DELIMITED BY SPACE
           "/test_accounts.dat" DELIMITED BY SIZE
        INTO WS-TABLE-PATH
    END-STRING.

OPEN-TABLE.
    IF WS-IS-OPEN = "Y"
        EXIT PARAGRAPH
    END-IF
    OPEN I-O TABLE-FILE
    EVALUATE WS-FS
        WHEN "00"
            MOVE "Y" TO WS-IS-OPEN
        WHEN "35"
            MOVE "Table [test_accounts] does not exist. Run ./artisan migrate."
                TO MC-ERROR
        WHEN "39"
            MOVE "Table [test_accounts] has an older layout. Run ./artisan migrate:fresh."
                TO MC-ERROR
        WHEN OTHER
            STRING "Could not open the test_accounts table (file status "
                   WS-FS ")."
                DELIMITED BY SIZE INTO MC-ERROR
            END-STRING
    END-EVALUATE.

CLOSE-TABLE.
    IF WS-IS-OPEN = "Y"
        CLOSE TABLE-FILE
        MOVE "N" TO WS-IS-OPEN
    END-IF.

FIND-BY-ID.
    PERFORM OPEN-TABLE
    IF MC-ERROR NOT = SPACES
        EXIT PARAGRAPH
    END-IF
    *> Only 1 to 9 digits. Anything longer would be cut down to fit
    *> PIC 9(9), and id 1000000001 would quietly become id 1.
    MOVE FUNCTION TRIM(MC-VALUE) TO WS-ID-TEXT
    MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-ID-TEXT TRAILING)) TO WS-ID-LEN
    IF WS-ID-LEN = 0 OR WS-ID-LEN > 9
        EXIT PARAGRAPH
    END-IF
    IF WS-ID-TEXT(1:WS-ID-LEN) IS NOT NUMERIC
        EXIT PARAGRAPH
    END-IF
    MOVE WS-ID-TEXT(1:WS-ID-LEN) TO DB-TEST-ACCOUNT-ID
    READ TABLE-FILE KEY IS DB-TEST-ACCOUNT-ID
        INVALID KEY
            CONTINUE
        NOT INVALID KEY
            PERFORM FOUND-RECORD
    END-READ.

FOUND-RECORD.
    MOVE "Y" TO MC-FOUND
    MOVE DB-TEST-ACCOUNT-RECORD TO MC-RECORD
    MOVE DB-TEST-ACCOUNT-ID TO WS-ID-EDIT
    MOVE FUNCTION TRIM(WS-ID-EDIT) TO MC-ID.

FIND-WHERE.
    EVALUATE MC-FIELD
        WHEN "id"
            PERFORM FIND-BY-ID
        WHEN OTHER
            *> No table scans: only keyed columns can be queried
            STRING "Column [" DELIMITED BY SIZE
                   MC-FIELD DELIMITED BY SPACE
                   "] is not a key of the test_accounts table." DELIMITED BY SIZE
                INTO MC-ERROR
            END-STRING
    END-EVALUATE.

CREATE-RECORD.
    PERFORM OPEN-TABLE
    IF MC-ERROR NOT = SPACES
        EXIT PARAGRAPH
    END-IF
    MOVE MC-RECORD TO NEW-TEST-ACCOUNT-RECORD
    *> Auto-increment: the highest id so far, plus one
    PERFORM FIND-MAX-ID
    MOVE NEW-TEST-ACCOUNT-RECORD TO DB-TEST-ACCOUNT-RECORD
    COMPUTE DB-TEST-ACCOUNT-ID = WS-MAX-ID + 1
    PERFORM TIMESTAMP-NOW
    MOVE DB-TEST-ACCOUNT-UPDATED-AT TO DB-TEST-ACCOUNT-CREATED-AT
    WRITE DB-TEST-ACCOUNT-RECORD
        INVALID KEY
            STRING "Could not write to test_accounts (file status "
                   WS-FS ")."
                DELIMITED BY SIZE INTO MC-ERROR
            END-STRING
        NOT INVALID KEY
            PERFORM FOUND-RECORD
    END-WRITE.

UPDATE-RECORD.
    *> $test_account->update([...]): MC-VALUE is the id, MC-RECORD the
    *> new values. The id and created_at stay as they were.
    *> Keep the new values first: reading the row overwrites MC-RECORD
    MOVE MC-RECORD TO NEW-TEST-ACCOUNT-RECORD
    PERFORM FIND-BY-ID
    IF MC-ERROR NOT = SPACES OR NOT MC-WAS-FOUND
        EXIT PARAGRAPH
    END-IF
    MOVE "N" TO MC-FOUND
    MOVE DB-TEST-ACCOUNT-ID TO NEW-TEST-ACCOUNT-ID
    MOVE DB-TEST-ACCOUNT-CREATED-AT TO NEW-TEST-ACCOUNT-CREATED-AT
    MOVE NEW-TEST-ACCOUNT-RECORD TO DB-TEST-ACCOUNT-RECORD
    PERFORM TIMESTAMP-NOW
    REWRITE DB-TEST-ACCOUNT-RECORD
        INVALID KEY
            STRING "Could not update test_accounts (file status "
                   WS-FS ")."
                DELIMITED BY SIZE INTO MC-ERROR
            END-STRING
        NOT INVALID KEY
            PERFORM FOUND-RECORD
    END-REWRITE.

DELETE-RECORD.
    *> $test_account->delete(): MC-FOUND says whether there was one
    PERFORM FIND-BY-ID
    IF MC-ERROR NOT = SPACES OR NOT MC-WAS-FOUND
        EXIT PARAGRAPH
    END-IF
    DELETE TABLE-FILE RECORD
        INVALID KEY
            MOVE "N" TO MC-FOUND
            STRING "Could not delete from test_accounts (file status "
                   WS-FS ")."
                DELIMITED BY SIZE INTO MC-ERROR
            END-STRING
    END-DELETE.

TIMESTAMP-NOW.
    MOVE FUNCTION CURRENT-DATE TO WS-NOW
    MOVE SPACES TO DB-TEST-ACCOUNT-UPDATED-AT
    STRING WS-NOW(1:4) "-" WS-NOW(5:2) "-" WS-NOW(7:2) " "
           WS-NOW(9:2) ":" WS-NOW(11:2) ":" WS-NOW(13:2)
        DELIMITED BY SIZE INTO DB-TEST-ACCOUNT-UPDATED-AT
    END-STRING.

FIND-MAX-ID.
    MOVE 0 TO WS-MAX-ID
    MOVE 0 TO DB-TEST-ACCOUNT-ID
    START TABLE-FILE KEY IS NOT LESS THAN DB-TEST-ACCOUNT-ID
        INVALID KEY
            EXIT PARAGRAPH
    END-START
    PERFORM UNTIL EXIT
        READ TABLE-FILE NEXT RECORD
            AT END EXIT PERFORM
        END-READ
        MOVE DB-TEST-ACCOUNT-ID TO WS-MAX-ID
    END-PERFORM.

CURSOR-FIRST.
    *> TestAccount::orderBy('id')->cursor(): call "first", then "next"
    *> until MC-FOUND is "N"
    PERFORM OPEN-TABLE
    IF MC-ERROR NOT = SPACES
        EXIT PARAGRAPH
    END-IF
    MOVE 0 TO DB-TEST-ACCOUNT-ID
    START TABLE-FILE KEY IS NOT LESS THAN DB-TEST-ACCOUNT-ID
        INVALID KEY
            EXIT PARAGRAPH
    END-START
    PERFORM CURSOR-NEXT.

CURSOR-NEXT.
    IF WS-IS-OPEN = "N"
        EXIT PARAGRAPH
    END-IF
    READ TABLE-FILE NEXT RECORD
        AT END
            CONTINUE
        NOT AT END
            PERFORM FOUND-RECORD
    END-READ.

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
    *> OPEN OUTPUT creates the file, replacing any old one
    OPEN OUTPUT TABLE-FILE
    IF WS-FS NOT = "00"
        STRING "Could not create the test_accounts table (file status "
               WS-FS ")."
            DELIMITED BY SIZE INTO MC-ERROR
        END-STRING
        EXIT PARAGRAPH
    END-IF
    CLOSE TABLE-FILE.
END PROGRAM TestAccount.
