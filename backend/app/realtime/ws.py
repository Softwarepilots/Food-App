"""Live order status + rider location over WebSocket.

Any API container can publish; every container forwards to its own sockets via Redis pub/sub,
so this works behind a load balancer with N replicas.

Client protocol:
  connect  wss://host/api/v1/ws/orders/{order_id}
  send     {"token": "<access token>"}          (within 5 s; tokens never go in the URL/logs)
  receive  {"type": "status", ...} / {"type": "rider_location", ...}
"""

import asyncio
import json
import logging
from contextlib import suppress
from uuid import UUID

from fastapi import APIRouter, WebSocket, WebSocketDisconnect
from sqlalchemy import text

from app.core.database import SessionLocal
from app.core.exceptions import AppError
from app.core.redis import redis_client
from app.core.security import decode_access_token

log = logging.getLogger(__name__)
router = APIRouter()


def _channel(order_id: UUID) -> str:
    return f"order:{order_id}"


async def publish_order_event(order_id: UUID, event: dict) -> None:
    """Call after the DB transaction commits (never before: clients would see uncommitted state)."""
    await redis_client.publish(_channel(order_id), json.dumps(event, default=str))


async def _can_watch(user_id: UUID, role: str, order_id: UUID) -> bool:
    if role == "admin":
        return True
    async with SessionLocal() as db:
        row = await db.execute(
            text("""
            SELECT 1 FROM orders o JOIN restaurants r ON r.id = o.restaurant_id
            WHERE o.id = :oid
              AND (o.customer_id = :uid OR r.owner_id = :uid OR o.delivery_partner_id = :uid)
        """),
            {"oid": order_id, "uid": user_id},
        )
        return row.first() is not None


@router.websocket("/ws/orders/{order_id}")
async def order_socket(ws: WebSocket, order_id: UUID) -> None:
    await ws.accept()
    try:
        msg = await asyncio.wait_for(ws.receive_json(), timeout=5)
        claims = decode_access_token(str(msg.get("token", "")))
        if not await _can_watch(UUID(claims["sub"]), claims.get("role", ""), order_id):
            raise PermissionError
    except (TimeoutError, AppError, PermissionError, ValueError, KeyError, WebSocketDisconnect):
        with suppress(Exception):
            await ws.close(code=4401)
        return

    pubsub = redis_client.pubsub()
    await pubsub.subscribe(_channel(order_id))

    async def forward() -> None:
        async for message in pubsub.listen():
            if message["type"] == "message":
                await ws.send_text(message["data"])

    async def wait_for_close() -> None:
        with suppress(WebSocketDisconnect):
            while True:
                await ws.receive_text()  # clients don't send anything else; this detects close

    tasks = [asyncio.create_task(forward()), asyncio.create_task(wait_for_close())]
    try:
        await asyncio.wait(tasks, return_when=asyncio.FIRST_COMPLETED)
    finally:
        for t in tasks:
            t.cancel()
        await pubsub.unsubscribe()
        await pubsub.aclose()
