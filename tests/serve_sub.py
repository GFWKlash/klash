#!/usr/bin/env python3
"""Minimal subscription server for the M5 E2E test.

Serves ./config.yaml with a subscription-userinfo header so the client
exercises its traffic/expire parsing. Usage: serve_sub.py [port]
"""
import http.server
import sys
import time
from pathlib import Path

CONFIG = Path(__file__).parent / "config.yaml"


class SubHandler(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        body = CONFIG.read_bytes()
        expire = int(time.time()) + 30 * 24 * 3600
        self.send_response(200)
        self.send_header("Content-Type", "text/yaml")
        self.send_header("subscription-userinfo",
                         f"upload=1048576; download=2097152; "
                         f"total=104857600; expire={expire}")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def log_message(self, *args):
        pass


if __name__ == "__main__":
    port = int(sys.argv[1]) if len(sys.argv) > 1 else 8901
    server = http.server.HTTPServer(("127.0.0.1", port), SubHandler)
    print(f"serving {CONFIG} on http://127.0.0.1:{port}/config.yaml")
    server.serve_forever()
