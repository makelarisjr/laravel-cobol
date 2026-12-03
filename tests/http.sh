#!/bin/sh
# ===============================================================
# tests/http.sh: the HTTP client against a real server.
#
#   sh tests/http.sh
#
# Starts tests/http-echo-server.py on a free local port and runs
# the feature tests with HTTP_ECHO_URL pointing at it, so
# HttpClientCurlTest sends real requests through curl instead of
# being skipped. TMPDIR is a fresh directory, to check that every
# request cleans up its temporary files.
# ===============================================================
set -eu

ROOT=$(cd "$(dirname "$0")/.." && pwd)
cd "$ROOT"
TMP=$(mktemp -d)
SERVER=

cleanup() {
    [ -z "$SERVER" ] || kill "$SERVER" 2>/dev/null || true
    rm -rf "$TMP"
}
trap cleanup EXIT
trap 'exit 1' INT TERM

for tool in curl python3; do
    if ! command -v "$tool" >/dev/null 2>&1; then
        echo "tests/http.sh needs $tool" >&2
        exit 1
    fi
done
[ -x build/run-tests ] || make

python3 tests/http-echo-server.py >"$TMP/port" 2>"$TMP/server.log" &
SERVER=$!
tries=0
until [ -s "$TMP/port" ]; do
    tries=$((tries + 1))
    if [ "$tries" -gt 50 ]; then
        echo "The echo server did not start:" >&2
        cat "$TMP/server.log" >&2
        exit 1
    fi
    sleep 0.1
done

mkdir "$TMP/requests"
status=0
HTTP_ECHO_URL="http://127.0.0.1:$(cat "$TMP/port")" TMPDIR="$TMP/requests" \
    ./artisan test >"$TMP/out" 2>&1 || status=$?
cat "$TMP/out"

if grep -q 'skipped' "$TMP/out"; then
    echo "  The curl tests were skipped, though the server was up." >&2
    status=1
fi
left=$(ls -A "$TMP/requests")
if [ -n "$left" ]; then
    echo "  Requests left temporary files behind:" >&2
    echo "$left" | sed 's/^/      /' >&2
    status=1
fi
[ "$status" = 0 ] || exit "$status"
