"""NTLM over HTTP, the part Exchange needs from the demo server.

The server builds a Type 2 CHALLENGE message and reads the account name back
out of the Type 3 AUTHENTICATE message. Passwords are never verified.
"""

import base64
import os
import struct
import time

SIGNATURE = b"NTLMSSP\x00"

NEGOTIATE_UNICODE = 0x00000001
NEGOTIATE_OEM = 0x00000002
NEGOTIATE_REQUEST_TARGET = 0x00000004
NEGOTIATE_NTLM = 0x00000200
NEGOTIATE_ALWAYS_SIGN = 0x00008000
NEGOTIATE_EXTENDED_SESSIONSECURITY = 0x00080000
NEGOTIATE_TARGET_INFO = 0x00800000
NEGOTIATE_128 = 0x20000000
NEGOTIATE_56 = 0x80000000

CHALLENGE_FLAGS = (
    NEGOTIATE_UNICODE
    | NEGOTIATE_OEM
    | NEGOTIATE_REQUEST_TARGET
    | NEGOTIATE_NTLM
    | NEGOTIATE_ALWAYS_SIGN
    | NEGOTIATE_EXTENDED_SESSIONSECURITY
    | NEGOTIATE_TARGET_INFO
    | NEGOTIATE_128
    | NEGOTIATE_56
)


def _av_pair(avid, value):
    data = value.encode("utf-16-le") if isinstance(value, str) else value
    return struct.pack("<HH", avid, len(data)) + data


def _filetime():
    return int(time.time() * 10_000_000) + 116444736000000000


def _target_info(domain, computer):
    return b"".join(
        [
            _av_pair(2, domain),
            _av_pair(1, computer),
            _av_pair(4, domain + ".net"),
            _av_pair(3, computer),
            _av_pair(7, struct.pack("<Q", _filetime())),
            _av_pair(0, b""),
        ]
    )


def challenge(domain="MARSTU", computer="EXCHANGE"):
    """A base64 Type 2 CHALLENGE message for the given NetBIOS domain."""
    name = domain.encode("utf-16-le")
    info = _target_info(domain, computer)
    offset = 48
    message = bytearray()
    message += SIGNATURE
    message += struct.pack("<I", 2)
    message += struct.pack("<HHI", len(name), len(name), offset)
    offset += len(name)
    message += struct.pack("<I", CHALLENGE_FLAGS)
    message += os.urandom(8)
    message += b"\x00" * 8
    message += struct.pack("<HHI", len(info), len(info), offset)
    message += name
    message += info
    return base64.b64encode(bytes(message)).decode("ascii")


def parse_user(token):
    """The (domain, user) a Type 3 message carries, or None when malformed."""
    try:
        message = base64.b64decode(token)
    except Exception:
        return None
    if len(message) < 64 or message[:8] != SIGNATURE:
        return None
    if struct.unpack("<I", message[8:12])[0] != 3:
        return None
    unicode = bool(struct.unpack("<I", message[60:64])[0] & NEGOTIATE_UNICODE)

    def field(at):
        length = struct.unpack("<H", message[at : at + 2])[0]
        offset = struct.unpack("<I", message[at + 4 : at + 8])[0]
        if offset + length > len(message):
            return ""
        raw = message[offset : offset + length]
        if unicode:
            return raw.decode("utf-16-le", errors="replace")
        return raw.decode("latin-1", errors="replace")

    return field(28), field(36)


def is_demo(domain, user):
    """Whether a parsed Type 3 message names the demo account."""
    account = user.split("@")[0].split("\\")[-1].strip().lower()
    return account == "demo"
