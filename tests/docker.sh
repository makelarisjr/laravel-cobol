#!/bin/sh
# ===============================================================
# tests/docker.sh: does the Docker image build, and does it serve
# the app?
#
#   sh tests/docker.sh
#
# Builds the image (which runs the feature tests), starts a
# container on a free local port, and talks to it over HTTP the way
# a browser would: pages, CSS, a form with its CSRF token, errors,
# maintenance mode, and data that survives a restart. The container
# and its volume are removed at the end; the image is kept.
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

fetch /users/create
expect "the create form renders" 200 'name="_token"'
TOKEN=$(sed -n 's/.*name="_token" value="\([^"]*\)".*/\1/p' "$BODY" | head -n 1)

fetch /users --data-urlencode "_token=$TOKEN" --data-urlencode "name=" \
    --data-urlencode "email=not-an-email" --data-urlencode "role=admin"
if [ "$STATUS" = 302 ] && [ "${LOCATION#"$URL"}" = /users/create ]; then
    fetch /users/create
    expect "an invalid form goes back with its errors" 200 \
        "Please fix the errors below."
else
    fail "an invalid form goes back with its errors"
    show "expected 302 to /users/create, got $STATUS $LOCATION"
fi

fetch /users --data-urlencode "_token=$TOKEN" \
    --data-urlencode "name=Ada Lovelace" \
    --data-urlencode "email=ada@example.com" --data-urlencode "role=admin"
if [ "$STATUS" = 302 ] && [ "${LOCATION#"$URL"}" = /users/1 ]; then
    fetch /users/1
    expect "a valid form creates the user" 200 "User created."
else
    fail "a valid form creates the user"
    show "expected 302 to /users/1, got $STATUS $LOCATION"
fi

docker exec "$NAME" ./artisan down >/dev/null 2>&1
fetch /
expect "artisan down puts the app in maintenance mode" 503
docker exec "$NAME" ./artisan up >/dev/null 2>&1
fetch /
expect "artisan up brings it back" 200

docker restart "$NAME" >/dev/null
wait_until_up || abort "the container comes back after a restart"
fetch /users
expect "data survives a restart" 200 "ada@example.com"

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
