*> ---------------------------------------------------------------
*> personal_access_tokens: Sanctum's table, one row per API token.
*> Changing this layout needs ./artisan migrate:fresh.
*> ---------------------------------------------------------------
01 TOKEN-RECORD.
    05 TOKEN-ID                 PIC 9(9).
    *> tokenable_id: the user the token logs in as
    05 TOKEN-USER-ID            PIC 9(9).
    *> The name it was made with, usually the device: "Ada's phone"
    05 TOKEN-NAME               PIC X(64).
    *> The token column: SHA-256 of the secret, as 64 hex digits.
    *> Never the secret itself.
    05 TOKEN-HASH               PIC X(64).
    *> Unix times, from Clock (0: never used)
    05 TOKEN-LAST-USED-AT       PIC 9(12).
    05 TOKEN-CREATED-AT         PIC 9(12).
