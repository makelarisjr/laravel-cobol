*> ===============================================================
*> HttpClient.cbl: Laravel's HTTP client (the Http facade), for
*> calling other services' APIs over http and https.
*>
*>     COPY "httpclient.cpy".
*>     INITIALIZE PENDING-REQUEST
*>     CALL "HttpWithToken" USING PENDING-REQUEST WS-TOKEN
*>     CALL "HttpData" USING PENDING-REQUEST "name" "Ada"
*>     CALL "HttpPost" USING PENDING-REQUEST
*>         "https://api.example.com/users" CLIENT-RESPONSE
*>     IF RETURN-CODE NOT = 0     no response: see CLIENT-EXCEPTION
*>     IF CLIENT-SUCCESSFUL       2xx
*>
*> Building the request, as Http::withToken(...)->asForm()->...:
*>   HttpBaseUrl HttpWithHeader HttpWithToken HttpWithBasicAuth
*>   HttpAccept HttpAcceptJson HttpWithUserAgent HttpAsJson HttpAsForm
*>   HttpWithBody HttpData HttpDataJson HttpTimeout HttpConnectTimeout
*>   HttpRetry HttpWithoutRedirecting HttpWithoutVerifying HttpThrow
*> Sending it: HttpGet HttpHead HttpPost HttpPut HttpPatch HttpDelete,
*>   or HttpSend with any method
*> Reading the response: HttpResponseHeader HttpJson HttpJsonCount
*> Faking it in tests: HttpFake HttpFakeHeader HttpFakeSequence
*>   HttpPreventStrayRequests (assertions: tests/TestCase.cbl)
*>
*> Requests go out through the curl command, not libcurl. libcurl
*> takes every option through curl_easy_setopt(), a C variadic
*> function, and COBOL can't pass variadic arguments on every
*> platform (Apple's arm64 puts them on the stack). Every option,
*> the URL and the headers included, goes in a config file that
*> curl reads with --config, so nothing from a request ever passes
*> through the shell.
*> ===============================================================

IDENTIFICATION DIVISION.
PROGRAM-ID. HttpWithHeader.
DATA DIVISION.
WORKING-STORAGE SECTION.
01 WS-NAME-LEN                  PIC 9(8) COMP.
01 WS-VALUE-LEN                 PIC 9(8) COMP.
01 WS-NAME                      PIC X(64).
01 WS-LOWER                     PIC X(64).
01 WS-VALID                     PIC X.
01 WS-C                         PIC X.
01 I                            PIC 9(8) COMP.
LINKAGE SECTION.
COPY "httpclient.cpy".
01 L-NAME                       PIC X ANY LENGTH.
01 L-VALUE                      PIC X ANY LENGTH.
PROCEDURE DIVISION USING PENDING-REQUEST L-NAME L-VALUE.
    *> withHeaders(['X-Name' => 'value']). A header of the same name,
    *> in any case, is replaced.
    IF PR-ERROR NOT = SPACES
        GOBACK
    END-IF
    MOVE FUNCTION LENGTH(FUNCTION TRIM(L-NAME TRAILING)) TO WS-NAME-LEN
    MOVE FUNCTION LENGTH(FUNCTION TRIM(L-VALUE TRAILING)) TO WS-VALUE-LEN
    *> A name is an RFC 9110 token: letters, digits and !#$%&'*+-.^_`|~
    MOVE "Y" TO WS-VALID
    IF WS-NAME-LEN = 0 OR WS-NAME-LEN > 64
        MOVE "N" TO WS-VALID
    ELSE
        PERFORM VARYING I FROM 1 BY 1 UNTIL I > WS-NAME-LEN
            MOVE L-NAME(I:1) TO WS-C
            IF NOT ((WS-C >= "a" AND WS-C <= "z")
                 OR (WS-C >= "A" AND WS-C <= "Z")
                 OR (WS-C >= "0" AND WS-C <= "9")
                 OR WS-C = "!" OR WS-C = "#" OR WS-C = "$"
                 OR WS-C = "%" OR WS-C = "&" OR WS-C = "'"
                 OR WS-C = "*" OR WS-C = "+" OR WS-C = "-"
                 OR WS-C = "." OR WS-C = "^" OR WS-C = "_"
                 OR WS-C = "`" OR WS-C = "|" OR WS-C = "~")
                MOVE "N" TO WS-VALID
            END-IF
        END-PERFORM
    END-IF
    IF WS-VALID = "N"
        STRING "Header name [" FUNCTION TRIM(L-NAME) "] is not valid."
            DELIMITED BY SIZE INTO PR-ERROR
        END-STRING
        GOBACK
    END-IF
    MOVE L-NAME(1:WS-NAME-LEN) TO WS-NAME
    IF WS-VALUE-LEN > LENGTH OF PR-HEADER-VALUE(1)
        STRING "The value of header [" FUNCTION TRIM(WS-NAME)
               "] is longer than 1024 characters."
            DELIMITED BY SIZE INTO PR-ERROR
        END-STRING
        GOBACK
    END-IF
    *> A line break would start a header of its own: refused, as
    *> Guzzle does, rather than cleaned up
    PERFORM VARYING I FROM 1 BY 1 UNTIL I > WS-VALUE-LEN
        IF (L-VALUE(I:1) < SPACE AND L-VALUE(I:1) NOT = X"09")
           OR L-VALUE(I:1) = X"7F"
            STRING "The value of header [" FUNCTION TRIM(WS-NAME)
                   "] contains a line break or control character."
                DELIMITED BY SIZE INTO PR-ERROR
            END-STRING
            GOBACK
        END-IF
    END-PERFORM
    MOVE FUNCTION LOWER-CASE(WS-NAME) TO WS-LOWER
    PERFORM VARYING I FROM 1 BY 1 UNTIL I > PR-HEADER-COUNT
        IF FUNCTION LOWER-CASE(PR-HEADER-NAME(I)) = WS-LOWER
            EXIT PERFORM
        END-IF
    END-PERFORM
    IF I > PR-HEADER-COUNT
        IF PR-HEADER-COUNT >= 16
            MOVE "A request can have at most 16 headers." TO PR-ERROR
            GOBACK
        END-IF
        ADD 1 TO PR-HEADER-COUNT
        MOVE PR-HEADER-COUNT TO I
    END-IF
    MOVE WS-NAME TO PR-HEADER-NAME(I)
    MOVE SPACES TO PR-HEADER-VALUE(I)
    IF WS-VALUE-LEN > 0
        MOVE L-VALUE(1:WS-VALUE-LEN) TO PR-HEADER-VALUE(I)
    END-IF
    GOBACK.
END PROGRAM HttpWithHeader.


IDENTIFICATION DIVISION.
PROGRAM-ID. HttpWithToken.
DATA DIVISION.
WORKING-STORAGE SECTION.
01 WS-LEN                       PIC 9(8) COMP.
01 WS-VALUE                     PIC X(1024).
LINKAGE SECTION.
COPY "httpclient.cpy".
01 L-TOKEN                      PIC X ANY LENGTH.
PROCEDURE DIVISION USING PENDING-REQUEST L-TOKEN.
    *> withToken($token): Authorization: Bearer <token>
    MOVE FUNCTION LENGTH(FUNCTION TRIM(L-TOKEN TRAILING)) TO WS-LEN
    IF WS-LEN > LENGTH OF WS-VALUE - 7
        IF PR-ERROR = SPACES
            MOVE "The token is longer than 1017 characters." TO PR-ERROR
        END-IF
        GOBACK
    END-IF
    MOVE "Bearer" TO WS-VALUE
    IF WS-LEN > 0
        MOVE L-TOKEN(1:WS-LEN) TO WS-VALUE(8:)
    END-IF
    CALL "HttpWithHeader" USING PENDING-REQUEST "Authorization" WS-VALUE
    GOBACK.
END PROGRAM HttpWithToken.


IDENTIFICATION DIVISION.
PROGRAM-ID. HttpWithBasicAuth.
ENVIRONMENT DIVISION.
CONFIGURATION SECTION.
SPECIAL-NAMES.
    CALL-CONVENTION 8 IS STATIC-LINK.
DATA DIVISION.
WORKING-STORAGE SECTION.
01 WS-USER-LEN                  PIC 9(8) COMP.
01 WS-PASSWORD-LEN              PIC 9(8) COMP.
01 WS-PAIR                      PIC X(760).
01 WS-PTR                       PIC 9(8) COMP.
01 WS-PAIR-LEN                  USAGE BINARY-DOUBLE UNSIGNED.
01 WS-BASE64                    PIC X(1020).
01 WS-BASE64-MAX                USAGE BINARY-DOUBLE UNSIGNED VALUE 1020.
*> sodium_base64_VARIANT_ORIGINAL: with + / and = padding
01 WS-VARIANT                   USAGE BINARY-LONG VALUE 1.
01 WS-RESULT                    USAGE POINTER.
01 WS-VALUE                     PIC X(1024).
LINKAGE SECTION.
COPY "httpclient.cpy".
01 L-USER                       PIC X ANY LENGTH.
01 L-PASSWORD                   PIC X ANY LENGTH.
PROCEDURE DIVISION USING PENDING-REQUEST L-USER L-PASSWORD.
    *> withBasicAuth($user, $password): Authorization: Basic
    *> base64("user:password"), encoded by libsodium
    MOVE FUNCTION LENGTH(FUNCTION TRIM(L-USER TRAILING)) TO WS-USER-LEN
    MOVE FUNCTION LENGTH(FUNCTION TRIM(L-PASSWORD TRAILING))
        TO WS-PASSWORD-LEN
    IF WS-USER-LEN + WS-PASSWORD-LEN + 1 > LENGTH OF WS-PAIR
        IF PR-ERROR = SPACES
            MOVE "The user name and password are longer than 759 characters."
                TO PR-ERROR
        END-IF
        GOBACK
    END-IF
    MOVE SPACES TO WS-PAIR
    MOVE 1 TO WS-PTR
    IF WS-USER-LEN > 0
        STRING L-USER(1:WS-USER-LEN) DELIMITED BY SIZE
            INTO WS-PAIR WITH POINTER WS-PTR
        END-STRING
    END-IF
    STRING ":" DELIMITED BY SIZE INTO WS-PAIR WITH POINTER WS-PTR
    END-STRING
    IF WS-PASSWORD-LEN > 0
        STRING L-PASSWORD(1:WS-PASSWORD-LEN) DELIMITED BY SIZE
            INTO WS-PAIR WITH POINTER WS-PTR
        END-STRING
    END-IF
    COMPUTE WS-PAIR-LEN = WS-PTR - 1
    MOVE LOW-VALUES TO WS-BASE64
    CALL STATIC-LINK "sodium_bin2base64" USING
        BY REFERENCE WS-BASE64
        BY VALUE WS-BASE64-MAX
        BY REFERENCE WS-PAIR
        BY VALUE WS-PAIR-LEN WS-VARIANT
        RETURNING WS-RESULT
    *> A C string: the NUL after it, and the rest, become spaces
    INSPECT WS-BASE64 REPLACING ALL LOW-VALUE BY SPACE
    MOVE SPACES TO WS-VALUE
    STRING "Basic " FUNCTION TRIM(WS-BASE64)
        DELIMITED BY SIZE INTO WS-VALUE
    END-STRING
    CALL "HttpWithHeader" USING PENDING-REQUEST "Authorization" WS-VALUE
    GOBACK.
END PROGRAM HttpWithBasicAuth.


IDENTIFICATION DIVISION.
PROGRAM-ID. HttpAccept.
DATA DIVISION.
LINKAGE SECTION.
COPY "httpclient.cpy".
01 L-TYPE                       PIC X ANY LENGTH.
PROCEDURE DIVISION USING PENDING-REQUEST L-TYPE.
    CALL "HttpWithHeader" USING PENDING-REQUEST "Accept" L-TYPE
    GOBACK.
END PROGRAM HttpAccept.


IDENTIFICATION DIVISION.
PROGRAM-ID. HttpAcceptJson.
DATA DIVISION.
LINKAGE SECTION.
COPY "httpclient.cpy".
PROCEDURE DIVISION USING PENDING-REQUEST.
    CALL "HttpWithHeader" USING PENDING-REQUEST "Accept" "application/json"
    GOBACK.
END PROGRAM HttpAcceptJson.


IDENTIFICATION DIVISION.
PROGRAM-ID. HttpWithUserAgent.
DATA DIVISION.
LINKAGE SECTION.
COPY "httpclient.cpy".
01 L-AGENT                      PIC X ANY LENGTH.
PROCEDURE DIVISION USING PENDING-REQUEST L-AGENT.
    CALL "HttpWithHeader" USING PENDING-REQUEST "User-Agent" L-AGENT
    GOBACK.
END PROGRAM HttpWithUserAgent.


IDENTIFICATION DIVISION.
PROGRAM-ID. HttpAsJson.
DATA DIVISION.
LINKAGE SECTION.
COPY "httpclient.cpy".
PROCEDURE DIVISION USING PENDING-REQUEST.
    MOVE "json" TO PR-BODY-FORMAT
    CALL "HttpWithHeader" USING PENDING-REQUEST "Content-Type"
        "application/json"
    GOBACK.
END PROGRAM HttpAsJson.


IDENTIFICATION DIVISION.
PROGRAM-ID. HttpAsForm.
DATA DIVISION.
LINKAGE SECTION.
COPY "httpclient.cpy".
PROCEDURE DIVISION USING PENDING-REQUEST.
    *> asForm(): the data as name=value&..., like an HTML form
    MOVE "form" TO PR-BODY-FORMAT
    CALL "HttpWithHeader" USING PENDING-REQUEST "Content-Type"
        "application/x-www-form-urlencoded"
    GOBACK.
END PROGRAM HttpAsForm.


IDENTIFICATION DIVISION.
PROGRAM-ID. HttpWithBody.
DATA DIVISION.
WORKING-STORAGE SECTION.
01 WS-LEN                       PIC 9(8) COMP.
LINKAGE SECTION.
COPY "httpclient.cpy".
01 L-BODY                       PIC X ANY LENGTH.
01 L-CONTENT-TYPE               PIC X ANY LENGTH.
PROCEDURE DIVISION USING PENDING-REQUEST L-BODY L-CONTENT-TYPE.
    *> withBody($content, $contentType): this body, as it is; the
    *> data from HttpData is then not sent. Trailing blanks are not
    *> part of it: a COBOL field can't tell them from padding.
    MOVE FUNCTION LENGTH(FUNCTION TRIM(L-BODY TRAILING)) TO WS-LEN
    IF WS-LEN > LENGTH OF PR-BODY
        IF PR-ERROR = SPACES
            MOVE "The request body is larger than 64 KB." TO PR-ERROR
        END-IF
        GOBACK
    END-IF
    MOVE "body" TO PR-BODY-FORMAT
    MOVE SPACES TO PR-BODY
    IF WS-LEN > 0
        MOVE L-BODY(1:WS-LEN) TO PR-BODY
    END-IF
    MOVE WS-LEN TO PR-BODY-LEN
    CALL "HttpWithHeader" USING PENDING-REQUEST "Content-Type" L-CONTENT-TYPE
    GOBACK.
END PROGRAM HttpWithBody.


IDENTIFICATION DIVISION.
PROGRAM-ID. HttpData.
DATA DIVISION.
LINKAGE SECTION.
COPY "httpclient.cpy".
01 L-KEY                        PIC X ANY LENGTH.
01 L-VALUE                      PIC X ANY LENGTH.
PROCEDURE DIVISION USING PENDING-REQUEST L-KEY L-VALUE.
    *> One entry of the data array: post($url, ['name' => 'Ada'])
    CALL "HttpAddData" USING PENDING-REQUEST L-KEY L-VALUE "N"
    GOBACK.
END PROGRAM HttpData.


IDENTIFICATION DIVISION.
PROGRAM-ID. HttpDataJson.
DATA DIVISION.
LINKAGE SECTION.
COPY "httpclient.cpy".
01 L-KEY                        PIC X ANY LENGTH.
01 L-JSON                       PIC X ANY LENGTH.
PROCEDURE DIVISION USING PENDING-REQUEST L-KEY L-JSON.
    *> An entry that is not a string: 36, true, ["a","b"], {"x":1}.
    *> It goes into a JSON body as written.
    CALL "HttpAddData" USING PENDING-REQUEST L-KEY L-JSON "Y"
    GOBACK.
END PROGRAM HttpDataJson.


IDENTIFICATION DIVISION.
PROGRAM-ID. HttpAddData.
DATA DIVISION.
WORKING-STORAGE SECTION.
01 WS-KEY-LEN                   PIC 9(8) COMP.
01 WS-VALUE-LEN                 PIC 9(8) COMP.
01 I                            PIC 9(4) COMP.
LINKAGE SECTION.
COPY "httpclient.cpy".
01 L-KEY                        PIC X ANY LENGTH.
01 L-VALUE                      PIC X ANY LENGTH.
01 L-RAW                        PIC X.
PROCEDURE DIVISION USING PENDING-REQUEST L-KEY L-VALUE L-RAW.
    IF PR-ERROR NOT = SPACES
        GOBACK
    END-IF
    MOVE FUNCTION LENGTH(FUNCTION TRIM(L-KEY TRAILING)) TO WS-KEY-LEN
    MOVE FUNCTION LENGTH(FUNCTION TRIM(L-VALUE TRAILING)) TO WS-VALUE-LEN
    IF WS-KEY-LEN = 0 OR WS-KEY-LEN > LENGTH OF PR-DATA-KEY(1)
        MOVE "A data key must be 1 to 64 characters long." TO PR-ERROR
        GOBACK
    END-IF
    IF WS-VALUE-LEN > LENGTH OF PR-DATA-VALUE(1)
        STRING "The value of [" L-KEY(1:WS-KEY-LEN)
               "] is longer than 1024 characters."
            DELIMITED BY SIZE INTO PR-ERROR
        END-STRING
        GOBACK
    END-IF
    *> The same key again replaces the value, as in a PHP array
    PERFORM VARYING I FROM 1 BY 1 UNTIL I > PR-DATA-COUNT
        IF PR-DATA-KEY(I) = L-KEY(1:WS-KEY-LEN)
            EXIT PERFORM
        END-IF
    END-PERFORM
    IF I > PR-DATA-COUNT
        IF PR-DATA-COUNT >= 32
            MOVE "A request can have at most 32 data entries." TO PR-ERROR
            GOBACK
        END-IF
        ADD 1 TO PR-DATA-COUNT
        MOVE PR-DATA-COUNT TO I
    END-IF
    MOVE L-KEY(1:WS-KEY-LEN) TO PR-DATA-KEY(I)
    MOVE SPACES TO PR-DATA-VALUE(I)
    IF WS-VALUE-LEN > 0
        MOVE L-VALUE(1:WS-VALUE-LEN) TO PR-DATA-VALUE(I)
    END-IF
    MOVE L-RAW TO PR-DATA-RAW(I)
    GOBACK.
END PROGRAM HttpAddData.


IDENTIFICATION DIVISION.
PROGRAM-ID. HttpTimeout.
DATA DIVISION.
WORKING-STORAGE SECTION.
01 WS-NUMBER                    PIC 9(9).
LINKAGE SECTION.
COPY "httpclient.cpy".
01 L-SECONDS                    PIC X ANY LENGTH.
PROCEDURE DIVISION USING PENDING-REQUEST L-SECONDS.
    *> timeout(30): seconds for the whole request
    CALL "HttpWholeNumber" USING L-SECONDS WS-NUMBER
    IF RETURN-CODE NOT = 0 OR WS-NUMBER < 1 OR WS-NUMBER > 9999
        IF PR-ERROR = SPACES
            STRING "Timeout [" FUNCTION TRIM(L-SECONDS)
                   "] is not a number of seconds from 1 to 9999."
                DELIMITED BY SIZE INTO PR-ERROR
            END-STRING
        END-IF
        GOBACK
    END-IF
    MOVE WS-NUMBER TO PR-TIMEOUT
    GOBACK.
END PROGRAM HttpTimeout.


IDENTIFICATION DIVISION.
PROGRAM-ID. HttpConnectTimeout.
DATA DIVISION.
WORKING-STORAGE SECTION.
01 WS-NUMBER                    PIC 9(9).
LINKAGE SECTION.
COPY "httpclient.cpy".
01 L-SECONDS                    PIC X ANY LENGTH.
PROCEDURE DIVISION USING PENDING-REQUEST L-SECONDS.
    *> connectTimeout(10): seconds to wait for the connection
    CALL "HttpWholeNumber" USING L-SECONDS WS-NUMBER
    IF RETURN-CODE NOT = 0 OR WS-NUMBER < 1 OR WS-NUMBER > 9999
        IF PR-ERROR = SPACES
            STRING "Connect timeout [" FUNCTION TRIM(L-SECONDS)
                   "] is not a number of seconds from 1 to 9999."
                DELIMITED BY SIZE INTO PR-ERROR
            END-STRING
        END-IF
        GOBACK
    END-IF
    MOVE WS-NUMBER TO PR-CONNECT-TIMEOUT
    GOBACK.
END PROGRAM HttpConnectTimeout.


IDENTIFICATION DIVISION.
PROGRAM-ID. HttpRetry.
DATA DIVISION.
WORKING-STORAGE SECTION.
01 WS-TIMES                     PIC 9(9).
01 WS-SLEEP                     PIC 9(9).
01 WS-RC                        PIC 9(9).
LINKAGE SECTION.
COPY "httpclient.cpy".
01 L-TIMES                      PIC X ANY LENGTH.
01 L-SLEEP-MS                   PIC X ANY LENGTH.
PROCEDURE DIVISION USING PENDING-REQUEST L-TIMES L-SLEEP-MS.
    *> retry(3, 100): up to 3 tries in all, 100 ms apart, while the
    *> connection fails or the status is not 2xx. A failure after the
    *> last try is reported as Laravel throws it: RETURN-CODE 1.
    CALL "HttpWholeNumber" USING L-TIMES WS-TIMES
    MOVE RETURN-CODE TO WS-RC
    CALL "HttpWholeNumber" USING L-SLEEP-MS WS-SLEEP
    IF WS-RC NOT = 0 OR RETURN-CODE NOT = 0
       OR WS-TIMES < 1 OR WS-TIMES > 99 OR WS-SLEEP > 999999
        IF PR-ERROR = SPACES
            MOVE "retry needs 1 to 99 tries and 0 to 999999 milliseconds."
                TO PR-ERROR
        END-IF
        GOBACK
    END-IF
    MOVE WS-TIMES TO PR-TRIES
    MOVE WS-SLEEP TO PR-RETRY-SLEEP
    GOBACK.
END PROGRAM HttpRetry.


IDENTIFICATION DIVISION.
PROGRAM-ID. HttpWithoutRedirecting.
DATA DIVISION.
LINKAGE SECTION.
COPY "httpclient.cpy".
PROCEDURE DIVISION USING PENDING-REQUEST.
    *> A 3xx is the response, instead of being followed (up to 5)
    MOVE "Y" TO PR-NO-REDIRECTS
    GOBACK.
END PROGRAM HttpWithoutRedirecting.


IDENTIFICATION DIVISION.
PROGRAM-ID. HttpWithoutVerifying.
DATA DIVISION.
LINKAGE SECTION.
COPY "httpclient.cpy".
PROCEDURE DIVISION USING PENDING-REQUEST.
    *> Accept any TLS certificate. For local development only.
    MOVE "Y" TO PR-NO-VERIFY
    GOBACK.
END PROGRAM HttpWithoutVerifying.


IDENTIFICATION DIVISION.
PROGRAM-ID. HttpThrow.
DATA DIVISION.
LINKAGE SECTION.
COPY "httpclient.cpy".
PROCEDURE DIVISION USING PENDING-REQUEST.
    *> throw(): a 4xx or 5xx response gives RETURN-CODE 1, and
    *> CLIENT-EXCEPTION "HTTP request returned status code 404"
    MOVE "Y" TO PR-THROW
    GOBACK.
END PROGRAM HttpThrow.


IDENTIFICATION DIVISION.
PROGRAM-ID. HttpBaseUrl.
DATA DIVISION.
WORKING-STORAGE SECTION.
01 WS-LEN                       PIC 9(8) COMP.
LINKAGE SECTION.
COPY "httpclient.cpy".
01 L-URL                        PIC X ANY LENGTH.
PROCEDURE DIVISION USING PENDING-REQUEST L-URL.
    *> baseUrl('https://api.example.com/v1'): then HttpGet "/users"
    *> asks for https://api.example.com/v1/users
    MOVE FUNCTION LENGTH(FUNCTION TRIM(L-URL TRAILING)) TO WS-LEN
    IF WS-LEN > LENGTH OF PR-BASE-URL
        IF PR-ERROR = SPACES
            MOVE "The base URL is longer than 512 characters." TO PR-ERROR
        END-IF
        GOBACK
    END-IF
    MOVE L-URL TO PR-BASE-URL
    GOBACK.
END PROGRAM HttpBaseUrl.


IDENTIFICATION DIVISION.
PROGRAM-ID. HttpWholeNumber.
DATA DIVISION.
LINKAGE SECTION.
01 L-TEXT                       PIC X ANY LENGTH.
01 L-NUMBER                     PIC 9(9).
PROCEDURE DIVISION USING L-TEXT L-NUMBER.
    *> "30" -> 30. RETURN-CODE 1 for anything but a whole number >= 0.
    MOVE 0 TO L-NUMBER
    MOVE 1 TO RETURN-CODE
    IF L-TEXT = SPACES OR FUNCTION TEST-NUMVAL(L-TEXT) NOT = 0
        GOBACK
    END-IF
    IF FUNCTION NUMVAL(L-TEXT) < 0 OR FUNCTION NUMVAL(L-TEXT) > 999999999
       OR FUNCTION NUMVAL(L-TEXT)
          NOT = FUNCTION INTEGER-PART(FUNCTION NUMVAL(L-TEXT))
        GOBACK
    END-IF
    COMPUTE L-NUMBER = FUNCTION NUMVAL(L-TEXT)
    MOVE 0 TO RETURN-CODE
    GOBACK.
END PROGRAM HttpWholeNumber.


IDENTIFICATION DIVISION.
PROGRAM-ID. HttpGet.
DATA DIVISION.
LINKAGE SECTION.
COPY "httpclient.cpy".
01 L-URL                        PIC X ANY LENGTH.
PROCEDURE DIVISION USING PENDING-REQUEST L-URL CLIENT-RESPONSE.
    *> Http::get($url, $query): the data goes in the query string
    CALL "HttpSend" USING PENDING-REQUEST "GET" L-URL CLIENT-RESPONSE
    GOBACK.
END PROGRAM HttpGet.


IDENTIFICATION DIVISION.
PROGRAM-ID. HttpHead.
DATA DIVISION.
LINKAGE SECTION.
COPY "httpclient.cpy".
01 L-URL                        PIC X ANY LENGTH.
PROCEDURE DIVISION USING PENDING-REQUEST L-URL CLIENT-RESPONSE.
    CALL "HttpSend" USING PENDING-REQUEST "HEAD" L-URL CLIENT-RESPONSE
    GOBACK.
END PROGRAM HttpHead.


IDENTIFICATION DIVISION.
PROGRAM-ID. HttpPost.
DATA DIVISION.
LINKAGE SECTION.
COPY "httpclient.cpy".
01 L-URL                        PIC X ANY LENGTH.
PROCEDURE DIVISION USING PENDING-REQUEST L-URL CLIENT-RESPONSE.
    *> Http::post($url, $data): the data as JSON, or a form after
    *> HttpAsForm
    CALL "HttpSend" USING PENDING-REQUEST "POST" L-URL CLIENT-RESPONSE
    GOBACK.
END PROGRAM HttpPost.


IDENTIFICATION DIVISION.
PROGRAM-ID. HttpPut.
DATA DIVISION.
LINKAGE SECTION.
COPY "httpclient.cpy".
01 L-URL                        PIC X ANY LENGTH.
PROCEDURE DIVISION USING PENDING-REQUEST L-URL CLIENT-RESPONSE.
    CALL "HttpSend" USING PENDING-REQUEST "PUT" L-URL CLIENT-RESPONSE
    GOBACK.
END PROGRAM HttpPut.


IDENTIFICATION DIVISION.
PROGRAM-ID. HttpPatch.
DATA DIVISION.
LINKAGE SECTION.
COPY "httpclient.cpy".
01 L-URL                        PIC X ANY LENGTH.
PROCEDURE DIVISION USING PENDING-REQUEST L-URL CLIENT-RESPONSE.
    CALL "HttpSend" USING PENDING-REQUEST "PATCH" L-URL CLIENT-RESPONSE
    GOBACK.
END PROGRAM HttpPatch.


IDENTIFICATION DIVISION.
PROGRAM-ID. HttpDelete.
DATA DIVISION.
LINKAGE SECTION.
COPY "httpclient.cpy".
01 L-URL                        PIC X ANY LENGTH.
PROCEDURE DIVISION USING PENDING-REQUEST L-URL CLIENT-RESPONSE.
    *> A body only if there is data, as in Laravel
    CALL "HttpSend" USING PENDING-REQUEST "DELETE" L-URL CLIENT-RESPONSE
    GOBACK.
END PROGRAM HttpDelete.


IDENTIFICATION DIVISION.
PROGRAM-ID. HttpSend.
ENVIRONMENT DIVISION.
CONFIGURATION SECTION.
SPECIAL-NAMES.
    CALL-CONVENTION 8 IS STATIC-LINK.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "httpfake.cpy".
01 WS-METHOD                    PIC X(8).
01 WS-METHOD-LEN                PIC 9(8) COMP.
*> The URL as given (joined to the base URL), then as sent
01 WS-RAW-URL                   PIC X(2600).
01 WS-RAW-LEN                   PIC 9(8) COMP.
01 WS-URL                       PIC X(2048).
01 WS-URL-LEN                   PIC 9(8) COMP.
01 WS-ARG-LEN                   PIC 9(8) COMP.
01 WS-BASE-LEN                  PIC 9(8) COMP.
01 WS-SKIP                      PIC 9(8) COMP.
01 WS-SCHEME                    PIC X(8).
01 WS-QUESTION-MARKS            PIC 9(8) COMP.
*> The headers that go out: the request's, and a Content-Type
01 WS-HEADER-COUNT              PIC 9(4) COMP.
01 WS-HEADER OCCURS 17 TIMES.
    05 WS-HEADER-NAME           PIC X(64).
    05 WS-HEADER-VALUE          PIC X(1024).
01 WS-CONTENT-TYPE              PIC X(64).
01 WS-HAS-BODY                  PIC X.
01 WS-BODY                      PIC X(65536).
01 WS-BODY-LEN                  PIC 9(8) COMP.
01 WS-CONFIG                    PIC X(65536).
01 WS-CONFIG-LEN                PIC 9(8) COMP.
01 WS-OVERFLOW                  PIC X.
*> What the paragraphs below append: a few characters (WS-PIECE),
*> a text (WS-TEXT), or one character (WS-C)
01 WS-PIECE                     PIC X(8).
01 WS-PIECE-LEN                 PIC 9(4) COMP.
01 WS-TEXT                      PIC X(2600).
01 WS-TEXT-LEN                  PIC 9(8) COMP.
01 WS-OPTION                    PIC X(32).
01 WS-C                         PIC X.
01 WS-BYTE                      PIC 9(4) COMP.
01 WS-HIGH                      PIC 9(4) COMP.
01 WS-LOW                       PIC 9(4) COMP.
01 WS-HEX-DIGITS                PIC X(16) VALUE "0123456789ABCDEF".
01 WS-NUMBER                    PIC Z(8)9.
*> Tries
01 WS-TRIES                     PIC 9(4) COMP.
01 WS-ATTEMPT                   PIC 9(4) COMP.
01 WS-RC                        PIC 9.
01 WS-RETRYABLE                 PIC X.
01 WS-NANOSECONDS               PIC 9(15).
*> Fakes
01 WS-PATTERN                   PIC X(257).
01 WS-MATCH                     PIC X.
01 WS-FAKE-AT                   PIC 9(4) COMP.
01 WS-SEQUENCE-EMPTY            PIC X.
*> curl and its files
01 WS-TMPDIR                    PIC X(256).
01 WS-TMPDIR-LEN                PIC 9(8) COMP.
01 WS-QUOTES                    PIC 9(8) COMP.
01 WS-RANDOM                    PIC X(40).
01 WS-TEMP                      PIC X(260).
01 WS-SUFFIX                    PIC X(8).
01 WS-FILE-PATH                 PIC X(270).
01 WS-COMMAND                   PIC X(1200).
01 WS-WAIT-STATUS               PIC S9(9).
01 WS-EXIT                      PIC 9(4).
01 WS-MASK                      USAGE BINARY-LONG.
01 WS-OLD-MASK                  USAGE BINARY-LONG.
01 WS-FILE-INFO.
    05 WS-FILE-SIZE             PIC X(8) COMP-X.
    05 FILLER                   PIC X(8).
01 WS-HANDLE                    PIC X(4) COMP-X.
01 WS-READ-MODE                 PIC X COMP-X VALUE 1.
01 WS-WRITE-MODE                PIC X COMP-X VALUE 2.
01 WS-DENY-MODE                 PIC X COMP-X VALUE 0.
01 WS-DEVICE                    PIC X COMP-X VALUE 0.
01 WS-OFFSET                    PIC X(8) COMP-X.
01 WS-COUNT                     PIC X(4) COMP-X.
01 WS-FLAGS                     PIC X COMP-X VALUE 0.
01 WS-IO-RC                     PIC S9(9).
01 WS-SIZE                      PIC 9(18).
01 WS-SMALL                     PIC X(512).
01 WS-HEAD                      PIC X(65536).
01 WS-HEAD-LEN                  PIC 9(8) COMP.
*> Header lines
01 WS-POS                       PIC 9(8) COMP.
01 WS-LINE-START                PIC 9(8) COMP.
01 WS-LINE-LEN                  PIC 9(8) COMP.
01 WS-COLON                     PIC 9(8) COMP.
01 WS-VALUE-START               PIC 9(8) COMP.
01 WS-VALUE-LEN                 PIC 9(8) COMP.
01 WS-MESSAGE-START             PIC 9(8) COMP.
01 I                            PIC 9(8) COMP.
01 J                            PIC 9(8) COMP.
01 K                            PIC 9(8) COMP.
LINKAGE SECTION.
COPY "httpclient.cpy".
01 L-METHOD                     PIC X ANY LENGTH.
01 L-URL                        PIC X ANY LENGTH.
PROCEDURE DIVISION USING PENDING-REQUEST L-METHOD L-URL CLIENT-RESPONSE.
    *> Http::send($method, $url). RETURN-CODE 0: CLIENT-RESPONSE
    *> holds the response, whatever its status. 1: there was none
    *> (or it failed after retry/throw), and CLIENT-EXCEPTION says why.
    INITIALIZE CLIENT-RESPONSE
    MOVE "N" TO CLIENT-HEADERS-CUT
    IF PR-ERROR NOT = SPACES
        MOVE PR-ERROR TO CLIENT-EXCEPTION
        MOVE 1 TO RETURN-CODE
        GOBACK
    END-IF
    PERFORM PREPARE-METHOD
    IF CLIENT-EXCEPTION = SPACES
        PERFORM PREPARE-URL
    END-IF
    IF CLIENT-EXCEPTION = SPACES
        PERFORM PREPARE-BODY
    END-IF
    IF CLIENT-EXCEPTION NOT = SPACES
        MOVE 1 TO RETURN-CODE
        GOBACK
    END-IF

    MOVE PR-TRIES TO WS-TRIES
    IF WS-TRIES = 0
        MOVE 1 TO WS-TRIES
    END-IF
    PERFORM VARYING WS-ATTEMPT FROM 1 BY 1 UNTIL WS-ATTEMPT > WS-TRIES
        PERFORM SEND-ONCE
        IF WS-RC = 0 AND CLIENT-SUCCESSFUL
            EXIT PERFORM
        END-IF
        IF WS-RETRYABLE = "N"
            EXIT PERFORM
        END-IF
        IF WS-ATTEMPT < WS-TRIES AND PR-RETRY-SLEEP > 0
            COMPUTE WS-NANOSECONDS = PR-RETRY-SLEEP * 1000000
            CALL "CBL_GC_NANOSLEEP" USING WS-NANOSECONDS
        END-IF
    END-PERFORM
    *> Where Laravel throws a RequestException: a 4xx or 5xx after
    *> retry() has run out, or after throw()
    IF WS-RC = 0 AND CLIENT-FAILED AND (WS-TRIES > 1 OR PR-THROW = "Y")
        MOVE CLIENT-STATUS TO WS-NUMBER
        STRING "HTTP request returned status code "
               FUNCTION TRIM(WS-NUMBER)
            DELIMITED BY SIZE INTO CLIENT-EXCEPTION
        END-STRING
        MOVE 1 TO WS-RC
    END-IF
    MOVE WS-RC TO RETURN-CODE
    GOBACK.

*> ---- the request ---------------------------------------------------
PREPARE-METHOD.
    MOVE FUNCTION LENGTH(FUNCTION TRIM(L-METHOD TRAILING)) TO WS-METHOD-LEN
    MOVE "Y" TO WS-MATCH
    IF WS-METHOD-LEN = 0 OR WS-METHOD-LEN > 8
        MOVE "N" TO WS-MATCH
    ELSE
        MOVE FUNCTION UPPER-CASE(L-METHOD(1:WS-METHOD-LEN)) TO WS-METHOD
        PERFORM VARYING I FROM 1 BY 1 UNTIL I > WS-METHOD-LEN
            IF WS-METHOD(I:1) < "A" OR WS-METHOD(I:1) > "Z"
                MOVE "N" TO WS-MATCH
            END-IF
        END-PERFORM
    END-IF
    IF WS-MATCH = "N"
        STRING "HTTP method [" FUNCTION TRIM(L-METHOD) "] is not valid."
            DELIMITED BY SIZE INTO CLIENT-EXCEPTION
        END-STRING
    END-IF.

PREPARE-URL.
    *> The URL as given, after the base URL if it has no scheme of
    *> its own (Laravel: rtrim($base, '/').'/'.ltrim($url, '/'))
    MOVE FUNCTION LENGTH(FUNCTION TRIM(L-URL TRAILING)) TO WS-ARG-LEN
    MOVE SPACES TO WS-RAW-URL
    MOVE 0 TO WS-RAW-LEN
    IF WS-ARG-LEN > LENGTH OF WS-URL
        MOVE "The URL is longer than 2048 characters." TO CLIENT-EXCEPTION
        EXIT PARAGRAPH
    END-IF
    IF WS-ARG-LEN > 0
        MOVE L-URL(1:WS-ARG-LEN) TO WS-RAW-URL
        MOVE WS-ARG-LEN TO WS-RAW-LEN
    END-IF
    PERFORM CHECK-SCHEME
    IF WS-MATCH = "N" AND PR-BASE-URL NOT = SPACES
        MOVE FUNCTION LENGTH(FUNCTION TRIM(PR-BASE-URL TRAILING))
            TO WS-BASE-LEN
        PERFORM UNTIL WS-BASE-LEN = 0
                   OR PR-BASE-URL(WS-BASE-LEN:1) NOT = "/"
            SUBTRACT 1 FROM WS-BASE-LEN
        END-PERFORM
        *> WS-RAW-URL holds the URL as given
        MOVE WS-RAW-URL TO WS-TEXT
        MOVE 1 TO WS-SKIP
        PERFORM UNTIL WS-SKIP > WS-ARG-LEN OR WS-TEXT(WS-SKIP:1) NOT = "/"
            ADD 1 TO WS-SKIP
        END-PERFORM
        MOVE SPACES TO WS-RAW-URL
        MOVE 1 TO WS-RAW-LEN
        IF WS-BASE-LEN > 0
            STRING PR-BASE-URL(1:WS-BASE-LEN) DELIMITED BY SIZE
                INTO WS-RAW-URL WITH POINTER WS-RAW-LEN
            END-STRING
        END-IF
        STRING "/" DELIMITED BY SIZE
            INTO WS-RAW-URL WITH POINTER WS-RAW-LEN
        END-STRING
        IF WS-SKIP <= WS-ARG-LEN
            STRING WS-TEXT(WS-SKIP:WS-ARG-LEN - WS-SKIP + 1) DELIMITED BY SIZE
                INTO WS-RAW-URL WITH POINTER WS-RAW-LEN
            END-STRING
        END-IF
        SUBTRACT 1 FROM WS-RAW-LEN
        PERFORM CHECK-SCHEME
    END-IF
    IF WS-MATCH = "N"
        STRING "The URL [" WS-RAW-URL(1:FUNCTION MAX(WS-RAW-LEN, 1))
               "] does not start with http:// or https://."
            DELIMITED BY SIZE INTO CLIENT-EXCEPTION
        END-STRING
        EXIT PARAGRAPH
    END-IF
    *> As sent: a blank as %20, and bytes past ASCII percent-encoded,
    *> as Guzzle does. A control character can't be in a URL at all.
    MOVE SPACES TO WS-URL
    MOVE 0 TO WS-URL-LEN
    MOVE "N" TO WS-OVERFLOW
    PERFORM VARYING I FROM 1 BY 1 UNTIL I > WS-RAW-LEN
        MOVE WS-RAW-URL(I:1) TO WS-C
        COMPUTE WS-BYTE = FUNCTION ORD(WS-C) - 1
        EVALUATE TRUE
            WHEN WS-BYTE < 32 OR WS-BYTE = 127
                MOVE "The URL contains a control character."
                    TO CLIENT-EXCEPTION
                EXIT PARAGRAPH
            WHEN WS-BYTE = 32 OR WS-BYTE > 127
                PERFORM PERCENT-PIECE
            WHEN OTHER
                MOVE WS-C TO WS-PIECE
                MOVE 1 TO WS-PIECE-LEN
        END-EVALUATE
        PERFORM URL-PUT
    END-PERFORM
    *> GET and HEAD carry their data in the query string
    IF (WS-METHOD = "GET" OR WS-METHOD = "HEAD") AND PR-DATA-COUNT > 0
        MOVE 0 TO WS-BODY-LEN
        PERFORM ENCODE-FORM
        MOVE 0 TO WS-QUESTION-MARKS
        INSPECT WS-URL(1:WS-URL-LEN) TALLYING WS-QUESTION-MARKS FOR ALL "?"
        IF WS-QUESTION-MARKS = 0
            MOVE "?" TO WS-PIECE
        ELSE
            MOVE "&" TO WS-PIECE
        END-IF
        MOVE 1 TO WS-PIECE-LEN
        PERFORM URL-PUT
        PERFORM VARYING I FROM 1 BY 1 UNTIL I > WS-BODY-LEN
            MOVE WS-BODY(I:1) TO WS-PIECE
            PERFORM URL-PUT
        END-PERFORM
        MOVE 0 TO WS-BODY-LEN
    END-IF
    IF WS-OVERFLOW = "Y"
        MOVE "The URL is longer than 2048 characters." TO CLIENT-EXCEPTION
    END-IF.

CHECK-SCHEME.
    *> WS-MATCH "Y" if WS-RAW-URL starts with http:// or https://
    MOVE SPACES TO WS-SCHEME
    IF WS-RAW-LEN >= 8
        MOVE WS-RAW-URL(1:8) TO WS-SCHEME
    ELSE
        IF WS-RAW-LEN > 0
            MOVE WS-RAW-URL(1:WS-RAW-LEN) TO WS-SCHEME
        END-IF
    END-IF
    MOVE FUNCTION LOWER-CASE(WS-SCHEME) TO WS-SCHEME
    IF (WS-SCHEME(1:7) = "http://" AND WS-RAW-LEN > 7)
       OR (WS-SCHEME = "https://" AND WS-RAW-LEN > 8)
        MOVE "Y" TO WS-MATCH
    ELSE
        MOVE "N" TO WS-MATCH
    END-IF.

URL-PUT.
    IF WS-URL-LEN + WS-PIECE-LEN > LENGTH OF WS-URL
        MOVE "Y" TO WS-OVERFLOW
    ELSE
        MOVE WS-PIECE(1:WS-PIECE-LEN) TO WS-URL(WS-URL-LEN + 1:WS-PIECE-LEN)
        ADD WS-PIECE-LEN TO WS-URL-LEN
    END-IF.

PREPARE-BODY.
    *> The headers go out as given, plus a Content-Type for a body
    *> that has none
    MOVE PR-HEADER-COUNT TO WS-HEADER-COUNT
    PERFORM VARYING I FROM 1 BY 1 UNTIL I > PR-HEADER-COUNT
        MOVE PR-HEADER-NAME(I) TO WS-HEADER-NAME(I)
        MOVE PR-HEADER-VALUE(I) TO WS-HEADER-VALUE(I)
    END-PERFORM
    MOVE "N" TO WS-HAS-BODY WS-OVERFLOW
    MOVE 0 TO WS-BODY-LEN
    MOVE SPACES TO WS-CONTENT-TYPE
    EVALUATE TRUE
        WHEN WS-METHOD = "GET" OR WS-METHOD = "HEAD"
            EXIT PARAGRAPH
        WHEN PR-BODY-FORMAT = "body"
            MOVE "Y" TO WS-HAS-BODY
            IF PR-BODY-LEN > 0
                MOVE PR-BODY(1:PR-BODY-LEN) TO WS-BODY
            END-IF
            MOVE PR-BODY-LEN TO WS-BODY-LEN
        *> post(), put() and patch() always send their data, even none;
        *> delete() and the rest only when there is some
        WHEN PR-DATA-COUNT = 0 AND WS-METHOD NOT = "POST"
             AND WS-METHOD NOT = "PUT" AND WS-METHOD NOT = "PATCH"
            EXIT PARAGRAPH
        WHEN PR-BODY-FORMAT = "form"
            MOVE "Y" TO WS-HAS-BODY
            MOVE "application/x-www-form-urlencoded" TO WS-CONTENT-TYPE
            PERFORM ENCODE-FORM
        WHEN OTHER
            MOVE "Y" TO WS-HAS-BODY
            MOVE "application/json" TO WS-CONTENT-TYPE
            PERFORM ENCODE-JSON
    END-EVALUATE
    IF WS-OVERFLOW = "Y"
        MOVE "The request body is larger than 64 KB." TO CLIENT-EXCEPTION
        EXIT PARAGRAPH
    END-IF
    IF WS-CONTENT-TYPE NOT = SPACES
        PERFORM VARYING I FROM 1 BY 1 UNTIL I > WS-HEADER-COUNT
            IF FUNCTION LOWER-CASE(WS-HEADER-NAME(I)) = "content-type"
                EXIT PERFORM
            END-IF
        END-PERFORM
        IF I > WS-HEADER-COUNT
            ADD 1 TO WS-HEADER-COUNT
            MOVE "Content-Type" TO WS-HEADER-NAME(WS-HEADER-COUNT)
            MOVE WS-CONTENT-TYPE TO WS-HEADER-VALUE(WS-HEADER-COUNT)
        END-IF
    END-IF.

ENCODE-JSON.
    *> {"name":"Ada","age":36}, or [] for no data (json_encode([]))
    IF PR-DATA-COUNT = 0
        MOVE "[]" TO WS-PIECE
        MOVE 2 TO WS-PIECE-LEN
        PERFORM BODY-PUT
        EXIT PARAGRAPH
    END-IF
    MOVE "{" TO WS-PIECE
    MOVE 1 TO WS-PIECE-LEN
    PERFORM BODY-PUT
    PERFORM VARYING K FROM 1 BY 1 UNTIL K > PR-DATA-COUNT
        IF K > 1
            MOVE "," TO WS-PIECE
            PERFORM BODY-PUT
        END-IF
        MOVE PR-DATA-KEY(K) TO WS-TEXT
        PERFORM SET-TEXT-LEN
        PERFORM JSON-STRING
        MOVE ":" TO WS-PIECE
        MOVE 1 TO WS-PIECE-LEN
        PERFORM BODY-PUT
        MOVE PR-DATA-VALUE(K) TO WS-TEXT
        PERFORM SET-TEXT-LEN
        IF PR-DATA-RAW(K) = "Y"
            IF WS-TEXT-LEN = 0
                MOVE "null" TO WS-TEXT
                MOVE 4 TO WS-TEXT-LEN
            END-IF
            PERFORM VARYING J FROM 1 BY 1 UNTIL J > WS-TEXT-LEN
                MOVE WS-TEXT(J:1) TO WS-PIECE
                MOVE 1 TO WS-PIECE-LEN
                PERFORM BODY-PUT
            END-PERFORM
        ELSE
            PERFORM JSON-STRING
        END-IF
    END-PERFORM
    MOVE "}" TO WS-PIECE
    MOVE 1 TO WS-PIECE-LEN
    PERFORM BODY-PUT.

JSON-STRING.
    *> WS-TEXT as a JSON string: quotes, backslashes and control
    *> characters escaped; UTF-8 passes through as it is
    MOVE '"' TO WS-PIECE
    MOVE 1 TO WS-PIECE-LEN
    PERFORM BODY-PUT
    PERFORM VARYING J FROM 1 BY 1 UNTIL J > WS-TEXT-LEN
        MOVE WS-TEXT(J:1) TO WS-C
        COMPUTE WS-BYTE = FUNCTION ORD(WS-C) - 1
        EVALUATE TRUE
            WHEN WS-C = '"'
                MOVE '\"' TO WS-PIECE
                MOVE 2 TO WS-PIECE-LEN
            WHEN WS-C = "\"
                MOVE "\\" TO WS-PIECE
                MOVE 2 TO WS-PIECE-LEN
            WHEN WS-BYTE = 10
                MOVE "\n" TO WS-PIECE
                MOVE 2 TO WS-PIECE-LEN
            WHEN WS-BYTE = 13
                MOVE "\r" TO WS-PIECE
                MOVE 2 TO WS-PIECE-LEN
            WHEN WS-BYTE = 9
                MOVE "\t" TO WS-PIECE
                MOVE 2 TO WS-PIECE-LEN
            WHEN WS-BYTE < 32
                DIVIDE WS-BYTE BY 16 GIVING WS-HIGH REMAINDER WS-LOW
                MOVE "\u00" TO WS-PIECE
                MOVE WS-HEX-DIGITS(WS-HIGH + 1:1) TO WS-PIECE(5:1)
                MOVE WS-HEX-DIGITS(WS-LOW + 1:1) TO WS-PIECE(6:1)
                MOVE 6 TO WS-PIECE-LEN
            WHEN OTHER
                MOVE WS-C TO WS-PIECE
                MOVE 1 TO WS-PIECE-LEN
        END-EVALUATE
        PERFORM BODY-PUT
    END-PERFORM
    MOVE '"' TO WS-PIECE
    MOVE 1 TO WS-PIECE-LEN
    PERFORM BODY-PUT.

ENCODE-FORM.
    *> name=Ada+Lovelace&email=ada%40example.com, as http_build_query()
    PERFORM VARYING K FROM 1 BY 1 UNTIL K > PR-DATA-COUNT
        IF K > 1
            MOVE "&" TO WS-PIECE
            MOVE 1 TO WS-PIECE-LEN
            PERFORM BODY-PUT
        END-IF
        MOVE PR-DATA-KEY(K) TO WS-TEXT
        PERFORM SET-TEXT-LEN
        PERFORM FORM-ENCODE
        MOVE "=" TO WS-PIECE
        MOVE 1 TO WS-PIECE-LEN
        PERFORM BODY-PUT
        MOVE PR-DATA-VALUE(K) TO WS-TEXT
        PERFORM SET-TEXT-LEN
        PERFORM FORM-ENCODE
    END-PERFORM.

FORM-ENCODE.
    *> PHP's urlencode(): letters, digits and -_. stay, a blank is +,
    *> every other byte %XX
    PERFORM VARYING J FROM 1 BY 1 UNTIL J > WS-TEXT-LEN
        MOVE WS-TEXT(J:1) TO WS-C
        EVALUATE TRUE
            WHEN (WS-C >= "a" AND WS-C <= "z")
              OR (WS-C >= "A" AND WS-C <= "Z")
              OR (WS-C >= "0" AND WS-C <= "9")
              OR WS-C = "-" OR WS-C = "_" OR WS-C = "."
                MOVE WS-C TO WS-PIECE
                MOVE 1 TO WS-PIECE-LEN
            WHEN WS-C = SPACE
                MOVE "+" TO WS-PIECE
                MOVE 1 TO WS-PIECE-LEN
            WHEN OTHER
                COMPUTE WS-BYTE = FUNCTION ORD(WS-C) - 1
                PERFORM PERCENT-PIECE
        END-EVALUATE
        PERFORM BODY-PUT
    END-PERFORM.

PERCENT-PIECE.
    *> WS-BYTE as %XX in WS-PIECE
    DIVIDE WS-BYTE BY 16 GIVING WS-HIGH REMAINDER WS-LOW
    MOVE "%" TO WS-PIECE
    MOVE WS-HEX-DIGITS(WS-HIGH + 1:1) TO WS-PIECE(2:1)
    MOVE WS-HEX-DIGITS(WS-LOW + 1:1) TO WS-PIECE(3:1)
    MOVE 3 TO WS-PIECE-LEN.

SET-TEXT-LEN.
    MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-TEXT TRAILING)) TO WS-TEXT-LEN.

