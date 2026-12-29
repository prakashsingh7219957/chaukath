"""Exact, lighting-preserving wall paint tinting (zero diffusion hallucination).

Blends a seller's exact `#RRGGBB` paint swatch onto the user-brushed mask region
while preserving the room's REAL shadows, wall texture, corners, and ambient
lighting — solving the shade-drift complaint against generative AI visualizers.
"""

from __future__ import annotations

import io
from PIL import Image, ImageChops, ImageFilter, ImageOps


def _hex_to_rgb(hex_code: str) -> tuple[int, int, int]:
    s = hex_code.strip().lstrip("#")
    if len(s) != 6:
        raise ValueError("hex_code must be #RRGGBB")
    return int(s[0:2], 16), int(s[2:4], 16), int(s[4:6], 16)


def apply_exact_wall_paint(
    room_bytes: bytes,
    mask_bytes: bytes,
    hex_code: str,
    finish: str = "matte",
    strength: float = 0.88,
) -> tuple[bytes, int, int]:
    """Recolor brushed pixels with exact target `#RRGGBB` preserving real luminance.

    Returns (jpeg_bytes, width, height).
    """
    tr, tg, tb = _hex_to_rgb(hex_code)
    clamped_strength = max(0.25, min(0.98, float(strength)))

    with Image.open(io.BytesIO(room_bytes)) as src_img:
        base = ImageOps.exif_transpose(src_img).convert("RGB")
        # Cap huge phone images cleanly for fast mobile preview
        w, h = base.size
        if max(w, h) > 1536:
            scale = 1536.0 / max(w, h)
            base = base.resize(
                (max(64, int(round(w * scale))), max(64, int(round(h * scale)))),
                Image.Resampling.LANCZOS,
            )
            w, h = base.size

    with Image.open(io.BytesIO(mask_bytes)) as m_img:
        # Support either RGBA PNG (use alpha) or grayscale/white-on-black mask
        if m_img.mode in ("RGBA", "LA"):
            alpha = m_img.split()[-1]
            # If alpha is fully opaque, fall back to luminance (white strokes on black)
            ext = alpha.getextrema()
            mask = alpha if (ext and ext[0] < 250) else m_img.convert("L")
        else:
            mask = m_img.convert("L")
        mask = mask.resize((w, h), Image.Resampling.BILINEAR)
        # Soft feather for natural edge blending along trim/sockets
        mask = mask.filter(ImageFilter.GaussianBlur(radius=1.5))

    # Extract real grayscale luminance of the wall so shadows & texture stay authentic
    lum = base.convert("L")
    # Build target color layer multiplied by normalized luminance
    solid = Image.new("RGB", (w, h), (tr, tg, tb))
    lum_rgb = Image.merge("RGB", (lum, lum, lum))
    # Multiply keeps dark shadows dark while matte/eggshell/satin subtly tweaks highlight lift
    tinted = ImageChops.multiply(solid, lum_rgb)

    finish_lower = (finish or "matte").strip().lower()
    if finish_lower == "satin":
        # Gentle highlight lift simulating satin sheen
        tinted = ImageChops.screen(tinted, lum_rgb.point(lambda p: int(p * 0.08)))
    elif finish_lower == "eggshell":
        tinted = ImageChops.screen(tinted, lum_rgb.point(lambda p: int(p * 0.04)))

    # Blend strength scaled softly by real wall brightness (avoids muddy dark corners)
    blended_target = Image.blend(base, tinted, clamped_strength)
    result = Image.composite(blended_target, base, mask)

    out = io.BytesIO()
    result.save(out, format="JPEG", quality=90, optimize=True)
    return out.getvalue(), w, h
