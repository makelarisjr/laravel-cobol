*> ===============================================================
*> HttpClientCurlTest: the HTTP client sending real requests
*> through curl, to tests/http-echo-server.py. It needs that server:
*> sh tests/http.sh starts it and sets HTTP_ECHO_URL. Without it,
*> the suite is skipped.
*> ===============================================================
IDENTIFICATION DIVISION.
PROGRAM-ID. HttpClientCurlTest.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "testing.cpy".
COPY "httpclient.cpy".
01 WS-ECHO                      PIC X(256).
01 WS-URL                       PIC X(512).
01 WS-VALUE                     PIC X(1024).
01 WS-RC                        PIC -(9)9.
01 WS-FLAG                      PIC X.
01 WS-LEN                       PIC 9(8).
PROCEDURE DIVISION.
    CALL "Env" USING "HTTP_ECHO_URL" " " WS-ECHO
    IF WS-ECHO = SPACES
        CALL "It" USING "sends real requests through curl"
        CALL "Skip" USING "needs the echo server: sh tests/http.sh"
        GOBACK
    END-IF

    CALL "It" USING "sends a GET with a query, and reads the JSON back"
    INITIALIZE PENDING-REQUEST
    CALL "HttpData" USING PENDING-REQUEST "q" "a b&c"
    MOVE "/echo" TO WS-URL
    PERFORM ECHO-URL
    CALL "HttpGet" USING PENDING-REQUEST WS-URL CLIENT-RESPONSE
    MOVE RETURN-CODE TO WS-RC
    CALL "AssertEquals" USING "0" WS-RC
    CALL "AssertEquals" USING " " CLIENT-EXCEPTION
    CALL "AssertEquals" USING "200" CLIENT-STATUS
    CALL "HttpJson" USING CLIENT-RESPONSE "method" WS-VALUE
    CALL "AssertEquals" USING "GET" WS-VALUE
    CALL "HttpJson" USING CLIENT-RESPONSE "path" WS-VALUE
    CALL "AssertEquals" USING "/echo" WS-VALUE
    CALL "HttpJson" USING CLIENT-RESPONSE "query" WS-VALUE
    CALL "AssertEquals" USING "q=a+b%26c" WS-VALUE
    CALL "HttpResponseHeader" USING CLIENT-RESPONSE "x-echo" WS-VALUE
    CALL "AssertEquals" USING "yes" WS-VALUE
    CALL "HttpResponseHeader" USING CLIENT-RESPONSE "Content-Type" WS-VALUE
    CALL "AssertEquals" USING "application/json" WS-VALUE
    CALL "HttpJson" USING CLIENT-RESPONSE "headers.User-Agent" WS-VALUE
    CALL "AssertStringContains" USING "curl/" WS-VALUE

    CALL "It" USING "posts JSON, and a form"
    INITIALIZE PENDING-REQUEST
    CALL "HttpData" USING PENDING-REQUEST "name" 'Ada "the" Countess'
    CALL "HttpDataJson" USING PENDING-REQUEST "age" "36"
    MOVE "/users" TO WS-URL
    PERFORM ECHO-URL
    CALL "HttpPost" USING PENDING-REQUEST WS-URL CLIENT-RESPONSE
    CALL "HttpJson" USING CLIENT-RESPONSE "method" WS-VALUE
    CALL "AssertEquals" USING "POST" WS-VALUE
    CALL "HttpJson" USING CLIENT-RESPONSE "body" WS-VALUE
    CALL "AssertEquals" USING '{"name":"Ada \"the\" Countess","age":36}'
        WS-VALUE
    CALL "HttpJson" USING CLIENT-RESPONSE "headers.Content-Type" WS-VALUE
    CALL "AssertEquals" USING "application/json" WS-VALUE
    INITIALIZE PENDING-REQUEST
    CALL "HttpAsForm" USING PENDING-REQUEST
    CALL "HttpData" USING PENDING-REQUEST "name" "Ada Lovelace"
    CALL "HttpPost" USING PENDING-REQUEST WS-URL CLIENT-RESPONSE
    CALL "HttpJson" USING CLIENT-RESPONSE "body" WS-VALUE
    CALL "AssertEquals" USING "name=Ada+Lovelace" WS-VALUE
    CALL "HttpJson" USING CLIENT-RESPONSE "headers.Content-Type" WS-VALUE
    CALL "AssertEquals" USING "application/x-www-form-urlencoded" WS-VALUE

    CALL "It" USING "sends PUT, PATCH, DELETE and HEAD"
    INITIALIZE PENDING-REQUEST
    CALL "HttpData" USING PENDING-REQUEST "name" "Grace"
    MOVE "/users/1" TO WS-URL
    PERFORM ECHO-URL
    CALL "HttpPut" USING PENDING-REQUEST WS-URL CLIENT-RESPONSE
    CALL "HttpJson" USING CLIENT-RESPONSE "method" WS-VALUE
    CALL "AssertEquals" USING "PUT" WS-VALUE
    CALL "HttpJson" USING CLIENT-RESPONSE "body" WS-VALUE
    CALL "AssertEquals" USING '{"name":"Grace"}' WS-VALUE
    CALL "HttpPatch" USING PENDING-REQUEST WS-URL CLIENT-RESPONSE
    CALL "HttpJson" USING CLIENT-RESPONSE "method" WS-VALUE
    CALL "AssertEquals" USING "PATCH" WS-VALUE
    INITIALIZE PENDING-REQUEST
    CALL "HttpDelete" USING PENDING-REQUEST WS-URL CLIENT-RESPONSE
    CALL "HttpJson" USING CLIENT-RESPONSE "method" WS-VALUE
    CALL "AssertEquals" USING "DELETE" WS-VALUE
    CALL "HttpJson" USING CLIENT-RESPONSE "body" WS-VALUE
    CALL "AssertEquals" USING " " WS-VALUE
    CALL "HttpHead" USING PENDING-REQUEST WS-URL CLIENT-RESPONSE
    MOVE RETURN-CODE TO WS-RC
    CALL "AssertEquals" USING "0" WS-RC
    CALL "AssertEquals" USING "200" CLIENT-STATUS
    MOVE CLIENT-BODY-LEN TO WS-LEN
    CALL "AssertEquals" USING "0" WS-LEN
    CALL "HttpResponseHeader" USING CLIENT-RESPONSE "X-Echo" WS-VALUE
    CALL "AssertEquals" USING "yes" WS-VALUE

    CALL "It" USING "sends headers as given, quotes and backslashes too"
    INITIALIZE PENDING-REQUEST
    CALL "HttpWithHeader" USING PENDING-REQUEST "X-Quote"
        'a "quoted" \ value; x=1'
    CALL "HttpWithHeader" USING PENDING-REQUEST "X-Empty" " "
    CALL "HttpWithToken" USING PENDING-REQUEST "t0k3n"
    CALL "HttpAcceptJson" USING PENDING-REQUEST
    MOVE "/echo" TO WS-URL
    PERFORM ECHO-URL
    CALL "HttpGet" USING PENDING-REQUEST WS-URL CLIENT-RESPONSE
    CALL "HttpJson" USING CLIENT-RESPONSE "headers.X-Quote" WS-VALUE
    CALL "AssertEquals" USING 'a "quoted" \ value; x=1' WS-VALUE
    CALL "HttpJson" USING CLIENT-RESPONSE "headers.X-Empty" WS-VALUE
    MOVE RETURN-CODE TO WS-RC
    CALL "AssertEquals" USING "0" WS-RC
    CALL "HttpJson" USING CLIENT-RESPONSE "headers.Authorization" WS-VALUE
    CALL "AssertEquals" USING "Bearer t0k3n" WS-VALUE
    CALL "HttpJson" USING CLIENT-RESPONSE "headers.Accept" WS-VALUE
    CALL "AssertEquals" USING "application/json" WS-VALUE

    CALL "It" USING "follows redirects, unless told not to"
    INITIALIZE PENDING-REQUEST
    MOVE "/redirect" TO WS-URL
    PERFORM ECHO-URL
    CALL "HttpGet" USING PENDING-REQUEST WS-URL CLIENT-RESPONSE
    CALL "AssertEquals" USING "200" CLIENT-STATUS
    CALL "HttpJson" USING CLIENT-RESPONSE "query" WS-VALUE
    CALL "AssertEquals" USING "redirected=1" WS-VALUE
    *> The headers are the last response's, not the 302's too
    CALL "HttpResponseHeader" USING CLIENT-RESPONSE "Location" WS-VALUE
    MOVE RETURN-CODE TO WS-RC
    CALL "AssertEquals" USING "1" WS-RC
    CALL "HttpResponseHeader" USING CLIENT-RESPONSE "Content-Length" WS-VALUE
    MOVE CLIENT-BODY-LEN TO WS-LEN
    CALL "AssertEquals" USING WS-LEN WS-VALUE
    *> A POST answered with a 302 comes back as a GET, as with Guzzle
    CALL "HttpPost" USING PENDING-REQUEST WS-URL CLIENT-RESPONSE
    CALL "HttpJson" USING CLIENT-RESPONSE "method" WS-VALUE
    CALL "AssertEquals" USING "GET" WS-VALUE
    CALL "HttpWithoutRedirecting" USING PENDING-REQUEST
    CALL "HttpGet" USING PENDING-REQUEST WS-URL CLIENT-RESPONSE
    CALL "AssertEquals" USING "302" CLIENT-STATUS
    PERFORM CHECK-REDIRECT
    CALL "AssertEquals" USING "Y" WS-FLAG
    CALL "HttpResponseHeader" USING CLIENT-RESPONSE "Location" WS-VALUE
    CALL "AssertEquals" USING "/echo?redirected=1" WS-VALUE

    CALL "It" USING "never follows a redirect to anything but http or https"
    INITIALIZE PENDING-REQUEST
    MOVE "/redirect?to=file:///etc/passwd" TO WS-URL
    PERFORM ECHO-URL
    CALL "HttpGet" USING PENDING-REQUEST WS-URL CLIENT-RESPONSE
    MOVE RETURN-CODE TO WS-RC
    CALL "AssertEquals" USING "1" WS-RC
    CALL "AssertEquals" USING "0" CLIENT-STATUS
    CALL "AssertStringContains" USING "cURL error 1: " CLIENT-EXCEPTION
    MOVE CLIENT-BODY-LEN TO WS-LEN
    CALL "AssertEquals" USING "0" WS-LEN

    CALL "It" USING "reads 4xx and 5xx responses without an error"
    INITIALIZE PENDING-REQUEST
    MOVE "/status/404" TO WS-URL
    PERFORM ECHO-URL
    CALL "HttpGet" USING PENDING-REQUEST WS-URL CLIENT-RESPONSE
    MOVE RETURN-CODE TO WS-RC
    CALL "AssertEquals" USING "0" WS-RC
    CALL "AssertEquals" USING "404" CLIENT-STATUS
    CALL "HttpJson" USING CLIENT-RESPONSE "status" WS-VALUE
    CALL "AssertEquals" USING "404" WS-VALUE
    MOVE "/status/503" TO WS-URL
    PERFORM ECHO-URL
    CALL "HttpGet" USING PENDING-REQUEST WS-URL CLIENT-RESPONSE
    CALL "AssertEquals" USING "503" CLIENT-STATUS

    CALL "It" USING "retries until the server recovers"
    INITIALIZE PENDING-REQUEST
    CALL "HttpRetry" USING PENDING-REQUEST "3" "10"
    MOVE "/flaky" TO WS-URL
    PERFORM ECHO-URL
    CALL "HttpGet" USING PENDING-REQUEST WS-URL CLIENT-RESPONSE
    MOVE RETURN-CODE TO WS-RC
    CALL "AssertEquals" USING "0" WS-RC
    CALL "AssertEquals" USING "200" CLIENT-STATUS

    CALL "It" USING "gives up when the timeout runs out"
    INITIALIZE PENDING-REQUEST
    CALL "HttpTimeout" USING PENDING-REQUEST "1"
    MOVE "/slow" TO WS-URL
    PERFORM ECHO-URL
    CALL "HttpGet" USING PENDING-REQUEST WS-URL CLIENT-RESPONSE
    MOVE RETURN-CODE TO WS-RC
    CALL "AssertEquals" USING "1" WS-RC
    CALL "AssertEquals" USING "0" CLIENT-STATUS
    CALL "AssertStringContains" USING "cURL error 28: " CLIENT-EXCEPTION

    CALL "It" USING "reports a refused connection as Laravel does"
    INITIALIZE PENDING-REQUEST
    CALL "HttpGet" USING PENDING-REQUEST "http://127.0.0.1:1/"
        CLIENT-RESPONSE
    MOVE RETURN-CODE TO WS-RC
    CALL "AssertEquals" USING "1" WS-RC
    CALL "AssertEquals" USING "0" CLIENT-STATUS
    CALL "AssertStringContains" USING "cURL error 7: " CLIENT-EXCEPTION
    CALL "AssertStringContains" USING "127.0.0.1" CLIENT-EXCEPTION

    CALL "It" USING "refuses a response larger than 64 KB rather than cut it"
    INITIALIZE PENDING-REQUEST
    MOVE "/large" TO WS-URL
    PERFORM ECHO-URL
    CALL "HttpGet" USING PENDING-REQUEST WS-URL CLIENT-RESPONSE
    MOVE RETURN-CODE TO WS-RC
    CALL "AssertEquals" USING "1" WS-RC
    CALL "AssertEquals" USING "0" CLIENT-STATUS
    MOVE CLIENT-BODY-LEN TO WS-LEN
    CALL "AssertEquals" USING "0" WS-LEN
    CALL "AssertStringContains" USING "cURL error 63: " CLIENT-EXCEPTION
    GOBACK.

ECHO-URL.
    *> WS-URL, a path, after the echo server's address
    MOVE FUNCTION CONCATENATE(FUNCTION TRIM(WS-ECHO) FUNCTION TRIM(WS-URL))
        TO WS-URL.

CHECK-REDIRECT.
    MOVE "N" TO WS-FLAG
    IF CLIENT-REDIRECT
        MOVE "Y" TO WS-FLAG
    END-IF.
END PROGRAM HttpClientCurlTest.
