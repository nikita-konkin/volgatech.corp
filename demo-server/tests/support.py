"""Shared helpers for the demo-server tests: an NTLM client and HTTP plumbing."""

import base64
import http.client
import struct

SIGNATURE = b"NTLMSSP\x00"
UNICODE = 0x00000001

TYPES = "http://schemas.microsoft.com/exchange/services/2006/types"
MESSAGES = "http://schemas.microsoft.com/exchange/services/2006/messages"


def negotiate():
    """A minimal Type 1 NEGOTIATE message."""
    message = SIGNATURE + struct.pack("<I", 1) + struct.pack("<I", 0x00008205) + b"\x00" * 16
    return base64.b64encode(message).decode()


def type3(domain, user):
    """A minimal Type 3 AUTHENTICATE message naming (domain, user)."""
    domain_bytes = domain.encode("utf-16-le")
    user_bytes = user.encode("utf-16-le")
    offset = 64

    def secbuf(data):
        nonlocal offset
        entry = struct.pack("<HHI", len(data), len(data), offset)
        offset += len(data)
        return entry

    header = bytearray()
    header += SIGNATURE
    header += struct.pack("<I", 3)
    header += b"\x00" * 8
    header += b"\x00" * 8
    header += secbuf(domain_bytes)
    header += secbuf(user_bytes)
    header += b"\x00" * 8
    header += b"\x00" * 8
    header += struct.pack("<I", UNICODE)
    return base64.b64encode(bytes(header) + domain_bytes + user_bytes).decode()


def envelope(body, version="Exchange2013"):
    """The SOAP envelope exactly as the app's EwsSession sends it."""
    return (
        '<?xml version="1.0" encoding="utf-8"?>'
        '<soap:Envelope xmlns:soap="http://schemas.xmlsoap.org/soap/envelope/" '
        'xmlns:t="%s" xmlns:m="%s">'
        '<soap:Header><t:RequestServerVersion Version="%s"/></soap:Header>'
        "<soap:Body>%s</soap:Body></soap:Envelope>" % (TYPES, MESSAGES, version, body)
    )


def post(conn, body, authorization=None):
    """One SOAP request; returns (status, response_bytes)."""
    if isinstance(body, str):
        body = body.encode("utf-8")
    headers = {
        "Content-Type": "text/xml; charset=utf-8",
        "Content-Length": str(len(body)),
    }
    if authorization:
        headers["Authorization"] = authorization
    conn.request("POST", "/EWS/Exchange.asmx", body, headers)
    response = conn.getresponse()
    return response.status, response.read()


def sign_in(conn, first_body=b""):
    """Run the NTLM handshake over [conn], leaving it signed in as demo."""
    conn.request(
        "POST",
        "/EWS/Exchange.asmx",
        b"",
        {
            "Authorization": "NTLM " + negotiate(),
            "Content-Type": "text/xml; charset=utf-8",
            "Content-Length": "0",
        },
    )
    response = conn.getresponse()
    response.read()
    assert response.status == 401
    return post(conn, first_body, "NTLM " + type3("MARSTU", "demo"))


def connect(host, port):
    """A fresh keep-alive connection to the demo server."""
    return http.client.HTTPConnection(host, port)
