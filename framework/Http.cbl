*> ===============================================================
*> Http.cbl: requests and responses.
*>   CaptureRequest   build HTTP-REQUEST from the CGI environment
*>   MakeRequest      build one by hand (used by tests)
*>   MakeJsonRequest  ...with a JSON body, as $this->postJson() sends
*>   FillRequest      what both do before PrepareRequest
*>   PrepareRequest   parse the query string and the body (a form, or
*>                    JSON), and honour a spoofed _method (PUT, ...)
*>   ParsePairs       a=1&b=2 -> inputs
*>   ParseJsonInput   {"a": 1, "b": "x"} -> inputs
*>   AddInput         one input, trimmed, flagged if it was cut off
*>   UrlDecode        %41+b -> "A b"
*>   RequestInput     $request->input('name')
*>   RequestHas       $request->has('name')
*>   RequestIsJson    $request->isJson(): the body is JSON
*>   RequestWantsJson $request->wantsJson(): Accept asks for JSON first
*>   RequestExpectsJson  $request->expectsJson(): wants JSON, or is
*>                    an XMLHttpRequest that takes anything
*>   RequestBearerToken  $request->bearerToken()
*>   AcceptedType     the type Accept prefers (highest q)
*>   RouteParam       $request->route('id')
*>   ResponseHeader   $response->header('X-Name', 'value')
*>   Respond          response('plain text')
*>   NoContent        response()->noContent(): 204
*>   Redirect         redirect('/path')
*>   RedirectBack     redirect()->back()
*>   RedirectIntended redirect()->intended('/dashboard')
*>   Abort            abort(404, 'message'): an error page, or
*>                    {"message": "..."} when errors are JSON
*>   StatusText       404 -> "Not Found"
*>   SendResponse     write the response as CGI output
*> ===============================================================

IDENTIFICATION DIVISION.
PROGRAM-ID. CaptureRequest.
ENVIRONMENT DIVISION.
CONFIGURATION SECTION.
SPECIAL-NAMES.
    CALL-CONVENTION 8 IS STATIC-LINK.
DATA DIVISION.
WORKING-STORAGE SECTION.
01 WS-CONTENT-LENGTH            PIC X(16).
01 WS-LENGTH                    PIC 9(9).
01 WS-QUERY                     PIC X(8192).
01 WS-COOKIES                   PIC X(16384).
01 WS-HEADER                    PIC X(4096).
*> read(0, ...): standard input, byte for byte
01 WS-STDIN                     USAGE BINARY-LONG VALUE 0.
01 WS-WANT                      USAGE BINARY-DOUBLE UNSIGNED.
01 WS-GOT                       USAGE BINARY-LONG.
01 WS-TOTAL                     PIC 9(9) COMP.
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
    *> What the body is and what the client wants back. Too long a
    *> header here only loses its tail, which says nothing these do.
    ACCEPT REQ-CONTENT-TYPE FROM ENVIRONMENT "CONTENT_TYPE"
        ON EXCEPTION MOVE SPACES TO REQ-CONTENT-TYPE
    END-ACCEPT
    ACCEPT REQ-ACCEPT FROM ENVIRONMENT "HTTP_ACCEPT"
        ON EXCEPTION MOVE SPACES TO REQ-ACCEPT
    END-ACCEPT
    ACCEPT REQ-REQUESTED-WITH FROM ENVIRONMENT "HTTP_X_REQUESTED_WITH"
        ON EXCEPTION MOVE SPACES TO REQ-REQUESTED-WITH
    END-ACCEPT
    *> An API token must arrive whole, or not at all
    ACCEPT WS-HEADER FROM ENVIRONMENT "HTTP_AUTHORIZATION"
        ON EXCEPTION MOVE SPACES TO WS-HEADER
    END-ACCEPT
    IF FUNCTION LENGTH(FUNCTION TRIM(WS-HEADER TRAILING))
            > LENGTH OF REQ-AUTHORIZATION
        MOVE "H" TO REQ-TOO-LARGE
    ELSE
        MOVE WS-HEADER TO REQ-AUTHORIZATION
    END-IF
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
            PERFORM READ-BODY
        END-IF
    END-IF
    CALL "PrepareRequest" USING HTTP-REQUEST
    GOBACK.

