from fastapi import APIRouter, HTTPException, Request

from auth_api.schemas import (
    LoginRequest,
    SignupRequest,
    TokenRequest,
    TokenResponse,
    UserCreate,
    UserLogEntry,
    UserSummary,
    UserUpdate,
)
from auth_api.service import (
    create_user,
    delete_user,
    issue_token,
    list_user_logs,
    list_users,
    login_service,
    sign_up,
    update_user,
)

router = APIRouter(prefix="/auth", tags=["auth"])


def _require_admin(request: Request) -> None:
    user = request.state.user
    if user.role in {"owner", "manager"} or getattr(user, "is_shop_admin", False):
        return
    raise HTTPException(status_code=403, detail="Admin role is required")


@router.post("/token", response_model=TokenResponse)
def create_token(request: TokenRequest) -> TokenResponse:
    return issue_token(request)


@router.post("/login", response_model=TokenResponse)
def login(request: LoginRequest) -> TokenResponse:
    return login_service(request)


@router.post("/signup", response_model=TokenResponse)
def create_account(request: SignupRequest) -> TokenResponse:
    return sign_up(request)


# User management (Staff)
@router.get("/users", response_model=list[UserSummary])
def get_shop_users(request: Request) -> list[UserSummary]:
    _require_admin(request)
    return list_users(request.state.user.shop_id)


@router.post("/users", response_model=UserSummary)
def add_user(request: Request, payload: UserCreate) -> UserSummary:
    _require_admin(request)
    return create_user(request.state.user.shop_id, payload, actor_user_id=request.state.user.subject or "system")


@router.patch("/users/{user_id}", response_model=UserSummary)
def update_shop_user(request: Request, user_id: str, payload: UserUpdate) -> UserSummary:
    _require_admin(request)
    return update_user(request.state.user.shop_id, user_id, payload, actor_user_id=request.state.user.subject or "system")


@router.delete("/users/{user_id}", status_code=204)
def delete_shop_user(request: Request, user_id: str) -> None:
    _require_admin(request)
    delete_user(request.state.user.shop_id, user_id, actor_user_id=request.state.user.subject or "system")


@router.get("/users/{user_id}/logs", response_model=list[UserLogEntry])
def get_user_logs(request: Request, user_id: str) -> list[UserLogEntry]:
    _require_admin(request)
    return list_user_logs(request.state.user.shop_id, user_id=user_id)
