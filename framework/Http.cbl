*> ===============================================================
*> Http.cbl: requests and responses.
*>   CaptureRequest   build HTTP-REQUEST from the CGI environment
*>   MakeRequest      build one by hand (used by tests)
*>   PrepareRequest   parse the query string and form body, and
*>                    honour a spoofed _method (PUT, PATCH, DELETE)
*>   ParsePairs       a=1&b=2 -> inputs
*>   UrlDecode        %41+b -> "A b"
*>   RequestInput     $request->input('name')
*>   RouteParam       $request->route('id')
*>   ResponseHeader   $response->header('X-Name', 'value')
*>   Respond          response('plain text')
*>   Redirect         redirect('/path')
*>   RedirectBack     redirect()->back()
*>   RedirectIntended redirect()->intended('/dashboard')
*>   Abort            abort(404, 'message')
*>   StatusText       404 -> "Not Found"
*>   SendResponse     write the response as CGI output
*> ===============================================================

IDENTIFICATION DIVISION.
PROGRAM-ID. CaptureRequest.
DATA DIVISION.
WORKING-STORAGE SECTION.
01 WS-CONTENT-LENGTH            PIC X(16).
01 WS-LENGTH                    PIC 9(9).
01 WS-QUERY                     PIC X(8192).
01 WS-COOKIES                   PIC X(16384).
LINKAGE SECTION.
COPY "request.cpy".
PROCEDURE DIVISION USING HTTP-REQUEST.
    INITIALIZE HTTP-REQUEST
    ACCEPT REQ-METHOD FROM ENVIRONMENT "REQUEST_METHOD"
        ON EXCEPTION MOVE "GET" TO REQ-METHOD
    END-ACCEPT
    *> The web server has already percent-decoded PATH_INFO
    ACCEPT REQ-PATH FROM ENVIRONMENT "PATH_INFO"
        ON EXCEPTION MOVE "/" TO REQ-PATH
    END-ACCEPT
    ACCEPT WS-QUERY FROM ENVIRONMENT "QUERY_STRING"
        ON EXCEPTION MOVE SPACES TO WS-QUERY
    END-ACCEPT
    IF FUNCTION LENGTH(FUNCTION TRIM(WS-QUERY TRAILING))
            > LENGTH OF REQ-QUERY
        MOVE "Y" TO REQ-TOO-LARGE
    ELSE
        MOVE WS-QUERY TO REQ-QUERY
    END-IF
    *> Request headers arrive as HTTP_* variables
    ACCEPT WS-COOKIES FROM ENVIRONMENT "HTTP_COOKIE"
        ON EXCEPTION MOVE SPACES TO WS-COOKIES
    END-ACCEPT
    IF FUNCTION LENGTH(FUNCTION TRIM(WS-COOKIES TRAILING))
            > LENGTH OF REQ-COOKIES
        MOVE "H" TO REQ-TOO-LARGE
    ELSE
        MOVE WS-COOKIES TO REQ-COOKIES
    END-IF
    ACCEPT REQ-CSRF-HEADER FROM ENVIRONMENT "HTTP_X_CSRF_TOKEN"
        ON EXCEPTION MOVE SPACES TO REQ-CSRF-HEADER
    END-ACCEPT
    ACCEPT REQ-IP FROM ENVIRONMENT "REMOTE_ADDR"
        ON EXCEPTION MOVE SPACES TO REQ-IP
    END-ACCEPT
    ACCEPT WS-CONTENT-LENGTH FROM ENVIRONMENT "CONTENT_LENGTH"
        ON EXCEPTION MOVE SPACES TO WS-CONTENT-LENGTH
    END-ACCEPT
    MOVE 0 TO WS-LENGTH
    IF WS-CONTENT-LENGTH NOT = SPACES
        IF FUNCTION TEST-NUMVAL(WS-CONTENT-LENGTH) = 0
            MOVE FUNCTION NUMVAL(WS-CONTENT-LENGTH) TO WS-LENGTH
        END-IF
    END-IF
    IF WS-LENGTH > LENGTH OF REQ-BODY
        MOVE "Y" TO REQ-TOO-LARGE
    ELSE
        IF WS-LENGTH > 0
            *> The form body arrives on standard input
            ACCEPT REQ-BODY
        END-IF
    END-IF
    CALL "PrepareRequest" USING HTTP-REQUEST
    GOBACK.
END PROGRAM CaptureRequest.


