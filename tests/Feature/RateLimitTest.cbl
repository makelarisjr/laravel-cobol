*> ===============================================================
*> RateLimitTest: the "throttle" middleware on POST /register
*> (throttle:6,1), and the RateLimiter facade under it.
*> ===============================================================
IDENTIFICATION DIVISION.
PROGRAM-ID. RateLimitTest.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "response.cpy".
COPY "request.cpy".
COPY "testing.cpy".
COPY "auth.cpy".
01 WS-USER-ID                   PIC X(32).
01 WS-NOW                       PIC 9(12).
01 WS-RESET-AT                  PIC 9(12).
01 WS-NUMBER                    PIC Z(11)9.
01 WS-EXPECTED                  PIC X(16).
01 WS-ATTEMPTS                  PIC 9(9).
01 WS-REMAINING                 PIC 9(9).
01 WS-SECONDS                   PIC 9(9).
01 WS-RESULT                    PIC X.
01 WS-FILE-INFO                 PIC X(16).
01 WS-MESSAGE                   PIC X(120).
01 WS-RC                        PIC -(9)9.
01 WS-PHASE                     PIC X(8) VALUE "before".
PROCEDURE DIVISION.
    CALL "RefreshDatabase"
    CALL "ResetSession"

    CALL "It" USING "counts requests down in X-RateLimit headers"
    CALL "Get" USING HTTP-RESPONSE "/register"
    CALL "AssertHeaderMissing" USING HTTP-RESPONSE "X-RateLimit-Limit"
    CALL "PostForm" USING HTTP-RESPONSE "/register" "name="
    CALL "AssertRedirect" USING HTTP-RESPONSE "/register"
    CALL "AssertHeader" USING HTTP-RESPONSE "X-RateLimit-Limit" "6"
    CALL "AssertHeader" USING HTTP-RESPONSE "X-RateLimit-Remaining" "5"
    CALL "PostForm" USING HTTP-RESPONSE "/register" "name="
    CALL "AssertHeader" USING HTTP-RESPONSE "X-RateLimit-Remaining" "4"

    CALL "It" USING "answers the seventh request in a minute with 429"
    CALL "FreezeTime"
    CALL "Get" USING HTTP-RESPONSE "/register"
    PERFORM 6 TIMES
        CALL "PostForm" USING HTTP-RESPONSE "/register" "name="
    END-PERFORM
    CALL "AssertStatus" USING HTTP-RESPONSE "302"
    CALL "AssertHeader" USING HTTP-RESPONSE "X-RateLimit-Remaining" "0"
    CALL "PostForm" USING HTTP-RESPONSE "/register" "name="
    CALL "AssertStatus" USING HTTP-RESPONSE "429"
    CALL "AssertSee" USING HTTP-RESPONSE "Too Many Requests"
    CALL "AssertHeader" USING HTTP-RESPONSE "Retry-After" "60"
    CALL "AssertHeader" USING HTTP-RESPONSE "X-RateLimit-Limit" "6"
    CALL "AssertHeader" USING HTTP-RESPONSE "X-RateLimit-Remaining" "0"
    CALL "Clock" USING "now" WS-NOW
    COMPUTE WS-RESET-AT = WS-NOW + 60
    MOVE WS-RESET-AT TO WS-NUMBER
    MOVE FUNCTION TRIM(WS-NUMBER) TO WS-EXPECTED
    CALL "AssertHeader" USING HTTP-RESPONSE "X-RateLimit-Reset"
        WS-EXPECTED
    *> The session and CSRF middleware outside it still ran
    CALL "AssertHeaderContains" USING HTTP-RESPONSE "Set-Cookie"
        "laravel_cobol_session="

    CALL "It" USING "stops a limited request before the controller"
    CALL "Get" USING HTTP-RESPONSE "/register"
    PERFORM 6 TIMES
        CALL "PostForm" USING HTTP-RESPONSE "/register" "name="
    END-PERFORM
    CALL "PostForm" USING HTTP-RESPONSE "/register"
        "name=Ada&email=ada%40example.com&password=password&password_confirmation=password"
    CALL "AssertStatus" USING HTTP-RESPONSE "429"
    CALL "AssertGuest"
    CALL "Get" USING HTTP-RESPONSE "/login"
    CALL "PostForm" USING HTTP-RESPONSE "/login"
        "email=ada%40example.com&password=password"
    CALL "AssertGuest"

    CALL "It" USING "opens again when the minute is over"
    CALL "FreezeTime"
    CALL "Get" USING HTTP-RESPONSE "/register"
    PERFORM 7 TIMES
        CALL "PostForm" USING HTTP-RESPONSE "/register" "name="
    END-PERFORM
    CALL "AssertStatus" USING HTTP-RESPONSE "429"
    CALL "Travel" USING "59"
    CALL "PostForm" USING HTTP-RESPONSE "/register" "name="
    CALL "AssertStatus" USING HTTP-RESPONSE "429"
    CALL "AssertHeader" USING HTTP-RESPONSE "Retry-After" "1"
    CALL "Travel" USING "1"
    CALL "PostForm" USING HTTP-RESPONSE "/register" "name="
    CALL "AssertRedirect" USING HTTP-RESPONSE "/register"
    CALL "AssertHeader" USING HTTP-RESPONSE "X-RateLimit-Remaining" "5"

    CALL "It" USING "counts each address on its own"
    CALL "Get" USING HTTP-RESPONSE "/register"
    PERFORM 7 TIMES
        CALL "PostForm" USING HTTP-RESPONSE "/register" "name="
    END-PERFORM
    CALL "AssertStatus" USING HTTP-RESPONSE "429"
    CALL "FromIp" USING "10.0.0.2"
    CALL "PostForm" USING HTTP-RESPONSE "/register" "name="
    CALL "AssertRedirect" USING HTTP-RESPONSE "/register"
    CALL "AssertHeader" USING HTTP-RESPONSE "X-RateLimit-Remaining" "5"
    CALL "FromIp" USING "127.0.0.1"
    CALL "PostForm" USING HTTP-RESPONSE "/register" "name="
    CALL "AssertStatus" USING HTTP-RESPONSE "429"

    CALL "It" USING "counts a logged-in user by id, from any address"
    CALL "CreateUser" USING "Taylor" "taylor@example.com" " " WS-USER-ID
    CALL "ResetSession"
    CALL "ActingAs" USING WS-USER-ID
    PERFORM THROTTLE-ONCE
    CALL "AssertStatus" USING HTTP-RESPONSE "200"
    CALL "AssertHeader" USING HTTP-RESPONSE "X-RateLimit-Remaining" "1"
    CALL "FromIp" USING "10.0.0.3"
    PERFORM THROTTLE-ONCE
    CALL "AssertHeader" USING HTTP-RESPONSE "X-RateLimit-Remaining" "0"
    CALL "FromIp" USING "10.0.0.4"
    PERFORM THROTTLE-ONCE
    CALL "AssertStatus" USING HTTP-RESPONSE "429"
    *> ...and the guests at those addresses are not affected
    CALL "RateLimiterAttempts" USING "|10.0.0.3" WS-ATTEMPTS
    CALL "AssertEquals" USING "0" WS-ATTEMPTS

    CALL "It" USING "counts by address before the session starts, as global middleware"
    CALL "ActingAs" USING WS-USER-ID
    CALL "MakeRequest" USING HTTP-REQUEST "GET" "/dashboard" " "
    MOVE TS-COOKIE TO REQ-COOKIES
    INITIALIZE AUTH-STATE
    INITIALIZE HTTP-RESPONSE
    MOVE "2,1" TO WS-MESSAGE
    CALL "ThrottleRequests" USING HTTP-REQUEST HTTP-RESPONSE WS-PHASE
        WS-MESSAGE
    CALL "RateLimiterAttempts" USING "|127.0.0.1" WS-ATTEMPTS
    CALL "AssertEquals" USING "1" WS-ATTEMPTS
    *> "guest" was the answer only until the session had started
    CALL "SessionStart" USING HTTP-REQUEST
    CALL "AuthCheck" USING WS-RESULT
    CALL "AssertEquals" USING "Y" WS-RESULT
    CALL "SessionSave" USING HTTP-RESPONSE
    CALL "KeepCookies" USING HTTP-RESPONSE

    CALL "It" USING "gives guests and users their own limits with guests|users"
    CALL "ResetSession"
    MOVE "1|3,1" TO WS-MESSAGE
    PERFORM THROTTLE-WITH
    CALL "AssertHeader" USING HTTP-RESPONSE "X-RateLimit-Limit" "1"
    CALL "ActingAs" USING WS-USER-ID
    PERFORM THROTTLE-WITH
    CALL "AssertHeader" USING HTTP-RESPONSE "X-RateLimit-Limit" "3"
    CALL "AssertHeader" USING HTTP-RESPONSE "X-RateLimit-Remaining" "2"
    CALL "ResetSession"

    CALL "It" USING "keeps a prefixed limit apart from the others"
    MOVE "1,1" TO WS-MESSAGE
    PERFORM THROTTLE-WITH
    PERFORM THROTTLE-WITH
    CALL "AssertStatus" USING HTTP-RESPONSE "429"
    MOVE "1,1,uploads" TO WS-MESSAGE
    PERFORM THROTTLE-WITH
    CALL "AssertStatus" USING HTTP-RESPONSE "200"

    CALL "It" USING "refuses named limiters, which are not ported"
    MOVE "api" TO WS-MESSAGE
    PERFORM THROTTLE-WITH
    CALL "AssertStatus" USING HTTP-RESPONSE "500"
    CALL "AssertSee" USING HTTP-RESPONSE "Rate limiter [api] is not defined."
    MOVE "60,soon" TO WS-MESSAGE
    PERFORM THROTTLE-WITH
    CALL "AssertStatus" USING HTTP-RESPONSE "500"
    CALL "AssertSee" USING HTTP-RESPONSE
        "Throttle decay [soon] is not a number of minutes."

    CALL "It" USING "counts hits in a fixed window with the RateLimiter facade"
    CALL "FreezeTime"
    PERFORM 3 TIMES
        CALL "RateLimiterHit" USING "send-mail:7" "60"
    END-PERFORM
    CALL "RateLimiterAttempts" USING "send-mail:7" WS-ATTEMPTS
    CALL "AssertEquals" USING "3" WS-ATTEMPTS
    CALL "RateLimiterTooManyAttempts" USING "send-mail:7" "3" WS-RESULT
    CALL "AssertEquals" USING "Y" WS-RESULT
    CALL "RateLimiterTooManyAttempts" USING "send-mail:7" "4" WS-RESULT
    CALL "AssertEquals" USING "N" WS-RESULT
    CALL "RateLimiterRemaining" USING "send-mail:7" "5" WS-REMAINING
    CALL "AssertEquals" USING "2" WS-REMAINING
    CALL "RateLimiterAvailableIn" USING "send-mail:7" WS-SECONDS
    CALL "AssertEquals" USING "60" WS-SECONDS
    *> More hits do not push the end of the window back
    CALL "Travel" USING "30"
    CALL "RateLimiterHit" USING "send-mail:7" "60"
    CALL "RateLimiterAvailableIn" USING "send-mail:7" WS-SECONDS
    CALL "AssertEquals" USING "30" WS-SECONDS
    CALL "Travel" USING "30"
    CALL "RateLimiterAttempts" USING "send-mail:7" WS-ATTEMPTS
    CALL "AssertEquals" USING "0" WS-ATTEMPTS
    CALL "RateLimiterTooManyAttempts" USING "send-mail:7" "3" WS-RESULT
    CALL "AssertEquals" USING "N" WS-RESULT

    CALL "It" USING "clears a key"
    CALL "RateLimiterHit" USING "send-mail:7" "60"
    CALL "RateLimiterHit" USING "send-mail:8" "60"
    CALL "RateLimiterClear" USING "send-mail:7"
    CALL "RateLimiterAttempts" USING "send-mail:7" WS-ATTEMPTS
    CALL "AssertEquals" USING "0" WS-ATTEMPTS
    CALL "RateLimiterAttempts" USING "send-mail:8" WS-ATTEMPTS
    CALL "AssertEquals" USING "1" WS-ATTEMPTS

    CALL "It" USING "keeps counts in files named by a hash of the key"
    SET ENVIRONMENT "CACHE_STORE" TO "file"
    SET ENVIRONMENT "CACHE_PATH" TO "storage/testing/cache"
    CALL "FreezeTime"
    CALL "RateLimiterHit" USING "taylor@example.com|127.0.0.1" "60"
    MOVE RETURN-CODE TO WS-RC
    CALL "AssertEquals" USING "0" WS-RC
    CALL "RateLimiterHit" USING "taylor@example.com|127.0.0.1" "60"
    *> Not in memory: in a file, which outlives the process
    CALL "RateLimiterStore" USING "flush" " " WS-ATTEMPTS WS-RESET-AT
    CALL "RateLimiterAttempts" USING "taylor@example.com|127.0.0.1"
        WS-ATTEMPTS
    CALL "AssertEquals" USING "2" WS-ATTEMPTS
    CALL "CBL_CHECK_FILE_EXIST" USING
        "storage/testing/cache/taylor@example.com|127.0.0.1" WS-FILE-INFO
    IF RETURN-CODE = 0
        CALL "RecordFailure" USING
            "Expected the file to be named by a hash, not by the key."
    END-IF
    CALL "Travel" USING "60"
    CALL "RateLimiterAttempts" USING "taylor@example.com|127.0.0.1"
        WS-ATTEMPTS
    CALL "AssertEquals" USING "0" WS-ATTEMPTS
    CALL "RateLimiterHit" USING "taylor@example.com|127.0.0.1" "60"
    CALL "RateLimiterClear" USING "taylor@example.com|127.0.0.1"
    CALL "RateLimiterAttempts" USING "taylor@example.com|127.0.0.1"
        WS-ATTEMPTS
    CALL "AssertEquals" USING "0" WS-ATTEMPTS
    *> Expired and cleared keys left no files, so the folder goes
    CALL "CBL_DELETE_DIR" USING "storage/testing/cache"
    MOVE RETURN-CODE TO WS-RC
    CALL "AssertEquals" USING "0" WS-RC
    SET ENVIRONMENT "CACHE_STORE" TO "array"

    CALL "ResetSession"
    GOBACK.

THROTTLE-ONCE.
    MOVE "2,1" TO WS-MESSAGE
    PERFORM THROTTLE-WITH.

THROTTLE-WITH.
    *> The throttle middleware on its own, on a request whose session
    *> has started, as it would be behind the web group
    CALL "MakeRequest" USING HTTP-REQUEST "GET" "/dashboard" " "
    MOVE TS-COOKIE TO REQ-COOKIES
    IF TS-IP NOT = SPACES
        MOVE TS-IP TO REQ-IP
    END-IF
    INITIALIZE AUTH-STATE
    CALL "SessionStart" USING HTTP-REQUEST
    INITIALIZE HTTP-RESPONSE
    MOVE 200 TO RES-STATUS
    CALL "ThrottleRequests" USING HTTP-REQUEST HTTP-RESPONSE WS-PHASE
        WS-MESSAGE
    CALL "SessionSave" USING HTTP-RESPONSE
    CALL "KeepCookies" USING HTTP-RESPONSE.

END PROGRAM RateLimitTest.
