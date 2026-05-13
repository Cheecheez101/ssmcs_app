from enum import Enum
from pydantic import BaseModel, Field, model_validator


class LoginType(str, Enum):
    SHOP = "shop"
    USER = "user"


class TokenRequest(BaseModel):
    identifier: str | None = Field(default=None, min_length=1)
    password: str | None = Field(default=None, min_length=1)
    shop_id: str | None = Field(default=None, min_length=1)
    role: str | None = Field(default=None, min_length=1)
    subject: str | None = Field(default=None, min_length=1)
    user_id: str | None = Field(default=None)
    is_shop_admin: bool = Field(default=False)

    @model_validator(mode="after")
    def _validate_mode(self) -> "TokenRequest":
        if self.identifier is not None:
            if not self.password:
                raise ValueError("password is required when identifier is provided")
            return self
        if not self.shop_id or not self.role or not self.subject:
            raise ValueError("shop_id, role and subject are required when identifier is not provided")
        return self


class TokenResponse(BaseModel):
    access_token: str
    token_type: str = "bearer"
    role: str
    shop_id: str
    user_id: str | None = None


class LoginRequest(BaseModel):
    phone: str = Field(min_length=1)
    password: str = Field(min_length=1)
    shop_id: str | None = Field(default=None, min_length=1)
    login_type: LoginType = Field(default=LoginType.USER)


class SignupRequest(BaseModel):
    identifier: str = Field(min_length=1)
    password: str = Field(min_length=1)
    shop_id: str = Field(min_length=1)
    role: str = Field(default="cashier", min_length=1)
    subject: str | None = Field(default=None, min_length=1)
    is_shop_admin: bool = Field(default=False)
    name: str | None = Field(default=None, min_length=1)
    email: str | None = Field(default=None, min_length=3)


class UserSummary(BaseModel):
    user_id: str
    name: str
    phone: str
    email: str
    role: str
    is_active: bool = True
    is_shop_admin: bool = False
    last_login_at: str | None = None
    last_activity_at: str | None = None


class UserCreate(BaseModel):
    name: str = Field(min_length=1)
    phone: str
    email: str = Field(min_length=3)
    password: str
    role: str
    is_shop_admin: bool = False


class UserUpdate(BaseModel):
    name: str | None = Field(default=None, min_length=1)
    phone: str | None = Field(default=None, min_length=1)
    email: str | None = Field(default=None, min_length=3)
    password: str | None = Field(default=None, min_length=1)
    role: str | None = None
    is_active: bool | None = None
    is_shop_admin: bool | None = None


class UserLogEntry(BaseModel):
    id: str
    user_id: str
    actor_user_id: str
    action: str
    details: str
    timestamp: str
