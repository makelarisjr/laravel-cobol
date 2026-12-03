*> ===============================================================
*> ScheduleTest: routes/console.txt. The scheduler (schedule:run)
*> at chosen moments, with Queue::fake() and Process::fake(), and
*> the app's own commands. The tasks and commands are in
*> tests/Fixtures/console.txt; 2026-12-06 is a Sunday.
*> ===============================================================
IDENTIFICATION DIVISION.
PROGRAM-ID. ScheduleTest.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "console.cpy".
01 WS-FOUND                     PIC X.
01 WS-LINE                      PIC X(80).
01 WS-KIND                      PIC X(16).
01 WS-FIRST                     PIC X(64).
01 WS-SECOND                    PIC X(64).
01 WS-REST                      PIC X(256).
PROCEDURE DIVISION.
    CALL "It" USING "runs the tasks due every minute, at any minute"
    CALL "UseConsoleRoutes" USING "tests/Fixtures/console.txt"
    CALL "QueueFake"
    CALL "ProcessFake" USING "*" "0" " "
    CALL "TravelTo" USING "2026-12-07 10:01:00"
    CALL "RunArtisan" USING "schedule:run"
    CALL "AssertExitCode" USING "0"
    CALL "QueueAssertPushedTimes" USING "TestRecordingJob" "1"
    CALL "QueueAssertNotPushed" USING "TestFlakyJob"
    CALL "QueueAssertNotPushed" USING "TestThrowingJob"
    CALL "QueueAssertNotPushed" USING "TestReleasingJob"
    CALL "QueueAssertNotPushed" USING "TestFailingJob"
    CALL "ProcessAssertNothingRan"
    CALL "AssertNothingLogged"

    CALL "It" USING "reckons from the start of the minute"
    CALL "UseConsoleRoutes" USING "tests/Fixtures/console.txt"
    CALL "QueueFake"
    CALL "TravelTo" USING "2026-12-07 10:04:59"
    CALL "RunArtisan" USING "schedule:run"
    CALL "QueueAssertNotPushed" USING "TestFlakyJob"
    CALL "TravelTo" USING "2026-12-07 10:05:59"
    CALL "RunArtisan" USING "schedule:run"
    CALL "QueueAssertPushedTimes" USING "TestFlakyJob" "1"
    CALL "QueueAssertPushedTimes" USING "TestRecordingJob" "2"

    CALL "It" USING "dispatches a scheduled job onto its default queue"
    CALL "UseConsoleRoutes" USING "tests/Fixtures/console.txt"
    CALL "QueueFake"
    CALL "TravelTo" USING "2026-12-07 10:01:00"
    CALL "RunArtisan" USING "schedule:run"
    CALL "QueueAssertPushedOn" USING "default" "TestRecordingJob"
    CALL "QueueAssertPushedWith" USING "TestRecordingJob" " "

    CALL "It" USING "runs the every-five-minutes tasks on the fives"
    CALL "UseConsoleRoutes" USING "tests/Fixtures/console.txt"
    CALL "QueueFake"
    CALL "ProcessFake" USING "*" "0" " "
    CALL "TravelTo" USING "2026-12-07 10:05:00"
    CALL "RunArtisan" USING "schedule:run"
    CALL "QueueAssertPushedTimes" USING "TestFlakyJob" "1"
    CALL "QueueAssertNotPushed" USING "TestThrowingJob"
    CALL "ProcessAssertNothingRan"
    CALL "TravelTo" USING "2026-12-07 10:06:00"
    CALL "RunArtisan" USING "schedule:run"
    CALL "QueueAssertPushedTimes" USING "TestFlakyJob" "1"
    CALL "QueueAssertPushedTimes" USING "TestRecordingJob" "2"

    CALL "It" USING "runs the hourly tasks on the hour, and the daily ones at midnight"
    CALL "UseConsoleRoutes" USING "tests/Fixtures/console.txt"
    CALL "QueueFake"
    CALL "ProcessFake" USING "*" "0" " "
    CALL "TravelTo" USING "2026-12-07 10:00:00"
    CALL "RunArtisan" USING "schedule:run"
    CALL "QueueAssertPushedTimes" USING "TestThrowingJob" "1"
    CALL "QueueAssertNotPushed" USING "TestReleasingJob"
    *> A Monday: daily, not weekly
    CALL "TravelTo" USING "2026-12-07 00:00:00"
    CALL "RunArtisan" USING "schedule:run"
    CALL "QueueAssertPushedTimes" USING "TestThrowingJob" "2"
    CALL "QueueAssertPushedTimes" USING "TestReleasingJob" "1"
    CALL "QueueAssertNotPushed" USING "TestFailingJob"

    CALL "It" USING "runs every task on Sunday at midnight"
    CALL "UseConsoleRoutes" USING "tests/Fixtures/console.txt"
    CALL "QueueFake"
    CALL "ProcessFake" USING "*" "0" " "
    CALL "TravelTo" USING "2026-12-06 00:00:00"
    CALL "RunArtisan" USING "schedule:run"
    CALL "AssertExitCode" USING "0"
    CALL "QueueAssertPushed" USING "TestRecordingJob"
    CALL "QueueAssertPushed" USING "TestFlakyJob"
    CALL "QueueAssertPushed" USING "TestThrowingJob"
    CALL "QueueAssertPushed" USING "TestReleasingJob"
    CALL "QueueAssertPushed" USING "TestFailingJob"
    CALL "ProcessAssertRanTimes" USING "./artisan greet Ada --yell" "1"

    CALL "It" USING "runs a scheduled command with ./artisan, in its own process"
    CALL "UseConsoleRoutes" USING "tests/Fixtures/console.txt"
    CALL "QueueFake"
    CALL "ProcessFake" USING "*" "0" " "
    CALL "TravelTo" USING "2026-12-07 10:10:00"
    CALL "RunArtisan" USING "schedule:run"
    CALL "AssertExitCode" USING "0"
    CALL "ProcessAssertRan" USING "./artisan greet Ada --yell"
    *> Not in this one
    CALL "AssertNotLogged" USING "info" "HELLO"

    CALL "It" USING "fails, and logs it, when a scheduled command fails"
    CALL "UseConsoleRoutes" USING "tests/Fixtures/console.txt"
    CALL "QueueFake"
    CALL "ProcessFake" USING "./artisan *" "1" " "
    CALL "TravelTo" USING "2026-12-07 10:10:00"
    CALL "RunArtisan" USING "schedule:run"
    CALL "AssertExitCode" USING "1"
    CALL "AssertLogged" USING "error"
        "Scheduled command [greet Ada --yell] failed with exit code 1."
    *> The other tasks still ran
    CALL "QueueAssertPushed" USING "TestFlakyJob"

    CALL "It" USING "reports the tasks it cannot run, and runs the others"
    CALL "UseConsoleRoutes" USING "tests/Fixtures/console-broken.txt"
    CALL "QueueFake"
    CALL "TravelTo" USING "2026-12-07 10:01:00"
    CALL "RunArtisan" USING "schedule:run"
    CALL "AssertExitCode" USING "1"
    CALL "AssertLogged" USING "error"
        "routes/console.txt: [sometimes] is not a frequency the scheduler knows."
    CALL "AssertLogged" USING "error"
        "Scheduled job [TestMissingJob] could not be dispatched: Job program [TestMissingJob] was not found."
    CALL "AssertLogged" USING "error"
        "routes/console.txt: schedule a job or a command, not [task]."
    CALL "QueueAssertPushedTimes" USING "TestRecordingJob" "1"
    CALL "QueueAssertNotPushed" USING "TestFlakyJob"

    CALL "It" USING "does nothing without a routes/console.txt"
    CALL "UseConsoleRoutes" USING "tests/Fixtures/no-such-console.txt"
    CALL "QueueFake"
    CALL "RunArtisan" USING "schedule:run"
    CALL "AssertExitCode" USING "0"
    CALL "QueueAssertNothingPushed"

    CALL "It" USING "runs an app command with its arguments and options"
    CALL "UseConsoleRoutes" USING "tests/Fixtures/console.txt"
    CALL "RunArtisan" USING "greet Ada"
    CALL "AssertExitCode" USING "0"
    CALL "AssertLogged" USING "info" "Hello, Ada!"
    CALL "RunArtisan" USING "greet Grace --yell"
    CALL "AssertExitCode" USING "0"
    CALL "AssertLogged" USING "info" "HELLO, GRACE!"

    CALL "It" USING "gives back a command's exit code"
    CALL "UseConsoleRoutes" USING "tests/Fixtures/console.txt"
    CALL "RunArtisan" USING "test:fail"
    CALL "AssertExitCode" USING "3"
    CALL "RunArtisan" USING "greet"
    CALL "AssertExitCode" USING "1"
    CALL "AssertLogged" USING "error" 'Not enough arguments (missing: "name").'

    CALL "It" USING "tells a command that is not defined from one with no program"
    CALL "UseConsoleRoutes" USING "tests/Fixtures/console.txt"
    INITIALIZE CONSOLE-INPUT
    MOVE "nope --yell" TO WS-LINE
    CALL "ConsoleParseLine" USING CONSOLE-INPUT WS-LINE
    CALL "ConsoleCommandCall" USING CONSOLE-INPUT WS-FOUND
    CALL "AssertEquals" USING "N" WS-FOUND
    INITIALIZE CONSOLE-INPUT
    MOVE "test:missing" TO WS-LINE
    CALL "ConsoleParseLine" USING CONSOLE-INPUT WS-LINE
    CALL "ConsoleCommandCall" USING CONSOLE-INPUT WS-FOUND
    CALL "AssertEquals" USING "X" WS-FOUND
    *> Only the file's commands: a scheduled job's name is not one
    INITIALIZE CONSOLE-INPUT
    MOVE "TestRecordingJob" TO WS-LINE
    CALL "ConsoleParseLine" USING CONSOLE-INPUT WS-LINE
    CALL "ConsoleCommandCall" USING CONSOLE-INPUT WS-FOUND
    CALL "AssertEquals" USING "N" WS-FOUND

    CALL "It" USING "reads routes/console.txt again in the next test: inspire is there"
    MOVE "N" TO WS-FOUND
    CALL "ConsoleRoutes" USING "first" WS-KIND WS-FIRST WS-SECOND WS-REST
    PERFORM UNTIL WS-KIND = SPACES
        IF WS-KIND = "command" AND WS-FIRST = "inspire"
            CALL "AssertEquals" USING "InspireCommand" WS-SECOND
            CALL "AssertEquals" USING "Display an inspiring quote" WS-REST
            MOVE "Y" TO WS-FOUND
        END-IF
        CALL "ConsoleRoutes" USING "next" WS-KIND WS-FIRST WS-SECOND WS-REST
    END-PERFORM
    CALL "AssertEquals" USING "Y" WS-FOUND
    GOBACK.
END PROGRAM ScheduleTest.
