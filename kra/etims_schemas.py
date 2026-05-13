from __future__ import annotations

from dataclasses import dataclass
from typing import Any


@dataclass(frozen=True)
class EtimsResponse:
    success: bool
    kra_invoice_number: str | None
    error_code: str | None
    error_message: str | None
    raw_response: dict[str, Any]
