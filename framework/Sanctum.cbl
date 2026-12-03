*> ===============================================================
*> Sanctum.cbl: Laravel Sanctum's API tokens.
*>   CreateToken          $user->createToken($name)->plainTextToken
*>   SanctumAuthenticate  the sanctum guard: who does this request's
*>                        "Authorization: Bearer <token>" belong to?
*>   TokenHash            hash('sha256', $secret), as 64 hex digits
*>
*> A token is "<id>|<secret>": the row's id, then 40 random hex
*> digits. Only the SHA-256 of the secret is stored (in
*> personal_access_tokens, PersonalAccessToken.cbl), so a copy of
*> the database does not hand out working tokens. The client is
*> shown the token once, when it is made.
*>
*> SANCTUM_EXPIRATION, in minutes, makes every token stop working
*> that long after it was made (config/sanctum.php's expiration).
*> Unset, or 0, they last until deleted, as in Laravel.
*> ===============================================================

IDENTIFICATION DIVISION.
PROGRAM-ID. CreateToken.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "model.cpy".
COPY "personal_access_token.cpy".
01 WS-USER-ID                   PIC X(32).
01 WS-USER-ID-LEN               PIC 9(4) COMP.
01 WS-SECRET                    PIC X(40).
01 WS-HASH                      PIC X(64).
LINKAGE SECTION.
01 L-USER-ID                    PIC X ANY LENGTH.
01 L-NAME                       PIC X ANY LENGTH.
01 L-TOKEN                      PIC X ANY LENGTH.
PROCEDURE DIVISION USING L-USER-ID L-NAME L-TOKEN.
    *> RETURN-CODE 0: L-TOKEN is "<id>|<secret>". 1: no token was
    *> made (L-TOKEN is spaces).
    MOVE SPACES TO L-TOKEN
    MOVE 0 TO WS-USER-ID-LEN
    MOVE FUNCTION TRIM(L-USER-ID) TO WS-USER-ID
    IF WS-USER-ID NOT = SPACES
        MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-USER-ID TRAILING))
            TO WS-USER-ID-LEN
    END-IF
    IF WS-USER-ID-LEN = 0 OR WS-USER-ID-LEN > 9
        MOVE 1 TO RETURN-CODE
        GOBACK
    END-IF
    IF WS-USER-ID(1:WS-USER-ID-LEN) IS NOT NUMERIC
        MOVE 1 TO RETURN-CODE
        GOBACK
    END-IF
    CALL "RandomHex" USING WS-SECRET
    IF RETURN-CODE NOT = 0
        MOVE 1 TO RETURN-CODE
        GOBACK
    END-IF
    CALL "TokenHash" USING WS-SECRET WS-HASH
    IF RETURN-CODE NOT = 0
        MOVE 1 TO RETURN-CODE
        GOBACK
    END-IF
    INITIALIZE TOKEN-RECORD
    MOVE WS-USER-ID(1:WS-USER-ID-LEN) TO TOKEN-USER-ID
    MOVE L-NAME TO TOKEN-NAME
    MOVE WS-HASH TO TOKEN-HASH
    INITIALIZE MODEL-CALL
    MOVE "create" TO MC-OP
    MOVE TOKEN-RECORD TO MC-RECORD
    CALL "PersonalAccessToken" USING MODEL-CALL
    IF MC-ERROR NOT = SPACES OR NOT MC-WAS-FOUND
        MOVE 1 TO RETURN-CODE
        GOBACK
    END-IF
    STRING FUNCTION TRIM(MC-ID) "|" WS-SECRET
        DELIMITED BY SIZE INTO L-TOKEN
    END-STRING
    MOVE 0 TO RETURN-CODE
    GOBACK.
END PROGRAM CreateToken.


IDENTIFICATION DIVISION.
PROGRAM-ID. SanctumAuthenticate.
ENVIRONMENT DIVISION.
CONFIGURATION SECTION.
SPECIAL-NAMES.
    CALL-CONVENTION 8 IS STATIC-LINK.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "auth.cpy".
