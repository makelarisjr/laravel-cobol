*> ===============================================================
*> RateLimiter.cbl: Laravel's RateLimiter facade, and the "throttle"
*> middleware (ThrottleRequests) built on it.
*>   RateLimiterHit              RateLimiter::hit($key, $decaySeconds)
*>   RateLimiterTooManyAttempts  RateLimiter::tooManyAttempts($key, $max)
*>   RateLimiterAttempts         RateLimiter::attempts($key)
*>   RateLimiterRemaining        RateLimiter::remaining($key, $max)
*>   RateLimiterAvailableIn      RateLimiter::availableIn($key)
*>   RateLimiterClear            RateLimiter::clear($key)
*>   ThrottleRequests            the "throttle" middleware
*>
*> A key counts hits in a window that opens with its first hit and
*> lasts the decay time; after that the key starts again from zero.
*> Numbers go in as text ("60") and come back as PIC 9(9).
*>
*> The counts live in the cache, RateLimiterStore: one small file per
*> key in storage/framework/cache (CACHE_PATH), or, with
*> CACHE_STORE=array, a table in memory that lasts as long as the
*> process, which is what the tests use.
*> ===============================================================

IDENTIFICATION DIVISION.
PROGRAM-ID. RateLimiterStore.
ENVIRONMENT DIVISION.
CONFIGURATION SECTION.
SPECIAL-NAMES.
    CALL-CONVENTION 8 IS STATIC-LINK.
INPUT-OUTPUT SECTION.
FILE-CONTROL.
    SELECT CACHE-FILE ASSIGN TO DYNAMIC WS-FILE-PATH
        ORGANIZATION SEQUENTIAL
        FILE STATUS WS-FS.
DATA DIVISION.
FILE SECTION.
FD CACHE-FILE.
01 CACHE-RECORD.
    05 CR-ATTEMPTS              PIC 9(9).
    05 CR-RESET-AT              PIC 9(12).
WORKING-STORAGE SECTION.
01 WS-FS                        PIC XX.
01 WS-STORE                     PIC X(16).
01 WS-DIR                       PIC X(256).
01 WS-TARGET                    PIC X(512).
01 WS-FILE-PATH                 PIC X(512).
01 WS-RANDOM                    PIC X(40).
01 WS-NOW                       PIC 9(12).
01 WS-HASH                      PIC X(40).
01 WS-DIGEST                    PIC X(20).
01 WS-DIGEST-LEN                USAGE BINARY-DOUBLE UNSIGNED VALUE 20.
01 WS-HEX                       PIC X(41).
01 WS-HEX-LEN                   USAGE BINARY-DOUBLE UNSIGNED VALUE 41.
01 WS-KEY-LEN                   USAGE BINARY-DOUBLE UNSIGNED.
01 WS-NO-KEY                    USAGE POINTER VALUE NULL.
01 WS-NO-KEY-LEN                USAGE BINARY-DOUBLE UNSIGNED VALUE 0.
01 WS-RESULT                    USAGE BINARY-LONG.
01 WS-HEX-POINTER               USAGE POINTER.
*> CACHE_STORE=array
01 WS-SLOTS.
    05 WS-SLOT OCCURS 64 TIMES.
        10 WS-SLOT-HASH         PIC X(40).
        10 WS-SLOT-ATTEMPTS     PIC 9(9).
        10 WS-SLOT-RESET-AT     PIC 9(12).
01 WS-SLOT-AT                   PIC 9(4) COMP.
01 I                            PIC 9(4) COMP.
LINKAGE SECTION.
01 L-OP                         PIC X ANY LENGTH.
01 L-KEY                        PIC X ANY LENGTH.
01 L-ATTEMPTS                   PIC 9(9).
01 L-RESET-AT                   PIC 9(12).
PROCEDURE DIVISION USING L-OP L-KEY L-ATTEMPTS L-RESET-AT.
    *> "get": the key's attempts and when its window ends (both 0 if
    *> it has none, or it is over). "put", "forget", and "flush" to
    *> empty the array store. RETURN-CODE 1: the file was not written.
    IF L-OP = "flush"
        INITIALIZE WS-SLOTS
        MOVE 0 TO RETURN-CODE
        GOBACK
    END-IF
    PERFORM HASH-KEY
    CALL "Clock" USING "now" WS-NOW
    MOVE 0 TO RETURN-CODE
    CALL "Env" USING "CACHE_STORE" "file" WS-STORE
    IF WS-STORE = "array"
        EVALUATE L-OP
            WHEN "get"    PERFORM ARRAY-GET
            WHEN "put"    PERFORM ARRAY-PUT
            WHEN "forget" PERFORM ARRAY-FORGET
        END-EVALUATE
    ELSE
        CALL "Env" USING "CACHE_PATH" "storage/framework/cache" WS-DIR
        MOVE SPACES TO WS-TARGET
        STRING FUNCTION TRIM(WS-DIR) "/" WS-HASH
            DELIMITED BY SIZE INTO WS-TARGET
        END-STRING
        EVALUATE L-OP
            WHEN "get"
                PERFORM FILE-GET
                MOVE 0 TO RETURN-CODE
            WHEN "put"
                PERFORM FILE-PUT
            WHEN "forget"
                CALL "CBL_DELETE_FILE" USING WS-TARGET
                MOVE 0 TO RETURN-CODE
        END-EVALUATE
    END-IF
    GOBACK.

