from __future__ import annotations

from datetime import UTC, datetime, timedelta, timezone
from uuid import uuid4

import jwt
from fastapi import HTTPException
from sqlalchemy import and_, delete, func, insert, or_, select, update

from auth_api.password_utils import hash_password, verify_password
from auth_api.schemas import (
    LoginRequest,
    LoginType,
    SignupRequest,
    TokenRequest,
    TokenResponse,
    UserCreate,
    UserLogEntry,
    UserSummary,
    UserUpdate,
)
from config import settings
from db.schema import auth_users, user_logs
from db.session import get_session

_ALLOWED_ROLES = {"owner", "manager", "cashier", "auditor"}


def login_service(payload: LoginRequest) -> TokenResponse:
    now = datetime.now(timezone.utc)
    normalized_identifier = _normalize_identifier(payload.phone)
    requested_shop_id = _normalize_shop_id(payload.shop_id) if payload.shop_id else None
    with get_session() as session, session.begin():
        user = _find_user_by_identifier(session, normalized_identifier)
        if payload.login_type == LoginType.SHOP:
            if user is None or not verify_password(payload.password, user["password"]) or not bool(user["is_shop_admin"]):
                raise HTTPException(status_code=401, detail="Invalid shop credentials")
            if requested_shop_id and user["shop_id"] != requested_shop_id:
                raise HTTPException(status_code=403, detail="Account does not belong to this shop")
        else:
            if user is None or not verify_password(payload.password, user["password"]):
                raise HTTPException(status_code=401, detail="Invalid user credentials")
            if requested_shop_id and user["shop_id"] != requested_shop_id:
                raise HTTPException(status_code=403, detail="User does not belong to this shop")
            if not bool(user["is_active"]):
                raise HTTPException(status_code=403, detail="Account is deactivated")

        session.execute(
            update(auth_users)
            .where(auth_users.c.user_id == user["user_id"])
            .values(last_login_at=now, last_activity_at=now)
        )
        _record_log(
            session=session,
            user_id=user["user_id"],
            actor_user_id=user["user_id"],
            action="USER_LOGIN",
            details=f"Login via {payload.login_type.value}",
            now=now,
        )
        claims = _claims_from_user(user, now)
    encoded = jwt.encode(claims, settings.jwt_secret, algorithm=settings.jwt_algorithm)
    return TokenResponse(
        access_token=encoded,
        role=str(claims["role"]),
        shop_id=str(claims["shop_id"]),
        user_id=str(claims["sub"]),
    )


def issue_token(payload: TokenRequest) -> TokenResponse:
    now = datetime.now(timezone.utc)
    if payload.identifier is not None:
        with get_session() as session:
            user = _find_user_by_identifier(session, _normalize_identifier(payload.identifier))
            if user is None or not verify_password(payload.password, user["password"]):
                raise HTTPException(status_code=401, detail="Invalid credentials")
            claims = _claims_from_user(user, now)
    else:
        claims = _claims_from_fields(
            subject=payload.subject or "",
            shop_id=payload.shop_id or "",
            role=payload.role or "cashier",
            is_shop_admin=payload.is_shop_admin,
            now=now,
        )
    encoded = jwt.encode(claims, settings.jwt_secret, algorithm=settings.jwt_algorithm)
    return TokenResponse(
        access_token=encoded,
        role=str(claims["role"]),
        shop_id=str(claims["shop_id"]),
        user_id=str(claims["sub"]),
    )


def sign_up(payload: SignupRequest) -> TokenResponse:
    normalized_identifier = _normalize_identifier(payload.identifier)
    normalized_shop_id = _normalize_shop_id(payload.shop_id)
    _validate_role(payload.role)
    with get_session() as session, session.begin():
        existing = _find_user_by_identifier(session, normalized_identifier)
        if existing is not None:
            if existing["shop_id"] != normalized_shop_id:
                raise HTTPException(
                    status_code=409,
                    detail="Identifier already belongs to another shop",
                )
            raise HTTPException(status_code=409, detail="Account already exists")

        if payload.is_shop_admin:
            admin_exists = session.execute(
                select(auth_users.c.user_id).where(
                    and_(
                        auth_users.c.shop_id == normalized_shop_id,
                        auth_users.c.is_shop_admin.is_(True),
                    )
                )
            ).first()
            if admin_exists is not None:
                raise HTTPException(status_code=409, detail="Shop ID already registered")

        user_id = payload.subject or f"user-{uuid4().hex[:12]}"
        now = datetime.now(timezone.utc)
        session.execute(
            insert(auth_users).values(
                user_id=user_id,
                name=(payload.name or payload.identifier).strip(),
                phone=normalized_identifier,
                email=_normalize_identifier(payload.email or payload.identifier),
                password=hash_password(payload.password),
                shop_id=normalized_shop_id,
                role=payload.role,
                subject=user_id,
                is_shop_admin=payload.is_shop_admin,
                is_active=True,
                last_login_at=None,
                last_activity_at=now,
            )
        )
        _record_log(
            session=session,
            user_id=user_id,
            actor_user_id=user_id,
            action="USER_SIGNED_UP",
            details=f"Role={payload.role}",
            now=now,
        )
        claims = _claims_from_fields(
            subject=user_id,
            shop_id=normalized_shop_id,
            role=payload.role,
            is_shop_admin=payload.is_shop_admin,
            now=now,
        )
    encoded = jwt.encode(claims, settings.jwt_secret, algorithm=settings.jwt_algorithm)
    return TokenResponse(
        access_token=encoded,
        role=str(claims["role"]),
        shop_id=str(claims["shop_id"]),
        user_id=str(claims["sub"]),
    )


