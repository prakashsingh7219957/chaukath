"""product_swatch_stock_and_warranty

Revision ID: b7e2c1a94d02
Revises: a2f4d9e81c01
Create Date: 2026-12-26 13:46:00.000000
"""

from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa


revision: str = "b7e2c1a94d02"
down_revision: Union[str, None] = "a2f4d9e81c01"
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    op.add_column("products", sa.Column("hex_code", sa.String(length=16), nullable=True))
    op.add_column("products", sa.Column("stock_qty", sa.Integer(), nullable=True))
    op.add_column("products", sa.Column("warranty_months", sa.Integer(), nullable=True))
    op.add_column(
        "products",
        sa.Column("moq", sa.Integer(), nullable=False, server_default="1"),
    )


def downgrade() -> None:
    op.drop_column("products", "moq")
    op.drop_column("products", "warranty_months")
    op.drop_column("products", "stock_qty")
    op.drop_column("products", "hex_code")
