from __future__ import annotations

import re

from fastapi.testclient import TestClient
from sqlalchemy import select

from server.app.models import AdminUser, SitePage
from server.tests.support import ADMIN_EMAIL, ADMIN_PASSWORD

EDITOR_EMAIL = "editor@example.test"
EDITOR_PASSWORD = "editor-password-0123456789"


def csrf_from(client: TestClient, path: str = "/admin/site/new") -> str:
    page = client.get(path)
    match = re.search(r'name="csrf" value="([0-9a-f]{32})"', page.text)
    assert match is not None, page.text
    return match.group(1)


def create_editor(
    admin_client: TestClient,
    csrf: str,
    *,
    email: str = EDITOR_EMAIL,
    password: str = EDITOR_PASSWORD,
):
    return admin_client.post(
        "/admin/users",
        data={
            "csrf": csrf,
            "email": email,
            "password": password,
            "confirm": password,
            "role": "editor",
        },
        follow_redirects=False,
    )


def login_as(
    app, email: str = EDITOR_EMAIL, password: str = EDITOR_PASSWORD
) -> TestClient:
    client = TestClient(app)
    response = client.post(
        "/admin/login",
        data={"email": email, "password": password},
        follow_redirects=False,
    )
    assert response.status_code == 303, response.text
    return client


def user_id(app, email: str) -> str:
    with app.state.session_factory() as session:
        return session.scalars(
            select(AdminUser.id).where(AdminUser.email == email)
        ).one()


def test_registration_closes_after_the_first_account(admin_client):
    assert admin_client.get(
        "/admin/register", follow_redirects=False
    ).status_code == 404
    assert admin_client.post(
        "/admin/register",
        data={
            "setup_token": "anything",
            "email": "late@example.test",
            "password": EDITOR_PASSWORD,
            "confirm": EDITOR_PASSWORD,
        },
        follow_redirects=False,
    ).status_code == 404


def test_admin_can_create_an_editor(admin_client, admin_csrf):
    response = create_editor(admin_client, admin_csrf)
    assert response.status_code == 303, response.text
    assert response.headers["location"] == "/admin/users?notice=created"

    page = admin_client.get("/admin/users")
    assert EDITOR_EMAIL in page.text
    assert "Éditeur" in page.text


def test_editor_is_limited_to_site_content(admin_client, admin_csrf, admin_app):
    assert create_editor(admin_client, admin_csrf).status_code == 303
    editor = login_as(admin_app)

    for path in ("/admin/site", "/admin/site/new", "/admin/media"):
        assert editor.get(path).status_code == 200, path

    for path in (
        "/admin/import",
        "/admin/site/reglages",
        "/admin/users",
        "/admin/books/demo-book/edit",
    ):
        assert editor.get(path).status_code == 403, path

    editor_csrf = csrf_from(editor)
    for path in (
        "/admin/books/demo-book/access",
        "/admin/users",
        "/admin/site/rebuild",
    ):
        response = editor.post(
            path, data={"csrf": editor_csrf, "access": "paid", "active": "1"},
            follow_redirects=False,
        )
        assert response.status_code == 403, path


def test_editor_page_creation_records_their_email(
    admin_client, admin_csrf, admin_app
):
    assert create_editor(admin_client, admin_csrf).status_code == 303
    editor = login_as(admin_app)
    editor_csrf = csrf_from(editor)

    response = editor.post(
        "/admin/site/new",
        data={
            "csrf": editor_csrf,
            "slug": "sigrid",
            "title": "Sigrid la valeureuse",
            "meta_description": "Une héroïne venue du nord.",
            "block_0_kind": "text",
            "block_0_heading": "Sigrid",
            "block_0_body": "Elle marche seule dans la neige.",
        },
        follow_redirects=False,
    )
    assert response.status_code == 303, response.text

    with admin_app.state.session_factory() as session:
        page = session.scalars(
            select(SitePage).where(SitePage.slug == "sigrid")
        ).one()
        assert page.updated_by == EDITOR_EMAIL


