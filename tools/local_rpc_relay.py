"""Local-only JSON-RPC relay for a read-only fork when upstream TLS is broken.

Never use this relay for broadcasting transactions, private RPC credentials, or
production traffic. It deliberately disables upstream certificate validation.
"""

from __future__ import annotations

import argparse
import ssl
import urllib.request
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer


class RelayHandler(BaseHTTPRequestHandler):
    upstream: str
    ssl_context: ssl.SSLContext

    def do_POST(self) -> None:  # noqa: N802 - stdlib handler API
        length = int(self.headers.get("Content-Length", "0"))
        payload = self.rfile.read(length)
        request = urllib.request.Request(
            self.upstream,
            data=payload,
            headers={
                "Content-Type": "application/json",
                "Accept": "application/json",
                "User-Agent": "foundry/1.7.1",
            },
            method="POST",
        )
        try:
            with urllib.request.urlopen(request, context=self.ssl_context, timeout=30) as response:
                body = response.read()
                self.send_response(response.status)
                self.send_header("Content-Type", "application/json")
                self.send_header("Content-Length", str(len(body)))
                self.end_headers()
                self.wfile.write(body)
        except Exception as error:  # relay error is returned as an RPC transport failure
            body = str(error).encode()
            self.send_response(502)
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)

    def log_message(self, format: str, *args: object) -> None:
        return


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--upstream", required=True)
    parser.add_argument("--port", type=int, default=8549)
    args = parser.parse_args()

    RelayHandler.upstream = args.upstream
    RelayHandler.ssl_context = ssl._create_unverified_context()  # noqa: SLF001 - intentional, local fork only
    server = ThreadingHTTPServer(("127.0.0.1", args.port), RelayHandler)
    print(f"read-only fork relay listening on http://127.0.0.1:{args.port}", flush=True)
    server.serve_forever()


if __name__ == "__main__":
    main()
