from __future__ import annotations

from fastapi import Request
from starlette.middleware.base import BaseHTTPMiddleware
from starlette.responses import JSONResponse


class TenantGuardMiddleware(BaseHTTPMiddleware):
    async def dispatch(self, request: Request, call_next):  # type: ignore[no-untyped-def]
        user = getattr(request.state, "user", None)
        if user is None:
            return await call_next(request)

        header_shop = request.headers.get("X-Shop-ID")
        if header_shop and header_shop != user.shop_id:
            return JSONResponse(status_code=403, content={"detail": "Shop header mismatch with token"})

        request.state.forward_headers = {
            "X-Shop-ID": user.shop_id,
            "X-User-Role": user.role,
        }
        return await call_next(request)
