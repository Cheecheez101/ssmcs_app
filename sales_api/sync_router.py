from fastapi import APIRouter, Depends, Request

from app.middleware.rbac import require_roles
from dependencies import get_request_context, get_sync_service
from sales_api.sync_service import SyncBatchRequest, SyncBatchResponse, SyncService

router = APIRouter(prefix="/sales", tags=["sales-sync"])


@router.post("/sync", response_model=SyncBatchResponse)
def sync_sales(
    payload: SyncBatchRequest,
    request: Request,
    sync_service: SyncService = Depends(get_sync_service),
) -> SyncBatchResponse:
    require_roles("cashier", "manager", "owner")(request)
    ctx = get_request_context(request)
    results = sync_service.sync_batch(jwt_shop_id=ctx.shop_id, records=payload.records)
    return SyncBatchResponse(records=results)