COPY "model.cpy".
COPY "personal_access_token.cpy".
01 WS-BEARER                    PIC X(512).
01 WS-ID                        PIC X(512).
01 WS-SECRET                    PIC X(512).
01 WS-ID-LEN                    PIC 9(4) COMP.
01 WS-HASH                      PIC X(64).
01 WS-TOKEN-ID                  PIC X(32).
01 WS-EXPIRATION-TEXT           PIC X(256).
01 WS-EXPIRATION                PIC 9(9).
01 WS-NOW                       PIC 9(12).
01 WS-HASH-LEN                  USAGE BINARY-DOUBLE UNSIGNED VALUE 64.
01 WS-DIFFERENT                 USAGE BINARY-LONG.
LINKAGE SECTION.
COPY "request.cpy".
01 L-RESULT                     PIC X.
01 L-ERROR                      PIC X ANY LENGTH.
PROCEDURE DIVISION USING HTTP-REQUEST L-RESULT L-ERROR.
    *> L-RESULT "Y": the token is good, and the request is now logged
    *> in as its user (AuthCheck, AuthId, AuthUser) until it ends.
    *> "N": no token, or not one of ours. L-ERROR is spaces unless
    *> the tokens could not be checked at all.
    MOVE "N" TO L-RESULT
    MOVE SPACES TO L-ERROR
    PERFORM READ-EXPIRATION
    IF L-ERROR NOT = SPACES
        GOBACK
    END-IF
    CALL "RequestBearerToken" USING HTTP-REQUEST WS-BEARER
    IF WS-BEARER = SPACES
        GOBACK
    END-IF
    *> "<id>|<secret>": the id all digits, the secret not empty.
    *> Sanctum also looks up a token with no id by its hash; here
    *> every token has one.
    MOVE SPACES TO WS-ID WS-SECRET
    UNSTRING WS-BEARER DELIMITED BY "|"
        INTO WS-ID COUNT IN WS-ID-LEN
    END-UNSTRING
    IF WS-ID-LEN = 0 OR WS-ID-LEN > 9 OR WS-ID-LEN >= LENGTH OF WS-BEARER
        GOBACK
    END-IF
    IF WS-BEARER(WS-ID-LEN + 1:1) NOT = "|"
       OR WS-ID(1:WS-ID-LEN) IS NOT NUMERIC
        GOBACK
    END-IF
    MOVE WS-BEARER(WS-ID-LEN + 2:) TO WS-SECRET
    IF WS-SECRET = SPACES
        GOBACK
    END-IF
    INITIALIZE MODEL-CALL
    MOVE "find" TO MC-OP
    MOVE WS-ID(1:WS-ID-LEN) TO MC-VALUE
    CALL "PersonalAccessToken" USING MODEL-CALL
    IF MC-ERROR NOT = SPACES
        MOVE MC-ERROR TO L-ERROR
        GOBACK
    END-IF
    IF NOT MC-WAS-FOUND
        GOBACK
    END-IF
    MOVE MC-RECORD TO TOKEN-RECORD
    MOVE MC-ID TO WS-TOKEN-ID
    *> hash_equals: libsodium compares every byte, however early
    *> the first difference is
    CALL "TokenHash" USING WS-SECRET WS-HASH
    IF RETURN-CODE NOT = 0
        MOVE "Could not hash the API token (libsodium)." TO L-ERROR
        GOBACK
    END-IF
    CALL STATIC-LINK "sodium_memcmp" USING
        BY REFERENCE WS-HASH
        BY REFERENCE TOKEN-HASH
        BY VALUE WS-HASH-LEN
        RETURNING WS-DIFFERENT
    IF WS-DIFFERENT NOT = 0
        GOBACK
    END-IF
    *> Expired: made SANCTUM_EXPIRATION minutes ago or more
    IF WS-EXPIRATION > 0
        CALL "Clock" USING "now" WS-NOW
        IF WS-NOW >= TOKEN-CREATED-AT + WS-EXPIRATION * 60
            GOBACK
        END-IF
    END-IF
    *> The token's user, who may have been deleted since
    INITIALIZE MODEL-CALL
    MOVE "find" TO MC-OP
    MOVE TOKEN-USER-ID TO MC-VALUE
    CALL "AuthProvider" USING MODEL-CALL
    IF MC-ERROR NOT = SPACES
        MOVE MC-ERROR TO L-ERROR
        GOBACK
    END-IF
    IF NOT MC-WAS-FOUND
        GOBACK
    END-IF
    MOVE "Y" TO AUTH-RESOLVED
    MOVE MC-ID TO AUTH-ID
    MOVE MC-RECORD TO AUTH-RECORD
    MOVE WS-TOKEN-ID TO AUTH-TOKEN-ID
    MOVE "Y" TO L-RESULT
    *> last_used_at. A token that cannot be touched still works.
    INITIALIZE MODEL-CALL
    MOVE "touch" TO MC-OP
    MOVE WS-TOKEN-ID TO MC-VALUE
    CALL "PersonalAccessToken" USING MODEL-CALL
    GOBACK.

