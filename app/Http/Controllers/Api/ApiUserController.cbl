*> ===============================================================
*> ApiUserController: the users, as JSON. Route::apiResource, plus
*> routes/api.php's own GET /user.
*>   GET    /api/user          me       the token's own user
*>   GET    /api/users         index    {"data": [user, ...]}
*>   POST   /api/users         store    validate, create: 201
*>   GET    /api/users/{id}    show     {"data": user}, or 404
*>   PUT    /api/users/{id}    update   change the fields given
*>   PATCH  /api/users/{id}    update   (the same)
*>   DELETE /api/users/{id}    destroy  204 No Content
*>
*> A user is {"id", "name", "email", "role", "newsletter" (true or
*> false), "bio" (null when empty), "created_at", "updated_at"}:
*> the model's $hidden password never leaves. Bad input is a 422
*> with the errors, the same rules as the users pages.
*> ===============================================================
IDENTIFICATION DIVISION.
PROGRAM-ID. ApiUserController.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "validation.cpy".
COPY "model.cpy".
COPY "user.cpy".
01 WS-ID                        PIC X(128).
01 WS-ID-EDIT                   PIC Z(8)9.
01 WS-ID-TEXT                   PIC X(9).
01 WS-KEY                       PIC X(8).
01 WS-HAS                       PIC X.
01 WS-NEWSLETTER                PIC X(8).
01 WS-EMAIL-RULES               PIC X(128).
01 WS-MESSAGE                   PIC X(200).
01 WS-TRUNCATED                 PIC X.
LINKAGE SECTION.
COPY "request.cpy".
COPY "response.cpy".
PROCEDURE DIVISION USING HTTP-REQUEST HTTP-RESPONSE.
    EVALUATE REQ-ACTION
        WHEN "me"
            PERFORM ME-ACTION
        WHEN "index"
            PERFORM INDEX-ACTION
        WHEN "store"
            PERFORM STORE-ACTION
        WHEN "show"
            PERFORM SHOW-ACTION
        WHEN "update"
            PERFORM UPDATE-ACTION
        WHEN "destroy"
            PERFORM DESTROY-ACTION
        WHEN OTHER
            CALL "Abort" USING HTTP-RESPONSE "500"
                "ApiUserController does not have that action."
    END-EVALUATE
    GOBACK.

*> GET /api/user: return $request->user(), the model itself
ME-ACTION.
    CALL "AuthId" USING WS-ID
    INITIALIZE MODEL-CALL
    MOVE "find" TO MC-OP
    MOVE WS-ID TO MC-VALUE
    CALL "User" USING MODEL-CALL
    IF MC-ERROR NOT = SPACES
        CALL "Abort" USING HTTP-RESPONSE "500" MC-ERROR
        EXIT PARAGRAPH
    END-IF
    IF NOT MC-WAS-FOUND
        CALL "Abort" USING HTTP-RESPONSE "401" "Unauthenticated."
        EXIT PARAGRAPH
    END-IF
    MOVE MC-RECORD TO USER-RECORD
    CALL "JsonResponse" USING HTTP-RESPONSE "200"
    MOVE SPACES TO WS-KEY
    PERFORM WRITE-USER.

*> GET /api/users
INDEX-ACTION.
    *> UserResource::collection(User::all()). One response holds
    *> 64 KB, so the list stops while there is still room to close
    *> it, and "meta" says whether it did.
    MOVE "N" TO WS-TRUNCATED
    CALL "JsonResponse" USING HTTP-RESPONSE "200"
    CALL "JsonObject" USING HTTP-RESPONSE " "
    CALL "JsonArray" USING HTTP-RESPONSE "data"
    MOVE SPACES TO WS-KEY
    INITIALIZE MODEL-CALL
    MOVE "first" TO MC-OP
    CALL "User" USING MODEL-CALL
    PERFORM UNTIL NOT MC-WAS-FOUND
        IF RES-BODY-LEN > LENGTH OF RES-BODY - 4096
            MOVE "Y" TO WS-TRUNCATED
            MOVE "close" TO MC-OP
            CALL "User" USING MODEL-CALL
            EXIT PERFORM
        END-IF
        MOVE MC-RECORD TO USER-RECORD
        PERFORM WRITE-USER
        MOVE "next" TO MC-OP
        CALL "User" USING MODEL-CALL
    END-PERFORM
    IF MC-ERROR NOT = SPACES
        CALL "Abort" USING HTTP-RESPONSE "500" MC-ERROR
        EXIT PARAGRAPH
    END-IF
    CALL "JsonEnd" USING HTTP-RESPONSE
    CALL "JsonObject" USING HTTP-RESPONSE "meta"
    CALL "JsonBoolean" USING HTTP-RESPONSE "truncated" WS-TRUNCATED
    CALL "JsonEnd" USING HTTP-RESPONSE
    CALL "JsonEnd" USING HTTP-RESPONSE.

