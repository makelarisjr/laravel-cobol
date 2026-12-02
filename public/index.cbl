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
PROCEDURE DIVISION.
    CALL "CaptureRequest" USING HTTP-REQUEST
    CALL "Kernel" USING HTTP-REQUEST HTTP-RESPONSE
    CALL "SendResponse" USING HTTP-RESPONSE
    MOVE 0 TO RETURN-CODE
    STOP RUN.
END PROGRAM FrontController.
