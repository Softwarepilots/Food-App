from decimal import Decimal
from uuid import UUID

from fastapi import APIRouter, Depends, File, Form, Query, Request, UploadFile
from redis.asyncio import Redis
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.deps import get_db, get_redis, require_role
from app.core.rate_limit import client_ip
from app.core.responses import Page, ok, page_meta, page_params
from app.modules.auth.models import User
from app.modules.riders import service
from app.modules.riders.schemas import (
    BankAccountIn,
    EarningsPeriod,
    LocationIn,
    PartnerCreateIn,
    PartnerStatusPatch,
    PartnerVerifyIn,
    PickupIn,
    RiderDocumentType,
    RiderHereIn,
)

router = APIRouter(tags=["riders"])
rider_only = require_role("delivery_partner")
admin_only = require_role("admin")

# TODO: remaining endpoints from docs/api-db/README.md section 2.7:


@router.get("/delivery/partners/me/")
async def my_profile(rider: User = Depends(rider_only), db: AsyncSession = Depends(get_db)):
    """#37: D1 Splash / D9 Profile. 404 when the rider has no profile yet (the app shows Setup)."""
    return ok(await service.my_profile(db, rider))


@router.post("/delivery/partners/me/", status_code=201)
async def create_profile(
    body: PartnerCreateIn, rider: User = Depends(rider_only), db: AsyncSession = Depends(get_db)
):
    """#38: D4 Setup, last step. Documents (#59) or bank account (#60) missing: 400. Second submit: 409."""
    return ok(await service.create_profile(db, rider, body))


@router.get("/delivery/partners/me/documents/")
async def my_documents(rider: User = Depends(rider_only), db: AsyncSession = Depends(get_db)):
    """#58: D4 Setup, the files uploaded so far."""
    return ok(await service.my_documents(db, rider))


@router.post("/delivery/partners/me/documents/", status_code=201)
async def upload_document(
    document_type: RiderDocumentType = Form(...),
    file: UploadFile = File(...),
    rider: User = Depends(rider_only),
    db: AsyncSession = Depends(get_db),
    redis: Redis = Depends(get_redis),
):
    """#59: multipart upload of one file (PDF/JPG/PNG; the selfie must be a photo). The same type
    again replaces the file. 409 once the rider is verified."""
    return ok(await service.upload_document(db, redis, rider, document_type, file))


@router.put("/delivery/partners/me/bank-account/")
async def save_bank_account(
    body: BankAccountIn, rider: User = Depends(rider_only), db: AsyncSession = Depends(get_db)
):
    """#60: save or replace the payout account. Returns the last 4 digits only. 409 once verified."""
    return ok(await service.save_bank_account(db, rider, body))


@router.patch("/delivery/partners/me/status/")
async def set_status(
    body: PartnerStatusPatch, rider: User = Depends(rider_only), db: AsyncSession = Depends(get_db)
):
    """#39: D6/D9 go online or offline. Online needs verification (403); not during a delivery (409)."""
    return ok(await service.set_status(db, rider, body))


@router.get("/delivery/partners/me/earnings/")
async def my_earnings(
    period: EarningsPeriod = Query("today"),
    rider: User = Depends(rider_only),
    db: AsyncSession = Depends(get_db),
):
    """#93: D-Earnings. Delivery fees of delivered orders for today / this week / this month
    (Asia/Kolkata), vs the previous period, plus the last 7 days. No profile: 404."""
    return ok(await service.earnings(db, rider, period))


@router.put("/delivery/partners/me/location/")
async def update_location(
    body: LocationIn,
    rider: User = Depends(rider_only),
    db: AsyncSession = Depends(get_db),
    redis: Redis = Depends(get_redis),
):
    """#70: D8 / D10 the rider's latest GPS point, sent every few seconds while a delivery is in
    progress. Pushed to the order's WebSocket as `rider_location`. No delivery: 409."""
    return ok(await service.update_location(db, redis, rider, body))


