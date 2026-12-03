*> ===============================================================
*> Auth.cbl: Laravel's session guard and its two middleware.
*>   AuthCheck        auth()->check(): "Y" or "N"
*>   AuthId           auth()->id()
*>   AuthUser         auth()->user()->name: one column of the user
*>   AuthValidate     Auth::validate([...]): are these the right
*>                    email and password? Logs nobody in.
*>   AuthAttempt      Auth::attempt(['email' => ..., 'password' => ...])
*>   AuthLogin        Auth::login($user)
*>   AuthLogout       Auth::logout()
*>   AuthCurrentToken $request->user()->currentAccessToken()->id
*>   Authenticate     the "auth" middleware. "auth" and "auth:web"
*>                    use the session: guests go to /login.
*>                    "auth:sanctum" wants an API token (Sanctum.cbl).
*>                    A guest who expects JSON gets 401 instead.
*>   RedirectIfAuthenticated
*>                    the "guest" middleware: users go to /dashboard
*>   AuthModel        the model users are, config/auth.php's provider
*>   AuthProvider     ask that model: CALL it with a MODEL-CALL
*>
*> Being logged in is one session value, "login_web", holding the
*> user's id (Laravel's key is login_web_<hash of the guard class>).
*> Users come from the AUTH_MODEL model, User unless .env names
*> another, and its email column; passwords are checked with
*> Hash.cbl.
*>
*> The model answers what the features in use ask of it. Both
*> guards, the session's and auth:sanctum, only "find" by id.
*> AuthUser asks it to "get" a column of the row. AuthValidate and
*> AuthAttempt look the email up ("where", MC-FIELD "email") and
*> "get" the "password" column. A model whose rows only log in
*> with API tokens needs nothing but "find".
*> ===============================================================

IDENTIFICATION DIVISION.
PROGRAM-ID. AuthModel.
DATA DIVISION.
WORKING-STORAGE SECTION.
01 WS-MODEL                     PIC X(256).
LINKAGE SECTION.
01 L-MODEL                      PIC X ANY LENGTH.
PROCEDURE DIVISION USING L-MODEL.
    *> 'model' => env('AUTH_MODEL', App\Models\User::class). Read on
    *> every call, as Env is: cheap, and a test can change it. Set
    *> but blank (AUTH_MODEL=) is the default too: no program has
    *> an empty name.
    CALL "Env" USING "AUTH_MODEL" "User" WS-MODEL
    IF WS-MODEL = SPACES
        MOVE "User" TO WS-MODEL
    END-IF
    MOVE FUNCTION TRIM(WS-MODEL) TO L-MODEL
    GOBACK.
END PROGRAM AuthModel.


IDENTIFICATION DIVISION.
PROGRAM-ID. AuthProvider.
DATA DIVISION.
WORKING-STORAGE SECTION.
01 WS-MODEL                     PIC X(256).
01 WS-PROGRAM                   PIC X(31).
LINKAGE SECTION.
COPY "model.cpy".
PROCEDURE DIVISION USING MODEL-CALL.
    *> Laravel's EloquentUserProvider: the guards ask it, and it asks
    *> the model. A name no program answers to is reported in
    *> MC-ERROR, as a model's own errors are.
    CALL "AuthModel" USING WS-MODEL
    IF WS-MODEL(32:) NOT = SPACES
        MOVE "N" TO MC-FOUND
        MOVE SPACES TO MC-ERROR
        STRING "Auth model [" DELIMITED BY SIZE
               WS-MODEL DELIMITED BY SPACE
               "] is longer than a program name can be (31 characters)."
                   DELIMITED BY SIZE
            INTO MC-ERROR
        END-STRING
        GOBACK
    END-IF
    MOVE WS-MODEL TO WS-PROGRAM
    CALL WS-PROGRAM USING MODEL-CALL
        ON EXCEPTION
            MOVE "N" TO MC-FOUND
            MOVE SPACES TO MC-ERROR
            STRING "Auth model [" DELIMITED BY SIZE
                   WS-MODEL DELIMITED BY SPACE
                   "] was not found. Run make if it is new."
                       DELIMITED BY SIZE
                INTO MC-ERROR
            END-STRING
    END-CALL
    GOBACK.
END PROGRAM AuthProvider.


