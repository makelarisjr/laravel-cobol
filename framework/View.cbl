*> ===============================================================
*> View.cbl: a Blade-style template engine.
*>   View        render resources/views/<name>.blade.html into
*>               the response body
*>   ViewRender  render into any buffer, appending (for partials)
*>   ViewSet     set a view variable
*>
*> Echoes
*>   {{ expr }} (escaped)   {!! expr !!} (raw)   {{-- comment --}}
*> Expressions
*>   $name  $user->name  'literal'  42
*>   old('email')  old('role', $user->role)  session('status')
*>   csrf_token()  $errors->any()  $errors->first('email')
*>   $errors->has('email')  $message (inside @error)
*>   auth()->check()  auth()->guest()  auth()->id()
*>   auth()->user()->name (any column but the password)
*> Conditions (@if, @checked, @selected, @disabled)
*>   expr   !expr   expr == expr   expr != expr
*> Block directives, each on a line of its own
*>   @extends('layouts.app')  @section('x') ... @endsection
*>   @section('title', 'Text')  @include('users._form')
*>   @if(cond) @else @endif   @error('field') ... @enderror
*>   @auth @else @endauth   @guest @else @endguest
*> Inline directives, anywhere in a line
*>   @yield('x')  @yield('x', 'default')  @csrf  @method('PUT')
*>   @checked(cond)  @selected(cond)  @disabled(cond)
*>   @readonly(cond)  @required(cond)  @@ (a literal "@")
*> ===============================================================

IDENTIFICATION DIVISION.
PROGRAM-ID. View.
DATA DIVISION.
WORKING-STORAGE SECTION.
01 WS-MESSAGE                   PIC X(64)
    VALUE "The rendered view did not fit in the response buffer.".
LINKAGE SECTION.
01 L-NAME                       PIC X ANY LENGTH.
COPY "viewdata.cpy".
COPY "response.cpy".
PROCEDURE DIVISION USING L-NAME VIEW-DATA HTTP-RESPONSE.
    MOVE 0 TO RES-BODY-LEN
    CALL "ViewRender" USING L-NAME VIEW-DATA RES-BODY RES-BODY-LEN
    IF RETURN-CODE NOT = 0
        *> Fail loudly rather than send half a page
        MOVE 500 TO RES-STATUS
        MOVE WS-MESSAGE TO RES-BODY
        MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-MESSAGE TRAILING))
            TO RES-BODY-LEN
    END-IF
    MOVE 0 TO RETURN-CODE
    GOBACK.
END PROGRAM View.


IDENTIFICATION DIVISION.
PROGRAM-ID. ViewSet.
DATA DIVISION.
WORKING-STORAGE SECTION.
01 I                            PIC 9(4) COMP.
01 WS-LEN                       PIC 9(8) COMP.
LINKAGE SECTION.
COPY "viewdata.cpy".
01 L-KEY                        PIC X ANY LENGTH.
01 L-VALUE                      PIC X ANY LENGTH.
PROCEDURE DIVISION USING VIEW-DATA L-KEY L-VALUE.
    MOVE FUNCTION LENGTH(FUNCTION TRIM(L-VALUE TRAILING)) TO WS-LEN
    IF WS-LEN > LENGTH OF VD-VAL(1)
        MOVE LENGTH OF VD-VAL(1) TO WS-LEN
    END-IF
    PERFORM VARYING I FROM 1 BY 1 UNTIL I > VD-COUNT
        IF VD-KEY(I) = L-KEY
            EXIT PERFORM
        END-IF
    END-PERFORM
    IF I > VD-COUNT
        IF VD-COUNT >= 48
            GOBACK
        END-IF
        ADD 1 TO VD-COUNT
        MOVE VD-COUNT TO I
        MOVE L-KEY TO VD-KEY(I)
    END-IF
    MOVE WS-LEN TO VD-LEN(I)
    IF WS-LEN > 0
        MOVE L-VALUE(1:WS-LEN) TO VD-VAL(I)
    ELSE
        MOVE SPACES TO VD-VAL(I)
    END-IF
    GOBACK.
END PROGRAM ViewSet.


IDENTIFICATION DIVISION.
PROGRAM-ID. ViewRender.
ENVIRONMENT DIVISION.
CONFIGURATION SECTION.
SPECIAL-NAMES.
    CLASS WORD-CHAR IS "a" THRU "z" "A" THRU "Z" "0" THRU "9" "_"
    CLASS LETTER IS "a" THRU "z" "A" THRU "Z".
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "session.cpy".
*> Templates are read whole, byte for byte, into WS-SOURCE and split
*> into lines there, so a line can be as long as it likes (up to
*> WS-MAX-LINE). @include and @extends load their files behind it.
01 WS-SOURCE                    PIC X(131072).
01 WS-SOURCE-LEN                PIC 9(8) COMP.
01 WS-LINE-COUNT                PIC 9(8) COMP.
01 WS-LINE-TABLE.
    05 WS-LINE-ENTRY OCCURS 4096 TIMES.
        10 WS-LINE-START        PIC 9(8) COMP.
        10 WS-LINE-LEN          PIC 9(8) COMP.
01 WS-PATH                      PIC X(256).
01 WS-FILE-INFO.
    05 WS-FILE-SIZE             PIC X(8) COMP-X.
    05 FILLER                   PIC X(8).
01 WS-HANDLE                    PIC X(4) COMP-X.
01 WS-ACCESS-MODE               PIC X COMP-X VALUE 1.
01 WS-DENY-MODE                 PIC X COMP-X VALUE 0.
01 WS-DEVICE                    PIC X COMP-X VALUE 0.
01 WS-OFFSET                    PIC X(8) COMP-X.
01 WS-READ-COUNT                PIC X(4) COMP-X.
01 WS-READ-FLAGS                PIC X COMP-X VALUE 0.
01 WS-READ-STATUS               PIC S9(9) COMP.
01 WS-SIZE                      PIC 9(8) COMP.
01 WS-LOADED                    PIC X.
01 WS-SCAN                      PIC 9(8) COMP.
01 WS-SCAN-END                  PIC 9(8) COMP.
01 WS-NL                        PIC 9(8) COMP.
*> The lines being rendered: WS-PC up to WS-SEG-END. @include pushes
*> where we were and jumps into the partial's lines.
01 WS-PC                        PIC 9(8) COMP.
01 WS-SEG-END                   PIC 9(8) COMP.
01 WS-STACK-DEPTH               PIC 9(4) COMP.
01 WS-STACK.
    05 WS-STACK-ENTRY OCCURS 8 TIMES.
        10 WS-STACK-PC          PIC 9(8) COMP.
        10 WS-STACK-END         PIC 9(8) COMP.
01 WS-NAME                      PIC X(128).
01 WS-DIR-NAME                  PIC X(128).
01 WS-LAYOUT                    PIC X(128).
01 WS-LAYOUT-DEPTH              PIC 9(4) COMP.
01 WS-OVERFLOW                  PIC X.
01 WS-IN-COMMENT                PIC X.
*> The current line. It is longer than WS-MAX-LINE so the renderer
*> can peek a few characters ahead without leaving it.
01 WS-LINE                      PIC X(8256).
01 WS-MAX-LINE                  PIC 9(8) COMP VALUE 8192.
01 WS-TRIMMED                   PIC X(8256).
01 WS-LEN                       PIC 9(8) COMP.
01 WS-LEAD                      PIC 9(8) COMP.
01 WS-POS                       PIC 9(8) COMP.
01 WS-REST                      PIC 9(8) COMP.
01 WS-RUN                       PIC 9(8) COMP.
01 WS-RUN2                      PIC 9(8) COMP.
01 WS-DIRECTIVE                 PIC X(32).
01 WS-WORD                      PIC X(32).
01 WS-WORD-LEN                  PIC 9(4) COMP.
01 WS-ARG                       PIC X(1024).
01 WS-ARG1                      PIC X(512).
01 WS-ARG2                      PIC X(512).
01 WS-OPEN-PAREN                PIC 9(8) COMP.
01 WS-CLOSE-PAREN               PIC 9(8) COMP.
01 WS-COMMA                     PIC 9(8) COMP.
01 WS-UNQUOTE                   PIC X(512).
01 WS-UNQUOTE-TMP               PIC X(512).
01 WS-QLEN                      PIC 9(8) COMP.
01 WS-PAREN-DEPTH               PIC 9(4) COMP.
01 WS-IN-QUOTE                  PIC X.
01 WS-K                         PIC 9(8) COMP.
*> @if / @error nesting: one Y/N per open block
01 WS-DEPTH                     PIC 9(4) COMP.
01 WS-CONDITIONS.
    05 WS-CONDITION             PIC X OCCURS 16 TIMES.
