"""Restaurant documents #53 (list), #54 (upload), #55-57 (admin): FSSAI licence, PAN card, GSTIN.

Supabase Storage is replaced by an in-memory fake (httpx.MockTransport), so no network is needed.
"""

import json
from datetime import UTC, date, datetime, timedelta
from types import SimpleNamespace
from uuid import uuid4

import httpx
import pytest
from pydantic import ValidationError
from sqlalchemy import text

from app.core.config import settings
from app.core.database import engine
from app.core.exceptions import ValidationFailed
from app.modules.restaurants import service, storage
from app.modules.restaurants.schemas import DocumentRejectIn
from tests.test_restaurants import BODY, _admin_headers, _owner_headers

PDF = b"%PDF-1.7\n" + b"x" * 100
PNG = b"\x89PNG\r\n\x1a\n" + b"y" * 50
NEXT_YEAR = (date.today() + timedelta(days=400)).isoformat()


# ---------- unit ----------
def test_sniff_trusts_bytes_not_names():
    assert service._sniff(PDF) == ("application/pdf", "pdf")
    assert service._sniff(PNG) == ("image/png", "png")
    assert service._sniff(b"\xff\xd8\xff\xe0rest") == ("image/jpeg", "jpg")
    with pytest.raises(ValidationFailed):
        service._sniff(b"GIF89a")


def test_expiry_rules():
    service._check_expiry("fssai_license", date.today() + timedelta(days=30))
    service._check_expiry("pan_card", None)
    for doc_type, expiry in [
        ("fssai_license", None),
        ("fssai_license", date.today() - timedelta(days=1)),
        ("gstin_certificate", date.today() + timedelta(days=30)),
    ]:
        with pytest.raises(ValidationFailed) as e:
            service._check_expiry(doc_type, expiry)
        assert "expiry_date" in e.value.details


async def test_document_routes_need_a_token(client):
    url = f"/api/v1/restaurants/{uuid4()}/documents/"
    assert (await client.get(url)).status_code == 401
    files = {"file": ("pan.pdf", PDF, "application/pdf")}
    r = await client.post(
        url, data={"document_type": "pan_card", "document_number": "ABCDE1234F"}, files=files
    )
    assert r.status_code == 401


# ---------- integration: need TEST_DATABASE_URL ----------
class FakeStorage:
    """Just enough of the Supabase Storage REST API: upload, delete, sign."""

    def __init__(self) -> None:
        self.objects: dict[str, bytes] = {}
        self.fail_upload = False

    def __call__(self, req: httpx.Request) -> httpx.Response:
        p = req.url.path
        bucket = f"/storage/v1/object/{settings.supabase_documents_bucket}"
        if req.method == "POST" and p.startswith(
            f"/storage/v1/object/sign/{settings.supabase_documents_bucket}/"
        ):
            key = p.split(f"/sign/{settings.supabase_documents_bucket}/", 1)[1]
            if key not in self.objects:
                return httpx.Response(400, json={"error": "not_found"})
            return httpx.Response(200, json={"signedURL": f"/object/sign/documents/{key}?token=t"})
        if req.method == "POST" and p.startswith(f"{bucket}/"):
            if self.fail_upload:
                return httpx.Response(500, json={"error": "internal"})
            self.objects[p.removeprefix(f"{bucket}/")] = req.content
            return httpx.Response(200, json={"Key": p})
        if req.method == "DELETE" and p == bucket:
            for key in json.loads(req.content)["prefixes"]:
                self.objects.pop(key, None)
            return httpx.Response(200, json=[])
        return httpx.Response(404)


@pytest.fixture
def fake_storage(monkeypatch):
    fake = FakeStorage()
    real = httpx.AsyncClient
    monkeypatch.setattr(
        storage.httpx, "AsyncClient", lambda **kw: real(transport=httpx.MockTransport(fake), **kw)
    )
    monkeypatch.setattr(settings, "supabase_url", "https://test.supabase.co")
    monkeypatch.setattr(settings, "supabase_service_role_key", settings.jwt_secret)
    return fake


async def _restaurant(client, n: int = 1) -> tuple[dict, str]:
    h = await _owner_headers(client, n)
    r = await client.post("/api/v1/restaurants/", json=BODY, headers=h)
    assert r.status_code == 201, r.text
    return h, r.json()["data"]["id"]


async def _upload(client, h, rid, content=PDF, name="doc.pdf", **form):
    files = {"file": (name, content, "application/pdf")}
    return await client.post(f"/api/v1/restaurants/{rid}/documents/", data=form, files=files, headers=h)


