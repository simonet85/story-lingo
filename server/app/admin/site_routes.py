from __future__ import annotations

import io
import logging
import os
import uuid
from datetime import datetime, timezone
from pathlib import Path
from typing import Any
from urllib.parse import quote

from fastapi import APIRouter, File, Form, HTTPException, Request, UploadFile
from PIL import Image, UnidentifiedImageError
from sqlalchemy import func, select
from sqlalchemy.orm import Session

from ..models import Book, MediaAsset, SitePage
from ..site_content import (
    ContentError,
    MEDIA_KINDS,
    SETTINGS_FORM_KEYS,
    blocks_json,
    load_settings,
    normalize_blocks,
    normalize_page,
    normalize_settings,
    parse_blocks,
    save_settings,
    validate_alt,
    validate_media_kind,
)
from .routes import (
    AdminDep,
    OwnerDep,
    SessionDep,
    SettingsDep,
    _check_csrf,
    _format_updated,
    _redirect,
    _render,
)
from .rebuild import read_rebuild_status, trigger_rebuild

logger = logging.getLogger("storylingo.admin.site")

router = APIRouter(prefix="/admin", tags=["admin"], include_in_schema=False)

Image.MAX_IMAGE_PIXELS = 40_000_000
THUMB_SIDE = 480

_MEDIA_FORMATS = {
    "JPEG": (".jpg", "image/jpeg"),
    "PNG": (".png", "image/png"),
    "WEBP": (".webp", "image/webp"),
}

_NOTICES = {
    "created": "Page « {slug} » créée.",
    "updated": "Page « {slug} » enregistrée.",
    "published": "Page « {slug} » publiée ; elle est servie par /v1/site.",
    "unpublished": "Page « {slug} » repassée en brouillon.",
    "duplicated": "Page dupliquée sous le slug « {slug} ».",
    "archived": "Page « {slug} » archivée.",
    "restored": "Page « {slug} » restaurée.",
    "settings": "Réglages du site enregistrés.",
    "rebuild": "Reconstruction de la vitrine demandée.",
    "rebuild-off": "Reconstruction non configurée sur ce serveur.",
    "media": "Média ajouté à la médiathèque.",
    "media-archived": "Média archivé ; son URL publique ne répond plus.",
    "media-restored": "Média restauré.",
}


def _notice(notice: str | None, slug: str | None) -> str | None:
    template = _NOTICES.get(notice or "")
    if template is None:
        return None
    return template.format(slug=slug or "")


def _page_or_404(session_db: Session, slug: str) -> SitePage:
    page = session_db.scalars(
        select(SitePage).where(SitePage.slug == slug)
    ).first()
    if page is None:
        raise HTTPException(status_code=404, detail="Page inconnue.")
    return page


def _title_taken(
    session_db: Session, title: str, *, exclude_slug: str | None = None
) -> str | None:
    query = select(SitePage.slug).where(
        SitePage.status == "published",
        SitePage.archived_at.is_(None),
        func.lower(SitePage.title) == title.lower(),
    )
    if exclude_slug is not None:
        query = query.where(SitePage.slug != exclude_slug)
    return session_db.scalars(query).first()


def _published_media_users(session_db: Session, filename: str) -> list[str]:
    src = f"/media/{filename}"
    pages = session_db.scalars(
        select(SitePage).where(
            SitePage.status == "published", SitePage.archived_at.is_(None)
        )
    ).all()
    return sorted(
        page.slug
        for page in pages
        if any(block.get("src") == src for block in parse_blocks(page.blocks))
    )


def _page_view(page: SitePage) -> dict[str, Any]:
    blocks = parse_blocks(page.blocks)
    return {
        "slug": page.slug,
        "title": page.title,
        "meta_description": page.meta_description or "",
        "status": page.status,
        "version": page.version,
        "updated_at": _format_updated(page.updated_at),
        "updated_by": page.updated_by,
        "archived": page.archived_at is not None,
        "block_count": len(blocks),
    }


