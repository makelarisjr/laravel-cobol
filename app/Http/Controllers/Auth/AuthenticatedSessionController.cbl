*> ===============================================================
*> AuthenticatedSessionController: log in and out, as in Breeze.
*>   GET  /login    create    the form
*>   POST /login    store     check the email and password, log in,
*>                            go where the user was headed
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
    CALL "RequestInput" USING HTTP-REQUEST "password" WS-PASSWORD
    CALL "AuthAttempt" USING WS-EMAIL WS-PASSWORD
    MOVE SPACES TO WS-PASSWORD
    EVALUATE RETURN-CODE
        WHEN 0
            *> AuthLogin has already given the session a new id
            CALL "RedirectIntended" USING HTTP-RESPONSE "/dashboard"
        WHEN 1
            *> One message for a wrong email and a wrong password, so
            *> the form does not say which emails have accounts
            CALL "WithErrors" USING HTTP-REQUEST "email"
                "These credentials do not match our records."
            CALL "RedirectBack" USING HTTP-RESPONSE
        WHEN OTHER
            CALL "Abort" USING HTTP-RESPONSE "500"
                "Could not check the credentials. Run ./artisan migrate?"
    END-EVALUATE.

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