@pytest.mark.usefixtures("db_clean")
async def test_upload_list_and_replace(client, fake_storage):
    h, rid = await _restaurant(client)
    r = await _upload(
        client,
        h,
        rid,
        document_type="fssai_license",
        document_number=BODY["fssai_number"],
        expiry_date=NEXT_YEAR,
    )
    assert r.status_code == 201, r.text
    assert r.json()["data"]["verification_status"] == "pending"
    assert r.json()["data"]["file_url"].startswith("https://test.supabase.co/storage/v1/object/sign/")
    r = await _upload(client, h, rid, PNG, "pan.png", document_type="pan_card", document_number="abcde1234f")
    assert r.status_code == 201, r.text
    assert r.json()["data"]["document_number"] == "ABCDE1234F"

    # Approved, then replaced: back to pending, old file removed from the bucket.
    async with engine.begin() as conn:
        await conn.execute(
            text(
                "UPDATE restaurant_documents SET verification_status = 'approved', reviewed_at = now()"
                " WHERE document_type = 'pan_card'"
            )
        )
    old = {k for k in fake_storage.objects if "/pan_card/" in k}
    r = await _upload(client, h, rid, document_type="pan_card", document_number="ABCDE1234F")
    assert r.status_code == 201 and r.json()["data"]["verification_status"] == "pending"
    assert not old & fake_storage.objects.keys() and len(fake_storage.objects) == 2

    data = (await client.get(f"/api/v1/restaurants/{rid}/documents/", headers=h)).json()["data"]
    assert [d["document_type"] for d in data] == ["fssai_license", "pan_card"]


@pytest.mark.usefixtures("db_clean")
@pytest.mark.parametrize(
    "form,content,field",
    [
        ({"document_type": "pan_card", "document_number": "ZZZZZ9999Z"}, PDF, "document_number"),  # not ours
        ({"document_type": "fssai_license", "document_number": "12345678901234"}, PDF, "expiry_date"),
        ({"document_type": "pan_card", "document_number": "ABCDE1234F"}, b"GIF89a", "file"),
        ({"document_type": "pan_card", "document_number": "ABCDE1234F"}, b"", "file"),
    ],
)
async def test_upload_rejects(client, fake_storage, form, content, field):
    h, rid = await _restaurant(client)
    r = await _upload(client, h, rid, content, **form)
    assert r.status_code == 400 and field in r.json()["error"]["details"], r.text
    assert fake_storage.objects == {}


@pytest.mark.usefixtures("db_clean")
async def test_other_owner_gets_404(client, fake_storage):
    _, rid = await _restaurant(client, 1)
    h2, _ = await _restaurant(client, 2)
    assert (
        await _upload(client, h2, rid, document_type="pan_card", document_number="ABCDE1234F")
    ).status_code == 404
    assert (await client.get(f"/api/v1/restaurants/{rid}/documents/", headers=h2)).status_code == 404


@pytest.mark.usefixtures("db_clean")
async def test_storage_down_gives_503_and_no_row(client, fake_storage):
    fake_storage.fail_upload = True
    h, rid = await _restaurant(client)
    r = await _upload(client, h, rid, document_type="pan_card", document_number="ABCDE1234F")
    assert r.status_code == 503 and r.json()["error"]["code"] == "storage_unavailable"
    async with engine.begin() as conn:
        assert (await conn.execute(text("SELECT count(*) FROM restaurant_documents"))).scalar() == 0


async def test_admin_documents_need_a_token(client):
    assert (await client.get(f"/api/v1/restaurants/admin/{uuid4()}/documents/")).status_code == 401


async def test_download_url_is_the_signed_link_with_a_clear_name(monkeypatch):
    doc = SimpleNamespace(
        id=uuid4(),
        document_type="pan_card",
        document_number="ABCDE1234F",
        storage_path="restaurants/r/pan_card/x.png",
        original_filename="../scan 1.png",
        content_type="image/png",
        file_size_bytes=10,
        expiry_date=None,
        verification_status="pending",
        rejection_reason=None,
        reviewed_at=None,
        created_at=datetime.now(UTC),
        updated_at=datetime.now(UTC),
    )
    link = "https://test.supabase.co/storage/v1/object/sign/documents/x.png?token=t"

    async def signed(_path):
        return link

    async def unsigned(_path):
        return None

    monkeypatch.setattr(service.storage, "signed_url", signed)
    out = await service._document_out(doc)
    assert out.file_url == link and out.download_url == f"{link}&download=pan_card-ABCDE1234F.png"
    # Storage can't sign right now: no links, but the row still loads.
    monkeypatch.setattr(service.storage, "signed_url", unsigned)
    out = await service._document_out(doc)
    assert out.file_url is None and out.download_url is None


