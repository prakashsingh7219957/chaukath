"""AWS Bedrock dynamic room redesign & object replacement (NO S3, NO hardcoding).

All room context (architecture, existing materials, lighting, style, and what
may or may not change) is inferred dynamically by Qwen3-VL from the uploaded
photo and user request — never hardcoded to a single room type, country, or floor.

Two ACTIVE Bedrock Stability profiles in `us-east-2`:
- `replace`  -> `us.stability.stable-image-search-replace-v1:0`
  Replaces only the requested item while keeping all other real room pixels intact.
- `redesign` -> `us.stability.stable-image-control-structure-v1:0`
  Full/partial redesign governed by dynamic `prompt`, `negative_prompt`, and
  `control_strength` (high when preserving walls/paint, lower when renovating).
"""

from __future__ import annotations

import base64
import io
import json
import logging
from typing import Any
import urllib.error
import urllib.request

from PIL import Image, ImageOps

from app.core.config import settings
from app.services.storage import storage_service

logger = logging.getLogger(__name__)

MAX_IMAGE_SIDE = 1536
BASE_NEGATIVE_PROMPT = "text, watermark, logo, blurry, distorted geometry, cartoon, low quality"


def normalize_image_for_bedrock(raw_bytes: bytes, max_side: int = MAX_IMAGE_SIDE) -> bytes:
    """Fix phone EXIF rotation, convert to RGB JPEG, and clamp max dimension."""
    with Image.open(io.BytesIO(raw_bytes)) as img:
        img = ImageOps.exif_transpose(img)
        if img.mode != "RGB":
            img = img.convert("RGB")
        w, h = img.size
        if max(w, h) > max_side:
            scale = max_side / float(max(w, h))
            new_size = (max(64, int(round(w * scale))), max(64, int(round(h * scale))))
            img = img.resize(new_size, Image.Resampling.LANCZOS)
        out = io.BytesIO()
        img.save(out, format="JPEG", quality=88, optimize=True)
        return out.getvalue()


