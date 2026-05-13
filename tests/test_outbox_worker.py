from __future__ import annotations

import asyncio
import base64
import logging
from dataclasses import dataclass
from datetime import UTC, datetime, timedelta

from db.outbox_worker import KraOutboxWorker
from kra.etims_schemas import EtimsResponse
from sales_api.models import OutboxEvent, SaleRecord, SalesRepository


@dataclass
class StubEtimsClient:
    responses: list[EtimsResponse]
    delay_seconds: float = 0.0

    def __post_init__(self) -> None:
        self.calls: list[dict] = []

    async def submit_invoice(self, payload: dict) -> EtimsResponse:
        self.calls.append(payload)
        if self.delay_seconds:
            await asyncio.sleep(self.delay_seconds)
        if len(self.responses) > 1:
            return self.responses.pop(0)
        return self.responses[0]

    async def close(self) -> None:
        return None


def _seed_outbox(repo: SalesRepository, *, event_id: str, sale_id: str, shop_id: str = "shop-1") -> None:
    sale = SaleRecord(
        sale_id=sale_id,
        shop_id=shop_id,
        customer_id=None,
        payment_method="cash",
        total=116.0,
        line_items=[("MILK-1L", 1, 100.0)],
        idempotency_key=f"idem-{event_id}",
        created_at=datetime.now(UTC),
    )
    outbox = OutboxEvent(
        event_id=event_id,
        shop_id=shop_id,
        sale_id=sale_id,
        payload_json={"sale_id": sale_id, "shop_id": shop_id},
    )
    repo.create_sale_and_outbox(sale, outbox)


def _setup_env(monkeypatch) -> None:  # type: ignore[no-untyped-def]
    monkeypatch.setenv("KRA_DEVICE_ID", "DEV-123")
    monkeypatch.setenv("KRA_SIGNING_KEY", "sign-key")
    monkeypatch.setenv("KRA_SELLER_PIN", "P051234567A")


def test_pending_record_is_picked_up(monkeypatch) -> None:  # type: ignore[no-untyped-def]
    _setup_env(monkeypatch)
    repo = SalesRepository()
    _seed_outbox(repo, event_id="evt-1", sale_id="sale-1")
    client = StubEtimsClient([EtimsResponse(True, "KRA-1", None, None, {})])
    worker = KraOutboxWorker(repo=repo, etims_client=client)

    asyncio.run(worker.process_once())

    outbox = repo.get_outbox("evt-1")
    sale = repo.get_sale("sale-1")
    assert outbox is not None and outbox.status == "sent"
    assert sale is not None and sale.kra_invoice_number == "KRA-1"
    assert sale.kra_submitted_at is not None


def test_failed_submission_increments_attempt(monkeypatch) -> None:  # type: ignore[no-untyped-def]
    _setup_env(monkeypatch)
    repo = SalesRepository()
    _seed_outbox(repo, event_id="evt-2", sale_id="sale-2")
    client = StubEtimsClient([EtimsResponse(False, None, "503", "down", {})])
    worker = KraOutboxWorker(repo=repo, etims_client=client)

    asyncio.run(worker.process_once())

    outbox = repo.get_outbox("evt-2")
    assert outbox is not None
    assert outbox.attempt_count == 1
    assert outbox.status == "pending"


def test_dead_after_five_failures(monkeypatch, caplog) -> None:  # type: ignore[no-untyped-def]
    _setup_env(monkeypatch)
    repo = SalesRepository()
    _seed_outbox(repo, event_id="evt-3", sale_id="sale-3")
    client = StubEtimsClient([EtimsResponse(False, None, "503", "down", {})])
    worker = KraOutboxWorker(repo=repo, etims_client=client)

    caplog.set_level(logging.ERROR)
    for _ in range(5):
        asyncio.run(worker.process_once())
        outbox = repo.get_outbox("evt-3")
        assert outbox is not None
        outbox.available_at = datetime.now(UTC) - timedelta(seconds=1)

    outbox = repo.get_outbox("evt-3")
    assert outbox is not None
    assert outbox.status == "dead"
    assert "kra_submission_dead" in caplog.text


