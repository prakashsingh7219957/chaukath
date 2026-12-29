"""Room panorama stitching (OpenCV CPU) + pure-Pillow Multi-View Sheet fallback.

Cost: ₹0 (runs locally inside the FastAPI container, zero external API calls).
Honesty rule:
- Returns `mode="panorama"` ONLY when OpenCV actually stitches overlapping frames.
- When frames don't overlap enough (e.g., opposite walls with zero shared corners),
  falls back cleanly to `mode="multiview_sheet"` (labeled `View 1`, `View 2`, ...).
"""

from __future__ import annotations

import io
import logging
import math
from typing import Sequence

from PIL import Image, ImageDraw, ImageOps

logger = logging.getLogger(__name__)


def _decode_rgb(raw: bytes, max_side: int = 1024) -> Image.Image | None:
    try:
        im = Image.open(io.BytesIO(raw))
        im = ImageOps.exif_transpose(im).convert("RGB")
        if max(im.size) > max_side:
            im.thumbnail((max_side, max_side), Image.Resampling.LANCZOS)
        return im
    except Exception:
        return None


def _crop_black_borders(cv_img, np):
    gray = (cv_img.mean(axis=2)).astype(np.uint8)
    mask = gray > 6
    if not mask.any():
        return cv_img
    rows = np.where(mask.any(axis=1))[0]
    cols = np.where(mask.any(axis=0))[0]
    r0, r1 = int(rows[0]), int(rows[-1]) + 1
    c0, c1 = int(cols[0]), int(cols[-1]) + 1
    return cv_img[r0:r1, c0:c1]


def _try_opencv_panorama(pil_images: list[Image.Image]) -> bytes | None:
    try:
        import cv2
        import numpy as np
    except Exception as exc:
        logger.info("OpenCV unavailable, skipping panorama stitch: %s", exc)
        return None

    try:
        cv_imgs = [cv2.cvtColor(np.array(im), cv2.COLOR_RGB2BGR) for im in pil_images]
        stitcher = cv2.Stitcher_create(cv2.Stitcher_PANORAMA)
        # Relax confidence slightly for indoor smartphones with smooth painted walls
        if hasattr(stitcher, "setPanoConfidenceThresh"):
            stitcher.setPanoConfidenceThresh(0.65)
        status, pano = stitcher.stitch(cv_imgs)
        if status != cv2.Stitcher_OK or pano is None or pano.size == 0:
            logger.info("OpenCV stitch status=%s (falling back to multi-view sheet)", status)
            return None

        pano = _crop_black_borders(pano, np)
        h, w = pano.shape[:2]
        if w < 300 or h < 180 or (w / max(h, 1)) > 8.5:
            return None

        rgb = cv2.cvtColor(pano, cv2.COLOR_BGR2RGB)
        out_im = Image.fromarray(rgb)
        if out_im.width > 2200:
            ratio = 2200 / out_im.width
            out_im = out_im.resize(
                (2200, max(1, int(out_im.height * ratio))),
                Image.Resampling.LANCZOS,
            )
        buf = io.BytesIO()
        out_im.save(buf, format="JPEG", quality=88, optimize=True)
        return buf.getvalue()
    except Exception as exc:
        logger.warning("OpenCV stitcher error: %s", exc)
        return None


def build_room_overview_sheet(
    images_bytes: Sequence[bytes],
    *,
    max_images: int = 6,
    cell_width: int = 640,
    cell_height: int = 440,
    gutter: int = 16,
    bg_hex: str = "#FAF7F2",
) -> bytes:
    """Combine 2..6 room photos into a clean labeled JPEG overview grid."""
    loaded = [im for raw in list(images_bytes)[:max_images] if (im := _decode_rgb(raw, 1024)) is not None]
    if len(loaded) < 2:
        raise ValueError("Need at least 2 valid photos to build an overview sheet.")

    cols = 2
    rows = math.ceil(len(loaded) / cols)
    canvas_w = cols * cell_width + (cols + 1) * gutter
    canvas_h = rows * cell_height + (rows + 1) * gutter
    canvas = Image.new("RGB", (canvas_w, canvas_h), bg_hex)
    draw = ImageDraw.Draw(canvas)

    for idx, im in enumerate(loaded):
        r = idx // cols
        c = idx % cols
        x = gutter + c * (cell_width + gutter)
        y = gutter + r * (cell_height + gutter)
        fitted = ImageOps.fit(im, (cell_width, cell_height), method=Image.Resampling.LANCZOS)
        canvas.paste(fitted, (x, y))

        label = f"View {idx + 1}"
        pad_x, pad_y = 12, 6
        lx, ly = x + 12, y + 12
        bbox = draw.textbbox((0, 0), label)
        tw, th = bbox[2] - bbox[0], bbox[3] - bbox[1]
        draw.rounded_rectangle(
            [lx, ly, lx + tw + pad_x * 2, ly + th + pad_y * 2],
            radius=12,
            fill=(37, 37, 37),
        )
        draw.text((lx + pad_x, ly + pad_y - bbox[1]), label, fill=(255, 255, 255))

    buf = io.BytesIO()
    canvas.save(buf, format="JPEG", quality=88, optimize=True)
    return buf.getvalue()


def stitch_or_combine_room_views(
    images_bytes: Sequence[bytes],
    *,
    max_images: int = 6,
) -> tuple[bytes, str, str]:
    """Try OpenCV panorama stitching first; fall back cleanly to labeled Multi-View Sheet.

    Returns: `(jpeg_bytes, mode, user_note)` where `mode` is `"panorama"` or `"multiview_sheet"`.
    """
    pil_images = [im for raw in list(images_bytes)[:max_images] if (im := _decode_rgb(raw, 1024)) is not None]
    if len(pil_images) < 2:
        raise ValueError("Upload at least 2 room photos to stitch or combine.")

    stitched = _try_opencv_panorama(pil_images)
    if stitched is not None:
        return (
            stitched,
            "panorama",
            f"Stitched {len(pil_images)} overlapping room photos into a panorama.",
        )

    sheet = build_room_overview_sheet(images_bytes, max_images=max_images)
    return (
        sheet,
        "multiview_sheet",
        (
            f"Combined {len(pil_images)} views into a Room Multi-View Sheet "
            "(for a seamless panorama, stand in one spot and overlap each photo ~35%, "
            "or use your phone camera's Panorama mode)."
        ),
    )
