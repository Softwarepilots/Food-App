from datetime import date, datetime
from decimal import Decimal
from typing import Annotated, Literal
from uuid import UUID

from pydantic import BaseModel, BeforeValidator, Field, StringConstraints

Party = Literal["restaurant", "rider"]
EntryKind = Literal["earning", "rider_earning", "cash_collected", "cash_deposit", "adjustment", "payout"]
StatementStatus = Literal["unpaid", "paid", "all"]

# Same pattern as the restaurants / delivery_partners upi_id CHECKs (migration 0012), so a bad ID
# is a field error (`details.upi_id`), not a 400 "Invalid or duplicate value".
UPI_PATTERN = r"^[A-Za-z0-9._-]{2,256}@[A-Za-z][A-Za-z0-9]{1,63}$"


def _blank_to_none(v: object) -> object:
    if isinstance(v, str):
        v = v.strip()
        return v or None
    return v


UpiId = Annotated[
    Annotated[str, StringConstraints(pattern=UPI_PATTERN)] | None, BeforeValidator(_blank_to_none)
]


class UpiIn(BaseModel):
    """#119 PUT / #120. null (or blank) removes the UPI ID."""

    upi_id: UpiId = None


class UpiOut(BaseModel):
    upi_id: str | None


class EntryOut(BaseModel):
    """`Entry` in docs/api-db/README.md. Positive = Garuda owes the partner more."""

    id: int
    kind: EntryKind
    amount: Decimal
    order_id: UUID | None
    order_number: str | None
    note: str | None
    created_at: datetime


class StatementOut(BaseModel):
    """`Statement`: one partner's positive balance for the week ending `week_ending` (a Sunday)."""

    id: UUID
    week_ending: date
    amount: Decimal
    paid_at: datetime | None
    reference: str | None
    created_at: datetime


class StatementDetailOut(StatementOut):
    """#112: the statement and every entry it covers (plus its payout entry once paid)."""

    entries: list[EntryOut]


class WalletOut(BaseModel):
    """#110 / #111 `Wallet`. balance = sum of every entry; app_owes_you / you_owe_app split it."""

    balance: Decimal
    app_owes_you: Decimal
    you_owe_app: Decimal
    cash_limit: Decimal | None  # riders: billing_settings.rider_cash_limit; restaurants: null
    recent: list[EntryOut]  # 30 newest
    statements: list[StatementOut]  # 12 newest


# ---------- admin (#113-#118) ----------
class BankOut(BaseModel):
    account_holder_name: str
    account_last4: str
    ifsc_code: str
    bank_name: str | None


class BalanceRowOut(BaseModel):
    """#113 row. Riders have no account holder field of their own: it is their name."""

    party: Party
    party_id: UUID
    name: str
    phone: str | None
    balance: Decimal
    upi_id: str | None
    bank: BankOut | None


class PayoutToOut(BaseModel):
    """Where to send a statement's money. The full account number: admins pay it (as #61)."""

    upi_id: str | None
    account_holder_name: str | None
    account_number: str | None
    ifsc_code: str | None
    bank_name: str | None


class AdminStatementOut(StatementOut):
    """#115 / #116 / #117 row."""

    party: Party
    party_id: UUID
    name: str
    payout_to: PayoutToOut | None  # null: no UPI ID and no bank account yet


class GenerateOut(BaseModel):
    created: int
    statements: list[AdminStatementOut]


class EntryIn(BaseModel):
    """#114. Sign and note rules are checked in the service so they land on `details.<field>`."""

    party: Party
    party_id: UUID
    kind: Literal["cash_deposit", "adjustment"]
    amount: Annotated[Decimal, Field(max_digits=10, decimal_places=2)]
    note: Annotated[str, StringConstraints(strip_whitespace=True, max_length=500)] | None = None


class PayIn(BaseModel):
    """#117: the UPI / bank transfer reference (UTR) of the money the admin sent."""

    reference: Annotated[str, StringConstraints(strip_whitespace=True, min_length=3, max_length=60)]
