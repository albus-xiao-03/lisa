#!/usr/bin/env python3
"""Generate the frozen M1 contract vectors for lisa-verify.

The bytes are produced by an implementation that shares no code with Lisa's Swift codecs: Python's standard library
encodes canonical JSON, base64url and SHA-256 from the R2 plan's section 3 contract, and the OpenSSL command line
creates the synthetic P-256 keys and ECDSA signatures. lisa-verify then checks that the production Swift decoders
accept, re-encode and verify exactly these bytes and refuse the negative vectors with the expected typed failure.

Usage:
    python3 -I generate.py --work DIR --out m1-contract-vectors.json [--replace]

DIR receives the synthetic private keys. This script never deletes it: remove it yourself once generation succeeds.
Only public keys, signatures and synthetic values are written to the output. Nothing contacts a network service.
Requires Python 3.9 or later and an OpenSSL 3 command line (`openssl version`).
"""

import argparse
import base64
import copy
import hashlib
import json
import secrets
import subprocess
import sys
from pathlib import Path

FORMAT = "lisa-verify-vectors-v1"
MAX_INTEGER = 2**53 - 1
# Order of the P-256 group.
N = 0xFFFFFFFF00000000FFFFFFFFFFFFFFFFBCE6FAADA7179E84F3B9CAC2FC632551
# 2026-12-24T00:00:00Z: a fixed synthetic instant.
NOW = 1_798_070_400_000
MINUTE = 60_000
DAY = 86_400_000
ORIGIN = "https://lisa-core.example:8443"


# ---------------------------------------------------------------------------------------------------------------
# Encodings (plan section 3.2)


def b64u(data: bytes) -> str:
    """Unpadded base64url."""
    return base64.urlsafe_b64encode(data).rstrip(b"=").decode("ascii")


def b64s(data: bytes) -> str:
    """Standard padded base64, used only as the vector file's own transport encoding."""
    return base64.b64encode(data).decode("ascii")


def sha256(data: bytes) -> bytes:
    return hashlib.sha256(data).digest()


def is_key(name: str) -> bool:
    return (
        1 <= len(name) <= 64
        and "a" <= name[0] <= "z"
        and all(("a" <= c <= "z") or ("0" <= c <= "9") or c == "_" for c in name)
    )


def cj_string(text: str) -> bytes:
    out = bytearray(b'"')
    short = {0x08: b"\\b", 0x09: b"\\t", 0x0A: b"\\n", 0x0C: b"\\f", 0x0D: b"\\r"}
    for character in text:
        code = ord(character)
        if character == '"':
            out += b'\\"'
        elif character == "\\":
            out += b"\\\\"
        elif code < 0x20:
            out += short.get(code, b"\\u%04x" % code)
        else:
            out += character.encode("utf-8")
    out += b'"'
    return bytes(out)


def cj(value) -> bytes:
    """Canonical JSON: sorted ASCII keys, no whitespace, integers within 2^53-1, minimal escapes, no floats or null."""
    if isinstance(value, dict):
        keys = sorted(value)
        for key in keys:
            assert is_key(key), key
        return b"{" + b",".join(cj_string(k) + b":" + cj(value[k]) for k in keys) + b"}"
    if isinstance(value, list):
        return b"[" + b",".join(cj(v) for v in value) + b"]"
    if isinstance(value, bool):
        return b"true" if value else b"false"
    if isinstance(value, int):
        assert -MAX_INTEGER <= value <= MAX_INTEGER
        return str(value).encode("ascii")
    if isinstance(value, str):
        return cj_string(value)
    raise TypeError(type(value))


def separated(label: str, body: bytes) -> bytes:
    """Domain separation: purpose label, a zero byte, the body length as u64 big-endian, then the body."""
    return label.encode("ascii") + b"\x00" + len(body).to_bytes(8, "big") + body


def digest(label: str, body: bytes) -> str:
    return b64u(sha256(separated(label, body)))


def new_id() -> str:
    return b64u(secrets.token_bytes(16))


def rand(count: int) -> bytes:
    return secrets.token_bytes(count)


# ---------------------------------------------------------------------------------------------------------------
# Keys and signatures through the OpenSSL command line


def openssl(arguments, data=None) -> bytes:
    result = subprocess.run(["openssl", *arguments], input=data, capture_output=True, check=False)
    if result.returncode != 0:
        sys.exit("openssl %s failed: %s" % (" ".join(arguments), result.stderr.decode(errors="replace")))
    return result.stdout


def der_integer(data: bytes, offset: int):
    assert data[offset] == 0x02
    length = data[offset + 1]
    value = int.from_bytes(data[offset + 2 : offset + 2 + length], "big")
    return value, offset + 2 + length


class Key:
    created = 0

    def __init__(self, work: Path, curve: str = "prime256v1", form: str = "uncompressed"):
        Key.created += 1
        self.path = work / ("key-%03d-%s.pem" % (Key.created, curve))
        if self.path.exists():
            sys.exit("refusing to overwrite %s: use an empty work directory" % self.path)
        openssl(["ecparam", "-name", curve, "-genkey", "-noout", "-out", str(self.path)])
        self.spki = openssl(["ec", "-in", str(self.path), "-pubout", "-outform", "DER", "-conv_form", form])

    @property
    def b64(self) -> str:
        return b64u(self.spki)

    @property
    def key_id(self) -> str:
        return hashlib.sha256(self.spki).hexdigest()

    def raw_signature(self, message: bytes) -> bytes:
        """ECDSA P-256 with SHA-256 over `message`, normalized to low s, as raw r||s."""
        der = openssl(["dgst", "-sha256", "-sign", str(self.path)], data=message)
        assert der[0] == 0x30
        r, offset = der_integer(der, 2)
        s, _ = der_integer(der, offset)
        if s > N // 2:
            s = N - s
        return r.to_bytes(32, "big") + s.to_bytes(32, "big")

    def sign(self, label: str, body: dict) -> dict:
        return {"body": body, "sig": b64u(self.raw_signature(separated(label, cj(body))))}


# ---------------------------------------------------------------------------------------------------------------
# Vector collection


class Vectors:
    def __init__(self):
        self.items = []

    def add(self, vector_id, family, requirements, title, expect, **fields):
        assert all(v["id"] != vector_id for v in self.items), vector_id
        entry = {"id": vector_id, "family": family, "requirements": requirements, "title": title, "expect": expect}
        entry.update(fields)
        self.items.append(entry)


def accept(**extra):
    return dict(result="accept", **extra)


def refuse(code=None):
    return {"result": "refuse", "code": code} if code else {"result": "refuse"}


