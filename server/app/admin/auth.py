from __future__ import annotations

import re
import secrets
from dataclasses import dataclass
from datetime import datetime, timedelta, timezone

import jwt

from ..models import AdminUser

SESSION_COOKIE = "storylingo_admin"
SESSION_AUDIENCE = "storylingo-admin"
SESSION_ISSUER = "storylingo-admin"
SESSION_TTL_SECONDS = 12 * 60 * 60
MIN_PASSWORD_LENGTH = 12

EMAIL_RE = re.compile(r"^[^@\s]+@[^@\s]+\.[^@\s]+$")


def normalize_email(value: str) -> str:
    email = value.strip().lower()
    if len(email) > 320 or not EMAIL_RE.fullmatch(email):
        raise ValueError("E-mail invalide.")
    return email


def validate_password(value: str) -> str:
    if len(value) < MIN_PASSWORD_LENGTH:
        raise ValueError(
            "Le mot de passe doit contenir au moins "
            f"{MIN_PASSWORD_LENGTH} caractères."
        )
    if len(value) > 200:
        raise ValueError("Le mot de passe est trop long.")
    return value


@dataclass(frozen=True)
class SessionClaims:
    user_id: str
    session_version: int
    csrf: str


@dataclass(frozen=True)
class AdminSession:
    user_id: str
    email: str
    role: str
    csrf: str


class AdminAuth:
    def __init__(self, session_secret: str) -> None:
        self._session_secret = session_secret

    def issue(self, user: AdminUser) -> tuple[str, AdminSession]:
        session = AdminSession(
            user_id=user.id,
            email=user.email,
            role=user.role,
            csrf=secrets.token_hex(16),
        )
        now = datetime.now(timezone.utc)
        claims = {
            "sub": user.id,
            "ver": int(user.session_version),
            "csrf": session.csrf,
            "aud": SESSION_AUDIENCE,
            "iss": SESSION_ISSUER,
            "iat": int(now.timestamp()),
            "exp": int((now + timedelta(seconds=SESSION_TTL_SECONDS)).timestamp()),
        }
        return (
            jwt.encode(claims, self._session_secret, algorithm="HS256"),
            session,
        )

    def read(self, cookie: str | None) -> SessionClaims | None:
        if not cookie:
            return None
        try:
            claims = jwt.decode(
                cookie,
                self._session_secret,
                algorithms=["HS256"],
                audience=SESSION_AUDIENCE,
                issuer=SESSION_ISSUER,
            )
        except jwt.InvalidTokenError:
            return None
        user_id = claims.get("sub")
        version = claims.get("ver")
        csrf = claims.get("csrf")
        if (
            not isinstance(user_id, str)
            or not user_id
            or not isinstance(version, int)
            or not isinstance(csrf, str)
            or not csrf
        ):
            return None
        return SessionClaims(
            user_id=user_id,
            session_version=version,
            csrf=csrf,
        )