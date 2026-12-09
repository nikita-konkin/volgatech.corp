"""Tests for the NTLM challenge and account parsing."""

import base64
import struct

import ntlm
from support import type3


def test_the_challenge_is_a_type_two_message_naming_marstu():
    message = base64.b64decode(ntlm.challenge())
    assert (message[:8] == ntlm.SIGNATURE
            and struct.unpack("<I", message[8:12])[0] == 2)


def test_the_challenge_target_name_is_the_netbios_domain():
    message = base64.b64decode(ntlm.challenge("MARSTU"))
    length = struct.unpack("<H", message[12:14])[0]
    offset = struct.unpack("<I", message[16:20])[0]
    assert message[offset : offset + length].decode("utf-16-le") == "MARSTU"


def test_parse_user_reads_the_domain_and_user_back_out():
    token = type3("MARSTU", "demo")
    assert ntlm.parse_user(token) == ("MARSTU", "demo")


def test_is_demo_accepts_the_domain_account_form():
    assert ntlm.is_demo("MARSTU", "demo") is True


def test_is_demo_accepts_the_upn_form():
    assert ntlm.is_demo("", "demo@marstu.net") is True


def test_is_demo_rejects_another_account():
    assert ntlm.is_demo("MARSTU", "someone") is False