IDENTIFICATION DIVISION.
PROGRAM-ID. AuthCheck.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "auth.cpy".
COPY "model.cpy".
COPY "session.cpy".
01 WS-ID                        PIC X(256).
LINKAGE SECTION.
01 L-RESULT                     PIC X.
PROCEDURE DIVISION USING L-RESULT.
    *> Look the user up once per request. A session naming a user who
    *> has since been deleted is a guest's. Asked before the session
    *> has started (by a global middleware), the answer is "guest"
    *> for now, and is not kept.
    IF AUTH-RESOLVED NOT = "Y"
        MOVE SPACES TO AUTH-ID AUTH-RECORD
        IF SS-ACTIVE = "Y"
            MOVE "Y" TO AUTH-RESOLVED
        END-IF
        CALL "SessionGet" USING "login_web" WS-ID
        IF WS-ID NOT = SPACES
            INITIALIZE MODEL-CALL
            MOVE "find" TO MC-OP
            MOVE WS-ID TO MC-VALUE
            CALL "AuthProvider" USING MODEL-CALL
            IF MC-WAS-FOUND
                MOVE MC-ID TO AUTH-ID
                MOVE MC-RECORD TO AUTH-RECORD
            END-IF
            *> Not a guest's fault: say why nobody could be found
            IF MC-ERROR NOT = SPACES
                CALL "LogError" USING MC-ERROR
            END-IF
        END-IF
    END-IF
    IF AUTH-ID = SPACES
        MOVE "N" TO L-RESULT
    ELSE
        MOVE "Y" TO L-RESULT
    END-IF
    GOBACK.
END PROGRAM AuthCheck.


IDENTIFICATION DIVISION.
PROGRAM-ID. AuthId.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "auth.cpy".
01 WS-CHECK                     PIC X.
LINKAGE SECTION.
01 L-ID                         PIC X ANY LENGTH.
PROCEDURE DIVISION USING L-ID.
    CALL "AuthCheck" USING WS-CHECK
    MOVE AUTH-ID TO L-ID
    GOBACK.
END PROGRAM AuthId.


IDENTIFICATION DIVISION.
PROGRAM-ID. AuthUser.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "auth.cpy".
COPY "model.cpy".
01 WS-CHECK                     PIC X.
LINKAGE SECTION.
01 L-FIELD                      PIC X ANY LENGTH.
01 L-VALUE                      PIC X ANY LENGTH.
PROCEDURE DIVISION USING L-FIELD L-VALUE.
    *> auth()->user()->name: the model reads its own row, so the
    *> framework never needs to know the users table's layout
    MOVE SPACES TO L-VALUE
    CALL "AuthCheck" USING WS-CHECK
    IF WS-CHECK = "N"
        GOBACK
    END-IF
    INITIALIZE MODEL-CALL
    MOVE "get" TO MC-OP
    MOVE L-FIELD TO MC-FIELD
    MOVE AUTH-RECORD TO MC-RECORD
    CALL "AuthProvider" USING MODEL-CALL
    *> Never the password's hash, even if a view asks for it
    IF MC-FIELD NOT = "password"
        MOVE MC-VALUE TO L-VALUE
    END-IF
    GOBACK.
END PROGRAM AuthUser.


