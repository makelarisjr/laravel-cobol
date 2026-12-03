*> ===============================================================
*> TestCase.cbl: Pest-style helpers.
*>   It               start a test:  it('does something'). Like a
*>                    fresh Laravel app per test, it empties the
*>                    rate limiter, puts the clock back, forgets
*>                    any Http, Process and Queue fakes, empties
*>                    the log and reads routes/console.txt again.
*>   Skip             ->skip('reason'): the test can't run here
*>   Get, PostForm    send a request through the Kernel, in-process,
*>                    with the session cookie, like a browser. PostForm
*>                    adds the session's _token unless the body has
*>                    one, as a form rendered with @csrf would.
*>   GetJson, PostJson, PutJson, PatchJson, DeleteJson
*>                    $this->getJson() and friends: a JSON body, and
*>                    Accept: application/json. No CSRF token is added.
*>   WithToken        $this->withToken($token): Authorization: Bearer
*>   WithHeader       $this->withHeader('Accept', 'application/json'):
*>                    Accept, Content-Type, Authorization or
*>                    X-Requested-With, for the rest of the test
*>   SanctumActingAs  Sanctum::actingAs($user): make the user a token
*>                    and send it with the next requests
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
*>   AssertJsonPath   $response->assertJsonPath('data.name', 'Ada'):
*>                    numbers, true and false as written; see JsonGet
*>   AssertJsonType   ...->whereType('data.bio', 'null'): string,
*>                    number, boolean, null, array or object
*>   AssertJsonCount  $response->assertJsonCount(3, 'data')
*>   AssertJsonMissingPath   $response->assertJsonMissingPath('password')
*>   AssertJsonValidationErrors  ...('email'): a 422's errors name it
*>   AssertExactJson  the body is exactly this JSON text (unlike
*>                    Laravel's, key order counts)
*>   AssertNoContent  $response->assertNoContent(): 204, no body
*>   CreateUser       User::factory()->create([...]): a user with a
*>                    hashed password; gives back the id
*>   ActingAs         $this->actingAs($user): the browser is logged in
*>   AssertAuthenticated  $this->assertAuthenticated()
*>   AssertGuest      $this->assertGuest()
*>   AssertSessionMissing  $response->assertSessionMissing('key')
*>   RefreshDatabase  empty every table
*>   FreezeTime       $this->freezeTime()
*>   Travel           $this->travel(61)->seconds()
*>   TravelTo         $this->travelTo('2026-12-06 00:00:00'): the
*>                    clock stops at that moment (UTC)
*>   TravelBack       $this->travelBack()
*>   HttpAssertSent   Http::assertSent(): a request with this method
*>                    and URL (* is a wildcard) was sent. Then:
*>     HttpAssertSentHeader  ...it had this header
*>     HttpAssertSentBody    ...and this body
*>   HttpAssertNotSent     Http::assertNotSent()
*>   HttpAssertSentCount   Http::assertSentCount(2)
*>   HttpAssertNothingSent Http::assertNothingSent()
*>   ProcessAssertRan Process::assertRan(): a process with this
*>                    command (* is a wildcard) ran. Then:
*>     ProcessAssertRanWithEnv    ...it was given this variable
*>     ProcessAssertRanInPath     ...it ran in this directory
*>     ProcessAssertRanWithInput  ...it was given this input
*>   ProcessAssertNotRan      Process::assertNotRan()
*>   ProcessAssertRanTimes    Process::assertRanTimes('git *', 2)
*>   ProcessAssertNothingRan  Process::assertNothingRan()
*>   QueueAssertPushed       Queue::assertPushed(ProcessPodcast::class)
*>   QueueAssertPushedOn     Queue::assertPushedOn('podcasts', ...)
*>   QueueAssertPushedTimes  Queue::assertPushed(..., 2)
*>   QueueAssertPushedWith   ...pushed with this data
*>   QueueAssertNotPushed    Queue::assertNotPushed()
*>   QueueAssertNothingPushed  Queue::assertNothingPushed()
*>   RunJob           $job->withFakeQueueInteractions()->handle(). Then:
*>     JobAssertReleased, JobAssertNotReleased, JobAssertFailed,
*>     JobAssertNotFailed  $job->assertReleased(30) and the rest
*>     JobAssertThrew       it threw (JobThrow) this message
*>   QueueWork        $this->artisan('queue:work --stop-when-empty'),
*>                    quietly, in this process
*>   RunArtisan       $this->artisan('report:send --dry-run'): an app
*>                    command from routes/console.txt, or
*>                    schedule:run (quietly), in this process. Then:
*>     AssertExitCode   ->assertExitCode(0)
*>   UseConsoleRoutes read this file instead of routes/console.txt,
*>                    until the next test
*>   AssertLogged     Log::spy() ... shouldHaveReceived('error'): an
*>                    entry of this level contains the text
*>   AssertNotLogged  ...or none does
*>   AssertNothingLogged  the log is empty
*>   LogFlush         empty the log (It does, before every test)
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
    CALL "ProcessFakeReset"
    CALL "QueueFakeReset"
    CALL "LogFlush"
    CALL "UseConsoleRoutes" USING " "
    MOVE 0 TO TS-EXIT-CODE
    MOVE SPACES TO TS-IP TS-AUTHORIZATION TS-ACCEPT TS-CONTENT-TYPE
                   TS-REQUESTED-WITH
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
    CALL "FillRequest" USING HTTP-REQUEST "GET" L-URI " "
    CALL "ApplyTestHeaders" USING HTTP-REQUEST
    CALL "PrepareRequest" USING HTTP-REQUEST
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
    CALL "FillRequest" USING HTTP-REQUEST "POST" L-URI WS-BODY
    CALL "ApplyTestHeaders" USING HTTP-REQUEST
    CALL "PrepareRequest" USING HTTP-REQUEST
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
PROGRAM-ID. TravelTo.
DATA DIVISION.
WORKING-STORAGE SECTION.
01 WS-SECONDS                   PIC 9(12).
01 WS-DATE                      PIC 9(8).
LINKAGE SECTION.
01 L-MOMENT                     PIC X(19).
PROCEDURE DIVISION USING L-MOMENT.
    *> CALL "TravelTo" USING "2026-12-06 00:00:00": "Y-m-d H:i:s", UTC
    COMPUTE WS-DATE = FUNCTION NUMVAL(L-MOMENT(1:4)) * 10000
                    + FUNCTION NUMVAL(L-MOMENT(6:2)) * 100
                    + FUNCTION NUMVAL(L-MOMENT(9:2))
    COMPUTE WS-SECONDS =
        (FUNCTION INTEGER-OF-DATE(WS-DATE)
         - FUNCTION INTEGER-OF-DATE(19700101)) * 86400
        + FUNCTION NUMVAL(L-MOMENT(12:2)) * 3600
        + FUNCTION NUMVAL(L-MOMENT(15:2)) * 60
        + FUNCTION NUMVAL(L-MOMENT(18:2))
    CALL "Clock" USING "at" WS-SECONDS
    GOBACK.
END PROGRAM TravelTo.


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


IDENTIFICATION DIVISION.
PROGRAM-ID. ApplyTestHeaders.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "testing.cpy".
LINKAGE SECTION.
COPY "request.cpy".
PROCEDURE DIVISION USING HTTP-REQUEST.
    *> What the "browser" sends with every request: its cookie, its
    *> address, and the headers the test asked for
    MOVE TS-COOKIE TO REQ-COOKIES
    IF TS-IP NOT = SPACES
        MOVE TS-IP TO REQ-IP
    END-IF
    IF TS-AUTHORIZATION NOT = SPACES
        MOVE TS-AUTHORIZATION TO REQ-AUTHORIZATION
    END-IF
    IF TS-ACCEPT NOT = SPACES
        MOVE TS-ACCEPT TO REQ-ACCEPT
    END-IF
    IF TS-CONTENT-TYPE NOT = SPACES
        MOVE TS-CONTENT-TYPE TO REQ-CONTENT-TYPE
    END-IF
    IF TS-REQUESTED-WITH NOT = SPACES
        MOVE TS-REQUESTED-WITH TO REQ-REQUESTED-WITH
    END-IF
    GOBACK.
END PROGRAM ApplyTestHeaders.


IDENTIFICATION DIVISION.
PROGRAM-ID. SendJson.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "request.cpy".
LINKAGE SECTION.
COPY "response.cpy".
01 L-METHOD                     PIC X ANY LENGTH.
01 L-URI                        PIC X ANY LENGTH.
01 L-BODY                       PIC X ANY LENGTH.
PROCEDURE DIVISION USING HTTP-RESPONSE L-METHOD L-URI L-BODY.
    *> $this->json($method, $uri, $data): Content-Type and Accept are
    *> application/json unless WithHeader said otherwise
    CALL "FillRequest" USING HTTP-REQUEST L-METHOD L-URI L-BODY
    MOVE "application/json" TO REQ-CONTENT-TYPE REQ-ACCEPT
    CALL "ApplyTestHeaders" USING HTTP-REQUEST
    CALL "PrepareRequest" USING HTTP-REQUEST
    CALL "Kernel" USING HTTP-REQUEST HTTP-RESPONSE
    CALL "KeepCookies" USING HTTP-RESPONSE
    GOBACK.
END PROGRAM SendJson.


IDENTIFICATION DIVISION.
PROGRAM-ID. GetJson.
DATA DIVISION.
LINKAGE SECTION.
COPY "response.cpy".
01 L-URI                        PIC X ANY LENGTH.
PROCEDURE DIVISION USING HTTP-RESPONSE L-URI.
    CALL "SendJson" USING HTTP-RESPONSE "GET" L-URI " "
    GOBACK.
END PROGRAM GetJson.


IDENTIFICATION DIVISION.
PROGRAM-ID. PostJson.
DATA DIVISION.
LINKAGE SECTION.
COPY "response.cpy".
01 L-URI                        PIC X ANY LENGTH.
01 L-BODY                       PIC X ANY LENGTH.
PROCEDURE DIVISION USING HTTP-RESPONSE L-URI L-BODY.
    CALL "SendJson" USING HTTP-RESPONSE "POST" L-URI L-BODY
    GOBACK.
END PROGRAM PostJson.


IDENTIFICATION DIVISION.
PROGRAM-ID. PutJson.
DATA DIVISION.
LINKAGE SECTION.
COPY "response.cpy".
01 L-URI                        PIC X ANY LENGTH.
01 L-BODY                       PIC X ANY LENGTH.
PROCEDURE DIVISION USING HTTP-RESPONSE L-URI L-BODY.
    CALL "SendJson" USING HTTP-RESPONSE "PUT" L-URI L-BODY
    GOBACK.
END PROGRAM PutJson.


IDENTIFICATION DIVISION.
PROGRAM-ID. PatchJson.
DATA DIVISION.
LINKAGE SECTION.
COPY "response.cpy".
01 L-URI                        PIC X ANY LENGTH.
01 L-BODY                       PIC X ANY LENGTH.
PROCEDURE DIVISION USING HTTP-RESPONSE L-URI L-BODY.
    CALL "SendJson" USING HTTP-RESPONSE "PATCH" L-URI L-BODY
    GOBACK.
END PROGRAM PatchJson.


IDENTIFICATION DIVISION.
PROGRAM-ID. DeleteJson.
DATA DIVISION.
LINKAGE SECTION.
COPY "response.cpy".
01 L-URI                        PIC X ANY LENGTH.
PROCEDURE DIVISION USING HTTP-RESPONSE L-URI.
    CALL "SendJson" USING HTTP-RESPONSE "DELETE" L-URI " "
    GOBACK.
END PROGRAM DeleteJson.


IDENTIFICATION DIVISION.
PROGRAM-ID. WithToken.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "testing.cpy".
LINKAGE SECTION.
01 L-TOKEN                      PIC X ANY LENGTH.
PROCEDURE DIVISION USING L-TOKEN.
    MOVE SPACES TO TS-AUTHORIZATION
    STRING "Bearer " FUNCTION TRIM(L-TOKEN)
        DELIMITED BY SIZE INTO TS-AUTHORIZATION
    END-STRING
    GOBACK.
END PROGRAM WithToken.


IDENTIFICATION DIVISION.
PROGRAM-ID. WithHeader.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "testing.cpy".
01 WS-MESSAGE                   PIC X(300).
LINKAGE SECTION.
01 L-NAME                       PIC X ANY LENGTH.
01 L-VALUE                      PIC X ANY LENGTH.
PROCEDURE DIVISION USING L-NAME L-VALUE.
    EVALUATE FUNCTION LOWER-CASE(L-NAME)
        WHEN "accept"
            MOVE L-VALUE TO TS-ACCEPT
        WHEN "content-type"
            MOVE L-VALUE TO TS-CONTENT-TYPE
        WHEN "authorization"
            MOVE L-VALUE TO TS-AUTHORIZATION
        WHEN "x-requested-with"
            MOVE L-VALUE TO TS-REQUESTED-WITH
        WHEN OTHER
            MOVE SPACES TO WS-MESSAGE
            STRING "WithHeader cannot send [" L-NAME "]."
                DELIMITED BY SIZE INTO WS-MESSAGE
            END-STRING
            CALL "RecordFailure" USING WS-MESSAGE
    END-EVALUATE
    GOBACK.
END PROGRAM WithHeader.


IDENTIFICATION DIVISION.
PROGRAM-ID. SanctumActingAs.
DATA DIVISION.
WORKING-STORAGE SECTION.
01 WS-TOKEN                     PIC X(64).
LINKAGE SECTION.
01 L-ID                         PIC X ANY LENGTH.
PROCEDURE DIVISION USING L-ID.
    *> A real token, not a stand-in: the requests go through the
    *> same guard as a client's would
    CALL "CreateToken" USING L-ID "test" WS-TOKEN
    IF RETURN-CODE NOT = 0
        CALL "RecordFailure" USING
            "SanctumActingAs could not create a token."
        GOBACK
    END-IF
    CALL "WithToken" USING WS-TOKEN
    GOBACK.
END PROGRAM SanctumActingAs.


IDENTIFICATION DIVISION.
PROGRAM-ID. ResponseJson.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "testing.cpy".
LINKAGE SECTION.
COPY "response.cpy".
01 L-VALID                      PIC X.
PROCEDURE DIVISION USING HTTP-RESPONSE L-VALID.
    *> Every JSON assertion starts here: is the body JSON at all?
    MOVE "N" TO L-VALID
    IF RES-BODY-LEN = 0
        CALL "RecordFailure" USING
            "Expected a JSON body, but the response has no body."
        GOBACK
    END-IF
    CALL "JsonValid" USING RES-BODY(1:RES-BODY-LEN)
    IF RETURN-CODE NOT = 0
        CALL "RecordFailure" USING "The response is not valid JSON."
        GOBACK
    END-IF
    MOVE "Y" TO L-VALID
    GOBACK.
END PROGRAM ResponseJson.


IDENTIFICATION DIVISION.
PROGRAM-ID. AssertJsonPath.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "testing.cpy".
01 WS-VALID                     PIC X.
01 WS-ACTUAL                    PIC X(1024).
01 WS-MESSAGE                   PIC X(300).
LINKAGE SECTION.
COPY "response.cpy".
01 L-PATH                       PIC X ANY LENGTH.
01 L-EXPECTED                   PIC X ANY LENGTH.
PROCEDURE DIVISION USING HTTP-RESPONSE L-PATH L-EXPECTED.
    ADD 1 TO TS-ASSERTIONS
    CALL "ResponseJson" USING HTTP-RESPONSE WS-VALID
    IF WS-VALID = "N"
        GOBACK
    END-IF
    CALL "JsonGet" USING RES-BODY(1:RES-BODY-LEN) L-PATH WS-ACTUAL
    IF RETURN-CODE = 1
        MOVE SPACES TO WS-MESSAGE
        STRING "The JSON has no [" L-PATH "]."
            DELIMITED BY SIZE INTO WS-MESSAGE
        END-STRING
        CALL "RecordFailure" USING WS-MESSAGE
        GOBACK
    END-IF
    IF WS-ACTUAL NOT = L-EXPECTED
        MOVE SPACES TO WS-MESSAGE
        STRING "Expected [" L-PATH "] to be [" FUNCTION TRIM(L-EXPECTED)
               "] but it is [" FUNCTION TRIM(WS-ACTUAL) "]."
            DELIMITED BY SIZE INTO WS-MESSAGE
        END-STRING
        CALL "RecordFailure" USING WS-MESSAGE
    END-IF
    GOBACK.
END PROGRAM AssertJsonPath.


IDENTIFICATION DIVISION.
PROGRAM-ID. AssertJsonType.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "testing.cpy".
01 WS-VALID                     PIC X.
01 WS-TYPE                      PIC X(7).
01 WS-MESSAGE                   PIC X(300).
LINKAGE SECTION.
COPY "response.cpy".
01 L-PATH                       PIC X ANY LENGTH.
01 L-EXPECTED                   PIC X ANY LENGTH.
PROCEDURE DIVISION USING HTTP-RESPONSE L-PATH L-EXPECTED.
    ADD 1 TO TS-ASSERTIONS
    CALL "ResponseJson" USING HTTP-RESPONSE WS-VALID
    IF WS-VALID = "N"
        GOBACK
    END-IF
    CALL "JsonType" USING RES-BODY(1:RES-BODY-LEN) L-PATH WS-TYPE
    IF WS-TYPE NOT = L-EXPECTED
        MOVE SPACES TO WS-MESSAGE
        IF WS-TYPE = SPACES
            STRING "The JSON has no [" L-PATH "]."
                DELIMITED BY SIZE INTO WS-MESSAGE
            END-STRING
        ELSE
            STRING "Expected [" L-PATH "] to be of type ["
                   FUNCTION TRIM(L-EXPECTED) "] but it is ["
                   FUNCTION TRIM(WS-TYPE) "]."
                DELIMITED BY SIZE INTO WS-MESSAGE
            END-STRING
        END-IF
        CALL "RecordFailure" USING WS-MESSAGE
    END-IF
    GOBACK.
END PROGRAM AssertJsonType.


IDENTIFICATION DIVISION.
PROGRAM-ID. AssertJsonCount.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "testing.cpy".
01 WS-VALID                     PIC X.
01 WS-COUNT                     PIC 9(9).
01 WS-EXPECTED                  PIC 9(9).
01 WS-COUNT-EDIT                PIC Z(8)9.
01 WS-MESSAGE                   PIC X(300).
LINKAGE SECTION.
COPY "response.cpy".
01 L-COUNT                      PIC X ANY LENGTH.
01 L-PATH                       PIC X ANY LENGTH.
PROCEDURE DIVISION USING HTTP-RESPONSE L-COUNT L-PATH.
    *> CALL "AssertJsonCount" USING HTTP-RESPONSE "3" "data"
    ADD 1 TO TS-ASSERTIONS
    CALL "ResponseJson" USING HTTP-RESPONSE WS-VALID
    IF WS-VALID = "N"
        GOBACK
    END-IF
    CALL "JsonCount" USING RES-BODY(1:RES-BODY-LEN) L-PATH WS-COUNT
    IF RETURN-CODE NOT = 0
        MOVE SPACES TO WS-MESSAGE
        STRING "The JSON has no array or object at [" L-PATH "]."
            DELIMITED BY SIZE INTO WS-MESSAGE
        END-STRING
        CALL "RecordFailure" USING WS-MESSAGE
        GOBACK
    END-IF
    COMPUTE WS-EXPECTED = FUNCTION NUMVAL(L-COUNT)
    IF WS-COUNT NOT = WS-EXPECTED
        MOVE WS-COUNT TO WS-COUNT-EDIT
        MOVE SPACES TO WS-MESSAGE
        STRING "Expected [" L-PATH "] to have " FUNCTION TRIM(L-COUNT)
               " items but it has " FUNCTION TRIM(WS-COUNT-EDIT) "."
            DELIMITED BY SIZE INTO WS-MESSAGE
        END-STRING
        CALL "RecordFailure" USING WS-MESSAGE
    END-IF
    GOBACK.
END PROGRAM AssertJsonCount.


IDENTIFICATION DIVISION.
PROGRAM-ID. AssertJsonMissingPath.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "testing.cpy".
01 WS-VALID                     PIC X.
01 WS-TYPE                      PIC X(7).
01 WS-MESSAGE                   PIC X(300).
LINKAGE SECTION.
COPY "response.cpy".
01 L-PATH                       PIC X ANY LENGTH.
PROCEDURE DIVISION USING HTTP-RESPONSE L-PATH.
    ADD 1 TO TS-ASSERTIONS
    CALL "ResponseJson" USING HTTP-RESPONSE WS-VALID
    IF WS-VALID = "N"
        GOBACK
    END-IF
    CALL "JsonType" USING RES-BODY(1:RES-BODY-LEN) L-PATH WS-TYPE
    IF WS-TYPE NOT = SPACES
        MOVE SPACES TO WS-MESSAGE
        STRING "Expected the JSON not to have [" L-PATH "]."
            DELIMITED BY SIZE INTO WS-MESSAGE
        END-STRING
        CALL "RecordFailure" USING WS-MESSAGE
    END-IF
    GOBACK.
END PROGRAM AssertJsonMissingPath.


IDENTIFICATION DIVISION.
PROGRAM-ID. AssertJsonValidationErrors.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "testing.cpy".
01 WS-VALID                     PIC X.
01 WS-PATH                      PIC X(64).
01 WS-COUNT                     PIC 9(9).
01 WS-MESSAGE                   PIC X(300).
LINKAGE SECTION.
COPY "response.cpy".
01 L-FIELD                      PIC X ANY LENGTH.
PROCEDURE DIVISION USING HTTP-RESPONSE L-FIELD.
    *> {"message": ..., "errors": {"<field>": ["...", ...]}}
    ADD 1 TO TS-ASSERTIONS
    CALL "ResponseJson" USING HTTP-RESPONSE WS-VALID
    IF WS-VALID = "N"
        GOBACK
    END-IF
    MOVE SPACES TO WS-PATH
    STRING "errors." L-FIELD DELIMITED BY SIZE INTO WS-PATH
    END-STRING
    MOVE 0 TO WS-COUNT
    CALL "JsonCount" USING RES-BODY(1:RES-BODY-LEN) WS-PATH WS-COUNT
    IF RETURN-CODE NOT = 0 OR WS-COUNT = 0
        MOVE SPACES TO WS-MESSAGE
        STRING "Expected a JSON validation error for [" L-FIELD "]."
            DELIMITED BY SIZE INTO WS-MESSAGE
        END-STRING
        CALL "RecordFailure" USING WS-MESSAGE
    END-IF
    GOBACK.
END PROGRAM AssertJsonValidationErrors.


IDENTIFICATION DIVISION.
PROGRAM-ID. AssertExactJson.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "testing.cpy".
01 WS-VALID                     PIC X.
01 WS-LEN                       PIC 9(8) COMP.
01 WS-MESSAGE                   PIC X(300).
LINKAGE SECTION.
COPY "response.cpy".
01 L-JSON                       PIC X ANY LENGTH.
PROCEDURE DIVISION USING HTTP-RESPONSE L-JSON.
    ADD 1 TO TS-ASSERTIONS
    CALL "ResponseJson" USING HTTP-RESPONSE WS-VALID
    IF WS-VALID = "N"
        GOBACK
    END-IF
    MOVE FUNCTION LENGTH(L-JSON) TO WS-LEN
    IF RES-BODY-LEN NOT = WS-LEN
        PERFORM MISMATCH
        GOBACK
    END-IF
    IF RES-BODY(1:RES-BODY-LEN) NOT = L-JSON
        PERFORM MISMATCH
    END-IF
    GOBACK.

MISMATCH.
    MOVE SPACES TO WS-MESSAGE
    IF RES-BODY-LEN > 200
        STRING "Expected the JSON " L-JSON " but got "
               RES-BODY(1:200) "..."
            DELIMITED BY SIZE INTO WS-MESSAGE
        END-STRING
    ELSE
        STRING "Expected the JSON " L-JSON " but got "
               RES-BODY(1:RES-BODY-LEN)
            DELIMITED BY SIZE INTO WS-MESSAGE
        END-STRING
    END-IF
    CALL "RecordFailure" USING WS-MESSAGE.
END PROGRAM AssertExactJson.


IDENTIFICATION DIVISION.
PROGRAM-ID. AssertNoContent.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "testing.cpy".
01 WS-STATUS-EDIT               PIC ZZ9.
01 WS-MESSAGE                   PIC X(300).
LINKAGE SECTION.
COPY "response.cpy".
PROCEDURE DIVISION USING HTTP-RESPONSE.
    ADD 1 TO TS-ASSERTIONS
    IF RES-STATUS NOT = 204
        MOVE RES-STATUS TO WS-STATUS-EDIT
        MOVE SPACES TO WS-MESSAGE
        STRING "Expected status 204 but got "
               FUNCTION TRIM(WS-STATUS-EDIT) "."
            DELIMITED BY SIZE INTO WS-MESSAGE
        END-STRING
        CALL "RecordFailure" USING WS-MESSAGE
        GOBACK
    END-IF
    IF RES-BODY-LEN NOT = 0
        CALL "RecordFailure" USING
            "Expected no content, but the response has a body."
    END-IF
    GOBACK.
END PROGRAM AssertNoContent.


IDENTIFICATION DIVISION.
PROGRAM-ID. LogFlush.
DATA DIVISION.
WORKING-STORAGE SECTION.
01 WS-PATH                      PIC X(256).
PROCEDURE DIVISION.
    CALL "Env" USING "LOG_PATH" "storage/logs/laravel.log" WS-PATH
    CALL "CBL_DELETE_FILE" USING WS-PATH
    MOVE 0 TO RETURN-CODE
    GOBACK.
END PROGRAM LogFlush.


*> LogEntries: does the log hold an entry of this level containing
*> the text? An entry starts "[2026-12-03 20:56:48] env.LEVEL: " and
*> runs until the next one, so a message's later lines count too.
*> A blank level matches any entry; a blank text, any of its level.
IDENTIFICATION DIVISION.
PROGRAM-ID. LogEntries.
ENVIRONMENT DIVISION.
INPUT-OUTPUT SECTION.
FILE-CONTROL.
    SELECT OPTIONAL LOG-FILE ASSIGN TO DYNAMIC WS-PATH
        ORGANIZATION LINE SEQUENTIAL
        FILE STATUS WS-FS.
DATA DIVISION.
FILE SECTION.
FD LOG-FILE.
01 LOG-LINE                     PIC X(8192).
WORKING-STORAGE SECTION.
01 WS-FS                        PIC XX.
01 WS-PATH                      PIC X(256).
01 WS-WANTED                    PIC X(16).
01 WS-CURRENT                   PIC X(16).
01 WS-DOT                       PIC 9(4) COMP.
01 WS-COLON                     PIC 9(4) COMP.
01 WS-LEN                       PIC 9(4) COMP.
01 WS-COUNT                     PIC 9(8) COMP.
LINKAGE SECTION.
01 L-LEVEL                      PIC X ANY LENGTH.
01 L-TEXT                       PIC X ANY LENGTH.
01 L-FOUND                      PIC X.
01 L-ANY                        PIC X.
01 L-FIRST                      PIC X ANY LENGTH.
PROCEDURE DIVISION USING L-LEVEL L-TEXT L-FOUND L-ANY L-FIRST.
    *> L-FOUND: a matching entry. L-ANY: the log has any line at
    *> all, the first of which is in L-FIRST.
    MOVE "N" TO L-FOUND L-ANY
    MOVE SPACES TO L-FIRST WS-CURRENT
    MOVE FUNCTION UPPER-CASE(FUNCTION TRIM(L-LEVEL)) TO WS-WANTED
    CALL "Env" USING "LOG_PATH" "storage/logs/laravel.log" WS-PATH
    OPEN INPUT LOG-FILE
    IF WS-FS(1:1) NOT = "0"
        GOBACK
    END-IF
    PERFORM UNTIL EXIT
        READ LOG-FILE
            AT END EXIT PERFORM
        END-READ
        IF L-ANY = "N"
            MOVE "Y" TO L-ANY
            MOVE LOG-LINE TO L-FIRST
        END-IF
        IF LOG-LINE(1:1) = "[" AND LOG-LINE(21:2) = "] "
            *> A new entry: its level is between the first "." and
            *> ": " after the time
            MOVE 0 TO WS-DOT WS-COLON
            INSPECT LOG-LINE(23:) TALLYING WS-DOT
                FOR CHARACTERS BEFORE INITIAL "."
            INSPECT LOG-LINE(23:) TALLYING WS-COLON
                FOR CHARACTERS BEFORE INITIAL ": "
            MOVE SPACES TO WS-CURRENT
            IF WS-COLON > WS-DOT + 1
                MOVE LOG-LINE(23 + WS-DOT + 1:WS-COLON - WS-DOT - 1)
                    TO WS-CURRENT
            END-IF
        END-IF
        IF WS-WANTED = SPACES OR WS-CURRENT = WS-WANTED
            IF L-TEXT = SPACES
                MOVE "Y" TO L-FOUND
                EXIT PERFORM
            END-IF
            MOVE FUNCTION LENGTH(FUNCTION TRIM(L-TEXT TRAILING))
                TO WS-LEN
            MOVE 0 TO WS-COUNT
            INSPECT LOG-LINE TALLYING WS-COUNT
                FOR ALL L-TEXT(1:WS-LEN)
            IF WS-COUNT > 0
                MOVE "Y" TO L-FOUND
                EXIT PERFORM
            END-IF
        END-IF
    END-PERFORM
    CLOSE LOG-FILE
    GOBACK.
END PROGRAM LogEntries.


IDENTIFICATION DIVISION.
PROGRAM-ID. AssertLogged.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "testing.cpy".
01 WS-FOUND                     PIC X.
01 WS-ANY                       PIC X.
01 WS-FIRST                     PIC X(200).
01 WS-MESSAGE                   PIC X(300).
LINKAGE SECTION.
01 L-LEVEL                      PIC X ANY LENGTH.
01 L-TEXT                       PIC X ANY LENGTH.
PROCEDURE DIVISION USING L-LEVEL L-TEXT.
    ADD 1 TO TS-ASSERTIONS
    CALL "LogEntries" USING L-LEVEL L-TEXT WS-FOUND WS-ANY WS-FIRST
    IF WS-FOUND = "N"
        MOVE SPACES TO WS-MESSAGE
        IF WS-ANY = "N"
            STRING "Expected a [" FUNCTION TRIM(L-LEVEL)
                   "] log entry containing [" FUNCTION TRIM(L-TEXT)
                   "], but nothing was logged."
                DELIMITED BY SIZE INTO WS-MESSAGE
            END-STRING
        ELSE
            STRING "Expected a [" FUNCTION TRIM(L-LEVEL)
                   "] log entry containing [" FUNCTION TRIM(L-TEXT)
                   "]. The log starts: " FUNCTION TRIM(WS-FIRST)
                DELIMITED BY SIZE INTO WS-MESSAGE
            END-STRING
        END-IF
        CALL "RecordFailure" USING WS-MESSAGE
    END-IF
    GOBACK.
END PROGRAM AssertLogged.


IDENTIFICATION DIVISION.
PROGRAM-ID. AssertNotLogged.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "testing.cpy".
01 WS-FOUND                     PIC X.
01 WS-ANY                       PIC X.
01 WS-FIRST                     PIC X(200).
01 WS-MESSAGE                   PIC X(300).
LINKAGE SECTION.
01 L-LEVEL                      PIC X ANY LENGTH.
01 L-TEXT                       PIC X ANY LENGTH.
PROCEDURE DIVISION USING L-LEVEL L-TEXT.
    ADD 1 TO TS-ASSERTIONS
    CALL "LogEntries" USING L-LEVEL L-TEXT WS-FOUND WS-ANY WS-FIRST
    IF WS-FOUND = "Y"
        MOVE SPACES TO WS-MESSAGE
        STRING "Expected no [" FUNCTION TRIM(L-LEVEL)
               "] log entry containing [" FUNCTION TRIM(L-TEXT)
               "], but there is one."
            DELIMITED BY SIZE INTO WS-MESSAGE
        END-STRING
        CALL "RecordFailure" USING WS-MESSAGE
    END-IF
    GOBACK.
END PROGRAM AssertNotLogged.


IDENTIFICATION DIVISION.
PROGRAM-ID. AssertNothingLogged.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "testing.cpy".
01 WS-FOUND                     PIC X.
01 WS-ANY                       PIC X.
01 WS-FIRST                     PIC X(200).
01 WS-MESSAGE                   PIC X(300).
PROCEDURE DIVISION.
    ADD 1 TO TS-ASSERTIONS
    CALL "LogEntries" USING " " " " WS-FOUND WS-ANY WS-FIRST
    IF WS-ANY = "Y"
        MOVE SPACES TO WS-MESSAGE
        STRING "Expected nothing logged, but the log starts: "
               FUNCTION TRIM(WS-FIRST)
            DELIMITED BY SIZE INTO WS-MESSAGE
        END-STRING
        CALL "RecordFailure" USING WS-MESSAGE
    END-IF
    GOBACK.
END PROGRAM AssertNothingLogged.


*> ---- Process::fake() assertions -------------------------------------

IDENTIFICATION DIVISION.
PROGRAM-ID. ProcessAssertRan.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "testing.cpy".
COPY "processfake.cpy".
01 WS-MATCH                     PIC X.
01 WS-MESSAGE                   PIC X(300).
01 I                            PIC 9(4) COMP.
LINKAGE SECTION.
01 L-COMMAND                    PIC X ANY LENGTH.
PROCEDURE DIVISION USING L-COMMAND.
    *> Process::assertRan('git rev-parse HEAD'): a process with this
    *> command (* is a wildcard) ran. ProcessAssertRanWithEnv,
    *> ProcessAssertRanInPath and ProcessAssertRanWithInput then look
    *> at the first one that matched.
    ADD 1 TO TS-ASSERTIONS
    MOVE 0 TO PF-ASSERT-AT
    PERFORM VARYING I FROM 1 BY 1 UNTIL I > PF-RAN-COUNT OR I > 32
        CALL "StrIs" USING L-COMMAND PF-RAN-COMMAND(I) WS-MATCH
        IF WS-MATCH = "Y"
            MOVE I TO PF-ASSERT-AT
            EXIT PERFORM
        END-IF
    END-PERFORM
    IF PF-ASSERT-AT = 0
        MOVE SPACES TO WS-MESSAGE
        STRING "An expected process was not invoked: "
               FUNCTION TRIM(L-COMMAND)
            DELIMITED BY SIZE INTO WS-MESSAGE
        END-STRING
        CALL "RecordFailure" USING WS-MESSAGE
    END-IF
    GOBACK.
END PROGRAM ProcessAssertRan.


IDENTIFICATION DIVISION.
PROGRAM-ID. ProcessAssertNotRan.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "testing.cpy".
COPY "processfake.cpy".
01 WS-MATCH                     PIC X.
01 WS-MESSAGE                   PIC X(300).
01 I                            PIC 9(4) COMP.
LINKAGE SECTION.
01 L-COMMAND                    PIC X ANY LENGTH.
PROCEDURE DIVISION USING L-COMMAND.
    *> Process::assertNotRan('rm *')
    ADD 1 TO TS-ASSERTIONS
    PERFORM VARYING I FROM 1 BY 1 UNTIL I > PF-RAN-COUNT OR I > 32
        CALL "StrIs" USING L-COMMAND PF-RAN-COMMAND(I) WS-MATCH
        IF WS-MATCH = "Y"
            MOVE SPACES TO WS-MESSAGE
            STRING "An unexpected process was invoked: "
                   FUNCTION TRIM(PF-RAN-COMMAND(I))
                DELIMITED BY SIZE INTO WS-MESSAGE
            END-STRING
            CALL "RecordFailure" USING WS-MESSAGE
            EXIT PERFORM
        END-IF
    END-PERFORM
    GOBACK.
END PROGRAM ProcessAssertNotRan.


IDENTIFICATION DIVISION.
PROGRAM-ID. ProcessAssertRanTimes.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "testing.cpy".
COPY "processfake.cpy".
01 WS-MATCH                     PIC X.
01 WS-COUNT                     PIC 9(4) COMP.
01 WS-EXPECTED                  PIC Z(3)9.
01 WS-ACTUAL                    PIC Z(3)9.
01 WS-MESSAGE                   PIC X(300).
01 I                            PIC 9(4) COMP.
LINKAGE SECTION.
01 L-COMMAND                    PIC X ANY LENGTH.
01 L-TIMES                      PIC X ANY LENGTH.
PROCEDURE DIVISION USING L-COMMAND L-TIMES.
    *> Process::assertRanTimes('git *', 2). A blank command counts
    *> every process.
    ADD 1 TO TS-ASSERTIONS
    MOVE 0 TO WS-COUNT
    IF L-COMMAND = SPACES
        MOVE PF-RAN-COUNT TO WS-COUNT
    ELSE
        PERFORM VARYING I FROM 1 BY 1 UNTIL I > PF-RAN-COUNT OR I > 32
            CALL "StrIs" USING L-COMMAND PF-RAN-COMMAND(I) WS-MATCH
            IF WS-MATCH = "Y"
                ADD 1 TO WS-COUNT
            END-IF
        END-PERFORM
    END-IF
    MOVE FUNCTION NUMVAL(L-TIMES) TO WS-EXPECTED
    MOVE WS-COUNT TO WS-ACTUAL
    IF WS-EXPECTED NOT = WS-ACTUAL
        MOVE SPACES TO WS-MESSAGE
        IF L-COMMAND = SPACES
            STRING "Expected " FUNCTION TRIM(WS-EXPECTED)
                   " processes to run, but " FUNCTION TRIM(WS-ACTUAL)
                   " did."
                DELIMITED BY SIZE INTO WS-MESSAGE
            END-STRING
        ELSE
            STRING "Expected [" FUNCTION TRIM(L-COMMAND) "] to run "
                   FUNCTION TRIM(WS-EXPECTED) " times, but it ran "
                   FUNCTION TRIM(WS-ACTUAL) " times."
                DELIMITED BY SIZE INTO WS-MESSAGE
            END-STRING
        END-IF
        CALL "RecordFailure" USING WS-MESSAGE
    END-IF
    GOBACK.
END PROGRAM ProcessAssertRanTimes.


IDENTIFICATION DIVISION.
PROGRAM-ID. ProcessAssertNothingRan.
PROCEDURE DIVISION.
    *> Process::assertNothingRan()
    CALL "ProcessAssertRanTimes" USING " " "0"
    GOBACK.
END PROGRAM ProcessAssertNothingRan.


IDENTIFICATION DIVISION.
PROGRAM-ID. ProcessAssertRanWithEnv.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "testing.cpy".
COPY "processfake.cpy".
01 WS-MESSAGE                   PIC X(300).
01 K                            PIC 9(4) COMP.
01 I                            PIC 9(4) COMP.
LINKAGE SECTION.
01 L-NAME                       PIC X ANY LENGTH.
01 L-VALUE                      PIC X ANY LENGTH.
PROCEDURE DIVISION USING L-NAME L-VALUE.
    *> The process ProcessAssertRan found was given this variable,
    *> with this value, by ProcessEnv
    ADD 1 TO TS-ASSERTIONS
    IF PF-ASSERT-AT = 0
        CALL "RecordFailure" USING
            "No process to look at: call ProcessAssertRan first."
        GOBACK
    END-IF
    MOVE PF-ASSERT-AT TO K
    MOVE SPACES TO WS-MESSAGE
    PERFORM VARYING I FROM 1 BY 1 UNTIL I > PF-RAN-ENV-COUNT(K)
        IF PF-RAN-ENV-NAME(K, I) = L-NAME
            EXIT PERFORM
        END-IF
    END-PERFORM
    EVALUATE TRUE
        WHEN I > PF-RAN-ENV-COUNT(K)
            STRING "The process was not given [" FUNCTION TRIM(L-NAME)
                   "]."
                DELIMITED BY SIZE INTO WS-MESSAGE
            END-STRING
        WHEN PF-RAN-ENV-VALUE(K, I) NOT = L-VALUE
            STRING "[" FUNCTION TRIM(L-NAME) "] was ["
                   FUNCTION TRIM(PF-RAN-ENV-VALUE(K, I)) "], not ["
                   FUNCTION TRIM(L-VALUE) "]."
                DELIMITED BY SIZE INTO WS-MESSAGE
            END-STRING
    END-EVALUATE
    IF WS-MESSAGE NOT = SPACES
        CALL "RecordFailure" USING WS-MESSAGE
    END-IF
    GOBACK.
END PROGRAM ProcessAssertRanWithEnv.


IDENTIFICATION DIVISION.
PROGRAM-ID. ProcessAssertRanInPath.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "testing.cpy".
COPY "processfake.cpy".
01 WS-MESSAGE                   PIC X(300).
LINKAGE SECTION.
01 L-PATH                       PIC X ANY LENGTH.
PROCEDURE DIVISION USING L-PATH.
    *> The process ProcessAssertRan found ran in this directory
    *> (ProcessPath; blank for the app's own)
    ADD 1 TO TS-ASSERTIONS
    IF PF-ASSERT-AT = 0
        CALL "RecordFailure" USING
            "No process to look at: call ProcessAssertRan first."
        GOBACK
    END-IF
    IF PF-RAN-PATH(PF-ASSERT-AT) NOT = L-PATH
        MOVE SPACES TO WS-MESSAGE
        STRING "The process ran in [" FUNCTION TRIM(PF-RAN-PATH(PF-ASSERT-AT))
               "], not [" FUNCTION TRIM(L-PATH) "]."
            DELIMITED BY SIZE INTO WS-MESSAGE
        END-STRING
        CALL "RecordFailure" USING WS-MESSAGE
    END-IF
    GOBACK.
END PROGRAM ProcessAssertRanInPath.


IDENTIFICATION DIVISION.
PROGRAM-ID. ProcessAssertRanWithInput.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "testing.cpy".
COPY "processfake.cpy".
01 WS-MESSAGE                   PIC X(300).
LINKAGE SECTION.
01 L-INPUT                      PIC X ANY LENGTH.
PROCEDURE DIVISION USING L-INPUT.
    *> The process ProcessAssertRan found was given this input
    *> (ProcessInput; the first 1,024 characters are kept)
    ADD 1 TO TS-ASSERTIONS
    IF PF-ASSERT-AT = 0
        CALL "RecordFailure" USING
            "No process to look at: call ProcessAssertRan first."
        GOBACK
    END-IF
    IF PF-RAN-INPUT(PF-ASSERT-AT) NOT = L-INPUT
        MOVE SPACES TO WS-MESSAGE
        STRING "The process's input was ["
               FUNCTION TRIM(PF-RAN-INPUT(PF-ASSERT-AT))
               "], not [" FUNCTION TRIM(L-INPUT) "]."
            DELIMITED BY SIZE INTO WS-MESSAGE
        END-STRING
        CALL "RecordFailure" USING WS-MESSAGE
    END-IF
    GOBACK.
END PROGRAM ProcessAssertRanWithInput.


*> ---- Queue::fake() assertions ---------------------------------------

IDENTIFICATION DIVISION.
PROGRAM-ID. QueueAssertPushedTimes.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "testing.cpy".
COPY "queuefake.cpy".
01 WS-COUNT                     PIC 9(4) COMP.
01 WS-EXPECTED                  PIC Z(3)9.
01 WS-ACTUAL                    PIC Z(3)9.
01 WS-MESSAGE                   PIC X(300).
01 I                            PIC 9(4) COMP.
LINKAGE SECTION.
01 L-JOB                        PIC X ANY LENGTH.
01 L-TIMES                      PIC X ANY LENGTH.
PROCEDURE DIVISION USING L-JOB L-TIMES.
    *> Queue::assertPushed(ProcessPodcast::class, 2). A blank job
    *> counts every job: Queue::assertCount(2).
    ADD 1 TO TS-ASSERTIONS
    MOVE 0 TO WS-COUNT
    IF L-JOB = SPACES
        MOVE QF-PUSHED-COUNT TO WS-COUNT
    ELSE
        PERFORM VARYING I FROM 1 BY 1 UNTIL I > QF-PUSHED-COUNT OR I > 32
            IF QF-PUSHED-JOB(I) = L-JOB
                ADD 1 TO WS-COUNT
            END-IF
        END-PERFORM
    END-IF
    MOVE FUNCTION NUMVAL(L-TIMES) TO WS-EXPECTED
    MOVE WS-COUNT TO WS-ACTUAL
    IF WS-EXPECTED NOT = WS-ACTUAL
        MOVE SPACES TO WS-MESSAGE
        IF L-JOB = SPACES
            STRING "Expected " FUNCTION TRIM(WS-EXPECTED)
                   " jobs to be pushed, but found " FUNCTION TRIM(WS-ACTUAL)
                   " instead."
                DELIMITED BY SIZE INTO WS-MESSAGE
            END-STRING
        ELSE
            STRING "The expected [" FUNCTION TRIM(L-JOB)
                   "] job was pushed " FUNCTION TRIM(WS-ACTUAL)
                   " times instead of " FUNCTION TRIM(WS-EXPECTED)
                   " times."
                DELIMITED BY SIZE INTO WS-MESSAGE
            END-STRING
        END-IF
        CALL "RecordFailure" USING WS-MESSAGE
    END-IF
    GOBACK.
END PROGRAM QueueAssertPushedTimes.


IDENTIFICATION DIVISION.
PROGRAM-ID. QueueAssertPushed.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "testing.cpy".
COPY "queuefake.cpy".
01 WS-MESSAGE                   PIC X(300).
01 I                            PIC 9(4) COMP.
LINKAGE SECTION.
01 L-JOB                        PIC X ANY LENGTH.
PROCEDURE DIVISION USING L-JOB.
    *> Queue::assertPushed(ProcessPodcast::class)
    ADD 1 TO TS-ASSERTIONS
    PERFORM VARYING I FROM 1 BY 1 UNTIL I > QF-PUSHED-COUNT OR I > 32
        IF QF-PUSHED-JOB(I) = L-JOB
            GOBACK
        END-IF
    END-PERFORM
    MOVE SPACES TO WS-MESSAGE
    STRING "The expected [" FUNCTION TRIM(L-JOB) "] job was not pushed."
        DELIMITED BY SIZE INTO WS-MESSAGE
    END-STRING
    CALL "RecordFailure" USING WS-MESSAGE
    GOBACK.
END PROGRAM QueueAssertPushed.


IDENTIFICATION DIVISION.
PROGRAM-ID. QueueAssertPushedOn.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "testing.cpy".
COPY "queuefake.cpy".
01 WS-MESSAGE                   PIC X(300).
01 I                            PIC 9(4) COMP.
LINKAGE SECTION.
01 L-QUEUE                      PIC X ANY LENGTH.
01 L-JOB                        PIC X ANY LENGTH.
PROCEDURE DIVISION USING L-QUEUE L-JOB.
    *> Queue::assertPushedOn('podcasts', ProcessPodcast::class)
    ADD 1 TO TS-ASSERTIONS
    PERFORM VARYING I FROM 1 BY 1 UNTIL I > QF-PUSHED-COUNT OR I > 32
        IF QF-PUSHED-JOB(I) = L-JOB AND QF-PUSHED-QUEUE(I) = L-QUEUE
            GOBACK
        END-IF
    END-PERFORM
    MOVE SPACES TO WS-MESSAGE
    STRING "The expected [" FUNCTION TRIM(L-JOB)
           "] job was not pushed to the [" FUNCTION TRIM(L-QUEUE)
           "] queue."
        DELIMITED BY SIZE INTO WS-MESSAGE
    END-STRING
    CALL "RecordFailure" USING WS-MESSAGE
    GOBACK.
END PROGRAM QueueAssertPushedOn.


IDENTIFICATION DIVISION.
PROGRAM-ID. QueueAssertPushedWith.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "testing.cpy".
COPY "queuefake.cpy".
01 WS-DATA                      PIC X(512).
01 WS-MESSAGE                   PIC X(300).
01 I                            PIC 9(4) COMP.
LINKAGE SECTION.
01 L-JOB                        PIC X ANY LENGTH.
01 L-DATA                       PIC X ANY LENGTH.
PROCEDURE DIVISION USING L-JOB L-DATA.
    *> Queue::assertPushed(ProcessPodcast::class, fn ($job) =>
    *> $job->podcast->is($podcast)): one was pushed with this data
    ADD 1 TO TS-ASSERTIONS
    MOVE L-DATA TO WS-DATA
    PERFORM VARYING I FROM 1 BY 1 UNTIL I > QF-PUSHED-COUNT OR I > 32
        IF QF-PUSHED-JOB(I) = L-JOB AND QF-PUSHED-DATA(I) = WS-DATA
            GOBACK
        END-IF
    END-PERFORM
    MOVE SPACES TO WS-MESSAGE
    STRING "The expected [" FUNCTION TRIM(L-JOB)
           "] job was not pushed with [" FUNCTION TRIM(WS-DATA) "]."
        DELIMITED BY SIZE INTO WS-MESSAGE
    END-STRING
    CALL "RecordFailure" USING WS-MESSAGE
    GOBACK.
END PROGRAM QueueAssertPushedWith.


IDENTIFICATION DIVISION.
PROGRAM-ID. QueueAssertNotPushed.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "testing.cpy".
COPY "queuefake.cpy".
01 WS-MESSAGE                   PIC X(300).
01 I                            PIC 9(4) COMP.
LINKAGE SECTION.
01 L-JOB                        PIC X ANY LENGTH.
PROCEDURE DIVISION USING L-JOB.
    *> Queue::assertNotPushed(ProcessPodcast::class)
    ADD 1 TO TS-ASSERTIONS
    PERFORM VARYING I FROM 1 BY 1 UNTIL I > QF-PUSHED-COUNT OR I > 32
        IF QF-PUSHED-JOB(I) = L-JOB
            MOVE SPACES TO WS-MESSAGE
            STRING "The unexpected [" FUNCTION TRIM(L-JOB)
                   "] job was pushed."
                DELIMITED BY SIZE INTO WS-MESSAGE
            END-STRING
            CALL "RecordFailure" USING WS-MESSAGE
            GOBACK
        END-IF
    END-PERFORM
    GOBACK.
END PROGRAM QueueAssertNotPushed.


IDENTIFICATION DIVISION.
PROGRAM-ID. QueueAssertNothingPushed.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "testing.cpy".
COPY "queuefake.cpy".
01 WS-MESSAGE                   PIC X(300).
01 WS-PTR                       PIC 9(4) COMP.
01 I                            PIC 9(4) COMP.
PROCEDURE DIVISION.
    *> Queue::assertNothingPushed()
    ADD 1 TO TS-ASSERTIONS
    IF QF-PUSHED-COUNT = 0
        GOBACK
    END-IF
    MOVE SPACES TO WS-MESSAGE
    MOVE 1 TO WS-PTR
    STRING "The following jobs were pushed unexpectedly:"
        DELIMITED BY SIZE INTO WS-MESSAGE WITH POINTER WS-PTR
    END-STRING
    PERFORM VARYING I FROM 1 BY 1 UNTIL I > QF-PUSHED-COUNT OR I > 32
        STRING " " FUNCTION TRIM(QF-PUSHED-JOB(I))
            DELIMITED BY SIZE INTO WS-MESSAGE WITH POINTER WS-PTR
            ON OVERFLOW EXIT PERFORM
        END-STRING
    END-PERFORM
    CALL "RecordFailure" USING WS-MESSAGE
    GOBACK.
END PROGRAM QueueAssertNothingPushed.


*> ---- jobs, run by hand ----------------------------------------------

IDENTIFICATION DIVISION.
PROGRAM-ID. RunJob.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "queuefake.cpy".
COPY "jobcontext.cpy".
LINKAGE SECTION.
01 L-JOB                        PIC X ANY LENGTH.
01 L-DATA                       PIC X ANY LENGTH.
01 L-ATTEMPTS                   PIC X ANY LENGTH.
PROCEDURE DIVISION USING L-JOB L-DATA L-ATTEMPTS.
    *> $job->withFakeQueueInteractions()->handle(): run the job's
    *> handle as its Nth attempt (blank: the first), with no queue
    *> behind it. JobAssertReleased and the rest then say what it did.
    INITIALIZE JOB-CONTEXT
    MOVE "handle" TO JC-OP
    MOVE L-JOB TO JC-JOB
    MOVE L-DATA TO JC-DATA
    MOVE 1 TO JC-ATTEMPTS
    IF L-ATTEMPTS NOT = SPACES
        MOVE FUNCTION NUMVAL(L-ATTEMPTS) TO JC-ATTEMPTS
    END-IF
    CALL "StrUuid" USING JC-UUID
    MOVE "default" TO JC-QUEUE
    MOVE 1 TO JC-TRIES
    CALL "JobCall" USING JOB-CONTEXT
    MOVE "Y" TO QF-RAN
    MOVE JC-RESULT TO QF-RAN-RESULT
    MOVE JC-RELEASE-DELAY TO QF-RAN-RELEASE-DELAY
    MOVE JC-EXCEPTION TO QF-RAN-EXCEPTION
    GOBACK.
END PROGRAM RunJob.


IDENTIFICATION DIVISION.
PROGRAM-ID. JobAssertResult.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "testing.cpy".
COPY "queuefake.cpy".
01 WS-EXPECTED                  PIC Z(5)9.
01 WS-ACTUAL                    PIC Z(5)9.
01 WS-MESSAGE                   PIC X(400).
LINKAGE SECTION.
01 L-RESULT                     PIC X ANY LENGTH.
01 L-SHOULD                     PIC X.
01 L-DETAIL                     PIC X ANY LENGTH.
PROCEDURE DIVISION USING L-RESULT L-SHOULD L-DETAIL.
    *> What JobAssertReleased and the rest share: did the job RunJob
    *> ran end as L-RESULT ("released", "failed", "thrown"), and with
    *> that delay or message, if one is given?
    ADD 1 TO TS-ASSERTIONS
    MOVE SPACES TO WS-MESSAGE
    EVALUATE TRUE
        WHEN QF-RAN NOT = "Y"
            MOVE "No job has run: call RunJob first." TO WS-MESSAGE
        WHEN L-SHOULD = "N" AND QF-RAN-RESULT = L-RESULT
            STRING "Job was " FUNCTION TRIM(L-RESULT)
                   " unexpectedly." DELIMITED BY SIZE INTO WS-MESSAGE
            END-STRING
        WHEN L-SHOULD = "N"
            CONTINUE
        WHEN QF-RAN-RESULT NOT = L-RESULT
            EVALUATE L-RESULT
                WHEN "thrown"
                    MOVE "Job was expected to throw, but did not."
                        TO WS-MESSAGE
                WHEN "failed"
                    MOVE "Job was expected to be manually failed, but was not failed."
                        TO WS-MESSAGE
                WHEN OTHER
                    MOVE "Job was expected to be released, but was not released."
                        TO WS-MESSAGE
            END-EVALUATE
        WHEN L-DETAIL = SPACES
            CONTINUE
        WHEN L-RESULT = "released"
            MOVE FUNCTION NUMVAL(L-DETAIL) TO WS-EXPECTED
            MOVE QF-RAN-RELEASE-DELAY TO WS-ACTUAL
            IF WS-EXPECTED NOT = WS-ACTUAL
                STRING "Expected job to be released with delay of ["
                       FUNCTION TRIM(WS-EXPECTED) "] seconds, but was "
                       "released with delay of [" FUNCTION TRIM(WS-ACTUAL)
                       "] seconds."
                    DELIMITED BY SIZE INTO WS-MESSAGE
                END-STRING
            END-IF
        WHEN QF-RAN-EXCEPTION NOT = L-DETAIL AND L-RESULT = "failed"
            STRING "Expected job to be manually failed with ["
                   FUNCTION TRIM(L-DETAIL) "] but job failed with ["
                   FUNCTION TRIM(QF-RAN-EXCEPTION) "]."
                DELIMITED BY SIZE INTO WS-MESSAGE
            END-STRING
        WHEN QF-RAN-EXCEPTION NOT = L-DETAIL
            STRING "Expected job to throw ["
                   FUNCTION TRIM(L-DETAIL) "] but it threw ["
                   FUNCTION TRIM(QF-RAN-EXCEPTION) "]."
                DELIMITED BY SIZE INTO WS-MESSAGE
            END-STRING
    END-EVALUATE
    IF WS-MESSAGE NOT = SPACES
        CALL "RecordFailure" USING WS-MESSAGE
    END-IF
    GOBACK.
END PROGRAM JobAssertResult.


IDENTIFICATION DIVISION.
PROGRAM-ID. JobAssertReleased.
DATA DIVISION.
LINKAGE SECTION.
01 L-DELAY                      PIC X ANY LENGTH.
PROCEDURE DIVISION USING L-DELAY.
    *> $job->assertReleased(delay: 30); a blank delay is any delay
    CALL "JobAssertResult" USING "released" "Y" L-DELAY
    GOBACK.
END PROGRAM JobAssertReleased.


IDENTIFICATION DIVISION.
PROGRAM-ID. JobAssertNotReleased.
PROCEDURE DIVISION.
    *> $job->assertNotReleased()
    CALL "JobAssertResult" USING "released" "N" " "
    GOBACK.
END PROGRAM JobAssertNotReleased.


IDENTIFICATION DIVISION.
PROGRAM-ID. JobAssertFailed.
DATA DIVISION.
LINKAGE SECTION.
01 L-MESSAGE                    PIC X ANY LENGTH.
PROCEDURE DIVISION USING L-MESSAGE.
    *> $job->assertFailed(): it called JobFail (with this message,
    *> unless blank)
    CALL "JobAssertResult" USING "failed" "Y" L-MESSAGE
    GOBACK.
END PROGRAM JobAssertFailed.


IDENTIFICATION DIVISION.
PROGRAM-ID. JobAssertNotFailed.
PROCEDURE DIVISION.
    *> $job->assertNotFailed()
    CALL "JobAssertResult" USING "failed" "N" " "
    GOBACK.
END PROGRAM JobAssertNotFailed.


IDENTIFICATION DIVISION.
PROGRAM-ID. JobAssertThrew.
DATA DIVISION.
LINKAGE SECTION.
01 L-MESSAGE                    PIC X ANY LENGTH.
PROCEDURE DIVISION USING L-MESSAGE.
    *> $this->expectExceptionMessage('...'): it called JobThrow (with
    *> this message, unless blank)
    CALL "JobAssertResult" USING "thrown" "Y" L-MESSAGE
    GOBACK.
END PROGRAM JobAssertThrew.


IDENTIFICATION DIVISION.
PROGRAM-ID. QueueWork.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "console.cpy".
01 WS-LINE                      PIC X(512).
LINKAGE SECTION.
01 L-OPTIONS                    PIC X ANY LENGTH.
PROCEDURE DIVISION USING L-OPTIONS.
    *> $this->artisan('queue:work --stop-when-empty'): the real
    *> worker, in this process, without its output. Give it --once or
    *> --stop-when-empty, or it never stops.
    INITIALIZE CONSOLE-INPUT
    MOVE SPACES TO WS-LINE
    STRING "queue:work " L-OPTIONS " --quiet"
        DELIMITED BY SIZE INTO WS-LINE
    END-STRING
    CALL "ConsoleParseLine" USING CONSOLE-INPUT WS-LINE
    CALL "QueueWorker" USING CONSOLE-INPUT
    GOBACK.
END PROGRAM QueueWork.


IDENTIFICATION DIVISION.
PROGRAM-ID. UseConsoleRoutes.
DATA DIVISION.
WORKING-STORAGE SECTION.
01 WS-KIND                      PIC X(16).
01 WS-FIRST                     PIC X(64).
01 WS-SECOND                    PIC X(64).
01 WS-PATH                      PIC X(256).
LINKAGE SECTION.
01 L-PATH                       PIC X ANY LENGTH.
PROCEDURE DIVISION USING L-PATH.
    *> CALL "UseConsoleRoutes" USING "tests/Fixtures/console.txt";
    *> " " goes back to routes/console.txt
    MOVE L-PATH TO WS-PATH
    CALL "ConsoleRoutes" USING "use" WS-KIND WS-FIRST WS-SECOND WS-PATH
    GOBACK.
END PROGRAM UseConsoleRoutes.


IDENTIFICATION DIVISION.
PROGRAM-ID. RunArtisan.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "testing.cpy".
COPY "console.cpy".
01 WS-LINE                      PIC X(512).
01 WS-FOUND                     PIC X.
01 WS-MESSAGE                   PIC X(300).
LINKAGE SECTION.
01 L-LINE                       PIC X ANY LENGTH.
PROCEDURE DIVISION USING L-LINE.
    *> $this->artisan('report:send --dry-run'): the command runs in
    *> this process, and AssertExitCode checks how it ended. A
    *> command that is not defined fails the test, as Laravel's
    *> CommandNotFoundException does.
    INITIALIZE CONSOLE-INPUT
    MOVE L-LINE TO WS-LINE
    CALL "ConsoleParseLine" USING CONSOLE-INPUT WS-LINE
    IF CI-COMMAND = "schedule:run"
        CALL "ScheduleRun" USING "Y"
        MOVE RETURN-CODE TO TS-EXIT-CODE
        GOBACK
    END-IF
    CALL "ConsoleCommandCall" USING CONSOLE-INPUT WS-FOUND
    MOVE RETURN-CODE TO TS-EXIT-CODE
    MOVE SPACES TO WS-MESSAGE
    EVALUATE WS-FOUND
        WHEN "N"
            STRING 'Command "' FUNCTION TRIM(CI-COMMAND)
                   '" is not defined.'
                DELIMITED BY SIZE INTO WS-MESSAGE
            END-STRING
        WHEN "X"
            STRING 'The program of command "' FUNCTION TRIM(CI-COMMAND)
                   '" was not found. Run make if it is new.'
                DELIMITED BY SIZE INTO WS-MESSAGE
            END-STRING
    END-EVALUATE
    IF WS-MESSAGE NOT = SPACES
        ADD 1 TO TS-ASSERTIONS
        CALL "RecordFailure" USING WS-MESSAGE
    END-IF
    GOBACK.
END PROGRAM RunArtisan.


IDENTIFICATION DIVISION.
PROGRAM-ID. AssertExitCode.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "testing.cpy".
01 WS-EXPECTED                  PIC S9(9).
01 WS-EXPECTED-EDIT             PIC -(9)9.
01 WS-ACTUAL-EDIT               PIC -(9)9.
01 WS-MESSAGE                   PIC X(300).
LINKAGE SECTION.
01 L-EXPECTED                   PIC X ANY LENGTH.
PROCEDURE DIVISION USING L-EXPECTED.
    *> ->assertExitCode(0), after RunArtisan
    ADD 1 TO TS-ASSERTIONS
    COMPUTE WS-EXPECTED = FUNCTION NUMVAL(L-EXPECTED)
    IF TS-EXIT-CODE NOT = WS-EXPECTED
        MOVE WS-EXPECTED TO WS-EXPECTED-EDIT
        MOVE TS-EXIT-CODE TO WS-ACTUAL-EDIT
        MOVE SPACES TO WS-MESSAGE
        STRING "Expected status code " FUNCTION TRIM(WS-EXPECTED-EDIT)
               " but received " FUNCTION TRIM(WS-ACTUAL-EDIT) "."
            DELIMITED BY SIZE INTO WS-MESSAGE
        END-STRING
        CALL "RecordFailure" USING WS-MESSAGE
    END-IF
    GOBACK.
END PROGRAM AssertExitCode.