def canonical_json_vectors(v: Vectors):
    req = ["SYNC-01", "LIMIT-01"]
    positives = [
        ("CJ-A01", "empty object", b"{}"),
        ("CJ-A02", "empty array", b"[]"),
        ("CJ-A03", "nested values", cj({"a": 1, "b": [True, False], "c": {"d": "e"}})),
        ("CJ-A04", "integer bounds", cj({"a": -MAX_INTEGER, "b": MAX_INTEGER, "c": 0})),
        ("CJ-A05", "short and hexadecimal escapes", cj("\x00\x1f\b\t\n\f\r\"\\/")),
        ("CJ-A06", "raw non-ASCII UTF-8 and DEL", cj("\x7fé漢字😀")),
        ("CJ-A07", "bytewise key order", cj({"aa": 1, "a_": 2, "a": 3, "a1": 4})),
        ("CJ-A08", "nesting at depth 32", b"[" * 32 + b"]" * 32),
        ("CJ-A09", "64-byte key", cj({"k" * 64: 1})),
    ]
    for vector_id, title, data in positives:
        v.add(vector_id, "canonical_json", req, title, accept(), input=b64s(data))
    negatives = [
        ("CJ-R01", "whitespace", b"{ }", "malformed_json"),
        ("CJ-R02", "unsorted keys", b'{"b":1,"a":2}', "malformed_json"),
        ("CJ-R03", "duplicate key", b'{"a":1,"a":2}', "malformed_json"),
        ("CJ-R04", "float", b"1.0", "malformed_json"),
        ("CJ-R05", "exponent", b"1e3", "malformed_json"),
        ("CJ-R06", "negative zero", b"-0", "malformed_json"),
        ("CJ-R07", "leading zero", b"01", "malformed_json"),
        ("CJ-R08", "null", b"null", "malformed_json"),
        ("CJ-R09", "integer above 2^53-1", b"9007199254740992", "malformed_json"),
        ("CJ-R10", "integer below -(2^53-1)", b"-9007199254740992", "malformed_json"),
        ("CJ-R11", "escaped printable character", b'"\\u0041"', "malformed_json"),
        ("CJ-R12", "upper-case hexadecimal escape", b'"\\u001F"', "malformed_json"),
        ("CJ-R13", "escaped solidus", b'"\\/"', "malformed_json"),
        ("CJ-R14", "escaped surrogate pair", b'"\\ud83d\\ude00"', "malformed_json"),
        ("CJ-R15", "byte order mark", b"\xef\xbb\xbf{}", "malformed_json"),
        ("CJ-R16", "invalid UTF-8", b'"\xff"', "malformed_json"),
        ("CJ-R17", "overlong UTF-8", b'"\xc0\xaf"', "malformed_json"),
        ("CJ-R18", "UTF-8 encoded surrogate", b'"\xed\xa0\x80"', "malformed_json"),
        ("CJ-R19", "trailing value", b"{}{}", "malformed_json"),
        ("CJ-R20", "upper-case key", b'{"A":1}', "malformed_json"),
        ("CJ-R21", "key starting with a digit", b'{"1a":1}', "malformed_json"),
        ("CJ-R22", "key with a hyphen", b'{"a-b":1}', "malformed_json"),
        ("CJ-R23", "raw control character", b'"a\nb"', "malformed_json"),
        ("CJ-R24", "upper-case literal", b"TRUE", "malformed_json"),
        ("CJ-R25", "trailing comma", b"[1,]", "malformed_json"),
        ("CJ-R26", "empty input", b"", "malformed_json"),
        ("CJ-R27", "truncated object", b'{"a":', "malformed_json"),
        ("CJ-R28", "nesting at depth 33", b"[" * 33 + b"]" * 33, "limit_exceeded"),
        ("CJ-R29", "65-byte key", b'{"' + b"k" * 65 + b'":1}', "malformed_json"),
        ("CJ-R30", "escaped DEL", b'"\\u007f"', "malformed_json"),
        ("CJ-R31", "escaped newline written as hexadecimal", b'"\\u000a"', "malformed_json"),
    ]
    for vector_id, title, data, code in negatives:
        v.add(vector_id, "canonical_json", req, title, refuse(code), input=b64s(data))


def base64url_vectors(v: Vectors):
    req = ["SYNC-01"]
    for vector_id, text in [("B64-A01", ""), ("B64-A02", "AA"), ("B64-A03", "AAE"), ("B64-A04", "AQID"), ("B64-A05", "-_8")]:
        data = base64.urlsafe_b64decode(text + "=" * (-len(text) % 4))
        v.add(vector_id, "base64url", req, "decodes %r" % text, accept(bytes=data.hex()), text=text)
    for vector_id, text, title in [
        ("B64-R01", "AA==", "padding"),
        ("B64-R02", "+/8", "standard alphabet"),
        ("B64-R03", "A", "impossible length"),
        ("B64-R04", "AB", "non-zero trailing bits"),
        ("B64-R05", "AAF", "non-zero trailing bits after two bytes"),
        ("B64-R06", "AA E", "embedded space"),
        ("B64-R07", "AA\n", "line break"),
    ]:
        v.add(vector_id, "base64url", req, title, refuse("malformed_base64"), text=text)


def token_hash_vectors(v: Vectors):
    for vector_id, token in [("TOK-01", bytes(32)), ("TOK-02", rand(32))]:
        stored = sha256(b"lisa-enroll-token-v1\x00" + token)
        v.add(
            vector_id, "token_hash", ["TRUST-01", "API-02"], "Core stores only the token hash",
            accept(hash=stored.hex()), input=b64s(token))


def spki_vectors(v: Vectors, work: Path):
    req = ["TRUST-01", "SYNC-01"]
    for vector_id in ["DER-A01", "DER-A02"]:
        key = Key(work)
        v.add(vector_id, "spki", req, "uncompressed P-256 SubjectPublicKeyInfo",
              accept(fingerprint=key.key_id), input=b64s(key.spki))
    p256 = Key(work)
    for vector_id, data, title in [
        ("DER-R01", Key(work, form="compressed").spki, "compressed point"),
        ("DER-R02", Key(work, curve="secp384r1").spki, "P-384 key"),
        ("DER-R03", Key(work, curve="secp256k1").spki, "secp256k1 key"),
        ("DER-R04", Key(work, curve="prime192v1").spki, "P-192 key"),
        ("DER-R05", p256.spki[:-1], "truncated"),
        ("DER-R06", p256.spki + b"\x00", "trailing byte"),
        ("DER-R07", p256.spki[:-1] + bytes([p256.spki[-1] ^ 1]), "point not on the curve"),
        ("DER-R08", p256.spki[:27] + bytes(64), "all-zero point"),
        ("DER-R09", p256.spki[:22] + bytes([p256.spki[22] ^ 1]) + p256.spki[23:], "wrong curve identifier"),
    ]:
        v.add(vector_id, "spki", req, title, refuse("invalid_key"), input=b64s(data))


def signature_vectors(v: Vectors, work: Path):
    req = ["TRUST-02", "SYNC-01"]
    key, other = Key(work), Key(work)
    label = "lisa-receipt-v1"
    body = cj({"synthetic": "signature vector"})
    raw = key.raw_signature(separated(label, body))
    r, s = int.from_bytes(raw[:32], "big"), int.from_bytes(raw[32:], "big")
    high = r.to_bytes(32, "big") + (N - s).to_bytes(32, "big")
    cases = [
        ("SIG-A01", "low-s signature verifies", label, body, key, raw, True),
        ("SIG-R01", "high-s twin is refused", label, body, key, high, False),
        ("SIG-R02", "another purpose", "lisa-roster-v1", body, key, raw, False),
        ("SIG-R03", "changed body", label, body + b" ", key, raw, False),
        ("SIG-R04", "another key", label, body, other, raw, False),
        ("SIG-R05", "zero r", label, body, key, bytes(32) + raw[32:], False),
        ("SIG-R06", "zero s", label, body, key, raw[:32] + bytes(32), False),
        ("SIG-R07", "r equal to the group order", label, body, key, N.to_bytes(32, "big") + raw[32:], False),
    ]
    for vector_id, title, purpose, data, signer, signature, valid in cases:
        v.add(vector_id, "signature", req, title, accept(valid=valid), purpose=purpose, input=b64s(data),
              key=b64s(signer.spki), signature=b64s(signature))


