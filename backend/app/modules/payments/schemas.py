from typing import Annotated
from uuid import UUID

from pydantic import BaseModel, StringConstraints

ProviderId = Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=255)]


class PaymentCreateOut(BaseModel):
    """Everything Flutter's razorpay_flutter Checkout needs to open."""

    key_id: str
    razorpay_order_id: str
    amount: int  # paise, matches what Razorpay was given
    currency: str = "INR"
    order_id: UUID
    name: str
    email: str | None
    contact: str | None


class PaymentConfirmIn(BaseModel):
    """What Razorpay Checkout hands back to the app on PAYMENT_SUCCESS."""

    razorpay_order_id: ProviderId
    razorpay_payment_id: ProviderId
    razorpay_signature: ProviderId
