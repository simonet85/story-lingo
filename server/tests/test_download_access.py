from __future__ import annotations

import time
from pathlib import Path

import jwt
import pytest
from fastapi.testclient import TestClient

from server.app.auth import DEV_AUDIENCE, DEV_ISSUER
from server.app.config import Settings
from server.app.main import create_app
from server.app.packs import publish_pack
from server.tests.support import AUDIO_BYTES, DEV_SECRET, build_pack

PAID_PATHS = (
    "/v1/books/paid-book/download",
    "/v1/books/paid-book/files/manifest.json",
    "/v1/books/paid-book/audio/chapter-01.mp3",
)

FREE_PATHS = (
    "/v1/books/free-book/download",
    "/v1/books/free-book/files/manifest.json",
    "/v1/books/free-book/audio/chapter-01.mp3",
)


@pytest.fixture
def paid_client(tmp_path: Path):
    settings = Settings(
        database_url=f"sqlite:///{(tmp_path / 'api.db').as_posix()}",
        content_dir=tmp_path / "packs",
        public_base_url=None,
        dev_auth=True,
        dev_auth_secret=DEV_SECRET,
    )
    app = create_app(settings)
    free_source = build_pack(tmp_path / "free-source", book_id="free-book")
    paid_source = build_pack(tmp_path / "paid-source", book_id="paid-book")
    with app.state.session_factory() as session:
        publish_pack(free_source, settings.content_dir, session, is_free=True)
        publish_pack(paid_source, settings.content_dir, session, is_free=False)
    with TestClient(app) as client:
        yield client


def _auth_headers(
    client: TestClient, email: str = "reader@example.com"
) -> dict[str, str]:
    response = client.post("/v1/auth/dev/login", json={"email": email})
    assert response.status_code == 200, response.text
    return {"Authorization": f"Bearer {response.json()['accessToken']}"}


def _expired_headers() -> dict[str, str]:
    now = int(time.time())
    claims = {
        "sub": "dev_expired",
        "email": "expired@example.com",
        "aud": DEV_AUDIENCE,
        "iss": DEV_ISSUER,
        "iat": now - 7200,
        "exp": now - 3600,
    }
    token = jwt.encode(claims, DEV_SECRET, algorithm="HS256")
    return {"Authorization": f"Bearer {token}"}


@pytest.mark.parametrize("path", FREE_PATHS)
def test_free_book_downloads_stay_public(
    paid_client: TestClient, path: str
) -> None:
    response = paid_client.get(path)
    assert response.status_code == 200, path


def test_free_book_files_are_publicly_cacheable(
    paid_client: TestClient,
) -> None:
    for path in FREE_PATHS[1:]:
        response = paid_client.get(path)
        assert response.status_code == 200, path
        assert response.headers["cache-control"].startswith("public")


@pytest.mark.parametrize("path", PAID_PATHS)
def test_paid_book_download_requires_a_token(
    paid_client: TestClient, path: str
) -> None:
    response = paid_client.get(path)
    assert response.status_code == 401, path
    assert response.headers["www-authenticate"] == "Bearer"


@pytest.mark.parametrize("path", PAID_PATHS)
def test_paid_book_download_rejects_malformed_token(
    paid_client: TestClient, path: str
) -> None:
    response = paid_client.get(
        path, headers={"Authorization": "Bearer not-a-token"}
    )
    assert response.status_code == 401, path


@pytest.mark.parametrize("path", PAID_PATHS)
def test_paid_book_download_rejects_expired_token(
    paid_client: TestClient, path: str
) -> None:
    response = paid_client.get(path, headers=_expired_headers())
    assert response.status_code == 401, path


@pytest.mark.parametrize("path", PAID_PATHS)
def test_paid_book_download_forbidden_without_entitlement(
    paid_client: TestClient, path: str
) -> None:
    response = paid_client.get(path, headers=_auth_headers(paid_client))
    assert response.status_code == 403, path
    assert response.json()["detail"] == "Abonnement requis"


@pytest.mark.parametrize("path", PAID_PATHS)
def test_paid_book_download_allowed_with_active_entitlement(
    paid_client: TestClient, path: str
) -> None:
    headers = _auth_headers(paid_client)
    grant = paid_client.post(
        "/v1/entitlements/dev-grant", json={}, headers=headers
    )
    assert grant.status_code == 200, grant.text
    assert grant.json()["active"] is True

    response = paid_client.get(path, headers=headers)
    assert response.status_code == 200, path
    if path != PAID_PATHS[0]:
        assert response.headers["cache-control"].startswith("private")


def test_paid_audio_bytes_match_with_entitlement(
    paid_client: TestClient,
) -> None:
    headers = _auth_headers(paid_client)
    assert (
        paid_client.post("/v1/entitlements/dev-grant", json={}, headers=headers)
        .status_code
        == 200
    )
    response = paid_client.get(PAID_PATHS[2], headers=headers)
    assert response.status_code == 200
    assert response.content == AUDIO_BYTES


def test_revoked_entitlement_locks_downloads_again(
    paid_client: TestClient,
) -> None:
    headers = _auth_headers(paid_client)
    assert (
        paid_client.post("/v1/entitlements/dev-grant", json={}, headers=headers)
        .status_code
        == 200
    )
    assert paid_client.get(PAID_PATHS[0], headers=headers).status_code == 200

    revoke = paid_client.post("/v1/entitlements/dev-revoke", headers=headers)
    assert revoke.status_code == 200
    response = paid_client.get(PAID_PATHS[0], headers=headers)
    assert response.status_code == 403


def test_descriptor_etag_requires_access_before_304(
    paid_client: TestClient,
) -> None:
    headers = _auth_headers(paid_client)
    assert (
        paid_client.post("/v1/entitlements/dev-grant", json={}, headers=headers)
        .status_code
        == 200
    )
    first = paid_client.get(PAID_PATHS[0], headers=headers)
    etag = first.headers["etag"]

    conditional = dict(headers, **{"If-None-Match": etag})
    assert (
        paid_client.get(PAID_PATHS[0], headers=conditional).status_code == 304
    )
    anonymous = paid_client.get(
        PAID_PATHS[0], headers={"If-None-Match": etag}
    )
    assert anonymous.status_code == 401


def test_paid_metadata_and_chapters_stay_public(
    paid_client: TestClient,
) -> None:
    catalogue = paid_client.get("/v1/catalogue")
    assert catalogue.status_code == 200
    assert any(
        book["id"] == "paid-book" and book["isFree"] is False
        for book in catalogue.json()["books"]
    )
    assert paid_client.get("/v1/books/paid-book").status_code == 200
    assert (
        paid_client.get("/v1/books/paid-book/chapters/chapter-01").status_code
        == 200
    )