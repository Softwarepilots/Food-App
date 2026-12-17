from uuid import UUID

from fastapi import APIRouter, Depends, Header, Request
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.deps import get_db, require_role
from app.core.exceptions import ValidationFailed
from app.core.rate_limit import limit_by_ip
from app.core.responses import ok
from app.modules.auth.models import User
from app.modules.payments import service
from app.modules.payments.schemas import PaymentConfirmIn

router = APIRouter(prefix="/payments", tags=["payments"])


@router.post(
    "/{order_id}/create/",
    dependencies=[Depends(limit_by_ip("payments_create", 20, 60))],
)
async def create_payment(
    order_id: UUID,
    customer: User = Depends(require_role("customer")),
    db: AsyncSession = Depends(get_db),
):
    out = await service.create_payment(db, customer, order_id)
    return ok(out)


@router.post(
    "/{order_id}/confirm/",
    dependencies=[Depends(limit_by_ip("payments_confirm", 20, 60))],
)
async def confirm_payment(
    order_id: UUID,
    body: PaymentConfirmIn,
    customer: User = Depends(require_role("customer")),
    db: AsyncSession = Depends(get_db),
):
    await service.confirm_payment(db, customer, order_id, body)
    return ok({"confirmed": True})


@router.post("/webhook/", include_in_schema=False)
async def webhook(
    request: Request,
    x_razorpay_signature: str | None = Header(default=None),
    db: AsyncSession = Depends(get_db),
):
    if not x_razorpay_signature:
        raise ValidationFailed("Missing signature.")
    raw_body = await request.body()
    await service.handle_webhook(db, raw_body, x_razorpay_signature)
    return ok({"received": True})
