import logging
from typing import Any

from fastapi import FastAPI, Request
from fastapi.exceptions import RequestValidationError
from fastapi.responses import JSONResponse
from sqlalchemy.exc import DBAPIError, IntegrityError
from starlette.exceptions import HTTPException as StarletteHTTPException

log = logging.getLogger(__name__)


class AppError(Exception):
    status_code = 400
    code = "bad_request"

    def __init__(self, message: str, details: dict[str, list[str]] | None = None):
        self.message = message
        self.details = details or {}
        super().__init__(message)


class ValidationFailed(AppError):
    status_code, code = 400, "validation_error"


class NotAuthenticated(AppError):
    status_code, code = 401, "not_authenticated"


class TokenExpired(AppError):
    status_code, code = 401, "token_expired"


class PermissionDenied(AppError):
    status_code, code = 403, "permission_denied"


class EmailNotVerified(AppError):
    """#4: right password, but the address was never proved; a code has just been emailed."""

    status_code, code = 403, "email_not_verified"


class NotFound(AppError):
    status_code, code = 404, "not_found"


class Conflict(AppError):
    status_code, code = 409, "conflict"


class Throttled(AppError):
    status_code, code = 429, "throttled"

    def __init__(self, message: str, retry_after: int):
        super().__init__(message)
        self.retry_after = retry_after


class UpstreamError(AppError):
    status_code, code = 502, "upstream_error"


def error_body(code: str, message: str, details: dict | None = None) -> dict[str, Any]:
    return {"success": False, "error": {"code": code, "message": message, "details": details or {}}}


_HTTP_CODES = {
    401: "not_authenticated",
    403: "permission_denied",
    404: "not_found",
    405: "method_not_allowed",
    409: "conflict",
    429: "throttled",
}


def register_exception_handlers(app: FastAPI) -> None:
    @app.exception_handler(AppError)
    async def _app_error(_: Request, exc: AppError) -> JSONResponse:
        headers = {"Retry-After": str(exc.retry_after)} if isinstance(exc, Throttled) else None
        return JSONResponse(
            error_body(exc.code, exc.message, exc.details), status_code=exc.status_code, headers=headers
        )

    @app.exception_handler(RequestValidationError)
    async def _validation(_: Request, exc: RequestValidationError) -> JSONResponse:
        details: dict[str, list[str]] = {}
        for err in exc.errors():
            field = str(err["loc"][-1]) if err["loc"] else "non_field_errors"
            details.setdefault(field, []).append(err["msg"])
        first = next(iter(details.values()))[0] if details else "Invalid request."
        return JSONResponse(error_body("validation_error", first, details), status_code=400)

    @app.exception_handler(IntegrityError)
    async def _integrity(_: Request, exc: IntegrityError) -> JSONResponse:
        # 23505 unique, 23514 check, 23503 FK -> the request was bad, not the server.
        sqlstate = getattr(exc.orig, "sqlstate", None)
        if sqlstate in {"23505", "23514", "23503", "23502"}:
            return JSONResponse(
                error_body("validation_error", "Invalid or duplicate value."), status_code=400
            )
        log.exception("integrity error")
        return JSONResponse(error_body("server_error", "Something went wrong."), status_code=500)

    @app.exception_handler(DBAPIError)
    async def _db(_: Request, exc: DBAPIError) -> JSONResponse:
        # Triggers RAISE EXCEPTION (P0001), e.g. invalid order status change, last admin.
        if getattr(exc.orig, "sqlstate", None) == "P0001":
            msg = str(getattr(exc.orig, "args", [""])[0]).split("\n")[0].split(": ", 1)[-1]
            return JSONResponse(error_body("conflict", msg), status_code=409)
        log.exception("database error")
        return JSONResponse(error_body("server_error", "Something went wrong."), status_code=500)

    @app.exception_handler(StarletteHTTPException)
    async def _http(_: Request, exc: StarletteHTTPException) -> JSONResponse:
        code = _HTTP_CODES.get(exc.status_code, "error")
        return JSONResponse(error_body(code, str(exc.detail)), status_code=exc.status_code)

    @app.exception_handler(Exception)
    async def _unhandled(_: Request, exc: Exception) -> JSONResponse:
        log.exception("unhandled error")
        return JSONResponse(error_body("server_error", "Something went wrong."), status_code=500)
