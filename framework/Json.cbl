*> ===============================================================
*> Json.cbl: reading JSON text by "dot" path, as data_get() and
*> $response->json('data.0.name') do.
*>   JsonGet     CALL "JsonGet" USING json "data.0.name" WS-NAME
*>   JsonCount   CALL "JsonCount" USING json "data" WS-COUNT
*>   JsonType    CALL "JsonType" USING json "data.0" WS-TYPE: string,
*>               number, boolean, null, array or object
*>   JsonMember  CALL "JsonMember" USING json "meta" 2 WS-KEY WS-VALUE
*>               WS-TYPE: an object's second member, to walk one whose
*>               keys you don't know
*>   JsonValid   RETURN-CODE 0 if the text is well-formed JSON, as
*>               json_decode() would accept it
*>
*> A path is keys and array indexes joined with dots; a blank path
*> is the whole document. JsonGet gives:
*>   a string    decoded: escapes undone, \u00e9 as UTF-8 (é)
*>   a number, true or false    as written: 36, 1.5e3, true
*>   null        spaces
*>   an object or array         its JSON text, to query further
*> RETURN-CODE 0: found. 1: not there (or the JSON is broken).
*> 2: found, but longer than the field it was given, so cut off.
*>
*> There are no arrays to decode into: each call walks the text from
*> the start, skipping what it doesn't need.
*> ===============================================================

IDENTIFICATION DIVISION.
PROGRAM-ID. JsonGet.
DATA DIVISION.
WORKING-STORAGE SECTION.
01 WS-COUNT                     PIC 9(9).
01 WS-KEY                       PIC X.
01 WS-TYPE                      PIC X(7).
LINKAGE SECTION.
01 L-JSON                       PIC X ANY LENGTH.
01 L-PATH                       PIC X ANY LENGTH.
01 L-VALUE                      PIC X ANY LENGTH.
PROCEDURE DIVISION USING L-JSON L-PATH L-VALUE.
    CALL "JsonQuery" USING "get" L-JSON L-PATH L-VALUE WS-COUNT
        WS-KEY WS-TYPE
    GOBACK.
END PROGRAM JsonGet.


IDENTIFICATION DIVISION.
PROGRAM-ID. JsonCount.
DATA DIVISION.
WORKING-STORAGE SECTION.
01 WS-VALUE                     PIC X.
01 WS-KEY                       PIC X.
01 WS-TYPE                      PIC X(7).
LINKAGE SECTION.
01 L-JSON                       PIC X ANY LENGTH.
01 L-PATH                       PIC X ANY LENGTH.
01 L-COUNT                      PIC 9(9).
PROCEDURE DIVISION USING L-JSON L-PATH L-COUNT.
    *> How many items the array (or members the object) at the path
    *> has, to loop over "data.0", "data.1", ...
    *> RETURN-CODE 1: no array or object there.
    CALL "JsonQuery" USING "count" L-JSON L-PATH WS-VALUE L-COUNT
        WS-KEY WS-TYPE
    GOBACK.
END PROGRAM JsonCount.


IDENTIFICATION DIVISION.
PROGRAM-ID. JsonType.
DATA DIVISION.
WORKING-STORAGE SECTION.
01 WS-VALUE                     PIC X.
01 WS-COUNT                     PIC 9(9).
01 WS-KEY                       PIC X.
LINKAGE SECTION.
01 L-JSON                       PIC X ANY LENGTH.
01 L-PATH                       PIC X ANY LENGTH.
01 L-TYPE                       PIC X ANY LENGTH.
PROCEDURE DIVISION USING L-JSON L-PATH L-TYPE.
    *> What is at the path: string, number, boolean, null, array or
    *> object. RETURN-CODE 1 (and spaces): nothing is.
    CALL "JsonQuery" USING "type" L-JSON L-PATH WS-VALUE WS-COUNT
        WS-KEY L-TYPE
    GOBACK.
END PROGRAM JsonType.


IDENTIFICATION DIVISION.
PROGRAM-ID. JsonMember.
DATA DIVISION.
WORKING-STORAGE SECTION.
01 WS-INDEX                     PIC 9(9).
LINKAGE SECTION.
01 L-JSON                       PIC X ANY LENGTH.
01 L-PATH                       PIC X ANY LENGTH.
01 L-INDEX                      PIC 9(9).
01 L-KEY                        PIC X ANY LENGTH.
01 L-VALUE                      PIC X ANY LENGTH.
01 L-TYPE                       PIC X ANY LENGTH.
PROCEDURE DIVISION USING L-JSON L-PATH L-INDEX L-KEY L-VALUE L-TYPE.
    *> The object at the path, member number L-INDEX (from 1): its
    *> name, its value as JsonGet gives it, and its type. RETURN-CODE
    *> 1: there is no such member. 2: the name or value was cut off.
    MOVE L-INDEX TO WS-INDEX
    CALL "JsonQuery" USING "member" L-JSON L-PATH L-VALUE WS-INDEX
        L-KEY L-TYPE
    GOBACK.
END PROGRAM JsonMember.


