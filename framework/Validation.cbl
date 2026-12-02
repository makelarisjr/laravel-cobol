*> ===============================================================
*> Validation.cbl: $request->validate([...]).
*>   Rule             add "field" => "required|email|max:80"
*>   ValidateRequest  check every rule. On failure, it flashes the
*>                    first error per field to the session as
*>                    "errors.<field>" (read by @error and $errors)
*>                    and the submitted input as "old.<field>"
*>                    (old()). The controller then redirects back,
*>                    and the form shows both on the next request.
*>   WithErrors       an error the controller found itself, flashed
*>                    the same way: back()->withErrors([...])->withInput()
*>   FlashErrors      the flashing, shared by the two above
*>
*> Rules: required, string, nullable, email, min:N, max:N, numeric,
*>        boolean, in:a,b,c, unique:table,column[,ignore-id],
*>        confirmed, lowercase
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
LINKAGE SECTION.
COPY "request.cpy".
COPY "validation.cpy".
PROCEDURE DIVISION USING HTTP-REQUEST VALIDATION.
    MOVE 0 TO VAL-ERROR-COUNT
    PERFORM VARYING R FROM 1 BY 1 UNTIL R > VAL-RULE-COUNT
        PERFORM VALIDATE-FIELD
    END-PERFORM
    IF VAL-ERROR-COUNT > 0
        CALL "FlashErrors" USING HTTP-REQUEST VALIDATION
    END-IF
    GOBACK.

VALIDATE-FIELD.
    MOVE SPACES TO WS-VALUE
    MOVE "N" TO WS-CUT
    PERFORM VARYING I FROM 1 BY 1 UNTIL I > REQ-INPUT-COUNT
        IF REQ-INPUT-KEY(I) = VAL-FIELD(R)
            MOVE REQ-INPUT-VAL(I) TO WS-VALUE
            MOVE REQ-INPUT-CUT(I) TO WS-CUT
            EXIT PERFORM
        END-IF
    END-PERFORM
    MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-VALUE TRAILING)) TO WS-VLEN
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
        WHEN "string"
        WHEN "nullable"
            *> Form input is always a string, and empty optional
            *> fields already skip their rules
            CONTINUE
        WHEN "boolean"
            *> Laravel accepts true, false, 1, 0, "1" and "0"; a form
            *> can only send the last two
            IF WS-VALUE NOT = "0" AND WS-VALUE NOT = "1"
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
            MOVE FUNCTION NUMVAL(WS-RULE-PARAM) TO WS-N
            IF WS-VLEN > WS-N
                PERFORM FORMAT-N
                STRING "The " WS-LABEL(1:WS-LABEL-LEN)
                       " field must not be greater than "
                       WS-N-TEXT(1:WS-N-LEN) " characters."
                    DELIMITED BY SIZE INTO WS-MSG
                END-STRING
            END-IF
        WHEN "min"
            MOVE FUNCTION NUMVAL(WS-RULE-PARAM) TO WS-N
            IF WS-VLEN < WS-N
                PERFORM FORMAT-N
                STRING "The " WS-LABEL(1:WS-LABEL-LEN)
                       " field must be at least "
                       WS-N-TEXT(1:WS-N-LEN) " characters."
                    DELIMITED BY SIZE INTO WS-MSG
                END-STRING
            END-IF
        WHEN "numeric"
            IF FUNCTION TEST-NUMVAL(WS-VALUE(1:WS-VLEN)) NOT = 0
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
PROGRAM-ID. WithErrors.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "validation.cpy".
LINKAGE SECTION.
COPY "request.cpy".
01 L-FIELD                      PIC X ANY LENGTH.
01 L-MESSAGE                    PIC X ANY LENGTH.
PROCEDURE DIVISION USING HTTP-REQUEST L-FIELD L-MESSAGE.
    *> throw ValidationException::withMessages(['email' => '...']):
    *> the form shows it with @error('email'), like any other error
    INITIALIZE VALIDATION
    MOVE 1 TO VAL-ERROR-COUNT
    MOVE L-FIELD TO VAL-ERROR-FIELD(1)
    MOVE L-MESSAGE TO VAL-ERROR-MSG(1)
    CALL "FlashErrors" USING HTTP-REQUEST VALIDATION
    GOBACK.
END PROGRAM WithErrors.