IDENTIFICATION DIVISION.
PROGRAM-ID. MakeRequest.
DATA DIVISION.
WORKING-STORAGE SECTION.
01 WS-QMARK                     PIC 9(8) COMP.
01 WS-URI-LEN                   PIC 9(8) COMP.
LINKAGE SECTION.
COPY "request.cpy".
01 L-METHOD                     PIC X ANY LENGTH.
01 L-URI                        PIC X ANY LENGTH.
01 L-BODY                       PIC X ANY LENGTH.
PROCEDURE DIVISION USING HTTP-REQUEST L-METHOD L-URI L-BODY.
    INITIALIZE HTTP-REQUEST
    MOVE L-METHOD TO REQ-METHOD
    *> Laravel's test requests come from 127.0.0.1 too
    MOVE "127.0.0.1" TO REQ-IP
    MOVE FUNCTION LENGTH(L-URI) TO WS-URI-LEN
    MOVE 0 TO WS-QMARK
    INSPECT L-URI TALLYING WS-QMARK FOR CHARACTERS BEFORE INITIAL "?"
    IF WS-QMARK < WS-URI-LEN
        IF WS-QMARK > 0
            MOVE L-URI(1:WS-QMARK) TO REQ-PATH
        END-IF
        IF WS-QMARK + 2 <= WS-URI-LEN
            MOVE L-URI(WS-QMARK + 2:) TO REQ-QUERY
        END-IF
    ELSE
        MOVE L-URI TO REQ-PATH
    END-IF
    IF FUNCTION LENGTH(FUNCTION TRIM(L-BODY TRAILING))
            > LENGTH OF REQ-BODY
        MOVE "Y" TO REQ-TOO-LARGE
    ELSE
        MOVE L-BODY TO REQ-BODY
    END-IF
    CALL "PrepareRequest" USING HTTP-REQUEST
    GOBACK.
END PROGRAM MakeRequest.


IDENTIFICATION DIVISION.
PROGRAM-ID. PrepareRequest.
DATA DIVISION.
WORKING-STORAGE SECTION.
01 WS-SPOOFED                   PIC X(256).
LINKAGE SECTION.
COPY "request.cpy".
PROCEDURE DIVISION USING HTTP-REQUEST.
    MOVE FUNCTION UPPER-CASE(REQ-METHOD) TO REQ-METHOD
    IF REQ-PATH = SPACES
        MOVE "/" TO REQ-PATH
    END-IF
    MOVE 0 TO REQ-INPUT-COUNT
    IF REQ-QUERY NOT = SPACES
        CALL "ParsePairs" USING HTTP-REQUEST REQ-QUERY
    END-IF
    IF REQ-BODY NOT = SPACES
        CALL "ParsePairs" USING HTTP-REQUEST REQ-BODY
    END-IF
    *> HTML forms can only GET or POST. @method('PUT') adds a hidden
    *> _method field, and a POST carrying one is routed as that method.
    IF REQ-METHOD = "POST"
        CALL "RequestInput" USING HTTP-REQUEST "_method" WS-SPOOFED
        MOVE FUNCTION UPPER-CASE(WS-SPOOFED) TO WS-SPOOFED
        IF WS-SPOOFED = "PUT" OR WS-SPOOFED = "PATCH"
                              OR WS-SPOOFED = "DELETE"
            MOVE WS-SPOOFED TO REQ-METHOD
        END-IF
    END-IF
    GOBACK.
END PROGRAM PrepareRequest.


IDENTIFICATION DIVISION.
PROGRAM-ID. ParsePairs.
DATA DIVISION.
WORKING-STORAGE SECTION.
01 WS-LEN                       PIC 9(8) COMP.
01 WS-PTR                       PIC 9(8) COMP.
01 WS-PAIR                      PIC X(8192).
01 WS-EQ                        PIC 9(8) COMP.
01 WS-KEY                       PIC X(256).
01 WS-VAL                       PIC X(8192).
01 WS-VAL-LEN                   PIC 9(8) COMP.
01 I                            PIC 9(4) COMP.
LINKAGE SECTION.
COPY "request.cpy".
01 L-DATA                       PIC X ANY LENGTH.
PROCEDURE DIVISION USING HTTP-REQUEST L-DATA.
    MOVE FUNCTION LENGTH(FUNCTION TRIM(L-DATA TRAILING)) TO WS-LEN
    MOVE 1 TO WS-PTR
    PERFORM UNTIL WS-PTR > WS-LEN
        MOVE SPACES TO WS-PAIR
        UNSTRING L-DATA(1:WS-LEN) DELIMITED BY "&"
            INTO WS-PAIR
            WITH POINTER WS-PTR
        END-UNSTRING
        IF WS-PAIR NOT = SPACES
            PERFORM ADD-PAIR
        END-IF
    END-PERFORM
    GOBACK.

