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
# out, a form with its CSRF token, maintenance mode, and data that
# survives a restart. The container and its volume are removed at
# the end; the image is kept.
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
    -e APP_NAME="Docker Smoke Test" "$IMAGE" >/dev/null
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

fetch /login --data-urlencode "_token=$TOKEN" \
    --data-urlencode "email=ada@example.com" --data-urlencode "password=correct horse"
expect_redirect "the right one logs in" /dashboard "Ada Lovelace"

docker exec "$NAME" ./artisan down >/dev/null 2>&1
fetch /
expect "artisan down puts the app in maintenance mode" 503
docker exec "$NAME" ./artisan up >/dev/null 2>&1
fetch /
expect "artisan up brings it back" 200

docker restart "$NAME" >/dev/null
wait_until_up || abort "the container comes back after a restart"
fetch /users
expect "the login and the data survive a restart" 200 "grace@example.com"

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