def test_select_for_update_skip_locked(monkeypatch) -> None:  # type: ignore[no-untyped-def]
    _setup_env(monkeypatch)
    repo = SalesRepository()
    _seed_outbox(repo, event_id="evt-4a", sale_id="sale-4a")
    _seed_outbox(repo, event_id="evt-4b", sale_id="sale-4b")
    client = StubEtimsClient(
        [
            EtimsResponse(True, "KRA-4A", None, None, {}),
            EtimsResponse(True, "KRA-4B", None, None, {}),
        ]
    )
    worker_a = KraOutboxWorker(repo=repo, etims_client=client, batch_size=1)
    worker_b = KraOutboxWorker(repo=repo, etims_client=client, batch_size=1)

    async def run_workers() -> None:
        await asyncio.gather(worker_a.process_once(), worker_b.process_once())

    asyncio.run(run_workers())

    outbox_a = repo.get_outbox("evt-4a")
    outbox_b = repo.get_outbox("evt-4b")
    assert outbox_a is not None and outbox_b is not None
    assert outbox_a.status == "sent"
    assert outbox_b.status == "sent"
    assert outbox_a.attempt_count == 1
    assert outbox_b.attempt_count == 1


def test_signature_present_in_payload(monkeypatch) -> None:  # type: ignore[no-untyped-def]
    _setup_env(monkeypatch)
    repo = SalesRepository()
    _seed_outbox(repo, event_id="evt-5", sale_id="sale-5")
    client = StubEtimsClient([EtimsResponse(True, "KRA-5", None, None, {})])
    worker = KraOutboxWorker(repo=repo, etims_client=client)

    asyncio.run(worker.process_once())

    payload = client.calls[0]
    signature = payload["signature"]
    assert signature
    assert len(signature) == 64


def test_qr_code_is_valid_base64(monkeypatch) -> None:  # type: ignore[no-untyped-def]
    _setup_env(monkeypatch)
    repo = SalesRepository()
    _seed_outbox(repo, event_id="evt-6", sale_id="sale-6")
    client = StubEtimsClient([EtimsResponse(True, "KRA-6", None, None, {})])
    worker = KraOutboxWorker(repo=repo, etims_client=client)

    asyncio.run(worker.process_once())

    payload = client.calls[0]
    decoded = base64.b64decode(payload["qrCode"]).decode("utf-8")
    assert decoded == (
        f"{payload['invoiceNumber']}|{payload['sellerPIN']}|"
        f"{payload['totalInclusive']:.2f}|{payload['invoiceDate']}"
    )


def test_backoff_delay_respected(monkeypatch) -> None:  # type: ignore[no-untyped-def]
    _setup_env(monkeypatch)
    repo = SalesRepository()
    _seed_outbox(repo, event_id="evt-7", sale_id="sale-7")
    client = StubEtimsClient([EtimsResponse(False, None, "TIMEOUT", "timeout", {})])
    worker = KraOutboxWorker(repo=repo, etims_client=client)

    asyncio.run(worker.process_once())
    second_run_processed = asyncio.run(worker.process_once())

    outbox = repo.get_outbox("evt-7")
    assert outbox is not None
    assert outbox.last_attempted_at is not None
    assert outbox.available_at > outbox.last_attempted_at
    assert int((outbox.available_at - outbox.last_attempted_at).total_seconds()) == 2
    assert second_run_processed == 0


def test_graceful_shutdown(monkeypatch) -> None:  # type: ignore[no-untyped-def]
    _setup_env(monkeypatch)
    repo = SalesRepository()
    _seed_outbox(repo, event_id="evt-8a", sale_id="sale-8a")
    _seed_outbox(repo, event_id="evt-8b", sale_id="sale-8b")
    client = StubEtimsClient([EtimsResponse(True, "KRA-8", None, None, {})], delay_seconds=0.05)
    worker = KraOutboxWorker(repo=repo, etims_client=client, batch_size=10)

    async def run_and_stop() -> None:
        task = asyncio.create_task(worker.run())
        await asyncio.sleep(0.02)
        worker.request_stop()
        await asyncio.wait_for(task, timeout=2.0)

    asyncio.run(run_and_stop())

    outbox_sent = repo.list_outbox_by_status("sent")
    outbox_sending = repo.list_outbox_by_status("sending")
    assert len(outbox_sent) == 2
    assert outbox_sending == []
