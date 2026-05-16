from enum import Enum
from pydantic import BaseModel, Field, model_validator
import re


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

    @model_validator(mode="after")
    def _validate_phone_and_password(self) -> "LoginRequest":
        phone = self.phone.strip()
        if not phone or len(phone) < 1:
            raise ValueError("Phone is required")
        password = self.password.strip()
        if not password or len(password) < 6:
            raise ValueError("Password must be at least 6 characters")
        if self.shop_id and len(self.shop_id.strip()) < 3:
            raise ValueError("Shop ID must be at least 3 characters")
        return self


class SignupRequest(BaseModel):
    identifier: str = Field(min_length=1)
    password: str = Field(min_length=1)
    shop_id: str = Field(min_length=1)
    role: str = Field(default="cashier", min_length=1)
    subject: str | None = Field(default=None, min_length=1)
    is_shop_admin: bool = Field(default=False)
    name: str | None = Field(default=None, min_length=1)
    email: str | None = Field(default=None, min_length=3)

    @model_validator(mode="after")
    def _validate_signup_fields(self) -> "SignupRequest":
        # Validate shop ID format
        shop_id = self.shop_id.strip()
        if len(shop_id) < 3 or len(shop_id) > 50:
            raise ValueError("Shop ID must be between 3 and 50 characters")
        if not re.match(r"^[a-zA-Z0-9_-]+$", shop_id):
            raise ValueError("Shop ID can only contain letters, numbers, hyphens, and underscores")
        
        # Validate identifier (email or phone)
        identifier = self.identifier.strip()
        if "@" in identifier:
            if not re.match(r"^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}$", identifier):
                raise ValueError("Invalid email format")
        else:
            if not re.match(r"^[+]?[0-9\s\-()]{7,}$", identifier):
                raise ValueError("Invalid phone number format (minimum 7 digits)")
        
        # Validate password strength (minimum length only)
        password = self.password.strip()
        if len(password) < 8:
            raise ValueError("Password must be at least 8 characters")

        return self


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

    @model_validator(mode="after")
    def _validate_user_create(self) -> "UserCreate":
        # Validate phone
        phone = self.phone.strip()
        if not re.match(r"^[+]?[0-9\s\-()]{7,}$", phone):
            raise ValueError("Invalid phone number format")
        
        # Validate email
        email = self.email.strip()
        if not re.match(r"^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}$", email):
            raise ValueError("Invalid email format")
        
        # Validate password
        password = self.password.strip()
        if len(password) < 8:
            raise ValueError("Password must be at least 8 characters")
        # relaxed: only enforce minimum length for compatibility with existing clients
        
        return self


class UserUpdate(BaseModel):
    name: str | None = Field(default=None, min_length=1)
    phone: str | None = Field(default=None, min_length=1)
    email: str | None = Field(default=None, min_length=3)
    password: str | None = Field(default=None, min_length=1)
    role: str | None = None
    is_active: bool | None = None
    is_shop_admin: bool | None = None

    @model_validator(mode="after")
    def _validate_user_update(self) -> "UserUpdate":
        if self.phone is not None:
            phone = self.phone.strip()
            if not re.match(r"^[+]?[0-9\s\-()]{7,}$", phone):
                raise ValueError("Invalid phone number format")
        
        if self.email is not None:
            email = self.email.strip()
            if not re.match(r"^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}$", email):
                raise ValueError("Invalid email format")
        
        if self.password is not None:
            password = self.password.strip()
            if len(password) < 8:
                raise ValueError("Password must be at least 8 characters")
        
        return self


class UserLogEntry(BaseModel):
    id: str
    user_id: str
    actor_user_id: str
    action: str
    details: str
    timestamp: str
