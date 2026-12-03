*> ===============================================================
*> HttpClientTest: the HTTP client (framework/HttpClient.cbl) with
*> Http::fake(), so nothing leaves the machine. HttpClientCurlTest
*> sends real requests through curl.
*> ===============================================================
IDENTIFICATION DIVISION.
PROGRAM-ID. HttpClientTest.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "testing.cpy".
COPY "httpclient.cpy".
01 WS-VALUE                     PIC X(256).
01 WS-COUNT                     PIC 9(9).
01 WS-RESULT                    PIC X.
01 WS-RC                        PIC -(9)9.
01 WS-STATUS                    PIC 9(3).
01 WS-FLAG                      PIC X.
01 WS-LONG                      PIC X(1100).
01 I                            PIC 9(4) COMP.
01 WS-NUMBER                    PIC 99.
PROCEDURE DIVISION.
    CALL "It" USING "fakes a response by URL pattern"
    CALL "HttpFake" USING "api.example.com/users/*" "200"
        '{"data": {"id": 1, "name": "Ada"}}'
    INITIALIZE PENDING-REQUEST
    CALL "HttpGet" USING PENDING-REQUEST
        "https://api.example.com/users/1" CLIENT-RESPONSE
    MOVE RETURN-CODE TO WS-RC
    CALL "AssertEquals" USING "0" WS-RC
    CALL "AssertEquals" USING "200" CLIENT-STATUS
    PERFORM CHECK-OK
    CALL "HttpJson" USING CLIENT-RESPONSE "data.name" WS-VALUE
    CALL "AssertEquals" USING "Ada" WS-VALUE
    CALL "HttpResponseHeader" USING CLIENT-RESPONSE "content-type" WS-VALUE
    CALL "AssertEquals" USING "application/json" WS-VALUE
    CALL "HttpResponseHeader" USING CLIENT-RESPONSE "X-Missing" WS-VALUE
    MOVE RETURN-CODE TO WS-RC
    CALL "AssertEquals" USING "1" WS-RC
    CALL "HttpAssertSent" USING "GET" "https://api.example.com/users/1"
    CALL "HttpAssertSentCount" USING "1"

    CALL "It" USING "matches patterns the way Str::is does"
    CALL "StrIs" USING "*example.com/*" "https://example.com/a/b" WS-RESULT
    CALL "AssertEquals" USING "Y" WS-RESULT
    CALL "StrIs" USING "*example.com" "https://example.com/" WS-RESULT
    CALL "AssertEquals" USING "N" WS-RESULT
    CALL "StrIs" USING "*/users/*/posts" "https://x.test/users/7/posts"
        WS-RESULT
    CALL "AssertEquals" USING "Y" WS-RESULT
    CALL "StrIs" USING "*" "anything" WS-RESULT
    CALL "AssertEquals" USING "Y" WS-RESULT
    CALL "StrIs" USING "https://a.test/x" "https://a.test/X" WS-RESULT
    CALL "AssertEquals" USING "N" WS-RESULT
    CALL "StrIs" USING "a*b*c" "aXbYbZc" WS-RESULT
    CALL "AssertEquals" USING "Y" WS-RESULT
    CALL "StrIs" USING "a*b*c" "aXbYbZ" WS-RESULT
    CALL "AssertEquals" USING "N" WS-RESULT

    CALL "It" USING "sends data as a JSON body by default"
    CALL "HttpFake" USING "*" "201" " "
    INITIALIZE PENDING-REQUEST
    CALL "HttpData" USING PENDING-REQUEST "name" "Ada Lovelace"
    CALL "HttpData" USING PENDING-REQUEST "email" "ada@example.com"
    CALL "HttpPost" USING PENDING-REQUEST "https://api.example.com/users"
        CLIENT-RESPONSE
    CALL "AssertEquals" USING "201" CLIENT-STATUS
    CALL "HttpAssertSent" USING "POST" "https://api.example.com/users"
    CALL "HttpAssertSentHeader" USING "Content-Type" "application/json"
    CALL "HttpAssertSentBody" USING
        '{"name":"Ada Lovelace","email":"ada@example.com"}'

    CALL "It" USING "escapes JSON strings, and sends JSON values as they are"
    CALL "HttpFake" USING "*" "200" " "
    INITIALIZE PENDING-REQUEST
    CALL "HttpData" USING PENDING-REQUEST "note"
        'say "hi" \ ' & X"0A" & 'bye' & X"01"
    CALL "HttpDataJson" USING PENDING-REQUEST "age" "36"
    CALL "HttpDataJson" USING PENDING-REQUEST "admin" "true"
    CALL "HttpDataJson" USING PENDING-REQUEST "tags" '["math","poetry"]'
    *> The same key again replaces the value, as in a PHP array
    CALL "HttpDataJson" USING PENDING-REQUEST "age" "37"
    CALL "HttpPut" USING PENDING-REQUEST "https://api.example.com/users/1"
        CLIENT-RESPONSE
    CALL "HttpAssertSent" USING "PUT" "https://api.example.com/users/1"
    CALL "HttpAssertSentBody" USING
        '{"note":"say \"hi\" \\ \nbye\u0001","age":37,"admin":true,'
      & '"tags":["math","poetry"]}'

    CALL "It" USING "sends [] for a POST with no data, and nothing for a DELETE"
    CALL "HttpFake" USING "*" "204" " "
    INITIALIZE PENDING-REQUEST
    CALL "HttpPost" USING PENDING-REQUEST "https://api.example.com/ping"
        CLIENT-RESPONSE
    CALL "HttpAssertSent" USING "POST" "https://api.example.com/ping"
    CALL "HttpAssertSentBody" USING "[]"
    CALL "HttpAssertSentHeader" USING "Content-Type" "application/json"
    INITIALIZE PENDING-REQUEST
    CALL "HttpDelete" USING PENDING-REQUEST "https://api.example.com/users/1"
        CLIENT-RESPONSE
    CALL "AssertEquals" USING "204" CLIENT-STATUS
    CALL "HttpAssertSent" USING "DELETE" "https://api.example.com/users/1"
    CALL "HttpAssertSentBody" USING " "

    CALL "It" USING "sends a form after HttpAsForm"
    CALL "HttpFake" USING "*" "200" " "
    INITIALIZE PENDING-REQUEST
    CALL "HttpAsForm" USING PENDING-REQUEST
    CALL "HttpData" USING PENDING-REQUEST "name" "Ada Lovelace"
    CALL "HttpData" USING PENDING-REQUEST "email" "ada@example.com"
    CALL "HttpData" USING PENDING-REQUEST "note" "a&b=c/d~é"
    CALL "HttpPost" USING PENDING-REQUEST "https://api.example.com/form"
        CLIENT-RESPONSE
    CALL "HttpAssertSent" USING "POST" "https://api.example.com/form"
    CALL "HttpAssertSentHeader" USING "Content-Type"
        "application/x-www-form-urlencoded"
    CALL "HttpAssertSentBody" USING
        "name=Ada+Lovelace&email=ada%40example.com&note=a%26b%3Dc%2Fd%7E%C3%A9"

    CALL "It" USING "puts GET data in the query string"
    CALL "HttpFake" USING "*" "200" " "
    INITIALIZE PENDING-REQUEST
    CALL "HttpData" USING PENDING-REQUEST "q" "laravel cobol"
    CALL "HttpData" USING PENDING-REQUEST "page" "2"
    CALL "HttpGet" USING PENDING-REQUEST "https://api.example.com/search"
        CLIENT-RESPONSE
    CALL "HttpAssertSent" USING "GET"
        "https://api.example.com/search?q=laravel+cobol&page=2"
    CALL "HttpAssertSentBody" USING " "
    CALL "HttpGet" USING PENDING-REQUEST
        "https://api.example.com/search?sort=asc" CLIENT-RESPONSE
    CALL "HttpAssertSent" USING "GET"
        "https://api.example.com/search?sort=asc&q=laravel+cobol&page=2"
    *> A blank or a byte past ASCII in the URL is percent-encoded
    INITIALIZE PENDING-REQUEST
    CALL "HttpGet" USING PENDING-REQUEST "https://api.example.com/a b/é"
        CLIENT-RESPONSE
    CALL "HttpAssertSent" USING "GET" "https://api.example.com/a%20b/%C3%A9"

    CALL "It" USING "adds a bearer token, basic auth and other headers"
    CALL "HttpFake" USING "*" "200" " "
    INITIALIZE PENDING-REQUEST
    CALL "HttpWithToken" USING PENDING-REQUEST "abc123"
    CALL "HttpAcceptJson" USING PENDING-REQUEST
    CALL "HttpWithUserAgent" USING PENDING-REQUEST "laravel-cobol/1.0"
    CALL "HttpWithHeader" USING PENDING-REQUEST "X-Request-Id" "one"
    *> The same name in another case replaces it
    CALL "HttpWithHeader" USING PENDING-REQUEST "x-request-id" "two"
    CALL "HttpGet" USING PENDING-REQUEST "https://api.example.com/me"
        CLIENT-RESPONSE
    CALL "HttpAssertSent" USING "GET" "https://api.example.com/me"
    CALL "HttpAssertSentHeader" USING "Authorization" "Bearer abc123"
    CALL "HttpAssertSentHeader" USING "Accept" "application/json"
    CALL "HttpAssertSentHeader" USING "User-Agent" "laravel-cobol/1.0"
    CALL "HttpAssertSentHeader" USING "X-Request-Id" "two"
    MOVE PR-HEADER-COUNT TO WS-COUNT
    CALL "AssertEquals" USING "4" WS-COUNT
    INITIALIZE PENDING-REQUEST
    CALL "HttpWithBasicAuth" USING PENDING-REQUEST "ada" "s3cret:!"
    CALL "HttpGet" USING PENDING-REQUEST "https://api.example.com/basic"
        CLIENT-RESPONSE
    CALL "HttpAssertSent" USING "GET" "https://api.example.com/basic"
    *> base64("ada:s3cret:!")
    CALL "HttpAssertSentHeader" USING "Authorization"
        "Basic YWRhOnMzY3JldDoh"

    CALL "It" USING "joins a base URL and a path"
    CALL "HttpFake" USING "*" "200" " "
    INITIALIZE PENDING-REQUEST
    CALL "HttpBaseUrl" USING PENDING-REQUEST "https://api.example.com/v1/"
    CALL "HttpGet" USING PENDING-REQUEST "/users" CLIENT-RESPONSE
    CALL "HttpAssertSent" USING "GET" "https://api.example.com/v1/users"
    *> A full URL ignores the base
    CALL "HttpGet" USING PENDING-REQUEST "http://other.test/x" CLIENT-RESPONSE
    CALL "HttpAssertSent" USING "GET" "http://other.test/x"
    CALL "HttpAssertSentCount" USING "2"

    CALL "It" USING "sends a raw body with its own content type"
    CALL "HttpFake" USING "*" "200" " "
    INITIALIZE PENDING-REQUEST
    CALL "HttpData" USING PENDING-REQUEST "ignored" "yes"
    CALL "HttpWithBody" USING PENDING-REQUEST "<user>Ada</user>"
        "application/xml"
    CALL "HttpPatch" USING PENDING-REQUEST "https://api.example.com/users/1"
        CLIENT-RESPONSE
    CALL "HttpAssertSent" USING "PATCH" "https://api.example.com/users/1"
    CALL "HttpAssertSentHeader" USING "Content-Type" "application/xml"
    CALL "HttpAssertSentBody" USING "<user>Ada</user>"

    CALL "It" USING "tells responses apart by status, as Laravel does"
    CALL "HttpFake" USING "*/created" "201" " "
    CALL "HttpFake" USING "*/moved" "301" " "
    CALL "HttpFake" USING "*/missing" "404" '{"message": "Not Found"}'
    CALL "HttpFake" USING "*/broken" "503" " "
    INITIALIZE PENDING-REQUEST
    CALL "HttpGet" USING PENDING-REQUEST "https://api.example.com/created"
        CLIENT-RESPONSE
    PERFORM CHECK-SUCCESSFUL
    CALL "AssertEquals" USING "Y" WS-FLAG
    PERFORM CHECK-OK
    CALL "AssertEquals" USING "N" WS-FLAG
    CALL "HttpGet" USING PENDING-REQUEST "https://api.example.com/moved"
        CLIENT-RESPONSE
    PERFORM CHECK-REDIRECT
    CALL "AssertEquals" USING "Y" WS-FLAG
    PERFORM CHECK-FAILED
    CALL "AssertEquals" USING "N" WS-FLAG
    CALL "HttpGet" USING PENDING-REQUEST "https://api.example.com/missing"
        CLIENT-RESPONSE
    *> A 404 is a response: RETURN-CODE 0, as Laravel doesn't throw
    MOVE RETURN-CODE TO WS-RC
    CALL "AssertEquals" USING "0" WS-RC
    PERFORM CHECK-CLIENT-ERROR
    CALL "AssertEquals" USING "Y" WS-FLAG
    PERFORM CHECK-FAILED
    CALL "AssertEquals" USING "Y" WS-FLAG
    CALL "HttpJson" USING CLIENT-RESPONSE "message" WS-VALUE
    CALL "AssertEquals" USING "Not Found" WS-VALUE
    CALL "HttpGet" USING PENDING-REQUEST "https://api.example.com/broken"
        CLIENT-RESPONSE
    PERFORM CHECK-SERVER-ERROR
    CALL "AssertEquals" USING "Y" WS-FLAG
    PERFORM CHECK-CLIENT-ERROR
    CALL "AssertEquals" USING "N" WS-FLAG

    CALL "It" USING "reports a failed response as an error after HttpThrow"
    CALL "HttpFake" USING "*" "422" '{"errors": {}}'
    INITIALIZE PENDING-REQUEST
    CALL "HttpThrow" USING PENDING-REQUEST
    CALL "HttpPost" USING PENDING-REQUEST "https://api.example.com/users"
        CLIENT-RESPONSE
    MOVE RETURN-CODE TO WS-RC
    CALL "AssertEquals" USING "1" WS-RC
    CALL "AssertEquals" USING "HTTP request returned status code 422"
        CLIENT-EXCEPTION
    *> ...and the response is still there to read
    CALL "AssertEquals" USING "422" CLIENT-STATUS
    CALL "HttpJson" USING CLIENT-RESPONSE "errors" WS-VALUE
    CALL "AssertEquals" USING "{}" WS-VALUE

    CALL "It" USING "plays a sequence in order, then refuses"
    CALL "HttpFakeSequence" USING "api.example.com/*" "200" '{"n": 1}'
    CALL "HttpFakeSequence" USING "api.example.com/*" "200" '{"n": 2}'
    CALL "HttpFakeHeader" USING "X-Second" "yes"
    INITIALIZE PENDING-REQUEST
    CALL "HttpGet" USING PENDING-REQUEST "https://api.example.com/n"
        CLIENT-RESPONSE
    CALL "HttpJson" USING CLIENT-RESPONSE "n" WS-VALUE
    CALL "AssertEquals" USING "1" WS-VALUE
    CALL "HttpGet" USING PENDING-REQUEST "https://api.example.com/n"
        CLIENT-RESPONSE
    CALL "HttpJson" USING CLIENT-RESPONSE "n" WS-VALUE
    CALL "AssertEquals" USING "2" WS-VALUE
    CALL "HttpResponseHeader" USING CLIENT-RESPONSE "X-Second" WS-VALUE
    CALL "AssertEquals" USING "yes" WS-VALUE
    CALL "HttpGet" USING PENDING-REQUEST "https://api.example.com/n"
        CLIENT-RESPONSE
    MOVE RETURN-CODE TO WS-RC
    CALL "AssertEquals" USING "1" WS-RC
    CALL "AssertEquals" USING "0" CLIENT-STATUS
    CALL "AssertEquals" USING
        "A request was made, but the response sequence is empty."
        CLIENT-EXCEPTION

    CALL "It" USING "retries until a response is successful"
    CALL "HttpFakeSequence" USING "*" "503" " "
    CALL "HttpFakeSequence" USING "*" "500" " "
    CALL "HttpFakeSequence" USING "*" "200" '{"ok": true}'
    INITIALIZE PENDING-REQUEST
    CALL "HttpRetry" USING PENDING-REQUEST "3" "1"
    CALL "HttpGet" USING PENDING-REQUEST "https://api.example.com/flaky"
        CLIENT-RESPONSE
    MOVE RETURN-CODE TO WS-RC
    CALL "AssertEquals" USING "0" WS-RC
    CALL "AssertEquals" USING "200" CLIENT-STATUS
    CALL "HttpAssertSentCount" USING "3"

    CALL "It" USING "reports the last failure once the retries run out"
    CALL "HttpFakeSequence" USING "*" "503" " "
    CALL "HttpFakeSequence" USING "*" "503" '{"try": 2}'
    CALL "HttpFakeSequence" USING "*" "200" " "
    INITIALIZE PENDING-REQUEST
    CALL "HttpRetry" USING PENDING-REQUEST "2" "0"
    CALL "HttpGet" USING PENDING-REQUEST "https://api.example.com/flaky"
        CLIENT-RESPONSE
    MOVE RETURN-CODE TO WS-RC
    CALL "AssertEquals" USING "1" WS-RC
    CALL "AssertEquals" USING "503" CLIENT-STATUS
    CALL "AssertEquals" USING "HTTP request returned status code 503"
        CLIENT-EXCEPTION
    CALL "HttpJson" USING CLIENT-RESPONSE "try" WS-VALUE
    CALL "AssertEquals" USING "2" WS-VALUE
    CALL "HttpAssertSentCount" USING "2"

    CALL "It" USING "refuses stray requests after HttpPreventStrayRequests"
    CALL "HttpPreventStrayRequests"
    CALL "HttpFake" USING "api.example.com/*" "200" " "
    INITIALIZE PENDING-REQUEST
    CALL "HttpGet" USING PENDING-REQUEST "https://api.example.com/ok"
        CLIENT-RESPONSE
    CALL "AssertEquals" USING "200" CLIENT-STATUS
    CALL "HttpGet" USING PENDING-REQUEST "https://elsewhere.test/x?a=1"
        CLIENT-RESPONSE
    MOVE RETURN-CODE TO WS-RC
    CALL "AssertEquals" USING "1" WS-RC
    CALL "AssertEquals" USING "0" CLIENT-STATUS
    CALL "AssertEquals" USING
        "Attempted request to [https://elsewhere.test/x?a=1] without a matching fake."
        CLIENT-EXCEPTION
    CALL "HttpAssertSent" USING "GET" "https://elsewhere.test/*"
    CALL "HttpAssertNotSent" USING "POST" "*"

    CALL "It" USING "only speaks http and https"
    CALL "HttpPreventStrayRequests"
    INITIALIZE PENDING-REQUEST
    CALL "HttpGet" USING PENDING-REQUEST "file:///etc/passwd" CLIENT-RESPONSE
    MOVE RETURN-CODE TO WS-RC
    CALL "AssertEquals" USING "1" WS-RC
    CALL "AssertEquals" USING
        "The URL [file:///etc/passwd] does not start with http:// or https://."
        CLIENT-EXCEPTION
    CALL "HttpGet" USING PENDING-REQUEST "api.example.com/users"
        CLIENT-RESPONSE
    MOVE RETURN-CODE TO WS-RC
    CALL "AssertEquals" USING "1" WS-RC
    CALL "HttpGet" USING PENDING-REQUEST "HTTPS://API.EXAMPLE.COM/"
        CLIENT-RESPONSE
    CALL "AssertStringContains" USING "without a matching fake"
        CLIENT-EXCEPTION
    CALL "HttpGet" USING PENDING-REQUEST
        "https://api.example.com/" & X"0D0A" & "Host: evil.test" CLIENT-RESPONSE
    CALL "AssertEquals" USING "The URL contains a control character."
        CLIENT-EXCEPTION
    CALL "HttpAssertSentCount" USING "1"

    CALL "It" USING "refuses a header that would smuggle in another"
    CALL "HttpFake" USING "*" "200" " "
    INITIALIZE PENDING-REQUEST
    CALL "HttpWithHeader" USING PENDING-REQUEST "X-Test"
        "a" & X"0D0A" & "X-Injected: yes"
    CALL "HttpGet" USING PENDING-REQUEST "https://api.example.com/"
        CLIENT-RESPONSE
    MOVE RETURN-CODE TO WS-RC
    CALL "AssertEquals" USING "1" WS-RC
    CALL "AssertEquals" USING
        "The value of header [X-Test] contains a line break or control character."
        CLIENT-EXCEPTION
    INITIALIZE PENDING-REQUEST
    CALL "HttpWithHeader" USING PENDING-REQUEST "Bad Name:" "x"
    CALL "HttpGet" USING PENDING-REQUEST "https://api.example.com/"
        CLIENT-RESPONSE
    CALL "AssertEquals" USING "Header name [Bad Name:] is not valid."
        CLIENT-EXCEPTION
    CALL "HttpAssertNothingSent"

    CALL "It" USING "refuses more than it can hold, instead of cutting it"
    CALL "HttpFake" USING "*" "200" " "
    INITIALIZE PENDING-REQUEST
    PERFORM VARYING I FROM 1 BY 1 UNTIL I > 17
        MOVE SPACES TO WS-VALUE
        MOVE I TO WS-NUMBER
        STRING "X-Header-" WS-NUMBER DELIMITED BY SIZE INTO WS-VALUE
        END-STRING
        CALL "HttpWithHeader" USING PENDING-REQUEST WS-VALUE "v"
    END-PERFORM
    CALL "HttpGet" USING PENDING-REQUEST "https://api.example.com/"
        CLIENT-RESPONSE
    CALL "AssertEquals" USING "A request can have at most 16 headers."
        CLIENT-EXCEPTION
    INITIALIZE PENDING-REQUEST
    MOVE ALL "x" TO WS-LONG
    CALL "HttpData" USING PENDING-REQUEST "bio" WS-LONG
    CALL "HttpPost" USING PENDING-REQUEST "https://api.example.com/"
        CLIENT-RESPONSE
    CALL "AssertEquals" USING
        "The value of [bio] is longer than 1024 characters." CLIENT-EXCEPTION
    INITIALIZE PENDING-REQUEST
    CALL "HttpTimeout" USING PENDING-REQUEST "soon"
    CALL "HttpGet" USING PENDING-REQUEST "https://api.example.com/"
        CLIENT-RESPONSE
    CALL "AssertEquals" USING
        "Timeout [soon] is not a number of seconds from 1 to 9999."
        CLIENT-EXCEPTION
    CALL "HttpAssertNothingSent"

    CALL "It" USING "records requests only while faking"
    CALL "HttpAssertNothingSent"
    CALL "HttpAssertNotSent" USING "GET" "*"
    GOBACK.

CHECK-OK.
    MOVE "N" TO WS-FLAG
    IF CLIENT-OK
        MOVE "Y" TO WS-FLAG
    END-IF.

CHECK-SUCCESSFUL.
    MOVE "N" TO WS-FLAG
    IF CLIENT-SUCCESSFUL
        MOVE "Y" TO WS-FLAG
    END-IF.

CHECK-REDIRECT.
    MOVE "N" TO WS-FLAG
    IF CLIENT-REDIRECT
        MOVE "Y" TO WS-FLAG
    END-IF.

CHECK-FAILED.
    MOVE "N" TO WS-FLAG
    IF CLIENT-FAILED
        MOVE "Y" TO WS-FLAG
    END-IF.

CHECK-CLIENT-ERROR.
    MOVE "N" TO WS-FLAG
    IF CLIENT-CLIENT-ERROR
        MOVE "Y" TO WS-FLAG
    END-IF.

CHECK-SERVER-ERROR.
    MOVE "N" TO WS-FLAG
    IF CLIENT-SERVER-ERROR
        MOVE "Y" TO WS-FLAG
    END-IF.
END PROGRAM HttpClientTest.
