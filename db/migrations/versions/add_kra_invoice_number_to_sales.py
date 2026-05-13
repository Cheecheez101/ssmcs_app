"""add kra invoice metadata to sales

Revision ID: add_kra_invoice_number_to_sales
Revises: add_sync_tables
Create Date: 2026-05-07
"""

from alembic import op
import sqlalchemy as sa


revision = "add_kra_invoice_number_to_sales"
down_revision = "add_sync_tables"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.add_column("sales", sa.Column("kra_invoice_number", sa.String(length=100), nullable=True))
    op.add_column("sales", sa.Column("kra_submitted_at", sa.DateTime(timezone=True), nullable=True))


def downgrade() -> None:
    op.drop_column("sales", "kra_submitted_at")
    op.drop_column("sales", "kra_invoice_number")
