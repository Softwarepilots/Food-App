"""Wallets & weekly payout statements (#110-#120), ported from food_backend's orders/wallet.py.

Every balance is the sum of its wallet entries: positive = Garuda owes the partner, negative = the
partner owes Garuda (a rider's collected cash). Entries are append-only (DB trigger); mistakes are
fixed with an `adjustment`. Money only moves outside the app: an admin pays a statement by UPI or
bank transfer and records the reference (#117).
"""

import csv
import io
import logging
from datetime import UTC, date, datetime, timedelta
from decimal import Decimal
from uuid import UUID

from sqlalchemy.ext.asyncio import AsyncSession

from app.core.exceptions import Conflict, NotFound, ValidationFailed
from app.core.periods import IST, ZERO
from app.core.responses import Page
from app.modules.admin.models import AdminAuditLog
from app.modules.auth.models import User
from app.modules.wallet import repository as repo
from app.modules.wallet.schemas import (
    AdminStatementOut,
    BalanceRowOut,
    BankOut,
    EntryIn,
    EntryOut,
    GenerateOut,
    PayoutToOut,
    StatementDetailOut,
    StatementOut,
    UpiOut,
    WalletOut,
)

log = logging.getLogger(__name__)

RECENT_ENTRIES = 30
RECENT_STATEMENTS = 12


class CashLimitReached(Conflict):
    """#41: the rider holds too much cash to take another cash-on-delivery order."""

    code = "cash_limit"


def _now() -> datetime:
    return datetime.now(UTC)


# ---------- wallets (#110-#112) ----------
async def _wallet(db: AsyncSession, party: str, party_id: UUID, cash_limit: Decimal | None) -> WalletOut:
    balance = await repo.balance(db, party, party_id)
    return WalletOut(
        balance=balance,
        app_owes_you=max(balance, ZERO),
        you_owe_app=max(-balance, ZERO),
        cash_limit=cash_limit,
        recent=[EntryOut(**e) for e in await repo.recent_entries(db, party, party_id, RECENT_ENTRIES)],
        statements=[
            StatementOut(**s) for s in await repo.statements_of(db, party, party_id, RECENT_STATEMENTS)
        ],
    )


async def rider_wallet(db: AsyncSession, rider: User) -> WalletOut:
    """#110. No rider profile yet: 404 (as #37 / #93)."""
    if not await repo.has_rider_profile(db, rider.id):
        raise NotFound("You haven't set up your rider profile yet.")
    return await _wallet(db, "rider", rider.id, await repo.rider_cash_limit(db))


async def _owned_restaurant(db: AsyncSession, owner: User, restaurant_id: UUID) -> dict:
    # Another owner's id: 404 (never 403), so ids don't leak.
    r = await repo.restaurant_of_owner(db, owner.id, restaurant_id)
    if r is None:
        raise NotFound("Restaurant not found.")
    return r


async def restaurant_wallet(db: AsyncSession, owner: User, restaurant_id: UUID) -> WalletOut:
    """#111."""
    await _owned_restaurant(db, owner, restaurant_id)
    return await _wallet(db, "restaurant", restaurant_id, None)


async def statement_detail(db: AsyncSession, user: User, statement_id: UUID) -> StatementDetailOut:
    """#112: only the statement's restaurant owner or rider; anyone else gets 404."""
    s = await repo.statement_of_user(db, statement_id, user.id)
    if s is None:
        raise NotFound("Statement not found.")
    entries = [EntryOut(**e) for e in await repo.statement_entries(db, statement_id)]
    return StatementDetailOut(**s, entries=entries)


# ---------- UPI (#119, #120) ----------
async def get_restaurant_upi(db: AsyncSession, owner: User, restaurant_id: UUID) -> UpiOut:
    return UpiOut(upi_id=(await _owned_restaurant(db, owner, restaurant_id))["upi_id"])


async def set_restaurant_upi(
    db: AsyncSession, owner: User, restaurant_id: UUID, upi_id: str | None
) -> UpiOut:
    await _owned_restaurant(db, owner, restaurant_id)
    await repo.set_restaurant_upi(db, restaurant_id, upi_id)
    await db.commit()
    return UpiOut(upi_id=upi_id)


async def set_rider_upi(db: AsyncSession, rider: User, upi_id: str | None) -> UpiOut:
    """#120. ponytail: unlike the bank account (#60) this stays editable after verification, so
    riders verified before 0012 can add one; admins see it on each statement before paying."""
    if not await repo.set_rider_upi(db, rider.id, upi_id):
        raise NotFound("You haven't set up your rider profile yet.")
    await db.commit()
    return UpiOut(upi_id=upi_id)


# ---------- posting (#41 cash limit, #43 deliver) ----------
async def check_cash_limit(db: AsyncSession, rider_id: UUID, order_id: UUID) -> None:
    """#41, with the rider's row already locked. Online orders are never blocked. A limit of 0
    means the rider can't take cash orders at all (as in food_backend)."""
    if await repo.payment_method_of(db, order_id) != "cod":
        return
    holding = -await repo.balance(db, "rider", rider_id)
    if holding >= await repo.rider_cash_limit(db):
        raise CashLimitReached(
            f"You're holding ₹{holding:.2f} in cash. Deposit it with Garuda before taking another cash order."
        )