HASH-KEY.
    *> Keys hold emails and addresses, so a file is named after a
    *> hash of its key, never the key (Laravel uses sha1): BLAKE2b,
    *> 160 bits, from libsodium, as 40 hex digits
    CALL "HashInit"
    MOVE FUNCTION LENGTH(FUNCTION TRIM(L-KEY TRAILING)) TO WS-KEY-LEN
    CALL STATIC-LINK "crypto_generichash" USING
        BY REFERENCE WS-DIGEST
        BY VALUE WS-DIGEST-LEN
        BY REFERENCE L-KEY
        BY VALUE WS-KEY-LEN WS-NO-KEY WS-NO-KEY-LEN
        RETURNING WS-RESULT
    CALL STATIC-LINK "sodium_bin2hex" USING
        BY REFERENCE WS-HEX
        BY VALUE WS-HEX-LEN
        BY REFERENCE WS-DIGEST
        BY VALUE WS-DIGEST-LEN
        RETURNING WS-HEX-POINTER
    MOVE WS-HEX(1:40) TO WS-HASH.

FILE-GET.
    MOVE 0 TO L-ATTEMPTS L-RESET-AT
    MOVE WS-TARGET TO WS-FILE-PATH
    OPEN INPUT CACHE-FILE
    IF WS-FS NOT = "00"
        EXIT PARAGRAPH
    END-IF
    READ CACHE-FILE
    IF WS-FS = "00" AND CR-ATTEMPTS IS NUMERIC
                    AND CR-RESET-AT IS NUMERIC
        MOVE CR-ATTEMPTS TO L-ATTEMPTS
        MOVE CR-RESET-AT TO L-RESET-AT
    END-IF
    CLOSE CACHE-FILE
    IF L-RESET-AT <= WS-NOW
        *> Over (or unreadable): Laravel's file cache deletes an
        *> expired entry when it reads one, too
        MOVE 0 TO L-ATTEMPTS L-RESET-AT
        CALL "CBL_DELETE_FILE" USING WS-TARGET
    END-IF.

FILE-PUT.
    *> Written beside the old one, then renamed over it: rename()
    *> swaps them in one step, so a request reading at the same
    *> moment sees the old count or the new one, never a blank file
    CALL "RandomHex" USING WS-RANDOM
    MOVE SPACES TO WS-FILE-PATH
    STRING FUNCTION TRIM(WS-TARGET) "." WS-RANDOM(1:16)
        DELIMITED BY SIZE INTO WS-FILE-PATH
    END-STRING
    OPEN OUTPUT CACHE-FILE
    IF WS-FS NOT = "00"
        *> No cache folder yet, e.g. a storage volume made by an
        *> older image
        CALL "CBL_CREATE_DIR" USING WS-DIR
        OPEN OUTPUT CACHE-FILE
        IF WS-FS NOT = "00"
            MOVE 1 TO RETURN-CODE
            EXIT PARAGRAPH
        END-IF
    END-IF
    MOVE L-ATTEMPTS TO CR-ATTEMPTS
    MOVE L-RESET-AT TO CR-RESET-AT
    WRITE CACHE-RECORD
    IF WS-FS NOT = "00"
        CLOSE CACHE-FILE
        CALL "CBL_DELETE_FILE" USING WS-FILE-PATH
        MOVE 1 TO RETURN-CODE
        EXIT PARAGRAPH
    END-IF
    CLOSE CACHE-FILE
    CALL "CBL_RENAME_FILE" USING WS-FILE-PATH WS-TARGET
    IF RETURN-CODE NOT = 0
        CALL "CBL_DELETE_FILE" USING WS-FILE-PATH
        MOVE 1 TO RETURN-CODE
    END-IF.

