*> ===============================================================
*> Process.cbl: Laravel's Process facade. Builds a command, runs it,
*> and hands back its exit code and output:
*>
*>   INITIALIZE PENDING-PROCESS
*>   CALL "ProcessArg" USING PENDING-PROCESS "git"
*>   CALL "ProcessArg" USING PENDING-PROCESS "rev-parse"
*>   CALL "ProcessArg" USING PENDING-PROCESS "HEAD"
*>   CALL "ProcessRun" USING PENDING-PROCESS PROCESS-RESULT
*>
*> Builders (framework/copybooks/process.cpy holds the sizes):
*>   ProcessArg       one argument: Process::run(['git', 'status'])
*>   ProcessCommand   a command line for /bin/sh instead:
*>                    Process::run('ls -la | wc -l')
*>   ProcessEnv       ->env(['NAME' => 'value'])
*>   ProcessPath      ->path($directory)
*>   ProcessInput     ->input($text): the process's stdin
*>   ProcessTimeout   ->timeout($seconds); the default is 60
*>   ProcessForever   ->forever(): no timeout
*>   ProcessThrow     ->throw(): failing is an error
*>   ProcessRun       ->run(): RETURN-CODE 0 and PROCESS-RESULT
*>   ProcessOutputLine  one line of the output, without its line break
*>
*> RETURN-CODE is 1 only where Laravel throws: the process could not
*> start, ran past its timeout ("The process "..." exceeded the
*> timeout of 60 seconds."), or failed after ProcessThrow. Otherwise
*> a process that fails is a result like any other: PROC-FAILED,
*> with its exit code and output.
*>
*> How it runs: the command goes into a shell script in TMPDIR, with
*> every argument in single quotes, so nothing in an argument is
*> ever read by the shell; then /bin/sh runs the script. The script,
*> stdin, stdout and stderr are temporary files, readable only by
*> this user and deleted afterwards. ProcessEnv's values are set in
*> this process just for the run, and put back after, so a secret in
*> one never shows on a command line. The timeout is kept by perl,
*> which macOS and Debian both come with: it starts the program,
*> sends it SIGTERM when the time is up, and SIGKILL five seconds
*> later if it is still there. ProcessForever runs the program
*> without perl.
*>
*> Process::fake() for tests: ProcessFake, ProcessFakeSequence,
*> ProcessFakeErrorOutput, ProcessPreventStrayProcesses and
*> ProcessFakeReset, with the assertions in tests/TestCase.cbl.
*> ===============================================================

IDENTIFICATION DIVISION.
PROGRAM-ID. ProcessArg.
DATA DIVISION.
WORKING-STORAGE SECTION.
01 WS-LEN                       PIC 9(8) COMP.
01 WS-NULS                      PIC 9(8) COMP.
LINKAGE SECTION.
COPY "process.cpy".
01 L-VALUE                      PIC X ANY LENGTH.
PROCEDURE DIVISION USING PENDING-PROCESS L-VALUE.
    *> An argument loses its trailing spaces, as every COBOL field
    *> does; a blank one is an empty argument, ''
    IF PP-ERROR NOT = SPACES
        GOBACK
    END-IF
    IF PP-SHELL-LEN > 0
        MOVE "A process is a command line or a list of arguments, not both."
            TO PP-ERROR
        GOBACK
    END-IF
    IF PP-ARG-COUNT >= 32
        MOVE "A process can have at most 32 arguments, the program included."
            TO PP-ERROR
        GOBACK
    END-IF
    MOVE 0 TO WS-LEN
    IF L-VALUE NOT = SPACES
        MOVE FUNCTION LENGTH(FUNCTION TRIM(L-VALUE TRAILING)) TO WS-LEN
    END-IF
    IF WS-LEN > LENGTH OF PP-ARG-VALUE(1)
        MOVE "An argument can be at most 1,024 characters." TO PP-ERROR
        GOBACK
    END-IF
    IF WS-LEN > 0
        MOVE 0 TO WS-NULS
        INSPECT L-VALUE(1:WS-LEN) TALLYING WS-NULS FOR ALL X"00"
        IF WS-NULS > 0
            MOVE "An argument can't contain a NUL byte." TO PP-ERROR
            GOBACK
        END-IF
    END-IF
    ADD 1 TO PP-ARG-COUNT
    MOVE WS-LEN TO PP-ARG-LEN(PP-ARG-COUNT)
    MOVE SPACES TO PP-ARG-VALUE(PP-ARG-COUNT)
    IF WS-LEN > 0
        MOVE L-VALUE(1:WS-LEN) TO PP-ARG-VALUE(PP-ARG-COUNT)
    END-IF
    GOBACK.
END PROGRAM ProcessArg.


IDENTIFICATION DIVISION.
PROGRAM-ID. ProcessCommand.
DATA DIVISION.
WORKING-STORAGE SECTION.
01 WS-LEN                       PIC 9(8) COMP.
01 WS-NULS                      PIC 9(8) COMP.
LINKAGE SECTION.
COPY "process.cpy".
01 L-LINE                       PIC X ANY LENGTH.
PROCEDURE DIVISION USING PENDING-PROCESS L-LINE.
    *> Process::run('ls -la | wc -l'): /bin/sh -c 'ls -la | wc -l'.
    *> The shell reads this line, so never build one from input:
    *> give the program and its arguments to ProcessArg instead.
    IF PP-ERROR NOT = SPACES
        GOBACK
    END-IF
    IF PP-ARG-COUNT > 0 OR PP-SHELL-LEN > 0
        MOVE "A process is a command line or a list of arguments, not both."
            TO PP-ERROR
        GOBACK
    END-IF
    MOVE 0 TO WS-LEN
    IF L-LINE NOT = SPACES
        MOVE FUNCTION LENGTH(FUNCTION TRIM(L-LINE TRAILING)) TO WS-LEN
    END-IF
    IF WS-LEN = 0
        MOVE "A process needs a command to run." TO PP-ERROR
        GOBACK
    END-IF
    IF WS-LEN > LENGTH OF PP-SHELL
        MOVE "A command line can be at most 4,096 characters." TO PP-ERROR
        GOBACK
    END-IF
    MOVE 0 TO WS-NULS
    INSPECT L-LINE(1:WS-LEN) TALLYING WS-NULS FOR ALL X"00"
    IF WS-NULS > 0
        MOVE "A command line can't contain a NUL byte." TO PP-ERROR
        GOBACK
    END-IF
    MOVE WS-LEN TO PP-SHELL-LEN
    MOVE L-LINE(1:WS-LEN) TO PP-SHELL
    GOBACK.
END PROGRAM ProcessCommand.


IDENTIFICATION DIVISION.
PROGRAM-ID. ProcessEnv.
DATA DIVISION.
WORKING-STORAGE SECTION.
01 WS-NAME                      PIC X(64).
01 WS-NAME-LEN                  PIC 9(8) COMP.
01 WS-LEN                       PIC 9(8) COMP.
01 WS-NULS                      PIC 9(8) COMP.
01 WS-C                         PIC X.
01 I                            PIC 9(4) COMP.
LINKAGE SECTION.
COPY "process.cpy".
01 L-NAME                       PIC X ANY LENGTH.
01 L-VALUE                      PIC X ANY LENGTH.
PROCEDURE DIVISION USING PENDING-PROCESS L-NAME L-VALUE.
    *> ->env(['NAME' => 'value']): one variable, set for the process
    *> on top of this process's environment. A name given twice
    *> keeps the second value.
    IF PP-ERROR NOT = SPACES
        GOBACK
    END-IF
    MOVE 0 TO WS-NAME-LEN
    IF L-NAME NOT = SPACES
        MOVE FUNCTION LENGTH(FUNCTION TRIM(L-NAME)) TO WS-NAME-LEN
    END-IF
    IF WS-NAME-LEN = 0 OR WS-NAME-LEN > LENGTH OF WS-NAME
        MOVE "An environment variable needs a name of up to 64 characters."
            TO PP-ERROR
        GOBACK
    END-IF
    MOVE FUNCTION TRIM(L-NAME) TO WS-NAME
    *> Letters, digits and underscores, not starting with a digit
    PERFORM VARYING I FROM 1 BY 1 UNTIL I > WS-NAME-LEN
        MOVE WS-NAME(I:1) TO WS-C
        IF NOT ((WS-C >= "A" AND WS-C <= "Z")
                OR (WS-C >= "a" AND WS-C <= "z")
                OR WS-C = "_"
                OR (I > 1 AND WS-C >= "0" AND WS-C <= "9"))
            STRING "[" WS-NAME(1:WS-NAME-LEN)
                   "] is not a valid environment variable name."
                DELIMITED BY SIZE INTO PP-ERROR
            END-STRING
            GOBACK
        END-IF
    END-PERFORM
    MOVE 0 TO WS-LEN
    IF L-VALUE NOT = SPACES
        MOVE FUNCTION LENGTH(FUNCTION TRIM(L-VALUE TRAILING)) TO WS-LEN
    END-IF
    IF WS-LEN > LENGTH OF PP-ENV-VALUE(1)
        MOVE "An environment variable's value can be at most 1,024 characters."
            TO PP-ERROR
        GOBACK
    END-IF
    IF WS-LEN > 0
        MOVE 0 TO WS-NULS
        INSPECT L-VALUE(1:WS-LEN) TALLYING WS-NULS FOR ALL X"00"
        IF WS-NULS > 0
            MOVE "An environment variable can't contain a NUL byte."
                TO PP-ERROR
            GOBACK
        END-IF
    END-IF
    PERFORM VARYING I FROM 1 BY 1 UNTIL I > PP-ENV-COUNT
        IF PP-ENV-NAME(I) = WS-NAME
            EXIT PERFORM
        END-IF
    END-PERFORM
    IF I > PP-ENV-COUNT
        IF PP-ENV-COUNT >= 16
            MOVE "A process can be given at most 16 environment variables."
                TO PP-ERROR
            GOBACK
        END-IF
        ADD 1 TO PP-ENV-COUNT
        MOVE PP-ENV-COUNT TO I
    END-IF
    MOVE WS-NAME TO PP-ENV-NAME(I)
    MOVE SPACES TO PP-ENV-VALUE(I)
    IF WS-LEN > 0
        MOVE L-VALUE(1:WS-LEN) TO PP-ENV-VALUE(I)
    END-IF
    GOBACK.
END PROGRAM ProcessEnv.


IDENTIFICATION DIVISION.
PROGRAM-ID. ProcessPath.
DATA DIVISION.
WORKING-STORAGE SECTION.
01 WS-LEN                       PIC 9(8) COMP.
01 WS-NULS                      PIC 9(8) COMP.
LINKAGE SECTION.
COPY "process.cpy".
01 L-DIRECTORY                  PIC X ANY LENGTH.
PROCEDURE DIVISION USING PENDING-PROCESS L-DIRECTORY.
    *> ->path(storage_path('app')): where the process starts. Blank
    *> is the app's own directory, as base_path() is Laravel's.
    IF PP-ERROR NOT = SPACES
        GOBACK
    END-IF
    MOVE 0 TO WS-LEN
    IF L-DIRECTORY NOT = SPACES
        MOVE FUNCTION LENGTH(FUNCTION TRIM(L-DIRECTORY TRAILING)) TO WS-LEN
    END-IF
    IF WS-LEN > LENGTH OF PP-PATH
        MOVE "A working directory can be at most 512 characters." TO PP-ERROR
        GOBACK
    END-IF
    IF WS-LEN > 0
        MOVE 0 TO WS-NULS
        INSPECT L-DIRECTORY(1:WS-LEN) TALLYING WS-NULS FOR ALL X"00"
        IF WS-NULS > 0
            MOVE "A working directory can't contain a NUL byte." TO PP-ERROR
            GOBACK
        END-IF
    END-IF
    MOVE SPACES TO PP-PATH
    IF WS-LEN > 0
        MOVE L-DIRECTORY(1:WS-LEN) TO PP-PATH
    END-IF
    GOBACK.
END PROGRAM ProcessPath.


IDENTIFICATION DIVISION.
PROGRAM-ID. ProcessInput.
DATA DIVISION.
WORKING-STORAGE SECTION.
01 WS-LEN                       PIC 9(8) COMP.
LINKAGE SECTION.
COPY "process.cpy".
01 L-TEXT                       PIC X ANY LENGTH.
PROCEDURE DIVISION USING PENDING-PROCESS L-TEXT.
    *> ->input($text): what the process reads on stdin, byte for
    *> byte (line breaks included), less trailing spaces. Without
    *> it, stdin is empty.
    IF PP-ERROR NOT = SPACES
        GOBACK
    END-IF
    MOVE 0 TO WS-LEN
    IF L-TEXT NOT = SPACES
        MOVE FUNCTION LENGTH(FUNCTION TRIM(L-TEXT TRAILING)) TO WS-LEN
    END-IF
    IF WS-LEN > LENGTH OF PP-INPUT
        MOVE "A process's input can be at most 64 KB." TO PP-ERROR
        GOBACK
    END-IF
    MOVE WS-LEN TO PP-INPUT-LEN
    MOVE SPACES TO PP-INPUT
    IF WS-LEN > 0
        MOVE L-TEXT(1:WS-LEN) TO PP-INPUT
    END-IF
    GOBACK.
END PROGRAM ProcessInput.


IDENTIFICATION DIVISION.
PROGRAM-ID. ProcessTimeout.
DATA DIVISION.
WORKING-STORAGE SECTION.
01 WS-NUMBER                    PIC 9(9).
LINKAGE SECTION.
COPY "process.cpy".
01 L-SECONDS                    PIC X ANY LENGTH.
PROCEDURE DIVISION USING PENDING-PROCESS L-SECONDS.
    *> ->timeout(120): seconds the process may run
    CALL "HttpWholeNumber" USING L-SECONDS WS-NUMBER
    IF RETURN-CODE NOT = 0 OR WS-NUMBER < 1 OR WS-NUMBER > 999999
        IF PP-ERROR = SPACES
            STRING "Timeout [" FUNCTION TRIM(L-SECONDS)
                   "] is not a number of seconds from 1 to 999999."
                DELIMITED BY SIZE INTO PP-ERROR
            END-STRING
        END-IF
        GOBACK
    END-IF
    MOVE WS-NUMBER TO PP-TIMEOUT
    MOVE "N" TO PP-FOREVER
    GOBACK.
END PROGRAM ProcessTimeout.


IDENTIFICATION DIVISION.
PROGRAM-ID. ProcessForever.
DATA DIVISION.
LINKAGE SECTION.
COPY "process.cpy".
PROCEDURE DIVISION USING PENDING-PROCESS.
    *> ->forever(): run for as long as it takes
    MOVE "Y" TO PP-FOREVER
    GOBACK.
END PROGRAM ProcessForever.


IDENTIFICATION DIVISION.
PROGRAM-ID. ProcessThrow.
DATA DIVISION.
LINKAGE SECTION.
COPY "process.cpy".
PROCEDURE DIVISION USING PENDING-PROCESS.
    *> ->throw(): a non-zero exit code sets RETURN-CODE 1, with
    *> 'The command "..." failed.' in PROC-EXCEPTION
    MOVE "Y" TO PP-THROW
    GOBACK.
END PROGRAM ProcessThrow.


IDENTIFICATION DIVISION.
PROGRAM-ID. ProcessRun.
ENVIRONMENT DIVISION.
CONFIGURATION SECTION.
SPECIAL-NAMES.
    CALL-CONVENTION 8 IS STATIC-LINK.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "processfake.cpy".
01 WS-RC                        PIC 9.
01 WS-TIMEOUT                   PIC 9(6).
01 WS-TIMEOUT-EDIT              PIC Z(5)9.
01 WS-EXIT-EDIT                 PIC ZZ9.
*> The script /bin/sh runs, and what goes into it
01 WS-SCRIPT                    PIC X(150000).
01 WS-SCRIPT-LEN                PIC 9(8) COMP.
01 WS-PTR                       PIC 9(8) COMP.
01 WS-OVERFLOW                  PIC X.
01 WS-TEXT                      PIC X(4096).
01 WS-TEXT-LEN                  PIC 9(8) COMP.
01 WS-C                         PIC X.
*> perl keeps the timeout. It starts the program (the arguments
*> after the seconds and the marker file) in a process group of its
*> own. When the time is up it writes the marker and sends the group
*> SIGTERM, then SIGKILL five seconds later, so whatever the program
*> started stops too. It exits as a shell would: the program's exit
*> code, or 128 + the signal that stopped it. No ' in here: the
*> script quotes it whole.
01 WS-PERL                      PIC X(512) VALUE
    '($t,$m)=splice(@ARGV,0,2);$p=fork;exit 126 unless defined $p;'
  & 'if(!$p){setpgrp(0,0);exec {$ARGV[0]} @ARGV;'
  & 'print STDERR "$ARGV[0]: $!\n";exit 127}'
  & '$SIG{ALRM}=sub{open(F,">",$m);close(F);kill("TERM",-$p);'
  & '$SIG{ALRM}=sub{kill("KILL",-$p)};alarm(5)};alarm($t);'
  & 'do{$r=waitpid($p,0)}while($r==-1&&$!==4);$s=$?;'
  & 'exit($s&127?128+($s&127):$s>>8)'.
*> Fakes
01 WS-MATCH                     PIC X.
01 WS-FAKE-AT                   PIC 9(4) COMP.
01 WS-SEQUENCE-EMPTY            PIC X.
*> The environment, as it was before the run
01 WS-SAVED-ENVIRONMENT.
    05 WS-SAVED OCCURS 16 TIMES.
        10 WS-SAVED-SET         PIC X.
        10 WS-SAVED-VALUE       PIC X(8192).
01 WS-C-NAME                    PIC X(65).
*> Files
01 WS-TMPDIR                    PIC X(1024).
01 WS-TMPDIR-LEN                PIC 9(8) COMP.
01 WS-CWD                       PIC X(512).
01 WS-RELATIVE                  PIC X(1024).
01 WS-QUOTES                    PIC 9(8) COMP.
01 WS-RANDOM                    PIC X(40).
01 WS-TEMP                      PIC X(260).
01 WS-SUFFIX                    PIC X(8).
01 WS-FILE-PATH                 PIC X(270).
01 WS-COMMAND                   PIC X(300).
01 WS-WAIT-STATUS               PIC S9(9).
01 WS-EXIT                      PIC 9(4).
01 WS-SIGNAL                    PIC 9(4).
01 WS-MASK                      USAGE BINARY-LONG.
01 WS-OLD-MASK                  USAGE BINARY-LONG.
01 WS-FILE-INFO.
    05 WS-FILE-SIZE             PIC X(8) COMP-X.
    05 FILLER                   PIC X(8).
01 WS-HANDLE                    PIC X(4) COMP-X.
01 WS-READ-MODE                 PIC X COMP-X VALUE 1.
01 WS-WRITE-MODE                PIC X COMP-X VALUE 2.
01 WS-DENY-MODE                 PIC X COMP-X VALUE 0.
01 WS-DEVICE                    PIC X COMP-X VALUE 0.
01 WS-OFFSET                    PIC X(8) COMP-X.
01 WS-COUNT                     PIC X(4) COMP-X.
01 WS-FLAGS                     PIC X COMP-X VALUE 0.
01 WS-IO-RC                     PIC S9(9).
01 WS-SIZE                      PIC 9(18).
01 WS-BUFFER                    PIC X(65536).
01 WS-BUFFER-LEN                PIC 9(8) COMP.
01 WS-BUFFER-CUT                PIC X.
01 WS-WRITE-FAILED              PIC X.
01 I                            PIC 9(8) COMP.
01 J                            PIC 9(8) COMP.
01 K                            PIC 9(8) COMP.
LINKAGE SECTION.
COPY "process.cpy".
PROCEDURE DIVISION USING PENDING-PROCESS PROCESS-RESULT.
    *> ->run(). RETURN-CODE 0: the process ran, and PROCESS-RESULT
    *> says how it went. 1: PROC-EXCEPTION says why it didn't, or
    *> (after ProcessThrow) that it failed.
    INITIALIZE PROCESS-RESULT
    MOVE "N" TO PROC-TIMED-OUT PROC-OUTPUT-CUT PROC-ERROR-OUTPUT-CUT
    MOVE 999 TO PROC-EXIT-CODE
    MOVE 0 TO WS-RC
    PERFORM DESCRIBE-COMMAND
    MOVE PP-TIMEOUT TO WS-TIMEOUT
    IF WS-TIMEOUT = 0
        MOVE 60 TO WS-TIMEOUT
    END-IF
    IF PP-FOREVER = "Y"
        MOVE 0 TO WS-TIMEOUT
    END-IF
    EVALUATE TRUE
        WHEN PP-ERROR NOT = SPACES
            MOVE PP-ERROR TO PROC-EXCEPTION
            MOVE 1 TO WS-RC
        WHEN PP-ARG-COUNT = 0 AND PP-SHELL-LEN = 0
            MOVE "A process needs a command to run." TO PROC-EXCEPTION
            MOVE 1 TO WS-RC
        WHEN OTHER
            PERFORM RUN-OR-FAKE
    END-EVALUATE
    *> ->throw(): ProcessFailedException
    IF WS-RC = 0 AND PROC-FAILED AND PP-THROW = "Y"
        MOVE PROC-EXIT-CODE TO WS-EXIT-EDIT
        MOVE SPACES TO PROC-EXCEPTION
        STRING 'The command "' FUNCTION TRIM(PROC-COMMAND)
               '" failed. Exit Code: ' FUNCTION TRIM(WS-EXIT-EDIT)
            DELIMITED BY SIZE INTO PROC-EXCEPTION
        END-STRING
        MOVE 1 TO WS-RC
    END-IF
    MOVE WS-RC TO RETURN-CODE
    GOBACK.

DESCRIBE-COMMAND.
    *> $result->command(): the arguments joined by spaces (what
    *> fakes and assertions match), or the command line
    MOVE SPACES TO PROC-COMMAND
    IF PP-SHELL-LEN > 0
        MOVE PP-SHELL(1:PP-SHELL-LEN) TO PROC-COMMAND
        EXIT PARAGRAPH
    END-IF
    MOVE 1 TO K
    PERFORM VARYING I FROM 1 BY 1 UNTIL I > PP-ARG-COUNT
        IF I > 1
            STRING " " DELIMITED BY SIZE INTO PROC-COMMAND WITH POINTER K
                ON OVERFLOW EXIT PERFORM
            END-STRING
        END-IF
        IF PP-ARG-LEN(I) > 0
            STRING PP-ARG-VALUE(I)(1:PP-ARG-LEN(I)) DELIMITED BY SIZE
                INTO PROC-COMMAND WITH POINTER K
                ON OVERFLOW EXIT PERFORM
            END-STRING
        END-IF
    END-PERFORM.

RUN-OR-FAKE.
    IF PF-RECORDING = "Y"
        PERFORM RECORD-RUN
        PERFORM FIND-FAKE
        IF WS-SEQUENCE-EMPTY = "Y"
            MOVE "A process was invoked, but the process result sequence is empty."
                TO PROC-EXCEPTION
            MOVE 1 TO WS-RC
            EXIT PARAGRAPH
        END-IF
        IF WS-FAKE-AT > 0
            PERFORM FAKE-RESULT
            EXIT PARAGRAPH
        END-IF
        IF PF-PREVENT-STRAY = "Y"
            STRING "Attempted process [" FUNCTION TRIM(PROC-COMMAND)
                   "] without a matching fake."
                DELIMITED BY SIZE INTO PROC-EXCEPTION
            END-STRING
            MOVE 1 TO WS-RC
            EXIT PARAGRAPH
        END-IF
    END-IF
    PERFORM RUN-PROCESS.

*> ---- fakes ---------------------------------------------------------
RECORD-RUN.
    *> For ProcessAssertRan and friends
    ADD 1 TO PF-RAN-COUNT
    IF PF-RAN-COUNT > 32
        EXIT PARAGRAPH
    END-IF
    MOVE PF-RAN-COUNT TO K
    MOVE PROC-COMMAND TO PF-RAN-COMMAND(K)
    MOVE PP-PATH TO PF-RAN-PATH(K)
    MOVE WS-TIMEOUT TO PF-RAN-TIMEOUT(K)
    MOVE PP-ENV-COUNT TO PF-RAN-ENV-COUNT(K)
    PERFORM VARYING I FROM 1 BY 1 UNTIL I > PP-ENV-COUNT
        MOVE PP-ENV-NAME(I) TO PF-RAN-ENV-NAME(K, I)
        MOVE PP-ENV-VALUE(I) TO PF-RAN-ENV-VALUE(K, I)
    END-PERFORM
    MOVE SPACES TO PF-RAN-INPUT(K)
    IF PP-INPUT-LEN > 0
        MOVE PP-INPUT(1:PP-INPUT-LEN) TO PF-RAN-INPUT(K)
    END-IF.

FIND-FAKE.
    *> The first fake whose pattern matches the command, as
    *> Str::is(). A sequence gives its next unused result.
    MOVE 0 TO WS-FAKE-AT
    MOVE "N" TO WS-SEQUENCE-EMPTY
    PERFORM VARYING I FROM 1 BY 1 UNTIL I > PF-FAKE-COUNT
        CALL "StrIs" USING PF-PATTERN(I) PROC-COMMAND WS-MATCH
        IF WS-MATCH = "Y"
            IF PF-SEQUENCE(I) = "Y"
                PERFORM VARYING J FROM I BY 1 UNTIL J > PF-FAKE-COUNT
                    IF PF-PATTERN(J) = PF-PATTERN(I)
                       AND PF-SEQUENCE(J) = "Y" AND PF-USED(J) NOT = "Y"
                        MOVE "Y" TO PF-USED(J)
                        MOVE J TO WS-FAKE-AT
                        EXIT PERFORM
                    END-IF
                END-PERFORM
                IF WS-FAKE-AT = 0
                    MOVE "Y" TO WS-SEQUENCE-EMPTY
                END-IF
            ELSE
                MOVE I TO WS-FAKE-AT
            END-IF
            EXIT PERFORM
        END-IF
    END-PERFORM.

FAKE-RESULT.
    *> Process::result($output, $errorOutput, $exitCode). As in
    *> Laravel, output that doesn't end in a line break gets one.
    MOVE PF-EXIT-CODE(WS-FAKE-AT) TO PROC-EXIT-CODE
    MOVE 0 TO PROC-OUTPUT-LEN PROC-ERROR-OUTPUT-LEN
    IF PF-OUTPUT(WS-FAKE-AT) NOT = SPACES
        MOVE FUNCTION LENGTH(FUNCTION TRIM(PF-OUTPUT(WS-FAKE-AT) TRAILING))
            TO PROC-OUTPUT-LEN
        MOVE PF-OUTPUT(WS-FAKE-AT)(1:PROC-OUTPUT-LEN) TO PROC-OUTPUT
        IF PROC-OUTPUT(PROC-OUTPUT-LEN:1) NOT = X"0A"
            ADD 1 TO PROC-OUTPUT-LEN
            MOVE X"0A" TO PROC-OUTPUT(PROC-OUTPUT-LEN:1)
        END-IF
    END-IF
    IF PF-ERROR-OUTPUT(WS-FAKE-AT) NOT = SPACES
        MOVE FUNCTION LENGTH(
                FUNCTION TRIM(PF-ERROR-OUTPUT(WS-FAKE-AT) TRAILING))
            TO PROC-ERROR-OUTPUT-LEN
        MOVE PF-ERROR-OUTPUT(WS-FAKE-AT)(1:PROC-ERROR-OUTPUT-LEN)
            TO PROC-ERROR-OUTPUT
        IF PROC-ERROR-OUTPUT(PROC-ERROR-OUTPUT-LEN:1) NOT = X"0A"
            ADD 1 TO PROC-ERROR-OUTPUT-LEN
            MOVE X"0A" TO PROC-ERROR-OUTPUT(PROC-ERROR-OUTPUT-LEN:1)
        END-IF
    END-IF.

*> ---- running it ----------------------------------------------------
RUN-PROCESS.
    PERFORM PREPARE-TEMP
    IF WS-RC NOT = 0
        EXIT PARAGRAPH
    END-IF
    PERFORM BUILD-SCRIPT
    IF WS-OVERFLOW = "Y"
        MOVE "The command is too long to run." TO PROC-EXCEPTION
        MOVE 1 TO WS-RC
        EXIT PARAGRAPH
    END-IF
    PERFORM SAVE-ENVIRONMENT
    IF WS-RC NOT = 0
        EXIT PARAGRAPH
    END-IF
    *> The files are made under umask 077: only this user can read
    *> them. The process itself runs under the umask it would have.
    MOVE "N" TO WS-WRITE-FAILED
    MOVE 63 TO WS-MASK
    CALL STATIC-LINK "umask" USING BY VALUE WS-MASK RETURNING WS-OLD-MASK
    MOVE ".sh" TO WS-SUFFIX
    PERFORM TEMP-FILE
    PERFORM WRITE-SCRIPT-FILE
    MOVE ".in" TO WS-SUFFIX
    PERFORM TEMP-FILE
    PERFORM WRITE-INPUT-FILE
    MOVE ".out" TO WS-SUFFIX
    PERFORM TEMP-FILE
    PERFORM WRITE-EMPTY-FILE
    MOVE ".err" TO WS-SUFFIX
    PERFORM TEMP-FILE
    PERFORM WRITE-EMPTY-FILE
    CALL STATIC-LINK "umask" USING BY VALUE WS-OLD-MASK RETURNING WS-MASK
    IF WS-WRITE-FAILED = "Y"
        STRING "Could not write a temporary file in "
               WS-TMPDIR(1:WS-TMPDIR-LEN) ". Is TMPDIR writable?"
            DELIMITED BY SIZE INTO PROC-EXCEPTION
        END-STRING
        MOVE 1 TO WS-RC
        PERFORM DELETE-TEMP-FILES
        EXIT PARAGRAPH
    END-IF
    PERFORM SET-ENVIRONMENT
    MOVE SPACES TO WS-COMMAND
    STRING "/bin/sh '" FUNCTION TRIM(WS-TEMP) ".sh'"
        DELIMITED BY SIZE INTO WS-COMMAND
    END-STRING
    CALL "SYSTEM" USING WS-COMMAND
    MOVE RETURN-CODE TO WS-WAIT-STATUS
    PERFORM RESTORE-ENVIRONMENT
    PERFORM READ-RESULT
    PERFORM DELETE-TEMP-FILES.

PREPARE-TEMP.
    *> TMPDIR (default /tmp), as the HTTP client's files are
    CALL "Env" USING "TMPDIR" "/tmp" WS-TMPDIR
    IF WS-TMPDIR = SPACES
        MOVE "/tmp" TO WS-TMPDIR
    END-IF
    *> The script changes directory before it runs the program, so
    *> the files' names must not depend on where it is
    IF WS-TMPDIR(1:1) NOT = "/"
        MOVE SPACES TO WS-CWD
        CALL "CBL_GET_CURRENT_DIR" USING BY VALUE 0
            BY VALUE LENGTH OF WS-CWD BY REFERENCE WS-CWD
        MOVE WS-TMPDIR TO WS-RELATIVE
        MOVE SPACES TO WS-TMPDIR
        STRING FUNCTION TRIM(WS-CWD) "/" FUNCTION TRIM(WS-RELATIVE)
            DELIMITED BY SIZE INTO WS-TMPDIR
        END-STRING
    END-IF
    MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-TMPDIR TRAILING)) TO WS-TMPDIR-LEN
    PERFORM UNTIL WS-TMPDIR-LEN <= 1
               OR WS-TMPDIR(WS-TMPDIR-LEN:1) NOT = "/"
        SUBTRACT 1 FROM WS-TMPDIR-LEN
    END-PERFORM
    MOVE 0 TO WS-QUOTES
    INSPECT WS-TMPDIR TALLYING WS-QUOTES FOR ALL "'"
    IF WS-QUOTES > 0 OR WS-TMPDIR-LEN > 200
        MOVE "TMPDIR must be a path of up to 200 characters, with no ' in it."
            TO PROC-EXCEPTION
        MOVE 1 TO WS-RC
        EXIT PARAGRAPH
    END-IF
    CALL "RandomHex" USING WS-RANDOM
    MOVE SPACES TO WS-TEMP
    STRING WS-TMPDIR(1:WS-TMPDIR-LEN) "/laravel-cobol-process-"
           WS-RANDOM(1:20)
        DELIMITED BY SIZE INTO WS-TEMP
    END-STRING.

