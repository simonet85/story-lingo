from __future__ import annotations

from fastapi.testclient import TestClient

from server.app.main import create_app
from server.tests.conftest import register_admin
from server.tests.support import (
    ADMIN_EMAIL,
    ADMIN_PASSWORD,
    ADMIN_SETUP_TOKEN,
)


def test_admin_is_disabled_without_session_secret(client):
    assert client.get("/admin/login").status_code == 404
    assert (
        client.post(
            "/admin/login",
            data={"email": ADMIN_EMAIL, "password": ADMIN_PASSWORD},
        ).status_code
        == 404
    )
    assert client.get("/admin/register").status_code == 404


def test_first_registration_is_protected_and_single_use(admin_app):
    with TestClient(admin_app) as client:
        assert client.get("/admin/register").status_code == 200

        rejected = client.post(
            "/admin/register",
            data={
                "setup_token": "wrong-token",
                "email": ADMIN_EMAIL,
                "password": ADMIN_PASSWORD,
                "confirm": ADMIN_PASSWORD,
            },
            follow_redirects=False,
        )
        assert rejected.status_code == 403
        assert "invalide." in rejected.text
        assert "set-cookie" not in rejected.headers

        weak = register_admin(client, password="court")
        assert weak.status_code == 400
        assert "12 caractères" in weak.text

        created = register_admin(client)
        assert created.status_code == 303
        assert created.headers["location"] == "/admin/books"
        assert "set-cookie" in created.headers
        assert client.get("/admin/books").status_code == 200
        assert client.get("/admin/register").status_code == 404


def test_login_page_does_not_leak_secrets(admin_client):
    response = admin_client.get("/admin/login")
    assert response.status_code == 200
    assert "Connexion administrateur" in response.text
    assert ADMIN_SETUP_TOKEN not in response.text
    assert ADMIN_PASSWORD not in response.text


def test_bad_credentials_are_rejected(admin_client):
    response = admin_client.post(
        "/admin/login",
        data={"email": ADMIN_EMAIL, "password": "wrong-password"},
        follow_redirects=False,
    )
    assert response.status_code == 401
    assert "E-mail ou mot de passe invalide." in response.text
    assert response.headers.get("set-cookie") is None

    unknown = admin_client.post(
        "/admin/login",
        data={"email": "inconnu@example.test", "password": ADMIN_PASSWORD},
        follow_redirects=False,
    )
    assert unknown.status_code == 401


def test_login_sets_a_hardened_cookie(admin_login):
    response = admin_login()
    assert response.status_code == 303
    assert response.headers["location"] == "/admin/books"
    cookie = response.headers["set-cookie"]
    assert "HttpOnly" in cookie
    assert "SameSite=lax" in cookie
    assert "Path=/admin" in cookie
    assert "Secure" not in cookie
    assert ADMIN_PASSWORD not in cookie
    assert ADMIN_SETUP_TOKEN not in cookie


def test_books_requires_a_session(admin_client):
    response = admin_client.get("/admin/books", follow_redirects=False)
    assert response.status_code == 303
    assert response.headers["location"] == "/admin/login"


def test_tampered_session_is_rejected(admin_client):
    admin_client.cookies.set("storylingo_admin", "not-a-valid-jwt")
    response = admin_client.get("/admin/books", follow_redirects=False)
    assert response.status_code == 303
    assert response.headers["location"] == "/admin/login"


def test_logout_requires_csrf(admin_client, admin_login):
    admin_login()
    response = admin_client.post("/admin/logout", follow_redirects=False)
    assert response.status_code == 403


def test_logout_clears_the_session(admin_client, admin_csrf):
    response = admin_client.post(
        "/admin/logout",
        data={"csrf": admin_csrf},
        follow_redirects=False,
    )
    assert response.status_code == 303
    assert response.headers["location"] == "/admin/login"
    assert (
        admin_client.get("/admin/books", follow_redirects=False).status_code
        == 303
    )


def test_authenticated_pages_do_not_leak_secrets(admin_client, admin_csrf):
    for path in ("/admin/books", "/admin/import", "/admin/account"):
        response = admin_client.get(path)
        assert response.status_code == 200
        assert ADMIN_PASSWORD not in response.text
        assert ADMIN_SETUP_TOKEN not in response.text
        assert 'name="csrf"' in response.text


def test_password_change_invalidates_older_sessions(admin_client, admin_csrf):
    old_cookie = admin_client.cookies.get("storylingo_admin")
    assert old_cookie

    weak = admin_client.post(
        "/admin/account",
        data={
            "csrf": admin_csrf,
            "current_password": ADMIN_PASSWORD,
            "new_password": "court",
            "confirm": "court",
        },
        follow_redirects=False,
    )
    assert weak.status_code == 400
    assert "12 caractères" in weak.text

    changed = admin_client.post(
        "/admin/account",
        data={
            "csrf": admin_csrf,
            "current_password": ADMIN_PASSWORD,
            "new_password": "nouveau-mot-de-passe-2026",
            "confirm": "nouveau-mot-de-passe-2026",
        },
        follow_redirects=False,
    )
    assert changed.status_code == 303
    assert "notice=password" in changed.headers["location"]
    assert admin_client.cookies.get("storylingo_admin") != old_cookie

    admin_client.cookies.set("storylingo_admin", old_cookie)
    assert (
        admin_client.get("/admin/books", follow_redirects=False).status_code
        == 303
    )

    admin_client.cookies.clear()
    assert (
        admin_client.post(
            "/admin/login",
            data={"email": ADMIN_EMAIL, "password": ADMIN_PASSWORD},
            follow_redirects=False,
        ).status_code
        == 401
    )
    fresh = admin_client.post(
        "/admin/login",
        data={
            "email": ADMIN_EMAIL,
            "password": "nouveau-mot-de-passe-2026",
        },
        follow_redirects=False,
    )
    assert fresh.status_code == 303