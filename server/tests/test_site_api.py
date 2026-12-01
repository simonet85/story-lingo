from __future__ import annotations

from datetime import datetime, timezone

from server.app.models import SitePage
from server.app.site_content import save_settings


def _page(
    session,
    *,
    slug: str,
    status: str = "published",
    archived: bool = False,
    blocks: str = '[{"type":"text","heading":"T","body":"B"}]',
) -> None:
    now = datetime.now(timezone.utc)
    session.add(
        SitePage(
            slug=slug,
            title=f"Page {slug}",
            meta_description=f"Méta de {slug}",
            blocks=blocks,
            status=status,
            version=1,
            updated_at=now,
            updated_by="Session admin",
            archived_at=now if archived else None,
        )
    )
    session.commit()


def test_site_export_is_public_and_empty_by_default(client):
    response = client.get("/v1/site")
    assert response.status_code == 200
    page = response.json()
    assert page["version"] == 1
    assert page["pages"] == []
    assert page["featuredBook"] is None
    assert page["settings"]["siteName"] == "Storylingo"
    assert response.headers["cache-control"] == "public, max-age=60"
    assert response.headers["etag"].startswith('"')


def test_site_export_only_contains_published_pages(client, app):
    with app.state.session_factory() as session:
        _page(session, slug="publiee")
        _page(session, slug="brouillon", status="draft")
        _page(session, slug="archivee", archived=True)

    page = client.get("/v1/site").json()
    slugs = [item["slug"] for item in page["pages"]]
    assert slugs == ["publiee"]
    assert page["pages"][0]["title"] == "Page publiee"
    assert page["pages"][0]["metaDescription"] == "Méta de publiee"
    assert page["pages"][0]["blocks"][0]["type"] == "text"


def test_site_export_supports_etag(client, app):
    with app.state.session_factory() as session:
        _page(session, slug="publiee")

    first = client.get("/v1/site")
    etag = first.headers["etag"]
    second = client.get("/v1/site", headers={"If-None-Match": etag})
    assert second.status_code == 304
    assert second.headers["etag"] == etag
    assert second.content == b""


def test_site_export_includes_stored_settings(client, app):
    with app.state.session_factory() as session:
        save_settings(
            session,
            {
                "siteName": "Storylingo Test",
                "featuredBookId": "demo-book",
                "priceMonthly": 4200,
            },
        )
        session.commit()

    settings = client.get("/v1/site").json()["settings"]
    assert settings["siteName"] == "Storylingo Test"
    assert settings["featuredBookId"] == "demo-book"
    assert settings["priceMonthly"] == 4200
    assert settings["storeAndroid"] == "soon"


def test_site_export_includes_featured_book(client, app):
    with app.state.session_factory() as session:
        save_settings(session, {"featuredBookId": "demo-book"})
        session.commit()

    featured = client.get("/v1/site").json()["featuredBook"]
    assert featured["id"] == "demo-book"
    assert featured["title"] == "Demo Book"
    assert featured["titleFr"] == "Livre de démonstration"
    assert featured["level"] == "a2"
    assert featured["totalMinutes"] > 0
    assert featured["isFree"] is True
    assert isinstance(featured["genres"], list)


def test_site_export_featured_book_is_null_when_unknown(client, app):
    with app.state.session_factory() as session:
        save_settings(session, {"featuredBookId": "inconnu"})
        session.commit()

    assert client.get("/v1/site").json()["featuredBook"] is None


def test_site_export_has_no_internal_fields(client, app):
    with app.state.session_factory() as session:
        _page(session, slug="publiee")

    payload = client.get("/v1/site").json()
    page = payload["pages"][0]
    assert set(page) == {
        "slug",
        "title",
        "metaDescription",
        "version",
        "updatedAt",
        "blocks",
    }
    assert "updated_by" not in payload
    assert "session" not in str(payload).lower()


def test_media_route_rejects_unknown_files(client):
    assert client.get("/media/does-not-exist.png").status_code == 404
    assert client.get("/media/..%2Fsecret.png").status_code == 404