ARRAY-FIND.
    MOVE 0 TO WS-SLOT-AT
    PERFORM VARYING I FROM 1 BY 1 UNTIL I > 64
        IF WS-SLOT-HASH(I) = WS-HASH
            MOVE I TO WS-SLOT-AT
            EXIT PERFORM
        END-IF
    END-PERFORM.

ARRAY-GET.
    MOVE 0 TO L-ATTEMPTS L-RESET-AT
    PERFORM ARRAY-FIND
    IF WS-SLOT-AT > 0
        IF WS-SLOT-RESET-AT(WS-SLOT-AT) > WS-NOW
            MOVE WS-SLOT-ATTEMPTS(WS-SLOT-AT) TO L-ATTEMPTS
            MOVE WS-SLOT-RESET-AT(WS-SLOT-AT) TO L-RESET-AT
        ELSE
            INITIALIZE WS-SLOT(WS-SLOT-AT)
        END-IF
    END-IF.

ARRAY-PUT.
    PERFORM ARRAY-FIND
    IF WS-SLOT-AT = 0
        *> A free slot, or one whose window is over; if there is
        *> neither, the one whose window ends first
        MOVE 1 TO WS-SLOT-AT
        PERFORM VARYING I FROM 1 BY 1 UNTIL I > 64
            IF WS-SLOT-HASH(I) = SPACES
               OR WS-SLOT-RESET-AT(I) <= WS-NOW
                MOVE I TO WS-SLOT-AT
                EXIT PERFORM
            END-IF
            IF WS-SLOT-RESET-AT(I) < WS-SLOT-RESET-AT(WS-SLOT-AT)
                MOVE I TO WS-SLOT-AT
            END-IF
        END-PERFORM
    END-IF
    MOVE WS-HASH TO WS-SLOT-HASH(WS-SLOT-AT)
    MOVE L-ATTEMPTS TO WS-SLOT-ATTEMPTS(WS-SLOT-AT)
    MOVE L-RESET-AT TO WS-SLOT-RESET-AT(WS-SLOT-AT).

ARRAY-FORGET.
    PERFORM ARRAY-FIND
    IF WS-SLOT-AT > 0
        INITIALIZE WS-SLOT(WS-SLOT-AT)
    END-IF.
END PROGRAM RateLimiterStore.


IDENTIFICATION DIVISION.
PROGRAM-ID. RateLimiterHit.
DATA DIVISION.
WORKING-STORAGE SECTION.
01 WS-ATTEMPTS                  PIC 9(9).
01 WS-RESET-AT                  PIC 9(12).
01 WS-NOW                       PIC 9(12).
01 WS-DECAY                     PIC 9(9).
LINKAGE SECTION.
01 L-KEY                        PIC X ANY LENGTH.
01 L-DECAY-SECONDS              PIC X ANY LENGTH.
PROCEDURE DIVISION USING L-KEY L-DECAY-SECONDS.
    *> One more attempt. The first one opens the window, which closes
    *> L-DECAY-SECONDS later. RETURN-CODE 1: the count was not saved.
    MOVE 60 TO WS-DECAY
    IF FUNCTION TEST-NUMVAL(L-DECAY-SECONDS) = 0
        IF FUNCTION NUMVAL(L-DECAY-SECONDS) >= 0
            COMPUTE WS-DECAY = FUNCTION NUMVAL(L-DECAY-SECONDS)
        END-IF
    END-IF
    CALL "RateLimiterStore" USING "get" L-KEY WS-ATTEMPTS WS-RESET-AT
    IF WS-ATTEMPTS = 0
        CALL "Clock" USING "now" WS-NOW
        COMPUTE WS-RESET-AT = WS-NOW + WS-DECAY
    END-IF
    ADD 1 TO WS-ATTEMPTS
    CALL "RateLimiterStore" USING "put" L-KEY WS-ATTEMPTS WS-RESET-AT
    GOBACK.
END PROGRAM RateLimiterHit.


