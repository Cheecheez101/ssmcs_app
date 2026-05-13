from __future__ import annotations

from typing import Literal

from pydantic import BaseModel, Field


class SaleLineItem(BaseModel):
    sku: str = Field(min_length=1)
    quantity: int = Field(gt=0)
    unit_price: float = Field(gt=0)


class CreateSaleRequest(BaseModel):
    customer_id: str | None = None
    payment_method: Literal["cash", "credit", "mpesa"]
    items: list[SaleLineItem] = Field(min_length=1)


class SaleResponse(BaseModel):
    sale_id: str
    shop_id: str
    payment_method: str
    total: float
    cached: bool = False
