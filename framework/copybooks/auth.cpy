*> ---------------------------------------------------------------
*> AUTH-STATE: who is logged in, for the request being handled.
*> EXTERNAL, like SESSION-STORE: one shared copy. The Kernel forgets
*> it when a request starts; AuthCheck looks the user up the first
*> time anything asks (Laravel's SessionGuard does the same).
*> ---------------------------------------------------------------
01 AUTH-STATE EXTERNAL.
    *> "Y" once this request has looked
    05 AUTH-RESOLVED            PIC X.
    *> The user's id, or spaces for a guest
    05 AUTH-ID                  PIC X(32).
    *> Their row, as the User model lays it out
    05 AUTH-RECORD              PIC X(1024).
