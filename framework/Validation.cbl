*> ===============================================================
*> Validation.cbl: $request->validate([...]).
*>   Rule             add "field" => "required|email|max:80"
*>   ValidateRequest  check every rule: the first error per field
*>                    goes in VALIDATION
*>   FailedValidation what Laravel's ValidationException does: for a
*>                    form, flash the errors to the session as
*>                    "errors.<field>" (read by @error and $errors)
*>                    and the input as "old.<field>" (old()), and
*>                    redirect back to the form; for an API client,
*>                    422 with {"message": ..., "errors": {...}}
*>   ValidationException  one error the controller found itself, such
*>                    as a wrong password, answered the same way:
*>                    ValidationException::withMessages([...])
*>   FlashErrors      the flashing, for FailedValidation
*>
*>     CALL "ValidateRequest" USING HTTP-REQUEST VALIDATION
*>     IF VAL-ERROR-COUNT > 0
*>         CALL "FailedValidation" USING HTTP-REQUEST VALIDATION
*>             HTTP-RESPONSE
*>         EXIT PARAGRAPH
*>     END-IF
*>
*> Rules: required, sometimes, nullable, string, integer, numeric,
*>        boolean, array, email, min:N, max:N, in:a,b,c,
*>        unique:table,column[,ignore-id], confirmed, lowercase.
*> min and max count characters, or the items of a JSON array, or,
*> with integer or numeric, compare the number itself.
*> ===============================================================

IDENTIFICATION DIVISION.
PROGRAM-ID. Rule.
DATA DIVISION.
LINKAGE SECTION.
COPY "validation.cpy".
01 L-FIELD                      PIC X ANY LENGTH.
01 L-RULES                      PIC X ANY LENGTH.
PROCEDURE DIVISION USING VALIDATION L-FIELD L-RULES.
    IF VAL-RULE-COUNT < 16
        ADD 1 TO VAL-RULE-COUNT
        MOVE L-FIELD TO VAL-FIELD(VAL-RULE-COUNT)
        MOVE L-RULES TO VAL-RULES(VAL-RULE-COUNT)
    END-IF
    GOBACK.
END PROGRAM Rule.


IDENTIFICATION DIVISION.
PROGRAM-ID. ValidateRequest.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "model.cpy".
01 R                            PIC 9(4) COMP.
01 I                            PIC 9(4) COMP.
01 WS-VALUE                     PIC X(256).
01 WS-VLEN                      PIC 9(4) COMP.
01 WS-CUT                       PIC X.
01 WS-LABEL                     PIC X(32).
01 WS-LABEL-LEN                 PIC 9(4) COMP.
01 WS-RULES-LEN                 PIC 9(4) COMP.
01 WS-PTR                       PIC 9(4) COMP.
01 WS-ONE-RULE                  PIC X(128).
01 WS-RULE-NAME                 PIC X(32).
01 WS-RULE-PARAM                PIC X(96).
01 WS-N                         PIC 9(6).
01 WS-N-EDIT                    PIC Z(5)9.
01 WS-N-TEXT                    PIC X(6).
01 WS-N-LEN                     PIC 9(4) COMP.
01 WS-FAILED                    PIC X.
01 WS-MSG                       PIC X(160).
01 WS-AT-COUNT                  PIC 9(4) COMP.
01 WS-SPACE-COUNT               PIC 9(4) COMP.
01 WS-AT-POS                    PIC 9(4) COMP.
01 WS-DOMAIN                    PIC X(256).
01 WS-DOMAIN-LEN                PIC 9(4) COMP.
01 WS-DOT-COUNT                 PIC 9(4) COMP.
01 WS-OK                        PIC X.
01 WS-TABLE                     PIC X(32).
01 WS-COLUMN                    PIC X(32).
01 WS-TABLE-LEN                 PIC 9(4) COMP.
01 WS-MODEL                     PIC X(31).
01 WS-IGNORE-ID                 PIC X(32).
01 WS-CHOICE                    PIC X(96).
01 WS-CHOICE-PTR                PIC 9(4) COMP.
01 WS-PARAM-LEN                 PIC 9(4) COMP.
01 WS-CONFIRMATION-KEY          PIC X(48).
*> The input's type (string, or from JSON: number, boolean, null,
*> array, object), and whether it was sent at all
01 WS-TYPE                      PIC X(7).
01 WS-PRESENT                   PIC X.
*> What the field's rules say about it as a whole
01 WS-SOMETIMES                 PIC X.
01 WS-NUMERIC-RULE              PIC X.
*> Numbers, for numeric min and max: doubles, so 1e300 can't wrap
*> round to something small
01 WS-NUMBER                    USAGE COMP-2.
01 WS-LIMIT                     USAGE COMP-2.
01 WS-POWER                     USAGE COMP-2.
01 WS-STEP                      PIC S9(9) COMP.
01 WS-EXPONENT                  PIC S9(9) COMP.
01 WS-EXPONENT-TEXT             PIC X(4).
01 WS-EXPONENT-SIGN             PIC S9 COMP.
01 WS-SIGN                      PIC S9 COMP.
01 WS-SIGNIFICAND               PIC 9(18) COMP.
01 WS-SIGNIFICANT               PIC 9(4) COMP.
01 WS-SCALE                     PIC S9(9) COMP.
01 WS-MANTISSA-DIGITS           PIC 9(4) COMP.
01 WS-POS                       PIC 9(4) COMP.
01 WS-DIGITS                    PIC 9(4) COMP.
01 WS-ITEMS                     PIC 9(9).
LINKAGE SECTION.
COPY "request.cpy".
COPY "validation.cpy".
PROCEDURE DIVISION USING HTTP-REQUEST VALIDATION.
    MOVE 0 TO VAL-ERROR-COUNT
    PERFORM VARYING R FROM 1 BY 1 UNTIL R > VAL-RULE-COUNT
        PERFORM VALIDATE-FIELD
    END-PERFORM
    GOBACK.