READ-BODY.
    *> The body arrives on standard input: CONTENT_LENGTH bytes, read
    *> as they are with C's read(). ACCEPT would stop at the first line
    *> break, and a JSON body may have many.
    MOVE 0 TO WS-TOTAL
    PERFORM UNTIL WS-TOTAL >= WS-LENGTH
        COMPUTE WS-WANT = WS-LENGTH - WS-TOTAL
        CALL STATIC-LINK "read" USING
            BY VALUE WS-STDIN
            BY REFERENCE REQ-BODY(WS-TOTAL + 1:)
            BY VALUE WS-WANT
            RETURNING WS-GOT
        IF WS-GOT <= 0
            EXIT PERFORM
        END-IF
        ADD WS-GOT TO WS-TOTAL
    END-PERFORM.
END PROGRAM CaptureRequest.


IDENTIFICATION DIVISION.
PROGRAM-ID. MakeRequest.
DATA DIVISION.
LINKAGE SECTION.
COPY "request.cpy".
01 L-METHOD                     PIC X ANY LENGTH.
01 L-URI                        PIC X ANY LENGTH.
01 L-BODY                       PIC X ANY LENGTH.
PROCEDURE DIVISION USING HTTP-REQUEST L-METHOD L-URI L-BODY.
    *> A request as a browser's form would send it
    CALL "FillRequest" USING HTTP-REQUEST L-METHOD L-URI L-BODY
    CALL "PrepareRequest" USING HTTP-REQUEST
    GOBACK.
END PROGRAM MakeRequest.


IDENTIFICATION DIVISION.
PROGRAM-ID. MakeJsonRequest.
DATA DIVISION.
LINKAGE SECTION.
COPY "request.cpy".
01 L-METHOD                     PIC X ANY LENGTH.
01 L-URI                        PIC X ANY LENGTH.
01 L-BODY                       PIC X ANY LENGTH.
PROCEDURE DIVISION USING HTTP-REQUEST L-METHOD L-URI L-BODY.
    *> $this->postJson(): a JSON body, and JSON wanted back
    CALL "FillRequest" USING HTTP-REQUEST L-METHOD L-URI L-BODY
    MOVE "application/json" TO REQ-CONTENT-TYPE REQ-ACCEPT
    CALL "PrepareRequest" USING HTTP-REQUEST
    GOBACK.
END PROGRAM MakeJsonRequest.


IDENTIFICATION DIVISION.
PROGRAM-ID. FillRequest.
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
    *> The method, the path, the query string and the body; headers
    *> can be set after this, before PrepareRequest reads the body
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
    GOBACK.
END PROGRAM FillRequest.


IDENTIFICATION DIVISION.
PROGRAM-ID. PrepareRequest.
DATA DIVISION.
WORKING-STORAGE SECTION.
01 WS-SPOOFED                   PIC X(256).
01 WS-IS-JSON                   PIC X.
LINKAGE SECTION.
COPY "request.cpy".
PROCEDURE DIVISION USING HTTP-REQUEST.
    MOVE FUNCTION UPPER-CASE(REQ-METHOD) TO REQ-METHOD
    IF REQ-PATH = SPACES
        MOVE "/" TO REQ-PATH
    END-IF
    *> The query string first, then the body, which wins a name both
    *> have, as in $request->input()
    MOVE 0 TO REQ-INPUT-COUNT
    IF REQ-QUERY NOT = SPACES
        CALL "ParsePairs" USING HTTP-REQUEST REQ-QUERY
    END-IF
    IF REQ-BODY NOT = SPACES
        CALL "RequestIsJson" USING HTTP-REQUEST WS-IS-JSON
        IF WS-IS-JSON = "Y"
            CALL "ParseJsonInput" USING HTTP-REQUEST
        ELSE
            CALL "ParsePairs" USING HTTP-REQUEST REQ-BODY
        END-IF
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
    CALL "AddInput" USING HTTP-REQUEST WS-KEY WS-VAL "string".
