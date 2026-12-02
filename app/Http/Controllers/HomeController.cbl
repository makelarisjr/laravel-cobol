*> ===============================================================
*> HomeController
*>   GET /    index: the welcome page
*> ===============================================================
IDENTIFICATION DIVISION.
PROGRAM-ID. HomeController.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "viewdata.cpy".
LINKAGE SECTION.
COPY "request.cpy".
COPY "response.cpy".
PROCEDURE DIVISION USING HTTP-REQUEST HTTP-RESPONSE.
    INITIALIZE VIEW-DATA
    EVALUATE REQ-ACTION
        WHEN "index"
            CALL "View" USING "welcome" VIEW-DATA HTTP-RESPONSE
        WHEN OTHER
            CALL "Abort" USING HTTP-RESPONSE "500"
                "Method HomeController does not have that action."
    END-EVALUATE
    GOBACK.
END PROGRAM HomeController.
