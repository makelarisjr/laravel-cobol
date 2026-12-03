*> ---------------------------------------------------------------
*> VALIDATION: rules in, errors out.
*>   CALL "Rule" USING VALIDATION "email" "required|email|max:80"
*>   CALL "ValidateRequest" USING HTTP-REQUEST VALIDATION
*>   (then, if VAL-ERROR-COUNT > 0, CALL "FailedValidation")
*> ---------------------------------------------------------------
01 VALIDATION.
    05 VAL-RULE-COUNT           PIC 9(4) COMP.
    05 VAL-RULE OCCURS 16 TIMES.
        10 VAL-FIELD            PIC X(32).
        10 VAL-RULES            PIC X(256).
    05 VAL-ERROR-COUNT          PIC 9(4) COMP.
    05 VAL-ERROR OCCURS 16 TIMES.
        10 VAL-ERROR-FIELD      PIC X(32).
        10 VAL-ERROR-MSG        PIC X(160).