BODY-PUT.
    IF WS-BODY-LEN + WS-PIECE-LEN > LENGTH OF WS-BODY
        MOVE "Y" TO WS-OVERFLOW
    ELSE
        MOVE WS-PIECE(1:WS-PIECE-LEN)
            TO WS-BODY(WS-BODY-LEN + 1:WS-PIECE-LEN)
        ADD WS-PIECE-LEN TO WS-BODY-LEN
    END-IF.

*> ---- one try -------------------------------------------------------
SEND-ONCE.
    INITIALIZE CLIENT-RESPONSE
    MOVE "N" TO CLIENT-HEADERS-CUT
    MOVE 0 TO WS-RC
    MOVE "Y" TO WS-RETRYABLE
    IF HF-RECORDING = "Y"
        PERFORM RECORD-REQUEST
        PERFORM FIND-FAKE
        IF WS-SEQUENCE-EMPTY = "Y"
            MOVE "A request was made, but the response sequence is empty."
                TO CLIENT-EXCEPTION
            PERFORM GIVE-UP
            EXIT PARAGRAPH
        END-IF
        IF WS-FAKE-AT > 0
            PERFORM FAKE-RESPONSE
            EXIT PARAGRAPH
        END-IF
        IF HF-PREVENT-STRAY = "Y"
            STRING "Attempted request to [" WS-URL(1:WS-URL-LEN)
                   "] without a matching fake."
                DELIMITED BY SIZE INTO CLIENT-EXCEPTION
            END-STRING
            PERFORM GIVE-UP
            EXIT PARAGRAPH
        END-IF
    END-IF
    PERFORM CURL-REQUEST.

