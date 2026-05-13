from pydantic import BaseModel, Field


class ShopNameUpdateRequest(BaseModel):
    name: str = Field(min_length=1, max_length=255)


class ShopResponse(BaseModel):
    shop_id: str
    name: str
