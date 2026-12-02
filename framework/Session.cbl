*> ===============================================================
*> Session.cbl: Laravel's "file" session driver.
*>   StartSession      the middleware: load the session on the way
*>                     in, save it and send the cookie on the way out
*>   SessionStart      load the session the cookie names, or begin one
*>   SessionSave       write it to storage/framework/sessions/<id>
*>   SessionGet        session('key')
*>   SessionPut        session(['key' => 'value'])
*>   SessionFlash      session()->flash('key', 'value'): this request
*>                     and the next one only
*>   SessionForget     session()->forget('key')
*>   SessionRegenerate session()->regenerate(): a new id, same data
*>   SessionInvalidate session()->invalidate(): no data, a new id
*>   SessionRegenerateToken  session()->regenerateToken()
*>   SessionDestroy    delete it entirely and end it (tests use this)
*>   RandomHex         40 hex characters from /dev/urandom
*>
*> The cookie carries only the session id. The data stays on the
*> server, one file per session, fixed 305-byte records.
*> ===============================================================

IDENTIFICATION DIVISION.
PROGRAM-ID. StartSession.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "session.cpy".
01 WS-URL                       PIC X(2400).
01 WS-URL-LEN                   PIC 9(8) COMP.
LINKAGE SECTION.
COPY "request.cpy".
COPY "response.cpy".
01 L-PHASE                      PIC X(8).
PROCEDURE DIVISION USING HTTP-REQUEST HTTP-RESPONSE L-PHASE.
    EVALUATE L-PHASE
        WHEN "before"
            CALL "SessionStart" USING HTTP-REQUEST
            IF RETURN-CODE NOT = 0
                *> Without a secure random source there is no safe
                *> session id or CSRF token: refuse rather than guess
                CALL "Abort" USING HTTP-RESPONSE "500"
                    "Could not start the session: /dev/urandom is not readable."
                MOVE "Y" TO RES-HALTED
            END-IF
        WHEN "after"
            IF REQ-METHOD = "GET"
                PERFORM REMEMBER-URL
            END-IF
            CALL "SessionSave" USING HTTP-RESPONSE
            EVALUATE RETURN-CODE
                WHEN 0
                    CONTINUE
                WHEN 2
                    INITIALIZE HTTP-RESPONSE
                    CALL "Abort" USING HTTP-RESPONSE "500"
                        "The session is full (96 values). Nothing was saved."
                WHEN OTHER
                    INITIALIZE HTTP-RESPONSE
                    CALL "Abort" USING HTTP-RESPONSE "500"
                        "Could not write the session file. Is the session directory writable?"
            END-EVALUATE
    END-EVALUATE
    MOVE 0 TO RETURN-CODE
    GOBACK.

REMEMBER-URL.
    *> url()->previous(), for redirect()->back(). Only a local path,
    *> and only if it fits whole: a cut-off URL would be a wrong one.
    MOVE SPACES TO WS-URL
    IF REQ-QUERY = SPACES
        MOVE REQ-PATH TO WS-URL
    ELSE
        STRING FUNCTION TRIM(REQ-PATH) "?" FUNCTION TRIM(REQ-QUERY)
            DELIMITED BY SIZE INTO WS-URL
        END-STRING
    END-IF
    MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-URL TRAILING)) TO WS-URL-LEN
    IF WS-URL-LEN > 0 AND WS-URL-LEN <= LENGTH OF SS-VAL(1)
        IF WS-URL(1:1) = "/" AND WS-URL(2:1) NOT = "/"
                             AND WS-URL(2:1) NOT = "\"
            CALL "SessionPut" USING "_previous.url" WS-URL(1:WS-URL-LEN)
        END-IF
    END-IF.
END PROGRAM StartSession.


IDENTIFICATION DIVISION.
PROGRAM-ID. SessionStart.
ENVIRONMENT DIVISION.
CONFIGURATION SECTION.
SPECIAL-NAMES.
    CLASS LOWER-HEX IS "0" THRU "9" "a" THRU "f".
INPUT-OUTPUT SECTION.
FILE-CONTROL.
    SELECT SESSION-FILE ASSIGN TO DYNAMIC WS-FILE-PATH
        ORGANIZATION SEQUENTIAL
        FILE STATUS WS-FS.