VALIDATE-FIELD.
    MOVE SPACES TO WS-VALUE
    MOVE "string" TO WS-TYPE
    MOVE "N" TO WS-CUT WS-PRESENT
    PERFORM VARYING I FROM 1 BY 1 UNTIL I > REQ-INPUT-COUNT
        IF REQ-INPUT-KEY(I) = VAL-FIELD(R)
            MOVE REQ-INPUT-VAL(I) TO WS-VALUE
            MOVE REQ-INPUT-CUT(I) TO WS-CUT
            MOVE "Y" TO WS-PRESENT
            IF REQ-INPUT-TYPE(I) NOT = SPACES
                MOVE REQ-INPUT-TYPE(I) TO WS-TYPE
            END-IF
            EXIT PERFORM
        END-IF
    END-PERFORM
    PERFORM SCAN-RULES
    *> sometimes: a field that wasn't sent isn't checked (a PATCH)
    IF WS-SOMETIMES = "Y" AND WS-PRESENT = "N"
        EXIT PARAGRAPH
    END-IF
    MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-VALUE TRAILING)) TO WS-VLEN
    IF WS-VALUE = SPACES
        MOVE 0 TO WS-VLEN
    END-IF
    *> [] and {} are as empty as "" to required
    IF (WS-TYPE = "array" OR WS-TYPE = "object") AND WS-CUT NOT = "Y"
        CALL "JsonCount" USING WS-VALUE " " WS-ITEMS
        IF WS-ITEMS = 0
            MOVE 0 TO WS-VLEN
        END-IF
    END-IF
    *> "first_name" reads as "first name" in messages
    MOVE VAL-FIELD(R) TO WS-LABEL
    INSPECT WS-LABEL CONVERTING "_" TO " "
    MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-LABEL TRAILING)) TO WS-LABEL-LEN
    MOVE "N" TO WS-FAILED

    *> The value arrived longer than the request buffer and was cut
    *> off. Never let a truncated value pass as if it were whole.
    IF WS-CUT = "Y"
        MOVE LENGTH OF REQ-INPUT-VAL(1) TO WS-N
        PERFORM FORMAT-N
        MOVE SPACES TO WS-MSG
        STRING "The " WS-LABEL(1:WS-LABEL-LEN)
               " field must not be greater than "
               WS-N-TEXT(1:WS-N-LEN) " characters."
            DELIMITED BY SIZE INTO WS-MSG
        END-STRING
        PERFORM ADD-ERROR
        EXIT PARAGRAPH
    END-IF

    MOVE FUNCTION LENGTH(FUNCTION TRIM(VAL-RULES(R) TRAILING))
        TO WS-RULES-LEN
    MOVE 1 TO WS-PTR
    PERFORM UNTIL WS-PTR > WS-RULES-LEN OR WS-FAILED = "Y"
        MOVE SPACES TO WS-ONE-RULE WS-RULE-NAME WS-RULE-PARAM
        UNSTRING VAL-RULES(R)(1:WS-RULES-LEN) DELIMITED BY "|"
            INTO WS-ONE-RULE
            WITH POINTER WS-PTR
        END-UNSTRING
        UNSTRING WS-ONE-RULE DELIMITED BY ":"
            INTO WS-RULE-NAME WS-RULE-PARAM
        END-UNSTRING
        PERFORM APPLY-RULE
    END-PERFORM.