IDENTIFICATION DIVISION.
PROGRAM-ID. JsonQuery.
DATA DIVISION.
WORKING-STORAGE SECTION.
01 WS-END                       PIC 9(8) COMP.
01 P                            PIC 9(8) COMP.
01 WS-START                     PIC 9(8) COMP.
01 WS-LEN                       PIC 9(8) COMP.
01 WS-DEPTH                     PIC 9(8) COMP.
01 WS-OK                        PIC X.
01 WS-FOUND                     PIC X.
01 WS-CUT                       PIC X.
01 WS-C                         PIC X.
*> The path, one key or index at a time
01 WS-PATH-LEN                  PIC 9(8) COMP.
01 WS-PATH-PTR                  PIC 9(8) COMP.
01 WS-SEGMENT                   PIC X(256).
01 WS-SEGMENT-LEN               PIC 9(8) COMP.
01 WS-INDEX                     PIC 9(9).
01 WS-AT                        PIC 9(9).
*> A string with its escapes undone
01 WS-DECODED                   PIC X(65536).
01 WS-DECODED-LEN               PIC 9(8) COMP.
01 WS-CODE-POINT                PIC 9(8) COMP.
01 WS-LOW-SURROGATE             PIC 9(8) COMP.
01 WS-HEX-VALUE                 PIC 9(8) COMP.
01 WS-NIBBLE                    PIC S9(4) COMP.
01 WS-BYTE                      PIC 9(4) COMP.
01 WS-Q                         PIC 9(8) COMP.
01 WS-R1                        PIC 9(8) COMP.
01 WS-R2                        PIC 9(8) COMP.
01 WS-R3                        PIC 9(8) COMP.
01 I                            PIC 9(8) COMP.
01 WS-WANTED                    PIC 9(9).
LINKAGE SECTION.
01 L-OP                         PIC X ANY LENGTH.
01 L-JSON                       PIC X ANY LENGTH.
01 L-PATH                       PIC X ANY LENGTH.
01 L-VALUE                      PIC X ANY LENGTH.
*> "count": out. "member": in, which member.
01 L-COUNT                      PIC 9(9).
*> "member": the member's name
01 L-KEY                        PIC X ANY LENGTH.
*> Every op: the type of the value at the path
01 L-TYPE                       PIC X ANY LENGTH.
PROCEDURE DIVISION USING L-OP L-JSON L-PATH L-VALUE L-COUNT
                         L-KEY L-TYPE.
    MOVE L-COUNT TO WS-WANTED
    MOVE SPACES TO L-VALUE L-KEY L-TYPE
    MOVE 0 TO L-COUNT
    MOVE 1 TO RETURN-CODE
    IF L-JSON = SPACES
        GOBACK
    END-IF
    MOVE FUNCTION LENGTH(FUNCTION TRIM(L-JSON TRAILING)) TO WS-END
    MOVE 1 TO P
    MOVE "Y" TO WS-OK
    PERFORM WALK-PATH
    IF WS-OK = "N" OR WS-FOUND = "N"
        GOBACK
    END-IF
    PERFORM SKIP-WS
    IF P > WS-END
        GOBACK
    END-IF
    EVALUATE L-OP
        WHEN "count"
            PERFORM SET-TYPE
            PERFORM COUNT-ITEMS
        WHEN "type"
            PERFORM SET-TYPE
            MOVE 0 TO RETURN-CODE
        WHEN "member"
            PERFORM MEMBER-AT
        WHEN OTHER
            PERFORM SET-TYPE
            PERFORM GET-VALUE
    END-EVALUATE
    GOBACK.

SET-TYPE.
    *> P is on a value: its first character says what it is
    EVALUATE L-JSON(P:1)
        WHEN '"'
            MOVE "string" TO L-TYPE
        WHEN "{"
            MOVE "object" TO L-TYPE
        WHEN "["
            MOVE "array" TO L-TYPE
        WHEN "t"
        WHEN "f"
            MOVE "boolean" TO L-TYPE
        WHEN "n"
            MOVE "null" TO L-TYPE
        WHEN OTHER
            MOVE "number" TO L-TYPE
    END-EVALUATE.

MEMBER-AT.
    *> P is on "{" (or the path named no object): move to member
    *> number WS-WANTED, give its name, then its value as "get" does
    IF L-JSON(P:1) NOT = "{" OR WS-WANTED = 0
        EXIT PARAGRAPH
    END-IF
    ADD 1 TO P
    PERFORM SKIP-WS
    IF P > WS-END OR L-JSON(P:1) = "}"
        EXIT PARAGRAPH
    END-IF
    MOVE 0 TO WS-AT
    PERFORM UNTIL WS-OK = "N"
        PERFORM SKIP-WS
        IF P > WS-END OR L-JSON(P:1) NOT = '"'
            EXIT PERFORM
        END-IF
        ADD 1 TO WS-AT
        PERFORM DECODE-STRING
        PERFORM SKIP-WS
        IF WS-OK = "N" OR P > WS-END OR L-JSON(P:1) NOT = ":"
            EXIT PERFORM
        END-IF
        ADD 1 TO P
        PERFORM SKIP-WS
        IF P > WS-END
            EXIT PERFORM
        END-IF
        IF WS-AT = WS-WANTED
            MOVE "N" TO WS-CUT
            IF WS-DECODED-LEN > 0
                MOVE WS-DECODED(1:WS-DECODED-LEN) TO L-KEY
                IF WS-DECODED-LEN > FUNCTION LENGTH(L-KEY)
                    MOVE "Y" TO WS-CUT
                END-IF
            END-IF
            PERFORM SET-TYPE
            *> RETURN-CODE 2 if the name or the value was cut off
            PERFORM GET-VALUE
            EXIT PERFORM
        END-IF
        PERFORM SKIP-VALUE
        PERFORM SKIP-WS
        IF WS-OK = "N" OR P > WS-END OR L-JSON(P:1) NOT = ","
            *> The end of the object, or broken JSON: no such member
            EXIT PERFORM
        END-IF
        ADD 1 TO P
    END-PERFORM.

