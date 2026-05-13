from shop_api.models import Shop, ShopRepository


class ShopService:
    def __init__(self, repo: ShopRepository) -> None:
        self.repo = repo

    def get_shop(self, shop_id: str) -> Shop:
        return self.repo.get_shop(shop_id)

    def update_shop_name(self, shop_id: str, name: str) -> Shop:
        return self.repo.update_shop_name(shop_id, name)