01 WS-ACTIVE                    PIC X.
01 WS-RESULT                    PIC X.
01 WS-NEGATE                    PIC X.
*> @section capture
01 WS-CAPTURING                 PIC X.
01 WS-SECTION-NAME              PIC X(64).
01 WS-CAPTURE                   PIC X(32768).
01 WS-CAPTURE-LEN               PIC 9(8) COMP.
*> Output staging
01 WS-CHUNK                     PIC X(16384).
01 WS-CHUNK-LEN                 PIC 9(8) COMP.
01 WS-CHUNK-PTR                 PIC 9(8) COMP.
01 WS-OUT-PTR                   PIC 9(8) COMP.
01 WS-CH                        PIC X.
*> Expressions
01 WS-EXPR                      PIC X(1024).
01 WS-EXPR-TMP                  PIC X(1024).
01 WS-EXPR-LEN                  PIC 9(8) COMP.
01 WS-DEFAULT-EXPR              PIC X(1024).
01 WS-COND                      PIC X(1024).
01 WS-COND-LEN                  PIC 9(8) COMP.
01 WS-OP-POS                    PIC 9(8) COMP.
01 WS-OP-LEN                    PIC 9(4) COMP.
01 WS-OP                        PIC XX.
01 WS-ARG-POS                   PIC 9(8) COMP.
01 WS-ARG-END                   PIC 9(8) COMP.
01 WS-ARG-KEY                   PIC X(64).
01 WS-KEY                       PIC X(48).
01 WS-KEY-LEN                   PIC 9(4) COMP.
01 WS-QUOTE                     PIC X.
01 WS-IDX                       PIC 9(4) COMP.
01 WS-MESSAGE-KEY               PIC X(48).
*> The value of the last expression resolved
01 WS-VAL                       PIC X(16384).
01 WS-VAL-LEN                   PIC 9(8) COMP.
01 WS-VAL-FOUND                 PIC X.
*> The left-hand side of a comparison
01 WS-CMP                       PIC X(16384).
01 WS-CMP-LEN                   PIC 9(8) COMP.
01 WS-ENV-VALUE                 PIC X(256).
01 WS-ERROR-TEXT                PIC X(256).
01 WS-AUTH-CHECK                PIC X.
01 WS-AUTH-FIELD                PIC X(32).
01 I                            PIC 9(8) COMP.
01 J                            PIC 9(8) COMP.
LINKAGE SECTION.
01 L-NAME                       PIC X ANY LENGTH.
COPY "viewdata.cpy".
01 L-OUT                        PIC X ANY LENGTH.
01 L-OUT-LEN                    PIC 9(8) COMP.
PROCEDURE DIVISION USING L-NAME VIEW-DATA L-OUT L-OUT-LEN.
    MOVE "N" TO WS-OVERFLOW WS-IN-COMMENT
    MOVE SPACES TO WS-LAYOUT WS-MESSAGE-KEY
    MOVE 0 TO WS-SOURCE-LEN WS-LINE-COUNT
    PERFORM SHARE-APP-NAME
    MOVE L-NAME TO WS-NAME
    PERFORM RENDER-TEMPLATE
    *> @extends: now render the layout, which @yields our sections
    MOVE 0 TO WS-LAYOUT-DEPTH
    PERFORM UNTIL WS-LAYOUT = SPACES OR WS-LAYOUT-DEPTH > 8
                  OR WS-OVERFLOW = "Y"
        ADD 1 TO WS-LAYOUT-DEPTH
        MOVE WS-LAYOUT TO WS-NAME
        MOVE SPACES TO WS-LAYOUT
        PERFORM RENDER-TEMPLATE
    END-PERFORM
    IF WS-OVERFLOW = "Y"
        MOVE 1 TO RETURN-CODE
    ELSE
        MOVE 0 TO RETURN-CODE
    END-IF
    GOBACK.

SHARE-APP-NAME.
    *> Like View::share(): every view can use {{ $app_name }}
    MOVE "app_name" TO WS-KEY
    PERFORM FIND-KEY
    IF WS-IDX = 0
        CALL "Env" USING "APP_NAME" "Laravel COBOL" WS-ENV-VALUE
        CALL "ViewSet" USING VIEW-DATA "app_name" WS-ENV-VALUE
    END-IF.

*> ---- templates ----------------------------------------------------

RENDER-TEMPLATE.
    MOVE 0 TO WS-DEPTH WS-STACK-DEPTH
    MOVE "Y" TO WS-ACTIVE
    MOVE "N" TO WS-CAPTURING WS-IN-COMMENT
    PERFORM LOAD-TEMPLATE
    IF WS-LOADED = "N"
        EXIT PARAGRAPH
    END-IF
    PERFORM UNTIL WS-OVERFLOW = "Y"
        IF WS-PC > WS-SEG-END
            IF WS-STACK-DEPTH = 0
                EXIT PERFORM
            END-IF
            *> The end of a partial: back to the line after its @include
            MOVE WS-STACK-PC(WS-STACK-DEPTH) TO WS-PC
            MOVE WS-STACK-END(WS-STACK-DEPTH) TO WS-SEG-END
            SUBTRACT 1 FROM WS-STACK-DEPTH
        ELSE
            PERFORM FETCH-LINE
            ADD 1 TO WS-PC
            IF WS-OVERFLOW = "N"
                PERFORM RENDER-LINE
            END-IF
        END-IF
    END-PERFORM.

