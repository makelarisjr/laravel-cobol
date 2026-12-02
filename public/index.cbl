*> ===============================================================
*> public/index.cbl: the front controller, built as public/index.cgi.
*> The web server runs it once per request (CGI): the request comes
*> in through environment variables and standard input, and the
*> response goes out on standard output.
*> ===============================================================
IDENTIFICATION DIVISION.
PROGRAM-ID. FrontController.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "request.cpy".
COPY "response.cpy".
01 WS-FILE-INFO                 PIC X(16).
PROCEDURE DIVISION.
    *> Apache and lighttpd start a CGI program in its own directory,
    *> public/. The rest of the app is one level up, as Laravel's
    *> public/index.php finds it with __DIR__.'/../'.
    CALL "CBL_CHECK_FILE_EXIST" USING "routes/web.txt" WS-FILE-INFO
    IF RETURN-CODE NOT = 0
        CALL "CBL_CHANGE_DIR" USING ".."
    END-IF
    CALL "CaptureRequest" USING HTTP-REQUEST
    CALL "Kernel" USING HTTP-REQUEST HTTP-RESPONSE
    CALL "SendResponse" USING HTTP-RESPONSE
    MOVE 0 TO RETURN-CODE
    STOP RUN.
END PROGRAM FrontController.
