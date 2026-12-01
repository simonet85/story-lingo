from __future__ import annotations

import hmac
import json
import logging
import secrets
import shutil
import stat
import tempfile
import zipfile
from datetime import datetime, timezone
from pathlib import Path, PurePosixPath
from typing import Annotated, Iterator
from urllib.parse import quote

from fastapi import (
    APIRouter,
    Depends,
    File,
    Form,
    HTTPException,
    Request,
    UploadFile,
)
from fastapi.responses import RedirectResponse
from fastapi.templating import Jinja2Templates
from sqlalchemy import func, select
from sqlalchemy.orm import Session

from ..config import Settings
from ..models import AdminUser, Book
from ..passwords import DUMMY_HASH, hash_password, verify_password
from ..packs import (
    INTEREST_IDS,
    LEVELS,
    PackError,
    archive_pack,
    book_genres,
    pack_folder,
    publish_pack,
    read_manifest,
    validate_genres,
)
from ..site_content import load_settings as load_site_settings
from .auth import (
    SESSION_COOKIE,
    SESSION_TTL_SECONDS,
    AdminAuth,
    AdminSession,
    normalize_email,
    validate_password,
)

logger = logging.getLogger("storylingo.admin")

router = APIRouter(prefix="/admin", tags=["admin"], include_in_schema=False)
templates = Jinja2Templates(directory=str(Path(__file__).parent / "templates"))

MAX_ARCHIVE_ENTRIES = 2000

INTEREST_LABELS = {
    "mystery": "Mystère",
    "adventure": "Aventure",
    "gothic": "Gothique",
    "fantasy": "Fantastique",
    "satire": "Satire",
    "history": "Histoire",
}
GENRE_OPTIONS = [
    {"id": genre, "label": INTEREST_LABELS[genre]}
    for genre in sorted(INTEREST_IDS)
]


class UploadTooLarge(PackError):
    pass


def get_settings(request: Request) -> Settings:
    return request.app.state.settings


def get_session(request: Request) -> Iterator[Session]:
    session = request.app.state.session_factory()
    try:
        yield session
    finally:
        session.close()


def get_admin_auth(request: Request) -> AdminAuth:
    return request.app.state.admin_auth


def require_admin(request: Request) -> AdminSession:
    auth: AdminAuth = request.app.state.admin_auth
    claims = auth.read(request.cookies.get(SESSION_COOKIE))
    if claims is None:
        raise HTTPException(
            status_code=303, headers={"Location": "/admin/login"}
        )
    with request.app.state.session_factory() as session:
        user = session.get(AdminUser, claims.user_id)
        if (
            user is None
            or not user.is_active
            or user.session_version != claims.session_version
        ):
            raise HTTPException(
                status_code=303, headers={"Location": "/admin/login"}
            )
        admin_session = AdminSession(
            user_id=user.id,
            email=user.email,
            role=user.role,
            csrf=claims.csrf,
        )
    request.state.admin_session = admin_session
    return admin_session


AdminDep = Annotated[AdminSession, Depends(require_admin)]
SettingsDep = Annotated[Settings, Depends(get_settings)]
SessionDep = Annotated[Session, Depends(get_session)]


def require_owner(session: AdminDep) -> AdminSession:
    if session.role != "admin":
        raise HTTPException(
            status_code=403,
            detail="Action réservée aux administrateurs.",
        )
    return session


OwnerDep = Annotated[AdminSession, Depends(require_owner)]


def _redirect(url: str) -> RedirectResponse:
    response = RedirectResponse(url=url, status_code=303)
    response.headers["Cache-Control"] = "no-store"
    return response


def _render(
    request: Request,
    template: str,
    context: dict,
    *,
    status_code: int = 200,
):
    response = templates.TemplateResponse(
        request, template, context, status_code=status_code
    )
    response.headers["Cache-Control"] = "no-store"
    response.headers["X-Frame-Options"] = "DENY"
    return response


