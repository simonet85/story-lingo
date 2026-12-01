from __future__ import annotations

import hashlib
import json
import re
from datetime import datetime, timezone
from typing import Any, Iterable

from sqlalchemy import select
from sqlalchemy.orm import Session

from .models import SitePage, SiteSetting

SLUG_RE = re.compile(r"^[a-z0-9]+(?:-[a-z0-9]+)*$")
MEDIA_FILE_RE = re.compile(
    r"^[A-Za-z0-9][A-Za-z0-9._-]*\.(?:jpe?g|png|webp)$", re.IGNORECASE
)
MEDIA_SRC_RE = re.compile(
    r"^/media/[A-Za-z0-9][A-Za-z0-9._-]*\.(?:jpe?g|png|webp)$", re.IGNORECASE
)
EMAIL_RE = re.compile(r"^[^@\s]+@[^@\s]+\.[^@\s]+$")

# Infrastructure and repository-owned routes are not editable pages.
RESERVED_SLUGS = frozenset(
    {
        "admin",
        "api",
        "assets",
        "cgu",
        "confidentialite",
        "docs",
        "health",
        "media",
        "robots",
        "sitemap",
        "static",
        "v1",
    }
)
BLOCK_TYPES = ("hero", "text", "cards", "faq", "image")
STATUSES = ("draft", "published")
STORE_STATUSES = ("soon", "live")
MEDIA_KINDS = ("cover", "og", "screenshot")
MAX_BLOCKS = 20
MAX_CARDS = 12
MAX_FAQ_ITEMS = 30


class ContentError(ValueError):
    pass


DEFAULT_SETTINGS: dict[str, Any] = {
    "siteName": "Storylingo",
    "tagline": "Améliore ton anglais en 28 jours avec des livres adaptés.",
    "appWebUrl": None,
    "storeAndroid": "soon",
    "storeIos": "soon",
    "storeNotice": "Bientôt sur les stores. Le référencement est en cours.",
    "contactEmail": None,
    "featuredBookId": None,
    "ogMedia": None,
    "priceMonthly": 3500,
    "priceYearly": 30000,
    "priceCurrency": "FCFA",
    "priceNote": (
        "Tarifs indicatifs, à confirmer à la mise en ligne. "
        "Le paiement se fait dans l'application."
    ),
}

SETTINGS_FORM_KEYS = (
    ("site_name", "siteName"),
    ("tagline", "tagline"),
    ("app_web_url", "appWebUrl"),
    ("store_android", "storeAndroid"),
    ("store_ios", "storeIos"),
    ("store_notice", "storeNotice"),
    ("contact_email", "contactEmail"),
    ("featured_book_id", "featuredBookId"),
    ("og_media", "ogMedia"),
    ("price_monthly", "priceMonthly"),
    ("price_yearly", "priceYearly"),
    ("price_currency", "priceCurrency"),
    ("price_note", "priceNote"),
)


def _text(value: Any, label: str, limit: int, *, required: bool = False) -> str:
    if value is None:
        value = ""
    if not isinstance(value, str):
        raise ContentError(f"{label} doit être un texte.")
    value = value.replace("\r\n", "\n").replace("\r", "\n").strip()
    if required and not value:
        raise ContentError(f"{label} est obligatoire.")
    if len(value) > limit:
        raise ContentError(
            f"{label} ne doit pas dépasser {limit} caractères."
        )
    if any(ord(char) < 32 and char != "\n" for char in value):
        raise ContentError(f"{label} contient des caractères non autorisés.")
    return value


def _href(value: Any, label: str, *, required: bool = False) -> str:
    value = _text(value, label, 300, required=required)
    if not value:
        return ""
    if value.startswith("/") and not value.startswith("//"):
        return value
    if value.startswith("https://") and " " not in value:
        return value
    raise ContentError(f"{label} doit commencer par « / » ou « https:// ».")


def _media_src(value: Any, label: str) -> str:
    value = _text(value, label, 200, required=True)
    if not MEDIA_SRC_RE.fullmatch(value):
        raise ContentError(
            f"{label} doit être une image de la médiathèque (/media/…)."
        )
    return value