WALK-PATH.
    *> Leaves P on the value the path names, WS-FOUND "Y"
    MOVE "Y" TO WS-FOUND
    IF L-PATH = SPACES
        EXIT PARAGRAPH
    END-IF
    MOVE FUNCTION LENGTH(FUNCTION TRIM(L-PATH TRAILING)) TO WS-PATH-LEN
    MOVE 1 TO WS-PATH-PTR
    PERFORM UNTIL WS-PATH-PTR > WS-PATH-LEN
        MOVE SPACES TO WS-SEGMENT
        MOVE 0 TO WS-SEGMENT-LEN
        UNSTRING L-PATH(1:WS-PATH-LEN) DELIMITED BY "."
            INTO WS-SEGMENT COUNT IN WS-SEGMENT-LEN
            WITH POINTER WS-PATH-PTR
        END-UNSTRING
        PERFORM SKIP-WS
        IF P > WS-END
            MOVE "N" TO WS-FOUND
            EXIT PARAGRAPH
        END-IF
        EVALUATE L-JSON(P:1)
            WHEN "{"
                PERFORM FIND-MEMBER
            WHEN "["
                PERFORM FIND-ITEM
            WHEN OTHER
                *> A string or number has nothing inside it
                MOVE "N" TO WS-FOUND
        END-EVALUATE
        IF WS-OK = "N" OR WS-FOUND = "N"
            EXIT PARAGRAPH
        END-IF
    END-PERFORM.

FIND-MEMBER.
    *> P is on "{": move it to the value of the member named
    *> WS-SEGMENT
    MOVE "N" TO WS-FOUND
    ADD 1 TO P
    PERFORM SKIP-WS
    IF P <= WS-END AND L-JSON(P:1) = "}"
        EXIT PARAGRAPH
    END-IF
    PERFORM UNTIL WS-OK = "N"
        PERFORM SKIP-WS
        IF P > WS-END OR L-JSON(P:1) NOT = '"'
            MOVE "N" TO WS-OK
            EXIT PERFORM
        END-IF
        PERFORM DECODE-STRING
        PERFORM SKIP-WS
        IF WS-OK = "N" OR P > WS-END OR L-JSON(P:1) NOT = ":"
            MOVE "N" TO WS-OK
            EXIT PERFORM
        END-IF
        ADD 1 TO P
        PERFORM SKIP-WS
        IF WS-DECODED-LEN = WS-SEGMENT-LEN
            IF WS-DECODED-LEN = 0
                MOVE "Y" TO WS-FOUND
            ELSE
                IF WS-DECODED(1:WS-DECODED-LEN)
                        = WS-SEGMENT(1:WS-SEGMENT-LEN)
                    MOVE "Y" TO WS-FOUND
                END-IF
            END-IF
        END-IF
        IF WS-FOUND = "Y"
            EXIT PERFORM
        END-IF
        PERFORM SKIP-VALUE
        PERFORM SKIP-WS
        IF WS-OK = "N" OR P > WS-END
            MOVE "N" TO WS-OK
            EXIT PERFORM
        END-IF
        IF L-JSON(P:1) = ","
            ADD 1 TO P
        ELSE
            *> "}": no such member
            EXIT PERFORM
        END-IF
    END-PERFORM.

FIND-ITEM.
    *> P is on "[": move it to item number WS-SEGMENT, counting from 0
    MOVE "N" TO WS-FOUND
    IF WS-SEGMENT-LEN = 0 OR WS-SEGMENT-LEN > 9
        EXIT PARAGRAPH
    END-IF
    IF WS-SEGMENT(1:WS-SEGMENT-LEN) IS NOT NUMERIC
        EXIT PARAGRAPH
    END-IF
    MOVE WS-SEGMENT(1:WS-SEGMENT-LEN) TO WS-INDEX
    ADD 1 TO P
    PERFORM SKIP-WS
    IF P <= WS-END AND L-JSON(P:1) = "]"
        EXIT PARAGRAPH
    END-IF
    MOVE 0 TO WS-AT
    PERFORM UNTIL WS-OK = "N"
        PERFORM SKIP-WS
        IF WS-AT = WS-INDEX
            MOVE "Y" TO WS-FOUND
            EXIT PERFORM
        END-IF
        PERFORM SKIP-VALUE
        PERFORM SKIP-WS
        IF WS-OK = "N" OR P > WS-END
            MOVE "N" TO WS-OK
            EXIT PERFORM
        END-IF
        IF L-JSON(P:1) = ","
            ADD 1 TO P
            ADD 1 TO WS-AT
        ELSE
            EXIT PERFORM
        END-IF
    END-PERFORM.

