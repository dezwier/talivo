"""The card shop: printed sets, their Stripe orders and a waitlist (app/models/shop.py).

Empty at first: sets are added in the admin (Shop), closed and without stock, so the page on
learnfromdata.ai/talivo shows them sold out until a batch is in.

Revision ID: 201_shop
Revises: 200_elvish_tengwar_script
"""

import sqlalchemy as sa

from alembic import op

revision = "201_shop"
down_revision = "200_elvish_tengwar_script"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.create_table(
        "shop_product",
        sa.Column("id", sa.Integer(), primary_key=True),
        sa.Column("sku", sa.String(length=64), nullable=False),
        sa.Column("level", sa.String(length=16), nullable=False),
        sa.Column("learning_language", sa.String(length=16), nullable=False),
        sa.Column("native_language", sa.String(length=16), nullable=False),
        sa.Column("title", sa.String(length=120), nullable=False),
        sa.Column("cards", sa.Integer(), nullable=False, server_default="200"),
        sa.Column("price_cents", sa.Integer(), nullable=False, server_default="1999"),
        sa.Column("shipping_cents", sa.Integer(), nullable=False, server_default="500"),
        sa.Column("currency", sa.String(length=3), nullable=False, server_default="eur"),
        sa.Column("stock", sa.Integer(), nullable=False, server_default="0"),
        sa.Column("is_open", sa.Boolean(), nullable=False, server_default=sa.false()),
        sa.Column("ships_within_days", sa.Integer(), nullable=False, server_default="7"),
        sa.Column("sort_order", sa.Integer(), nullable=False, server_default="0"),
        sa.Column("created_at", sa.DateTime(), nullable=False, server_default=sa.func.now()),
        sa.Column("updated_at", sa.DateTime(), nullable=False, server_default=sa.func.now()),
    )
    op.create_index("ix_shop_product_sku", "shop_product", ["sku"], unique=True)

    op.create_table(
        "shop_order",
        sa.Column("id", sa.Integer(), primary_key=True),
        sa.Column("stripe_session_id", sa.String(length=255), nullable=False),
        sa.Column("stripe_payment_intent", sa.String(length=255), nullable=True),
        sa.Column("product_id", sa.Integer(), sa.ForeignKey("shop_product.id"), nullable=False),
        sa.Column("quantity", sa.Integer(), nullable=False, server_default="1"),
        sa.Column("status", sa.String(length=16), nullable=False, server_default="pending"),
        sa.Column("amount_total_cents", sa.Integer(), nullable=True),
        sa.Column("currency", sa.String(length=3), nullable=False, server_default="eur"),
        sa.Column("email", sa.String(length=320), nullable=True),
        sa.Column("name", sa.String(length=200), nullable=True),
        sa.Column("phone", sa.String(length=40), nullable=True),
        sa.Column("shipping_address", sa.JSON(), nullable=True),
        sa.Column("tracking_url", sa.String(length=500), nullable=True),
        sa.Column("note", sa.Text(), nullable=True),
        sa.Column("created_at", sa.DateTime(), nullable=False, server_default=sa.func.now()),
        sa.Column("expires_at", sa.DateTime(), nullable=False),
        sa.Column("paid_at", sa.DateTime(), nullable=True),
        sa.Column("shipped_at", sa.DateTime(), nullable=True),
    )
    op.create_index("ix_shop_order_stripe_session_id", "shop_order", ["stripe_session_id"], unique=True)
    op.create_index("ix_shop_order_product_id", "shop_order", ["product_id"])
    op.create_index("ix_shop_order_status", "shop_order", ["status"])
    op.create_index("ix_shop_order_created_at", "shop_order", ["created_at"])

    op.create_table(
        "shop_waitlist",
        sa.Column("id", sa.Integer(), primary_key=True),
        sa.Column("email", sa.String(length=320), nullable=False),
        sa.Column("wish", sa.String(length=120), nullable=False, server_default=""),
        sa.Column("created_at", sa.DateTime(), nullable=False, server_default=sa.func.now()),
        sa.Column("notified_at", sa.DateTime(), nullable=True),
        sa.UniqueConstraint("email", "wish", name="uq_shop_waitlist_email_wish"),
    )
    op.create_index("ix_shop_waitlist_email", "shop_waitlist", ["email"])


def downgrade() -> None:
    op.drop_table("shop_waitlist")
    op.drop_table("shop_order")
    op.drop_table("shop_product")