def list_users(shop_id: str) -> list[UserSummary]:
    with get_session() as session:
        rows = session.execute(
            select(auth_users).where(auth_users.c.shop_id == _normalize_shop_id(shop_id))
        ).mappings().all()
    users = [_to_user_summary(row) for row in rows]
    return sorted(users, key=lambda u: (u.role != "owner", u.name.lower()))


def create_user(shop_id: str, payload: UserCreate, actor_user_id: str) -> UserSummary:
    _validate_role(payload.role)
    normalized_phone = _normalize_identifier(payload.phone)
    normalized_email = _normalize_identifier(payload.email)
    with get_session() as session, session.begin():
        _ensure_unique_contacts(session, normalized_phone, normalized_email)
        user_id = f"user-{uuid4().hex[:12]}"
        now = datetime.now(timezone.utc)
        session.execute(
            insert(auth_users).values(
                user_id=user_id,
                name=payload.name.strip(),
                phone=normalized_phone,
                email=normalized_email,
                password=hash_password(payload.password),
                role=payload.role,
                shop_id=_normalize_shop_id(shop_id),
                subject=user_id,
                is_shop_admin=payload.is_shop_admin,
                is_active=True,
                last_login_at=None,
                last_activity_at=now,
            )
        )
        _record_log(
            session=session,
            user_id=user_id,
            actor_user_id=actor_user_id,
            action="USER_CREATED",
            details=f"Name={payload.name.strip()} Role={payload.role}",
            now=now,
        )
        row = session.execute(select(auth_users).where(auth_users.c.user_id == user_id)).mappings().one()
        return _to_user_summary(row)


def update_user(shop_id: str, user_id: str, payload: UserUpdate, actor_user_id: str) -> UserSummary:
    now = datetime.now(timezone.utc)
    with get_session() as session, session.begin():
        target = session.execute(
            select(auth_users).where(auth_users.c.user_id == user_id)
        ).mappings().first()
        if not target:
            raise HTTPException(status_code=404, detail="User not found")
        if target["shop_id"] != _normalize_shop_id(shop_id):
            raise HTTPException(status_code=403, detail="User does not belong to this shop")

        changed_fields: list[str] = []
        values: dict[str, object] = {}

        if payload.name is not None:
            values["name"] = payload.name.strip()
            changed_fields.append("name")
        if payload.phone is not None:
            normalized_phone = _normalize_identifier(payload.phone)
            _ensure_unique_contacts(
                session,
                normalized_phone,
                _normalize_identifier(str(target["email"])),
                exclude_user_id=user_id,
            )
            values["phone"] = normalized_phone
            changed_fields.append("phone")
        if payload.email is not None:
            normalized_email = _normalize_identifier(payload.email)
            _ensure_unique_contacts(
                session,
                _normalize_identifier(str(target["phone"])),
                normalized_email,
                exclude_user_id=user_id,
            )
            values["email"] = normalized_email
            changed_fields.append("email")
        if payload.password is not None:
            values["password"] = hash_password(payload.password)
            changed_fields.append("password")
        if payload.role is not None:
            _validate_role(payload.role)
            values["role"] = payload.role
            changed_fields.append("role")
        if payload.is_active is not None:
            values["is_active"] = payload.is_active
            changed_fields.append("is_active")
        if payload.is_shop_admin is not None:
            values["is_shop_admin"] = payload.is_shop_admin
            changed_fields.append("is_shop_admin")

        if changed_fields:
            values["last_activity_at"] = now
            session.execute(
                update(auth_users).where(auth_users.c.user_id == user_id).values(**values)
            )
            _record_log(
                session=session,
                user_id=user_id,
                actor_user_id=actor_user_id,
                action="USER_UPDATED",
                details=f"Changed: {', '.join(changed_fields)}",
                now=now,
            )

        updated = session.execute(select(auth_users).where(auth_users.c.user_id == user_id)).mappings().one()
        return _to_user_summary(updated)


