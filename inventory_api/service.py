from __future__ import annotations

from dataclasses import dataclass
from typing import Callable

from inventory_api.models import InventoryItem, InventoryRepository
from inventory_api.schemas import SyncProcessResponse, SyncRecord


class InventoryService:
    def __init__(self, repo: InventoryRepository) -> None:
        self.repo = repo

    def set_stock(self, shop_id: str, sku: str, quantity: int) -> int:
        return self.repo.set_stock(shop_id, sku, quantity)

    def get_stock(self, shop_id: str, sku: str) -> int:
        return self.repo.get_stock(shop_id, sku)

    def list_items(self, shop_id: str) -> list[InventoryItem]:
        return self.repo.list_items(shop_id)

    def add_item(
        self,
        shop_id: str,
        *,
        item_id: str,
        category: str,
        name: str,
        unit: str,
        price: float,
        vat_rate: float,
        opening_stock: int,
        is_favorite: bool = False,
        barcode: str | None = None,
    ) -> InventoryItem:
        return self.repo.add_item(
            shop_id,
            item_id=item_id,
            category=category,
            name=name,
            unit=unit,
            price=price,
            vat_rate=vat_rate,
            opening_stock=opening_stock,
            is_favorite=is_favorite,
            barcode=barcode,
        )

    def update_item(
        self,
        shop_id: str,
        *,
        item_id: str,
        category: str,
        name: str,
        unit: str,
        price: float,
        vat_rate: float,
        is_favorite: bool,
        barcode: str | None = None,
    ) -> InventoryItem:
        return self.repo.update_item(
            shop_id,
            item_id=item_id,
            category=category,
            name=name,
            unit=unit,
            price=price,
            vat_rate=vat_rate,
            is_favorite=is_favorite,
            barcode=barcode,
        )

    def delete_item(self, shop_id: str, item_id: str) -> bool:
        return self.repo.delete_item(shop_id, item_id)

    def list_categories(self, shop_id: str) -> list[str]:
        return self.repo.list_categories(shop_id)

    def toggle_favorite(self, shop_id: str, item_id: str) -> InventoryItem:
        return self.repo.toggle_favorite(shop_id, item_id)

    def restock_item(self, shop_id: str, item_id: str, quantity_to_add: int) -> InventoryItem:
        return self.repo.restock_item(shop_id, item_id, quantity_to_add)

    def decrement_stock(self, shop_id: str, line_items: list[tuple[str, int]], idempotency_key: str) -> None:
        self.repo.decrement(shop_id, line_items, processed_key=idempotency_key)

    def restore_stock(self, shop_id: str, line_items: list[tuple[str, int]]) -> None:
        self.repo.restore(shop_id, line_items)


@dataclass
class SyncEntry:
    record: SyncRecord
    retries: int = 0
    state: str = "queued"


class OfflineSyncService:
    def __init__(self, max_retries: int = 5) -> None:
        self.max_retries = max_retries
        self.queue: dict[str, SyncEntry] = {}
        self.dead_letter: dict[str, SyncEntry] = {}

    def enqueue(self, record: SyncRecord) -> SyncEntry:
        entry = SyncEntry(record=record)
        self.queue[record.record_id] = entry
        return entry

    def has_conflict(self, server_version: int, client_version: int) -> bool:
        return client_version < server_version

    def process_with_backoff(
        self,
        record_id: str,
        uploader: Callable[[SyncRecord], bool],
    ) -> SyncProcessResponse:
        entry = self.queue[record_id]
        while entry.retries < self.max_retries:
            if uploader(entry.record):
                entry.state = "synced"
                self.queue.pop(record_id, None)
                return SyncProcessResponse(record_id=record_id, state=entry.state, retries=entry.retries)
            entry.retries += 1
            entry.state = "retrying"

        entry.state = "dead_letter"
        self.dead_letter[record_id] = entry
        self.queue.pop(record_id, None)
        return SyncProcessResponse(record_id=record_id, state=entry.state, retries=entry.retries)

    def ack(self, record_id: str) -> None:
        self.queue.pop(record_id, None)
