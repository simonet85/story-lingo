from __future__ import annotations

import io
import re

from PIL import Image
from sqlalchemy import select

from server.app.models import MediaAsset, SitePage


def page_payload(csrf: str, **overrides) -> dict[str, object]:
    data: dict[str, object] = {
        "csrf": csrf,
        "slug": "methode",
        "title": "La méthode",
        "meta_description": "Comment lire chaque jour.",
        "block_0_kind": "text",
        "block_0_heading": "Notre méthode",
        "block_0_body": "Lire un peu chaque jour, sans pression.",
    }
    data.update(overrides)
    return data


def create_page(client, csrf: str, **overrides):
    return client.post(
        "/admin/site/new", data=page_payload(csrf, **overrides),
        follow_redirects=False,
    )


def settings_payload(csrf: str, **overrides) -> dict[str, str]:
    data = {
        "csrf": csrf,
        "site_name": "Storylingo",
        "tagline": "Lire, progresser, raconter.",
        "app_web_url": "",
        "store_android": "soon",
        "store_ios": "soon",
        "store_notice": "",
        "contact_email": "",
        "featured_book_id": "demo-book",
        "og_media": "",
        "price_monthly": "3500",
        "price_yearly": "30000",
        "price_currency": "FCFA",
        "price_note": "",
    }
    data.update(overrides)
    return data


def png_bytes(size: tuple[int, int] = (32, 24)) -> bytes:
    buffer = io.BytesIO()
    Image.new("RGB", size, (47, 93, 80)).save(buffer, "PNG")
    return buffer.getvalue()


def upload(client, csrf: str, *, filename="cover.png", payload=None,
           alt="Couverture", kind="cover"):
    return client.post(
        "/admin/media",
        data={"csrf": csrf, "kind": kind, "alt": alt},
        files={
            "file": (
                filename,
                png_bytes() if payload is None else payload,
                "image/png" if filename.endswith(".png") else "text/plain",
            )
        },
        follow_redirects=False,
    )


# ---------- Authentication ----------


def test_site_pages_require_a_session(admin_client):
    for path in ("/admin/site", "/admin/site/new", "/admin/site/reglages",
                 "/admin/media"):
        response = admin_client.get(path, follow_redirects=False)
        assert response.status_code == 303, path
        assert response.headers["location"] == "/admin/login", path


def test_media_upload_requires_a_session(admin_client):
    response = admin_client.post(
        "/admin/media",
        data={"csrf": "0" * 32, "kind": "cover", "alt": "x"},
        files={"file": ("cover.png", png_bytes(), "image/png")},
        follow_redirects=False,
    )
    assert response.status_code == 303
    assert response.headers["location"] == "/admin/login"


def test_site_pages_rejects_a_bad_csrf(admin_client, admin_csrf):
    response = admin_client.post(
        "/admin/site/new", data=page_payload("0" * 32), follow_redirects=False
    )
    assert response.status_code == 403


# ---------- Listing ----------


def test_site_pages_list_is_empty_and_noindexed(admin_client, admin_csrf):
    response = admin_client.get("/admin/site")
    assert response.status_code == 200
    assert "Pages du site" in response.text
    assert "Aucune page pour l'instant" in response.text
    assert 'name="robots" content="noindex, nofollow"' in response.text
    assert response.headers["cache-control"] == "no-store"
    assert response.headers["x-frame-options"] == "DENY"


def test_admin_stylesheet_is_served(admin_client):
    response = admin_client.get("/admin/static/admin.css")
    assert response.status_code == 200
    assert "text/css" in response.headers["content-type"]


# ---------- Create / update ----------


def test_create_page_starts_as_a_draft(admin_client, admin_csrf, admin_app):
    response = create_page(admin_client, admin_csrf)
    assert response.status_code == 303, response.text
    assert response.headers["location"] == "/admin/site/methode?notice=created"

    with admin_app.state.session_factory() as session:
        page = session.get(SitePage, 1)
        assert page is not None
        assert page.slug == "methode"
        assert page.status == "draft"
        assert page.version == 1

    assert admin_client.get("/v1/site").json()["pages"] == []

    detail = admin_client.get("/admin/site/methode")
    assert detail.status_code == 200
    assert "La méthode" in detail.text
    assert "Notre méthode" in detail.text


def test_create_page_rejects_reserved_and_invalid_slugs(admin_client, admin_csrf):
    reserved = create_page(admin_client, admin_csrf, slug="admin")
    assert reserved.status_code == 400
    assert "réservé" in reserved.text

    invalid = create_page(admin_client, admin_csrf, slug="Pas Un Slug !")
    assert invalid.status_code == 400
    assert "minuscules, chiffres et tirets" in invalid.text