def delete_user(shop_id: str, user_id: str, actor_user_id: str) -> None:
    with get_session() as session, session.begin():
        target = session.execute(select(auth_users).where(auth_users.c.user_id == user_id)).mappings().first()
        if target is None:
            raise HTTPException(status_code=404, detail="User not found")
        if target["shop_id"] != _normalize_shop_id(shop_id):
            raise HTTPException(status_code=403, detail="User does not belong to this shop")
        _record_log(
            session=session,
            user_id=user_id,
            actor_user_id=actor_user_id,
            action="USER_DELETED",
            details=f"Deleted user {target['name']}",
            now=datetime.now(timezone.utc),
        )
        session.execute(delete(auth_users).where(auth_users.c.user_id == user_id))


def list_user_logs(shop_id: str, user_id: str | None = None) -> list[UserLogEntry]:
    with get_session() as session:
        user_rows = session.execute(
            select(auth_users.c.user_id).where(auth_users.c.shop_id == _normalize_shop_id(shop_id))
        ).all()
        visible_user_ids = {row[0] for row in user_rows}
        if user_id:
            if user_id not in visible_user_ids:
                raise HTTPException(status_code=404, detail="User not found")
            visible_user_ids = {user_id}
        if not visible_user_ids:
            return []
        rows = session.execute(
            select(user_logs).where(user_logs.c.user_id.in_(visible_user_ids)).order_by(user_logs.c.timestamp.desc())
        ).mappings().all()
    return [
        UserLogEntry(
            id=str(entry["log_ref"]),
            user_id=str(entry["user_id"]),
            actor_user_id=str(entry["actor_user_id"]),
            action=str(entry["action"]),
            details=str(entry["details"]),
            timestamp=entry["timestamp"].isoformat(),
        )
        for entry in rows
    ]


def _claims_from_user(user: dict[str, object], now: datetime) -> dict[str, object]:
    return _claims_from_fields(
        subject=str(user["subject"]),
        shop_id=str(user["shop_id"]),
        role=str(user["role"]),
        is_shop_admin=bool(user.get("is_shop_admin", False)),
        now=now,
    )


def _claims_from_fields(
    *,
    subject: str,
    shop_id: str,
    role: str,
    is_shop_admin: bool = False,
    now: datetime,
) -> dict[str, object]:
    return {
        "sub": subject,
        "shop_id": _normalize_shop_id(shop_id),
        "role": role,
        "is_shop_admin": bool(is_shop_admin),
        "iat": int(now.timestamp()),
        "exp": int((now + timedelta(minutes=settings.token_expiry_minutes)).timestamp()),
    }


def _normalize_identifier(value: str) -> str:
    return value.strip().lower()


def _normalize_shop_id(value: str) -> str:
    return value.strip().lower()


def _find_user_by_identifier(session, identifier: str) -> dict[str, object] | None:
    row = session.execute(
        select(auth_users).where(
            or_(auth_users.c.phone == identifier, auth_users.c.email == identifier)
        )
    ).mappings().first()
    if row is None:
        return None
    return dict(row)


def _to_user_summary(user: dict[str, object]) -> UserSummary:
    last_login_at = user.get("last_login_at")
    last_activity_at = user.get("last_activity_at")
    return UserSummary(
        user_id=str(user["user_id"]),
        name=str(user["name"]),
        phone=str(user["phone"]),
        email=str(user["email"]),
        role=str(user["role"]),
        is_active=bool(user.get("is_active", True)),
        is_shop_admin=bool(user.get("is_shop_admin", False)),
        last_login_at=last_login_at.isoformat() if isinstance(last_login_at, datetime) else None,
        last_activity_at=last_activity_at.isoformat() if isinstance(last_activity_at, datetime) else None,
    )


def _validate_role(role: str) -> None:
    if role not in _ALLOWED_ROLES:
        raise HTTPException(status_code=400, detail=f"Unsupported role: {role}")


def _ensure_unique_contacts(session, phone: str, email: str, exclude_user_id: str | None = None) -> None:
    conditions = [or_(auth_users.c.phone == phone, auth_users.c.email == email)]
    if exclude_user_id is not None:
        conditions.append(auth_users.c.user_id != exclude_user_id)
    row = session.execute(select(auth_users.c.user_id).where(and_(*conditions)).limit(1)).first()
    if row is None:
        return
    existing = session.execute(select(auth_users).where(auth_users.c.user_id == row[0])).mappings().one()
    if _normalize_identifier(str(existing["phone"])) == phone:
        raise HTTPException(status_code=400, detail="Phone number already exists")
    raise HTTPException(status_code=400, detail="Email already exists")


def _record_log(*, session, user_id: str, actor_user_id: str, action: str, details: str, now: datetime) -> None:
    next_id = session.execute(select(func.coalesce(func.max(user_logs.c.id), 0) + 1)).scalar_one()
    session.execute(
        insert(user_logs).values(
            id=int(next_id),
            log_ref=f"log-{int(next_id)}",
            user_id=user_id,
            actor_user_id=actor_user_id,
            action=action,
            details=details,
            timestamp=now,
        )
    )


def reset_auth_state() -> None:
    with get_session() as session, session.begin():
        session.execute(delete(user_logs))
        session.execute(delete(auth_users))