GIVE-UP.
    *> No response, and no point trying again
    MOVE 0 TO CLIENT-STATUS
    MOVE 1 TO WS-RC
    MOVE "N" TO WS-RETRYABLE.

RECORD-REQUEST.
    *> For HttpAssertSent and friends. Every try counts, as in Laravel.
    ADD 1 TO HF-SENT-COUNT
    IF HF-SENT-COUNT > 16
        EXIT PARAGRAPH
    END-IF
    MOVE HF-SENT-COUNT TO K
    MOVE WS-METHOD TO HF-SENT-METHOD(K)
    MOVE WS-URL TO HF-SENT-URL(K)
    MOVE WS-HEADER-COUNT TO HF-SENT-HEADER-COUNT(K)
    PERFORM VARYING I FROM 1 BY 1 UNTIL I > WS-HEADER-COUNT
        MOVE WS-HEADER-NAME(I) TO HF-SENT-HEADER-NAME(K, I)
        MOVE WS-HEADER-VALUE(I) TO HF-SENT-HEADER-VALUE(K, I)
    END-PERFORM
    MOVE WS-BODY-LEN TO HF-SENT-BODY-LEN(K)
    MOVE SPACES TO HF-SENT-BODY(K)
    IF WS-BODY-LEN > 0
        MOVE WS-BODY(1:WS-BODY-LEN) TO HF-SENT-BODY(K)
    END-IF.