*> POST /api/users
STORE-ACTION.
    INITIALIZE VALIDATION
    CALL "Rule" USING VALIDATION "name" "required|string|max:40"
    CALL "Rule" USING VALIDATION "email"
        "required|email|max:80|unique:users,email"
    CALL "Rule" USING VALIDATION "role" "required|in:member,editor,admin"
    CALL "Rule" USING VALIDATION "newsletter" "boolean"
    CALL "Rule" USING VALIDATION "bio" "nullable|string|max:200"
    CALL "ValidateRequest" USING HTTP-REQUEST VALIDATION
    IF VAL-ERROR-COUNT > 0
        CALL "FailedValidation" USING HTTP-REQUEST VALIDATION
            HTTP-RESPONSE
        EXIT PARAGRAPH
    END-IF
    *> User::create($request->validated()): no password, so like a
    *> user made on the users page, they cannot log in
    INITIALIZE USER-RECORD
    MOVE "0" TO USER-NEWSLETTER
    PERFORM MERGE-INPUT
    INITIALIZE MODEL-CALL
    MOVE "create" TO MC-OP
    MOVE USER-RECORD TO MC-RECORD
    CALL "User" USING MODEL-CALL
    IF MC-ERROR NOT = SPACES
        CALL "Abort" USING HTTP-RESPONSE "500" MC-ERROR
        EXIT PARAGRAPH
    END-IF
    *> 201 Created, as Laravel answers with a model just made
    MOVE MC-RECORD TO USER-RECORD
    CALL "JsonResponse" USING HTTP-RESPONSE "201"
    PERFORM WRITE-DATA.

*> GET /api/users/{id}
SHOW-ACTION.
    PERFORM FIND-OR-FAIL
    IF NOT MC-WAS-FOUND
        EXIT PARAGRAPH
    END-IF
    CALL "JsonResponse" USING HTTP-RESPONSE "200"
    PERFORM WRITE-DATA.

*> PUT or PATCH /api/users/{id}
UPDATE-ACTION.
    PERFORM FIND-OR-FAIL
    IF NOT MC-WAS-FOUND
        EXIT PARAGRAPH
    END-IF
    *> "sometimes": a field left out keeps its value; one sent must
    *> be valid. Keeping your own email is not a duplicate.
    MOVE USER-ID TO WS-ID-EDIT
    MOVE FUNCTION TRIM(WS-ID-EDIT) TO WS-ID-TEXT
    MOVE SPACES TO WS-EMAIL-RULES
    STRING "sometimes|required|email|max:80|unique:users,email,"
               DELIMITED BY SIZE
           WS-ID-TEXT DELIMITED BY SPACE
        INTO WS-EMAIL-RULES
    END-STRING
    INITIALIZE VALIDATION
    CALL "Rule" USING VALIDATION "name" "sometimes|required|string|max:40"
    CALL "Rule" USING VALIDATION "email" WS-EMAIL-RULES
    CALL "Rule" USING VALIDATION "role"
        "sometimes|required|in:member,editor,admin"
    CALL "Rule" USING VALIDATION "newsletter" "sometimes|boolean"
    CALL "Rule" USING VALIDATION "bio" "sometimes|nullable|string|max:200"
    CALL "ValidateRequest" USING HTTP-REQUEST VALIDATION
    IF VAL-ERROR-COUNT > 0
        CALL "FailedValidation" USING HTTP-REQUEST VALIDATION
            HTTP-RESPONSE
        EXIT PARAGRAPH
    END-IF
    *> $user->update($request->validated())
    PERFORM MERGE-INPUT
    INITIALIZE MODEL-CALL
    MOVE "update" TO MC-OP
    MOVE WS-ID-TEXT TO MC-VALUE
    MOVE USER-RECORD TO MC-RECORD
    CALL "User" USING MODEL-CALL
    IF MC-ERROR NOT = SPACES
        CALL "Abort" USING HTTP-RESPONSE "500" MC-ERROR
        EXIT PARAGRAPH
    END-IF
    IF NOT MC-WAS-FOUND
        PERFORM NOT-FOUND
        EXIT PARAGRAPH
    END-IF
    MOVE MC-RECORD TO USER-RECORD
    CALL "JsonResponse" USING HTTP-RESPONSE "200"
    PERFORM WRITE-DATA.

