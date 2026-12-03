*> ===============================================================
*> TestCase.cbl: Pest-style helpers.
*>   It               start a test:  it('does something'). Like a
*>                    fresh Laravel app per test, it empties the
*>                    rate limiter, puts the clock back and forgets
*>                    any Http fakes.
*>   Skip             ->skip('reason'): the test can't run here
*>   Get, PostForm    send a request through the Kernel, in-process,
*>                    with the session cookie, like a browser. PostForm
*>                    adds the session's _token unless the body has
*>                    one, as a form rendered with @csrf would.
*>   FollowRedirect   GET the Location of the last response
*>   WithCookie       be another browser, holding this cookie
*>   ResetSession     a fresh browser: forget and delete the session
*>   FromIp           send the next requests from this address
*>   AssertStatus     $response->assertStatus(200)
*>   AssertRedirect   $response->assertRedirect('/path')
*>   AssertSee        $response->assertSee('text')
*>   AssertDontSee    $response->assertDontSee('text')
*>   AssertHeader     $response->assertHeader('Name', 'value')
*>   AssertHeaderContains  a header with that name contains the text
*>   AssertHeaderLacks     ...or does not
*>   AssertHeaderMissing   $response->assertHeaderMissing('Name')
*>   AssertEquals     $this->assertEquals(3, $attempts): as numbers if
*>                    both are, else as text
*>   AssertStringContains  $this->assertStringContainsString($needle, $text)
*>   AssertSessionHasErrors  $response->assertSessionHasErrors('field')
*>   CreateUser       User::factory()->create([...]): a user with a
*>                    hashed password; gives back the id
*>   ActingAs         $this->actingAs($user): the browser is logged in
*>   AssertAuthenticated  $this->assertAuthenticated()
*>   AssertGuest      $this->assertGuest()
*>   AssertSessionMissing  $response->assertSessionMissing('key')
*>   RefreshDatabase  empty every table
*>   FreezeTime       $this->freezeTime()
*>   Travel           $this->travel(61)->seconds()
*>   TravelBack       $this->travelBack()
*>   HttpAssertSent   Http::assertSent(): a request with this method
*>                    and URL (* is a wildcard) was sent. Then:
*>     HttpAssertSentHeader  ...it had this header
*>     HttpAssertSentBody    ...and this body
*>   HttpAssertNotSent     Http::assertNotSent()
*>   HttpAssertSentCount   Http::assertSentCount(2)
*>   HttpAssertNothingSent Http::assertNothingSent()
*>   FinishTest       report the test that is running (✓, ⨯ or -)
*> ===============================================================

IDENTIFICATION DIVISION.
PROGRAM-ID. It.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "testing.cpy".
01 WS-ATTEMPTS                  PIC 9(9).
01 WS-RESET-AT                  PIC 9(12).
01 WS-SECONDS                   PIC 9(12).
LINKAGE SECTION.
01 L-DESCRIPTION                PIC X ANY LENGTH.
PROCEDURE DIVISION USING L-DESCRIPTION.
    CALL "FinishTest"
    CALL "RateLimiterStore" USING "flush" " " WS-ATTEMPTS WS-RESET-AT
    CALL "Clock" USING "back" WS-SECONDS
    CALL "HttpFakeReset"
    MOVE SPACES TO TS-IP
    MOVE "Y" TO TS-IN-TEST
    MOVE L-DESCRIPTION TO TS-DESCRIPTION
    MOVE "N" TO TS-TEST-FAILED TS-TEST-SKIPPED
    MOVE SPACES TO TS-FAILURE TS-SKIP-REASON
    GOBACK.
END PROGRAM It.


IDENTIFICATION DIVISION.
PROGRAM-ID. FinishTest.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "testing.cpy".
PROCEDURE DIVISION.
    IF TS-IN-TEST = "Y"
        EVALUATE TRUE
            WHEN TS-TEST-FAILED = "Y"
                ADD 1 TO TS-FAILED
                DISPLAY "  " X"E2A8AF" " " FUNCTION TRIM(TS-DESCRIPTION)
                DISPLAY "      " FUNCTION TRIM(TS-FAILURE)
            WHEN TS-TEST-SKIPPED = "Y"
                ADD 1 TO TS-SKIPPED
                DISPLAY "  - " FUNCTION TRIM(TS-DESCRIPTION) " " X"E28692" " "
                        FUNCTION TRIM(TS-SKIP-REASON)
            WHEN OTHER
                ADD 1 TO TS-PASSED
                DISPLAY "  " X"E29C93" " " FUNCTION TRIM(TS-DESCRIPTION)
        END-EVALUATE
        MOVE "N" TO TS-IN-TEST
    END-IF
    GOBACK.
END PROGRAM FinishTest.


IDENTIFICATION DIVISION.
PROGRAM-ID. RecordFailure.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "testing.cpy".
LINKAGE SECTION.
01 L-MESSAGE                    PIC X ANY LENGTH.
PROCEDURE DIVISION USING L-MESSAGE.
    *> Keep the first failure; it is usually the one that explains the rest
    IF TS-TEST-FAILED NOT = "Y"
        MOVE "Y" TO TS-TEST-FAILED
        MOVE L-MESSAGE TO TS-FAILURE
    END-IF
    GOBACK.
END PROGRAM RecordFailure.


