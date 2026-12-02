*> ===============================================================
*> DashboardController: an invokable controller (no @action in the
*> route), Breeze's Route::view('/dashboard', 'dashboard').
*>   GET /dashboard    the page after login (auth middleware)
*> ===============================================================
IDENTIFICATION DIVISION.
PROGRAM-ID. DashboardController.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "viewdata.cpy".
LINKAGE SECTION.
COPY "request.cpy".
COPY "response.cpy".
PROCEDURE DIVISION USING HTTP-REQUEST HTTP-RESPONSE.
    INITIALIZE VIEW-DATA
    CALL "View" USING "dashboard" VIEW-DATA HTTP-RESPONSE
    GOBACK.
END PROGRAM DashboardController.