def test_create_page_rejects_duplicate_slug_including_archived(
    admin_client, admin_csrf
):
    assert create_page(admin_client, admin_csrf).status_code == 303
    admin_client.post(
        "/admin/site/methode/archive",
        data={"csrf": admin_csrf}, follow_redirects=False,
    )
    again = create_page(admin_client, admin_csrf)
    assert again.status_code == 400
    assert "déjà utilisé" in again.text


def test_create_page_rejects_unknown_blocks(admin_client, admin_csrf):
    response = create_page(
        admin_client, admin_csrf, block_0_kind="video"
    )
    assert response.status_code == 400
    assert "type inconnu" in response.text


def test_create_page_validates_hero_links(admin_client, admin_csrf):
    response = create_page(
        admin_client,
        admin_csrf,
        block_0_kind="hero",
        block_0_heading="Lire autrement",
        block_0_cta_label="Commencer",
        block_0_cta_href="javascript:alert(1)",
    )
    assert response.status_code == 400
    assert "doit commencer par" in response.text


def test_create_page_rejects_malformed_card_lines(admin_client, admin_csrf):
    response = create_page(
        admin_client,
        admin_csrf,
        block_0_kind="cards",
        block_0_heading="Pourquoi",
        block_0_items="Pas de séparateur",
    )
    assert response.status_code == 400
    assert "Ligne 1" in response.text


def test_update_page_bumps_version_and_requires_csrf(
    admin_client, admin_csrf, admin_app
):
    assert create_page(admin_client, admin_csrf).status_code == 303

    response = admin_client.post(
        "/admin/site/methode",
        data=page_payload(
            admin_csrf,
            title="La méthode révisée",
            block_body=["Nouveau corps."],
        ),
        follow_redirects=False,
    )
    assert response.status_code == 303
    assert response.headers["location"].startswith(
        "/admin/site/methode?notice=updated"
    )

    with admin_app.state.session_factory() as session:
        page = session.scalars(
            select(SitePage).where(SitePage.slug == "methode")
        ).one()
        assert page.version == 2

    detail = admin_client.get("/admin/site/methode")
    assert "La méthode révisée" in detail.text
    assert "v2" in detail.text

    rejected = admin_client.post(
        "/admin/site/methode",
        data=page_payload("0" * 32),
        follow_redirects=False,
    )
    assert rejected.status_code == 403


def test_multiple_blocks_keep_their_own_fields(admin_client, admin_csrf):
    payload = page_payload(
        admin_csrf,
        block_0_kind="hero",
        block_0_heading="Lire",
        block_0_lead="Un chapeau.",
        block_1_kind="text",
        block_1_heading="Méthode",
        block_1_body="Corps du texte.",
        block_2_kind="cards",
        block_2_heading="Bénéfices",
        block_2_items="Titre | Texte",
    )
    created = admin_client.post(
        "/admin/site/new", data=payload, follow_redirects=False
    )
    assert created.status_code == 303, created.text
    admin_client.post(
        "/admin/site/methode/publish",
        data={"csrf": admin_csrf},
        follow_redirects=False,
    )

    page = admin_client.get("/v1/site").json()["pages"][0]
    hero, text, cards = page["blocks"]
    assert hero["type"] == "hero" and hero["heading"] == "Lire"
    assert hero["lead"] == "Un chapeau."
    assert text["type"] == "text" and text["heading"] == "Méthode"
    assert text["body"] == "Corps du texte."
    assert cards["type"] == "cards" and cards["heading"] == "Bénéfices"
    assert cards["items"] == [{"title": "Titre", "body": "Texte"}]


def test_unknown_page_returns_404(admin_client, admin_csrf):
    response = admin_client.get("/admin/site/inconnue")
    assert response.status_code == 404
    response = admin_client.post(
        "/admin/site/inconnue/publish",
        data={"csrf": admin_csrf},
        follow_redirects=False,
    )
    assert response.status_code == 404


# ---------- Lifecycle ----------


