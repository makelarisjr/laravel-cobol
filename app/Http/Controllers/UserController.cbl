*> ===============================================================
*> UserController: a resource controller, Route::resource('users').
*>   GET    /users             index    list users
*>   GET    /users/create      create   the form
*>   POST   /users             store    validate, create, redirect
*>   GET    /users/{id}        show     one user, or 404
*>   GET    /users/{id}/edit   edit     the form, filled in
*>   PUT    /users/{id}        update   validate, save, redirect
*>   DELETE /users/{id}        destroy  delete, redirect
*>
*> PUT and DELETE come from HTML forms as a POST with @method(...).
*> A failed validation redirects back to the form, which shows the
*> errors and the old input from the session (Post/Redirect/Get).
*> ===============================================================
IDENTIFICATION DIVISION.
PROGRAM-ID. UserController.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "viewdata.cpy".
COPY "validation.cpy".
COPY "model.cpy".
COPY "user.cpy".
01 WS-ROWS                      PIC X(16000).
01 WS-ROWS-LEN                  PIC 9(8) COMP.
01 WS-ROWS-LEN-BEFORE           PIC 9(8) COMP.
01 WS-TRUNCATED                 PIC X.
01 WS-COUNT                     PIC 9(6).
01 WS-COUNT-EDIT                PIC Z(5)9.
01 WS-COUNT-TEXT                PIC X(6).
01 WS-ID                        PIC X(128).
01 WS-ID-EDIT                   PIC Z(8)9.
01 WS-ID-TEXT                   PIC X(9).
01 WS-URL                       PIC X(64).
01 WS-EMAIL-RULES               PIC X(128).
LINKAGE SECTION.
COPY "request.cpy".
COPY "response.cpy".
PROCEDURE DIVISION USING HTTP-REQUEST HTTP-RESPONSE.
    INITIALIZE VIEW-DATA
    EVALUATE REQ-ACTION
        WHEN "index"
            PERFORM INDEX-ACTION
        WHEN "create"
            PERFORM CREATE-ACTION
        WHEN "store"
            PERFORM STORE-ACTION
        WHEN "show"
            PERFORM SHOW-ACTION
        WHEN "edit"
            PERFORM EDIT-ACTION
        WHEN "update"
            PERFORM UPDATE-ACTION
        WHEN "destroy"
            PERFORM DESTROY-ACTION
        WHEN OTHER
            CALL "Abort" USING HTTP-RESPONSE "500"
                "UserController does not have that action."
    END-EVALUATE
    GOBACK.

*> GET /users
INDEX-ACTION.
    MOVE 0 TO WS-ROWS-LEN WS-COUNT
    MOVE "0" TO WS-TRUNCATED
    INITIALIZE MODEL-CALL
    MOVE "first" TO MC-OP
    CALL "User" USING MODEL-CALL
    PERFORM UNTIL NOT MC-WAS-FOUND
        ADD 1 TO WS-COUNT
        MOVE MC-RECORD TO USER-RECORD
        *> @foreach without closures: render a partial per row and
        *> append it to WS-ROWS
        INITIALIZE VIEW-DATA
        PERFORM SHARE-USER
        MOVE WS-ROWS-LEN TO WS-ROWS-LEN-BEFORE
        CALL "ViewRender" USING "users.row" VIEW-DATA WS-ROWS WS-ROWS-LEN
        IF RETURN-CODE NOT = 0
            *> The buffer is full. Drop the half-written row and stop,
            *> and say so on the page rather than losing rows silently.
            MOVE WS-ROWS-LEN-BEFORE TO WS-ROWS-LEN
            SUBTRACT 1 FROM WS-COUNT
            MOVE "1" TO WS-TRUNCATED
            MOVE "close" TO MC-OP
            CALL "User" USING MODEL-CALL
            EXIT PERFORM
        END-IF
        MOVE "next" TO MC-OP
        CALL "User" USING MODEL-CALL
    END-PERFORM
    MOVE 0 TO RETURN-CODE
    IF MC-ERROR NOT = SPACES
        CALL "Abort" USING HTTP-RESPONSE "500" MC-ERROR
        EXIT PARAGRAPH
    END-IF
    INITIALIZE VIEW-DATA
    IF WS-ROWS-LEN > 0
        CALL "ViewSet" USING VIEW-DATA "rows" WS-ROWS(1:WS-ROWS-LEN)
    END-IF
    CALL "ViewSet" USING VIEW-DATA "truncated" WS-TRUNCATED
    MOVE WS-COUNT TO WS-COUNT-EDIT
    MOVE FUNCTION TRIM(WS-COUNT-EDIT) TO WS-COUNT-TEXT
    CALL "ViewSet" USING VIEW-DATA "count" WS-COUNT-TEXT
    CALL "View" USING "users.index" VIEW-DATA HTTP-RESPONSE.

*> GET /users/create
CREATE-ACTION.
    *> A new User's defaults, for old('role', $user->role) and friends
    INITIALIZE USER-RECORD
    MOVE "member" TO USER-ROLE
    MOVE "0" TO USER-NEWSLETTER
    PERFORM SHARE-USER
    CALL "View" USING "users.create" VIEW-DATA HTTP-RESPONSE.

*> POST /users
STORE-ACTION.
    MOVE "required|email|max:80|unique:users,email" TO WS-EMAIL-RULES
    PERFORM VALIDATE-USER
    IF VAL-ERROR-COUNT > 0
        *> Back to the form, errors and old input in the session
        CALL "FailedValidation" USING HTTP-REQUEST VALIDATION
            HTTP-RESPONSE
        EXIT PARAGRAPH
    END-IF

    *> User::create($request->validated())
    PERFORM FILL-USER-FROM-REQUEST
    INITIALIZE MODEL-CALL
    MOVE "create" TO MC-OP
    MOVE USER-RECORD TO MC-RECORD
    CALL "User" USING MODEL-CALL
    IF MC-ERROR NOT = SPACES
        CALL "Abort" USING HTTP-RESPONSE "500" MC-ERROR
        EXIT PARAGRAPH
    END-IF

    *> redirect()->route('users.show', $user)->with('status', ...)
    CALL "SessionFlash" USING "status" "User created."
    PERFORM REDIRECT-TO-USER.