def _check_csrf(session: AdminSession, csrf: str) -> None:
    if not csrf or not hmac.compare_digest(
        csrf.encode("utf-8"), session.csrf.encode("utf-8")
    ):
        raise HTTPException(status_code=403, detail="Jeton CSRF invalide.")


_MONTHS_FR = (
    "janv.",
    "févr.",
    "mars",
    "avr.",
    "mai",
    "juin",
    "juil.",
    "août",
    "sept.",
    "oct.",
    "nov.",
    "déc.",
)


def _format_updated(value: datetime | None) -> str:
    if value is None:
        return "—"
    if value.tzinfo is None:
        value = value.replace(tzinfo=timezone.utc)
    moment = value.astimezone(timezone.utc)
    month = _MONTHS_FR[moment.month - 1]
    return f"{moment.day} {month} {moment.year} · {moment:%H:%M} UTC"


def _notice_text(notice: str | None, book_id: str | None) -> str | None:
    book_id = (book_id or "").strip()[:120]
    if notice == "imported":
        return (
            f"Pack « {book_id} » importé." if book_id else "Pack importé."
        )
    if notice == "access":
        return (
            f"Statut d'accès de « {book_id} » mis à jour."
            if book_id
            else "Statut d'accès mis à jour."
        )
    if notice == "updated":
        return (
            f"Livre « {book_id} » mis à jour." if book_id else "Livre mis à jour."
        )
    if notice == "deleted":
        return (
            f"Livre « {book_id} » supprimé ; pack archivé."
            if book_id
            else "Livre supprimé ; pack archivé."
        )
    return None


@router.get("")
def admin_root(_session: AdminDep) -> RedirectResponse:
    return _redirect("/admin/books")


def _admin_count(request: Request) -> int:
    with request.app.state.session_factory() as session:
        return int(
            session.scalar(select(func.count()).select_from(AdminUser)) or 0
        )


def _registration_open(request: Request) -> bool:
    settings: Settings = request.app.state.settings
    return bool(settings.admin_setup_token) and _admin_count(request) == 0


def _set_session_cookie(request: Request, response, user: AdminUser) -> None:
    cookie, _ = request.app.state.admin_auth.issue(user)
    response.set_cookie(
        SESSION_COOKIE,
        cookie,
        max_age=SESSION_TTL_SECONDS,
        httponly=True,
        samesite="lax",
        secure=request.url.scheme == "https",
        path="/admin",
    )


@router.get("/login")
def login_page(request: Request):
    auth = get_admin_auth(request)
    if auth.read(request.cookies.get(SESSION_COOKIE)) is not None:
        return _redirect("/admin/books")
    return _render(
        request,
        "login.html",
        {
            "error": None,
            "csrf": None,
            "email": "",
            "registration_open": _registration_open(request),
        },
    )


@router.post("/login")
def login(
    request: Request,
    email: str = Form(""),
    password: str = Form(""),
):
    normalized = email.strip().lower()
    with request.app.state.session_factory() as session:
        user = session.scalars(
            select(AdminUser).where(func.lower(AdminUser.email) == normalized)
        ).first()
        encoded = user.password_hash if user is not None else DUMMY_HASH
        valid = verify_password(password, encoded)
        if user is None or not user.is_active or not valid:
            client = request.client.host if request.client else "unknown"
            logger.warning("Admin login rejected from %s", client)
            return _render(
                request,
                "login.html",
                {
                    "error": "E-mail ou mot de passe invalide.",
                    "csrf": None,
                    "email": email.strip()[:320],
                    "registration_open": _registration_open(request),
                },
                status_code=401,
            )
        now = datetime.now(timezone.utc)
        user.last_login_at = now
        user.updated_at = now
        session.commit()
        session.expunge(user)

    response = _redirect("/admin/books")
    _set_session_cookie(request, response, user)
    logger.info("Admin login succeeded user=%s", user.id)
    return response


@router.get("/register")
def register_page(request: Request):
    if not _registration_open(request):
        raise HTTPException(status_code=404, detail="Inscription fermée.")
    return _render(
        request,
        "register.html",
        {"error": None, "csrf": None, "email": ""},
    )


