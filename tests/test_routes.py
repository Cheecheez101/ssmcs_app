import hashlib
import hmac
import time

from fastapi.testclient import TestClient

from app.main import app
from dependencies import get_offline_sync_service
from inventory_api.schemas import SyncRecord
from mpesa.callback_handler import NonceStore, WebhookSecurity

client = TestClient(app)


def _token(shop_id: str, role: str) -> str:
    res = client.post("/auth/token", json={"shop_id": shop_id, "role": role, "subject": "u1"})
    assert res.status_code == 200
    return res.json()["access_token"]


def test_sale_idempotency_flow_updates_stock_and_credit_once() -> None:
    manager = _token("shop-1", "manager")
    cashier = _token("shop-1", "cashier")

    client.post(
        "/inventory/stock",
        json={"sku": "MILK-1L", "quantity": 10},
        headers={"Authorization": f"Bearer {manager}"},
    )
    client.post(
        "/credit/limits",
        json={"customer_id": "cust-1", "limit": 1000},
        headers={"Authorization": f"Bearer {manager}"},
    )

    payload = {
        "customer_id": "cust-1",
        "payment_method": "credit",
        "items": [{"sku": "MILK-1L", "quantity": 2, "unit_price": 50}],
    }
    headers = {"Authorization": f"Bearer {cashier}", "Idempotency-Key": "sale-key-1"}
    first = client.post("/sales", json=payload, headers=headers)
    second = client.post("/sales", json=payload, headers=headers)

    assert first.status_code == 200
    assert second.status_code == 200
    assert first.json()["cached"] is False
    assert second.json()["cached"] is True
    assert first.json()["sale_id"] == second.json()["sale_id"]

    stock = client.get("/inventory/stock/MILK-1L", headers={"Authorization": f"Bearer {cashier}"})
    assert stock.status_code == 200
    assert stock.json()["quantity"] == 8

    account = client.get("/credit/accounts/cust-1", headers={"Authorization": f"Bearer {cashier}"})
    assert account.status_code == 200
    assert account.json()["used"] == 100


def test_sale_rolls_back_when_credit_fails() -> None:
    manager = _token("shop-2", "manager")
    cashier = _token("shop-2", "cashier")
    client.post(
        "/inventory/stock",
        json={"sku": "BREAD", "quantity": 10},
        headers={"Authorization": f"Bearer {manager}"},
    )
    client.post(
        "/credit/limits",
        json={"customer_id": "cust-low", "limit": 20},
        headers={"Authorization": f"Bearer {manager}"},
    )

    payload = {
        "customer_id": "cust-low",
        "payment_method": "credit",
        "items": [{"sku": "BREAD", "quantity": 1, "unit_price": 50}],
    }
    res = client.post(
        "/sales",
        json=payload,
        headers={"Authorization": f"Bearer {cashier}", "Idempotency-Key": "sale-key-2"},
    )
    assert res.status_code == 422

    stock = client.get("/inventory/stock/BREAD", headers={"Authorization": f"Bearer {cashier}"})
    assert stock.json()["quantity"] == 10


def test_webhook_checks_return_200_style_result() -> None:
    security = WebhookSecurity(
        shared_secret="top-secret",
        allowed_cidrs=["127.0.0.0/8"],
        nonce_store=NonceStore(),
    )
    body = b'{"event":"paid"}'
    signature = hmac.new(b"top-secret", body, hashlib.sha256).hexdigest()
    ts = int(time.time())

    ok = security.process_callback(
        body=body,
        signature=signature,
        timestamp=ts,
        nonce="nonce-1",
        remote_ip="127.0.0.1",
    )
    replay = security.process_callback(
        body=body,
        signature=signature,
        timestamp=ts,
        nonce="nonce-1",
        remote_ip="127.0.0.1",
    )
    assert ok.status_code == 200
    assert ok.accepted is True
    assert replay.status_code == 200
    assert replay.accepted is False


def test_offline_sync_dead_letters_after_max_retries() -> None:
    service = get_offline_sync_service()
    entry = service.enqueue(
        record=SyncRecord(
            record_id="sync-1",
            version=1,
            client_ts=int(time.time()),
            payload={"sale_id": "x"},
        )
    )
    assert entry.state == "queued"

    result = service.process_with_backoff("sync-1", uploader=lambda _record: False)
    assert result.state == "dead_letter"
    assert result.retries == service.max_retries


def test_dashboard_and_reports_expose_categories_and_brands() -> None:
    owner = _token("shop-1", "owner")

    dashboard = client.get("/analytics/dashboard", headers={"Authorization": f"Bearer {owner}"})
    assert dashboard.status_code == 200
    body = dashboard.json()
    assert isinstance(body["low_stock_items"], list)
    assert isinstance(body["recent_sales"], list)

    reports = client.get("/analytics/reports?range=week", headers={"Authorization": f"Bearer {owner}"})
    assert reports.status_code == 200
    report = reports.json()
    assert "category_totals" in report
    assert "brand_totals" in report