ADD-PAIR.
    MOVE SPACES TO WS-KEY WS-VAL
    MOVE 0 TO WS-EQ
    INSPECT WS-PAIR TALLYING WS-EQ FOR CHARACTERS BEFORE INITIAL "="
    IF WS-EQ >= LENGTH OF WS-PAIR
        MOVE WS-PAIR TO WS-KEY
    ELSE
        IF WS-EQ > 0
            MOVE WS-PAIR(1:WS-EQ) TO WS-KEY
        END-IF
        IF WS-EQ + 2 <= LENGTH OF WS-PAIR
            MOVE WS-PAIR(WS-EQ + 2:) TO WS-VAL
        END-IF
    END-IF
    IF WS-KEY = SPACES
        EXIT PARAGRAPH
    END-IF
    CALL "UrlDecode" USING WS-KEY
    CALL "UrlDecode" USING WS-VAL
    *> A name longer than REQ-INPUT-KEY would be cut down and could
    *> then pass for a shorter field: no form of ours sends one
    IF FUNCTION LENGTH(FUNCTION TRIM(WS-KEY TRAILING))
            > LENGTH OF REQ-INPUT-KEY(1)
        EXIT PARAGRAPH
    END-IF
    *> TrimStrings: surrounding whitespace never reaches the app
    MOVE FUNCTION TRIM(WS-VAL) TO WS-VAL
    MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-VAL TRAILING)) TO WS-VAL-LEN
    *> A repeated name keeps its last value, as in PHP. That is what
    *> makes a hidden "0" before a checkbox's "1" work.
    PERFORM VARYING I FROM 1 BY 1 UNTIL I > REQ-INPUT-COUNT
        IF REQ-INPUT-KEY(I) = WS-KEY
            EXIT PERFORM
        END-IF
    END-PERFORM
    IF I > REQ-INPUT-COUNT
        IF REQ-INPUT-COUNT >= 32
            *> More fields than we can hold: refuse the request (413)
            *> rather than quietly drop some of them
            MOVE "Y" TO REQ-TOO-LARGE
            EXIT PARAGRAPH
        END-IF
        ADD 1 TO REQ-INPUT-COUNT
        MOVE REQ-INPUT-COUNT TO I
        MOVE WS-KEY TO REQ-INPUT-KEY(I)
    END-IF
    MOVE WS-VAL TO REQ-INPUT-VAL(I)
    *> COBOL would cut the value off without a word; remember that it did
    IF WS-VAL-LEN > LENGTH OF REQ-INPUT-VAL(1)
        MOVE "Y" TO REQ-INPUT-CUT(I)
    ELSE
        MOVE "N" TO REQ-INPUT-CUT(I)
    END-IF.
END PROGRAM ParsePairs.


IDENTIFICATION DIVISION.
PROGRAM-ID. UrlDecode.
DATA DIVISION.
WORKING-STORAGE SECTION.
01 WS-OUT                       PIC X(8192).
01 WS-LEN                       PIC 9(8) COMP.
01 I                            PIC 9(8) COMP.
01 O                            PIC 9(8) COMP.
01 WS-C                         PIC X.
01 WS-NIBBLE                    PIC S9(4) COMP.
01 WS-HI                        PIC S9(4) COMP.
01 WS-LO                        PIC S9(4) COMP.
LINKAGE SECTION.
01 L-TEXT                       PIC X ANY LENGTH.
PROCEDURE DIVISION USING L-TEXT.
    MOVE FUNCTION LENGTH(FUNCTION TRIM(L-TEXT TRAILING)) TO WS-LEN
    IF WS-LEN = 0
        GOBACK
    END-IF
    MOVE SPACES TO WS-OUT
    MOVE 1 TO I
    MOVE 0 TO O
    PERFORM UNTIL I > WS-LEN OR O >= LENGTH OF WS-OUT
        ADD 1 TO O
        EVALUATE TRUE
            WHEN L-TEXT(I:1) = "+"
                MOVE SPACE TO WS-OUT(O:1)
                ADD 1 TO I
            WHEN L-TEXT(I:1) = "%" AND I + 2 <= WS-LEN
                MOVE L-TEXT(I + 1:1) TO WS-C
                PERFORM HEX-VALUE
                MOVE WS-NIBBLE TO WS-HI
                MOVE L-TEXT(I + 2:1) TO WS-C
                PERFORM HEX-VALUE
                MOVE WS-NIBBLE TO WS-LO
                IF WS-HI >= 0 AND WS-LO >= 0
                    *> CHAR(n) is the n-th character, so byte b is CHAR(b + 1)
                    MOVE FUNCTION CHAR(WS-HI * 16 + WS-LO + 1)
                        TO WS-OUT(O:1)
                    ADD 3 TO I
                ELSE
                    MOVE "%" TO WS-OUT(O:1)
                    ADD 1 TO I
                END-IF
            WHEN OTHER
                MOVE L-TEXT(I:1) TO WS-OUT(O:1)
                ADD 1 TO I
        END-EVALUATE
    END-PERFORM
    MOVE WS-OUT TO L-TEXT
    GOBACK.

