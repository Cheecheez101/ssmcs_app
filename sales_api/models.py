from __future__ import annotations

from dataclasses import dataclass, field
from datetime import UTC, datetime, timedelta
from threading import Lock
from typing import Any

from sqlalchemy import and_, delete, desc, func, insert, select, text, update
from sqlalchemy.dialects.postgresql import insert as pg_insert

from db.schema import invoice_sequences, sale_lines, sales, sales_outbox
from db.session import get_session


@dataclass
class SaleRecord:
    sale_id: str
    shop_id: str
    customer_id: str | None
    payment_method: str
    total: float
    line_items: list[tuple[str, int, float]]
    idempotency_key: str
    created_at: datetime
    kra_invoice_number: str | None = None
    kra_submitted_at: datetime | None = None


@dataclass
class OutboxEvent:
    event_id: str
    shop_id: str
    sale_id: str
    payload_json: dict[str, Any]
    status: str = "pending"  # pending | sending | sent | failed | dead
    attempt_count: int = 0
    last_attempted_at: datetime | None = None
    created_at: datetime = field(default_factory=lambda: datetime.now(UTC))
    available_at: datetime = field(default_factory=lambda: datetime.now(UTC))
    error_detail: str | None = None


class SalesRepository:
    def __init__(self) -> None:
        self._lock = Lock()

    @staticmethod
    def _load_line_items(sale_id: str, shop_id: str) -> list[tuple[str, int, float]]:
        with get_session() as session:
            rows = session.execute(
                select(sale_lines.c.sku, sale_lines.c.quantity, sale_lines.c.unit_price)
                .where(and_(sale_lines.c.sale_id == sale_id, sale_lines.c.shop_id == shop_id))
                .order_by(sale_lines.c.id.asc())
            ).all()
            return [(str(r[0]), int(r[1]), float(r[2])) for r in rows]

    @classmethod
    def _to_sale_record(cls, row: Any) -> SaleRecord:
        return SaleRecord(
            sale_id=row.sale_id,
            shop_id=row.shop_id,
            customer_id=row.customer_id,
            payment_method=row.payment_method,
            total=float(row.total),
            line_items=cls._load_line_items(row.sale_id, row.shop_id),
            idempotency_key=row.idempotency_key,
            created_at=row.created_at,
            kra_invoice_number=row.kra_invoice_number,
            kra_submitted_at=row.kra_submitted_at,
        )

    @staticmethod
    def _to_outbox_event(row: Any) -> OutboxEvent:
        payload = row.payload_json if isinstance(row.payload_json, dict) else {}
        return OutboxEvent(
            event_id=row.event_id,
            shop_id=row.shop_id,
            sale_id=row.sale_id,
            payload_json=payload,
            status=row.status,
            attempt_count=int(row.attempt_count),
            last_attempted_at=row.last_attempted_at,
            created_at=row.created_at,
            available_at=row.available_at,
            error_detail=row.error_detail,
        )

    def get_by_idempotency(self, shop_id: str, idempotency_key: str) -> SaleRecord | None:
        with get_session() as session:
            row = session.execute(
                select(sales).where(and_(sales.c.shop_id == shop_id, sales.c.idempotency_key == idempotency_key))
            ).first()
            if row is None:
                return None
            return self._to_sale_record(row)

    def create_sale_and_outbox(self, sale: SaleRecord, event: OutboxEvent) -> None:
        with self._lock, get_session() as session, session.begin():
            session.execute(
                insert(sales).values(
                    sale_id=sale.sale_id,
                    shop_id=sale.shop_id,
                    customer_id=sale.customer_id,
                    payment_method=sale.payment_method,
                    total=sale.total,
                    idempotency_key=sale.idempotency_key,
                    created_at=sale.created_at,
                    kra_invoice_number=sale.kra_invoice_number,
                    kra_submitted_at=sale.kra_submitted_at,
                )
            )
            for sku, quantity, unit_price in sale.line_items:
                session.execute(
                    insert(sale_lines).values(
                        sale_id=sale.sale_id,
                        shop_id=sale.shop_id,
                        sku=sku,
                        quantity=quantity,
                        unit_price=unit_price,
                    )
                )
            session.execute(
                insert(sales_outbox).values(
                    event_id=event.event_id,
                    shop_id=event.shop_id,
                    sale_id=event.sale_id,
                    payload_json=event.payload_json,
                    status=event.status,
                    attempt_count=event.attempt_count,
                    last_attempted_at=event.last_attempted_at,
                    created_at=event.created_at,
                    available_at=event.available_at,
                    error_detail=event.error_detail,
                )
            )

    def rollback_sale_and_outbox(self, shop_id: str, idempotency_key: str, sale_id: str, event_id: str) -> None:
        with self._lock, get_session() as session, session.begin():
            session.execute(delete(sales_outbox).where(sales_outbox.c.event_id == event_id))
            session.execute(
                delete(sales).where(
                    and_(sales.c.sale_id == sale_id, sales.c.shop_id == shop_id, sales.c.idempotency_key == idempotency_key)
                )
            )

    def get_sale(self, sale_id: str) -> SaleRecord | None:
        with get_session() as session:
            row = session.execute(select(sales).where(sales.c.sale_id == sale_id)).first()
            if row is None:
                return None
            return self._to_sale_record(row)

    def count_sales(self) -> int:
        with get_session() as session:
            value = session.execute(select(func.count()).select_from(sales)).scalar_one()
            return int(value)

    def list_sales(self, shop_id: str) -> list[SaleRecord]:
        with get_session() as session:
            rows = session.execute(
                select(sales).where(sales.c.shop_id == shop_id).order_by(desc(sales.c.created_at))
            ).all()
            return [self._to_sale_record(row) for row in rows]

    def list_sales_since(self, shop_id: str, since: datetime) -> list[SaleRecord]:
        with get_session() as session:
            rows = session.execute(
                select(sales)
                .where(and_(sales.c.shop_id == shop_id, sales.c.created_at >= since))
                .order_by(sales.c.created_at.asc())
            ).all()
            return [self._to_sale_record(row) for row in rows]

    def count_outbox(self) -> int:
        with get_session() as session:
            value = session.execute(select(func.count()).select_from(sales_outbox)).scalar_one()
            return int(value)

    def reset(self) -> None:
        with self._lock, get_session() as session, session.begin():
            session.execute(delete(sales_outbox))
            session.execute(delete(sale_lines))
            session.execute(delete(sales))
            session.execute(delete(invoice_sequences))

    def list_outbox_pending(self) -> list[OutboxEvent]:
        now = datetime.now(UTC)
        with get_session() as session:
            rows = session.execute(
                select(sales_outbox)
                .where(and_(sales_outbox.c.status == "pending", sales_outbox.c.available_at <= now))
                .order_by(sales_outbox.c.created_at.asc())
            ).all()
            return [self._to_outbox_event(row) for row in rows]

    def claim_pending_outbox(self, batch_size: int, now: datetime | None = None) -> list[OutboxEvent]:
        claim_time = now or datetime.now(UTC)
        with self._lock, get_session() as session, session.begin():
            rows = session.execute(
                text(
                    """
                    SELECT event_id, shop_id, sale_id, payload_json, status, attempt_count,
                           last_attempted_at, created_at, available_at, error_detail
                    FROM sales_outbox
                    WHERE status = 'pending' AND available_at <= :claim_time
                    ORDER BY created_at ASC
                    FOR UPDATE SKIP LOCKED
                    LIMIT :batch_size
                    """
                ),
                {"claim_time": claim_time, "batch_size": batch_size},
            ).mappings().all()
            claimed: list[OutboxEvent] = []
            for row in rows:
                session.execute(
                    update(sales_outbox)
                    .where(sales_outbox.c.event_id == row["event_id"])
                    .values(
                        status="sending",
                        attempt_count=int(row["attempt_count"]) + 1,
                        last_attempted_at=claim_time,
                    )
                )
                claimed.append(
                    OutboxEvent(
                        event_id=row["event_id"],
                        shop_id=row["shop_id"],
                        sale_id=row["sale_id"],
                        payload_json=row["payload_json"] or {},
                        status="sending",
                        attempt_count=int(row["attempt_count"]) + 1,
                        last_attempted_at=claim_time,
                        created_at=row["created_at"],
                        available_at=row["available_at"],
                        error_detail=row["error_detail"],
                    )
                )
            return claimed

    def mark_outbox_sent(self, event_id: str) -> None:
        with get_session() as session, session.begin():
            session.execute(
                update(sales_outbox).where(sales_outbox.c.event_id == event_id).values(status="sent", error_detail=None)
            )

    def mark_outbox_pending_with_backoff(
        self,
        event_id: str,
        *,
        error: str,
        backoff_seconds: int,
        now: datetime | None = None,
    ) -> None:
        retry_at = (now or datetime.now(UTC)) + timedelta(seconds=backoff_seconds)
        with get_session() as session, session.begin():
            session.execute(
                update(sales_outbox)
                .where(sales_outbox.c.event_id == event_id)
                .values(status="pending", error_detail=error, available_at=retry_at)
            )

    def mark_outbox_dead(self, event_id: str, *, error: str) -> None:
        with get_session() as session, session.begin():
            session.execute(
                update(sales_outbox).where(sales_outbox.c.event_id == event_id).values(status="dead", error_detail=error)
            )

    def mark_outbox_dead_letter(self, event_id: str, error: str) -> None:
        self.mark_outbox_dead(event_id, error=error)

    def get_outbox(self, event_id: str) -> OutboxEvent | None:
        with get_session() as session:
            row = session.execute(select(sales_outbox).where(sales_outbox.c.event_id == event_id)).first()
            if row is None:
                return None
            return self._to_outbox_event(row)

    def list_outbox_by_status(self, status: str) -> list[OutboxEvent]:
        with get_session() as session:
            rows = session.execute(
                select(sales_outbox).where(sales_outbox.c.status == status).order_by(sales_outbox.c.created_at.asc())
            ).all()
            return [self._to_outbox_event(row) for row in rows]

    def mark_sale_kra_submitted(self, sale_id: str, kra_invoice_number: str, submitted_at: datetime) -> None:
        with get_session() as session, session.begin():
            session.execute(
                update(sales)
                .where(sales.c.sale_id == sale_id)
                .values(kra_invoice_number=kra_invoice_number, kra_submitted_at=submitted_at)
            )

    def next_invoice_sequence(self, shop_id: str) -> int:
        with self._lock, get_session() as session, session.begin():
            upsert = (
                pg_insert(invoice_sequences)
                .values(shop_id=shop_id, last_value=1)
                .on_conflict_do_update(
                    index_elements=[invoice_sequences.c.shop_id],
                    set_={"last_value": invoice_sequences.c.last_value + 1},
                )
                .returning(invoice_sequences.c.last_value)
            )
            next_value = session.execute(upsert).scalar_one()
            return int(next_value)

    @staticmethod
    def now_utc() -> datetime:
        return datetime.now(UTC)
