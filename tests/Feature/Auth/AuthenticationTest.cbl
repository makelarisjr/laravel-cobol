*> ===============================================================
*> AuthenticationTest: logging in and out, after Breeze's
*> tests/Feature/Auth/AuthenticationTest.php, and then some.
*> ===============================================================
IDENTIFICATION DIVISION.
PROGRAM-ID. AuthenticationTest.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "response.cpy".
COPY "testing.cpy".
01 WS-USER-ID                   PIC X(32).
01 WS-OTHER-ID                  PIC X(32).
01 WS-COOKIE-BEFORE             PIC X(256).
01 WS-OLD-TOKEN                 PIC X(256).
01 WS-BODY                      PIC X(512).
PROCEDURE DIVISION.
    CALL "RefreshDatabase"
    CALL "ResetSession"
    CALL "CreateUser" USING "Test User" "test@example.com" "password"
        WS-USER-ID

    CALL "It" USING "renders the login screen"
    CALL "Get" USING HTTP-RESPONSE "/login"
    CALL "AssertStatus" USING HTTP-RESPONSE "200"
    CALL "AssertSee" USING HTTP-RESPONSE "<h1>Log in</h1>"
    CALL "AssertSee" USING HTTP-RESPONSE 'name="password" type="password"'

    CALL "It" USING "offers guests Log in and Register on the welcome page"
    CALL "Get" USING HTTP-RESPONSE "/"
    CALL "AssertSee" USING HTTP-RESPONSE 'href="/login"'
    CALL "AssertSee" USING HTTP-RESPONSE 'href="/register"'
    CALL "AssertDontSee" USING HTTP-RESPONSE 'href="/dashboard"'

    CALL "It" USING "sends guests from the dashboard to the login page"
    CALL "Get" USING HTTP-RESPONSE "/dashboard"
    CALL "AssertRedirect" USING HTTP-RESPONSE "/login"

    CALL "It" USING "logs users in, under a new session id"
    CALL "Get" USING HTTP-RESPONSE "/login"
    MOVE TS-COOKIE TO WS-COOKIE-BEFORE
    CALL "PostForm" USING HTTP-RESPONSE "/login"
        "email=test%40example.com&password=password"
    CALL "AssertRedirect" USING HTTP-RESPONSE "/dashboard"
    CALL "AssertAuthenticated"
    IF TS-COOKIE = WS-COOKIE-BEFORE
        CALL "RecordFailure" USING
            "Expected a new session id after login (session fixation)."
    END-IF
    CALL "FollowRedirect" USING HTTP-RESPONSE
    CALL "AssertStatus" USING HTTP-RESPONSE "200"
    CALL "AssertSee" USING HTTP-RESPONSE "You're logged in!"
    CALL "AssertSee" USING HTTP-RESPONSE "Signed in as Test User (test@example.com)."

    CALL "It" USING "shows the user and a logout button in the navigation"
    CALL "AssertSee" USING HTTP-RESPONSE
        '<span class="muted">Test User</span>'
    CALL "AssertSee" USING HTTP-RESPONSE '<form method="POST" action="/logout"'
    CALL "AssertDontSee" USING HTTP-RESPONSE 'href="/register"'

    CALL "It" USING "sends logged-in users away from the login and register pages"
    CALL "Get" USING HTTP-RESPONSE "/login"
    CALL "AssertRedirect" USING HTTP-RESPONSE "/dashboard"
    CALL "Get" USING HTTP-RESPONSE "/register"
    CALL "AssertRedirect" USING HTTP-RESPONSE "/dashboard"

    CALL "It" USING "logs users out, and forms from before stop working"
    CALL "Get" USING HTTP-RESPONSE "/dashboard"
    CALL "SessionToken" USING WS-OLD-TOKEN
    CALL "PostForm" USING HTTP-RESPONSE "/logout" " "
    CALL "AssertRedirect" USING HTTP-RESPONSE "/"
    CALL "AssertGuest"
    *> invalidate(): nothing from the logged-in session is left
    CALL "AssertSessionMissing" USING "_previous.url"
    CALL "Get" USING HTTP-RESPONSE "/dashboard"
    CALL "AssertRedirect" USING HTTP-RESPONSE "/login"
    *> The CSRF token was regenerated: the old one is refused
    MOVE SPACES TO WS-BODY
    STRING "_token=" FUNCTION TRIM(WS-OLD-TOKEN)
           "&email=test%40example.com&password=password"
        DELIMITED BY SIZE INTO WS-BODY
    END-STRING
    CALL "PostForm" USING HTTP-RESPONSE "/login" WS-BODY
    CALL "AssertStatus" USING HTTP-RESPONSE "419"

    CALL "It" USING "will not log out without a POST and its CSRF token"
    CALL "ActingAs" USING WS-USER-ID
    CALL "Get" USING HTTP-RESPONSE "/logout"
    CALL "AssertStatus" USING HTTP-RESPONSE "405"
    CALL "PostForm" USING HTTP-RESPONSE "/logout" "_token="
    CALL "AssertStatus" USING HTTP-RESPONSE "419"
    CALL "Get" USING HTTP-RESPONSE "/dashboard"
    CALL "AssertStatus" USING HTTP-RESPONSE "200"
    CALL "ResetSession"

    CALL "It" USING "does not log in with a wrong password"
    CALL "Get" USING HTTP-RESPONSE "/login"
    CALL "PostForm" USING HTTP-RESPONSE "/login"
        "email=test%40example.com&password=wrong-password"
    CALL "AssertRedirect" USING HTTP-RESPONSE "/login"
    CALL "AssertGuest"
    CALL "AssertSessionHasErrors" USING "email"
    CALL "FollowRedirect" USING HTTP-RESPONSE
    CALL "AssertSee" USING HTTP-RESPONSE
        "These credentials do not match our records."
    CALL "AssertSee" USING HTTP-RESPONSE 'value="test@example.com"'
    CALL "AssertDontSee" USING HTTP-RESPONSE "wrong-password"

    CALL "It" USING "says the same for an email that has no account"
    CALL "PostForm" USING HTTP-RESPONSE "/login"
        "email=nobody%40example.com&password=password"
    CALL "AssertRedirect" USING HTTP-RESPONSE "/login"
    CALL "AssertGuest"
    CALL "FollowRedirect" USING HTTP-RESPONSE
    CALL "AssertSee" USING HTTP-RESPONSE
        "These credentials do not match our records."

    CALL "It" USING "requires an email and a password"
    CALL "PostForm" USING HTTP-RESPONSE "/login" "email=&password="
    CALL "AssertRedirect" USING HTTP-RESPONSE "/login"
    CALL "AssertSessionHasErrors" USING "email"
    CALL "AssertSessionHasErrors" USING "password"

    CALL "It" USING "does not log in a user made without a password"
    CALL "CreateUser" USING "No Password" "nopass@example.com" " "
        WS-OTHER-ID
    CALL "PostForm" USING HTTP-RESPONSE "/login"
        "email=nopass%40example.com&password=password"
    CALL "AssertRedirect" USING HTTP-RESPONSE "/login"
    CALL "AssertGuest"

    CALL "It" USING "goes to the page the user wanted after logging in"
    CALL "ResetSession"
    CALL "Get" USING HTTP-RESPONSE "/users/create"
    CALL "AssertRedirect" USING HTTP-RESPONSE "/login"
    CALL "Get" USING HTTP-RESPONSE "/login"
    CALL "PostForm" USING HTTP-RESPONSE "/login"
        "email=test%40example.com&password=password"
    CALL "AssertRedirect" USING HTTP-RESPONSE "/users/create"

    CALL "It" USING "will not be sent off the site by an intended URL"
    *> "//users" matches /users, but as a Location it means the host
    *> "users": it must not be remembered
    CALL "ResetSession"
    CALL "Get" USING HTTP-RESPONSE "//users"
    CALL "AssertRedirect" USING HTTP-RESPONSE "/login"
    CALL "Get" USING HTTP-RESPONSE "/login"
    CALL "PostForm" USING HTTP-RESPONSE "/login"
        "email=test%40example.com&password=password"
    CALL "AssertRedirect" USING HTTP-RESPONSE "/dashboard"

    CALL "It" USING "treats a deleted user's session as a guest's"
    CALL "ActingAs" USING WS-OTHER-ID
    CALL "Get" USING HTTP-RESPONSE "/dashboard"
    CALL "AssertStatus" USING HTTP-RESPONSE "200"
    CALL "Get" USING HTTP-RESPONSE "/users"
    CALL "PostForm" USING HTTP-RESPONSE "/users/2" "_method=DELETE"
    CALL "AssertRedirect" USING HTTP-RESPONSE "/users"
    CALL "Get" USING HTTP-RESPONSE "/dashboard"
    CALL "AssertRedirect" USING HTTP-RESPONSE "/login"

    *> Breeze's LoginRequest: RateLimiter::tooManyAttempts($key, 5)
    CALL "It" USING "locks an email out for a minute after five wrong passwords"
    CALL "ResetSession"
    CALL "FreezeTime"
    CALL "Get" USING HTTP-RESPONSE "/login"
    *> The email counts in any case: the key is lower-cased
    PERFORM 3 TIMES
        CALL "PostForm" USING HTTP-RESPONSE "/login"
            "email=test%40example.com&password=wrong-password"
    END-PERFORM
    PERFORM 2 TIMES
        CALL "PostForm" USING HTTP-RESPONSE "/login"
            "email=TEST%40Example.com&password=wrong-password"
    END-PERFORM
    CALL "FollowRedirect" USING HTTP-RESPONSE
    CALL "AssertSee" USING HTTP-RESPONSE
        "These credentials do not match our records."
    *> Now even the right password is refused, and not checked
    CALL "PostForm" USING HTTP-RESPONSE "/login"
        "email=test%40example.com&password=password"
    CALL "AssertRedirect" USING HTTP-RESPONSE "/login"
    CALL "AssertGuest"
    CALL "AssertSessionHasErrors" USING "email"
    CALL "FollowRedirect" USING HTTP-RESPONSE
    CALL "AssertSee" USING HTTP-RESPONSE
        "Too many login attempts. Please try again in 60 seconds."
    CALL "Travel" USING "50"
    CALL "PostForm" USING HTTP-RESPONSE "/login"
        "email=test%40example.com&password=password"
    CALL "AssertGuest"
    CALL "FollowRedirect" USING HTTP-RESPONSE
    CALL "AssertSee" USING HTTP-RESPONSE
        "Too many login attempts. Please try again in 10 seconds."
    CALL "Travel" USING "10"
    CALL "PostForm" USING HTTP-RESPONSE "/login"
        "email=test%40example.com&password=password"
    CALL "AssertRedirect" USING HTTP-RESPONSE "/dashboard"
    CALL "AssertAuthenticated"

    CALL "It" USING "locks out that email from that address only"
    CALL "ResetSession"
    CALL "Get" USING HTTP-RESPONSE "/login"
    PERFORM 5 TIMES
        CALL "PostForm" USING HTTP-RESPONSE "/login"
            "email=test%40example.com&password=wrong-password"
    END-PERFORM
    CALL "PostForm" USING HTTP-RESPONSE "/login"
        "email=nobody%40example.com&password=password"
    CALL "FollowRedirect" USING HTTP-RESPONSE
    CALL "AssertSee" USING HTTP-RESPONSE
        "These credentials do not match our records."
    CALL "FromIp" USING "10.0.0.2"
    CALL "PostForm" USING HTTP-RESPONSE "/login"
        "email=test%40example.com&password=password"
    CALL "AssertRedirect" USING HTTP-RESPONSE "/dashboard"
    CALL "AssertAuthenticated"

    CALL "It" USING "starts counting again after a successful login"
    CALL "ResetSession"
    CALL "Get" USING HTTP-RESPONSE "/login"
    PERFORM 4 TIMES
        CALL "PostForm" USING HTTP-RESPONSE "/login"
            "email=test%40example.com&password=wrong-password"
    END-PERFORM
    CALL "PostForm" USING HTTP-RESPONSE "/login"
        "email=test%40example.com&password=password"
    CALL "AssertAuthenticated"
    CALL "PostForm" USING HTTP-RESPONSE "/logout" " "
    CALL "AssertGuest"
    CALL "Get" USING HTTP-RESPONSE "/login"
    PERFORM 4 TIMES
        CALL "PostForm" USING HTTP-RESPONSE "/login"
            "email=test%40example.com&password=wrong-password"
    END-PERFORM
    CALL "PostForm" USING HTTP-RESPONSE "/login"
        "email=test%40example.com&password=password"
    CALL "AssertRedirect" USING HTTP-RESPONSE "/dashboard"
    CALL "ResetSession"
    GOBACK.
END PROGRAM AuthenticationTest.