def _media_view(asset: MediaAsset) -> dict[str, Any]:
    return {
        "id": asset.id,
        "kind": asset.kind,
        "filename": asset.filename,
        "thumb": asset.thumb,
        "preview": f"/media/{asset.thumb or asset.filename}",
        "url": f"/media/{asset.filename}",
        "original_name": asset.original_name,
        "alt": asset.alt,
        "width": asset.width,
        "height": asset.height,
        "bytes": asset.bytes,
        "size": _format_bytes(asset.bytes),
        "created_at": _format_updated(asset.created_at),
        "archived": asset.archived_at is not None,
    }


def _format_bytes(value: int) -> str:
    if value >= 1024 * 1024:
        return f"{value / (1024 * 1024):.1f} Mo".replace(".", ",")
    return f"{max(1, round(value / 1024))} Ko"


def _active_media(session_db: Session) -> list[MediaAsset]:
    return list(
        session_db.scalars(
            select(MediaAsset)
            .where(MediaAsset.archived_at.is_(None))
            .order_by(MediaAsset.created_at.desc(), MediaAsset.id.desc())
        ).all()
    )


@router.get("/site")
def site_pages(
    request: Request,
    session: AdminDep,
    session_db: SessionDep,
    status: str = "all",
    q: str = "",
    notice: str | None = None,
    page: str | None = None,
):
    records = session_db.scalars(select(SitePage).order_by(SitePage.slug)).all()
    pages = [_page_view(record) for record in records]
    active = [item for item in pages if not item["archived"]]
    archived = [item for item in pages if item["archived"]]
    stats = {
        "total": len(active),
        "published": sum(1 for item in active if item["status"] == "published"),
        "draft": sum(1 for item in active if item["status"] == "draft"),
        "archived": len(archived),
    }

    if status == "archived":
        visible = archived
    elif status == "published":
        visible = [item for item in active if item["status"] == "published"]
    elif status == "draft":
        visible = [item for item in active if item["status"] == "draft"]
    else:
        status = "all"
        visible = active

    query = q.strip().lower()[:80]
    if query:
        visible = [
            item
            for item in visible
            if query in f"{item['title']} {item['slug']}".lower()
        ]

    return _render(
        request,
        "site_pages.html",
        {
            "csrf": session.csrf,
            "pages": visible,
            "stats": stats,
            "status": status,
            "query": q.strip()[:80],
            "notice": _notice(notice, page),
        },
    )


MAX_FORM_BLOCKS = 40


def _form_text(form: Any, key: str) -> str:
    value = form.get(key)
    return value if isinstance(value, str) else ""


def _parse_item_lines(raw: str, *, kind: str) -> list[dict[str, str]]:
    items: list[dict[str, str]] = []
    for number, line in enumerate(raw.splitlines(), 1):
        line = line.strip()
        if not line:
            continue
        if "|" not in line:
            raise ContentError(
                f"Ligne {number} : séparez le texte et le détail par « | »."
            )
        head, body = (part.strip() for part in line.split("|", 1))
        if kind == "cards":
            items.append({"title": head, "body": body})
        else:
            items.append({"question": head, "answer": body})
    return items


def _blocks_from_form(form: Any) -> list[dict[str, Any]]:
    blocks: list[dict[str, Any]] = []
    index = 0
    while f"block_{index}_kind" in form:
        if index >= MAX_FORM_BLOCKS:
            raise ContentError("Trop de blocs dans le formulaire.")
        kind = _form_text(form, f"block_{index}_kind")
        prefix = f"block_{index}_"

        def at(name: str, prefix: str = prefix) -> str:
            return _form_text(form, prefix + name)

        if kind == "hero":
            blocks.append(
                {
                    "type": "hero",
                    "eyebrow": at("eyebrow"),
                    "heading": at("heading"),
                    "emphasis": at("emphasis"),
                    "headingTail": at("heading_tail"),
                    "lead": at("lead"),
                    "ctaLabel": at("cta_label"),
                    "ctaHref": at("cta_href"),
                    "secondaryLabel": at("secondary_label"),
                    "secondaryHref": at("secondary_href"),
                    "note": at("note"),
                }
            )
        elif kind == "text":
            blocks.append(
                {
                    "type": "text",
                    "heading": at("heading"),
                    "body": at("body"),
                }
            )
        elif kind == "cards":
            blocks.append(
                {
                    "type": "cards",
                    "heading": at("heading"),
                    "items": _parse_item_lines(at("items"), kind="cards"),
                }
            )
        elif kind == "faq":
            blocks.append(
                {
                    "type": "faq",
                    "heading": at("heading"),
                    "items": _parse_item_lines(at("items"), kind="faq"),
                }
            )
        elif kind == "image":
            blocks.append(
                {
                    "type": "image",
                    "src": at("src"),
                    "alt": at("alt"),
                    "caption": at("caption"),
                }
            )
        else:
            raise ContentError(f"Bloc {index + 1} : type inconnu.")
        index += 1
    return blocks