FIND-FAKE.
    *> The first fake whose pattern matches the URL, as Str::is()
    *> with a "*" in front. A sequence gives its next unused response.
    MOVE 0 TO WS-FAKE-AT
    MOVE "N" TO WS-SEQUENCE-EMPTY
    PERFORM VARYING I FROM 1 BY 1 UNTIL I > HF-FAKE-COUNT
        MOVE SPACES TO WS-PATTERN
        IF HF-PATTERN(I)(1:1) = "*"
            MOVE HF-PATTERN(I) TO WS-PATTERN
        ELSE
            STRING "*" HF-PATTERN(I) DELIMITED BY SIZE INTO WS-PATTERN
            END-STRING
        END-IF
        CALL "StrIs" USING WS-PATTERN WS-URL(1:WS-URL-LEN) WS-MATCH
        IF WS-MATCH = "Y"
            IF HF-SEQUENCE(I) = "Y"
                PERFORM VARYING J FROM I BY 1 UNTIL J > HF-FAKE-COUNT
                    IF HF-PATTERN(J) = HF-PATTERN(I)
                       AND HF-SEQUENCE(J) = "Y" AND HF-USED(J) NOT = "Y"
                        MOVE "Y" TO HF-USED(J)
                        MOVE J TO WS-FAKE-AT
                        EXIT PERFORM
                    END-IF
                END-PERFORM
                IF WS-FAKE-AT = 0
                    MOVE "Y" TO WS-SEQUENCE-EMPTY
                END-IF
            ELSE
                MOVE I TO WS-FAKE-AT
            END-IF
            EXIT PERFORM
        END-IF
    END-PERFORM.

