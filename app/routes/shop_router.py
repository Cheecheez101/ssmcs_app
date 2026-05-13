from fastapi import APIRouter, Depends, Request

from app.middleware.rbac import require_roles
from dependencies import get_request_context, get_shop_service
from shop_api.schemas import ShopNameUpdateRequest, ShopResponse
from shop_api.service import ShopService

router = APIRouter(prefix="/shop", tags=["shop"])


@router.get("/name", response_model=ShopResponse)
def get_shop_name(
    request: Request,
    shop_service: ShopService = Depends(get_shop_service),
) -> ShopResponse:
    ctx = get_request_context(request)
    shop = shop_service.get_shop(ctx.shop_id)
    return ShopResponse(shop_id=shop.shop_id, name=shop.name)


@router.put("/name", response_model=ShopResponse)
def update_shop_name(
    payload: ShopNameUpdateRequest,
    request: Request,
    shop_service: ShopService = Depends(get_shop_service),
) -> ShopResponse:
    require_roles("manager", "owner")(request)
    ctx = get_request_context(request)
    shop = shop_service.update_shop_name(ctx.shop_id, payload.name)
    return ShopResponse(shop_id=shop.shop_id, name=shop.name)
