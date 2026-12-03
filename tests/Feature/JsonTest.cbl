*> ===============================================================
*> JsonTest: reading JSON (framework/Json.cbl): JsonGet, JsonCount,
*> JsonType, JsonMember and JsonValid. The HTTP client reads JSON
*> responses with them, and requests read JSON bodies.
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
01 WS-TYPE                      PIC X(7).
01 WS-KEY                       PIC X(32).
01 WS-INDEX                     PIC 9(9).
01 WS-DEEP                      PIC X(1100).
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

    CALL "It" USING "names the type of each value"
    MOVE '{"s": "x", "n": -2.5, "t": true, "f": false, "z": null, '
      & '"a": [1], "o": {"k": 1}}' TO WS-JSON
    CALL "JsonType" USING WS-JSON "s" WS-TYPE
    CALL "AssertEquals" USING "string" WS-TYPE
    CALL "JsonType" USING WS-JSON "n" WS-TYPE
    CALL "AssertEquals" USING "number" WS-TYPE
    CALL "JsonType" USING WS-JSON "t" WS-TYPE
    CALL "AssertEquals" USING "boolean" WS-TYPE
    CALL "JsonType" USING WS-JSON "f" WS-TYPE
    CALL "AssertEquals" USING "boolean" WS-TYPE
    CALL "JsonType" USING WS-JSON "z" WS-TYPE
    CALL "AssertEquals" USING "null" WS-TYPE
    CALL "JsonType" USING WS-JSON "a" WS-TYPE
    CALL "AssertEquals" USING "array" WS-TYPE
    CALL "JsonType" USING WS-JSON "o" WS-TYPE
    CALL "AssertEquals" USING "object" WS-TYPE
    CALL "JsonType" USING WS-JSON " " WS-TYPE
    CALL "AssertEquals" USING "object" WS-TYPE
    CALL "JsonType" USING WS-JSON "o.missing" WS-TYPE
    MOVE RETURN-CODE TO WS-RC
    CALL "AssertEquals" USING "1" WS-RC
    CALL "AssertEquals" USING " " WS-TYPE

    CALL "It" USING "walks an object's members in order"
    MOVE '{"x": 1, "y": "two", "z": [3]}' TO WS-JSON
    MOVE 2 TO WS-INDEX
    CALL "JsonMember" USING WS-JSON " " WS-INDEX WS-KEY WS-VALUE WS-TYPE
    MOVE RETURN-CODE TO WS-RC
    CALL "AssertEquals" USING "0" WS-RC
    CALL "AssertEquals" USING "y" WS-KEY
    CALL "AssertEquals" USING "two" WS-VALUE
    CALL "AssertEquals" USING "string" WS-TYPE
    MOVE 3 TO WS-INDEX
    CALL "JsonMember" USING WS-JSON " " WS-INDEX WS-KEY WS-VALUE WS-TYPE
    CALL "AssertEquals" USING "z" WS-KEY
    CALL "AssertEquals" USING "[3]" WS-VALUE
    CALL "AssertEquals" USING "array" WS-TYPE
    MOVE 4 TO WS-INDEX
    CALL "JsonMember" USING WS-JSON " " WS-INDEX WS-KEY WS-VALUE WS-TYPE
    MOVE RETURN-CODE TO WS-RC
    CALL "AssertEquals" USING "1" WS-RC
    *> Only objects have members
    MOVE 1 TO WS-INDEX
    CALL "JsonMember" USING '[1, 2]' " " WS-INDEX WS-KEY WS-VALUE WS-TYPE
    MOVE RETURN-CODE TO WS-RC
    CALL "AssertEquals" USING "1" WS-RC
    *> A name too long for the field is cut, and says so
    MOVE 1 TO WS-INDEX
    CALL "JsonMember" USING '{"a_rather_long_name_for_a_member_here": 1}'
        " " WS-INDEX WS-KEY WS-VALUE WS-TYPE
    MOVE RETURN-CODE TO WS-RC
    CALL "AssertEquals" USING "2" WS-RC

    CALL "It" USING "accepts JSON that json_decode() accepts"
    PERFORM ASSERT-VALID-JSON-CASES

    CALL "It" USING "refuses JSON that json_decode() refuses"
    PERFORM ASSERT-INVALID-JSON-CASES

    CALL "It" USING "refuses JSON nested more than 512 deep"
    MOVE ALL "[" TO WS-DEEP(1:512)
    MOVE ALL "]" TO WS-DEEP(513:512)
    CALL "JsonValid" USING WS-DEEP
    MOVE RETURN-CODE TO WS-RC
    CALL "AssertEquals" USING "0" WS-RC
    MOVE SPACES TO WS-DEEP
    MOVE ALL "[" TO WS-DEEP(1:513)
    MOVE ALL "]" TO WS-DEEP(514:513)
    CALL "JsonValid" USING WS-DEEP
    MOVE RETURN-CODE TO WS-RC
    CALL "AssertEquals" USING "1" WS-RC
    GOBACK.

