from __future__ import annotations

from datetime import datetime, timezone

import pytest

from server.app.site_content import (
    ContentError,
    build_export,
    etag_for,
    load_settings,
    normalize_blocks,
    normalize_page,
    normalize_settings,
    page_export,
    parse_blocks,
    save_settings,
    validate_slug,
)


def test_slug_accepts_kebab_case() -> None:
    assert validate_slug("Methode-28-jours") == "methode-28-jours"


@pytest.mark.parametrize(
    "value",
    ["", "Méthode", "methode 28", "-methode", "methode-", "a/b"],
)
def test_slug_rejects_invalid_values(value: str) -> None:
    with pytest.raises(ContentError):
        validate_slug(value)


@pytest.mark.parametrize("value", ["admin", "docs", "media", "v1"])
def test_slug_rejects_reserved_values(value: str) -> None:
    with pytest.raises(ContentError):
        validate_slug(value)


def test_blocks_normalize_each_type() -> None:
    blocks = normalize_blocks(
        [
            {
                "type": "hero",
                "eyebrow": "Lire",
                "heading": "L'anglais",
                "emphasis": "par l'histoire",
                "headingTail": ".",
                "lead": "Une session par jour.",
                "ctaLabel": "Découvrir",
                "ctaHref": "/methode",
                "secondaryLabel": "Livres",
                "secondaryHref": "https://example.com/livres",
                "note": "Sans compte",
            },
            {"type": "text", "heading": "Méthode", "body": "Texte long."},
            {
                "type": "cards",
                "heading": "Gestes",
                "items": [{"title": "Lire", "body": "Un chapitre."}],
            },
            {
                "type": "faq",
                "heading": "Questions",
                "items": [{"question": "Compte ?", "answer": "Non."}],
            },
            {
                "type": "image",
                "src": "/media/abcd1234.webp",
                "alt": "Couverture",
                "caption": "Édition 2026",
            },
        ]
    )
    assert [block["type"] for block in blocks] == [
        "hero",
        "text",
        "cards",
        "faq",
        "image",
    ]
    assert blocks[0]["headingTail"] == "."
    assert blocks[2]["items"][0]["title"] == "Lire"


@pytest.mark.parametrize(
    "blocks",
    [
        [],
        [{"type": "video"}],
        [{"type": "hero", "heading": ""}],
        [{"type": "text", "heading": "T", "body": ""}],
        [{"type": "cards", "items": []}],
        [{"type": "faq", "items": [{"question": "Q"}]}],
        [{"type": "image", "src": "https://example.com/a.png", "alt": "A"}],
        [{"type": "hero", "heading": "T", "ctaHref": "javascript:alert(1)"}],
    ],
)
def test_blocks_reject_invalid_content(blocks) -> None:
    with pytest.raises(ContentError):
        normalize_blocks(blocks)


def test_blocks_enforce_length_limits() -> None:
    with pytest.raises(ContentError):
        normalize_blocks([{"type": "text", "heading": "x" * 121, "body": "ok"}])


def test_normalize_page_returns_canonical_fields() -> None:
    page = normalize_page(
        slug="Methode",
        title="La méthode",
        meta_description="28 jours.",
        blocks=[{"type": "text", "heading": "T", "body": "B"}],
    )
    assert page["slug"] == "methode"
    assert page["metaDescription"] == "28 jours."
    assert page["blocks"][0]["type"] == "text"


def test_parse_blocks_is_defensive() -> None:
    assert parse_blocks(None) == []
    assert parse_blocks("not json") == []
    assert parse_blocks('{"a": 1}') == []
    assert parse_blocks('[{"type": "text"}, 3]') == [{"type": "text"}]


def test_settings_defaults_when_nothing_stored(app) -> None:
    with app.state.session_factory() as session:
        settings = load_settings(session)
    assert settings["siteName"] == "Storylingo"
    assert settings["priceMonthly"] == 3500


def test_settings_round_trip(app) -> None:
    with app.state.session_factory() as session:
        values = normalize_settings(
            {
                "site_name": "Storylingo",
                "tagline": "Lire chaque jour.",
                "app_web_url": "",
                "store_android": "live",
                "store_ios": "soon",
                "store_notice": "Android disponible.",
                "contact_email": "equipe@example.com",
                "featured_book_id": "demo-book",
                "og_media": "og-image.webp",
                "price_monthly": "4000",
                "price_yearly": 32000,
                "price_currency": "fcfa",
                "price_note": "Tarifs indicatifs.",
            },
            book_ids={"demo-book"},
            media_files={"og-image.webp"},
        )
        save_settings(session, values)
        session.commit()
        stored = load_settings(session)
    assert stored["storeAndroid"] == "live"
    assert stored["priceMonthly"] == 4000
    assert stored["priceCurrency"] == "FCFA"
    assert stored["featuredBookId"] == "demo-book"
    assert stored["appWebUrl"] is None


@pytest.mark.parametrize(
    "overrides",
    [
        {"featured_book_id": "missing"},
        {"og_media": "missing.webp"},
        {"og_media": "../secret.png"},
        {"store_android": "beta"},
        {"price_monthly": "-1"},
        {"price_monthly": "abc"},
        {"contact_email": "not-an-email"},
        {"app_web_url": "javascript:alert(1)"},
        {"site_name": ""},
    ],
)
def test_settings_reject_invalid_values(overrides) -> None:
    form = {
        "site_name": "Storylingo",
        "tagline": "Lire chaque jour.",
        "app_web_url": "",
        "store_android": "soon",
        "store_ios": "soon",
        "store_notice": "",
        "contact_email": "",
        "featured_book_id": "",
        "og_media": "",
        "price_monthly": "3500",
        "price_yearly": "30000",
        "price_currency": "FCFA",
        "price_note": "",
    }
    form.update(overrides)
    with pytest.raises(ContentError):
        normalize_settings(
            form,
            book_ids={"demo-book"},
            media_files={"og-image.webp"},
        )


def test_export_is_deterministic_and_ordered(app) -> None:
    with app.state.session_factory() as session:
        settings = load_settings(session)

    from server.app.models import SitePage

    now = datetime(2026, 11, 29, 10, 0, tzinfo=timezone.utc)
    first = SitePage(
        slug="methode",
        title="Méthode",
        meta_description="",
        blocks='[{"type":"text","heading":"T","body":"B"}]',
        status="published",
        version=2,
        updated_at=now,
    )
    second = SitePage(
        slug="accueil",
        title="Accueil",
        meta_description="Accueil",
        blocks="[]",
        status="published",
        version=1,
        updated_at=now,
    )
    payload = build_export([page_export(first), page_export(second)], settings)
    assert [page["slug"] for page in payload["pages"]] == ["accueil", "methode"]
    assert payload["pages"][1]["version"] == 2
    assert payload["pages"][1]["updatedAt"] == "2026-11-29T10:00:00Z"
    assert etag_for(payload) == etag_for(
        build_export([page_export(second), page_export(first)], settings)
    )