FAKE-RESPONSE.
    MOVE HF-STATUS(WS-FAKE-AT) TO CLIENT-STATUS
    MOVE HF-HEADER-COUNT(WS-FAKE-AT) TO CLIENT-HEADER-COUNT
    PERFORM VARYING I FROM 1 BY 1 UNTIL I > HF-HEADER-COUNT(WS-FAKE-AT)
        MOVE HF-HEADER-NAME(WS-FAKE-AT, I) TO CLIENT-HEADER-NAME(I)
        MOVE HF-HEADER-VALUE(WS-FAKE-AT, I) TO CLIENT-HEADER-VALUE(I)
    END-PERFORM
    IF WS-METHOD NOT = "HEAD" AND HF-BODY(WS-FAKE-AT) NOT = SPACES
        MOVE FUNCTION LENGTH(FUNCTION TRIM(HF-BODY(WS-FAKE-AT) TRAILING))
            TO CLIENT-BODY-LEN
        MOVE HF-BODY(WS-FAKE-AT)(1:CLIENT-BODY-LEN) TO CLIENT-BODY
    END-IF.

*> ---- curl ----------------------------------------------------------
CURL-REQUEST.
    *> The config, the body, and what curl writes back are files in
    *> TMPDIR (default /tmp), made under umask 077 so no other user
    *> can read a token in them, and deleted when curl is done
    CALL "Env" USING "TMPDIR" "/tmp" WS-TMPDIR
    IF WS-TMPDIR = SPACES
        MOVE "/tmp" TO WS-TMPDIR
    END-IF
    MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-TMPDIR TRAILING)) TO WS-TMPDIR-LEN
    PERFORM UNTIL WS-TMPDIR-LEN <= 1
               OR WS-TMPDIR(WS-TMPDIR-LEN:1) NOT = "/"
        SUBTRACT 1 FROM WS-TMPDIR-LEN
    END-PERFORM
    MOVE 0 TO WS-QUOTES
    INSPECT WS-TMPDIR TALLYING WS-QUOTES FOR ALL "'"
    IF WS-QUOTES > 0 OR WS-TMPDIR-LEN > 200
        MOVE "TMPDIR must be a path of up to 200 characters, with no ' in it."
            TO CLIENT-EXCEPTION
        PERFORM GIVE-UP
        EXIT PARAGRAPH
    END-IF
    CALL "RandomHex" USING WS-RANDOM
    MOVE SPACES TO WS-TEMP
    STRING WS-TMPDIR(1:WS-TMPDIR-LEN) "/laravel-cobol-http-" WS-RANDOM(1:20)
        DELIMITED BY SIZE INTO WS-TEMP
    END-STRING
    PERFORM BUILD-CONFIG
    IF WS-OVERFLOW = "Y"
        MOVE "The request is too large for curl's config file."
            TO CLIENT-EXCEPTION
        PERFORM GIVE-UP
        EXIT PARAGRAPH
    END-IF
    MOVE 63 TO WS-MASK
    CALL STATIC-LINK "umask" USING BY VALUE WS-MASK RETURNING WS-OLD-MASK
    PERFORM WRITE-CONFIG
    IF WS-RC = 0 AND WS-HAS-BODY = "Y"
        PERFORM WRITE-BODY
    END-IF
    IF WS-RC = 0
        PERFORM RUN-CURL
    END-IF
    CALL STATIC-LINK "umask" USING BY VALUE WS-OLD-MASK RETURNING WS-MASK
    IF WS-RC = 0
        PERFORM READ-RESULT
    END-IF
    PERFORM DELETE-TEMP-FILES.

