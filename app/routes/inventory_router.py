from fastapi import APIRouter, Depends, Request, HTTPException

from app.middleware.rbac import require_roles
from dependencies import get_inventory_service, get_offline_sync_service, get_request_context
from inventory_api.schemas import (
    InventoryItemCreateRequest,
    InventoryItemResponse,
    InventoryItemUpdateRequest,
    RestockRequest,
    StockResponse,
    StockUpdateRequest,
    SyncProcessResponse,
    SyncRecord,
)
from inventory_api.service import InventoryService, OfflineSyncService

router = APIRouter(prefix="/inventory", tags=["inventory"])


def _to_response(item) -> InventoryItemResponse:
    return InventoryItemResponse(
        id=item.item_id,
        category=item.category,
        name=item.name,
        unit=item.unit,
        price=item.price,
        quantity=item.quantity,
        is_favorite=item.is_favorite,
        vat_rate=item.vat_rate,
        barcode=item.barcode,
    )


@router.post("/stock", response_model=StockResponse)
def set_stock(
    payload: StockUpdateRequest,
    request: Request,
    inventory_service: InventoryService = Depends(get_inventory_service),
) -> StockResponse:
    require_roles("manager", "owner")(request)
    ctx = get_request_context(request)
    qty = inventory_service.set_stock(ctx.shop_id, payload.sku, payload.quantity)
    return StockResponse(shop_id=ctx.shop_id, sku=payload.sku, quantity=qty)


@router.get("/stock/{sku}", response_model=StockResponse)
def get_stock(
    sku: str,
    request: Request,
    inventory_service: InventoryService = Depends(get_inventory_service),
) -> StockResponse:
    ctx = get_request_context(request)
    qty = inventory_service.get_stock(ctx.shop_id, sku)
    return StockResponse(shop_id=ctx.shop_id, sku=sku, quantity=qty)


@router.get("/categories", response_model=list[str])
def list_categories(
    request: Request,
    inventory_service: InventoryService = Depends(get_inventory_service),
) -> list[str]:
    ctx = get_request_context(request)
    return inventory_service.list_categories(ctx.shop_id)


@router.get("/items", response_model=list[InventoryItemResponse])
def list_items(
    request: Request,
    inventory_service: InventoryService = Depends(get_inventory_service),
) -> list[InventoryItemResponse]:
    ctx = get_request_context(request)
    return [_to_response(item) for item in inventory_service.list_items(ctx.shop_id)]


@router.post("/items", response_model=InventoryItemResponse)
def add_item(
    payload: InventoryItemCreateRequest,
    request: Request,
    inventory_service: InventoryService = Depends(get_inventory_service),
) -> InventoryItemResponse:
    require_roles("manager", "owner")(request)
    ctx = get_request_context(request)
    item_id = payload.name.upper().replace(" ", "-")
    item = inventory_service.add_item(
        ctx.shop_id,
        item_id=item_id,
        category=payload.category,
        name=payload.name,
        unit=payload.unit,
        price=payload.price,
        vat_rate=payload.vat_rate,
        opening_stock=payload.opening_stock,
        is_favorite=payload.is_favorite,
        barcode=payload.barcode,
    )
    return _to_response(item)


@router.put("/items/{item_id}", response_model=InventoryItemResponse)
def update_item(
    item_id: str,
    payload: InventoryItemUpdateRequest,
    request: Request,
    inventory_service: InventoryService = Depends(get_inventory_service),
) -> InventoryItemResponse:
    require_roles("manager", "owner")(request)
    ctx = get_request_context(request)
    item = inventory_service.update_item(
        ctx.shop_id,
        item_id=item_id,
        category=payload.category,
        name=payload.name,
        unit=payload.unit,
        price=payload.price,
        vat_rate=payload.vat_rate,
        is_favorite=payload.is_favorite,
        barcode=payload.barcode,
    )
    return _to_response(item)


@router.delete("/items/{item_id}", status_code=204)
def delete_item(
    item_id: str,
    request: Request,
    inventory_service: InventoryService = Depends(get_inventory_service),
) -> None:
    require_roles("manager", "owner")(request)
    ctx = get_request_context(request)
    success = inventory_service.delete_item(ctx.shop_id, item_id)
    if not success:
        raise HTTPException(status_code=404, detail="Item not found")


@router.post("/items/{item_id}/restock", response_model=InventoryItemResponse)
def restock_item(
    item_id: str,
    payload: RestockRequest,
    request: Request,
    inventory_service: InventoryService = Depends(get_inventory_service),
) -> InventoryItemResponse:
    require_roles("manager", "owner")(request)
    ctx = get_request_context(request)
    item = inventory_service.restock_item(ctx.shop_id, item_id, payload.quantity_to_add)
    return _to_response(item)


@router.post("/items/{item_id}/favorite", response_model=InventoryItemResponse)
def toggle_favorite(
    item_id: str,
    request: Request,
    inventory_service: InventoryService = Depends(get_inventory_service),
) -> InventoryItemResponse:
    require_roles("manager", "owner")(request)
    ctx = get_request_context(request)
    item = inventory_service.toggle_favorite(ctx.shop_id, item_id)
    return _to_response(item)


@router.post("/sync/enqueue", response_model=SyncProcessResponse)
def enqueue_sync(
    record: SyncRecord,
    request: Request,
    sync_service: OfflineSyncService = Depends(get_offline_sync_service),
) -> SyncProcessResponse:
    require_roles("manager", "owner", "cashier")(request)
    sync_service.enqueue(record)
    return SyncProcessResponse(record_id=record.record_id, state="queued", retries=0)
