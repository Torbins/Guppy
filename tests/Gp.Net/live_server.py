# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.

"""Local verification server for GpNetLiveTests (http + https)."""

from __future__ import annotations

import argparse
import ipaddress
import json
import os
import ssl
import sys
import tempfile
import time
from datetime import datetime, timedelta, timezone
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer


class Handler(BaseHTTPRequestHandler):
    def log_message(self, fmt: str, *args: object) -> None:
        sys.stderr.write((fmt % args) + "\n")

    def _read_body(self) -> bytes:
        length = int(self.headers.get("Content-Length") or "0")
        return self.rfile.read(length) if length else b""

    def _send(
        self,
        code: int = 200,
        body: str | bytes = b"",
        content_type: str = "text/plain; charset=utf-8",
        headers: list[tuple[str, str]] | None = None,
        status: str = "OK",
    ) -> None:
        payload = body.encode("utf-8") if isinstance(body, str) else body
        self.send_response(code, status)
        self.send_header("Content-Type", content_type)
        self.send_header("Content-Length", str(len(payload)))
        for name, value in headers or []:
            self.send_header(name, value)
        self.end_headers()
        if self.command != "HEAD":
            self.wfile.write(payload)

    def route(self) -> None:
        request_body = self._read_body()
        if self.path == "/hello":
            self._send(
                200,
                "Hello HTTP",
                headers=[("X-GeckoPas-Test", "yes")],
            )
        elif self.path == "/echo":
            payload = {
                "method": self.command,
                "path": self.path,
                "headers": {k.lower(): v for k, v in self.headers.items()},
                "body": request_body.decode("utf-8", errors="replace"),
            }
            self._send(200, json.dumps(payload), "application/json")
        elif self.path == "/redirect":
            self._send(302, "", headers=[("Location", "/hello")], status="Found")
        elif self.path == "/redirect-post":
            self._send(303, "", headers=[("Location", "/echo")], status="See Other")
        elif self.path == "/slow":
            time.sleep(2)
            self._send(200, "slow")
        elif self.path == "/set-cookie":
            self._send(
                200,
                "cookie set",
                headers=[("Set-Cookie", "session=abc123; Path=/")],
            )
        elif self.path == "/echo-cookie":
            self._send(200, self.headers.get("Cookie", ""))
        elif self.path == "/stream":
            self.send_response(200, "OK")
            self.send_header("Content-Type", "text/plain; charset=utf-8")
            self.end_headers()
            for part in (b"part1-", b"part2-", b"part3"):
                self.wfile.write(part)
                self.wfile.flush()
                time.sleep(0.25)
        else:
            self._send(404, "unknown " + self.path, status="Not Found")

    do_GET = route
    do_POST = route
    do_PUT = route
    do_DELETE = route
    do_PATCH = route
    do_OPTIONS = route
    do_HEAD = route


def make_server_certificate(cert_dir: str) -> tuple[str, str]:
    from cryptography import x509
    from cryptography.hazmat.primitives import hashes, serialization
    from cryptography.hazmat.primitives.asymmetric import rsa
    from cryptography.x509.oid import NameOID

    key = rsa.generate_private_key(public_exponent=65537, key_size=2048)
    name = x509.Name([x509.NameAttribute(NameOID.COMMON_NAME, "localhost")])
    now = datetime.now(timezone.utc)
    cert = (
        x509.CertificateBuilder()
        .subject_name(name)
        .issuer_name(name)
        .public_key(key.public_key())
        .serial_number(x509.random_serial_number())
        .not_valid_before(now - timedelta(days=1))
        .not_valid_after(now + timedelta(days=30))
        .add_extension(x509.BasicConstraints(ca=True, path_length=None), critical=True)
        .add_extension(
            x509.SubjectAlternativeName(
                [
                    x509.DNSName("localhost"),
                    x509.IPAddress(ipaddress.ip_address("127.0.0.1")),
                ]
            ),
            critical=False,
        )
        .sign(key, hashes.SHA256())
    )

    cert_path = os.path.join(cert_dir, "server.pem")
    key_path = os.path.join(cert_dir, "server.key")
    with open(cert_path, "wb") as cert_file:
        cert_file.write(cert.public_bytes(serialization.Encoding.PEM))
    with open(key_path, "wb") as key_file:
        key_file.write(
            key.private_bytes(
                serialization.Encoding.PEM,
                serialization.PrivateFormat.TraditionalOpenSSL,
                serialization.NoEncryption(),
            )
        )
    return cert_path, key_path


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--host", default="127.0.0.1")
    parser.add_argument("--port", type=int, required=True)
    parser.add_argument("--https", action="store_true")
    args = parser.parse_args()

    httpd = ThreadingHTTPServer((args.host, args.port), Handler)
    if args.https:
        cert_dir = tempfile.mkdtemp(prefix="geckopas-gpnet-cert-")
        cert_path, key_path = make_server_certificate(cert_dir)
        context = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
        context.load_cert_chain(cert_path, key_path)
        httpd.socket = context.wrap_socket(httpd.socket, server_side=True)

    print("READY", args.port, flush=True)
    httpd.serve_forever()


if __name__ == "__main__":
    main()
