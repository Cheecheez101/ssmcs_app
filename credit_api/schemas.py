from pydantic import BaseModel, Field


class CreditLimitRequest(BaseModel):
    customer_id: str = Field(min_length=1)
    limit: float = Field(gt=0)


class CreditAccountResponse(BaseModel):
    customer_id: str
    limit: float
    used: float


class CreditTransactionResponse(BaseModel):
    date: str
    amount: float
    kind: str


class CreditCustomerResponse(BaseModel):
    id: str
    name: str
    phone: str
    outstanding: float
    limit: float
    overdue: bool


class CreditCustomerDetailResponse(CreditCustomerResponse):
    transactions: list[CreditTransactionResponse]


class AddCustomerRequest(BaseModel):
    name: str = Field(min_length=1)
    phone: str = Field(min_length=1)
    credit_limit: float = Field(ge=0)


class CreditPaymentRequest(BaseModel):
    customer_id: str = Field(min_length=1)
    amount: float = Field(gt=0)
    date: str
