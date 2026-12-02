*> ---------------------------------------------------------------
*> MODEL-CALL: the one interface every model program answers.
*>   MC-OP     find | where | exists | create | update | delete
*>             | first | next | close | migrate | fresh
*>             | get (MC-FIELD of the row in MC-RECORD -> MC-VALUE;
*>               only the User model has it, for auth()->user())
*>   MC-FIELD  column for where/exists, e.g. "email"
*>   MC-VALUE  the value to look up (or the id for find/delete)
*>   MC-ID     the primary key of the row found, as text
*>   MC-RECORD the row, as the model's own copybook lays it out
*> ---------------------------------------------------------------
01 MODEL-CALL.
    05 MC-OP                    PIC X(16).
    05 MC-FIELD                 PIC X(32).
    05 MC-VALUE                 PIC X(256).
    05 MC-FOUND                 PIC X.
        88 MC-WAS-FOUND         VALUE "Y".
    05 MC-ID                    PIC X(32).
    05 MC-ERROR                 PIC X(160).
    05 MC-RECORD                PIC X(1024).