SCAN-RULES.
    *> sometimes, and integer or numeric, change how the field's
    *> other rules work, wherever they are in the list
    MOVE "N" TO WS-SOMETIMES WS-NUMERIC-RULE
    MOVE FUNCTION LENGTH(FUNCTION TRIM(VAL-RULES(R) TRAILING))
        TO WS-RULES-LEN
    MOVE 1 TO WS-PTR
    PERFORM UNTIL WS-PTR > WS-RULES-LEN
        MOVE SPACES TO WS-ONE-RULE WS-RULE-NAME
        UNSTRING VAL-RULES(R)(1:WS-RULES-LEN) DELIMITED BY "|"
            INTO WS-ONE-RULE
            WITH POINTER WS-PTR
        END-UNSTRING
        UNSTRING WS-ONE-RULE DELIMITED BY ":" INTO WS-RULE-NAME
        END-UNSTRING
        EVALUATE WS-RULE-NAME
            WHEN "sometimes"
                MOVE "Y" TO WS-SOMETIMES
            WHEN "integer"
            WHEN "numeric"
                MOVE "Y" TO WS-NUMERIC-RULE
        END-EVALUATE
    END-PERFORM.

APPLY-RULE.
    *> As in Laravel, an empty optional field skips every rule but "required"
    IF WS-VLEN = 0 AND WS-RULE-NAME NOT = "required"
        EXIT PARAGRAPH
    END-IF
    MOVE SPACES TO WS-MSG
    EVALUATE WS-RULE-NAME
        WHEN "required"
            IF WS-VLEN = 0
                STRING "The " WS-LABEL(1:WS-LABEL-LEN)
                       " field is required."
                    DELIMITED BY SIZE INTO WS-MSG
                END-STRING
            END-IF
        WHEN "nullable"
        WHEN "sometimes"
            *> Empty optional fields already skip their rules, and
            *> sometimes was dealt with before any rule ran
            CONTINUE
        WHEN "string"
            *> Form input is always a string; JSON can send 36 or true
            IF WS-TYPE NOT = "string"
                STRING "The " WS-LABEL(1:WS-LABEL-LEN)
                       " field must be a string."
                    DELIMITED BY SIZE INTO WS-MSG
                END-STRING
            END-IF
        WHEN "array"
            IF WS-TYPE NOT = "array" AND WS-TYPE NOT = "object"
                STRING "The " WS-LABEL(1:WS-LABEL-LEN)
                       " field must be an array."
                    DELIMITED BY SIZE INTO WS-MSG
                END-STRING
            END-IF
        WHEN "integer"
            PERFORM CHECK-INTEGER
            IF WS-OK = "N"
                STRING "The " WS-LABEL(1:WS-LABEL-LEN)
                       " field must be an integer."
                    DELIMITED BY SIZE INTO WS-MSG
                END-STRING
            END-IF
        WHEN "boolean"
            *> Laravel accepts true, false, 1, 0, "1" and "0"; a form
            *> can only send the last two. JSON's true and false are
            *> "1" and "0" by now.
            IF (WS-VALUE NOT = "0" AND WS-VALUE NOT = "1")
               OR WS-TYPE = "array" OR WS-TYPE = "object"
                STRING "The " WS-LABEL(1:WS-LABEL-LEN)
                       " field must be true or false."
                    DELIMITED BY SIZE INTO WS-MSG
                END-STRING
            END-IF
        WHEN "in"
            PERFORM CHECK-IN
            IF WS-OK = "N"
                STRING "The selected " WS-LABEL(1:WS-LABEL-LEN)
                       " is invalid."
                    DELIMITED BY SIZE INTO WS-MSG
                END-STRING
            END-IF
        WHEN "max"
        WHEN "min"
            PERFORM CHECK-SIZE
        WHEN "numeric"
            PERFORM CHECK-NUMERIC
            IF WS-OK = "N"
                STRING "The " WS-LABEL(1:WS-LABEL-LEN)
                       " field must be a number."
                    DELIMITED BY SIZE INTO WS-MSG
                END-STRING
            END-IF
        WHEN "email"
            PERFORM CHECK-EMAIL
            IF WS-OK = "N"
                STRING "The " WS-LABEL(1:WS-LABEL-LEN)
                       " field must be a valid email address."
                    DELIMITED BY SIZE INTO WS-MSG
                END-STRING
            END-IF
        WHEN "unique"
            PERFORM CHECK-UNIQUE
        WHEN "lowercase"
            IF WS-VALUE(1:WS-VLEN)
                    NOT = FUNCTION LOWER-CASE(WS-VALUE(1:WS-VLEN))
                STRING "The " WS-LABEL(1:WS-LABEL-LEN)
                       " field must be lowercase."
                    DELIMITED BY SIZE INTO WS-MSG
                END-STRING
            END-IF
        WHEN "confirmed"
            PERFORM CHECK-CONFIRMED
            IF WS-OK = "N"
                STRING "The " WS-LABEL(1:WS-LABEL-LEN)
                       " field confirmation does not match."
                    DELIMITED BY SIZE INTO WS-MSG
                END-STRING
            END-IF
        WHEN OTHER
            STRING "Validation rule [" DELIMITED BY SIZE
                   WS-RULE-NAME DELIMITED BY SPACE
                   "] does not exist." DELIMITED BY SIZE
                INTO WS-MSG
            END-STRING
    END-EVALUATE
    IF WS-MSG NOT = SPACES
        PERFORM ADD-ERROR
    END-IF.

