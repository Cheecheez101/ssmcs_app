from __future__ import annotations

from fastapi import APIRouter, Depends, HTTPException, Request

from app.middleware.rbac import require_roles
from credit_api.schemas import (
    AddCustomerRequest,
    CreditAccountResponse,
    CreditCustomerDetailResponse,
    CreditCustomerResponse,
    CreditPaymentRequest,
    CreditTransactionResponse,
    CreditLimitRequest,
)
from credit_api.service import CreditService
from dependencies import get_credit_service, get_request_context

router = APIRouter(prefix="/credit", tags=["credit"])


def _customer_response(customer) -> CreditCustomerResponse:
    return CreditCustomerResponse(
        id=customer.customer_id,
        name=customer.name,
        phone=customer.phone,
        outstanding=customer.used,
        limit=customer.limit,
        overdue=customer.overdue,
    )


def _detail_response(customer) -> CreditCustomerDetailResponse:
    return CreditCustomerDetailResponse(
        id=customer.customer_id,
        name=customer.name,
        phone=customer.phone,
        outstanding=customer.used,
        limit=customer.limit,
        overdue=customer.overdue,
        transactions=[
            CreditTransactionResponse(
                date=tx.created_at.replace(microsecond=0).isoformat().replace("+00:00", "Z"),
                amount=tx.amount,
                kind=tx.kind,
            )
            for tx in customer.transactions
        ],
    )


@router.post("/limits", response_model=CreditAccountResponse)
def set_credit_limit(
    payload: CreditLimitRequest,
    request: Request,
    credit_service: CreditService = Depends(get_credit_service),
) -> CreditAccountResponse:
    require_roles("manager", "owner")(request)
    ctx = get_request_context(request)
    account = credit_service.set_limit(ctx.shop_id, payload.customer_id, payload.limit)
    return CreditAccountResponse(customer_id=payload.customer_id, limit=account.limit, used=account.used)


@router.get("/accounts/{customer_id}", response_model=CreditAccountResponse)
def get_credit_account(
    customer_id: str,
    request: Request,
    credit_service: CreditService = Depends(get_credit_service),
) -> CreditAccountResponse:
    ctx = get_request_context(request)
    account = credit_service.get_account(ctx.shop_id, customer_id)
    return CreditAccountResponse(customer_id=customer_id, limit=account.limit, used=account.used)


@router.get("/customers", response_model=list[CreditCustomerResponse])
def list_customers(
    request: Request,
    credit_service: CreditService = Depends(get_credit_service),
) -> list[CreditCustomerResponse]:
    ctx = get_request_context(request)
    return [_customer_response(customer) for customer in credit_service.list_customers(ctx.shop_id)]


@router.get("/customers/{customer_id}", response_model=CreditCustomerDetailResponse)
def get_customer_detail(
    customer_id: str,
    request: Request,
    credit_service: CreditService = Depends(get_credit_service),
) -> CreditCustomerDetailResponse:
    ctx = get_request_context(request)
    try:
        customer = credit_service.get_customer_detail(ctx.shop_id, customer_id)
    except ValueError as exc:
        raise HTTPException(status_code=404, detail=str(exc)) from exc
    return _detail_response(customer)


@router.post("/customers", response_model=CreditCustomerResponse)
def add_customer(
    payload: AddCustomerRequest,
    request: Request,
    credit_service: CreditService = Depends(get_credit_service),
) -> CreditCustomerResponse:
    require_roles("manager", "owner")(request)
    ctx = get_request_context(request)
    customer_id = payload.name.upper().replace(" ", "-")
    customer = credit_service.add_customer(ctx.shop_id, customer_id, payload.name, payload.phone, payload.credit_limit)
    return _customer_response(customer)


@router.post("/payments", response_model=CreditAccountResponse)
def record_payment(
    payload: CreditPaymentRequest,
    request: Request,
    credit_service: CreditService = Depends(get_credit_service),
) -> CreditAccountResponse:
    require_roles("manager", "owner", "cashier")(request)
    ctx = get_request_context(request)
    try:
        account = credit_service.record_payment(ctx.shop_id, payload.customer_id, payload.amount, payload.date)
    except ValueError as exc:
        raise HTTPException(status_code=404, detail=str(exc)) from exc
    return CreditAccountResponse(customer_id=payload.customer_id, limit=account.limit, used=account.used)