def purpose_vectors(v: Vectors):
    req = ["TRUST-02", "SYNC-01"]
    longest = "lisa-" + "a" * 56 + "-v1"
    assert len(longest) == 64
    for vector_id, label, title in [
        ("PUR-A01", "lisa-receipt-v1", "a production label"),
        ("PUR-A02", "lisa-a-v0", "one-letter name, version zero"),
        ("PUR-A03", "lisa-verify-v12", "a name that starts with v"),
        ("PUR-A04", longest, "exactly 64 bytes"),
    ]:
        v.add(vector_id, "purpose", req, title, accept(), text=label)
    for vector_id, label, title in [
        ("PUR-R01", "lisa-v1", "empty name"),
        ("PUR-R02", "lisa-verify", "no version"),
        ("PUR-R03", "lisa--v1", "name is a hyphen"),
        ("PUR-R04", "lisa-a--b-v1", "double hyphen"),
        ("PUR-R05", "lisa-A-v1", "upper-case name"),
        ("PUR-R06", "lisa-a-v01", "leading zero"),
        ("PUR-R07", "lisa-a-v", "empty version"),
        ("PUR-R08", "lisa-a-v1x", "letters in the version"),
        ("PUR-R09", "lisa-\u00e9-v1", "non-ASCII name"),
        ("PUR-R10", longest[:5] + "b" + longest[5:], "65 bytes"),
        ("PUR-R11", "LISA-a-v1", "upper-case prefix"),
        ("PUR-R12", "lisa-a-", "trailing hyphen"),
    ]:
        v.add(vector_id, "purpose", req, title, refuse(), text=label)


def owner_text(obj: dict, prefix: str = "lisa-pair:4:", padded: bool = False) -> str:
    encoded = b64u(cj(obj))
    if padded:
        encoded += "=" * (-len(encoded) % 4) or "=="
    return "%s%s:%s" % (prefix, encoded, hashlib.sha256((prefix + encoded).encode()).hexdigest()[:8])


def owner_text_vectors(v: Vectors, work: Path):
    req = ["TRUST-01", "ADD1-04", "ADD1-06"]
    core, other = Key(work), Key(work)
    dataset = new_id()

    def invitation(**changes):
        token = rand(32)
        obj = {
            "class": "iphone", "core_key": core.b64, "core_key_fingerprint": core.key_id, "dataset": dataset,
            "enrollment_id": new_id(), "expires_ms": NOW + 10 * MINUTE, "leaf_pin": b64u(rand(32)), "mode": "pin",
            "name": "Synthetic Phone", "origin": ORIGIN, "token": b64u(token), "v": 4,
        }
        for key, value in changes.items():
            if value is None:
                obj.pop(key, None)
            else:
                obj[key] = value
        return obj, token

    for vector_id, title, changes in [
        ("OT-A01", "pinned-leaf invitation", {}),
        ("OT-A02", "owner CA invitation", {"mode": "ca", "ca_digest": b64u(rand(32))}),
        ("OT-A03", "bracketed IPv6 origin", {"origin": "https://[fd00::1]:8443"}),
        ("OT-A04", "IPv4 origin without a port", {"origin": "https://10.0.0.2"}),
        ("OT-A05", "iPad invitation with a UTF-8 name", {"class": "ipad", "name": "Synthétique iPad"}),
    ]:
        obj, token = invitation(**changes)
        stored = sha256(b"lisa-enroll-token-v1\x00" + token)
        v.add(vector_id, "owner_text", req, title, accept(hash=stored.hex()), text=owner_text(obj))

    good, _ = invitation()
    text = owner_text(good)
    flipped = text[:-1] + ("0" if text[-1] != "0" else "1")
    negatives = [
        ("OT-R01", "checksum mismatch", flipped, "checksum_mismatch"),
        ("OT-R02", "upper-case checksum digits", text[:-8] + "ABCDEF12", "invalid_value"),
        ("OT-R03", "unsupported prefix version", owner_text(good, prefix="lisa-pair:3:"), "unsupported_protocol"),
        ("OT-R04", "another family", owner_text(good, prefix="lisa-pear:4:"), "invalid_value"),
        ("OT-R05", "object version differs from the prefix", owner_text(invitation(v=3)[0]), "unsupported_protocol"),
        ("OT-R06", "fingerprint of another key", owner_text(invitation(core_key_fingerprint=other.key_id)[0]),
         "digest_mismatch"),
        ("OT-R07", "fingerprint without the key", owner_text(invitation(core_key=None)[0]), "missing_field"),
        ("OT-R08", "plain HTTP origin", owner_text(invitation(origin="http://lisa-core.example")[0]), "invalid_value"),
        ("OT-R09", "upper-case host", owner_text(invitation(origin="https://Lisa-Core.example")[0]), "invalid_value"),
        ("OT-R10", "origin with a path", owner_text(invitation(origin="https://lisa-core.example/x")[0]),
         "invalid_value"),
        ("OT-R11", "port with a leading zero", owner_text(invitation(origin="https://lisa-core.example:08443")[0]),
         "invalid_value"),
        ("OT-R12", "non-canonical IPv6 text", owner_text(invitation(origin="https://[fd00:0::1]")[0]), "invalid_value"),
        ("OT-R13", "CA mode without a CA digest", owner_text(invitation(mode="ca")[0]), "invalid_value"),
        ("OT-R14", "pin mode with a CA digest", owner_text(invitation(ca_digest=b64u(rand(32)))[0]), "invalid_value"),
        ("OT-R15", "31-byte token", owner_text(invitation(token=b64u(rand(31)))[0]), "malformed_base64"),
        ("OT-R16", "unknown field", owner_text(invitation(extra=1)[0]), "unknown_field"),
        ("OT-R17", "padded object", owner_text(good, padded=True), "malformed_base64"),
        ("OT-R18", "non-ASCII character", text[:20] + "é" + text[21:], "limit_exceeded"),
        ("OT-R19", "4097 bytes", "lisa-pair:4:" + "A" * (4097 - len("lisa-pair:4:") - 9) + ":00000000",
         "limit_exceeded"),
        ("OT-R20", "4096 bytes passes the size check and fails the checksum",
         "lisa-pair:4:" + "A" * (4096 - len("lisa-pair:4:") - 9) + ":00000000", "checksum_mismatch"),
        ("OT-R21", "expiry before 1970", owner_text(invitation(expires_ms=-1)[0]), "invalid_value"),
    ]
    for vector_id, title, value, code in negatives:
        v.add(vector_id, "owner_text", req, title, refuse(code), text=value)
    lengths = {item["id"]: len(item["text"].encode()) for item in v.items if item["id"] in ("OT-R19", "OT-R20")}
    assert lengths == {"OT-R19": 4097, "OT-R20": 4096}, lengths


def frame_text(obj: dict, prefix: str = "lisa-frame:1:") -> str:
    return prefix + b64u(cj(obj))


def pairing_frame_vectors(v: Vectors):
    req = ["ADD1-04", "ADD1-06", "LIMIT-01"]

    def frame(**changes):
        obj = {
            "challenge": b64u(rand(32)), "ephemeral_key_sha256": b64u(rand(32)), "expires_ms": NOW + 2 * MINUTE,
            "frame": 3, "purpose": "lisa-pairing", "role": "display", "session": new_id(), "v": 1,
        }
        obj.update(changes)
        return obj

    v.add("FR-A01", "pairing_frame", req, "display frame", accept(), text=frame_text(frame()))
    v.add("FR-A02", "pairing_frame", req, "first frame", accept(), text=frame_text(frame(frame=0)))
    text = frame_text(frame())
    for vector_id, title, value, code in [
        ("FR-R01", "another prefix", "lisa-frame:2:" + text[len("lisa-frame:1:"):], "invalid_value"),
        ("FR-R02", "version 2 object", frame_text(frame(v=2)), "unsupported_protocol"),
        ("FR-R03", "scanner role", frame_text(frame(role="scanner")), "invalid_value"),
        ("FR-R04", "another purpose", frame_text(frame(purpose="lisa-other")), "invalid_value"),
        ("FR-R05", "31-byte challenge", frame_text(frame(challenge=b64u(rand(31)))), "malformed_base64"),
        ("FR-R06", "unknown field", frame_text(frame(owner="x")), "unknown_field"),
        ("FR-R07", "negative frame number", frame_text(frame(frame=-1)), "invalid_value"),
        ("FR-R08", "1025 bytes", "lisa-frame:1:" + "A" * (1025 - len("lisa-frame:1:")), "invalid_value"),
        ("FR-R09", "1024 bytes passes the size check and fails decoding",
         "lisa-frame:1:" + "A" * (1024 - len("lisa-frame:1:") - 1) + "B", "malformed_base64"),
        ("FR-R10", "whitespace inside the JSON", "lisa-frame:1:" + b64u(b" " + cj(frame())), "malformed_json"),
    ]:
        v.add(vector_id, "pairing_frame", req, title, refuse(code), text=value)