*> DELETE /api/users/{id}
DESTROY-ACTION.
    PERFORM FIND-OR-FAIL
    IF NOT MC-WAS-FOUND
        EXIT PARAGRAPH
    END-IF
    MOVE USER-ID TO WS-ID-EDIT
    MOVE FUNCTION TRIM(WS-ID-EDIT) TO WS-ID-TEXT
    INITIALIZE MODEL-CALL
    MOVE "delete" TO MC-OP
    MOVE WS-ID-TEXT TO MC-VALUE
    CALL "User" USING MODEL-CALL
    IF MC-ERROR NOT = SPACES
        CALL "Abort" USING HTTP-RESPONSE "500" MC-ERROR
        EXIT PARAGRAPH
    END-IF
    CALL "NoContent" USING HTTP-RESPONSE.

MERGE-INPUT.
    *> Each field the request has goes into USER-RECORD; the others
    *> stay as they are
    CALL "RequestHas" USING HTTP-REQUEST "name" WS-HAS
    IF WS-HAS = "Y"
        CALL "RequestInput" USING HTTP-REQUEST "name" USER-NAME
    END-IF
    CALL "RequestHas" USING HTTP-REQUEST "email" WS-HAS
    IF WS-HAS = "Y"
        CALL "RequestInput" USING HTTP-REQUEST "email" USER-EMAIL
    END-IF
    CALL "RequestHas" USING HTTP-REQUEST "role" WS-HAS
    IF WS-HAS = "Y"
        CALL "RequestInput" USING HTTP-REQUEST "role" USER-ROLE
    END-IF
    *> true, 1 and "1" are all "1" by now
    CALL "RequestHas" USING HTTP-REQUEST "newsletter" WS-HAS
    IF WS-HAS = "Y"
        CALL "RequestInput" USING HTTP-REQUEST "newsletter" WS-NEWSLETTER
        IF WS-NEWSLETTER = "1"
            MOVE "1" TO USER-NEWSLETTER
        ELSE
            MOVE "0" TO USER-NEWSLETTER
        END-IF
    END-IF
    *> null empties it
    CALL "RequestHas" USING HTTP-REQUEST "bio" WS-HAS
    IF WS-HAS = "Y"
        CALL "RequestInput" USING HTTP-REQUEST "bio" USER-BIO
    END-IF.

FIND-OR-FAIL.
    *> User::findOrFail($id)
    CALL "RouteParam" USING HTTP-REQUEST "id" WS-ID
    INITIALIZE MODEL-CALL
    MOVE "find" TO MC-OP
    MOVE WS-ID TO MC-VALUE
    CALL "User" USING MODEL-CALL
    IF MC-ERROR NOT = SPACES
        CALL "Abort" USING HTTP-RESPONSE "500" MC-ERROR
        MOVE "N" TO MC-FOUND
        EXIT PARAGRAPH
    END-IF
    IF NOT MC-WAS-FOUND
        PERFORM NOT-FOUND
        EXIT PARAGRAPH
    END-IF
    MOVE MC-RECORD TO USER-RECORD.

NOT-FOUND.
    *> Laravel's ModelNotFoundException, as an API client reads it
    MOVE SPACES TO WS-MESSAGE
    STRING "No query results for model [App\Models\User] "
               DELIMITED BY SIZE
           FUNCTION TRIM(WS-ID) DELIMITED BY SIZE
        INTO WS-MESSAGE
    END-STRING
    CALL "Abort" USING HTTP-RESPONSE "404" WS-MESSAGE.

WRITE-DATA.
    *> new UserResource($user): {"data": {...}}
    CALL "JsonObject" USING HTTP-RESPONSE " "
    MOVE "data" TO WS-KEY
    PERFORM WRITE-USER
    CALL "JsonEnd" USING HTTP-RESPONSE.

WRITE-USER.
    *> USER-RECORD as a JSON object, under WS-KEY (spaces: none)
    MOVE USER-ID TO WS-ID-EDIT
    MOVE FUNCTION TRIM(WS-ID-EDIT) TO WS-ID-TEXT
    CALL "JsonObject" USING HTTP-RESPONSE WS-KEY
    CALL "JsonNumber" USING HTTP-RESPONSE "id" WS-ID-TEXT
    CALL "JsonString" USING HTTP-RESPONSE "name" USER-NAME
    CALL "JsonString" USING HTTP-RESPONSE "email" USER-EMAIL
    CALL "JsonString" USING HTTP-RESPONSE "role" USER-ROLE
    CALL "JsonBoolean" USING HTTP-RESPONSE "newsletter" USER-NEWSLETTER
    IF USER-BIO = SPACES
        CALL "JsonNull" USING HTTP-RESPONSE "bio"
    ELSE
        CALL "JsonString" USING HTTP-RESPONSE "bio" USER-BIO
    END-IF
    CALL "JsonString" USING HTTP-RESPONSE "created_at" USER-CREATED-AT
    CALL "JsonString" USING HTTP-RESPONSE "updated_at" USER-UPDATED-AT
    CALL "JsonEnd" USING HTTP-RESPONSE.
END PROGRAM ApiUserController.
