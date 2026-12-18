from typing import Annotated

from pydantic import BaseModel, StringConstraints

_RazorpayId = Annotated[str, StringConstraints(min_length=1, max_length=128)]


class PaymentCreateOut(BaseModel):
    key_id: str
    razorpay_order_id: str
    amount: int  # paise — what razorpay_flutter's Checkout options expect
    currency: str
    order_id: str
    name: str
    email: str | None = None
    contact: str


class PaymentConfirmIn(BaseModel):
    razorpay_order_id: _RazorpayId
    razorpay_payment_id: _RazorpayId
    razorpay_signature: Annotated[str, StringConstraints(min_length=1, max_length=256)]