class World:
    """One synthetic dataset: a Core key, members and their keys."""

    def __init__(self, work: Path):
        self.work = work
        self.core = Key(work)
        self.core_export = Key(work).b64
        self.dataset = new_id()
        self.epoch = new_id()
        self.pin = rand(32)

    def member(self, name: str, device_class: str):
        return {"name": name, "class": device_class, "installation": new_id(), "device": new_id(),
                "signing": Key(self.work), "transport": Key(self.work), "export": Key(self.work)}


def message_vectors(v: Vectors, world: World):
    core = world.core
    phone = world.member("Synthetic Phone", "iphone")
    mac = world.member("Synthetic Mac", "mac")

    # Enrollment request, self-signed by the device's operation key.
    attempt = b64u(rand(16))
    request_body = {
        "attempt": attempt, "certificate_sha256": b64u(rand(32)), "class": "iphone",
        "credential_verifier": b64u(rand(32)), "dataset": world.dataset, "export_key": phone["export"].b64,
        "incarnation": new_id(), "installation": phone["installation"], "issuer": core.key_id,
        "leaf_pin": b64u(world.pin), "mode": "pin", "name": phone["name"],
        "proof": {"challenge": new_id(), "kind": "bootstrap", "token": b64u(rand(32))},
        "requested_ms": NOW, "signing_key": phone["signing"].b64, "transport_key": phone["transport"].b64,
    }
    request = phone["signing"].sign("lisa-enrollment-request-v1", request_body)
    request_digest = digest("lisa-enrollment-request-digest-v1", cj(request))
    req = ["TRUST-01", "API-02", "ADD1-06"]
    v.add("ENR-A01", "message", req, "signed enrollment request", accept(digest=request_digest),
          message="enrollment_request", input=b64s(cj(request)), key=b64s(phone["signing"].spki))
    changed = copy.deepcopy(request)
    changed["body"]["requested_ms"] = NOW + 1
    v.add("ENR-R01", "message", req, "request changed after signing", refuse("invalid_signature"),
          message="enrollment_request", input=b64s(cj(changed)), key=b64s(phone["signing"].spki))
    reused = copy.deepcopy(request_body)
    reused["transport_key"] = reused["signing_key"]
    v.add("ENR-R02", "message", req, "one key in two roles", refuse("invalid_value"),
          message="enrollment_request", input=b64s(cj(phone["signing"].sign("lisa-enrollment-request-v1", reused))))
    unknown = copy.deepcopy(request_body)
    unknown["proof"]["kind"] = "password"
    v.add("ENR-R03", "message", req, "unknown proof kind", refuse(),
          message="enrollment_request", input=b64s(cj(phone["signing"].sign("lisa-enrollment-request-v1", unknown))))

    result_body = {
        "attempt": attempt, "capabilities": ["nearby_sync", "sync"], "certificate_sha256": b64u(rand(32)),
        "dataset": world.dataset, "device": phone["device"], "epoch": world.epoch,
        "export_key_id": phone["export"].key_id, "installation": phone["installation"], "issued_ms": NOW,
        "key_id": core.key_id, "request_digest": request_digest, "roster_digest": b64u(rand(32)), "roster_version": 2,
        "signing_key_id": phone["signing"].key_id, "transport_key_id": phone["transport"].key_id,
    }
    result = core.sign("lisa-enrollment-result-v1", result_body)
    v.add("ENR-A02", "message", req, "Core-signed enrollment result", accept(),
          message="enrollment_result", input=b64s(cj(result)), key=b64s(core.spki))
    # The body's key_id names the signer: any other verification key is refused before signature checks.
    v.add("ENR-R04", "message", req, "result verified with a key it does not name", refuse("unknown_key"),
          message="enrollment_result", input=b64s(cj(result)), key=b64s(phone["signing"].spki))
    v.add("ENR-R07", "message", req, "result signed by a device key in Core's name", refuse("invalid_signature"),
          message="enrollment_result", input=b64s(cj(phone["signing"].sign("lisa-enrollment-result-v1", result_body))),
          key=b64s(core.spki))
    zero = dict(result_body, roster_version=0)
    v.add("ENR-R05", "message", req, "roster version zero", refuse("invalid_value"),
          message="enrollment_result", input=b64s(cj(core.sign("lisa-enrollment-result-v1", zero))))
    unsorted = dict(result_body, capabilities=["sync", "nearby_sync"])
    v.add("ENR-R06", "message", req, "unsorted capabilities", refuse("invalid_value"),
          message="enrollment_result", input=b64s(cj(core.sign("lisa-enrollment-result-v1", unsorted))))

    # Greetings between two members over an established channel.
    summary = {"epoch": world.epoch, "head_confirmation": 0, "head_position": 10, "roster_digest": b64u(rand(32)),
               "roster_version": 1}
    greeting = {
        "dataset": world.dataset, "exporter": b64u(rand(32)), "features": ["operations.1", "trust_refresh.1"],
        "key_id": phone["signing"].key_id, "protocol": 2, "receiver": mac["installation"],
        "receiver_nonce": b64u(rand(32)), "receiver_trust": summary, "role": "initiator",
        "sender": phone["installation"], "sender_nonce": b64u(rand(32)), "sender_trust": summary, "sent_ms": NOW,
    }
    req = ["NEAR-01", "TRUST-02", "ADD1-03"]

    def greet(name, label, body, **extra):
        return dict(message=name, input=b64s(cj(phone["signing"].sign(label, body))), **extra)

    v.add("GR-A01", "message", req, "initiator greeting", accept(),
          **greet("initiator_greeting", "lisa-greeting-initiator-v1", greeting, key=b64s(phone["signing"].spki)))
    responder = dict(greeting, role="responder")
    v.add("GR-A02", "message", req, "responder greeting", accept(),
          **greet("responder_greeting", "lisa-greeting-responder-v1", responder, key=b64s(phone["signing"].spki)))
    v.add("GR-R01", "message", req, "responder greeting read as an initiator greeting", refuse("binding_mismatch"),
          **greet("initiator_greeting", "lisa-greeting-responder-v1", responder))
    v.add("GR-R02", "message", req, "protocol 1", refuse("unsupported_protocol"),
          **greet("initiator_greeting", "lisa-greeting-initiator-v1", dict(greeting, protocol=1)))
    v.add("GR-R03", "message", req, "reflected greeting", refuse("binding_mismatch"),
          **greet("initiator_greeting", "lisa-greeting-initiator-v1", dict(greeting, receiver=phone["installation"])))
    v.add("GR-R04", "message", req, "unsorted features", refuse("invalid_value"),
          **greet("initiator_greeting", "lisa-greeting-initiator-v1", dict(greeting, features=["trust_refresh", "sync"])))
    v.add("GR-R05", "message", req, "greeting purpose used for the other role", refuse("invalid_signature"),
          **greet("initiator_greeting", "lisa-greeting-responder-v1", greeting, key=b64s(phone["signing"].spki)))

    # Receipts.
    receipt = {"dataset": world.dataset, "epoch": world.epoch, "issued_ms": NOW, "key_id": core.key_id,
               "operation_digest": b64u(rand(32)), "operation_id": new_id(), "outcome": "accepted", "position": 42}
    req = ["SYNC-03", "SYNC-04"]

    def signed_receipt(body):
        return b64s(cj(core.sign("lisa-receipt-v1", body)))

    v.add("RC-A01", "message", req, "accepted receipt", accept(), message="receipt", input=signed_receipt(receipt),
          key=b64s(core.spki))
    conflicted = dict(receipt, outcome="accepted_with_conflict", conflicts=["idea-0001", "idea-0002"])
    v.add("RC-A02", "message", req, "accepted with conflicts", accept(), message="receipt",
          input=signed_receipt(conflicted), key=b64s(core.spki))
    rejected = dict(receipt, outcome="rejected", reason="stale_base", remedy="Refresh, then retry the edit.")
    v.add("RC-A03", "message", req, "rejected with a reason", accept(), message="receipt",
          input=signed_receipt(rejected), key=b64s(core.spki))
    for vector_id, title, body, code in [
        ("RC-R01", "rejected without a reason", dict(receipt, outcome="rejected"), "invalid_value"),
        ("RC-R02", "accepted with a reason", dict(receipt, reason="stale_base", remedy="Retry."), "invalid_value"),
        ("RC-R03", "unsorted conflicts", dict(conflicted, conflicts=["idea-0002", "idea-0001"]), "invalid_value"),
        ("RC-R04", "conflict outcome without conflicts", dict(receipt, outcome="accepted_with_conflict"),
         "invalid_value"),
    ]:
        v.add(vector_id, "message", req, title, refuse(code), message="receipt", input=signed_receipt(body))
    v.add("RC-R05", "message", req, "receipt signed by a member", refuse("invalid_signature"), message="receipt",
          input=b64s(cj(phone["signing"].sign("lisa-receipt-v1", receipt))), key=b64s(core.spki))

    # Section 3.4 final non-application proof.
    proof = {
        "body_digest": b64u(rand(32)), "challenge": b64u(rand(32)), "covered_position": 50, "dataset": world.dataset,
        "effective_position": 40, "epoch": world.epoch, "head_confirmation": 0, "incarnation": new_id(),
        "issued_ms": NOW, "key_id": core.key_id, "operation_id": new_id(), "origin": mac["installation"],
        "origin_key_id": mac["signing"].key_id, "requester": phone["installation"],
        "revocation": {"roster_digest": b64u(rand(32)), "roster_version": 3}, "sequence": 7,
    }
    req = ["SYNC-03", "SYNC-07", "API-02"]

    def signed_proof(body):
        return b64s(cj(core.sign("lisa-final-non-application-v1", body)))

    v.add("FNA-A01", "message", req, "final non-application proof", accept(), message="final_non_application",
          input=signed_proof(proof), key=b64s(core.spki))
    for vector_id, title, body, code in [
        ("FNA-R01", "requester is the origin", dict(proof, requester=mac["installation"]), "binding_mismatch"),
        ("FNA-R02", "coverage before the revocation", dict(proof, covered_position=39), "invalid_value"),
        ("FNA-R03", "sequence zero", dict(proof, sequence=0), "invalid_value"),
    ]:
        v.add(vector_id, "message", req, title, refuse(code), message="final_non_application",
              input=signed_proof(body))
    v.add("FNA-R04", "message", req, "proof verified with a key it does not name", refuse("unknown_key"),
          message="final_non_application", input=signed_proof(proof), key=b64s(mac["signing"].spki))
    v.add("FNA-R05", "message", req, "proof signed by a member key in Core's name", refuse("invalid_signature"),
          message="final_non_application",
          input=b64s(cj(mac["signing"].sign("lisa-final-non-application-v1", proof))), key=b64s(core.spki))