TEMP-FILE.
    *> WS-TEMP + WS-SUFFIX (".sh", ".out", ...) in WS-FILE-PATH
    MOVE SPACES TO WS-FILE-PATH
    STRING FUNCTION TRIM(WS-TEMP) FUNCTION TRIM(WS-SUFFIX)
        DELIMITED BY SIZE INTO WS-FILE-PATH
    END-STRING.

BUILD-SCRIPT.
    *> Without a timeout:
    *>   cd '/dir' 2>/dev/null || { : > 'T.nocwd'; exit 126; }
    *>   exec 'git' 'rev-parse' 'HEAD' < 'T.in' > 'T.out' 2> 'T.err'
    *> With one, perl starts the program, and it must be there:
    *>   command -v perl >/dev/null 2>&1 || { : > 'T.noperl'; exit 127; }
    *>   exec perl -e '...' 60 'T.timeout' 'git' ... < 'T.in' > ...
    *> A command line runs as '/bin/sh' '-c' 'the line'. T, the
    *> temporary files' name, has no ' in it (TMPDIR was checked).
    MOVE 1 TO WS-PTR
    MOVE "N" TO WS-OVERFLOW
    IF WS-TIMEOUT > 0
        STRING "command -v perl >/dev/null 2>&1 || { : > '"
               FUNCTION TRIM(WS-TEMP) ".noperl'; exit 127; }" X"0A"
            DELIMITED BY SIZE INTO WS-SCRIPT WITH POINTER WS-PTR
            ON OVERFLOW MOVE "Y" TO WS-OVERFLOW
        END-STRING
    END-IF
    IF PP-PATH NOT = SPACES
        STRING "cd " DELIMITED BY SIZE INTO WS-SCRIPT WITH POINTER WS-PTR
            ON OVERFLOW MOVE "Y" TO WS-OVERFLOW
        END-STRING
        *> A directory starting with "-" would read as an option
        MOVE SPACES TO WS-TEXT
        MOVE FUNCTION LENGTH(FUNCTION TRIM(PP-PATH TRAILING)) TO WS-TEXT-LEN
        IF PP-PATH(1:1) = "-"
            STRING "./" PP-PATH(1:WS-TEXT-LEN) DELIMITED BY SIZE
                INTO WS-TEXT
            END-STRING
            ADD 2 TO WS-TEXT-LEN
        ELSE
            MOVE PP-PATH(1:WS-TEXT-LEN) TO WS-TEXT
        END-IF
        PERFORM ADD-QUOTED
        STRING " 2>/dev/null || { : > '" FUNCTION TRIM(WS-TEMP)
               ".nocwd'; exit 126; }" X"0A"
            DELIMITED BY SIZE INTO WS-SCRIPT WITH POINTER WS-PTR
            ON OVERFLOW MOVE "Y" TO WS-OVERFLOW
        END-STRING
    END-IF
    STRING "exec " DELIMITED BY SIZE INTO WS-SCRIPT WITH POINTER WS-PTR
        ON OVERFLOW MOVE "Y" TO WS-OVERFLOW
    END-STRING
    IF WS-TIMEOUT > 0
        MOVE WS-TIMEOUT TO WS-TIMEOUT-EDIT
        STRING "perl -e '" FUNCTION TRIM(WS-PERL TRAILING) "' "
               FUNCTION TRIM(WS-TIMEOUT-EDIT) " '" FUNCTION TRIM(WS-TEMP)
               ".timeout' "
            DELIMITED BY SIZE INTO WS-SCRIPT WITH POINTER WS-PTR
            ON OVERFLOW MOVE "Y" TO WS-OVERFLOW
        END-STRING
    END-IF
    IF PP-SHELL-LEN > 0
        STRING "'/bin/sh' '-c' " DELIMITED BY SIZE
            INTO WS-SCRIPT WITH POINTER WS-PTR
            ON OVERFLOW MOVE "Y" TO WS-OVERFLOW
        END-STRING
        MOVE PP-SHELL(1:PP-SHELL-LEN) TO WS-TEXT
        MOVE PP-SHELL-LEN TO WS-TEXT-LEN
        PERFORM ADD-QUOTED
    ELSE
        PERFORM VARYING I FROM 1 BY 1 UNTIL I > PP-ARG-COUNT
            IF I > 1
                MOVE " " TO WS-C
                PERFORM ADD-CHAR
            END-IF
            MOVE SPACES TO WS-TEXT
            MOVE PP-ARG-LEN(I) TO WS-TEXT-LEN
            IF WS-TEXT-LEN > 0
                MOVE PP-ARG-VALUE(I)(1:WS-TEXT-LEN) TO WS-TEXT
            END-IF
            PERFORM ADD-QUOTED
        END-PERFORM
    END-IF
    STRING " < '" FUNCTION TRIM(WS-TEMP) ".in' > '"
           FUNCTION TRIM(WS-TEMP) ".out' 2> '"
           FUNCTION TRIM(WS-TEMP) ".err'" X"0A"
        DELIMITED BY SIZE INTO WS-SCRIPT WITH POINTER WS-PTR
        ON OVERFLOW MOVE "Y" TO WS-OVERFLOW
    END-STRING
    COMPUTE WS-SCRIPT-LEN = WS-PTR - 1.

