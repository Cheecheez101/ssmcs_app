from __future__ import annotations

from concurrent.futures import ThreadPoolExecutor
from datetime import UTC, datetime
from uuid import uuid4

from fastapi.testclient import TestClient

from app.main import app
from dependencies import get_sales_service, get_sync_service, reset_runtime_state

client = TestClient(app)


def _token(shop_id: str, role: str) -> str:
    res = client.post("/auth/token", json={"shop_id": shop_id, "role": role, "subject": "sync-user"})
    assert res.status_code == 200
    return res.json()["access_token"]


def _record(shop_id: str, *, sku: str = "MILK-1L", idempotency_key: str | None = None) -> dict:
    return {
        "client_record_id": str(uuid4()),
        "idempotency_key": idempotency_key or str(uuid4()),
        "shop_id": shop_id,
        "items": [{"sku": sku, "quantity": 1, "unit_price": 100}],
        "payment_method": "cash",
        "timestamp": datetime.now(UTC).isoformat(),
    }


def setup_function(_name: str) -> None:
    reset_runtime_state()


def test_sync_accepted() -> None:
    manager = _token("shop-sync", "manager")
    cashier = _token("shop-sync", "cashier")
    client.post(
        "/inventory/stock",
        json={"sku": "MILK-1L", "quantity": 10},
        headers={"Authorization": f"Bearer {manager}"},
    )
    payload = {"records": [_record("shop-sync"), _record("shop-sync", sku="BREAD")]}
    client.post(
        "/inventory/stock",
        json={"sku": "BREAD", "quantity": 10},
        headers={"Authorization": f"Bearer {manager}"},
    )

    res = client.post("/sales/sync", json=payload, headers={"Authorization": f"Bearer {cashier}"})
    assert res.status_code == 200
    for ack in res.json()["records"]:
        assert ack["status"] == "accepted"
        assert ack["server_sale_id"]
        assert ack["invoice_number"]
        assert ack["server_timestamp"]
        assert ack["version"] == 2


def test_sync_duplicate() -> None:
    manager = _token("shop-sync", "manager")
    cashier = _token("shop-sync", "cashier")
    client.post(
        "/inventory/stock",
        json={"sku": "MILK-1L", "quantity": 10},
        headers={"Authorization": f"Bearer {manager}"},
    )
    record = _record("shop-sync", idempotency_key="same-key")
    payload = {"records": [record]}
    first = client.post("/sales/sync", json=payload, headers={"Authorization": f"Bearer {cashier}"})
    second = client.post("/sales/sync", json=payload, headers={"Authorization": f"Bearer {cashier}"})
    assert first.status_code == 200
    assert second.status_code == 200
    assert first.json()["records"][0]["status"] == "accepted"
    assert second.json()["records"][0]["status"] == "duplicate"
    assert get_sales_service().sales_repo.count_sales() == 1


def test_sync_rejected_bad_shop() -> None:
    manager = _token("shop-sync", "manager")
    cashier = _token("shop-sync", "cashier")
    client.post(
        "/inventory/stock",
        json={"sku": "MILK-1L", "quantity": 10},
        headers={"Authorization": f"Bearer {manager}"},
    )
    payload = {"records": [_record("shop-other")]}
    res = client.post("/sales/sync", json=payload, headers={"Authorization": f"Bearer {cashier}"})
    assert res.status_code == 200
    ack = res.json()["records"][0]
    assert ack["status"] == "rejected"
    assert "shop_id" in ack["error"]
    assert get_sales_service().sales_repo.count_sales() == 0


def test_sync_stock_authoritative() -> None:
    manager = _token("shop-sync", "manager")
    cashier = _token("shop-sync", "cashier")
    client.post(
        "/inventory/stock",
        json={"sku": "MILK-1L", "quantity": 10},
        headers={"Authorization": f"Bearer {manager}"},
    )
    record = _record("shop-sync")
    record["stock_count"] = 9999
    res = client.post("/sales/sync", json={"records": [record]}, headers={"Authorization": f"Bearer {cashier}"})
    assert res.status_code == 200
    assert res.json()["records"][0]["status"] == "accepted"

    stock = client.get("/inventory/stock/MILK-1L", headers={"Authorization": f"Bearer {cashier}"})
    assert stock.status_code == 200
    assert stock.json()["quantity"] == 9


def test_sync_partial_batch() -> None:
    manager = _token("shop-sync", "manager")
    cashier = _token("shop-sync", "cashier")
    for sku in ["A", "B", "C", "D", "E"]:
        client.post(
            "/inventory/stock",
            json={"sku": sku, "quantity": 5},
            headers={"Authorization": f"Bearer {manager}"},
        )

    records = [
        _record("shop-sync", sku="A"),
        _record("shop-sync", sku="B"),
        _record("shop-wrong", sku="C"),
        _record("shop-sync", sku="D"),
        _record("shop-sync", sku="E"),
    ]
    res = client.post("/sales/sync", json={"records": records}, headers={"Authorization": f"Bearer {cashier}"})
    assert res.status_code == 200
    statuses = [r["status"] for r in res.json()["records"]]
    assert statuses == ["accepted", "accepted", "rejected", "accepted", "accepted"]
    assert get_sales_service().sales_repo.count_sales() == 4


def test_sync_idempotency_concurrent() -> None:
    manager = _token("shop-sync", "manager")
    cashier = _token("shop-sync", "cashier")
    client.post(
        "/inventory/stock",
        json={"sku": "MILK-1L", "quantity": 30},
        headers={"Authorization": f"Bearer {manager}"},
    )
    shared_record = _record("shop-sync", idempotency_key="same-concurrent-key")
    payload = {"records": [shared_record]}

    def send_once() -> str:
        res = client.post("/sales/sync", json=payload, headers={"Authorization": f"Bearer {cashier}"})
        assert res.status_code == 200
        return res.json()["records"][0]["status"]

    with ThreadPoolExecutor(max_workers=10) as pool:
        statuses = list(pool.map(lambda _x: send_once(), range(10)))

    assert statuses.count("accepted") == 1
    assert statuses.count("duplicate") == 9
    assert get_sales_service().sales_repo.count_sales() == 1
    assert get_sync_service().accepted_writes == 1