DATA DIVISION.
FILE SECTION.
FD SESSION-FILE.
01 SESSION-RECORD               PIC X(305).
WORKING-STORAGE SECTION.
COPY "session.cpy".
01 WS-FS                        PIC XX.
01 WS-FILE-PATH                 PIC X(512).
01 WS-COOKIE-NAME               PIC X(64).
01 WS-NEEDLE                    PIC X(65).
01 WS-NEEDLE-LEN                PIC 9(4) COMP.
01 WS-COOKIES-LEN               PIC 9(4) COMP.
01 WS-CANDIDATE                 PIC X(64).
01 WS-CANDIDATE-LEN             PIC 9(4) COMP.
01 WS-LOADED                    PIC X.
01 WS-ENV-VALUE                 PIC X(256).
01 WS-LIFETIME                  PIC 9(9).
01 WS-NOW                       PIC 9(12).
01 WS-LAST                      PIC 9(12).
01 WS-VALUE                     PIC X(256).
01 P                            PIC 9(4) COMP.
01 I                            PIC 9(4) COMP.
LINKAGE SECTION.
COPY "request.cpy".
PROCEDURE DIVISION USING HTTP-REQUEST.
    INITIALIZE SESSION-STORE
    MOVE "N" TO SS-ACTIVE SS-FULL
    MOVE "N" TO WS-LOADED
    PERFORM COOKIE-SESSION-ID
    IF WS-CANDIDATE-LEN = 40
        PERFORM LOAD-SESSION
    END-IF
    IF WS-LOADED = "Y"
        PERFORM EXPIRE-IF-IDLE
    END-IF
    IF WS-LOADED = "N"
        *> A new id, never the one the browser offered: a session
        *> starts on the server, so nobody can plant an id for someone
        CALL "RandomHex" USING SS-ID
        IF RETURN-CODE NOT = 0
            GOBACK
        END-IF
    END-IF
    *> Last request's flash data becomes "old": readable now, then gone
    PERFORM VARYING I FROM 1 BY 1 UNTIL I > SS-COUNT
        IF SS-KIND(I) = "N"
            MOVE "O" TO SS-KIND(I)
        END-IF
    END-PERFORM
    MOVE "Y" TO SS-ACTIVE
    *> The CSRF token lives as long as the session
    CALL "SessionGet" USING "_token" WS-VALUE
    IF WS-VALUE = SPACES
        CALL "RandomHex" USING WS-VALUE(1:40)
        IF RETURN-CODE NOT = 0
            MOVE "N" TO SS-ACTIVE
            GOBACK
        END-IF
        CALL "SessionPut" USING "_token" WS-VALUE(1:40)
    END-IF
    MOVE 0 TO RETURN-CODE
    GOBACK.

COOKIE-SESSION-ID.
    *> Find "<name>=" at the start of the header or after "; "
    MOVE 0 TO WS-CANDIDATE-LEN
    MOVE SPACES TO WS-CANDIDATE
    CALL "Env" USING "SESSION_COOKIE" "laravel_cobol_session"
        WS-COOKIE-NAME
    MOVE SPACES TO WS-NEEDLE
    STRING FUNCTION TRIM(WS-COOKIE-NAME) "=" DELIMITED BY SIZE
        INTO WS-NEEDLE
    END-STRING
    MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-NEEDLE TRAILING))
        TO WS-NEEDLE-LEN
    MOVE FUNCTION LENGTH(FUNCTION TRIM(REQ-COOKIES TRAILING))
        TO WS-COOKIES-LEN
    IF WS-COOKIES-LEN <= WS-NEEDLE-LEN
        EXIT PARAGRAPH
    END-IF
    PERFORM VARYING P FROM 1 BY 1
            UNTIL P > WS-COOKIES-LEN - WS-NEEDLE-LEN
        IF REQ-COOKIES(P:WS-NEEDLE-LEN) = WS-NEEDLE(1:WS-NEEDLE-LEN)
            IF P = 1
                PERFORM TAKE-CANDIDATE
                EXIT PERFORM
            END-IF
            IF REQ-COOKIES(P - 1:1) = ";" OR REQ-COOKIES(P - 1:1) = " "
                PERFORM TAKE-CANDIDATE
                EXIT PERFORM
            END-IF
        END-IF
    END-PERFORM.

