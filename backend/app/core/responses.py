from typing import Any

from fastapi import Query, Request
from pydantic import BaseModel


def ok(data: Any = None, meta: dict | None = None) -> dict[str, Any]:
    """The {success, data, meta} envelope every Flutter app parses."""
    body: dict[str, Any] = {"success": True, "data": data}
    if meta is not None:
        body["meta"] = meta
    return body


class Page(BaseModel):
    page: int
    page_size: int

    @property
    def offset(self) -> int:
        return (self.page - 1) * self.page_size


def page_params(page: int = Query(1, ge=1), page_size: int = Query(20, ge=1, le=100)) -> Page:
    return Page(page=page, page_size=page_size)


def page_meta(request: Request, page: Page, count: int) -> dict[str, Any]:
    def link(n: int) -> str:
        return str(request.url.include_query_params(page=n))

    has_next = page.page * page.page_size < count
    return {
        "count": count,
        "next": link(page.page + 1) if has_next else None,
        "previous": link(page.page - 1) if page.page > 1 else None,
    }
