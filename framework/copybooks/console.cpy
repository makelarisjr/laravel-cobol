*> ---------------------------------------------------------------
*> CONSOLE-INPUT: an artisan command line, as Symfony's console
*> reads it (framework/Console.cbl):
*>     ./artisan queue:work database --queue=high,default --once
*> CI-COMMAND is "queue:work", "database" is argument 1, and the
*> options are queue ("high,default") and once (no value). -q and
*> -v stand for --quiet and --verbose.
*> ---------------------------------------------------------------
01 CONSOLE-INPUT.
    05 CI-COMMAND               PIC X(64).
    05 CI-ARGUMENT-COUNT        PIC 9(4) COMP.
    05 CI-ARGUMENT              PIC X(256) OCCURS 8 TIMES.
    05 CI-OPTION-COUNT          PIC 9(4) COMP.
    05 CI-OPTION OCCURS 16 TIMES.
        10 CI-OPTION-NAME       PIC X(32).
        10 CI-OPTION-VALUE      PIC X(256).
    *> Why the command line can't be used: too many arguments, or one
    *> too long. The command should say so and stop.
    05 CI-ERROR                 PIC X(160).
