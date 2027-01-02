"""Settings from environment variables. See the .env.example files."""
from __future__ import annotations

import os
from dataclasses import dataclass, field


def _origins() -> list[str]:
    raw = os.getenv("CORS_ORIGINS", "http://localhost:3000,http://127.0.0.1:3000,http://localhost:5173,http://127.0.0.1:5173")
    origins = [item.strip() for item in raw.split(",") if item.strip()]
    if "*" in origins:
        raise RuntimeError("CORS_ORIGINS must list explicit origins")
    return origins


@dataclass(frozen=True)
class Settings:
    environment: str = field(default_factory=lambda: os.getenv("ENVIRONMENT", "production"))
    cors_origins: list[str] = field(default_factory=_origins)
    auth_dev_code_flag: bool = field(default_factory=lambda: os.getenv("AUTH_DEV_CODE") == "1")

    @property
    def dev_code(self) -> bool:
        """Fixed code 123456 instead of e-mail. Only works when ENVIRONMENT=development."""
        return self.auth_dev_code_flag and self.environment == "development"


settings = Settings()
