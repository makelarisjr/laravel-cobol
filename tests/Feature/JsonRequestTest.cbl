*> ===============================================================
*> JsonRequestTest: requests with JSON in them. A JSON body as
*> input, the rules that look at JSON types, who wants JSON back,
*> bearer tokens, and the errors a JSON client gets from web routes.
*> ===============================================================
IDENTIFICATION DIVISION.
PROGRAM-ID. JsonRequestTest.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "testing.cpy".
COPY "request.cpy".
COPY "response.cpy".
COPY "validation.cpy".
01 WS-VALUE                     PIC X(256).
01 WS-RESULT                    PIC X.
01 WS-TOKEN                     PIC X(256).
01 WS-BODY                      PIC X(2048).
01 WS-PTR                       PIC 9(4).
01 WS-I                         PIC 9(4).
01 WS-I-EDIT                    PIC Z(3)9.
*> CHECK-RULE: WS-FIELD's WS-RULES against WS-JSON; WS-EXPECTED is
*> the error it should give, or spaces for none
01 WS-JSON                      PIC X(512).
01 WS-FIELD                     PIC X(32).
01 WS-RULES                     PIC X(128).
01 WS-EXPECTED                  PIC X(160).
01 WS-MESSAGE                   PIC X(300).
PROCEDURE DIVISION.
    CALL "RefreshDatabase"
    CALL "ResetSession"

    *> -----------------------------------------------------------
    *> A JSON body is the input
    *> -----------------------------------------------------------
    CALL "It" USING "reads each member of a JSON body as an input"
    CALL "MakeJsonRequest" USING HTTP-REQUEST "POST" "/x"
        '{"name": "  Ada  ", "age": 36, "admin": true, "off": false, '
      & '"bio": null, "tags": ["a", "b"], "meta": {"k": 1}}'
    CALL "RequestInput" USING HTTP-REQUEST "name" WS-VALUE
    CALL "AssertEquals" USING "Ada" WS-VALUE
    CALL "RequestInput" USING HTTP-REQUEST "age" WS-VALUE
    CALL "AssertEquals" USING "36" WS-VALUE
    *> true and false are a checkbox's "1" and "0"
    CALL "RequestInput" USING HTTP-REQUEST "admin" WS-VALUE
    CALL "AssertEquals" USING "1" WS-VALUE
    CALL "RequestInput" USING HTTP-REQUEST "off" WS-VALUE
    CALL "AssertEquals" USING "0" WS-VALUE
    *> null is there, and empty
    CALL "RequestInput" USING HTTP-REQUEST "bio" WS-VALUE
    CALL "AssertEquals" USING " " WS-VALUE
    CALL "RequestHas" USING HTTP-REQUEST "bio" WS-RESULT
    CALL "AssertEquals" USING "Y" WS-RESULT
    CALL "RequestHas" USING HTTP-REQUEST "email" WS-RESULT
    CALL "AssertEquals" USING "N" WS-RESULT
    *> Arrays and objects stay JSON, for JsonGet and JsonCount
    CALL "RequestInput" USING HTTP-REQUEST "tags" WS-VALUE
    CALL "AssertEquals" USING '["a", "b"]' WS-VALUE
    CALL "RequestInput" USING HTTP-REQUEST "meta" WS-VALUE
    CALL "JsonGet" USING WS-VALUE "k" WS-TOKEN
    CALL "AssertEquals" USING "1" WS-TOKEN

    CALL "It" USING "lets the body win over the query string, and keeps the last of a repeated key"
    CALL "MakeJsonRequest" USING HTTP-REQUEST "POST" "/x?name=Query&page=2"
        '{"name": "Body", "dup": 1, "dup": 2}'
    CALL "RequestInput" USING HTTP-REQUEST "name" WS-VALUE
    CALL "AssertEquals" USING "Body" WS-VALUE
    CALL "RequestInput" USING HTTP-REQUEST "page" WS-VALUE
    CALL "AssertEquals" USING "2" WS-VALUE
    CALL "RequestInput" USING HTTP-REQUEST "dup" WS-VALUE
    CALL "AssertEquals" USING "2" WS-VALUE

    CALL "It" USING "reads JSON under any JSON content type, and only then"
    CALL "FillRequest" USING HTTP-REQUEST "POST" "/x" '{"name": "Ada"}'
    MOVE "application/vnd.api+json" TO REQ-CONTENT-TYPE
    CALL "PrepareRequest" USING HTTP-REQUEST
    CALL "RequestInput" USING HTTP-REQUEST "name" WS-VALUE
    CALL "AssertEquals" USING "Ada" WS-VALUE
    CALL "FillRequest" USING HTTP-REQUEST "POST" "/x" '{"name": "Ada"}'
    MOVE "Application/JSON; charset=UTF-8" TO REQ-CONTENT-TYPE
    CALL "PrepareRequest" USING HTTP-REQUEST
    CALL "RequestInput" USING HTTP-REQUEST "name" WS-VALUE
    CALL "AssertEquals" USING "Ada" WS-VALUE
    CALL "FillRequest" USING HTTP-REQUEST "POST" "/x" '{"name": "Ada"}'
    MOVE "text/plain" TO REQ-CONTENT-TYPE
    CALL "PrepareRequest" USING HTTP-REQUEST
    CALL "RequestHas" USING HTTP-REQUEST "name" WS-RESULT
    CALL "AssertEquals" USING "N" WS-RESULT

    CALL "It" USING "gives no input for a body that is not a JSON object"
    MOVE '{"name": "Ada",}' TO WS-JSON
    PERFORM EXPECT-NO-INPUT
    MOVE '["name"]' TO WS-JSON
    PERFORM EXPECT-NO-INPUT
    MOVE '"name"' TO WS-JSON
    PERFORM EXPECT-NO-INPUT
    MOVE "name=Ada" TO WS-JSON
    PERFORM EXPECT-NO-INPUT

    CALL "It" USING "answers a JSON body with more fields than fit with 413"
    MOVE "{" TO WS-BODY
    MOVE 2 TO WS-PTR
    PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > 33
        MOVE WS-I TO WS-I-EDIT
        IF WS-I > 1
            STRING "," DELIMITED BY SIZE INTO WS-BODY WITH POINTER WS-PTR
            END-STRING
        END-IF
        STRING '"f' FUNCTION TRIM(WS-I-EDIT) '": 1'
            DELIMITED BY SIZE INTO WS-BODY WITH POINTER WS-PTR
        END-STRING
    END-PERFORM
    STRING "}" DELIMITED BY SIZE INTO WS-BODY WITH POINTER WS-PTR
    END-STRING
    CALL "PostJson" USING HTTP-RESPONSE "/api/tokens" WS-BODY
    CALL "AssertStatus" USING HTTP-RESPONSE "413"
    CALL "AssertJsonPath" USING HTTP-RESPONSE "message"
        "Content Too Large"
    *> Counted by members, not names: one name 33 times is too many
    MOVE "{" TO WS-BODY
    MOVE 2 TO WS-PTR
    PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > 33
        IF WS-I > 1
            STRING "," DELIMITED BY SIZE INTO WS-BODY WITH POINTER WS-PTR
            END-STRING
        END-IF
        STRING '"a": 1' DELIMITED BY SIZE INTO WS-BODY WITH POINTER WS-PTR
        END-STRING
    END-PERFORM
    STRING "}" DELIMITED BY SIZE INTO WS-BODY WITH POINTER WS-PTR
    END-STRING
    CALL "PostJson" USING HTTP-RESPONSE "/api/tokens" WS-BODY
    CALL "AssertStatus" USING HTTP-RESPONSE "413"

    *> -----------------------------------------------------------
    *> Rules that look at the JSON type
    *> -----------------------------------------------------------
    CALL "It" USING "wants a string to be a JSON string"
    MOVE "name" TO WS-FIELD
    MOVE "string" TO WS-RULES
    MOVE '{"name": "36"}' TO WS-JSON
    MOVE SPACES TO WS-EXPECTED
    PERFORM CHECK-RULE
    MOVE '{"name": 36}' TO WS-JSON
    MOVE "The name field must be a string." TO WS-EXPECTED
    PERFORM CHECK-RULE
    MOVE '{"name": ["Ada"]}' TO WS-JSON
    PERFORM CHECK-RULE
    MOVE '{"name": true}' TO WS-JSON
    PERFORM CHECK-RULE

    CALL "It" USING "checks integer, numeric and boolean as Laravel does"
    MOVE "age" TO WS-FIELD
    MOVE "integer" TO WS-RULES
    MOVE '{"age": 36}' TO WS-JSON
    MOVE SPACES TO WS-EXPECTED
    PERFORM CHECK-RULE
    MOVE '{"age": "-36"}' TO WS-JSON
    PERFORM CHECK-RULE
    MOVE '{"age": 36.5}' TO WS-JSON
    MOVE "The age field must be an integer." TO WS-EXPECTED
    PERFORM CHECK-RULE
    MOVE '{"age": "36 years"}' TO WS-JSON
    PERFORM CHECK-RULE
    MOVE "numeric" TO WS-RULES
    MOVE '{"age": 1.5e3}' TO WS-JSON
    MOVE SPACES TO WS-EXPECTED
    PERFORM CHECK-RULE
    MOVE '{"age": " 1.5"}' TO WS-JSON
    PERFORM CHECK-RULE
    MOVE '{"age": "1.5.5"}' TO WS-JSON
    MOVE "The age field must be a number." TO WS-EXPECTED
    PERFORM CHECK-RULE
    MOVE '{"age": [1]}' TO WS-JSON
    PERFORM CHECK-RULE
    MOVE "admin" TO WS-FIELD
    MOVE "boolean" TO WS-RULES
    MOVE '{"admin": false}' TO WS-JSON
    MOVE SPACES TO WS-EXPECTED
    PERFORM CHECK-RULE
    MOVE '{"admin": 1}' TO WS-JSON
    PERFORM CHECK-RULE
    MOVE '{"admin": "0"}' TO WS-JSON
    PERFORM CHECK-RULE
    MOVE '{"admin": "true"}' TO WS-JSON
    MOVE "The admin field must be true or false." TO WS-EXPECTED
    PERFORM CHECK-RULE
    MOVE '{"admin": 2}' TO WS-JSON
    PERFORM CHECK-RULE
    MOVE '{"admin": [true]}' TO WS-JSON
    PERFORM CHECK-RULE

    CALL "It" USING "compares numbers with min and max when the rule says they are numbers"
    MOVE "age" TO WS-FIELD
    MOVE "integer|max:120" TO WS-RULES
    MOVE '{"age": 120}' TO WS-JSON
    MOVE SPACES TO WS-EXPECTED
    PERFORM CHECK-RULE
    MOVE '{"age": 121}' TO WS-JSON
    MOVE "The age field must not be greater than 120." TO WS-EXPECTED
    PERFORM CHECK-RULE
    *> Huge numbers do not wrap around or get cut down to fit
    MOVE "numeric|max:120" TO WS-RULES
    MOVE '{"age": 1e400}' TO WS-JSON
    PERFORM CHECK-RULE
    MOVE '{"age": 12000000000000000000000000000000000000000}' TO WS-JSON
    PERFORM CHECK-RULE
    MOVE '{"age": -1e400}' TO WS-JSON
    MOVE SPACES TO WS-EXPECTED
    PERFORM CHECK-RULE
    MOVE "numeric|min:0.5" TO WS-RULES
    MOVE '{"age": 0.25}' TO WS-JSON
    MOVE "The age field must be at least 0.5." TO WS-EXPECTED
    PERFORM CHECK-RULE
    MOVE '{"age": "5e-1"}' TO WS-JSON
    MOVE SPACES TO WS-EXPECTED
    PERFORM CHECK-RULE
    MOVE "numeric|min:0.33" TO WS-RULES
    MOVE '{"age": 0.33}' TO WS-JSON
    PERFORM CHECK-RULE
    MOVE '{"age": 33e-2}' TO WS-JSON
    PERFORM CHECK-RULE
    MOVE '{"age": 0.329999}' TO WS-JSON
    MOVE "The age field must be at least 0.33." TO WS-EXPECTED
    PERFORM CHECK-RULE
    *> Tiny is not nothing, and nothing is not negative
    MOVE "numeric|min:0.0001" TO WS-RULES
    MOVE '{"age": 1e-280}' TO WS-JSON
    MOVE "The age field must be at least 0.0001." TO WS-EXPECTED
    PERFORM CHECK-RULE
    MOVE "numeric|min:0" TO WS-RULES
    MOVE '{"age": 1e-400}' TO WS-JSON
    MOVE SPACES TO WS-EXPECTED
    PERFORM CHECK-RULE
    MOVE '{"age": -1e-400}' TO WS-JSON
    PERFORM CHECK-RULE
    *> Without integer or numeric, max counts characters
    MOVE "string|max:2" TO WS-RULES
    MOVE '{"age": "121"}' TO WS-JSON
    MOVE "The age field must not be greater than 2 characters."
        TO WS-EXPECTED
    PERFORM CHECK-RULE

    CALL "It" USING "checks arrays: the type, and their size with min and max"
    MOVE "tags" TO WS-FIELD
    MOVE "array|min:1|max:2" TO WS-RULES
    MOVE '{"tags": ["a", "b"]}' TO WS-JSON
    MOVE SPACES TO WS-EXPECTED
    PERFORM CHECK-RULE
    MOVE '{"tags": {"a": 1}}' TO WS-JSON
    PERFORM CHECK-RULE
    MOVE '{"tags": "a,b"}' TO WS-JSON
    MOVE "The tags field must be an array." TO WS-EXPECTED
    PERFORM CHECK-RULE
    MOVE '{"tags": ["a", "b", "c"]}' TO WS-JSON
    MOVE "The tags field must not have more than 2 items." TO WS-EXPECTED
    PERFORM CHECK-RULE
    MOVE "array|min:2" TO WS-RULES
    MOVE '{"tags": ["a"]}' TO WS-JSON
    MOVE "The tags field must have at least 2 items." TO WS-EXPECTED
    PERFORM CHECK-RULE

    CALL "It" USING "counts null and an empty array as missing for required"
    MOVE "tags" TO WS-FIELD
    MOVE "required" TO WS-RULES
    MOVE '{"tags": []}' TO WS-JSON
    MOVE "The tags field is required." TO WS-EXPECTED
    PERFORM CHECK-RULE
    MOVE '{"tags": {}}' TO WS-JSON
    PERFORM CHECK-RULE
    MOVE '{"tags": null}' TO WS-JSON
    PERFORM CHECK-RULE
    MOVE '{"tags": [0]}' TO WS-JSON
    MOVE SPACES TO WS-EXPECTED
    PERFORM CHECK-RULE
    MOVE "nullable|string" TO WS-RULES
    MOVE '{"tags": null}' TO WS-JSON
    PERFORM CHECK-RULE

    CALL "It" USING "skips a sometimes field that is not there, and checks one that is"
    MOVE "name" TO WS-FIELD
    MOVE "sometimes|required|string" TO WS-RULES
    MOVE '{"age": 1}' TO WS-JSON
    MOVE SPACES TO WS-EXPECTED
    PERFORM CHECK-RULE
    MOVE '{"name": ""}' TO WS-JSON
    MOVE "The name field is required." TO WS-EXPECTED
    PERFORM CHECK-RULE
    MOVE '{"name": null}' TO WS-JSON
    PERFORM CHECK-RULE

    *> -----------------------------------------------------------
    *> Who wants JSON back
    *> -----------------------------------------------------------
    CALL "It" USING "knows which clients want JSON back"
    MOVE "application/json" TO WS-VALUE
    MOVE SPACES TO WS-TOKEN
    PERFORM CHECK-WANTS-JSON
    CALL "AssertEquals" USING "Y" WS-RESULT
    MOVE "application/vnd.api+json" TO WS-VALUE
    PERFORM CHECK-WANTS-JSON
    CALL "AssertEquals" USING "Y" WS-RESULT
    *> The type with the highest q wins, the first of equals
    MOVE "text/html;q=0.5, application/json" TO WS-VALUE
    PERFORM CHECK-WANTS-JSON
    CALL "AssertEquals" USING "Y" WS-RESULT
    MOVE "text/html, application/json;q=0.9" TO WS-VALUE
    PERFORM CHECK-WANTS-JSON
    CALL "AssertEquals" USING "N" WS-RESULT
    MOVE "text/html, application/json" TO WS-VALUE
    PERFORM CHECK-WANTS-JSON
    CALL "AssertEquals" USING "N" WS-RESULT
    MOVE " " TO WS-VALUE
    PERFORM CHECK-WANTS-JSON
    CALL "AssertEquals" USING "N" WS-RESULT

    CALL "It" USING "expects JSON for scripts: XMLHttpRequest with no particular Accept"
    MOVE "*/*" TO WS-VALUE
    MOVE "XMLHttpRequest" TO WS-TOKEN
    PERFORM CHECK-EXPECTS-JSON
    CALL "AssertEquals" USING "Y" WS-RESULT
    MOVE " " TO WS-VALUE
    PERFORM CHECK-EXPECTS-JSON
    CALL "AssertEquals" USING "Y" WS-RESULT
    MOVE "text/html" TO WS-VALUE
    PERFORM CHECK-EXPECTS-JSON
    CALL "AssertEquals" USING "N" WS-RESULT
    MOVE "*/*" TO WS-VALUE
    MOVE SPACES TO WS-TOKEN
    PERFORM CHECK-EXPECTS-JSON
    CALL "AssertEquals" USING "N" WS-RESULT

    CALL "It" USING "reads the bearer token from the Authorization header"
    MOVE "Bearer 1|abc" TO WS-VALUE
    PERFORM CHECK-BEARER
    CALL "AssertEquals" USING "1|abc" WS-TOKEN
    MOVE "Bearer abc, def" TO WS-VALUE
    PERFORM CHECK-BEARER
    CALL "AssertEquals" USING "abc" WS-TOKEN
    MOVE "Basic YWRhOnB3, Bearer xyz" TO WS-VALUE
    PERFORM CHECK-BEARER
    CALL "AssertEquals" USING "xyz" WS-TOKEN
    MOVE "Basic YWRhOnB3" TO WS-VALUE
    PERFORM CHECK-BEARER
    CALL "AssertEquals" USING " " WS-TOKEN
    MOVE "bearer abc" TO WS-VALUE
    PERFORM CHECK-BEARER
    CALL "AssertEquals" USING " " WS-TOKEN

    *> -----------------------------------------------------------
    *> Web routes, asked for JSON
    *> -----------------------------------------------------------
    CALL "It" USING "answers a client that wants JSON in JSON, on web routes too"
    CALL "GetJson" USING HTTP-RESPONSE "/nothing-here"
    CALL "AssertStatus" USING HTTP-RESPONSE "404"
    CALL "AssertExactJson" USING HTTP-RESPONSE
        '{"message":"The route nothing-here could not be found."}'
    CALL "GetJson" USING HTTP-RESPONSE "/logout"
    CALL "AssertStatus" USING HTTP-RESPONSE "405"
    CALL "AssertJsonPath" USING HTTP-RESPONSE "message"
        "The GET method is not supported for route logout. Supported methods: POST."
    CALL "AssertHeader" USING HTTP-RESPONSE "Allow" "POST"
    *> A browser still gets the page
    CALL "Get" USING HTTP-RESPONSE "/nothing-here"
    CALL "AssertStatus" USING HTTP-RESPONSE "404"
    CALL "AssertSee" USING HTTP-RESPONSE "Not Found"
    CALL "AssertHeaderContains" USING HTTP-RESPONSE "Content-Type"
        "text/html"
    *> A script (XMLHttpRequest) that takes anything gets JSON
    CALL "WithHeader" USING "X-Requested-With" "XMLHttpRequest"
    CALL "WithHeader" USING "Accept" "*/*"
    CALL "Get" USING HTTP-RESPONSE "/nothing-here"
    CALL "AssertHeader" USING HTTP-RESPONSE "Content-Type"
        "application/json"

    CALL "It" USING "still wants the CSRF token from a JSON client on a web route"
    CALL "Get" USING HTTP-RESPONSE "/login"
    CALL "PostJson" USING HTTP-RESPONSE "/login"
        '{"email": "ada@example.com", "password": "password"}'
    CALL "AssertStatus" USING HTTP-RESPONSE "419"
    CALL "AssertExactJson" USING HTTP-RESPONSE
        '{"message":"CSRF token mismatch."}'

    CALL "It" USING "gives a JSON client a 422 where a form would be sent back"
    CALL "Get" USING HTTP-RESPONSE "/login"
    CALL "SessionToken" USING WS-TOKEN
    MOVE SPACES TO WS-BODY
    STRING '{"_token": "' FUNCTION TRIM(WS-TOKEN)
           '", "email": "not an email"}'
        DELIMITED BY SIZE INTO WS-BODY
    END-STRING
    CALL "PostJson" USING HTTP-RESPONSE "/login" WS-BODY
    CALL "AssertStatus" USING HTTP-RESPONSE "422"
    CALL "AssertJsonPath" USING HTTP-RESPONSE "message"
        "The email field must be a valid email address. (and 1 more error)"
    CALL "AssertJsonValidationErrors" USING HTTP-RESPONSE "email"
    CALL "AssertJsonValidationErrors" USING HTTP-RESPONSE "password"
    CALL "AssertHeaderMissing" USING HTTP-RESPONSE "Location"
    *> Wrong credentials, too: the same 422, on "email"
    MOVE SPACES TO WS-BODY
    STRING '{"_token": "' FUNCTION TRIM(WS-TOKEN)
           '", "email": "ada@example.com", "password": "nope"}'
        DELIMITED BY SIZE INTO WS-BODY
    END-STRING
    CALL "PostJson" USING HTTP-RESPONSE "/login" WS-BODY
    CALL "AssertStatus" USING HTTP-RESPONSE "422"
    CALL "AssertExactJson" USING HTTP-RESPONSE
        '{"message":"These credentials do not match our records.",'
      & '"errors":{"email":["These credentials do not match our records."]}}'

    CALL "FinishTest"
    GOBACK.