def test_publish_unpublish_archive_restore(admin_client, admin_csrf):
    assert create_page(admin_client, admin_csrf).status_code == 303

    published = admin_client.post(
        "/admin/site/methode/publish",
        data={"csrf": admin_csrf},
        follow_redirects=False,
    )
    assert published.status_code == 303
    assert "notice=published" in published.headers["location"]
    slugs = [page["slug"] for page in admin_client.get("/v1/site").json()["pages"]]
    assert slugs == ["methode"]

    admin_client.post(
        "/admin/site/methode/unpublish",
        data={"csrf": admin_csrf},
        follow_redirects=False,
    )
    assert admin_client.get("/v1/site").json()["pages"] == []

    admin_client.post(
        "/admin/site/methode/publish",
        data={"csrf": admin_csrf},
        follow_redirects=False,
    )
    admin_client.post(
        "/admin/site/methode/archive",
        data={"csrf": admin_csrf},
        follow_redirects=False,
    )
    assert admin_client.get("/v1/site").json()["pages"] == []

    blocked = admin_client.post(
        "/admin/site/methode/publish",
        data={"csrf": admin_csrf},
        follow_redirects=False,
    )
    assert blocked.status_code == 409

    restored = admin_client.post(
        "/admin/site/methode/restore",
        data={"csrf": admin_csrf},
        follow_redirects=False,
    )
    assert restored.status_code == 303
    assert "notice=restored" in restored.headers["location"]
    assert admin_client.get("/v1/site").json()["pages"] == []


def test_duplicate_page_creates_draft_copies(admin_client, admin_csrf):
    assert create_page(admin_client, admin_csrf).status_code == 303
    first = admin_client.post(
        "/admin/site/methode/duplicate",
        data={"csrf": admin_csrf},
        follow_redirects=False,
    )
    assert first.status_code == 303
    assert "page=methode-copie" in first.headers["location"]

    second = admin_client.post(
        "/admin/site/methode/duplicate",
        data={"csrf": admin_csrf},
        follow_redirects=False,
    )
    assert "page=methode-copie-2" in second.headers["location"]

    assert admin_client.get("/admin/site/methode-copie").status_code == 200
    assert admin_client.get("/v1/site").json()["pages"] == []


# ---------- Settings ----------


def test_settings_page_is_prefilled(admin_client, admin_csrf):
    response = admin_client.get("/admin/site/reglages")
    assert response.status_code == 200
    assert 'value="Storylingo"' in response.text
    assert 'value="3500"' in response.text
    assert "demo-book" in response.text


def test_settings_save_round_trip(admin_client, admin_csrf):
    response = admin_client.post(
        "/admin/site/reglages",
        data=settings_payload(admin_csrf, price_monthly="4200"),
        follow_redirects=False,
    )
    assert response.status_code == 303
    assert "notice=settings" in response.headers["location"]

    settings = admin_client.get("/v1/site").json()["settings"]
    assert settings["priceMonthly"] == 4200
    assert settings["featuredBookId"] == "demo-book"


def test_settings_reject_unknown_featured_book(admin_client, admin_csrf):
    response = admin_client.post(
        "/admin/site/reglages",
        data=settings_payload(admin_csrf, featured_book_id="inconnu"),
        follow_redirects=False,
    )
    assert response.status_code == 400
    assert "inconnu du catalogue" in response.text


def test_settings_reject_invalid_amount_and_url(admin_client, admin_csrf):
    amount = admin_client.post(
        "/admin/site/reglages",
        data=settings_payload(admin_csrf, price_monthly="abc"),
        follow_redirects=False,
    )
    assert amount.status_code == 400
    assert "nombre entier" in amount.text

    url = admin_client.post(
        "/admin/site/reglages",
        data=settings_payload(admin_csrf, app_web_url="ftp://example.com"),
        follow_redirects=False,
    )
    assert url.status_code == 400
    assert "doit commencer par" in url.text


# ---------- Media ----------


def test_media_upload_stores_file_and_thumbnail(
    admin_client, admin_csrf, admin_app, admin_settings
):
    response = upload(admin_client, admin_csrf)
    assert response.status_code == 303, response.text
    assert response.headers["location"] == "/admin/media?notice=media"

    with admin_app.state.session_factory() as session:
        asset = session.query(MediaAsset).one()
        filename, thumb, asset_id = asset.filename, asset.thumb, asset.id
        assert asset.kind == "cover"
        assert asset.alt == "Couverture"
        assert asset.width == 32
        assert asset.height == 24

    assert re.fullmatch(r"[a-f0-9]{32}\.png", filename)
    assert thumb is not None and re.fullmatch(r"[a-f0-9]{32}-thumb\.jpg", thumb)
    media_dir = admin_settings.media_dir
    assert (media_dir / filename).is_file()
    assert (media_dir / thumb).is_file()

    original = admin_client.get(f"/media/{filename}")
    assert original.status_code == 200
    assert original.headers["content-type"].startswith("image/png")
    thumbnail = admin_client.get(f"/media/{thumb}")
    assert thumbnail.status_code == 200
    assert thumbnail.headers["content-type"].startswith("image/jpeg")

    archived = admin_client.post(
        f"/admin/media/{asset_id}/archive",
        data={"csrf": admin_csrf},
        follow_redirects=False,
    )
    assert archived.status_code == 303
    assert admin_client.get(f"/media/{filename}").status_code == 404
    listing = admin_client.get("/admin/media?show=archived")
    assert filename in listing.text

    restored = admin_client.post(
        f"/admin/media/{asset_id}/restore",
        data={"csrf": admin_csrf},
        follow_redirects=False,
    )
    assert restored.status_code == 303
    assert admin_client.get(f"/media/{filename}").status_code == 200