@router.post("/register")
def register(
    request: Request,
    setup_token: str = Form(""),
    email: str = Form(""),
    password: str = Form(""),
    confirm: str = Form(""),
):
    if not _registration_open(request):
        raise HTTPException(status_code=404, detail="Inscription fermée.")
    settings: Settings = request.app.state.settings
    expected = settings.admin_setup_token or ""
    if not hmac.compare_digest(
        setup_token.encode("utf-8"), expected.encode("utf-8")
    ):
        return _render(
            request,
            "register.html",
            {
                "error": "Jeton d'installation invalide.",
                "csrf": None,
                "email": email.strip()[:320],
            },
            status_code=403,
        )

    try:
        clean_email = normalize_email(email)
        clean_password = validate_password(password)
    except ValueError as error:
        return _render(
            request,
            "register.html",
            {
                "error": str(error),
                "csrf": None,
                "email": email.strip()[:320],
            },
            status_code=400,
        )
    if clean_password != confirm:
        return _render(
            request,
            "register.html",
            {
                "error": "Les deux mots de passe ne correspondent pas.",
                "csrf": None,
                "email": clean_email,
            },
            status_code=400,
        )

    now = datetime.now(timezone.utc)
    with request.app.state.session_factory() as session:
        if int(
            session.scalar(select(func.count()).select_from(AdminUser)) or 0
        ):
            raise HTTPException(status_code=404, detail="Inscription fermée.")
        user = AdminUser(
            id=secrets.token_hex(16),
            email=clean_email,
            password_hash=hash_password(clean_password),
            role="admin",
            is_active=True,
            session_version=0,
            created_at=now,
            updated_at=now,
        )
        session.add(user)
        session.commit()
        session.expunge(user)

    response = _redirect("/admin/books")
    _set_session_cookie(request, response, user)
    logger.info("Admin first account created user=%s", user.id)
    return response


@router.get("/account")
def account_page(
    request: Request, session: AdminDep, notice: str | None = None
):
    return _render(
        request,
        "account.html",
        {
            "csrf": session.csrf,
            "error": None,
            "notice": (
                "Mot de passe mis à jour ; les autres sessions sont fermées."
                if notice == "password"
                else None
            ),
        },
    )


@router.post("/account")
def change_password(
    request: Request,
    session: AdminDep,
    session_db: SessionDep,
    csrf: str = Form(""),
    current_password: str = Form(""),
    new_password: str = Form(""),
    confirm: str = Form(""),
):
    _check_csrf(session, csrf)
    user = session_db.get(AdminUser, session.user_id)
    if user is None:
        raise HTTPException(status_code=404, detail="Compte inconnu.")
    if not verify_password(current_password, user.password_hash):
        return _render(
            request,
            "account.html",
            {
                "csrf": session.csrf,
                "error": "Le mot de passe actuel est incorrect.",
                "notice": None,
            },
            status_code=400,
        )
    try:
        clean_password = validate_password(new_password)
    except ValueError as error:
        return _render(
            request,
            "account.html",
            {"csrf": session.csrf, "error": str(error), "notice": None},
            status_code=400,
        )
    if clean_password != confirm:
        return _render(
            request,
            "account.html",
            {
                "csrf": session.csrf,
                "error": "Les deux mots de passe ne correspondent pas.",
                "notice": None,
            },
            status_code=400,
        )

    now = datetime.now(timezone.utc)
    user.password_hash = hash_password(clean_password)
    user.session_version += 1
    user.updated_at = now
    session_db.commit()
    session_db.refresh(user)

    response = _redirect("/admin/account?notice=password")
    _set_session_cookie(request, response, user)
    logger.info("Admin password changed user=%s", user.id)
    return response


@router.post("/logout")
def logout(session: AdminDep, csrf: str = Form("")):
    _check_csrf(session, csrf)
    response = _redirect("/admin/login")
    response.delete_cookie(
        SESSION_COOKIE, path="/admin", httponly=True, samesite="lax"
    )
    return response