LOAD-TEMPLATE.
    *> "users.show" -> resources/views/users/show.blade.html, read
    *> whole and split into lines; WS-PC..WS-SEG-END are its lines
    MOVE "N" TO WS-LOADED
    MOVE WS-NAME TO WS-DIR-NAME
    INSPECT WS-DIR-NAME CONVERTING "." TO "/"
    MOVE SPACES TO WS-PATH
    STRING "resources/views/" DELIMITED BY SIZE
           WS-DIR-NAME DELIMITED BY SPACE
           ".blade.html" DELIMITED BY SIZE
        INTO WS-PATH
    END-STRING
    CALL "CBL_CHECK_FILE_EXIST" USING WS-PATH WS-FILE-INFO
    IF RETURN-CODE NOT = 0
        MOVE SPACES TO WS-ERROR-TEXT
        STRING "View [" DELIMITED BY SIZE
               WS-NAME DELIMITED BY SPACE
               "] not found." DELIMITED BY SIZE
            INTO WS-ERROR-TEXT
        END-STRING
        PERFORM APPEND-ERROR-TEXT
        EXIT PARAGRAPH
    END-IF
    MOVE WS-FILE-SIZE TO WS-SIZE
    IF WS-SOURCE-LEN + WS-SIZE > LENGTH OF WS-SOURCE
        MOVE "Y" TO WS-OVERFLOW
        EXIT PARAGRAPH
    END-IF
    IF WS-SIZE > 0
        CALL "CBL_OPEN_FILE" USING WS-PATH WS-ACCESS-MODE WS-DENY-MODE
            WS-DEVICE WS-HANDLE
        IF RETURN-CODE NOT = 0
            MOVE "Y" TO WS-OVERFLOW
            EXIT PARAGRAPH
        END-IF
        MOVE 0 TO WS-OFFSET
        MOVE WS-SIZE TO WS-READ-COUNT
        CALL "CBL_READ_FILE" USING WS-HANDLE WS-OFFSET WS-READ-COUNT
            WS-READ-FLAGS WS-SOURCE(WS-SOURCE-LEN + 1:WS-SIZE)
        MOVE RETURN-CODE TO WS-READ-STATUS
        CALL "CBL_CLOSE_FILE" USING WS-HANDLE
        IF WS-READ-STATUS NOT = 0
            MOVE "Y" TO WS-OVERFLOW
            EXIT PARAGRAPH
        END-IF
    END-IF
    COMPUTE WS-PC = WS-LINE-COUNT + 1
    COMPUTE WS-SCAN = WS-SOURCE-LEN + 1
    COMPUTE WS-SCAN-END = WS-SOURCE-LEN + WS-SIZE
    PERFORM UNTIL WS-SCAN > WS-SCAN-END
        IF WS-LINE-COUNT >= 4096
            MOVE "Y" TO WS-OVERFLOW
            EXIT PARAGRAPH
        END-IF
        MOVE 0 TO WS-NL
        INSPECT WS-SOURCE(WS-SCAN:WS-SCAN-END - WS-SCAN + 1)
            TALLYING WS-NL FOR CHARACTERS BEFORE INITIAL X"0A"
        ADD 1 TO WS-LINE-COUNT
        MOVE WS-SCAN TO WS-LINE-START(WS-LINE-COUNT)
        MOVE WS-NL TO WS-LINE-LEN(WS-LINE-COUNT)
        *> Drop the CR of a Windows line ending
        IF WS-NL > 0
            IF WS-SOURCE(WS-SCAN + WS-NL - 1:1) = X"0D"
                SUBTRACT 1 FROM WS-LINE-LEN(WS-LINE-COUNT)
            END-IF
        END-IF
        COMPUTE WS-SCAN = WS-SCAN + WS-NL + 1
    END-PERFORM
    MOVE WS-LINE-COUNT TO WS-SEG-END
    ADD WS-SIZE TO WS-SOURCE-LEN
    MOVE "Y" TO WS-LOADED.

FETCH-LINE.
    MOVE WS-LINE-LEN(WS-PC) TO WS-LEN
    IF WS-LEN > WS-MAX-LINE
        *> Longer than WS-LINE can hold: a 500, not a mangled page
        MOVE "Y" TO WS-OVERFLOW
        EXIT PARAGRAPH
    END-IF
    MOVE SPACES TO WS-LINE
    IF WS-LEN > 0
        MOVE WS-SOURCE(WS-LINE-START(WS-PC):WS-LEN) TO WS-LINE(1:WS-LEN)
    END-IF
    *> Trailing blanks are never output
    PERFORM UNTIL WS-LEN = 0
        IF WS-LINE(WS-LEN:1) NOT = SPACE
            EXIT PERFORM
        END-IF
        SUBTRACT 1 FROM WS-LEN
    END-PERFORM.

INCLUDE-PARTIAL.
    *> @include('users._form'): render the partial here, with the
    *> same view data, then carry on after the @include line
    IF WS-STACK-DEPTH >= 8
        MOVE "Y" TO WS-OVERFLOW
        EXIT PARAGRAPH
    END-IF
    ADD 1 TO WS-STACK-DEPTH
    MOVE WS-PC TO WS-STACK-PC(WS-STACK-DEPTH)
    MOVE WS-SEG-END TO WS-STACK-END(WS-STACK-DEPTH)
    MOVE WS-ARG1 TO WS-NAME
    PERFORM LOAD-TEMPLATE
    IF WS-LOADED = "N"
        MOVE WS-STACK-PC(WS-STACK-DEPTH) TO WS-PC
        MOVE WS-STACK-END(WS-STACK-DEPTH) TO WS-SEG-END
        SUBTRACT 1 FROM WS-STACK-DEPTH
    END-IF.

RENDER-LINE.
    IF WS-IN-COMMENT = "Y"
        *> Inside a {{-- ... --}} that spans lines: skip to its end
        MOVE 0 TO WS-RUN
        IF WS-LEN >= 4
            INSPECT WS-LINE(1:WS-LEN) TALLYING WS-RUN FOR ALL "--}}"
        END-IF
        IF WS-RUN > 0
            MOVE "N" TO WS-IN-COMMENT
        END-IF
        EXIT PARAGRAPH
    END-IF
    MOVE SPACES TO WS-DIRECTIVE
    MOVE 0 TO WS-LEAD
    IF WS-LEN > 0
        INSPECT WS-LINE(1:WS-LEN) TALLYING WS-LEAD FOR LEADING SPACES
    END-IF
    IF WS-LEAD < WS-LEN
        IF WS-LINE(WS-LEAD + 1:1) = "@"
            MOVE WS-LINE(WS-LEAD + 1:WS-LEN - WS-LEAD) TO WS-TRIMMED
            UNSTRING WS-TRIMMED(2:) DELIMITED BY "(" OR SPACE
                INTO WS-DIRECTIVE
            END-UNSTRING
        END-IF
    END-IF
    EVALUATE WS-DIRECTIVE
        WHEN "if"
            PERFORM EXTRACT-ARG
            MOVE WS-ARG TO WS-COND
            PERFORM EVAL-CONDITION
            PERFORM PUSH-CONDITION
        WHEN "error"
            *> @error('email') is @if($errors->has('email')) with a $message
            PERFORM EXTRACT-ARG
            MOVE SPACES TO WS-MESSAGE-KEY
            STRING "errors." DELIMITED BY SIZE
                   WS-ARG1 DELIMITED BY SPACE
                INTO WS-MESSAGE-KEY
            END-STRING
            MOVE WS-MESSAGE-KEY TO WS-KEY
            PERFORM FROM-SESSION
            PERFORM TRUTHY
            PERFORM PUSH-CONDITION
        WHEN "auth"
        WHEN "guest"
            *> @auth is @if(auth()->check()); @guest the opposite
            CALL "AuthCheck" USING WS-AUTH-CHECK
            MOVE WS-AUTH-CHECK TO WS-RESULT
            IF WS-DIRECTIVE = "guest"
                PERFORM FLIP-RESULT
            END-IF
            PERFORM PUSH-CONDITION
        WHEN "else"
            IF WS-DEPTH > 0
                IF WS-CONDITION(WS-DEPTH) = "Y"
                    MOVE "N" TO WS-CONDITION(WS-DEPTH)
                ELSE
                    MOVE "Y" TO WS-CONDITION(WS-DEPTH)
                END-IF
            END-IF
            PERFORM RECOMPUTE-ACTIVE
        WHEN "endif"
        WHEN "enderror"
        WHEN "endauth"
        WHEN "endguest"
            IF WS-DEPTH > 0
                SUBTRACT 1 FROM WS-DEPTH
            END-IF
            IF WS-DIRECTIVE = "enderror"
                MOVE SPACES TO WS-MESSAGE-KEY
            END-IF
            PERFORM RECOMPUTE-ACTIVE
        WHEN "extends"
            IF WS-ACTIVE = "Y"
                PERFORM EXTRACT-ARG
                MOVE WS-ARG1 TO WS-LAYOUT
            END-IF
        WHEN "section"
            IF WS-ACTIVE = "Y"
                PERFORM EXTRACT-ARG
                PERFORM START-SECTION
            END-IF
        WHEN "endsection"
        WHEN "stop"
            IF WS-CAPTURING = "Y"
                PERFORM END-SECTION
            END-IF
        WHEN "include"
            IF WS-ACTIVE = "Y"
                PERFORM EXTRACT-ARG
                PERFORM INCLUDE-PARTIAL
            END-IF
        WHEN OTHER
            *> Text, inline directives, or an unknown @word such as
            *> CSS's @media
            PERFORM RENDER-TEXT-LINE
    END-EVALUATE.