IDENTIFICATION DIVISION.
PROGRAM-ID. Get.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "testing.cpy".
COPY "request.cpy".
LINKAGE SECTION.
COPY "response.cpy".
01 L-URI                        PIC X ANY LENGTH.
PROCEDURE DIVISION USING HTTP-RESPONSE L-URI.
    CALL "MakeRequest" USING HTTP-REQUEST "GET" L-URI " "
    MOVE TS-COOKIE TO REQ-COOKIES
    IF TS-IP NOT = SPACES
        MOVE TS-IP TO REQ-IP
    END-IF
    CALL "Kernel" USING HTTP-REQUEST HTTP-RESPONSE
    CALL "KeepCookies" USING HTTP-RESPONSE
    GOBACK.
END PROGRAM Get.


IDENTIFICATION DIVISION.
PROGRAM-ID. PostForm.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "testing.cpy".
COPY "request.cpy".
01 WS-BODY                      PIC X(8192).
01 WS-TOKEN                     PIC X(256).
01 WS-COUNT                     PIC 9(4) COMP.
LINKAGE SECTION.
COPY "response.cpy".
01 L-URI                        PIC X ANY LENGTH.
01 L-BODY                       PIC X ANY LENGTH.
PROCEDURE DIVISION USING HTTP-RESPONSE L-URI L-BODY.
    MOVE L-BODY TO WS-BODY
    MOVE 0 TO WS-COUNT
    INSPECT L-BODY TALLYING WS-COUNT FOR ALL "_token="
    IF WS-COUNT = 0
        PERFORM ADD-TOKEN
    END-IF
    CALL "MakeRequest" USING HTTP-REQUEST "POST" L-URI WS-BODY
    MOVE TS-COOKIE TO REQ-COOKIES
    IF TS-IP NOT = SPACES
        MOVE TS-IP TO REQ-IP
    END-IF
    CALL "Kernel" USING HTTP-REQUEST HTTP-RESPONSE
    CALL "KeepCookies" USING HTTP-RESPONSE
    GOBACK.

ADD-TOKEN.
    *> The token from the last page the "browser" saw
    CALL "SessionToken" USING WS-TOKEN
    IF WS-TOKEN = SPACES
        EXIT PARAGRAPH
    END-IF
    MOVE SPACES TO WS-BODY
    IF L-BODY = SPACES
        STRING "_token=" FUNCTION TRIM(WS-TOKEN)
            DELIMITED BY SIZE INTO WS-BODY
        END-STRING
    ELSE
        STRING FUNCTION TRIM(L-BODY TRAILING) "&_token="
               FUNCTION TRIM(WS-TOKEN)
            DELIMITED BY SIZE INTO WS-BODY
        END-STRING
    END-IF.
END PROGRAM PostForm.


IDENTIFICATION DIVISION.
PROGRAM-ID. SessionToken.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "session.cpy".
01 I                            PIC 9(4) COMP.
LINKAGE SECTION.
01 L-TOKEN                      PIC X(256).
PROCEDURE DIVISION USING L-TOKEN.
    *> Read straight from the store: the session was saved and closed
    *> when the last response went out
    MOVE SPACES TO L-TOKEN
    PERFORM VARYING I FROM 1 BY 1 UNTIL I > SS-COUNT
        IF SS-KEY(I) = "_token"
            MOVE SS-VAL(I) TO L-TOKEN
        END-IF
    END-PERFORM
    GOBACK.
END PROGRAM SessionToken.


IDENTIFICATION DIVISION.
PROGRAM-ID. KeepCookies.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "testing.cpy".
01 I                            PIC 9(4) COMP.
LINKAGE SECTION.
COPY "response.cpy".
PROCEDURE DIVISION USING HTTP-RESPONSE.
    *> Set-Cookie: name=value; Path=/; ... -> the jar keeps "name=value"
    PERFORM VARYING I FROM 1 BY 1 UNTIL I > RES-HEADER-COUNT
        IF FUNCTION LOWER-CASE(RES-HEADER-NAME(I)) = "set-cookie"
            MOVE SPACES TO TS-COOKIE
            UNSTRING RES-HEADER-VALUE(I) DELIMITED BY ";"
                INTO TS-COOKIE
            END-UNSTRING
        END-IF
    END-PERFORM
    GOBACK.
END PROGRAM KeepCookies.


IDENTIFICATION DIVISION.
PROGRAM-ID. WithCookie.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "testing.cpy".
LINKAGE SECTION.
01 L-COOKIE                     PIC X ANY LENGTH.
PROCEDURE DIVISION USING L-COOKIE.
    *> Another browser, holding this cookie: the current session ends
    CALL "SessionDestroy"
    MOVE L-COOKIE TO TS-COOKIE
    GOBACK.
END PROGRAM WithCookie.


IDENTIFICATION DIVISION.
PROGRAM-ID. ResetSession.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "testing.cpy".
PROCEDURE DIVISION.
    CALL "SessionDestroy"
    MOVE SPACES TO TS-COOKIE
    GOBACK.
END PROGRAM ResetSession.


IDENTIFICATION DIVISION.
PROGRAM-ID. FromIp.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "testing.cpy".
LINKAGE SECTION.
01 L-IP                         PIC X ANY LENGTH.
PROCEDURE DIVISION USING L-IP.
    *> $this->withServerVariables(['REMOTE_ADDR' => ...])
    MOVE L-IP TO TS-IP
    GOBACK.
END PROGRAM FromIp.