IDENTIFICATION DIVISION.
PROGRAM-ID. RateLimiterTooManyAttempts.
DATA DIVISION.
WORKING-STORAGE SECTION.
01 WS-ATTEMPTS                  PIC 9(9).
01 WS-RESET-AT                  PIC 9(12).
01 WS-MAX                       PIC 9(9).
LINKAGE SECTION.
01 L-KEY                        PIC X ANY LENGTH.
01 L-MAX                        PIC X ANY LENGTH.
01 L-RESULT                     PIC X.
PROCEDURE DIVISION USING L-KEY L-MAX L-RESULT.
    *> "Y" once the window holds L-MAX attempts, until it is over
    MOVE 0 TO WS-MAX
    IF FUNCTION TEST-NUMVAL(L-MAX) = 0
        IF FUNCTION NUMVAL(L-MAX) >= 0
            COMPUTE WS-MAX = FUNCTION NUMVAL(L-MAX)
        END-IF
    END-IF
    CALL "RateLimiterStore" USING "get" L-KEY WS-ATTEMPTS WS-RESET-AT
    IF WS-ATTEMPTS > 0 AND WS-ATTEMPTS >= WS-MAX
        MOVE "Y" TO L-RESULT
    ELSE
        MOVE "N" TO L-RESULT
    END-IF
    GOBACK.
END PROGRAM RateLimiterTooManyAttempts.


IDENTIFICATION DIVISION.
PROGRAM-ID. RateLimiterAttempts.
DATA DIVISION.
WORKING-STORAGE SECTION.
01 WS-RESET-AT                  PIC 9(12).
LINKAGE SECTION.
01 L-KEY                        PIC X ANY LENGTH.
01 L-ATTEMPTS                   PIC 9(9).
PROCEDURE DIVISION USING L-KEY L-ATTEMPTS.
    CALL "RateLimiterStore" USING "get" L-KEY L-ATTEMPTS WS-RESET-AT
    GOBACK.
END PROGRAM RateLimiterAttempts.


IDENTIFICATION DIVISION.
PROGRAM-ID. RateLimiterRemaining.
DATA DIVISION.
WORKING-STORAGE SECTION.
01 WS-ATTEMPTS                  PIC 9(9).
01 WS-RESET-AT                  PIC 9(12).
01 WS-MAX                       PIC 9(9).
LINKAGE SECTION.
01 L-KEY                        PIC X ANY LENGTH.
01 L-MAX                        PIC X ANY LENGTH.
01 L-REMAINING                  PIC 9(9).
PROCEDURE DIVISION USING L-KEY L-MAX L-REMAINING.
    MOVE 0 TO WS-MAX
    IF FUNCTION TEST-NUMVAL(L-MAX) = 0
        IF FUNCTION NUMVAL(L-MAX) >= 0
            COMPUTE WS-MAX = FUNCTION NUMVAL(L-MAX)
        END-IF
    END-IF
    CALL "RateLimiterStore" USING "get" L-KEY WS-ATTEMPTS WS-RESET-AT
    IF WS-ATTEMPTS >= WS-MAX
        MOVE 0 TO L-REMAINING
    ELSE
        COMPUTE L-REMAINING = WS-MAX - WS-ATTEMPTS
    END-IF
    GOBACK.
END PROGRAM RateLimiterRemaining.


IDENTIFICATION DIVISION.
PROGRAM-ID. RateLimiterAvailableIn.
DATA DIVISION.
WORKING-STORAGE SECTION.
01 WS-ATTEMPTS                  PIC 9(9).
01 WS-RESET-AT                  PIC 9(12).
01 WS-NOW                       PIC 9(12).
LINKAGE SECTION.
01 L-KEY                        PIC X ANY LENGTH.
01 L-SECONDS                    PIC 9(9).
PROCEDURE DIVISION USING L-KEY L-SECONDS.
    *> Seconds until the window is over (0 if there is none)
    CALL "RateLimiterStore" USING "get" L-KEY WS-ATTEMPTS WS-RESET-AT
    CALL "Clock" USING "now" WS-NOW
    IF WS-RESET-AT > WS-NOW
        COMPUTE L-SECONDS = WS-RESET-AT - WS-NOW
    ELSE
        MOVE 0 TO L-SECONDS
    END-IF
    GOBACK.
END PROGRAM RateLimiterAvailableIn.


IDENTIFICATION DIVISION.
PROGRAM-ID. RateLimiterClear.
DATA DIVISION.
WORKING-STORAGE SECTION.
01 WS-ATTEMPTS                  PIC 9(9).
01 WS-RESET-AT                  PIC 9(12).
LINKAGE SECTION.
01 L-KEY                        PIC X ANY LENGTH.
PROCEDURE DIVISION USING L-KEY.
    CALL "RateLimiterStore" USING "forget" L-KEY WS-ATTEMPTS WS-RESET-AT
    GOBACK.
