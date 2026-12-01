from __future__ import annotations

import json
import re
from dataclasses import replace

import pytest
from fastapi.testclient import TestClient

from server.app.admin.docs_store import (
    DocsError,
    list_docs,
    read_doc,
    validate_doc,
    write_doc,
)
from server.app.main import create_app
from server.tests.conftest import register_admin
from server.tests.support import ADMIN_EMAIL, ADMIN_PASSWORD

SAMPLE_BODY = """Le compte est facultatif.

## Créer un compte

- un e-mail ;
- un mot de passe.
"""


def sample_doc(**overrides) -> dict[str, object]:
    doc: dict[str, object] = {
        "section": "guide",
        "slug": "compte",
        "title": "Compte et synchronisation",
        "description": "Créer un compte et retrouver sa progression.",
        "order": 6,
        "draft": False,
        "body": SAMPLE_BODY,
    }
    doc.update(overrides)
    return doc


@pytest.fixture
def docs_settings(admin_settings, tmp_path):
    return replace(
        admin_settings,
        docs_dir=tmp_path / "docs",
        site_rebuild_trigger=tmp_path / "site-rebuild.trigger",
        site_rebuild_status=tmp_path / "site-rebuild-status.json",
    )


@pytest.fixture
def docs_app(docs_settings):
    write_doc(docs_settings, sample_doc())
    write_doc(
        docs_settings,
        sample_doc(
            section="tech",
            slug="api",
            title="API catalogue",
            description="Routes publiques et protégées.",
            order=2,
            draft=True,
        ),
    )
    return create_app(docs_settings)


@pytest.fixture
def docs_client(docs_app):
    with TestClient(docs_app) as client:
        assert register_admin(client).status_code == 303
        login = client.post(
            "/admin/login",
            data={"email": ADMIN_EMAIL, "password": ADMIN_PASSWORD},
            follow_redirects=False,
        )
        assert login.status_code == 303
        yield client


@pytest.fixture
def docs_csrf(docs_client):
    page = docs_client.get("/admin/docs")
    match = re.search(r'name="csrf" value="([0-9a-f]{32})"', page.text)
    assert match is not None, page.text
    return match.group(1)


def test_write_and_read_round_trip(docs_settings):
    entry = write_doc(docs_settings, sample_doc(draft=True))
    assert entry.title == "Compte et synchronisation"
    assert entry.order == 6
    assert entry.draft is True

    raw = (docs_settings.docs_dir / "guide" / "compte.md").read_text("utf-8")
    assert raw.startswith("---\ntitle: \"Compte et synchronisation\"\n")
    assert "\ndraft: true\n" in raw
    assert "\n# Compte et synchronisation\n" in raw

    stored, body = read_doc(docs_settings, "guide", "compte")
    assert stored is not None and stored.draft is True
    assert body.startswith("Le compte est facultatif.")
    assert body.endswith("- un mot de passe.")
    assert not body.startswith("# ")


def test_listing_sorts_by_section_and_order(docs_settings):
    write_doc(docs_settings, sample_doc(slug="beta", order=9))
    write_doc(docs_settings, sample_doc(slug="alpha", order=1))
    write_doc(
        docs_settings, sample_doc(section="tech", slug="api", order=2)
    )

    sections = list_docs(docs_settings)
    assert [entry.slug for entry in sections["guide"]] == ["alpha", "beta"]
    assert [entry.slug for entry in sections["tech"]] == ["api"]


def test_paths_are_confined(docs_settings):
    for section, slug in (
        ("../guide", "compte"),
        ("guide/../tech", "compte"),
        ("guide", "../compte"),
        ("guide", "Compte"),
        ("unknown", "compte"),
    ):
        with pytest.raises(DocsError):
            read_doc(docs_settings, section, slug)


def test_validation_rejects_unsafe_documents():
    with pytest.raises(DocsError, match="titre"):
        validate_doc(
            section="guide",
            slug="compte",
            title="x" * 48,
            description="",
            order=1,
            draft=False,
            body="Corps",
        )
    with pytest.raises(DocsError, match="niveau 1"):
        validate_doc(
            section="guide",
            slug="compte",
            title="Compte",
            description="",
            order=1,
            draft=False,
            body="# Doublon\n\nCorps",
        )
    with pytest.raises(DocsError, match="ordre"):
        validate_doc(
            section="guide",
            slug="compte",
            title="Compte",
            description="",
            order=1000,
            draft=False,
            body="Corps",
        )
    with pytest.raises(DocsError, match="description"):
        validate_doc(
            section="guide",
            slug="compte",
            title="Compte",
            description="y" * 156,
            order=1,
            draft=False,
            body="Corps",
        )