HEX-VALUE.
    EVALUATE TRUE
        WHEN WS-C >= "0" AND WS-C <= "9"
            COMPUTE WS-NIBBLE = FUNCTION ORD(WS-C) - FUNCTION ORD("0")
        WHEN WS-C >= "A" AND WS-C <= "F"
            COMPUTE WS-NIBBLE = FUNCTION ORD(WS-C) - FUNCTION ORD("A") + 10
        WHEN WS-C >= "a" AND WS-C <= "f"
            COMPUTE WS-NIBBLE = FUNCTION ORD(WS-C) - FUNCTION ORD("a") + 10
        WHEN OTHER
            MOVE -1 TO WS-NIBBLE
    END-EVALUATE.
END PROGRAM UrlDecode.


IDENTIFICATION DIVISION.
PROGRAM-ID. RequestInput.
DATA DIVISION.
WORKING-STORAGE SECTION.
01 I                            PIC 9(4) COMP.
LINKAGE SECTION.
COPY "request.cpy".
01 L-KEY                        PIC X ANY LENGTH.
01 L-VALUE                      PIC X ANY LENGTH.
PROCEDURE DIVISION USING HTTP-REQUEST L-KEY L-VALUE.
    MOVE SPACES TO L-VALUE
    PERFORM VARYING I FROM 1 BY 1 UNTIL I > REQ-INPUT-COUNT
        IF REQ-INPUT-KEY(I) = L-KEY
            MOVE REQ-INPUT-VAL(I) TO L-VALUE
            EXIT PERFORM
        END-IF
    END-PERFORM
    GOBACK.
END PROGRAM RequestInput.


IDENTIFICATION DIVISION.
PROGRAM-ID. RouteParam.
DATA DIVISION.
WORKING-STORAGE SECTION.
01 I                            PIC 9(4) COMP.
LINKAGE SECTION.
COPY "request.cpy".
01 L-KEY                        PIC X ANY LENGTH.
01 L-VALUE                      PIC X ANY LENGTH.
PROCEDURE DIVISION USING HTTP-REQUEST L-KEY L-VALUE.
    MOVE SPACES TO L-VALUE
    PERFORM VARYING I FROM 1 BY 1 UNTIL I > REQ-PARAM-COUNT
        IF REQ-PARAM-KEY(I) = L-KEY
            MOVE REQ-PARAM-VAL(I) TO L-VALUE
            EXIT PERFORM
        END-IF
    END-PERFORM
    GOBACK.
END PROGRAM RouteParam.


IDENTIFICATION DIVISION.
PROGRAM-ID. ResponseHeader.
DATA DIVISION.
WORKING-STORAGE SECTION.
01 I                            PIC 9(4) COMP.
01 WS-VALUE                     PIC X(256).
LINKAGE SECTION.
COPY "response.cpy".
01 L-NAME                       PIC X ANY LENGTH.
01 L-VALUE                      PIC X ANY LENGTH.
PROCEDURE DIVISION USING HTTP-RESPONSE L-NAME L-VALUE.
    *> A line break in a header value would let it forge more headers
    MOVE L-VALUE TO WS-VALUE
    INSPECT WS-VALUE REPLACING ALL X"0D" BY SPACE ALL X"0A" BY SPACE
    PERFORM VARYING I FROM 1 BY 1 UNTIL I > RES-HEADER-COUNT
        IF FUNCTION UPPER-CASE(RES-HEADER-NAME(I))
                = FUNCTION UPPER-CASE(L-NAME)
            MOVE WS-VALUE TO RES-HEADER-VALUE(I)
            GOBACK
        END-IF
    END-PERFORM
    IF RES-HEADER-COUNT < 16
        ADD 1 TO RES-HEADER-COUNT
        MOVE L-NAME TO RES-HEADER-NAME(RES-HEADER-COUNT)
        MOVE WS-VALUE TO RES-HEADER-VALUE(RES-HEADER-COUNT)
    END-IF
    GOBACK.