TAKE-CANDIDATE.
    *> The value runs to the next ";" (or the end of the header)
    ADD WS-NEEDLE-LEN TO P
    PERFORM UNTIL P > WS-COOKIES-LEN
                  OR REQ-COOKIES(P:1) = ";"
                  OR REQ-COOKIES(P:1) = " "
        IF WS-CANDIDATE-LEN < LENGTH OF WS-CANDIDATE
            ADD 1 TO WS-CANDIDATE-LEN
            MOVE REQ-COOKIES(P:1) TO WS-CANDIDATE(WS-CANDIDATE-LEN:1)
        ELSE
            *> Far too long to be one of our ids
            MOVE 0 TO WS-CANDIDATE-LEN
            EXIT PERFORM
        END-IF
        ADD 1 TO P
    END-PERFORM
    *> Our ids are exactly 40 lowercase hex characters. Anything else
    *> (say "../../.env") never gets near a file name.
    IF WS-CANDIDATE-LEN = 40
        IF WS-CANDIDATE(1:40) IS NOT LOWER-HEX
            MOVE 0 TO WS-CANDIDATE-LEN
        END-IF
    ELSE
        MOVE 0 TO WS-CANDIDATE-LEN
    END-IF.

LOAD-SESSION.
    MOVE WS-CANDIDATE(1:40) TO SS-ID
    CALL "SessionPath" USING SS-ID WS-FILE-PATH
    OPEN INPUT SESSION-FILE
    IF WS-FS NOT = "00"
        *> No such session (expired and deleted, or never ours)
        MOVE SPACES TO SS-ID
        EXIT PARAGRAPH
    END-IF
    PERFORM UNTIL EXIT
        READ SESSION-FILE
            AT END EXIT PERFORM
        END-READ
        IF WS-FS NOT = "00" OR SS-COUNT >= 96
            EXIT PERFORM
        END-IF
        ADD 1 TO SS-COUNT
        MOVE SESSION-RECORD TO SS-ENTRY(SS-COUNT)
    END-PERFORM
    CLOSE SESSION-FILE
    MOVE "Y" TO WS-LOADED.

EXPIRE-IF-IDLE.
    *> SESSION_LIFETIME minutes (default 120) since the last request
    CALL "Env" USING "SESSION_LIFETIME" "120" WS-ENV-VALUE
    MOVE 120 TO WS-LIFETIME
    IF FUNCTION TEST-NUMVAL(WS-ENV-VALUE) = 0
        MOVE FUNCTION NUMVAL(WS-ENV-VALUE) TO WS-LIFETIME
    END-IF
    CALL "SessionClock" USING WS-NOW
    MOVE 0 TO WS-LAST
    PERFORM VARYING I FROM 1 BY 1 UNTIL I > SS-COUNT
        IF SS-KEY(I) = "_last_activity"
            IF FUNCTION TEST-NUMVAL(SS-VAL(I)) = 0
                MOVE FUNCTION NUMVAL(SS-VAL(I)) TO WS-LAST
            END-IF
        END-IF
    END-PERFORM
    IF WS-NOW - WS-LAST > WS-LIFETIME * 60
        CALL "CBL_DELETE_FILE" USING WS-FILE-PATH
        INITIALIZE SESSION-STORE
        MOVE "N" TO SS-ACTIVE SS-FULL
        MOVE "N" TO WS-LOADED
    END-IF.
END PROGRAM SessionStart.


IDENTIFICATION DIVISION.
PROGRAM-ID. SessionSave.
ENVIRONMENT DIVISION.
INPUT-OUTPUT SECTION.
FILE-CONTROL.
    SELECT SESSION-FILE ASSIGN TO DYNAMIC WS-FILE-PATH
        ORGANIZATION SEQUENTIAL
        FILE STATUS WS-FS.
