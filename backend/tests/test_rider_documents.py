"""Rider Setup documents #58 (list), #59 (upload) and bank account #60, #38 waiting for them, #61 (admin)."""

import pytest
from pydantic import ValidationError
from sqlalchemy import text

from app.core.database import engine
from app.modules.riders.schemas import BankAccountIn
from tests.test_restaurant_documents import PDF, PNG, fake_storage  # noqa: F401 (fixture)
from tests.test_restaurants import _admin_headers, _owner_headers
from tests.test_riders import _rider_headers

ME = "/api/v1/delivery/partners/me/"
PROFILE = {"vehicle_number": "PY02AB1234", "license_number": "PY0220190012345"}
BANK = {"account_number": "1234 5678 9012", "ifsc_code": "sbin0001234"}


def test_bank_account_schema():
    b = BankAccountIn(**BANK)
    assert (b.account_number, b.ifsc_code) == ("123456789012", "SBIN0001234")
    for bad in (
        {"account_number": "12345678"},  # under 9 digits
        {"account_number": "12345678901A"},
        {"ifsc_code": "SBIN1001234"},  # the 5th character is always 0
        {"ifsc_code": "SBIN000123"},
    ):
        with pytest.raises(ValidationError):
            BankAccountIn(**{**BANK, **bad})


async def test_setup_routes_need_a_token(client):
    assert (await client.get(f"{ME}documents/")).status_code == 401
    files = {"file": ("a.pdf", PDF, "application/pdf")}
    r = await client.post(f"{ME}documents/", data={"document_type": "pan_card"}, files=files)
    assert r.status_code == 401
    assert (await client.put(f"{ME}bank-account/", json=BANK)).status_code == 401


@pytest.mark.usefixtures("db_clean")
async def test_setup_needs_every_document_and_the_bank(client, fake_storage):  # noqa: F811
    rider, uid = await _rider_headers(client, ready=False)

    def upload(kind, content=PNG, headers=rider):
        files = {"file": ("photo.png", content, "image/png")}
        return client.post(f"{ME}documents/", data={"document_type": kind}, files=files, headers=headers)

    r = await client.post(ME, json=PROFILE, headers=rider)
    assert r.status_code == 400
    assert r.json()["error"]["details"]["documents"] == [
        "Aadhaar or Voter ID",
        "PAN card",
        "driving licence",
        "selfie",
    ]
    assert (await upload("passport")).status_code == 400
    assert (await upload("pan_card", b"GIF89a")).status_code == 400
    assert (await upload("selfie", PDF)).status_code == 400  # must be a photo
    assert (await upload("pan_card", headers=await _owner_headers(client))).status_code == 403

    for kind in ("voter_id", "pan_card", "driving_licence", "selfie"):  # Voter ID is enough
        assert (await upload(kind)).status_code == 201
    r = await upload("pan_card", PDF)  # replaced: one row, old file gone
    assert r.status_code == 201 and r.json()["data"]["content_type"] == "application/pdf"
    assert len(fake_storage.objects) == 4
    assert all(k.startswith(f"riders/{uid}/") for k in fake_storage.objects)
    listed = (await client.get(f"{ME}documents/", headers=rider)).json()["data"]
    assert {d["document_type"] for d in listed} == {"voter_id", "pan_card", "driving_licence", "selfie"}

    r = await client.post(ME, json=PROFILE, headers=rider)
    assert r.status_code == 400 and "bank_account" in r.json()["error"]["details"]
    r = await client.put(f"{ME}bank-account/", json=BANK, headers=rider)
    assert r.status_code == 200
    assert r.json()["data"] == {"account_last4": "9012", "ifsc_code": "SBIN0001234"}
    assert (await client.post(ME, json=PROFILE, headers=rider)).status_code == 201

    # Until an admin verifies, files can still be corrected; afterwards nothing can be swapped.
    assert (await upload("selfie")).status_code == 201
    async with engine.begin() as conn:
        await conn.execute(
            text("UPDATE delivery_partners SET is_verified = true WHERE user_id = :u"), {"u": uid}
        )
    assert (await upload("selfie")).status_code == 409
    assert (await client.put(f"{ME}bank-account/", json=BANK, headers=rider)).status_code == 409


@pytest.mark.usefixtures("db_clean")
async def test_storage_down_leaves_no_row(client, fake_storage):  # noqa: F811
    rider, _ = await _rider_headers(client, ready=False)
    fake_storage.fail_upload = True
    files = {"file": ("a.png", PNG, "image/png")}
    r = await client.post(f"{ME}documents/", data={"document_type": "pan_card"}, files=files, headers=rider)
    assert r.status_code == 503
    assert (await client.get(f"{ME}documents/", headers=rider)).json()["data"] == []


@pytest.mark.usefixtures("db_clean")
async def test_admin_sees_documents_and_bank(client, fake_storage):  # noqa: F811
    rider, uid = await _rider_headers(client)
    admin = await _admin_headers(client)
    url = f"/api/v1/delivery/admin/partners/{uid}/documents/"
    assert (await client.get(url)).status_code == 401
    assert (await client.get(url, headers=admin)).status_code == 404  # no profile yet

    files = {"file": ("me.png", PNG, "image/png")}
    await client.post(f"{ME}documents/", data={"document_type": "selfie"}, files=files, headers=rider)
    assert (await client.post(ME, json=PROFILE, headers=rider)).status_code == 201
    d = (await client.get(url, headers=admin)).json()["data"]
    assert d["license_number"] == PROFILE["license_number"]
    assert (d["account_number"], d["ifsc_code"]) == ("123456789012", "SBIN0001234")
    assert len(d["documents"]) == 4 and "storage_path" not in d["documents"][0]
    selfie = next(x for x in d["documents"] if x["document_type"] == "selfie")
    assert selfie["file_url"] and selfie["download_url"].endswith(f"&download=selfie-{uid[:8]}.png")

    assert (await client.get(url, headers=rider)).status_code == 403  # admins only