END PROGRAM ResponseHeader.


IDENTIFICATION DIVISION.
PROGRAM-ID. Respond.
DATA DIVISION.
WORKING-STORAGE SECTION.
01 WS-LEN                       PIC 9(8) COMP.
LINKAGE SECTION.
COPY "response.cpy".
01 L-TEXT                       PIC X ANY LENGTH.
PROCEDURE DIVISION USING HTTP-RESPONSE L-TEXT.
    MOVE FUNCTION LENGTH(FUNCTION TRIM(L-TEXT TRAILING)) TO WS-LEN
    IF WS-LEN > LENGTH OF RES-BODY
        MOVE LENGTH OF RES-BODY TO WS-LEN
    END-IF
    MOVE WS-LEN TO RES-BODY-LEN
    IF WS-LEN > 0
        MOVE L-TEXT(1:WS-LEN) TO RES-BODY(1:WS-LEN)
    END-IF
    CALL "ResponseHeader" USING HTTP-RESPONSE
        "Content-Type" "text/plain; charset=utf-8"
    GOBACK.
END PROGRAM Respond.


IDENTIFICATION DIVISION.
PROGRAM-ID. Redirect.
DATA DIVISION.
LINKAGE SECTION.
COPY "response.cpy".
01 L-URL                        PIC X ANY LENGTH.
PROCEDURE DIVISION USING HTTP-RESPONSE L-URL.
    MOVE 302 TO RES-STATUS
    MOVE 0 TO RES-BODY-LEN
    CALL "ResponseHeader" USING HTTP-RESPONSE "Location" L-URL
    GOBACK.
END PROGRAM Redirect.


IDENTIFICATION DIVISION.
PROGRAM-ID. RedirectBack.
DATA DIVISION.
WORKING-STORAGE SECTION.
01 WS-URL                       PIC X(256).
LINKAGE SECTION.
COPY "response.cpy".
PROCEDURE DIVISION USING HTTP-RESPONSE.
    *> Back to the last page the session saw (StartSession remembers
    *> every GET). Only ever a path on this site: "//host" would leave it.
    CALL "SessionGet" USING "_previous.url" WS-URL
    IF WS-URL(1:1) NOT = "/" OR WS-URL(2:1) = "/" OR WS-URL(2:1) = "\"
        MOVE "/" TO WS-URL
    END-IF
    CALL "Redirect" USING HTTP-RESPONSE WS-URL
    GOBACK.
END PROGRAM RedirectBack.


IDENTIFICATION DIVISION.
PROGRAM-ID. RedirectIntended.
DATA DIVISION.
WORKING-STORAGE SECTION.
01 WS-URL                       PIC X(256).
LINKAGE SECTION.
COPY "response.cpy".
01 L-DEFAULT                    PIC X ANY LENGTH.
PROCEDURE DIVISION USING HTTP-RESPONSE L-DEFAULT.
    *> After login: the page the "auth" middleware turned the user
    *> away from, if there was one, else the default. Used once.
    CALL "SessionGet" USING "url.intended" WS-URL
    CALL "SessionForget" USING "url.intended"
    IF WS-URL(1:1) NOT = "/" OR WS-URL(2:1) = "/" OR WS-URL(2:1) = "\"
        MOVE L-DEFAULT TO WS-URL
    END-IF
    CALL "Redirect" USING HTTP-RESPONSE WS-URL
    GOBACK.
END PROGRAM RedirectIntended.