GET-VALUE.
    *> MEMBER-AT may have set WS-CUT for the name already
    IF L-OP NOT = "member"
        MOVE "N" TO WS-CUT
    END-IF
    EVALUATE L-JSON(P:1)
        WHEN '"'
            PERFORM DECODE-STRING
            IF WS-OK = "N"
                EXIT PARAGRAPH
            END-IF
            IF WS-DECODED-LEN > 0
                MOVE WS-DECODED(1:WS-DECODED-LEN) TO L-VALUE
                IF WS-DECODED-LEN > FUNCTION LENGTH(L-VALUE)
                    MOVE "Y" TO WS-CUT
                END-IF
            END-IF
        WHEN "n"
            *> null: Laravel gives null, here spaces
            CONTINUE
        WHEN OTHER
            MOVE P TO WS-START
            PERFORM SKIP-VALUE
            IF WS-OK = "N"
                EXIT PARAGRAPH
            END-IF
            COMPUTE WS-LEN = P - WS-START
            *> A byte at a time: cobc 3.2 warns, wrongly, about
            *> (start:length) on an ANY LENGTH field when both vary
            PERFORM VARYING I FROM 1 BY 1
                    UNTIL I > WS-LEN OR I > FUNCTION LENGTH(L-VALUE)
                MOVE L-JSON(WS-START + I - 1:1) TO L-VALUE(I:1)
            END-PERFORM
            IF WS-LEN > FUNCTION LENGTH(L-VALUE)
                MOVE "Y" TO WS-CUT
            END-IF
    END-EVALUATE
    IF WS-CUT = "Y"
        MOVE 2 TO RETURN-CODE
    ELSE
        MOVE 0 TO RETURN-CODE
    END-IF.

COUNT-ITEMS.
    IF L-JSON(P:1) NOT = "{" AND L-JSON(P:1) NOT = "["
        EXIT PARAGRAPH
    END-IF
    MOVE L-JSON(P:1) TO WS-C
    ADD 1 TO P
    PERFORM SKIP-WS
    IF P > WS-END
        EXIT PARAGRAPH
    END-IF
    IF L-JSON(P:1) = "}" OR L-JSON(P:1) = "]"
        MOVE 0 TO RETURN-CODE
        EXIT PARAGRAPH
    END-IF
    PERFORM UNTIL WS-OK = "N"
        PERFORM SKIP-WS
        IF WS-C = "{"
            *> Skip the member's name and its colon
            PERFORM SKIP-VALUE
            PERFORM SKIP-WS
            IF WS-OK = "N" OR P > WS-END OR L-JSON(P:1) NOT = ":"
                MOVE "N" TO WS-OK
                EXIT PERFORM
            END-IF
            ADD 1 TO P
            PERFORM SKIP-WS
        END-IF
        PERFORM SKIP-VALUE
        PERFORM SKIP-WS
        IF WS-OK = "N" OR P > WS-END
            MOVE "N" TO WS-OK
            EXIT PERFORM
        END-IF
        ADD 1 TO L-COUNT
        IF L-JSON(P:1) = ","
            ADD 1 TO P
        ELSE
            MOVE 0 TO RETURN-CODE
            EXIT PERFORM
        END-IF
    END-PERFORM
    IF WS-OK = "N"
        MOVE 0 TO L-COUNT
        MOVE 1 TO RETURN-CODE
    END-IF.

SKIP-WS.
    PERFORM UNTIL P > WS-END
        IF L-JSON(P:1) NOT = SPACE AND L-JSON(P:1) NOT = X"09"
           AND L-JSON(P:1) NOT = X"0A" AND L-JSON(P:1) NOT = X"0D"
            EXIT PERFORM
        END-IF
        ADD 1 TO P
    END-PERFORM.

SKIP-VALUE.
    *> P is on a value: move it just past the value's end
    IF P > WS-END
        MOVE "N" TO WS-OK
        EXIT PARAGRAPH
    END-IF
    EVALUATE L-JSON(P:1)
        WHEN '"'
            PERFORM SKIP-STRING
        WHEN "{"
        WHEN "["
            PERFORM SKIP-CONTAINER
        WHEN OTHER
            *> A number, true, false or null: up to the next , } ] or blank
            MOVE P TO WS-START
            PERFORM UNTIL P > WS-END
                IF L-JSON(P:1) = "," OR L-JSON(P:1) = "}"
                   OR L-JSON(P:1) = "]" OR L-JSON(P:1) = SPACE
                   OR L-JSON(P:1) = X"09" OR L-JSON(P:1) = X"0A"
                   OR L-JSON(P:1) = X"0D"
                    EXIT PERFORM
                END-IF
                ADD 1 TO P
            END-PERFORM
            IF P = WS-START
                MOVE "N" TO WS-OK
            END-IF
    END-EVALUATE.

SKIP-STRING.
    *> P is on the opening quote
    ADD 1 TO P
    PERFORM UNTIL P > WS-END
        EVALUATE L-JSON(P:1)
            WHEN "\"
                ADD 2 TO P
            WHEN '"'
                ADD 1 TO P
                EXIT PARAGRAPH
            WHEN OTHER
                ADD 1 TO P
        END-EVALUATE
    END-PERFORM
    *> No closing quote
    MOVE "N" TO WS-OK.

SKIP-CONTAINER.
    *> P is on "{" or "[": skip to after its partner, stepping over
    *> strings, so a "}" inside one doesn't count
    MOVE 0 TO WS-DEPTH
    PERFORM UNTIL P > WS-END
        EVALUATE L-JSON(P:1)
            WHEN '"'
                PERFORM SKIP-STRING
                IF WS-OK = "N"
                    EXIT PARAGRAPH
                END-IF
            WHEN "{"
            WHEN "["
                ADD 1 TO WS-DEPTH
                ADD 1 TO P
            WHEN "}"
            WHEN "]"
                SUBTRACT 1 FROM WS-DEPTH
                ADD 1 TO P
                IF WS-DEPTH = 0
                    EXIT PARAGRAPH
                END-IF
            WHEN OTHER
                ADD 1 TO P
        END-EVALUATE
    END-PERFORM
    MOVE "N" TO WS-OK.

