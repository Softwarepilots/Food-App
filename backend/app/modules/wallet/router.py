from datetime import date
from typing import Literal
from uuid import UUID

from fastapi import APIRouter, Depends, Query, Request, Response
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.deps import get_db, require_role
from app.core.rate_limit import client_ip
from app.core.responses import Page, ok, page_meta, page_params
from app.modules.auth.models import User
from app.modules.wallet import service
from app.modules.wallet.schemas import EntryIn, Party, PayIn, StatementStatus, UpiIn

# #110 and #120 live under /delivery/partners/me/, #111 and #119 under /restaurants/{id}/: same
# paths as the rest of each app's API, served from here so the wallet stays in one module.
router = APIRouter(tags=["wallet"])
rider_only = require_role("delivery_partner")
owner_only = require_role("restaurant_owner")
partner_only = require_role("restaurant_owner", "delivery_partner")
admin_only = require_role("admin")


# ---------- partners ----------
@router.get("/delivery/partners/me/wallet/")
async def rider_wallet(rider: User = Depends(rider_only), db: AsyncSession = Depends(get_db)):
    """#110: D-Wallet. Balance, cash limit, 30 newest entries, 12 newest statements."""
    return ok(await service.rider_wallet(db, rider))


@router.put("/delivery/partners/me/upi/")
async def rider_upi(body: UpiIn, rider: User = Depends(rider_only), db: AsyncSession = Depends(get_db)):
    """#120: set or clear the rider's UPI ID (#37 returns it). No profile: 404."""
    return ok(await service.set_rider_upi(db, rider, body.upi_id))


@router.get("/restaurants/{restaurant_id}/wallet/")
async def restaurant_wallet(
    restaurant_id: UUID, owner: User = Depends(owner_only), db: AsyncSession = Depends(get_db)
):
    """#111: R-Wallet & Payouts. Another owner's id: 404."""
    return ok(await service.restaurant_wallet(db, owner, restaurant_id))


@router.get("/restaurants/{restaurant_id}/upi/")
async def get_restaurant_upi(
    restaurant_id: UUID, owner: User = Depends(owner_only), db: AsyncSession = Depends(get_db)
):
    """#119 GET: `{upi_id}` (null when none)."""
    return ok(await service.get_restaurant_upi(db, owner, restaurant_id))


@router.put("/restaurants/{restaurant_id}/upi/")
async def put_restaurant_upi(
    restaurant_id: UUID, body: UpiIn, owner: User = Depends(owner_only), db: AsyncSession = Depends(get_db)
):
    """#119 PUT: set or clear the restaurant's UPI ID."""
    return ok(await service.set_restaurant_upi(db, owner, restaurant_id, body.upi_id))


@router.get("/wallet/statements/{statement_id}/")
async def statement_detail(
    statement_id: UUID, user: User = Depends(partner_only), db: AsyncSession = Depends(get_db)
):
    """#112: a statement with its entries. Only its restaurant owner or rider (else 404)."""
    return ok(await service.statement_detail(db, user, statement_id))


# ---------- admin (A-Payouts) ----------
@router.get("/wallet/admin/balances/")
async def admin_balances(
    request: Request,
    party: Party = Query("restaurant"),
    search: str | None = Query(None, max_length=100),
    page: Page = Depends(page_params),
    _: User = Depends(admin_only),
    db: AsyncSession = Depends(get_db),
):
    """#113: Wallets tab. Every restaurant or rider with their balance, largest first."""
    rows, total = await service.admin_balances(db, party, search, page)
    return ok(rows, page_meta(request, page, total))


@router.post("/wallet/admin/entries/", status_code=201)
async def admin_entry(
    body: EntryIn, request: Request, admin: User = Depends(admin_only), db: AsyncSession = Depends(get_db)
):
    """#114: record a rider's cash deposit or an adjustment. Audited."""
    return ok(await service.add_entry(db, admin, body, client_ip(request)))


@router.get("/wallet/admin/statements/")
async def admin_statements(
    request: Request,
    status: StatementStatus = Query("unpaid"),
    party: Literal["restaurant", "rider", "all"] = Query("all"),
    page: Page = Depends(page_params),
    _: User = Depends(admin_only),
    db: AsyncSession = Depends(get_db),
):
    """#115: Statements tab, newest week first, with where to send each payout."""
    rows, total = await service.admin_statements(db, status, party, page)
    return ok(rows, page_meta(request, page, total))


@router.post("/wallet/admin/statements/generate/")
async def generate_statements(
    request: Request, admin: User = Depends(admin_only), db: AsyncSession = Depends(get_db)
):
    """#116: create last week's statements now (the Monday job does it too). Safe to repeat."""
    return ok(await service.generate_statements(db, admin, client_ip(request)))


@router.get("/wallet/admin/statements/export/")
async def export_statements(
    status: StatementStatus = Query("unpaid"),
    party: Literal["restaurant", "rider", "all"] = Query("all"),
    _: User = Depends(admin_only),
    db: AsyncSession = Depends(get_db),
):
    """#118: the statements as CSV (not the JSON envelope), formulas neutralised."""
    body = await service.export_csv(db, status, party)
    name = f"garuda-statements-{date.today().isoformat()}.csv"
    return Response(
        content=body,
        media_type="text/csv",
        headers={"Content-Disposition": f'attachment; filename="{name}"'},
    )


@router.post("/wallet/admin/statements/{statement_id}/pay/")
async def pay_statement(
    statement_id: UUID,
    body: PayIn,
    request: Request,
    admin: User = Depends(admin_only),
    db: AsyncSession = Depends(get_db),
):
    """#117: mark paid after sending the money (UPI / bank reference). Idempotent; can't be undone."""
    return ok(await service.mark_paid(db, admin, statement_id, body.reference, client_ip(request)))
