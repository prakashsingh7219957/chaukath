"""trust_flows_swatch_and_qc

Revision ID: c8f1a2b3d4e5
Revises: b7e2c1a94d02
Create Date: 2026-12-26 22:33:00.000000
"""

from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa


revision: str = "c8f1a2b3d4e5"
down_revision: Union[str, None] = "b7e2c1a94d02"
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    op.add_column(
        "orders",
        sa.Column(
            "escrow_status",
            sa.String(length=40),
            nullable=False,
            server_default="pending_payment",
        ),
    )
    op.add_column("orders", sa.Column("qc_media_key", sa.String(length=512), nullable=True))
    op.add_column("orders", sa.Column("qc_notes", sa.Text(), nullable=True))
    op.add_column("orders", sa.Column("snag_note", sa.Text(), nullable=True))
    op.add_column("orders", sa.Column("snag_photo_key", sa.String(length=512), nullable=True))
    op.add_column(
        "orders",
        sa.Column("warranty_months", sa.Integer(), nullable=False, server_default="12"),
    )
    op.create_index("ix_orders_escrow_status", "orders", ["escrow_status"], unique=False)

    op.create_table(
        "swatch_bookings",
        sa.Column("user_id", sa.UUID(), nullable=False),
        sa.Column("product_id", sa.UUID(), nullable=True),
        sa.Column("seller_id", sa.UUID(), nullable=True),
        sa.Column("booking_type", sa.String(length=32), nullable=False),
        sa.Column("fee_amount", sa.Numeric(precision=10, scale=2), nullable=False),
        sa.Column("refundable_credit", sa.Boolean(), nullable=False),
        sa.Column("delivery_address", sa.String(length=300), nullable=True),
        sa.Column("scheduled_date", sa.String(length=40), nullable=True),
        sa.Column("qr_checkin_code", sa.String(length=24), nullable=False),
        sa.Column("status", sa.String(length=32), nullable=False),
        sa.Column("notes", sa.Text(), nullable=True),
        sa.Column("id", sa.UUID(), nullable=False),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("updated_at", sa.DateTime(timezone=True), nullable=False),
        sa.ForeignKeyConstraint(["user_id"], ["users.id"], ondelete="CASCADE"),
        sa.ForeignKeyConstraint(["product_id"], ["products.id"], ondelete="SET NULL"),
        sa.ForeignKeyConstraint(["seller_id"], ["sellers.id"], ondelete="SET NULL"),
        sa.PrimaryKeyConstraint("id"),
        sa.UniqueConstraint("qr_checkin_code"),
    )
    op.create_index("ix_swatch_bookings_user_id", "swatch_bookings", ["user_id"], unique=False)
    op.create_index(
        "ix_swatch_bookings_qr_checkin_code", "swatch_bookings", ["qr_checkin_code"], unique=True
    )


def downgrade() -> None:
    op.drop_index("ix_swatch_bookings_qr_checkin_code", table_name="swatch_bookings")
    op.drop_index("ix_swatch_bookings_user_id", table_name="swatch_bookings")
    op.drop_table("swatch_bookings")

    op.drop_index("ix_orders_escrow_status", table_name="orders")
    op.drop_column("orders", "warranty_months")
    op.drop_column("orders", "snag_photo_key")
    op.drop_column("orders", "snag_note")
    op.drop_column("orders", "qc_notes")
    op.drop_column("orders", "qc_media_key")
    op.drop_column("orders", "escrow_status")
