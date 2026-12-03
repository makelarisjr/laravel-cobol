*> ===============================================================
*> User: the model, stored in an indexed (ISAM) file.
*>   primary key     id     -> User::find($id)
*>   alternate key   email  -> User::where('email', $x)->first()
*>                             (a unique key, so duplicates are refused
*>                              by the file itself, like a unique index)
*> Called with a MODEL-CALL (see framework/copybooks/model.cpy):
*>   find, where, exists, create, update, delete, first/next/close,
*>   migrate, fresh, and get (one column of a row, for Auth.cbl)
*> Deleting a user deletes their API tokens too: ids are reused
*> here (the highest plus one), so a token left behind could one day
*> log in as a different user who was given the same id.
*> ===============================================================
IDENTIFICATION DIVISION.
PROGRAM-ID. User.
ENVIRONMENT DIVISION.
INPUT-OUTPUT SECTION.
FILE-CONTROL.
    SELECT USERS-TABLE ASSIGN TO DYNAMIC WS-TABLE-PATH
        ORGANIZATION INDEXED
        ACCESS MODE DYNAMIC
        RECORD KEY DB-USER-ID
        ALTERNATE RECORD KEY DB-USER-EMAIL
        FILE STATUS WS-FS.
DATA DIVISION.
FILE SECTION.
FD USERS-TABLE.
COPY "user.cpy" REPLACING LEADING ==USER-== BY ==DB-USER-==.
WORKING-STORAGE SECTION.
01 WS-FS                        PIC XX.
01 WS-IS-OPEN                   PIC X VALUE "N".
01 WS-DB-PATH                   PIC X(200).
01 WS-TABLE-PATH                PIC X(256).
*> The row a create or update was given, in the same layout
COPY "user.cpy" REPLACING LEADING ==USER-== BY ==NEW-USER-==.
01 WS-MAX-ID                    PIC 9(9).
01 WS-ID-EDIT                   PIC Z(8)9.
01 WS-NOW                       PIC X(21).
01 WS-ID-TEXT                   PIC X(256).
01 WS-ID-LEN                    PIC 9(4) COMP.
01 WS-VALUE-LEN                 PIC 9(4) COMP.
01 WS-FILE-INFO                 PIC X(16).
*> For $user->tokens()->delete()
COPY "model.cpy" REPLACING ==MODEL-CALL== BY ==TOKENS-CALL==
                           LEADING ==MC-== BY ==TC-==.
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
        WHEN "where"
        WHEN "exists"
            PERFORM FIND-WHERE
        WHEN "create"
            PERFORM CREATE-RECORD
        WHEN "update"
            PERFORM UPDATE-RECORD
        WHEN "delete"
            PERFORM DELETE-RECORD
        WHEN "get"
            PERFORM GET-COLUMN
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
           "/users.dat" DELIMITED BY SIZE
        INTO WS-TABLE-PATH
    END-STRING.

OPEN-TABLE.
    IF WS-IS-OPEN = "Y"
        EXIT PARAGRAPH
    END-IF
    OPEN I-O USERS-TABLE
    EVALUATE WS-FS
        WHEN "00"
            MOVE "Y" TO WS-IS-OPEN
        WHEN "35"
            MOVE "Table [users] does not exist. Run ./artisan migrate."
                TO MC-ERROR
        WHEN "39"
            MOVE "Table [users] has an older layout. Run ./artisan migrate:fresh."
                TO MC-ERROR
        WHEN OTHER
            STRING "Could not open the users table (file status "
                   WS-FS ")."
                DELIMITED BY SIZE INTO MC-ERROR
            END-STRING
    END-EVALUATE.

CLOSE-TABLE.
    IF WS-IS-OPEN = "Y"
        CLOSE USERS-TABLE
        MOVE "N" TO WS-IS-OPEN
    END-IF.

FIND-BY-ID.
    PERFORM OPEN-TABLE
    IF MC-ERROR NOT = SPACES
        EXIT PARAGRAPH
    END-IF
    *> Only 1 to 9 digits. Anything longer would be cut down to fit
    *> PIC 9(9), and /users/1000000001 would quietly become user 1.
    MOVE FUNCTION TRIM(MC-VALUE) TO WS-ID-TEXT
    MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-ID-TEXT TRAILING)) TO WS-ID-LEN
    IF WS-ID-LEN = 0 OR WS-ID-LEN > 9
        EXIT PARAGRAPH
    END-IF
    IF WS-ID-TEXT(1:WS-ID-LEN) IS NOT NUMERIC
        EXIT PARAGRAPH
    END-IF
    MOVE WS-ID-TEXT(1:WS-ID-LEN) TO DB-USER-ID
    READ USERS-TABLE KEY IS DB-USER-ID
        INVALID KEY
            CONTINUE
        NOT INVALID KEY
            PERFORM FOUND-RECORD
    END-READ.

