from __future__ import annotations

import time

import jwt
from fastapi.testclient import TestClient
from sqlalchemy import select

from server.app.auth import (
    AUTH_AUDIENCE,
    AUTH_ISSUER,
    AUTH_TOKEN_TTL_SECONDS,
)
from server.app.config import Settings
from server.app.main import create_app
from server.app.models import UserAccount
from server.tests.support import NATIVE_SECRET


def _register(
    client: TestClient,
    email: str = "reader@example.com",
    password: str = "correct horse",
):
    return client.post(
        "/v1/auth/register", json={"email": email, "password": password}
    )


def _login(
    client: TestClient,
    email: str = "reader@example.com",
    password: str = "correct horse",
):
    return client.post(
        "/v1/auth/login", json={"email": email, "password": password}
    )


def test_register_creates_a_native_session(client) -> None:
    response = _register(client)

    assert response.status_code == 201, response.text
    body = response.json()
    assert body["mode"] == "native"
    assert body["tokenType"] == "bearer"
    assert body["expiresIn"] == AUTH_TOKEN_TTL_SECONDS
    assert body["user"]["email"] == "reader@example.com"
    assert body["user"]["id"].startswith("usr_")
    assert "password" not in body
    assert "password_hash" not in body

    token = body["accessToken"]
    me = client.get(
        "/v1/auth/me", headers={"Authorization": f"Bearer {token}"}
    )
    assert me.status_code == 200
    assert me.json() == {
        "userId": body["user"]["id"],
        "email": "reader@example.com",
        "mode": "native",
    }


def test_password_is_hashed_in_the_database(client) -> None:
    assert _register(client).status_code == 201

    with client.app.state.session_factory() as session:
        account = session.scalar(select(UserAccount))
    assert account is not None
    assert account.password_hash != "correct horse"
    assert account.password_hash.startswith("scrypt$")


def test_register_normalizes_email_and_rejects_duplicates(client) -> None:
    first = _register(client, email="  Reader@Example.com ")

    assert first.status_code == 201
    assert first.json()["user"]["email"] == "reader@example.com"
    duplicate = _register(client, email="reader@example.com")
    assert duplicate.status_code == 409
    assert duplicate.json()["detail"] == (
        "Un compte existe déjà avec cet email."
    )


def test_login_returns_a_working_token(client) -> None:
    registered = _register(client).json()

    response = _login(client, email=" READER@example.com ")

    assert response.status_code == 200, response.text
    body = response.json()
    assert body["user"] == registered["user"]
    assert body["mode"] == "native"
    pull = client.get(
        "/v1/sync/pull",
        headers={"Authorization": f"Bearer {body['accessToken']}"},
    )
    assert pull.status_code == 200


def test_wrong_password_and_unknown_email_share_the_same_error(client) -> None:
    assert _register(client).status_code == 201

    wrong = _login(client, password="wrong password")
    unknown = _login(client, email="nobody@example.com")

    assert wrong.status_code == 401
    assert unknown.status_code == 401
    assert wrong.json()["detail"] == "Email ou mot de passe incorrect."
    assert unknown.json()["detail"] == wrong.json()["detail"]
    assert wrong.headers["www-authenticate"] == "Bearer"


def test_register_validates_email_and_password(client) -> None:
    assert _register(client, email="not-an-email").status_code == 422
    assert _register(client, password="short").status_code == 422
    assert _register(client, password="x" * 129).status_code == 422


def test_accounts_survive_an_api_restart(settings: Settings) -> None:
    app = create_app(settings)
    with TestClient(app) as first_client:
        assert _register(first_client).status_code == 201

    restarted = create_app(settings)
    with TestClient(restarted) as second_client:
        response = _login(second_client)

    assert response.status_code == 200
    assert response.json()["user"]["email"] == "reader@example.com"


def test_expired_native_token_is_rejected(client) -> None:
    now = int(time.time())
    token = jwt.encode(
        {
            "sub": "usr_expired",
            "email": "reader@example.com",
            "aud": AUTH_AUDIENCE,
            "iss": AUTH_ISSUER,
            "iat": now - 7200,
            "exp": now - 3600,
            "mode": "native",
        },
        NATIVE_SECRET,
        algorithm="HS256",
    )

    response = client.get(
        "/v1/auth/me", headers={"Authorization": f"Bearer {token}"}
    )

    assert response.status_code == 401


def test_native_token_with_wrong_secret_is_rejected(client) -> None:
    token = jwt.encode(
        {
            "sub": "usr_forged",
            "email": "reader@example.com",
            "aud": AUTH_AUDIENCE,
            "iss": AUTH_ISSUER,
            "exp": int(time.time()) + 3600,
            "mode": "native",
        },
        "another-secret-0123456789-abcdefghij",
        algorithm="HS256",
    )

    response = client.get(
        "/v1/auth/me", headers={"Authorization": f"Bearer {token}"}
    )

    assert response.status_code == 401


def test_dev_login_stays_hidden_without_the_flag(client) -> None:
    response = client.post(
        "/v1/auth/dev/login", json={"email": "reader@example.com"}
    )

    assert response.status_code == 404
