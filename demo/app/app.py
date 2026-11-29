"""Tiny demo API that creates real CPU and memory activity for the dashboard.

Endpoints:
  /         short JSON greeting
  /health   health check
  /work?n=  CPU-bound loop (n iterations, capped) plus a short-lived memory allocation
"""
import json
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qs, urlparse

MAX_N = 2_000_000


class Handler(BaseHTTPRequestHandler):
    def _send(self, code, body):
        data = json.dumps(body).encode()
        self.send_response(code)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def do_GET(self):
        url = urlparse(self.path)
        if url.path == "/health":
            self._send(200, {"status": "ok"})
        elif url.path == "/work":
            try:
                n = min(int(parse_qs(url.query).get("n", ["100000"])[0]), MAX_N)
            except ValueError:
                n = 100_000
            total = sum(i * i for i in range(n))
            buffer = bytearray(10 * 1024 * 1024)  # ~10 MB, freed after the request
            self._send(200, {"iterations": n, "checksum": total % 1000, "allocated": len(buffer)})
        elif url.path == "/":
            self._send(200, {"service": "demo-api", "message": "hello"})
        else:
            self._send(404, {"error": "not found"})

    def log_message(self, *args):
        pass  # keep container logs quiet


if __name__ == "__main__":
    ThreadingHTTPServer(("0.0.0.0", 8000), Handler).serve_forever()
