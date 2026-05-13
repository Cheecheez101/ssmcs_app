from __future__ import annotations

import logging
from uuid import uuid4

import httpx

from kra.etims_schemas import EtimsResponse

logger = logging.getLogger(__name__)


class EtimsClient:
    def __init__(
        self,
        *,
        base_url: str,
        timeout_seconds: int = 10,
        client: httpx.AsyncClient | None = None,
    ) -> None:
        self._owns_client = client is None
        self._client = client or httpx.AsyncClient(base_url=base_url, timeout=timeout_seconds)

    async def close(self) -> None:
        if self._owns_client:
            await self._client.aclose()

    async def submit_invoice(self, payload: dict) -> EtimsResponse:
        correlation_id = str(uuid4())
        logger.info("etims_submit_request correlation_id=%s", correlation_id)

        try:
            response = await self._client.post(
                "/invoices",
                json=payload,
                headers={"X-Correlation-ID": correlation_id},
            )
        except httpx.TimeoutException:
            logger.warning("etims_submit_timeout correlation_id=%s", correlation_id)
            return EtimsResponse(
                success=False,
                kra_invoice_number=None,
                error_code="TIMEOUT",
                error_message="Request to KRA timed out",
                raw_response={},
            )
        except httpx.HTTPError as exc:
            logger.warning("etims_submit_http_error correlation_id=%s", correlation_id)
            return EtimsResponse(
                success=False,
                kra_invoice_number=None,
                error_code="HTTP_ERROR",
                error_message=str(exc),
                raw_response={},
            )

        body = _response_json(response)
        logger.info("etims_submit_response correlation_id=%s status=%s", correlation_id, response.status_code)

        if 500 <= response.status_code <= 599:
            return EtimsResponse(
                success=False,
                kra_invoice_number=None,
                error_code=str(response.status_code),
                error_message="KRA server error",
                raw_response=body,
            )

        if response.status_code >= 400:
            return EtimsResponse(
                success=False,
                kra_invoice_number=None,
                error_code=str(response.status_code),
                error_message=body.get("message") or body.get("error") or "KRA request failed",
                raw_response=body,
            )

        kra_number = body.get("kraInvoiceNumber") or body.get("invoiceNumber")
        return EtimsResponse(
            success=True,
            kra_invoice_number=kra_number,
            error_code=None,
            error_message=None,
            raw_response=body,
        )

    async def validate_pin(self, pin: str) -> bool:
        correlation_id = str(uuid4())
        logger.info("etims_validate_pin_request correlation_id=%s", correlation_id)

        try:
            response = await self._client.post(
                "/pins/validate",
                json={"pin": pin},
                headers={"X-Correlation-ID": correlation_id},
            )
        except httpx.TimeoutException:
            logger.warning("etims_validate_pin_timeout correlation_id=%s", correlation_id)
            return False
        except httpx.HTTPError:
            logger.warning("etims_validate_pin_http_error correlation_id=%s", correlation_id)
            return False

        if response.status_code >= 400:
            return False
        body = _response_json(response)
        return bool(body.get("valid", True))


def _response_json(response: httpx.Response) -> dict:
    try:
        data = response.json()
    except ValueError:
        return {}
    if isinstance(data, dict):
        return data
    return {"data": data}