CHECK-SIZE.
    *> max:N and min:N measure what Laravel's getSize() does: a JSON
    *> array's items; a number, if the field must be one; else the
    *> length (in bytes here, to stay in step with the columns)
    EVALUATE TRUE
        WHEN WS-TYPE = "array" OR WS-TYPE = "object"
            CALL "JsonCount" USING WS-VALUE " " WS-ITEMS
            MOVE FUNCTION NUMVAL(WS-RULE-PARAM) TO WS-N
            PERFORM FORMAT-N
            IF WS-RULE-NAME = "max" AND WS-ITEMS > WS-N
                STRING "The " WS-LABEL(1:WS-LABEL-LEN)
                       " field must not have more than "
                       WS-N-TEXT(1:WS-N-LEN) " items."
                    DELIMITED BY SIZE INTO WS-MSG
                END-STRING
            END-IF
            IF WS-RULE-NAME = "min" AND WS-ITEMS < WS-N
                STRING "The " WS-LABEL(1:WS-LABEL-LEN)
                       " field must have at least "
                       WS-N-TEXT(1:WS-N-LEN) " items."
                    DELIMITED BY SIZE INTO WS-MSG
                END-STRING
            END-IF
        WHEN WS-NUMERIC-RULE = "Y"
            PERFORM CHECK-NUMERIC
            IF WS-OK = "N"
                *> The numeric rule says so already
                EXIT PARAGRAPH
            END-IF
            PERFORM NUMBER-VALUE
            COMPUTE WS-LIMIT = FUNCTION NUMVAL(WS-RULE-PARAM)
            IF WS-RULE-NAME = "max" AND WS-NUMBER > WS-LIMIT
                STRING "The " WS-LABEL(1:WS-LABEL-LEN)
                       " field must not be greater than "
                       FUNCTION TRIM(WS-RULE-PARAM) "."
                    DELIMITED BY SIZE INTO WS-MSG
                END-STRING
            END-IF
            IF WS-RULE-NAME = "min" AND WS-NUMBER < WS-LIMIT
                STRING "The " WS-LABEL(1:WS-LABEL-LEN)
                       " field must be at least "
                       FUNCTION TRIM(WS-RULE-PARAM) "."
                    DELIMITED BY SIZE INTO WS-MSG
                END-STRING
            END-IF
        WHEN OTHER
            MOVE FUNCTION NUMVAL(WS-RULE-PARAM) TO WS-N
            PERFORM FORMAT-N
            IF WS-RULE-NAME = "max" AND WS-VLEN > WS-N
                STRING "The " WS-LABEL(1:WS-LABEL-LEN)
                       " field must not be greater than "
                       WS-N-TEXT(1:WS-N-LEN) " characters."
                    DELIMITED BY SIZE INTO WS-MSG
                END-STRING
            END-IF
            IF WS-RULE-NAME = "min" AND WS-VLEN < WS-N
                STRING "The " WS-LABEL(1:WS-LABEL-LEN)
                       " field must be at least "
                       WS-N-TEXT(1:WS-N-LEN) " characters."
                    DELIMITED BY SIZE INTO WS-MSG
                END-STRING
            END-IF
    END-EVALUATE.

CHECK-NUMERIC.
    *> PHP's is_numeric(): [+-] digits [. digits] [e [+-] digits], or
    *> a JSON number; never true, false or an array
    MOVE "N" TO WS-OK
    IF WS-TYPE = "number"
        MOVE "Y" TO WS-OK
        EXIT PARAGRAPH
    END-IF
    IF WS-TYPE NOT = "string" OR WS-VLEN = 0
        EXIT PARAGRAPH
    END-IF
    MOVE 1 TO WS-POS
    IF WS-VALUE(1:1) = "+" OR WS-VALUE(1:1) = "-"
        ADD 1 TO WS-POS
    END-IF
    PERFORM SKIP-DIGITS
    MOVE WS-DIGITS TO WS-MANTISSA-DIGITS
    IF WS-POS <= WS-VLEN
        IF WS-VALUE(WS-POS:1) = "."
            ADD 1 TO WS-POS
            PERFORM SKIP-DIGITS
            ADD WS-DIGITS TO WS-MANTISSA-DIGITS
        END-IF
    END-IF
    IF WS-MANTISSA-DIGITS = 0
        EXIT PARAGRAPH
    END-IF
    IF WS-POS <= WS-VLEN
        IF WS-VALUE(WS-POS:1) = "e" OR WS-VALUE(WS-POS:1) = "E"
            ADD 1 TO WS-POS
            IF WS-POS <= WS-VLEN
                IF WS-VALUE(WS-POS:1) = "+" OR WS-VALUE(WS-POS:1) = "-"
                    ADD 1 TO WS-POS
                END-IF
            END-IF
            PERFORM SKIP-DIGITS
            IF WS-DIGITS = 0
                EXIT PARAGRAPH
            END-IF
        END-IF
    END-IF
    IF WS-POS > WS-VLEN
        MOVE "Y" TO WS-OK
    END-IF.

