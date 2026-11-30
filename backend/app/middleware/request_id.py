import re
import uuid

from fastapi import Request

from app.core.logging import request_id_var

_SAFE = re.compile(r"^[A-Za-z0-9-]{1,64}$")


async def request_id_middleware(request: Request, call_next):
    # Reuse nginx's id if it's sane (never echo arbitrary client input into logs/headers).
    incoming = request.headers.get("x-request-id", "")
    rid = incoming if _SAFE.match(incoming) else uuid.uuid4().hex
    token = request_id_var.set(rid)
    try:
        response = await call_next(request)
    finally:
        request_id_var.reset(token)
    response.headers["X-Request-ID"] = rid
    return response
