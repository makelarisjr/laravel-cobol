*> ===============================================================
*> ApiTest: routes/api.txt. Tokens, the sanctum guard, the users
*> API, and the JSON errors an API client sees. Ada (user 1) holds
*> the tokens; the users the tests create start at id 2.
*> ===============================================================
IDENTIFICATION DIVISION.
PROGRAM-ID. ApiTest.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "response.cpy".
COPY "model.cpy".
COPY "personal_access_token.cpy".
01 WS-ADA                       PIC X(32).
01 WS-GRACE                     PIC X(32).
01 WS-TOKEN                     PIC X(64).
01 WS-OTHER-TOKEN               PIC X(64).
01 WS-GRACE-TOKEN               PIC X(64).
01 WS-SECRET                    PIC X(64).
01 WS-HASH                      PIC X(64).
01 WS-VALUE                     PIC X(256).
01 WS-COUNT                     PIC 9(4).
01 WS-ITEMS                     PIC 9(9).
COPY "user.cpy".
01 WS-NOW                       PIC 9(12).
01 WS-I                         PIC 9(4).
01 WS-I-EDIT                    PIC Z(3)9.
01 WS-I-TEXT                    PIC X(4).
01 WS-BODY                      PIC X(1024).
01 WS-201-CHARS                 PIC X(201) VALUE ALL "a".
PROCEDURE DIVISION.
    CALL "RefreshDatabase"
    CALL "ResetSession"
    CALL "CreateUser" USING "Ada Lovelace" "ada@example.com" "password"
        WS-ADA

    *> -----------------------------------------------------------
    *> Tokens
    *> -----------------------------------------------------------
    CALL "It" USING "issues a token for the right email and password"
    CALL "PostJson" USING HTTP-RESPONSE "/api/tokens"
        '{"email":"ada@example.com","password":"password",'
      & '"device_name":"Ada''s phone"}'
    CALL "AssertStatus" USING HTTP-RESPONSE "201"
    CALL "AssertHeader" USING HTTP-RESPONSE "Content-Type"
        "application/json"
    CALL "JsonGet" USING RES-BODY(1:RES-BODY-LEN) "token" WS-TOKEN
    *> "1|" and 40 hex digits
    CALL "AssertEquals" USING "1|" WS-TOKEN(1:2)
    MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-TOKEN)) TO WS-COUNT
    CALL "AssertEquals" USING "42" WS-COUNT
    CALL "AssertEquals" USING " " WS-TOKEN(43:1)

    CALL "It" USING "stores only the SHA-256 of the token's secret"
    INITIALIZE MODEL-CALL
    MOVE "find" TO MC-OP
    MOVE "1" TO MC-VALUE
    CALL "PersonalAccessToken" USING MODEL-CALL
    MOVE MC-RECORD TO TOKEN-RECORD
    CALL "AssertEquals" USING "Y" MC-FOUND
    CALL "AssertEquals" USING WS-ADA TOKEN-USER-ID
    CALL "AssertEquals" USING "Ada's phone" TOKEN-NAME
    MOVE WS-TOKEN(3:40) TO WS-SECRET
    CALL "TokenHash" USING WS-SECRET WS-HASH
    CALL "AssertEquals" USING WS-HASH TOKEN-HASH
    CALL "AssertEquals" USING "0" TOKEN-LAST-USED-AT
    *> sha256("abc"), as PHP's hash('sha256', 'abc') gives it
    CALL "TokenHash" USING "abc" WS-HASH
    CALL "AssertEquals" USING
        "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"
        WS-HASH

    CALL "It" USING "refuses a wrong password, and an unknown email, alike"
    CALL "PostJson" USING HTTP-RESPONSE "/api/tokens"
        '{"email":"ada@example.com","password":"wrong","device_name":"x"}'
    CALL "AssertStatus" USING HTTP-RESPONSE "422"
    CALL "AssertJsonValidationErrors" USING HTTP-RESPONSE "email"
    CALL "AssertJsonPath" USING HTTP-RESPONSE "errors.email.0"
        "The provided credentials are incorrect."
    CALL "AssertJsonPath" USING HTTP-RESPONSE "message"
        "The provided credentials are incorrect."
    CALL "PostJson" USING HTTP-RESPONSE "/api/tokens"
        '{"email":"nobody@example.com","password":"password","device_name":"x"}'
    CALL "AssertStatus" USING HTTP-RESPONSE "422"
    CALL "AssertJsonPath" USING HTTP-RESPONSE "errors.email.0"
        "The provided credentials are incorrect."

    CALL "It" USING "validates the token request: every field, by type"
    CALL "PostJson" USING HTTP-RESPONSE "/api/tokens"
        '{"email":"ada@example.com","password":12345678}'
    CALL "AssertStatus" USING HTTP-RESPONSE "422"
    CALL "AssertJsonPath" USING HTTP-RESPONSE "message"
        "The password field must be a string. (and 1 more error)"
    CALL "AssertJsonPath" USING HTTP-RESPONSE "errors.device_name.0"
        "The device name field is required."
    CALL "AssertJsonMissingPath" USING HTTP-RESPONSE "errors.email"

    CALL "It" USING "locks an email out after five wrong passwords, as the login page does"
    CALL "FreezeTime"
    PERFORM 5 TIMES
        CALL "PostJson" USING HTTP-RESPONSE "/api/tokens"
            '{"email":"ada@example.com","password":"wrong","device_name":"x"}'
    END-PERFORM
    CALL "PostJson" USING HTTP-RESPONSE "/api/tokens"
        '{"email":"ada@example.com","password":"password","device_name":"x"}'
    CALL "AssertStatus" USING HTTP-RESPONSE "422"
    CALL "AssertJsonPath" USING HTTP-RESPONSE "errors.email.0"
        "Too many login attempts. Please try again in 60 seconds."
    *> One limit for both doors: the login page is locked too
    CALL "Get" USING HTTP-RESPONSE "/login"
    CALL "PostForm" USING HTTP-RESPONSE "/login"
        "email=ada%40example.com&password=password"
    CALL "AssertRedirect" USING HTTP-RESPONSE "/login"
    CALL "AssertSessionHasErrors" USING "email"
    CALL "AssertGuest"
    CALL "ResetSession"

    CALL "It" USING "answers the seventh token request in a minute with a JSON 429"
    CALL "FreezeTime"
    PERFORM 6 TIMES
        CALL "PostJson" USING HTTP-RESPONSE "/api/tokens" '{}'
    END-PERFORM
    CALL "AssertStatus" USING HTTP-RESPONSE "422"
    CALL "PostJson" USING HTTP-RESPONSE "/api/tokens" '{}'
    CALL "AssertStatus" USING HTTP-RESPONSE "429"
    CALL "AssertExactJson" USING HTTP-RESPONSE
        '{"message":"Too Many Attempts."}'
    CALL "AssertHeader" USING HTTP-RESPONSE "Retry-After" "60"

    *> -----------------------------------------------------------
    *> The sanctum guard
    *> -----------------------------------------------------------
    CALL "It" USING "lets a request with the token in, as the token's user"
    CALL "WithToken" USING WS-TOKEN
    CALL "GetJson" USING HTTP-RESPONSE "/api/user"
    CALL "AssertStatus" USING HTTP-RESPONSE "200"
    CALL "AssertJsonPath" USING HTTP-RESPONSE "id" "1"
    CALL "AssertJsonType" USING HTTP-RESPONSE "id" "number"
    CALL "AssertJsonPath" USING HTTP-RESPONSE "name" "Ada Lovelace"
    CALL "AssertJsonPath" USING HTTP-RESPONSE "email" "ada@example.com"
    CALL "AssertJsonPath" USING HTTP-RESPONSE "newsletter" "false"
    CALL "AssertJsonType" USING HTTP-RESPONSE "bio" "null"
    CALL "AssertJsonMissingPath" USING HTTP-RESPONSE "password"

    CALL "It" USING "records when a token was last used"
    CALL "FreezeTime"
    CALL "Clock" USING "now" WS-NOW
    CALL "WithToken" USING WS-TOKEN
    CALL "GetJson" USING HTTP-RESPONSE "/api/user"
    CALL "AssertStatus" USING HTTP-RESPONSE "200"
    INITIALIZE MODEL-CALL
    MOVE "find" TO MC-OP
    MOVE "1" TO MC-VALUE
    CALL "PersonalAccessToken" USING MODEL-CALL
    MOVE MC-RECORD TO TOKEN-RECORD
    CALL "AssertEquals" USING WS-NOW TOKEN-LAST-USED-AT

    CALL "It" USING "answers a request without a token with a JSON 401"
    CALL "GetJson" USING HTTP-RESPONSE "/api/user"
    CALL "AssertStatus" USING HTTP-RESPONSE "401"
    CALL "AssertExactJson" USING HTTP-RESPONSE
        '{"message":"Unauthenticated."}'
    *> Even one that did not ask for JSON: it is an API route
    CALL "Get" USING HTTP-RESPONSE "/api/user"
    CALL "AssertStatus" USING HTTP-RESPONSE "401"
    CALL "AssertExactJson" USING HTTP-RESPONSE
        '{"message":"Unauthenticated."}'

    CALL "It" USING "refuses a wrong secret, an unknown id and a malformed token"
    MOVE WS-TOKEN TO WS-VALUE
    MOVE "0" TO WS-VALUE(42:1)
    IF WS-VALUE = WS-TOKEN
        MOVE "1" TO WS-VALUE(42:1)
    END-IF
    CALL "WithToken" USING WS-VALUE
    CALL "GetJson" USING HTTP-RESPONSE "/api/user"
    CALL "AssertStatus" USING HTTP-RESPONSE "401"
    MOVE WS-TOKEN TO WS-VALUE
    MOVE "9" TO WS-VALUE(1:1)
    CALL "WithToken" USING WS-VALUE
    CALL "GetJson" USING HTTP-RESPONSE "/api/user"
    CALL "AssertStatus" USING HTTP-RESPONSE "401"
    CALL "WithToken" USING WS-TOKEN(3:40)
    CALL "GetJson" USING HTTP-RESPONSE "/api/user"
    CALL "AssertStatus" USING HTTP-RESPONSE "401"
    CALL "WithToken" USING "1|"
    CALL "GetJson" USING HTTP-RESPONSE "/api/user"
    CALL "AssertStatus" USING HTTP-RESPONSE "401"
    CALL "WithToken" USING "x1|abc"
    CALL "GetJson" USING HTTP-RESPONSE "/api/user"
    CALL "AssertStatus" USING HTTP-RESPONSE "401"
    MOVE SPACES TO WS-VALUE
    STRING "Basic " WS-TOKEN DELIMITED BY SIZE INTO WS-VALUE
    END-STRING
    CALL "WithHeader" USING "Authorization" WS-VALUE
    CALL "GetJson" USING HTTP-RESPONSE "/api/user"
    CALL "AssertStatus" USING HTTP-RESPONSE "401"

    CALL "It" USING "refuses a token whose user is gone"
    CALL "CreateToken" USING "77" "orphan" WS-VALUE
    CALL "WithToken" USING WS-VALUE
    CALL "GetJson" USING HTTP-RESPONSE "/api/users"
    CALL "AssertStatus" USING HTTP-RESPONSE "401"

    CALL "It" USING "keeps tokens and sessions apart"
    *> A token does not open the web pages...
    CALL "WithToken" USING WS-TOKEN
    CALL "Get" USING HTTP-RESPONSE "/dashboard"
    CALL "AssertRedirect" USING HTTP-RESPONSE "/login"
    *> ...and a logged-in browser is no API client
    CALL "WithHeader" USING "Authorization" " "
    CALL "ActingAs" USING WS-ADA
    CALL "GetJson" USING HTTP-RESPONSE "/api/user"
    CALL "AssertStatus" USING HTTP-RESPONSE "401"
    CALL "ResetSession"

    CALL "It" USING "starts no session for API routes"
    CALL "WithToken" USING WS-TOKEN
    CALL "GetJson" USING HTTP-RESPONSE "/api/user"
    CALL "AssertStatus" USING HTTP-RESPONSE "200"
    CALL "AssertHeaderMissing" USING HTTP-RESPONSE "Set-Cookie"

    CALL "It" USING "stops taking a token SANCTUM_EXPIRATION minutes after it was made"
    SET ENVIRONMENT "SANCTUM_EXPIRATION" TO "60"
    CALL "FreezeTime"
    CALL "CreateToken" USING WS-ADA "laptop" WS-OTHER-TOKEN
    CALL "Travel" USING "3599"
    CALL "WithToken" USING WS-OTHER-TOKEN
    CALL "GetJson" USING HTTP-RESPONSE "/api/user"
    CALL "AssertStatus" USING HTTP-RESPONSE "200"
    CALL "Travel" USING "1"
    CALL "GetJson" USING HTTP-RESPONSE "/api/user"
    CALL "AssertStatus" USING HTTP-RESPONSE "401"
    *> Unset (or 0): tokens last until they are deleted
    SET ENVIRONMENT "SANCTUM_EXPIRATION" TO "0"
    CALL "GetJson" USING HTTP-RESPONSE "/api/user"
    CALL "AssertStatus" USING HTTP-RESPONSE "200"

    CALL "It" USING "fails loudly when SANCTUM_EXPIRATION is not a number"
    SET ENVIRONMENT "SANCTUM_EXPIRATION" TO "an hour"
    CALL "WithToken" USING WS-TOKEN
    CALL "GetJson" USING HTTP-RESPONSE "/api/user"
    CALL "AssertStatus" USING HTTP-RESPONSE "500"
    CALL "AssertJsonPath" USING HTTP-RESPONSE "message"
        "SANCTUM_EXPIRATION must be a whole number of minutes."
    SET ENVIRONMENT "SANCTUM_EXPIRATION" TO " "

    CALL "It" USING "revokes the token a request came with, and only that one"
    CALL "WithToken" USING WS-OTHER-TOKEN
    CALL "DeleteJson" USING HTTP-RESPONSE "/api/tokens/current"
    CALL "AssertNoContent" USING HTTP-RESPONSE
    CALL "AssertHeaderMissing" USING HTTP-RESPONSE "Content-Type"
    CALL "GetJson" USING HTTP-RESPONSE "/api/user"
    CALL "AssertStatus" USING HTTP-RESPONSE "401"
    CALL "WithToken" USING WS-TOKEN
    CALL "GetJson" USING HTTP-RESPONSE "/api/user"
    CALL "AssertStatus" USING HTTP-RESPONSE "200"

    *> -----------------------------------------------------------
    *> The users API
    *> -----------------------------------------------------------
    CALL "It" USING "lists the users"
    CALL "SanctumActingAs" USING WS-ADA
    CALL "GetJson" USING HTTP-RESPONSE "/api/users"
    CALL "AssertStatus" USING HTTP-RESPONSE "200"
    CALL "AssertJsonCount" USING HTTP-RESPONSE "1" "data"
    CALL "AssertJsonPath" USING HTTP-RESPONSE "data.0.email"
        "ada@example.com"
    CALL "AssertJsonPath" USING HTTP-RESPONSE "meta.truncated" "false"

    CALL "It" USING "creates a user: 201, and the user"
    CALL "SanctumActingAs" USING WS-ADA
    CALL "PostJson" USING HTTP-RESPONSE "/api/users"
        '{"name":"Grace Hopper","email":"grace@example.com",'
      & '"role":"admin","newsletter":true,"bio":"COBOL\/ \u00e9"}'
    CALL "AssertStatus" USING HTTP-RESPONSE "201"
    CALL "AssertJsonPath" USING HTTP-RESPONSE "data.id" "2"
    CALL "AssertJsonPath" USING HTTP-RESPONSE "data.name" "Grace Hopper"
    CALL "AssertJsonPath" USING HTTP-RESPONSE "data.role" "admin"
    CALL "AssertJsonPath" USING HTTP-RESPONSE "data.newsletter" "true"
    CALL "AssertJsonPath" USING HTTP-RESPONSE "data.bio" X"434F424F4C2F20C3A9"
    CALL "AssertSee" USING HTTP-RESPONSE '"bio":"COBOL\/ \u00e9"'
    CALL "AssertJsonMissingPath" USING HTTP-RESPONSE "data.password"
    MOVE "2" TO WS-GRACE

    CALL "It" USING "validates a new user: 422 with every error"
    CALL "SanctumActingAs" USING WS-ADA
    CALL "PostJson" USING HTTP-RESPONSE "/api/users"
        '{"name":["Grace"],"email":"grace@example.com","role":"boss",'
      & '"newsletter":"yes"}'
    CALL "AssertStatus" USING HTTP-RESPONSE "422"
    CALL "AssertJsonPath" USING HTTP-RESPONSE "message"
        "The name field must be a string. (and 3 more errors)"
    CALL "AssertJsonPath" USING HTTP-RESPONSE "errors.email.0"
        "The email has already been taken."
    CALL "AssertJsonPath" USING HTTP-RESPONSE "errors.role.0"
        "The selected role is invalid."
    CALL "AssertJsonPath" USING HTTP-RESPONSE "errors.newsletter.0"
        "The newsletter field must be true or false."
    CALL "AssertJsonMissingPath" USING HTTP-RESPONSE "errors.bio"
    *> Nothing was created
    CALL "GetJson" USING HTTP-RESPONSE "/api/users"
    CALL "AssertJsonCount" USING HTTP-RESPONSE "2" "data"

    CALL "It" USING "refuses a body that is not a JSON object"
    CALL "SanctumActingAs" USING WS-ADA
    CALL "PostJson" USING HTTP-RESPONSE "/api/users"
        '{"name":"Grace","email":"g2@example.com","role":"admin"'
    CALL "AssertStatus" USING HTTP-RESPONSE "422"
    CALL "AssertJsonValidationErrors" USING HTTP-RESPONSE "name"
    CALL "PostJson" USING HTTP-RESPONSE "/api/users" '["name"]'
    CALL "AssertStatus" USING HTTP-RESPONSE "422"

    CALL "It" USING "shows one user, or a JSON 404"
    CALL "SanctumActingAs" USING WS-ADA
    CALL "GetJson" USING HTTP-RESPONSE "/api/users/2"
    CALL "AssertStatus" USING HTTP-RESPONSE "200"
    CALL "AssertJsonPath" USING HTTP-RESPONSE "data.email"
        "grace@example.com"
    CALL "GetJson" USING HTTP-RESPONSE "/api/users/99"
    CALL "AssertStatus" USING HTTP-RESPONSE "404"
    CALL "AssertExactJson" USING HTTP-RESPONSE
        '{"message":"No query results for model [App\\Models\\User] 99"}'

    CALL "It" USING "updates only the fields a PATCH sends"
    CALL "SanctumActingAs" USING WS-ADA
    CALL "PatchJson" USING HTTP-RESPONSE "/api/users/2"
        '{"name":"Rear Admiral Hopper","bio":null}'
    CALL "AssertStatus" USING HTTP-RESPONSE "200"
    CALL "AssertJsonPath" USING HTTP-RESPONSE "data.name"
        "Rear Admiral Hopper"
    CALL "AssertJsonPath" USING HTTP-RESPONSE "data.email"
        "grace@example.com"
    CALL "AssertJsonPath" USING HTTP-RESPONSE "data.role" "admin"
    CALL "AssertJsonPath" USING HTTP-RESPONSE "data.newsletter" "true"
    CALL "AssertJsonType" USING HTTP-RESPONSE "data.bio" "null"

    CALL "It" USING "validates the fields an update sends, and only those"
    CALL "SanctumActingAs" USING WS-ADA
    MOVE SPACES TO WS-BODY
    STRING '{"email":"ada@example.com","bio":"' WS-201-CHARS '"}'
        DELIMITED BY SIZE INTO WS-BODY
    END-STRING
    CALL "PutJson" USING HTTP-RESPONSE "/api/users/2" WS-BODY
    CALL "AssertStatus" USING HTTP-RESPONSE "422"
    CALL "AssertJsonPath" USING HTTP-RESPONSE "errors.email.0"
        "The email has already been taken."
    CALL "AssertJsonPath" USING HTTP-RESPONSE "errors.bio.0"
        "The bio field must not be greater than 200 characters."
    CALL "AssertJsonCount" USING HTTP-RESPONSE "2" "errors"
    *> Keeping your own email is fine; a present field can't be empty
    CALL "PutJson" USING HTTP-RESPONSE "/api/users/2"
        '{"email":"grace@example.com","newsletter":0}'
    CALL "AssertStatus" USING HTTP-RESPONSE "200"
    CALL "AssertJsonPath" USING HTTP-RESPONSE "data.newsletter" "false"
    CALL "PatchJson" USING HTTP-RESPONSE "/api/users/2" '{"name":""}'
    CALL "AssertStatus" USING HTTP-RESPONSE "422"
    CALL "AssertJsonPath" USING HTTP-RESPONSE "errors.name.0"
        "The name field is required."

    CALL "It" USING "deletes a user, and their tokens with them"
    CALL "CreateToken" USING WS-GRACE "tablet" WS-GRACE-TOKEN
    CALL "CreateToken" USING WS-GRACE "phone" WS-OTHER-TOKEN
    CALL "WithToken" USING WS-GRACE-TOKEN
    CALL "GetJson" USING HTTP-RESPONSE "/api/user"
    CALL "AssertStatus" USING HTTP-RESPONSE "200"
    CALL "SanctumActingAs" USING WS-ADA
    CALL "DeleteJson" USING HTTP-RESPONSE "/api/users/2"
    CALL "AssertNoContent" USING HTTP-RESPONSE
    CALL "GetJson" USING HTTP-RESPONSE "/api/users/2"
    CALL "AssertStatus" USING HTTP-RESPONSE "404"
    *> A new user is given id 2 again; Grace's token must not work
    CALL "CreateUser" USING "Margaret Hamilton" "margaret@example.com"
        " " WS-VALUE
    CALL "AssertEquals" USING "2" WS-VALUE
    CALL "WithToken" USING WS-GRACE-TOKEN
    CALL "GetJson" USING HTTP-RESPONSE "/api/user"
    CALL "AssertStatus" USING HTTP-RESPONSE "401"
    CALL "WithToken" USING WS-OTHER-TOKEN
    CALL "GetJson" USING HTTP-RESPONSE "/api/user"
    CALL "AssertStatus" USING HTTP-RESPONSE "401"

    CALL "It" USING "stops a long list before the response is full, and says so"
    *> 60 users whose bios are 200 control characters: each one is
    *> \u0001 in JSON, so every row is over a kilobyte
    PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > 60
        MOVE WS-I TO WS-I-EDIT
        MOVE FUNCTION TRIM(WS-I-EDIT) TO WS-I-TEXT
        INITIALIZE USER-RECORD
        MOVE "Bulk" TO USER-NAME
        STRING "bulk" FUNCTION TRIM(WS-I-TEXT) "@example.com"
            DELIMITED BY SIZE INTO USER-EMAIL
        END-STRING
        MOVE "member" TO USER-ROLE
        MOVE "0" TO USER-NEWSLETTER
        MOVE ALL X"01" TO USER-BIO
        INITIALIZE MODEL-CALL
        MOVE "create" TO MC-OP
        MOVE USER-RECORD TO MC-RECORD
        CALL "User" USING MODEL-CALL
    END-PERFORM
    CALL "SanctumActingAs" USING WS-ADA
    CALL "GetJson" USING HTTP-RESPONSE "/api/users"
    CALL "AssertStatus" USING HTTP-RESPONSE "200"
    CALL "AssertJsonPath" USING HTTP-RESPONSE "meta.truncated" "true"
    CALL "AssertSee" USING HTTP-RESPONSE '"bio":"\u0001\u0001\u0001'
    MOVE 0 TO WS-ITEMS
    CALL "JsonCount" USING RES-BODY(1:RES-BODY-LEN) "data" WS-ITEMS
    IF WS-ITEMS < 10 OR WS-ITEMS >= 62
        CALL "RecordFailure" USING
            "Expected a long but cut-short list of users."
    END-IF

    *> -----------------------------------------------------------
    *> Errors an API client reads
    *> -----------------------------------------------------------
    CALL "It" USING "answers an unknown API route with a JSON 404"
    CALL "Get" USING HTTP-RESPONSE "/api/nothing-here"
    CALL "AssertStatus" USING HTTP-RESPONSE "404"
    CALL "AssertExactJson" USING HTTP-RESPONSE
        '{"message":"The route api\/nothing-here could not be found."}'

    CALL "It" USING "answers the wrong method with a JSON 405 and an Allow header"
    CALL "SanctumActingAs" USING WS-ADA
    CALL "PostJson" USING HTTP-RESPONSE "/api/user" '{}'
    CALL "AssertStatus" USING HTTP-RESPONSE "405"
    CALL "AssertHeader" USING HTTP-RESPONSE "Allow" "GET, HEAD"
    CALL "AssertJsonPath" USING HTTP-RESPONSE "message"
        "The POST method is not supported for route api/user. Supported methods: GET, HEAD."
    CALL "DeleteJson" USING HTTP-RESPONSE "/api/users"
    CALL "AssertStatus" USING HTTP-RESPONSE "405"
    CALL "AssertHeader" USING HTTP-RESPONSE "Allow" "GET, HEAD, POST"

    CALL "FinishTest"
    GOBACK.
END PROGRAM ApiTest.
