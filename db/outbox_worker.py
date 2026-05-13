from __future__ import annotations

import asyncio
import logging
import os
import signal
from abc import ABC, abstractmethod
from datetime import UTC, datetime

from kra.etims_client import EtimsClient
from sales_api.invoice_builder import InvoiceBuildError, Shop, build_kra_payload
from sales_api.models import OutboxEvent, SalesRepository

logger = logging.getLogger(__name__)


class BaseOutboxWorker(ABC):
    def __init__(self, *, poll_interval_seconds: int = 5, batch_size: int = 10) -> None:
        self.poll_interval_seconds = poll_interval_seconds
        self.batch_size = batch_size
        self._stop_event = asyncio.Event()
        self._signal_handlers_installed = False

    def request_stop(self) -> None:
        self._stop_event.set()

    async def run(self) -> None:
        self._install_signal_handler()
        while True:
            processed = await self.process_once()
            if self._stop_event.is_set():
                break
            if processed == 0:
                try:
                    await asyncio.wait_for(self._stop_event.wait(), timeout=self.poll_interval_seconds)
                except TimeoutError:
                    continue

    async def process_once(self) -> int:
        batch = self.claim_batch()
        if not batch:
            return 0
        for record in batch:
            await self.process_record(record)
        return len(batch)

    @abstractmethod
    def claim_batch(self) -> list[OutboxEvent]:
        raise NotImplementedError

    @abstractmethod
    async def process_record(self, record: OutboxEvent) -> None:
        raise NotImplementedError

    def _install_signal_handler(self) -> None:
        if self._signal_handlers_installed:
            return
        try:
            loop = asyncio.get_running_loop()
            loop.add_signal_handler(signal.SIGTERM, self.request_stop)
            self._signal_handlers_installed = True
        except (NotImplementedError, RuntimeError):
            return


class KraOutboxWorker(BaseOutboxWorker):
    def __init__(
        self,
        *,
        repo: SalesRepository,
        etims_client: EtimsClient,
        poll_interval_seconds: int = 5,
        batch_size: int = 10,
    ) -> None:
        super().__init__(poll_interval_seconds=poll_interval_seconds, batch_size=batch_size)
        self.repo = repo
        self.etims_client = etims_client

    async def close(self) -> None:
        await self.etims_client.close()

    def claim_batch(self) -> list[OutboxEvent]:
        # In-memory equivalent of queue claiming; DB-backed implementation can swap this with
        # SELECT FOR UPDATE SKIP LOCKED semantics.
        return self.repo.claim_pending_outbox(batch_size=self.batch_size)

    async def process_record(self, record: OutboxEvent) -> None:
        sale = self.repo.get_sale(record.sale_id)
        if sale is None:
            self.repo.mark_outbox_dead(record.event_id, error="sale_not_found")
            self._emit_dead_log(record, error_detail="sale_not_found")
            return

        try:
            payload = build_kra_payload(
                sale=sale,
                sale_items=sale.line_items,
                shop=Shop(shop_name=sale.shop_id, seller_PIN=os.getenv("KRA_SELLER_PIN", "")),
            )
        except InvoiceBuildError as exc:
            self._handle_failure(record, error_detail=str(exc))
            return

        response = await self.etims_client.submit_invoice(payload)
        if response.success:
            submitted_at = datetime.now(UTC)
            invoice_number = response.kra_invoice_number or payload["invoiceNumber"]
            self.repo.mark_sale_kra_submitted(sale.sale_id, invoice_number, submitted_at)
            self.repo.mark_outbox_sent(record.event_id)
            return

        self._handle_failure(record, error_detail=response.error_message or response.error_code or "submission_failed")

    def _handle_failure(self, record: OutboxEvent, *, error_detail: str) -> None:
        if record.attempt_count >= 5:
            self.repo.mark_outbox_dead(record.event_id, error=error_detail)
            self._emit_dead_log(record, error_detail=error_detail)
            return
        delay = min(2**record.attempt_count, 300)
        self.repo.mark_outbox_pending_with_backoff(
            record.event_id,
            error=error_detail,
            backoff_seconds=delay,
            now=datetime.now(UTC),
        )

    def _emit_dead_log(self, record: OutboxEvent, *, error_detail: str) -> None:
        logger.error(
            "kra_submission_dead shop_id=%s sale_id=%s error_detail=%s",
            record.shop_id,
            record.sale_id,
            error_detail,
        )