IDENTIFICATION DIVISION.
PROGRAM-ID. Abort.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "viewdata.cpy".
01 WS-STATUS                    PIC X(3).
01 WS-MESSAGE                   PIC X(256).
01 WS-VIEW                      PIC X(64).
01 WS-PATH                      PIC X(256).
01 WS-FILE-INFO                 PIC X(16).
LINKAGE SECTION.
COPY "response.cpy".
01 L-STATUS                     PIC X(3).
01 L-MESSAGE                    PIC X ANY LENGTH.
PROCEDURE DIVISION USING HTTP-RESPONSE L-STATUS L-MESSAGE.
    MOVE L-STATUS TO WS-STATUS
    MOVE FUNCTION NUMVAL(WS-STATUS) TO RES-STATUS
    MOVE L-MESSAGE TO WS-MESSAGE
    IF WS-MESSAGE = SPACES
        CALL "StatusText" USING RES-STATUS WS-MESSAGE
    END-IF
    INITIALIZE VIEW-DATA
    CALL "ViewSet" USING VIEW-DATA "status" WS-STATUS
    CALL "ViewSet" USING VIEW-DATA "message" WS-MESSAGE
    *> resources/views/errors/<status>.blade.html wins if it exists
    MOVE SPACES TO WS-PATH
    STRING "resources/views/errors/" WS-STATUS ".blade.html"
        DELIMITED BY SIZE INTO WS-PATH
    END-STRING
    CALL "CBL_CHECK_FILE_EXIST" USING WS-PATH WS-FILE-INFO
    IF RETURN-CODE = 0
        MOVE SPACES TO WS-VIEW
        STRING "errors." WS-STATUS DELIMITED BY SIZE INTO WS-VIEW
        END-STRING
    ELSE
        MOVE "errors.minimal" TO WS-VIEW
    END-IF
    CALL "View" USING WS-VIEW VIEW-DATA HTTP-RESPONSE
    MOVE 0 TO RETURN-CODE
    GOBACK.
END PROGRAM Abort.


IDENTIFICATION DIVISION.
PROGRAM-ID. StatusText.
DATA DIVISION.
LINKAGE SECTION.
01 L-STATUS                     PIC 9(3).
01 L-TEXT                       PIC X ANY LENGTH.
PROCEDURE DIVISION USING L-STATUS L-TEXT.
    EVALUATE L-STATUS
        WHEN 200 MOVE "OK" TO L-TEXT
        WHEN 201 MOVE "Created" TO L-TEXT
        WHEN 204 MOVE "No Content" TO L-TEXT
        WHEN 301 MOVE "Moved Permanently" TO L-TEXT
        WHEN 302 MOVE "Found" TO L-TEXT
        WHEN 303 MOVE "See Other" TO L-TEXT
        WHEN 400 MOVE "Bad Request" TO L-TEXT
        WHEN 403 MOVE "Forbidden" TO L-TEXT
        WHEN 404 MOVE "Not Found" TO L-TEXT
        WHEN 405 MOVE "Method Not Allowed" TO L-TEXT
        WHEN 413 MOVE "Content Too Large" TO L-TEXT
        WHEN 419 MOVE "Page Expired" TO L-TEXT
        WHEN 422 MOVE "Unprocessable Content" TO L-TEXT
        WHEN 429 MOVE "Too Many Requests" TO L-TEXT
        WHEN 431 MOVE "Request Header Fields Too Large" TO L-TEXT
        WHEN 500 MOVE "Internal Server Error" TO L-TEXT
        WHEN 503 MOVE "Service Unavailable" TO L-TEXT
        WHEN OTHER MOVE "Unknown Status" TO L-TEXT
    END-EVALUATE
    GOBACK.
END PROGRAM StatusText.


IDENTIFICATION DIVISION.
PROGRAM-ID. SendResponse.
DATA DIVISION.
WORKING-STORAGE SECTION.
01 WS-REASON                    PIC X(40).
01 I                            PIC 9(4) COMP.
LINKAGE SECTION.
COPY "response.cpy".
PROCEDURE DIVISION USING HTTP-RESPONSE.
    CALL "StatusText" USING RES-STATUS WS-REASON
    DISPLAY "Status: " RES-STATUS " " FUNCTION TRIM(WS-REASON)
    PERFORM VARYING I FROM 1 BY 1 UNTIL I > RES-HEADER-COUNT
        DISPLAY FUNCTION TRIM(RES-HEADER-NAME(I)) ": "
                FUNCTION TRIM(RES-HEADER-VALUE(I))
    END-PERFORM
    DISPLAY X"0A" WITH NO ADVANCING
    IF RES-BODY-LEN > 0
        DISPLAY RES-BODY(1:RES-BODY-LEN) WITH NO ADVANCING
    END-IF
    GOBACK.
END PROGRAM SendResponse.