ADD-QUOTED.
    *> WS-TEXT(1:WS-TEXT-LEN) in single quotes, each ' as '\'':
    *> nothing inside is read by the shell
    MOVE "'" TO WS-C
    PERFORM ADD-CHAR
    PERFORM VARYING J FROM 1 BY 1 UNTIL J > WS-TEXT-LEN
        IF WS-TEXT(J:1) = "'"
            STRING "'\''" DELIMITED BY SIZE INTO WS-SCRIPT WITH POINTER WS-PTR
                ON OVERFLOW MOVE "Y" TO WS-OVERFLOW
            END-STRING
        ELSE
            MOVE WS-TEXT(J:1) TO WS-C
            PERFORM ADD-CHAR
        END-IF
    END-PERFORM
    MOVE "'" TO WS-C
    PERFORM ADD-CHAR.

ADD-CHAR.
    IF WS-PTR <= LENGTH OF WS-SCRIPT
        MOVE WS-C TO WS-SCRIPT(WS-PTR:1)
        ADD 1 TO WS-PTR
    ELSE
        MOVE "Y" TO WS-OVERFLOW
    END-IF.

WRITE-SCRIPT-FILE.
    CALL "CBL_CREATE_FILE" USING WS-FILE-PATH WS-WRITE-MODE WS-DENY-MODE
        WS-DEVICE WS-HANDLE
    IF RETURN-CODE NOT = 0
        MOVE "Y" TO WS-WRITE-FAILED
        EXIT PARAGRAPH
    END-IF
    MOVE 0 TO WS-OFFSET
    MOVE WS-SCRIPT-LEN TO WS-COUNT
    CALL "CBL_WRITE_FILE" USING WS-HANDLE WS-OFFSET WS-COUNT WS-FLAGS
        WS-SCRIPT
    MOVE RETURN-CODE TO WS-IO-RC
    CALL "CBL_CLOSE_FILE" USING WS-HANDLE
    IF WS-IO-RC NOT = 0
        MOVE "Y" TO WS-WRITE-FAILED
    END-IF.

