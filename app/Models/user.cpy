*> ---------------------------------------------------------------
*> The users "table": one fixed-width record per row.
*> These sizes are the real column limits. Keep the validation rules
*> in UserController (max:40, max:80, max:200) in step with them.
*> Changing this layout needs ./artisan migrate:fresh.
*> ---------------------------------------------------------------
01 USER-RECORD.
    05 USER-ID                  PIC 9(9).
    05 USER-NAME                PIC X(40).
    05 USER-EMAIL               PIC X(80).
    *> The Argon2id hash (framework/Hash.cbl), never the password.
    *> Blank for a user made on the users page: they cannot log in.
    05 USER-PASSWORD            PIC X(128).
    *> member | editor | admin
    05 USER-ROLE                PIC X(10).
    *> "1" subscribed, "0" not
    05 USER-NEWSLETTER          PIC X.
    05 USER-BIO                 PIC X(200).
    05 USER-CREATED-AT          PIC X(19).
    05 USER-UPDATED-AT          PIC X(19).