END PROGRAM RateLimiterClear.


IDENTIFICATION DIVISION.
PROGRAM-ID. ThrottleRequests.
DATA DIVISION.
WORKING-STORAGE SECTION.
01 WS-MAX-TEXT                  PIC X(32).
01 WS-DECAY-TEXT                PIC X(32).
01 WS-PREFIX                    PIC X(64).
01 WS-GUEST-MAX                 PIC X(32).
01 WS-USER-MAX                  PIC X(32).
01 WS-MAX                       PIC 9(9).
01 WS-DECAY-SECONDS             PIC 9(9).
01 WS-CHECK                     PIC X.
01 WS-ID                        PIC X(32).
01 WS-KEY                       PIC X(160).
01 WS-TOO-MANY                  PIC X.
01 WS-REMAINING                 PIC 9(9).
01 WS-SECONDS                   PIC 9(9).
01 WS-NOW                       PIC 9(12).
01 WS-RESET-AT                  PIC 9(12).
01 WS-NUMBER                    PIC Z(11)9.
01 WS-VALUE                     PIC X(16).
01 WS-MESSAGE                   PIC X(160).
LINKAGE SECTION.
COPY "request.cpy".
COPY "response.cpy".
01 L-PHASE                      PIC X(8).
01 L-PARAMETERS                 PIC X ANY LENGTH.
PROCEDURE DIVISION USING HTTP-REQUEST HTTP-RESPONSE L-PHASE
                         L-PARAMETERS.
    *> throttle:60,1 lets one client make 60 requests a minute, and
    *> answers the 61st with 429 Too Many Requests. The parameters
    *> are Laravel's: max attempts, decay minutes, key prefix.
    *> "throttle:10|60,1" gives guests 10 and users 60.
    *>
    *> A logged-in user is counted by their id, a guest by their
    *> address. Every route with the same parameters shares the
    *> count unless it has its own prefix.
    *>
    *> Laravel adds X-RateLimit-Remaining on the way out. Here it is
    *> added on the way in, after the hit, which gives the same
    *> number: nothing in between resets a response's headers.
    IF L-PHASE NOT = "before"
        GOBACK
    END-IF
    PERFORM READ-PARAMETERS
    IF RES-IS-HALTED
        GOBACK
    END-IF
    PERFORM RESOLVE-KEY
    CALL "RateLimiterTooManyAttempts" USING WS-KEY WS-MAX WS-TOO-MANY
    IF WS-TOO-MANY = "Y"
        PERFORM TOO-MANY-ATTEMPTS
        GOBACK
    END-IF
    CALL "RateLimiterHit" USING WS-KEY WS-DECAY-SECONDS
    IF RETURN-CODE NOT = 0
        CALL "Abort" USING HTTP-RESPONSE "500"
            "Could not write to the cache. Is storage/framework/cache writable?"
        MOVE "Y" TO RES-HALTED
        GOBACK
    END-IF
    CALL "RateLimiterRemaining" USING WS-KEY WS-MAX WS-REMAINING
    PERFORM LIMIT-HEADERS
    GOBACK.

