#!/usr/bin/env python3
"""Development server behind `./artisan serve`.

The COBOL app speaks CGI: the request comes in as environment variables
and standard input, the response goes out on standard output. This script
is the bridge for local development, the way `php artisan serve` wraps
PHP's built-in server. It serves files in public/ directly and runs
public/index.cgi for everything else.

For production, put public/index.cgi behind a real web server with CGI
support (Apache mod_cgi, lighttpd, or nginx with fcgiwrap).
"""

import mimetypes
import os
import subprocess
import sys
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import unquote, urlsplit

ROOT = Path(__file__).resolve().parent.parent
PUBLIC = ROOT / "public"
APP = PUBLIC / "index.cgi"


class Handler(BaseHTTPRequestHandler):
    server_version = "artisan-serve"

    def do_GET(self):
        self.handle_request()

    do_HEAD = do_POST = do_PUT = do_PATCH = do_DELETE = do_OPTIONS = do_GET

    def handle_request(self):
        url = urlsplit(self.path)
        path = unquote(url.path) or "/"

        static = (PUBLIC / path.lstrip("/")).resolve()
        if (
            self.command in ("GET", "HEAD")
            and static.is_file()
            and static.is_relative_to(PUBLIC)
            and static != APP
        ):
            self.send_static(static)
            return

        length = int(self.headers.get("Content-Length") or 0)
        body = self.rfile.read(length) if length else b""
        headers_seen = set()
        env = {
            # The server's own environment, minus anything that looks like
            # a request header
            **{k: v for k, v in os.environ.items() if not k.startswith("HTTP_")},
            "GATEWAY_INTERFACE": "CGI/1.1",
            "SERVER_PROTOCOL": self.request_version,
            "SERVER_NAME": self.server.server_address[0],
            "SERVER_PORT": str(self.server.server_address[1]),
            "REQUEST_METHOD": self.command,
            # Like Apache, hand the app an already-decoded path
            "PATH_INFO": path,
            "QUERY_STRING": url.query,
            "CONTENT_LENGTH": str(len(body)),
            "CONTENT_TYPE": self.headers.get("Content-Type", ""),
            "REMOTE_ADDR": self.client_address[0],
        }
        # Request headers become HTTP_* variables (Cookie -> HTTP_COOKIE).
        # As Apache does: skip names containing "_" (X_CSRF_TOKEN must not
        # pass for X-CSRF-TOKEN) and "Proxy" (httpoxy).
        for name, value in self.headers.items():
            if "_" in name or name.lower() in ("content-type", "content-length", "proxy"):
                continue
            key = "HTTP_" + name.upper().replace("-", "_")
            if key in headers_seen:
                separator = "; " if key == "HTTP_COOKIE" else ", "
                env[key] = env[key] + separator + value
            else:
                env[key] = value
                headers_seen.add(key)
        try:
            result = subprocess.run(
                [str(APP)], input=body, capture_output=True, cwd=ROOT, env=env, timeout=30
            )
        except subprocess.TimeoutExpired:
            self.send_error(504, "The app took longer than 30 seconds")
            return
        if result.stderr:
            sys.stderr.write(result.stderr.decode(errors="replace"))

        head, separator, payload = result.stdout.partition(b"\n\n")
        if not separator:
            self.send_error(502, "The app crashed or printed no CGI headers (see the log above)")
            return

        status = 200
        headers = []
        for line in head.decode("latin-1").splitlines():
            name, _, value = line.partition(":")
            if name.strip().lower() == "status":
                status = int(value.split()[0])
            elif name.strip():
                headers.append((name.strip(), value.strip()))

        self.send_response(status)
        for name, value in headers:
            self.send_header(name, value)
        self.send_header("Content-Length", str(len(payload)))
        self.end_headers()
        if self.command != "HEAD":
            self.wfile.write(payload)

    def send_static(self, file):
        data = file.read_bytes()
        self.send_response(200)
        self.send_header("Content-Type", mimetypes.guess_type(file.name)[0] or "application/octet-stream")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        if self.command != "HEAD":
            self.wfile.write(data)


def main():
    port = int(sys.argv[1]) if len(sys.argv) > 1 else 8000
    if not APP.exists():
        sys.exit("   ERROR  public/index.cgi is missing. Run make first.")
    server = ThreadingHTTPServer(("127.0.0.1", port), Handler)
    print(f"\n   INFO  Server running on [http://127.0.0.1:{port}].\n\n  Press Ctrl+C to stop the server\n", flush=True)
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        pass


if __name__ == "__main__":
    main()
