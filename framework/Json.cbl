*> ===============================================================
*> Json.cbl: reading JSON text by "dot" path, as data_get() and
*> $response->json('data.0.name') do.
*>   JsonGet     CALL "JsonGet" USING json "data.0.name" WS-NAME
*>   JsonCount   CALL "JsonCount" USING json "data" WS-COUNT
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
LINKAGE SECTION.
01 L-JSON                       PIC X ANY LENGTH.
01 L-PATH                       PIC X ANY LENGTH.
01 L-VALUE                      PIC X ANY LENGTH.
PROCEDURE DIVISION USING L-JSON L-PATH L-VALUE.
    CALL "JsonQuery" USING "get" L-JSON L-PATH L-VALUE WS-COUNT
    GOBACK.
END PROGRAM JsonGet.


IDENTIFICATION DIVISION.
PROGRAM-ID. JsonCount.
DATA DIVISION.
WORKING-STORAGE SECTION.
01 WS-VALUE                     PIC X.
LINKAGE SECTION.
01 L-JSON                       PIC X ANY LENGTH.
01 L-PATH                       PIC X ANY LENGTH.
01 L-COUNT                      PIC 9(9).
PROCEDURE DIVISION USING L-JSON L-PATH L-COUNT.
    *> How many items the array (or members the object) at the path
    *> has, to loop over "data.0", "data.1", ...
    *> RETURN-CODE 1: no array or object there.
    CALL "JsonQuery" USING "count" L-JSON L-PATH WS-VALUE L-COUNT
    GOBACK.
END PROGRAM JsonCount.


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
LINKAGE SECTION.
01 L-OP                         PIC X ANY LENGTH.
01 L-JSON                       PIC X ANY LENGTH.
01 L-PATH                       PIC X ANY LENGTH.
01 L-VALUE                      PIC X ANY LENGTH.
01 L-COUNT                      PIC 9(9).
PROCEDURE DIVISION USING L-OP L-JSON L-PATH L-VALUE L-COUNT.
    MOVE SPACES TO L-VALUE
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
    IF L-OP = "count"
        PERFORM COUNT-ITEMS
    ELSE
        PERFORM GET-VALUE
    END-IF
    GOBACK.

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
    MOVE "N" TO WS-CUT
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