IDENTIFICATION DIVISION.
PROGRAM-ID. FollowRedirect.
DATA DIVISION.
WORKING-STORAGE SECTION.
01 WS-LOCATION                  PIC X(256).
01 WS-LEN                       PIC 9(4) COMP.
01 I                            PIC 9(4) COMP.
LINKAGE SECTION.
COPY "response.cpy".
PROCEDURE DIVISION USING HTTP-RESPONSE.
    MOVE SPACES TO WS-LOCATION
    PERFORM VARYING I FROM 1 BY 1 UNTIL I > RES-HEADER-COUNT
        IF FUNCTION LOWER-CASE(RES-HEADER-NAME(I)) = "location"
            MOVE RES-HEADER-VALUE(I) TO WS-LOCATION
        END-IF
    END-PERFORM
    MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-LOCATION TRAILING)) TO WS-LEN
    IF WS-LEN > 0
        CALL "Get" USING HTTP-RESPONSE WS-LOCATION(1:WS-LEN)
    END-IF
    GOBACK.
END PROGRAM FollowRedirect.


IDENTIFICATION DIVISION.
PROGRAM-ID. AssertStatus.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "testing.cpy".
01 WS-EXPECTED                  PIC 9(3).
01 WS-MESSAGE                   PIC X(300).
01 WS-SNIPPET-LEN               PIC 9(8) COMP.
LINKAGE SECTION.
COPY "response.cpy".
01 L-EXPECTED                   PIC X(3).
PROCEDURE DIVISION USING HTTP-RESPONSE L-EXPECTED.
    ADD 1 TO TS-ASSERTIONS
    MOVE L-EXPECTED TO WS-EXPECTED
    IF RES-STATUS NOT = WS-EXPECTED
        MOVE FUNCTION MIN(RES-BODY-LEN 150) TO WS-SNIPPET-LEN
        MOVE SPACES TO WS-MESSAGE
        IF WS-SNIPPET-LEN > 0
            STRING "Expected status " L-EXPECTED " but received "
                   RES-STATUS ". Body starts: "
                   RES-BODY(1:WS-SNIPPET-LEN)
                DELIMITED BY SIZE INTO WS-MESSAGE
            END-STRING
        ELSE
            STRING "Expected status " L-EXPECTED " but received "
                   RES-STATUS "."
                DELIMITED BY SIZE INTO WS-MESSAGE
            END-STRING
        END-IF
        INSPECT WS-MESSAGE REPLACING ALL X"0A" BY SPACE
        CALL "RecordFailure" USING WS-MESSAGE
    END-IF
    GOBACK.
END PROGRAM AssertStatus.


IDENTIFICATION DIVISION.
PROGRAM-ID. AssertSee.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "testing.cpy".
01 WS-COUNT                     PIC 9(8) COMP.
01 WS-MESSAGE                   PIC X(300).
LINKAGE SECTION.
COPY "response.cpy".
01 L-TEXT                       PIC X ANY LENGTH.
PROCEDURE DIVISION USING HTTP-RESPONSE L-TEXT.
    ADD 1 TO TS-ASSERTIONS
    MOVE 0 TO WS-COUNT
    IF RES-BODY-LEN > 0
        INSPECT RES-BODY(1:RES-BODY-LEN) TALLYING WS-COUNT FOR ALL L-TEXT
    END-IF
    IF WS-COUNT = 0
        MOVE SPACES TO WS-MESSAGE
        STRING "Expected to see [" L-TEXT "] in the response."
            DELIMITED BY SIZE INTO WS-MESSAGE
        END-STRING
        CALL "RecordFailure" USING WS-MESSAGE
    END-IF
    GOBACK.
END PROGRAM AssertSee.


IDENTIFICATION DIVISION.
PROGRAM-ID. AssertDontSee.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "testing.cpy".
01 WS-COUNT                     PIC 9(8) COMP.
01 WS-MESSAGE                   PIC X(300).
LINKAGE SECTION.
COPY "response.cpy".
01 L-TEXT                       PIC X ANY LENGTH.
PROCEDURE DIVISION USING HTTP-RESPONSE L-TEXT.
    ADD 1 TO TS-ASSERTIONS
    MOVE 0 TO WS-COUNT
    IF RES-BODY-LEN > 0
        INSPECT RES-BODY(1:RES-BODY-LEN) TALLYING WS-COUNT FOR ALL L-TEXT
    END-IF
    IF WS-COUNT > 0
        MOVE SPACES TO WS-MESSAGE
        STRING "Did not expect to see [" L-TEXT "] in the response."
            DELIMITED BY SIZE INTO WS-MESSAGE
        END-STRING
        CALL "RecordFailure" USING WS-MESSAGE
    END-IF
    GOBACK.
END PROGRAM AssertDontSee.


IDENTIFICATION DIVISION.
PROGRAM-ID. AssertHeader.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "testing.cpy".
01 I                            PIC 9(4) COMP.
01 WS-FOUND                     PIC X.
01 WS-MESSAGE                   PIC X(300).
LINKAGE SECTION.
COPY "response.cpy".
01 L-NAME                       PIC X ANY LENGTH.
01 L-VALUE                      PIC X ANY LENGTH.
PROCEDURE DIVISION USING HTTP-RESPONSE L-NAME L-VALUE.
    ADD 1 TO TS-ASSERTIONS
    MOVE "N" TO WS-FOUND
    PERFORM VARYING I FROM 1 BY 1 UNTIL I > RES-HEADER-COUNT
        IF FUNCTION UPPER-CASE(RES-HEADER-NAME(I))
                = FUNCTION UPPER-CASE(L-NAME)
           AND RES-HEADER-VALUE(I) = L-VALUE
            MOVE "Y" TO WS-FOUND
        END-IF
    END-PERFORM
    IF WS-FOUND = "N"
        MOVE SPACES TO WS-MESSAGE
        STRING "Expected header [" L-NAME ": " L-VALUE "]."
            DELIMITED BY SIZE INTO WS-MESSAGE
        END-STRING
        CALL "RecordFailure" USING WS-MESSAGE
    END-IF
    GOBACK.
