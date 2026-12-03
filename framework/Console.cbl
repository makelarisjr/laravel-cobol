*> ===============================================================
*> Console.cbl: an artisan command line, read as Symfony's console
*> reads one (framework/copybooks/console.cpy):
*>   ConsoleParse       add one word of the command line
*>   ConsoleParseLine   add every word of a line split on spaces
*>                      (no quoting): what tests run commands with
*>   ConsoleOption      $this->option('queue'): RETURN-CODE 0 and
*>                      the value if it was given, 1 if not
*> The first word that isn't an option is the command; the rest are
*> its arguments. --name=value and --name are options, and so is a
*> short -x; -q and -v are --quiet and --verbose.
*> ===============================================================

IDENTIFICATION DIVISION.
PROGRAM-ID. ConsoleParse.
DATA DIVISION.
WORKING-STORAGE SECTION.
01 WS-LEN                       PIC 9(8) COMP.
01 WS-EQUALS                    PIC 9(8) COMP.
01 WS-VALUE-AT                  PIC 9(8) COMP.
01 WS-NAME                      PIC X(256).
01 WS-VALUE                     PIC X(1024).
01 I                            PIC 9(4) COMP.
LINKAGE SECTION.
COPY "console.cpy".
01 L-WORD                       PIC X ANY LENGTH.
PROCEDURE DIVISION USING CONSOLE-INPUT L-WORD.
    MOVE 0 TO WS-LEN
    IF L-WORD NOT = SPACES
        MOVE FUNCTION LENGTH(FUNCTION TRIM(L-WORD TRAILING)) TO WS-LEN
    END-IF
    IF WS-LEN = 0
        GOBACK
    END-IF
    EVALUATE TRUE
        WHEN WS-LEN > 2 AND L-WORD(1:2) = "--"
            *> --name=value, or --name
            MOVE 0 TO WS-EQUALS
            INSPECT L-WORD(3:WS-LEN - 2) TALLYING WS-EQUALS
                FOR CHARACTERS BEFORE INITIAL "="
            IF WS-EQUALS = 0
                MOVE "An option needs a name: --name=value." TO CI-ERROR
                GOBACK
            END-IF
            MOVE SPACES TO WS-NAME WS-VALUE
            MOVE L-WORD(3:WS-EQUALS) TO WS-NAME
            IF WS-EQUALS + 2 < WS-LEN
                IF WS-LEN - WS-EQUALS - 3 > LENGTH OF CI-OPTION-VALUE(1)
                    STRING "The value of --" FUNCTION TRIM(WS-NAME)
                           " is too long."
                        DELIMITED BY SIZE INTO CI-ERROR
                    END-STRING
                    GOBACK
                END-IF
                *> The value is the rest of the word
                IF WS-LEN > WS-EQUALS + 3
                    COMPUTE WS-VALUE-AT = WS-EQUALS + 4
                    MOVE L-WORD(WS-VALUE-AT:) TO WS-VALUE
                END-IF
            END-IF
            PERFORM ADD-OPTION
        WHEN WS-LEN > 1 AND L-WORD(1:1) = "-"
            MOVE SPACES TO WS-NAME WS-VALUE
            EVALUATE L-WORD(2:WS-LEN - 1)
                WHEN "q"
                    MOVE "quiet" TO WS-NAME
                WHEN "v"
                WHEN "vv"
                WHEN "vvv"
                    MOVE "verbose" TO WS-NAME
                WHEN OTHER
                    MOVE L-WORD(2:WS-LEN - 1) TO WS-NAME
            END-EVALUATE
            PERFORM ADD-OPTION
        WHEN CI-COMMAND = SPACES
            IF WS-LEN > LENGTH OF CI-COMMAND
                MOVE "The command name is too long." TO CI-ERROR
                GOBACK
            END-IF
            MOVE L-WORD(1:WS-LEN) TO CI-COMMAND
        WHEN OTHER
            IF CI-ARGUMENT-COUNT >= 8
                MOVE "Too many arguments: a command takes at most 8."
                    TO CI-ERROR
                GOBACK
            END-IF
            IF WS-LEN > LENGTH OF CI-ARGUMENT(1)
                MOVE "An argument can be at most 256 characters."
                    TO CI-ERROR
                GOBACK
            END-IF
            ADD 1 TO CI-ARGUMENT-COUNT
            MOVE L-WORD(1:WS-LEN) TO CI-ARGUMENT(CI-ARGUMENT-COUNT)
    END-EVALUATE
    GOBACK.

