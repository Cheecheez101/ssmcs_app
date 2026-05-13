from __future__ import annotations

from sqlalchemy import (
    Column,
    JSON,
    BigInteger,
    Boolean,
    CheckConstraint,
    DateTime,
    ForeignKeyConstraint,
    Index,
    Integer,
    MetaData,
    Numeric,
    PrimaryKeyConstraint,
    String,
    Table,
    Text,
    UniqueConstraint,
    func,
)

metadata = MetaData()

shops = Table(
    "shops",
    metadata,
    # shop_id is externally generated/assigned in auth flows.
    # Keeping it as natural PK avoids introducing ID translation layers.
    Column("shop_id", String(length=64), primary_key=True),
    Column("name", String(length=255), nullable=False),
    Column("created_at", DateTime(timezone=True), nullable=False, server_default=func.now()),
)

inventory_items = Table(
    "inventory_items",
    metadata,
    Column("shop_id", String(length=64), nullable=False),
    Column("item_id", String(length=128), nullable=False),
    Column("category", String(length=128), nullable=False),
    Column("name", String(length=255), nullable=False),
    Column("unit", String(length=32), nullable=False),
    Column("price", Numeric(12, 2), nullable=False),
    Column("quantity", Integer, nullable=False),
    Column("is_favorite", Boolean, nullable=False, server_default="false"),
    Column("vat_rate", Numeric(6, 2), nullable=False, server_default="16"),
    Column("barcode", String(length=128), nullable=True),
    Column("updated_at", DateTime(timezone=True), nullable=False, server_default=func.now(), onupdate=func.now()),
    PrimaryKeyConstraint("shop_id", "item_id", name="pk_inventory_items"),
)

Index("ix_inventory_items_shop_name", inventory_items.c.shop_id, inventory_items.c.name)
Index("ix_inventory_items_shop_category", inventory_items.c.shop_id, inventory_items.c.category)
Index("ix_inventory_items_shop_barcode", inventory_items.c.shop_id, inventory_items.c.barcode)

inventory_activities = Table(
    "inventory_activities",
    metadata,
    Column("id", BigInteger, primary_key=True, autoincrement=True),
    Column("shop_id", String(length=64), nullable=False),
    Column("title", String(length=255), nullable=False),
    Column("subtitle", String(length=255), nullable=False),
    Column("created_at", DateTime(timezone=True), nullable=False, server_default=func.now()),
)

Index("ix_inventory_activities_shop_created", inventory_activities.c.shop_id, inventory_activities.c.created_at)

credit_customers = Table(
    "credit_customers",
    metadata,
    Column("shop_id", String(length=64), nullable=False),
    Column("customer_id", String(length=128), nullable=False),
    Column("name", String(length=255), nullable=False),
    Column("phone", String(length=64), nullable=False),
    Column("credit_limit", Numeric(14, 2), nullable=False),
    Column("credit_used", Numeric(14, 2), nullable=False, server_default="0"),
    Column("overdue", Boolean, nullable=False, server_default="false"),
    Column("updated_at", DateTime(timezone=True), nullable=False, server_default=func.now(), onupdate=func.now()),
    PrimaryKeyConstraint("shop_id", "customer_id", name="pk_credit_customers"),
)

Index("ix_credit_customers_shop_name", credit_customers.c.shop_id, credit_customers.c.name)

credit_transactions = Table(
    "credit_transactions",
    metadata,
    Column("id", BigInteger, primary_key=True, autoincrement=True),
    Column("shop_id", String(length=64), nullable=False),
    Column("sale_id", String(length=128), nullable=False),
    Column("customer_id", String(length=128), nullable=False),
    Column("amount", Numeric(14, 2), nullable=False),
    Column("idempotency_key", String(length=128), nullable=False),
    Column("kind", String(length=32), nullable=False),
    Column("created_at", DateTime(timezone=True), nullable=False, server_default=func.now()),
    UniqueConstraint("shop_id", "idempotency_key", name="uq_credit_tx_shop_idempotency"),
    ForeignKeyConstraint(
        ["shop_id", "customer_id"],
        ["credit_customers.shop_id", "credit_customers.customer_id"],
        name="fk_credit_tx_customer",
        ondelete="CASCADE",
    ),
)

Index("ix_credit_tx_shop_customer_created", credit_transactions.c.shop_id, credit_transactions.c.customer_id, credit_transactions.c.created_at)