CHECK-INTEGER.
    *> filter_var($value, FILTER_VALIDATE_INT): [+-] then 0 or digits
    *> without a leading zero, that fit in 64 bits (here: 18 digits)
    MOVE "N" TO WS-OK
    IF (WS-TYPE NOT = "string" AND WS-TYPE NOT = "number")
       OR WS-VLEN = 0
        EXIT PARAGRAPH
    END-IF
    MOVE 1 TO WS-POS
    IF WS-VALUE(1:1) = "+" OR WS-VALUE(1:1) = "-"
        ADD 1 TO WS-POS
    END-IF
    IF WS-POS > WS-VLEN
        EXIT PARAGRAPH
    END-IF
    IF WS-VALUE(WS-POS:1) = "0"
        IF WS-POS = WS-VLEN
            MOVE "Y" TO WS-OK
        END-IF
        EXIT PARAGRAPH
    END-IF
    PERFORM SKIP-DIGITS
    IF WS-POS > WS-VLEN AND WS-DIGITS > 0 AND WS-DIGITS <= 18
        MOVE "Y" TO WS-OK
    END-IF.

SKIP-DIGITS.
    MOVE 0 TO WS-DIGITS
    PERFORM UNTIL WS-POS > WS-VLEN
        IF WS-VALUE(WS-POS:1) < "0" OR WS-VALUE(WS-POS:1) > "9"
            EXIT PERFORM
        END-IF
        ADD 1 TO WS-POS
        ADD 1 TO WS-DIGITS
    END-PERFORM.

NUMBER-VALUE.
    *> WS-VALUE, already numeric, as a double, built from its first
    *> 17 significant digits and a power of ten. NUMVAL-F can't be
    *> trusted with 200 digits or 1e400, and "too big" must never
    *> come back small enough to pass a max. Past 1e300 is 1e300.
    MOVE 1 TO WS-SIGN WS-POS
    MOVE 0 TO WS-SIGNIFICAND WS-SIGNIFICANT WS-SCALE WS-EXPONENT
    IF WS-VALUE(1:1) = "-"
        MOVE -1 TO WS-SIGN
    END-IF
    IF WS-VALUE(1:1) = "-" OR WS-VALUE(1:1) = "+"
        ADD 1 TO WS-POS
    END-IF
    PERFORM UNTIL WS-POS > WS-VLEN
        IF WS-VALUE(WS-POS:1) < "0" OR WS-VALUE(WS-POS:1) > "9"
            EXIT PERFORM
        END-IF
        IF WS-SIGNIFICANT < 17
            PERFORM TAKE-DIGIT
        ELSE
            *> A digit of the whole part that doesn't fit: x10
            ADD 1 TO WS-SCALE
        END-IF
        ADD 1 TO WS-POS
    END-PERFORM
    IF WS-POS <= WS-VLEN
        IF WS-VALUE(WS-POS:1) = "."
            ADD 1 TO WS-POS
            PERFORM UNTIL WS-POS > WS-VLEN
                IF WS-VALUE(WS-POS:1) < "0" OR WS-VALUE(WS-POS:1) > "9"
                    EXIT PERFORM
                END-IF
                IF WS-SIGNIFICANT < 17
                    PERFORM TAKE-DIGIT
                    SUBTRACT 1 FROM WS-SCALE
                END-IF
                ADD 1 TO WS-POS
            END-PERFORM
        END-IF
    END-IF
    IF WS-POS < WS-VLEN
        *> e, then the exponent: more than four digits is out of
        *> range either way
        ADD 1 TO WS-POS
        MOVE 1 TO WS-EXPONENT-SIGN
        IF WS-VALUE(WS-POS:1) = "-"
            MOVE -1 TO WS-EXPONENT-SIGN
        END-IF
        IF WS-VALUE(WS-POS:1) = "+" OR WS-VALUE(WS-POS:1) = "-"
            ADD 1 TO WS-POS
        END-IF
        IF WS-VLEN - WS-POS + 1 > 4
            MOVE 9999 TO WS-EXPONENT
        ELSE
            MOVE WS-VALUE(WS-POS:WS-VLEN - WS-POS + 1) TO WS-EXPONENT-TEXT
            MOVE FUNCTION NUMVAL(WS-EXPONENT-TEXT) TO WS-EXPONENT
        END-IF
        COMPUTE WS-SCALE = WS-SCALE + WS-EXPONENT-SIGN * WS-EXPONENT
    END-IF
    *> No "10 ** n" here: GnuCOBOL quietly makes 10 ** 300 and
    *> 10 ** -280 zero. Times or divided by ten, n times, does not.
    EVALUATE TRUE
        WHEN WS-SIGNIFICAND = 0
            MOVE 0 TO WS-NUMBER
        WHEN WS-SIGNIFICANT + WS-SCALE > 300
            MOVE 1.0E300 TO WS-NUMBER
        WHEN WS-SIGNIFICANT + WS-SCALE < -300
            MOVE 0 TO WS-NUMBER
        WHEN WS-SCALE >= 0
            MOVE WS-SIGNIFICAND TO WS-NUMBER
            PERFORM WS-SCALE TIMES
                COMPUTE WS-NUMBER = WS-NUMBER * 10
            END-PERFORM
        WHEN OTHER
            *> One division by an exact power of ten (up to 10^22, as
            *> a double holds those exactly), so 0.33 is NUMVAL's 0.33
            MOVE WS-SIGNIFICAND TO WS-NUMBER
            MOVE 1 TO WS-POWER
            PERFORM VARYING WS-STEP FROM 1 BY 1
                    UNTIL WS-STEP > 0 - WS-SCALE OR WS-STEP > 22
                COMPUTE WS-POWER = WS-POWER * 10
            END-PERFORM
            COMPUTE WS-NUMBER = WS-NUMBER / WS-POWER
            PERFORM VARYING WS-STEP FROM 23 BY 1
                    UNTIL WS-STEP > 0 - WS-SCALE
                COMPUTE WS-NUMBER = WS-NUMBER / 10
            END-PERFORM
    END-EVALUATE
    IF WS-SIGN < 0
        COMPUTE WS-NUMBER = 0 - WS-NUMBER
    END-IF.