FOUND-RECORD.
    MOVE "Y" TO MC-FOUND
    MOVE DB-USER-RECORD TO MC-RECORD
    MOVE DB-USER-ID TO WS-ID-EDIT
    MOVE FUNCTION TRIM(WS-ID-EDIT) TO MC-ID.

FIND-WHERE.
    EVALUATE MC-FIELD
        WHEN "id"
            PERFORM FIND-BY-ID
        WHEN "email"
            PERFORM OPEN-TABLE
            IF MC-ERROR NOT = SPACES
                EXIT PARAGRAPH
            END-IF
            MOVE FUNCTION LENGTH(FUNCTION TRIM(MC-VALUE TRAILING))
                TO WS-VALUE-LEN
            *> Longer than the column? Then it cannot be in it.
            IF WS-VALUE-LEN > LENGTH OF DB-USER-EMAIL
                EXIT PARAGRAPH
            END-IF
            MOVE MC-VALUE TO DB-USER-EMAIL
            READ USERS-TABLE KEY IS DB-USER-EMAIL
                INVALID KEY
                    CONTINUE
                NOT INVALID KEY
                    *> "exists" fills in MC-ID too, so unique:users,email,7
                    *> can tell user 7's own email from someone else's
                    PERFORM FOUND-RECORD
            END-READ
        WHEN OTHER
            *> No table scans: only keyed columns can be queried
            STRING "Column [" DELIMITED BY SIZE
                   MC-FIELD DELIMITED BY SPACE
                   "] is not a key of the users table." DELIMITED BY SIZE
                INTO MC-ERROR
            END-STRING
    END-EVALUATE.

CREATE-RECORD.
    PERFORM OPEN-TABLE
    IF MC-ERROR NOT = SPACES
        EXIT PARAGRAPH
    END-IF
    MOVE MC-RECORD TO NEW-USER-RECORD
    *> Auto-increment: the highest id so far, plus one
    PERFORM FIND-MAX-ID
    MOVE NEW-USER-RECORD TO DB-USER-RECORD
    COMPUTE DB-USER-ID = WS-MAX-ID + 1
    PERFORM TIMESTAMP-NOW
    MOVE DB-USER-UPDATED-AT TO DB-USER-CREATED-AT
    WRITE DB-USER-RECORD
        INVALID KEY
            IF WS-FS = "22"
                MOVE "Duplicate entry: that email is already in users."
                    TO MC-ERROR
            ELSE
                STRING "Could not write to users (file status "
                       WS-FS ")."
                    DELIMITED BY SIZE INTO MC-ERROR
                END-STRING
            END-IF
        NOT INVALID KEY
            PERFORM FOUND-RECORD
    END-WRITE.

UPDATE-RECORD.
    *> $user->update([...]): MC-VALUE is the id, MC-RECORD the new
    *> values. The id and created_at stay as they were.
    *> Keep the new values first: reading the row overwrites MC-RECORD
    MOVE MC-RECORD TO NEW-USER-RECORD
    PERFORM FIND-BY-ID
    IF MC-ERROR NOT = SPACES OR NOT MC-WAS-FOUND
        EXIT PARAGRAPH
    END-IF
    MOVE "N" TO MC-FOUND
    MOVE NEW-USER-NAME TO DB-USER-NAME
    MOVE NEW-USER-EMAIL TO DB-USER-EMAIL
    *> A blank password means "keep it": the users page edits a
    *> profile and never sees the hash
    IF NEW-USER-PASSWORD NOT = SPACES
        MOVE NEW-USER-PASSWORD TO DB-USER-PASSWORD
    END-IF
    MOVE NEW-USER-ROLE TO DB-USER-ROLE
    MOVE NEW-USER-NEWSLETTER TO DB-USER-NEWSLETTER
    MOVE NEW-USER-BIO TO DB-USER-BIO
    PERFORM TIMESTAMP-NOW
    REWRITE DB-USER-RECORD
        INVALID KEY
            IF WS-FS = "22"
                MOVE "Duplicate entry: that email is already in users."
                    TO MC-ERROR
            ELSE
                STRING "Could not update users (file status "
                       WS-FS ")."
                    DELIMITED BY SIZE INTO MC-ERROR
                END-STRING
            END-IF
        NOT INVALID KEY
            PERFORM FOUND-RECORD
    END-REWRITE.

