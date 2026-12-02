*> ===============================================================
*> Hash.cbl: Laravel's Hash facade, with the argon2id driver.
*>   HashMake    Hash::make($password): a 128-byte field holding
*>               "$argon2id$v=19$m=65536,t=4,p=1$<salt>$<hash>"
*>   HashCheck   Hash::check($password, $hash): "Y" or "N"
*>
*> COBOL has no crypto, and writing it by hand would be a mistake,
*> so these call libsodium's Argon2id, a C library, straight from
*> COBOL. The strings are the ones PHP's password_hash() makes with
*> PASSWORD_ARGON2ID, so PHP's password_verify() accepts them too.
*>
*> The cost comes from ARGON_MEMORY (KiB, default 65536) and
*> ARGON_TIME (passes, default 4), Laravel's own defaults. Each
*> hash records its cost, so changing them only affects new hashes.
*> The tests turn both down, as Laravel's phpunit.xml does for bcrypt.
*> ===============================================================

IDENTIFICATION DIVISION.
PROGRAM-ID. HashMake.
ENVIRONMENT DIVISION.
CONFIGURATION SECTION.
SPECIAL-NAMES.
    *> Link the C function in, rather than look it up by name at
    *> run time as COBOL CALLs normally are
    CALL-CONVENTION 8 IS STATIC-LINK.
DATA DIVISION.
WORKING-STORAGE SECTION.
01 WS-OUT                       PIC X(128).
01 WS-PASSWORD-LEN              USAGE BINARY-DOUBLE UNSIGNED.
01 WS-OPSLIMIT                  USAGE BINARY-DOUBLE UNSIGNED.
01 WS-MEMLIMIT                  USAGE BINARY-DOUBLE UNSIGNED.
*> crypto_pwhash_ALG_ARGON2ID13
01 WS-ALGORITHM                 USAGE BINARY-LONG VALUE 2.
01 WS-RESULT                    USAGE BINARY-LONG.
LINKAGE SECTION.
01 L-PASSWORD                   PIC X ANY LENGTH.
01 L-HASH                       PIC X(128).
PROCEDURE DIVISION USING L-PASSWORD L-HASH.
    MOVE SPACES TO L-HASH
    CALL "HashInit"
    IF RETURN-CODE NOT = 0
        GOBACK
    END-IF
    CALL "HashCost" USING WS-OPSLIMIT WS-MEMLIMIT
    *> Form input arrives trimmed, so a password ends at its last
    *> non-blank character
    MOVE FUNCTION LENGTH(FUNCTION TRIM(L-PASSWORD TRAILING))
        TO WS-PASSWORD-LEN
    MOVE LOW-VALUES TO WS-OUT
    CALL STATIC-LINK "crypto_pwhash_str_alg" USING
        BY REFERENCE WS-OUT
        BY REFERENCE L-PASSWORD
        BY VALUE WS-PASSWORD-LEN WS-OPSLIMIT WS-MEMLIMIT WS-ALGORITHM
        RETURNING WS-RESULT
    IF WS-RESULT NOT = 0
        *> Out of memory: never store a half-made hash
        MOVE 1 TO RETURN-CODE
        GOBACK
    END-IF
    *> A C string: the bytes after its terminating NUL become spaces
    INSPECT WS-OUT REPLACING ALL LOW-VALUE BY SPACE
    MOVE WS-OUT TO L-HASH
    MOVE 0 TO RETURN-CODE
    GOBACK.
END PROGRAM HashMake.


IDENTIFICATION DIVISION.
PROGRAM-ID. HashCheck.
ENVIRONMENT DIVISION.
CONFIGURATION SECTION.
SPECIAL-NAMES.
    CALL-CONVENTION 8 IS STATIC-LINK.
