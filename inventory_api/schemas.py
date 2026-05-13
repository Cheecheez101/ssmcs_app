from __future__ import annotations

from pydantic import BaseModel, Field


class StockUpdateRequest(BaseModel):
    sku: str = Field(min_length=1)
    quantity: int = Field(ge=0)


class StockResponse(BaseModel):
    shop_id: str
    sku: str
    quantity: int


class InventoryItemResponse(BaseModel):
    id: str
    category: str
    name: str
    unit: str
    price: float
    quantity: int
    is_favorite: bool
    vat_rate: float
    barcode: str | None = None


class InventoryItemCreateRequest(BaseModel):
    category: str = Field(min_length=1)
    name: str = Field(min_length=1)
    unit: str = Field(min_length=1)
    price: float = Field(gt=0)
    vat_rate: float = Field(gt=0)
    opening_stock: int = Field(ge=0)
    is_favorite: bool = False
    barcode: str | None = None


class InventoryItemUpdateRequest(BaseModel):
    category: str = Field(min_length=1)
    name: str = Field(min_length=1)
    unit: str = Field(min_length=1)
    price: float = Field(gt=0)
    vat_rate: float = Field(gt=0)
    is_favorite: bool = False
    barcode: str | None = None


class RestockRequest(BaseModel):
    quantity_to_add: int = Field(gt=0)


class SyncRecord(BaseModel):
    record_id: str
    version: int = Field(ge=0)
    client_ts: int = Field(ge=0)
    payload: dict


class SyncProcessResponse(BaseModel):
    record_id: str
    state: str
    retries: int