WRITE-INPUT-FILE.
    CALL "CBL_CREATE_FILE" USING WS-FILE-PATH WS-WRITE-MODE WS-DENY-MODE
        WS-DEVICE WS-HANDLE
    IF RETURN-CODE NOT = 0
        MOVE "Y" TO WS-WRITE-FAILED
        EXIT PARAGRAPH
    END-IF
    MOVE 0 TO WS-IO-RC
    IF PP-INPUT-LEN > 0
        MOVE 0 TO WS-OFFSET
        MOVE PP-INPUT-LEN TO WS-COUNT
        CALL "CBL_WRITE_FILE" USING WS-HANDLE WS-OFFSET WS-COUNT WS-FLAGS
            PP-INPUT
        MOVE RETURN-CODE TO WS-IO-RC
    END-IF
    CALL "CBL_CLOSE_FILE" USING WS-HANDLE
    IF WS-IO-RC NOT = 0
        MOVE "Y" TO WS-WRITE-FAILED
    END-IF.

WRITE-EMPTY-FILE.
    *> Made now, under umask 077, so the shell's > writes into a
    *> file only this user can read
    CALL "CBL_CREATE_FILE" USING WS-FILE-PATH WS-WRITE-MODE WS-DENY-MODE
        WS-DEVICE WS-HANDLE
    IF RETURN-CODE NOT = 0
        MOVE "Y" TO WS-WRITE-FAILED
        EXIT PARAGRAPH
    END-IF
    CALL "CBL_CLOSE_FILE" USING WS-HANDLE.