def member_entry(member, status="active", revoked_at=None, key_from=0):
    entry = {
        "capabilities": [], "class": member["class"], "device": member["device"],
        "export_key": member["export"].b64, "installation": member["installation"], "name": member["name"],
        "signing_keys": [{"from": key_from, "key": member["signing"].b64}], "status": status,
        "transport_leaves": [{"not_after_ms": NOW + 365 * DAY, "spki_sha256": b64u(sha256(member["transport"].spki))}],
    }
    if revoked_at is not None:
        entry["revoked_at"] = revoked_at
    return entry


def by_installation(entries):
    return sorted(entries, key=lambda e: base64.urlsafe_b64decode(e["installation"] + "=="))


def roster_body(world: World, version, position, members, epoch=None, head_confirmation=0, policy=1, dataset=None,
                core=None, keys=None, signer=None):
    """A roster body; `keys` replaces the one-key Core history and `signer` names the signing key."""
    core = core or world.core
    return {
        "capabilities": ["nearby_sync", "sync"],
        "core": {"export_key": world.core_export, "origin": ORIGIN,
                 "signing_keys": keys or [{"from": 0, "key": core.b64}], "tls_pins": [b64u(world.pin)]},
        "dataset": dataset or world.dataset, "epoch": epoch or world.epoch, "head_confirmation": head_confirmation,
        "issued_ms": NOW, "key_id": (signer or core).key_id, "max_age_s": 30 * 86_400,
        "members": by_installation(members), "policy": policy, "position": position, "version": version,
    }