def validate_slug(value: Any) -> str:
    slug = _text(value, "Le slug", 120, required=True).lower()
    if not SLUG_RE.fullmatch(slug):
        raise ContentError(
            "Le slug ne peut contenir que des minuscules, chiffres et tirets."
        )
    if slug in RESERVED_SLUGS:
        raise ContentError("Ce slug est réservé par le site ou l'API.")
    return slug


def validate_status(value: Any) -> str:
    status = _text(value, "Le statut", 16, required=True).lower()
    if status not in STATUSES:
        raise ContentError("Statut invalide : draft ou published.")
    return status


def validate_media_kind(value: Any) -> str:
    kind = _text(value, "Le type de média", 16, required=True).lower()
    if kind not in MEDIA_KINDS:
        raise ContentError("Type de média invalide : cover, og ou screenshot.")
    return kind


def validate_alt(value: Any) -> str:
    return _text(value, "Le texte alternatif", 300, required=True)


def _normalize_hero(raw: dict[str, Any]) -> dict[str, Any]:
    return {
        "type": "hero",
        "eyebrow": _text(raw.get("eyebrow"), "La sur-titre", 80),
        "heading": _text(raw.get("heading"), "Le titre", 120, required=True),
        "emphasis": _text(raw.get("emphasis"), "Le mot accentué", 80),
        "headingTail": _text(raw.get("headingTail"), "La fin du titre", 80),
        "lead": _text(raw.get("lead"), "Le chapeau", 400),
        "ctaLabel": _text(raw.get("ctaLabel"), "Le libellé du bouton", 60),
        "ctaHref": _href(raw.get("ctaHref"), "Le lien du bouton"),
        "secondaryLabel": _text(
            raw.get("secondaryLabel"), "Le libellé du second bouton", 60
        ),
        "secondaryHref": _href(
            raw.get("secondaryHref"), "Le lien du second bouton"
        ),
        "note": _text(raw.get("note"), "La note", 200),
    }


def _normalize_text(raw: dict[str, Any]) -> dict[str, Any]:
    return {
        "type": "text",
        "heading": _text(raw.get("heading"), "Le titre", 120, required=True),
        "body": _text(raw.get("body"), "Le texte", 4000, required=True),
    }


def _normalize_cards(raw: dict[str, Any]) -> dict[str, Any]:
    items = raw.get("items")
    if not isinstance(items, list) or not items:
        raise ContentError("Ajoutez au moins une carte.")
    if len(items) > MAX_CARDS:
        raise ContentError(f"Maximum {MAX_CARDS} cartes par bloc.")
    cards: list[dict[str, str]] = []
    for index, item in enumerate(items, 1):
        if not isinstance(item, dict):
            raise ContentError(f"Carte {index} : format invalide.")
        cards.append(
            {
                "title": _text(
                    item.get("title"),
                    f"Le titre de la carte {index}",
                    100,
                    required=True,
                ),
                "body": _text(
                    item.get("body"), f"Le texte de la carte {index}", 400
                ),
            }
        )
    return {
        "type": "cards",
        "heading": _text(raw.get("heading"), "Le titre", 120),
        "items": cards,
    }


def _normalize_faq(raw: dict[str, Any]) -> dict[str, Any]:
    items = raw.get("items")
    if not isinstance(items, list) or not items:
        raise ContentError("Ajoutez au moins une question.")
    if len(items) > MAX_FAQ_ITEMS:
        raise ContentError(f"Maximum {MAX_FAQ_ITEMS} questions par bloc.")
    questions: list[dict[str, str]] = []
    for index, item in enumerate(items, 1):
        if not isinstance(item, dict):
            raise ContentError(f"Question {index} : format invalide.")
        questions.append(
            {
                "question": _text(
                    item.get("question"),
                    f"La question {index}",
                    200,
                    required=True,
                ),
                "answer": _text(
                    item.get("answer"),
                    f"La réponse {index}",
                    1000,
                    required=True,
                ),
            }
        )
    return {
        "type": "faq",
        "heading": _text(raw.get("heading"), "Le titre", 120),
        "items": questions,
    }


