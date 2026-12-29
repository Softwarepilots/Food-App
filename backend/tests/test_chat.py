"""Order chat between the customer and the assigned rider: #75 (read / poll) and #76 (send)."""

from uuid import uuid4

import pytest
from pydantic import ValidationError

from app.modules.orders.schemas import OrderMessageIn


async def test_chat_routes_need_a_token(client):
    url = f"/api/v1/orders/{uuid4()}/messages/"
    assert (await client.get(url)).status_code == 401
    assert (await client.post(url, json={"body": "hi"})).status_code == 401


def test_message_schema_matches_the_db_check():
    assert OrderMessageIn(body="  I'm outside  ").body == "I'm outside"
    assert len(OrderMessageIn(body="x" * 500).body) == 500
    for bad in ("", "   ", "x" * 501):
        with pytest.raises(ValidationError):
            OrderMessageIn(body=bad)


@pytest.mark.usefixtures("db_clean")
async def test_customer_and_rider_chat_while_out_for_delivery(client, sent_otps):
    from tests.test_tracking import _out_for_delivery

    oid, customer, owner, r1, r2 = await _out_for_delivery(client, sent_otps)
    url = f"/api/v1/orders/{oid}/messages/"

    # No rider yet: the customer can read the (empty) thread but not send.
    before = (await client.get(url, headers=customer)).json()["data"]
    assert (before["can_send"], before["messages"]) == (False, [])
    assert (await client.post(url, json={"body": "hello?"}, headers=customer)).status_code == 409
    assert (await client.get(url, headers=r1)).status_code == 404  # not assigned yet

    assert (await client.post(f"/api/v1/delivery/orders/{oid}/accept/", headers=r1)).status_code == 200

    r = await client.post(url, json={"body": "  Please call me at the gate  "}, headers=customer)
    assert r.status_code == 201, r.text
    first = r.json()["data"]
    assert (first["body"], first["sender_role"], first["is_mine"]) == (
        "Please call me at the gate",
        "customer",
        True,
    )
    assert (await client.post(url, json={"body": "On my way"}, headers=r1)).status_code == 201

    # Both sides see the thread oldest first, each with their own messages marked.
    rider_view = (await client.get(url, headers=r1)).json()["data"]
    assert rider_view["can_send"] is True
    assert [(m["sender_role"], m["is_mine"]) for m in rider_view["messages"]] == [
        ("customer", False),
        ("delivery_partner", True),
    ]
    # Polling cursor: only messages after the one the app already has.
    newer = (await client.get(url, params={"after": first["id"]}, headers=customer)).json()["data"]
    assert [m["body"] for m in newer["messages"]] == ["On my way"]
    assert (await client.get(url, params={"after": str(uuid4())}, headers=customer)).json()["data"][
        "messages"
    ] == []

    # Nobody else reads or writes it; bad bodies are field errors.
    assert (await client.get(url, headers=r2)).status_code == 404
    assert (await client.post(url, json={"body": "hi"}, headers=r2)).status_code == 404
    assert (await client.get(url, headers=owner)).status_code == 403
    assert (await client.post(url, json={"body": "   "}, headers=customer)).status_code == 400

    # Delivered: history stays, sending is closed.
    from tests.test_riders import _at, _pick_up

    await _pick_up(client, oid, r1)
    assert (
        await client.post(
            f"/api/v1/delivery/orders/{oid}/deliver/", json=await _at(oid, "customer"), headers=r1
        )
    ).status_code == 200
    done = (await client.get(url, headers=customer)).json()["data"]
    assert (done["status"], done["can_send"], len(done["messages"])) == ("delivered", False, 2)
    assert (await client.post(url, json={"body": "Thanks!"}, headers=customer)).status_code == 409


@pytest.mark.usefixtures("db_clean")
async def test_another_customer_cannot_read_the_chat(client, sent_otps):
    from tests.test_auth import _customer_login

    oid, *_ = await _out_for_delivery_lazy(client, sent_otps)
    other = await _customer_login(client, sent_otps, phone="+919811122233")
    r = await client.get(
        f"/api/v1/orders/{oid}/messages/", headers={"Authorization": f"Bearer {other['access']}"}
    )
    assert r.status_code == 404


async def _out_for_delivery_lazy(client, sent_otps):
    from tests.test_tracking import _out_for_delivery

    return await _out_for_delivery(client, sent_otps)