SAVE-ENVIRONMENT.
    *> What each variable ProcessEnv sets was before, to put back.
    *> One too long to keep whole is not touched: the run is refused.
    PERFORM VARYING I FROM 1 BY 1 UNTIL I > PP-ENV-COUNT
        MOVE "Y" TO WS-SAVED-SET(I)
        MOVE SPACES TO WS-SAVED-VALUE(I)
        ACCEPT WS-SAVED-VALUE(I) FROM ENVIRONMENT PP-ENV-NAME(I)
            ON EXCEPTION
                MOVE "N" TO WS-SAVED-SET(I)
        END-ACCEPT
        IF WS-SAVED-VALUE(I)(LENGTH OF WS-SAVED-VALUE(I):1) NOT = SPACE
            STRING "The environment variable "
                   FUNCTION TRIM(PP-ENV-NAME(I))
                   " is too long to set for a process and put back."
                DELIMITED BY SIZE INTO PROC-EXCEPTION
            END-STRING
            MOVE 1 TO WS-RC
            EXIT PERFORM
        END-IF
    END-PERFORM.

SET-ENVIRONMENT.
    PERFORM VARYING I FROM 1 BY 1 UNTIL I > PP-ENV-COUNT
        SET ENVIRONMENT PP-ENV-NAME(I) TO PP-ENV-VALUE(I)
    END-PERFORM.

