*> ===============================================================
*> AuthModelTest: AUTH_MODEL, config/auth.php's provider model. The
*> guards find the logged-in row through whichever model it names.
*> TestAccount (tests/Fixtures/Models) is a plain generated model:
*> it can "find" and little else, which is all a model whose rows
*> only log in with API tokens needs.
*> ===============================================================
IDENTIFICATION DIVISION.
PROGRAM-ID. AuthModelTest.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "request.cpy".
COPY "response.cpy".
COPY "model.cpy".
COPY "test_account.cpy".
01 WS-ACCOUNT                   PIC X(32).
01 WS-TOKEN                     PIC X(64).
01 WS-RESULT                    PIC X.
01 WS-ERROR                     PIC X(256).
01 WS-ID                        PIC X(32).
01 WS-MODEL                     PIC X(64).
01 WS-CODE                      PIC 9(4).
PROCEDURE DIVISION.
    CALL "RefreshDatabase"
    CALL "ResetSession"
    INITIALIZE MODEL-CALL
    MOVE "fresh" TO MC-OP
    CALL "TestAccount" USING MODEL-CALL
    INITIALIZE TEST-ACCOUNT-RECORD
    MOVE "Build server" TO TEST-ACCOUNT-NAME
    INITIALIZE MODEL-CALL
    MOVE "create" TO MC-OP
    MOVE TEST-ACCOUNT-RECORD TO MC-RECORD
    CALL "TestAccount" USING MODEL-CALL
    MOVE MC-ID TO WS-ACCOUNT

    CALL "It" USING "is the User model unless AUTH_MODEL names another"
    SET ENVIRONMENT "AUTH_MODEL" TO " "
    CALL "AuthModel" USING WS-MODEL
    CALL "AssertEquals" USING "User" WS-MODEL
    SET ENVIRONMENT "AUTH_MODEL" TO "TestAccount"
    CALL "AuthModel" USING WS-MODEL
    CALL "AssertEquals" USING "TestAccount" WS-MODEL

    CALL "It" USING "logs an API token in as a row of that model"
    CALL "CreateToken" USING WS-ACCOUNT "ci" WS-TOKEN
    MOVE RETURN-CODE TO WS-CODE
    CALL "AssertEquals" USING "0" WS-CODE
    PERFORM SANCTUM-GUARD
    CALL "AssertEquals" USING "Y" WS-RESULT
    CALL "AssertEquals" USING " " WS-ERROR
    CALL "AuthId" USING WS-ID
    CALL "AssertEquals" USING WS-ACCOUNT WS-ID

    CALL "It" USING "logs a session in through that model"
    CALL "ActingAs" USING WS-ACCOUNT
    CALL "Get" USING HTTP-RESPONSE "/dashboard"
    CALL "AssertStatus" USING HTTP-RESPONSE "200"
    *> The same session is a guest's to the User model: the users
    *> table is empty
    SET ENVIRONMENT "AUTH_MODEL" TO " "
    CALL "Get" USING HTTP-RESPONSE "/dashboard"
    CALL "AssertRedirect" USING HTTP-RESPONSE "/login"
    SET ENVIRONMENT "AUTH_MODEL" TO "TestAccount"

    CALL "It" USING "treats a row deleted since as a guest"
    INITIALIZE MODEL-CALL
    MOVE "delete" TO MC-OP
    MOVE WS-ACCOUNT TO MC-VALUE
    CALL "TestAccount" USING MODEL-CALL
    CALL "AssertEquals" USING "Y" MC-FOUND
    PERFORM SANCTUM-GUARD
    CALL "AssertEquals" USING "N" WS-RESULT
    CALL "AssertEquals" USING " " WS-ERROR
    CALL "Get" USING HTTP-RESPONSE "/dashboard"
    CALL "AssertRedirect" USING HTTP-RESPONSE "/login"
    CALL "WithToken" USING WS-TOKEN
    CALL "GetJson" USING HTTP-RESPONSE "/api/user"
    CALL "AssertStatus" USING HTTP-RESPONSE "401"

    CALL "It" USING "is an error when no program has the model's name"
    SET ENVIRONMENT "AUTH_MODEL" TO "NoSuchModel"
    PERFORM SANCTUM-GUARD
    CALL "AssertEquals" USING "N" WS-RESULT
    CALL "AssertEquals" USING
        "Auth model [NoSuchModel] was not found. Run make if it is new."
        WS-ERROR
    CALL "WithToken" USING WS-TOKEN
    CALL "GetJson" USING HTTP-RESPONSE "/api/user"
    CALL "AssertStatus" USING HTTP-RESPONSE "500"

    CALL "It" USING "refuses a name longer than a program name can be"
    SET ENVIRONMENT "AUTH_MODEL"
        TO "AModelNameOfMoreThanThirtyOneCharacters"
    PERFORM SANCTUM-GUARD
    CALL "AssertEquals" USING "N" WS-RESULT
    CALL "AssertStringContains" USING
        "longer than a program name can be (31 characters)" WS-ERROR

    SET ENVIRONMENT "AUTH_MODEL" TO " "
    GOBACK.

SANCTUM-GUARD.
    *> What auth:sanctum does with the request: who is its token's?
    CALL "MakeJsonRequest" USING HTTP-REQUEST "GET" "/api/user" " "
    MOVE SPACES TO REQ-AUTHORIZATION
    STRING "Bearer " FUNCTION TRIM(WS-TOKEN)
        DELIMITED BY SIZE INTO REQ-AUTHORIZATION
    END-STRING
    CALL "SanctumAuthenticate" USING HTTP-REQUEST WS-RESULT WS-ERROR.
END PROGRAM AuthModelTest.
