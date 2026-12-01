from __future__ import annotations

import logging
import secrets
from pathlib import Path

from fastapi import FastAPI, Request
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import JSONResponse
from fastapi.staticfiles import StaticFiles

from . import auth, billing, payments
from .admin.auth import AdminAuth
from .admin.docs_routes import router as admin_docs_router
from .admin.routes import router as admin_router
from .admin.site_routes import router as admin_site_router
from .config import Settings
from .db import Base, ensure_schema, make_engine, make_session_factory
from .media_routes import router as media_router
from .routes import router
from .sync import router as sync_router

logger = logging.getLogger("storylingo.api")


def create_app(settings: Settings | None = None) -> FastAPI:
    settings = settings or Settings.from_env()
    engine = make_engine(settings.database_url)
    Base.metadata.create_all(engine)
    ensure_schema(engine)

    app = FastAPI(title="Storylingo Content API", version="1.0.0")
    app.state.settings = settings
    app.state.session_factory = make_session_factory(engine)
    dev_secret = settings.dev_auth_secret or (
        secrets.token_urlsafe(32) if settings.dev_auth else None
    )
    native_secret = settings.auth_secret or secrets.token_urlsafe(32)
    if not settings.auth_secret:
        logger.warning(
            "STORYLINGO_AUTH_SECRET is unset; native sessions will end when "
            "the API restarts."
        )
    app.state.auth_verifier = auth.JwtVerifier(settings, dev_secret, native_secret)
    app.mount(
        "/admin/static",
        StaticFiles(directory=str(Path(__file__).parent / "admin" / "static")),
        name="admin-static",
    )
    app.state.admin_auth = None
    if settings.admin_session_secret:
        app.state.admin_auth = AdminAuth(settings.admin_session_secret)
        app.include_router(admin_router)
        app.include_router(admin_site_router)
        app.include_router(admin_docs_router)
        if not settings.admin_setup_token:
            logger.warning(
                "STORYLINGO_ADMIN_SETUP_TOKEN is unset; first-time admin "
                "registration is disabled."
            )
    else:
        logger.warning(
            "STORYLINGO_ADMIN_SESSION_SECRET is unset; the admin back-office "
            "is disabled."
        )

    app.add_middleware(
        CORSMiddleware,
        allow_origin_regex=r"http://(localhost|127\.0\.0\.1)(:\d+)?",
        allow_methods=["GET", "HEAD", "POST", "OPTIONS"],
        allow_headers=[
            "Authorization",
            "Content-Type",
            "If-None-Match",
            "Range",
        ],
        expose_headers=["ETag", "Content-Range", "Accept-Ranges", "Content-Length"],
        max_age=600,
    )
    app.include_router(router, prefix="/v1")
    app.include_router(auth.router, prefix="/v1")
    app.include_router(sync_router, prefix="/v1")
    app.include_router(billing.router, prefix="/v1")
    app.include_router(payments.router, prefix="/v1")
    app.include_router(media_router)

    @app.exception_handler(Exception)
    async def unhandled_error(request: Request, error: Exception) -> JSONResponse:
        logger.exception("Unhandled error on %s", request.url.path, exc_info=error)
        return JSONResponse(
            status_code=500, content={"detail": "Internal server error."}
        )

    return app
