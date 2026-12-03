*> ===============================================================
*> artisan: the command line, as in `php artisan`.
*>   ./artisan route:list [-v]          list the routes (-v: and
*>                                      their middleware)
*>   ./artisan make:controller Name     generate a controller
*>   ./artisan make:model Name [-m]     generate a model (-m: and its
*>                                      migration)
*>   ./artisan make:migration create_posts_table
*>                                      generate a migration
*>   ./artisan make:job Name            generate a queued job
*>   ./artisan make:command Name [--command=app:name]
*>                                      generate an artisan command
*>   ./artisan migrate                  create missing tables
*>   ./artisan migrate:fresh            recreate every table, empty
*>   ./artisan down | up                maintenance mode on / off
*>   ./artisan serve [--port=8000]      start the development server
*>   ./artisan test                     run the feature tests
*>   ./artisan queue:work [--queue=...] run queued jobs (and
*>   queue:failed, queue:retry, queue:forget, queue:flush,
*>   queue:clear, queue:restart: framework/QueueWorker.cbl)
*>   ./artisan schedule:run             run the tasks that are due
*>                                      (from cron, every minute)
*>   ./artisan schedule:work            ...every minute, until stopped
*>   ./artisan schedule:list            list the scheduled tasks
*>   ./artisan inspire                  and the app's own commands:
*>                                      routes/console.txt
*>                                      (framework/Schedule.cbl)
*> Every command line is also read into a CONSOLE-INPUT
*> (framework/Console.cbl), --option=value and all.
*> ===============================================================
IDENTIFICATION DIVISION.
PROGRAM-ID. Artisan.
ENVIRONMENT DIVISION.
CONFIGURATION SECTION.
SPECIAL-NAMES.
    CLASS PROGRAM-NAME-CHAR IS "A" THRU "Z" "a" THRU "z" "0" THRU "9"
    CLASS TABLE-NAME-CHAR IS "a" THRU "z" "0" THRU "9" "_"
    CLASS VOWEL IS "a" "e" "i" "o" "u".
INPUT-OUTPUT SECTION.
FILE-CONTROL.
    SELECT STUB-FILE ASSIGN TO DYNAMIC WS-STUB-PATH
        ORGANIZATION LINE SEQUENTIAL
        FILE STATUS WS-FS.
    SELECT TARGET-FILE ASSIGN TO DYNAMIC WS-TARGET-PATH
        ORGANIZATION LINE SEQUENTIAL
        FILE STATUS WS-FS.
    *> build/programs.txt, build/reserved-words.txt and
    *> database/migrations.txt, one name per line
    SELECT OPTIONAL LIST-FILE ASSIGN TO DYNAMIC WS-LIST-PATH
        ORGANIZATION LINE SEQUENTIAL
        FILE STATUS WS-FS.
DATA DIVISION.
FILE SECTION.
FD STUB-FILE.
01 STUB-LINE                    PIC X(256).
FD TARGET-FILE.
01 TARGET-LINE                  PIC X(256).
FD LIST-FILE.
01 LIST-LINE                    PIC X(256).
WORKING-STORAGE SECTION.
COPY "routes.cpy".
COPY "console.cpy".
01 WS-RAW-ARG                   PIC X(1024).
01 WS-FS                        PIC XX.
01 WS-ARGC                      PIC 9(4).
01 WS-COMMAND                   PIC X(64).
01 WS-ARG                       PIC X(256).
01 WS-ARG3                      PIC X(256).
01 WS-EXIT-CODE                 PIC S9(4) COMP.
01 WS-OK                        PIC X.
01 WS-KIND                      PIC X(16).
01 WS-WORD                      PIC X(80).
01 WS-WORD-LEN                  PIC 9(4) COMP.
01 WS-BAD-ARG                   PIC X(80).
01 WS-TARGET-PATH               PIC X(256).
01 WS-STUB-PATH                 PIC X(256).
01 WS-LIST-PATH                 PIC X(256).
01 WS-FILE-INFO                 PIC X(16).
01 WS-LINE                      PIC X(256).
01 WS-NEW-LINE                  PIC X(256).
01 WS-BEFORE                    PIC 9(4) COMP.
*> The names a generator derives, Laravel-style, from Post or BlogPost:
*>   class     BlogPost          the PROGRAM-ID
*>   snake     blog_post         the copybook name
*>   prefix    BLOG-POST         the columns: BLOG-POST-ID, ...
*>   table     blog_posts        the file: storage/database/blog_posts.dat
*>   migration create_blog_posts_table
01 WS-CLASS                     PIC X(80).
01 WS-CLASS-LEN                 PIC 9(4) COMP VALUE 0.
01 WS-SNAKE                     PIC X(80).
01 WS-SNAKE-LEN                 PIC 9(4) COMP VALUE 0.
01 WS-PREFIX                    PIC X(80).
01 WS-PREFIX-LEN                PIC 9(4) COMP VALUE 0.
01 WS-TABLE                     PIC X(80).
01 WS-TABLE-LEN                 PIC 9(4) COMP VALUE 0.
01 WS-REQUESTED-TABLE           PIC X(80).
01 WS-COPYBOOK                  PIC X(80).
01 WS-COPYBOOK-LEN              PIC 9(4) COMP VALUE 0.
01 WS-MIGRATION                 PIC X(128).
01 WS-MODEL-PATH                PIC X(256).
01 WS-SCHEMA-PATH               PIC X(256).
01 WS-FLAG-MIGRATION            PIC X.
01 WS-MODEL-EXISTS              PIC X.
01 WS-SCHEMA-CREATED            PIC X.
01 WS-REGISTERED                PIC X.
01 WS-UPPER-NEXT                PIC X.
01 WS-LAST                      PIC X.
01 WS-BEFORE-LAST               PIC X.
01 WS-END                       PIC X(4).
01 WS-COUNT                     PIC 9(4) COMP.
*> Placeholder replacement in stubs: {{ class }} and friends
01 WS-TOKEN                     PIC X(16).
01 WS-TOKEN-LEN                 PIC 9(4) COMP.
01 WS-VALUE                     PIC X(80).
01 WS-VALUE-LEN                 PIC 9(4) COMP.
*> Looking a name up in a list file
01 WS-NEEDLE                    PIC X(80).
01 WS-FOUND                     PIC X.
*> The data names a model's copybook defines, after its prefix
01 WS-SUFFIXES.
    05 FILLER                   PIC X(12) VALUE "-RECORD".
    05 FILLER                   PIC X(12) VALUE "-ID".
    05 FILLER                   PIC X(12) VALUE "-CREATED-AT".
    05 FILLER                   PIC X(12) VALUE "-UPDATED-AT".
01 WS-SUFFIX-TABLE REDEFINES WS-SUFFIXES.
    05 WS-SUFFIX                PIC X(12) OCCURS 4 TIMES.