END PROGRAM ParsePairs.


IDENTIFICATION DIVISION.
PROGRAM-ID. ParseJsonInput.
DATA DIVISION.
WORKING-STORAGE SECTION.
01 WS-INDEX                     PIC 9(9).
01 WS-KEY                       PIC X(256).
01 WS-VAL                       PIC X(8192).
01 WS-TYPE                      PIC X(7).
LINKAGE SECTION.
COPY "request.cpy".
PROCEDURE DIVISION USING HTTP-REQUEST.
    *> $request->json(): each member of a JSON object body is an
    *> input, as a form field would be. Broken JSON, or JSON that is
    *> not an object, gives no input at all, as json_decode() gives
    *> Laravel nothing. Nested objects and arrays stay JSON text, for
    *> JsonGet.
    CALL "JsonValid" USING REQ-BODY
    IF RETURN-CODE NOT = 0
        MOVE 0 TO RETURN-CODE
        GOBACK
    END-IF
    CALL "JsonType" USING REQ-BODY " " WS-TYPE
    IF WS-TYPE NOT = "object"
        MOVE 0 TO RETURN-CODE
        GOBACK
    END-IF
    PERFORM VARYING WS-INDEX FROM 1 BY 1 UNTIL REQ-TOO-LARGE = "Y"
        CALL "JsonMember" USING REQ-BODY " " WS-INDEX WS-KEY WS-VAL
            WS-TYPE
        IF RETURN-CODE = 1
            EXIT PERFORM
        END-IF
        IF WS-INDEX > 32
            *> As with a form: more fields than fit is a 413
            MOVE "Y" TO REQ-TOO-LARGE
            EXIT PERFORM
        END-IF
        *> true and false read as a checkbox's "1" and "0", which is
        *> what the boolean rule and the controllers look for
        IF WS-TYPE = "boolean"
            IF WS-VAL = "true"
                MOVE "1" TO WS-VAL
            ELSE
                MOVE "0" TO WS-VAL
            END-IF
        END-IF
        CALL "AddInput" USING HTTP-REQUEST WS-KEY WS-VAL WS-TYPE
    END-PERFORM
    MOVE 0 TO RETURN-CODE
    GOBACK.
END PROGRAM ParseJsonInput.


IDENTIFICATION DIVISION.
PROGRAM-ID. AddInput.
DATA DIVISION.
WORKING-STORAGE SECTION.
01 WS-VAL                       PIC X(8192).
01 WS-VAL-LEN                   PIC 9(8) COMP.
01 I                            PIC 9(4) COMP.
LINKAGE SECTION.
COPY "request.cpy".
01 L-KEY                        PIC X ANY LENGTH.
01 L-VALUE                      PIC X ANY LENGTH.
01 L-TYPE                       PIC X ANY LENGTH.
PROCEDURE DIVISION USING HTTP-REQUEST L-KEY L-VALUE L-TYPE.
    *> A name longer than REQ-INPUT-KEY would be cut down and could
    *> then pass for a shorter field: no form of ours sends one
    IF FUNCTION LENGTH(FUNCTION TRIM(L-KEY TRAILING))
            > LENGTH OF REQ-INPUT-KEY(1)
        GOBACK
    END-IF
    MOVE L-VALUE TO WS-VAL
    *> TrimStrings: surrounding whitespace never reaches the app
    IF L-TYPE = "string"
        MOVE FUNCTION TRIM(WS-VAL) TO WS-VAL
    END-IF
    MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-VAL TRAILING)) TO WS-VAL-LEN
    *> A repeated name keeps its last value, as in PHP. That is what
    *> makes a hidden "0" before a checkbox's "1" work.
    PERFORM VARYING I FROM 1 BY 1 UNTIL I > REQ-INPUT-COUNT
        IF REQ-INPUT-KEY(I) = L-KEY
            EXIT PERFORM
        END-IF
    END-PERFORM
    IF I > REQ-INPUT-COUNT
        IF REQ-INPUT-COUNT >= 32
            *> More fields than we can hold: refuse the request (413)
            *> rather than quietly drop some of them
            MOVE "Y" TO REQ-TOO-LARGE
            GOBACK
        END-IF
        ADD 1 TO REQ-INPUT-COUNT
        MOVE REQ-INPUT-COUNT TO I
        MOVE L-KEY TO REQ-INPUT-KEY(I)
    END-IF
    MOVE WS-VAL TO REQ-INPUT-VAL(I)
    MOVE L-TYPE TO REQ-INPUT-TYPE(I)
    *> COBOL would cut the value off without a word; remember that it did
    IF WS-VAL-LEN > LENGTH OF REQ-INPUT-VAL(1)
        MOVE "Y" TO REQ-INPUT-CUT(I)
    ELSE
        MOVE "N" TO REQ-INPUT-CUT(I)
    END-IF
    GOBACK.