def _active_admin_count(session_db: Session) -> int:
    return int(
        session_db.scalar(
            select(func.count())
            .select_from(AdminUser)
            .where(AdminUser.role == "admin", AdminUser.is_active.is_(True))
        )
        or 0
    )


def _user_view(user: AdminUser) -> dict:
    return {
        "id": user.id,
        "email": user.email,
        "role": user.role,
        "active": user.is_active,
        "last_login": _format_updated(user.last_login_at),
        "created": _format_updated(user.created_at),
    }


def _users_notice(notice: str | None) -> str | None:
    return {
        "created": "Compte créé.",
        "role": "Rôle mis à jour.",
        "active": "Compte activé.",
        "inactive": "Compte désactivé ; ses sessions sont fermées.",
        "password": (
            "Mot de passe réinitialisé ; les sessions du compte sont fermées."
        ),
    }.get(notice or "")


def _render_users(
    request: Request,
    session: AdminSession,
    session_db: Session,
    *,
    error: str | None = None,
    notice: str | None = None,
    status_code: int = 200,
):
    users = session_db.scalars(
        select(AdminUser).order_by(AdminUser.created_at)
    ).all()
    return _render(
        request,
        "users.html",
        {
            "csrf": session.csrf,
            "users": [_user_view(user) for user in users],
            "error": error,
            "notice": notice,
        },
        status_code=status_code,
    )


@router.get("/users")
def users_page(
    request: Request,
    session: OwnerDep,
    session_db: SessionDep,
    notice: str | None = None,
):
    return _render_users(
        request,
        session,
        session_db,
        notice=_users_notice(notice),
    )


@router.post("/users")
def create_user(
    request: Request,
    session: OwnerDep,
    session_db: SessionDep,
    csrf: str = Form(""),
    email: str = Form(""),
    password: str = Form(""),
    confirm: str = Form(""),
    role: str = Form("editor"),
):
    _check_csrf(session, csrf)
    if role not in {"admin", "editor"}:
        return _render_users(
            request,
            session,
            session_db,
            error="Rôle invalide.",
            status_code=400,
        )
    try:
        clean_email = normalize_email(email)
        clean_password = validate_password(password)
    except ValueError as error:
        return _render_users(
            request,
            session,
            session_db,
            error=str(error),
            status_code=400,
        )
    if clean_password != confirm:
        return _render_users(
            request,
            session,
            session_db,
            error="Les deux mots de passe ne correspondent pas.",
            status_code=400,
        )
    if session_db.scalars(
        select(AdminUser).where(AdminUser.email == clean_email)
    ).first():
        return _render_users(
            request,
            session,
            session_db,
            error="Un compte utilise déjà cet e-mail.",
            status_code=400,
        )

    now = datetime.now(timezone.utc)
    session_db.add(
        AdminUser(
            id=secrets.token_hex(16),
            email=clean_email,
            password_hash=hash_password(clean_password),
            role=role,
            is_active=True,
            session_version=0,
            created_at=now,
            updated_at=now,
        )
    )
    session_db.commit()
    logger.info("Admin account created role=%s by=%s", role, session.user_id)
    return _redirect("/admin/users?notice=created")


def _user_or_404(session_db: Session, user_id: str) -> AdminUser:
    user = session_db.get(AdminUser, user_id)
    if user is None:
        raise HTTPException(status_code=404, detail="Compte inconnu.")
    return user


@router.post("/users/{user_id}/role")
def change_user_role(
    request: Request,
    session: OwnerDep,
    session_db: SessionDep,
    user_id: str,
    csrf: str = Form(""),
    role: str = Form(""),
):
    _check_csrf(session, csrf)
    if role not in {"admin", "editor"}:
        return _render_users(
            request,
            session,
            session_db,
            error="Rôle invalide.",
            status_code=400,
        )
    user = _user_or_404(session_db, user_id)
    if (
        user.role == "admin"
        and user.is_active
        and role != "admin"
        and _active_admin_count(session_db) <= 1
    ):
        return _render_users(
            request,
            session,
            session_db,
            error=(
                "Impossible de rétrograder le dernier administrateur actif."
            ),
            status_code=409,
        )
    user.role = role
    user.updated_at = datetime.now(timezone.utc)
    session_db.commit()
    logger.info(
        "Admin role changed user=%s role=%s by=%s",
        user.id,
        role,
        session.user_id,
    )
    return _redirect("/admin/users?notice=role")


