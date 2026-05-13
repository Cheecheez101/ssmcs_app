from __future__ import annotations

from uuid import uuid4

from credit_api.service import CreditService
from inventory_api.service import InventoryService
from sales_api.models import OutboxEvent, SaleRecord, SalesRepository
from sales_api.schemas import CreateSaleRequest, SaleResponse


class SalesService:
    def __init__(
        self,
        sales_repo: SalesRepository,
        inventory_service: InventoryService,
        credit_service: CreditService,
    ) -> None:
        self.sales_repo = sales_repo
        self.inventory_service = inventory_service
        self.credit_service = credit_service

    def create_sale(
        self,
        shop_id: str,
        request: CreateSaleRequest,
        idempotency_key: str,
    ) -> SaleResponse:
        existing = self.sales_repo.get_by_idempotency(shop_id=shop_id, idempotency_key=idempotency_key)
        if existing:
            return SaleResponse(
                sale_id=existing.sale_id,
                shop_id=existing.shop_id,
                payment_method=existing.payment_method,
                total=existing.total,
                cached=True,
            )

        sale_id = str(uuid4())
        event_id = str(uuid4())
        line_items = [(item.sku, item.quantity, item.unit_price) for item in request.items]
        total = float(sum(item.quantity * item.unit_price for item in request.items))
        inventory_lines = [(item.sku, item.quantity) for item in request.items]

        sale = SaleRecord(
            sale_id=sale_id,
            shop_id=shop_id,
            customer_id=request.customer_id,
            payment_method=request.payment_method,
            total=total,
            line_items=line_items,
            idempotency_key=idempotency_key,
            created_at=self.sales_repo.now_utc(),
        )
        outbox = OutboxEvent(
            event_id=event_id,
            shop_id=shop_id,
            sale_id=sale_id,
            payload_json={"sale_id": sale_id, "shop_id": shop_id, "total": total},
        )
        self.sales_repo.create_sale_and_outbox(sale, outbox)

        try:
            self.inventory_service.decrement_stock(
                shop_id=shop_id,
                line_items=inventory_lines,
                idempotency_key=idempotency_key,
            )
            if request.payment_method == "credit":
                if not request.customer_id:
                    raise ValueError("customer_id is required for credit sales")
                self.credit_service.record_credit_sale(
                    shop_id=shop_id,
                    sale_id=sale_id,
                    customer_id=request.customer_id,
                    amount=total,
                    idempotency_key=idempotency_key,
                )
        except Exception:
            self.inventory_service.restore_stock(shop_id=shop_id, line_items=inventory_lines)
            self.sales_repo.rollback_sale_and_outbox(
                shop_id=shop_id,
                idempotency_key=idempotency_key,
                sale_id=sale_id,
                event_id=event_id,
            )
            raise

        return SaleResponse(
            sale_id=sale_id,
            shop_id=shop_id,
            payment_method=request.payment_method,
            total=total,
            cached=False,
        )