END PROGRAM AddInput.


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
PROGRAM-ID. RequestHas.
DATA DIVISION.
WORKING-STORAGE SECTION.
01 I                            PIC 9(4) COMP.
LINKAGE SECTION.
COPY "request.cpy".
01 L-KEY                        PIC X ANY LENGTH.
01 L-RESULT                     PIC X.
PROCEDURE DIVISION USING HTTP-REQUEST L-KEY L-RESULT.
    *> "Y" if the request has the field at all, even empty or null:
    *> a PATCH changes only the fields it sends
    MOVE "N" TO L-RESULT
    PERFORM VARYING I FROM 1 BY 1 UNTIL I > REQ-INPUT-COUNT
        IF REQ-INPUT-KEY(I) = L-KEY
            MOVE "Y" TO L-RESULT
            EXIT PERFORM
        END-IF
    END-PERFORM
    GOBACK.
END PROGRAM RequestHas.


IDENTIFICATION DIVISION.
PROGRAM-ID. RequestIsJson.
DATA DIVISION.
WORKING-STORAGE SECTION.
01 WS-TYPE                      PIC X(128).
01 WS-COUNT                     PIC 9(4) COMP.
LINKAGE SECTION.
COPY "request.cpy".
01 L-RESULT                     PIC X.
PROCEDURE DIVISION USING HTTP-REQUEST L-RESULT.
    *> application/json, application/vnd.api+json; charset=utf-8, ...
    MOVE FUNCTION LOWER-CASE(REQ-CONTENT-TYPE) TO WS-TYPE
    MOVE 0 TO WS-COUNT
    INSPECT WS-TYPE TALLYING WS-COUNT FOR ALL "/json" ALL "+json"
    IF WS-COUNT > 0
        MOVE "Y" TO L-RESULT
    ELSE
        MOVE "N" TO L-RESULT
    END-IF
    GOBACK.
END PROGRAM RequestIsJson.


IDENTIFICATION DIVISION.
PROGRAM-ID. RequestWantsJson.
DATA DIVISION.
WORKING-STORAGE SECTION.
01 WS-TYPE                      PIC X(256).
01 WS-COUNT                     PIC 9(4) COMP.
LINKAGE SECTION.
COPY "request.cpy".
01 L-RESULT                     PIC X.
PROCEDURE DIVISION USING HTTP-REQUEST L-RESULT.
    *> The type Accept likes best is JSON
    CALL "AcceptedType" USING HTTP-REQUEST WS-TYPE
    MOVE 0 TO WS-COUNT
    INSPECT WS-TYPE TALLYING WS-COUNT FOR ALL "/json" ALL "+json"
    IF WS-COUNT > 0
        MOVE "Y" TO L-RESULT
    ELSE
        MOVE "N" TO L-RESULT
    END-IF
    GOBACK.
END PROGRAM RequestWantsJson.