*> ---- conditionals -------------------------------------------------

EVAL-CONDITION.
    *> WS-COND -> WS-RESULT. "!x", "a == b", "a != b", or just "x",
    *> which is true when set and not empty or "0" (as in PHP)
    MOVE FUNCTION TRIM(WS-COND) TO WS-EXPR-TMP
    MOVE "N" TO WS-NEGATE
    IF WS-EXPR-TMP(1:1) = "!" AND WS-EXPR-TMP(2:1) NOT = "="
        MOVE "Y" TO WS-NEGATE
        MOVE FUNCTION TRIM(WS-EXPR-TMP(2:)) TO WS-COND
    ELSE
        MOVE WS-EXPR-TMP TO WS-COND
    END-IF
    PERFORM FIND-OPERATOR
    IF WS-OP-POS = 0
        MOVE WS-COND TO WS-EXPR
        PERFORM RESOLVE-VALUE
        PERFORM TRUTHY
    ELSE
        MOVE SPACES TO WS-EXPR
        IF WS-OP-POS > 1
            MOVE WS-COND(1:WS-OP-POS - 1) TO WS-EXPR
        END-IF
        PERFORM RESOLVE-VALUE
        MOVE WS-VAL-LEN TO WS-CMP-LEN
        IF WS-CMP-LEN > 0
            MOVE WS-VAL(1:WS-VAL-LEN) TO WS-CMP(1:WS-CMP-LEN)
        END-IF
        MOVE SPACES TO WS-EXPR
        MOVE WS-COND(WS-OP-POS + WS-OP-LEN:) TO WS-EXPR
        PERFORM RESOLVE-VALUE
        MOVE "N" TO WS-RESULT
        IF WS-VAL-LEN = WS-CMP-LEN
            IF WS-VAL-LEN = 0
                MOVE "Y" TO WS-RESULT
            ELSE
                IF WS-VAL(1:WS-VAL-LEN) = WS-CMP(1:WS-CMP-LEN)
                    MOVE "Y" TO WS-RESULT
                END-IF
            END-IF
        END-IF
        IF WS-OP = "!="
            PERFORM FLIP-RESULT
        END-IF
    END-IF
    IF WS-NEGATE = "Y"
        PERFORM FLIP-RESULT
    END-IF.

FIND-OPERATOR.
    *> The first "==" or "!=" (or "===" / "!==") outside quotes and
    *> parentheses
    MOVE 0 TO WS-OP-POS WS-PAREN-DEPTH
    MOVE SPACE TO WS-IN-QUOTE
    MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-COND TRAILING)) TO WS-COND-LEN
    PERFORM VARYING WS-K FROM 1 BY 1 UNTIL WS-K >= WS-COND-LEN
        MOVE WS-COND(WS-K:1) TO WS-CH
        IF WS-IN-QUOTE NOT = SPACE
            IF WS-CH = WS-IN-QUOTE
                MOVE SPACE TO WS-IN-QUOTE
            END-IF
        ELSE
            EVALUATE TRUE
                WHEN WS-CH = "'" OR WS-CH = '"'
                    MOVE WS-CH TO WS-IN-QUOTE
                WHEN WS-CH = "("
                    ADD 1 TO WS-PAREN-DEPTH
                WHEN WS-CH = ")"
                    IF WS-PAREN-DEPTH > 0
                        SUBTRACT 1 FROM WS-PAREN-DEPTH
                    END-IF
                WHEN WS-PAREN-DEPTH = 0
                     AND (WS-COND(WS-K:2) = "==" OR WS-COND(WS-K:2) = "!=")
                    MOVE WS-K TO WS-OP-POS
                    MOVE WS-COND(WS-K:2) TO WS-OP
                    MOVE 2 TO WS-OP-LEN
                    IF WS-COND(WS-K + 2:1) = "="
                        MOVE 3 TO WS-OP-LEN
                    END-IF
                    EXIT PERFORM
            END-EVALUATE
        END-IF
    END-PERFORM.

TRUTHY.
    MOVE "N" TO WS-RESULT
    IF WS-VAL-FOUND = "Y" AND WS-VAL-LEN > 0
        IF NOT (WS-VAL-LEN = 1 AND WS-VAL(1:1) = "0")
            MOVE "Y" TO WS-RESULT
        END-IF
    END-IF.

FLIP-RESULT.
    IF WS-RESULT = "Y"
        MOVE "N" TO WS-RESULT
    ELSE
        MOVE "Y" TO WS-RESULT
    END-IF.

PUSH-CONDITION.
    IF WS-DEPTH < 16
        ADD 1 TO WS-DEPTH
        MOVE WS-RESULT TO WS-CONDITION(WS-DEPTH)
    END-IF
    PERFORM RECOMPUTE-ACTIVE.

RECOMPUTE-ACTIVE.
    MOVE "Y" TO WS-ACTIVE
    PERFORM VARYING I FROM 1 BY 1 UNTIL I > WS-DEPTH
        IF WS-CONDITION(I) = "N"
            MOVE "N" TO WS-ACTIVE
        END-IF
    END-PERFORM.

*> ---- sections -----------------------------------------------------

START-SECTION.
    IF WS-ARG2 NOT = SPACES
        *> @section('title', 'Users'): a one-line section
        MOVE SPACES TO WS-KEY
        STRING "section." DELIMITED BY SIZE
               WS-ARG1 DELIMITED BY SPACE
            INTO WS-KEY
        END-STRING
        CALL "ViewSet" USING VIEW-DATA WS-KEY WS-ARG2
    ELSE
        MOVE "Y" TO WS-CAPTURING
        MOVE WS-ARG1 TO WS-SECTION-NAME
        MOVE 0 TO WS-CAPTURE-LEN
    END-IF.

END-SECTION.
    MOVE "N" TO WS-CAPTURING
    MOVE SPACES TO WS-KEY
    STRING "section." DELIMITED BY SIZE
           WS-SECTION-NAME DELIMITED BY SPACE
        INTO WS-KEY
    END-STRING
    IF WS-CAPTURE-LEN > 0
        CALL "ViewSet" USING VIEW-DATA WS-KEY
            WS-CAPTURE(1:WS-CAPTURE-LEN)
    ELSE
        CALL "ViewSet" USING VIEW-DATA WS-KEY " "
    END-IF.

*> ---- text lines, echoes and inline directives ----------------------

RENDER-TEXT-LINE.
    IF WS-ACTIVE NOT = "Y"
        EXIT PARAGRAPH
    END-IF
    MOVE 1 TO WS-POS
    PERFORM UNTIL WS-POS > WS-LEN OR WS-IN-COMMENT = "Y"
        EVALUATE TRUE
            WHEN WS-LINE(WS-POS:4) = "{{--"
                PERFORM SKIP-COMMENT
            WHEN WS-LINE(WS-POS:3) = "{!!"
                PERFORM ECHO-RAW
            WHEN WS-LINE(WS-POS:2) = "{{"
                PERFORM ECHO-ESCAPED
            WHEN WS-LINE(WS-POS:1) = "@"
                PERFORM INLINE-DIRECTIVE
            WHEN OTHER
                PERFORM COPY-PLAIN-RUN
        END-EVALUATE
    END-PERFORM
    IF WS-IN-COMMENT = "N"
        MOVE X"0A" TO WS-CHUNK(1:1)
        MOVE 1 TO WS-CHUNK-LEN
        PERFORM APPEND-CHUNK
    END-IF.

