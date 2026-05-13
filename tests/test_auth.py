import pytest
from fastapi.testclient import TestClient

from app.main import app

client = TestClient(app)


def _token(shop_id: str, role: str) -> str:
    res = client.post("/auth/token", json={"shop_id": shop_id, "role": role, "subject": "u1"})
    assert res.status_code == 200
    return res.json()["access_token"]


def test_signup_then_login() -> None:
    signup = client.post(
        "/auth/signup",
        json={
            "identifier": "newcashier@ssmcs.local",
            "password": "password123",
            "shop_id": "shop-new",
            "role": "cashier",
        },
    )
    assert signup.status_code == 200
    assert signup.json()["access_token"]

    login = client.post("/auth/login", json={"phone": "newcashier@ssmcs.local", "password": "password123"})
    assert login.status_code == 200
    assert login.json()["access_token"]


def test_signup_rejects_identifier_reuse_across_shops() -> None:
    first_signup = client.post(
        "/auth/signup",
        json={
            "identifier": "owner-multi@ssmcs.local",
            "password": "password123",
            "shop_id": "shop-a",
            "role": "owner",
            "is_shop_admin": True,
        },
    )
    assert first_signup.status_code == 200

    second_signup = client.post(
        "/auth/signup",
        json={
            "identifier": "owner-multi@ssmcs.local",
            "password": "password123",
            "shop_id": "shop-b",
            "role": "owner",
            "is_shop_admin": True,
        },
    )
    assert second_signup.status_code == 409
    assert second_signup.json()["detail"] == "Identifier already belongs to another shop"


def test_signup_rejects_duplicate_shop_admin_registration() -> None:
    first_signup = client.post(
        "/auth/signup",
        json={
            "identifier": "shop-owner-1@ssmcs.local",
            "password": "password123",
            "shop_id": "shop-tenant",
            "role": "owner",
            "is_shop_admin": True,
        },
    )
    assert first_signup.status_code == 200

    second_signup = client.post(
        "/auth/signup",
        json={
            "identifier": "shop-owner-2@ssmcs.local",
            "password": "password123",
            "shop_id": "shop-tenant",
            "role": "owner",
            "is_shop_admin": True,
        },
    )
    assert second_signup.status_code == 409
    assert second_signup.json()["detail"] == "Shop ID already registered"


def test_shop_login_respects_explicit_shop_id() -> None:
    signup = client.post(
        "/auth/signup",
        json={
            "identifier": "shop-login@ssmcs.local",
            "password": "password123",
            "shop_id": "shop-login-a",
            "role": "owner",
            "is_shop_admin": True,
        },
    )
    assert signup.status_code == 200

    wrong_shop_login = client.post(
        "/auth/login",
        json={
            "phone": "shop-login@ssmcs.local",
            "password": "password123",
            "shop_id": "shop-login-b",
            "login_type": "shop",
        },
    )
    assert wrong_shop_login.status_code == 403
    assert wrong_shop_login.json()["detail"] == "Account does not belong to this shop"


def test_auth_required_for_protected_routes() -> None:
    res = client.post("/inventory/stock", json={"sku": "MILK-1L", "quantity": 10})
    assert res.status_code == 401


def test_rbac_blocks_unauthorized_role() -> None:
    token = _token("shop-a", "cashier")
    res = client.post(
        "/inventory/stock",
        json={"sku": "MILK-1L", "quantity": 10},
        headers={"Authorization": f"Bearer {token}"},
    )
    assert res.status_code == 403


def test_tenant_header_mismatch_is_rejected() -> None:
    token = _token("shop-a", "manager")
    res = client.post(
        "/inventory/stock",
        json={"sku": "MILK-1L", "quantity": 10},
        headers={"Authorization": f"Bearer {token}", "X-Shop-ID": "shop-b"},
    )
    assert res.status_code == 403


def test_owner_can_create_update_and_view_user_logs() -> None:
    owner_token = _token("shop-1", "owner")
    create = client.post(
        "/auth/users",
        json={
            "name": "Test Cashier",
            "phone": "0799991111",
            "email": "test.cashier@shop1.ssmcs.local",
            "password": "password123",
            "role": "cashier",
            "is_shop_admin": False,
        },
        headers={"Authorization": f"Bearer {owner_token}"},
    )
    assert create.status_code == 200
    user_id = create.json()["user_id"]

    update = client.patch(
        f"/auth/users/{user_id}",
        json={"role": "manager", "is_shop_admin": True},
        headers={"Authorization": f"Bearer {owner_token}"},
    )
    assert update.status_code == 200
    assert update.json()["role"] == "manager"

    logs = client.get(
        f"/auth/users/{user_id}/logs",
        headers={"Authorization": f"Bearer {owner_token}"},
    )
    assert logs.status_code == 200
    actions = [entry["action"] for entry in logs.json()]
    assert "USER_CREATED" in actions
    assert "USER_UPDATED" in actions


def test_non_admin_cannot_edit_users() -> None:
    owner_token = _token("shop-1", "owner")
    create = client.post(
        "/auth/users",
        json={
            "name": "No Edit User",
            "phone": "0799992222",
            "email": "no.edit@shop1.ssmcs.local",
            "password": "password123",
            "role": "cashier",
            "is_shop_admin": False,
        },
        headers={"Authorization": f"Bearer {owner_token}"},
    )
    assert create.status_code == 200
    user_id = create.json()["user_id"]

    cashier_token = _token("shop-1", "cashier")
    update = client.patch(
        f"/auth/users/{user_id}",
        json={"role": "auditor"},
        headers={"Authorization": f"Bearer {cashier_token}"},
    )
    assert update.status_code == 403


def test_shop_admin_flag_can_manage_users_even_with_non_manager_role() -> None:
    owner_token = _token("shop-admin-flag", "owner")
    create = client.post(
        "/auth/users",
        json={
            "name": "Flag Admin Target",
            "phone": "0799993333",
            "email": "flag.target@shop1.ssmcs.local",
            "password": "password123",
            "role": "cashier",
            "is_shop_admin": False,
        },
        headers={"Authorization": f"Bearer {owner_token}"},
    )
    assert create.status_code == 200
    user_id = create.json()["user_id"]

    admin_token_res = client.post(
        "/auth/token",
        json={
            "shop_id": "shop-admin-flag",
            "role": "cashier",
            "subject": "cashier-admin-subject",
            "is_shop_admin": True,
        },
    )
    assert admin_token_res.status_code == 200
    admin_token = admin_token_res.json()["access_token"]

    update = client.patch(
        f"/auth/users/{user_id}",
        json={"role": "manager"},
        headers={"Authorization": f"Bearer {admin_token}"},
    )
    assert update.status_code == 200
    assert update.json()["role"] == "manager"