IDENTIFICATION DIVISION.
PROGRAM-ID. RequestExpectsJson.
DATA DIVISION.
WORKING-STORAGE SECTION.
01 WS-TYPE                      PIC X(256).
LINKAGE SECTION.
COPY "request.cpy".
01 L-RESULT                     PIC X.
PROCEDURE DIVISION USING HTTP-REQUEST L-RESULT.
    *> Laravel's test for answering an error in JSON: the client
    *> wants JSON, or it is a script's XMLHttpRequest that will take
    *> anything (fetch() sends neither header, so ask for JSON)
    CALL "RequestWantsJson" USING HTTP-REQUEST L-RESULT
    IF L-RESULT = "Y"
        GOBACK
    END-IF
    IF REQ-REQUESTED-WITH = "XMLHttpRequest"
        CALL "AcceptedType" USING HTTP-REQUEST WS-TYPE
        IF WS-TYPE = SPACES OR WS-TYPE = "*/*" OR WS-TYPE = "*"
            MOVE "Y" TO L-RESULT
        END-IF
    END-IF
    GOBACK.
END PROGRAM RequestExpectsJson.


IDENTIFICATION DIVISION.
PROGRAM-ID. AcceptedType.
DATA DIVISION.
WORKING-STORAGE SECTION.
01 WS-LEN                       PIC 9(4) COMP.
01 WS-PTR                       PIC 9(4) COMP.
01 WS-ITEM                      PIC X(256).
01 WS-ITEM-LEN                  PIC 9(4) COMP.
01 WS-ITEM-PTR                  PIC 9(4) COMP.
01 WS-ITEM-TYPE                 PIC X(256).
01 WS-PARAM                     PIC X(256).
01 WS-Q-TEXT                    PIC X(32).
01 WS-Q                         PIC 9V999.
01 WS-BEST-Q                    PIC 9V999.
01 WS-FOUND                     PIC X.
LINKAGE SECTION.
COPY "request.cpy".
01 L-TYPE                       PIC X ANY LENGTH.
PROCEDURE DIVISION USING HTTP-REQUEST L-TYPE.
    *> "text/html;q=0.9, application/json" -> application/json: the
    *> highest q, the first of equals, in lower case. Spaces when
    *> there is no Accept header.
    MOVE SPACES TO L-TYPE
    IF REQ-ACCEPT = SPACES
        GOBACK
    END-IF
    MOVE "N" TO WS-FOUND
    MOVE 0 TO WS-BEST-Q
    MOVE FUNCTION LENGTH(FUNCTION TRIM(REQ-ACCEPT TRAILING)) TO WS-LEN
    MOVE 1 TO WS-PTR
    PERFORM UNTIL WS-PTR > WS-LEN
        MOVE SPACES TO WS-ITEM
        UNSTRING REQ-ACCEPT(1:WS-LEN) DELIMITED BY ","
            INTO WS-ITEM
            WITH POINTER WS-PTR
        END-UNSTRING
        IF WS-ITEM = SPACES
            EXIT PERFORM CYCLE
        END-IF
        *> The type, then its parameters, one ";" at a time
        MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-ITEM TRAILING))
            TO WS-ITEM-LEN
        MOVE SPACES TO WS-ITEM-TYPE
        MOVE 1 TO WS-ITEM-PTR
        UNSTRING WS-ITEM(1:WS-ITEM-LEN) DELIMITED BY ";"
            INTO WS-ITEM-TYPE
            WITH POINTER WS-ITEM-PTR
        END-UNSTRING
        MOVE FUNCTION LOWER-CASE(FUNCTION TRIM(WS-ITEM-TYPE))
            TO WS-ITEM-TYPE
        IF WS-ITEM-TYPE = SPACES
            EXIT PERFORM CYCLE
        END-IF
        MOVE 1 TO WS-Q
        PERFORM UNTIL WS-ITEM-PTR > WS-ITEM-LEN
            MOVE SPACES TO WS-PARAM
            UNSTRING WS-ITEM(1:WS-ITEM-LEN) DELIMITED BY ";"
                INTO WS-PARAM
                WITH POINTER WS-ITEM-PTR
            END-UNSTRING
            PERFORM READ-Q
        END-PERFORM
        IF WS-FOUND = "N" OR WS-Q > WS-BEST-Q
            MOVE "Y" TO WS-FOUND
            MOVE WS-Q TO WS-BEST-Q
            MOVE WS-ITEM-TYPE TO L-TYPE
        END-IF
    END-PERFORM
    GOBACK.

