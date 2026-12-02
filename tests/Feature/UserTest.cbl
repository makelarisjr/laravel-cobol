*> ===============================================================
*> UserTest: the users resource, from login to XSS. Taylor, user 1,
*> is logged in; the users the tests create start at id 2.
*> ===============================================================
IDENTIFICATION DIVISION.
PROGRAM-ID. UserTest.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "response.cpy".
01 WS-41-CHARS                  PIC X(41) VALUE ALL "a".
01 WS-300-CHARS                 PIC X(300) VALUE ALL "a".
01 WS-BODY                      PIC X(1024).
01 WS-I                         PIC 9(4).
01 WS-I-EDIT                    PIC Z(3)9.
01 WS-I-TEXT                    PIC X(4).
01 WS-TAYLOR                    PIC X(32).
PROCEDURE DIVISION.
    CALL "RefreshDatabase"
    CALL "ResetSession"

    CALL "It" USING "sends guests to the login page"
    CALL "Get" USING HTTP-RESPONSE "/users"
    CALL "AssertRedirect" USING HTTP-RESPONSE "/login"
    CALL "PostForm" USING HTTP-RESPONSE "/users"
        "name=Ada&email=ada%40example.com&role=member"
    CALL "AssertRedirect" USING HTTP-RESPONSE "/login"

    CALL "CreateUser" USING "Taylor Otwell" "taylor@example.com"
        "password" WS-TAYLOR
    CALL "ActingAs" USING WS-TAYLOR

    CALL "It" USING "lists the users, starting with the one logged in"
    CALL "Get" USING HTTP-RESPONSE "/users"
    CALL "AssertStatus" USING HTTP-RESPONSE "200"
    CALL "AssertSee" USING HTTP-RESPONSE "Taylor Otwell"

    CALL "It" USING "puts the session's CSRF token in the form"
    CALL "Get" USING HTTP-RESPONSE "/users/create"
    CALL "AssertStatus" USING HTTP-RESPONSE "200"
    CALL "AssertSee" USING HTTP-RESPONSE
        '<input type="hidden" name="_token" value="'
    CALL "AssertSee" USING HTTP-RESPONSE '" autocomplete="off">'

    CALL "It" USING "refuses a form post without a CSRF token (419)"
    CALL "PostForm" USING HTTP-RESPONSE "/users"
        "_token=&name=Ada&email=ada%40example.com&role=member"
    CALL "AssertStatus" USING HTTP-RESPONSE "419"
    CALL "AssertSee" USING HTTP-RESPONSE "Page Expired"

    CALL "It" USING "refuses a form post with the wrong CSRF token (419)"
    CALL "PostForm" USING HTTP-RESPONSE "/users"
        "_token=0000000000000000000000000000000000000000&name=Ada"
    CALL "AssertStatus" USING HTTP-RESPONSE "419"

    CALL "It" USING "redirects back with errors when fields are missing"
    CALL "Get" USING HTTP-RESPONSE "/users/create"
    CALL "PostForm" USING HTTP-RESPONSE "/users" "name=&email=&role=member"
    CALL "AssertRedirect" USING HTTP-RESPONSE "/users/create"
    CALL "AssertSessionHasErrors" USING "name"
    CALL "AssertSessionHasErrors" USING "email"
    CALL "FollowRedirect" USING HTTP-RESPONSE
    CALL "AssertStatus" USING HTTP-RESPONSE "200"
    CALL "AssertSee" USING HTTP-RESPONSE "Please fix the errors below."
    CALL "AssertSee" USING HTTP-RESPONSE "The name field is required."
    CALL "AssertSee" USING HTTP-RESPONSE "The email field is required."

    CALL "It" USING "shows flashed errors only once"
    CALL "Get" USING HTTP-RESPONSE "/users/create"
    CALL "AssertDontSee" USING HTTP-RESPONSE "The name field is required."

    CALL "It" USING "keeps old input in text fields, the select, checkbox and textarea"
    CALL "PostForm" USING HTTP-RESPONSE "/users"
        "name=Ada&email=not-an-email&role=admin&newsletter=0&newsletter=1&bio=Hi+%3Cthere%3E"
    CALL "AssertRedirect" USING HTTP-RESPONSE "/users/create"
    CALL "FollowRedirect" USING HTTP-RESPONSE
    CALL "AssertSee" USING HTTP-RESPONSE
        "The email field must be a valid email address."
    CALL "AssertSee" USING HTTP-RESPONSE 'value="Ada"'
    CALL "AssertSee" USING HTTP-RESPONSE 'value="not-an-email"'
    CALL "AssertSee" USING HTTP-RESPONSE '<option value="admin" selected>'
    CALL "AssertSee" USING HTTP-RESPONSE '<option value="member" >'
    CALL "AssertSee" USING HTTP-RESPONSE 'value="1" checked>'
    CALL "AssertSee" USING HTTP-RESPONSE ">Hi &lt;there&gt;</textarea>"

    CALL "It" USING "rejects a role that is not one of the options"
    CALL "PostForm" USING HTTP-RESPONSE "/users"
        "name=Ada&email=ada%40example.com&role=owner"
    CALL "AssertRedirect" USING HTTP-RESPONSE "/users/create"
    CALL "FollowRedirect" USING HTTP-RESPONSE
    CALL "AssertSee" USING HTTP-RESPONSE "The selected role is invalid."

    CALL "It" USING "rejects a name longer than its 40-character column"
    MOVE SPACES TO WS-BODY
    STRING "name=" WS-41-CHARS "&email=long%40example.com&role=member"
        DELIMITED BY SIZE INTO WS-BODY
    END-STRING
    CALL "PostForm" USING HTTP-RESPONSE "/users" WS-BODY
    CALL "AssertRedirect" USING HTTP-RESPONSE "/users/create"
    CALL "FollowRedirect" USING HTTP-RESPONSE
    CALL "AssertSee" USING HTTP-RESPONSE
        "The name field must not be greater than 40 characters."

    CALL "It" USING "rejects input too long for the buffer, never truncates it"
    MOVE SPACES TO WS-BODY
    STRING "name=" WS-300-CHARS "&email=huge%40example.com&role=member"
        DELIMITED BY SIZE INTO WS-BODY
    END-STRING
    CALL "PostForm" USING HTTP-RESPONSE "/users" WS-BODY
    CALL "AssertRedirect" USING HTTP-RESPONSE "/users/create"
    CALL "FollowRedirect" USING HTTP-RESPONSE
    CALL "AssertSee" USING HTTP-RESPONSE
        "The name field must not be greater than 256 characters."

    CALL "It" USING "creates a user, redirects to them and flashes a message"
    CALL "PostForm" USING HTTP-RESPONSE "/users"
        "name=Ada+Lovelace&email=ada%40example.com&role=admin&newsletter=0&newsletter=1&bio=First+programmer"
    CALL "AssertRedirect" USING HTTP-RESPONSE "/users/2"
    CALL "FollowRedirect" USING HTTP-RESPONSE
    CALL "AssertStatus" USING HTTP-RESPONSE "200"
    CALL "AssertSee" USING HTTP-RESPONSE "User created."
    CALL "AssertSee" USING HTTP-RESPONSE "Ada Lovelace"
    CALL "AssertSee" USING HTTP-RESPONSE "ada@example.com"
    CALL "AssertSee" USING HTTP-RESPONSE "Subscribed"
    CALL "AssertSee" USING HTTP-RESPONSE "First programmer"

    CALL "It" USING "shows the flash message only once"
    CALL "Get" USING HTTP-RESPONSE "/users/2"
    CALL "AssertSee" USING HTTP-RESPONSE "Ada Lovelace"
    CALL "AssertDontSee" USING HTTP-RESPONSE "User created."

    CALL "It" USING "lists users"
    CALL "Get" USING HTTP-RESPONSE "/users"
    CALL "AssertStatus" USING HTTP-RESPONSE "200"
    CALL "AssertSee" USING HTTP-RESPONSE "Ada Lovelace"
    CALL "AssertDontSee" USING HTTP-RESPONSE "No users yet."

    CALL "It" USING "rejects a duplicate email"
    CALL "Get" USING HTTP-RESPONSE "/users/create"
    CALL "PostForm" USING HTTP-RESPONSE "/users"
        "name=Someone+Else&email=ada%40example.com&role=member"
    CALL "AssertRedirect" USING HTTP-RESPONSE "/users/create"
    CALL "FollowRedirect" USING HTTP-RESPONSE
    CALL "AssertSee" USING HTTP-RESPONSE "The email has already been taken."

    CALL "It" USING "escapes user input in {{ }} so scripts cannot run"
    CALL "PostForm" USING HTTP-RESPONSE "/users"
        "name=%3Cscript%3Ealert(1)%3C%2Fscript%3E&email=eve%40example.com&role=member"
    CALL "AssertRedirect" USING HTTP-RESPONSE "/users/3"
    CALL "FollowRedirect" USING HTTP-RESPONSE
    CALL "AssertSee" USING HTTP-RESPONSE
        "&lt;script&gt;alert(1)&lt;/script&gt;"
    CALL "AssertDontSee" USING HTTP-RESPONSE "<script>alert(1)"

    CALL "It" USING "fills in the edit form, with PUT spoofed by @method"
    CALL "Get" USING HTTP-RESPONSE "/users/2/edit"
    CALL "AssertStatus" USING HTTP-RESPONSE "200"
    CALL "AssertSee" USING HTTP-RESPONSE 'value="Ada Lovelace"'
    CALL "AssertSee" USING HTTP-RESPONSE
        '<input type="hidden" name="_method" value="PUT">'
    CALL "AssertSee" USING HTTP-RESPONSE '<option value="admin" selected>'
    CALL "AssertSee" USING HTTP-RESPONSE 'value="1" checked>'
    CALL "AssertSee" USING HTTP-RESPONSE ">First programmer</textarea>"

    CALL "It" USING "updates a user, keeping their own email"
    CALL "PostForm" USING HTTP-RESPONSE "/users/2"
        "_method=PUT&name=Ada+King&email=ada%40example.com&role=editor&newsletter=0&bio="
    CALL "AssertRedirect" USING HTTP-RESPONSE "/users/2"
    CALL "FollowRedirect" USING HTTP-RESPONSE
    CALL "AssertSee" USING HTTP-RESPONSE "User updated."
    CALL "AssertSee" USING HTTP-RESPONSE "Ada King"
    CALL "AssertSee" USING HTTP-RESPONSE "Not subscribed"
    CALL "AssertDontSee" USING HTTP-RESPONSE "First programmer"

    CALL "It" USING "will not take another user's email on update"
    CALL "Get" USING HTTP-RESPONSE "/users/2/edit"
    CALL "PostForm" USING HTTP-RESPONSE "/users/2"
        "_method=PUT&name=Ada+King&email=eve%40example.com&role=editor"
    CALL "AssertRedirect" USING HTTP-RESPONSE "/users/2/edit"
    CALL "FollowRedirect" USING HTTP-RESPONSE
    CALL "AssertSee" USING HTTP-RESPONSE "The email has already been taken."
    CALL "AssertSee" USING HTTP-RESPONSE 'value="eve@example.com"'

    CALL "It" USING "deletes a user, with DELETE spoofed by @method"
    CALL "PostForm" USING HTTP-RESPONSE "/users/3" "_method=DELETE"
    CALL "AssertRedirect" USING HTTP-RESPONSE "/users"
    CALL "FollowRedirect" USING HTTP-RESPONSE
    CALL "AssertSee" USING HTTP-RESPONSE "User deleted."
    CALL "Get" USING HTTP-RESPONSE "/users/3"
    CALL "AssertStatus" USING HTTP-RESPONSE "404"

    CALL "It" USING "answers 405 for a spoofed method the route does not have"
    CALL "PostForm" USING HTTP-RESPONSE "/users/2" "_method=PATCH"
    CALL "AssertStatus" USING HTTP-RESPONSE "405"

    CALL "It" USING "returns 404 for a user that does not exist"
    CALL "Get" USING HTTP-RESPONSE "/users/999"
    CALL "AssertStatus" USING HTTP-RESPONSE "404"

    CALL "It" USING "does not let a 10-digit id wrap around to user 1"
    CALL "Get" USING HTTP-RESPONSE "/users/1000000001"
    CALL "AssertStatus" USING HTTP-RESPONSE "404"

    CALL "It" USING "replaces a forged session cookie with a new session"
    CALL "WithCookie" USING "laravel_cobol_session=../../../.env"
    CALL "Get" USING HTTP-RESPONSE "/login"
    CALL "AssertStatus" USING HTTP-RESPONSE "200"
    CALL "AssertHeaderContains" USING HTTP-RESPONSE
        "Set-Cookie" "laravel_cobol_session="
    CALL "AssertHeaderLacks" USING HTTP-RESPONSE "Set-Cookie" ".env"
    *> ...and the new session works: its token is accepted
    CALL "PostForm" USING HTTP-RESPONSE "/login" "email=&password="
    CALL "AssertRedirect" USING HTTP-RESPONSE "/login"
    CALL "ActingAs" USING WS-TAYLOR

    CALL "It" USING "stops a long list at a whole row and says so"
    PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > 120
        MOVE WS-I TO WS-I-EDIT
        MOVE FUNCTION TRIM(WS-I-EDIT) TO WS-I-TEXT
        MOVE SPACES TO WS-BODY
        STRING "name=User+" DELIMITED BY SIZE
               WS-I-TEXT DELIMITED BY SPACE
               "&email=user" DELIMITED BY SIZE
               WS-I-TEXT DELIMITED BY SPACE
               "%40example.com&role=member" DELIMITED BY SIZE
            INTO WS-BODY
        END-STRING
        CALL "PostForm" USING HTTP-RESPONSE "/users" WS-BODY
    END-PERFORM
    CALL "AssertStatus" USING HTTP-RESPONSE "302"
    CALL "Get" USING HTTP-RESPONSE "/users"
    CALL "AssertStatus" USING HTTP-RESPONSE "200"
    CALL "AssertSee" USING HTTP-RESPONSE "Pagination is not ported yet."
    *> The last row is whole: it ends in </tr> and a newline, then the
    *> {!! $rows !!} line adds its own newline before </tbody>
    CALL "AssertSee" USING HTTP-RESPONSE
        "</td></tr>" & X"0A" & X"0A" & "    </tbody>"
    CALL "AssertDontSee" USING HTTP-RESPONSE "User 120<"
    GOBACK.
END PROGRAM UserTest.
