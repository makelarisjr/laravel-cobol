#!/bin/sh
# ===============================================================
# tests/docker.sh: does the Docker image build, and does it serve
# the app?
#
#   sh tests/docker.sh
#
# Builds the image (which runs the feature tests), starts a
# container on a free local port, and talks to it over HTTP the way
# a browser would: pages, CSS, errors, registering, logging in and
# out, a form with its CSRF token, rate limits, maintenance mode,
# data that survives a restart, and curl for the HTTP client. Then
# as an API client: a token, and requests that carry it. The
# container and its volume are removed at the end; the image is kept.
# ===============================================================
set -eu

ROOT=$(cd "$(dirname "$0")/.." && pwd)
IMAGE=${IMAGE:-laravel-cobol:smoke-test}
NAME=laravel-cobol-smoke-$$
TMP=$(mktemp -d)
JAR=$TMP/cookies
BODY=$TMP/body

cleanup() {
    docker rm -f -v "$NAME" >/dev/null 2>&1 || true
    rm -rf "$TMP"
}
trap cleanup EXIT
trap 'exit 1' INT TERM

failures=0
pass() { printf '  \342\234\223 %s\n' "$1"; }
fail() {
    printf '  \342\250\257 %s\n' "$1"
    failures=$((failures + 1))
}
show() { printf '%s\n' "$1" | sed 's/^/      /'; }

# Give up: show why and what the container logged
abort() {
    fail "$1"
    docker logs "$NAME" >"$TMP/logs" 2>&1 || true
    show "$(tail -n 20 "$TMP/logs")"
    exit 1
}

# wait_until_up: find the container's port (it changes on a restart)
# and wait for lighttpd to answer
wait_until_up() {
    URL="http://127.0.0.1:$(docker port "$NAME" 8080/tcp | head -n 1 | sed 's/.*://')"
    tries=0
    until curl -s -o /dev/null "$URL/"; do
        tries=$((tries + 1))
        [ "$tries" -lt 30 ] || return 1
        sleep 1
    done
}