READ-Q.
    *> "q=0.5" (1 without one; anything that isn't 0 to 1 is ignored)
    MOVE FUNCTION LOWER-CASE(FUNCTION TRIM(WS-PARAM)) TO WS-PARAM
    IF WS-PARAM(1:2) NOT = "q="
        EXIT PARAGRAPH
    END-IF
    MOVE WS-PARAM(3:) TO WS-Q-TEXT
    IF WS-Q-TEXT NOT = SPACES
        IF FUNCTION TEST-NUMVAL(WS-Q-TEXT) = 0
            IF FUNCTION NUMVAL(WS-Q-TEXT) >= 0
               AND FUNCTION NUMVAL(WS-Q-TEXT) <= 1
                COMPUTE WS-Q = FUNCTION NUMVAL(WS-Q-TEXT)
            END-IF
        END-IF
    END-IF.
END PROGRAM AcceptedType.


IDENTIFICATION DIVISION.
PROGRAM-ID. RequestBearerToken.
DATA DIVISION.
WORKING-STORAGE SECTION.
01 WS-LEN                       PIC 9(4) COMP.
01 WS-AT                        PIC 9(4) COMP.
01 I                            PIC 9(4) COMP.
01 WS-TOKEN                     PIC X(512).
LINKAGE SECTION.
COPY "request.cpy".
01 L-TOKEN                      PIC X ANY LENGTH.
PROCEDURE DIVISION USING HTTP-REQUEST L-TOKEN.
    *> Authorization: Bearer <token> -> <token>, up to a comma, as
    *> Laravel reads it. Spaces if there is none.
    MOVE SPACES TO L-TOKEN WS-TOKEN
    MOVE FUNCTION LENGTH(FUNCTION TRIM(REQ-AUTHORIZATION TRAILING))
        TO WS-LEN
    IF REQ-AUTHORIZATION = SPACES OR WS-LEN < 8
        GOBACK
    END-IF
    *> The last "Bearer " in the header
    MOVE 0 TO WS-AT
    PERFORM VARYING I FROM 1 BY 1 UNTIL I + 6 > WS-LEN
        IF REQ-AUTHORIZATION(I:7) = "Bearer "
            MOVE I TO WS-AT
        END-IF
    END-PERFORM
    IF WS-AT = 0 OR WS-AT + 7 > WS-LEN
        GOBACK
    END-IF
    MOVE REQ-AUTHORIZATION(WS-AT + 7:) TO WS-TOKEN
    UNSTRING WS-TOKEN DELIMITED BY "," INTO L-TOKEN
    END-UNSTRING
    GOBACK.
END PROGRAM RequestBearerToken.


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
PROGRAM-ID. NoContent.
DATA DIVISION.
LINKAGE SECTION.
COPY "response.cpy".
PROCEDURE DIVISION USING HTTP-RESPONSE.
    *> response()->noContent(): 204, no body, and so no Content-Type
    MOVE 204 TO RES-STATUS
    MOVE 0 TO RES-BODY-LEN
    INITIALIZE RES-JSON
    GOBACK.
END PROGRAM NoContent.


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
    *> A 500 stands in for an exception Laravel's handler would
    *> report: it goes in the log, as report() would write it
    IF WS-STATUS = "500"
        CALL "LogError" USING WS-MESSAGE
    END-IF
    *> An API client gets {"message": "Not Found"}, as Laravel renders
    *> an exception for a request that expects JSON
    IF RES-ERRORS-AS-JSON
        CALL "JsonResponse" USING HTTP-RESPONSE WS-STATUS
        CALL "JsonObject" USING HTTP-RESPONSE " "
        CALL "JsonString" USING HTTP-RESPONSE "message" WS-MESSAGE
        CALL "JsonEnd" USING HTTP-RESPONSE
        MOVE 0 TO RETURN-CODE
        GOBACK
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
    *> An error page replaces whatever was there, a JSON body included
    INITIALIZE RES-JSON
    CALL "View" USING WS-VIEW VIEW-DATA HTTP-RESPONSE
    CALL "ResponseHeader" USING HTTP-RESPONSE
        "Content-Type" "text/html; charset=utf-8"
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
        WHEN 401 MOVE "Unauthorized" TO L-TEXT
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
