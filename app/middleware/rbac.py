from __future__ import annotations

from collections.abc import Callable

from fastapi import HTTPException, Request


def require_roles(*allowed_roles: str) -> Callable[[Request], None]:
    allowed = set(allowed_roles)

    def _guard(request: Request) -> None:
        user = getattr(request.state, "user", None)
        if user is None:
            raise HTTPException(status_code=401, detail="Missing user context")
        if user.role not in allowed and not getattr(user, "is_shop_admin", False):
            raise HTTPException(status_code=403, detail="Role is not allowed for this route")

    return _guard
