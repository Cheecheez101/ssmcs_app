import pytest
from fastapi.testclient import TestClient
from app.main import app
from dependencies import reset_runtime_state


client = TestClient(app)


def _token(shop_id: str, role: str) -> str:
    """Get authentication token for testing."""
    res = client.post("/auth/token", json={"shop_id": shop_id, "role": role, "subject": "u1"})
    assert res.status_code == 200
    return res.json()["access_token"]


@pytest.fixture
def auth_headers():
    """Fixture providing authentication headers."""
    token = _token("shop-1", "owner")
    return {"Authorization": f"Bearer {token}"}


@pytest.fixture(autouse=True)
def cleanup():
    """Reset runtime state before each test."""
    reset_runtime_state()
    yield


def test_get_shop_name(auth_headers):
    """Test retrieving shop name."""
    response = client.get("/shop/name", headers=auth_headers)
    assert response.status_code == 200
    data = response.json()
    assert data["shop_id"] == "shop-1"
    assert data["name"] == "shop-1"


def test_update_shop_name(auth_headers):
    """Test updating shop name."""
    response = client.put(
        "/shop/name",
        headers=auth_headers,
        json={"name": "Updated Mart"}
    )
    assert response.status_code == 200
    data = response.json()
    assert data["shop_id"] == "shop-1"
    assert data["name"] == "Updated Mart"


def test_get_shop_name_after_update(auth_headers):
    """Test retrieving shop name after update."""
    # Update shop name
    client.put(
        "/shop/name",
        headers=auth_headers,
        json={"name": "New Shop Name"}
    )
    
    # Get shop name
    response = client.get("/shop/name", headers=auth_headers)
    assert response.status_code == 200
    data = response.json()
    assert data["name"] == "New Shop Name"


def test_update_shop_name_requires_manager_role():
    """Test that updating shop name requires manager/owner role."""
    token = _token("shop-1", "cashier")  # Non-manager role
    headers = {"Authorization": f"Bearer {token}"}
    
    response = client.put(
        "/shop/name",
        headers=headers,
        json={"name": "Updated Mart"}
    )
    assert response.status_code == 403


def test_shop_name_persists_across_requests(auth_headers):
    """Test that shop name persists across multiple requests."""
    # Update shop name
    new_name = "Persistent Mart"
    client.put(
        "/shop/name",
        headers=auth_headers,
        json={"name": new_name}
    )
    
    # Verify it persists
    for _ in range(3):
        response = client.get("/shop/name", headers=auth_headers)
        assert response.json()["name"] == new_name


def test_dashboard_reflects_updated_shop_name(auth_headers):
    """Test that dashboard returns updated shop name."""
    # Update shop name
    new_name = "My New Shop"
    client.put(
        "/shop/name",
        headers=auth_headers,
        json={"name": new_name}
    )
    
    # Get dashboard and verify shop name
    response = client.get("/analytics/dashboard", headers=auth_headers)
    assert response.status_code == 200
    data = response.json()
    assert data["shop_name"] == new_name


def test_inventory_stock_tracking(auth_headers):
    """Test that inventory items have proper stock tracking."""
    # Add an item first (no seeded inventory expected).
    create = client.post(
        "/inventory/items",
        headers=auth_headers,
        json={
            "category": "Tracking",
            "name": "Tracked Item",
            "unit": "pcs",
            "price": 10.0,
            "vat_rate": 16.0,
            "opening_stock": 3,
        },
    )
    assert create.status_code == 200

    # Get current items
    response = client.get("/inventory/items", headers=auth_headers)
    assert response.status_code == 200
    items = response.json()

    # Verify items have quantity field
    assert len(items) > 0
    for item in items:
        assert "quantity" in item
        assert isinstance(item["quantity"], int)
        assert item["quantity"] >= 0


def test_add_item_with_stock(auth_headers):
    """Test adding new item with initial stock."""
    response = client.post(
        "/inventory/items",
        headers=auth_headers,
        json={
            "category": "Test Category",
            "name": "Test Item",
            "unit": "pcs",
            "price": 100.0,
            "vat_rate": 16.0,
            "opening_stock": 50,
        }
    )
    assert response.status_code == 200
    data = response.json()
    assert data["name"] == "Test Item"
    assert data["quantity"] == 50  # Opening stock should be tracked


def test_restock_item_updates_quantity(auth_headers):
    """Test that restocking updates inventory quantity."""
    # Add initial item
    add_response = client.post(
        "/inventory/items",
        headers=auth_headers,
        json={
            "category": "Test",
            "name": "Restock Test",
            "unit": "pcs",
            "price": 50.0,
            "vat_rate": 16.0,
            "opening_stock": 10,
        }
    )
    item_id = add_response.json()["id"]
    
    # Restock
    restock_response = client.post(
        f"/inventory/items/{item_id}/restock",
        headers=auth_headers,
        json={"quantity_to_add": 20}
    )
    assert restock_response.status_code == 200
    assert restock_response.json()["quantity"] == 30


if __name__ == "__main__":
    pytest.main([__file__, "-v"])