*> GET /users/{id}
SHOW-ACTION.
    PERFORM FIND-OR-FAIL
    IF NOT MC-WAS-FOUND
        EXIT PARAGRAPH
    END-IF
    PERFORM SHARE-USER
    CALL "View" USING "users.show" VIEW-DATA HTTP-RESPONSE.

*> GET /users/{id}/edit
EDIT-ACTION.
    PERFORM FIND-OR-FAIL
    IF NOT MC-WAS-FOUND
        EXIT PARAGRAPH
    END-IF
    PERFORM SHARE-USER
    CALL "View" USING "users.edit" VIEW-DATA HTTP-RESPONSE.

*> PUT /users/{id}
UPDATE-ACTION.
    PERFORM FIND-OR-FAIL
    IF NOT MC-WAS-FOUND
        EXIT PARAGRAPH
    END-IF
    *> Rule::unique('users')->ignore($user): keeping your own email
    *> is not a duplicate
    MOVE USER-ID TO WS-ID-EDIT
    MOVE FUNCTION TRIM(WS-ID-EDIT) TO WS-ID-TEXT
    MOVE SPACES TO WS-EMAIL-RULES
    STRING "required|email|max:80|unique:users,email," DELIMITED BY SIZE
           WS-ID-TEXT DELIMITED BY SPACE
        INTO WS-EMAIL-RULES
    END-STRING
    PERFORM VALIDATE-USER
    IF VAL-ERROR-COUNT > 0
        CALL "FailedValidation" USING HTTP-REQUEST VALIDATION
            HTTP-RESPONSE
        EXIT PARAGRAPH
    END-IF

    *> $user->update($request->validated())
    PERFORM FILL-USER-FROM-REQUEST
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
        CALL "Abort" USING HTTP-RESPONSE "404" " "
        EXIT PARAGRAPH
    END-IF
    CALL "SessionFlash" USING "status" "User updated."
    PERFORM REDIRECT-TO-USER.

*> DELETE /users/{id}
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
    CALL "SessionFlash" USING "status" "User deleted."
    CALL "Redirect" USING HTTP-RESPONSE "/users".

VALIDATE-USER.
    *> $request->validate([...]), shared by store and update
    INITIALIZE VALIDATION
    CALL "Rule" USING VALIDATION "name" "required|string|max:40"
    CALL "Rule" USING VALIDATION "email" WS-EMAIL-RULES
    CALL "Rule" USING VALIDATION "role" "required|in:member,editor,admin"
    CALL "Rule" USING VALIDATION "newsletter" "boolean"
    CALL "Rule" USING VALIDATION "bio" "nullable|string|max:200"
    CALL "ValidateRequest" USING HTTP-REQUEST VALIDATION.

FILL-USER-FROM-REQUEST.
    *> Only the validated fields: the id and timestamps are the model's
    INITIALIZE USER-RECORD
    CALL "RequestInput" USING HTTP-REQUEST "name" USER-NAME
    CALL "RequestInput" USING HTTP-REQUEST "email" USER-EMAIL
    CALL "RequestInput" USING HTTP-REQUEST "role" USER-ROLE
    CALL "RequestInput" USING HTTP-REQUEST "newsletter" USER-NEWSLETTER
    *> An unticked checkbox sends nothing at all
    IF USER-NEWSLETTER NOT = "1"
        MOVE "0" TO USER-NEWSLETTER
    END-IF
    CALL "RequestInput" USING HTTP-REQUEST "bio" USER-BIO.

FIND-OR-FAIL.
    *> User::findOrFail($id): answers 404 (or 500) itself when it fails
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
        CALL "Abort" USING HTTP-RESPONSE "404" " "
        EXIT PARAGRAPH
    END-IF
    MOVE MC-RECORD TO USER-RECORD.

REDIRECT-TO-USER.
    MOVE MC-RECORD TO USER-RECORD
    MOVE USER-ID TO WS-ID-EDIT
    MOVE FUNCTION TRIM(WS-ID-EDIT) TO WS-ID-TEXT
    MOVE SPACES TO WS-URL
    STRING "/users/" DELIMITED BY SIZE
           WS-ID-TEXT DELIMITED BY SPACE
        INTO WS-URL
    END-STRING
    CALL "Redirect" USING HTTP-RESPONSE WS-URL.

SHARE-USER.
    MOVE USER-ID TO WS-ID-EDIT
    MOVE FUNCTION TRIM(WS-ID-EDIT) TO WS-ID-TEXT
    CALL "ViewSet" USING VIEW-DATA "user.id" WS-ID-TEXT
    CALL "ViewSet" USING VIEW-DATA "user.name" USER-NAME
    CALL "ViewSet" USING VIEW-DATA "user.email" USER-EMAIL
    CALL "ViewSet" USING VIEW-DATA "user.role" USER-ROLE
    CALL "ViewSet" USING VIEW-DATA "user.newsletter" USER-NEWSLETTER
    CALL "ViewSet" USING VIEW-DATA "user.bio" USER-BIO
    CALL "ViewSet" USING VIEW-DATA "user.created_at" USER-CREATED-AT
    CALL "ViewSet" USING VIEW-DATA "user.updated_at" USER-UPDATED-AT.
END PROGRAM UserController.