COPY-PLAIN-RUN.
    *> Copy everything up to the next "{" or "@" in one go
    COMPUTE WS-REST = WS-LEN - WS-POS + 1
    MOVE 0 TO WS-RUN WS-RUN2
    INSPECT WS-LINE(WS-POS:WS-REST) TALLYING WS-RUN
        FOR CHARACTERS BEFORE INITIAL "{"
    INSPECT WS-LINE(WS-POS:WS-REST) TALLYING WS-RUN2
        FOR CHARACTERS BEFORE INITIAL "@"
    IF WS-RUN2 < WS-RUN
        MOVE WS-RUN2 TO WS-RUN
    END-IF
    *> A "{" that does not start a tag is copied on its own
    IF WS-RUN = 0
        MOVE 1 TO WS-RUN
    END-IF
    MOVE WS-LINE(WS-POS:WS-RUN) TO WS-CHUNK(1:WS-RUN)
    MOVE WS-RUN TO WS-CHUNK-LEN
    PERFORM APPEND-CHUNK
    ADD WS-RUN TO WS-POS.

SKIP-COMMENT.
    *> {{-- ... --}} prints nothing, and may span lines
    COMPUTE WS-REST = WS-LEN - WS-POS - 3
    MOVE 0 TO WS-RUN
    IF WS-REST > 0
        INSPECT WS-LINE(WS-POS + 4:WS-REST) TALLYING WS-RUN
            FOR CHARACTERS BEFORE INITIAL "--}}"
    END-IF
    IF WS-REST = 0 OR WS-RUN >= WS-REST
        MOVE "Y" TO WS-IN-COMMENT
        EXIT PARAGRAPH
    END-IF
    COMPUTE WS-POS = WS-POS + WS-RUN + 8.

ECHO-ESCAPED.
    *> {{ expr }}
    COMPUTE WS-REST = WS-LEN - WS-POS - 1
    MOVE 0 TO WS-RUN
    IF WS-REST > 0
        INSPECT WS-LINE(WS-POS + 2:WS-REST) TALLYING WS-RUN
            FOR CHARACTERS BEFORE INITIAL "}}"
    END-IF
    IF WS-REST = 0 OR WS-RUN >= WS-REST
        *> No closing "}}": not a tag after all
        MOVE "{{" TO WS-CHUNK(1:2)
        MOVE 2 TO WS-CHUNK-LEN
        PERFORM APPEND-CHUNK
        ADD 2 TO WS-POS
        EXIT PARAGRAPH
    END-IF
    MOVE SPACES TO WS-EXPR
    IF WS-RUN > 0
        MOVE WS-LINE(WS-POS + 2:WS-RUN) TO WS-EXPR
    END-IF
    PERFORM RESOLVE-VALUE
    PERFORM APPEND-VAL-ESCAPED
    COMPUTE WS-POS = WS-POS + WS-RUN + 4.

ECHO-RAW.
    *> {!! expr !!}: no escaping, for HTML you built yourself
    COMPUTE WS-REST = WS-LEN - WS-POS - 2
    MOVE 0 TO WS-RUN
    IF WS-REST > 0
        INSPECT WS-LINE(WS-POS + 3:WS-REST) TALLYING WS-RUN
            FOR CHARACTERS BEFORE INITIAL "!!}"
    END-IF
    IF WS-REST = 0 OR WS-RUN >= WS-REST
        MOVE "{!!" TO WS-CHUNK(1:3)
        MOVE 3 TO WS-CHUNK-LEN
        PERFORM APPEND-CHUNK
        ADD 3 TO WS-POS
        EXIT PARAGRAPH
    END-IF
    MOVE SPACES TO WS-EXPR
    IF WS-RUN > 0
        MOVE WS-LINE(WS-POS + 3:WS-RUN) TO WS-EXPR
    END-IF
    PERFORM RESOLVE-VALUE
    MOVE WS-VAL-LEN TO WS-CHUNK-LEN
    IF WS-CHUNK-LEN > 0
        MOVE WS-VAL(1:WS-VAL-LEN) TO WS-CHUNK(1:WS-CHUNK-LEN)
        PERFORM APPEND-CHUNK
    END-IF
    COMPUTE WS-POS = WS-POS + WS-RUN + 6.

INLINE-DIRECTIVE.
    *> "@@" prints a literal "@": @@csrf shows "@csrf"
    IF WS-LINE(WS-POS + 1:1) = "@"
        PERFORM LITERAL-AT
        ADD 1 TO WS-POS
        EXIT PARAGRAPH
    END-IF
    *> Right after a letter or digit it is an email address, not ours
    IF WS-POS > 1
        IF WS-LINE(WS-POS - 1:1) IS WORD-CHAR
            PERFORM LITERAL-AT
            EXIT PARAGRAPH
        END-IF
    END-IF
    MOVE SPACES TO WS-WORD
    MOVE 0 TO WS-WORD-LEN
    COMPUTE WS-K = WS-POS + 1
    PERFORM UNTIL WS-K > WS-LEN OR WS-WORD-LEN >= 20
        IF WS-LINE(WS-K:1) IS NOT LETTER
            EXIT PERFORM
        END-IF
        ADD 1 TO WS-WORD-LEN
        MOVE WS-LINE(WS-K:1) TO WS-WORD(WS-WORD-LEN:1)
        ADD 1 TO WS-K
    END-PERFORM
    EVALUATE WS-WORD
        WHEN "csrf"
            PERFORM OUTPUT-CSRF-FIELD
            MOVE WS-K TO WS-POS
        WHEN "method"
        WHEN "yield"
        WHEN "checked"
        WHEN "selected"
        WHEN "disabled"
        WHEN "readonly"
        WHEN "required"
            MOVE 0 TO WS-CLOSE-PAREN
            IF WS-LINE(WS-K:1) = "("
                MOVE WS-K TO WS-OPEN-PAREN
                PERFORM FIND-CLOSE-PAREN
            END-IF
            IF WS-CLOSE-PAREN = 0
                PERFORM LITERAL-AT
                EXIT PARAGRAPH
            END-IF
            MOVE SPACES TO WS-ARG
            IF WS-CLOSE-PAREN > WS-OPEN-PAREN + 1
                MOVE WS-LINE(WS-OPEN-PAREN + 1:
                             WS-CLOSE-PAREN - WS-OPEN-PAREN - 1) TO WS-ARG
            END-IF
            EVALUATE WS-WORD
                WHEN "method"
                    PERFORM OUTPUT-METHOD-FIELD
                WHEN "yield"
                    PERFORM OUTPUT-YIELD
                WHEN OTHER
                    *> @checked(cond) prints "checked" when cond holds
                    MOVE WS-ARG TO WS-COND
                    PERFORM EVAL-CONDITION
                    IF WS-RESULT = "Y"
                        MOVE WS-WORD TO WS-CHUNK
                        MOVE WS-WORD-LEN TO WS-CHUNK-LEN
                        PERFORM APPEND-CHUNK
                    END-IF
            END-EVALUATE
            COMPUTE WS-POS = WS-CLOSE-PAREN + 1
        WHEN OTHER
            PERFORM LITERAL-AT
    END-EVALUATE.

LITERAL-AT.
    MOVE "@" TO WS-CHUNK(1:1)
    MOVE 1 TO WS-CHUNK-LEN
    PERFORM APPEND-CHUNK
    ADD 1 TO WS-POS.