def _media_options(session_db: Session) -> list[dict[str, str]]:
    return [
        {
            "filename": asset.filename,
            "src": f"/media/{asset.filename}",
            "label": asset.alt or asset.original_name or asset.filename,
        }
        for asset in _active_media(session_db)
    ]


def _render_page_form(
    request: Request,
    session: AdminDep,
    session_db: Session,
    *,
    page: SitePage | None,
    form: dict[str, Any],
    blocks: list[dict[str, Any]],
    error: str | None = None,
    notice: str | None = None,
    status_code: int = 200,
):
    return _render(
        request,
        "site_page_edit.html",
        {
            "csrf": session.csrf,
            "page": _page_view(page) if page is not None else None,
            "form": form,
            "blocks": blocks,
            "media": _media_options(session_db),
            "error": error,
            "notice": notice,
        },
        status_code=status_code,
    )


@router.get("/site/new")
def new_site_page(request: Request, session: AdminDep, session_db: SessionDep):
    return _render_page_form(
        request,
        session,
        session_db,
        page=None,
        form={"slug": "", "title": "", "meta_description": ""},
        blocks=[{"type": "text", "heading": "", "body": ""}],
    )


@router.post("/site/new")
async def create_site_page(
    request: Request,
    session: AdminDep,
    settings: SettingsDep,
    session_db: SessionDep,
):
    form = await request.form()
    _check_csrf(session, _form_text(form, "csrf"))
    raw_form = {
        "slug": _form_text(form, "slug"),
        "title": _form_text(form, "title"),
        "meta_description": _form_text(form, "meta_description"),
    }
    try:
        content = normalize_page(
            slug=raw_form["slug"],
            title=raw_form["title"],
            meta_description=raw_form["meta_description"],
            blocks=_blocks_from_form(form),
        )
    except ContentError as error:
        return _render_page_form(
            request,
            session,
            session_db,
            page=None,
            form=raw_form,
            blocks=_blocks_from_form_safe(form),
            error=str(error),
            status_code=400,
        )

    existing = session_db.scalars(
        select(SitePage).where(SitePage.slug == content["slug"])
    ).first()
    if existing is not None:
        return _render_page_form(
            request,
            session,
            session_db,
            page=None,
            form=raw_form,
            blocks=_blocks_from_form_safe(form),
            error=(
                "Ce slug est déjà utilisé, y compris par une page archivée. "
                "Choisissez-en un autre."
            ),
            status_code=400,
        )

    page = SitePage(
        slug=content["slug"],
        title=content["title"],
        meta_description=content["metaDescription"],
        blocks=blocks_json(content["blocks"]),
        status="draft",
        version=1,
        updated_at=datetime.now(timezone.utc),
        updated_by=session.email,
    )
    session_db.add(page)
    session_db.commit()
    trigger_rebuild(settings, reason="page-created")
    logger.info("Admin site page created slug=%s", page.slug)
    return _redirect(f"/admin/site/{quote(page.slug)}?notice=created")


def _blocks_from_form_safe(form: Any) -> list[dict[str, Any]]:
    try:
        return _blocks_from_form(form)
    except ContentError:
        return [{"type": "text", "heading": "", "body": ""}]


@router.get("/site/reglages")
def site_settings_page(
    request: Request,
    session: OwnerDep,
    session_db: SessionDep,
    notice: str | None = None,
    error: str | None = None,
):
    return _render_settings(
        request,
        session,
        session_db,
        values=load_settings(session_db),
        error=error,
        notice=_notice(notice, None),
    )