IDENTIFICATION DIVISION.
PROGRAM-ID. AuthValidate.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "model.cpy".
01 WS-HASH                      PIC X(128).
01 WS-MATCHES                   PIC X.
LINKAGE SECTION.
01 L-EMAIL                      PIC X ANY LENGTH.
01 L-PASSWORD                   PIC X ANY LENGTH.
01 L-ID                         PIC X ANY LENGTH.
PROCEDURE DIVISION USING L-EMAIL L-PASSWORD L-ID.
    *> RETURN-CODE 0: they match, and L-ID is the user's id.
    *> 1: no such user, or the wrong password (the caller must not
    *> say which). 2: could not check.
    MOVE SPACES TO L-ID
    INITIALIZE MODEL-CALL
    MOVE "where" TO MC-OP
    MOVE "email" TO MC-FIELD
    MOVE L-EMAIL TO MC-VALUE
    CALL "AuthProvider" USING MODEL-CALL
    IF MC-ERROR NOT = SPACES
        MOVE 2 TO RETURN-CODE
        GOBACK
    END-IF
    MOVE "N" TO WS-MATCHES
    IF MC-WAS-FOUND
        MOVE MC-ID TO L-ID
        MOVE "get" TO MC-OP
        MOVE "password" TO MC-FIELD
        CALL "AuthProvider" USING MODEL-CALL
        MOVE MC-VALUE TO WS-HASH
    ELSE
        MOVE SPACES TO WS-HASH
    END-IF
    IF WS-HASH = SPACES
        *> No user, or one without a password: hash anyway, so a
        *> failed login takes as long either way and its timing does
        *> not tell anyone which emails have accounts
        CALL "HashMake" USING L-PASSWORD WS-HASH
        MOVE SPACES TO L-ID
        MOVE 1 TO RETURN-CODE
        GOBACK
    END-IF
    CALL "HashCheck" USING L-PASSWORD WS-HASH WS-MATCHES
    IF RETURN-CODE NOT = 0
        MOVE SPACES TO L-ID
        MOVE 2 TO RETURN-CODE
        GOBACK
    END-IF
    IF WS-MATCHES NOT = "Y"
        MOVE SPACES TO L-ID
        MOVE 1 TO RETURN-CODE
        GOBACK
    END-IF
    MOVE 0 TO RETURN-CODE
    GOBACK.
END PROGRAM AuthValidate.


IDENTIFICATION DIVISION.
PROGRAM-ID. AuthAttempt.
DATA DIVISION.
WORKING-STORAGE SECTION.
01 WS-ID                        PIC X(32).
LINKAGE SECTION.
01 L-EMAIL                      PIC X ANY LENGTH.
01 L-PASSWORD                   PIC X ANY LENGTH.
PROCEDURE DIVISION USING L-EMAIL L-PASSWORD.
    *> RETURN-CODE 0: logged in. 1: no such user, or the wrong
    *> password (the caller must not say which). 2: could not check.
    CALL "AuthValidate" USING L-EMAIL L-PASSWORD WS-ID
    IF RETURN-CODE NOT = 0
        GOBACK
    END-IF
    CALL "AuthLogin" USING WS-ID
    IF RETURN-CODE NOT = 0
        MOVE 2 TO RETURN-CODE
    END-IF
    GOBACK.
END PROGRAM AuthAttempt.


IDENTIFICATION DIVISION.
PROGRAM-ID. AuthLogin.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "auth.cpy".
LINKAGE SECTION.
01 L-ID                         PIC X ANY LENGTH.
PROCEDURE DIVISION USING L-ID.
    *> A new session id first (session fixation), then remember who
    *> this is. The user is looked up again when next asked for.
    CALL "SessionRegenerate"
    IF RETURN-CODE NOT = 0
        GOBACK
    END-IF
    CALL "SessionPut" USING "login_web" L-ID
    MOVE "N" TO AUTH-RESOLVED
    MOVE 0 TO RETURN-CODE
    GOBACK.
END PROGRAM AuthLogin.


IDENTIFICATION DIVISION.
PROGRAM-ID. AuthLogout.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "auth.cpy".
PROCEDURE DIVISION.
    *> Auth::logout(). The controller then invalidates the session
    *> and regenerates the CSRF token, as Breeze's does.
    CALL "SessionForget" USING "login_web"
    MOVE "Y" TO AUTH-RESOLVED
    MOVE SPACES TO AUTH-ID AUTH-RECORD
    GOBACK.
END PROGRAM AuthLogout.


IDENTIFICATION DIVISION.
PROGRAM-ID. AuthCurrentToken.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "auth.cpy".
LINKAGE SECTION.
01 L-ID                         PIC X ANY LENGTH.
PROCEDURE DIVISION USING L-ID.
    *> The id of the API token this request logged in with, or
    *> spaces when it came with a session cookie instead
    MOVE AUTH-TOKEN-ID TO L-ID
    GOBACK.
END PROGRAM AuthCurrentToken.