DATA DIVISION.
FILE SECTION.
FD SESSION-FILE.
01 SESSION-RECORD               PIC X(305).
WORKING-STORAGE SECTION.
COPY "session.cpy".
01 WS-FS                        PIC XX.
01 WS-FILE-PATH                 PIC X(512).
01 WS-NOW                       PIC 9(12).
01 WS-COOKIE-NAME               PIC X(64).
01 WS-COOKIE                    PIC X(256).
01 WS-ENV-VALUE                 PIC X(256).
01 WS-LIFETIME                  PIC 9(9).
01 WS-MAX-AGE                   PIC Z(10)9.
01 I                            PIC 9(4) COMP.
01 J                            PIC 9(4) COMP.
LINKAGE SECTION.
COPY "response.cpy".
PROCEDURE DIVISION USING HTTP-RESPONSE.
    IF SS-ACTIVE NOT = "Y"
        MOVE 0 TO RETURN-CODE
        GOBACK
    END-IF
    *> Flash data the previous request left has now been seen: drop it
    MOVE 0 TO J
    PERFORM VARYING I FROM 1 BY 1 UNTIL I > SS-COUNT
        IF SS-KIND(I) NOT = "O"
            ADD 1 TO J
            IF J NOT = I
                MOVE SS-ENTRY(I) TO SS-ENTRY(J)
            END-IF
        END-IF
    END-PERFORM
    MOVE J TO SS-COUNT
    CALL "SessionClock" USING WS-NOW
    CALL "SessionPut" USING "_last_activity" WS-NOW
    *> Saved (or failed): either way this request is done with it
    MOVE "N" TO SS-ACTIVE
    IF SS-FULL = "Y"
        MOVE 2 TO RETURN-CODE
        GOBACK
    END-IF

    CALL "SessionPath" USING SS-ID WS-FILE-PATH
    OPEN OUTPUT SESSION-FILE
    IF WS-FS NOT = "00"
        MOVE 1 TO RETURN-CODE
        GOBACK
    END-IF
    PERFORM VARYING I FROM 1 BY 1 UNTIL I > SS-COUNT
        MOVE SS-ENTRY(I) TO SESSION-RECORD
        WRITE SESSION-RECORD
    END-PERFORM
    CLOSE SESSION-FILE

    *> laravel_cobol_session=<id>: HttpOnly keeps it from scripts,
    *> SameSite=Lax keeps it off cross-site form posts
    CALL "Env" USING "SESSION_COOKIE" "laravel_cobol_session"
        WS-COOKIE-NAME
    CALL "Env" USING "SESSION_LIFETIME" "120" WS-ENV-VALUE
    MOVE 120 TO WS-LIFETIME
    IF FUNCTION TEST-NUMVAL(WS-ENV-VALUE) = 0
        MOVE FUNCTION NUMVAL(WS-ENV-VALUE) TO WS-LIFETIME
    END-IF
    COMPUTE WS-MAX-AGE = WS-LIFETIME * 60
    MOVE SPACES TO WS-COOKIE
    STRING FUNCTION TRIM(WS-COOKIE-NAME) "=" SS-ID
           "; Path=/; Max-Age=" FUNCTION TRIM(WS-MAX-AGE)
           "; HttpOnly; SameSite=Lax"
        DELIMITED BY SIZE INTO WS-COOKIE
    END-STRING
    CALL "ResponseHeader" USING HTTP-RESPONSE "Set-Cookie" WS-COOKIE
    MOVE 0 TO RETURN-CODE
    GOBACK.
END PROGRAM SessionSave.


IDENTIFICATION DIVISION.
PROGRAM-ID. SessionPath.
DATA DIVISION.
WORKING-STORAGE SECTION.
01 WS-DIR                       PIC X(256).
LINKAGE SECTION.
01 L-ID                         PIC X(40).
01 L-PATH                       PIC X(512).
PROCEDURE DIVISION USING L-ID L-PATH.
    *> SESSION_PATH: the tests point it at storage/testing
    CALL "Env" USING "SESSION_PATH" "storage/framework/sessions" WS-DIR
    MOVE SPACES TO L-PATH
    STRING FUNCTION TRIM(WS-DIR) "/" L-ID DELIMITED BY SIZE INTO L-PATH
    END-STRING
    GOBACK.
END PROGRAM SessionPath.


IDENTIFICATION DIVISION.
PROGRAM-ID. SessionClock.
DATA DIVISION.
WORKING-STORAGE SECTION.
01 WS-NOW                       PIC X(21).
LINKAGE SECTION.
01 L-SECONDS                    PIC 9(12).
PROCEDURE DIVISION USING L-SECONDS.
    *> Seconds since 1601-01-01, local time: only ever compared with
    *> itself, to measure how long a session has been idle
    MOVE FUNCTION CURRENT-DATE TO WS-NOW
    COMPUTE L-SECONDS =
        FUNCTION INTEGER-OF-DATE(FUNCTION NUMVAL(WS-NOW(1:8))) * 86400
        + FUNCTION NUMVAL(WS-NOW(9:2)) * 3600
        + FUNCTION NUMVAL(WS-NOW(11:2)) * 60
        + FUNCTION NUMVAL(WS-NOW(13:2))
    GOBACK.
END PROGRAM SessionClock.