sales = Table(
    "sales",
    metadata,
    Column("sale_id", String(length=128), primary_key=True),
    Column("shop_id", String(length=64), nullable=False),
    Column("customer_id", String(length=128), nullable=True),
    Column("payment_method", String(length=32), nullable=False),
    Column("total", Numeric(14, 2), nullable=False),
    Column("idempotency_key", String(length=128), nullable=False),
    Column("created_at", DateTime(timezone=True), nullable=False),
    Column("kra_invoice_number", String(length=100), nullable=True),
    Column("kra_submitted_at", DateTime(timezone=True), nullable=True),
    UniqueConstraint("shop_id", "idempotency_key", name="uq_sales_shop_idempotency"),
)

Index("ix_sales_shop_created", sales.c.shop_id, sales.c.created_at)

sale_lines = Table(
    "sale_lines",
    metadata,
    Column("id", BigInteger, primary_key=True, autoincrement=True),
    Column("sale_id", String(length=128), nullable=False),
    Column("shop_id", String(length=64), nullable=False),
    Column("sku", String(length=128), nullable=False),
    Column("quantity", Integer, nullable=False),
    Column("unit_price", Numeric(14, 2), nullable=False),
    ForeignKeyConstraint(["sale_id"], ["sales.sale_id"], name="fk_sale_lines_sale", ondelete="CASCADE"),
    CheckConstraint("quantity > 0", name="ck_sale_lines_quantity_positive"),
)

Index("ix_sale_lines_shop_sku", sale_lines.c.shop_id, sale_lines.c.sku)

sales_outbox = Table(
    "sales_outbox",
    metadata,
    Column("event_id", String(length=128), primary_key=True),
    Column("shop_id", String(length=64), nullable=False),
    Column("sale_id", String(length=128), nullable=False),
    Column("payload_json", JSON, nullable=False),
    Column("status", String(length=16), nullable=False, server_default="pending"),
    Column("attempt_count", Integer, nullable=False, server_default="0"),
    Column("last_attempted_at", DateTime(timezone=True), nullable=True),
    Column("created_at", DateTime(timezone=True), nullable=False, server_default=func.now()),
    Column("available_at", DateTime(timezone=True), nullable=False, server_default=func.now()),
    Column("error_detail", Text, nullable=True),
    ForeignKeyConstraint(["sale_id"], ["sales.sale_id"], name="fk_sales_outbox_sale", ondelete="CASCADE"),
)

Index("ix_sales_outbox_ready", sales_outbox.c.status, sales_outbox.c.available_at, sales_outbox.c.created_at)

invoice_sequences = Table(
    "invoice_sequences",
    metadata,
    Column("shop_id", String(length=64), primary_key=True),
    Column("last_value", Integer, nullable=False, server_default="0"),
    Column("updated_at", DateTime(timezone=True), nullable=False, server_default=func.now(), onupdate=func.now()),
)

auth_users = Table(
    "auth_users",
    metadata,
    Column("user_id", String(length=64), primary_key=True),
    Column("name", String(length=255), nullable=False),
    Column("phone", String(length=255), nullable=False),
    Column("email", String(length=255), nullable=False),
    Column("password", String(length=255), nullable=False),
    Column("shop_id", String(length=64), nullable=False),
    Column("role", String(length=32), nullable=False),
    Column("subject", String(length=64), nullable=False),
    Column("is_shop_admin", Boolean, nullable=False, server_default="false"),
    Column("is_active", Boolean, nullable=False, server_default="true"),
    Column("last_login_at", DateTime(timezone=True), nullable=True),
    Column("last_activity_at", DateTime(timezone=True), nullable=True),
    UniqueConstraint("phone", name="uq_auth_users_phone"),
    UniqueConstraint("email", name="uq_auth_users_email"),
)

Index("ix_auth_users_shop", auth_users.c.shop_id)

user_logs = Table(
    "user_logs",
    metadata,
    Column("id", BigInteger, primary_key=True, autoincrement=True),
    Column("log_ref", String(length=64), nullable=False, unique=True),
    Column("user_id", String(length=64), nullable=False),
    Column("actor_user_id", String(length=64), nullable=False),
    Column("action", String(length=64), nullable=False),
    Column("details", Text, nullable=False),
    Column("timestamp", DateTime(timezone=True), nullable=False, server_default=func.now()),
)

Index("ix_user_logs_user_time", user_logs.c.user_id, user_logs.c.timestamp)
