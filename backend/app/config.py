"""Runtime configuration, read once from environment variables / .env."""
from functools import lru_cache

from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    model_config = SettingsConfigDict(env_prefix="ECOGUARD_", env_file=".env", extra="ignore")

    env: str = "development"
    secret_key: str = "dev-only-secret-change-me"
    database_url: str = "sqlite:///./ecoguard.db"
    media_dir: str = "./media"
    cors_origins: str = "http://localhost:5173"
    access_token_minutes: int = 60
    refresh_token_days: int = 30
    password_iterations: int = 310_000

    ai_provider: str = "anthropic"
    ai_api_key: str = ""
    ai_model: str = "claude-haiku-5-5"
    ai_timeout_seconds: float = 30.0

    # Text messages (verification codes). Provider "africastalking" or "" for none.
    sms_provider: str = ""
    at_username: str = ""
    at_api_key: str = ""
    at_sender_id: str = ""
    # E-mail (verification codes for people who sign up with an address).
    smtp_host: str = ""
    smtp_port: int = 587
    smtp_user: str = ""
    smtp_password: str = ""
    smtp_from: str = ""
    # Push notifications: path to a Firebase service-account JSON file.
    fcm_service_account: str = ""
    # Deployment and public mobile release files are kept outside the source tree.
    update_script: str = "/usr/local/sbin/ecoguard-update"
    update_status_file: str = "/var/lib/ecoguard/update-status.json"
    release_manifest: str = "/var/lib/ecoguard/releases/latest.json"
    code_minutes: int = 10

    seed_demo: bool = True
    max_photo_mb: int = 12
    max_voice_mb: int = 6
    anonymous_reports_per_hour: int = 12


@lru_cache
def get_settings() -> Settings:
    return Settings()