DECODE-STRING.
    *> P is on the opening quote: the string, unescaped, goes into
    *> WS-DECODED, and P moves past the closing quote
    MOVE 0 TO WS-DECODED-LEN
    ADD 1 TO P
    PERFORM UNTIL P > WS-END
        EVALUATE L-JSON(P:1)
            WHEN '"'
                ADD 1 TO P
                EXIT PARAGRAPH
            WHEN "\"
                IF P + 1 > WS-END
                    EXIT PERFORM
                END-IF
                ADD 1 TO P
                EVALUATE L-JSON(P:1)
                    WHEN "n"
                        MOVE X"0A" TO WS-C
                        PERFORM DECODED-ADD
                    WHEN "r"
                        MOVE X"0D" TO WS-C
                        PERFORM DECODED-ADD
                    WHEN "t"
                        MOVE X"09" TO WS-C
                        PERFORM DECODED-ADD
                    WHEN "b"
                        MOVE X"08" TO WS-C
                        PERFORM DECODED-ADD
                    WHEN "f"
                        MOVE X"0C" TO WS-C
                        PERFORM DECODED-ADD
                    WHEN "u"
                        PERFORM DECODE-UNICODE
                        IF WS-OK = "N"
                            EXIT PARAGRAPH
                        END-IF
                        *> DECODE-UNICODE leaves P on the last hex digit
                    WHEN OTHER
                        *> \" \\ \/
                        MOVE L-JSON(P:1) TO WS-C
                        PERFORM DECODED-ADD
                END-EVALUATE
                ADD 1 TO P
            WHEN OTHER
                MOVE L-JSON(P:1) TO WS-C
                PERFORM DECODED-ADD
                ADD 1 TO P
        END-EVALUATE
    END-PERFORM
    MOVE "N" TO WS-OK.

DECODED-ADD.
    IF WS-DECODED-LEN < LENGTH OF WS-DECODED
        ADD 1 TO WS-DECODED-LEN
        MOVE WS-C TO WS-DECODED(WS-DECODED-LEN:1)
    END-IF.

DECODE-UNICODE.
    *> P is on the "u" of \uXXXX
    PERFORM READ-HEX4
    IF WS-OK = "N"
        EXIT PARAGRAPH
    END-IF
    MOVE WS-HEX-VALUE TO WS-CODE-POINT
    IF WS-CODE-POINT >= 55296 AND WS-CODE-POINT <= 56319
        *> A high surrogate: with the low one after it, one character
        *> past U+FFFF (an emoji); alone, U+FFFD
        IF P + 6 <= WS-END
            IF L-JSON(P + 1:2) = "\u"
                ADD 2 TO P
                PERFORM READ-HEX4
                IF WS-OK = "N"
                    EXIT PARAGRAPH
                END-IF
                MOVE WS-HEX-VALUE TO WS-LOW-SURROGATE
                IF WS-LOW-SURROGATE >= 56320 AND WS-LOW-SURROGATE <= 57343
                    COMPUTE WS-CODE-POINT = 65536
                        + (WS-CODE-POINT - 55296) * 1024
                        + (WS-LOW-SURROGATE - 56320)
                ELSE
                    MOVE 65533 TO WS-CODE-POINT
                END-IF
            ELSE
                MOVE 65533 TO WS-CODE-POINT
            END-IF
        ELSE
            MOVE 65533 TO WS-CODE-POINT
        END-IF
    ELSE
        IF WS-CODE-POINT >= 56320 AND WS-CODE-POINT <= 57343
            MOVE 65533 TO WS-CODE-POINT
        END-IF
    END-IF
    PERFORM ADD-UTF8.

READ-HEX4.
    *> P is on the "u": the four hex digits after it, P left on the last
    IF P + 4 > WS-END
        MOVE "N" TO WS-OK
        EXIT PARAGRAPH
    END-IF
    MOVE 0 TO WS-HEX-VALUE
    PERFORM 4 TIMES
        ADD 1 TO P
        MOVE L-JSON(P:1) TO WS-C
        EVALUATE TRUE
            WHEN WS-C >= "0" AND WS-C <= "9"
                COMPUTE WS-NIBBLE = FUNCTION ORD(WS-C) - FUNCTION ORD("0")
            WHEN WS-C >= "A" AND WS-C <= "F"
                COMPUTE WS-NIBBLE = FUNCTION ORD(WS-C) - FUNCTION ORD("A") + 10
            WHEN WS-C >= "a" AND WS-C <= "f"
                COMPUTE WS-NIBBLE = FUNCTION ORD(WS-C) - FUNCTION ORD("a") + 10
            WHEN OTHER
                MOVE "N" TO WS-OK
                EXIT PARAGRAPH
        END-EVALUATE
        COMPUTE WS-HEX-VALUE = WS-HEX-VALUE * 16 + WS-NIBBLE
    END-PERFORM.