def _settings_form(values: dict[str, Any]) -> dict[str, str]:
    form: dict[str, str] = {}
    for form_key, model_key in SETTINGS_FORM_KEYS:
        value = values.get(model_key)
        form[form_key] = "" if value is None else str(value)
    return form


def _render_settings(
    request: Request,
    session: AdminDep,
    session_db: Session,
    *,
    values: dict[str, Any],
    error: str | None = None,
    status_code: int = 200,
    notice: str | None = None,
):
    books = session_db.scalars(select(Book).order_by(Book.id)).all()
    rebuild_settings = request.app.state.settings
    return _render(
        request,
        "site_settings.html",
        {
            "csrf": session.csrf,
            "form": _settings_form(values),
            "books": [
                {"id": book.id, "title": book.title, "title_fr": book.title_fr}
                for book in books
            ],
            "media": _media_options(session_db),
            "rebuild": {
                "enabled": rebuild_settings.site_rebuild_trigger is not None,
                "status": read_rebuild_status(rebuild_settings),
            },
            "notice": notice,
            "error": error,
        },
        status_code=status_code,
    )


@router.post("/site/reglages")
def save_site_settings(
    request: Request,
    session: AdminDep,
    settings: SettingsDep,
    session_db: SessionDep,
    csrf: str = Form(""),
    site_name: str = Form(""),
    tagline: str = Form(""),
    app_web_url: str = Form(""),
    store_android: str = Form("soon"),
    store_ios: str = Form("soon"),
    store_notice: str = Form(""),
    contact_email: str = Form(""),
    featured_book_id: str = Form(""),
    og_media: str = Form(""),
    price_monthly: str = Form(""),
    price_yearly: str = Form(""),
    price_currency: str = Form(""),
    price_note: str = Form(""),
):
    _check_csrf(session, csrf)
    raw = {
        "site_name": site_name,
        "tagline": tagline,
        "app_web_url": app_web_url,
        "store_android": store_android,
        "store_ios": store_ios,
        "store_notice": store_notice,
        "contact_email": contact_email,
        "featured_book_id": featured_book_id,
        "og_media": og_media,
        "price_monthly": price_monthly,
        "price_yearly": price_yearly,
        "price_currency": price_currency,
        "price_note": price_note,
    }
    book_ids = {
        book_id
        for book_id in session_db.scalars(select(Book.id)).all()
    }
    media_files = {asset.filename for asset in _active_media(session_db)}
    try:
        values = normalize_settings(
            raw, book_ids=book_ids, media_files=media_files
        )
    except ContentError as error:
        current = dict(load_settings(session_db))
        for form_key, model_key in SETTINGS_FORM_KEYS:
            current[model_key] = raw[form_key] if raw[form_key] else None
        current["priceMonthly"] = raw["price_monthly"]
        current["priceYearly"] = raw["price_yearly"]
        return _render_settings(
            request,
            session,
            session_db,
            values=current,
            error=str(error),
            status_code=400,
        )

    save_settings(session_db, values)
    session_db.commit()
    trigger_rebuild(settings, reason="settings")
    logger.info("Admin site settings updated")
    return _redirect("/admin/site/reglages?notice=settings")


@router.post("/site/rebuild")
def rebuild_site(
    session: OwnerDep,
    settings: SettingsDep,
    csrf: str = Form(""),
):
    _check_csrf(session, csrf)
    if not trigger_rebuild(settings, reason="manual"):
        return _redirect("/admin/site/reglages?notice=rebuild-off")
    return _redirect("/admin/site/reglages?notice=rebuild")


@router.get("/site/{slug}")
def edit_site_page(
    request: Request,
    session: AdminDep,
    session_db: SessionDep,
    slug: str,
    notice: str | None = None,
):
    page = _page_or_404(session_db, slug)
    blocks = parse_blocks(page.blocks) or [{"type": "text", "heading": "", "body": ""}]
    return _render_page_form(
        request,
        session,
        session_db,
        page=page,
        form={
            "slug": page.slug,
            "title": page.title,
            "meta_description": page.meta_description or "",
        },
        blocks=blocks,
        error=None,
        notice=_notice(notice, page.slug),
    )


