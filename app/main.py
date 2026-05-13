import asyncio

from fastapi import FastAPI

from app.middleware.jwt_auth import JWTAuthMiddleware
from app.middleware.tenant_guard import TenantGuardMiddleware
from app.routes.analytics_router import router as analytics_router
from app.routes.auth_router import router as auth_router
from app.routes.credit_router import router as credit_router
from app.routes.inventory_router import router as inventory_router
from app.routes.sales_router import router as sales_router
from app.routes.shop_router import router as shop_router
from config import settings
from db.session import initialize_database
from db.outbox_worker import KraOutboxWorker
from dependencies import get_sales_service
from kra.etims_client import EtimsClient
from sales_api.sync_router import router as sales_sync_router

app = FastAPI(title="SSMCS Backend")
app.add_middleware(TenantGuardMiddleware)
app.add_middleware(JWTAuthMiddleware)

app.include_router(auth_router)
app.include_router(sales_router)
app.include_router(sales_sync_router)
app.include_router(inventory_router)
app.include_router(credit_router)
app.include_router(shop_router)
app.include_router(analytics_router)


@app.on_event("startup")
async def startup_outbox_worker() -> None:
    initialize_database()
    if not settings.enable_outbox_worker:
        return
    sales_service = get_sales_service()
    etims_client = EtimsClient(
        base_url=settings.kra_etims_base_url,
        timeout_seconds=settings.kra_request_timeout_seconds,
    )
    worker = KraOutboxWorker(
        repo=sales_service.sales_repo,
        etims_client=etims_client,
        poll_interval_seconds=settings.outbox_poll_interval_seconds,
        batch_size=settings.outbox_batch_size,
    )
    app.state.outbox_worker = worker
    app.state.outbox_task = asyncio.create_task(worker.run())


@app.on_event("shutdown")
async def shutdown_outbox_worker() -> None:
    worker = getattr(app.state, "outbox_worker", None)
    task = getattr(app.state, "outbox_task", None)
    if worker is None or task is None:
        return
    worker.request_stop()
    await task
    await worker.close()


@app.get("/health")
def health() -> dict[str, str]:
    return {"status": "ok"}
