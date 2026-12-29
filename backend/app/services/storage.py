"""Local-disk object storage with magic-byte validation & HMAC signed URLs (NO AWS S3)."""

import hashlib
import hmac
import io
from pathlib import Path
import re
import time
from typing import Protocol
import uuid

from PIL import Image

from app.core.config import settings

ALLOWED_IMAGE_TYPES: dict[str, str] = {
    "image/jpeg": ".jpg",
    "image/jpg": ".jpg",
    "image/png": ".png",
    "image/webp": ".webp",
}

_FORMAT_TO_MIME: dict[str, tuple[str, str]] = {
    "JPEG": ("image/jpeg", ".jpg"),
    "PNG": ("image/png", ".png"),
    "WEBP": ("image/webp", ".webp"),
}

_SAFE_KEY_RE = re.compile(r"^[a-f0-9\-]+\.(jpg|png|webp)$")
DEFAULT_URL_TTL_SECONDS = 86400  # 24h signed URL


def detect_and_validate_image(content: bytes) -> tuple[str, int, int]:
    """Verify actual image bytes via Pillow (prevents spoofed MIME uploads)."""
    if not content:
        raise ValueError("Uploaded file is empty.")
    try:
        with Image.open(io.BytesIO(content)) as img:
            img.verify()
        with Image.open(io.BytesIO(content)) as img:
            fmt = (img.format or "").upper()
            width, height = img.size
    except Exception as exc:
        raise ValueError("Uploaded file is not a valid JPEG, PNG, or WebP image.") from exc

    if fmt not in _FORMAT_TO_MIME:
        raise ValueError(f"Unsupported image format '{fmt}'. Allowed: JPEG, PNG, WebP.")
    if width < 32 or height < 32:
        raise ValueError("Image is too small. Please upload a clear photo (at least 32x32).")
    return _FORMAT_TO_MIME[fmt][0], width, height


def sign_storage_key(storage_key: str, expires_at: int) -> str:
    msg = f"{storage_key}:{expires_at}".encode("utf-8")
    secret = (settings.jwt_secret_key or "dev-secret").encode("utf-8")
    return hmac.new(secret, msg, hashlib.sha256).hexdigest()[:32]


def verify_storage_signature(storage_key: str, exp: int | None, sig: str | None) -> bool:
    if not exp or not sig:
        return False
    if int(time.time()) > int(exp):
        return False
    expected = sign_storage_key(storage_key, int(exp))
    return hmac.compare_digest(expected, sig)


class ObjectStorage(Protocol):
    def save_bytes(self, content: bytes, filename: str, content_type: str) -> str:
        ...

    def read_bytes(self, storage_key: str) -> bytes:
        ...

    def resolve_path(self, storage_key: str) -> Path:
        ...

    def get_public_url(self, storage_key: str, ttl_seconds: int = DEFAULT_URL_TTL_SECONDS) -> str:
        ...


class LocalObjectStorage:
    """Validated local-disk storage inside Docker volume `chaukath_uploads`."""

    def __init__(self, base_dir: str | None = None) -> None:
        self.base_path = Path(base_dir or settings.local_storage_dir).resolve()
        self.base_path.mkdir(parents=True, exist_ok=True)

    def save_bytes(self, content: bytes, filename: str, content_type: str) -> str:
        ext = ALLOWED_IMAGE_TYPES.get(content_type.lower())
        if not ext:
            raise ValueError(
                f"Unsupported image type '{content_type}'. Allowed: JPEG, PNG, WebP."
            )
        storage_key = f"{uuid.uuid4()}{ext}"
        target = (self.base_path / storage_key).resolve()
        target.write_bytes(content)
        return storage_key

    def resolve_path(self, storage_key: str) -> Path:
        if not _SAFE_KEY_RE.match(storage_key):
            raise ValueError("Invalid storage key.")
        candidate = (self.base_path / storage_key).resolve()
        if candidate.parent != self.base_path:
            raise ValueError("Invalid storage path.")
        if not candidate.exists():
            raise FileNotFoundError(storage_key)
        return candidate

    def read_bytes(self, storage_key: str) -> bytes:
        return self.resolve_path(storage_key).read_bytes()

    def get_public_url(
        self, storage_key: str, ttl_seconds: int = DEFAULT_URL_TTL_SECONDS
    ) -> str:
        exp = int(time.time()) + ttl_seconds
        sig = sign_storage_key(storage_key, exp)
        return f"{settings.api_v1_prefix}/uploads/{storage_key}?exp={exp}&sig={sig}"


storage_service: ObjectStorage = LocalObjectStorage()