01 WS-PORT                      PIC X(8).
01 WS-PORT-LEN                  PIC 9(4) COMP.
01 WS-SYSTEM-COMMAND            PIC X(256).
01 I                            PIC 9(4) COMP.
01 J                            PIC 9(4) COMP.
01 WS-METHOD                    PIC X(10).
01 WS-URI                       PIC X(128).
01 WS-ACTION                    PIC X(64).
01 WS-OUT                       PIC X(120).
01 WS-DOTS                      PIC X(120) VALUE ALL ".".
01 WS-LEFT-LEN                  PIC S9(4) COMP.
01 WS-RIGHT-LEN                 PIC S9(4) COMP.
01 WS-DOT-LEN                   PIC S9(4) COMP.
01 WS-COUNT-EDIT                PIC Z(3)9.
01 WS-MIDDLEWARE                PIC X(64).
01 WS-PTR                       PIC 9(4) COMP.
*> make:command: the command's name, as in --command=mail:send
01 WS-SIGNATURE                 PIC X(80).
01 WS-SIGNATURE-LEN             PIC 9(4) COMP VALUE 0.
01 WS-QUIET                     PIC X.
01 WS-OPTION-VALUE              PIC X(256).
01 WS-CMD-KIND                  PIC X(16).
01 WS-CMD-NAME                  PIC X(64).
01 WS-CMD-PROGRAM               PIC X(64).
01 WS-CMD-REST                  PIC X(256).
PROCEDURE DIVISION.
    MOVE SPACES TO WS-COMMAND WS-ARG WS-ARG3
    INITIALIZE CONSOLE-INPUT
    ACCEPT WS-ARGC FROM ARGUMENT-NUMBER
    PERFORM VARYING I FROM 1 BY 1 UNTIL I > WS-ARGC
        MOVE SPACES TO WS-RAW-ARG
        ACCEPT WS-RAW-ARG FROM ARGUMENT-VALUE
        EVALUATE I
            WHEN 1
                MOVE WS-RAW-ARG TO WS-COMMAND
            WHEN 2
                MOVE WS-RAW-ARG TO WS-ARG
            WHEN 3
                MOVE WS-RAW-ARG TO WS-ARG3
        END-EVALUATE
        CALL "ConsoleParse" USING CONSOLE-INPUT WS-RAW-ARG
    END-PERFORM
    MOVE 0 TO WS-EXIT-CODE
    EVALUATE WS-COMMAND
        WHEN SPACES
        WHEN "list"
            PERFORM SHOW-HELP
        WHEN "route:list"
            PERFORM ROUTE-LIST
        WHEN "make:controller"
            PERFORM MAKE-CONTROLLER
        WHEN "make:model"
            PERFORM MAKE-MODEL
        WHEN "make:migration"
            PERFORM MAKE-MIGRATION
        WHEN "make:job"
            PERFORM MAKE-JOB
        WHEN "make:command"
            PERFORM MAKE-COMMAND
        WHEN "schedule:run"
            PERFORM TAKE-QUIET
            CALL "ScheduleRun" USING WS-QUIET
            MOVE RETURN-CODE TO WS-EXIT-CODE
        WHEN "schedule:work"
            PERFORM TAKE-QUIET
            CALL "ScheduleWork" USING WS-QUIET
        WHEN "schedule:list"
            CALL "ScheduleList"
        WHEN "queue:work"
            CALL "QueueWorker" USING CONSOLE-INPUT
            MOVE RETURN-CODE TO WS-EXIT-CODE
        WHEN "queue:failed"
        WHEN "queue:retry"
        WHEN "queue:forget"
        WHEN "queue:flush"
        WHEN "queue:clear"
        WHEN "queue:restart"
            CALL "QueueCommand" USING CONSOLE-INPUT
            MOVE RETURN-CODE TO WS-EXIT-CODE
        WHEN "migrate"
            DISPLAY " "
            DISPLAY "   INFO  Running migrations."
            DISPLAY " "
            CALL "Migrate" USING "migrate" "Y"
            MOVE RETURN-CODE TO WS-EXIT-CODE
            DISPLAY " "
        WHEN "migrate:fresh"
            DISPLAY " "
            DISPLAY "   INFO  Dropping all tables and creating them again."
            DISPLAY " "
            CALL "Migrate" USING "fresh" "Y"
            MOVE RETURN-CODE TO WS-EXIT-CODE
            DISPLAY " "
        WHEN "down"
            CALL "MaintenanceMode" USING "down"
            DISPLAY " "
            IF RETURN-CODE = 0
                DISPLAY "   INFO  Application is now in maintenance mode."
            ELSE
                DISPLAY "   INFO  Application is already down."
            END-IF
            DISPLAY " "
        WHEN "up"
            CALL "MaintenanceMode" USING "up"
            DISPLAY " "
            IF RETURN-CODE = 0
                DISPLAY "   INFO  Application is now live."
            ELSE
                DISPLAY "   INFO  Application is already up."
            END-IF
            DISPLAY " "
        WHEN "serve"
            PERFORM SERVE
        WHEN "test"
            CALL "SYSTEM" USING "build/run-tests"
            IF RETURN-CODE NOT = 0
                MOVE 1 TO WS-EXIT-CODE
            END-IF
        WHEN OTHER
            *> The app's own commands, in routes/console.txt
            CALL "ConsoleCommandCall" USING CONSOLE-INPUT WS-FOUND
            MOVE RETURN-CODE TO WS-EXIT-CODE
            EVALUATE WS-FOUND
                WHEN "N"
                    DISPLAY " "
                    DISPLAY "   ERROR  Command """ FUNCTION TRIM(WS-COMMAND)
                            """ is not defined."
                    DISPLAY " "
                    MOVE 1 TO WS-EXIT-CODE
                WHEN "X"
                    DISPLAY " "
                    DISPLAY "   ERROR  The program of command """
                            FUNCTION TRIM(WS-COMMAND)
                            """ was not found. Run make if it is new."
                    DISPLAY " "
                    MOVE 1 TO WS-EXIT-CODE
            END-EVALUATE
    END-EVALUATE
    MOVE WS-EXIT-CODE TO RETURN-CODE
    STOP RUN.

SHOW-HELP.
    DISPLAY " "
    DISPLAY "  Laravel COBOL"
    DISPLAY " "
    DISPLAY "  Usage:"
    DISPLAY "    ./artisan <command> [arguments]"
    DISPLAY " "
    DISPLAY "  Available commands:"
    DISPLAY "    down              Put the application into maintenance mode"
    DISPLAY "    serve             Serve the application on a development server"
    DISPLAY "    test              Run the feature tests"
    DISPLAY "    up                Bring the application out of maintenance mode"
    CALL "ConsoleCommandList" USING "top"
    DISPLAY "   make"
    DISPLAY "    make:command      Create a new artisan command"
    DISPLAY "    make:controller   Create a new controller program"
    DISPLAY "    make:job          Create a new job program"
    DISPLAY "    make:migration    Create a new migration: create_<table>_table"
    DISPLAY "    make:model        Create a new model; --migration (-m) adds its migration"
    DISPLAY "   migrate"
    DISPLAY "    migrate           Create the tables that do not exist yet"
    DISPLAY "    migrate:fresh     Drop all tables and create them again"
    DISPLAY "   queue"
    DISPLAY "    queue:clear       Delete all of the jobs from the specified queue"
    DISPLAY "    queue:failed      List all of the failed queue jobs"
    DISPLAY "    queue:flush       Flush all of the failed queue jobs"
    DISPLAY "    queue:forget      Delete a failed queue job"
    DISPLAY "    queue:restart     Restart queue worker daemons after their current job"
    DISPLAY "    queue:retry       Retry a failed queue job"
    DISPLAY "    queue:work        Start processing jobs on the queue as a daemon"
    DISPLAY "   route"
    DISPLAY "    route:list        List all registered routes (-v: with middleware)"
    DISPLAY "   schedule"
    DISPLAY "    schedule:list     List all scheduled tasks"
    DISPLAY "    schedule:run      Run the scheduled commands"
    DISPLAY "    schedule:work     Start the schedule worker"
    CALL "ConsoleCommandList" USING "grouped"
    DISPLAY " ".

TAKE-QUIET.
    MOVE "N" TO WS-QUIET
    CALL "ConsoleOption" USING CONSOLE-INPUT "quiet" WS-OPTION-VALUE
    IF RETURN-CODE = 0
        MOVE "Y" TO WS-QUIET
    END-IF.

SHOW-ROUTE-MIDDLEWARE.
    *> As Laravel's route:list -v: the group (web or api), then the
    *> route's own
    DISPLAY "            " X"E28782" " " FUNCTION TRIM(RT-GROUP(I))
    MOVE 1 TO WS-PTR
    PERFORM UNTIL WS-PTR > LENGTH OF RT-MIDDLEWARE(I)
        MOVE SPACES TO WS-MIDDLEWARE
        UNSTRING RT-MIDDLEWARE(I) DELIMITED BY ALL SPACES
            INTO WS-MIDDLEWARE
            WITH POINTER WS-PTR
        END-UNSTRING
        IF WS-MIDDLEWARE = SPACES
            EXIT PERFORM
        END-IF
        DISPLAY "            " X"E28782" " " FUNCTION TRIM(WS-MIDDLEWARE)
    END-PERFORM.

ROUTE-LIST.
    CALL "RouteTable" USING ROUTE-TABLE
    DISPLAY " "
    PERFORM VARYING I FROM 1 BY 1 UNTIL I > RT-COUNT
        IF RT-METHOD(I) = "GET"
            MOVE "GET|HEAD" TO WS-METHOD
        ELSE
            MOVE RT-METHOD(I) TO WS-METHOD
        END-IF
        *> Laravel prints "users/{id}", without the leading slash
        IF RT-URI(I) = "/"
            MOVE "/" TO WS-URI
        ELSE
            MOVE RT-URI(I)(2:) TO WS-URI
        END-IF
        *> An invokable controller is shown by its name alone
        MOVE SPACES TO WS-ACTION
        IF RT-ACTION(I) = "__invoke"
            MOVE RT-CONTROLLER(I) TO WS-ACTION
        ELSE
            STRING RT-CONTROLLER(I) DELIMITED BY SPACE
                   "@" DELIMITED BY SIZE
                   RT-ACTION(I) DELIMITED BY SPACE
                INTO WS-ACTION
            END-STRING
        END-IF
        MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-URI TRAILING)) TO WS-LEFT-LEN
        MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-ACTION TRAILING))
            TO WS-RIGHT-LEN
        MOVE SPACES TO WS-OUT
        MOVE WS-METHOD TO WS-OUT(3:10)
        MOVE WS-URI(1:WS-LEFT-LEN) TO WS-OUT(13:WS-LEFT-LEN)
        ADD 12 TO WS-LEFT-LEN
        COMPUTE WS-DOT-LEN = 80 - WS-LEFT-LEN - WS-RIGHT-LEN - 2
        IF WS-DOT-LEN < 3
            MOVE 3 TO WS-DOT-LEN
        END-IF
        MOVE WS-DOTS(1:WS-DOT-LEN) TO WS-OUT(WS-LEFT-LEN + 2:WS-DOT-LEN)
        MOVE WS-ACTION(1:WS-RIGHT-LEN)
            TO WS-OUT(WS-LEFT-LEN + WS-DOT-LEN + 3:WS-RIGHT-LEN)
        DISPLAY FUNCTION TRIM(WS-OUT TRAILING)
        IF WS-ARG = "-v" OR WS-ARG = "--verbose"
            PERFORM SHOW-ROUTE-MIDDLEWARE
        END-IF
    END-PERFORM
    MOVE RT-COUNT TO WS-COUNT-EDIT
    DISPLAY " "
    DISPLAY "                                                 Showing ["
            FUNCTION TRIM(WS-COUNT-EDIT) "] routes"
    DISPLAY " ".

*> ---------------------------------------------------------------
*> make:controller Name
*> ---------------------------------------------------------------
MAKE-CONTROLLER.
    MOVE FUNCTION TRIM(WS-ARG) TO WS-CLASS
    MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-CLASS TRAILING)) TO WS-CLASS-LEN
    DISPLAY " "
    IF WS-CLASS-LEN = 0
        PERFORM MISSING-NAME
        EXIT PARAGRAPH
    END-IF
    MOVE "controller" TO WS-KIND
    PERFORM CHECK-CLASS-NAME
    IF WS-OK = "N"
        EXIT PARAGRAPH
    END-IF
    MOVE SPACES TO WS-TARGET-PATH
    STRING "app/Http/Controllers/" WS-CLASS(1:WS-CLASS-LEN) ".cbl"
        DELIMITED BY SIZE INTO WS-TARGET-PATH
    END-STRING
    CALL "CBL_CHECK_FILE_EXIST" USING WS-TARGET-PATH WS-FILE-INFO
    IF RETURN-CODE = 0
        DISPLAY "   ERROR  Controller [" FUNCTION TRIM(WS-TARGET-PATH)
                "] already exists."
        DISPLAY " "
        MOVE 1 TO WS-EXIT-CODE
        EXIT PARAGRAPH
    END-IF
    PERFORM CHECK-PROGRAM-FREE
    IF WS-OK = "N"
        EXIT PARAGRAPH
    END-IF
    MOVE "stubs/controller.stub" TO WS-STUB-PATH
    PERFORM RENDER-STUB
    IF WS-OK = "N"
        EXIT PARAGRAPH
    END-IF
    DISPLAY "   INFO  Controller [" FUNCTION TRIM(WS-TARGET-PATH)
            "] created successfully."
    DISPLAY " "
    DISPLAY "         Next: add a route in routes/web.txt, then run make."
    DISPLAY " ".

*> ---------------------------------------------------------------
*> make:model Name [--migration | -m]
*>   app/Models/Name.cbl   the model program, from stubs/model.stub
*>   app/Models/name.cpy   its schema, from stubs/migration.stub,
*>                         unless make:migration already made it
*> ---------------------------------------------------------------
MAKE-MODEL.
    MOVE "N" TO WS-FLAG-MIGRATION
    MOVE SPACES TO WS-CLASS WS-BAD-ARG
    MOVE WS-ARG TO WS-WORD
    PERFORM TAKE-MODEL-ARGUMENT
    MOVE WS-ARG3 TO WS-WORD
    PERFORM TAKE-MODEL-ARGUMENT
    MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-CLASS TRAILING)) TO WS-CLASS-LEN
    DISPLAY " "
    IF WS-BAD-ARG NOT = SPACES
        PERFORM BAD-ARGUMENT
        EXIT PARAGRAPH
    END-IF
    IF WS-CLASS = SPACES
        PERFORM MISSING-NAME
        EXIT PARAGRAPH
    END-IF
    MOVE "model" TO WS-KIND
    PERFORM CHECK-CLASS-NAME
    IF WS-OK = "N"
        EXIT PARAGRAPH
    END-IF
    PERFORM DERIVE-FROM-CLASS
    CALL "CBL_CHECK_FILE_EXIST" USING WS-MODEL-PATH WS-FILE-INFO
    IF RETURN-CODE = 0
        DISPLAY "   ERROR  Model [" FUNCTION TRIM(WS-MODEL-PATH)
                "] already exists."
        DISPLAY " "
        MOVE 1 TO WS-EXIT-CODE
        EXIT PARAGRAPH
    END-IF
    PERFORM CHECK-PROGRAM-FREE
    IF WS-OK = "N"
        EXIT PARAGRAPH
    END-IF
    PERFORM CHECK-SCHEMA-NAMES
    IF WS-OK = "N"
        EXIT PARAGRAPH
    END-IF
    PERFORM FIND-REGISTRATION

    MOVE "stubs/model.stub" TO WS-STUB-PATH
    MOVE WS-MODEL-PATH TO WS-TARGET-PATH
    PERFORM RENDER-STUB
    IF WS-OK = "N"
        EXIT PARAGRAPH
    END-IF
    DISPLAY "   INFO  Model [" FUNCTION TRIM(WS-MODEL-PATH)
            "] created successfully."
    PERFORM WRITE-SCHEMA-IF-MISSING
    IF WS-OK = "N"
        EXIT PARAGRAPH
    END-IF
    IF WS-FLAG-MIGRATION = "Y"
        IF WS-REGISTERED = "Y"
            DISPLAY "   INFO  Migration [" FUNCTION TRIM(WS-MIGRATION)
                    "] already exists."
        ELSE
            PERFORM REGISTER-MIGRATION
            IF WS-OK = "N"
                EXIT PARAGRAPH
            END-IF
            DISPLAY "   INFO  Migration [" FUNCTION TRIM(WS-MIGRATION)
                    "] created successfully."
            MOVE "Y" TO WS-REGISTERED
        END-IF
    END-IF
    DISPLAY " "
    IF WS-SCHEMA-CREATED = "Y"
        DISPLAY "         Next: add columns to " FUNCTION TRIM(WS-SCHEMA-PATH)
                ","
    ELSE
        DISPLAY "         Next: check the columns in "
                FUNCTION TRIM(WS-SCHEMA-PATH) ","
    END-IF
    IF WS-REGISTERED = "Y"
        DISPLAY "         then run make and ./artisan migrate."
    ELSE
        DISPLAY "         run make, and ./artisan make:migration "
                FUNCTION TRIM(WS-MIGRATION)
        DISPLAY "         when it should have a table."
    END-IF
    DISPLAY " ".

TAKE-MODEL-ARGUMENT.
    *> make:model takes a name and --migration, in either order
    MOVE FUNCTION TRIM(WS-WORD) TO WS-WORD
    EVALUATE TRUE
        WHEN WS-WORD = SPACES
            CONTINUE
        WHEN WS-WORD = "-m" OR WS-WORD = "--migration"
            MOVE "Y" TO WS-FLAG-MIGRATION
        WHEN WS-WORD(1:1) = "-"
            MOVE WS-WORD TO WS-BAD-ARG
        WHEN WS-CLASS = SPACES
            MOVE WS-WORD TO WS-CLASS
        WHEN OTHER
            MOVE WS-WORD TO WS-BAD-ARG
    END-EVALUATE.

*> ---------------------------------------------------------------
*> make:migration create_posts_table
*>   A migration is a line in database/migrations.txt: it has
*>   ./artisan migrate ask the Post model to create the posts table.
*>   The schema is the model's copybook, so it is made here too when
*>   the model does not exist yet: design the table first if you like.
*> ---------------------------------------------------------------
MAKE-MIGRATION.
    MOVE FUNCTION TRIM(WS-ARG) TO WS-WORD
    MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-WORD TRAILING)) TO WS-WORD-LEN
    DISPLAY " "
    IF WS-WORD = SPACES
        PERFORM MISSING-NAME
        EXIT PARAGRAPH
    END-IF
    IF WS-ARG3 NOT = SPACES
        MOVE FUNCTION TRIM(WS-ARG3) TO WS-BAD-ARG
        PERFORM BAD-ARGUMENT
        EXIT PARAGRAPH
    END-IF
    *> Only look at the ends of a name long enough to have both
    MOVE "N" TO WS-OK
    IF WS-WORD-LEN >= 14
        IF WS-WORD(1:7) = "create_"
           AND WS-WORD(WS-WORD-LEN - 5:6) = "_table"
            MOVE "Y" TO WS-OK
        END-IF
    END-IF
    IF WS-OK = "N"
        DISPLAY "   ERROR  Only create_<table>_table migrations can be made."
        DISPLAY "          To change a table, edit its copybook in app/Models"
                " and run"
        DISPLAY "          ./artisan migrate:fresh: an indexed file's layout"
                " is fixed."
        DISPLAY " "
        MOVE 1 TO WS-EXIT-CODE
        EXIT PARAGRAPH
    END-IF
    MOVE SPACES TO WS-TABLE WS-REQUESTED-TABLE
    COMPUTE WS-TABLE-LEN = WS-WORD-LEN - 13
    MOVE WS-WORD(8:WS-TABLE-LEN) TO WS-TABLE WS-REQUESTED-TABLE
    PERFORM CHECK-TABLE-NAME
    IF WS-OK = "N"
        EXIT PARAGRAPH
    END-IF

    *> posts -> post -> Post, then every name from Post, the way
    *> make:model Post would derive them
    PERFORM SINGULARIZE
    PERFORM STUDLY
    IF WS-CLASS-LEN > 31
        DISPLAY "   ERROR  The model for this table would be called "
                WS-CLASS(1:WS-CLASS-LEN) ","
        DISPLAY "          longer than a COBOL PROGRAM-ID can be"
                " (31 characters)."
        DISPLAY " "
        MOVE 1 TO WS-EXIT-CODE
        EXIT PARAGRAPH
    END-IF
    PERFORM DERIVE-FROM-CLASS
    IF WS-TABLE NOT = WS-REQUESTED-TABLE
        DISPLAY "   ERROR  The model for [" FUNCTION TRIM(WS-REQUESTED-TABLE)
                "] would be " WS-CLASS(1:WS-CLASS-LEN)
                ", and a " WS-CLASS(1:WS-CLASS-LEN) " model uses"
        DISPLAY "          the table [" WS-TABLE(1:WS-TABLE-LEN)
                "]. Use ./artisan make:migration "
                FUNCTION TRIM(WS-MIGRATION) " instead,"
        DISPLAY "          or ./artisan make:model <Name> --migration."
        DISPLAY " "
        MOVE 1 TO WS-EXIT-CODE
        EXIT PARAGRAPH
    END-IF
    PERFORM FIND-REGISTRATION
    IF WS-REGISTERED = "Y"
        DISPLAY "   ERROR  Migration [" FUNCTION TRIM(WS-MIGRATION)
                "] already exists."
        DISPLAY " "
        MOVE 1 TO WS-EXIT-CODE
        EXIT PARAGRAPH
    END-IF
    MOVE "N" TO WS-MODEL-EXISTS
    CALL "CBL_CHECK_FILE_EXIST" USING WS-MODEL-PATH WS-FILE-INFO
    IF RETURN-CODE = 0
        MOVE "Y" TO WS-MODEL-EXISTS
    ELSE
        *> make:model will need the name later: check it now
        PERFORM CHECK-PROGRAM-FREE
        IF WS-OK = "N"
            EXIT PARAGRAPH
        END-IF
    END-IF
    PERFORM CHECK-SCHEMA-NAMES
    IF WS-OK = "N"
        EXIT PARAGRAPH
    END-IF

    PERFORM WRITE-SCHEMA-IF-MISSING
    IF WS-OK = "N"
        EXIT PARAGRAPH
    END-IF
    PERFORM REGISTER-MIGRATION
    IF WS-OK = "N"
        EXIT PARAGRAPH
    END-IF
    DISPLAY "   INFO  Migration [" FUNCTION TRIM(WS-MIGRATION)
            "] created successfully."
    DISPLAY " "
    IF WS-MODEL-EXISTS = "Y"
        DISPLAY "         Next: run make and ./artisan migrate."
    ELSE
        DISPLAY "         Next: add columns to " FUNCTION TRIM(WS-SCHEMA-PATH)
                ", then"
        DISPLAY "         ./artisan make:model " WS-CLASS(1:WS-CLASS-LEN)
                ", make and ./artisan migrate."
    END-IF
    DISPLAY " ".

CHECK-TABLE-NAME.
    *> Lowercase letters, digits and single underscores, starting
    *> with a letter: blog_posts
    MOVE "Y" TO WS-OK
    MOVE 0 TO WS-COUNT
    INSPECT WS-TABLE(1:WS-TABLE-LEN) TALLYING WS-COUNT FOR ALL "__"
    IF WS-TABLE(1:WS-TABLE-LEN) IS NOT TABLE-NAME-CHAR
       OR WS-TABLE(1:1) IS NOT ALPHABETIC-LOWER
       OR WS-TABLE(WS-TABLE-LEN:1) = "_"
       OR WS-COUNT > 0
        DISPLAY "   ERROR  [" WS-TABLE(1:WS-TABLE-LEN)
                "] is not a table name: use lowercase letters, digits"
        DISPLAY "          and single underscores, starting with a letter."
        DISPLAY " "
        MOVE 1 TO WS-EXIT-CODE
        MOVE "N" TO WS-OK
    END-IF.

*> ---------------------------------------------------------------
*> make:job Name
*> ---------------------------------------------------------------
MAKE-JOB.
    MOVE FUNCTION TRIM(WS-ARG) TO WS-CLASS
    MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-CLASS TRAILING)) TO WS-CLASS-LEN
    DISPLAY " "
    IF WS-CLASS-LEN = 0
        PERFORM MISSING-NAME
        EXIT PARAGRAPH
    END-IF
    MOVE "job" TO WS-KIND
    PERFORM CHECK-CLASS-NAME
    IF WS-OK = "N"
        EXIT PARAGRAPH
    END-IF
    MOVE SPACES TO WS-TARGET-PATH
    STRING "app/Jobs/" WS-CLASS(1:WS-CLASS-LEN) ".cbl"
        DELIMITED BY SIZE INTO WS-TARGET-PATH
    END-STRING
    CALL "CBL_CHECK_FILE_EXIST" USING WS-TARGET-PATH WS-FILE-INFO
    IF RETURN-CODE = 0
        DISPLAY "   ERROR  Job [" FUNCTION TRIM(WS-TARGET-PATH)
                "] already exists."
        DISPLAY " "
        MOVE 1 TO WS-EXIT-CODE
        EXIT PARAGRAPH
    END-IF
    PERFORM CHECK-PROGRAM-FREE
    IF WS-OK = "N"
        EXIT PARAGRAPH
    END-IF
    CALL "CBL_CREATE_DIR" USING "app/Jobs"
    MOVE "stubs/job.stub" TO WS-STUB-PATH
    PERFORM RENDER-STUB
    IF WS-OK = "N"
        EXIT PARAGRAPH
    END-IF
    DISPLAY "   INFO  Job [" FUNCTION TRIM(WS-TARGET-PATH)
            "] created successfully."
    DISPLAY " ".

*> ---------------------------------------------------------------
*> make:command Name [--command=app:name]
*> ---------------------------------------------------------------
MAKE-COMMAND.
    *> The name is the first argument, wherever --command is
    MOVE SPACES TO WS-CLASS
    MOVE 0 TO WS-CLASS-LEN
    IF CI-ARGUMENT-COUNT > 0
        MOVE FUNCTION TRIM(CI-ARGUMENT(1)) TO WS-CLASS
        MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-CLASS TRAILING)) TO WS-CLASS-LEN
    END-IF
    DISPLAY " "
    IF WS-CLASS-LEN = 0
        PERFORM MISSING-NAME
        EXIT PARAGRAPH
    END-IF
    *> Only --command: anything else is a mistake
    PERFORM VARYING I FROM 1 BY 1 UNTIL I > CI-OPTION-COUNT
        IF CI-OPTION-NAME(I) NOT = "command"
            MOVE SPACES TO WS-BAD-ARG
            STRING "--" FUNCTION TRIM(CI-OPTION-NAME(I))
                DELIMITED BY SIZE INTO WS-BAD-ARG
            END-STRING
            PERFORM BAD-ARGUMENT
            EXIT PARAGRAPH
        END-IF
    END-PERFORM
    IF CI-ARGUMENT-COUNT > 1
        MOVE CI-ARGUMENT(2) TO WS-BAD-ARG
        PERFORM BAD-ARGUMENT
        EXIT PARAGRAPH
    END-IF
    MOVE "command" TO WS-KIND
    PERFORM CHECK-CLASS-NAME
    IF WS-OK = "N"
        EXIT PARAGRAPH
    END-IF
    *> Its name: --command, or app:send-emails for SendEmails, as
    *> Laravel's stub names one
    PERFORM DERIVE-FROM-CLASS
    MOVE SPACES TO WS-SIGNATURE
    CALL "ConsoleOption" USING CONSOLE-INPUT "command" WS-OPTION-VALUE
    IF RETURN-CODE = 0
        MOVE WS-OPTION-VALUE TO WS-SIGNATURE
    ELSE
        STRING "app:" WS-SNAKE(1:WS-SNAKE-LEN)
            DELIMITED BY SIZE INTO WS-SIGNATURE
        END-STRING
        INSPECT WS-SIGNATURE REPLACING ALL "_" BY "-"
    END-IF
    PERFORM CHECK-COMMAND-NAME
    IF WS-OK = "N"
        EXIT PARAGRAPH
    END-IF
    MOVE SPACES TO WS-TARGET-PATH
    STRING "app/Console/Commands/" WS-CLASS(1:WS-CLASS-LEN) ".cbl"
        DELIMITED BY SIZE INTO WS-TARGET-PATH
    END-STRING
    CALL "CBL_CHECK_FILE_EXIST" USING WS-TARGET-PATH WS-FILE-INFO
    IF RETURN-CODE = 0
        DISPLAY "   ERROR  Console command [" FUNCTION TRIM(WS-TARGET-PATH)
                "] already exists."
        DISPLAY " "
        MOVE 1 TO WS-EXIT-CODE
        EXIT PARAGRAPH
    END-IF
    PERFORM CHECK-PROGRAM-FREE
    IF WS-OK = "N"
        EXIT PARAGRAPH
    END-IF
    CALL "CBL_CREATE_DIR" USING "app/Console"
    CALL "CBL_CREATE_DIR" USING "app/Console/Commands"
    MOVE "stubs/command.stub" TO WS-STUB-PATH
    PERFORM RENDER-STUB
    IF WS-OK = "N"
        EXIT PARAGRAPH
    END-IF
    PERFORM REGISTER-COMMAND
    IF WS-OK = "N"
        EXIT PARAGRAPH
    END-IF
    DISPLAY "   INFO  Console command [" FUNCTION TRIM(WS-TARGET-PATH)
            "] created successfully."
    DISPLAY " "
    DISPLAY "         Run it, after make: ./artisan "
            WS-SIGNATURE(1:WS-SIGNATURE-LEN)
    DISPLAY " ".

CHECK-COMMAND-NAME.
    *> Lowercase letters, digits, "-" and ":", and not a command that
    *> is already there
    MOVE "Y" TO WS-OK
    MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-SIGNATURE TRAILING))
        TO WS-SIGNATURE-LEN
    IF WS-SIGNATURE = SPACES
        MOVE 0 TO WS-SIGNATURE-LEN
    END-IF
    MOVE 0 TO WS-COUNT
    PERFORM VARYING I FROM 1 BY 1 UNTIL I > WS-SIGNATURE-LEN
        IF NOT (WS-SIGNATURE(I:1) IS ALPHABETIC-LOWER
                OR WS-SIGNATURE(I:1) IS NUMERIC
                OR WS-SIGNATURE(I:1) = "-" OR WS-SIGNATURE(I:1) = ":")
           OR WS-SIGNATURE(I:1) = SPACE
            ADD 1 TO WS-COUNT
        END-IF
    END-PERFORM
    IF WS-SIGNATURE-LEN = 0 OR WS-SIGNATURE-LEN > 64 OR WS-COUNT > 0
       OR WS-SIGNATURE(1:1) IS NOT ALPHABETIC-LOWER
        DISPLAY "   ERROR  [" FUNCTION TRIM(WS-SIGNATURE)
                "] is not a command name: use lowercase letters, digits,"
        DISPLAY "          - and :, starting with a letter."
        DISPLAY " "
        MOVE 1 TO WS-EXIT-CODE
        MOVE "N" TO WS-OK
        EXIT PARAGRAPH
    END-IF
    MOVE "N" TO WS-FOUND
    EVALUATE WS-SIGNATURE
        WHEN "list" WHEN "route:list" WHEN "migrate" WHEN "migrate:fresh"
        WHEN "down" WHEN "up" WHEN "serve" WHEN "test"
        WHEN "make:controller" WHEN "make:model" WHEN "make:migration"
        WHEN "make:job" WHEN "make:command"
        WHEN "queue:work" WHEN "queue:failed" WHEN "queue:retry"
        WHEN "queue:forget" WHEN "queue:flush" WHEN "queue:clear"
        WHEN "queue:restart"
        WHEN "schedule:run" WHEN "schedule:work" WHEN "schedule:list"
            MOVE "Y" TO WS-FOUND
    END-EVALUATE
    IF WS-FOUND = "N"
        CALL "ConsoleRoutes" USING "first" WS-CMD-KIND WS-CMD-NAME
             WS-CMD-PROGRAM WS-CMD-REST
        PERFORM UNTIL WS-CMD-KIND = SPACES
            IF WS-CMD-KIND = "command" AND WS-CMD-NAME = WS-SIGNATURE
                MOVE "Y" TO WS-FOUND
            END-IF
            CALL "ConsoleRoutes" USING "next" WS-CMD-KIND WS-CMD-NAME
                 WS-CMD-PROGRAM WS-CMD-REST
        END-PERFORM
    END-IF
    IF WS-FOUND = "Y"
        DISPLAY "   ERROR  Command [" WS-SIGNATURE(1:WS-SIGNATURE-LEN)
                "] already exists. Choose another with --command=name."
        DISPLAY " "
        MOVE 1 TO WS-EXIT-CODE
        MOVE "N" TO WS-OK
    END-IF.

REGISTER-COMMAND.
    *> command  app:send-emails  SendEmails  Command description
    MOVE "Y" TO WS-OK
    MOVE "routes/console.txt" TO WS-LIST-PATH
    OPEN EXTEND LIST-FILE
    IF WS-FS(1:1) NOT = "0"
        DISPLAY "   ERROR  Could not write routes/console.txt"
                " (file status " WS-FS ")."
        DISPLAY " "
        MOVE 1 TO WS-EXIT-CODE
        MOVE "N" TO WS-OK
        EXIT PARAGRAPH
    END-IF
    MOVE SPACES TO LIST-LINE
    STRING "command   " WS-SIGNATURE(1:WS-SIGNATURE-LEN) "  "
           WS-CLASS(1:WS-CLASS-LEN) "  Command description"
        DELIMITED BY SIZE INTO LIST-LINE
    END-STRING
    WRITE LIST-LINE
    CLOSE LIST-FILE.

*> ---------------------------------------------------------------
*> Names
*> ---------------------------------------------------------------
CHECK-CLASS-NAME.
    *> A controller, model, job or command is a COBOL program, so its
    *> name must be a valid PROGRAM-ID: letters and digits, at most 31
    *> characters
    MOVE "Y" TO WS-OK
    IF WS-CLASS-LEN > 31
       OR WS-CLASS(1:WS-CLASS-LEN) IS NOT PROGRAM-NAME-CHAR
       OR WS-CLASS(1:1) IS NOT ALPHABETIC-UPPER
        DISPLAY "   ERROR  A " FUNCTION TRIM(WS-KIND)
                " name must start with a capital letter, use only"
                " letters and digits,"
        DISPLAY "          and be at most 31 characters long"
                " (it becomes a COBOL PROGRAM-ID)."
        DISPLAY " "
        MOVE 1 TO WS-EXIT-CODE
        MOVE "N" TO WS-OK
    END-IF.

CHECK-PROGRAM-FREE.
    *> COBOL programs share one namespace: a model called View would
    *> collide with the template engine and the build would not link.
    *> The Makefile lists every program in build/programs.txt.
    MOVE "Y" TO WS-OK
    MOVE "build/programs.txt" TO WS-LIST-PATH
    MOVE WS-CLASS TO WS-NEEDLE
    PERFORM IN-LIST
    IF WS-FOUND = "Y"
        DISPLAY "   ERROR  " WS-CLASS(1:WS-CLASS-LEN)
                " is already the name of a program here, and COBOL"
                " programs"
        DISPLAY "          share one namespace. Choose another name."
        DISPLAY " "
        MOVE 1 TO WS-EXIT-CODE
        MOVE "N" TO WS-OK
    END-IF.

CHECK-SCHEMA-NAMES.
    MOVE "Y" TO WS-OK
    *> NEW-<PREFIX>-CREATED-AT is the longest data name a model uses,
    *> and GnuCOBOL allows 63 characters
    IF WS-PREFIX-LEN + 15 > 63
        DISPLAY "   ERROR  " WS-CLASS(1:WS-CLASS-LEN) " is too long once it is"
                " spelled as COBOL data names:"
        DISPLAY "          NEW-" WS-PREFIX(1:WS-PREFIX-LEN)
                "-CREATED-AT passes 63 characters."
        DISPLAY " "
        MOVE 1 TO WS-EXIT-CODE
        MOVE "N" TO WS-OK
        EXIT PARAGRAPH
    END-IF
    *> COPY searches the framework's copybooks first, so a schema
    *> called request.cpy would never be read
    PERFORM VARYING J FROM 1 BY 1 UNTIL J > 2
        MOVE SPACES TO WS-TARGET-PATH
        IF J = 1
            STRING "framework/copybooks/" WS-COPYBOOK(1:WS-COPYBOOK-LEN)
                DELIMITED BY SIZE INTO WS-TARGET-PATH
            END-STRING
        ELSE
            STRING "tests/" WS-COPYBOOK(1:WS-COPYBOOK-LEN)
                DELIMITED BY SIZE INTO WS-TARGET-PATH
            END-STRING
        END-IF
        CALL "CBL_CHECK_FILE_EXIST" USING WS-TARGET-PATH WS-FILE-INFO
        IF RETURN-CODE = 0
            DISPLAY "   ERROR  The schema of a " WS-CLASS(1:WS-CLASS-LEN)
                    " model would be " WS-COPYBOOK(1:WS-COPYBOOK-LEN)
                    ", but"
            DISPLAY "          " FUNCTION TRIM(WS-TARGET-PATH)
                    " has that name. Choose another name."
            DISPLAY " "
            MOVE 1 TO WS-EXIT-CODE
            MOVE "N" TO WS-OK
            EXIT PARAGRAPH
        END-IF
    END-PERFORM
    *> FILE-ID and PROGRAM-ID are COBOL keywords: no File or Program
    *> model. The Makefile lists the reserved words.
    MOVE "build/reserved-words.txt" TO WS-LIST-PATH
    PERFORM VARYING J FROM 1 BY 1 UNTIL J > 4
        MOVE SPACES TO WS-NEEDLE
        STRING WS-PREFIX(1:WS-PREFIX-LEN) DELIMITED BY SIZE
               WS-SUFFIX(J) DELIMITED BY SPACE
            INTO WS-NEEDLE
        END-STRING
        PERFORM IN-LIST
        IF WS-FOUND = "Y"
            DISPLAY "   ERROR  A " WS-CLASS(1:WS-CLASS-LEN)
                    " model would need the data name "
                    FUNCTION TRIM(WS-NEEDLE) ","
            DISPLAY "          which is a COBOL reserved word."
                    " Choose another name."
            DISPLAY " "
            MOVE 1 TO WS-EXIT-CODE
            MOVE "N" TO WS-OK
            EXIT PARAGRAPH
        END-IF
    END-PERFORM.

DERIVE-FROM-CLASS.
    *> BlogPost -> blog_post, as Str::snake does
    MOVE SPACES TO WS-SNAKE
    MOVE 0 TO WS-SNAKE-LEN
    PERFORM VARYING I FROM 1 BY 1 UNTIL I > WS-CLASS-LEN
        IF I > 1 AND WS-CLASS(I:1) IS ALPHABETIC-UPPER
            ADD 1 TO WS-SNAKE-LEN
            MOVE "_" TO WS-SNAKE(WS-SNAKE-LEN:1)
        END-IF
        ADD 1 TO WS-SNAKE-LEN
        MOVE FUNCTION LOWER-CASE(WS-CLASS(I:1)) TO WS-SNAKE(WS-SNAKE-LEN:1)
    END-PERFORM
    *> blog_post -> BLOG-POST, blog_post.cpy
    MOVE SPACES TO WS-PREFIX
    MOVE FUNCTION UPPER-CASE(WS-SNAKE(1:WS-SNAKE-LEN)) TO WS-PREFIX
    INSPECT WS-PREFIX REPLACING ALL "_" BY "-"
    MOVE WS-SNAKE-LEN TO WS-PREFIX-LEN
    MOVE SPACES TO WS-COPYBOOK
    STRING WS-SNAKE(1:WS-SNAKE-LEN) ".cpy" DELIMITED BY SIZE INTO WS-COPYBOOK
    END-STRING
    COMPUTE WS-COPYBOOK-LEN = WS-SNAKE-LEN + 4
    *> blog_post -> blog_posts, create_blog_posts_table
    PERFORM PLURALIZE
    MOVE SPACES TO WS-MIGRATION
    STRING "create_" WS-TABLE(1:WS-TABLE-LEN) "_table"
        DELIMITED BY SIZE INTO WS-MIGRATION
    END-STRING
    MOVE SPACES TO WS-MODEL-PATH WS-SCHEMA-PATH
    STRING "app/Models/" WS-CLASS(1:WS-CLASS-LEN) ".cbl"
        DELIMITED BY SIZE INTO WS-MODEL-PATH
    END-STRING
    STRING "app/Models/" WS-COPYBOOK(1:WS-COPYBOOK-LEN)
        DELIMITED BY SIZE INTO WS-SCHEMA-PATH
    END-STRING.

PLURALIZE.
    *> Plain English rules, from WS-SNAKE into WS-TABLE:
    *> post -> posts, category -> categories, box -> boxes
    MOVE SPACES TO WS-TABLE
    MOVE WS-SNAKE(1:WS-SNAKE-LEN) TO WS-TABLE
    MOVE WS-SNAKE-LEN TO WS-TABLE-LEN
    MOVE WS-SNAKE(WS-SNAKE-LEN:1) TO WS-LAST
    MOVE SPACE TO WS-BEFORE-LAST
    IF WS-SNAKE-LEN > 1
        MOVE WS-SNAKE(WS-SNAKE-LEN - 1:1) TO WS-BEFORE-LAST
    END-IF
    EVALUATE TRUE
        WHEN WS-LAST = "y" AND WS-BEFORE-LAST NOT = SPACE
                           AND WS-BEFORE-LAST IS NOT VOWEL
            MOVE "ies" TO WS-TABLE(WS-TABLE-LEN:3)
            ADD 2 TO WS-TABLE-LEN
        WHEN WS-LAST = "s" OR WS-LAST = "x" OR WS-LAST = "z"
          OR (WS-LAST = "h" AND (WS-BEFORE-LAST = "c" OR WS-BEFORE-LAST = "s"))
            MOVE "es" TO WS-TABLE(WS-TABLE-LEN + 1:2)
            ADD 2 TO WS-TABLE-LEN
        WHEN OTHER
            MOVE "s" TO WS-TABLE(WS-TABLE-LEN + 1:1)
            ADD 1 TO WS-TABLE-LEN
    END-EVALUATE.

SINGULARIZE.
    *> The reverse, from WS-TABLE into WS-SNAKE:
    *> posts -> post, categories -> category, boxes -> box
    MOVE SPACES TO WS-SNAKE WS-END
    MOVE WS-TABLE(1:WS-TABLE-LEN) TO WS-SNAKE
    MOVE WS-TABLE-LEN TO WS-SNAKE-LEN
    *> The last four letters, right-aligned, so short names are safe
    IF WS-TABLE-LEN >= 4
        MOVE WS-TABLE(WS-TABLE-LEN - 3:4) TO WS-END
    ELSE
        MOVE WS-TABLE(1:WS-TABLE-LEN)
            TO WS-END(5 - WS-TABLE-LEN:WS-TABLE-LEN)
    END-IF
    EVALUATE TRUE
        WHEN WS-END(2:3) = "ies" AND WS-END(1:1) NOT = SPACE
            MOVE "y  " TO WS-SNAKE(WS-SNAKE-LEN - 2:3)
            SUBTRACT 2 FROM WS-SNAKE-LEN
        WHEN WS-END = "sses" OR WS-END = "ches" OR WS-END = "shes"
            MOVE SPACES TO WS-SNAKE(WS-SNAKE-LEN - 1:2)
            SUBTRACT 2 FROM WS-SNAKE-LEN
        WHEN (WS-END(2:3) = "xes" OR WS-END(2:3) = "zes")
             AND WS-END(1:1) NOT = SPACE
            MOVE SPACES TO WS-SNAKE(WS-SNAKE-LEN - 1:2)
            SUBTRACT 2 FROM WS-SNAKE-LEN
        WHEN WS-END(4:1) = "s" AND WS-END(3:1) NOT = "s"
                               AND WS-END(3:1) NOT = SPACE
            MOVE SPACE TO WS-SNAKE(WS-SNAKE-LEN:1)
            SUBTRACT 1 FROM WS-SNAKE-LEN
    END-EVALUATE.

STUDLY.
    *> blog_post -> BlogPost, as Str::studly does
    MOVE SPACES TO WS-CLASS
    MOVE 0 TO WS-CLASS-LEN
    MOVE "Y" TO WS-UPPER-NEXT
    PERFORM VARYING I FROM 1 BY 1 UNTIL I > WS-SNAKE-LEN
        IF WS-SNAKE(I:1) = "_"
            MOVE "Y" TO WS-UPPER-NEXT
        ELSE
            ADD 1 TO WS-CLASS-LEN
            IF WS-UPPER-NEXT = "Y"
                MOVE FUNCTION UPPER-CASE(WS-SNAKE(I:1))
                    TO WS-CLASS(WS-CLASS-LEN:1)
                MOVE "N" TO WS-UPPER-NEXT
            ELSE
                MOVE WS-SNAKE(I:1) TO WS-CLASS(WS-CLASS-LEN:1)
            END-IF
        END-IF
    END-PERFORM.

*> ---------------------------------------------------------------
*> Files
*> ---------------------------------------------------------------
WRITE-SCHEMA-IF-MISSING.
    *> Never overwrite a schema: it holds the columns someone added
    MOVE "Y" TO WS-OK
    MOVE "N" TO WS-SCHEMA-CREATED
    CALL "CBL_CHECK_FILE_EXIST" USING WS-SCHEMA-PATH WS-FILE-INFO
    IF RETURN-CODE = 0
        EXIT PARAGRAPH
    END-IF
    MOVE "stubs/migration.stub" TO WS-STUB-PATH
    MOVE WS-SCHEMA-PATH TO WS-TARGET-PATH
    PERFORM RENDER-STUB
    IF WS-OK = "Y"
        MOVE "Y" TO WS-SCHEMA-CREATED
        DISPLAY "   INFO  Schema [" FUNCTION TRIM(WS-SCHEMA-PATH)
                "] created successfully."
    END-IF.

FIND-REGISTRATION.
    MOVE "database/migrations.txt" TO WS-LIST-PATH
    MOVE WS-CLASS TO WS-NEEDLE
    PERFORM IN-LIST
    MOVE WS-FOUND TO WS-REGISTERED.

REGISTER-MIGRATION.
    MOVE "Y" TO WS-OK
    MOVE "database/migrations.txt" TO WS-LIST-PATH
    OPEN EXTEND LIST-FILE
    IF WS-FS(1:1) NOT = "0"
        DISPLAY "   ERROR  Could not write database/migrations.txt"
                " (file status " WS-FS ")."
        DISPLAY " "
        MOVE 1 TO WS-EXIT-CODE
        MOVE "N" TO WS-OK
        EXIT PARAGRAPH
    END-IF
    MOVE WS-CLASS(1:WS-CLASS-LEN) TO LIST-LINE
    WRITE LIST-LINE
    CLOSE LIST-FILE.

IN-LIST.
    *> Is WS-NEEDLE a line of WS-LIST-PATH? Case does not matter:
    *> neither the file system nor a careful reader can tell Post from
    *> post. A missing list (an older build) finds nothing.
    MOVE "N" TO WS-FOUND
    OPEN INPUT LIST-FILE
    IF WS-FS(1:1) NOT = "0"
        EXIT PARAGRAPH
    END-IF
    PERFORM UNTIL EXIT
        READ LIST-FILE
            AT END EXIT PERFORM
        END-READ
        IF FUNCTION UPPER-CASE(FUNCTION TRIM(LIST-LINE))
                = FUNCTION UPPER-CASE(FUNCTION TRIM(WS-NEEDLE))
            MOVE "Y" TO WS-FOUND
            EXIT PERFORM
        END-IF
    END-PERFORM
    CLOSE LIST-FILE.

RENDER-STUB.
    *> Copy WS-STUB-PATH to WS-TARGET-PATH, filling in the placeholders
    MOVE "Y" TO WS-OK
    OPEN INPUT STUB-FILE
    IF WS-FS NOT = "00"
        DISPLAY "   ERROR  " FUNCTION TRIM(WS-STUB-PATH) " is missing."
        DISPLAY " "
        MOVE 1 TO WS-EXIT-CODE
        MOVE "N" TO WS-OK
        EXIT PARAGRAPH
    END-IF
    OPEN OUTPUT TARGET-FILE
    IF WS-FS NOT = "00"
        CLOSE STUB-FILE
        DISPLAY "   ERROR  Could not write " FUNCTION TRIM(WS-TARGET-PATH)
                " (file status " WS-FS ")."
        DISPLAY " "
        MOVE 1 TO WS-EXIT-CODE
        MOVE "N" TO WS-OK
        EXIT PARAGRAPH
    END-IF
    PERFORM UNTIL EXIT
        READ STUB-FILE
            AT END EXIT PERFORM
        END-READ
        MOVE STUB-LINE TO WS-LINE
        PERFORM REPLACE-PLACEHOLDERS
        MOVE WS-LINE TO TARGET-LINE
        WRITE TARGET-LINE
    END-PERFORM
    CLOSE STUB-FILE TARGET-FILE.

REPLACE-PLACEHOLDERS.
    MOVE "{{ class }}" TO WS-TOKEN
    MOVE 11 TO WS-TOKEN-LEN
    MOVE WS-CLASS TO WS-VALUE
    MOVE WS-CLASS-LEN TO WS-VALUE-LEN
    PERFORM REPLACE-PLACEHOLDER
    MOVE "{{ prefix }}" TO WS-TOKEN
    MOVE 12 TO WS-TOKEN-LEN
    MOVE WS-PREFIX TO WS-VALUE
    MOVE WS-PREFIX-LEN TO WS-VALUE-LEN
    PERFORM REPLACE-PLACEHOLDER
    MOVE "{{ table }}" TO WS-TOKEN
    MOVE 11 TO WS-TOKEN-LEN
    MOVE WS-TABLE TO WS-VALUE
    MOVE WS-TABLE-LEN TO WS-VALUE-LEN
    PERFORM REPLACE-PLACEHOLDER
    MOVE "{{ copybook }}" TO WS-TOKEN
    MOVE 14 TO WS-TOKEN-LEN
    MOVE WS-COPYBOOK TO WS-VALUE
    MOVE WS-COPYBOOK-LEN TO WS-VALUE-LEN
    PERFORM REPLACE-PLACEHOLDER
    MOVE "{{ snake }}" TO WS-TOKEN
    MOVE 11 TO WS-TOKEN-LEN
    MOVE WS-SNAKE TO WS-VALUE
    MOVE WS-SNAKE-LEN TO WS-VALUE-LEN
    PERFORM REPLACE-PLACEHOLDER
    MOVE "{{ command }}" TO WS-TOKEN
    MOVE 13 TO WS-TOKEN-LEN
    MOVE WS-SIGNATURE TO WS-VALUE
    MOVE WS-SIGNATURE-LEN TO WS-VALUE-LEN
    PERFORM REPLACE-PLACEHOLDER.

REPLACE-PLACEHOLDER.
    *> Swap every WS-TOKEN in WS-LINE for WS-VALUE. A name that was
    *> not derived (a controller has no table) leaves its token alone.
    IF WS-VALUE-LEN = 0
        EXIT PARAGRAPH
    END-IF
    PERFORM UNTIL EXIT
        MOVE 0 TO WS-BEFORE
        INSPECT WS-LINE TALLYING WS-BEFORE
            FOR CHARACTERS BEFORE INITIAL WS-TOKEN(1:WS-TOKEN-LEN)
        IF WS-BEFORE >= LENGTH OF WS-LINE
           OR WS-BEFORE + WS-VALUE-LEN > LENGTH OF WS-LINE
            EXIT PERFORM
        END-IF
        MOVE SPACES TO WS-NEW-LINE
        IF WS-BEFORE > 0
            MOVE WS-LINE(1:WS-BEFORE) TO WS-NEW-LINE(1:WS-BEFORE)
        END-IF
        MOVE WS-VALUE(1:WS-VALUE-LEN)
            TO WS-NEW-LINE(WS-BEFORE + 1:WS-VALUE-LEN)
        IF WS-BEFORE + WS-TOKEN-LEN < LENGTH OF WS-LINE
           AND WS-BEFORE + WS-VALUE-LEN < LENGTH OF WS-NEW-LINE
            MOVE WS-LINE(WS-BEFORE + WS-TOKEN-LEN + 1:)
                TO WS-NEW-LINE(WS-BEFORE + WS-VALUE-LEN + 1:)
        END-IF
        MOVE WS-NEW-LINE TO WS-LINE
    END-PERFORM.

*> ---------------------------------------------------------------
*> Messages shared by the make: commands
*> ---------------------------------------------------------------
MISSING-NAME.
    DISPLAY "   ERROR  Not enough arguments (missing: ""name"")."
    DISPLAY " "
    MOVE 1 TO WS-EXIT-CODE.

BAD-ARGUMENT.
    IF WS-BAD-ARG(1:1) = "-"
        DISPLAY "   ERROR  The """ FUNCTION TRIM(WS-BAD-ARG)
                """ option does not exist."
    ELSE
        DISPLAY "   ERROR  Too many arguments, expected only a name."
    END-IF
    DISPLAY " "
    MOVE 1 TO WS-EXIT-CODE.

SERVE.
    MOVE "8000" TO WS-PORT
    IF WS-ARG(1:7) = "--port="
        MOVE FUNCTION TRIM(WS-ARG(8:)) TO WS-PORT
        MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-PORT TRAILING))
            TO WS-PORT-LEN
        IF WS-PORT-LEN = 0 OR WS-PORT-LEN > 5
            MOVE "x" TO WS-PORT
            MOVE 1 TO WS-PORT-LEN
        END-IF
        IF WS-PORT(1:WS-PORT-LEN) IS NOT NUMERIC
            DISPLAY "   ERROR  --port must be a number."
            MOVE 1 TO WS-EXIT-CODE
            EXIT PARAGRAPH
        END-IF
    END-IF
    MOVE SPACES TO WS-SYSTEM-COMMAND
    STRING "python3 bootstrap/serve.py " WS-PORT
        DELIMITED BY SIZE INTO WS-SYSTEM-COMMAND
    END-STRING
    CALL "SYSTEM" USING WS-SYSTEM-COMMAND
    IF RETURN-CODE NOT = 0
        MOVE 1 TO WS-EXIT-CODE
    END-IF.
END PROGRAM Artisan.
