from __future__ import annotations

from dataclasses import dataclass
from datetime import UTC, datetime
from threading import Lock
from typing import Literal

from pydantic import BaseModel, Field

from sales_api.schemas import CreateSaleRequest, SaleLineItem
from sales_api.service import SalesService

AckStatus = Literal["accepted", "duplicate", "conflict", "rejected"]


class SyncSalePayload(BaseModel):
    client_record_id: str = Field(min_length=1)
    idempotency_key: str = Field(min_length=1)
    shop_id: str = Field(min_length=1)
    payment_method: Literal["cash", "credit"]
    timestamp: datetime
    items: list[SaleLineItem] = Field(min_length=1)
    customer_id: str | None = None
    version: int = Field(default=1, ge=1)
    stock_count: int | None = None


class SyncBatchRequest(BaseModel):
    records: list[SyncSalePayload] = Field(min_length=1, max_length=50)


class SyncAck(BaseModel):
    client_record_id: str
    status: AckStatus
    server_sale_id: str | None = None
    invoice_number: str | None = None
    server_timestamp: str | None = None
    version: int | None = None
    error: str | None = None


class SyncBatchResponse(BaseModel):
    records: list[SyncAck]


@dataclass
class CanonicalRecord:
    ack: SyncAck
    shop_id: str
    idempotency_key: str


class InMemoryIdempotencyStore:
    def __init__(self) -> None:
        self._store: dict[str, str] = {}
        self._lock = Lock()

    def get(self, key: str) -> str | None:
        with self._lock:
            return self._store.get(key)

    def set(self, key: str, value: str) -> None:
        with self._lock:
            self._store[key] = value

    def clear(self) -> None:
        with self._lock:
            self._store.clear()


class SyncService:
    def __init__(
        self,
        sales_service: SalesService,
        idempotency_store: InMemoryIdempotencyStore | None = None,
    ) -> None:
        self.sales_service = sales_service
        self.idempotency_store = idempotency_store or InMemoryIdempotencyStore()
        self._lock = Lock()
        self._by_idempotency: dict[tuple[str, str], CanonicalRecord] = {}
        self._by_client_record: dict[tuple[str, str], CanonicalRecord] = {}
        self._invoice_seq: dict[str, int] = {}
        self._accepted_writes: int = 0

    def reset(self) -> None:
        with self._lock:
            self._by_idempotency.clear()
            self._by_client_record.clear()
            self._invoice_seq.clear()
            self._accepted_writes = 0
            self.idempotency_store.clear()

    @property
    def accepted_writes(self) -> int:
        return self._accepted_writes

    def sync_batch(self, jwt_shop_id: str, records: list[SyncSalePayload]) -> list[SyncAck]:
        return [self._sync_one(jwt_shop_id=jwt_shop_id, record=record) for record in records]

    def _sync_one(self, jwt_shop_id: str, record: SyncSalePayload) -> SyncAck:
        with self._lock:
            if record.shop_id != jwt_shop_id:
                return SyncAck(
                    client_record_id=record.client_record_id,
                    status="rejected",
                    error="shop_id does not match authenticated tenant",
                )

            idempotency_key = (jwt_shop_id, record.idempotency_key)
            raw_acked = self.idempotency_store.get(self._store_key(*idempotency_key))
            existing_by_idem = self._by_idempotency.get(idempotency_key)
            if raw_acked and not existing_by_idem:
                existing_by_idem = CanonicalRecord(
                    ack=SyncAck.model_validate_json(raw_acked),
                    shop_id=jwt_shop_id,
                    idempotency_key=record.idempotency_key,
                )
                self._by_idempotency[idempotency_key] = existing_by_idem
            if existing_by_idem:
                ack = existing_by_idem.ack.model_copy(deep=True)
                ack.status = "duplicate"
                return ack

            client_key = (jwt_shop_id, record.client_record_id)
            existing_by_client = self._by_client_record.get(client_key)
            if existing_by_client and record.version <= (existing_by_client.ack.version or 0):
                return SyncAck(
                    client_record_id=record.client_record_id,
                    status="conflict",
                    server_sale_id=existing_by_client.ack.server_sale_id,
                    invoice_number=existing_by_client.ack.invoice_number,
                    server_timestamp=existing_by_client.ack.server_timestamp,
                    version=existing_by_client.ack.version,
                    error="version mismatch on already-mutated record",
                )

            sale_request = CreateSaleRequest(
                customer_id=record.customer_id,
                payment_method=record.payment_method,
                items=record.items,
            )
            try:
                sale_result = self.sales_service.create_sale(
                    shop_id=jwt_shop_id,
                    request=sale_request,
                    idempotency_key=record.idempotency_key,
                )
            except ValueError as exc:
                return SyncAck(
                    client_record_id=record.client_record_id,
                    status="rejected",
                    error=str(exc),
                )

            # Keep timestamps UTC and stable for server-canonical acks.
            server_ts = datetime.now(UTC).replace(microsecond=0).isoformat().replace("+00:00", "Z")
            invoice_number = self._next_invoice_number(jwt_shop_id)
            ack = SyncAck(
                client_record_id=record.client_record_id,
                status="accepted",
                server_sale_id=sale_result.sale_id,
                invoice_number=invoice_number,
                server_timestamp=server_ts,
                version=record.version + 1,
                error=None,
            )
            canonical = CanonicalRecord(
                ack=ack,
                shop_id=jwt_shop_id,
                idempotency_key=record.idempotency_key,
            )
            self._by_idempotency[idempotency_key] = canonical
            self._by_client_record[client_key] = canonical
            self.idempotency_store.set(self._store_key(*idempotency_key), ack.model_dump_json())
            self._accepted_writes += 1
            return ack

    def _next_invoice_number(self, shop_id: str) -> str:
        next_value = self._invoice_seq.get(shop_id, 0) + 1
        self._invoice_seq[shop_id] = next_value
        return f"INV-{shop_id}-{next_value:06d}"

    @staticmethod
    def _store_key(shop_id: str, idempotency_key: str) -> str:
        return f"sync:{shop_id}:{idempotency_key}"
