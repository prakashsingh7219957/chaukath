"""per_model_wallets

Revision ID: e1b2c3d4f5a6
Revises: d9a3b4c5e6f7
Create Date: 2026-12-27 11:38:00.000000
"""

from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa


revision: str = "e1b2c3d4f5a6"
down_revision: Union[str, None] = "d9a3b4c5e6f7"
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    op.add_column(
        "subscriptions",
        sa.Column(
            "model_tier_key",
            sa.String(length=40),
            nullable=False,
            server_default="standard",
        ),
    )
    op.create_index(
        "ix_subscriptions_model_tier_key",
        "subscriptions",
        ["model_tier_key"],
        unique=False,
    )

    op.create_table(
        "model_credit_wallets",
        sa.Column("user_id", sa.UUID(), nullable=False),
        sa.Column("model_tier_key", sa.String(length=40), nullable=False),
        sa.Column("free_credits", sa.Integer(), nullable=False, server_default="0"),
        sa.Column("paid_credits", sa.Integer(), nullable=False, server_default="0"),
        sa.Column("id", sa.UUID(), nullable=False),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("updated_at", sa.DateTime(timezone=True), nullable=False),
        sa.ForeignKeyConstraint(["user_id"], ["users.id"], ondelete="CASCADE"),
        sa.PrimaryKeyConstraint("id"),
        sa.UniqueConstraint("user_id", "model_tier_key", name="uq_wallet_user_model_tier"),
    )
    op.create_index(
        "ix_model_credit_wallets_user_id",
        "model_credit_wallets",
        ["user_id"],
        unique=False,
    )
    op.create_index(
        "ix_model_credit_wallets_model_tier_key",
        "model_credit_wallets",
        ["model_tier_key"],
        unique=False,
    )


def downgrade() -> None:
    op.drop_index("ix_model_credit_wallets_model_tier_key", table_name="model_credit_wallets")
    op.drop_index("ix_model_credit_wallets_user_id", table_name="model_credit_wallets")
    op.drop_table("model_credit_wallets")

    op.drop_index("ix_subscriptions_model_tier_key", table_name="subscriptions")
    op.drop_column("subscriptions", "model_tier_key")