@router.post("/users/{user_id}/active")
def change_user_active(
    request: Request,
    session: OwnerDep,
    session_db: SessionDep,
    user_id: str,
    csrf: str = Form(""),
    active: str = Form("1"),
):
    _check_csrf(session, csrf)
    want_active = active == "1"
    user = _user_or_404(session_db, user_id)
    if (
        not want_active
        and user.role == "admin"
        and user.is_active
        and _active_admin_count(session_db) <= 1
    ):
        return _render_users(
            request,
            session,
            session_db,
            error="Impossible de désactiver le dernier administrateur actif.",
            status_code=409,
        )
    user.is_active = want_active
    if not want_active:
        user.session_version += 1
    user.updated_at = datetime.now(timezone.utc)
    session_db.commit()
    logger.info(
        "Admin account active=%s user=%s by=%s",
        want_active,
        user.id,
        session.user_id,
    )
    return _redirect(
        f"/admin/users?notice={'active' if want_active else 'inactive'}"
    )


@router.post("/users/{user_id}/password")
def reset_user_password(
    request: Request,
    session: OwnerDep,
    session_db: SessionDep,
    user_id: str,
    csrf: str = Form(""),
    new_password: str = Form(""),
    confirm: str = Form(""),
):
    _check_csrf(session, csrf)
    user = _user_or_404(session_db, user_id)
    try:
        clean_password = validate_password(new_password)
    except ValueError as error:
        return _render_users(
            request,
            session,
            session_db,
            error=str(error),
            status_code=400,
        )
    if clean_password != confirm:
        return _render_users(
            request,
            session,
            session_db,
            error="Les deux mots de passe ne correspondent pas.",
            status_code=400,
        )
    user.password_hash = hash_password(clean_password)
    user.session_version += 1
    user.updated_at = datetime.now(timezone.utc)
    session_db.commit()
    logger.info(
        "Admin password reset user=%s by=%s", user.id, session.user_id
    )
    return _redirect("/admin/users?notice=password")


@router.get("/books")
def books_page(
    request: Request,
    session: AdminDep,
    session_db: SessionDep,
    notice: str | None = None,
    book: str | None = None,
):
    records = session_db.scalars(select(Book).order_by(Book.id)).all()
    featured = load_site_settings(session_db).get("featuredBookId")
    books = [
        {
            "id": record.id,
            "title": record.title,
            "title_fr": record.title_fr,
            "level": record.level,
            "pack_version": record.pack_version,
            "chapter_count": record.chapter_count,
            "is_free": record.is_free,
            "featured": record.id == featured,
            "updated_at": _format_updated(record.updated_at),
        }
        for record in records
    ]
    stats = {
        "total": len(books),
        "chapters": sum(book["chapter_count"] for book in books),
        "minutes": sum(record.total_minutes for record in records),
        "free": sum(1 for book in books if book["is_free"]),
        "paid": sum(1 for book in books if not book["is_free"]),
    }
    return _render(
        request,
        "books.html",
        {
            "csrf": session.csrf,
            "books": books,
            "stats": stats,
            "notice": _notice_text(notice, book),
        },
    )


def _book_or_404(session_db: Session, book_id: str) -> Book:
    book = session_db.get(Book, book_id)
    if book is None:
        raise HTTPException(status_code=404, detail="Livre inconnu.")
    return book


def _clean_text(value: str, label: str, limit: int) -> str:
    value = value.strip()
    if not value:
        raise ValueError(f"{label} est obligatoire.")
    if len(value) > limit:
        raise ValueError(f"{label} ne doit pas dépasser {limit} caractères.")
    return value


