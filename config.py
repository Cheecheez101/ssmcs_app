from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    database_url: str = "postgresql+asyncpg://postgres:change-me@localhost:5432/ssmcs_db"
    jwt_secret: str = "dev-secret"
    jwt_algorithm: str = "HS256"
    token_expiry_minutes: int = 60
    kra_etims_base_url: str = "http://127.0.0.1:18080"
    kra_request_timeout_seconds: int = 10
    kra_signing_key: str = ""
    kra_device_id: str = ""
    kra_seller_pin: str = ""
    outbox_poll_interval_seconds: int = 5
    outbox_batch_size: int = 10
    enable_outbox_worker: bool = True

    model_config = SettingsConfigDict(env_file=".env", env_file_encoding="utf-8")


settings = Settings()