DATA DIVISION.
WORKING-STORAGE SECTION.
*> The hash as a C string: 128 bytes and a NUL
01 WS-HASH                      PIC X(129).
01 WS-HASH-LEN                  PIC 9(4) COMP.
01 WS-PASSWORD-LEN              USAGE BINARY-DOUBLE UNSIGNED.
01 WS-RESULT                    USAGE BINARY-LONG.
LINKAGE SECTION.
01 L-PASSWORD                   PIC X ANY LENGTH.
01 L-HASH                       PIC X ANY LENGTH.
01 L-MATCHES                    PIC X.
PROCEDURE DIVISION USING L-PASSWORD L-HASH L-MATCHES.
    MOVE "N" TO L-MATCHES
    MOVE 0 TO RETURN-CODE
    CALL "HashInit"
    IF RETURN-CODE NOT = 0
        GOBACK
    END-IF
    MOVE FUNCTION LENGTH(FUNCTION TRIM(L-HASH TRAILING)) TO WS-HASH-LEN
    IF WS-HASH-LEN = 0 OR WS-HASH-LEN > 128
        GOBACK
    END-IF
    MOVE LOW-VALUES TO WS-HASH
    MOVE L-HASH(1:WS-HASH-LEN) TO WS-HASH(1:WS-HASH-LEN)
    MOVE FUNCTION LENGTH(FUNCTION TRIM(L-PASSWORD TRAILING))
        TO WS-PASSWORD-LEN
    *> libsodium compares in constant time
    CALL STATIC-LINK "crypto_pwhash_str_verify" USING
        BY REFERENCE WS-HASH
        BY REFERENCE L-PASSWORD
        BY VALUE WS-PASSWORD-LEN
        RETURNING WS-RESULT
    IF WS-RESULT = 0
        MOVE "Y" TO L-MATCHES
    END-IF
    GOBACK.
END PROGRAM HashCheck.


IDENTIFICATION DIVISION.
PROGRAM-ID. HashInit.
ENVIRONMENT DIVISION.
CONFIGURATION SECTION.
SPECIAL-NAMES.
    CALL-CONVENTION 8 IS STATIC-LINK.
DATA DIVISION.
WORKING-STORAGE SECTION.
01 WS-READY                     PIC X VALUE "N".
01 WS-RESULT                    USAGE BINARY-LONG.
PROCEDURE DIVISION.
    *> sodium_init() once per process: 0 the first time, 1 after
    IF WS-READY = "N"
        CALL STATIC-LINK "sodium_init" RETURNING WS-RESULT
        IF WS-RESULT < 0
            MOVE 1 TO RETURN-CODE
            GOBACK
        END-IF
        MOVE "Y" TO WS-READY
    END-IF
    MOVE 0 TO RETURN-CODE
    GOBACK.
END PROGRAM HashInit.


IDENTIFICATION DIVISION.
PROGRAM-ID. HashCost.
DATA DIVISION.
WORKING-STORAGE SECTION.
01 WS-ENV-VALUE                 PIC X(256).
01 WS-NUMBER                    PIC 9(9).
LINKAGE SECTION.
01 L-OPSLIMIT                   USAGE BINARY-DOUBLE UNSIGNED.
01 L-MEMLIMIT                   USAGE BINARY-DOUBLE UNSIGNED.
PROCEDURE DIVISION USING L-OPSLIMIT L-MEMLIMIT.
    *> config/hashing.php: 'argon' => ['memory' => 65536, 'time' => 4]
    MOVE 4 TO L-OPSLIMIT
    CALL "Env" USING "ARGON_TIME" "4" WS-ENV-VALUE
    PERFORM READ-NUMBER
    IF WS-NUMBER >= 1 AND WS-NUMBER <= 100
        MOVE WS-NUMBER TO L-OPSLIMIT
    END-IF
    *> KiB, as in Laravel and PHP; libsodium wants bytes, at least 8 KiB
    MOVE 67108864 TO L-MEMLIMIT
    CALL "Env" USING "ARGON_MEMORY" "65536" WS-ENV-VALUE
    PERFORM READ-NUMBER
    IF WS-NUMBER >= 8 AND WS-NUMBER <= 4194304
        COMPUTE L-MEMLIMIT = WS-NUMBER * 1024
    END-IF
    GOBACK.

READ-NUMBER.
    MOVE 0 TO WS-NUMBER
    IF FUNCTION TEST-NUMVAL(WS-ENV-VALUE) = 0
        IF FUNCTION NUMVAL(WS-ENV-VALUE) >= 0
           AND FUNCTION NUMVAL(WS-ENV-VALUE) < 1000000000
            MOVE FUNCTION NUMVAL(WS-ENV-VALUE) TO WS-NUMBER
        END-IF
    END-IF.
END PROGRAM HashCost.
