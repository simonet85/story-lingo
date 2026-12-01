from __future__ import annotations

import logging
from datetime import datetime
from urllib.parse import quote

from fastapi import APIRouter, Form, HTTPException, Request
from sqlalchemy.orm import Session

from .docs_store import (
    DOC_SECTION_LABELS,
    DOC_SECTIONS,
    DocsError,
    list_docs,
    read_doc,
    validate_doc,
    write_doc,
)
from .rebuild import trigger_rebuild
from .routes import (
    AdminDep,
    SettingsDep,
    _check_csrf,
    _format_updated,
    _redirect,
    _render,
)

logger = logging.getLogger("storylingo.admin.docs")

router = APIRouter(prefix="/admin", tags=["admin"], include_in_schema=False)

_NOTICES = {
    "saved": "Document enregistré.",
    "created": "Document créé.",
}


def _format_date(value: str) -> str:
    try:
        return _format_updated(datetime.fromisoformat(value))
    except ValueError:
        return "—"


def _entry_view(entry) -> dict:
    return {
        "section": entry.section,
        "slug": entry.slug,
        "title": entry.title,
        "description": entry.description,
        "order": entry.order,
        "draft": entry.draft,
        "bytes": entry.bytes,
        "updated_at": _format_date(entry.updated_at),
    }


@router.get("/docs")
def docs_page(
    request: Request,
    session: AdminDep,
    settings: SettingsDep,
    notice: str | None = None,
):
    sections = list_docs(settings)
    return _render(
        request,
        "docs.html",
        {
            "csrf": session.csrf,
            "sections": [
                {
                    "id": section,
                    "label": DOC_SECTION_LABELS[section],
                    "entries": [
                        _entry_view(entry) for entry in sections[section]
                    ],
                }
                for section in DOC_SECTIONS
            ],
            "notice": _NOTICES.get(notice or ""),
        },
    )


@router.get("/docs/{section}/{slug}")
def doc_edit_page(
    request: Request,
    session: AdminDep,
    settings: SettingsDep,
    section: str,
    slug: str,
    notice: str | None = None,
):
    try:
        entry, body = read_doc(settings, section, slug)
    except DocsError as error:
        raise HTTPException(status_code=404, detail=str(error)) from None
    return _render(
        request,
        "doc_edit.html",
        {
            "csrf": session.csrf,
            "section": section,
            "section_label": DOC_SECTION_LABELS[section],
            "slug": slug,
            "entry": _entry_view(entry) if entry is not None else None,
            "form": {
                "title": entry.title if entry is not None else "",
                "description": entry.description if entry is not None else "",
                "order": entry.order if entry is not None else 0,
                "draft": entry.draft if entry is not None else False,
                "body": body,
            },
            "notice": _NOTICES.get(notice or ""),
            "error": None,
        },
    )


@router.post("/docs/{section}/{slug}")
def save_doc(
    request: Request,
    session: AdminDep,
    settings: SettingsDep,
    section: str,
    slug: str,
    csrf: str = Form(""),
    title: str = Form(""),
    description: str = Form(""),
    order: str = Form("0"),
    draft: str = Form(""),
    body: str = Form(""),
):
    _check_csrf(session, csrf)
    try:
        existing, _ = read_doc(settings, section, slug)
    except DocsError as error:
        raise HTTPException(status_code=404, detail=str(error)) from None
    existed = existing is not None
    try:
        document = validate_doc(
            section=section,
            slug=slug,
            title=title,
            description=description,
            order=order,
            draft=bool(draft),
            body=body,
        )
    except DocsError as error:
        return _render(
            request,
            "doc_edit.html",
            {
                "csrf": session.csrf,
                "section": section,
                "section_label": DOC_SECTION_LABELS.get(section, section),
                "slug": slug,
                "entry": None,
                "form": {
                    "title": title,
                    "description": description,
                    "order": order,
                    "draft": bool(draft),
                    "body": body,
                },
                "notice": None,
                "error": str(error),
            },
            status_code=400,
        )

    write_doc(settings, document)
    trigger_rebuild(settings, reason="docs")
    logger.info(
        "Admin doc saved section=%s slug=%s by=%s",
        section,
        slug,
        session.user_id,
    )
    notice = "saved" if existed else "created"
    return _redirect(f"/admin/docs/{section}/{quote(slug)}?notice={notice}")