@router.post("/site/{slug}")
async def update_site_page(
    request: Request,
    session: AdminDep,
    settings: SettingsDep,
    session_db: SessionDep,
    slug: str,
):
    page = _page_or_404(session_db, slug)
    form = await request.form()
    _check_csrf(session, _form_text(form, "csrf"))
    raw_form = {
        "slug": page.slug,
        "title": _form_text(form, "title"),
        "meta_description": _form_text(form, "meta_description"),
    }
    try:
        content = normalize_page(
            slug=page.slug,
            title=raw_form["title"],
            meta_description=raw_form["meta_description"],
            blocks=_blocks_from_form(form),
        )
    except ContentError as error:
        return _render_page_form(
            request,
            session,
            session_db,
            page=page,
            form=raw_form,
            blocks=_blocks_from_form_safe(form),
            error=str(error),
            status_code=400,
        )

    if page.status == "published":
        conflict = _title_taken(
            session_db, content["title"], exclude_slug=page.slug
        )
        if conflict is not None:
            return _render_page_form(
                request,
                session,
                session_db,
                page=page,
                form=raw_form,
                blocks=_blocks_from_form_safe(form),
                error=(
                    "Une autre page publiée porte déjà ce titre : "
                    f"« {conflict} ». Choisissez un titre distinct."
                ),
                status_code=400,
            )

    page.title = content["title"]
    page.meta_description = content["metaDescription"]
    page.blocks = blocks_json(content["blocks"])
    page.version += 1
    page.updated_at = datetime.now(timezone.utc)
    page.updated_by = session.email
    session_db.commit()
    trigger_rebuild(settings, reason="page-updated")
    logger.info("Admin site page updated slug=%s", page.slug)
    return _redirect(f"/admin/site/{quote(page.slug)}?notice=updated")


@router.post("/site/{slug}/publish")
def publish_site_page(
    session: AdminDep,
    settings: SettingsDep,
    session_db: SessionDep,
    slug: str,
    csrf: str = Form(""),
):
    _check_csrf(session, csrf)
    page = _page_or_404(session_db, slug)
    if page.archived_at is not None:
        raise HTTPException(
            status_code=409, detail="Restaurez la page avant de la publier."
        )
    conflict = _title_taken(session_db, page.title, exclude_slug=page.slug)
    if conflict is not None:
        raise HTTPException(
            status_code=409,
            detail=(
                "Une autre page publiée porte déjà ce titre : "
                f"« {conflict} »."
            ),
        )
    page.status = "published"
    page.version += 1
    page.updated_at = datetime.now(timezone.utc)
    session_db.commit()
    trigger_rebuild(settings, reason="page-published")
    logger.info("Admin site page published slug=%s", page.slug)
    return _redirect(f"/admin/site?notice=published&page={quote(page.slug)}")


@router.post("/site/{slug}/unpublish")
def unpublish_site_page(
    session: AdminDep,
    settings: SettingsDep,
    session_db: SessionDep,
    slug: str,
    csrf: str = Form(""),
):
    _check_csrf(session, csrf)
    page = _page_or_404(session_db, slug)
    page.status = "draft"
    page.version += 1
    page.updated_at = datetime.now(timezone.utc)
    session_db.commit()
    trigger_rebuild(settings, reason="page-unpublished")
    logger.info("Admin site page unpublished slug=%s", page.slug)
    return _redirect(f"/admin/site?notice=unpublished&page={quote(page.slug)}")


@router.post("/site/{slug}/duplicate")
def duplicate_site_page(
    session: AdminDep,
    settings: SettingsDep,
    session_db: SessionDep,
    slug: str,
    csrf: str = Form(""),
):
    _check_csrf(session, csrf)
    page = _page_or_404(session_db, slug)
    base = f"{page.slug}-copie"[:110]
    candidate = base
    counter = 2
    while session_db.scalars(
        select(SitePage).where(SitePage.slug == candidate)
    ).first():
        candidate = f"{base}-{counter}"
        counter += 1
    copy = SitePage(
        slug=candidate,
        title=f"{page.title} (copie)"[:200],
        meta_description=page.meta_description or "",
        blocks=page.blocks,
        status="draft",
        version=1,
        updated_at=datetime.now(timezone.utc),
        updated_by=session.email,
    )
    session_db.add(copy)
    session_db.commit()
    trigger_rebuild(settings, reason="page-duplicated")
    logger.info("Admin site page duplicated from=%s to=%s", page.slug, copy.slug)
    return _redirect(f"/admin/site?notice=duplicated&page={quote(copy.slug)}")


