from datetime import datetime
from decimal import Decimal
from uuid import UUID

from sqlalchemy import ForeignKey, Numeric, SmallInteger, text
from sqlalchemy.dialects.postgresql import ENUM
from sqlalchemy.orm import Mapped, mapped_column

from app.core.database import Base

food_type = ENUM("veg", "non_veg", "egg", "vegan", name="food_type", create_type=False)


class Food(Base):
    __tablename__ = "foods"

    id: Mapped[UUID] = mapped_column(primary_key=True, server_default=text("gen_random_uuid()"))
    restaurant_id: Mapped[UUID] = mapped_column(ForeignKey("restaurants.id", ondelete="CASCADE"))
    # FK to menu_categories lives in the DB; not declared here because that table isn't mapped yet.
    category_id: Mapped[UUID | None]
    name: Mapped[str]
    description: Mapped[str | None]
    image_url: Mapped[str | None]
    food_type: Mapped[str] = mapped_column(food_type, server_default="veg")
    base_price: Mapped[Decimal] = mapped_column(Numeric(10, 2))
    discount_amount: Mapped[Decimal] = mapped_column(Numeric(10, 2), server_default=text("0"))
    gst_rate: Mapped[Decimal] = mapped_column(Numeric(5, 2), server_default=text("5"))
    is_available: Mapped[bool] = mapped_column(server_default=text("true"))
    is_in_stock: Mapped[bool] = mapped_column(server_default=text("true"))
    is_bestseller: Mapped[bool] = mapped_column(server_default=text("false"))
    calories: Mapped[int | None]
    preparation_time_minutes: Mapped[int | None] = mapped_column(SmallInteger)
    sort_order: Mapped[int] = mapped_column(server_default=text("0"))
    average_rating: Mapped[Decimal] = mapped_column(Numeric(3, 2), server_default=text("0"))
    total_reviews: Mapped[int] = mapped_column(server_default=text("0"))
    created_at: Mapped[datetime] = mapped_column(server_default=text("now()"))
    updated_at: Mapped[datetime] = mapped_column(server_default=text("now()"))