def trust_vectors(v: Vectors, world: World):
    core = world.core
    phone = world.member("Synthetic Phone", "iphone")
    mac = world.member("Synthetic Mac", "mac")
    ipad = world.member("Synthetic iPad", "ipad")
    forger = Key(world.work)

    def update(body, signer=None, head=None, continuity=()):
        out = {"continuity": list(continuity), "roster": (signer or core).sign("lisa-roster-v1", body)}
        if head is not None:
            out["recovery_head"] = head
        return b64s(cj(out))

    v1 = roster_body(world, 1, 10, [member_entry(phone)])
    v2 = roster_body(world, 2, 20, [member_entry(phone), member_entry(mac)])
    v2_other = roster_body(world, 2, 20, [member_entry(phone), member_entry(ipad)])
    v3_revoked = roster_body(world, 3, 30, [member_entry(phone), member_entry(mac, "revoked", 25)])
    v3_missing = roster_body(world, 3, 30, [member_entry(phone)])
    v3_policy = roster_body(world, 3, 30, [member_entry(phone), member_entry(mac)], policy=0)
    other_dataset = roster_body(world, 3, 30, [member_entry(phone), member_entry(mac)], dataset=new_id())
    v3_backwards = roster_body(world, 3, 15, [member_entry(phone), member_entry(mac)])
    moved_device = dict(member_entry(mac), device=new_id())
    v3_device = roster_body(world, 3, 30, [member_entry(phone), moved_device])

    epoch2 = new_id()
    v4 = roster_body(world, 4, 40, [member_entry(phone), member_entry(mac)], epoch=epoch2, head_confirmation=1)

    def head(roster, ancestors, superseded=(), epoch=epoch2, signer=None, replay=None, issued=NOW):
        """A signed head; `superseded` is written in the order given."""
        signer = signer or core
        body = {"ancestors": list(ancestors), "confirmation": 1, "dataset": world.dataset, "epoch": epoch,
                "issued_ms": issued, "key_id": signer.key_id, "replay_manifest_digest": replay or b64u(rand(32)),
                "roster_digest": digest("lisa-roster-digest-v1", cj(roster)), "roster_version": roster["version"],
                "superseded": list(superseded)}
        return signer.sign("lisa-recovery-head-v1", body)

    good_head = head(v4, [world.epoch])
    unrelated_head = head(v4, [new_id()])

    def chain(vector_id, title, requirements, steps, anchor=None):
        v.add(vector_id, "trust", requirements, title, accept(), anchor=b64s((anchor or core).spki),
              dataset=world.dataset, steps=[{"update": u, "expect": e} for u, e in steps])

    install, current = {"result": "install"}, {"result": "current"}
    l16 = ["TRUST-02", "TRUST-03", "L16"]
    chain("TR-01", "install, repeat and extend the roster", ["TRUST-03"],
          [(update(v1), install), (update(v2), install), (update(v2), current)])
    chain("TR-02", "a different roster with a held version", l16,
          [(update(v1), install), (update(v2), install), (update(v2_other), refuse("divergent_version"))])
    chain("TR-03", "roster rollback", l16, [(update(v1), install), (update(v2), install), (update(v1), refuse("rollback"))])
    chain("TR-04", "roster for another dataset", l16,
          [(update(v1), install), (update(other_dataset), refuse("dataset_mismatch"))])
    chain("TR-05", "forged roster signature", l16,
          [(update(v1), install), (b64s(cj({"continuity": [], "roster": {
              "body": v2, "sig": b64u(forger.raw_signature(separated("lisa-roster-v1", cj(v2))))}})),
            refuse("invalid_signature"))])
    chain("TR-06", "revocation installs; disappearance is refused", l16,
          [(update(v1), install), (update(v2), install), (update(v3_missing), refuse("binding_mismatch")),
           (update(v3_revoked), install)])
    chain("TR-07", "policy version rollback", l16,
          [(update(v2), install), (update(v3_policy), refuse("rollback"))])
    chain("TR-08", "position moves backwards within the epoch", l16,
          [(update(v2), install), (update(v3_backwards), refuse("rollback"))])
    chain("TR-09", "an installation changes device identity", l16,
          [(update(v2), install), (update(v3_device), refuse("identity_conflict"))])
    chain("TR-10", "recovery proof continues the lineage", ["TRUST-03", "CORE-06"],
          [(update(v2), install), (update(v4, head=good_head), install)])
    chain("TR-11", "new epoch without its recovery head", ["TRUST-03", "CORE-06", "L16"],
          [(update(v2), install), (update(v4), refuse("epoch_mismatch"))])
    chain("TR-12", "recovery head of an unrelated lineage", ["TRUST-03", "CORE-06", "L16"],
          [(update(v2), install), (update(v4, head=unrelated_head), refuse("epoch_mismatch"))])
    chain("TR-13", "first trust from a roster that needs a head", ["TRUST-03", "CORE-06"],
          [(update(v4), refuse("epoch_mismatch"))])
    chain("TR-14", "first trust from a roster of another Core key", ["TRUST-01", "TRUST-02", "L16"],
          [(update(roster_body(world, 1, 10, [member_entry(phone)], core=forger), signer=forger),
            refuse("unknown_key"))])
    chain("TR-15", "first trust from a roster forged in the anchored Core's name", ["TRUST-01", "TRUST-02", "L16"],
          [(update(roster_body(world, 1, 10, [member_entry(phone)]), signer=forger), refuse("invalid_signature"))])

    # Core signer rotation (plan section 4.5): both keys sign the continuity statement, a retired key never signs a new
    # epoch, a recovery head is signed by its roster's signer and a held head survives being forwarded unchanged.
    successor = Key(world.work)

    def continuity(old, new, effective, epoch=None):
        body = {"dataset": world.dataset, "effective_position": effective, "epoch": epoch or world.epoch,
                "issued_ms": NOW, "new_key": new.b64, "old_key_id": old.key_id}
        message = separated("lisa-signer-continuity-v1", cj(body))
        return {"body": body, "new_sig": b64u(new.raw_signature(message)), "old_sig": b64u(old.raw_signature(message))}

    def rotated(at):
        return [{"from": 0, "key": core.b64, "until": at}, {"from": at, "key": successor.b64}]

    pair = [member_entry(phone), member_entry(mac)]
    with_ipad = pair + [member_entry(ipad)]
    rotation = continuity(core, successor, 15)
    r2 = roster_body(world, 2, 20, pair, keys=rotated(15), signer=successor)
    r3 = roster_body(world, 3, 30, pair, keys=rotated(15), signer=successor)
    rotation_reqs = ["TRUST-02", "TRUST-03", "ADD1-06"]
    chain("TR-16", "Core signer rotation with continuity from both keys", rotation_reqs,
          [(update(v1), install), (update(r2, signer=successor, continuity=[rotation]), install),
           (update(r3, signer=successor), install)])
    chain("TR-17", "a Core key added without continuity", rotation_reqs + ["L16"],
          [(update(v1), install), (update(r2, signer=successor), refuse("unknown_key"))])
    chain("TR-18", "a rotation stated for another lineage", rotation_reqs + ["L16"],
          [(update(v1), install),
           (update(r2, signer=successor, continuity=[continuity(core, successor, 15, epoch=new_id())]),
            refuse("epoch_mismatch"))])

    epoch3 = new_id()
    stolen_epoch = roster_body(world, 4, 10, with_ipad, keys=rotated(15), signer=core, epoch=epoch3,
                               head_confirmation=1)
    stolen_same = roster_body(world, 4, 10, with_ipad, keys=rotated(15), signer=core)
    rewound = roster_body(world, 4, 10, pair, keys=rotated(15), signer=successor, epoch=epoch3, head_confirmation=1)
    recovered = roster_body(world, 4, 40, pair, keys=rotated(15), signer=successor, epoch=epoch3,
                            head_confirmation=1)
    chain("TR-19", "a retired Core key signs a new epoch or an earlier position", rotation_reqs + ["CORE-06", "L16"],
          [(update(v1), install), (update(r2, signer=successor, continuity=[rotation]), install),
           (update(stolen_epoch, signer=core, head=head(stolen_epoch, [world.epoch], epoch=epoch3)),
            refuse("unknown_key")),
           (update(stolen_same, signer=core), refuse("rollback")),
           (update(rewound, signer=successor,
                   head=head(rewound, [world.epoch], epoch=epoch3, signer=successor)), refuse("unknown_key")),
           (update(recovered, signer=successor,
                   head=head(recovered, [world.epoch], epoch=epoch3, signer=successor)), install)])

    # A head confirmed before the rotation and re-issued by the new key at the same confirmation.
    replay = b64u(rand(32))
    late = continuity(core, successor, 45, epoch=epoch2)
    v4_head = head(v4, [world.epoch], replay=replay)
    r5 = roster_body(world, 5, 50, pair, keys=rotated(45), signer=successor, epoch=epoch2, head_confirmation=1)
    r6 = roster_body(world, 6, 60, pair, keys=rotated(45), signer=successor, epoch=epoch2, head_confirmation=1)
    chain("TR-20", "first trust after a rotation needs the head re-issued by the new key", rotation_reqs + ["CORE-06"],
          [(update(r5, signer=successor, continuity=[late], head=v4_head), refuse("unknown_key")),
           (update(r5, signer=successor, continuity=[late],
                   head=head(v4, [world.epoch], signer=successor, replay=replay, issued=NOW + MINUTE)), install)])
    chain("TR-21", "a held head forwarded unchanged survives the rotation; another head is re-issued",
          rotation_reqs + ["CORE-06", "L16"],
          [(update(v4, head=v4_head), install),
           (update(r5, signer=successor, continuity=[late], head=v4_head), install),
           (update(r6, signer=successor, head=head(v4, [world.epoch], replay=replay, issued=NOW + MINUTE)),
            refuse("unknown_key")),
           (update(r6, signer=successor, head=head(v4, [world.epoch], signer=successor, issued=NOW + MINUTE)),
            refuse("divergent_version")),
           (update(r6, signer=successor,
                   head=head(r6, [world.epoch], signer=successor, replay=replay, issued=NOW + MINUTE)), install)])
    chain("TR-22", "a key the anchor retired cannot sign first trust", ["TRUST-01", "TRUST-02", "L16"],
          [(update(roster_body(world, 2, 10, pair, keys=rotated(15), signer=core), signer=core),
            refuse("unknown_key")),
           (update(r2, signer=successor), install)], anchor=successor)

    # Recovery head codec vectors.
    req = ["TRUST-03", "CORE-06"]
    v.add("RH-A01", "message", req, "recovery head", accept(), message="recovery_head", input=b64s(cj(good_head)),
          key=b64s(core.spki))
    own = head(v4, [world.epoch, epoch2])
    v.add("RH-R01", "message", req, "lineage repeats its own epoch", refuse("invalid_value"),
          message="recovery_head", input=b64s(cj(own)))
    ordered = sorted([new_id(), new_id()], key=lambda e: base64.urlsafe_b64decode(e + "=="))
    v.add("RH-A02", "message", req, "recovery head superseding two heads", accept(), message="recovery_head",
          input=b64s(cj(head(v4, [world.epoch], superseded=ordered))), key=b64s(core.spki))
    v.add("RH-R02", "message", req, "superseded epochs out of order", refuse("invalid_value"),
          message="recovery_head", input=b64s(cj(head(v4, [world.epoch], superseded=list(reversed(ordered))))))

    # Roster codec vectors with their digests.
    req = ["TRUST-03", "LIMIT-01"]
    signed_v2 = core.sign("lisa-roster-v1", v2)
    v.add("RO-A01", "message", req, "signed roster and its digest",
          accept(digest=digest("lisa-roster-digest-v1", cj(v2))), message="roster", input=b64s(cj(signed_v2)),
          key=b64s(core.spki))
    unsorted = dict(v2, members=list(reversed(v2["members"])))
    v.add("RO-R01", "message", req, "members out of order", refuse("invalid_value"), message="roster",
          input=b64s(cj(core.sign("lisa-roster-v1", unsorted))))
    v.add("RO-R02", "message", req, "maximum age below one minute", refuse("invalid_value"), message="roster",
          input=b64s(cj(core.sign("lisa-roster-v1", dict(v2, max_age_s=59)))))
    many = [member_entry(world.member("Synthetic Device %02d" % i, "mac")) for i in range(11)]
    v.add("RO-R03", "message", ["LIMIT-01", "L32"], "eleven active members", refuse("limit_exceeded"),
          message="roster",
          input=b64s(cj(core.sign("lisa-roster-v1", roster_body(world, 5, 50, many)))))

    # Operations, membership authorization and replay identity.
    incarnation = new_id()

    def operation(member, sequence=1, payload=None, operation_id=None, dataset=None, **changes):
        payload = payload if payload is not None else {"original_text": "Synthetic idea", "summary": "Synthetic"}
        body = {
            "audit_ms": NOW, "dataset": dataset or world.dataset, "dependencies": [], "entity_id": "idea-0001",
            "entity_type": "idea", "incarnation": incarnation, "key_id": member["signing"].key_id, "observed": [],
            "operation_id": operation_id or new_id(), "origin": member["installation"], "payload": payload,
            "payload_digest": digest("lisa-payload-v1", cj(payload)), "policy": 1, "protocol": 2,
            "recovery_head": {"confirmation": 0, "epoch": world.epoch}, "schema": 1, "sequence": sequence,
            "verb": "create",
        }
        body.update(changes)
        return body

    def signed_op(member, body, signer=None):
        return b64s(cj((signer or member["signing"]).sign("lisa-operation-v1", body)))

    req = ["SYNC-01", "SYNC-02", "LIMIT-01"]
    base = operation(phone)
    v.add("OP-A01", "message", req, "signed idea creation and its digest",
          accept(digest=digest("lisa-operation-body-v1", cj(base))), message="operation",
          input=signed_op(phone, base), key=b64s(phone["signing"].spki))
    at_limit = {"notes": "n" * 16_339, "original_text": "o" * 49_152, "summary": "s"}
    over_limit = dict(at_limit, notes="n" * 16_340)
    assert len(cj(at_limit)) == 65_536 and len(cj(over_limit)) == 65_537
    v.add("OP-A02", "message", ["LIMIT-01", "L32"], "payload of exactly 64 KiB", accept(), message="operation",
          input=signed_op(phone, operation(phone, payload=at_limit)), key=b64s(phone["signing"].spki))
    v.add("OP-R01", "message", ["LIMIT-01", "L32"], "payload one byte over 64 KiB", refuse("limit_exceeded"),
          message="operation", input=signed_op(phone, operation(phone, payload=over_limit)))
    v.add("OP-R02", "message", ["SYNC-02", "L05"], "payload digest of other content", refuse("digest_mismatch"),
          message="operation", input=signed_op(phone, dict(base, payload_digest=digest("lisa-payload-v1", b"{}"))))
    v.add("OP-R03", "message", req, "schema 2", refuse("unsupported_schema"), message="operation",
          input=signed_op(phone, dict(base, schema=2)))
    v.add("OP-R04", "message", req, "protocol 1", refuse("unsupported_protocol"), message="operation",
          input=signed_op(phone, dict(base, protocol=1)))
    dependencies = sorted(
        ({"digest": b64u(rand(32)), "operation": new_id()} for _ in range(33)),
        key=lambda d: base64.urlsafe_b64decode(d["operation"] + "=="))
    v.add("OP-R05", "message", ["LIMIT-01", "L32"], "33 immediate dependencies", refuse("limit_exceeded"),
          message="operation", input=signed_op(phone, dict(base, dependencies=dependencies)))
    v.add("OP-A03", "message", ["LIMIT-01", "L32"], "32 immediate dependencies", accept(), message="operation",
          input=signed_op(phone, dict(base, dependencies=dependencies[:32])), key=b64s(phone["signing"].spki))
    v.add("OP-R06", "message", req, "verb outside the catalogue", refuse("invalid_value"), message="operation",
          input=signed_op(phone, dict(base, verb="accept")))
    duplicate = cj(phone["signing"].sign("lisa-operation-v1", base))
    duplicate = duplicate.replace(b'"audit_ms":', b'"audit_ms":1,"audit_ms":', 1)
    v.add("OP-R07", "message", ["SYNC-01"], "duplicate key", refuse("malformed_json"), message="operation",
          input=b64s(duplicate))
    v.add("OP-R08", "message", ["SYNC-01", "L16"], "operation signed by another key", refuse("invalid_signature"),
          message="operation", input=signed_op(phone, base, signer=forger), key=b64s(phone["signing"].spki))

    # Membership authorization against verified trust.
    req = ["TRUST-03", "L16"]
    trust_v2 = [update(v2)]
    trust_v3 = [update(v2), update(v3_revoked)]

    def authorize(vector_id, title, steps, op, expect):
        v.add(vector_id, "authorization", req, title, expect, anchor=b64s(core.spki), dataset=world.dataset,
              updates=steps, input=op)

    authorize("AU-A01", "member's operation", trust_v2, signed_op(mac, operation(mac)), accept())
    authorize("AU-R01", "revoked origin", trust_v3, signed_op(mac, operation(mac)), refuse("revoked"))
    authorize("AU-R02", "unknown origin", trust_v2, signed_op(ipad, operation(ipad)), refuse("not_a_member"))
    authorize("AU-R03", "forged member signature", trust_v2, signed_op(mac, operation(mac), signer=forger),
              refuse("invalid_signature"))
    other = new_id()
    authorize("AU-R04", "operation for another dataset", trust_v2, signed_op(mac, operation(mac, dataset=other)),
              refuse("dataset_mismatch"))

    # Replay identity (L05): one ID and one dot, each bound to the first body.
    first_id = new_id()
    first = operation(phone, sequence=1, operation_id=first_id)
    changed = operation(phone, sequence=1, operation_id=first_id,
                        payload={"original_text": "Changed idea", "summary": "Synthetic"})
    same_dot = operation(phone, sequence=1)
    moved = operation(phone, sequence=3, operation_id=first_id)
    later = operation(phone, sequence=2)
    steps = [
        (first, "new"), (first, "duplicate"), (changed, "identity_conflict"), (same_dot, "identity_conflict"),
        (moved, "identity_conflict"), (later, "new"), (later, "duplicate"),
    ]
    v.add("RP-01", "replay", ["SYNC-02", "L05"], "operation ID and dot reuse", accept(),
          steps=[{"input": signed_op(phone, body), "digest": digest("lisa-operation-body-v1", cj(body)),
                  "expect": {"result": outcome}} for body, outcome in steps])


