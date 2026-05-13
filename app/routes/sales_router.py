from fastapi import APIRouter, Depends, Header, HTTPException, Request

from app.middleware.rbac import require_roles
from dependencies import (
    IdempotencyCache,
    get_idempotency_cache,
    get_request_context,
    get_sales_service,
)
from sales_api.schemas import CreateSaleRequest, SaleResponse
from sales_api.service import SalesService

router = APIRouter(prefix="/sales", tags=["sales"])


@router.post("", response_model=SaleResponse)
def create_sale(
    payload: CreateSaleRequest,
    request: Request,
    idempotency_key: str | None = Header(default=None, alias="Idempotency-Key"),
    sales_service: SalesService = Depends(get_sales_service),
    idempotency_cache: IdempotencyCache = Depends(get_idempotency_cache),
) -> SaleResponse:
    require_roles("cashier", "manager", "owner")(request)
    if not idempotency_key:
        raise HTTPException(status_code=400, detail="Idempotency-Key header is required")

    ctx = get_request_context(request)
    cache_key = f"sale:{ctx.shop_id}:{idempotency_key}"
    cached = idempotency_cache.get(cache_key)
    if cached:
        return SaleResponse(**cached, cached=True)

    try:
        response = sales_service.create_sale(shop_id=ctx.shop_id, request=payload, idempotency_key=idempotency_key)
    except ValueError as exc:
        raise HTTPException(status_code=422, detail=str(exc)) from exc

    idempotency_cache.set(cache_key, response.model_dump(exclude={"cached"}))
    return response
