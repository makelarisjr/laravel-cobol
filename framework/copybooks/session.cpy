*> ---------------------------------------------------------------
*> SESSION-STORE: the session of the request being handled.
*> EXTERNAL makes it a single shared copy, like the session()
*> helper: StartSession loads it, SessionGet/Put/Flash use it, and
*> StartSession saves it when the response goes out.
*> ---------------------------------------------------------------
01 SESSION-STORE EXTERNAL.
    05 SS-ID                    PIC X(40).
    *> "Y" between loading and saving
    05 SS-ACTIVE                PIC X.
    *> "Y" if a value could not be stored: saving then fails loudly
    05 SS-FULL                  PIC X.
    05 SS-COUNT                 PIC 9(4) COMP.
    05 SS-ENTRIES.
        10 SS-ENTRY OCCURS 96 TIMES.
            15 SS-KEY           PIC X(48).
            *> P: kept until forgotten
            *> N: flashed during this request, for the next one
            *> O: flashed by the last request, dropped after this one
            15 SS-KIND          PIC X.
            15 SS-VAL           PIC X(256).
