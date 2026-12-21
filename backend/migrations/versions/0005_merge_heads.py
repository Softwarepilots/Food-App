"""Join the two migration chains that met in the siva_newbackend_subbranch merge.

0003_banner_image (commission/coupons/banners) and 0004_rider_documents (restaurant and
rider documents) both grew from 0001_baseline on separate branches. No schema change:
this only gives Alembic a single head again, so `alembic upgrade head` works.

Revision ID: 0005_merge_heads
Revises: 0003_banner_image, 0004_rider_documents
"""

revision = "0005_merge_heads"
down_revision = ("0003_banner_image", "0004_rider_documents")
branch_labels = None
depends_on = None


def upgrade() -> None:
    pass


def downgrade() -> None:
    pass
