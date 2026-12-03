*> ===============================================================
*> ApiTokenController: API tokens, as Sanctum's docs issue them.
*>   POST   /api/tokens          store    email, password and a
*>                                        device_name in; 201 and
*>                                        {"token": "1|..."} out
*>   DELETE /api/tokens/current  destroy  revoke the token this
*>                                        request came with: 204
*>
*> Wrong credentials are a 422 on "email", the same for a wrong
*> email and a wrong password. Logging in here and on the login page
*> count towards one limit: five tries a minute per email and
*> address.
*> ===============================================================
IDENTIFICATION DIVISION.
PROGRAM-ID. ApiTokenController.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "validation.cpy".
COPY "model.cpy".
01 WS-EMAIL                     PIC X(256).
01 WS-PASSWORD                  PIC X(256).
01 WS-DEVICE-NAME               PIC X(64).
01 WS-USER-ID                   PIC X(32).
01 WS-OUTCOME                   PIC 9.
01 WS-THROTTLE-KEY              PIC X(320).
01 WS-TOO-MANY                  PIC X.
01 WS-SECONDS                   PIC 9(9).
01 WS-SECONDS-TEXT              PIC Z(8)9.
01 WS-MESSAGE                   PIC X(120).
01 WS-TOKEN                     PIC X(64).
01 WS-TOKEN-ID                  PIC X(32).
LINKAGE SECTION.
COPY "request.cpy".
COPY "response.cpy".
PROCEDURE DIVISION USING HTTP-REQUEST HTTP-RESPONSE.
    EVALUATE REQ-ACTION
        WHEN "store"
            PERFORM STORE-ACTION
        WHEN "destroy"
            PERFORM DESTROY-ACTION
        WHEN OTHER
            CALL "Abort" USING HTTP-RESPONSE "500"
                "ApiTokenController does not have that action."
    END-EVALUATE
    GOBACK.

*> POST /api/tokens
STORE-ACTION.
    INITIALIZE VALIDATION
    CALL "Rule" USING VALIDATION "email" "required|string|email"
    CALL "Rule" USING VALIDATION "password" "required|string"
    CALL "Rule" USING VALIDATION "device_name" "required|string|max:64"
    CALL "ValidateRequest" USING HTTP-REQUEST VALIDATION
    IF VAL-ERROR-COUNT > 0
        CALL "FailedValidation" USING HTTP-REQUEST VALIDATION
            HTTP-RESPONSE
        EXIT PARAGRAPH
    END-IF

    CALL "RequestInput" USING HTTP-REQUEST "email" WS-EMAIL
    PERFORM ENSURE-IS-NOT-RATE-LIMITED
    IF WS-TOO-MANY = "Y"
        EXIT PARAGRAPH
    END-IF
    *> Auth::validate(): the same check as logging in, but nobody is
    *> logged in, and there is no session to put them in
    CALL "RequestInput" USING HTTP-REQUEST "password" WS-PASSWORD
    CALL "AuthValidate" USING WS-EMAIL WS-PASSWORD WS-USER-ID
    MOVE RETURN-CODE TO WS-OUTCOME
    MOVE SPACES TO WS-PASSWORD
    EVALUATE WS-OUTCOME
        WHEN 0
            CALL "RateLimiterClear" USING WS-THROTTLE-KEY
            PERFORM ISSUE-TOKEN
        WHEN 1
            CALL "RateLimiterHit" USING WS-THROTTLE-KEY "60"
            IF RETURN-CODE NOT = 0
                CALL "Abort" USING HTTP-RESPONSE "500"
                    "Could not write to the cache. Is storage/framework/cache writable?"
                EXIT PARAGRAPH
            END-IF
            CALL "ValidationException" USING HTTP-REQUEST HTTP-RESPONSE
                "email" "The provided credentials are incorrect."
        WHEN OTHER
            CALL "Abort" USING HTTP-RESPONSE "500"
                "Could not check the credentials. Run ./artisan migrate?"
    END-EVALUATE.

ISSUE-TOKEN.
    *> $user->createToken($request->device_name)->plainTextToken.
    *> The only time the token is ever shown.
    CALL "RequestInput" USING HTTP-REQUEST "device_name" WS-DEVICE-NAME
    CALL "CreateToken" USING WS-USER-ID WS-DEVICE-NAME WS-TOKEN
    IF RETURN-CODE NOT = 0
        CALL "Abort" USING HTTP-RESPONSE "500"
            "Could not create the token. Run ./artisan migrate?"
        EXIT PARAGRAPH
    END-IF
    CALL "JsonResponse" USING HTTP-RESPONSE "201"
    CALL "JsonObject" USING HTTP-RESPONSE " "
    CALL "JsonString" USING HTTP-RESPONSE "token" WS-TOKEN
    CALL "JsonEnd" USING HTTP-RESPONSE
    MOVE SPACES TO WS-TOKEN.

ENSURE-IS-NOT-RATE-LIMITED.
    *> The login page's key (AuthenticatedSessionController): the
    *> email in lower case, "|", and the address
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
        CALL "ValidationException" USING HTTP-REQUEST HTTP-RESPONSE
            "email" WS-MESSAGE
    END-IF.

*> DELETE /api/tokens/current
DESTROY-ACTION.
    *> $request->user()->currentAccessToken()->delete()
    CALL "AuthCurrentToken" USING WS-TOKEN-ID
    INITIALIZE MODEL-CALL
    MOVE "delete" TO MC-OP
    MOVE WS-TOKEN-ID TO MC-VALUE
    CALL "PersonalAccessToken" USING MODEL-CALL
    IF MC-ERROR NOT = SPACES
        CALL "Abort" USING HTTP-RESPONSE "500" MC-ERROR
        EXIT PARAGRAPH
    END-IF
    CALL "NoContent" USING HTTP-RESPONSE.
END PROGRAM ApiTokenController.