def test_docs_listing_requires_a_session(docs_client):
    docs_client.cookies.clear()
    response = docs_client.get("/admin/docs", follow_redirects=False)
    assert response.status_code == 303
    assert response.headers["location"] == "/admin/login"


def test_docs_pages_render(docs_client):
    listing = docs_client.get("/admin/docs")
    assert listing.status_code == 200
    assert "Compte et synchronisation" in listing.text
    assert "Brouillon" in listing.text

    editor = docs_client.get("/admin/docs/guide/compte")
    assert editor.status_code == 200
    assert "Le compte est facultatif." in editor.text
    assert "<h1># Compte et synchronisation</h1>" not in editor.text
    assert "doc-body" in editor.text


def test_saving_a_document_writes_the_file_and_triggers_rebuild(
    docs_client, docs_csrf, docs_settings
):
    response = docs_client.post(
        "/admin/docs/guide/compte",
        data={
            "csrf": docs_csrf,
            "title": "Compte et synchronisation",
            "description": "Créer un compte, retrouver sa progression.",
            "order": "4",
            "draft": "1",
            "body": "Version mise à jour.\n\n## Détail\n\nTexte.",
        },
        follow_redirects=False,
    )
    assert response.status_code == 303, response.text
    assert "notice=saved" in response.headers["location"]

    entry, body = read_doc(docs_settings, "guide", "compte")
    assert entry is not None
    assert entry.order == 4 and entry.draft is True
    assert body == "Version mise à jour.\n\n## Détail\n\nTexte."

    trigger = json.loads(
        docs_settings.site_rebuild_trigger.read_text(encoding="utf-8")
    )
    assert trigger["reason"] == "docs"


def test_saving_a_missing_document_creates_it(
    docs_client, docs_csrf, docs_settings
):
    response = docs_client.post(
        "/admin/docs/tech/nginx",
        data={
            "csrf": docs_csrf,
            "title": "Proxy Nginx",
            "description": "",
            "order": "3",
            "body": "Une configuration minimale.",
        },
        follow_redirects=False,
    )
    assert response.status_code == 303
    assert "notice=created" in response.headers["location"]
    assert (docs_settings.docs_dir / "tech" / "nginx.md").is_file()


def test_invalid_document_is_rejected_without_writing(
    docs_client, docs_csrf, docs_settings
):
    before = (docs_settings.docs_dir / "guide" / "compte.md").read_text("utf-8")
    response = docs_client.post(
        "/admin/docs/guide/compte",
        data={
            "csrf": docs_csrf,
            "title": "Compte",
            "description": "",
            "order": "1",
            "body": "# Interdit\n\nCorps",
        },
        follow_redirects=False,
    )
    assert response.status_code == 400
    assert "titre de niveau 1" in response.text
    after = (docs_settings.docs_dir / "guide" / "compte.md").read_text("utf-8")
    assert before == after


def test_unknown_section_is_not_found(docs_client):
    assert docs_client.get("/admin/docs/wiki/compte").status_code == 404


def test_editor_can_edit_documents(docs_client, docs_csrf, docs_app):
    create = docs_client.post(
        "/admin/users",
        data={
            "csrf": docs_csrf,
            "email": "editor@example.test",
            "password": "editor-password-0123456789",
            "confirm": "editor-password-0123456789",
            "role": "editor",
        },
        follow_redirects=False,
    )
    assert create.status_code == 303

    with TestClient(docs_app) as editor:
        login = editor.post(
            "/admin/login",
            data={
                "email": "editor@example.test",
                "password": "editor-password-0123456789",
            },
            follow_redirects=False,
        )
        assert login.status_code == 303
        assert editor.get("/admin/docs").status_code == 200
        assert editor.get("/admin/docs/guide/compte").status_code == 200
        assert editor.get("/admin/users").status_code == 403