ASSERT-VALID-JSON-CASES.
    MOVE '{}' TO WS-JSON
    PERFORM EXPECT-VALID
    MOVE '[]' TO WS-JSON
    PERFORM EXPECT-VALID
    MOVE '"x"' TO WS-JSON
    PERFORM EXPECT-VALID
    MOVE '0' TO WS-JSON
    PERFORM EXPECT-VALID
    MOVE '-0.5e+10' TO WS-JSON
    PERFORM EXPECT-VALID
    MOVE '1E-2' TO WS-JSON
    PERFORM EXPECT-VALID
    MOVE 'true' TO WS-JSON
    PERFORM EXPECT-VALID
    MOVE 'null' TO WS-JSON
    PERFORM EXPECT-VALID
    MOVE '  { "a" : [ 1, { "b" : null } ], "c": "d" }  ' TO WS-JSON
    PERFORM EXPECT-VALID
    MOVE '"\" \n \uD83D\uDE00 \u00e9 \\ \/"' TO WS-JSON
    PERFORM EXPECT-VALID
    *> Raw UTF-8: an e with an acute accent, and an emoji
    MOVE '"' & X"C3A9" & X"F09F9880" & '"' TO WS-JSON
    PERFORM EXPECT-VALID
    *> Tabs and newlines between values are whitespace
    MOVE '[1,' & X"090A0D" & '2]' TO WS-JSON
    PERFORM EXPECT-VALID.

ASSERT-INVALID-JSON-CASES.
    MOVE ' ' TO WS-JSON
    PERFORM EXPECT-INVALID
    MOVE '{' TO WS-JSON
    PERFORM EXPECT-INVALID
    MOVE '{"a": 1,}' TO WS-JSON
    PERFORM EXPECT-INVALID
    MOVE '[1,]' TO WS-JSON
    PERFORM EXPECT-INVALID
    MOVE '[1 2]' TO WS-JSON
    PERFORM EXPECT-INVALID
    MOVE '{"a" 1}' TO WS-JSON
    PERFORM EXPECT-INVALID
    MOVE '{a: 1}' TO WS-JSON
    PERFORM EXPECT-INVALID
    MOVE "{'a': 1}" TO WS-JSON
    PERFORM EXPECT-INVALID
    MOVE '{} {}' TO WS-JSON
    PERFORM EXPECT-INVALID
    MOVE '01' TO WS-JSON
    PERFORM EXPECT-INVALID
    MOVE '1.' TO WS-JSON
    PERFORM EXPECT-INVALID
    MOVE '.5' TO WS-JSON
    PERFORM EXPECT-INVALID
    MOVE '+1' TO WS-JSON
    PERFORM EXPECT-INVALID
    MOVE '1e' TO WS-JSON
    PERFORM EXPECT-INVALID
    MOVE 'NaN' TO WS-JSON
    PERFORM EXPECT-INVALID
    MOVE 'tru' TO WS-JSON
    PERFORM EXPECT-INVALID
    MOVE '"abc' TO WS-JSON
    PERFORM EXPECT-INVALID
    MOVE '"\x"' TO WS-JSON
    PERFORM EXPECT-INVALID
    MOVE '"\u12"' TO WS-JSON
    PERFORM EXPECT-INVALID
    *> Half a surrogate pair, either half
    MOVE '"\uD83D"' TO WS-JSON
    PERFORM EXPECT-INVALID
    MOVE '"\uDE00"' TO WS-JSON
    PERFORM EXPECT-INVALID
    MOVE '"\uD83Dx"' TO WS-JSON
    PERFORM EXPECT-INVALID
    *> A control character inside a string
    MOVE '"a' & X"01" & 'b"' TO WS-JSON
    PERFORM EXPECT-INVALID
    MOVE '"a' & X"0A" & 'b"' TO WS-JSON
    PERFORM EXPECT-INVALID
    *> Bad UTF-8: a lone lead byte, an overlong "/", a surrogate
    MOVE '"' & X"C3" & '"' TO WS-JSON
    PERFORM EXPECT-INVALID
    MOVE '"' & X"C0AF" & '"' TO WS-JSON
    PERFORM EXPECT-INVALID
    MOVE '"' & X"EDA080" & '"' TO WS-JSON
    PERFORM EXPECT-INVALID
    MOVE '"' & X"F4908080" & '"' TO WS-JSON
    PERFORM EXPECT-INVALID.

EXPECT-VALID.
    CALL "JsonValid" USING WS-JSON
    IF RETURN-CODE NOT = 0
        PERFORM REPORT-CASE
    END-IF
    ADD 1 TO TS-ASSERTIONS.

EXPECT-INVALID.
    CALL "JsonValid" USING WS-JSON
    IF RETURN-CODE = 0
        PERFORM REPORT-CASE
    END-IF
    ADD 1 TO TS-ASSERTIONS.

REPORT-CASE.
    MOVE SPACES TO WS-VALUE
    STRING "JsonValid got this wrong: " WS-JSON(1:60)
        DELIMITED BY SIZE INTO WS-VALUE
    END-STRING
    CALL "RecordFailure" USING WS-VALUE.
END PROGRAM JsonTest.
