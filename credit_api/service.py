from __future__ import annotations

from credit_api.models import CreditAccount, CreditCustomerRecord, CreditRepository


class CreditService:
    def __init__(self, repo: CreditRepository) -> None:
        self.repo = repo

    def set_limit(self, shop_id: str, customer_id: str, limit: float) -> CreditAccount:
        return self.repo.set_limit(shop_id, customer_id, limit)

    def get_account(self, shop_id: str, customer_id: str) -> CreditAccount:
        return self.repo.get_account(shop_id, customer_id)

    def list_customers(self, shop_id: str) -> list[CreditCustomerRecord]:
        return self.repo.list_customers(shop_id)

    def get_customer_detail(self, shop_id: str, customer_id: str) -> CreditCustomerRecord:
        return self.repo.get_customer_detail(shop_id, customer_id)

    def add_customer(self, shop_id: str, customer_id: str, name: str, phone: str, credit_limit: float) -> CreditCustomerRecord:
        return self.repo.add_customer(shop_id, customer_id, name, phone, credit_limit)

    def record_credit_sale(
        self,
        shop_id: str,
        sale_id: str,
        customer_id: str,
        amount: float,
        idempotency_key: str,
    ) -> None:
        self.repo.record_sale(
            shop_id=shop_id,
            sale_id=sale_id,
            customer_id=customer_id,
            amount=amount,
            idempotency_key=idempotency_key,
        )

    def record_payment(self, shop_id: str, customer_id: str, amount: float, idempotency_key: str) -> CreditAccount:
        return self.repo.record_payment(shop_id, customer_id, amount, idempotency_key)