@router.get("/delivery/orders/available/")
async def job_board(
    request: Request,
    page: Page = Depends(page_params),
    lat: Decimal | None = Query(None, ge=-90, le=90),
    lng: Decimal | None = Query(None, ge=-180, le=180),
    rider: User = Depends(rider_only),
    db: AsyncSession = Depends(get_db),
):
    """#40: D6 job board. With `lat`/`lng` (the Pilot's GPS): within RIDER_JOB_RADIUS_KM, nearest
    first; without them (older apps), oldest first. Only for online, verified riders (else 403)."""
    here = RiderHereIn(latitude=lat, longitude=lng) if lat is not None and lng is not None else None
    rows, total = await service.job_board(db, rider, page, here)
    return ok(rows, page_meta(request, page, total))


@router.post("/delivery/orders/{order_id}/accept/")
async def accept_order(order_id: UUID, rider: User = Depends(rider_only), db: AsyncSession = Depends(get_db)):
    """#41: claim a ready order. Someone else got it first -> 409."""
    return ok(await service.accept_order(db, rider, order_id))


@router.post("/delivery/orders/{order_id}/decline/")
async def decline_order(
    order_id: UUID, rider: User = Depends(rider_only), db: AsyncSession = Depends(get_db)
):
    """#127: the Pilot denied the New Order Request (or let its 40 s run out). It leaves their
    job board and alerts for good; other Pilots still get it."""
    await service.decline_order(db, rider, order_id)
    return ok({"declined": True})


@router.post("/delivery/orders/{order_id}/arrived/")
async def arrived(
    order_id: UUID,
    body: RiderHereIn,
    rider: User = Depends(rider_only),
    db: AsyncSession = Depends(get_db),
):
    """#124: the assigned rider is at the restaurant (GPS within RIDER_GEOFENCE_M of its pin, else
    409 `too_far`); the owner sees "<name> has arrived"."""
    return ok(await service.arrived(db, rider, order_id, body))


@router.post("/delivery/orders/{order_id}/pickup/")
async def pick_up(
    order_id: UUID,
    body: PickupIn,
    rider: User = Depends(rider_only),
    db: AsyncSession = Depends(get_db),
    redis: Redis = Depends(get_redis),
):
    """#125: the pickup code from the restaurant -> out_for_delivery. Wrong code -> 400 `details.code`;
    5 wrong codes -> 429 for 15 minutes."""
    return ok(await service.pick_up(db, redis, rider, order_id, body.code))


@router.get("/delivery/orders/mine/")
async def my_deliveries(
    request: Request,
    page: Page = Depends(page_params),
    rider: User = Depends(rider_only),
    db: AsyncSession = Depends(get_db),
):
    """#42: D8 the rider's deliveries, newest first (active and history)."""
    rows, total = await service.my_deliveries(db, rider, page)
    return ok(rows, page_meta(request, page, total))


@router.post("/delivery/orders/{order_id}/deliver/")
async def deliver_order(
    order_id: UUID,
    body: RiderHereIn,
    rider: User = Depends(rider_only),
    db: AsyncSession = Depends(get_db),
):
    """#43: mark delivered. Only the assigned rider (else 404); not out for delivery -> 409; GPS
    more than RIDER_GEOFENCE_M from the customer's pin -> 409 `too_far`."""
    return ok(await service.deliver_order(db, rider, order_id, body))


@router.get("/delivery/admin/partners/")
async def admin_partners(
    request: Request,
    is_verified: bool | None = None,
    page: Page = Depends(page_params),
    _: User = Depends(admin_only),
    db: AsyncSession = Depends(get_db),
):
    """#50: A7 riders, newest first; `?is_verified=false` lists the ones waiting for review."""
    rows, total = await service.admin_list(db, is_verified, page)
    return ok(rows, page_meta(request, page, total))


@router.get("/delivery/admin/partners/{rider_id}/documents/")
async def admin_kyc(rider_id: UUID, _: User = Depends(admin_only), db: AsyncSession = Depends(get_db)):
    """#61: A7 Documents dialog. Files with links that expire, licence number and bank account."""
    return ok(await service.admin_kyc(db, rider_id))


@router.post("/delivery/admin/partners/{rider_id}/verify/")
async def verify_partner(
    rider_id: UUID,
    body: PartnerVerifyIn,
    request: Request,
    admin: User = Depends(admin_only),
    db: AsyncSession = Depends(get_db),
):
    """#51: verify or unverify a rider (audited). Unverifying a rider on a delivery gives 409."""
    return ok(await service.set_verified(db, admin, rider_id, body.is_verified, client_ip(request)))
