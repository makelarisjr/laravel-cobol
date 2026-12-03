*> ===============================================================
*> JsonTest: JsonGet and JsonCount (framework/Json.cbl), which the
*> HTTP client reads JSON responses with.
*> ===============================================================
IDENTIFICATION DIVISION.
PROGRAM-ID. JsonTest.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "testing.cpy".
01 WS-JSON                      PIC X(1024).
01 WS-VALUE                     PIC X(256).
01 WS-SHORT                     PIC X(4).
01 WS-COUNT                     PIC 9(9).
01 WS-RC                        PIC -(9)9.
PROCEDURE DIVISION.
    MOVE '{"name": "Ada", "age": 36, "admin": true, "spouse": null, '
      & '"ratio": -1.5e3}' TO WS-JSON

    CALL "It" USING "reads strings, numbers, booleans and null by key"
    CALL "JsonGet" USING WS-JSON "name" WS-VALUE
    MOVE RETURN-CODE TO WS-RC
    CALL "AssertEquals" USING "0" WS-RC
    CALL "AssertEquals" USING "Ada" WS-VALUE
    CALL "JsonGet" USING WS-JSON "age" WS-VALUE
    CALL "AssertEquals" USING "36" WS-VALUE
    CALL "JsonGet" USING WS-JSON "admin" WS-VALUE
    CALL "AssertEquals" USING "true" WS-VALUE
    CALL "JsonGet" USING WS-JSON "ratio" WS-VALUE
    CALL "AssertEquals" USING "-1.5e3" WS-VALUE
    *> null is there, but empty; a missing key is RETURN-CODE 1
    CALL "JsonGet" USING WS-JSON "spouse" WS-VALUE
    MOVE RETURN-CODE TO WS-RC
    CALL "AssertEquals" USING "0" WS-RC
    CALL "AssertEquals" USING " " WS-VALUE
    CALL "JsonGet" USING WS-JSON "email" WS-VALUE
    MOVE RETURN-CODE TO WS-RC
    CALL "AssertEquals" USING "1" WS-RC
    CALL "AssertEquals" USING " " WS-VALUE

    CALL "It" USING "follows dot paths into objects and arrays"
    MOVE '{"data": [{"name": "Ada", "tags": ["math", "poetry"]}, '
      & '{"name": "Grace", "tags": []}], "meta": {"total": 2}}'
        TO WS-JSON
    CALL "JsonGet" USING WS-JSON "data.1.name" WS-VALUE
    CALL "AssertEquals" USING "Grace" WS-VALUE
    CALL "JsonGet" USING WS-JSON "data.0.tags.1" WS-VALUE
    CALL "AssertEquals" USING "poetry" WS-VALUE
    CALL "JsonGet" USING WS-JSON "meta.total" WS-VALUE
    CALL "AssertEquals" USING "2" WS-VALUE
    CALL "JsonGet" USING WS-JSON "data.2.name" WS-VALUE
    MOVE RETURN-CODE TO WS-RC
    CALL "AssertEquals" USING "1" WS-RC
    *> A string has no keys, and an array no named ones
    CALL "JsonGet" USING WS-JSON "data.0.name.first" WS-VALUE
    MOVE RETURN-CODE TO WS-RC
    CALL "AssertEquals" USING "1" WS-RC
    CALL "JsonGet" USING WS-JSON "data.first" WS-VALUE
    MOVE RETURN-CODE TO WS-RC
    CALL "AssertEquals" USING "1" WS-RC

    CALL "It" USING "gives objects and arrays back as JSON text"
    CALL "JsonGet" USING WS-JSON "data.0.tags" WS-VALUE
    CALL "AssertEquals" USING '["math", "poetry"]' WS-VALUE
    CALL "JsonGet" USING WS-JSON "meta" WS-VALUE
    CALL "AssertEquals" USING '{"total": 2}' WS-VALUE
    CALL "JsonGet" USING '[1, 2]' " " WS-VALUE
    CALL "AssertEquals" USING '[1, 2]' WS-VALUE

    CALL "It" USING "counts the items of an array or object"
    CALL "JsonCount" USING WS-JSON "data" WS-COUNT
    CALL "AssertEquals" USING "2" WS-COUNT
    CALL "JsonCount" USING WS-JSON "data.1.tags" WS-COUNT
    MOVE RETURN-CODE TO WS-RC
    CALL "AssertEquals" USING "0" WS-RC
    CALL "AssertEquals" USING "0" WS-COUNT
    CALL "JsonCount" USING WS-JSON "data.0" WS-COUNT
    CALL "AssertEquals" USING "2" WS-COUNT
    CALL "JsonCount" USING WS-JSON " " WS-COUNT
    CALL "AssertEquals" USING "2" WS-COUNT
    CALL "JsonCount" USING WS-JSON "meta.total" WS-COUNT
    MOVE RETURN-CODE TO WS-RC
    CALL "AssertEquals" USING "1" WS-RC

    CALL "It" USING "undoes escapes, \u ones included, as UTF-8"
    MOVE '{"text": "say \"hi\" \\ \/ tab\tend", "accent": "caf\u00e9", '
      & '"emoji": "\ud83d\ude00", "lone": "\ud83d!"}' TO WS-JSON
    CALL "JsonGet" USING WS-JSON "text" WS-VALUE
    CALL "AssertEquals" USING
        'say "hi" \ / tab' & X"09" & 'end' WS-VALUE
    CALL "JsonGet" USING WS-JSON "accent" WS-VALUE
    CALL "AssertEquals" USING "caf" & X"C3A9" WS-VALUE
    CALL "JsonGet" USING WS-JSON "emoji" WS-VALUE
    CALL "AssertEquals" USING X"F09F9880" WS-VALUE
    *> Half a surrogate pair is no character: U+FFFD
    CALL "JsonGet" USING WS-JSON "lone" WS-VALUE
    CALL "AssertEquals" USING X"EFBFBD" & "!" WS-VALUE

    CALL "It" USING "is not fooled by brackets and quotes inside strings"
    MOVE '{ "a" : [ "x]", {"b": "}{"} ], "c\"d": "e,f", "g": 1 }'
        TO WS-JSON
    CALL "JsonGet" USING WS-JSON "g" WS-VALUE
    CALL "AssertEquals" USING "1" WS-VALUE
    CALL "JsonGet" USING WS-JSON "a.1.b" WS-VALUE
    CALL "AssertEquals" USING "}{" WS-VALUE
    CALL "JsonGet" USING WS-JSON 'c"d' WS-VALUE
    CALL "AssertEquals" USING "e,f" WS-VALUE

    CALL "It" USING "says so when a value does not fit, and when JSON is broken"
    CALL "JsonGet" USING '{"name": "Grace Hopper"}' "name" WS-SHORT
    MOVE RETURN-CODE TO WS-RC
    CALL "AssertEquals" USING "2" WS-RC
    CALL "AssertEquals" USING "Grac" WS-SHORT
    CALL "JsonGet" USING '{"name": "Grace' "name" WS-VALUE
    MOVE RETURN-CODE TO WS-RC
    CALL "AssertEquals" USING "1" WS-RC
    CALL "JsonGet" USING '{"a" 1, "name": "x"}' "name" WS-VALUE
    MOVE RETURN-CODE TO WS-RC
    CALL "AssertEquals" USING "1" WS-RC
    CALL "JsonGet" USING " " "name" WS-VALUE
    MOVE RETURN-CODE TO WS-RC
    CALL "AssertEquals" USING "1" WS-RC
    GOBACK.
END PROGRAM JsonTest.