ADD-UTF8.
    *> WS-CODE-POINT as UTF-8: one to four bytes. CHAR(n) is byte n - 1.
    EVALUATE TRUE
        WHEN WS-CODE-POINT < 128
            MOVE FUNCTION CHAR(WS-CODE-POINT + 1) TO WS-C
            PERFORM DECODED-ADD
        WHEN WS-CODE-POINT < 2048
            DIVIDE WS-CODE-POINT BY 64 GIVING WS-Q REMAINDER WS-R1
            COMPUTE WS-BYTE = 192 + WS-Q
            PERFORM ADD-BYTE
            COMPUTE WS-BYTE = 128 + WS-R1
            PERFORM ADD-BYTE
        WHEN WS-CODE-POINT < 65536
            DIVIDE WS-CODE-POINT BY 64 GIVING WS-Q REMAINDER WS-R1
            DIVIDE WS-Q BY 64 GIVING WS-Q REMAINDER WS-R2
            COMPUTE WS-BYTE = 224 + WS-Q
            PERFORM ADD-BYTE
            COMPUTE WS-BYTE = 128 + WS-R2
            PERFORM ADD-BYTE
            COMPUTE WS-BYTE = 128 + WS-R1
            PERFORM ADD-BYTE
        WHEN OTHER
            DIVIDE WS-CODE-POINT BY 64 GIVING WS-Q REMAINDER WS-R1
            DIVIDE WS-Q BY 64 GIVING WS-Q REMAINDER WS-R2
            DIVIDE WS-Q BY 64 GIVING WS-Q REMAINDER WS-R3
            COMPUTE WS-BYTE = 240 + WS-Q
            PERFORM ADD-BYTE
            COMPUTE WS-BYTE = 128 + WS-R3
            PERFORM ADD-BYTE
            COMPUTE WS-BYTE = 128 + WS-R2
            PERFORM ADD-BYTE
            COMPUTE WS-BYTE = 128 + WS-R1
            PERFORM ADD-BYTE
    END-EVALUATE.

ADD-BYTE.
    MOVE FUNCTION CHAR(WS-BYTE + 1) TO WS-C
    PERFORM DECODED-ADD.
END PROGRAM JsonQuery.


IDENTIFICATION DIVISION.
PROGRAM-ID. JsonValid.
*> RETURN-CODE 0 if L-JSON (trailing spaces aside) is one whole,
*> well-formed JSON value, as PHP's json_decode() would accept it:
*> no trailing commas, no single quotes, numbers without leading
*> zeros, only the escapes JSON has, no control characters or bad
*> UTF-8 inside strings, no half surrogate pairs, at most 512 levels
*> deep. RETURN-CODE 1 otherwise. JsonGet is lenient; this is not.
DATA DIVISION.
WORKING-STORAGE SECTION.
01 WS-END                       PIC 9(8) COMP.
01 P                            PIC 9(8) COMP.
01 WS-DEPTH                     PIC 9(4) COMP.
01 WS-STACK.
    05 WS-OPEN                  PIC X OCCURS 512 TIMES.
*> V: a value comes next. K: a member's name. A: a comma or a close.
01 WS-EXPECT                    PIC X.
01 WS-OK                        PIC X.
01 WS-C                         PIC X.
01 WS-BYTE                      PIC 9(4) COMP.
01 WS-DIGITS                    PIC 9(8) COMP.
01 WS-MORE                      PIC 9(4) COMP.
01 WS-LOW                       PIC 9(4) COMP.
01 WS-HIGH                      PIC 9(4) COMP.
01 WS-HEX-AT                    PIC 9(8) COMP.
01 WS-HEX-VALUE                 PIC 9(8) COMP.
01 WS-NIBBLE                    PIC S9(4) COMP.
01 I                            PIC 9(4) COMP.
LINKAGE SECTION.
01 L-JSON                       PIC X ANY LENGTH.
PROCEDURE DIVISION USING L-JSON.
    MOVE 1 TO RETURN-CODE
    IF L-JSON = SPACES
        GOBACK
    END-IF
    MOVE FUNCTION LENGTH(FUNCTION TRIM(L-JSON TRAILING)) TO WS-END
    MOVE 1 TO P
    MOVE 0 TO WS-DEPTH
    MOVE "V" TO WS-EXPECT
    MOVE "Y" TO WS-OK
    PERFORM UNTIL WS-OK = "N"
        PERFORM SKIP-WS
        IF P > WS-END
            EXIT PERFORM
        END-IF
        EVALUATE WS-EXPECT
            WHEN "V"
                PERFORM SCAN-VALUE
            WHEN "K"
                PERFORM SCAN-NAME
            WHEN OTHER
                PERFORM SCAN-AFTER
        END-EVALUATE
    END-PERFORM
    IF WS-OK = "Y" AND WS-EXPECT = "A" AND WS-DEPTH = 0
        MOVE 0 TO RETURN-CODE
    END-IF
    GOBACK.

SKIP-WS.
    PERFORM UNTIL P > WS-END
        IF L-JSON(P:1) NOT = SPACE AND L-JSON(P:1) NOT = X"09"
           AND L-JSON(P:1) NOT = X"0A" AND L-JSON(P:1) NOT = X"0D"
            EXIT PERFORM
        END-IF
        ADD 1 TO P
    END-PERFORM.