END PROGRAM AssertHeader.


IDENTIFICATION DIVISION.
PROGRAM-ID. AssertRedirect.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "testing.cpy".
01 I                            PIC 9(4) COMP.
01 WS-LOCATION                  PIC X(256).
01 WS-MESSAGE                   PIC X(300).
LINKAGE SECTION.
COPY "response.cpy".
01 L-URL                        PIC X ANY LENGTH.
PROCEDURE DIVISION USING HTTP-RESPONSE L-URL.
    ADD 1 TO TS-ASSERTIONS
    MOVE SPACES TO WS-LOCATION
    PERFORM VARYING I FROM 1 BY 1 UNTIL I > RES-HEADER-COUNT
        IF FUNCTION LOWER-CASE(RES-HEADER-NAME(I)) = "location"
            MOVE RES-HEADER-VALUE(I) TO WS-LOCATION
        END-IF
    END-PERFORM
    IF RES-STATUS < 300 OR RES-STATUS > 308 OR WS-LOCATION NOT = L-URL
        MOVE SPACES TO WS-MESSAGE
        STRING "Expected a redirect to [" L-URL "] but received status "
               RES-STATUS " to [" FUNCTION TRIM(WS-LOCATION) "]."
            DELIMITED BY SIZE INTO WS-MESSAGE
        END-STRING
        CALL "RecordFailure" USING WS-MESSAGE
    END-IF
    GOBACK.
END PROGRAM AssertRedirect.


IDENTIFICATION DIVISION.
PROGRAM-ID. AssertHeaderContains.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "testing.cpy".
01 I                            PIC 9(4) COMP.
01 WS-COUNT                     PIC 9(4) COMP.
01 WS-MESSAGE                   PIC X(300).
LINKAGE SECTION.
COPY "response.cpy".
01 L-NAME                       PIC X ANY LENGTH.
01 L-TEXT                       PIC X ANY LENGTH.
PROCEDURE DIVISION USING HTTP-RESPONSE L-NAME L-TEXT.
    ADD 1 TO TS-ASSERTIONS
    MOVE 0 TO WS-COUNT
    PERFORM VARYING I FROM 1 BY 1 UNTIL I > RES-HEADER-COUNT
        IF FUNCTION UPPER-CASE(RES-HEADER-NAME(I))
                = FUNCTION UPPER-CASE(L-NAME)
            INSPECT RES-HEADER-VALUE(I) TALLYING WS-COUNT FOR ALL L-TEXT
        END-IF
    END-PERFORM
    IF WS-COUNT = 0
        MOVE SPACES TO WS-MESSAGE
        STRING "Expected header [" L-NAME "] to contain [" L-TEXT "]."
            DELIMITED BY SIZE INTO WS-MESSAGE
        END-STRING
        CALL "RecordFailure" USING WS-MESSAGE
    END-IF
    GOBACK.
END PROGRAM AssertHeaderContains.


IDENTIFICATION DIVISION.
PROGRAM-ID. AssertHeaderLacks.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "testing.cpy".
01 I                            PIC 9(4) COMP.
01 WS-COUNT                     PIC 9(4) COMP.
01 WS-MESSAGE                   PIC X(300).
LINKAGE SECTION.
COPY "response.cpy".
01 L-NAME                       PIC X ANY LENGTH.
01 L-TEXT                       PIC X ANY LENGTH.
PROCEDURE DIVISION USING HTTP-RESPONSE L-NAME L-TEXT.
    ADD 1 TO TS-ASSERTIONS
    MOVE 0 TO WS-COUNT
    PERFORM VARYING I FROM 1 BY 1 UNTIL I > RES-HEADER-COUNT
        IF FUNCTION UPPER-CASE(RES-HEADER-NAME(I))
                = FUNCTION UPPER-CASE(L-NAME)
            INSPECT RES-HEADER-VALUE(I) TALLYING WS-COUNT FOR ALL L-TEXT
        END-IF
    END-PERFORM
    IF WS-COUNT > 0
        MOVE SPACES TO WS-MESSAGE
        STRING "Did not expect header [" L-NAME "] to contain ["
               L-TEXT "]."
            DELIMITED BY SIZE INTO WS-MESSAGE
        END-STRING
        CALL "RecordFailure" USING WS-MESSAGE
    END-IF
    GOBACK.
END PROGRAM AssertHeaderLacks.