IDENTIFICATION DIVISION.
PROGRAM-ID. SessionGet.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "session.cpy".
01 I                            PIC 9(4) COMP.
LINKAGE SECTION.
01 L-KEY                        PIC X ANY LENGTH.
01 L-VALUE                      PIC X ANY LENGTH.
PROCEDURE DIVISION USING L-KEY L-VALUE.
    MOVE SPACES TO L-VALUE
    IF SS-ACTIVE NOT = "Y"
        GOBACK
    END-IF
    PERFORM VARYING I FROM 1 BY 1 UNTIL I > SS-COUNT
        IF SS-KEY(I) = L-KEY
            MOVE SS-VAL(I) TO L-VALUE
            EXIT PERFORM
        END-IF
    END-PERFORM
    GOBACK.
END PROGRAM SessionGet.


IDENTIFICATION DIVISION.
PROGRAM-ID. SessionPut.
DATA DIVISION.
LINKAGE SECTION.
01 L-KEY                        PIC X ANY LENGTH.
01 L-VALUE                      PIC X ANY LENGTH.
PROCEDURE DIVISION USING L-KEY L-VALUE.
    CALL "SessionStore" USING L-KEY L-VALUE "P"
    GOBACK.
END PROGRAM SessionPut.


IDENTIFICATION DIVISION.
PROGRAM-ID. SessionFlash.
DATA DIVISION.
LINKAGE SECTION.
01 L-KEY                        PIC X ANY LENGTH.
01 L-VALUE                      PIC X ANY LENGTH.
PROCEDURE DIVISION USING L-KEY L-VALUE.
    CALL "SessionStore" USING L-KEY L-VALUE "N"
    GOBACK.
END PROGRAM SessionFlash.


IDENTIFICATION DIVISION.
PROGRAM-ID. SessionStore.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "session.cpy".
01 I                            PIC 9(4) COMP.
LINKAGE SECTION.
01 L-KEY                        PIC X ANY LENGTH.
01 L-VALUE                      PIC X ANY LENGTH.
01 L-KIND                       PIC X.
PROCEDURE DIVISION USING L-KEY L-VALUE L-KIND.
    IF SS-ACTIVE NOT = "Y"
        GOBACK
    END-IF
    *> A value that does not fit would come back cut off: refuse it
    IF FUNCTION LENGTH(FUNCTION TRIM(L-VALUE TRAILING))
            > LENGTH OF SS-VAL(1)
       OR FUNCTION LENGTH(FUNCTION TRIM(L-KEY TRAILING))
            > LENGTH OF SS-KEY(1)
        MOVE "Y" TO SS-FULL
        GOBACK
    END-IF
    PERFORM VARYING I FROM 1 BY 1 UNTIL I > SS-COUNT
        IF SS-KEY(I) = L-KEY
            EXIT PERFORM
        END-IF
    END-PERFORM
    IF I > SS-COUNT
        IF SS-COUNT >= 96
            MOVE "Y" TO SS-FULL
            GOBACK
        END-IF
        ADD 1 TO SS-COUNT
        MOVE SS-COUNT TO I
        MOVE L-KEY TO SS-KEY(I)
    END-IF
    MOVE L-KIND TO SS-KIND(I)
    MOVE L-VALUE TO SS-VAL(I)
    GOBACK.
END PROGRAM SessionStore.


IDENTIFICATION DIVISION.
PROGRAM-ID. SessionForget.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "session.cpy".
01 I                            PIC 9(4) COMP.
LINKAGE SECTION.
01 L-KEY                        PIC X ANY LENGTH.
PROCEDURE DIVISION USING L-KEY.
    PERFORM VARYING I FROM 1 BY 1 UNTIL I > SS-COUNT
        IF SS-KEY(I) = L-KEY
            PERFORM UNTIL I >= SS-COUNT
                MOVE SS-ENTRY(I + 1) TO SS-ENTRY(I)
                ADD 1 TO I
            END-PERFORM
            SUBTRACT 1 FROM SS-COUNT
            EXIT PERFORM
        END-IF
    END-PERFORM
    GOBACK.
END PROGRAM SessionForget.


IDENTIFICATION DIVISION.
PROGRAM-ID. SessionRegenerate.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "session.cpy".
01 WS-NEW-ID                    PIC X(40).
01 WS-FILE-PATH                 PIC X(512).
PROCEDURE DIVISION.
    *> $request->session()->regenerate(): the same data under a new
    *> id, so an id someone saw (or planted) before login is worthless
    *> after it. The old file goes now; the new one is written when
    *> the response goes out, with a cookie naming it.
    IF SS-ACTIVE NOT = "Y"
        MOVE 1 TO RETURN-CODE
        GOBACK
    END-IF
    CALL "RandomHex" USING WS-NEW-ID
    IF RETURN-CODE NOT = 0
        GOBACK
    END-IF
    IF SS-ID NOT = SPACES
        CALL "SessionPath" USING SS-ID WS-FILE-PATH
        CALL "CBL_DELETE_FILE" USING WS-FILE-PATH
    END-IF
    MOVE WS-NEW-ID TO SS-ID
    MOVE 0 TO RETURN-CODE
    GOBACK.
