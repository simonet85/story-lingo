from __future__ import annotations

from server.app.passwords import hash_password, verify_password


def test_hash_is_salted_and_verifies() -> None:
    first = hash_password("correct horse battery")
    second = hash_password("correct horse battery")

    assert first != second
    assert first.startswith("scrypt$16384$8$1$")
    assert verify_password("correct horse battery", first)
    assert verify_password("correct horse battery", second)


def test_wrong_password_is_rejected() -> None:
    encoded = hash_password("correct horse battery")

    assert not verify_password("wrong password", encoded)
    assert not verify_password("", encoded)


def test_malformed_hashes_are_rejected() -> None:
    for encoded in (
        "",
        "plain-text",
        "bcrypt$16384$8$1$c2FsdA==$aGFzaA==",
        "scrypt$1024$8$1$c2FsdA==$aGFzaA==",
        "scrypt$16384$8$1$***$***",
    ):
        assert not verify_password("correct horse battery", encoded)
