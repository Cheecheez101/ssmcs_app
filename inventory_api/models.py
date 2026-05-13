from __future__ import annotations

from dataclasses import dataclass, replace
from threading import Lock

from sqlalchemy import and_, delete, desc, insert, select, text, update
from sqlalchemy.engine import RowMapping
from sqlalchemy.orm import Session

from db.schema import inventory_activities, inventory_items
from db.session import get_session


@dataclass
class InventoryItem:
    item_id: str
    category: str
    name: str
    unit: str
    price: float
    quantity: int
    is_favorite: bool
    vat_rate: float
    barcode: str | None = None


class InventoryRepository:
    def __init__(self) -> None:
        self._lock = Lock()

    @staticmethod
    def _to_item(row: RowMapping) -> InventoryItem:
        return InventoryItem(
            item_id=row["item_id"],
            category=row["category"],
            name=row["name"],
            unit=row["unit"],
            price=float(row["price"]),
            quantity=int(row["quantity"]),
            is_favorite=bool(row["is_favorite"]),
            vat_rate=float(row["vat_rate"]),
            barcode=row["barcode"],
        )

    def _record_activity(self, session: Session, shop_id: str, title: str, subtitle: str) -> None:
        session.execute(
            insert(inventory_activities).values(
                shop_id=shop_id,
                title=title,
                subtitle=subtitle,
            )
        )

    def _ensure_item(self, session: Session, shop_id: str, item_id: str) -> InventoryItem:
        row = session.execute(
            select(inventory_items).where(
                and_(inventory_items.c.shop_id == shop_id, inventory_items.c.item_id == item_id)
            )
        ).mappings().first()
        if row is not None:
            return self._to_item(row)
        session.execute(
            insert(inventory_items).values(
                shop_id=shop_id,
                item_id=item_id,
                category=item_id,
                name=item_id,
                unit="pcs",
                price=0.0,
                quantity=0,
                is_favorite=False,
                vat_rate=16.0,
                barcode=None,
            )
        )
        return InventoryItem(
            item_id=item_id,
            category=item_id,
            name=item_id,
            unit="pcs",
            price=0.0,
            quantity=0,
            is_favorite=False,
            vat_rate=16.0,
            barcode=None,
        )

    def list_items(self, shop_id: str) -> list[InventoryItem]:
        with get_session() as session:
            rows = session.execute(
                select(inventory_items)
                .where(inventory_items.c.shop_id == shop_id)
                .order_by(desc(inventory_items.c.is_favorite), inventory_items.c.name.asc())
            ).mappings().all()
            return [self._to_item(row) for row in rows]

    def get_item(self, shop_id: str, item_id: str) -> InventoryItem | None:
        with get_session() as session:
            row = session.execute(
                select(inventory_items).where(
                    and_(inventory_items.c.shop_id == shop_id, inventory_items.c.item_id == item_id)
                )
            ).mappings().first()
            return None if row is None else self._to_item(row)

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
        with self._lock, get_session() as session, session.begin():
            session.execute(
                insert(inventory_items).values(
                    shop_id=shop_id,
                    item_id=item_id,
                    category=category,
                    name=name,
                    unit=unit,
                    price=price,
                    quantity=opening_stock,
                    is_favorite=is_favorite,
                    vat_rate=vat_rate,
                    barcode=barcode,
                )
            )
            self._record_activity(session, shop_id, "Item added", name)
            return InventoryItem(
                item_id=item_id,
                category=category,
                name=name,
                unit=unit,
                price=price,
                quantity=opening_stock,
                is_favorite=is_favorite,
                vat_rate=vat_rate,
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
        with self._lock, get_session() as session, session.begin():
            current = self._ensure_item(session, shop_id, item_id)
            updated = replace(
                current,
                category=category,
                name=name,
                unit=unit,
                price=price,
                vat_rate=vat_rate,
                is_favorite=is_favorite,
                barcode=barcode,
            )
            session.execute(
                update(inventory_items)
                .where(and_(inventory_items.c.shop_id == shop_id, inventory_items.c.item_id == item_id))
                .values(
                    category=updated.category,
                    name=updated.name,
                    unit=updated.unit,
                    price=updated.price,
                    vat_rate=updated.vat_rate,
                    is_favorite=updated.is_favorite,
                    barcode=updated.barcode,
                )
            )
            self._record_activity(session, shop_id, "Item updated", name)
            return updated

    def delete_item(self, shop_id: str, item_id: str) -> bool:
        with self._lock, get_session() as session, session.begin():
            item = self.get_item(shop_id, item_id)
            if not item:
                return False
            session.execute(
                delete(inventory_items).where(
                    and_(inventory_items.c.shop_id == shop_id, inventory_items.c.item_id == item_id)
                )
            )
            self._record_activity(session, shop_id, "Item deleted", item.name)
            return True

    def toggle_favorite(self, shop_id: str, item_id: str) -> InventoryItem:
        with self._lock, get_session() as session, session.begin():
            item = self._ensure_item(session, shop_id, item_id)
            updated = replace(item, is_favorite=not item.is_favorite)
            session.execute(
                update(inventory_items)
                .where(and_(inventory_items.c.shop_id == shop_id, inventory_items.c.item_id == item_id))
                .values(is_favorite=updated.is_favorite)
            )
            self._record_activity(session, shop_id, "Favorite toggled", updated.name)
            return updated

    def set_stock(self, shop_id: str, sku: str, quantity: int) -> int:
        with self._lock, get_session() as session, session.begin():
            item = self._ensure_item(session, shop_id, sku)
            session.execute(
                update(inventory_items)
                .where(and_(inventory_items.c.shop_id == shop_id, inventory_items.c.item_id == sku))
                .values(quantity=quantity)
            )
            self._record_activity(session, shop_id, "Stock set", f"{item.name} -> {quantity}")
            return quantity

    def get_stock(self, shop_id: str, sku: str) -> int:
        with get_session() as session:
            row = session.execute(
                select(inventory_items.c.quantity).where(
                    and_(inventory_items.c.shop_id == shop_id, inventory_items.c.item_id == sku)
                )
            ).first()
            if row is None:
                return 0
            return int(row[0])

    def decrement(self, shop_id: str, line_items: list[tuple[str, int]], processed_key: str) -> None:
        with self._lock, get_session() as session, session.begin():
            # Lock rows for all SKUs involved to prevent overselling.
            for sku, qty in line_items:
                row = session.execute(
                    text(
                        """
                        SELECT quantity
                        FROM inventory_items
                        WHERE shop_id = :shop_id AND item_id = :sku
                        FOR UPDATE
                        """
                    ),
                    {"shop_id": shop_id, "sku": sku},
                ).first()
                if row is None:
                    self._ensure_item(session, shop_id, sku)
                    row = (0,)
                if int(row[0]) < qty:
                    raise ValueError(f"Insufficient stock for SKU {sku}")
            for sku, qty in line_items:
                session.execute(
                    update(inventory_items)
                    .where(and_(inventory_items.c.shop_id == shop_id, inventory_items.c.item_id == sku))
                    .values(quantity=inventory_items.c.quantity - qty)
                )
            self._record_activity(session, shop_id, "Sale posted", processed_key)

    def restore(self, shop_id: str, line_items: list[tuple[str, int]]) -> None:
        with self._lock, get_session() as session, session.begin():
            for sku, qty in line_items:
                self._ensure_item(session, shop_id, sku)
                session.execute(
                    update(inventory_items)
                    .where(and_(inventory_items.c.shop_id == shop_id, inventory_items.c.item_id == sku))
                    .values(quantity=inventory_items.c.quantity + qty)
                )
            self._record_activity(session, shop_id, "Stock restored", shop_id)

    def restock_item(self, shop_id: str, item_id: str, quantity_to_add: int) -> InventoryItem:
        with self._lock, get_session() as session, session.begin():
            item = self._ensure_item(session, shop_id, item_id)
            updated = replace(item, quantity=item.quantity + quantity_to_add)
            session.execute(
                update(inventory_items)
                .where(and_(inventory_items.c.shop_id == shop_id, inventory_items.c.item_id == item_id))
                .values(quantity=updated.quantity)
            )
            self._record_activity(session, shop_id, "Stock restocked", f"{updated.name} +{quantity_to_add}")
            return updated

    def list_low_stock(self, shop_id: str) -> list[InventoryItem]:
        with get_session() as session:
            rows = session.execute(
                select(inventory_items)
                .where(and_(inventory_items.c.shop_id == shop_id, inventory_items.c.quantity < 5))
                .order_by(inventory_items.c.name.asc())
            ).mappings().all()
            return [self._to_item(row) for row in rows]

    def list_categories(self, shop_id: str) -> list[str]:
        with get_session() as session:
            rows = session.execute(
                select(inventory_items.c.category)
                .where(inventory_items.c.shop_id == shop_id)
                .distinct()
                .order_by(inventory_items.c.category.asc())
            ).all()
            return [str(row[0]) for row in rows if str(row[0]).strip()]

    def list_recent_activity(self, shop_id: str, limit: int = 5) -> list[tuple[str, str, str]]:
        with get_session() as session:
            rows = session.execute(
                select(inventory_activities.c.shop_id, inventory_activities.c.title, inventory_activities.c.subtitle)
                .where(inventory_activities.c.shop_id == shop_id)
                .order_by(inventory_activities.c.created_at.desc())
                .limit(limit)
            ).all()
            return [(str(row[0]), str(row[1]), str(row[2])) for row in rows]

    def reset(self) -> None:
        with self._lock, get_session() as session, session.begin():
            session.execute(delete(inventory_activities))
            session.execute(delete(inventory_items))