FIND-CLOSE-PAREN.
    *> WS-OPEN-PAREN is at a "(" in WS-LINE: find the ")" that closes
    *> it, past quoted text and nested parentheses. 0 if none.
    MOVE 0 TO WS-CLOSE-PAREN WS-PAREN-DEPTH
    MOVE SPACE TO WS-IN-QUOTE
    PERFORM VARYING WS-K FROM WS-OPEN-PAREN BY 1 UNTIL WS-K > WS-LEN
        MOVE WS-LINE(WS-K:1) TO WS-CH
        IF WS-IN-QUOTE NOT = SPACE
            IF WS-CH = WS-IN-QUOTE
                MOVE SPACE TO WS-IN-QUOTE
            END-IF
        ELSE
            EVALUATE WS-CH
                WHEN "'"
                WHEN '"'
                    MOVE WS-CH TO WS-IN-QUOTE
                WHEN "("
                    ADD 1 TO WS-PAREN-DEPTH
                WHEN ")"
                    SUBTRACT 1 FROM WS-PAREN-DEPTH
                    IF WS-PAREN-DEPTH = 0
                        MOVE WS-K TO WS-CLOSE-PAREN
                        EXIT PERFORM
                    END-IF
            END-EVALUATE
        END-IF
    END-PERFORM.

OUTPUT-CSRF-FIELD.
    *> @csrf: the session's token, which VerifyCsrfToken checks
    MOVE "_token" TO WS-KEY
    PERFORM FROM-SESSION
    MOVE SPACES TO WS-CHUNK(1:64)
    MOVE 1 TO WS-CHUNK-PTR
    STRING '<input type="hidden" name="_token" value="'
        DELIMITED BY SIZE INTO WS-CHUNK WITH POINTER WS-CHUNK-PTR
    END-STRING
    COMPUTE WS-CHUNK-LEN = WS-CHUNK-PTR - 1
    PERFORM APPEND-CHUNK
    PERFORM APPEND-VAL-ESCAPED
    MOVE 1 TO WS-CHUNK-PTR
    STRING '" autocomplete="off">'
        DELIMITED BY SIZE INTO WS-CHUNK WITH POINTER WS-CHUNK-PTR
    END-STRING
    COMPUTE WS-CHUNK-LEN = WS-CHUNK-PTR - 1
    PERFORM APPEND-CHUNK.

OUTPUT-METHOD-FIELD.
    *> @method('PUT'): read by PrepareRequest's method spoofing
    PERFORM SPLIT-ARGS
    MOVE 1 TO WS-CHUNK-PTR
    STRING '<input type="hidden" name="_method" value="'
        DELIMITED BY SIZE INTO WS-CHUNK WITH POINTER WS-CHUNK-PTR
    END-STRING
    COMPUTE WS-CHUNK-LEN = WS-CHUNK-PTR - 1
    PERFORM APPEND-CHUNK
    MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-ARG1 TRAILING)) TO WS-VAL-LEN
    IF WS-VAL-LEN > 0
        MOVE WS-ARG1(1:WS-VAL-LEN) TO WS-VAL(1:WS-VAL-LEN)
    END-IF
    PERFORM APPEND-VAL-ESCAPED
    MOVE '">' TO WS-CHUNK(1:2)
    MOVE 2 TO WS-CHUNK-LEN
    PERFORM APPEND-CHUNK.

OUTPUT-YIELD.
    *> @yield('name') or @yield('name', 'default')
    PERFORM SPLIT-ARGS
    MOVE SPACES TO WS-KEY
    STRING "section." DELIMITED BY SIZE
           WS-ARG1 DELIMITED BY SPACE
        INTO WS-KEY
    END-STRING
    PERFORM FIND-KEY
    IF WS-IDX > 0
        MOVE VD-LEN(WS-IDX) TO WS-CHUNK-LEN
        IF WS-CHUNK-LEN > 0
            MOVE VD-VAL(WS-IDX)(1:WS-CHUNK-LEN)
                TO WS-CHUNK(1:WS-CHUNK-LEN)
            PERFORM APPEND-CHUNK
        END-IF
    ELSE
        MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-ARG2 TRAILING))
            TO WS-VAL-LEN
        IF WS-VAL-LEN > 0
            MOVE WS-ARG2(1:WS-VAL-LEN) TO WS-VAL(1:WS-VAL-LEN)
            PERFORM APPEND-VAL-ESCAPED
        END-IF
    END-IF.

*> ---- expressions --------------------------------------------------

RESOLVE-VALUE.
    *> WS-EXPR -> WS-VAL(1:WS-VAL-LEN); WS-VAL-FOUND is "N" if unset
    MOVE 0 TO WS-VAL-LEN
    MOVE "N" TO WS-VAL-FOUND
    MOVE FUNCTION TRIM(WS-EXPR) TO WS-EXPR-TMP
    MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-EXPR-TMP TRAILING))
        TO WS-EXPR-LEN
    IF WS-EXPR-TMP(1:4) = "old("
        *> old('field'): the input flashed by a failed validation.
        *> old('field', default): the default if nothing was flashed.
        MOVE 5 TO WS-ARG-POS
        PERFORM QUOTED-ARG
        MOVE SPACES TO WS-KEY
        STRING "old." DELIMITED BY SIZE
               WS-ARG-KEY DELIMITED BY SPACE
            INTO WS-KEY
        END-STRING
        PERFORM FROM-SESSION
        IF WS-VAL-FOUND = "Y"
            EXIT PARAGRAPH
        END-IF
        PERFORM OLD-DEFAULT
        MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-EXPR-TMP TRAILING))
            TO WS-EXPR-LEN
    END-IF
    PERFORM RESOLVE-SIMPLE.

OLD-DEFAULT.
    *> After the key's closing quote: ", default)" -> WS-EXPR-TMP
    MOVE WS-ARG-END TO WS-K
    PERFORM UNTIL WS-K > WS-EXPR-LEN
        IF WS-EXPR-TMP(WS-K:1) NOT = SPACE
            EXIT PERFORM
        END-IF
        ADD 1 TO WS-K
    END-PERFORM
    IF WS-K > WS-EXPR-LEN
        MOVE SPACES TO WS-EXPR-TMP
        EXIT PARAGRAPH
    END-IF
    IF WS-EXPR-TMP(WS-K:1) NOT = ","
        MOVE SPACES TO WS-EXPR-TMP
        EXIT PARAGRAPH
    END-IF
    MOVE WS-EXPR-LEN TO J
    PERFORM UNTIL J <= WS-K
        IF WS-EXPR-TMP(J:1) = ")"
            EXIT PERFORM
        END-IF
        SUBTRACT 1 FROM J
    END-PERFORM
    IF J <= WS-K + 1
        MOVE SPACES TO WS-EXPR-TMP
        EXIT PARAGRAPH
    END-IF
    MOVE WS-EXPR-TMP(WS-K + 1:J - WS-K - 1) TO WS-DEFAULT-EXPR
    MOVE FUNCTION TRIM(WS-DEFAULT-EXPR) TO WS-EXPR-TMP.

QUOTED-ARG.
    *> The quoted string at or after WS-ARG-POS in WS-EXPR-TMP ->
    *> WS-ARG-KEY; WS-ARG-END is just past its closing quote
    MOVE SPACES TO WS-ARG-KEY
    MOVE WS-ARG-POS TO WS-K
    PERFORM UNTIL WS-K > WS-EXPR-LEN
        IF WS-EXPR-TMP(WS-K:1) NOT = SPACE
            EXIT PERFORM
        END-IF
        ADD 1 TO WS-K
    END-PERFORM
    MOVE WS-K TO WS-ARG-END
    IF WS-K > WS-EXPR-LEN
        EXIT PARAGRAPH
    END-IF
    MOVE WS-EXPR-TMP(WS-K:1) TO WS-QUOTE
    IF WS-QUOTE NOT = "'" AND WS-QUOTE NOT = '"'
        EXIT PARAGRAPH
    END-IF
    MOVE 0 TO WS-RUN2
    INSPECT WS-EXPR-TMP(WS-K + 1:) TALLYING WS-RUN2
        FOR CHARACTERS BEFORE INITIAL WS-QUOTE
    IF WS-RUN2 > 0 AND WS-RUN2 <= LENGTH OF WS-ARG-KEY
        MOVE WS-EXPR-TMP(WS-K + 1:WS-RUN2) TO WS-ARG-KEY
    END-IF
    COMPUTE WS-ARG-END = WS-K + WS-RUN2 + 2.