class BedrockImageGenerator:
    """Dynamic, photo-grounded room editing & redesign via AWS Bedrock Stability."""

    def _build_client(self):
        import boto3

        kwargs: dict[str, Any] = {
            "region_name": settings.image_gen_region or settings.aws_region
        }
        if settings.aws_access_key_id and settings.aws_secret_access_key:
            kwargs["aws_access_key_id"] = settings.aws_access_key_id.strip()
            kwargs["aws_secret_access_key"] = settings.aws_secret_access_key.strip()
            if settings.aws_session_token and settings.aws_session_token.strip():
                kwargs["aws_session_token"] = settings.aws_session_token.strip()
        return boto3.client("bedrock-runtime", **kwargs)

    def generate_interior_image(
        self,
        prompt: str,
        style_hint: str = "",
        reference_storage_key: str | None = None,
        control_strength: float = 0.78,
        edit_mode: str = "redesign",
        search_prompt: str = "",
        negative_prompt: str = "",
    ) -> dict[str, Any]:
        """Run dynamic room replacement or redesign using caller/vision-inferred prompts."""
        if settings.ai_provider.strip().lower() != "bedrock":
            raise RuntimeError("AI_PROVIDER is not set to bedrock.")
        if not reference_storage_key:
            raise ValueError(
                "Please upload a room photo first so Chaukath can match your real room layout."
            )

        raw_ref = storage_service.read_bytes(reference_storage_key)
        normalized_ref = normalize_image_for_bedrock(raw_ref, max_side=1280)
        ref_b64 = base64.b64encode(normalized_ref).decode("utf-8")

        client = self._build_client()
        clamped_strength = max(0.35, min(0.95, float(control_strength)))
        from app.services.room_math import sanitize_diffusion_prompts

        clean_prompt, clean_negative = sanitize_diffusion_prompts(
            prompt,
            negative_prompt,
            preserve_structure=(clamped_strength >= 0.72),
        )
        if not clean_prompt:
            clean_prompt = prompt.strip()

        if edit_mode == "replace" and search_prompt.strip():
            model_id = "us.stability.stable-image-search-replace-v1:0"
            body = {
                "image": ref_b64,
                "search_prompt": search_prompt.strip(),
                "prompt": clean_prompt,
                "output_format": "jpeg",
            }
        else:
            model_id = (
                settings.image_gen_model_id
                or "us.stability.stable-image-control-structure-v1:0"
            ).strip()
            style_part = f"{style_hint.strip()}, " if style_hint and style_hint.strip() else ""
            full_prompt = f"{style_part}{clean_prompt}, realistic photograph"
            merged_negative = (
                f"{clean_negative}, {BASE_NEGATIVE_PROMPT}"
                if clean_negative
                else BASE_NEGATIVE_PROMPT
            )
            body = {
                "image": ref_b64,
                "prompt": full_prompt,
                "negative_prompt": merged_negative,
                "control_strength": clamped_strength,
                "output_format": "jpeg",
            }

        response = client.invoke_model(
            modelId=model_id,
            contentType="application/json",
            accept="application/json",
            body=json.dumps(body),
        )
        payload = json.loads(response["body"].read())
        images = payload.get("images") or []
        if not images:
            raise RuntimeError(f"Bedrock image model {model_id} returned no images.")

        image_bytes = base64.b64decode(images[0])
        storage_key = storage_service.save_bytes(
            content=image_bytes,
            filename="design_redesign.jpg",
            content_type="image/jpeg",
        )
        return {
            "storage_key": storage_key,
            "url": storage_service.get_public_url(storage_key),
            "model_id": model_id,
            "mime_type": "image/jpeg",
            "size_bytes": len(image_bytes),
            "is_mock": False,
        }

    def inpaint_masked_region(
        self,
        reference_storage_key: str,
        mask_storage_key: str,
        prompt: str = "",
        negative_prompt: str = "",
        mode: str = "inpaint",
    ) -> dict[str, Any]:
        """Edit or erase ONLY the user-brushed mask region via Bedrock Stability."""
        if settings.ai_provider.strip().lower() != "bedrock":
            raise RuntimeError("AI_PROVIDER is not set to bedrock.")

        raw_ref = storage_service.read_bytes(reference_storage_key)
        normalized_ref = normalize_image_for_bedrock(raw_ref, max_side=1280)
        with Image.open(io.BytesIO(normalized_ref)) as ref_img:
            tw, th = ref_img.size

        raw_mask = storage_service.read_bytes(mask_storage_key)
        with Image.open(io.BytesIO(raw_mask)) as m_img:
            if m_img.mode in ("RGBA", "LA") and m_img.split()[-1].getextrema()[0] < 250:
                gray = m_img.split()[-1]
            else:
                gray = m_img.convert("L")
            gray = gray.resize((tw, th), Image.Resampling.NEAREST)
            # Stability expects crisp white-edit / black-keep grayscale PNG mask
            bw = gray.point(lambda p: 255 if p > 40 else 0)
            mbuf = io.BytesIO()
            bw.save(mbuf, format="PNG")
            mask_bytes = mbuf.getvalue()

        ref_b64 = base64.b64encode(normalized_ref).decode("utf-8")
        mask_b64 = base64.b64encode(mask_bytes).decode("utf-8")
        client = self._build_client()

        if mode == "erase":
            model_id = "us.stability.stable-image-erase-object-v1:0"
            body = {
                "image": ref_b64,
                "mask": mask_b64,
                "output_format": "jpeg",
            }
        else:
            from app.services.room_math import sanitize_diffusion_prompts

            clean_pos, clean_neg = sanitize_diffusion_prompts(
                prompt, negative_prompt, preserve_structure=True
            )
            model_id = "us.stability.stable-image-inpaint-v1:0"
            body = {
                "image": ref_b64,
                "mask": mask_b64,
                "prompt": clean_pos or prompt.strip() or "clean matching interior",
                "negative_prompt": (
                    f"{clean_neg}, {BASE_NEGATIVE_PROMPT}"
                    if clean_neg
                    else BASE_NEGATIVE_PROMPT
                ),
                "output_format": "jpeg",
            }

        response = client.invoke_model(
            modelId=model_id,
            contentType="application/json",
            accept="application/json",
            body=json.dumps(body),
        )
        payload = json.loads(response["body"].read())
        images = payload.get("images") or []
        if not images:
            raise RuntimeError(f"Bedrock {model_id} returned no images.")

        image_bytes = base64.b64decode(images[0])
        storage_key = storage_service.save_bytes(
            content=image_bytes,
            filename="design_masked.jpg",
            content_type="image/jpeg",
        )
        return {
            "storage_key": storage_key,
            "url": storage_service.get_public_url(storage_key),
            "model_id": model_id,
            "mime_type": "image/jpeg",
            "size_bytes": len(image_bytes),
            "is_mock": False,
        }


