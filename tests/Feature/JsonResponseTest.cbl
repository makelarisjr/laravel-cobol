*> ===============================================================
*> JsonResponseTest: writing JSON (framework/JsonResponse.cbl), as
*> response()->json() and json_encode() would write it.
*> ===============================================================
IDENTIFICATION DIVISION.
PROGRAM-ID. JsonResponseTest.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "response.cpy".
01 WS-I                         PIC 9(4).
01 WS-BIG                       PIC X(1000) VALUE ALL "x".
01 WS-NUMBER                    PIC 9(9) VALUE 42.
01 WS-EDITED                    PIC -(5)9.99 VALUE -3.5.
PROCEDURE DIVISION.
    CALL "It" USING "writes objects and arrays, with commas where they go"
    PERFORM START-RESPONSE
    CALL "JsonObject" USING HTTP-RESPONSE " "
    CALL "JsonNumber" USING HTTP-RESPONSE "id" WS-NUMBER
    CALL "JsonString" USING HTTP-RESPONSE "name" "Ada"
    CALL "JsonArray" USING HTTP-RESPONSE "tags"
    CALL "JsonBoolean" USING HTTP-RESPONSE " " "Y"
    CALL "JsonBoolean" USING HTTP-RESPONSE " " "N"
    CALL "JsonNull" USING HTTP-RESPONSE " "
    CALL "JsonString" USING HTTP-RESPONSE " " " "
    CALL "JsonObject" USING HTTP-RESPONSE " "
    CALL "JsonEnd" USING HTTP-RESPONSE
    CALL "JsonArray" USING HTTP-RESPONSE " "
    CALL "JsonEnd" USING HTTP-RESPONSE
    CALL "JsonEnd" USING HTTP-RESPONSE
    CALL "JsonObject" USING HTTP-RESPONSE "meta"
    CALL "JsonBoolean" USING HTTP-RESPONSE "on" "true"
    CALL "JsonBoolean" USING HTTP-RESPONSE "one" "1"
    CALL "JsonEnd" USING HTTP-RESPONSE
    CALL "JsonEnd" USING HTTP-RESPONSE
    CALL "JsonFinish" USING HTTP-RESPONSE
    CALL "AssertStatus" USING HTTP-RESPONSE "200"
    CALL "AssertHeader" USING HTTP-RESPONSE "Content-Type"
        "application/json"
    CALL "AssertExactJson" USING HTTP-RESPONSE
        '{"id":42,"name":"Ada","tags":[true,false,null,"",{},[]],'
      & '"meta":{"on":true,"one":true}}'

    CALL "It" USING "writes COBOL numbers as JSON numbers"
    PERFORM START-RESPONSE
    CALL "JsonArray" USING HTTP-RESPONSE " "
    CALL "JsonNumber" USING HTTP-RESPONSE " " "000000042"
    CALL "JsonNumber" USING HTTP-RESPONSE " " "-0042"
    CALL "JsonNumber" USING HTTP-RESPONSE " " "000"
    CALL "JsonNumber" USING HTTP-RESPONSE " " "0.5"
    CALL "JsonNumber" USING HTTP-RESPONSE " " WS-EDITED
    CALL "JsonNumber" USING HTTP-RESPONSE " " "+5"
    CALL "JsonNumber" USING HTTP-RESPONSE " " "1.5E-3"
    CALL "JsonEnd" USING HTTP-RESPONSE
    CALL "JsonFinish" USING HTTP-RESPONSE
    CALL "AssertExactJson" USING HTTP-RESPONSE
        '[42,-42,0,0.5,-3.50,5,1.5E-3]'

    CALL "It" USING "escapes strings as json_encode() does"
    PERFORM START-RESPONSE
    CALL "JsonArray" USING HTTP-RESPONSE " "
    CALL "JsonString" USING HTTP-RESPONSE " "
        '"quoted" \ </script>' & X"0A09" & X"01" & "   "
    *> e acute, the euro sign, an emoji: \u escapes, a surrogate
    *> pair for the emoji
    CALL "JsonString" USING HTTP-RESPONSE " "
        X"C3A9" & X"E282AC" & X"F09F9880"
    *> Not UTF-8 (a stray byte, a sequence cut short, an overlong
    *> "/"): U+FFFD for each bad byte
    CALL "JsonString" USING HTTP-RESPONSE " " "a" & X"FF" & "b" & X"C3"
    CALL "JsonString" USING HTTP-RESPONSE " " X"C0AF"
    CALL "JsonEnd" USING HTTP-RESPONSE
    CALL "JsonFinish" USING HTTP-RESPONSE
    CALL "AssertExactJson" USING HTTP-RESPONSE
        '["\"quoted\" \\ <\/script>\n\t\u0001",'
      & '"\u00e9\u20ac\ud83d\ude00",'
      & '"a\ufffdb\ufffd","\ufffd\ufffd"]'

    CALL "It" USING "answers [] when nothing was written, as response()->json() does"
    PERFORM START-RESPONSE
    CALL "JsonFinish" USING HTTP-RESPONSE
    CALL "AssertExactJson" USING HTTP-RESPONSE "[]"

    CALL "It" USING "writes a single value on its own"
    PERFORM START-RESPONSE
    CALL "JsonString" USING HTTP-RESPONSE " " "hello"
    CALL "JsonFinish" USING HTTP-RESPONSE
    CALL "AssertExactJson" USING HTTP-RESPONSE '"hello"'

    CALL "It" USING "starts over when JsonResponse is called again"
    PERFORM START-RESPONSE
    CALL "JsonObject" USING HTTP-RESPONSE " "
    CALL "JsonString" USING HTTP-RESPONSE "half" "done"
    CALL "JsonResponse" USING HTTP-RESPONSE "201"
    CALL "JsonArray" USING HTTP-RESPONSE " "
    CALL "JsonEnd" USING HTTP-RESPONSE
    CALL "JsonFinish" USING HTTP-RESPONSE
    CALL "AssertStatus" USING HTTP-RESPONSE "201"
    CALL "AssertExactJson" USING HTTP-RESPONSE "[]"

    *> Mistakes: never half a body, always a 500 that says why
    CALL "It" USING "refuses an object left open"
    PERFORM START-RESPONSE
    CALL "JsonObject" USING HTTP-RESPONSE " "
    CALL "JsonArray" USING HTTP-RESPONSE "list"
    CALL "JsonEnd" USING HTTP-RESPONSE
    CALL "JsonFinish" USING HTTP-RESPONSE
    CALL "AssertStatus" USING HTTP-RESPONSE "500"
    CALL "AssertJsonPath" USING HTTP-RESPONSE "message"
        "The JSON response was not finished: an object or array is still open (a JsonEnd is missing)."

    CALL "It" USING "refuses a JsonEnd with nothing open"
    PERFORM START-RESPONSE
    CALL "JsonArray" USING HTTP-RESPONSE " "
    CALL "JsonEnd" USING HTTP-RESPONSE
    CALL "JsonEnd" USING HTTP-RESPONSE
    CALL "JsonFinish" USING HTTP-RESPONSE
    CALL "AssertStatus" USING HTTP-RESPONSE "500"
    CALL "AssertJsonPath" USING HTTP-RESPONSE "message"
        "JsonEnd was called with no object or array open."

    CALL "It" USING "refuses a value without a key inside an object"
    PERFORM START-RESPONSE
    CALL "JsonObject" USING HTTP-RESPONSE " "
    CALL "JsonString" USING HTTP-RESPONSE " " "orphan"
    CALL "JsonEnd" USING HTTP-RESPONSE
    CALL "JsonFinish" USING HTTP-RESPONSE
    CALL "AssertStatus" USING HTTP-RESPONSE "500"
    CALL "AssertJsonPath" USING HTTP-RESPONSE "message"
        "A value inside a JSON object needs a key."

    CALL "It" USING "refuses two values side by side at the top"
    PERFORM START-RESPONSE
    CALL "JsonObject" USING HTTP-RESPONSE " "
    CALL "JsonEnd" USING HTTP-RESPONSE
    CALL "JsonObject" USING HTTP-RESPONSE " "
    CALL "JsonEnd" USING HTTP-RESPONSE
    CALL "JsonFinish" USING HTTP-RESPONSE
    CALL "AssertStatus" USING HTTP-RESPONSE "500"
    CALL "AssertJsonPath" USING HTTP-RESPONSE "message"
        "A JSON response is one value: put several in a JsonObject or JsonArray."

    CALL "It" USING "refuses a number that is not one"
    PERFORM START-RESPONSE
    CALL "JsonArray" USING HTTP-RESPONSE " "
    CALL "JsonNumber" USING HTTP-RESPONSE " " "12abc"
    CALL "JsonEnd" USING HTTP-RESPONSE
    CALL "JsonFinish" USING HTTP-RESPONSE
    CALL "AssertStatus" USING HTTP-RESPONSE "500"
    CALL "AssertJsonPath" USING HTTP-RESPONSE "message"
        "[12abc] is not a number (JsonNumber)."
    PERFORM START-RESPONSE
    CALL "JsonNumber" USING HTTP-RESPONSE " " " "
    CALL "JsonFinish" USING HTTP-RESPONSE
    CALL "AssertJsonPath" USING HTTP-RESPONSE "message"
        "JsonNumber was given no number."
    PERFORM START-RESPONSE
    CALL "JsonNumber" USING HTTP-RESPONSE " " "1."
    CALL "JsonFinish" USING HTTP-RESPONSE
    CALL "AssertStatus" USING HTTP-RESPONSE "500"

    CALL "It" USING "refuses JSON nested more than 32 deep"
    PERFORM START-RESPONSE
    PERFORM 33 TIMES
        CALL "JsonArray" USING HTTP-RESPONSE " "
    END-PERFORM
    PERFORM 33 TIMES
        CALL "JsonEnd" USING HTTP-RESPONSE
    END-PERFORM
    CALL "JsonFinish" USING HTTP-RESPONSE
    CALL "AssertStatus" USING HTTP-RESPONSE "500"
    CALL "AssertJsonPath" USING HTTP-RESPONSE "message"
        "JSON nested more than 32 objects or arrays deep."

    CALL "It" USING "refuses a body larger than 64 KB"
    PERFORM START-RESPONSE
    CALL "JsonArray" USING HTTP-RESPONSE " "
    PERFORM 70 TIMES
        CALL "JsonString" USING HTTP-RESPONSE " " WS-BIG
    END-PERFORM
    CALL "JsonEnd" USING HTTP-RESPONSE
    CALL "JsonFinish" USING HTTP-RESPONSE
    CALL "AssertStatus" USING HTTP-RESPONSE "500"
    CALL "AssertJsonPath" USING HTTP-RESPONSE "message"
        "The JSON response is larger than 64 KB."

    CALL "It" USING "refuses JSON written before JsonResponse"
    INITIALIZE HTTP-RESPONSE
    MOVE "Y" TO RES-JSON-ERRORS
    CALL "JsonString" USING HTTP-RESPONSE " " "too soon"
    CALL "JsonFinish" USING HTTP-RESPONSE
    CALL "AssertStatus" USING HTTP-RESPONSE "500"
    CALL "AssertJsonPath" USING HTTP-RESPONSE "message"
        "Call JsonResponse before writing JSON."

    CALL "It" USING "shows a browser the mistake on the error page"
    INITIALIZE HTTP-RESPONSE
    CALL "JsonResponse" USING HTTP-RESPONSE "200"
    CALL "JsonEnd" USING HTTP-RESPONSE
    CALL "JsonFinish" USING HTTP-RESPONSE
    CALL "AssertStatus" USING HTTP-RESPONSE "500"
    CALL "AssertHeaderContains" USING HTTP-RESPONSE "Content-Type"
        "text/html"
    CALL "AssertSee" USING HTTP-RESPONSE
        "JsonEnd was called with no object or array open."

    CALL "FinishTest"
    GOBACK.

START-RESPONSE.
    *> A response for a client that reads errors as JSON
    INITIALIZE HTTP-RESPONSE
    MOVE "Y" TO RES-JSON-ERRORS
    CALL "JsonResponse" USING HTTP-RESPONSE "200".
END PROGRAM JsonResponseTest.