IDENTIFICATION DIVISION.
PROGRAM-ID. AssertHeaderMissing.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "testing.cpy".
01 I                            PIC 9(4) COMP.
01 WS-MESSAGE                   PIC X(300).
LINKAGE SECTION.
COPY "response.cpy".
01 L-NAME                       PIC X ANY LENGTH.
PROCEDURE DIVISION USING HTTP-RESPONSE L-NAME.
    ADD 1 TO TS-ASSERTIONS
    PERFORM VARYING I FROM 1 BY 1 UNTIL I > RES-HEADER-COUNT
        IF FUNCTION UPPER-CASE(RES-HEADER-NAME(I))
                = FUNCTION UPPER-CASE(L-NAME)
            MOVE SPACES TO WS-MESSAGE
            STRING "Did not expect header [" L-NAME "], got ["
                   FUNCTION TRIM(RES-HEADER-VALUE(I)) "]."
                DELIMITED BY SIZE INTO WS-MESSAGE
            END-STRING
            CALL "RecordFailure" USING WS-MESSAGE
            EXIT PERFORM
        END-IF
    END-PERFORM
    GOBACK.
END PROGRAM AssertHeaderMissing.


IDENTIFICATION DIVISION.
PROGRAM-ID. AssertEquals.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "testing.cpy".
01 WS-SAME                      PIC X.
01 WS-EXPECTED                  PIC -(17)9.
01 WS-ACTUAL                    PIC -(17)9.
01 WS-MESSAGE                   PIC X(300).
LINKAGE SECTION.
01 L-EXPECTED                   PIC X ANY LENGTH.
01 L-ACTUAL                     PIC X ANY LENGTH.
PROCEDURE DIVISION USING L-EXPECTED L-ACTUAL.
    ADD 1 TO TS-ASSERTIONS
    MOVE SPACES TO WS-MESSAGE
    IF FUNCTION TEST-NUMVAL(L-EXPECTED) = 0
       AND FUNCTION TEST-NUMVAL(L-ACTUAL) = 0
        *> "3" and a PIC 9(9) holding 000000003 are equal
        MOVE FUNCTION NUMVAL(L-EXPECTED) TO WS-EXPECTED
        MOVE FUNCTION NUMVAL(L-ACTUAL) TO WS-ACTUAL
        IF WS-EXPECTED NOT = WS-ACTUAL
            STRING "Expected [" FUNCTION TRIM(WS-EXPECTED) "] but got ["
                   FUNCTION TRIM(WS-ACTUAL) "]."
                DELIMITED BY SIZE INTO WS-MESSAGE
            END-STRING
        END-IF
    ELSE
        IF L-EXPECTED NOT = L-ACTUAL
            STRING "Expected [" FUNCTION TRIM(L-EXPECTED) "] but got ["
                   FUNCTION TRIM(L-ACTUAL) "]."
                DELIMITED BY SIZE INTO WS-MESSAGE
            END-STRING
        END-IF
    END-IF
    IF WS-MESSAGE NOT = SPACES
        CALL "RecordFailure" USING WS-MESSAGE
    END-IF
    GOBACK.
END PROGRAM AssertEquals.


IDENTIFICATION DIVISION.
PROGRAM-ID. AssertSessionHasErrors.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "testing.cpy".
COPY "session.cpy".
01 I                            PIC 9(4) COMP.
01 WS-KEY                       PIC X(48).
01 WS-FOUND                     PIC X.
01 WS-MESSAGE                   PIC X(300).
LINKAGE SECTION.
01 L-FIELD                      PIC X ANY LENGTH.
PROCEDURE DIVISION USING L-FIELD.
    *> The validator flashed "errors.<field>" into the session that
    *> the last response saved
    ADD 1 TO TS-ASSERTIONS
    MOVE SPACES TO WS-KEY
    STRING "errors." L-FIELD DELIMITED BY SIZE INTO WS-KEY
    END-STRING
    MOVE "N" TO WS-FOUND
    PERFORM VARYING I FROM 1 BY 1 UNTIL I > SS-COUNT
        IF SS-KEY(I) = WS-KEY AND SS-VAL(I) NOT = SPACES
            MOVE "Y" TO WS-FOUND
        END-IF
    END-PERFORM
    IF WS-FOUND = "N"
        MOVE SPACES TO WS-MESSAGE
        STRING "Expected the session to have an error for [" L-FIELD "]."
            DELIMITED BY SIZE INTO WS-MESSAGE
        END-STRING
        CALL "RecordFailure" USING WS-MESSAGE
    END-IF
    GOBACK.
END PROGRAM AssertSessionHasErrors.


IDENTIFICATION DIVISION.
PROGRAM-ID. RefreshDatabase.
PROCEDURE DIVISION.
    CALL "Migrate" USING "fresh" "N"
    GOBACK.
END PROGRAM RefreshDatabase.


IDENTIFICATION DIVISION.
PROGRAM-ID. CreateUser.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "model.cpy".
COPY "user.cpy".
01 WS-MESSAGE                   PIC X(300).
LINKAGE SECTION.
01 L-NAME                       PIC X ANY LENGTH.
01 L-EMAIL                      PIC X ANY LENGTH.
01 L-PASSWORD                   PIC X ANY LENGTH.
01 L-ID                         PIC X ANY LENGTH.
PROCEDURE DIVISION USING L-NAME L-EMAIL L-PASSWORD L-ID.
    MOVE SPACES TO L-ID
    INITIALIZE USER-RECORD
    MOVE L-NAME TO USER-NAME
    MOVE L-EMAIL TO USER-EMAIL
    MOVE "member" TO USER-ROLE
    MOVE "0" TO USER-NEWSLETTER
    *> A blank password makes a user like the users page does: one
    *> who cannot log in
    IF L-PASSWORD NOT = SPACES
        CALL "HashMake" USING L-PASSWORD USER-PASSWORD
    END-IF
    INITIALIZE MODEL-CALL
    MOVE "create" TO MC-OP
    MOVE USER-RECORD TO MC-RECORD
    CALL "User" USING MODEL-CALL
    IF MC-ERROR NOT = SPACES
        MOVE SPACES TO WS-MESSAGE
        STRING "CreateUser: " MC-ERROR DELIMITED BY SIZE INTO WS-MESSAGE
        END-STRING
        CALL "RecordFailure" USING WS-MESSAGE
        GOBACK
    END-IF
    MOVE MC-ID TO L-ID
    GOBACK.