CHECK-RULE.
    CALL "MakeJsonRequest" USING HTTP-REQUEST "POST" "/x" WS-JSON
    INITIALIZE VALIDATION
    CALL "Rule" USING VALIDATION WS-FIELD WS-RULES
    CALL "ValidateRequest" USING HTTP-REQUEST VALIDATION
    ADD 1 TO TS-ASSERTIONS
    MOVE SPACES TO WS-MESSAGE
    EVALUATE TRUE
        WHEN WS-EXPECTED = SPACES AND VAL-ERROR-COUNT > 0
            STRING FUNCTION TRIM(WS-RULES) " failed for "
                   FUNCTION TRIM(WS-JSON) ": "
                   FUNCTION TRIM(VAL-ERROR-MSG(1))
                DELIMITED BY SIZE INTO WS-MESSAGE
            END-STRING
        WHEN WS-EXPECTED NOT = SPACES AND VAL-ERROR-COUNT = 0
            STRING FUNCTION TRIM(WS-RULES) " passed for "
                   FUNCTION TRIM(WS-JSON)
                DELIMITED BY SIZE INTO WS-MESSAGE
            END-STRING
        WHEN WS-EXPECTED NOT = SPACES
             AND VAL-ERROR-MSG(1) NOT = WS-EXPECTED
            STRING FUNCTION TRIM(WS-JSON) ": expected ["
                   FUNCTION TRIM(WS-EXPECTED) "] but got ["
                   FUNCTION TRIM(VAL-ERROR-MSG(1)) "]"
                DELIMITED BY SIZE INTO WS-MESSAGE
            END-STRING
    END-EVALUATE
    IF WS-MESSAGE NOT = SPACES
        CALL "RecordFailure" USING WS-MESSAGE
    END-IF.

