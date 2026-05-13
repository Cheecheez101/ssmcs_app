from __future__ import annotations

from dataclasses import dataclass
from threading import Lock

from sqlalchemy import delete, insert, select, update

from db.schema import shops
from db.session import get_session


@dataclass
class Shop:
    shop_id: str
    name: str


class ShopRepository:
    def __init__(self) -> None:
        self._lock = Lock()

    def get_shop(self, shop_id: str) -> Shop:
        with self._lock, get_session() as session, session.begin():
            row = session.execute(select(shops).where(shops.c.shop_id == shop_id)).first()
            if row is not None:
                return Shop(shop_id=row.shop_id, name=row.name)
            session.execute(insert(shops).values(shop_id=shop_id, name=shop_id))
            return Shop(shop_id=shop_id, name=shop_id)

    def update_shop_name(self, shop_id: str, name: str) -> Shop:
        with self._lock, get_session() as session, session.begin():
            updated = session.execute(
                update(shops).where(shops.c.shop_id == shop_id).values(name=name).returning(shops.c.shop_id, shops.c.name)
            ).first()
            if updated is None:
                session.execute(insert(shops).values(shop_id=shop_id, name=name))
                return Shop(shop_id=shop_id, name=name)
            return Shop(shop_id=updated.shop_id, name=updated.name)

    def reset(self) -> None:
        with self._lock, get_session() as session, session.begin():
            session.execute(delete(shops))
