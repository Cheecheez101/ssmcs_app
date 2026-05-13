from __future__ import annotations

import asyncio
import os

import asyncpg


def _normalized_dsn(raw_dsn: str) -> str:
    if raw_dsn.startswith("postgresql+asyncpg://"):
        return raw_dsn.replace("postgresql+asyncpg://", "postgresql://", 1)
    return raw_dsn


SCHEMA_SQL: tuple[str, ...] = (
    """
    CREATE TABLE IF NOT EXISTS shops (
        shop_id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
        updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
    );
    """,
    """
    CREATE TABLE IF NOT EXISTS auth_users (
        user_id TEXT PRIMARY KEY,
        shop_id TEXT NOT NULL,
        name TEXT NOT NULL,
        phone TEXT NOT NULL,
        email TEXT NOT NULL,
        password_hash TEXT NOT NULL,
        role TEXT NOT NULL,
        is_shop_admin BOOLEAN NOT NULL DEFAULT FALSE,
        is_active BOOLEAN NOT NULL DEFAULT TRUE,
        last_login_at TIMESTAMPTZ NULL,
        last_activity_at TIMESTAMPTZ NULL,
        created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
        updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
        CONSTRAINT uq_auth_users_phone UNIQUE (phone),
        CONSTRAINT uq_auth_users_email UNIQUE (email)
    );
    """,
    """
    CREATE TABLE IF NOT EXISTS user_logs (
        id BIGSERIAL PRIMARY KEY,
        user_id TEXT NOT NULL,
        actor_user_id TEXT NOT NULL,
        action TEXT NOT NULL,
        details TEXT NOT NULL,
        created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
    );
    """,
    """
    CREATE TABLE IF NOT EXISTS inventory_items (
        item_id TEXT PRIMARY KEY,
        shop_id TEXT NOT NULL,
        category TEXT NOT NULL,
        name TEXT NOT NULL,
        unit TEXT NOT NULL,
        price NUMERIC(12, 2) NOT NULL,
        quantity INTEGER NOT NULL DEFAULT 0,
        is_favorite BOOLEAN NOT NULL DEFAULT FALSE,
        vat_rate NUMERIC(5, 2) NOT NULL DEFAULT 16.00,
        barcode TEXT NULL,
        created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
        updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
    );
    """,
    """
    CREATE TABLE IF NOT EXISTS credit_customers (
        customer_id TEXT PRIMARY KEY,
        shop_id TEXT NOT NULL,
        name TEXT NOT NULL,
        phone TEXT NOT NULL,
        credit_limit NUMERIC(12, 2) NOT NULL DEFAULT 0,
        credit_used NUMERIC(12, 2) NOT NULL DEFAULT 0,
        overdue BOOLEAN NOT NULL DEFAULT FALSE,
        created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
        updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
    );
    """,
    """
    CREATE TABLE IF NOT EXISTS credit_transactions (
        tx_id TEXT PRIMARY KEY,
        customer_id TEXT NOT NULL,
        shop_id TEXT NOT NULL,
        amount NUMERIC(12, 2) NOT NULL,
        kind TEXT NOT NULL,
        idempotency_key TEXT NOT NULL,
        created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
    );
    """,
    """
    CREATE TABLE IF NOT EXISTS sales (
        sale_id TEXT PRIMARY KEY,
        shop_id TEXT NOT NULL,
        customer_id TEXT NULL,
        payment_method TEXT NOT NULL,
        total NUMERIC(12, 2) NOT NULL,
        idempotency_key TEXT NOT NULL,
        created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
        kra_invoice_number TEXT NULL,
        kra_submitted_at TIMESTAMPTZ NULL
    );
    """,
    """
    CREATE TABLE IF NOT EXISTS sale_line_items (
        id BIGSERIAL PRIMARY KEY,
        sale_id TEXT NOT NULL,
        sku TEXT NOT NULL,
        quantity INTEGER NOT NULL,
        unit_price NUMERIC(12, 2) NOT NULL
    );
    """,
    """
    CREATE TABLE IF NOT EXISTS sync_idempotency_keys (
        id BIGSERIAL PRIMARY KEY,
        shop_id TEXT NOT NULL,
        idempotency_key TEXT NOT NULL,
        client_record_id TEXT NOT NULL,
        server_sale_id TEXT NOT NULL,
        invoice_number TEXT NOT NULL,
        server_timestamp TIMESTAMPTZ NOT NULL,
        version INTEGER NOT NULL,
        CONSTRAINT uq_sync_shop_idempotency UNIQUE (shop_id, idempotency_key),
        CONSTRAINT uq_sync_shop_client_record UNIQUE (shop_id, client_record_id)
    );
    """,
    """
    CREATE INDEX IF NOT EXISTS ix_sync_idempotency_shop_timestamp
    ON sync_idempotency_keys (shop_id, server_timestamp);
    """,
    """
    CREATE TABLE IF NOT EXISTS sync_conflicts (
        id BIGSERIAL PRIMARY KEY,
        shop_id TEXT NOT NULL,
        client_record_id TEXT NOT NULL,
        reason TEXT NOT NULL,
        payload_json TEXT NOT NULL,
        created_at TIMESTAMPTZ NOT NULL
    );
    """,
    """
    CREATE INDEX IF NOT EXISTS ix_sync_conflicts_shop_created
    ON sync_conflicts (shop_id, created_at);
    """,
    """
    CREATE TABLE IF NOT EXISTS sync_dead_letter (
        id BIGSERIAL PRIMARY KEY,
        shop_id TEXT NOT NULL,
        client_record_id TEXT NOT NULL,
        error_reason TEXT NOT NULL,
        payload_json TEXT NOT NULL,
        retry_count INTEGER NOT NULL DEFAULT 0,
        created_at TIMESTAMPTZ NOT NULL,
        last_attempted_at TIMESTAMPTZ NOT NULL
    );
    """,
    """
    CREATE INDEX IF NOT EXISTS ix_sync_dead_letter_shop_created
    ON sync_dead_letter (shop_id, created_at);
    """,
)


async def main() -> None:
    raw_dsn = os.getenv("DATABASE_URL", "")
    if not raw_dsn:
        raise RuntimeError("DATABASE_URL is not set")
    dsn = _normalized_dsn(raw_dsn)
    if not dsn.startswith("postgresql://"):
        raise RuntimeError("DATABASE_URL must target PostgreSQL")

    conn = await asyncpg.connect(dsn=dsn)
    try:
        for statement in SCHEMA_SQL:
            await conn.execute(statement)
        print("PostgreSQL schema bootstrap complete.")
    finally:
        await conn.close()


if __name__ == "__main__":
    asyncio.run(main())