async def ensure_deliverable(db: AsyncSession, order_id: UUID) -> None:
    """#43: an online order can only be handed over once its payment is in."""
    o = await repo.order_for_posting(db, order_id)
    if o and o["payment_method"] == "online" and o["payment_status"] != "paid":
        raise Conflict("The online payment hasn't been received.")


async def post_delivery(db: AsyncSession, order_id: UUID) -> None:
    """#43, in the deliver transaction (before commit): the restaurant's payout, the rider's trip
    pay and, for cash on delivery, the cash the rider now holds. Posted once per order."""
    o = await repo.order_for_posting(db, order_id)
    if o is None:
        return
    if o["restaurant_payout"] > 0:
        await repo.post_order_entry(
            db, "restaurant", o["restaurant_id"], "earning", o["restaurant_payout"], order_id
        )
    rider_id = o["delivery_partner_id"]
    if rider_id is None:
        return
    if o["rider_pay"] > 0:
        await repo.post_order_entry(db, "rider", rider_id, "rider_earning", o["rider_pay"], order_id)
    if o["payment_method"] == "cod" and o["total_amount"] > 0:
        await repo.post_order_entry(db, "rider", rider_id, "cash_collected", -o["total_amount"], order_id)


# ---------- statements (#116 + the Monday cron) ----------
def week_start(now: datetime) -> datetime:
    """Monday 00:00 Asia/Kolkata of `now`'s week (aware)."""
    local = now.astimezone(IST).replace(hour=0, minute=0, second=0, microsecond=0)
    return local - timedelta(days=local.weekday())


async def make_statements(db: AsyncSession, now: datetime | None = None) -> list[UUID]:
    """One statement per partner for everything before this Monday (Asia/Kolkata). A balance of 0
    or less makes none and carries forward. Each party commits on its own; running it twice
    creates nothing the second time. Returns the new statements' ids."""
    monday = week_start(now or _now())
    week_ending: date = (monday - timedelta(days=1)).date()
    made: list[UUID] = []
    for party, party_id in await repo.parties_with_open_entries(db, monday):
        entries = await repo.lock_open_entries(db, party, party_id, monday)
        amount = sum((a for _, a in entries), ZERO)
        statement_id = None
        if amount > 0:
            statement_id = await repo.create_statement(db, party, party_id, week_ending, amount)
        if statement_id is not None:
            await repo.link_entries(db, [i for i, _ in entries], statement_id)
            made.append(statement_id)
        await db.commit()  # also releases the locks of a skipped party
    return made


async def generate_statements(db: AsyncSession, admin: User, ip: str | None) -> GenerateOut:
    """#116: the cron's job on demand. Audited (one row for the run)."""
    admin_id = admin.id
    made = await make_statements(db)
    rows = await repo.admin_statements_by_id(db, made)
    db.add(
        AdminAuditLog(
            admin_id=admin_id,
            action="wallet.statements_generate",
            entity_type="payout_statement",
            entity_id=None,
            old_values=None,
            new_values={"created": len(made), "statement_ids": [str(i) for i in made]},
            ip_address=ip,
        )
    )
    await db.commit()
    return GenerateOut(created=len(made), statements=[_admin_statement(r) for r in rows])


async def run_statement_job(db: AsyncSession) -> int:
    """The arq cron (Monday 01:00 UTC = 06:30 Asia/Kolkata)."""
    made = await make_statements(db)
    log.info("payout statements created: %d", len(made))
    return len(made)


def _admin_statement(r: dict) -> AdminStatementOut:
    has_payout = r["upi_id"] or r["account_number"]
    return AdminStatementOut(
        id=r["id"],
        week_ending=r["week_ending"],
        amount=r["amount"],
        paid_at=r["paid_at"],
        reference=r["reference"],
        created_at=r["created_at"],
        party=r["party"],
        party_id=r["party_id"],
        name=r["name"],
        payout_to=PayoutToOut(
            upi_id=r["upi_id"],
            account_holder_name=r["account_holder_name"],
            account_number=r["account_number"],
            ifsc_code=r["ifsc_code"],
            bank_name=r["bank_name"],
        )
        if has_payout
        else None,
    )


async def admin_statements(
    db: AsyncSession, status: str, party: str, page: Page
) -> tuple[list[AdminStatementOut], int]:
    """#115."""
    rows, total = await repo.admin_statements(db, status, party, page.offset, page.page_size)
    return [_admin_statement(r) for r in rows], total


