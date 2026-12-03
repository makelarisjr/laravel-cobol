*> ===============================================================
*> RegisteredUserController: sign up, as in Laravel Breeze.
*>   GET  /register   create   the form
*>   POST /register   store    validate, create the user with a
*>                             hashed password, log them in
*> ===============================================================
IDENTIFICATION DIVISION.
PROGRAM-ID. RegisteredUserController.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "viewdata.cpy".
COPY "validation.cpy".
COPY "model.cpy".
COPY "user.cpy".
01 WS-PASSWORD                  PIC X(256).
LINKAGE SECTION.
COPY "request.cpy".
COPY "response.cpy".
PROCEDURE DIVISION USING HTTP-REQUEST HTTP-RESPONSE.
    INITIALIZE VIEW-DATA
    EVALUATE REQ-ACTION
        WHEN "create"
            CALL "View" USING "auth.register" VIEW-DATA HTTP-RESPONSE
        WHEN "store"
            PERFORM STORE-ACTION
        WHEN OTHER
            CALL "Abort" USING HTTP-RESPONSE "500"
                "RegisteredUserController does not have that action."
    END-EVALUATE
    GOBACK.

*> POST /register
STORE-ACTION.
    *> Breeze's rules. The column sizes cap name and email; a
    *> password can be anything from 8 characters to the 256 a form
    *> field holds, since only its hash is stored.
    INITIALIZE VALIDATION
    CALL "Rule" USING VALIDATION "name" "required|string|max:40"
    CALL "Rule" USING VALIDATION "email"
        "required|string|lowercase|email|max:80|unique:users,email"
    CALL "Rule" USING VALIDATION "password" "required|confirmed|min:8"
    CALL "ValidateRequest" USING HTTP-REQUEST VALIDATION
    IF VAL-ERROR-COUNT > 0
        CALL "FailedValidation" USING HTTP-REQUEST VALIDATION
            HTTP-RESPONSE
        EXIT PARAGRAPH
    END-IF

    *> User::create([..., 'password' => Hash::make($request->password)])
    INITIALIZE USER-RECORD
    CALL "RequestInput" USING HTTP-REQUEST "name" USER-NAME
    CALL "RequestInput" USING HTTP-REQUEST "email" USER-EMAIL
    CALL "RequestInput" USING HTTP-REQUEST "password" WS-PASSWORD
    MOVE "member" TO USER-ROLE
    MOVE "0" TO USER-NEWSLETTER
    CALL "HashMake" USING WS-PASSWORD USER-PASSWORD
    MOVE SPACES TO WS-PASSWORD
    IF RETURN-CODE NOT = 0
        CALL "Abort" USING HTTP-RESPONSE "500"
            "Could not hash the password (out of memory?)."
        EXIT PARAGRAPH
    END-IF
    INITIALIZE MODEL-CALL
    MOVE "create" TO MC-OP
    MOVE USER-RECORD TO MC-RECORD
    CALL "User" USING MODEL-CALL
    IF MC-ERROR NOT = SPACES
        CALL "Abort" USING HTTP-RESPONSE "500" MC-ERROR
        EXIT PARAGRAPH
    END-IF

    *> Auth::login($user); redirect(route('dashboard'))
    CALL "AuthLogin" USING MC-ID
    IF RETURN-CODE NOT = 0
        CALL "Abort" USING HTTP-RESPONSE "500"
            "Could not start a new session: /dev/urandom is not readable."
        EXIT PARAGRAPH
    END-IF
    CALL "Redirect" USING HTTP-RESPONSE "/dashboard".
END PROGRAM RegisteredUserController.