def negotiation_vectors(v: Vectors):
    """Version and feature negotiation (plan sections 3.2 and 5.1): this build's offer against Core's capabilities
    document or a peer's nearby hello. Accepted vectors give the agreed session as "protocol;schema;features"."""
    dataset, epoch = new_id(), new_id()
    member = {"supported": ["changes.1", "operations.1", "receipts.1"], "required": ["operations.1"]}

    def capabilities(**changes):
        document = {
            "dataset": dataset, "epoch": epoch, "features": ["future.1", "operations.1", "receipts.1"],
            "head_confirmation": 0, "head_position": 42, "legacy": "closed",
            "limits": {"batch_bytes": 524288, "batch_operations": 100, "payload_bytes": 65536},
            "protocols": [2], "readiness": {"sync": "ready"}, "required_features": ["operations.1"], "schemas": [1],
        }
        document.update(changes)
        return b64s(cj(document))

    def hello(**changes):
        document = {
            "dataset": dataset, "features": ["operations.1", "trust_refresh.1"], "installation": new_id(),
            "nonce": b64u(rand(32)), "protocol": 2, "required_features": [], "role": "responder", "schemas": [1],
            "trust": {"epoch": epoch, "head_confirmation": 0, "head_position": 42, "roster_digest": b64u(rand(32)),
                      "roster_version": 3},
        }
        document.update(changes)
        return b64s(cj(document))

    req = ["API-01"]
    peer = {"supported": ["operations.1", "receipts.1", "trust_refresh.1"], "required": []}
    for vector_id, title, message, document, local, expect in [
        ("NEG-A01", "member and Core agree; Core's unknown optional feature is ignored", "capabilities",
         capabilities(), member, accept(session="2;1;operations.1,receipts.1")),
        ("NEG-A02", "Core that also lists a later protocol negotiates protocol 2", "capabilities",
         capabilities(protocols=[2, 3]), member, accept(session="2;1;operations.1,receipts.1")),
        ("NEG-A03", "the highest common operation schema is chosen", "capabilities",
         capabilities(schemas=[1, 2]), member, accept(session="2;1;operations.1,receipts.1")),
        ("NEG-A04", "nearby peers agree on their common features", "nearby_hello",
         hello(), peer, accept(session="2;1;operations.1,trust_refresh.1")),
        ("NEG-R01", "Core offering only protocol 1 is a downgrade", "capabilities",
         capabilities(protocols=[1]), member, refuse("downgrade_refused")),
        ("NEG-R02", "Core offering only a later protocol", "capabilities",
         capabilities(protocols=[3]), member, refuse("unsupported_protocol")),
        ("NEG-R03", "no common operation schema", "capabilities",
         capabilities(schemas=[2]), member, refuse("unsupported_schema")),
        ("NEG-R04", "Core requires a feature this build does not define", "capabilities",
         capabilities(required_features=["future.1"]), member, refuse("unsupported_feature")),
        ("NEG-R05", "this build requires a feature Core lacks", "capabilities",
         capabilities(), dict(member, required=["changes.1"]), refuse("unsupported_feature")),
        ("NEG-R06", "a local offer naming an undefined feature is refused", "capabilities",
         capabilities(), dict(member, supported=["future.1", "operations.1"]), refuse("unsupported_feature")),
        ("NEG-R07", "repeated protocol versions", "capabilities",
         capabilities(protocols=[2, 2]), member, refuse("invalid_value")),
        ("NEG-R08", "unsorted features", "capabilities",
         capabilities(features=["receipts.1", "operations.1"]), member, refuse("invalid_value")),
        ("NEG-R09", "a feature name outside the feature alphabet", "capabilities",
         capabilities(features=["Operations.1", "operations.1"]), member, refuse("invalid_value")),
        ("NEG-R10", "an unknown capabilities field", "capabilities",
         capabilities(compression="none"), member, refuse("unknown_field")),
        ("NEG-R11", "a nearby peer offering protocol 1 is a downgrade", "nearby_hello",
         hello(protocol=1), peer, refuse("downgrade_refused")),
        ("NEG-R12", "a nearby peer requiring a feature it does not list", "nearby_hello",
         hello(required_features=["receipts.1"]), peer, refuse("invalid_value")),
        ("NEG-R13", "a nearby peer requiring a feature this side lacks", "nearby_hello",
         hello(features=["operations.1", "relay.1"], required_features=["relay.1"]), peer,
         refuse("unsupported_feature")),
    ]:
        v.add(vector_id, "negotiation", req, title, expect, message=message, input=document, local=local)


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--work", required=True, type=Path, help="directory for synthetic private keys")
    parser.add_argument("--out", required=True, type=Path, help="vector file to write")
    parser.add_argument("--replace", action="store_true", help="replace an existing vector file")
    arguments = parser.parse_args()
    if arguments.out.exists() and not arguments.replace:
        sys.exit("%s exists; pass --replace to regenerate it" % arguments.out)
    arguments.work.mkdir(parents=True, exist_ok=True)
    if any(arguments.work.iterdir()):
        sys.exit("%s is not empty" % arguments.work)

    vectors = Vectors()
    canonical_json_vectors(vectors)
    base64url_vectors(vectors)
    token_hash_vectors(vectors)
    spki_vectors(vectors, arguments.work)
    signature_vectors(vectors, arguments.work)
    purpose_vectors(vectors)
    owner_text_vectors(vectors, arguments.work)
    pairing_frame_vectors(vectors)
    message_vectors(vectors, World(arguments.work))
    trust_vectors(vectors, World(arguments.work))
    negotiation_vectors(vectors)
    # Encoded boundaries just at and just above a limit also belong to the L32 acceptance case.
    boundaries = {"CJ-A08", "CJ-R28", "OT-R19", "OT-R20", "FR-R08", "FR-R09"}
    for vector in vectors.items:
        if vector["id"] in boundaries:
            vector["requirements"] = vector["requirements"] + ["L32"]
            boundaries.discard(vector["id"])
    assert not boundaries, boundaries

    document = {
        "format": FORMAT,
        "contract": {"protocol": 2, "operation_schema": 1},
        "generator": "Harness/Fixtures/vectors/generate.py (Python standard library and the OpenSSL command line)",
        "openssl": openssl(["version"]).decode().strip(),
        "synthetic": True,
        "vectors": vectors.items,
    }
    data = (json.dumps(document, indent=1, sort_keys=True, ensure_ascii=True) + "\n").encode("ascii")
    arguments.out.write_bytes(data)
    manifest = arguments.out.with_name("MANIFEST.sha256")
    manifest.write_text("%s  %s\n" % (hashlib.sha256(data).hexdigest(), arguments.out.name))
    print("%d vectors written to %s" % (len(vectors.items), arguments.out))


if __name__ == "__main__":
    main()