END PROGRAM CreateUser.


IDENTIFICATION DIVISION.
PROGRAM-ID. ActingAs.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "testing.cpy".
COPY "request.cpy".
COPY "response.cpy".
LINKAGE SECTION.
01 L-ID                         PIC X ANY LENGTH.
PROCEDURE DIVISION USING L-ID.
    *> Log the browser's session in, without a trip through /login:
    *> open it (or a new one), Auth::login(), save, keep the cookie
    CALL "MakeRequest" USING HTTP-REQUEST "GET" "/" " "
    MOVE TS-COOKIE TO REQ-COOKIES
    CALL "SessionStart" USING HTTP-REQUEST
    CALL "AuthLogin" USING L-ID
    INITIALIZE HTTP-RESPONSE
    CALL "SessionSave" USING HTTP-RESPONSE
    CALL "KeepCookies" USING HTTP-RESPONSE
    GOBACK.
END PROGRAM ActingAs.


IDENTIFICATION DIVISION.
PROGRAM-ID. AssertAuthenticated.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "testing.cpy".
01 WS-ID                        PIC X(256).
PROCEDURE DIVISION.
    ADD 1 TO TS-ASSERTIONS
    CALL "SessionUserId" USING WS-ID
    IF WS-ID = SPACES
        CALL "RecordFailure" USING
            "The user is not authenticated."
    END-IF
    GOBACK.
END PROGRAM AssertAuthenticated.


IDENTIFICATION DIVISION.
PROGRAM-ID. AssertGuest.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "testing.cpy".
01 WS-ID                        PIC X(256).
01 WS-MESSAGE                   PIC X(300).
PROCEDURE DIVISION.
    ADD 1 TO TS-ASSERTIONS
    CALL "SessionUserId" USING WS-ID
    IF WS-ID NOT = SPACES
        MOVE SPACES TO WS-MESSAGE
        STRING "The user is authenticated, as user "
               FUNCTION TRIM(WS-ID) "."
            DELIMITED BY SIZE INTO WS-MESSAGE
        END-STRING
        CALL "RecordFailure" USING WS-MESSAGE
    END-IF
    GOBACK.
END PROGRAM AssertGuest.


IDENTIFICATION DIVISION.
PROGRAM-ID. SessionUserId.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "session.cpy".
01 I                            PIC 9(4) COMP.
LINKAGE SECTION.
01 L-ID                         PIC X(256).
PROCEDURE DIVISION USING L-ID.
    *> Who the session the last response saved is logged in as
    MOVE SPACES TO L-ID
    PERFORM VARYING I FROM 1 BY 1 UNTIL I > SS-COUNT
        IF SS-KEY(I) = "login_web"
            MOVE SS-VAL(I) TO L-ID
        END-IF
    END-PERFORM
    GOBACK.
END PROGRAM SessionUserId.


IDENTIFICATION DIVISION.
PROGRAM-ID. AssertSessionMissing.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "testing.cpy".
COPY "session.cpy".
01 I                            PIC 9(4) COMP.
01 WS-MESSAGE                   PIC X(300).
LINKAGE SECTION.
01 L-KEY                        PIC X ANY LENGTH.
PROCEDURE DIVISION USING L-KEY.
    *> The session the last response saved has no such key
    ADD 1 TO TS-ASSERTIONS
    PERFORM VARYING I FROM 1 BY 1 UNTIL I > SS-COUNT
        IF SS-KEY(I) = L-KEY
            MOVE SPACES TO WS-MESSAGE
            STRING "Expected the session not to have [" L-KEY "]."
                DELIMITED BY SIZE INTO WS-MESSAGE
            END-STRING
            CALL "RecordFailure" USING WS-MESSAGE
            EXIT PERFORM
        END-IF
    END-PERFORM
    GOBACK.
END PROGRAM AssertSessionMissing.


IDENTIFICATION DIVISION.
PROGRAM-ID. FreezeTime.
DATA DIVISION.
WORKING-STORAGE SECTION.
01 WS-SECONDS                   PIC 9(12).
PROCEDURE DIVISION.
    *> The clock stops until Travel moves it or the next test starts
    CALL "Clock" USING "freeze" WS-SECONDS
    GOBACK.
END PROGRAM FreezeTime.


IDENTIFICATION DIVISION.
PROGRAM-ID. Travel.
DATA DIVISION.
WORKING-STORAGE SECTION.
01 WS-SECONDS                   PIC 9(12).
LINKAGE SECTION.
01 L-SECONDS                    PIC X ANY LENGTH.
PROCEDURE DIVISION USING L-SECONDS.
    *> CALL "Travel" USING "61": a minute and a second from now
    COMPUTE WS-SECONDS = FUNCTION NUMVAL(L-SECONDS)
    CALL "Clock" USING "travel" WS-SECONDS
    GOBACK.
END PROGRAM Travel.