@router.post("/site/{slug}/archive")
def archive_site_page(
    session: AdminDep,
    settings: SettingsDep,
    session_db: SessionDep,
    slug: str,
    csrf: str = Form(""),
):
    _check_csrf(session, csrf)
    page = _page_or_404(session_db, slug)
    page.archived_at = datetime.now(timezone.utc)
    page.status = "draft"
    page.version += 1
    page.updated_at = page.archived_at
    session_db.commit()
    trigger_rebuild(settings, reason="page-archived")
    logger.info("Admin site page archived slug=%s", page.slug)
    return _redirect(f"/admin/site?notice=archived&page={quote(page.slug)}")


@router.post("/site/{slug}/restore")
def restore_site_page(
    session: AdminDep,
    settings: SettingsDep,
    session_db: SessionDep,
    slug: str,
    csrf: str = Form(""),
):
    _check_csrf(session, csrf)
    page = _page_or_404(session_db, slug)
    page.archived_at = None
    page.version += 1
    page.updated_at = datetime.now(timezone.utc)
    session_db.commit()
    trigger_rebuild(settings, reason="page-restored")
    logger.info("Admin site page restored slug=%s", page.slug)
    return _redirect(f"/admin/site?notice=restored&page={quote(page.slug)}")


# ---------- Media library ----------


@router.get("/media")
def media_page(
    request: Request,
    session: AdminDep,
    session_db: SessionDep,
    show: str = "active",
    notice: str | None = None,
):
    records = session_db.scalars(
        select(MediaAsset).order_by(
            MediaAsset.created_at.desc(), MediaAsset.id.desc()
        )
    ).all()
    active = [item for item in records if item.archived_at is None]
    archived = [item for item in records if item.archived_at is not None]
    assets = archived if show == "archived" else active
    stats = {
        "total": len(active),
        "archived": len(archived),
        "bytes": _format_bytes(sum(item.bytes for item in active)),
        "kinds": len({item.kind for item in active}),
    }
    return _render(
        request,
        "media.html",
        {
            "csrf": session.csrf,
            "assets": [_media_view(item) for item in assets],
            "stats": stats,
            "show": "archived" if show == "archived" else "active",
            "kinds": MEDIA_KINDS,
            "notice": _notice(notice, None),
            "error": None,
        },
    )


def _read_upload(upload: UploadFile, limit: int) -> bytes:
    data = upload.file.read(limit + 1)
    if not data:
        raise ContentError("Le fichier est vide.")
    if len(data) > limit:
        raise ContentError(
            f"Image trop volumineuse (max {max(1, limit // (1024 * 1024))} Mo)."
        )
    return data


def _decode_image(data: bytes) -> Image.Image:
    try:
        with Image.open(io.BytesIO(data)) as probe:
            fmt = probe.format
            probe.verify()
        if fmt not in _MEDIA_FORMATS:
            raise ContentError("Formats acceptés : JPEG, PNG ou WebP.")
        image = Image.open(io.BytesIO(data))
        image.load()
        return image
    except ContentError:
        raise
    except (
        UnidentifiedImageError,
        OSError,
        ValueError,
        Image.DecompressionBombError,
    ) as error:
        raise ContentError(
            "Le fichier n'est pas une image JPEG, PNG ou WebP valide."
        ) from error


def _store_media(
    settings: Any, data: bytes, image: Image.Image, fmt: str
) -> tuple[str, str | None]:
    media_dir = Path(settings.media_dir)
    media_dir.mkdir(parents=True, exist_ok=True)
    stem = uuid.uuid4().hex
    extension, _mime = _MEDIA_FORMATS[fmt]
    filename = f"{stem}{extension}"
    target = media_dir / filename
    temporary = media_dir / f".{filename}.tmp"
    temporary.write_bytes(data)
    os.replace(temporary, target)

    thumb_name: str | None = None
    candidate: str | None = None
    try:
        thumb = image.copy()
        thumb.thumbnail((THUMB_SIDE, THUMB_SIDE), Image.Resampling.LANCZOS)
        if thumb.mode not in ("RGB", "L"):
            thumb = thumb.convert("RGB")
        candidate = f"{stem}-thumb.jpg"
        thumb_target = media_dir / candidate
        thumb_temporary = media_dir / f".{candidate}.tmp"
        thumb.save(thumb_temporary, "JPEG", quality=82, optimize=True)
        os.replace(thumb_temporary, thumb_target)
        thumb_name = candidate
    except OSError:
        thumb_name = None
        if candidate is not None:
            (media_dir / candidate).unlink(missing_ok=True)
    return filename, thumb_name


