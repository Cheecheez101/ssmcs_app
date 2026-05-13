from __future__ import annotations

from dataclasses import dataclass, field
from datetime import UTC, datetime
from threading import Lock

from sqlalchemy import and_, delete, desc, insert, select, update
from sqlalchemy.engine import RowMapping
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from db.schema import credit_customers, credit_transactions
from db.session import get_session


@dataclass
class CreditAccount:
    limit: float
    used: float = 0.0


@dataclass
class CreditSale:
    sale_id: str
    customer_id: str
    amount: float
    idempotency_key: str
    kind: str = "sale"
    created_at: datetime = field(default_factory=lambda: datetime.now(UTC))


@dataclass
class CreditCustomerRecord:
    customer_id: str
    name: str
    phone: str
    limit: float
    used: float = 0.0
    overdue: bool = False
    transactions: list[CreditSale] = field(default_factory=list)


class CreditRepository:
    def __init__(self) -> None:
        self._lock = Lock()

    @staticmethod
    def _to_customer(row: RowMapping, transactions: list[CreditSale] | None = None) -> CreditCustomerRecord:
        return CreditCustomerRecord(
            customer_id=row["customer_id"],
            name=row["name"],
            phone=row["phone"],
            limit=float(row["credit_limit"]),
            used=float(row["credit_used"]),
            overdue=bool(row["overdue"]),
            transactions=transactions or [],
        )

    def _get_customer(self, session: Session, shop_id: str, customer_id: str) -> CreditCustomerRecord | None:
        row = session.execute(
            select(credit_customers).where(
                and_(credit_customers.c.shop_id == shop_id, credit_customers.c.customer_id == customer_id)
            )
        ).mappings().first()
        if row is None:
            return None
        return self._to_customer(row)

    def set_limit(self, shop_id: str, customer_id: str, amount: float) -> CreditAccount:
        with self._lock, get_session() as session, session.begin():
            current = self._get_customer(session, shop_id, customer_id)
            if current is None:
                session.execute(
                    insert(credit_customers).values(
                        shop_id=shop_id,
                        customer_id=customer_id,
                        name=customer_id,
                        phone="",
                        credit_limit=amount,
                        credit_used=0.0,
                        overdue=False,
                    )
                )
                return CreditAccount(limit=amount, used=0.0)
            overdue = current.used > amount
            session.execute(
                update(credit_customers)
                .where(and_(credit_customers.c.shop_id == shop_id, credit_customers.c.customer_id == customer_id))
                .values(credit_limit=amount, overdue=overdue)
            )
            return CreditAccount(limit=amount, used=current.used)

    def add_customer(self, shop_id: str, customer_id: str, name: str, phone: str, credit_limit: float) -> CreditCustomerRecord:
        with self._lock, get_session() as session, session.begin():
            session.execute(
                insert(credit_customers).values(
                    shop_id=shop_id,
                    customer_id=customer_id,
                    name=name,
                    phone=phone,
                    credit_limit=credit_limit,
                    credit_used=0.0,
                    overdue=False,
                )
            )
            return CreditCustomerRecord(customer_id=customer_id, name=name, phone=phone, limit=credit_limit)

    def get_account(self, shop_id: str, customer_id: str) -> CreditAccount:
        with get_session() as session:
            customer = self._get_customer(session, shop_id, customer_id)
            if customer is None:
                return CreditAccount(limit=0.0, used=0.0)
            return CreditAccount(limit=customer.limit, used=customer.used)

    def list_customers(self, shop_id: str) -> list[CreditCustomerRecord]:
        with get_session() as session:
            rows = session.execute(
                select(credit_customers)
                .where(credit_customers.c.shop_id == shop_id)
                .order_by(desc(credit_customers.c.overdue), credit_customers.c.name.asc())
            ).mappings().all()
            return [self._to_customer(row) for row in rows]

    def get_customer_detail(self, shop_id: str, customer_id: str) -> CreditCustomerRecord:
        with get_session() as session:
            customer = self._get_customer(session, shop_id, customer_id)
            if customer is None:
                raise ValueError("Customer not found")
            tx_rows = session.execute(
                select(credit_transactions)
                .where(
                    and_(
                        credit_transactions.c.shop_id == shop_id,
                        credit_transactions.c.customer_id == customer_id,
                    )
                )
                .order_by(credit_transactions.c.created_at.desc())
            ).mappings().all()
            transactions = [
                CreditSale(
                    sale_id=row["sale_id"],
                    customer_id=row["customer_id"],
                    amount=float(row["amount"]),
                    idempotency_key=row["idempotency_key"],
                    kind=row["kind"],
                    created_at=row["created_at"],
                )
                for row in tx_rows
            ]
            return self._to_customer(
                {
                    "customer_id": customer.customer_id,
                    "name": customer.name,
                    "phone": customer.phone,
                    "credit_limit": customer.limit,
                    "credit_used": customer.used,
                    "overdue": customer.overdue,
                },
                transactions=transactions,
            )

    def record_sale(
        self,
        shop_id: str,
        sale_id: str,
        customer_id: str,
        amount: float,
        idempotency_key: str,
    ) -> None:
        with self._lock, get_session() as session, session.begin():
            customer = self._get_customer(session, shop_id, customer_id)
            if customer is None:
                raise ValueError("Credit account not configured for customer")
            if customer.used + amount > customer.limit:
                raise ValueError("Credit limit exceeded")
            try:
                session.execute(
                    insert(credit_transactions).values(
                        shop_id=shop_id,
                        sale_id=sale_id,
                        customer_id=customer_id,
                        amount=amount,
                        idempotency_key=idempotency_key,
                        kind="sale",
                        created_at=datetime.now(UTC),
                    )
                )
            except IntegrityError:
                # Duplicate idempotency key for this tenant means already processed.
                return
            new_used = customer.used + amount
            session.execute(
                update(credit_customers)
                .where(and_(credit_customers.c.shop_id == shop_id, credit_customers.c.customer_id == customer_id))
                .values(credit_used=new_used, overdue=new_used > customer.limit)
            )

    def record_payment(self, shop_id: str, customer_id: str, amount: float, idempotency_key: str) -> CreditAccount:
        with self._lock, get_session() as session, session.begin():
            customer = self._get_customer(session, shop_id, customer_id)
            if customer is None:
                raise ValueError("Customer not found")
            try:
                session.execute(
                    insert(credit_transactions).values(
                        shop_id=shop_id,
                        sale_id=f"payment-{idempotency_key}",
                        customer_id=customer_id,
                        amount=amount,
                        idempotency_key=idempotency_key,
                        kind="payment",
                        created_at=datetime.now(UTC),
                    )
                )
            except IntegrityError:
                return CreditAccount(limit=customer.limit, used=customer.used)
            new_used = max(customer.used - amount, 0.0)
            session.execute(
                update(credit_customers)
                .where(and_(credit_customers.c.shop_id == shop_id, credit_customers.c.customer_id == customer_id))
                .values(credit_used=new_used, overdue=new_used > customer.limit)
            )
            return CreditAccount(limit=customer.limit, used=new_used)

    def reset(self) -> None:
        with self._lock, get_session() as session, session.begin():
            session.execute(delete(credit_transactions))
            session.execute(delete(credit_customers))
