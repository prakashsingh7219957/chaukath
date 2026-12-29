"""credits_and_subscriptions

Revision ID: d9a3b4c5e6f7
Revises: c8f1a2b3d4e5
Create Date: 2026-12-27 11:25:00.000000
"""

from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa


revision: str = "d9a3b4c5e6f7"
down_revision: Union[str, None] = "c8f1a2b3d4e5"
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    op.add_column(
        "users",
        sa.Column(
            "free_credits_balance",
            sa.Integer(),
            nullable=False,
            server_default="500",
        ),
    )
    op.add_column(
        "users",
        sa.Column(
            "paid_credits_balance",
            sa.Integer(),
            nullable=False,
            server_default="0",
        ),
    )
    op.add_column(
        "users",
        sa.Column(
            "subscription_tier",
            sa.String(length=40),
            nullable=False,
            server_default="free",
        ),
    )
    op.add_column(
        "users",
        sa.Column(
            "subscription_status",
            sa.String(length=40),
            nullable=False,
            server_default="active",
        ),
    )

    op.create_table(
        "subscriptions",
        sa.Column("user_id", sa.UUID(), nullable=False),
        sa.Column("plan_key", sa.String(length=60), nullable=False),
        sa.Column("plan_name", sa.String(length=120), nullable=False),
        sa.Column("amount_inr", sa.Numeric(precision=12, scale=2), nullable=False),
        sa.Column("credits_granted", sa.Integer(), nullable=False),
        sa.Column(
            "estimated_bedrock_budget_inr",
            sa.Numeric(precision=12, scale=2),
            nullable=False,
        ),
        sa.Column(
            "expected_margin_inr", sa.Numeric(precision=12, scale=2), nullable=False
        ),
        sa.Column("status", sa.String(length=40), nullable=False),
        sa.Column("payment_mode", sa.String(length=24), nullable=False),
        sa.Column("external_payment_id", sa.String(length=120), nullable=True),
        sa.Column("id", sa.UUID(), nullable=False),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("updated_at", sa.DateTime(timezone=True), nullable=False),
        sa.ForeignKeyConstraint(["user_id"], ["users.id"], ondelete="CASCADE"),
        sa.PrimaryKeyConstraint("id"),
    )
    op.create_index(
        "ix_subscriptions_user_id", "subscriptions", ["user_id"], unique=False
    )

    op.create_table(
        "credit_transactions",
        sa.Column("user_id", sa.UUID(), nullable=False),
        sa.Column("tx_type", sa.String(length=40), nullable=False),
        sa.Column("model_profile_key", sa.String(length=40), nullable=True),
        sa.Column("credits_delta", sa.Integer(), nullable=False),
        sa.Column("free_delta", sa.Integer(), nullable=False),
        sa.Column("paid_delta", sa.Integer(), nullable=False),
        sa.Column(
            "bedrock_cost_inr", sa.Numeric(precision=12, scale=4), nullable=False
        ),
        sa.Column("charged_inr", sa.Numeric(precision=12, scale=4), nullable=False),
        sa.Column(
            "markup_multiplier", sa.Numeric(precision=6, scale=3), nullable=False
        ),
        sa.Column("input_tokens", sa.Integer(), nullable=False),
        sa.Column("output_tokens", sa.Integer(), nullable=False),
        sa.Column("plan_key", sa.String(length=60), nullable=True),
        sa.Column("payment_mode", sa.String(length=24), nullable=True),
        sa.Column("note", sa.String(length=255), nullable=True),
        sa.Column("reference_id", sa.String(length=120), nullable=True),
        sa.Column("id", sa.UUID(), nullable=False),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("updated_at", sa.DateTime(timezone=True), nullable=False),
        sa.ForeignKeyConstraint(["user_id"], ["users.id"], ondelete="CASCADE"),
        sa.PrimaryKeyConstraint("id"),
    )
    op.create_index(
        "ix_credit_transactions_user_id",
        "credit_transactions",
        ["user_id"],
        unique=False,
    )
    op.create_index(
        "ix_credit_transactions_tx_type",
        "credit_transactions",
        ["tx_type"],
        unique=False,
    )


def downgrade() -> None:
    op.drop_index("ix_credit_transactions_tx_type", table_name="credit_transactions")
    op.drop_index("ix_credit_transactions_user_id", table_name="credit_transactions")
    op.drop_table("credit_transactions")

    op.drop_index("ix_subscriptions_user_id", table_name="subscriptions")
    op.drop_table("subscriptions")

    op.drop_column("users", "subscription_status")
    op.drop_column("users", "subscription_tier")
    op.drop_column("users", "paid_credits_balance")
    op.drop_column("users", "free_credits_balance")