RESOLVE-SIMPLE.
    *> WS-EXPR-TMP (WS-EXPR-LEN long): anything but old()
    IF WS-EXPR-LEN = 0
        EXIT PARAGRAPH
    END-IF
    EVALUATE TRUE
        WHEN WS-EXPR-TMP(1:1) = "'" OR WS-EXPR-TMP(1:1) = '"'
            *> 'a literal'
            IF WS-EXPR-LEN >= 2
                IF WS-EXPR-TMP(WS-EXPR-LEN:1) = WS-EXPR-TMP(1:1)
                    MOVE "Y" TO WS-VAL-FOUND
                    COMPUTE WS-VAL-LEN = WS-EXPR-LEN - 2
                    IF WS-VAL-LEN > 0
                        MOVE WS-EXPR-TMP(2:WS-VAL-LEN)
                            TO WS-VAL(1:WS-VAL-LEN)
                    END-IF
                END-IF
            END-IF
        WHEN WS-EXPR-TMP(1:1) IS NUMERIC
            MOVE "Y" TO WS-VAL-FOUND
            MOVE WS-EXPR-LEN TO WS-VAL-LEN
            MOVE WS-EXPR-TMP(1:WS-EXPR-LEN) TO WS-VAL(1:WS-VAL-LEN)
        WHEN WS-EXPR-TMP(1:8) = "session("
            MOVE 9 TO WS-ARG-POS
            PERFORM QUOTED-ARG
            MOVE WS-ARG-KEY TO WS-KEY
            PERFORM FROM-SESSION
        WHEN WS-EXPR-TMP(1:12) = "csrf_token()"
            MOVE "_token" TO WS-KEY
            PERFORM FROM-SESSION
        WHEN WS-EXPR-TMP(1:8) = "auth()->"
            PERFORM FROM-AUTH
        WHEN WS-EXPR-TMP(1:14) = "$errors->any()"
            *> The validator flashes the error count as "errors"
            MOVE "errors" TO WS-KEY
            PERFORM FROM-SESSION
        WHEN WS-EXPR-TMP(1:15) = "$errors->first("
            MOVE 16 TO WS-ARG-POS
            PERFORM ERROR-FOR-ARG
        WHEN WS-EXPR-TMP(1:13) = "$errors->has("
            MOVE 14 TO WS-ARG-POS
            PERFORM ERROR-FOR-ARG
        WHEN WS-EXPR-TMP = "$message" AND WS-MESSAGE-KEY NOT = SPACES
            *> Inside @error('field'), $message is that field's error
            MOVE WS-MESSAGE-KEY TO WS-KEY
            PERFORM FROM-SESSION
        WHEN OTHER
            *> $user->name -> the view variable "user.name"
            IF WS-EXPR-TMP(1:1) = "$"
                MOVE WS-EXPR-TMP(2:) TO WS-EXPR
            ELSE
                MOVE WS-EXPR-TMP TO WS-EXPR
            END-IF
            PERFORM ARROWS-TO-DOTS
            PERFORM FIND-KEY
            IF WS-IDX > 0
                MOVE "Y" TO WS-VAL-FOUND
                MOVE VD-LEN(WS-IDX) TO WS-VAL-LEN
                IF WS-VAL-LEN > 0
                    MOVE VD-VAL(WS-IDX)(1:WS-VAL-LEN)
                        TO WS-VAL(1:WS-VAL-LEN)
                END-IF
            END-IF
    END-EVALUATE.

FROM-AUTH.
    *> auth()->check(), ->guest(), ->id(), ->user(), ->user()->column.
    *> A guest has no columns: those are unset, like null in PHP.
    CALL "AuthCheck" USING WS-AUTH-CHECK
    EVALUATE TRUE
        WHEN WS-EXPR-TMP(1:WS-EXPR-LEN) = "auth()->check()"
          OR WS-EXPR-TMP(1:WS-EXPR-LEN) = "auth()->user()"
            IF WS-AUTH-CHECK = "Y"
                MOVE "Y" TO WS-VAL-FOUND
                MOVE 1 TO WS-VAL-LEN
                MOVE "1" TO WS-VAL(1:1)
            END-IF
        WHEN WS-EXPR-TMP(1:WS-EXPR-LEN) = "auth()->guest()"
            IF WS-AUTH-CHECK = "N"
                MOVE "Y" TO WS-VAL-FOUND
                MOVE 1 TO WS-VAL-LEN
                MOVE "1" TO WS-VAL(1:1)
            END-IF
        WHEN WS-EXPR-TMP(1:WS-EXPR-LEN) = "auth()->id()"
            IF WS-AUTH-CHECK = "Y"
                CALL "AuthId" USING WS-VAL(1:32)
                PERFORM FOUND-AUTH-VALUE
            END-IF
        WHEN WS-EXPR-TMP(1:16) = "auth()->user()->"
         AND WS-EXPR-LEN > 16
         AND WS-EXPR-LEN - 16 <= LENGTH OF WS-AUTH-FIELD
            IF WS-AUTH-CHECK = "Y"
                MOVE WS-EXPR-TMP(17:WS-EXPR-LEN - 16) TO WS-AUTH-FIELD
                CALL "AuthUser" USING WS-AUTH-FIELD WS-VAL(1:256)
                PERFORM FOUND-AUTH-VALUE
            END-IF
    END-EVALUATE.

FOUND-AUTH-VALUE.
    MOVE "Y" TO WS-VAL-FOUND
    MOVE 0 TO WS-VAL-LEN
    IF WS-VAL(1:256) NOT = SPACES
        MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-VAL(1:256) TRAILING))
            TO WS-VAL-LEN
    END-IF.

ERROR-FOR-ARG.
    PERFORM QUOTED-ARG
    MOVE SPACES TO WS-KEY
    STRING "errors." DELIMITED BY SIZE
           WS-ARG-KEY DELIMITED BY SPACE
        INTO WS-KEY
    END-STRING
    PERFORM FROM-SESSION.

FROM-SESSION.
    *> WS-KEY in the session -> WS-VAL. Only while a request has the
    *> session open: error pages rendered without one see nothing.
    MOVE 0 TO WS-VAL-LEN
    MOVE "N" TO WS-VAL-FOUND
    IF SS-ACTIVE NOT = "Y"
        EXIT PARAGRAPH
    END-IF
    PERFORM VARYING I FROM 1 BY 1 UNTIL I > SS-COUNT
        IF SS-KEY(I) = WS-KEY
            MOVE "Y" TO WS-VAL-FOUND
            MOVE FUNCTION LENGTH(FUNCTION TRIM(SS-VAL(I) TRAILING))
                TO WS-VAL-LEN
            IF WS-VAL-LEN > 0
                MOVE SS-VAL(I)(1:WS-VAL-LEN) TO WS-VAL(1:WS-VAL-LEN)
            END-IF
            EXIT PERFORM
        END-IF
    END-PERFORM.