# fetch PATH [CURL ARGS...]: one request with the cookie jar. Sets
# STATUS, TYPE and LOCATION; the body goes to $BODY.
fetch() {
    path=$1; shift
    result=$(curl -s -o "$BODY" -b "$JAR" -c "$JAR" \
        -w '%{http_code}|%{content_type}|%{redirect_url}' "$@" "$URL$path") \
        || result="000||"
    STATUS=${result%%|*}
    result=${result#*|}
    TYPE=${result%%|*}
    LOCATION=${result#*|}
}

# expect DESCRIPTION STATUS [TEXT]: the last response had STATUS
# (and TEXT in its body)
expect() {
    if [ "$STATUS" != "$2" ]; then
        fail "$1"; show "expected $2, got $STATUS"
    elif [ $# -ge 3 ] && ! grep -q -- "$3" "$BODY"; then
        fail "$1"; show "the response does not contain: $3"
    else
        pass "$1"
    fi
}

# expect_redirect DESCRIPTION PATH [TEXT]: the last response was a
# 302 to PATH, and (given TEXT) the page there says TEXT
expect_redirect() {
    if [ "$STATUS" != 302 ] || [ "${LOCATION#"$URL"}" != "$2" ]; then
        fail "$1"; show "expected 302 to $2, got $STATUS $LOCATION"
    elif [ $# -ge 3 ]; then
        fetch "$2"
        expect "$1" 200 "$3"
    else
        pass "$1"
    fi
}

# take_token: the CSRF token from the form just fetched
take_token() {
    TOKEN=$(sed -n 's/.*name="_token" value="\([^"]*\)".*/\1/p' "$BODY" | head -n 1)
}

printf '   Docker\n'

if out=$(docker build -t "$IMAGE" "$ROOT" 2>&1); then
    pass "the image builds, and the feature tests pass inside it"
else
    fail "the image builds"
    show "$(printf '%s\n' "$out" | tail -n 40)"
    exit 1
fi

docker run -d --name "$NAME" -p 127.0.0.1::8080 \
    -e APP_NAME="Docker Smoke Test" -e SANCTUM_EXPIRATION=525600 \
    "$IMAGE" >/dev/null
wait_until_up || abort "the container answers on port 8080"
pass "the container answers on port 8080"

fetch /
expect "the welcome page, with APP_NAME from docker run -e" 200 \
    "<title>Docker Smoke Test</title>"

fetch /css/app.css
if [ "$STATUS" = 200 ] && [ "${TYPE%%;*}" = text/css ]; then
    pass "CSS is served by lighttpd as text/css"
else
    fail "CSS is served by lighttpd as text/css"; show "got $STATUS $TYPE"
fi

fetch /index.cbl
expect "the COBOL source is not served" 404

fetch /nope
expect "an unknown URL is a 404" 404

fetch / -d ''
expect "POST to a GET route is a 405" 405

fetch /users -d 'name=Ada'
expect "a form without its CSRF token is a 419" 419

fetch /users
expect_redirect "guests are sent to the login page" /login

fetch /register
expect "the registration form renders" 200 'name="_token"'
take_token

fetch /register --data-urlencode "_token=$TOKEN" \
    --data-urlencode "name=Ada Lovelace" --data-urlencode "email=ada@example.com" \
    --data-urlencode "password=correct horse" \
    --data-urlencode "password_confirmation=correct hose"
expect_redirect "an invalid form goes back with its errors" /register \
    "The password field confirmation does not match."

fetch /register --data-urlencode "_token=$TOKEN" \
    --data-urlencode "name=Ada Lovelace" --data-urlencode "email=ada@example.com" \
    --data-urlencode "password=correct horse" \
    --data-urlencode "password_confirmation=correct horse"
expect_redirect "registering hashes the password and logs in" /dashboard \
    "You're logged in!"

fetch /users --data-urlencode "_token=$TOKEN" \
    --data-urlencode "name=Grace Hopper" \
    --data-urlencode "email=grace@example.com" --data-urlencode "role=admin"
expect_redirect "a logged-in user can create users" /users/2 "User created."

fetch /logout --data-urlencode "_token=$TOKEN"
expect_redirect "logging out goes home" /
fetch /dashboard
expect_redirect "...and the dashboard wants a login again" /login

fetch /login
take_token
fetch /login --data-urlencode "_token=$TOKEN" \
    --data-urlencode "email=ada@example.com" --data-urlencode "password=wrong horse"
expect_redirect "a wrong password is refused" /login \
    "These credentials do not match our records."

# Breeze's login limiter: five tries per email and address. Each
# request is its own CGI process, so the count is in a file.
for _ in 1 2 3 4 5; do
    fetch /login --data-urlencode "_token=$TOKEN" \
        --data-urlencode "email=grace@example.com" --data-urlencode "password=guess"
done
fetch /login --data-urlencode "_token=$TOKEN" \
    --data-urlencode "email=grace@example.com" --data-urlencode "password=guess"
expect_redirect "after five wrong passwords, an email is locked out" /login \
    "Too many login attempts. Please try again in"

fetch /login --data-urlencode "_token=$TOKEN" \
    --data-urlencode "email=ada@example.com" --data-urlencode "password=correct horse"
expect_redirect "the right one logs in" /dashboard "Ada Lovelace"

# The JSON API, as a client that is not a browser would use it
fetch /api/tokens -H 'Content-Type: application/json' \
    -H 'Accept: application/json' \
    --data '{"email":"ada@example.com","password":"correct horse","device_name":"smoke test"}'
expect "the API gives a token for the right password" 201 '"token":"1|'
API_TOKEN=$(sed -n 's/.*"token":"\([^"]*\)".*/\1/p' "$BODY")

fetch /api/user -H "Authorization: Bearer $API_TOKEN"
expect "lighttpd passes the Authorization header, and the token logs in" \
    200 '"email":"ada@example.com"'

fetch /api/user
if [ "$STATUS" = 401 ] && [ "${TYPE%%;*}" = application/json ] \
        && grep -q '{"message":"Unauthenticated."}' "$BODY"; then
    pass "without the token it is a JSON 401"
else
    fail "without the token it is a JSON 401"; show "got $STATUS $TYPE"
fi

fetch /api/users -H "Authorization: Bearer $API_TOKEN" \
    -H 'Content-Type: application/json' -X POST \
    --data '{"name":"Katherine Johnson","email":"katherine@example.com","role":"editor"}'
expect "the token can create a user through the API" 201 '"role":"editor"'

if docker exec "$NAME" /app/docker/cgi-env.sh | grep -q '"SANCTUM_EXPIRATION" => "525600"'; then
    pass "SANCTUM_EXPIRATION from docker run -e reaches the app"
else
    fail "SANCTUM_EXPIRATION from docker run -e reaches the app"
fi

docker exec "$NAME" ./artisan down >/dev/null 2>&1
fetch /
expect "artisan down puts the app in maintenance mode" 503
docker exec "$NAME" ./artisan up >/dev/null 2>&1
fetch /
expect "artisan up brings it back" 200

# A queue worker, run the way the README says: the image's entrypoint
# migrates, then runs the command it is given
if out=$(docker run --rm "$IMAGE" ./artisan queue:work --stop-when-empty 2>&1) \
        && printf '%s' "$out" | grep -q 'Processing jobs from the \[default\] queue.'; then
    pass "docker run ... ./artisan queue:work starts a worker"
else
    fail "docker run ... ./artisan queue:work starts a worker"; show "$out"
fi
if out=$(docker exec "$NAME" ./artisan queue:failed 2>&1) \
        && printf '%s' "$out" | grep -q 'No failed jobs found.'; then
    pass "the queue's tables were migrated (queue:failed)"
else
    fail "the queue's tables were migrated (queue:failed)"; show "$out"
fi

# The scheduler and the app's commands, from routes/console.txt
if out=$(docker exec "$NAME" ./artisan schedule:run 2>&1) \
        && printf '%s' "$out" | grep -q 'No scheduled commands are ready to run.'; then
    pass "./artisan schedule:run reads routes/console.txt"
else
    fail "./artisan schedule:run reads routes/console.txt"; show "$out"
fi
if out=$(docker exec "$NAME" ./artisan inspire 2>&1) \
        && printf '%s' "$out" | grep -q '^  — '; then
    pass "./artisan inspire runs an app command"
else
    fail "./artisan inspire runs an app command"; show "$out"
fi

docker restart "$NAME" >/dev/null
wait_until_up || abort "the container comes back after a restart"
fetch /users
expect "the login and the data survive a restart" 200 "grace@example.com"
fetch /api/user -H "Authorization: Bearer $API_TOKEN"
expect "...and so does the API token" 200 '"email":"ada@example.com"'


# A new browser, signing up again and again: throttle:6,1 answers
# 429 by the seventh try (sooner if the minute holds earlier ones)
JAR=$TMP/cookies-2
HEADERS=$TMP/headers
fetch /register
take_token
for _ in 1 2 3 4 5 6 7; do
    fetch /register -D "$HEADERS" --data-urlencode "_token=$TOKEN" \
        --data-urlencode "name="
    [ "$STATUS" != 429 ] || break
done
if [ "$STATUS" = 429 ] && grep -qi '^Retry-After: [0-9]' "$HEADERS" \
        && grep -qi '^X-RateLimit-Limit: 6' "$HEADERS"; then
    pass "signing up more than six times a minute is a 429"
else
    fail "signing up more than six times a minute is a 429"
    show "got $STATUS"; show "$(cat "$HEADERS")"
fi

counts=$(docker exec "$NAME" sh -c \
    'ls storage/framework/cache | grep -c "^[0-9a-f]\{40\}$"' || true)
if [ "${counts:-0}" -ge 2 ]; then
    pass "the counts are files named by hashes in storage/framework/cache"
else
    fail "the counts are files named by hashes in storage/framework/cache"
    show "$(docker exec "$NAME" ls -la storage/framework/cache 2>&1)"
fi

# The HTTP client runs curl from a CGI request, whose environment is
# nearly empty (docker/cgi-env.sh): curl must be on the shell's
# default PATH, and https needs the CA certificates
code=$(docker exec "$NAME" env -i /bin/sh -c \
    'curl -sS -o /dev/null -w "%{http_code}" http://127.0.0.1:8080/' 2>&1 || true)
if [ "$code" = 200 ] \
        && docker exec "$NAME" test -s /etc/ssl/certs/ca-certificates.crt; then
    pass "curl is there for the HTTP client, with CA certificates"
else
    fail "curl is there for the HTTP client, with CA certificates"
    show "$code"
fi

# Processes are timed by perl, started from that same nearly empty
# environment, and keep their files in /tmp
if docker exec "$NAME" env -i /bin/sh -c 'command -v perl >/dev/null \
        && perl -e "setpgrp(0,0); alarm(1); exit 0" && test -w /tmp'; then
    pass "perl and a writable /tmp are there for processes"
else
    fail "perl and a writable /tmp are there for processes"
fi

if docker exec "$NAME" sh -c 'test -d storage/logs && test -w storage/logs'; then
    pass "the log's directory is there, and the app can write to it"
else
    fail "the log's directory is there, and the app can write to it"
    show "$(docker exec "$NAME" ls -la storage 2>&1)"
fi

user=$(docker exec "$NAME" id -un)
if [ "$user" = www-data ]; then
    pass "it runs as www-data"
else
    fail "it runs as www-data"; show "it runs as $user"
fi

docker logs "$NAME" >"$TMP/logs" 2>&1
if grep -q 'compiled against libxml' "$TMP/logs"; then
    fail "the libxml2 warning is kept out of the logs"
    show "$(grep 'compiled against libxml' "$TMP/logs" | head -n 3)"
else
    pass "the libxml2 warning is kept out of the logs"
fi

printf '\n'
if [ "$failures" -gt 0 ]; then
    printf '  Docker:        %d failed\n\n' "$failures"
    exit 1
fi
printf '  Docker:        all passed\n\n'