IDENTIFICATION DIVISION.
PROGRAM-ID. TravelBack.
DATA DIVISION.
WORKING-STORAGE SECTION.
01 WS-SECONDS                   PIC 9(12).
PROCEDURE DIVISION.
    CALL "Clock" USING "back" WS-SECONDS
    GOBACK.
END PROGRAM TravelBack.


IDENTIFICATION DIVISION.
PROGRAM-ID. Skip.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "testing.cpy".
LINKAGE SECTION.
01 L-REASON                     PIC X ANY LENGTH.
PROCEDURE DIVISION USING L-REASON.
    *> CALL "Skip" USING "HTTP_ECHO_URL is not set": the test counts
    *> as skipped, not passed. Assertions after it still run.
    MOVE "Y" TO TS-TEST-SKIPPED
    MOVE L-REASON TO TS-SKIP-REASON
    GOBACK.
END PROGRAM Skip.


IDENTIFICATION DIVISION.
PROGRAM-ID. AssertStringContains.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "testing.cpy".
01 WS-LEN                       PIC 9(8) COMP.
01 WS-COUNT                     PIC 9(8) COMP.
01 WS-MESSAGE                   PIC X(300).
LINKAGE SECTION.
01 L-NEEDLE                     PIC X ANY LENGTH.
01 L-TEXT                       PIC X ANY LENGTH.
PROCEDURE DIVISION USING L-NEEDLE L-TEXT.
    ADD 1 TO TS-ASSERTIONS
    MOVE FUNCTION LENGTH(FUNCTION TRIM(L-NEEDLE TRAILING)) TO WS-LEN
    MOVE 0 TO WS-COUNT
    IF WS-LEN > 0
        INSPECT L-TEXT TALLYING WS-COUNT FOR ALL L-NEEDLE(1:WS-LEN)
    END-IF
    IF WS-COUNT = 0
        MOVE SPACES TO WS-MESSAGE
        STRING "Expected [" FUNCTION TRIM(L-TEXT) "] to contain ["
               FUNCTION TRIM(L-NEEDLE) "]."
            DELIMITED BY SIZE INTO WS-MESSAGE
        END-STRING
        CALL "RecordFailure" USING WS-MESSAGE
    END-IF
    GOBACK.
END PROGRAM AssertStringContains.


IDENTIFICATION DIVISION.
PROGRAM-ID. HttpAssertSent.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "testing.cpy".
COPY "httpfake.cpy".
01 WS-METHOD                    PIC X(8).
01 WS-MATCH                     PIC X.
01 WS-MESSAGE                   PIC X(300).
01 I                            PIC 9(4) COMP.
LINKAGE SECTION.
01 L-METHOD                     PIC X ANY LENGTH.
01 L-URL                        PIC X ANY LENGTH.
PROCEDURE DIVISION USING L-METHOD L-URL.
    *> Http::assertSent(fn ($request) => $request->method() == 'POST'
    *>     && $request->url() == '...'). The URL may use * wildcards.
    *> HttpAssertSentHeader and HttpAssertSentBody then look at the
    *> first request that matched.
    ADD 1 TO TS-ASSERTIONS
    MOVE FUNCTION UPPER-CASE(L-METHOD) TO WS-METHOD
    MOVE 0 TO HF-ASSERT-AT
    PERFORM VARYING I FROM 1 BY 1
            UNTIL I > HF-SENT-COUNT OR I > 16
        IF HF-SENT-METHOD(I) = WS-METHOD
            CALL "StrIs" USING L-URL HF-SENT-URL(I) WS-MATCH
            IF WS-MATCH = "Y"
                MOVE I TO HF-ASSERT-AT
                EXIT PERFORM
            END-IF
        END-IF
    END-PERFORM
    IF HF-ASSERT-AT = 0
        MOVE SPACES TO WS-MESSAGE
        STRING "An expected request was not recorded: "
               FUNCTION TRIM(WS-METHOD) " " FUNCTION TRIM(L-URL)
            DELIMITED BY SIZE INTO WS-MESSAGE
        END-STRING
        CALL "RecordFailure" USING WS-MESSAGE
    END-IF
    GOBACK.
END PROGRAM HttpAssertSent.


IDENTIFICATION DIVISION.
PROGRAM-ID. HttpAssertNotSent.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "testing.cpy".
COPY "httpfake.cpy".
01 WS-METHOD                    PIC X(8).
01 WS-MATCH                     PIC X.
01 WS-MESSAGE                   PIC X(300).
01 I                            PIC 9(4) COMP.
LINKAGE SECTION.
01 L-METHOD                     PIC X ANY LENGTH.
01 L-URL                        PIC X ANY LENGTH.
PROCEDURE DIVISION USING L-METHOD L-URL.
    ADD 1 TO TS-ASSERTIONS
    MOVE FUNCTION UPPER-CASE(L-METHOD) TO WS-METHOD
    PERFORM VARYING I FROM 1 BY 1
            UNTIL I > HF-SENT-COUNT OR I > 16
        IF HF-SENT-METHOD(I) = WS-METHOD
            CALL "StrIs" USING L-URL HF-SENT-URL(I) WS-MATCH
            IF WS-MATCH = "Y"
                MOVE SPACES TO WS-MESSAGE
                STRING "Unexpected request was recorded: "
                       FUNCTION TRIM(WS-METHOD) " "
                       FUNCTION TRIM(HF-SENT-URL(I))
                    DELIMITED BY SIZE INTO WS-MESSAGE
                END-STRING
                CALL "RecordFailure" USING WS-MESSAGE
                EXIT PERFORM
            END-IF
        END-IF
    END-PERFORM
    GOBACK.
