from __future__ import annotations

import json
import re
from dataclasses import replace

import pytest
from fastapi.testclient import TestClient

from server.app.main import create_app
from server.tests.conftest import register_admin
from server.tests.support import ADMIN_EMAIL, ADMIN_PASSWORD


@pytest.fixture
def rebuild_settings(admin_settings, tmp_path):
    return replace(
        admin_settings,
        site_rebuild_trigger=tmp_path / "site-rebuild.trigger",
        site_rebuild_status=tmp_path / "site-rebuild-status.json",
    )


@pytest.fixture
def rebuild_app(rebuild_settings):
    return create_app(rebuild_settings)


@pytest.fixture
def rebuild_client(rebuild_app):
    with TestClient(rebuild_app) as test_client:
        assert register_admin(test_client).status_code == 303
        test_client.cookies.clear()
        yield test_client


@pytest.fixture
def rebuild_csrf(rebuild_client):
    response = rebuild_client.post(
        "/admin/login",
        data={"email": ADMIN_EMAIL, "password": ADMIN_PASSWORD},
        follow_redirects=False,
    )
    assert response.status_code == 303, response.text
    page = rebuild_client.get("/admin/site")
    match = re.search(r'name="csrf" value="([0-9a-f]{32})"', page.text)
    assert match is not None, page.text
    return match.group(1)


def _trigger_payload(settings) -> dict:
    return json.loads(settings.site_rebuild_trigger.read_text(encoding="utf-8"))


def test_page_changes_write_the_rebuild_trigger(
    rebuild_client, rebuild_csrf, rebuild_settings
):
    created = rebuild_client.post(
        "/admin/site/new",
        data={
            "csrf": rebuild_csrf,
            "slug": "ressources",
            "title": "Ressources",
            "meta_description": "",
            "block_0_kind": "text",
            "block_0_heading": "Titre",
            "block_0_body": "Corps",
        },
        follow_redirects=False,
    )
    assert created.status_code == 303
    assert _trigger_payload(rebuild_settings)["reason"] == "page-created"

    published = rebuild_client.post(
        "/admin/site/ressources/publish",
        data={"csrf": rebuild_csrf},
        follow_redirects=False,
    )
    assert published.status_code == 303
    assert _trigger_payload(rebuild_settings)["reason"] == "page-published"


def test_manual_rebuild_is_available_in_settings(
    rebuild_client, rebuild_csrf, rebuild_settings
):
    page = rebuild_client.get("/admin/site/reglages")
    assert "Reconstruire la vitrine" in page.text
    assert "Aucun build enregistré" in page.text

    rebuild_settings.site_rebuild_status.write_text(
        json.dumps(
            {
                "status": "ok",
                "finishedAt": "2026-11-29T10:00:00Z",
                "message": "Vitrine reconstruite (commit abc1234).",
            }
        ),
        encoding="utf-8",
    )
    refreshed = rebuild_client.get("/admin/site/reglages")
    assert "Vitrine reconstruite (commit abc1234)." in refreshed.text

    response = rebuild_client.post(
        "/admin/site/rebuild",
        data={"csrf": rebuild_csrf},
        follow_redirects=False,
    )
    assert response.status_code == 303
    assert "notice=rebuild" in response.headers["location"]
    assert _trigger_payload(rebuild_settings)["reason"] == "manual"


def test_manual_rebuild_without_trigger_is_reported(admin_client, admin_csrf):
    page = admin_client.get("/admin/site/reglages")
    assert "Reconstruction automatique non configurée" in page.text
    assert "Reconstruire la vitrine" not in page.text

    response = admin_client.post(
        "/admin/site/rebuild",
        data={"csrf": admin_csrf},
        follow_redirects=False,
    )
    assert response.status_code == 303
    assert "notice=rebuild-off" in response.headers["location"]