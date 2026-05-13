from __future__ import annotations

import asyncio

import httpx

from kra.etims_client import EtimsClient


def test_timeout_returns_timeout_error_code() -> None:
    async def handler(_request: httpx.Request) -> httpx.Response:
        raise httpx.ReadTimeout("timed out")

    async def run_test() -> None:
        transport = httpx.MockTransport(handler)
        client = httpx.AsyncClient(transport=transport, base_url="https://kra.test")
        etims = EtimsClient(base_url="https://kra.test", client=client)
        result = await etims.submit_invoice({"invoiceNumber": "INV-1"})
        await client.aclose()
        assert result.success is False
        assert result.error_code == "TIMEOUT"

    asyncio.run(run_test())


def test_5xx_returns_failure() -> None:
    async def handler(_request: httpx.Request) -> httpx.Response:
        return httpx.Response(503, json={"message": "upstream unavailable"})

    async def run_test() -> None:
        transport = httpx.MockTransport(handler)
        client = httpx.AsyncClient(transport=transport, base_url="https://kra.test")
        etims = EtimsClient(base_url="https://kra.test", client=client)
        result = await etims.submit_invoice({"invoiceNumber": "INV-2"})
        await client.aclose()
        assert result.success is False
        assert result.error_code == "503"

    asyncio.run(run_test())


def test_successful_response_parsed() -> None:
    async def handler(_request: httpx.Request) -> httpx.Response:
        return httpx.Response(200, json={"kraInvoiceNumber": "KRA-12345"})

    async def run_test() -> None:
        transport = httpx.MockTransport(handler)
        client = httpx.AsyncClient(transport=transport, base_url="https://kra.test")
        etims = EtimsClient(base_url="https://kra.test", client=client)
        result = await etims.submit_invoice({"invoiceNumber": "INV-3"})
        await client.aclose()
        assert result.success is True
        assert result.kra_invoice_number == "KRA-12345"

    asyncio.run(run_test())
