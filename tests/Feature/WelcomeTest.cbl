*> ===============================================================
*> WelcomeTest: routing, the welcome page, middleware, error pages.
*> ===============================================================
IDENTIFICATION DIVISION.
PROGRAM-ID. WelcomeTest.
DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "response.cpy".
PROCEDURE DIVISION.
    CALL "ResetSession"

    CALL "It" USING "renders the welcome page"
    CALL "Get" USING HTTP-RESPONSE "/"
    CALL "AssertStatus" USING HTTP-RESPONSE "200"
    CALL "AssertSee" USING HTTP-RESPONSE "<title>Laravel COBOL</title>"
    CALL "AssertSee" USING HTTP-RESPONSE "Let's get started"
    CALL "AssertSee" USING HTTP-RESPONSE 'href="/css/welcome.css"'
    CALL "AssertHeader" USING HTTP-RESPONSE
        "Content-Type" "text/html; charset=utf-8"

    CALL "It" USING "leaves no Blade syntax or comments in the page"
    CALL "AssertDontSee" USING HTTP-RESPONSE "{{"
    CALL "AssertDontSee" USING HTTP-RESPONSE "Laravel Logo"

    CALL "It" USING "renders a 1,462-character template line whole"
    *> The end of the logo's longest SVG path: past the old 1,024 limit
    CALL "AssertSee" USING HTTP-RESPONSE
        '108.76 75.7472Z" fill="currentColor" />'

    CALL "It" USING "adds the X-Powered-By header in middleware"
    CALL "AssertHeader" USING HTTP-RESPONSE "X-Powered-By" "COBOL"

    CALL "It" USING "starts a session with an HttpOnly, SameSite cookie"
    CALL "AssertHeaderContains" USING HTTP-RESPONSE
        "Set-Cookie" "laravel_cobol_session="
    CALL "AssertHeaderContains" USING HTTP-RESPONSE "Set-Cookie" "HttpOnly"
    CALL "AssertHeaderContains" USING HTTP-RESPONSE
        "Set-Cookie" "SameSite=Lax"

    CALL "It" USING "returns 404 for an unknown route"
    CALL "Get" USING HTTP-RESPONSE "/does-not-exist"
    CALL "AssertStatus" USING HTTP-RESPONSE "404"
    CALL "AssertSee" USING HTTP-RESPONSE "Not Found"

    CALL "It" USING "returns 405 when the path exists for another method"
    CALL "PostForm" USING HTTP-RESPONSE "/" " "
    CALL "AssertStatus" USING HTTP-RESPONSE "405"

    CALL "It" USING "routes before checking CSRF, as Laravel does"
    *> No token at all, but no such route either: 404, not 419
    CALL "PostForm" USING HTTP-RESPONSE "/does-not-exist" "_token="
    CALL "AssertStatus" USING HTTP-RESPONSE "404"

    CALL "It" USING "returns 503 in maintenance mode, outer middleware still runs"
    CALL "MaintenanceMode" USING "down"
    CALL "Get" USING HTTP-RESPONSE "/"
    CALL "MaintenanceMode" USING "up"
    CALL "AssertStatus" USING HTTP-RESPONSE "503"
    CALL "AssertSee" USING HTTP-RESPONSE "Service Unavailable"
    CALL "AssertHeader" USING HTTP-RESPONSE "X-Powered-By" "COBOL"
    GOBACK.
END PROGRAM WelcomeTest.