SCAN-VALUE.
    MOVE L-JSON(P:1) TO WS-C
    EVALUATE TRUE
        WHEN WS-C = "{" OR WS-C = "["
            IF WS-DEPTH >= 512
                MOVE "N" TO WS-OK
                EXIT PARAGRAPH
            END-IF
            ADD 1 TO WS-DEPTH
            MOVE WS-C TO WS-OPEN(WS-DEPTH)
            ADD 1 TO P
            PERFORM SKIP-WS
            IF P <= WS-END AND ((WS-C = "{" AND L-JSON(P:1) = "}")
                             OR (WS-C = "[" AND L-JSON(P:1) = "]"))
                *> {} or []
                ADD 1 TO P
                SUBTRACT 1 FROM WS-DEPTH
                MOVE "A" TO WS-EXPECT
            ELSE
                IF WS-C = "{"
                    MOVE "K" TO WS-EXPECT
                ELSE
                    MOVE "V" TO WS-EXPECT
                END-IF
            END-IF
        WHEN WS-C = '"'
            PERFORM SCAN-STRING
            MOVE "A" TO WS-EXPECT
        WHEN WS-C = "-" OR (WS-C >= "0" AND WS-C <= "9")
            PERFORM SCAN-NUMBER
            MOVE "A" TO WS-EXPECT
        WHEN WS-C = "t" AND P + 3 <= WS-END
            IF L-JSON(P:4) NOT = "true"
                MOVE "N" TO WS-OK
            END-IF
            ADD 4 TO P
            MOVE "A" TO WS-EXPECT
        WHEN WS-C = "f" AND P + 4 <= WS-END
            IF L-JSON(P:5) NOT = "false"
                MOVE "N" TO WS-OK
            END-IF
            ADD 5 TO P
            MOVE "A" TO WS-EXPECT
        WHEN WS-C = "n" AND P + 3 <= WS-END
            IF L-JSON(P:4) NOT = "null"
                MOVE "N" TO WS-OK
            END-IF
            ADD 4 TO P
            MOVE "A" TO WS-EXPECT
        WHEN OTHER
            MOVE "N" TO WS-OK
    END-EVALUATE.

SCAN-NAME.
    *> "name":
    IF L-JSON(P:1) NOT = '"'
        MOVE "N" TO WS-OK
        EXIT PARAGRAPH
    END-IF
    PERFORM SCAN-STRING
    IF WS-OK = "N"
        EXIT PARAGRAPH
    END-IF
    PERFORM SKIP-WS
    IF P > WS-END OR L-JSON(P:1) NOT = ":"
        MOVE "N" TO WS-OK
        EXIT PARAGRAPH
    END-IF
    ADD 1 TO P
    MOVE "V" TO WS-EXPECT.

SCAN-AFTER.
    *> After a value: more of the object or array, or its end. At
    *> the top level there must be nothing more at all.
    IF WS-DEPTH = 0
        MOVE "N" TO WS-OK
        EXIT PARAGRAPH
    END-IF
    EVALUATE TRUE
        WHEN L-JSON(P:1) = ","
            ADD 1 TO P
            IF WS-OPEN(WS-DEPTH) = "{"
                MOVE "K" TO WS-EXPECT
            ELSE
                MOVE "V" TO WS-EXPECT
            END-IF
        WHEN L-JSON(P:1) = "}" AND WS-OPEN(WS-DEPTH) = "{"
        WHEN L-JSON(P:1) = "]" AND WS-OPEN(WS-DEPTH) = "["
            ADD 1 TO P
            SUBTRACT 1 FROM WS-DEPTH
        WHEN OTHER
            MOVE "N" TO WS-OK
    END-EVALUATE.

SCAN-STRING.
    *> P is on the opening quote; leaves it past the closing one
    ADD 1 TO P
    PERFORM UNTIL WS-OK = "N"
        IF P > WS-END
            MOVE "N" TO WS-OK
            EXIT PERFORM
        END-IF
        MOVE L-JSON(P:1) TO WS-C
        COMPUTE WS-BYTE = FUNCTION ORD(WS-C) - 1
        EVALUATE TRUE
            WHEN WS-C = '"'
                ADD 1 TO P
                EXIT PERFORM
            WHEN WS-C = "\"
                PERFORM SCAN-ESCAPE
            WHEN WS-BYTE < 32
                *> A raw tab or line break must be written \t, \n
                MOVE "N" TO WS-OK
            WHEN WS-BYTE < 128
                ADD 1 TO P
            WHEN OTHER
                PERFORM SCAN-UTF8
        END-EVALUATE
    END-PERFORM.

SCAN-ESCAPE.
    *> P is on the backslash
    ADD 1 TO P
    IF P > WS-END
        MOVE "N" TO WS-OK
        EXIT PARAGRAPH
    END-IF
    EVALUATE L-JSON(P:1)
        WHEN '"'
        WHEN "\"
        WHEN "/"
        WHEN "b"
        WHEN "f"
        WHEN "n"
        WHEN "r"
        WHEN "t"
            ADD 1 TO P
        WHEN "u"
            MOVE P TO WS-HEX-AT
            PERFORM READ-HEX4
            IF WS-OK = "N"
                EXIT PARAGRAPH
            END-IF
            ADD 5 TO P
            EVALUATE TRUE
                WHEN WS-HEX-VALUE >= 55296 AND WS-HEX-VALUE <= 56319
                    *> The first half of a surrogate pair: the second
                    *> must follow, or json_decode() refuses the text
                    IF P + 5 > WS-END
                        MOVE "N" TO WS-OK
                        EXIT PARAGRAPH
                    END-IF
                    IF L-JSON(P:2) NOT = "\u"
                        MOVE "N" TO WS-OK
                        EXIT PARAGRAPH
                    END-IF
                    COMPUTE WS-HEX-AT = P + 1
                    PERFORM READ-HEX4
                    IF WS-OK = "N"
                        EXIT PARAGRAPH
                    END-IF
                    IF WS-HEX-VALUE < 56320 OR WS-HEX-VALUE > 57343
                        MOVE "N" TO WS-OK
                        EXIT PARAGRAPH
                    END-IF
                    ADD 6 TO P
                WHEN WS-HEX-VALUE >= 56320 AND WS-HEX-VALUE <= 57343
                    *> A second half on its own
                    MOVE "N" TO WS-OK
            END-EVALUATE
        WHEN OTHER
            MOVE "N" TO WS-OK
    END-EVALUATE.