def _book_view(book: Book) -> dict:
    return {
        "id": book.id,
        "title": book.title,
        "title_fr": book.title_fr,
        "author": book.author,
        "level": book.level,
        "description_fr": book.description_fr,
        "pack_version": book.pack_version,
        "chapter_count": book.chapter_count,
        "total_minutes": book.total_minutes,
        "new_word_count": book.new_word_count,
        "is_free": book.is_free,
        "genres": book_genres(book),
        "updated_at": _format_updated(book.updated_at),
    }


def _book_form(book: Book) -> dict[str, str | list[str]]:
    return {
        "title": book.title,
        "title_fr": book.title_fr,
        "author": book.author,
        "level": book.level,
        "description_fr": book.description_fr,
        "access": "free" if book.is_free else "paid",
        "genres": book_genres(book),
    }


def _render_detail(
    request: Request,
    session: AdminSession,
    book: Book,
    *,
    error: str | None = None,
    status_code: int = 200,
):
    settings: Settings = request.app.state.settings
    chapters: list[dict] = []
    pack_available = True
    try:
        manifest = read_manifest(book, settings)
        chapters = [
            {
                "id": item.get("id", ""),
                "number": item.get("number", ""),
                "title": item.get("title", ""),
                "estimated_minutes": item.get("estimatedMinutes", ""),
                "new_word_count": item.get("newWordCount", ""),
            }
            for item in manifest.get("chapters", [])
            if isinstance(item, dict)
        ]
    except PackError:
        pack_available = False
    return _render(
        request,
        "book_detail.html",
        {
            "csrf": session.csrf,
            "book": _book_view(book),
            "chapters": chapters,
            "pack_available": pack_available,
            "error": error,
        },
        status_code=status_code,
    )


def _render_edit(
    request: Request,
    session: AdminSession,
    book: Book,
    form: dict[str, object],
    error: str | None,
    *,
    status_code: int = 400,
):
    return _render(
        request,
        "book_edit.html",
        {
            "csrf": session.csrf,
            "book": _book_view(book),
            "form": form,
            "error": error,
            "genre_options": GENRE_OPTIONS,
        },
        status_code=status_code,
    )


@router.get("/books/{book_id}")
def book_detail(
    request: Request,
    session: AdminDep,
    session_db: SessionDep,
    book_id: str,
):
    book = _book_or_404(session_db, book_id)
    return _render_detail(request, session, book)


@router.get("/books/{book_id}/edit")
def edit_book_page(
    request: Request,
    session: OwnerDep,
    session_db: SessionDep,
    book_id: str,
):
    book = _book_or_404(session_db, book_id)
    return _render(
        request,
        "book_edit.html",
        {
            "csrf": session.csrf,
            "book": _book_view(book),
            "form": _book_form(book),
            "error": None,
            "genre_options": GENRE_OPTIONS,
        },
        status_code=200,
    )


@router.post("/books/{book_id}/edit")
def edit_book(
    request: Request,
    session: OwnerDep,
    settings: SettingsDep,
    session_db: SessionDep,
    book_id: str,
    csrf: str = Form(""),
    title: str = Form(""),
    title_fr: str = Form(""),
    author: str = Form(""),
    level: str = Form(""),
    description_fr: str = Form(""),
    access: str = Form("free"),
    genres: list[str] = Form(default=[]),
):
    _check_csrf(session, csrf)
    book = _book_or_404(session_db, book_id)
    form = {
        "title": title,
        "title_fr": title_fr,
        "author": author,
        "level": level,
        "description_fr": description_fr,
        "access": access,
        "genres": genres,
    }
    try:
        if access not in {"free", "paid"}:
            raise ValueError("Choix d'accès invalide.")
        fields = {
            "title": _clean_text(title, "Le titre", 300),
            "titleFr": _clean_text(title_fr, "Le titre français", 300),
            "author": _clean_text(author, "L'auteur", 200),
            "level": _clean_text(level, "Le niveau", 8).lower(),
            "descriptionFr": _clean_text(
                description_fr, "La description", 1000
            ),
        }
        if fields["level"] not in LEVELS:
            raise ValueError(
                "Niveau invalide : utilisez a2, b1 ou b2."
            )
        if not genres:
            raise ValueError("Choisissez au moins un genre.")
        if any(genre not in INTEREST_IDS for genre in genres):
            raise ValueError("Genre invalide.")
        selected_genres = validate_genres(genres)
    except (ValueError, PackError) as error:
        return _render_edit(request, session, book, form, str(error))

    try:
        folder = pack_folder(book, settings)
    except PackError as error:
        return _render_edit(
            request,
            session,
            book,
            form,
            f"Pack introuvable : {error}",
            status_code=409,
        )

    with tempfile.TemporaryDirectory(prefix="storylingo-edit-") as temporary:
        source = Path(temporary) / "pack"
        shutil.copytree(folder, source)
        manifest_path = source / "manifest.json"
        manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
        manifest.update(fields)
        manifest["genres"] = selected_genres
        manifest_path.write_text(
            json.dumps(manifest, ensure_ascii=False, indent=2) + "\n",
            encoding="utf-8",
        )
        try:
            book = publish_pack(
                source,
                settings.content_dir,
                session_db,
                is_free=access == "free",
            )
        except PackError as error:
            return _render_edit(request, session, book, form, str(error))

    logger.info("Admin update book=%s free=%s", book.id, book.is_free)
    return _redirect(f"/admin/books?notice=updated&book={quote(book.id)}")