EXPECT-NO-INPUT.
    CALL "MakeJsonRequest" USING HTTP-REQUEST "POST" "/x" WS-JSON
    ADD 1 TO TS-ASSERTIONS
    IF REQ-INPUT-COUNT NOT = 0
        MOVE SPACES TO WS-MESSAGE
        STRING "Expected no input from " FUNCTION TRIM(WS-JSON)
            DELIMITED BY SIZE INTO WS-MESSAGE
        END-STRING
        CALL "RecordFailure" USING WS-MESSAGE
    END-IF.

CHECK-WANTS-JSON.
    CALL "FillRequest" USING HTTP-REQUEST "GET" "/" " "
    MOVE WS-VALUE TO REQ-ACCEPT
    CALL "RequestWantsJson" USING HTTP-REQUEST WS-RESULT.

CHECK-EXPECTS-JSON.
    CALL "FillRequest" USING HTTP-REQUEST "GET" "/" " "
    MOVE WS-VALUE TO REQ-ACCEPT
    MOVE WS-TOKEN TO REQ-REQUESTED-WITH
    CALL "RequestExpectsJson" USING HTTP-REQUEST WS-RESULT.

CHECK-BEARER.
    CALL "FillRequest" USING HTTP-REQUEST "GET" "/" " "
    MOVE WS-VALUE TO REQ-AUTHORIZATION
    CALL "RequestBearerToken" USING HTTP-REQUEST WS-TOKEN.
END PROGRAM JsonRequestTest.
