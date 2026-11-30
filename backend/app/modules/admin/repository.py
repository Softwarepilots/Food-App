from sqlalchemy import text
from sqlalchemy.ext.asyncio import AsyncSession


async def dashboard_stats(db: AsyncSession) -> dict:
    """#44: the admin_dashboard_stats view is always exactly one row."""
    row = (await db.execute(text("SELECT * FROM admin_dashboard_stats"))).mappings().one()
    return dict(row)
