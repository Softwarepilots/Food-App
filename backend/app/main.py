from contextlib import asynccontextmanager

from fastapi import Depends, FastAPI
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import JSONResponse
from sqlalchemy import text

from app.core.config import settings
from app.core.database import engine
from app.core.exceptions import register_exception_handlers
from app.core.logging import setup_logging
from app.core.rate_limit import limit_by_ip
from app.core.redis import redis_client
from app.middleware.request_id import request_id_middleware
from app.middleware.security_headers import security_headers_middleware
from app.modules.admin.router import router as admin_router
from app.modules.auth.router import router as auth_router
from app.modules.banners.router import router as banners_router
from app.modules.billing.router import router as billing_router
from app.modules.coupons.router import router as coupons_router
from app.modules.gigs.router import router as gigs_router
from app.modules.menu.router import router as menu_router
from app.modules.notifications.router import router as notifications_router
from app.modules.orders.router import router as orders_router
from app.modules.payments.router import router as payments_router
from app.modules.restaurants.router import router as restaurants_router
from app.modules.reviews.router import router as reviews_router
from app.modules.riders.router import router as riders_router
from app.modules.users.router import router as users_router
from app.modules.wallet.router import router as wallet_router
from app.realtime.ws import router as ws_router


@asynccontextmanager
async def lifespan(_: FastAPI):
    setup_logging(json_logs=settings.is_production)
    yield
    await redis_client.aclose()
    await engine.dispose()


def create_app() -> FastAPI:
    docs = not settings.is_production  # no public /docs or /openapi.json in production
    app = FastAPI(
        title="Garuda API",
        lifespan=lifespan,
        docs_url="/docs" if docs else None,
        redoc_url=None,
        openapi_url="/openapi.json" if docs else None,
    )

    # Last added = outermost. Order on the way in: CORS -> request id -> security headers.
    app.middleware("http")(security_headers_middleware)
    app.middleware("http")(request_id_middleware)
    # `flutter run -d chrome` picks a random port each run, so local dev allows any localhost port.
    # Production/test only allow the explicit CORS_ORIGINS list.
    local_regex = r"^http://(localhost|127\.0\.0\.1)(:\d+)?$" if settings.environment == "local" else None
    if settings.cors_origins or local_regex:  # mobile apps don't need CORS; only web builds do
        app.add_middleware(
            CORSMiddleware,
            allow_origins=settings.cors_origins,
            allow_origin_regex=local_regex,
            allow_methods=["GET", "POST", "PUT", "PATCH", "DELETE"],
            allow_headers=["Authorization", "Content-Type", "X-Request-ID"],
            allow_credentials=False,  # Bearer tokens, no cookies
            max_age=600,
        )

    register_exception_handlers(app)

    # Global per-IP ceiling on every API route; auth routes add stricter limits on top.
    global_limit = [Depends(limit_by_ip("global", 300, 60))]
    for r in (
        auth_router,
        users_router,
        restaurants_router,
        menu_router,
        orders_router,
        riders_router,
        gigs_router,
        payments_router,
        reviews_router,
        notifications_router,
        admin_router,
        coupons_router,
        banners_router,
        billing_router,
        wallet_router,
    ):
        app.include_router(r, prefix=settings.api_prefix, dependencies=global_limit)
    app.include_router(ws_router, prefix=settings.api_prefix)

    @app.get("/health", include_in_schema=False)
    async def health():
        try:
            async with engine.connect() as conn:
                await conn.execute(text("SELECT 1"))
            await redis_client.ping()
        except Exception:
            return JSONResponse({"status": "unhealthy"}, status_code=503)
        return {"status": "ok"}

    return app


app = create_app()
