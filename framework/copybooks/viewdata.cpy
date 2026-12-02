*> ---------------------------------------------------------------
*> VIEW-DATA: the variables passed to a view, view('x', [...]).
*> Fill it with CALL "ViewSet" USING VIEW-DATA "key" value.
*> Templates read "user.name" as {{ $user->name }}.
*> ---------------------------------------------------------------
01 VIEW-DATA.
    05 VD-COUNT                 PIC 9(4) COMP.
    05 VD-ENTRY OCCURS 48 TIMES.
        10 VD-KEY               PIC X(48).
        10 VD-LEN               PIC 9(8) COMP.
        10 VD-VAL               PIC X(16384).
