*> ===============================================================
*> RegistrationTest: signing up, after Breeze's
*> tests/Feature/Auth/RegistrationTest.php, and then some.
*> ===============================================================
IDENTIFICATION DIVISION.
PROGRAM-ID. RegistrationTest.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "response.cpy".
COPY "model.cpy".
COPY "user.cpy".
PROCEDURE DIVISION.
    CALL "RefreshDatabase"
    CALL "ResetSession"

    CALL "It" USING "renders the registration screen"
    CALL "Get" USING HTTP-RESPONSE "/register"
    CALL "AssertStatus" USING HTTP-RESPONSE "200"
    CALL "AssertSee" USING HTTP-RESPONSE "<h1>Register</h1>"
    CALL "AssertSee" USING HTTP-RESPONSE 'name="password_confirmation"'

    CALL "It" USING "registers new users and logs them in"
    CALL "PostForm" USING HTTP-RESPONSE "/register"
        "name=Test+User&email=test%40example.com&password=password&password_confirmation=password"
    CALL "AssertRedirect" USING HTTP-RESPONSE "/dashboard"
    CALL "AssertAuthenticated"
    CALL "FollowRedirect" USING HTTP-RESPONSE
    CALL "AssertSee" USING HTTP-RESPONSE "You're logged in!"
    CALL "AssertSee" USING HTTP-RESPONSE "Test User"

    CALL "It" USING "stores an Argon2id hash, never the password"
    INITIALIZE MODEL-CALL
    MOVE "where" TO MC-OP
    MOVE "email" TO MC-FIELD
    MOVE "test@example.com" TO MC-VALUE
    CALL "User" USING MODEL-CALL
    MOVE MC-RECORD TO USER-RECORD
    *> The tests' cost settings (tests/TestRunner.cbl) are in the hash
    IF USER-PASSWORD(1:30) NOT = "$argon2id$v=19$m=1024,t=1,p=1$"
        CALL "RecordFailure" USING USER-PASSWORD
    END-IF
    IF USER-ROLE NOT = "member"
        CALL "RecordFailure" USING "Expected a new user to be a member."
    END-IF

    CALL "It" USING "requires the password confirmation to match"
    CALL "ResetSession"
    CALL "Get" USING HTTP-RESPONSE "/register"
    CALL "PostForm" USING HTTP-RESPONSE "/register"
        "name=Grace&email=grace%40example.com&password=secret-one&password_confirmation=secret-two"
    CALL "AssertRedirect" USING HTTP-RESPONSE "/register"
    CALL "AssertGuest"
    CALL "AssertSessionHasErrors" USING "password"
    CALL "FollowRedirect" USING HTTP-RESPONSE
    CALL "AssertSee" USING HTTP-RESPONSE
        "The password field confirmation does not match."
    CALL "AssertSee" USING HTTP-RESPONSE 'value="Grace"'
    CALL "AssertSee" USING HTTP-RESPONSE 'value="grace@example.com"'
    CALL "AssertDontSee" USING HTTP-RESPONSE "secret-one"
    CALL "AssertDontSee" USING HTTP-RESPONSE "secret-two"

    CALL "It" USING "requires a password of at least 8 characters"
    CALL "PostForm" USING HTTP-RESPONSE "/register"
        "name=Grace&email=grace%40example.com&password=short&password_confirmation=short"
    CALL "AssertRedirect" USING HTTP-RESPONSE "/register"
    CALL "FollowRedirect" USING HTTP-RESPONSE
    CALL "AssertSee" USING HTTP-RESPONSE
        "The password field must be at least 8 characters."

    CALL "It" USING "requires the email in lowercase"
    CALL "PostForm" USING HTTP-RESPONSE "/register"
        "name=Grace&email=Grace%40Example.com&password=password&password_confirmation=password"
    CALL "AssertRedirect" USING HTTP-RESPONSE "/register"
    CALL "FollowRedirect" USING HTTP-RESPONSE
    CALL "AssertSee" USING HTTP-RESPONSE "The email field must be lowercase."

    CALL "It" USING "refuses an email that already has an account"
    CALL "PostForm" USING HTTP-RESPONSE "/register"
        "name=Someone&email=test%40example.com&password=password&password_confirmation=password"
    CALL "AssertRedirect" USING HTTP-RESPONSE "/register"
    CALL "AssertGuest"
    CALL "FollowRedirect" USING HTTP-RESPONSE
    CALL "AssertSee" USING HTTP-RESPONSE "The email has already been taken."
    CALL "ResetSession"
    GOBACK.
END PROGRAM RegistrationTest.