class GeminiImageEditor:
    """True instruction-based photo editor via Google Gemini REST API.

    Preserves untouched room details (exact wall posters, idols, laptops,
    sockets, floor tiles, and lighting) while executing natural-language edits.
    """

    def generate_interior_image(
        self,
        prompt: str,
        style_hint: str = "",
        reference_storage_key: str | None = None,
        control_strength: float = 0.67,
        edit_mode: str = "redesign",
        search_prompt: str = "",
        negative_prompt: str = "",
        extra_reference_keys: list[str] | None = None,
    ) -> dict[str, Any]:
        api_key = (settings.gemini_api_key or "").strip()
        if not api_key:
            raise RuntimeError(
                "IMAGE_GEN_PROVIDER=gemini is enabled, but GEMINI_API_KEY is empty in .env. "
                "Add a Google AI Studio key and restart the backend."
            )
        if not reference_storage_key:
            raise ValueError(
                "Please upload a room photo first so Chaukath can edit your real room."
            )

        raw_ref = storage_service.read_bytes(reference_storage_key)
        norm_ref = normalize_image_for_bedrock(raw_ref, max_side=1280)
        parts: list[dict[str, Any]] = [
            {
                "inline_data": {
                    "mime_type": "image/jpeg",
                    "data": base64.b64encode(norm_ref).decode("utf-8"),
                }
            }
        ]

        # Optional extra reference images (e.g., real seller furniture photos!)
        for key in (extra_reference_keys or [])[:4]:
            try:
                rb = normalize_image_for_bedrock(storage_service.read_bytes(key), max_side=768)
                parts.append(
                    {
                        "inline_data": {
                            "mime_type": "image/jpeg",
                            "data": base64.b64encode(rb).decode("utf-8"),
                        }
                    }
                )
            except Exception:
                continue

        style_clause = f" Style direction: {style_hint.strip()}." if style_hint and style_hint.strip() else ""
        target_clause = (
            f" Focus specifically on replacing: {search_prompt.strip()}."
            if edit_mode == "replace" and search_prompt.strip()
            else ""
        )
        instruction = (
            "You are a precise architectural photo editor. Edit the attached room photograph "
            "to fulfill the following request ONLY:\n"
            f"{prompt.strip()}.{style_clause}{target_clause}\n\n"
            "STRICT PRESERVATION RULES:\n"
            "- Keep EVERY unrequested object pixel-faithful to the original photo: exact wall "
            "posters/calendars, sacred idols/mandirs (unless the user explicitly asked to remove or "
            "replace them), exact number of laptops/devices, wall sockets, switches, floor tiles, "
            "wall paint color, camera angle, and original indoor lighting brightness/color temperature.\n"
            "- Do NOT add unrequested potted plants, random framed paintings, rugs, or warm yellow filters.\n"
            "- Make the new/edited furniture look genuinely realistic, properly scaled, and physically "
            "grounded on the existing floor.\n"
            "- Return the edited photograph directly."
        )
        parts.append({"text": instruction})

        model_id = (settings.gemini_image_model_id or "gemini-2.5-flash-image").strip()
        url = f"https://generativelanguage.googleapis.com/v1beta/models/{model_id}:generateContent"
        body = {
            "contents": [{"parts": parts}],
            "generationConfig": {"responseModalities": ["TEXT", "IMAGE"]},
        }
        req = urllib.request.Request(
            url,
            data=json.dumps(body).encode("utf-8"),
            headers={
                "Content-Type": "application/json",
                "x-goog-api-key": api_key,
            },
            method="POST",
        )
        try:
            with urllib.request.urlopen(req, timeout=60) as resp:
                payload = json.loads(resp.read().decode("utf-8"))
        except urllib.error.HTTPError as exc:
            err_body = exc.read().decode("utf-8", errors="replace")[:350]
            raise RuntimeError(f"Gemini image API error ({exc.code}): {err_body}") from exc

        img_b64 = None
        for cand in payload.get("candidates") or []:
            for part in (cand.get("content") or {}).get("parts") or []:
                inline = part.get("inlineData") or part.get("inline_data")
                if isinstance(inline, dict) and inline.get("data"):
                    img_b64 = inline["data"]
                    break
            if img_b64:
                break

        if not img_b64:
            raise RuntimeError(
                f"Gemini model {model_id} returned no image. Try rephrasing as a direct room edit."
            )

        raw_out = base64.b64decode(img_b64)
        # Re-encode cleanly to JPEG for fast mobile loading & Gallery save
        jpeg_bytes = normalize_image_for_bedrock(raw_out, max_side=1536)
        storage_key = storage_service.save_bytes(
            content=jpeg_bytes,
            filename="design_gemini.jpg",
            content_type="image/jpeg",
        )
        return {
            "storage_key": storage_key,
            "url": storage_service.get_public_url(storage_key),
            "model_id": model_id,
            "mime_type": "image/jpeg",
            "size_bytes": len(jpeg_bytes),
            "is_mock": False,
        }


class ImageGeneratorRouter:
    """Switch cleanly between Gemini (instruction edit) and Bedrock (Stability)."""

    def __init__(self) -> None:
        self._bedrock = BedrockImageGenerator()
        self._gemini = GeminiImageEditor()

    def generate_interior_image(self, *args, **kwargs) -> dict[str, Any]:
        provider = (settings.image_gen_provider or "bedrock").strip().lower()
        if provider == "gemini":
            return self._gemini.generate_interior_image(*args, **kwargs)
        return self._bedrock.generate_interior_image(*args, **kwargs)

    def inpaint_masked_region(self, *args, **kwargs) -> dict[str, Any]:
        return self._bedrock.inpaint_masked_region(*args, **kwargs)


image_generator = ImageGeneratorRouter()