def _normalize_image(raw: dict[str, Any]) -> dict[str, Any]:
    return {
        "type": "image",
        "src": _media_src(raw.get("src"), "L'image"),
        "alt": validate_alt(raw.get("alt")),
        "caption": _text(raw.get("caption"), "La légende", 200),
    }


_NORMALIZERS = {
    "hero": _normalize_hero,
    "text": _normalize_text,
    "cards": _normalize_cards,
    "faq": _normalize_faq,
    "image": _normalize_image,
}


def normalize_blocks(raw: Any) -> list[dict[str, Any]]:
    if not isinstance(raw, list) or not raw:
        raise ContentError("Ajoutez au moins un bloc à la page.")
    if len(raw) > MAX_BLOCKS:
        raise ContentError(f"Maximum {MAX_BLOCKS} blocs par page.")
    blocks: list[dict[str, Any]] = []
    for index, item in enumerate(raw, 1):
        if not isinstance(item, dict):
            raise ContentError(f"Bloc {index} : format invalide.")
        kind = item.get("type")
        if kind not in BLOCK_TYPES:
            raise ContentError(f"Bloc {index} : type inconnu.")
        blocks.append(_NORMALIZERS[kind](item))
    return blocks


def parse_blocks(raw: str | None) -> list[dict[str, Any]]:
    try:
        parsed = json.loads(raw or "[]")
    except (TypeError, ValueError):
        return []
    if not isinstance(parsed, list):
        return []
    return [item for item in parsed if isinstance(item, dict)]


def blocks_json(blocks: list[dict[str, Any]]) -> str:
    return json.dumps(blocks, ensure_ascii=False, separators=(",", ":"))


def normalize_page(
    *,
    slug: Any,
    title: Any,
    meta_description: Any,
    blocks: Any,
) -> dict[str, Any]:
    return {
        "slug": validate_slug(slug),
        "title": _text(title, "Le titre de la page", 60, required=True),
        "metaDescription": _text(
            meta_description, "La méta-description", 155
        ),
        "blocks": normalize_blocks(blocks),
    }


def _store_status(value: Any, label: str) -> str:
    status = _text(value, label, 8, required=True).lower()
    if status not in STORE_STATUSES:
        raise ContentError(f"{label} : choisissez soon ou live.")
    return status


def _optional_url(value: Any, label: str) -> str | None:
    value = _text(value, label, 300)
    if not value:
        return None
    if value.startswith("/") and not value.startswith("//"):
        return value
    if value.startswith("https://") and " " not in value:
        return value
    raise ContentError(f"{label} doit commencer par « / » ou « https:// ».")


def _optional_email(value: Any, label: str) -> str | None:
    value = _text(value, label, 200)
    if not value:
        return None
    if not EMAIL_RE.fullmatch(value):
        raise ContentError(f"{label} n'est pas une adresse valide.")
    return value


def _amount(value: Any, label: str) -> int:
    raw = value
    if isinstance(raw, str):
        raw = raw.strip().replace(" ", "").replace("\u202f", "")
        if not raw:
            raise ContentError(f"{label} est obligatoire.")
        if not raw.isdigit():
            raise ContentError(f"{label} doit être un nombre entier.")
        raw = int(raw)
    if isinstance(raw, bool) or not isinstance(raw, int):
        raise ContentError(f"{label} doit être un nombre entier.")
    if raw < 0 or raw > 10_000_000:
        raise ContentError(f"{label} doit être compris entre 0 et 10 000 000.")
    return raw