IDENTIFICATION DIVISION.
PROGRAM-ID. Authenticate.
DATA DIVISION.
WORKING-STORAGE SECTION.
01 WS-CHECK                     PIC X.
01 WS-GUARD                     PIC X(64).
01 WS-MESSAGE                   PIC X(256).
01 WS-URL                       PIC X(2400).
01 WS-URL-LEN                   PIC 9(8) COMP.
LINKAGE SECTION.
COPY "request.cpy".
COPY "response.cpy".
01 L-PHASE                      PIC X(8).
01 L-PARAMETERS                 PIC X ANY LENGTH.
PROCEDURE DIVISION USING HTTP-REQUEST HTTP-RESPONSE L-PHASE
                         L-PARAMETERS.
    *> The "auth" middleware. Its parameter names the guard, as in
    *> auth:sanctum; none means the default, web. A guest is sent
    *> to log in, and to the page they wanted afterwards
    *> (redirect()->guest(), url.intended), unless they expect JSON:
    *> then the answer is 401 {"message":"Unauthenticated."}.
    IF L-PHASE NOT = "before"
        GOBACK
    END-IF
    MOVE FUNCTION TRIM(L-PARAMETERS) TO WS-GUARD
    EVALUATE WS-GUARD
        WHEN SPACES
        WHEN "web"
            CALL "AuthCheck" USING WS-CHECK
        WHEN "sanctum"
            CALL "SanctumAuthenticate" USING HTTP-REQUEST WS-CHECK
                WS-MESSAGE
            IF WS-MESSAGE NOT = SPACES
                CALL "Abort" USING HTTP-RESPONSE "500" WS-MESSAGE
                MOVE "Y" TO RES-HALTED
                GOBACK
            END-IF
        WHEN OTHER
            MOVE SPACES TO WS-MESSAGE
            STRING "Auth guard [" FUNCTION TRIM(WS-GUARD)
                   "] is not defined." DELIMITED BY SIZE
                INTO WS-MESSAGE
            END-STRING
            CALL "Abort" USING HTTP-RESPONSE "500" WS-MESSAGE
            MOVE "Y" TO RES-HALTED
            GOBACK
    END-EVALUATE
    IF WS-CHECK = "Y"
        GOBACK
    END-IF
    IF RES-ERRORS-AS-JSON
        CALL "Abort" USING HTTP-RESPONSE "401" "Unauthenticated."
        MOVE "Y" TO RES-HALTED
        GOBACK
    END-IF
    IF REQ-METHOD = "GET"
        PERFORM REMEMBER-INTENDED-URL
    END-IF
    CALL "Redirect" USING HTTP-RESPONSE "/login"
    MOVE "Y" TO RES-HALTED
    GOBACK.

REMEMBER-INTENDED-URL.
    *> Only a local path that fits whole. "//host/x" would send the
    *> browser to another site after login, so it is not kept.
    MOVE SPACES TO WS-URL
    IF REQ-QUERY = SPACES
        MOVE REQ-PATH TO WS-URL
    ELSE
        STRING FUNCTION TRIM(REQ-PATH) "?" FUNCTION TRIM(REQ-QUERY)
            DELIMITED BY SIZE INTO WS-URL
        END-STRING
    END-IF
    MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-URL TRAILING)) TO WS-URL-LEN
    CALL "SessionForget" USING "url.intended"
    IF WS-URL-LEN > 0 AND WS-URL-LEN <= 256
        IF WS-URL(1:1) = "/" AND WS-URL(2:1) NOT = "/"
                             AND WS-URL(2:1) NOT = "\"
            CALL "SessionPut" USING "url.intended" WS-URL(1:WS-URL-LEN)
        END-IF
    END-IF.
END PROGRAM Authenticate.


IDENTIFICATION DIVISION.
PROGRAM-ID. RedirectIfAuthenticated.
DATA DIVISION.
WORKING-STORAGE SECTION.
01 WS-CHECK                     PIC X.
LINKAGE SECTION.
COPY "request.cpy".
COPY "response.cpy".
01 L-PHASE                      PIC X(8).
PROCEDURE DIVISION USING HTTP-REQUEST HTTP-RESPONSE L-PHASE.
    *> The "guest" middleware: the login and register pages are for
    *> guests; someone already logged in goes to their dashboard
    IF L-PHASE NOT = "before"
        GOBACK
    END-IF
    CALL "AuthCheck" USING WS-CHECK
    IF WS-CHECK = "Y"
        CALL "Redirect" USING HTTP-RESPONSE "/dashboard"
        MOVE "Y" TO RES-HALTED
    END-IF
    GOBACK.
END PROGRAM RedirectIfAuthenticated.
