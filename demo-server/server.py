"""The demo server: one process serving the cabinet API and the mailbox."""

import base64
import os
import struct
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

import cabinet
import ews
import ntlm


class DemoServer(ThreadingHTTPServer):
    """The HTTP server holding the shared cabinet and mailbox state."""

    daemon_threads = True

    def __init__(self, address):
        super().__init__(address, DemoHandler)
        self.cabinet = cabinet.Cabinet()
        self.ews = ews.Exchange()


class DemoHandler(BaseHTTPRequestHandler):
    """Routes each request to the cabinet API or the Exchange endpoint."""

    protocol_version = "HTTP/1.1"

    def __init__(self, request, client_address, server):
        self.authenticated = False
        super().__init__(request, client_address, server)

    def do_GET(self):
        if self.path.startswith("/api/"):
            self._cabinet("GET", b"")
        else:
            self._plain(404, "Not found", "text/plain")

    def do_POST(self):
        body = self._read_body()
        if self.path.startswith("/api/"):
            self._cabinet("POST", body)
        elif self.path.startswith("/EWS/"):
            self._exchange(body)
        else:
            self._plain(404, "Not found", "text/plain")

    def _read_body(self):
        length = int(self.headers.get("Content-Length") or 0)
        return self.rfile.read(length) if length else b""

    def _cabinet(self, method, body):
        status, payload, content_type = self.server.cabinet.handle(
            method, self.path, body, self.headers
        )
        self._respond(status, payload, content_type)

    def _exchange(self, body):
        authorization = self.headers.get("Authorization", "")
        if authorization.startswith("NTLM "):
            message = base64.b64decode(authorization[5:], validate=False)
            kind = struct.unpack("<I", message[8:12])[0] if len(message) >= 12 else 0
            if kind == 1:
                self._ntlm_challenge()
                return
            if kind == 3:
                parsed = ntlm.parse_user(authorization[5:])
                if parsed and ntlm.is_demo(*parsed):
                    self.authenticated = True
                    self._soap(body)
                else:
                    self._ntlm_denied()
                return
        if self.authenticated:
            self._soap(body)
        else:
            self._ntlm_challenge()

    def _ntlm_challenge(self):
        self.send_response(401)
        self.send_header("WWW-Authenticate", "NTLM " + ntlm.challenge())
        self.send_header("Content-Length", "0")
        self.end_headers()

    def _ntlm_denied(self):
        body = b"<html><head><title>401 - Unauthorized</title></head></html>"
        self.send_response(401)
        self.send_header("WWW-Authenticate", "NTLM")
        self.send_header("X-MS-Diagnostics", '4000003;reason="locked"')
        self.send_header("Content-Type", "text/html")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def _soap(self, body):
        payload = self.server.ews.handle(body).encode("utf-8")
        self._respond(200, payload, "text/xml; charset=utf-8")

    def _plain(self, status, text, content_type):
        self._respond(status, text.encode("utf-8"), content_type)

    def _respond(self, status, payload, content_type):
        self.send_response(status)
        self.send_header("Content-Type", content_type)
        self.send_header("Content-Length", str(len(payload)))
        self.end_headers()
        self.wfile.write(payload)

    def log_message(self, format, *args):
        return


def main():
    """Run the server on $PORT (8080 by default), bound to all interfaces."""
    port = int(os.environ.get("PORT", "8080"))
    server = DemoServer(("0.0.0.0", port))
    print("demo server listening on :%d" % port)
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        pass
    finally:
        server.server_close()


if __name__ == "__main__":
    main()
