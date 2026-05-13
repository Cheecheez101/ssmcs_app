from __future__ import annotations

import base64
import hashlib
import hmac
import json
import os
from dataclasses import dataclass
from datetime import UTC, datetime
from decimal import Decimal, ROUND_HALF_UP
from threading import Lock
from typing import Any

_SEQ_LOCK = Lock()
_SEQ_BY_SHOP: dict[str, int] = {}


class InvoiceBuildError(ValueError):
    pass


@dataclass(frozen=True)
class Shop:
    shop_name: str
    seller_PIN: str


def build_kra_payload(sale: Any, sale_items: list[Any], shop: Shop) -> dict[str, Any]:
    if not getattr(sale, "sale_id", None):
        raise InvoiceBuildError("sale_id is required")
    if not getattr(sale, "shop_id", None):
        raise InvoiceBuildError("shop_id is required")
    if not getattr(shop, "shop_name", None):
        raise InvoiceBuildError("shop_name is required")
    if not getattr(shop, "seller_PIN", None):
        raise InvoiceBuildError("seller_PIN is required")

    device_id = os.getenv("KRA_DEVICE_ID")
    signing_key = os.getenv("KRA_SIGNING_KEY")
    if not device_id:
        raise InvoiceBuildError("KRA_DEVICE_ID is required")
    if not signing_key:
        raise InvoiceBuildError("KRA_SIGNING_KEY is required")

    invoice_number = _next_invoice_number(str(sale.shop_id))
    invoice_date = _to_utc_iso(getattr(sale, "created_at", None) or datetime.now(UTC))
    normalized_items = [_normalize_item(item) for item in sale_items]
    if not normalized_items:
        raise InvoiceBuildError("at least one sale item is required")

    body_items: list[dict[str, Any]] = []
    total_exclusive = Decimal("0.00")
    total_tax = Decimal("0.00")
    total_inclusive = Decimal("0.00")
    for item in normalized_items:
        quantity = _round_decimal(item["quantity"])
        unit_price = _round_decimal(item["unit_price"])
        tax_rate = _round_decimal(item.get("tax_rate", Decimal("0.16")))

        exclusive = _round_decimal(quantity * unit_price)
        tax_amount = _round_decimal(exclusive * tax_rate)
        inclusive = _round_decimal(exclusive + tax_amount)
        body_items.append(
            {
                "description": item["description"],
                "quantity": float(quantity),
                "unitPrice": float(unit_price),
                "taxRate": float(tax_rate),
                "taxAmount": float(tax_amount),
                "totalAmount": float(inclusive),
            }
        )
        total_exclusive += exclusive
        total_tax += tax_amount
        total_inclusive += inclusive

    payload_without_signature: dict[str, Any] = {
        "invoiceNumber": invoice_number,
        "invoiceDate": invoice_date,
        "sellerName": shop.shop_name,
        "sellerPIN": shop.seller_PIN,
        "items": body_items,
        "totalExclusive": float(_round_decimal(total_exclusive)),
        "totalTax": float(_round_decimal(total_tax)),
        "totalInclusive": float(_round_decimal(total_inclusive)),
        "deviceId": device_id,
        "qrCode": _build_qr_code(invoice_number, shop.seller_PIN, total_inclusive, invoice_date),
    }
    signature = _build_signature(payload_without_signature, signing_key=signing_key)
    payload_without_signature["signature"] = signature
    return payload_without_signature


def _normalize_item(item: Any) -> dict[str, Decimal | str]:
    if isinstance(item, tuple) and len(item) == 3:
        description, quantity, unit_price = item
        tax_rate = Decimal("0.16")
    elif isinstance(item, dict):
        description = item.get("description") or item.get("item_name") or item.get("sku")
        quantity = item.get("quantity")
        unit_price = item.get("unit_price") or item.get("unitPrice")
        tax_rate = item.get("tax_rate") or item.get("taxRate") or Decimal("0.16")
    else:
        description = getattr(item, "description", None) or getattr(item, "item_name", None) or getattr(item, "sku", None)
        quantity = getattr(item, "quantity", None)
        unit_price = getattr(item, "unit_price", None) or getattr(item, "unitPrice", None)
        tax_rate = getattr(item, "tax_rate", None) or getattr(item, "taxRate", None) or Decimal("0.16")

    if not description:
        raise InvoiceBuildError("item description is required")
    if quantity in (None, ""):
        raise InvoiceBuildError("item quantity is required")
    if unit_price in (None, ""):
        raise InvoiceBuildError("item unit_price is required")
    return {
        "description": str(description),
        "quantity": Decimal(str(quantity)),
        "unit_price": Decimal(str(unit_price)),
        "tax_rate": Decimal(str(tax_rate)),
    }


def _to_utc_iso(value: datetime) -> str:
    utc = value.astimezone(UTC).replace(microsecond=0)
    return utc.isoformat().replace("+00:00", "Z")


def _round_decimal(value: Decimal) -> Decimal:
    return value.quantize(Decimal("0.01"), rounding=ROUND_HALF_UP)


def _build_signature(payload_without_signature: dict[str, Any], *, signing_key: str) -> str:
    raw = json.dumps(payload_without_signature, separators=(",", ":"), sort_keys=True)
    return hmac.new(signing_key.encode("utf-8"), raw.encode("utf-8"), hashlib.sha256).hexdigest()


def _build_qr_code(invoice_number: str, seller_pin: str, total_inclusive: Decimal, invoice_date: str) -> str:
    verification = f"{invoice_number}|{seller_pin}|{_round_decimal(total_inclusive):.2f}|{invoice_date}"
    return base64.b64encode(verification.encode("utf-8")).decode("ascii")


def _next_invoice_number(shop_id: str) -> str:
    with _SEQ_LOCK:
        next_value = _SEQ_BY_SHOP.get(shop_id, 0) + 1
        _SEQ_BY_SHOP[shop_id] = next_value
    return f"INV-{shop_id}-{next_value:06d}"