@router.post("/books/{book_id}/delete")
def delete_book(
    request: Request,
    session: OwnerDep,
    settings: SettingsDep,
    session_db: SessionDep,
    book_id: str,
    csrf: str = Form(""),
    confirm: str = Form(""),
):
    _check_csrf(session, csrf)
    book = _book_or_404(session_db, book_id)
    if confirm.strip() != book.id:
        return _render_detail(
            request,
            session,
            book,
            error="Saisissez l'identifiant exact du livre pour confirmer.",
            status_code=400,
        )

    folder = Path(settings.content_dir) / book.folder
    archived: Path | None = None
    if folder.is_dir():
        try:
            archived = archive_pack(folder, settings.content_dir)
        except PackError as error:
            return _render_detail(
                request,
                session,
                book,
                error=f"Archivage impossible : {error}",
                status_code=409,
            )

    session_db.delete(book)
    try:
        session_db.commit()
    except Exception:
        session_db.rollback()
        if archived is not None and archived.exists() and not folder.exists():
            shutil.move(str(archived), str(folder))
        raise

    logger.info(
        "Admin delete book=%s archived=%s",
        book_id,
        archived.name if archived is not None else None,
    )
    return _redirect(f"/admin/books?notice=deleted&book={quote(book_id)}")


@router.get("/import")
def import_page(request: Request, session: OwnerDep):
    return _render(
        request,
        "import.html",
        {"csrf": session.csrf, "error": None, "selected": "keep"},
    )