TAKE-DIGIT.
    *> One more digit of the significand; leading zeros don't count
    COMPUTE WS-SIGNIFICAND = WS-SIGNIFICAND * 10
        + FUNCTION ORD(WS-VALUE(WS-POS:1)) - FUNCTION ORD("0")
    IF WS-SIGNIFICAND > 0
        ADD 1 TO WS-SIGNIFICANT
    END-IF.

CHECK-EMAIL.
    *> one "@", no spaces, something before it, a dotted domain after it
    MOVE "N" TO WS-OK
    MOVE 0 TO WS-AT-COUNT WS-SPACE-COUNT
    INSPECT WS-VALUE(1:WS-VLEN) TALLYING
        WS-AT-COUNT FOR ALL "@"
        WS-SPACE-COUNT FOR ALL SPACE
    IF WS-AT-COUNT NOT = 1 OR WS-SPACE-COUNT NOT = 0
        EXIT PARAGRAPH
    END-IF
    MOVE 0 TO WS-AT-POS
    INSPECT WS-VALUE(1:WS-VLEN) TALLYING WS-AT-POS
        FOR CHARACTERS BEFORE INITIAL "@"
    IF WS-AT-POS = 0 OR WS-VLEN - WS-AT-POS - 1 < 3
        EXIT PARAGRAPH
    END-IF
    COMPUTE WS-DOMAIN-LEN = WS-VLEN - WS-AT-POS - 1
    MOVE WS-VALUE(WS-AT-POS + 2:WS-DOMAIN-LEN) TO WS-DOMAIN
    MOVE 0 TO WS-DOT-COUNT
    INSPECT WS-DOMAIN(1:WS-DOMAIN-LEN) TALLYING WS-DOT-COUNT FOR ALL "."
    IF WS-DOT-COUNT > 0
       AND WS-DOMAIN(1:1) NOT = "."
       AND WS-DOMAIN(WS-DOMAIN-LEN:1) NOT = "."
        MOVE "Y" TO WS-OK
    END-IF.

CHECK-CONFIRMED.
    *> password -> password_confirmation must be the same, whole
    MOVE "N" TO WS-OK
    MOVE SPACES TO WS-CONFIRMATION-KEY
    STRING VAL-FIELD(R) DELIMITED BY SPACE
           "_confirmation" DELIMITED BY SIZE
        INTO WS-CONFIRMATION-KEY
    END-STRING
    PERFORM VARYING I FROM 1 BY 1 UNTIL I > REQ-INPUT-COUNT
        IF REQ-INPUT-KEY(I) = WS-CONFIRMATION-KEY
            IF REQ-INPUT-VAL(I) = WS-VALUE AND REQ-INPUT-CUT(I) NOT = "Y"
                MOVE "Y" TO WS-OK
            END-IF
            EXIT PERFORM
        END-IF
    END-PERFORM.

CHECK-IN.
    *> in:member,editor,admin -> the value must be one of the list
    MOVE "N" TO WS-OK
    MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-RULE-PARAM TRAILING))
        TO WS-PARAM-LEN
    MOVE 1 TO WS-CHOICE-PTR
    PERFORM UNTIL WS-CHOICE-PTR > WS-PARAM-LEN OR WS-OK = "Y"
        MOVE SPACES TO WS-CHOICE
        UNSTRING WS-RULE-PARAM(1:WS-PARAM-LEN) DELIMITED BY ","
            INTO WS-CHOICE
            WITH POINTER WS-CHOICE-PTR
        END-UNSTRING
        IF WS-CHOICE = WS-VALUE
            MOVE "Y" TO WS-OK
        END-IF
    END-PERFORM.

