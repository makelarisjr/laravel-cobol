*> ---------------------------------------------------------------
*> Processes (framework/Process.cbl), Laravel's Process facade:
*> PENDING-PROCESS is the command being built, and PROCESS-RESULT
*> what came of running it.
*>     INITIALIZE PENDING-PROCESS
*>     CALL "ProcessArg" USING PENDING-PROCESS "git"
*>     CALL "ProcessArg" USING PENDING-PROCESS "rev-parse"
*>     CALL "ProcessArg" USING PENDING-PROCESS "HEAD"
*>     CALL "ProcessRun" USING PENDING-PROCESS PROCESS-RESULT
*> Every size here is a hard limit. A builder given more than fits
*> sets PP-ERROR, and the process is then refused, not cut short.
*> ---------------------------------------------------------------
01 PENDING-PROCESS.
    *> Why the process can't run: set by a builder, reported by
    *> ProcessRun in PROC-EXCEPTION
    05 PP-ERROR                 PIC X(256).
    *> Process::run(['git', 'rev-parse', 'HEAD']): the program and
    *> its arguments, each passed on as it is
    05 PP-ARG-COUNT             PIC 9(4) COMP.
    05 PP-ARG OCCURS 32 TIMES.
        10 PP-ARG-LEN           PIC 9(4) COMP.
        10 PP-ARG-VALUE         PIC X(1024).
    *> Process::run('ls -la | wc -l'): a command line for /bin/sh,
    *> instead of arguments (ProcessCommand)
    05 PP-SHELL-LEN             PIC 9(4) COMP.
    05 PP-SHELL                 PIC X(4096).
    *> ->env([...]): set for the process, on top of this one's
    05 PP-ENV-COUNT             PIC 9(4) COMP.
    05 PP-ENV OCCURS 16 TIMES.
        10 PP-ENV-NAME          PIC X(64).
        10 PP-ENV-VALUE         PIC X(1024).
    *> ->path($dir): the working directory (blank: the app's)
    05 PP-PATH                  PIC X(512).
    *> ->input($text): what the process reads on stdin
    05 PP-INPUT-LEN             PIC 9(8) COMP.
    05 PP-INPUT                 PIC X(65536).
    *> ->timeout($seconds). 0 means Laravel's default, 60.
    05 PP-TIMEOUT               PIC 9(6).
    *> ->forever(): no timeout at all
    05 PP-FOREVER               PIC X.
    *> ->throw(): a failed process sets RETURN-CODE 1
    05 PP-THROW                 PIC X.

01 PROCESS-RESULT.
    *> $result->command(): the arguments joined by spaces, or the
    *> command line
    05 PROC-COMMAND             PIC X(4096).
    *> $result->exitCode(). 999 when there is none: the process
    *> could not start, or was stopped for taking too long.
    05 PROC-EXIT-CODE           PIC 9(3).
        88 PROC-SUCCESSFUL      VALUE 0.
        88 PROC-FAILED          VALUE 1 THRU 999.
    *> "Y": stopped after its timeout
    05 PROC-TIMED-OUT           PIC X.
    *> The message of the exception Laravel would throw, when
    *> RETURN-CODE is 1
    05 PROC-EXCEPTION           PIC X(512).
    *> $result->output() and ->errorOutput(), byte for byte, line
    *> breaks included. "Y" in -CUT: there was more than fits.
    05 PROC-OUTPUT-LEN          PIC 9(8) COMP.
    05 PROC-OUTPUT              PIC X(65536).
    05 PROC-OUTPUT-CUT          PIC X.
    05 PROC-ERROR-OUTPUT-LEN    PIC 9(8) COMP.
    05 PROC-ERROR-OUTPUT        PIC X(65536).
    05 PROC-ERROR-OUTPUT-CUT    PIC X.