@router.post("/media")
def upload_media(
    request: Request,
    session: AdminDep,
    settings: SettingsDep,
    session_db: SessionDep,
    csrf: str = Form(""),
    kind: str = Form("cover"),
    alt: str = Form(""),
    file: UploadFile = File(...),
):
    _check_csrf(session, csrf)
    try:
        media_kind = validate_media_kind(kind)
        alt_text = validate_alt(alt)
        data = _read_upload(file, settings.admin_max_media_bytes)
        image = _decode_image(data)
    except ContentError as error:
        return _render_media_error(request, session, session_db, str(error))

    filename, thumb = _store_media(settings, data, image, image.format or "")
    asset = MediaAsset(
        kind=media_kind,
        filename=filename,
        thumb=thumb,
        original_name=(file.filename or "")[:200],
        mime=_MEDIA_FORMATS.get(image.format or "", ("", ""))[1]
        or (file.content_type or ""),
        alt=alt_text,
        width=image.width,
        height=image.height,
        bytes=len(data),
        created_at=datetime.now(timezone.utc),
    )
    session_db.add(asset)
    session_db.commit()
    trigger_rebuild(settings, reason="media-uploaded")
    logger.info(
        "Admin media uploaded kind=%s filename=%s bytes=%s",
        asset.kind,
        asset.filename,
        asset.bytes,
    )
    return _redirect("/admin/media?notice=media")


def _render_media_error(
    request: Request,
    session: AdminDep,
    session_db: Session,
    message: str,
):
    records = _active_media(session_db)
    return _render(
        request,
        "media.html",
        {
            "csrf": session.csrf,
            "assets": [_media_view(item) for item in records],
            "stats": {
                "total": len(records),
                "archived": 0,
                "bytes": _format_bytes(sum(item.bytes for item in records)),
                "kinds": len({item.kind for item in records}),
            },
            "show": "active",
            "kinds": MEDIA_KINDS,
            "notice": None,
            "error": message,
        },
        status_code=400,
    )


@router.post("/media/{asset_id}/archive")
def archive_media(
    session: AdminDep,
    settings: SettingsDep,
    session_db: SessionDep,
    asset_id: int,
    csrf: str = Form(""),
):
    _check_csrf(session, csrf)
    asset = session_db.get(MediaAsset, asset_id)
    if asset is None:
        raise HTTPException(status_code=404, detail="Média inconnu.")
    users = _published_media_users(session_db, asset.filename)
    if users:
        raise HTTPException(
            status_code=409,
            detail=(
                "Ce média est utilisé par la page publiée "
                f"« {users[0]} ». Retirez l'image ou dépubliez la page "
                "avant de l'archiver."
            ),
        )
    asset.archived_at = datetime.now(timezone.utc)
    session_db.commit()
    trigger_rebuild(settings, reason="media-archived")
    logger.info("Admin media archived id=%s", asset.id)
    return _redirect("/admin/media?notice=media-archived")


@router.post("/media/{asset_id}/restore")
def restore_media(
    session: AdminDep,
    settings: SettingsDep,
    session_db: SessionDep,
    asset_id: int,
    csrf: str = Form(""),
):
    _check_csrf(session, csrf)
    asset = session_db.get(MediaAsset, asset_id)
    if asset is None:
        raise HTTPException(status_code=404, detail="Média inconnu.")
    asset.archived_at = None
    session_db.commit()
    trigger_rebuild(settings, reason="media-restored")
    logger.info("Admin media restored id=%s", asset.id)
    return _redirect("/admin/media?notice=media-restored")