RESTORE-ENVIRONMENT.
    PERFORM VARYING I FROM 1 BY 1 UNTIL I > PP-ENV-COUNT
        IF WS-SAVED-SET(I) = "Y"
            SET ENVIRONMENT PP-ENV-NAME(I) TO WS-SAVED-VALUE(I)
        ELSE
            *> It wasn't set: unset it again, not set it to ""
            MOVE SPACES TO WS-C-NAME
            STRING FUNCTION TRIM(PP-ENV-NAME(I)) X"00"
                DELIMITED BY SIZE INTO WS-C-NAME
            END-STRING
            CALL STATIC-LINK "unsetenv" USING BY REFERENCE WS-C-NAME
        END-IF
    END-PERFORM.

READ-RESULT.
    *> SYSTEM gives the wait status: the exit code times 256
    IF WS-WAIT-STATUS < 0
        MOVE "The process could not be started." TO PROC-EXCEPTION
        MOVE 1 TO WS-RC
        EXIT PARAGRAPH
    END-IF
    COMPUTE WS-EXIT = WS-WAIT-STATUS / 256
    COMPUTE WS-SIGNAL = FUNCTION MOD(WS-WAIT-STATUS, 128)
    IF WS-SIGNAL > 0
        *> The shell itself stopped by a signal: report it as a shell
        *> would report its program's
        COMPUTE WS-EXIT = 128 + WS-SIGNAL
    END-IF
    IF WS-EXIT > 255
        MOVE 255 TO WS-EXIT
    END-IF
    MOVE WS-EXIT TO PROC-EXIT-CODE
    MOVE ".out" TO WS-SUFFIX
    PERFORM TEMP-FILE
    PERFORM READ-FILE
    MOVE WS-BUFFER-LEN TO PROC-OUTPUT-LEN
    MOVE WS-BUFFER-CUT TO PROC-OUTPUT-CUT
    IF WS-BUFFER-LEN > 0
        MOVE WS-BUFFER(1:WS-BUFFER-LEN) TO PROC-OUTPUT
    END-IF
    MOVE ".err" TO WS-SUFFIX
    PERFORM TEMP-FILE
    PERFORM READ-FILE
    MOVE WS-BUFFER-LEN TO PROC-ERROR-OUTPUT-LEN
    MOVE WS-BUFFER-CUT TO PROC-ERROR-OUTPUT-CUT
    IF WS-BUFFER-LEN > 0
        MOVE WS-BUFFER(1:WS-BUFFER-LEN) TO PROC-ERROR-OUTPUT
    END-IF
    *> What the markers say
    MOVE ".noperl" TO WS-SUFFIX
    PERFORM TEMP-FILE
    CALL "CBL_CHECK_FILE_EXIST" USING WS-FILE-PATH WS-FILE-INFO
    IF RETURN-CODE = 0
        MOVE 999 TO PROC-EXIT-CODE
        MOVE "A process timeout needs perl, which was not found. ProcessForever runs without one."
            TO PROC-EXCEPTION
        MOVE 1 TO WS-RC
        EXIT PARAGRAPH
    END-IF
    MOVE ".nocwd" TO WS-SUFFIX
    PERFORM TEMP-FILE
    CALL "CBL_CHECK_FILE_EXIST" USING WS-FILE-PATH WS-FILE-INFO
    IF RETURN-CODE = 0
        MOVE 999 TO PROC-EXIT-CODE
        STRING 'The provided cwd "' FUNCTION TRIM(PP-PATH)
               '" does not exist.'
            DELIMITED BY SIZE INTO PROC-EXCEPTION
        END-STRING
        MOVE 1 TO WS-RC
        EXIT PARAGRAPH
    END-IF
    MOVE ".timeout" TO WS-SUFFIX
    PERFORM TEMP-FILE
    CALL "CBL_CHECK_FILE_EXIST" USING WS-FILE-PATH WS-FILE-INFO
    IF RETURN-CODE = 0
        MOVE 999 TO PROC-EXIT-CODE
        MOVE "Y" TO PROC-TIMED-OUT
        MOVE WS-TIMEOUT TO WS-TIMEOUT-EDIT
        STRING 'The process "' FUNCTION TRIM(PROC-COMMAND)
               '" exceeded the timeout of ' FUNCTION TRIM(WS-TIMEOUT-EDIT)
               ' seconds.'
            DELIMITED BY SIZE INTO PROC-EXCEPTION
        END-STRING
        MOVE 1 TO WS-RC
    END-IF.