BUILD-CONFIG.
    MOVE 0 TO WS-CONFIG-LEN
    MOVE "N" TO WS-OVERFLOW
    MOVE "silent" TO WS-OPTION
    PERFORM CONFIG-OPTION
    *> ...but still say what went wrong, on stderr
    MOVE "show-error" TO WS-OPTION
    PERFORM CONFIG-OPTION
    MOVE "url" TO WS-OPTION
    MOVE WS-URL TO WS-TEXT
    MOVE WS-URL-LEN TO WS-TEXT-LEN
    PERFORM CONFIG-OPTION-VALUE
    EVALUATE TRUE
        WHEN WS-METHOD = "HEAD"
            MOVE "head" TO WS-OPTION
            PERFORM CONFIG-OPTION
        WHEN WS-METHOD = "GET"
            CONTINUE
        *> A body makes curl send a POST by itself; naming the method
        *> would keep it a POST after a 302, which should become a GET
        WHEN WS-METHOD = "POST" AND WS-HAS-BODY = "Y"
            CONTINUE
        WHEN OTHER
            MOVE "request" TO WS-OPTION
            MOVE WS-METHOD TO WS-TEXT
            MOVE WS-METHOD-LEN TO WS-TEXT-LEN
            PERFORM CONFIG-OPTION-VALUE
    END-EVALUATE
    PERFORM VARYING I FROM 1 BY 1 UNTIL I > WS-HEADER-COUNT
        MOVE "header" TO WS-OPTION
        MOVE SPACES TO WS-TEXT
        IF WS-HEADER-VALUE(I) = SPACES
            *> "Name;" is curl for a header with no value ("Name:"
            *> would remove it)
            STRING FUNCTION TRIM(WS-HEADER-NAME(I)) ";"
                DELIMITED BY SIZE INTO WS-TEXT
            END-STRING
        ELSE
            STRING FUNCTION TRIM(WS-HEADER-NAME(I)) ": "
                   WS-HEADER-VALUE(I)
                DELIMITED BY SIZE INTO WS-TEXT
            END-STRING
        END-IF
        PERFORM SET-TEXT-LEN
        PERFORM CONFIG-OPTION-VALUE
    END-PERFORM
    IF WS-HAS-BODY = "Y"
        MOVE ".body" TO WS-SUFFIX
        PERFORM TEMP-FILE
        MOVE "data-binary" TO WS-OPTION
        MOVE SPACES TO WS-TEXT
        STRING "@" WS-FILE-PATH DELIMITED BY SIZE INTO WS-TEXT
        END-STRING
        PERFORM SET-TEXT-LEN
        PERFORM CONFIG-OPTION-VALUE
    END-IF
    MOVE "max-time" TO WS-OPTION
    IF PR-TIMEOUT = 0
        MOVE 30 TO WS-NUMBER
    ELSE
        MOVE PR-TIMEOUT TO WS-NUMBER
    END-IF
    PERFORM CONFIG-OPTION-NUMBER
    MOVE "connect-timeout" TO WS-OPTION
    IF PR-CONNECT-TIMEOUT = 0
        MOVE 10 TO WS-NUMBER
    ELSE
        MOVE PR-CONNECT-TIMEOUT TO WS-NUMBER
    END-IF
    PERFORM CONFIG-OPTION-NUMBER
    *> http and https only, redirects included: never file://, ftp://...
    MOVE "proto" TO WS-OPTION
    MOVE "=http,https" TO WS-TEXT
    MOVE 11 TO WS-TEXT-LEN
    PERFORM CONFIG-OPTION-VALUE
    MOVE "proto-redir" TO WS-OPTION
    PERFORM CONFIG-OPTION-VALUE
    *> TLS 1.2 or later, as Laravel asks of Guzzle
    MOVE "tlsv1.2" TO WS-OPTION
    PERFORM CONFIG-OPTION
    IF PR-NO-REDIRECTS NOT = "Y"
        *> Guzzle's default: follow up to 5
        MOVE "location" TO WS-OPTION
        PERFORM CONFIG-OPTION
        MOVE "max-redirs" TO WS-OPTION
        MOVE 5 TO WS-NUMBER
        PERFORM CONFIG-OPTION-NUMBER
    END-IF
    IF PR-NO-VERIFY = "Y"
        MOVE "insecure" TO WS-OPTION
        PERFORM CONFIG-OPTION
    END-IF
    *> CLIENT-BODY holds 64 KB: curl stops a larger download early
    MOVE "max-filesize" TO WS-OPTION
    MOVE 65536 TO WS-NUMBER
    PERFORM CONFIG-OPTION-NUMBER
    MOVE ".head" TO WS-SUFFIX
    PERFORM TEMP-FILE
    MOVE "dump-header" TO WS-OPTION
    PERFORM CONFIG-OPTION-PATH
    MOVE ".out" TO WS-SUFFIX
    PERFORM TEMP-FILE
    MOVE "output" TO WS-OPTION
    PERFORM CONFIG-OPTION-PATH
    MOVE "write-out" TO WS-OPTION
    MOVE "%{http_code}" TO WS-TEXT
    MOVE 12 TO WS-TEXT-LEN
    PERFORM CONFIG-OPTION-VALUE.

CONFIG-OPTION.
    *> A line with an option and no value: silent
    MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-OPTION)) TO K
    PERFORM VARYING J FROM 1 BY 1 UNTIL J > K
        MOVE WS-OPTION(J:1) TO WS-C
        PERFORM CONFIG-ADD
    END-PERFORM
    MOVE X"0A" TO WS-C
    PERFORM CONFIG-ADD.

CONFIG-OPTION-VALUE.
    *> url = "https://...": the value in double quotes, where curl
    *> reads \\ and \" as \ and "
    MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-OPTION)) TO K
    PERFORM VARYING J FROM 1 BY 1 UNTIL J > K
        MOVE WS-OPTION(J:1) TO WS-C
        PERFORM CONFIG-ADD
    END-PERFORM
    MOVE " " TO WS-C
    PERFORM CONFIG-ADD
    MOVE "=" TO WS-C
    PERFORM CONFIG-ADD
    MOVE " " TO WS-C
    PERFORM CONFIG-ADD
    MOVE '"' TO WS-C
    PERFORM CONFIG-ADD
    PERFORM VARYING J FROM 1 BY 1 UNTIL J > WS-TEXT-LEN
        MOVE WS-TEXT(J:1) TO WS-C
        IF WS-C = "\" OR WS-C = '"'
            MOVE WS-C TO WS-PIECE
            MOVE "\" TO WS-C
            PERFORM CONFIG-ADD
            MOVE WS-PIECE(1:1) TO WS-C
        END-IF
        PERFORM CONFIG-ADD
    END-PERFORM
    MOVE '"' TO WS-C
    PERFORM CONFIG-ADD
    MOVE X"0A" TO WS-C
    PERFORM CONFIG-ADD.

CONFIG-OPTION-NUMBER.
    MOVE FUNCTION TRIM(WS-NUMBER) TO WS-TEXT
    PERFORM SET-TEXT-LEN
    PERFORM CONFIG-OPTION-VALUE.

CONFIG-OPTION-PATH.
    MOVE WS-FILE-PATH TO WS-TEXT
    PERFORM SET-TEXT-LEN
    PERFORM CONFIG-OPTION-VALUE.

CONFIG-ADD.
    IF WS-CONFIG-LEN < LENGTH OF WS-CONFIG
        ADD 1 TO WS-CONFIG-LEN
        MOVE WS-C TO WS-CONFIG(WS-CONFIG-LEN:1)
    ELSE
        MOVE "Y" TO WS-OVERFLOW
    END-IF.

TEMP-FILE.
    *> WS-TEMP + WS-SUFFIX (".cfg", ".body", ...) in WS-FILE-PATH
    MOVE SPACES TO WS-FILE-PATH
    STRING FUNCTION TRIM(WS-TEMP) FUNCTION TRIM(WS-SUFFIX)
        DELIMITED BY SIZE INTO WS-FILE-PATH
    END-STRING.

WRITE-CONFIG.
    MOVE ".cfg" TO WS-SUFFIX
    PERFORM TEMP-FILE
    CALL "CBL_CREATE_FILE" USING WS-FILE-PATH WS-WRITE-MODE WS-DENY-MODE
        WS-DEVICE WS-HANDLE
    IF RETURN-CODE NOT = 0
        PERFORM CANNOT-WRITE
        EXIT PARAGRAPH
    END-IF
    MOVE 0 TO WS-OFFSET
    MOVE WS-CONFIG-LEN TO WS-COUNT
    CALL "CBL_WRITE_FILE" USING WS-HANDLE WS-OFFSET WS-COUNT WS-FLAGS
        WS-CONFIG
    MOVE RETURN-CODE TO WS-IO-RC
    CALL "CBL_CLOSE_FILE" USING WS-HANDLE
    IF WS-IO-RC NOT = 0
        PERFORM CANNOT-WRITE
    END-IF.

WRITE-BODY.
    MOVE ".body" TO WS-SUFFIX
    PERFORM TEMP-FILE
    CALL "CBL_CREATE_FILE" USING WS-FILE-PATH WS-WRITE-MODE WS-DENY-MODE
        WS-DEVICE WS-HANDLE
    IF RETURN-CODE NOT = 0
        PERFORM CANNOT-WRITE
        EXIT PARAGRAPH
    END-IF
    MOVE 0 TO WS-IO-RC
    IF WS-BODY-LEN > 0
        MOVE 0 TO WS-OFFSET
        MOVE WS-BODY-LEN TO WS-COUNT
        CALL "CBL_WRITE_FILE" USING WS-HANDLE WS-OFFSET WS-COUNT WS-FLAGS
            WS-BODY
        MOVE RETURN-CODE TO WS-IO-RC
    END-IF
    CALL "CBL_CLOSE_FILE" USING WS-HANDLE
    IF WS-IO-RC NOT = 0
        PERFORM CANNOT-WRITE
    END-IF.

CANNOT-WRITE.
    STRING "Could not write a temporary file in "
           WS-TMPDIR(1:WS-TMPDIR-LEN) ". Is TMPDIR writable?"
        DELIMITED BY SIZE INTO CLIENT-EXCEPTION
    END-STRING
    PERFORM GIVE-UP.

RUN-CURL.
    *> -q first: no ~/.curlrc. stdin is /dev/null, stdout gets the
    *> status code (write-out), stderr the error, if any.
    MOVE SPACES TO WS-COMMAND
    STRING "curl -q --config '" FUNCTION TRIM(WS-TEMP) ".cfg' < /dev/null > '"
           FUNCTION TRIM(WS-TEMP) ".code' 2> '"
           FUNCTION TRIM(WS-TEMP) ".err'"
        DELIMITED BY SIZE INTO WS-COMMAND
    END-STRING
    CALL "SYSTEM" USING WS-COMMAND
    *> SYSTEM gives the wait status: the exit code times 256
    MOVE RETURN-CODE TO WS-WAIT-STATUS
    IF WS-WAIT-STATUS < 0
        MOVE "The curl command could not be started." TO CLIENT-EXCEPTION
        PERFORM GIVE-UP
        EXIT PARAGRAPH
    END-IF
    COMPUTE WS-EXIT = WS-WAIT-STATUS / 256
    IF WS-WAIT-STATUS NOT = 0 AND WS-EXIT = 0
        *> Stopped by a signal
        MOVE 999 TO WS-EXIT
    END-IF.