CHECK-UNIQUE.
    *> unique:users,email -> ask the User model whether the value exists.
    *> unique:users,email,7 -> ...in any row but id 7 (an edit form
    *> may keep its own email).
    MOVE SPACES TO WS-TABLE WS-COLUMN WS-IGNORE-ID
    UNSTRING WS-RULE-PARAM DELIMITED BY ","
        INTO WS-TABLE WS-COLUMN WS-IGNORE-ID
    END-UNSTRING
    IF WS-COLUMN = SPACES
        MOVE VAL-FIELD(R) TO WS-COLUMN
    END-IF
    PERFORM TABLE-TO-MODEL
    INITIALIZE MODEL-CALL
    MOVE "exists" TO MC-OP
    MOVE WS-COLUMN TO MC-FIELD
    MOVE WS-VALUE TO MC-VALUE
    CALL WS-MODEL USING MODEL-CALL
        ON EXCEPTION
            STRING "Model [" DELIMITED BY SIZE
                   WS-MODEL DELIMITED BY SPACE
                   "] for unique:" DELIMITED BY SIZE
                   WS-TABLE DELIMITED BY SPACE
                   " does not exist." DELIMITED BY SIZE
                INTO MC-ERROR
            END-STRING
    END-CALL
    EVALUATE TRUE
        WHEN MC-ERROR NOT = SPACES
            MOVE MC-ERROR TO WS-MSG
        WHEN MC-WAS-FOUND
            IF WS-IGNORE-ID = SPACES
               OR FUNCTION TRIM(MC-ID) NOT = FUNCTION TRIM(WS-IGNORE-ID)
                STRING "The " WS-LABEL(1:WS-LABEL-LEN)
                       " has already been taken."
                    DELIMITED BY SIZE INTO WS-MSG
                END-STRING
            END-IF
    END-EVALUATE.

TABLE-TO-MODEL.
    *> Convention over configuration: table "users" -> program "User".
    *> (Laravel's pluralizer is smarter; this only drops a final "s".)
    MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-TABLE TRAILING)) TO WS-TABLE-LEN
    MOVE SPACES TO WS-MODEL
    IF WS-TABLE-LEN > 1
        IF WS-TABLE(WS-TABLE-LEN:1) = "s"
            SUBTRACT 1 FROM WS-TABLE-LEN
        END-IF
    END-IF
    IF WS-TABLE-LEN > 0
        MOVE WS-TABLE(1:WS-TABLE-LEN) TO WS-MODEL
        MOVE FUNCTION UPPER-CASE(WS-MODEL(1:1)) TO WS-MODEL(1:1)
    END-IF.

FORMAT-N.
    MOVE WS-N TO WS-N-EDIT
    MOVE FUNCTION TRIM(WS-N-EDIT) TO WS-N-TEXT
    MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-N-EDIT)) TO WS-N-LEN.

ADD-ERROR.
    MOVE "Y" TO WS-FAILED
    IF VAL-ERROR-COUNT < 16
        ADD 1 TO VAL-ERROR-COUNT
        MOVE VAL-FIELD(R) TO VAL-ERROR-FIELD(VAL-ERROR-COUNT)
        MOVE WS-MSG TO VAL-ERROR-MSG(VAL-ERROR-COUNT)
    END-IF.
END PROGRAM ValidateRequest.


