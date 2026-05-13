from __future__ import annotations

from dataclasses import dataclass

import jwt
from fastapi import HTTPException, Request
from starlette.middleware.base import BaseHTTPMiddleware
from starlette.responses import JSONResponse

from config import settings


@dataclass(frozen=True)
class UserContext:
    subject: str | None
    shop_id: str
    role: str
    is_shop_admin: bool = False


def decode_bearer_token(authorization_header: str) -> UserContext:
    if not authorization_header.startswith("Bearer "):
        raise HTTPException(status_code=401, detail="Authorization header must be Bearer token")

    token = authorization_header.replace("Bearer ", "", 1).strip()
    try:
        claims = jwt.decode(
            token,
            settings.jwt_secret,
            algorithms=[settings.jwt_algorithm],
        )
    except jwt.PyJWTError as exc:
        raise HTTPException(status_code=401, detail="Invalid token") from exc

    role = claims.get("role")
    shop_id = claims.get("shop_id")
    if not role or not shop_id:
        raise HTTPException(status_code=401, detail="Token missing required claims")

    return UserContext(
        subject=claims.get("sub"),
        shop_id=str(shop_id),
        role=str(role),
        is_shop_admin=bool(claims.get("is_shop_admin", False)),
    )


class JWTAuthMiddleware(BaseHTTPMiddleware):
    def __init__(self, app, public_paths: set[str] | None = None):  # type: ignore[no-untyped-def]
        super().__init__(app)
        self.public_paths = public_paths or {"/health", "/auth/login", "/auth/token", "/auth/signup", "/docs", "/openapi.json"}

    async def dispatch(self, request: Request, call_next):  # type: ignore[no-untyped-def]
        if request.url.path in self.public_paths:
            return await call_next(request)

        try:
            authorization = request.headers.get("Authorization", "")
            request.state.user = decode_bearer_token(authorization)
        except HTTPException as exc:
            return JSONResponse(status_code=exc.status_code, content={"detail": exc.detail})

        return await call_next(request)
