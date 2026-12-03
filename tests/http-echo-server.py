"""
tests/http-echo-server.py: a small HTTP server for tests/http.sh.

    python3 tests/http-echo-server.py      prints the port it listens on

It answers on 127.0.0.1 only:
    /status/<code>   that status, with {"status": <code>}
    /redirect        302 to /echo?redirected=1, or to ?to=<url>
    /slow            the echo, three seconds late
    /large           70,000 bytes, more than the client takes
    /flaky           503 twice, then the echo (and again)
    anything else    200 and the request as JSON: method, path, query,
                     headers and body, with an X-Echo header
"""
import json
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qs, urlsplit

flaky_calls = 0


class Echo(BaseHTTPRequestHandler):
    def handle_any(self):
        global flaky_calls
        url = urlsplit(self.path)
        length = int(self.headers.get("Content-Length") or 0)
        body = self.rfile.read(length).decode("utf-8", "replace") if length else ""

        if url.path.startswith("/status/"):
            code = int(url.path.split("/")[2])
            return self.reply(code, {"status": code})
        if url.path == "/redirect":
            to = parse_qs(url.query).get("to", ["/echo?redirected=1"])[0]
            return self.reply(302, {}, {"Location": to})
        if url.path == "/large":
            return self.reply(200, "x" * 70000)
        if url.path == "/slow":
            time.sleep(3)
        if url.path == "/flaky":
            flaky_calls += 1
            if flaky_calls % 3 != 0:
                return self.reply(503, {"attempt": flaky_calls})

        self.reply(200, {
            "method": self.command,
            "path": url.path,
            "query": url.query,
            "headers": dict(self.headers.items()),
            "body": body,
        }, {"X-Echo": "yes"})

    def reply(self, code, payload, headers=None):
        data = payload if isinstance(payload, str) else json.dumps(payload)
        data = data.encode()
        self.send_response(code)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(data)))
        for name, value in (headers or {}).items():
            self.send_header(name, value)
        self.end_headers()
        if self.command != "HEAD":
            self.wfile.write(data)

    do_GET = do_POST = do_PUT = do_PATCH = do_DELETE = do_HEAD = handle_any

    def log_message(self, *args):
        pass


server = ThreadingHTTPServer(("127.0.0.1", 0), Echo)
print(server.server_address[1], flush=True)
server.serve_forever()
