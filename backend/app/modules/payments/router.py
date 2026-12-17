from uuid import UUID

from fastapi import APIRouter, Depends, Request
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.deps import get_db, require_role
from app.core.rate_limit import limit_by_ip
from app.core.responses import ok
from app.modules.auth.models import User
from app.modules.payments import service
from app.modules.payments.schemas import PaymentConfirmIn

router = APIRouter(tags=["payments"])
customer_only = require_role("customer")


@router.post(
    "/payments/{order_id}/create/",
    dependencies=[Depends(limit_by_ip("payment_create", 20, 60))],
)
async def create_payment(
    order_id: UUID, customer: User = Depends(customer_only), db: AsyncSession = Depends(get_db)
):
    """#67: starts (or resumes) a Razorpay order for an online-payment order."""
    return ok(await service.create_payment(db, customer, order_id))


@router.post(
    "/payments/{order_id}/confirm/",
    dependencies=[Depends(limit_by_ip("payment_confirm", 20, 60))],
)
async def confirm_payment(
    order_id: UUID,
    body: PaymentConfirmIn,
    customer: User = Depends(customer_only),
    db: AsyncSession = Depends(get_db),
):
    """#68: the app calls this right after Razorpay Checkout's success callback. Signature-
    verified fast path; the webhook (#69) is the safety net if this never arrives."""
    await service.confirm_payment(db, customer, order_id, body)
    return ok(None)


@router.post("/payments/webhook/", include_in_schema=False)
async def webhook(request: Request, db: AsyncSession = Depends(get_db)):
    """#69: Razorpay's server-to-server notification. No auth — the raw body's HMAC
    signature is the only thing that authorizes this, verified before any JSON parsing."""
    raw_body = await request.body()
    signature = request.headers.get("x-razorpay-signature", "")
    await service.handle_webhook(db, raw_body, signature)
    return {"status": "ok"}