READ-FILE.
    *> WS-FILE-PATH into WS-BUFFER: up to 64 KB, and whether there
    *> was more
    MOVE 0 TO WS-BUFFER-LEN
    MOVE "N" TO WS-BUFFER-CUT
    CALL "CBL_CHECK_FILE_EXIST" USING WS-FILE-PATH WS-FILE-INFO
    IF RETURN-CODE NOT = 0
        EXIT PARAGRAPH
    END-IF
    MOVE WS-FILE-SIZE TO WS-SIZE
    IF WS-SIZE = 0
        EXIT PARAGRAPH
    END-IF
    IF WS-SIZE > LENGTH OF WS-BUFFER
        MOVE "Y" TO WS-BUFFER-CUT
        MOVE LENGTH OF WS-BUFFER TO WS-SIZE
    END-IF
    CALL "CBL_OPEN_FILE" USING WS-FILE-PATH WS-READ-MODE WS-DENY-MODE
        WS-DEVICE WS-HANDLE
    IF RETURN-CODE NOT = 0
        EXIT PARAGRAPH
    END-IF
    MOVE 0 TO WS-OFFSET
    MOVE WS-SIZE TO WS-COUNT
    CALL "CBL_READ_FILE" USING WS-HANDLE WS-OFFSET WS-COUNT WS-FLAGS
        WS-BUFFER
    MOVE RETURN-CODE TO WS-IO-RC
    CALL "CBL_CLOSE_FILE" USING WS-HANDLE
    IF WS-IO-RC = 0
        MOVE WS-SIZE TO WS-BUFFER-LEN
    END-IF.

DELETE-TEMP-FILES.
    MOVE ".sh" TO WS-SUFFIX
    PERFORM DELETE-TEMP-FILE
    MOVE ".in" TO WS-SUFFIX
    PERFORM DELETE-TEMP-FILE
    MOVE ".out" TO WS-SUFFIX
    PERFORM DELETE-TEMP-FILE
    MOVE ".err" TO WS-SUFFIX
    PERFORM DELETE-TEMP-FILE
    MOVE ".timeout" TO WS-SUFFIX
    PERFORM DELETE-TEMP-FILE
    MOVE ".noperl" TO WS-SUFFIX
    PERFORM DELETE-TEMP-FILE
    MOVE ".nocwd" TO WS-SUFFIX
    PERFORM DELETE-TEMP-FILE.

DELETE-TEMP-FILE.
    PERFORM TEMP-FILE
    CALL "CBL_DELETE_FILE" USING WS-FILE-PATH.
END PROGRAM ProcessRun.


IDENTIFICATION DIVISION.
PROGRAM-ID. ProcessOutputLine.
DATA DIVISION.
WORKING-STORAGE SECTION.
01 WS-WANTED                    PIC 9(9).
01 WS-LINE-NUMBER               PIC 9(9).
01 WS-START                     PIC 9(8) COMP.
01 WS-LEN                       PIC 9(8) COMP.
01 I                            PIC 9(8) COMP.
LINKAGE SECTION.
COPY "process.cpy".
01 L-NUMBER                     PIC X ANY LENGTH.
01 L-LINE                       PIC X ANY LENGTH.
PROCEDURE DIVISION USING PROCESS-RESULT L-NUMBER L-LINE.
    *> explode("\n", $result->output())[$n - 1], less a "\r" before
    *> the "\n": CALL "ProcessOutputLine" USING PROCESS-RESULT "1"
    *> WS-LINE. RETURN-CODE 1 when the output has no such line, or
    *> it doesn't fit in L-LINE. Nothing after a final "\n" is not a
    *> line.
    MOVE SPACES TO L-LINE
    CALL "HttpWholeNumber" USING L-NUMBER WS-WANTED
    IF RETURN-CODE NOT = 0 OR WS-WANTED = 0
        MOVE 1 TO RETURN-CODE
        GOBACK
    END-IF
    MOVE 1 TO RETURN-CODE
    MOVE 1 TO WS-LINE-NUMBER
    MOVE 1 TO WS-START
    PERFORM VARYING I FROM 1 BY 1 UNTIL I > PROC-OUTPUT-LEN
        IF PROC-OUTPUT(I:1) = X"0A"
            IF WS-LINE-NUMBER = WS-WANTED
                COMPUTE WS-LEN = I - WS-START
                PERFORM GIVE-LINE
                GOBACK
            END-IF
            ADD 1 TO WS-LINE-NUMBER
            COMPUTE WS-START = I + 1
        END-IF
    END-PERFORM
    *> The last line, when the output doesn't end with a line break
    IF WS-LINE-NUMBER = WS-WANTED AND WS-START <= PROC-OUTPUT-LEN
        COMPUTE WS-LEN = PROC-OUTPUT-LEN - WS-START + 1
        PERFORM GIVE-LINE
    END-IF
    GOBACK.