IDENTIFICATION DIVISION.
PROGRAM-ID. FlashErrors.
DATA DIVISION.
WORKING-STORAGE SECTION.
01 I                            PIC 9(4) COMP.
01 WS-KEY                       PIC X(48).
01 WS-COUNT-EDIT                PIC Z(3)9.
01 WS-COUNT-TEXT                PIC X(4).
01 WS-MATCHES                   PIC 9(4) COMP.
LINKAGE SECTION.
COPY "request.cpy".
COPY "validation.cpy".
PROCEDURE DIVISION USING HTTP-REQUEST VALIDATION.
    *> withErrors() + withInput(): kept for exactly one more request.
    *> "errors" holds the count, for $errors->any().
    MOVE VAL-ERROR-COUNT TO WS-COUNT-EDIT
    MOVE FUNCTION TRIM(WS-COUNT-EDIT) TO WS-COUNT-TEXT
    CALL "SessionFlash" USING "errors" WS-COUNT-TEXT
    PERFORM VARYING I FROM 1 BY 1 UNTIL I > VAL-ERROR-COUNT
        MOVE SPACES TO WS-KEY
        STRING "errors." DELIMITED BY SIZE
               VAL-ERROR-FIELD(I) DELIMITED BY SPACE
            INTO WS-KEY
        END-STRING
        CALL "SessionFlash" USING WS-KEY VAL-ERROR-MSG(I)
    END-PERFORM
    PERFORM VARYING I FROM 1 BY 1 UNTIL I > REQ-INPUT-COUNT
        *> Never the token, the spoofed method or a password
        *> (Laravel's $dontFlash)
        IF REQ-INPUT-KEY(I) = "_token" OR REQ-INPUT-KEY(I) = "_method"
            EXIT PERFORM CYCLE
        END-IF
        MOVE 0 TO WS-MATCHES
        INSPECT REQ-INPUT-KEY(I) TALLYING WS-MATCHES FOR ALL "password"
        IF WS-MATCHES > 0
            EXIT PERFORM CYCLE
        END-IF
        MOVE SPACES TO WS-KEY
        STRING "old." DELIMITED BY SIZE
               REQ-INPUT-KEY(I) DELIMITED BY SPACE
            INTO WS-KEY
        END-STRING
        CALL "SessionFlash" USING WS-KEY REQ-INPUT-VAL(I)
    END-PERFORM
    GOBACK.
END PROGRAM FlashErrors.


IDENTIFICATION DIVISION.
PROGRAM-ID. FailedValidation.
DATA DIVISION.
WORKING-STORAGE SECTION.
01 I                            PIC 9(4) COMP.
01 WS-SUMMARY                   PIC X(256).
01 WS-MORE                      PIC 9(4) COMP.
01 WS-MORE-EDIT                 PIC Z(3)9.
LINKAGE SECTION.
COPY "request.cpy".
COPY "validation.cpy".
COPY "response.cpy".
PROCEDURE DIVISION USING HTTP-REQUEST VALIDATION HTTP-RESPONSE.
    *> How Laravel answers a ValidationException: a form goes back
    *> with its errors and input; an API client gets them as JSON
    IF NOT RES-ERRORS-AS-JSON
        CALL "FlashErrors" USING HTTP-REQUEST VALIDATION
        CALL "RedirectBack" USING HTTP-RESPONSE
        GOBACK
    END-IF
    *> "The name field is required. (and 2 more errors)"
    MOVE SPACES TO WS-SUMMARY
    IF VAL-ERROR-COUNT = 0
        MOVE "The given data was invalid." TO WS-SUMMARY
    ELSE
        MOVE VAL-ERROR-MSG(1) TO WS-SUMMARY
        COMPUTE WS-MORE = VAL-ERROR-COUNT - 1
        IF WS-MORE > 0
            MOVE WS-MORE TO WS-MORE-EDIT
            STRING FUNCTION TRIM(VAL-ERROR-MSG(1)) " (and "
                   FUNCTION TRIM(WS-MORE-EDIT) " more error"
                DELIMITED BY SIZE INTO WS-SUMMARY
            END-STRING
            IF WS-MORE > 1
                STRING FUNCTION TRIM(WS-SUMMARY) "s)"
                    DELIMITED BY SIZE INTO WS-SUMMARY
                END-STRING
            ELSE
                STRING FUNCTION TRIM(WS-SUMMARY) ")"
                    DELIMITED BY SIZE INTO WS-SUMMARY
                END-STRING
            END-IF
        END-IF
    END-IF
    *> {"message": "...", "errors": {"name": ["..."], ...}}
    CALL "JsonResponse" USING HTTP-RESPONSE "422"
    CALL "JsonObject" USING HTTP-RESPONSE " "
    CALL "JsonString" USING HTTP-RESPONSE "message" WS-SUMMARY
    CALL "JsonObject" USING HTTP-RESPONSE "errors"
    PERFORM VARYING I FROM 1 BY 1 UNTIL I > VAL-ERROR-COUNT
        CALL "JsonArray" USING HTTP-RESPONSE VAL-ERROR-FIELD(I)
        CALL "JsonString" USING HTTP-RESPONSE " " VAL-ERROR-MSG(I)
        CALL "JsonEnd" USING HTTP-RESPONSE
    END-PERFORM
    CALL "JsonEnd" USING HTTP-RESPONSE
    CALL "JsonEnd" USING HTTP-RESPONSE
    GOBACK.
END PROGRAM FailedValidation.


IDENTIFICATION DIVISION.
PROGRAM-ID. ValidationException.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "validation.cpy".
LINKAGE SECTION.
COPY "request.cpy".
COPY "response.cpy".
01 L-FIELD                      PIC X ANY LENGTH.
01 L-MESSAGE                    PIC X ANY LENGTH.
PROCEDURE DIVISION USING HTTP-REQUEST HTTP-RESPONSE L-FIELD L-MESSAGE.
    *> throw ValidationException::withMessages(['email' => '...']):
    *> the form shows it with @error('email'), an API client gets a
    *> 422, like any other failed validation
    INITIALIZE VALIDATION
    MOVE 1 TO VAL-ERROR-COUNT
    MOVE L-FIELD TO VAL-ERROR-FIELD(1)
    MOVE L-MESSAGE TO VAL-ERROR-MSG(1)
    CALL "FailedValidation" USING HTTP-REQUEST VALIDATION HTTP-RESPONSE
    GOBACK.
END PROGRAM ValidationException.
