from __future__ import annotations

from dataclasses import dataclass
from datetime import datetime, timedelta, timezone
from threading import Lock
from typing import Any

from fastapi import HTTPException, Request

from auth_api.service import reset_auth_state
from credit_api.models import CreditRepository
from credit_api.service import CreditService
from inventory_api.models import InventoryRepository
from inventory_api.service import InventoryService, OfflineSyncService
from sales_api.models import SalesRepository
from sales_api.service import SalesService
from sales_api.sync_service import SyncService
from shop_api.models import ShopRepository
from shop_api.service import ShopService


class IdempotencyCache:
    def __init__(self) -> None:
        self._store: dict[str, tuple[dict[str, Any], datetime]] = {}
        self._lock = Lock()

    def get(self, key: str) -> dict[str, Any] | None:
        now = datetime.now(timezone.utc)
        with self._lock:
            entry = self._store.get(key)
            if not entry:
                return None
            payload, expires_at = entry
            if expires_at < now:
                del self._store[key]
                return None
            return payload

    def set(self, key: str, payload: dict[str, Any], ttl_seconds: int = 300) -> None:
        expires_at = datetime.now(timezone.utc) + timedelta(seconds=ttl_seconds)
        with self._lock:
            self._store[key] = (payload, expires_at)

    def clear(self) -> None:
        with self._lock:
            self._store.clear()


@dataclass(frozen=True)
class RequestContext:
    shop_id: str
    role: str
    subject: str | None


_inventory_repo = InventoryRepository()
_credit_repo = CreditRepository()
_sales_repo = SalesRepository()
_shop_repo = ShopRepository()
_inventory_service = InventoryService(_inventory_repo)
_credit_service = CreditService(_credit_repo)
_shop_service = ShopService(_shop_repo)
_sync_service = OfflineSyncService()
_sales_service = SalesService(
    sales_repo=_sales_repo,
    inventory_service=_inventory_service,
    credit_service=_credit_service,
)
_sales_sync_service = SyncService(_sales_service)
_idempotency_cache = IdempotencyCache()


def get_sales_service() -> SalesService:
    return _sales_service


def get_inventory_service() -> InventoryService:
    return _inventory_service


def get_credit_service() -> CreditService:
    return _credit_service


def get_shop_service() -> ShopService:
    return _shop_service


def get_offline_sync_service() -> OfflineSyncService:
    return _sync_service


def get_idempotency_cache() -> IdempotencyCache:
    return _idempotency_cache


def get_sync_service() -> SyncService:
    return _sales_sync_service


def get_request_context(request: Request) -> RequestContext:
    user = getattr(request.state, "user", None)
    if user is None:
        raise HTTPException(status_code=401, detail="Missing authenticated user context")

    forwarded = getattr(request.state, "forward_headers", {})

    # Check headers first, then fallback to decoded JWT claims
    shop_id = (
        forwarded.get("X-Shop-ID")
        or request.headers.get("X-Shop-ID")
        or getattr(user, "shop_id", None)
    )
    role = (
        forwarded.get("X-User-Role")
        or request.headers.get("X-User-Role")
        or getattr(user, "role", None)
    )

    if not shop_id or not role:
        raise HTTPException(status_code=403, detail="Tenant context was not propagated")

    return RequestContext(shop_id=str(shop_id), role=str(role), subject=user.subject)


def reset_runtime_state() -> None:
    reset_auth_state()
    _inventory_repo.reset()
    _credit_repo.reset()
    _sales_repo.reset()
    _shop_repo.reset()
    _sync_service.queue.clear()
    _sync_service.dead_letter.clear()
    _sales_sync_service.reset()
    _idempotency_cache.clear()