async def mark_paid(
    db: AsyncSession, admin: User, statement_id: UUID, reference: str, ip: str | None
) -> AdminStatementOut:
    """#117, after the admin sent the money outside the app. Adds a payout entry of -amount (its
    note is the reference, which the apps show), so the balance drops by what was paid.
    Already paid: returned unchanged (no second entry, no audit row)."""
    s = await repo.statement_for_update(db, statement_id)
    if s is None:
        raise NotFound("Statement not found.")
    if s["paid_at"] is None:
        party, party_id = (
            ("restaurant", s["restaurant_id"]) if s["restaurant_id"] else ("rider", s["rider_id"])
        )
        await repo.mark_paid(db, statement_id, reference, admin.id)
        entry = await repo.insert_entry(
            db,
            party,
            party_id,
            "payout",
            -s["amount"],
            note=reference,
            statement_id=statement_id,
            created_by=admin.id,
        )
        db.add(
            AdminAuditLog(
                admin_id=admin.id,
                action="wallet.statement_paid",
                entity_type="payout_statement",
                entity_id=statement_id,
                old_values={"paid_at": None, "reference": None},
                new_values={"reference": reference, "amount": str(s["amount"]), "entry_id": entry["id"]},
                ip_address=ip,
            )
        )
        await db.commit()
    rows = await repo.admin_statements_by_id(db, [statement_id])
    return _admin_statement(rows[0])


# ---------- admin wallets (#113, #114) ----------
async def admin_balances(
    db: AsyncSession, party: str, search: str | None, page: Page
) -> tuple[list[BalanceRowOut], int]:
    term = (search or "").strip() or None
    rows, total = await repo.admin_balances(db, party, term, page.offset, page.page_size)
    out = []
    for r in rows:
        bank = (
            BankOut(
                account_holder_name=r["account_holder_name"],
                account_last4=r["account_number"][-4:],
                ifsc_code=r["ifsc_code"],
                bank_name=r["bank_name"],
            )
            if r["account_number"]
            else None
        )
        out.append(
            BalanceRowOut(
                party=r["party"],
                party_id=r["party_id"],
                name=r["name"],
                phone=r["phone"],
                balance=r["balance"],
                upi_id=r["upi_id"],
                bank=bank,
            )
        )
    return out, total


def _entry_errors(body: EntryIn) -> dict[str, list[str]]:
    errors: dict[str, list[str]] = {}
    if body.kind == "cash_deposit":
        if body.party != "rider":
            errors["kind"] = ["Only riders deposit cash."]
        if body.amount <= 0:
            errors["amount"] = ["Enter the cash received (more than 0)."]
    else:
        if body.amount == 0:
            errors["amount"] = ["Enter an amount other than 0."]
        if not body.note:
            errors["note"] = ["Say why (e.g. refund, penalty, bonus)."]
    return errors


async def add_entry(db: AsyncSession, admin: User, body: EntryIn, ip: str | None) -> EntryOut:
    """#114: a rider's cash deposit, or an adjustment for either party. Audited, same transaction."""
    errors = _entry_errors(body)
    if errors:
        raise ValidationFailed(next(iter(errors.values()))[0], errors)
    if not await repo.party_exists(db, body.party, body.party_id):
        who = "Restaurant" if body.party == "restaurant" else "Rider"
        raise ValidationFailed(f"{who} not found.", {"party_id": [f"{who} not found."]})
    entry = await repo.insert_entry(
        db, body.party, body.party_id, body.kind, body.amount, note=body.note or None, created_by=admin.id
    )
    db.add(
        AdminAuditLog(
            admin_id=admin.id,
            action=f"wallet.{body.kind}",
            entity_type="restaurant" if body.party == "restaurant" else "delivery_partner",
            entity_id=body.party_id,
            old_values=None,
            new_values={"entry_id": entry["id"], "amount": str(body.amount), "note": body.note},
            ip_address=ip,
        )
    )
    await db.commit()
    return EntryOut(**entry)


# ---------- CSV (#118) ----------
CSV_COLUMNS = (
    "statement_id",
    "week_ending",
    "party",
    "name",
    "amount",
    "upi_id",
    "account_holder_name",
    "account_number",
    "ifsc_code",
    "bank_name",
    "paid_at",
    "reference",
)
_FORMULA_START = ("=", "+", "-", "@", "\t", "\r")


def csv_cell(value: object) -> str:
    """A spreadsheet runs a cell starting with = + - @ as a formula; a leading ' makes it text.
    Names, UPI IDs and references are typed by partners and admins, so every cell is checked."""
    if value is None:
        return ""
    s = value.isoformat() if isinstance(value, datetime | date) else str(value)
    return "'" + s if s.startswith(_FORMULA_START) else s


async def export_csv(db: AsyncSession, status: str, party: str) -> str:
    rows, _ = await repo.admin_statements(db, status, party, 0, None)
    buf = io.StringIO()
    w = csv.writer(buf, lineterminator="\n")
    w.writerow(CSV_COLUMNS)
    for r in rows:
        w.writerow(
            csv_cell(r[k])
            for k in (
                "id",
                "week_ending",
                "party",
                "name",
                "amount",
                "upi_id",
                "account_holder_name",
                "account_number",
                "ifsc_code",
                "bank_name",
                "paid_at",
                "reference",
            )
        )
    return buf.getvalue()
