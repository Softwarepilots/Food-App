from fastapi import APIRouter, Depends, Request
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.deps import get_db, require_role
from app.core.rate_limit import client_ip
from app.core.responses import ok
from app.modules.auth.models import User
from app.modules.billing import service
from app.modules.billing.schemas import BillingSettingsIn

router = APIRouter(tags=["billing"])
admin_only = require_role("admin")


@router.get("/billing/admin/settings/")
async def get_settings(_: User = Depends(admin_only), db: AsyncSession = Depends(get_db)):
    """#108: A-Billing & Rates. Minimum order, GST rates, rider pay and the delivery fee slabs."""
    return ok(await service.get_settings(db))


@router.put("/billing/admin/settings/")
async def put_settings(
    body: BillingSettingsIn,
    request: Request,
    admin: User = Depends(admin_only),
    db: AsyncSession = Depends(get_db),
):
    """#109: replace every rate and slab at once (applies to new bills only). Audited."""
    return ok(await service.update_settings(db, admin, body, client_ip(request)))