ARROWS-TO-DOTS.
    *> $user->name -> "user.name";  $user->name() -> "user.name"
    MOVE SPACES TO WS-KEY
    MOVE 0 TO WS-KEY-LEN
    MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-EXPR TRAILING)) TO WS-EXPR-LEN
    MOVE 1 TO J
    PERFORM UNTIL J > WS-EXPR-LEN OR WS-KEY-LEN >= LENGTH OF WS-KEY
        EVALUATE TRUE
            WHEN WS-EXPR(J:2) = "->"
                ADD 1 TO WS-KEY-LEN
                MOVE "." TO WS-KEY(WS-KEY-LEN:1)
                ADD 2 TO J
            WHEN WS-EXPR(J:2) = "()"
                ADD 2 TO J
            WHEN OTHER
                ADD 1 TO WS-KEY-LEN
                MOVE WS-EXPR(J:1) TO WS-KEY(WS-KEY-LEN:1)
                ADD 1 TO J
        END-EVALUATE
    END-PERFORM.

FIND-KEY.
    MOVE 0 TO WS-IDX
    PERFORM VARYING I FROM 1 BY 1 UNTIL I > VD-COUNT
        IF VD-KEY(I) = WS-KEY
            MOVE I TO WS-IDX
            EXIT PERFORM
        END-IF
    END-PERFORM.

EXTRACT-ARG.
    *> @name('a', 'b') in WS-TRIMMED -> WS-ARG (all), WS-ARG1, WS-ARG2
    MOVE SPACES TO WS-ARG
    MOVE 0 TO WS-OPEN-PAREN
    INSPECT WS-TRIMMED TALLYING WS-OPEN-PAREN
        FOR CHARACTERS BEFORE INITIAL "("
    IF WS-OPEN-PAREN < LENGTH OF WS-TRIMMED - 1
        MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-TRIMMED TRAILING))
            TO WS-CLOSE-PAREN
        PERFORM UNTIL WS-CLOSE-PAREN <= WS-OPEN-PAREN + 1
            IF WS-TRIMMED(WS-CLOSE-PAREN:1) = ")"
                EXIT PERFORM
            END-IF
            SUBTRACT 1 FROM WS-CLOSE-PAREN
        END-PERFORM
        IF WS-CLOSE-PAREN > WS-OPEN-PAREN + 2
            MOVE WS-TRIMMED(WS-OPEN-PAREN + 2:
                            WS-CLOSE-PAREN - WS-OPEN-PAREN - 2) TO WS-ARG
        END-IF
    END-IF
    PERFORM SPLIT-ARGS.

SPLIT-ARGS.
    *> WS-ARG -> WS-ARG1, WS-ARG2, split at the first comma, unquoted
    MOVE SPACES TO WS-ARG1 WS-ARG2
    MOVE 0 TO WS-COMMA
    INSPECT WS-ARG TALLYING WS-COMMA FOR CHARACTERS BEFORE INITIAL ","
    IF WS-COMMA < LENGTH OF WS-ARG - 1
        IF WS-COMMA > 0
            MOVE WS-ARG(1:WS-COMMA) TO WS-ARG1
        END-IF
        MOVE WS-ARG(WS-COMMA + 2:) TO WS-ARG2
    ELSE
        MOVE WS-ARG TO WS-ARG1
    END-IF
    MOVE WS-ARG1 TO WS-UNQUOTE
    PERFORM UNQUOTE
    MOVE WS-UNQUOTE TO WS-ARG1
    MOVE WS-ARG2 TO WS-UNQUOTE
    PERFORM UNQUOTE
    MOVE WS-UNQUOTE TO WS-ARG2.

UNQUOTE.
    MOVE FUNCTION TRIM(WS-UNQUOTE) TO WS-UNQUOTE-TMP
    MOVE WS-UNQUOTE-TMP TO WS-UNQUOTE
    MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-UNQUOTE TRAILING)) TO WS-QLEN
    IF WS-QLEN >= 2
        IF (WS-UNQUOTE(1:1) = "'" OR WS-UNQUOTE(1:1) = '"')
           AND WS-UNQUOTE(WS-QLEN:1) = WS-UNQUOTE(1:1)
            MOVE SPACES TO WS-UNQUOTE-TMP
            IF WS-QLEN > 2
                MOVE WS-UNQUOTE(2:WS-QLEN - 2) TO WS-UNQUOTE-TMP
            END-IF
            MOVE WS-UNQUOTE-TMP TO WS-UNQUOTE
        END-IF
    END-IF.

*> ---- output -------------------------------------------------------

APPEND-VAL-ESCAPED.
    *> htmlspecialchars(WS-VAL): the reason {{ }} is safe for user input
    MOVE 0 TO WS-CHUNK-LEN
    PERFORM VARYING J FROM 1 BY 1 UNTIL J > WS-VAL-LEN
        IF WS-CHUNK-LEN > LENGTH OF WS-CHUNK - 8
            PERFORM APPEND-CHUNK
            MOVE 0 TO WS-CHUNK-LEN
        END-IF
        MOVE WS-VAL(J:1) TO WS-CH
        EVALUATE WS-CH
            WHEN "&"
                MOVE "&amp;" TO WS-CHUNK(WS-CHUNK-LEN + 1:5)
                ADD 5 TO WS-CHUNK-LEN
            WHEN "<"
                MOVE "&lt;" TO WS-CHUNK(WS-CHUNK-LEN + 1:4)
                ADD 4 TO WS-CHUNK-LEN
            WHEN ">"
                MOVE "&gt;" TO WS-CHUNK(WS-CHUNK-LEN + 1:4)
                ADD 4 TO WS-CHUNK-LEN
            WHEN '"'
                MOVE "&quot;" TO WS-CHUNK(WS-CHUNK-LEN + 1:6)
                ADD 6 TO WS-CHUNK-LEN
            WHEN "'"
                MOVE "&#039;" TO WS-CHUNK(WS-CHUNK-LEN + 1:6)
                ADD 6 TO WS-CHUNK-LEN
            WHEN OTHER
                ADD 1 TO WS-CHUNK-LEN
                MOVE WS-CH TO WS-CHUNK(WS-CHUNK-LEN:1)
        END-EVALUATE
    END-PERFORM
    PERFORM APPEND-CHUNK.

APPEND-ERROR-TEXT.
    MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-ERROR-TEXT TRAILING))
        TO WS-CHUNK-LEN
    IF WS-CHUNK-LEN > 0
        MOVE WS-ERROR-TEXT(1:WS-CHUNK-LEN) TO WS-CHUNK(1:WS-CHUNK-LEN)
        PERFORM APPEND-CHUNK
    END-IF.

APPEND-CHUNK.
    IF WS-CHUNK-LEN = 0
        EXIT PARAGRAPH
    END-IF
    EVALUATE TRUE
        WHEN WS-CAPTURING = "Y"
            IF WS-CAPTURE-LEN + WS-CHUNK-LEN > LENGTH OF WS-CAPTURE
                MOVE "Y" TO WS-OVERFLOW
            ELSE
                MOVE WS-CHUNK(1:WS-CHUNK-LEN)
                    TO WS-CAPTURE(WS-CAPTURE-LEN + 1:WS-CHUNK-LEN)
                ADD WS-CHUNK-LEN TO WS-CAPTURE-LEN
            END-IF
        WHEN WS-LAYOUT NOT = SPACES
            *> This view @extends a layout: text outside @section is dropped
            CONTINUE
        WHEN OTHER
            IF L-OUT-LEN + WS-CHUNK-LEN > FUNCTION LENGTH(L-OUT)
                MOVE "Y" TO WS-OVERFLOW
            ELSE
                COMPUTE WS-OUT-PTR = L-OUT-LEN + 1
                STRING WS-CHUNK(1:WS-CHUNK-LEN) DELIMITED BY SIZE
                    INTO L-OUT WITH POINTER WS-OUT-PTR
                END-STRING
                COMPUTE L-OUT-LEN = WS-OUT-PTR - 1
            END-IF
    END-EVALUATE.
END PROGRAM ViewRender.