READ-RESULT.
    EVALUATE WS-EXIT
        WHEN 0
            PERFORM READ-STATUS
            IF WS-RC = 0
                PERFORM READ-HEADERS
                PERFORM READ-BODY
            END-IF
        WHEN 126
        WHEN 127
            MOVE "The curl command was not found. The HTTP client needs curl."
                TO CLIENT-EXCEPTION
            PERFORM GIVE-UP
        WHEN OTHER
            PERFORM CURL-ERROR
    END-EVALUATE.

CURL-ERROR.
    *> "curl: (6) Could not resolve host: x" becomes Guzzle's
    *> "cURL error 6: Could not resolve host: x". Worth another try.
    MOVE ".err" TO WS-SUFFIX
    PERFORM TEMP-FILE
    PERFORM READ-SMALL-FILE
    MOVE WS-EXIT TO WS-NUMBER
    MOVE 0 TO WS-MESSAGE-START
    MOVE 0 TO K
    INSPECT WS-SMALL TALLYING K FOR CHARACTERS BEFORE INITIAL "curl: ("
    IF K < LENGTH OF WS-SMALL
        MOVE 0 TO J
        INSPECT WS-SMALL(K + 1:) TALLYING J FOR CHARACTERS BEFORE INITIAL ") "
        IF K + J + 3 <= LENGTH OF WS-SMALL
            COMPUTE WS-MESSAGE-START = K + J + 3
        END-IF
    END-IF
    INSPECT WS-SMALL REPLACING ALL X"0A" BY SPACE ALL X"0D" BY SPACE
    IF WS-MESSAGE-START > 0
        IF WS-SMALL(WS-MESSAGE-START:) NOT = SPACES
            STRING "cURL error " FUNCTION TRIM(WS-NUMBER) ": "
                   FUNCTION TRIM(WS-SMALL(WS-MESSAGE-START:))
                DELIMITED BY SIZE INTO CLIENT-EXCEPTION
            END-STRING
        END-IF
    END-IF
    IF CLIENT-EXCEPTION = SPACES
        STRING "cURL error " FUNCTION TRIM(WS-NUMBER)
            DELIMITED BY SIZE INTO CLIENT-EXCEPTION
        END-STRING
    END-IF
    MOVE 0 TO CLIENT-STATUS
    MOVE 1 TO WS-RC.

READ-STATUS.
    MOVE ".code" TO WS-SUFFIX
    PERFORM TEMP-FILE
    PERFORM READ-SMALL-FILE
    IF WS-SMALL(1:3) IS NUMERIC AND WS-SMALL(1:3) NOT = "000"
        MOVE WS-SMALL(1:3) TO CLIENT-STATUS
    ELSE
        MOVE "curl did not report a status code." TO CLIENT-EXCEPTION
        MOVE 0 TO CLIENT-STATUS
        MOVE 1 TO WS-RC
    END-IF.

READ-SMALL-FILE.
    *> The first 512 bytes of WS-FILE-PATH in WS-SMALL
    MOVE SPACES TO WS-SMALL
    CALL "CBL_CHECK_FILE_EXIST" USING WS-FILE-PATH WS-FILE-INFO
    IF RETURN-CODE NOT = 0
        EXIT PARAGRAPH
    END-IF
    MOVE WS-FILE-SIZE TO WS-SIZE
    IF WS-SIZE = 0
        EXIT PARAGRAPH
    END-IF
    IF WS-SIZE > LENGTH OF WS-SMALL
        MOVE LENGTH OF WS-SMALL TO WS-SIZE
    END-IF
    CALL "CBL_OPEN_FILE" USING WS-FILE-PATH WS-READ-MODE WS-DENY-MODE
        WS-DEVICE WS-HANDLE
    IF RETURN-CODE NOT = 0
        EXIT PARAGRAPH
    END-IF
    MOVE 0 TO WS-OFFSET
    MOVE WS-SIZE TO WS-COUNT
    CALL "CBL_READ_FILE" USING WS-HANDLE WS-OFFSET WS-COUNT WS-FLAGS
        WS-SMALL
    CALL "CBL_CLOSE_FILE" USING WS-HANDLE.

READ-HEADERS.
    *> The headers curl dumped: one block per response, so after a
    *> redirect (or a 100 Continue) only the last block counts
    MOVE 0 TO WS-HEAD-LEN
    MOVE ".head" TO WS-SUFFIX
    PERFORM TEMP-FILE
    CALL "CBL_CHECK_FILE_EXIST" USING WS-FILE-PATH WS-FILE-INFO
    IF RETURN-CODE NOT = 0
        EXIT PARAGRAPH
    END-IF
    MOVE WS-FILE-SIZE TO WS-SIZE
    IF WS-SIZE = 0
        EXIT PARAGRAPH
    END-IF
    IF WS-SIZE > LENGTH OF WS-HEAD
        MOVE LENGTH OF WS-HEAD TO WS-SIZE
    END-IF
    CALL "CBL_OPEN_FILE" USING WS-FILE-PATH WS-READ-MODE WS-DENY-MODE
        WS-DEVICE WS-HANDLE
    IF RETURN-CODE NOT = 0
        EXIT PARAGRAPH
    END-IF
    MOVE 0 TO WS-OFFSET
    MOVE WS-SIZE TO WS-COUNT
    CALL "CBL_READ_FILE" USING WS-HANDLE WS-OFFSET WS-COUNT WS-FLAGS
        WS-HEAD
    MOVE RETURN-CODE TO WS-IO-RC
    CALL "CBL_CLOSE_FILE" USING WS-HANDLE
    IF WS-IO-RC NOT = 0
        EXIT PARAGRAPH
    END-IF
    MOVE WS-SIZE TO WS-HEAD-LEN
    MOVE 1 TO WS-POS
    PERFORM UNTIL WS-POS > WS-HEAD-LEN
        MOVE WS-POS TO WS-LINE-START
        MOVE 0 TO WS-LINE-LEN
        INSPECT WS-HEAD(WS-POS:WS-HEAD-LEN - WS-POS + 1)
            TALLYING WS-LINE-LEN FOR CHARACTERS BEFORE INITIAL X"0A"
        COMPUTE WS-POS = WS-POS + WS-LINE-LEN + 1
        IF WS-LINE-LEN > 0
            IF WS-HEAD(WS-LINE-START + WS-LINE-LEN - 1:1) = X"0D"
                SUBTRACT 1 FROM WS-LINE-LEN
            END-IF
        END-IF
        IF WS-LINE-LEN > 0
            PERFORM HEADER-LINE
        END-IF
    END-PERFORM
    IF CLIENT-HEADER-COUNT = 0 AND WS-FILE-SIZE > LENGTH OF WS-HEAD
        MOVE "Y" TO CLIENT-HEADERS-CUT
    END-IF.

HEADER-LINE.
    IF WS-LINE-LEN >= 5
        IF WS-HEAD(WS-LINE-START:5) = "HTTP/"
            *> A new response starts: forget the one before
            MOVE 0 TO CLIENT-HEADER-COUNT
            MOVE "N" TO CLIENT-HEADERS-CUT
            EXIT PARAGRAPH
        END-IF
    END-IF
    MOVE 0 TO WS-COLON
    INSPECT WS-HEAD(WS-LINE-START:WS-LINE-LEN)
        TALLYING WS-COLON FOR CHARACTERS BEFORE INITIAL ":"
    IF WS-COLON = 0 OR WS-COLON >= WS-LINE-LEN
        EXIT PARAGRAPH
    END-IF
    IF CLIENT-HEADER-COUNT >= 48 OR WS-COLON > 64
        MOVE "Y" TO CLIENT-HEADERS-CUT
        EXIT PARAGRAPH
    END-IF
    ADD 1 TO CLIENT-HEADER-COUNT
    MOVE WS-HEAD(WS-LINE-START:WS-COLON)
        TO CLIENT-HEADER-NAME(CLIENT-HEADER-COUNT)
    *> The value, without the blanks around it
    COMPUTE WS-VALUE-START = WS-LINE-START + WS-COLON + 1
    COMPUTE WS-VALUE-LEN = WS-LINE-LEN - WS-COLON - 1
    PERFORM UNTIL WS-VALUE-LEN = 0
               OR (WS-HEAD(WS-VALUE-START:1) NOT = SPACE
                   AND WS-HEAD(WS-VALUE-START:1) NOT = X"09")
        ADD 1 TO WS-VALUE-START
        SUBTRACT 1 FROM WS-VALUE-LEN
    END-PERFORM
    MOVE SPACES TO CLIENT-HEADER-VALUE(CLIENT-HEADER-COUNT)
    IF WS-VALUE-LEN > 0
        MOVE WS-HEAD(WS-VALUE-START:WS-VALUE-LEN)
            TO CLIENT-HEADER-VALUE(CLIENT-HEADER-COUNT)
        IF WS-VALUE-LEN > LENGTH OF CLIENT-HEADER-VALUE(1)
            MOVE "Y" TO CLIENT-HEADERS-CUT
        END-IF
    END-IF.

READ-BODY.
    MOVE 0 TO CLIENT-BODY-LEN
    IF WS-METHOD = "HEAD"
        EXIT PARAGRAPH
    END-IF
    MOVE ".out" TO WS-SUFFIX
    PERFORM TEMP-FILE
    *> curl makes no file for an empty body
    CALL "CBL_CHECK_FILE_EXIST" USING WS-FILE-PATH WS-FILE-INFO
    IF RETURN-CODE NOT = 0
        EXIT PARAGRAPH
    END-IF
    MOVE WS-FILE-SIZE TO WS-SIZE
    IF WS-SIZE = 0
        EXIT PARAGRAPH
    END-IF
    IF WS-SIZE > LENGTH OF CLIENT-BODY
        *> Never a body cut short: no response at all
        MOVE "The response body is larger than 64 KB." TO CLIENT-EXCEPTION
        PERFORM GIVE-UP
        EXIT PARAGRAPH
    END-IF
    CALL "CBL_OPEN_FILE" USING WS-FILE-PATH WS-READ-MODE WS-DENY-MODE
        WS-DEVICE WS-HANDLE
    IF RETURN-CODE NOT = 0
        MOVE "Could not read the response body curl saved." TO CLIENT-EXCEPTION
        PERFORM GIVE-UP
        EXIT PARAGRAPH
    END-IF
    MOVE 0 TO WS-OFFSET
    MOVE WS-SIZE TO WS-COUNT
    CALL "CBL_READ_FILE" USING WS-HANDLE WS-OFFSET WS-COUNT WS-FLAGS
        CLIENT-BODY
    MOVE RETURN-CODE TO WS-IO-RC
    CALL "CBL_CLOSE_FILE" USING WS-HANDLE
    IF WS-IO-RC NOT = 0
        MOVE SPACES TO CLIENT-BODY
        MOVE "Could not read the response body curl saved." TO CLIENT-EXCEPTION
        PERFORM GIVE-UP
        EXIT PARAGRAPH
    END-IF
    MOVE WS-SIZE TO CLIENT-BODY-LEN.

DELETE-TEMP-FILES.
    MOVE ".cfg" TO WS-SUFFIX
    PERFORM DELETE-TEMP-FILE
    MOVE ".body" TO WS-SUFFIX
    PERFORM DELETE-TEMP-FILE
    MOVE ".head" TO WS-SUFFIX
    PERFORM DELETE-TEMP-FILE
    MOVE ".out" TO WS-SUFFIX
    PERFORM DELETE-TEMP-FILE
    MOVE ".code" TO WS-SUFFIX
    PERFORM DELETE-TEMP-FILE
    MOVE ".err" TO WS-SUFFIX
    PERFORM DELETE-TEMP-FILE.

DELETE-TEMP-FILE.
    PERFORM TEMP-FILE
    CALL "CBL_DELETE_FILE" USING WS-FILE-PATH.
END PROGRAM HttpSend.


