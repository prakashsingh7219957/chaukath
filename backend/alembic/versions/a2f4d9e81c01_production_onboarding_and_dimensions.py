"""production_onboarding_and_dimensions

Revision ID: a2f4d9e81c01
Revises: 1de3669b13e2
Create Date: 2026-12-26 13:32:00.000000
"""

from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa


revision: str = "a2f4d9e81c01"
down_revision: Union[str, None] = "1de3669b13e2"
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    # Conversation persistent room context
    op.add_column("conversations", sa.Column("room_context_json", sa.JSON(), nullable=True))

    # Design ownership, source photo anchoring & room dimensions snapshot
    op.add_column("designs", sa.Column("user_id", sa.UUID(), nullable=True))
    op.add_column("designs", sa.Column("conversation_id", sa.UUID(), nullable=True))
    op.add_column("designs", sa.Column("room_type", sa.String(length=80), nullable=True))
    op.add_column("designs", sa.Column("source_storage_key", sa.String(length=512), nullable=True))
    op.add_column("designs", sa.Column("room_context_json", sa.JSON(), nullable=True))
    op.create_index("ix_designs_user_id", "designs", ["user_id"], unique=False)
    op.create_index("ix_designs_conversation_id", "designs", ["conversation_id"], unique=False)
    op.create_foreign_key(
        "fk_designs_user_id", "designs", "users", ["user_id"], ["id"], ondelete="CASCADE"
    )
    op.create_foreign_key(
        "fk_designs_conversation_id",
        "designs",
        "conversations",
        ["conversation_id"],
        ["id"],
        ondelete="SET NULL",
    )

    # Seller / provider onboarding metadata
    op.add_column("sellers", sa.Column("owner_user_id", sa.UUID(), nullable=True))
    op.add_column(
        "sellers",
        sa.Column("provider_type", sa.String(length=80), nullable=False, server_default="Furniture"),
    )
    op.add_column("sellers", sa.Column("phone", sa.String(length=32), nullable=True))
    op.add_column("sellers", sa.Column("address", sa.String(length=255), nullable=True))
    op.add_column("sellers", sa.Column("gst_number", sa.String(length=32), nullable=True))
    op.add_column("sellers", sa.Column("service_areas_json", sa.JSON(), nullable=True))
    op.add_column("sellers", sa.Column("description", sa.Text(), nullable=True))
    op.add_column(
        "sellers",
        sa.Column(
            "onboarding_status",
            sa.String(length=40),
            nullable=False,
            server_default="pending_review",
        ),
    )
    op.create_index("ix_sellers_owner_user_id", "sellers", ["owner_user_id"], unique=False)
    op.create_index("ix_sellers_provider_type", "sellers", ["provider_type"], unique=False)
    op.create_index("ix_sellers_onboarding_status", "sellers", ["onboarding_status"], unique=False)
    op.create_foreign_key(
        "fk_sellers_owner_user_id", "sellers", "users", ["owner_user_id"], ["id"], ondelete="SET NULL"
    )

    # Product structured dimensions, paint coverage, brand & active flag
    op.add_column("products", sa.Column("brand", sa.String(length=120), nullable=True))
    op.add_column("products", sa.Column("sku", sa.String(length=80), nullable=True))
    op.add_column(
        "products",
        sa.Column("unit_label", sa.String(length=40), nullable=False, server_default="piece"),
    )
    op.add_column("products", sa.Column("width_cm", sa.Float(), nullable=True))
    op.add_column("products", sa.Column("depth_cm", sa.Float(), nullable=True))
    op.add_column("products", sa.Column("height_cm", sa.Float(), nullable=True))
    op.add_column("products", sa.Column("coverage_sqft", sa.Float(), nullable=True))
    op.add_column("products", sa.Column("color_finish", sa.String(length=120), nullable=True))
    op.add_column(
        "products",
        sa.Column("is_active", sa.Boolean(), nullable=False, server_default=sa.text("true")),
    )

    # Professional onboarding ownership & status
    op.add_column("professionals", sa.Column("owner_user_id", sa.UUID(), nullable=True))
    op.add_column("professionals", sa.Column("phone", sa.String(length=32), nullable=True))
    op.add_column(
        "professionals",
        sa.Column(
            "onboarding_status",
            sa.String(length=40),
            nullable=False,
            server_default="pending_review",
        ),
    )
    op.create_index("ix_professionals_owner_user_id", "professionals", ["owner_user_id"], unique=False)
    op.create_index(
        "ix_professionals_onboarding_status", "professionals", ["onboarding_status"], unique=False
    )
    op.create_foreign_key(
        "fk_professionals_owner_user_id",
        "professionals",
        "users",
        ["owner_user_id"],
        ["id"],
        ondelete="SET NULL",
    )


def downgrade() -> None:
    op.drop_constraint("fk_professionals_owner_user_id", "professionals", type_="foreignkey")
    op.drop_index("ix_professionals_onboarding_status", table_name="professionals")
    op.drop_index("ix_professionals_owner_user_id", table_name="professionals")
    op.drop_column("professionals", "onboarding_status")
    op.drop_column("professionals", "phone")
    op.drop_column("professionals", "owner_user_id")

    op.drop_column("products", "is_active")
    op.drop_column("products", "color_finish")
    op.drop_column("products", "coverage_sqft")
    op.drop_column("products", "height_cm")
    op.drop_column("products", "depth_cm")
    op.drop_column("products", "width_cm")
    op.drop_column("products", "unit_label")
    op.drop_column("products", "sku")
    op.drop_column("products", "brand")

    op.drop_constraint("fk_sellers_owner_user_id", "sellers", type_="foreignkey")
    op.drop_index("ix_sellers_onboarding_status", table_name="sellers")
    op.drop_index("ix_sellers_provider_type", table_name="sellers")
    op.drop_index("ix_sellers_owner_user_id", table_name="sellers")
    op.drop_column("sellers", "onboarding_status")
    op.drop_column("sellers", "description")
    op.drop_column("sellers", "service_areas_json")
    op.drop_column("sellers", "gst_number")
    op.drop_column("sellers", "address")
    op.drop_column("sellers", "phone")
    op.drop_column("sellers", "provider_type")
    op.drop_column("sellers", "owner_user_id")

    op.drop_constraint("fk_designs_conversation_id", "designs", type_="foreignkey")
    op.drop_constraint("fk_designs_user_id", "designs", type_="foreignkey")
    op.drop_index("ix_designs_conversation_id", table_name="designs")
    op.drop_index("ix_designs_user_id", table_name="designs")
    op.drop_column("designs", "room_context_json")
    op.drop_column("designs", "source_storage_key")
    op.drop_column("designs", "room_type")
    op.drop_column("designs", "conversation_id")
    op.drop_column("designs", "user_id")

    op.drop_column("conversations", "room_context_json")