READ-HEX4.
    *> WS-HEX-AT is on a "u": the four hex digits after it
    IF WS-HEX-AT + 4 > WS-END
        MOVE "N" TO WS-OK
        EXIT PARAGRAPH
    END-IF
    MOVE 0 TO WS-HEX-VALUE
    PERFORM VARYING I FROM 1 BY 1 UNTIL I > 4
        MOVE L-JSON(WS-HEX-AT + I:1) TO WS-C
        EVALUATE TRUE
            WHEN WS-C >= "0" AND WS-C <= "9"
                COMPUTE WS-NIBBLE = FUNCTION ORD(WS-C) - FUNCTION ORD("0")
            WHEN WS-C >= "A" AND WS-C <= "F"
                COMPUTE WS-NIBBLE = FUNCTION ORD(WS-C) - FUNCTION ORD("A") + 10
            WHEN WS-C >= "a" AND WS-C <= "f"
                COMPUTE WS-NIBBLE = FUNCTION ORD(WS-C) - FUNCTION ORD("a") + 10
            WHEN OTHER
                MOVE "N" TO WS-OK
                EXIT PARAGRAPH
        END-EVALUATE
        COMPUTE WS-HEX-VALUE = WS-HEX-VALUE * 16 + WS-NIBBLE
    END-PERFORM.

SCAN-UTF8.
    *> P is on a byte of 128 or more: the start of a well-formed
    *> UTF-8 sequence, or the string is refused. The first byte says
    *> how many follow and what the next may be (no overlong forms,
    *> no surrogates, nothing past U+10FFFF).
    MOVE 128 TO WS-LOW
    MOVE 191 TO WS-HIGH
    EVALUATE TRUE
        WHEN WS-BYTE >= 194 AND WS-BYTE <= 223
            MOVE 1 TO WS-MORE
        WHEN WS-BYTE = 224
            MOVE 2 TO WS-MORE
            MOVE 160 TO WS-LOW
        WHEN WS-BYTE = 237
            MOVE 2 TO WS-MORE
            MOVE 159 TO WS-HIGH
        WHEN WS-BYTE >= 225 AND WS-BYTE <= 239
            MOVE 2 TO WS-MORE
        WHEN WS-BYTE = 240
            MOVE 3 TO WS-MORE
            MOVE 144 TO WS-LOW
        WHEN WS-BYTE >= 241 AND WS-BYTE <= 243
            MOVE 3 TO WS-MORE
        WHEN WS-BYTE = 244
            MOVE 3 TO WS-MORE
            MOVE 143 TO WS-HIGH
        WHEN OTHER
            MOVE "N" TO WS-OK
            EXIT PARAGRAPH
    END-EVALUATE
    IF P + WS-MORE > WS-END
        MOVE "N" TO WS-OK
        EXIT PARAGRAPH
    END-IF
    PERFORM VARYING I FROM 1 BY 1 UNTIL I > WS-MORE
        COMPUTE WS-BYTE = FUNCTION ORD(L-JSON(P + I:1)) - 1
        IF WS-BYTE < WS-LOW OR WS-BYTE > WS-HIGH
            MOVE "N" TO WS-OK
            EXIT PARAGRAPH
        END-IF
        MOVE 128 TO WS-LOW
        MOVE 191 TO WS-HIGH
    END-PERFORM
    COMPUTE P = P + WS-MORE + 1.

SCAN-NUMBER.
    *> -?(0|[1-9][0-9]*)(\.[0-9]+)?([eE][+-]?[0-9]+)?
    IF L-JSON(P:1) = "-"
        ADD 1 TO P
    END-IF
    IF P > WS-END
        MOVE "N" TO WS-OK
        EXIT PARAGRAPH
    END-IF
    EVALUATE TRUE
        WHEN L-JSON(P:1) = "0"
            ADD 1 TO P
        WHEN L-JSON(P:1) >= "1" AND L-JSON(P:1) <= "9"
            PERFORM SCAN-DIGITS
        WHEN OTHER
            MOVE "N" TO WS-OK
            EXIT PARAGRAPH
    END-EVALUATE
    IF P <= WS-END
        IF L-JSON(P:1) = "."
            ADD 1 TO P
            PERFORM SCAN-DIGITS
            IF WS-DIGITS = 0
                MOVE "N" TO WS-OK
                EXIT PARAGRAPH
            END-IF
        END-IF
    END-IF
    IF P <= WS-END
        IF L-JSON(P:1) = "e" OR L-JSON(P:1) = "E"
            ADD 1 TO P
            IF P <= WS-END
                IF L-JSON(P:1) = "+" OR L-JSON(P:1) = "-"
                    ADD 1 TO P
                END-IF
            END-IF
            PERFORM SCAN-DIGITS
            IF WS-DIGITS = 0
                MOVE "N" TO WS-OK
            END-IF
        END-IF
    END-IF.

SCAN-DIGITS.
    MOVE 0 TO WS-DIGITS
    PERFORM UNTIL P > WS-END
        IF L-JSON(P:1) < "0" OR L-JSON(P:1) > "9"
            EXIT PERFORM
        END-IF
        ADD 1 TO P
        ADD 1 TO WS-DIGITS
    END-PERFORM.
END PROGRAM JsonValid.
