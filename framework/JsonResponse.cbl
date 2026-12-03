*> ===============================================================
*> JsonResponse.cbl: response()->json([...]), written a value at a
*> time, since COBOL has no arrays to hand over whole.
*>   JsonResponse  start one: the status, Content-Type: application/json
*>   JsonObject    open {   (the key it goes under, if inside an object)
*>   JsonArray     open [
*>   JsonEnd       close the last one opened
*>   JsonString    "key": "value"  (trailing spaces trimmed)
*>   JsonNumber    "key": 42       ("000000042" from a PIC 9 is 42 too)
*>   JsonBoolean   "key": true     (for "Y", "1" or "true"; else false)
*>   JsonNull      "key": null
*>   JsonFinish    the Kernel's check once the controller is done
*>
*>     CALL "JsonResponse" USING HTTP-RESPONSE "201"
*>     CALL "JsonObject" USING HTTP-RESPONSE " "
*>     CALL "JsonObject" USING HTTP-RESPONSE "data"
*>     CALL "JsonNumber" USING HTTP-RESPONSE "id" USER-ID
*>     CALL "JsonString" USING HTTP-RESPONSE "name" USER-NAME
*>     CALL "JsonEnd" USING HTTP-RESPONSE
*>     CALL "JsonEnd" USING HTTP-RESPONSE
*>   -> {"data":{"id":7,"name":"Ada"}}
*>
*> Commas come by themselves; inside an array the key is ignored.
*> Strings are encoded as PHP's json_encode() does by default, which
*> is what Laravel uses: "/" as "\/", and anything past ASCII as
*> \u00e9 escapes, so the body is plain ASCII. A byte that isn't
*> UTF-8 becomes \ufffd, where PHP would fail.
*>
*> A mistake (JsonEnd with nothing open, a value without a key in an
*> object, "abc" as a number, more than 64 KB, more than 32 levels,
*> or an object left open) is not sent half-done: the request answers
*> 500 with what went wrong.
*> ===============================================================

IDENTIFICATION DIVISION.
PROGRAM-ID. JsonResponse.
DATA DIVISION.
WORKING-STORAGE SECTION.
01 WS-STATUS                    PIC X(3).
LINKAGE SECTION.
COPY "response.cpy".
01 L-STATUS                     PIC X ANY LENGTH.
PROCEDURE DIVISION USING HTTP-RESPONSE L-STATUS.
    *> Anything written before (a page, another JSON body) is replaced
    MOVE L-STATUS TO WS-STATUS
    IF FUNCTION TEST-NUMVAL(WS-STATUS) = 0
        MOVE FUNCTION NUMVAL(WS-STATUS) TO RES-STATUS
    ELSE
        MOVE 200 TO RES-STATUS
    END-IF
    MOVE 0 TO RES-BODY-LEN
    INITIALIZE RES-JSON
    MOVE "Y" TO RES-JSON-STARTED
    CALL "ResponseHeader" USING HTTP-RESPONSE
        "Content-Type" "application/json"
    GOBACK.
END PROGRAM JsonResponse.


IDENTIFICATION DIVISION.
PROGRAM-ID. JsonObject.
DATA DIVISION.
LINKAGE SECTION.
COPY "response.cpy".
01 L-KEY                        PIC X ANY LENGTH.
PROCEDURE DIVISION USING HTTP-RESPONSE L-KEY.
    CALL "JsonWrite" USING HTTP-RESPONSE "object" L-KEY " "
    GOBACK.
END PROGRAM JsonObject.


IDENTIFICATION DIVISION.
PROGRAM-ID. JsonArray.
DATA DIVISION.
LINKAGE SECTION.
COPY "response.cpy".
01 L-KEY                        PIC X ANY LENGTH.
PROCEDURE DIVISION USING HTTP-RESPONSE L-KEY.
    CALL "JsonWrite" USING HTTP-RESPONSE "array" L-KEY " "
    GOBACK.
END PROGRAM JsonArray.


IDENTIFICATION DIVISION.
PROGRAM-ID. JsonEnd.
DATA DIVISION.
LINKAGE SECTION.
COPY "response.cpy".
PROCEDURE DIVISION USING HTTP-RESPONSE.
    CALL "JsonWrite" USING HTTP-RESPONSE "end" " " " "
    GOBACK.
END PROGRAM JsonEnd.


IDENTIFICATION DIVISION.
PROGRAM-ID. JsonString.
DATA DIVISION.
LINKAGE SECTION.
COPY "response.cpy".
01 L-KEY                        PIC X ANY LENGTH.
01 L-VALUE                      PIC X ANY LENGTH.
PROCEDURE DIVISION USING HTTP-RESPONSE L-KEY L-VALUE.
    CALL "JsonWrite" USING HTTP-RESPONSE "string" L-KEY L-VALUE
    GOBACK.
END PROGRAM JsonString.


IDENTIFICATION DIVISION.
PROGRAM-ID. JsonNumber.
DATA DIVISION.
LINKAGE SECTION.
COPY "response.cpy".
01 L-KEY                        PIC X ANY LENGTH.
01 L-VALUE                      PIC X ANY LENGTH.
PROCEDURE DIVISION USING HTTP-RESPONSE L-KEY L-VALUE.
    CALL "JsonWrite" USING HTTP-RESPONSE "number" L-KEY L-VALUE
    GOBACK.
END PROGRAM JsonNumber.


IDENTIFICATION DIVISION.
PROGRAM-ID. JsonBoolean.
DATA DIVISION.
LINKAGE SECTION.
COPY "response.cpy".
01 L-KEY                        PIC X ANY LENGTH.
01 L-VALUE                      PIC X ANY LENGTH.
PROCEDURE DIVISION USING HTTP-RESPONSE L-KEY L-VALUE.
    CALL "JsonWrite" USING HTTP-RESPONSE "boolean" L-KEY L-VALUE
    GOBACK.
END PROGRAM JsonBoolean.


IDENTIFICATION DIVISION.
PROGRAM-ID. JsonNull.
DATA DIVISION.
LINKAGE SECTION.
COPY "response.cpy".
01 L-KEY                        PIC X ANY LENGTH.
PROCEDURE DIVISION USING HTTP-RESPONSE L-KEY.
    CALL "JsonWrite" USING HTTP-RESPONSE "null" L-KEY " "
    GOBACK.
END PROGRAM JsonNull.


IDENTIFICATION DIVISION.
PROGRAM-ID. JsonFinish.
DATA DIVISION.
WORKING-STORAGE SECTION.
01 WS-MESSAGE                   PIC X(160).
LINKAGE SECTION.
COPY "response.cpy".
PROCEDURE DIVISION USING HTTP-RESPONSE.
    *> Called by the Kernel after the controller. A JSON body that is
    *> not whole is never sent: it becomes a 500 saying why.
    IF RES-JSON-STARTED = "Y" AND RES-JSON-ERROR = SPACES
                              AND RES-JSON-DEPTH > 0
        MOVE "The JSON response was not finished: an object or array is still open (a JsonEnd is missing)."
            TO RES-JSON-ERROR
    END-IF
    *> Even with no JsonResponse: writing without one is a mistake
    IF RES-JSON-ERROR NOT = SPACES
        MOVE RES-JSON-ERROR TO WS-MESSAGE
        CALL "Abort" USING HTTP-RESPONSE "500" WS-MESSAGE
        GOBACK
    END-IF
    IF RES-JSON-STARTED NOT = "Y"
        GOBACK
    END-IF
    IF RES-JSON-DONE NOT = "Y"
        *> Nothing was written: response()->json() with no data is []
        MOVE 2 TO RES-BODY-LEN
        MOVE "[]" TO RES-BODY(1:2)
        MOVE "Y" TO RES-JSON-DONE
    END-IF
    GOBACK.
END PROGRAM JsonFinish.


IDENTIFICATION DIVISION.
PROGRAM-ID. JsonWrite.
*> The writer behind the calls above. L-OP: object, array, end,
*> string, number, boolean or null.
DATA DIVISION.
WORKING-STORAGE SECTION.
01 WS-HEX-DIGITS                PIC X(16) VALUE "0123456789abcdef".
01 WS-LEN                       PIC 9(8) COMP.
01 I                            PIC 9(8) COMP.
01 J                            PIC 9(8) COMP.
01 WS-C                         PIC X.
01 WS-BYTE                      PIC 9(4) COMP.
01 WS-MORE                      PIC 9(4) COMP.
01 WS-LOW                       PIC 9(4) COMP.
01 WS-HIGH                      PIC 9(4) COMP.
01 WS-NEXT                      PIC 9(4) COMP.
01 WS-CODE-POINT                PIC 9(8) COMP.
01 WS-UNIT                      PIC 9(8) COMP.
01 WS-WELL-FORMED               PIC X.
*> One piece of output, appended to the body in one go
01 WS-OUT                       PIC X(16).
01 WS-OUT-LEN                   PIC 9(4) COMP.
*> JsonNumber: the value, cleaned up and checked
01 WS-NUMBER                    PIC X(64).
01 WS-NUMBER-LEN                PIC 9(4) COMP.
01 WS-CLEAN                     PIC X(64).
01 WS-CLEAN-LEN                 PIC 9(4) COMP.
01 WS-DIGITS                    PIC 9(4) COMP.
01 WS-NUMBER-OK                 PIC X.
01 WS-FLAG                      PIC X(8).
LINKAGE SECTION.
COPY "response.cpy".
01 L-OP                         PIC X ANY LENGTH.
01 L-KEY                        PIC X ANY LENGTH.
01 L-VALUE                      PIC X ANY LENGTH.
PROCEDURE DIVISION USING HTTP-RESPONSE L-OP L-KEY L-VALUE.
    *> After the first mistake nothing more is written: the response
    *> will be a 500 anyway
    IF RES-JSON-ERROR NOT = SPACES
        GOBACK
    END-IF
    IF RES-JSON-STARTED NOT = "Y"
        MOVE "Call JsonResponse before writing JSON." TO RES-JSON-ERROR
        GOBACK
    END-IF
    IF L-OP = "end"
        PERFORM CLOSE-LEVEL
        GOBACK
    END-IF
    PERFORM PLACE-VALUE
    IF RES-JSON-ERROR NOT = SPACES
        GOBACK
    END-IF
    EVALUATE L-OP
        WHEN "object"
        WHEN "array"
            PERFORM OPEN-LEVEL
        WHEN "string"
            PERFORM WRITE-STRING-VALUE
        WHEN "number"
            PERFORM WRITE-NUMBER
        WHEN "boolean"
            MOVE FUNCTION UPPER-CASE(FUNCTION TRIM(L-VALUE)) TO WS-FLAG
            IF WS-FLAG = "Y" OR WS-FLAG = "1" OR WS-FLAG = "TRUE"
                MOVE "true" TO WS-OUT
                MOVE 4 TO WS-OUT-LEN
            ELSE
                MOVE "false" TO WS-OUT
                MOVE 5 TO WS-OUT-LEN
            END-IF
            PERFORM APPEND-OUT
        WHEN OTHER
            MOVE "null" TO WS-OUT
            MOVE 4 TO WS-OUT-LEN
            PERFORM APPEND-OUT
    END-EVALUATE
    IF RES-JSON-DEPTH = 0 AND RES-JSON-ERROR = SPACES
        MOVE "Y" TO RES-JSON-DONE
    END-IF
    GOBACK.

PLACE-VALUE.
    *> Where the value goes: alone at the top, after a comma, after
    *> its key
    IF RES-JSON-DEPTH = 0
        IF RES-JSON-DONE = "Y"
            MOVE "A JSON response is one value: put several in a JsonObject or JsonArray."
                TO RES-JSON-ERROR
        END-IF
        EXIT PARAGRAPH
    END-IF
    IF RES-JSON-ITEMS(RES-JSON-DEPTH) > 0
        MOVE "," TO WS-OUT
        MOVE 1 TO WS-OUT-LEN
        PERFORM APPEND-OUT
    END-IF
    IF RES-JSON-KIND(RES-JSON-DEPTH) = "{"
        IF L-KEY = SPACES
            MOVE "A value inside a JSON object needs a key."
                TO RES-JSON-ERROR
            EXIT PARAGRAPH
        END-IF
        MOVE FUNCTION LENGTH(FUNCTION TRIM(L-KEY TRAILING)) TO WS-LEN
        MOVE '"' TO WS-OUT
        MOVE 1 TO WS-OUT-LEN
        PERFORM APPEND-OUT
        PERFORM VARYING I FROM 1 BY 1 UNTIL I > WS-LEN
            MOVE L-KEY(I:1) TO WS-C
            PERFORM ENCODE-KEY-BYTE
        END-PERFORM
        MOVE '":' TO WS-OUT
        MOVE 2 TO WS-OUT-LEN
        PERFORM APPEND-OUT
    END-IF
    ADD 1 TO RES-JSON-ITEMS(RES-JSON-DEPTH).

OPEN-LEVEL.
    IF RES-JSON-DEPTH >= 32
        MOVE "JSON nested more than 32 objects or arrays deep."
            TO RES-JSON-ERROR
        EXIT PARAGRAPH
    END-IF
    ADD 1 TO RES-JSON-DEPTH
    MOVE 0 TO RES-JSON-ITEMS(RES-JSON-DEPTH)
    IF L-OP = "object"
        MOVE "{" TO RES-JSON-KIND(RES-JSON-DEPTH)
    ELSE
        MOVE "[" TO RES-JSON-KIND(RES-JSON-DEPTH)
    END-IF
    MOVE RES-JSON-KIND(RES-JSON-DEPTH) TO WS-OUT
    MOVE 1 TO WS-OUT-LEN
    PERFORM APPEND-OUT.

CLOSE-LEVEL.
    IF RES-JSON-DEPTH = 0
        MOVE "JsonEnd was called with no object or array open."
            TO RES-JSON-ERROR
        EXIT PARAGRAPH
    END-IF
    IF RES-JSON-KIND(RES-JSON-DEPTH) = "{"
        MOVE "}" TO WS-OUT
    ELSE
        MOVE "]" TO WS-OUT
    END-IF
    MOVE 1 TO WS-OUT-LEN
    PERFORM APPEND-OUT
    SUBTRACT 1 FROM RES-JSON-DEPTH
    IF RES-JSON-DEPTH = 0 AND RES-JSON-ERROR = SPACES
        MOVE "Y" TO RES-JSON-DONE
    END-IF.

WRITE-STRING-VALUE.
    MOVE '"' TO WS-OUT
    MOVE 1 TO WS-OUT-LEN
    PERFORM APPEND-OUT
    MOVE FUNCTION LENGTH(FUNCTION TRIM(L-VALUE TRAILING)) TO WS-LEN
    IF L-VALUE = SPACES
        MOVE 0 TO WS-LEN
    END-IF
    MOVE 1 TO I
    PERFORM UNTIL I > WS-LEN OR RES-JSON-ERROR NOT = SPACES
        MOVE L-VALUE(I:1) TO WS-C
        COMPUTE WS-BYTE = FUNCTION ORD(WS-C) - 1
        IF WS-BYTE < 128
            PERFORM ENCODE-ASCII
            ADD 1 TO I
        ELSE
            PERFORM ENCODE-UTF8
        END-IF
    END-PERFORM
    MOVE '"' TO WS-OUT
    MOVE 1 TO WS-OUT-LEN
    PERFORM APPEND-OUT.

ENCODE-KEY-BYTE.
    *> Keys come from the program, not from users: ASCII is enough,
    *> and anything else is passed through as it is
    COMPUTE WS-BYTE = FUNCTION ORD(WS-C) - 1
    IF WS-BYTE < 128
        PERFORM ENCODE-ASCII
    ELSE
        MOVE WS-C TO WS-OUT
        MOVE 1 TO WS-OUT-LEN
        PERFORM APPEND-OUT
    END-IF.

ENCODE-ASCII.
    *> WS-C, WS-BYTE: one ASCII character, escaped as json_encode() does
    EVALUATE TRUE
        WHEN WS-C = '"'
            MOVE '\"' TO WS-OUT
            MOVE 2 TO WS-OUT-LEN
        WHEN WS-C = "\"
            MOVE "\\" TO WS-OUT
            MOVE 2 TO WS-OUT-LEN
        WHEN WS-C = "/"
            MOVE "\/" TO WS-OUT
            MOVE 2 TO WS-OUT-LEN
        WHEN WS-BYTE = 8
            MOVE "\b" TO WS-OUT
            MOVE 2 TO WS-OUT-LEN
        WHEN WS-BYTE = 9
            MOVE "\t" TO WS-OUT
            MOVE 2 TO WS-OUT-LEN
        WHEN WS-BYTE = 10
            MOVE "\n" TO WS-OUT
            MOVE 2 TO WS-OUT-LEN
        WHEN WS-BYTE = 12
            MOVE "\f" TO WS-OUT
            MOVE 2 TO WS-OUT-LEN
        WHEN WS-BYTE = 13
            MOVE "\r" TO WS-OUT
            MOVE 2 TO WS-OUT-LEN
        WHEN WS-BYTE < 32
            MOVE WS-BYTE TO WS-UNIT
            PERFORM UNICODE-ESCAPE
            EXIT PARAGRAPH
        WHEN OTHER
            MOVE WS-C TO WS-OUT
            MOVE 1 TO WS-OUT-LEN
    END-EVALUATE
    PERFORM APPEND-OUT.

ENCODE-UTF8.
    *> I is on a byte of 128 or more: decode the UTF-8 sequence it
    *> starts into a code point, and write that as \u escapes (two,
    *> a surrogate pair, past U+FFFF). A malformed sequence is one
    *> bad byte: \ufffd, and on to the next.
    MOVE "Y" TO WS-WELL-FORMED
    MOVE 128 TO WS-LOW
    MOVE 191 TO WS-HIGH
    EVALUATE TRUE
        WHEN WS-BYTE >= 194 AND WS-BYTE <= 223
            MOVE 1 TO WS-MORE
            COMPUTE WS-CODE-POINT = WS-BYTE - 192
        WHEN WS-BYTE = 224
            MOVE 2 TO WS-MORE
            MOVE 160 TO WS-LOW
            MOVE 0 TO WS-CODE-POINT
        WHEN WS-BYTE = 237
            MOVE 2 TO WS-MORE
            MOVE 159 TO WS-HIGH
            MOVE 13 TO WS-CODE-POINT
        WHEN WS-BYTE >= 225 AND WS-BYTE <= 239
            MOVE 2 TO WS-MORE
            COMPUTE WS-CODE-POINT = WS-BYTE - 224
        WHEN WS-BYTE = 240
            MOVE 3 TO WS-MORE
            MOVE 144 TO WS-LOW
            MOVE 0 TO WS-CODE-POINT
        WHEN WS-BYTE >= 241 AND WS-BYTE <= 243
            MOVE 3 TO WS-MORE
            COMPUTE WS-CODE-POINT = WS-BYTE - 240
        WHEN WS-BYTE = 244
            MOVE 3 TO WS-MORE
            MOVE 143 TO WS-HIGH
            MOVE 4 TO WS-CODE-POINT
        WHEN OTHER
            MOVE "N" TO WS-WELL-FORMED
            MOVE 0 TO WS-MORE
    END-EVALUATE
    IF WS-WELL-FORMED = "Y" AND I + WS-MORE > WS-LEN
        MOVE "N" TO WS-WELL-FORMED
    END-IF
    IF WS-WELL-FORMED = "Y"
        PERFORM VARYING J FROM 1 BY 1 UNTIL J > WS-MORE
            COMPUTE WS-NEXT = FUNCTION ORD(L-VALUE(I + J:1)) - 1
            IF WS-NEXT < WS-LOW OR WS-NEXT > WS-HIGH
                MOVE "N" TO WS-WELL-FORMED
                EXIT PERFORM
            END-IF
            COMPUTE WS-CODE-POINT = WS-CODE-POINT * 64 + WS-NEXT - 128
            MOVE 128 TO WS-LOW
            MOVE 191 TO WS-HIGH
        END-PERFORM
    END-IF
    IF WS-WELL-FORMED = "N"
        MOVE 65533 TO WS-UNIT
        PERFORM UNICODE-ESCAPE
        ADD 1 TO I
        EXIT PARAGRAPH
    END-IF
    IF WS-CODE-POINT < 65536
        MOVE WS-CODE-POINT TO WS-UNIT
        PERFORM UNICODE-ESCAPE
    ELSE
        *> UTF-16: a high and a low surrogate
        COMPUTE WS-UNIT = 55296
            + FUNCTION INTEGER-PART((WS-CODE-POINT - 65536) / 1024)
        PERFORM UNICODE-ESCAPE
        COMPUTE WS-UNIT = 56320
            + FUNCTION MOD(WS-CODE-POINT - 65536, 1024)
        PERFORM UNICODE-ESCAPE
    END-IF
    COMPUTE I = I + WS-MORE + 1.

UNICODE-ESCAPE.
    *> WS-UNIT (0 to 65535) as \u and four lower-case hex digits
    MOVE "\u" TO WS-OUT
    COMPUTE WS-NEXT = FUNCTION INTEGER-PART(WS-UNIT / 4096)
    MOVE WS-HEX-DIGITS(WS-NEXT + 1:1) TO WS-OUT(3:1)
    COMPUTE WS-NEXT = FUNCTION MOD(FUNCTION INTEGER-PART(WS-UNIT / 256), 16)
    MOVE WS-HEX-DIGITS(WS-NEXT + 1:1) TO WS-OUT(4:1)
    COMPUTE WS-NEXT = FUNCTION MOD(FUNCTION INTEGER-PART(WS-UNIT / 16), 16)
    MOVE WS-HEX-DIGITS(WS-NEXT + 1:1) TO WS-OUT(5:1)
    COMPUTE WS-NEXT = FUNCTION MOD(WS-UNIT, 16)
    MOVE WS-HEX-DIGITS(WS-NEXT + 1:1) TO WS-OUT(6:1)
    MOVE 6 TO WS-OUT-LEN
    PERFORM APPEND-OUT.

WRITE-NUMBER.
    *> A COBOL number arrives as text: "000000042" from a PIC 9(9),
    *> "    42" from an edited picture, "-3.50". JSON allows no leading
    *> zeros, so they go; anything that is still not a JSON number is
    *> a mistake.
    MOVE "N" TO WS-NUMBER-OK
    MOVE SPACES TO WS-NUMBER WS-CLEAN
    MOVE 0 TO WS-CLEAN-LEN
    IF L-VALUE NOT = SPACES
       AND FUNCTION LENGTH(FUNCTION TRIM(L-VALUE)) <= LENGTH OF WS-NUMBER
        MOVE FUNCTION TRIM(L-VALUE) TO WS-NUMBER
        MOVE FUNCTION LENGTH(FUNCTION TRIM(L-VALUE)) TO WS-NUMBER-LEN
        PERFORM CLEAN-NUMBER
    END-IF
    IF WS-NUMBER-OK = "N"
        MOVE SPACES TO RES-JSON-ERROR
        IF L-VALUE = SPACES
            MOVE "JsonNumber was given no number." TO RES-JSON-ERROR
        ELSE
            STRING "[" FUNCTION TRIM(L-VALUE) "] is not a number (JsonNumber)."
                DELIMITED BY SIZE INTO RES-JSON-ERROR
            END-STRING
        END-IF
        EXIT PARAGRAPH
    END-IF
    PERFORM VARYING J FROM 1 BY 1 UNTIL J > WS-CLEAN-LEN
        MOVE WS-CLEAN(J:1) TO WS-OUT
        MOVE 1 TO WS-OUT-LEN
        PERFORM APPEND-OUT
    END-PERFORM.

CLEAN-NUMBER.
    *> WS-NUMBER (WS-NUMBER-LEN) -> WS-CLEAN, WS-NUMBER-OK "Y" if it
    *> is a JSON number: -?(0|[1-9][0-9]*)(\.[0-9]+)?([eE][+-]?[0-9]+)?
    MOVE 1 TO I
    IF WS-NUMBER(1:1) = "-"
        MOVE "-" TO WS-CLEAN(1:1)
        MOVE 1 TO WS-CLEAN-LEN
        ADD 1 TO I
    ELSE
        IF WS-NUMBER(1:1) = "+"
            ADD 1 TO I
        END-IF
    END-IF
    *> Leading zeros, but not the last digit before the point
    PERFORM UNTIL I >= WS-NUMBER-LEN
        IF WS-NUMBER(I:1) NOT = "0"
           OR WS-NUMBER(I + 1:1) < "0" OR WS-NUMBER(I + 1:1) > "9"
            EXIT PERFORM
        END-IF
        ADD 1 TO I
    END-PERFORM
    PERFORM COPY-DIGITS
    IF WS-DIGITS = 0
        EXIT PARAGRAPH
    END-IF
    IF I <= WS-NUMBER-LEN
        IF WS-NUMBER(I:1) = "."
            PERFORM COPY-CHAR
            PERFORM COPY-DIGITS
            IF WS-DIGITS = 0
                EXIT PARAGRAPH
            END-IF
        END-IF
    END-IF
    IF I <= WS-NUMBER-LEN
        IF WS-NUMBER(I:1) = "e" OR WS-NUMBER(I:1) = "E"
            PERFORM COPY-CHAR
            IF I <= WS-NUMBER-LEN
                IF WS-NUMBER(I:1) = "+" OR WS-NUMBER(I:1) = "-"
                    PERFORM COPY-CHAR
                END-IF
            END-IF
            PERFORM COPY-DIGITS
            IF WS-DIGITS = 0
                EXIT PARAGRAPH
            END-IF
        END-IF
    END-IF
    IF I > WS-NUMBER-LEN
        MOVE "Y" TO WS-NUMBER-OK
    END-IF.

COPY-DIGITS.
    MOVE 0 TO WS-DIGITS
    PERFORM UNTIL I > WS-NUMBER-LEN
        IF WS-NUMBER(I:1) < "0" OR WS-NUMBER(I:1) > "9"
            EXIT PERFORM
        END-IF
        PERFORM COPY-CHAR
        ADD 1 TO WS-DIGITS
    END-PERFORM.

COPY-CHAR.
    ADD 1 TO WS-CLEAN-LEN
    MOVE WS-NUMBER(I:1) TO WS-CLEAN(WS-CLEAN-LEN:1)
    ADD 1 TO I.

APPEND-OUT.
    *> WS-OUT (WS-OUT-LEN) onto the body, unless it is full
    IF RES-BODY-LEN + WS-OUT-LEN > LENGTH OF RES-BODY
        MOVE "The JSON response is larger than 64 KB." TO RES-JSON-ERROR
        EXIT PARAGRAPH
    END-IF
    MOVE WS-OUT(1:WS-OUT-LEN) TO RES-BODY(RES-BODY-LEN + 1:WS-OUT-LEN)
    ADD WS-OUT-LEN TO RES-BODY-LEN.
END PROGRAM JsonWrite.