GIVE-LINE.
    IF WS-LEN > 0
        IF PROC-OUTPUT(WS-START + WS-LEN - 1:1) = X"0D"
            SUBTRACT 1 FROM WS-LEN
        END-IF
    END-IF
    IF WS-LEN > FUNCTION LENGTH(L-LINE)
        EXIT PARAGRAPH
    END-IF
    IF WS-LEN > 0
        MOVE PROC-OUTPUT(WS-START:WS-LEN) TO L-LINE
    END-IF
    MOVE 0 TO RETURN-CODE.
END PROGRAM ProcessOutputLine.


*> ---- Process::fake() ------------------------------------------------

IDENTIFICATION DIVISION.
PROGRAM-ID. ProcessFake.
DATA DIVISION.
LINKAGE SECTION.
01 L-PATTERN                    PIC X ANY LENGTH.
01 L-EXIT-CODE                  PIC X ANY LENGTH.
01 L-OUTPUT                     PIC X ANY LENGTH.
PROCEDURE DIVISION USING L-PATTERN L-EXIT-CODE L-OUTPUT.
    *> Process::fake(['git *' => Process::result($output, '', $code)]).
    *> The pattern is matched against the command, the arguments
    *> joined by spaces, as Str::is() would ("*" for anything). From
    *> now on every process is recorded, and one no fake matches is
    *> run for real (see ProcessPreventStrayProcesses).
    CALL "ProcessFakeAdd" USING L-PATTERN L-EXIT-CODE L-OUTPUT "N"
    GOBACK.
END PROGRAM ProcessFake.


IDENTIFICATION DIVISION.
PROGRAM-ID. ProcessFakeSequence.
DATA DIVISION.
LINKAGE SECTION.
01 L-PATTERN                    PIC X ANY LENGTH.
01 L-EXIT-CODE                  PIC X ANY LENGTH.
01 L-OUTPUT                     PIC X ANY LENGTH.
PROCEDURE DIVISION USING L-PATTERN L-EXIT-CODE L-OUTPUT.
    *> Process::sequence()->push(...): each call adds the next result
    *> for that pattern. Once they are used up, a process fails with
    *> "A process was invoked, but the process result sequence is
    *> empty."
    CALL "ProcessFakeAdd" USING L-PATTERN L-EXIT-CODE L-OUTPUT "Y"
    GOBACK.
END PROGRAM ProcessFakeSequence.


IDENTIFICATION DIVISION.
PROGRAM-ID. ProcessFakeAdd.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "processfake.cpy".
01 WS-LEN                       PIC 9(8) COMP.
01 WS-NUMBER                    PIC 9(9).
01 I                            PIC 9(4) COMP.
LINKAGE SECTION.
01 L-PATTERN                    PIC X ANY LENGTH.
01 L-EXIT-CODE                  PIC X ANY LENGTH.
01 L-OUTPUT                     PIC X ANY LENGTH.
01 L-SEQUENCE                   PIC X.
PROCEDURE DIVISION USING L-PATTERN L-EXIT-CODE L-OUTPUT L-SEQUENCE.
    MOVE 0 TO WS-LEN
    IF L-OUTPUT NOT = SPACES
        MOVE FUNCTION LENGTH(FUNCTION TRIM(L-OUTPUT TRAILING)) TO WS-LEN
    END-IF
    IF PF-FAKE-COUNT >= 16
        DISPLAY "ProcessFake: there is room for 16 fakes." UPON SYSERR
        MOVE 1 TO RETURN-CODE
        GOBACK
    END-IF
    IF WS-LEN > LENGTH OF PF-OUTPUT(1)
        DISPLAY "ProcessFake: a fake's output can be at most 4096 characters."
            UPON SYSERR
        MOVE 1 TO RETURN-CODE
        GOBACK
    END-IF
    ADD 1 TO PF-FAKE-COUNT
    MOVE PF-FAKE-COUNT TO I
    INITIALIZE PF-FAKE(I)
    MOVE L-PATTERN TO PF-PATTERN(I)
    MOVE L-SEQUENCE TO PF-SEQUENCE(I)
    MOVE "N" TO PF-USED(I)
    MOVE 0 TO PF-EXIT-CODE(I)
    IF L-EXIT-CODE NOT = SPACES
        CALL "HttpWholeNumber" USING L-EXIT-CODE WS-NUMBER
        IF RETURN-CODE = 0 AND WS-NUMBER <= 255
            MOVE WS-NUMBER TO PF-EXIT-CODE(I)
        END-IF
    END-IF
    MOVE SPACES TO PF-OUTPUT(I) PF-ERROR-OUTPUT(I)
    IF WS-LEN > 0
        MOVE L-OUTPUT(1:WS-LEN) TO PF-OUTPUT(I)
    END-IF
    MOVE "Y" TO PF-RECORDING
    MOVE 0 TO RETURN-CODE
    GOBACK.
END PROGRAM ProcessFakeAdd.


IDENTIFICATION DIVISION.
PROGRAM-ID. ProcessFakeErrorOutput.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "processfake.cpy".
01 WS-LEN                       PIC 9(8) COMP.
LINKAGE SECTION.
01 L-TEXT                       PIC X ANY LENGTH.
PROCEDURE DIVISION USING L-TEXT.
    *> The error output of the fake (or sequence result) added last:
    *> Process::result(errorOutput: 'fatal: not a git repository')
    IF PF-FAKE-COUNT = 0
        GOBACK
    END-IF
    MOVE 0 TO WS-LEN
    IF L-TEXT NOT = SPACES
        MOVE FUNCTION LENGTH(FUNCTION TRIM(L-TEXT TRAILING)) TO WS-LEN
    END-IF
    IF WS-LEN > LENGTH OF PF-ERROR-OUTPUT(1)
        DISPLAY "ProcessFakeErrorOutput: at most 1024 characters."
            UPON SYSERR
        MOVE 1 TO RETURN-CODE
        GOBACK
    END-IF
    MOVE SPACES TO PF-ERROR-OUTPUT(PF-FAKE-COUNT)
    IF WS-LEN > 0
        MOVE L-TEXT(1:WS-LEN) TO PF-ERROR-OUTPUT(PF-FAKE-COUNT)
    END-IF
    MOVE 0 TO RETURN-CODE
    GOBACK.
END PROGRAM ProcessFakeErrorOutput.


IDENTIFICATION DIVISION.
PROGRAM-ID. ProcessPreventStrayProcesses.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "processfake.cpy".
PROCEDURE DIVISION.
    *> Process::preventStrayProcesses(): a process no fake matches
    *> fails with "Attempted process [...] without a matching fake."
    *> instead of running
    MOVE "Y" TO PF-PREVENT-STRAY PF-RECORDING
    GOBACK.
END PROGRAM ProcessPreventStrayProcesses.


IDENTIFICATION DIVISION.
PROGRAM-ID. ProcessFakeReset.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "processfake.cpy".
PROCEDURE DIVISION.
    *> No fakes, nothing recorded. The test helper "It" calls this
    *> before every test.
    INITIALIZE PROCESS-FAKES
    MOVE "N" TO PF-RECORDING PF-PREVENT-STRAY
    GOBACK.
END PROGRAM ProcessFakeReset.
