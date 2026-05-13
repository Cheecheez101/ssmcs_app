"""add sync tables

Revision ID: add_sync_tables
Revises:
Create Date: 2026-05-07
"""

from alembic import op
import sqlalchemy as sa


revision = "add_sync_tables"
down_revision = None
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.create_table(
        "sync_idempotency_keys",
        sa.Column("id", sa.BigInteger(), primary_key=True, autoincrement=True),
        sa.Column("shop_id", sa.String(length=64), nullable=False),
        sa.Column("idempotency_key", sa.String(length=128), nullable=False),
        sa.Column("client_record_id", sa.String(length=64), nullable=False),
        sa.Column("server_sale_id", sa.String(length=64), nullable=False),
        sa.Column("invoice_number", sa.String(length=64), nullable=False),
        sa.Column("server_timestamp", sa.DateTime(timezone=True), nullable=False),
        sa.Column("version", sa.Integer(), nullable=False),
        sa.UniqueConstraint("shop_id", "idempotency_key", name="uq_sync_shop_idempotency"),
        sa.UniqueConstraint("shop_id", "client_record_id", name="uq_sync_shop_client_record"),
    )
    op.create_index(
        "ix_sync_idempotency_shop_timestamp",
        "sync_idempotency_keys",
        ["shop_id", "server_timestamp"],
        unique=False,
    )

    op.create_table(
        "sync_conflicts",
        sa.Column("id", sa.BigInteger(), primary_key=True, autoincrement=True),
        sa.Column("shop_id", sa.String(length=64), nullable=False),
        sa.Column("client_record_id", sa.String(length=64), nullable=False),
        sa.Column("reason", sa.String(length=255), nullable=False),
        sa.Column("payload_json", sa.Text(), nullable=False),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
    )
    op.create_index("ix_sync_conflicts_shop_created", "sync_conflicts", ["shop_id", "created_at"], unique=False)

    op.create_table(
        "sync_dead_letter",
        sa.Column("id", sa.BigInteger(), primary_key=True, autoincrement=True),
        sa.Column("shop_id", sa.String(length=64), nullable=False),
        sa.Column("client_record_id", sa.String(length=64), nullable=False),
        sa.Column("error_reason", sa.String(length=255), nullable=False),
        sa.Column("payload_json", sa.Text(), nullable=False),
        sa.Column("retry_count", sa.Integer(), nullable=False, server_default="0"),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("last_attempted_at", sa.DateTime(timezone=True), nullable=False),
    )
    op.create_index("ix_sync_dead_letter_shop_created", "sync_dead_letter", ["shop_id", "created_at"], unique=False)


def downgrade() -> None:
    op.drop_index("ix_sync_dead_letter_shop_created", table_name="sync_dead_letter")
    op.drop_table("sync_dead_letter")
    op.drop_index("ix_sync_conflicts_shop_created", table_name="sync_conflicts")
    op.drop_table("sync_conflicts")
    op.drop_index("ix_sync_idempotency_shop_timestamp", table_name="sync_idempotency_keys")
    op.drop_table("sync_idempotency_keys")