END PROGRAM SessionRegenerate.


IDENTIFICATION DIVISION.
PROGRAM-ID. SessionInvalidate.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "session.cpy".
PROCEDURE DIVISION.
    *> $request->session()->invalidate(): forget everything, CSRF token
    *> included, and carry on under a new id
    IF SS-ACTIVE NOT = "Y"
        MOVE 1 TO RETURN-CODE
        GOBACK
    END-IF
    MOVE 0 TO SS-COUNT
    MOVE "N" TO SS-FULL
    CALL "SessionRegenerate"
    GOBACK.
END PROGRAM SessionInvalidate.


IDENTIFICATION DIVISION.
PROGRAM-ID. SessionRegenerateToken.
DATA DIVISION.
WORKING-STORAGE SECTION.
01 WS-TOKEN                     PIC X(40).
PROCEDURE DIVISION.
    *> $request->session()->regenerateToken(): forms rendered before
    *> this point stop working (419), as they should after a logout
    CALL "RandomHex" USING WS-TOKEN
    IF RETURN-CODE NOT = 0
        GOBACK
    END-IF
    CALL "SessionPut" USING "_token" WS-TOKEN
    MOVE 0 TO RETURN-CODE
    GOBACK.
END PROGRAM SessionRegenerateToken.


IDENTIFICATION DIVISION.
PROGRAM-ID. SessionDestroy.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "session.cpy".
01 WS-FILE-PATH                 PIC X(512).
PROCEDURE DIVISION.
    IF SS-ID NOT = SPACES
        CALL "SessionPath" USING SS-ID WS-FILE-PATH
        CALL "CBL_DELETE_FILE" USING WS-FILE-PATH
    END-IF
    INITIALIZE SESSION-STORE
    MOVE "N" TO SS-ACTIVE SS-FULL
    MOVE 0 TO RETURN-CODE
    GOBACK.
END PROGRAM SessionDestroy.


IDENTIFICATION DIVISION.
PROGRAM-ID. RandomHex.
ENVIRONMENT DIVISION.
INPUT-OUTPUT SECTION.
FILE-CONTROL.
    SELECT RANDOM-SOURCE ASSIGN TO "/dev/urandom"
        ORGANIZATION SEQUENTIAL
        FILE STATUS WS-FS.
DATA DIVISION.
FILE SECTION.
FD RANDOM-SOURCE.
01 RANDOM-BYTES                 PIC X(20).
WORKING-STORAGE SECTION.
01 WS-FS                        PIC XX.
01 WS-HEX-DIGITS                PIC X(16) VALUE "0123456789abcdef".
01 WS-BYTE                      PIC 9(3) COMP.
01 WS-HIGH                      PIC 9(3) COMP.
01 WS-LOW                       PIC 9(3) COMP.
01 I                            PIC 9(4) COMP.
LINKAGE SECTION.
01 L-HEX                        PIC X(40).
PROCEDURE DIVISION USING L-HEX.
    *> 20 bytes (160 bits) from the kernel's CSPRNG, like Str::random(40)
    MOVE SPACES TO L-HEX
    OPEN INPUT RANDOM-SOURCE
    IF WS-FS NOT = "00"
        MOVE 1 TO RETURN-CODE
        GOBACK
    END-IF
    READ RANDOM-SOURCE
    IF WS-FS NOT = "00"
        CLOSE RANDOM-SOURCE
        MOVE 1 TO RETURN-CODE
        GOBACK
    END-IF
    CLOSE RANDOM-SOURCE
    PERFORM VARYING I FROM 1 BY 1 UNTIL I > 20
        COMPUTE WS-BYTE = FUNCTION ORD(RANDOM-BYTES(I:1)) - 1
        DIVIDE WS-BYTE BY 16 GIVING WS-HIGH REMAINDER WS-LOW
        MOVE WS-HEX-DIGITS(WS-HIGH + 1:1) TO L-HEX(I * 2 - 1:1)
        MOVE WS-HEX-DIGITS(WS-LOW + 1:1) TO L-HEX(I * 2:1)
    END-PERFORM
    MOVE 0 TO RETURN-CODE
    GOBACK.
END PROGRAM RandomHex.