IDENTIFICATION DIVISION.
PROGRAM-ID. HttpResponseHeader.
DATA DIVISION.
WORKING-STORAGE SECTION.
01 WS-NAME                      PIC X(64).
01 WS-JOINED                    PIC X(4096).
01 WS-PTR                       PIC 9(8) COMP.
01 WS-FOUND                     PIC X.
01 I                            PIC 9(4) COMP.
LINKAGE SECTION.
COPY "httpclient.cpy".
01 L-NAME                       PIC X ANY LENGTH.
01 L-VALUE                      PIC X ANY LENGTH.
PROCEDURE DIVISION USING CLIENT-RESPONSE L-NAME L-VALUE.
    *> $response->header('Content-Type'): any case; several headers
    *> of that name come back joined with ", ". RETURN-CODE 1: none.
    MOVE FUNCTION LOWER-CASE(L-NAME) TO WS-NAME
    MOVE SPACES TO WS-JOINED L-VALUE
    MOVE 1 TO WS-PTR
    MOVE "N" TO WS-FOUND
    PERFORM VARYING I FROM 1 BY 1 UNTIL I > CLIENT-HEADER-COUNT
        IF FUNCTION LOWER-CASE(CLIENT-HEADER-NAME(I)) = WS-NAME
            IF WS-FOUND = "Y"
                STRING ", " DELIMITED BY SIZE
                    INTO WS-JOINED WITH POINTER WS-PTR
                END-STRING
            END-IF
            STRING FUNCTION TRIM(CLIENT-HEADER-VALUE(I)) DELIMITED BY SIZE
                INTO WS-JOINED WITH POINTER WS-PTR
            END-STRING
            MOVE "Y" TO WS-FOUND
        END-IF
    END-PERFORM
    IF WS-FOUND = "N"
        MOVE 1 TO RETURN-CODE
        GOBACK
    END-IF
    MOVE WS-JOINED TO L-VALUE
    MOVE 0 TO RETURN-CODE
    GOBACK.
END PROGRAM HttpResponseHeader.


IDENTIFICATION DIVISION.
PROGRAM-ID. HttpJson.
DATA DIVISION.
LINKAGE SECTION.
COPY "httpclient.cpy".
01 L-PATH                       PIC X ANY LENGTH.
01 L-VALUE                      PIC X ANY LENGTH.
PROCEDURE DIVISION USING CLIENT-RESPONSE L-PATH L-VALUE.
    *> $response->json('data.0.name'): see JsonGet in Json.cbl
    IF CLIENT-BODY-LEN = 0
        MOVE SPACES TO L-VALUE
        MOVE 1 TO RETURN-CODE
        GOBACK
    END-IF
    CALL "JsonGet" USING CLIENT-BODY(1:CLIENT-BODY-LEN) L-PATH L-VALUE
    GOBACK.
END PROGRAM HttpJson.


IDENTIFICATION DIVISION.
PROGRAM-ID. HttpJsonCount.
DATA DIVISION.
LINKAGE SECTION.
COPY "httpclient.cpy".
01 L-PATH                       PIC X ANY LENGTH.
01 L-COUNT                      PIC 9(9).
PROCEDURE DIVISION USING CLIENT-RESPONSE L-PATH L-COUNT.
    *> count($response->json('data'))
    IF CLIENT-BODY-LEN = 0
        MOVE 0 TO L-COUNT
        MOVE 1 TO RETURN-CODE
        GOBACK
    END-IF
    CALL "JsonCount" USING CLIENT-BODY(1:CLIENT-BODY-LEN) L-PATH L-COUNT
    GOBACK.
END PROGRAM HttpJsonCount.


IDENTIFICATION DIVISION.
PROGRAM-ID. StrIs.
DATA DIVISION.
WORKING-STORAGE SECTION.
01 WS-PATTERN-LEN               PIC 9(8) COMP.
01 WS-SUBJECT-LEN               PIC 9(8) COMP.
01 P                            PIC 9(8) COMP.
01 S                            PIC 9(8) COMP.
01 WS-STAR                      PIC 9(8) COMP.
01 WS-MARK                      PIC 9(8) COMP.
LINKAGE SECTION.
01 L-PATTERN                    PIC X ANY LENGTH.
01 L-SUBJECT                    PIC X ANY LENGTH.
01 L-RESULT                     PIC X.
PROCEDURE DIVISION USING L-PATTERN L-SUBJECT L-RESULT.
    *> Str::is($pattern, $value): "Y" if the whole subject matches,
    *> where * stands for any run of characters (slashes too)
    MOVE FUNCTION LENGTH(FUNCTION TRIM(L-PATTERN TRAILING))
        TO WS-PATTERN-LEN
    MOVE FUNCTION LENGTH(FUNCTION TRIM(L-SUBJECT TRAILING))
        TO WS-SUBJECT-LEN
    MOVE 1 TO P S
    MOVE 0 TO WS-STAR WS-MARK
    MOVE "N" TO L-RESULT
    PERFORM UNTIL S > WS-SUBJECT-LEN
        EVALUATE TRUE
            WHEN P <= WS-PATTERN-LEN AND L-PATTERN(P:1) = "*"
                *> Try matching nothing first; come back for more
                MOVE P TO WS-STAR
                MOVE S TO WS-MARK
                ADD 1 TO P
            WHEN P <= WS-PATTERN-LEN AND L-PATTERN(P:1) = L-SUBJECT(S:1)
                ADD 1 TO P
                ADD 1 TO S
            WHEN WS-STAR > 0
                *> The last * takes one more character
                COMPUTE P = WS-STAR + 1
                ADD 1 TO WS-MARK
                MOVE WS-MARK TO S
            WHEN OTHER
                GOBACK
        END-EVALUATE
    END-PERFORM
    PERFORM UNTIL P > WS-PATTERN-LEN OR L-PATTERN(P:1) NOT = "*"
        ADD 1 TO P
    END-PERFORM
    IF P > WS-PATTERN-LEN
        MOVE "Y" TO L-RESULT
    END-IF
    GOBACK.
END PROGRAM StrIs.


*> ---- Http::fake() ---------------------------------------------------

IDENTIFICATION DIVISION.
PROGRAM-ID. HttpFake.
DATA DIVISION.
LINKAGE SECTION.
01 L-PATTERN                    PIC X ANY LENGTH.
01 L-STATUS                     PIC X ANY LENGTH.
01 L-BODY                       PIC X ANY LENGTH.
PROCEDURE DIVISION USING L-PATTERN L-STATUS L-BODY.
    *> Http::fake(['api.example.com/*' => Http::response($body, 200)]).
    *> A body that starts with { or [ gets Content-Type:
    *> application/json, as an array given to Http::response() does.
    *> From now on every request is recorded, and one that no fake
    *> matches is sent for real (see HttpPreventStrayRequests).
    CALL "HttpFakeAdd" USING L-PATTERN L-STATUS L-BODY "N"
    GOBACK.
END PROGRAM HttpFake.


IDENTIFICATION DIVISION.
PROGRAM-ID. HttpFakeSequence.
DATA DIVISION.
LINKAGE SECTION.
01 L-PATTERN                    PIC X ANY LENGTH.
01 L-STATUS                     PIC X ANY LENGTH.
01 L-BODY                       PIC X ANY LENGTH.
PROCEDURE DIVISION USING L-PATTERN L-STATUS L-BODY.
    *> Http::sequence()->push($body, $status): each call adds the
    *> next response for that pattern. Once they are used up, a
    *> request fails with "...the response sequence is empty."
    CALL "HttpFakeAdd" USING L-PATTERN L-STATUS L-BODY "Y"
    GOBACK.
END PROGRAM HttpFakeSequence.


IDENTIFICATION DIVISION.
PROGRAM-ID. HttpFakeAdd.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "httpfake.cpy".
01 WS-LEN                       PIC 9(8) COMP.
01 I                            PIC 9(4) COMP.
LINKAGE SECTION.
01 L-PATTERN                    PIC X ANY LENGTH.
01 L-STATUS                     PIC X ANY LENGTH.
01 L-BODY                       PIC X ANY LENGTH.
01 L-SEQUENCE                   PIC X.
PROCEDURE DIVISION USING L-PATTERN L-STATUS L-BODY L-SEQUENCE.
    MOVE FUNCTION LENGTH(FUNCTION TRIM(L-BODY TRAILING)) TO WS-LEN
    IF HF-FAKE-COUNT >= 16
        DISPLAY "HttpFake: there is room for 16 fakes." UPON SYSERR
        MOVE 1 TO RETURN-CODE
        GOBACK
    END-IF
    IF WS-LEN > LENGTH OF HF-BODY(1)
        DISPLAY "HttpFake: a fake body can be at most 4096 characters."
            UPON SYSERR
        MOVE 1 TO RETURN-CODE
        GOBACK
    END-IF
    ADD 1 TO HF-FAKE-COUNT
    MOVE HF-FAKE-COUNT TO I
    INITIALIZE HF-FAKE(I)
    MOVE L-PATTERN TO HF-PATTERN(I)
    MOVE L-SEQUENCE TO HF-SEQUENCE(I)
    MOVE "N" TO HF-USED(I)
    MOVE 200 TO HF-STATUS(I)
    IF L-STATUS NOT = SPACES
        IF FUNCTION TEST-NUMVAL(L-STATUS) = 0
            COMPUTE HF-STATUS(I) = FUNCTION NUMVAL(L-STATUS)
        END-IF
    END-IF
    MOVE SPACES TO HF-BODY(I)
    IF WS-LEN > 0
        MOVE L-BODY(1:WS-LEN) TO HF-BODY(I)
        IF L-BODY(1:1) = "{" OR L-BODY(1:1) = "["
            MOVE 1 TO HF-HEADER-COUNT(I)
            MOVE "Content-Type" TO HF-HEADER-NAME(I, 1)
            MOVE "application/json" TO HF-HEADER-VALUE(I, 1)
        END-IF
    END-IF
    MOVE "Y" TO HF-RECORDING
    MOVE 0 TO RETURN-CODE
    GOBACK.
END PROGRAM HttpFakeAdd.


IDENTIFICATION DIVISION.
PROGRAM-ID. HttpFakeHeader.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "httpfake.cpy".
01 WS-AT                        PIC 9(4) COMP.
01 I                            PIC 9(4) COMP.
LINKAGE SECTION.
01 L-NAME                       PIC X ANY LENGTH.
01 L-VALUE                      PIC X ANY LENGTH.
PROCEDURE DIVISION USING L-NAME L-VALUE.
    *> A header for the fake (or sequence response) added last:
    *> Http::response($body, $status, ['X-Name' => 'value'])
    IF HF-FAKE-COUNT = 0
        GOBACK
    END-IF
    MOVE HF-FAKE-COUNT TO WS-AT
    PERFORM VARYING I FROM 1 BY 1 UNTIL I > HF-HEADER-COUNT(WS-AT)
        IF FUNCTION LOWER-CASE(HF-HEADER-NAME(WS-AT, I))
                = FUNCTION LOWER-CASE(L-NAME)
            EXIT PERFORM
        END-IF
    END-PERFORM
    IF I > HF-HEADER-COUNT(WS-AT)
        IF HF-HEADER-COUNT(WS-AT) >= 6
            DISPLAY "HttpFakeHeader: a fake can have 6 headers." UPON SYSERR
            MOVE 1 TO RETURN-CODE
            GOBACK
        END-IF
        ADD 1 TO HF-HEADER-COUNT(WS-AT)
        MOVE HF-HEADER-COUNT(WS-AT) TO I
    END-IF
    MOVE L-NAME TO HF-HEADER-NAME(WS-AT, I)
    MOVE L-VALUE TO HF-HEADER-VALUE(WS-AT, I)
    MOVE 0 TO RETURN-CODE
    GOBACK.
END PROGRAM HttpFakeHeader.


IDENTIFICATION DIVISION.
PROGRAM-ID. HttpPreventStrayRequests.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "httpfake.cpy".
PROCEDURE DIVISION.
    *> Http::preventStrayRequests(): a request no fake matches fails
    *> with "Attempted request to [url] without a matching fake."
    *> instead of going out
    MOVE "Y" TO HF-PREVENT-STRAY HF-RECORDING
    GOBACK.
END PROGRAM HttpPreventStrayRequests.


IDENTIFICATION DIVISION.
PROGRAM-ID. HttpFakeReset.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "httpfake.cpy".
PROCEDURE DIVISION.
    *> No fakes, nothing recorded: what a fresh app starts with. The
    *> test helper "It" calls this before every test.
    INITIALIZE HTTP-FAKES
    MOVE "N" TO HF-RECORDING HF-PREVENT-STRAY
    GOBACK.
END PROGRAM HttpFakeReset.
