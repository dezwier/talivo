"""Shop orders with more than one set: an order's lines (app/models/shop.py, ShopOrderItem).

Every order so far held one set; it gets one line with that set and quantity.

Revision ID: 202_shop_order_items
Revises: 201_shop
"""

import sqlalchemy as sa

from alembic import op

revision = "202_shop_order_items"
down_revision = "201_shop"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.create_table(
        "shop_order_item",
        sa.Column("id", sa.Integer(), primary_key=True),
        sa.Column("order_id", sa.Integer(), sa.ForeignKey("shop_order.id"), nullable=False),
        sa.Column("product_id", sa.Integer(), sa.ForeignKey("shop_product.id"), nullable=False),
        sa.Column("quantity", sa.Integer(), nullable=False, server_default="1"),
    )
    op.create_index("ix_shop_order_item_order_id", "shop_order_item", ["order_id"])
    op.create_index("ix_shop_order_item_product_id", "shop_order_item", ["product_id"])
    op.execute(
        "INSERT INTO shop_order_item (order_id, product_id, quantity) "
        "SELECT id, product_id, quantity FROM shop_order"
    )


def downgrade() -> None:
    op.drop_table("shop_order_item")
