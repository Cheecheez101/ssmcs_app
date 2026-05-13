from __future__ import annotations

from collections import defaultdict
from datetime import datetime, timedelta, timezone

from fastapi import APIRouter, Depends, Query, Request

from dependencies import get_credit_service, get_inventory_service, get_request_context, get_sales_service, get_shop_service
from analytics_api.schemas import (
    ActivityEntryResponse,
    DashboardResponse,
    LowStockItemResponse,
    ReportPointResponse,
    ReportResponse,
    ReportTopItemResponse,
    SaleSummaryResponse,
)
from credit_api.service import CreditService
from inventory_api.service import InventoryService
from sales_api.service import SalesService
from shop_api.service import ShopService

router = APIRouter(prefix="/analytics", tags=["analytics"])


@router.get("/dashboard", response_model=DashboardResponse)
def dashboard(
    request: Request,
    sales_service: SalesService = Depends(get_sales_service),
    inventory_service: InventoryService = Depends(get_inventory_service),
    credit_service: CreditService = Depends(get_credit_service),
    shop_service: ShopService = Depends(get_shop_service),
) -> DashboardResponse:
    ctx = get_request_context(request)
    now = datetime.now(timezone.utc)
    today = datetime(now.year, now.month, now.day, tzinfo=timezone.utc)
    yesterday = today - timedelta(days=1)
    sales = sales_service.sales_repo.list_sales(ctx.shop_id)
    items = inventory_service.list_items(ctx.shop_id)
    customers = credit_service.list_customers(ctx.shop_id)
    shop = shop_service.get_shop(ctx.shop_id)
    catalog = {item.item_id: item for item in items}

    today_sales = [sale for sale in sales if sale.created_at >= today]
    yesterday_sales = [sale for sale in sales if yesterday <= sale.created_at < today]
    low_stock_items = [LowStockItemResponse(name=item.name, quantity=item.quantity) for item in items if item.quantity < 5]
    recent_activity = []
    for _, title, subtitle in inventory_service.repo.list_recent_activity(ctx.shop_id, limit=5):
        recent_activity.append(
            ActivityEntryResponse(
                title=title,
                subtitle=subtitle,
                created_at=now.replace(microsecond=0).isoformat().replace("+00:00", "Z"),
                kind="activity",
            )
        )
    recent_sales = [
        SaleSummaryResponse(
            id=sale.sale_id,
            item_names=", ".join((catalog[item_id].name if item_id in catalog else item_id) for item_id, _, _ in sale.line_items),
            amount=sale.total,
            payment_method=sale.payment_method,
            created_at=sale.created_at.replace(microsecond=0).isoformat().replace("+00:00", "Z"),
        )
        for sale in sales[:5]
    ]
    return DashboardResponse(
        shop_name=shop.name,
        today=today.replace(microsecond=0).isoformat().replace("+00:00", "Z"),
        revenue_today=sum(sale.total for sale in today_sales),
        revenue_yesterday=sum(sale.total for sale in yesterday_sales),
        sales_today=len(today_sales),
        items_sold_today=sum(sum(quantity for _, quantity, _ in sale.line_items) for sale in today_sales),
        credit_outstanding=sum(customer.used for customer in customers),
        low_stock_items=low_stock_items,
        recent_sales=recent_sales,
        recent_activity=recent_activity,
    )


@router.get("/reports", response_model=ReportResponse)
def reports(
    request: Request,
    range: str = Query(default="today", pattern="^(today|week|month)$"),
    sales_service: SalesService = Depends(get_sales_service),
    inventory_service: InventoryService = Depends(get_inventory_service),
) -> ReportResponse:
    ctx = get_request_context(request)
    now = datetime.now(timezone.utc)
    start = {
        "today": datetime(now.year, now.month, now.day, tzinfo=timezone.utc),
        "week": now - timedelta(days=6),
        "month": datetime(now.year, now.month, 1, tzinfo=timezone.utc),
    }[range]
    sales = sales_service.sales_repo.list_sales_since(ctx.shop_id, start)
    catalog = {item.item_id: item for item in inventory_service.list_items(ctx.shop_id)}
    points: dict[str, float] = defaultdict(float)
    category_totals: dict[str, float] = defaultdict(float)
    brand_totals: dict[str, float] = defaultdict(float)
    units: dict[str, int] = defaultdict(int)
    for sale in sales:
        label = sale.created_at.strftime("%H:00") if range == "today" else sale.created_at.strftime("%d %b")
        points[label] += sale.total
        for item_id, quantity, unit_price in sale.line_items:
            item = catalog.get(item_id)
            brand_label = item.name if item is not None else item_id
            category_label = item.category if item is not None else brand_label
            value = quantity * unit_price
            units[brand_label] += quantity
            category_totals[category_label] += value
            brand_totals[brand_label] += value
    top_items = sorted(units.items(), key=lambda entry: (-entry[1], entry[0]))[:5]
    revenue = sum(sale.total for sale in sales)
    return ReportResponse(
        total_revenue=revenue,
        total_tax_collected=revenue * 0.16,
        total_sales_count=len(sales),
        average_sale_value=0 if not sales else revenue / len(sales),
        points=[ReportPointResponse(label=label, value=value) for label, value in points.items()],
        top_selling_items=[ReportTopItemResponse(name=name, units=count) for name, count in top_items],
        category_totals=[ReportPointResponse(label=label, value=value) for label, value in category_totals.items()],
        brand_totals=[ReportPointResponse(label=label, value=value) for label, value in brand_totals.items()],
    )
