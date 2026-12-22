from uuid import UUID

from sqlalchemy import select, text
from sqlalchemy.ext.asyncio import AsyncSession

from app.modules.menu.models import Food


async def foods_of(db: AsyncSession, restaurant_id: UUID) -> list[Food]:
    """Owner view: every dish, available or not, in menu order (matches foods_restaurant_idx)."""
    rows = await db.scalars(
        select(Food).where(Food.restaurant_id == restaurant_id).order_by(Food.sort_order, Food.created_at)
    )
    return list(rows)


async def food_in(db: AsyncSession, restaurant_id: UUID, food_id: UUID) -> Food | None:
    # Filtering on both ids is the "food belongs to the path's restaurant" check.
    return await db.scalar(select(Food).where(Food.id == food_id, Food.restaurant_id == restaurant_id))


async def food_by_id(db: AsyncSession, food_id: UUID) -> Food | None:
    return await db.get(Food, food_id)


async def category_in(db: AsyncSession, restaurant_id: UUID, category_id: UUID) -> bool:
    row = await db.execute(
        text("SELECT 1 FROM menu_categories WHERE id = :c AND restaurant_id = :r"),
        {"c": category_id, "r": restaurant_id},
    )
    return row.first() is not None


async def category_named(db: AsyncSession, restaurant_id: UUID, name: str) -> bool:
    row = await db.execute(
        text("SELECT 1 FROM menu_categories WHERE restaurant_id = :r AND lower(name) = lower(:n)"),
        {"r": restaurant_id, "n": name},
    )
    return row.first() is not None


async def insert_category(db: AsyncSession, restaurant_id: UUID, name: str) -> dict:
    row = await db.execute(
        text(
            "INSERT INTO menu_categories (restaurant_id, name, sort_order)"
            " VALUES (:r, :n,"
            " (SELECT coalesce(max(sort_order), 0) + 1 FROM menu_categories WHERE restaurant_id = :r))"
            " RETURNING id, name, sort_order"
        ),
        {"r": restaurant_id, "n": name},
    )
    return dict(row.mappings().one())


# ---------- customer menu (C10) ----------
async def menu_categories(db: AsyncSession, restaurant_id: UUID) -> list[dict]:
    rows = await db.execute(
        text(
            "SELECT id, name, sort_order FROM menu_categories"
            " WHERE restaurant_id = :r ORDER BY sort_order, name"
        ),
        {"r": restaurant_id},
    )
    return [dict(m) for m in rows.mappings()]


async def menu_foods(db: AsyncSession, restaurant_id: UUID) -> list[dict]:
    """Every dish with its food_pricing row, in menu order. Unavailable dishes are included
    (shown, but not orderable)."""
    rows = await db.execute(
        text(
            "SELECT f.id, f.category_id, f.name, f.description, f.image_url,"
            " f.food_type::text AS food_type, f.base_price, f.gst_rate, f.is_available, f.is_in_stock,"
            " f.is_bestseller, f.calories, f.preparation_time_minutes, f.average_rating, f.total_reviews,"
            " p.unit_price, p.discount_amount, p.price_after_discount, p.gst_amount, p.final_price"
            " FROM foods f JOIN food_pricing p ON p.food_id = f.id"
            " WHERE f.restaurant_id = :r ORDER BY f.sort_order, f.created_at"
        ),
        {"r": restaurant_id},
    )
    return [dict(m) for m in rows.mappings()]


async def variants_of(db: AsyncSession, food_ids: list[UUID]) -> list[dict]:
    rows = await db.execute(
        text(
            "SELECT id, food_id, name, price, is_default, is_available, is_in_stock FROM food_variants"
            " WHERE food_id = ANY(:ids) ORDER BY sort_order, name"
        ),
        {"ids": food_ids},
    )
    return [dict(m) for m in rows.mappings()]


async def addons_of(db: AsyncSession, food_ids: list[UUID]) -> list[dict]:
    rows = await db.execute(
        text(
            "SELECT id, food_id, name, price, is_available, max_quantity FROM food_addons"
            " WHERE food_id = ANY(:ids) ORDER BY sort_order, name"
        ),
        {"ids": food_ids},
    )
    return [dict(m) for m in rows.mappings()]


async def food_is_listed(db: AsyncSession, food_id: UUID) -> bool:
    """The dish exists and its restaurant is visible to customers (approved and active)."""
    return bool(
        await db.scalar(
            text(
                "SELECT 1 FROM foods f JOIN restaurants r ON r.id = f.restaurant_id"
                " WHERE f.id = :f AND r.approval_status = 'approved' AND r.is_active"
            ),
            {"f": food_id},
        )
    )


async def food_reviews(db: AsyncSession, food_id: UUID, offset: int, limit: int) -> tuple[list[dict], int]:
    """Newest first (food_reviews_food_idx). A blank name shows as "Garuda user"."""
    total = await db.scalar(text("SELECT count(*) FROM food_reviews WHERE food_id = :f"), {"f": food_id})
    rows = await db.execute(
        text(
            "SELECT fr.id, coalesce(nullif(btrim(u.full_name), ''), 'Garuda user') AS user_name,"
            " fr.rating, fr.comment, fr.created_at"
            " FROM food_reviews fr JOIN users u ON u.id = fr.user_id"
            " WHERE fr.food_id = :f ORDER BY fr.created_at DESC OFFSET :o LIMIT :l"
        ),
        {"f": food_id, "o": offset, "l": limit},
    )
    return [dict(m) for m in rows.mappings()], total or 0