END PROGRAM HttpAssertNotSent.


IDENTIFICATION DIVISION.
PROGRAM-ID. HttpAssertSentCount.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "testing.cpy".
COPY "httpfake.cpy".
01 WS-EXPECTED                  PIC Z(3)9.
01 WS-ACTUAL                    PIC Z(3)9.
01 WS-MESSAGE                   PIC X(300).
LINKAGE SECTION.
01 L-COUNT                      PIC X ANY LENGTH.
PROCEDURE DIVISION USING L-COUNT.
    ADD 1 TO TS-ASSERTIONS
    MOVE FUNCTION NUMVAL(L-COUNT) TO WS-EXPECTED
    MOVE HF-SENT-COUNT TO WS-ACTUAL
    IF WS-EXPECTED NOT = WS-ACTUAL
        MOVE SPACES TO WS-MESSAGE
        STRING "Expected " FUNCTION TRIM(WS-EXPECTED)
               " requests to be sent, but " FUNCTION TRIM(WS-ACTUAL)
               " were."
            DELIMITED BY SIZE INTO WS-MESSAGE
        END-STRING
        CALL "RecordFailure" USING WS-MESSAGE
    END-IF
    GOBACK.
END PROGRAM HttpAssertSentCount.


IDENTIFICATION DIVISION.
PROGRAM-ID. HttpAssertNothingSent.
PROCEDURE DIVISION.
    CALL "HttpAssertSentCount" USING "0"
    GOBACK.
END PROGRAM HttpAssertNothingSent.


IDENTIFICATION DIVISION.
PROGRAM-ID. HttpAssertSentHeader.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "testing.cpy".
COPY "httpfake.cpy".
01 WS-NAME                      PIC X(64).
01 WS-MESSAGE                   PIC X(300).
01 K                            PIC 9(4) COMP.
01 I                            PIC 9(4) COMP.
LINKAGE SECTION.
01 L-NAME                       PIC X ANY LENGTH.
01 L-VALUE                      PIC X ANY LENGTH.
PROCEDURE DIVISION USING L-NAME L-VALUE.
    *> $request->hasHeader('Name', 'value'), on the request
    *> HttpAssertSent found
    ADD 1 TO TS-ASSERTIONS
    IF HF-ASSERT-AT = 0
        CALL "RecordFailure" USING
            "No request to look at: call HttpAssertSent first."
        GOBACK
    END-IF
    MOVE HF-ASSERT-AT TO K
    MOVE FUNCTION LOWER-CASE(L-NAME) TO WS-NAME
    MOVE SPACES TO WS-MESSAGE
    PERFORM VARYING I FROM 1 BY 1 UNTIL I > HF-SENT-HEADER-COUNT(K)
        IF FUNCTION LOWER-CASE(HF-SENT-HEADER-NAME(K, I)) = WS-NAME
            EXIT PERFORM
        END-IF
    END-PERFORM
    EVALUATE TRUE
        WHEN I > HF-SENT-HEADER-COUNT(K)
            STRING "The request had no [" FUNCTION TRIM(L-NAME)
                   "] header."
                DELIMITED BY SIZE INTO WS-MESSAGE
            END-STRING
        WHEN HF-SENT-HEADER-VALUE(K, I) NOT = L-VALUE
            STRING "Header [" FUNCTION TRIM(L-NAME) "] was ["
                   FUNCTION TRIM(HF-SENT-HEADER-VALUE(K, I)) "], not ["
                   FUNCTION TRIM(L-VALUE) "]."
                DELIMITED BY SIZE INTO WS-MESSAGE
            END-STRING
    END-EVALUATE
    IF WS-MESSAGE NOT = SPACES
        CALL "RecordFailure" USING WS-MESSAGE
    END-IF
    GOBACK.
END PROGRAM HttpAssertSentHeader.


IDENTIFICATION DIVISION.
PROGRAM-ID. HttpAssertSentBody.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "testing.cpy".
COPY "httpfake.cpy".
01 WS-LEN                       PIC 9(8) COMP.
01 WS-MESSAGE                   PIC X(300).
01 K                            PIC 9(4) COMP.
LINKAGE SECTION.
01 L-BODY                       PIC X ANY LENGTH.
PROCEDURE DIVISION USING L-BODY.
    *> The body of the request HttpAssertSent found is exactly this
    ADD 1 TO TS-ASSERTIONS
    IF HF-ASSERT-AT = 0
        CALL "RecordFailure" USING
            "No request to look at: call HttpAssertSent first."
        GOBACK
    END-IF
    MOVE HF-ASSERT-AT TO K
    MOVE FUNCTION LENGTH(FUNCTION TRIM(L-BODY TRAILING)) TO WS-LEN
    IF WS-LEN NOT = HF-SENT-BODY-LEN(K)
       OR HF-SENT-BODY(K) NOT = L-BODY
        MOVE SPACES TO WS-MESSAGE
        STRING "The request body was [" FUNCTION TRIM(HF-SENT-BODY(K))
               "], not [" FUNCTION TRIM(L-BODY) "]."
            DELIMITED BY SIZE INTO WS-MESSAGE
        END-STRING
        CALL "RecordFailure" USING WS-MESSAGE
    END-IF
    GOBACK.
END PROGRAM HttpAssertSentBody.
