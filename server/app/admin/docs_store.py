from __future__ import annotations

import json
import logging
import os
import re
from dataclasses import dataclass
from datetime import datetime, timezone
from pathlib import Path

from ..config import Settings

logger = logging.getLogger("storylingo.admin.docs")

DOC_SECTIONS = ("guide", "tech")
DOC_SECTION_LABELS = {"guide": "Guides", "tech": "Technique"}
SLUG_PATTERN = re.compile(r"^[a-z0-9][a-z0-9-]{0,79}$")
TITLE_MAX = 47
DESCRIPTION_MAX = 155
ORDER_MAX = 999
BODY_MAX_BYTES = 100_000


class DocsError(ValueError):
    pass


@dataclass(frozen=True)
class DocEntry:
    section: str
    slug: str
    title: str
    description: str
    order: int
    draft: bool
    updated_at: str
    bytes: int


def _section_dir(settings: Settings, section: str) -> Path:
    if section not in DOC_SECTIONS:
        raise DocsError("Section inconnue.")
    root = Path(settings.docs_dir).resolve()
    folder = (root / section).resolve()
    if not folder.is_relative_to(root):
        raise DocsError("Section inconnue.")
    return folder


def _doc_path(settings: Settings, section: str, slug: str) -> Path:
    if not SLUG_PATTERN.fullmatch(slug):
        raise DocsError("Identifiant de document invalide.")
    folder = _section_dir(settings, section)
    path = (folder / f"{slug}.md").resolve()
    if not path.is_relative_to(folder):
        raise DocsError("Chemin de document invalide.")
    return path


def _unquote(value: str) -> str:
    value = value.strip()
    if len(value) >= 2 and value[0] == value[-1] and value[0] in "\"'":
        if value[0] == '"':
            try:
                return json.loads(value)
            except json.JSONDecodeError:
                return value[1:-1]
        return value[1:-1]
    return value


def _parse_front_matter(text: str) -> tuple[dict[str, str], str]:
    if not text.startswith("---\n"):
        raise DocsError("En-tête du document introuvable.")
    end = text.find("\n---", 4)
    if end == -1:
        raise DocsError("En-tête du document incomplet.")
    header = text[4:end]
    body = text[end + 4 :].lstrip("\n")
    data: dict[str, str] = {}
    for line in header.splitlines():
        if not line.strip() or line.lstrip().startswith("#"):
            continue
        key, sep, value = line.partition(":")
        if not sep:
            raise DocsError("En-tête du document invalide.")
        data[key.strip()] = value.strip()
    return data, body


def _strip_title(body: str) -> str:
    lines = body.splitlines()
    if lines and lines[0].startswith("# "):
        lines = lines[1:]
        while lines and not lines[0].strip():
            lines = lines[1:]
    return "\n".join(lines).strip("\n")


def _entry(settings: Settings, section: str, path: Path) -> DocEntry:
    try:
        data, body = _parse_front_matter(path.read_text(encoding="utf-8"))
    except (OSError, UnicodeDecodeError, DocsError) as error:
        logger.warning("Document illisible path=%s error=%s", path.name, error)
        data, body = {}, ""
    try:
        order = int(data.get("order", "0"))
    except ValueError:
        order = 0
    stat = path.stat()
    return DocEntry(
        section=section,
        slug=path.stem,
        title=_unquote(data.get("title", "")) or path.stem,
        description=_unquote(data.get("description", "")),
        order=max(0, order),
        draft=_unquote(data.get("draft", "")).lower() == "true",
        updated_at=datetime.fromtimestamp(
            stat.st_mtime, tz=timezone.utc
        ).isoformat(),
        bytes=len(body.encode("utf-8")),
    )


def list_docs(settings: Settings) -> dict[str, list[DocEntry]]:
    result: dict[str, list[DocEntry]] = {}
    for section in DOC_SECTIONS:
        folder = _section_dir(settings, section)
        entries: list[DocEntry] = []
        if folder.is_dir():
            for path in sorted(folder.glob("*.md")):
                if path.is_file():
                    entries.append(_entry(settings, section, path))
        entries.sort(key=lambda entry: (entry.order, entry.slug))
        result[section] = entries
    return result


def read_doc(
    settings: Settings, section: str, slug: str
) -> tuple[DocEntry | None, str]:
    path = _doc_path(settings, section, slug)
    if not path.is_file():
        return None, ""
    _, body = _parse_front_matter(path.read_text(encoding="utf-8"))
    return _entry(settings, section, path), _strip_title(body)


def validate_doc(
    *,
    section: str,
    slug: str,
    title: str,
    description: str,
    order: str | int,
    draft: bool,
    body: str,
) -> dict[str, object]:
    if section not in DOC_SECTIONS:
        raise DocsError("Section inconnue.")
    if not SLUG_PATTERN.fullmatch(slug):
        raise DocsError(
            "L'identifiant doit contenir 1 à 80 caractères : "
            "minuscules, chiffres et tirets."
        )
    clean_title = title.strip()
    if not clean_title:
        raise DocsError("Le titre est requis.")
    if len(clean_title) > TITLE_MAX:
        raise DocsError(
            f"Le titre dépasse {TITLE_MAX} caractères "
            "(le suffixe « — Storylingo » est ajouté automatiquement)."
        )
    clean_description = description.strip()
    if len(clean_description) > DESCRIPTION_MAX:
        raise DocsError(
            f"La description dépasse {DESCRIPTION_MAX} caractères."
        )
    try:
        clean_order = int(order)
    except (TypeError, ValueError):
        raise DocsError("L'ordre doit être un entier.") from None
    if not 0 <= clean_order <= ORDER_MAX:
        raise DocsError(f"L'ordre doit être compris entre 0 et {ORDER_MAX}.")
    clean_body = body.strip("\n")
    if any(line.startswith("# ") for line in clean_body.splitlines()):
        raise DocsError(
            "Le corps ne doit pas contenir de titre de niveau 1 : "
            "le titre est injecté automatiquement."
        )
    if len(clean_body.encode("utf-8")) > BODY_MAX_BYTES:
        raise DocsError("Le document dépasse 100 kB.")
    return {
        "section": section,
        "slug": slug,
        "title": clean_title,
        "description": clean_description,
        "order": clean_order,
        "draft": draft,
        "body": clean_body,
    }


def _serialize(doc: dict[str, object]) -> str:
    lines = [
        "---",
        f"title: {json.dumps(doc['title'], ensure_ascii=False)}",
        f"description: {json.dumps(doc['description'], ensure_ascii=False)}",
        f"section: {doc['section']}",
        f"order: {doc['order']}",
        f"draft: {'true' if doc['draft'] else 'false'}",
        "---",
        "",
        f"# {doc['title']}",
        "",
    ]
    body = str(doc["body"])
    if body:
        lines.append(body)
        lines.append("")
    return "\n".join(lines)


def write_doc(settings: Settings, doc: dict[str, object]) -> DocEntry:
    section = str(doc["section"])
    slug = str(doc["slug"])
    path = _doc_path(settings, section, slug)
    path.parent.mkdir(parents=True, exist_ok=True)
    payload = _serialize(doc)
    temp = path.with_name(f".{path.name}.tmp")
    temp.write_text(payload, encoding="utf-8")
    os.replace(temp, path)
    logger.info("Admin doc saved section=%s slug=%s", section, slug)
    return _entry(settings, section, path)