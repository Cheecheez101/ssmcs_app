from __future__ import annotations

from pydantic import BaseModel


class LowStockItemResponse(BaseModel):
    name: str
    quantity: int


class SaleSummaryResponse(BaseModel):
    id: str
    item_names: str
    amount: float
    payment_method: str
    created_at: str


class ActivityEntryResponse(BaseModel):
    title: str
    subtitle: str
    created_at: str
    kind: str


class DashboardResponse(BaseModel):
    shop_name: str
    today: str
    revenue_today: float
    revenue_yesterday: float
    sales_today: int
    items_sold_today: int
    credit_outstanding: float
    low_stock_items: list[LowStockItemResponse]
    recent_sales: list[SaleSummaryResponse]
    recent_activity: list[ActivityEntryResponse]


class ReportPointResponse(BaseModel):
    label: str
    value: float


class ReportTopItemResponse(BaseModel):
    name: str
    units: int


class ReportResponse(BaseModel):
    total_revenue: float
    total_tax_collected: float
    total_sales_count: int
    average_sale_value: float
    points: list[ReportPointResponse]
    top_selling_items: list[ReportTopItemResponse]
    category_totals: list[ReportPointResponse]
    brand_totals: list[ReportPointResponse]