READ-EXPIRATION.
    MOVE 0 TO WS-EXPIRATION
    CALL "Env" USING "SANCTUM_EXPIRATION" " " WS-EXPIRATION-TEXT
    IF WS-EXPIRATION-TEXT = SPACES
        EXIT PARAGRAPH
    END-IF
    *> A typo must not quietly make tokens last for ever
    IF FUNCTION TEST-NUMVAL(WS-EXPIRATION-TEXT) NOT = 0
        MOVE "SANCTUM_EXPIRATION must be a whole number of minutes."
            TO L-ERROR
        EXIT PARAGRAPH
    END-IF
    IF FUNCTION NUMVAL(WS-EXPIRATION-TEXT) < 0
       OR FUNCTION NUMVAL(WS-EXPIRATION-TEXT) > 999999999
       OR FUNCTION NUMVAL(WS-EXPIRATION-TEXT)
          NOT = FUNCTION INTEGER(FUNCTION NUMVAL(WS-EXPIRATION-TEXT))
        MOVE "SANCTUM_EXPIRATION must be a whole number of minutes."
            TO L-ERROR
        EXIT PARAGRAPH
    END-IF
    COMPUTE WS-EXPIRATION = FUNCTION NUMVAL(WS-EXPIRATION-TEXT).
END PROGRAM SanctumAuthenticate.


IDENTIFICATION DIVISION.
PROGRAM-ID. TokenHash.
ENVIRONMENT DIVISION.
CONFIGURATION SECTION.
SPECIAL-NAMES.
    CALL-CONVENTION 8 IS STATIC-LINK.
DATA DIVISION.
WORKING-STORAGE SECTION.
01 WS-DIGEST                    PIC X(32).
01 WS-HEX                       PIC X(65).
01 WS-LEN                       USAGE BINARY-DOUBLE UNSIGNED.
01 WS-DIGEST-LEN                USAGE BINARY-DOUBLE UNSIGNED VALUE 32.
01 WS-HEX-LEN                   USAGE BINARY-DOUBLE UNSIGNED VALUE 65.
01 WS-RESULT                    USAGE BINARY-LONG.
01 WS-HEX-POINTER               USAGE POINTER.
LINKAGE SECTION.
01 L-SECRET                     PIC X ANY LENGTH.
01 L-HASH                       PIC X(64).
PROCEDURE DIVISION USING L-SECRET L-HASH.
    *> The secret ends at its last non-blank character
    MOVE SPACES TO L-HASH
    CALL "HashInit"
    IF RETURN-CODE NOT = 0
        GOBACK
    END-IF
    MOVE 0 TO WS-LEN
    IF L-SECRET NOT = SPACES
        MOVE FUNCTION LENGTH(FUNCTION TRIM(L-SECRET TRAILING)) TO WS-LEN
    END-IF
    CALL STATIC-LINK "crypto_hash_sha256" USING
        BY REFERENCE WS-DIGEST
        BY REFERENCE L-SECRET
        BY VALUE WS-LEN
        RETURNING WS-RESULT
    IF WS-RESULT NOT = 0
        MOVE 1 TO RETURN-CODE
        GOBACK
    END-IF
    *> Lowercase hex, and a NUL after it (the 65th byte)
    CALL STATIC-LINK "sodium_bin2hex" USING
        BY REFERENCE WS-HEX
        BY VALUE WS-HEX-LEN
        BY REFERENCE WS-DIGEST
        BY VALUE WS-DIGEST-LEN
        RETURNING WS-HEX-POINTER
    MOVE WS-HEX(1:64) TO L-HASH
    MOVE 0 TO RETURN-CODE
    GOBACK.
END PROGRAM TokenHash.