ADD-OPTION.
    IF WS-NAME(33:) NOT = SPACES
        MOVE "An option's name can be at most 32 characters." TO CI-ERROR
        EXIT PARAGRAPH
    END-IF
    *> Given twice, the last one counts
    PERFORM VARYING I FROM 1 BY 1 UNTIL I > CI-OPTION-COUNT
        IF CI-OPTION-NAME(I) = WS-NAME
            EXIT PERFORM
        END-IF
    END-PERFORM
    IF I > CI-OPTION-COUNT
        IF CI-OPTION-COUNT >= 16
            MOVE "Too many options: a command takes at most 16."
                TO CI-ERROR
            EXIT PARAGRAPH
        END-IF
        ADD 1 TO CI-OPTION-COUNT
        MOVE CI-OPTION-COUNT TO I
    END-IF
    MOVE WS-NAME TO CI-OPTION-NAME(I)
    MOVE WS-VALUE TO CI-OPTION-VALUE(I).
END PROGRAM ConsoleParse.


IDENTIFICATION DIVISION.
PROGRAM-ID. ConsoleParseLine.
DATA DIVISION.
WORKING-STORAGE SECTION.
01 WS-WORD                      PIC X(1024).
01 WS-PTR                       PIC 9(8) COMP.
01 WS-LEN                       PIC 9(8) COMP.
LINKAGE SECTION.
COPY "console.cpy".
01 L-LINE                       PIC X ANY LENGTH.
PROCEDURE DIVISION USING CONSOLE-INPUT L-LINE.
    *> "queue:work --once --queue=high": each word through
    *> ConsoleParse
    MOVE FUNCTION LENGTH(L-LINE) TO WS-LEN
    MOVE 1 TO WS-PTR
    PERFORM UNTIL WS-PTR > WS-LEN
        MOVE SPACES TO WS-WORD
        UNSTRING L-LINE DELIMITED BY ALL SPACES
            INTO WS-WORD
            WITH POINTER WS-PTR
        END-UNSTRING
        IF WS-WORD NOT = SPACES
            CALL "ConsoleParse" USING CONSOLE-INPUT WS-WORD
        END-IF
    END-PERFORM
    GOBACK.
END PROGRAM ConsoleParseLine.


IDENTIFICATION DIVISION.
PROGRAM-ID. ConsoleOption.
DATA DIVISION.
WORKING-STORAGE SECTION.
01 I                            PIC 9(4) COMP.
LINKAGE SECTION.
COPY "console.cpy".
01 L-NAME                       PIC X ANY LENGTH.
01 L-VALUE                      PIC X ANY LENGTH.
PROCEDURE DIVISION USING CONSOLE-INPUT L-NAME L-VALUE.
    *> $this->option('queue'): RETURN-CODE 0 and its value (blank for
    *> a flag like --once) if it was given; 1 and blank if not
    MOVE SPACES TO L-VALUE
    PERFORM VARYING I FROM 1 BY 1 UNTIL I > CI-OPTION-COUNT
        IF CI-OPTION-NAME(I) = L-NAME
            MOVE CI-OPTION-VALUE(I) TO L-VALUE
            MOVE 0 TO RETURN-CODE
            GOBACK
        END-IF
    END-PERFORM
    MOVE 1 TO RETURN-CODE
    GOBACK.
END PROGRAM ConsoleOption.