READ-PARAMETERS.
    MOVE SPACES TO WS-MAX-TEXT WS-DECAY-TEXT WS-PREFIX
    UNSTRING L-PARAMETERS DELIMITED BY ","
        INTO WS-MAX-TEXT WS-DECAY-TEXT WS-PREFIX
    END-UNSTRING
    IF WS-MAX-TEXT = SPACES
        MOVE "60" TO WS-MAX-TEXT
    END-IF
    IF WS-DECAY-TEXT = SPACES
        MOVE "1" TO WS-DECAY-TEXT
    END-IF
    *> "guests|users"
    MOVE SPACES TO WS-GUEST-MAX WS-USER-MAX
    UNSTRING WS-MAX-TEXT DELIMITED BY "|"
        INTO WS-GUEST-MAX WS-USER-MAX
    END-UNSTRING
    MOVE WS-GUEST-MAX TO WS-MAX-TEXT
    IF WS-USER-MAX NOT = SPACES
        CALL "AuthCheck" USING WS-CHECK
        IF WS-CHECK = "Y"
            MOVE WS-USER-MAX TO WS-MAX-TEXT
        END-IF
    END-IF
    *> Laravel reads a name here as a named limiter (RateLimiter::for),
    *> which is not ported, so a name is an error, as an unknown one
    *> is in Laravel
    IF FUNCTION TEST-NUMVAL(WS-MAX-TEXT) NOT = 0
       OR FUNCTION NUMVAL(WS-MAX-TEXT) < 0
        MOVE SPACES TO WS-MESSAGE
        STRING "Rate limiter [" FUNCTION TRIM(WS-MAX-TEXT)
               "] is not defined." DELIMITED BY SIZE INTO WS-MESSAGE
        END-STRING
        PERFORM MISCONFIGURED
        EXIT PARAGRAPH
    END-IF
    COMPUTE WS-MAX = FUNCTION NUMVAL(WS-MAX-TEXT)
    IF FUNCTION TEST-NUMVAL(WS-DECAY-TEXT) NOT = 0
       OR FUNCTION NUMVAL(WS-DECAY-TEXT) <= 0
        MOVE SPACES TO WS-MESSAGE
        STRING "Throttle decay [" FUNCTION TRIM(WS-DECAY-TEXT)
               "] is not a number of minutes." DELIMITED BY SIZE
            INTO WS-MESSAGE
        END-STRING
        PERFORM MISCONFIGURED
        EXIT PARAGRAPH
    END-IF
    *> Minutes, as in Laravel; "0.5" is 30 seconds
    COMPUTE WS-DECAY-SECONDS ROUNDED
        = FUNCTION NUMVAL(WS-DECAY-TEXT) * 60
    IF WS-DECAY-SECONDS = 0
        MOVE 1 TO WS-DECAY-SECONDS
    END-IF.

MISCONFIGURED.
    CALL "Abort" USING HTTP-RESPONSE "500" WS-MESSAGE
    MOVE "Y" TO RES-HALTED.

RESOLVE-KEY.
    *> Laravel: the user's id, else the route's domain, "|" and the
    *> address. Routes have no domain here, so a guest is "|<ip>".
    MOVE SPACES TO WS-KEY
    CALL "AuthCheck" USING WS-CHECK
    IF WS-CHECK = "Y"
        CALL "AuthId" USING WS-ID
        STRING WS-PREFIX DELIMITED BY SPACE
               WS-ID DELIMITED BY SPACE
            INTO WS-KEY
        END-STRING
    ELSE
        STRING WS-PREFIX DELIMITED BY SPACE
               "|" DELIMITED BY SIZE
               REQ-IP DELIMITED BY SPACE
            INTO WS-KEY
        END-STRING
    END-IF.

TOO-MANY-ATTEMPTS.
    CALL "RateLimiterAvailableIn" USING WS-KEY WS-SECONDS
    *> Laravel's ThrottleRequestsException: an API client reads
    *> {"message":"Too Many Attempts."}
    IF RES-ERRORS-AS-JSON
        CALL "Abort" USING HTTP-RESPONSE "429" "Too Many Attempts."
    ELSE
        CALL "Abort" USING HTTP-RESPONSE "429" " "
    END-IF
    MOVE 0 TO WS-REMAINING
    PERFORM LIMIT-HEADERS
    *> When to come back: in seconds, and as a Unix time
    MOVE WS-SECONDS TO WS-NUMBER
    MOVE FUNCTION TRIM(WS-NUMBER) TO WS-VALUE
    CALL "ResponseHeader" USING HTTP-RESPONSE "Retry-After" WS-VALUE
    CALL "Clock" USING "now" WS-NOW
    COMPUTE WS-RESET-AT = WS-NOW + WS-SECONDS
    MOVE WS-RESET-AT TO WS-NUMBER
    MOVE FUNCTION TRIM(WS-NUMBER) TO WS-VALUE
    CALL "ResponseHeader" USING HTTP-RESPONSE "X-RateLimit-Reset"
        WS-VALUE
    MOVE "Y" TO RES-HALTED.

LIMIT-HEADERS.
    MOVE WS-MAX TO WS-NUMBER
    MOVE FUNCTION TRIM(WS-NUMBER) TO WS-VALUE
    CALL "ResponseHeader" USING HTTP-RESPONSE "X-RateLimit-Limit"
        WS-VALUE
    MOVE WS-REMAINING TO WS-NUMBER
    MOVE FUNCTION TRIM(WS-NUMBER) TO WS-VALUE
    CALL "ResponseHeader" USING HTTP-RESPONSE "X-RateLimit-Remaining"
        WS-VALUE.
END PROGRAM ThrottleRequests.
