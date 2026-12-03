*> ===============================================================
*> ProcessTest: the Process facade. Most tests run real programs
*> (printf, sh, cat, sleep), so they also show what reaches a
*> program and what comes back; the last ones use Process::fake().
*> ===============================================================
IDENTIFICATION DIVISION.
PROGRAM-ID. ProcessTest.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "process.cpy".
01 WS-EXPECTED                  PIC X(200).
01 WS-LINE                      PIC X(200).
01 WS-SHORT                     PIC X(3).
01 WS-VALUE                     PIC X(200).
01 WS-SET                       PIC X.
01 WS-CODE                      PIC 9(9).
01 WS-COUNT                     PIC 9(4).
01 WS-STARTED                   PIC 9(8).
01 WS-TOOK                      PIC 9(8).
01 WS-TMPDIR                    PIC X(512).
01 WS-TMPDIR-SET                PIC X.
PROCEDURE DIVISION.
    CALL "It" USING "runs a program and gives back its output and exit code"
    INITIALIZE PENDING-PROCESS
    CALL "ProcessArg" USING PENDING-PROCESS "printf"
    CALL "ProcessArg" USING PENDING-PROCESS "%s\n"
    CALL "ProcessArg" USING PENDING-PROCESS "hello"
    CALL "ProcessRun" USING PENDING-PROCESS PROCESS-RESULT
    MOVE RETURN-CODE TO WS-CODE
    CALL "AssertEquals" USING "0" WS-CODE
    CALL "AssertEquals" USING "0" PROC-EXIT-CODE
    CALL "AssertEquals" USING "printf %s\n hello" PROC-COMMAND
    MOVE PROC-OUTPUT-LEN TO WS-CODE
    CALL "AssertEquals" USING "6" WS-CODE
    MOVE SPACES TO WS-EXPECTED
    STRING "hello" X"0A" DELIMITED BY SIZE INTO WS-EXPECTED END-STRING
    CALL "AssertEquals" USING WS-EXPECTED PROC-OUTPUT(1:PROC-OUTPUT-LEN)
    MOVE PROC-ERROR-OUTPUT-LEN TO WS-CODE
    CALL "AssertEquals" USING "0" WS-CODE
    CALL "AssertEquals" USING "N" PROC-OUTPUT-CUT
    IF NOT PROC-SUCCESSFUL
        CALL "RecordFailure" USING "PROC-SUCCESSFUL should be true."
    END-IF

    CALL "It" USING "passes each argument as it is, never through a shell"
    INITIALIZE PENDING-PROCESS
    CALL "ProcessArg" USING PENDING-PROCESS "printf"
    CALL "ProcessArg" USING PENDING-PROCESS "[%s]\n"
    CALL "ProcessArg" USING PENDING-PROCESS "'; rm -rf / #"
    CALL "ProcessArg" USING PENDING-PROCESS "$(id) `id` $HOME"
    CALL "ProcessArg" USING PENDING-PROCESS "  two  spaces"
    CALL "ProcessArg" USING PENDING-PROCESS "it's ""quoted"" \ *"
    MOVE SPACES TO WS-VALUE
    STRING "two" X"0A" "lines" DELIMITED BY SIZE INTO WS-VALUE END-STRING
    CALL "ProcessArg" USING PENDING-PROCESS WS-VALUE
    CALL "ProcessRun" USING PENDING-PROCESS PROCESS-RESULT
    CALL "ProcessOutputLine" USING PROCESS-RESULT "1" WS-LINE
    CALL "AssertEquals" USING "['; rm -rf / #]" WS-LINE
    CALL "ProcessOutputLine" USING PROCESS-RESULT "2" WS-LINE
    CALL "AssertEquals" USING "[$(id) `id` $HOME]" WS-LINE
    CALL "ProcessOutputLine" USING PROCESS-RESULT "3" WS-LINE
    CALL "AssertEquals" USING "[  two  spaces]" WS-LINE
    CALL "ProcessOutputLine" USING PROCESS-RESULT "4" WS-LINE
    CALL "AssertEquals" USING "[it's ""quoted"" \ *]" WS-LINE
    CALL "ProcessOutputLine" USING PROCESS-RESULT "5" WS-LINE
    CALL "AssertEquals" USING "[two" WS-LINE
    CALL "ProcessOutputLine" USING PROCESS-RESULT "6" WS-LINE
    CALL "AssertEquals" USING "lines]" WS-LINE

    CALL "It" USING "passes a blank argument as an empty one"
    INITIALIZE PENDING-PROCESS
    CALL "ProcessArg" USING PENDING-PROCESS "printf"
    CALL "ProcessArg" USING PENDING-PROCESS "[%s]"
    CALL "ProcessArg" USING PENDING-PROCESS " "
    CALL "ProcessRun" USING PENDING-PROCESS PROCESS-RESULT
    MOVE PROC-OUTPUT-LEN TO WS-CODE
    CALL "AssertEquals" USING "2" WS-CODE
    CALL "AssertEquals" USING "[]" PROC-OUTPUT(1:PROC-OUTPUT-LEN)

    CALL "It" USING "gives back a failure as a result, not an error"
    INITIALIZE PENDING-PROCESS
    CALL "ProcessArg" USING PENDING-PROCESS "sh"
    CALL "ProcessArg" USING PENDING-PROCESS "-c"
    CALL "ProcessArg" USING PENDING-PROCESS "echo nope >&2; exit 3"
    CALL "ProcessRun" USING PENDING-PROCESS PROCESS-RESULT
    MOVE RETURN-CODE TO WS-CODE
    CALL "AssertEquals" USING "0" WS-CODE
    CALL "AssertEquals" USING "3" PROC-EXIT-CODE
    IF NOT PROC-FAILED
        CALL "RecordFailure" USING "PROC-FAILED should be true."
    END-IF
    MOVE SPACES TO WS-EXPECTED
    STRING "nope" X"0A" DELIMITED BY SIZE INTO WS-EXPECTED END-STRING
    CALL "AssertEquals" USING WS-EXPECTED
        PROC-ERROR-OUTPUT(1:PROC-ERROR-OUTPUT-LEN)
    MOVE PROC-OUTPUT-LEN TO WS-CODE
    CALL "AssertEquals" USING "0" WS-CODE
    CALL "AssertEquals" USING " " PROC-EXCEPTION

    CALL "It" USING "fails with Laravel's message after ProcessThrow"
    INITIALIZE PENDING-PROCESS
    CALL "ProcessArg" USING PENDING-PROCESS "sh"
    CALL "ProcessArg" USING PENDING-PROCESS "-c"
    CALL "ProcessArg" USING PENDING-PROCESS "exit 2"
    CALL "ProcessThrow" USING PENDING-PROCESS
    CALL "ProcessRun" USING PENDING-PROCESS PROCESS-RESULT
    MOVE RETURN-CODE TO WS-CODE
    CALL "AssertEquals" USING "1" WS-CODE
    CALL "AssertEquals" USING "2" PROC-EXIT-CODE
    CALL "AssertEquals" USING 'The command "sh -c exit 2" failed. Exit Code: 2'
        PROC-EXCEPTION
    *> ...and a success is still a success
    INITIALIZE PENDING-PROCESS
    CALL "ProcessArg" USING PENDING-PROCESS "true"
    CALL "ProcessThrow" USING PENDING-PROCESS
    CALL "ProcessRun" USING PENDING-PROCESS PROCESS-RESULT
    MOVE RETURN-CODE TO WS-CODE
    CALL "AssertEquals" USING "0" WS-CODE

    CALL "It" USING "runs a command line through /bin/sh"
    INITIALIZE PENDING-PROCESS
    CALL "ProcessCommand" USING PENDING-PROCESS
        "printf '%s' abc | tr a-c x-z; echo"
    CALL "ProcessRun" USING PENDING-PROCESS PROCESS-RESULT
    CALL "AssertEquals" USING "printf '%s' abc | tr a-c x-z; echo"
        PROC-COMMAND
    CALL "ProcessOutputLine" USING PROCESS-RESULT "1" WS-LINE
    CALL "AssertEquals" USING "xyz" WS-LINE

    CALL "It" USING "refuses a command line and arguments together"
    INITIALIZE PENDING-PROCESS
    CALL "ProcessArg" USING PENDING-PROCESS "ls"
    CALL "ProcessCommand" USING PENDING-PROCESS "ls -la"
    CALL "ProcessRun" USING PENDING-PROCESS PROCESS-RESULT
    MOVE RETURN-CODE TO WS-CODE
    CALL "AssertEquals" USING "1" WS-CODE
    CALL "AssertEquals" USING
        "A process is a command line or a list of arguments, not both."
        PROC-EXCEPTION

    CALL "It" USING "refuses to run nothing"
    INITIALIZE PENDING-PROCESS
    CALL "ProcessRun" USING PENDING-PROCESS PROCESS-RESULT
    MOVE RETURN-CODE TO WS-CODE
    CALL "AssertEquals" USING "1" WS-CODE
    CALL "AssertEquals" USING "A process needs a command to run."
        PROC-EXCEPTION

    CALL "It" USING "gives the process its input, and empty input without one"
    INITIALIZE PENDING-PROCESS
    CALL "ProcessArg" USING PENDING-PROCESS "cat"
    MOVE SPACES TO WS-VALUE
    STRING "line one" X"0A" "line two" DELIMITED BY SIZE INTO WS-VALUE
    END-STRING
    CALL "ProcessInput" USING PENDING-PROCESS WS-VALUE
    CALL "ProcessRun" USING PENDING-PROCESS PROCESS-RESULT
    MOVE PROC-OUTPUT-LEN TO WS-CODE
    CALL "AssertEquals" USING "17" WS-CODE
    CALL "AssertEquals" USING WS-VALUE PROC-OUTPUT(1:PROC-OUTPUT-LEN)
    INITIALIZE PENDING-PROCESS
    CALL "ProcessArg" USING PENDING-PROCESS "cat"
    CALL "ProcessRun" USING PENDING-PROCESS PROCESS-RESULT
    MOVE PROC-OUTPUT-LEN TO WS-CODE
    CALL "AssertEquals" USING "0" WS-CODE
    CALL "AssertEquals" USING "0" PROC-EXIT-CODE

    CALL "It" USING "runs in the directory ProcessPath gives"
    INITIALIZE PENDING-PROCESS
    CALL "ProcessArg" USING PENDING-PROCESS "ls"
    CALL "ProcessPath" USING PENDING-PROCESS "tests/Feature"
    CALL "ProcessRun" USING PENDING-PROCESS PROCESS-RESULT
    CALL "AssertStringContains" USING "ProcessTest.cbl"
        PROC-OUTPUT(1:PROC-OUTPUT-LEN)

    CALL "It" USING "fails with Laravel's message when that directory is missing"
    INITIALIZE PENDING-PROCESS
    CALL "ProcessArg" USING PENDING-PROCESS "ls"
    CALL "ProcessPath" USING PENDING-PROCESS "no/such/directory"
    CALL "ProcessRun" USING PENDING-PROCESS PROCESS-RESULT
    MOVE RETURN-CODE TO WS-CODE
    CALL "AssertEquals" USING "1" WS-CODE
    CALL "AssertEquals" USING
        'The provided cwd "no/such/directory" does not exist.'
        PROC-EXCEPTION

    CALL "It" USING "sets environment variables for the process, then puts them back"
    SET ENVIRONMENT "PROCESS_TEST_KEPT" TO "before"
    INITIALIZE PENDING-PROCESS
    CALL "ProcessCommand" USING PENDING-PROCESS
        'printf "%s|%s" "$PROCESS_TEST_NEW" "$PROCESS_TEST_KEPT"'
    CALL "ProcessEnv" USING PENDING-PROCESS "PROCESS_TEST_NEW" "a secret"
    CALL "ProcessEnv" USING PENDING-PROCESS "PROCESS_TEST_KEPT" "first"
    *> A name given twice keeps the second value
    CALL "ProcessEnv" USING PENDING-PROCESS "PROCESS_TEST_KEPT" "during"
    CALL "ProcessRun" USING PENDING-PROCESS PROCESS-RESULT
    CALL "AssertEquals" USING "a secret|during"
        PROC-OUTPUT(1:PROC-OUTPUT-LEN)
    MOVE SPACES TO WS-VALUE
    ACCEPT WS-VALUE FROM ENVIRONMENT "PROCESS_TEST_KEPT"
    CALL "AssertEquals" USING "before" WS-VALUE
    MOVE "Y" TO WS-SET
    ACCEPT WS-VALUE FROM ENVIRONMENT "PROCESS_TEST_NEW"
        ON EXCEPTION
            MOVE "N" TO WS-SET
    END-ACCEPT
    *> Not set to "", but not set at all, as before
    CALL "AssertEquals" USING "N" WS-SET

    CALL "It" USING "refuses an environment variable name a shell couldn't use"
    INITIALIZE PENDING-PROCESS
    CALL "ProcessArg" USING PENDING-PROCESS "env"
    CALL "ProcessEnv" USING PENDING-PROCESS "1PASSWORD" "x"
    CALL "ProcessRun" USING PENDING-PROCESS PROCESS-RESULT
    MOVE RETURN-CODE TO WS-CODE
    CALL "AssertEquals" USING "1" WS-CODE
    CALL "AssertEquals" USING
        "[1PASSWORD] is not a valid environment variable name."
        PROC-EXCEPTION
    INITIALIZE PENDING-PROCESS
    CALL "ProcessArg" USING PENDING-PROCESS "env"
    CALL "ProcessEnv" USING PENDING-PROCESS "A=B" "x"
    CALL "ProcessRun" USING PENDING-PROCESS PROCESS-RESULT
    CALL "AssertEquals" USING
        "[A=B] is not a valid environment variable name."
        PROC-EXCEPTION

    CALL "It" USING "gives a program that isn't there exit code 127"
    INITIALIZE PENDING-PROCESS
    CALL "ProcessArg" USING PENDING-PROCESS "no-such-program-anywhere"
    CALL "ProcessRun" USING PENDING-PROCESS PROCESS-RESULT
    MOVE RETURN-CODE TO WS-CODE
    CALL "AssertEquals" USING "0" WS-CODE
    CALL "AssertEquals" USING "127" PROC-EXIT-CODE
    CALL "AssertStringContains" USING "no-such-program-anywhere"
        PROC-ERROR-OUTPUT(1:PROC-ERROR-OUTPUT-LEN)
    *> ...without a timeout too
    INITIALIZE PENDING-PROCESS
    CALL "ProcessArg" USING PENDING-PROCESS "no-such-program-anywhere"
    CALL "ProcessForever" USING PENDING-PROCESS
    CALL "ProcessRun" USING PENDING-PROCESS PROCESS-RESULT
    CALL "AssertEquals" USING "127" PROC-EXIT-CODE

    CALL "It" USING "stops a process that runs past its timeout"
    INITIALIZE PENDING-PROCESS
    CALL "ProcessArg" USING PENDING-PROCESS "sleep"
    CALL "ProcessArg" USING PENDING-PROCESS "10"
    CALL "ProcessTimeout" USING PENDING-PROCESS "1"
    MOVE FUNCTION SECONDS-PAST-MIDNIGHT TO WS-STARTED
    CALL "ProcessRun" USING PENDING-PROCESS PROCESS-RESULT
    MOVE RETURN-CODE TO WS-CODE
    COMPUTE WS-TOOK = FUNCTION SECONDS-PAST-MIDNIGHT - WS-STARTED
    CALL "AssertEquals" USING "1" WS-CODE
    CALL "AssertEquals" USING "Y" PROC-TIMED-OUT
    CALL "AssertEquals" USING "999" PROC-EXIT-CODE
    CALL "AssertEquals" USING
        'The process "sleep 10" exceeded the timeout of 1 seconds.'
        PROC-EXCEPTION
    IF WS-TOOK > 4
        CALL "RecordFailure" USING "The process was not stopped in time."
    END-IF

    CALL "It" USING "stops what a timed-out process started, too"
    INITIALIZE PENDING-PROCESS
    CALL "ProcessCommand" USING PENDING-PROCESS "sleep 10; echo late"
    CALL "ProcessTimeout" USING PENDING-PROCESS "1"
    MOVE FUNCTION SECONDS-PAST-MIDNIGHT TO WS-STARTED
    CALL "ProcessRun" USING PENDING-PROCESS PROCESS-RESULT
    COMPUTE WS-TOOK = FUNCTION SECONDS-PAST-MIDNIGHT - WS-STARTED
    CALL "AssertEquals" USING "Y" PROC-TIMED-OUT
    MOVE PROC-OUTPUT-LEN TO WS-CODE
    CALL "AssertEquals" USING "0" WS-CODE
    IF WS-TOOK > 4
        CALL "RecordFailure" USING "The process was not stopped in time."
    END-IF

    CALL "It" USING "refuses a timeout that isn't a number of seconds"
    INITIALIZE PENDING-PROCESS
    CALL "ProcessArg" USING PENDING-PROCESS "true"
    CALL "ProcessTimeout" USING PENDING-PROCESS "soon"
    CALL "ProcessRun" USING PENDING-PROCESS PROCESS-RESULT
    MOVE RETURN-CODE TO WS-CODE
    CALL "AssertEquals" USING "1" WS-CODE
    CALL "AssertEquals" USING
        "Timeout [soon] is not a number of seconds from 1 to 999999."
        PROC-EXCEPTION

    CALL "It" USING "runs without a timeout after ProcessForever"
    INITIALIZE PENDING-PROCESS
    CALL "ProcessArg" USING PENDING-PROCESS "printf"
    CALL "ProcessArg" USING PENDING-PROCESS "forever"
    CALL "ProcessForever" USING PENDING-PROCESS
    CALL "ProcessRun" USING PENDING-PROCESS PROCESS-RESULT
    CALL "AssertEquals" USING "forever" PROC-OUTPUT(1:PROC-OUTPUT-LEN)

    CALL "It" USING "keeps the first 64 KB of the output and says there was more"
    INITIALIZE PENDING-PROCESS
    CALL "ProcessArg" USING PENDING-PROCESS "perl"
    CALL "ProcessArg" USING PENDING-PROCESS "-e"
    CALL "ProcessArg" USING PENDING-PROCESS "print 'x' x 70000"
    CALL "ProcessRun" USING PENDING-PROCESS PROCESS-RESULT
    MOVE PROC-OUTPUT-LEN TO WS-CODE
    CALL "AssertEquals" USING "65536" WS-CODE
    CALL "AssertEquals" USING "Y" PROC-OUTPUT-CUT
    CALL "AssertEquals" USING "xxx" PROC-OUTPUT(65534:3)

    CALL "It" USING "reads the output line by line"
    INITIALIZE PENDING-PROCESS
    CALL "ProcessArg" USING PENDING-PROCESS "printf"
    CALL "ProcessArg" USING PENDING-PROCESS "one\r\n\ntwo\nthree"
    CALL "ProcessRun" USING PENDING-PROCESS PROCESS-RESULT
    CALL "ProcessOutputLine" USING PROCESS-RESULT "1" WS-LINE
    CALL "AssertEquals" USING "one" WS-LINE
    CALL "ProcessOutputLine" USING PROCESS-RESULT "2" WS-LINE
    MOVE RETURN-CODE TO WS-CODE
    CALL "AssertEquals" USING "0" WS-CODE
    CALL "AssertEquals" USING " " WS-LINE
    CALL "ProcessOutputLine" USING PROCESS-RESULT "4" WS-LINE
    CALL "AssertEquals" USING "three" WS-LINE
    CALL "ProcessOutputLine" USING PROCESS-RESULT "5" WS-LINE
    MOVE RETURN-CODE TO WS-CODE
    CALL "AssertEquals" USING "1" WS-CODE
    *> A line too long for the field is refused, not cut
    CALL "ProcessOutputLine" USING PROCESS-RESULT "4" WS-SHORT
    MOVE RETURN-CODE TO WS-CODE
    CALL "AssertEquals" USING "1" WS-CODE

    CALL "It" USING "leaves no temporary files, and lets no one else read them"
    MOVE "Y" TO WS-TMPDIR-SET
    MOVE SPACES TO WS-TMPDIR
    ACCEPT WS-TMPDIR FROM ENVIRONMENT "TMPDIR"
        ON EXCEPTION
            MOVE "N" TO WS-TMPDIR-SET
    END-ACCEPT
    CALL "CBL_CREATE_DIR" USING "storage/testing/process-tmp"
    SET ENVIRONMENT "TMPDIR" TO "storage/testing/process-tmp"
    INITIALIZE PENDING-PROCESS
    CALL "ProcessCommand" USING PENDING-PROCESS
        "ls -l storage/testing/process-tmp"
    CALL "ProcessInput" USING PENDING-PROCESS "some input"
    CALL "ProcessRun" USING PENDING-PROCESS PROCESS-RESULT
    *> While it runs: the script, stdin, stdout and stderr
    MOVE 0 TO WS-COUNT
    INSPECT PROC-OUTPUT(1:PROC-OUTPUT-LEN) TALLYING WS-COUNT
        FOR ALL "-rw-------"
    CALL "AssertEquals" USING "4" WS-COUNT
    INITIALIZE PENDING-PROCESS
    CALL "ProcessArg" USING PENDING-PROCESS "ls"
    CALL "ProcessPath" USING PENDING-PROCESS "no/such/directory"
    CALL "ProcessRun" USING PENDING-PROCESS PROCESS-RESULT
    IF WS-TMPDIR-SET = "Y"
        SET ENVIRONMENT "TMPDIR" TO WS-TMPDIR
    ELSE
        SET ENVIRONMENT "TMPDIR" TO "/tmp"
    END-IF
    INITIALIZE PENDING-PROCESS
    CALL "ProcessArg" USING PENDING-PROCESS "ls"
    CALL "ProcessArg" USING PENDING-PROCESS "-A"
    CALL "ProcessArg" USING PENDING-PROCESS "storage/testing/process-tmp"
    CALL "ProcessRun" USING PENDING-PROCESS PROCESS-RESULT
    MOVE PROC-OUTPUT-LEN TO WS-CODE
    CALL "AssertEquals" USING "0" WS-CODE
    CALL "CBL_DELETE_DIR" USING "storage/testing/process-tmp"

    CALL "It" USING "refuses an argument with a NUL byte, and too many arguments"
    INITIALIZE PENDING-PROCESS
    CALL "ProcessArg" USING PENDING-PROCESS "echo"
    MOVE SPACES TO WS-VALUE
    STRING "a" X"00" "b" DELIMITED BY SIZE INTO WS-VALUE END-STRING
    CALL "ProcessArg" USING PENDING-PROCESS WS-VALUE
    CALL "ProcessRun" USING PENDING-PROCESS PROCESS-RESULT
    MOVE RETURN-CODE TO WS-CODE
    CALL "AssertEquals" USING "1" WS-CODE
    CALL "AssertEquals" USING "An argument can't contain a NUL byte."
        PROC-EXCEPTION
    INITIALIZE PENDING-PROCESS
    PERFORM 33 TIMES
        CALL "ProcessArg" USING PENDING-PROCESS "x"
    END-PERFORM
    CALL "ProcessRun" USING PENDING-PROCESS PROCESS-RESULT
    CALL "AssertEquals" USING
        "A process can have at most 32 arguments, the program included."
        PROC-EXCEPTION

    *> ---- Process::fake() -------------------------------------------
    CALL "It" USING "fakes a process by its command"
    CALL "ProcessFake" USING "git *" "0" "4f2a9c1"
    INITIALIZE PENDING-PROCESS
    CALL "ProcessArg" USING PENDING-PROCESS "git"
    CALL "ProcessArg" USING PENDING-PROCESS "rev-parse"
    CALL "ProcessArg" USING PENDING-PROCESS "HEAD"
    CALL "ProcessRun" USING PENDING-PROCESS PROCESS-RESULT
    MOVE RETURN-CODE TO WS-CODE
    CALL "AssertEquals" USING "0" WS-CODE
    MOVE SPACES TO WS-EXPECTED
    STRING "4f2a9c1" X"0A" DELIMITED BY SIZE INTO WS-EXPECTED END-STRING
    *> As in Laravel, a fake's output ends with a line break
    CALL "AssertEquals" USING WS-EXPECTED PROC-OUTPUT(1:PROC-OUTPUT-LEN)
    CALL "AssertEquals" USING "0" PROC-EXIT-CODE
    CALL "ProcessAssertRan" USING "git rev-parse HEAD"
    CALL "ProcessAssertRanTimes" USING "git *" "1"
    CALL "ProcessAssertNotRan" USING "git push*"

    CALL "It" USING "fakes a failure, with its error output"
    CALL "ProcessFake" USING "ls *" "2" " "
    CALL "ProcessFakeErrorOutput" USING "ls: missing: No such file or directory"
    INITIALIZE PENDING-PROCESS
    CALL "ProcessArg" USING PENDING-PROCESS "ls"
    CALL "ProcessArg" USING PENDING-PROCESS "missing"
    CALL "ProcessThrow" USING PENDING-PROCESS
    CALL "ProcessRun" USING PENDING-PROCESS PROCESS-RESULT
    MOVE RETURN-CODE TO WS-CODE
    CALL "AssertEquals" USING "1" WS-CODE
    CALL "AssertEquals" USING "2" PROC-EXIT-CODE
    CALL "AssertEquals" USING 'The command "ls missing" failed. Exit Code: 2'
        PROC-EXCEPTION
    MOVE PROC-OUTPUT-LEN TO WS-CODE
    CALL "AssertEquals" USING "0" WS-CODE
    CALL "AssertStringContains" USING "No such file or directory"
        PROC-ERROR-OUTPUT(1:PROC-ERROR-OUTPUT-LEN)

    CALL "It" USING "runs a process no fake matches"
    CALL "ProcessFake" USING "git *" "0" "faked"
    INITIALIZE PENDING-PROCESS
    CALL "ProcessArg" USING PENDING-PROCESS "printf"
    CALL "ProcessArg" USING PENDING-PROCESS "real"
    CALL "ProcessRun" USING PENDING-PROCESS PROCESS-RESULT
    CALL "AssertEquals" USING "real" PROC-OUTPUT(1:PROC-OUTPUT-LEN)
    CALL "ProcessAssertRan" USING "printf real"

    CALL "It" USING "refuses stray processes after ProcessPreventStrayProcesses"
    CALL "ProcessPreventStrayProcesses"
    CALL "ProcessFake" USING "git *" "0" " "
    INITIALIZE PENDING-PROCESS
    CALL "ProcessArg" USING PENDING-PROCESS "printf"
    CALL "ProcessArg" USING PENDING-PROCESS "real"
    CALL "ProcessRun" USING PENDING-PROCESS PROCESS-RESULT
    MOVE RETURN-CODE TO WS-CODE
    CALL "AssertEquals" USING "1" WS-CODE
    CALL "AssertEquals" USING
        "Attempted process [printf real] without a matching fake."
        PROC-EXCEPTION
    MOVE PROC-OUTPUT-LEN TO WS-CODE
    CALL "AssertEquals" USING "0" WS-CODE

    CALL "It" USING "gives a sequence's results in order, then fails"
    CALL "ProcessFakeSequence" USING "deploy *" "0" "first"
    CALL "ProcessFakeSequence" USING "deploy *" "1" "second"
    INITIALIZE PENDING-PROCESS
    CALL "ProcessArg" USING PENDING-PROCESS "deploy"
    CALL "ProcessArg" USING PENDING-PROCESS "now"
    CALL "ProcessRun" USING PENDING-PROCESS PROCESS-RESULT
    CALL "ProcessOutputLine" USING PROCESS-RESULT "1" WS-LINE
    CALL "AssertEquals" USING "first" WS-LINE
    CALL "AssertEquals" USING "0" PROC-EXIT-CODE
    CALL "ProcessRun" USING PENDING-PROCESS PROCESS-RESULT
    CALL "ProcessOutputLine" USING PROCESS-RESULT "1" WS-LINE
    CALL "AssertEquals" USING "second" WS-LINE
    CALL "AssertEquals" USING "1" PROC-EXIT-CODE
    CALL "ProcessRun" USING PENDING-PROCESS PROCESS-RESULT
    MOVE RETURN-CODE TO WS-CODE
    CALL "AssertEquals" USING "1" WS-CODE
    CALL "AssertEquals" USING
        "A process was invoked, but the process result sequence is empty."
        PROC-EXCEPTION
    CALL "ProcessAssertRanTimes" USING "deploy now" "3"

    CALL "It" USING "records what each process was given"
    CALL "ProcessFake" USING "*" "0" " "
    INITIALIZE PENDING-PROCESS
    CALL "ProcessArg" USING PENDING-PROCESS "backup"
    CALL "ProcessEnv" USING PENDING-PROCESS "BACKUP_TOKEN" "s3cret"
    CALL "ProcessPath" USING PENDING-PROCESS "/srv/app"
    CALL "ProcessInput" USING PENDING-PROCESS "everything"
    CALL "ProcessRun" USING PENDING-PROCESS PROCESS-RESULT
    CALL "ProcessAssertRan" USING "backup"
    CALL "ProcessAssertRanWithEnv" USING "BACKUP_TOKEN" "s3cret"
    CALL "ProcessAssertRanInPath" USING "/srv/app"
    CALL "ProcessAssertRanWithInput" USING "everything"
    *> A faked process is never run, so its variables are never set
    MOVE "Y" TO WS-SET
    ACCEPT WS-VALUE FROM ENVIRONMENT "BACKUP_TOKEN"
        ON EXCEPTION
            MOVE "N" TO WS-SET
    END-ACCEPT
    CALL "AssertEquals" USING "N" WS-SET

    CALL "It" USING "asserts that nothing ran"
    CALL "ProcessFake" USING "*" "0" " "
    CALL "ProcessAssertNothingRan"

    CALL "It" USING "forgets the fakes before the next test"
    INITIALIZE PENDING-PROCESS
    CALL "ProcessArg" USING PENDING-PROCESS "printf"
    CALL "ProcessArg" USING PENDING-PROCESS "real"
    CALL "ProcessRun" USING PENDING-PROCESS PROCESS-RESULT
    CALL "AssertEquals" USING "real" PROC-OUTPUT(1:PROC-OUTPUT-LEN)
    CALL "ProcessAssertNothingRan"
    GOBACK.
END PROGRAM ProcessTest.