def _read_upload(upload: UploadFile, destination: Path, limit: int) -> int:
    size = 0
    limit_mb = max(1, limit // (1024 * 1024))
    with destination.open("wb") as output:
        while True:
            chunk = upload.file.read(1024 * 1024)
            if not chunk:
                break
            size += len(chunk)
            if size > limit:
                raise UploadTooLarge(f"Archive trop volumineuse (max {limit_mb} Mo).")
            output.write(chunk)
    return size


def _extract_zip(archive_path: Path, target: Path, limit: int) -> None:
    try:
        archive = zipfile.ZipFile(archive_path)
    except zipfile.BadZipFile as error:
        raise PackError("Fichier ZIP invalide.") from error
    with archive:
        entries = archive.infolist()
        if len(entries) > MAX_ARCHIVE_ENTRIES:
            raise PackError("L'archive contient trop de fichiers.")
        extracted_size = 0
        for entry in entries:
            name = entry.filename
            if not name or "\\" in name or "\x00" in name:
                raise PackError("Chemin non autorisé dans l'archive.")
            pure = PurePosixPath(name)
            if pure.is_absolute() or any(
                part in {"..", ""} for part in pure.parts
            ):
                raise PackError("Chemin non autorisé dans l'archive.")
            mode = entry.external_attr >> 16
            if mode and stat.S_ISLNK(mode):
                raise PackError("Lien symbolique interdit dans l'archive.")
            destination = target.joinpath(*pure.parts)
            if entry.is_dir():
                destination.mkdir(parents=True, exist_ok=True)
                continue
            extracted_size += entry.file_size
            if extracted_size > limit:
                raise PackError(
                    "Archive trop volumineuse une fois décompressée."
                )
            destination.parent.mkdir(parents=True, exist_ok=True)
            remaining = limit - (extracted_size - entry.file_size)
            copied = 0
            with archive.open(entry) as source, destination.open("wb") as output:
                while True:
                    chunk = source.read(1024 * 1024)
                    if not chunk:
                        break
                    copied += len(chunk)
                    if copied > remaining:
                        raise PackError(
                            "Archive trop volumineuse une fois décompressée."
                        )
                    output.write(chunk)


def _locate_pack_root(extracted: Path) -> Path:
    if (extracted / "manifest.json").is_file():
        return extracted
    directories = [item for item in extracted.iterdir() if item.is_dir()]
    if (
        len(directories) == 1
        and (directories[0] / "manifest.json").is_file()
    ):
        return directories[0]
    raise PackError("manifest.json introuvable à la racine de l'archive.")


def _import_response(
    request: Request,
    session: AdminSession,
    message: str,
    access: str,
    *,
    status_code: int = 400,
):
    return _render(
        request,
        "import.html",
        {"csrf": session.csrf, "error": message, "selected": access},
        status_code=status_code,
    )


@router.post("/import")
def import_submit(
    request: Request,
    session: OwnerDep,
    settings: SettingsDep,
    csrf: str = Form(""),
    access: str = Form("keep"),
    file: UploadFile = File(...),
):
    _check_csrf(session, csrf)
    if access not in {"keep", "free", "paid"}:
        return _import_response(
            request, session, "Choix d'accès invalide.", "keep"
        )
    filename = file.filename or ""
    if not filename.lower().endswith(".zip"):
        return _import_response(
            request, session, "Le fichier doit être une archive .zip.", access
        )
    is_free = None if access == "keep" else access == "free"

    with tempfile.TemporaryDirectory(prefix="storylingo-admin-") as temporary:
        temporary_path = Path(temporary)
        archive_path = temporary_path / "pack.zip"
        try:
            size = _read_upload(
                file, archive_path, settings.admin_max_upload_bytes
            )
        except UploadTooLarge as error:
            return _import_response(
                request, session, str(error), access, status_code=413
            )
        if size == 0:
            return _import_response(
                request, session, "L'archive est vide.", access
            )

        extracted = temporary_path / "pack"
        extracted.mkdir()
        try:
            _extract_zip(
                archive_path, extracted, settings.admin_max_upload_bytes
            )
            source = _locate_pack_root(extracted)
            with request.app.state.session_factory() as db:
                book = publish_pack(
                    source, settings.content_dir, db, is_free=is_free
                )
        except PackError as error:
            return _import_response(request, session, str(error), access)

    logger.info(
        "Admin import book=%s version=%s free=%s",
        book.id,
        book.pack_version,
        book.is_free,
    )
    return _redirect(
        f"/admin/books?notice=imported&book={quote(book.id)}"
    )


@router.post("/books/{book_id}/access")
def set_book_access(
    book_id: str,
    session: OwnerDep,
    session_db: SessionDep,
    csrf: str = Form(""),
    access: str = Form(""),
):
    _check_csrf(session, csrf)
    if access not in {"free", "paid"}:
        raise HTTPException(status_code=400, detail="Valeur d'accès invalide.")
    book = session_db.get(Book, book_id)
    if book is None:
        raise HTTPException(status_code=404, detail="Livre inconnu.")
    book.is_free = access == "free"
    book.updated_at = datetime.now(timezone.utc)
    session_db.commit()
    logger.info(
        "Admin access update book=%s free=%s", book.id, book.is_free
    )
    return _redirect(
        f"/admin/books?notice=access&book={quote(book.id)}"
    )