def normalize_settings(
    raw: dict[str, Any],
    *,
    book_ids: set[str],
    media_files: set[str],
) -> dict[str, Any]:
    defaults = dict(DEFAULT_SETTINGS)

    featured = _text(
        raw.get("featured_book_id", defaults["featuredBookId"]),
        "Le livre mis en avant",
        120,
    )
    if featured and featured not in book_ids:
        raise ContentError("Le livre mis en avant est inconnu du catalogue.")

    og_media = _text(
        raw.get("og_media", defaults["ogMedia"]), "L'image OG", 120
    )
    if og_media:
        if not MEDIA_FILE_RE.fullmatch(og_media) or og_media not in media_files:
            raise ContentError("L'image OG doit provenir de la médiathèque.")

    return {
        "siteName": _text(
            raw.get("site_name", defaults["siteName"]),
            "Le nom du site",
            80,
            required=True,
        ),
        "tagline": _text(
            raw.get("tagline", defaults["tagline"]),
            "L'accroche",
            200,
            required=True,
        ),
        "appWebUrl": _optional_url(
            raw.get("app_web_url", defaults["appWebUrl"]),
            "L'URL de l'app web",
        ),
        "storeAndroid": _store_status(
            raw.get("store_android", defaults["storeAndroid"]),
            "Le statut Android",
        ),
        "storeIos": _store_status(
            raw.get("store_ios", defaults["storeIos"]),
            "Le statut iOS",
        ),
        "storeNotice": _text(
            raw.get("store_notice", defaults["storeNotice"]),
            "Le message des stores",
            200,
        ),
        "contactEmail": _optional_email(
            raw.get("contact_email", defaults["contactEmail"]),
            "L'e-mail de contact",
        ),
        "featuredBookId": featured or None,
        "ogMedia": og_media or None,
        "priceMonthly": _amount(
            raw.get("price_monthly", defaults["priceMonthly"]),
            "Le prix mensuel",
        ),
        "priceYearly": _amount(
            raw.get("price_yearly", defaults["priceYearly"]),
            "Le prix annuel",
        ),
        "priceCurrency": _text(
            raw.get("price_currency", defaults["priceCurrency"]),
            "La devise",
            8,
            required=True,
        ).upper(),
        "priceNote": _text(
            raw.get("price_note", defaults["priceNote"]),
            "La note tarifaire",
            300,
        ),
    }


def load_settings(session: Session) -> dict[str, Any]:
    values = dict(DEFAULT_SETTINGS)
    for row in session.scalars(select(SiteSetting)).all():
        if row.key not in values:
            continue
        try:
            values[row.key] = json.loads(row.value)
        except (TypeError, ValueError):
            continue
    return values


def save_settings(session: Session, values: dict[str, Any]) -> None:
    now = datetime.now(timezone.utc)
    for key, value in values.items():
        if key not in DEFAULT_SETTINGS:
            continue
        row = session.get(SiteSetting, key)
        if row is None:
            row = SiteSetting(key=key, updated_at=now)
            session.add(row)
        row.value = json.dumps(value, ensure_ascii=False)
        row.updated_at = now


def _iso(value: datetime | None) -> str:
    if value is None:
        return "1970-01-01T00:00:00Z"
    if value.tzinfo is None:
        value = value.replace(tzinfo=timezone.utc)
    return value.astimezone(timezone.utc).isoformat().replace("+00:00", "Z")


def page_export(page: SitePage) -> dict[str, Any]:
    return {
        "slug": page.slug,
        "title": page.title,
        "metaDescription": page.meta_description or "",
        "version": page.version,
        "updatedAt": _iso(page.updated_at),
        "blocks": parse_blocks(page.blocks),
    }


def build_export(
    pages: Iterable[dict[str, Any]],
    settings: dict[str, Any],
    featured_book: dict[str, Any] | None = None,
) -> dict[str, Any]:
    ordered = sorted(pages, key=lambda item: str(item.get("slug", "")))
    return {
        "version": 1,
        "pages": ordered,
        "featuredBook": featured_book,
        "settings": {
            key: settings.get(key, DEFAULT_SETTINGS[key])
            for key in DEFAULT_SETTINGS
        },
    }


def canonical_bytes(payload: dict[str, Any]) -> bytes:
    return json.dumps(
        payload, ensure_ascii=False, separators=(",", ":")
    ).encode("utf-8")


def etag_for(payload: dict[str, Any]) -> str:
    return '"' + hashlib.sha256(canonical_bytes(payload)).hexdigest() + '"'