@pytest.mark.usefixtures("db_clean")
async def test_admin_sees_any_restaurants_documents(client, fake_storage):
    owner, rid = await _restaurant(client)
    admin = await _admin_headers(client)
    url = f"/api/v1/restaurants/admin/{rid}/documents/"
    r = await client.get(url, headers=admin)
    assert r.status_code == 200 and r.json()["data"] == []  # nothing uploaded yet

    await _upload(client, owner, rid, PNG, document_type="pan_card", document_number="ABCDE1234F")
    (doc,) = (await client.get(url, headers=admin)).json()["data"]
    assert doc["document_type"] == "pan_card" and doc["document_number"] == "ABCDE1234F"
    assert doc["file_url"] and doc["download_url"].endswith("&download=pan_card-ABCDE1234F.png")

    assert (await client.get(url, headers=owner)).status_code == 403  # admins only
    unknown = f"/api/v1/restaurants/admin/{uuid4()}/documents/"
    assert (await client.get(unknown, headers=admin)).status_code == 404


def test_reject_document_needs_a_reason():
    now = datetime.now(UTC)
    assert DocumentRejectIn(updated_at=now, reason=" Blurry ").reason == "Blurry"
    for bad in ({"updated_at": now}, {"updated_at": now, "reason": "  "}, {"reason": "Blurry"}):
        with pytest.raises(ValidationError):
            DocumentRejectIn(**bad)


@pytest.mark.usefixtures("db_clean")
async def test_admin_reviews_each_document(client, fake_storage):
    owner, rid = await _restaurant(client)
    admin = await _admin_headers(client)
    await _upload(client, owner, rid, PNG, document_type="pan_card", document_number="ABCDE1234F")
    base = f"/api/v1/restaurants/admin/{rid}/documents/"
    (doc,) = (await client.get(base, headers=admin)).json()["data"]
    url, seen = f"{base}{doc['id']}/", {"updated_at": doc["updated_at"]}

    assert (await client.post(f"{url}approve/", json=seen, headers=owner)).status_code == 403
    unknown = f"{base}{uuid4()}/approve/"
    assert (await client.post(unknown, json=seen, headers=admin)).status_code == 404
    r = await client.post(f"{url}reject/", json={**seen, "reason": " "}, headers=admin)
    assert r.status_code == 400 and "reason" in r.json()["error"]["details"]

    d = (await client.post(f"{url}approve/", json=seen, headers=admin)).json()["data"]
    assert d["verification_status"] == "approved" and d["reviewed_at"] and d["rejection_reason"] is None
    # The old version can't be decided on again; the same decision twice is refused too.
    assert (
        await client.post(f"{url}reject/", json={**seen, "reason": "x"}, headers=admin)
    ).status_code == 409
    seen = {"updated_at": d["updated_at"]}
    assert (await client.post(f"{url}approve/", json=seen, headers=admin)).status_code == 409

    # A decision can be changed, and the owner sees the reason (#53).
    r = await client.post(f"{url}reject/", json={**seen, "reason": "Blurry"}, headers=admin)
    assert r.json()["data"]["verification_status"] == "rejected"
    (mine,) = (await client.get(f"/api/v1/restaurants/{rid}/documents/", headers=owner)).json()["data"]
    assert (mine["verification_status"], mine["rejection_reason"]) == ("rejected", "Blurry")

    # The owner replaces the file: pending again, and the admin's old screen can't approve it.
    stale = {"updated_at": mine["updated_at"]}
    await _upload(client, owner, rid, PDF, document_type="pan_card", document_number="ABCDE1234F")
    assert (await client.post(f"{url}approve/", json=stale, headers=admin)).status_code == 409
    async with engine.connect() as conn:
        actions = (
            await conn.execute(
                text(
                    "SELECT action, reason FROM admin_audit_logs WHERE entity_id = :d ORDER BY created_at, id"
                ),
                {"d": doc["id"]},
            )
        ).all()
    assert [tuple(a) for a in actions] == [
        ("restaurant_document.approve", None),
        ("restaurant_document.reject", "Blurry"),
    ]