DELETE-RECORD.
    *> $user->delete(): MC-FOUND says whether there was one to delete
    PERFORM FIND-BY-ID
    IF MC-ERROR NOT = SPACES OR NOT MC-WAS-FOUND
        EXIT PARAGRAPH
    END-IF
    *> Their tokens first: if those cannot go, neither does the user
    INITIALIZE TOKENS-CALL
    MOVE "deleteWhere" TO TC-OP
    MOVE "tokenable_id" TO TC-FIELD
    MOVE MC-ID TO TC-VALUE
    CALL "PersonalAccessToken" USING TOKENS-CALL
    IF TC-ERROR NOT = SPACES
        MOVE "N" TO MC-FOUND
        MOVE TC-ERROR TO MC-ERROR
        EXIT PARAGRAPH
    END-IF
    DELETE USERS-TABLE RECORD
        INVALID KEY
            MOVE "N" TO MC-FOUND
            STRING "Could not delete from users (file status "
                   WS-FS ")."
                DELIMITED BY SIZE INTO MC-ERROR
            END-STRING
    END-DELETE.

GET-COLUMN.
    *> $user->email: MC-RECORD is a row, MC-FIELD a column name,
    *> MC-VALUE gets its value. No file access.
    MOVE MC-RECORD TO NEW-USER-RECORD
    MOVE SPACES TO MC-VALUE
    MOVE "Y" TO MC-FOUND
    EVALUATE MC-FIELD
        WHEN "id"
            MOVE NEW-USER-ID TO WS-ID-EDIT
            MOVE FUNCTION TRIM(WS-ID-EDIT) TO MC-VALUE
        WHEN "name"
            MOVE NEW-USER-NAME TO MC-VALUE
        WHEN "email"
            MOVE NEW-USER-EMAIL TO MC-VALUE
        WHEN "password"
            MOVE NEW-USER-PASSWORD TO MC-VALUE
        WHEN "role"
            MOVE NEW-USER-ROLE TO MC-VALUE
        WHEN "newsletter"
            MOVE NEW-USER-NEWSLETTER TO MC-VALUE
        WHEN "bio"
            MOVE NEW-USER-BIO TO MC-VALUE
        WHEN "created_at"
            MOVE NEW-USER-CREATED-AT TO MC-VALUE
        WHEN "updated_at"
            MOVE NEW-USER-UPDATED-AT TO MC-VALUE
        WHEN OTHER
            MOVE "N" TO MC-FOUND
            STRING "Column [" DELIMITED BY SIZE
                   MC-FIELD DELIMITED BY SPACE
                   "] is not in the users table." DELIMITED BY SIZE
                INTO MC-ERROR
            END-STRING
    END-EVALUATE.

TIMESTAMP-NOW.
    MOVE FUNCTION CURRENT-DATE TO WS-NOW
    MOVE SPACES TO DB-USER-UPDATED-AT
    STRING WS-NOW(1:4) "-" WS-NOW(5:2) "-" WS-NOW(7:2) " "
           WS-NOW(9:2) ":" WS-NOW(11:2) ":" WS-NOW(13:2)
        DELIMITED BY SIZE INTO DB-USER-UPDATED-AT
    END-STRING.

FIND-MAX-ID.
    MOVE 0 TO WS-MAX-ID
    MOVE 0 TO DB-USER-ID
    START USERS-TABLE KEY IS NOT LESS THAN DB-USER-ID
        INVALID KEY
            EXIT PARAGRAPH
    END-START
    PERFORM UNTIL EXIT
        READ USERS-TABLE NEXT RECORD
            AT END EXIT PERFORM
        END-READ
        MOVE DB-USER-ID TO WS-MAX-ID
    END-PERFORM.

CURSOR-FIRST.
    *> User::orderBy('id')->cursor(): call "first", then "next" until
    *> MC-FOUND is "N"
    PERFORM OPEN-TABLE
    IF MC-ERROR NOT = SPACES
        EXIT PARAGRAPH
    END-IF
    MOVE 0 TO DB-USER-ID
    START USERS-TABLE KEY IS NOT LESS THAN DB-USER-ID
        INVALID KEY
            EXIT PARAGRAPH
    END-START
    PERFORM CURSOR-NEXT.

CURSOR-NEXT.
    IF WS-IS-OPEN = "N"
        EXIT PARAGRAPH
    END-IF
    READ USERS-TABLE NEXT RECORD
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
    OPEN OUTPUT USERS-TABLE
    IF WS-FS NOT = "00"
        STRING "Could not create the users table (file status "
               WS-FS ")."
            DELIMITED BY SIZE INTO MC-ERROR
        END-STRING
        EXIT PARAGRAPH
    END-IF
    CLOSE USERS-TABLE.
END PROGRAM User.