def test_books_list_hides_administration_actions_from_editors(
    admin_client, admin_csrf, admin_app
):
    assert create_editor(admin_client, admin_csrf).status_code == 303
    editor = login_as(admin_app)

    response = editor.get("/admin/books")
    assert response.status_code == 200
    assert "Importer un pack" not in response.text
    assert "Rendre payant" not in response.text

    detail = editor.get("/admin/books/demo-book")
    assert detail.status_code == 200
    assert "Supprimer le livre" not in detail.text
    assert "/admin/books/demo-book/edit" not in detail.text

    admin_page = admin_client.get("/admin/books")
    assert "Importer un pack" in admin_page.text


def test_last_active_admin_cannot_be_demoted_or_disabled(
    admin_client, admin_csrf, admin_app
):
    admin_id = user_id(admin_app, ADMIN_EMAIL)

    demote = admin_client.post(
        f"/admin/users/{admin_id}/role",
        data={"csrf": admin_csrf, "role": "editor"},
        follow_redirects=False,
    )
    assert demote.status_code == 409
    assert "dernier administrateur" in demote.text

    disable = admin_client.post(
        f"/admin/users/{admin_id}/active",
        data={"csrf": admin_csrf, "active": "0"},
        follow_redirects=False,
    )
    assert disable.status_code == 409
    assert "dernier administrateur" in disable.text


def test_password_reset_closes_existing_sessions(
    admin_client, admin_csrf, admin_app
):
    new_password = "editor-new-password-0123456789"
    assert create_editor(admin_client, admin_csrf).status_code == 303
    editor = login_as(admin_app)
    editor_id = user_id(admin_app, EDITOR_EMAIL)

    reset = admin_client.post(
        f"/admin/users/{editor_id}/password",
        data={
            "csrf": admin_csrf,
            "new_password": new_password,
            "confirm": new_password,
        },
        follow_redirects=False,
    )
    assert reset.status_code == 303

    stale = editor.get("/admin/site", follow_redirects=False)
    assert stale.status_code == 303
    assert stale.headers["location"] == "/admin/login"

    old = editor.post(
        "/admin/login",
        data={"email": EDITOR_EMAIL, "password": EDITOR_PASSWORD},
        follow_redirects=False,
    )
    assert old.status_code == 401

    fresh = login_as(admin_app, EDITOR_EMAIL, new_password)
    assert fresh.get("/admin/site").status_code == 200


def test_deactivated_account_loses_access(
    admin_client, admin_csrf, admin_app
):
    assert create_editor(admin_client, admin_csrf).status_code == 303
    editor = login_as(admin_app)
    editor_id = user_id(admin_app, EDITOR_EMAIL)

    response = admin_client.post(
        f"/admin/users/{editor_id}/active",
        data={"csrf": admin_csrf, "active": "0"},
        follow_redirects=False,
    )
    assert response.status_code == 303

    stale = editor.get("/admin/site", follow_redirects=False)
    assert stale.status_code == 303
    assert stale.headers["location"] == "/admin/login"

    blocked = editor.post(
        "/admin/login",
        data={"email": EDITOR_EMAIL, "password": EDITOR_PASSWORD},
        follow_redirects=False,
    )
    assert blocked.status_code == 401

    reactivate = admin_client.post(
        f"/admin/users/{editor_id}/active",
        data={"csrf": admin_csrf, "active": "1"},
        follow_redirects=False,
    )
    assert reactivate.status_code == 303
    assert login_as(admin_app).get("/admin/site").status_code == 200


def test_admin_password_change_requires_the_current_password(
    admin_client, admin_csrf
):
    rejected = admin_client.post(
        "/admin/account",
        data={
            "csrf": admin_csrf,
            "current_password": "wrong-password",
            "new_password": "another-password-0123456789",
            "confirm": "another-password-0123456789",
        },
        follow_redirects=False,
    )
    assert rejected.status_code == 400
    assert "actuel est incorrect" in rejected.text

    accepted = admin_client.post(
        "/admin/account",
        data={
            "csrf": admin_csrf,
            "current_password": ADMIN_PASSWORD,
            "new_password": "another-password-0123456789",
            "confirm": "another-password-0123456789",
        },
        follow_redirects=False,
    )
    assert accepted.status_code == 303
    assert admin_client.get("/admin/site").status_code == 200