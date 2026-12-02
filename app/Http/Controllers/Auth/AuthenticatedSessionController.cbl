*> ===============================================================
*> AuthenticatedSessionController: log in and out, as in Breeze.
*>   GET  /login    create    the form
*>   POST /login    store     check the email and password, log in,
*>                            go where the user was headed. Five wrong
*>                            tries for one email from one address,
*>                            and it is locked for a minute.
*>   POST /logout   destroy   log out, end the session
*> ===============================================================
IDENTIFICATION DIVISION.
PROGRAM-ID. AuthenticatedSessionController.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "viewdata.cpy".
COPY "validation.cpy".
01 WS-EMAIL                     PIC X(256).
01 WS-PASSWORD                  PIC X(256).
01 WS-OUTCOME                   PIC 9.
01 WS-THROTTLE-KEY              PIC X(320).
01 WS-TOO-MANY                  PIC X.
01 WS-SECONDS                   PIC 9(9).
01 WS-SECONDS-TEXT              PIC Z(8)9.
01 WS-MESSAGE                   PIC X(120).
LINKAGE SECTION.
COPY "request.cpy".
COPY "response.cpy".
PROCEDURE DIVISION USING HTTP-REQUEST HTTP-RESPONSE.
    INITIALIZE VIEW-DATA
    EVALUATE REQ-ACTION
        WHEN "create"
            CALL "View" USING "auth.login" VIEW-DATA HTTP-RESPONSE
        WHEN "store"
            PERFORM STORE-ACTION
        WHEN "destroy"
            PERFORM DESTROY-ACTION
        WHEN OTHER
            CALL "Abort" USING HTTP-RESPONSE "500"
                "AuthenticatedSessionController does not have that action."
    END-EVALUATE
    GOBACK.

*> POST /login: Breeze's LoginRequest, then the controller
STORE-ACTION.
    INITIALIZE VALIDATION
    CALL "Rule" USING VALIDATION "email" "required|string|email"
    CALL "Rule" USING VALIDATION "password" "required|string"
    CALL "ValidateRequest" USING HTTP-REQUEST VALIDATION
    IF VAL-ERROR-COUNT > 0
        CALL "RedirectBack" USING HTTP-RESPONSE
        EXIT PARAGRAPH
    END-IF

    CALL "RequestInput" USING HTTP-REQUEST "email" WS-EMAIL
    PERFORM ENSURE-IS-NOT-RATE-LIMITED
    IF WS-TOO-MANY = "Y"
        EXIT PARAGRAPH
    END-IF
    CALL "RequestInput" USING HTTP-REQUEST "password" WS-PASSWORD
    CALL "AuthAttempt" USING WS-EMAIL WS-PASSWORD
    MOVE RETURN-CODE TO WS-OUTCOME
    MOVE SPACES TO WS-PASSWORD
    EVALUATE WS-OUTCOME
        WHEN 0
            CALL "RateLimiterClear" USING WS-THROTTLE-KEY
            *> AuthLogin has already given the session a new id
            CALL "RedirectIntended" USING HTTP-RESPONSE "/dashboard"
        WHEN 1
            *> RateLimiter::hit($this->throttleKey()): a minute
            CALL "RateLimiterHit" USING WS-THROTTLE-KEY "60"
            IF RETURN-CODE NOT = 0
                CALL "Abort" USING HTTP-RESPONSE "500"
                    "Could not write to the cache. Is storage/framework/cache writable?"
                EXIT PARAGRAPH
            END-IF
            *> One message for a wrong email and a wrong password, so
            *> the form does not say which emails have accounts
            CALL "WithErrors" USING HTTP-REQUEST "email"
                "These credentials do not match our records."
            CALL "RedirectBack" USING HTTP-RESPONSE
        WHEN OTHER
            CALL "Abort" USING HTTP-RESPONSE "500"
                "Could not check the credentials. Run ./artisan migrate?"
    END-EVALUATE.

ENSURE-IS-NOT-RATE-LIMITED.
    *> Breeze's throttleKey(): the email in lower case, "|", and the
    *> address. Locked out, the password is not even checked.
    MOVE SPACES TO WS-THROTTLE-KEY
    STRING FUNCTION LOWER-CASE(FUNCTION TRIM(WS-EMAIL)) "|"
           DELIMITED BY SIZE
           REQ-IP DELIMITED BY SPACE
        INTO WS-THROTTLE-KEY
    END-STRING
    CALL "RateLimiterTooManyAttempts" USING WS-THROTTLE-KEY "5"
        WS-TOO-MANY
    IF WS-TOO-MANY = "Y"
        CALL "RateLimiterAvailableIn" USING WS-THROTTLE-KEY WS-SECONDS
        MOVE WS-SECONDS TO WS-SECONDS-TEXT
        MOVE SPACES TO WS-MESSAGE
        STRING "Too many login attempts. Please try again in "
               FUNCTION TRIM(WS-SECONDS-TEXT) " seconds."
            DELIMITED BY SIZE INTO WS-MESSAGE
        END-STRING
        CALL "WithErrors" USING HTTP-REQUEST "email" WS-MESSAGE
        CALL "RedirectBack" USING HTTP-RESPONSE
    END-IF.

*> POST /logout
DESTROY-ACTION.
    *> Auth::guard('web')->logout();
    *> $request->session()->invalidate();
    *> $request->session()->regenerateToken();
    CALL "AuthLogout"
    CALL "SessionInvalidate"
    CALL "SessionRegenerateToken"
    CALL "Redirect" USING HTTP-RESPONSE "/".
END PROGRAM AuthenticatedSessionController.