def test_media_upload_rejects_non_images(admin_client, admin_csrf):
    response = upload(
        admin_client,
        admin_csrf,
        filename="note.txt",
        payload=b"pas une image",
    )
    assert response.status_code == 400
    assert "pas une image" in response.text


def test_media_upload_requires_alt_and_known_kind(admin_client, admin_csrf):
    missing_alt = upload(admin_client, admin_csrf, alt="   ")
    assert missing_alt.status_code == 400
    assert "alternatif" in missing_alt.text

    bad_kind = upload(admin_client, admin_csrf, kind="gif")
    assert bad_kind.status_code == 400
    assert "Type de média invalide" in bad_kind.text


def test_settings_accept_an_uploaded_og_image(admin_client, admin_csrf, admin_app):
    assert upload(admin_client, admin_csrf, kind="og").status_code == 303
    with admin_app.state.session_factory() as session:
        filename = session.query(MediaAsset).one().filename

    response = admin_client.post(
        "/admin/site/reglages",
        data=settings_payload(admin_csrf, og_media=filename),
        follow_redirects=False,
    )
    assert response.status_code == 303
    assert admin_client.get("/v1/site").json()["settings"]["ogMedia"] == filename


# ---------- Published constraints ----------


def test_publish_rejects_a_duplicate_title_case_insensitive(
    admin_client, admin_csrf
):
    assert create_page(admin_client, admin_csrf).status_code == 303
    assert (
        admin_client.post(
            "/admin/site/methode/publish",
            data={"csrf": admin_csrf},
            follow_redirects=False,
        ).status_code
        == 303
    )
    assert (
        create_page(
            admin_client,
            admin_csrf,
            slug="autre",
            title="la méthode",
        ).status_code
        == 303
    )
    conflict = admin_client.post(
        "/admin/site/autre/publish",
        data={"csrf": admin_csrf},
        follow_redirects=False,
    )
    assert conflict.status_code == 409
    assert "titre" in conflict.text.lower()
    assert [
        page["slug"] for page in admin_client.get("/v1/site").json()["pages"]
    ] == ["methode"]


def test_update_published_page_rejects_a_duplicate_title(
    admin_client, admin_csrf, admin_app
):
    assert create_page(admin_client, admin_csrf).status_code == 303
    assert (
        create_page(
            admin_client, admin_csrf, slug="autre", title="Autre page"
        ).status_code
        == 303
    )
    for slug in ("methode", "autre"):
        assert (
            admin_client.post(
                f"/admin/site/{slug}/publish",
                data={"csrf": admin_csrf},
                follow_redirects=False,
            ).status_code
            == 303
        )

    rejected = admin_client.post(
        "/admin/site/autre",
        data=page_payload(admin_csrf, title="La méthode"),
        follow_redirects=False,
    )
    assert rejected.status_code == 400
    assert "titre" in rejected.text.lower()
    with admin_app.state.session_factory() as session:
        autre = session.scalars(
            select(SitePage).where(SitePage.slug == "autre")
        ).one()
        assert autre.title == "Autre page"


def test_archive_media_referenced_by_a_published_page_is_blocked(
    admin_client, admin_csrf, admin_app
):
    assert upload(admin_client, admin_csrf).status_code == 303
    with admin_app.state.session_factory() as session:
        asset = session.query(MediaAsset).one()
        asset_id, filename = asset.id, asset.filename

    created = create_page(
        admin_client,
        admin_csrf,
        slug="galerie",
        title="Galerie",
        block_0_kind="image",
        block_0_src=f"/media/{filename}",
        block_0_alt="Couverture",
    )
    assert created.status_code == 303
    assert (
        admin_client.post(
            "/admin/site/galerie/publish",
            data={"csrf": admin_csrf},
            follow_redirects=False,
        ).status_code
        == 303
    )

    blocked = admin_client.post(
        f"/admin/media/{asset_id}/archive",
        data={"csrf": admin_csrf},
        follow_redirects=False,
    )
    assert blocked.status_code == 409
    assert "galerie" in blocked.text

    admin_client.post(
        "/admin/site/galerie/unpublish",
        data={"csrf": admin_csrf},
        follow_redirects=False,
    )
    archived = admin_client.post(
        f"/admin/media/{asset_id}/archive",
        data={"csrf": admin_csrf},
        follow_redirects=False,
    )
    assert archived.status_code == 303